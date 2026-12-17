--!strict
-- Server-authoritative Player Combat Service (Pilgrammed feel):
--   Melee weapons (Wooden Dagger, Old Sword, Copper Sword): scaled by WeaponCatalog stats
--   Mage weapon (Magic Branch): Mana-consuming bolts + heavy pushing explosion orb
--   Unarmed & Armed Block/Parry (F) protects player & resets parry window on perfect parry (Small/Medium recoil/stagger; Big = Unstoppable).

local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local MeleeWeaponModels = require(Shared:WaitForChild("MeleeWeaponModels"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local PlayerMinionService = require(script.Parent:WaitForChild("PlayerMinionService"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))

local IRON_ARM_ACCESSORY_ID = 116825315775313
local cachedIronArmAcc: Accessory? = nil
local ironArmLoading = false

local function preloadIronArmRelicAsset()
	if ironArmLoading then
		return
	end
	ironArmLoading = true
	task.spawn(function()
		local ok, m = pcall(InsertService.LoadAsset, InsertService, IRON_ARM_ACCESSORY_ID)
		if ok and m then
			local acc = m:FindFirstChildOfClass("Accessory")
			if acc then
				acc.Parent = nil
				cachedIronArmAcc = acc
			end
			m:Destroy()
		end
	end)
end

local combatAction = Net.GetOrCreateCombatActionEvent()
local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()
local projectileFX = Net.GetOrCreateProjectileFXEvent()
local inventorySync = Net.GetOrCreateInventorySyncEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()
local critRng = Random.new()

type PlayerCombatState = {
	timestamps: { number },
	ownedSlots: { string },
	comboStep: number,
	lastSwingAt: number,
	nextSwingAt: number,
	comboCooldownUntil: number,
	heavyCooldownUntil: number,
	branchNextM1At: number,
	branchCastIndex: number,
	branchHeavyCooldownUntil: number,
	attackLockUntil: number,
	lastAerialAt: number,
	aerialUsedInAir: boolean,
	parryCooldownUntil: number,
	guardBrokenUntil: number,
	hitstunUntil: number,
	hitstunChainCount: number,
	lastHitstunAt: number,
	hitstunImmuneUntil: number,
	attackToken: number,
	combatSeq: number,
	dashBudgetToken: number,
	mana: number,
	maxMana: number,
	lastManaSpendAt: number,
	lastReplicatedMana: number,
	potionCooldownUntil: number,
}

type ActiveProjectile = {
	id: number,
	kind: "SmallOrb" | "HeavyOrb",
	owner: Player,
	ownerChar: Model,
	pos: Vector3,
	dir: Vector3,
	speed: number,
	traveled: number,
	maxRange: number,
	elapsed: number,
	duration: number,
	hitRadius: number,
	damage: number,
	knockback: number,
	totalPushHits: number,
	lastHitByEnemy: { [Model]: number },
	fuseEndAt: number?,
}

local ALLOWED_ACTIONS: { [string]: boolean } = {
	ToggleSlot = true,
	M1 = true,
	AerialM1 = true,
	HeavySpin = true,
	MagicM1 = true,
	MagicHeavy = true,
	UsePotion = true,
	BlockStart = true,
	BlockEnd = true,
}

local CombatService = {}

export type MeleeHitHook = (
	player: Player,
	character: Model,
	originCF: CFrame,
	dir: Vector3,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	damage: number
) -> ()

local meleeHitHooks: { MeleeHitHook } = {}

function CombatService.RegisterMeleeHitHook(fn: MeleeHitHook)
	table.insert(meleeHitHooks, fn)
end
local playerStates: { [Player]: PlayerCombatState } = {}
local activeProjectiles: { ActiveProjectile } = {}
local nextProjId = 0

local function getState(player: Player): PlayerCombatState
	local s = playerStates[player]
	if s then
		return s
	end
	local maxM = (player:GetAttribute("MaxMana") :: number?) or CombatConfig.DefaultMaxMana
	local curM = (player:GetAttribute("Mana") :: number?) or maxM
	local ns: PlayerCombatState = {
		timestamps = {},
		ownedSlots = { CombatConfig.StarterWeaponId, CombatConfig.HealthPotionId, CombatConfig.OldPickaxeId },
		comboStep = 0,
		lastSwingAt = -math.huge,
		nextSwingAt = 0,
		comboCooldownUntil = 0,
		heavyCooldownUntil = 0,
		branchNextM1At = 0,
		branchCastIndex = 0,
		branchHeavyCooldownUntil = 0,
		attackLockUntil = 0,
		lastAerialAt = -math.huge,
		aerialUsedInAir = false,
		parryCooldownUntil = 0,
		guardBrokenUntil = 0,
		hitstunUntil = 0,
		hitstunChainCount = 0,
		lastHitstunAt = -math.huge,
		hitstunImmuneUntil = 0,
		attackToken = 0,
		combatSeq = 0,
		dashBudgetToken = 0,
		mana = curM,
		maxMana = maxM,
		lastManaSpendAt = -math.huge,
		lastReplicatedMana = math.floor(curM + 0.5),
		potionCooldownUntil = 0,
	}
	playerStates[player] = ns
	return ns
end

local function syncManaAttrs(player: Player, state: PlayerCombatState, force: boolean)
	local rounded = math.floor(state.mana + 0.5)
	if not force and rounded == state.lastReplicatedMana then
		return
	end
	state.lastReplicatedMana = rounded
	player:SetAttribute("MaxMana", state.maxMana)
	player:SetAttribute("Mana", rounded)
	local char = player.Character
	if char then
		char:SetAttribute("MaxMana", state.maxMana)
		char:SetAttribute("Mana", rounded)
	end
end

local function trySpendMana(player: Player, state: PlayerCombatState, cost: number, now: number): boolean
	if state.mana + 1e-4 < cost then
		local char = player.Character
		if char then
			combatFeedback:FireClient(player, "LowMana", char, nil, cost)
		end
		return false
	end
	state.mana = math.max(0, state.mana - cost)
	state.lastManaSpendAt = now
	syncManaAttrs(player, state, true)
	return true
end

local function isRateLimited(state: PlayerCombatState, now: number): boolean
	local list = state.timestamps
	local cutoff = now - CombatConfig.RateLimitWindow
	local i = 1
	while i <= #list do
		if list[i] < cutoff then
			table.remove(list, i)
		else
			i += 1
		end
	end
	if #list >= CombatConfig.RateLimitMax then
		return true
	end
	table.insert(list, now)
	return false
end

local function makeWeaponPart(name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function weldTo(p0: BasePart, p1: BasePart, offset: CFrame)
	p1.CFrame = p0.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = p0
	w.Part1 = p1
	w.Parent = p1
end

-- Unified R6 Melee Tool builder (Old Sword, Wooden Dagger, Copper Sword) with Motor6D wrist + zero Scripts inside Tool
local function buildMeleeTool(weaponId: string, slotIndex: number): Tool
	local spec = WeaponCatalog.Get(weaponId) or WeaponCatalog.Defs.OldSword
	local tool = Instance.new("Tool")
	tool.Name = spec.displayName
	tool.CanBeDropped = false
	-- RequiresHandle = false prevents Roblox from auto-welding a static RightGrip that locks Motor6D wrist transforms!
	tool.RequiresHandle = false
	tool.ManualActivationOnly = true
	tool:SetAttribute("WeaponId", spec.id)
	tool:SetAttribute("HotbarSlot", slotIndex)

	local built = MeleeWeaponModels.BuildInto(spec.id, tool)
	local handle = built.handle
	local trail = built.trail

	-- Attach animated Handle Motor6D directly on Right Arm (method by fwjelaa)
	local activeMotor: Motor6D? = nil
	local activeIronArmMesh: BasePart? = nil
	local hiddenRightArm: BasePart? = nil

	local function destroyIronArmVisual()
		if activeIronArmMesh then
			if activeIronArmMesh.Parent then
				activeIronArmMesh:Destroy()
			end
			activeIronArmMesh = nil
		end
		if hiddenRightArm and hiddenRightArm.Parent then
			hiddenRightArm.Transparency = 0
			hiddenRightArm = nil
		end
	end

	local function destroyMotor()
		if activeMotor then
			activeMotor:Destroy()
			activeMotor = nil
		end
		destroyIronArmVisual()
	end

	tool.Equipped:Connect(function()
		local char = tool.Parent
		if not char or not char:IsA("Model") then
			return
		end
		local rightArm = char:FindFirstChild("Right Arm")
		if not rightArm or not rightArm:IsA("BasePart") then
			return
		end
		for _, child in rightArm:GetChildren() do
			if (child.Name == "RightGrip" and child:IsA("JointInstance"))
				or (child.Name == "Handle" and child:IsA("Motor6D"))
			then
				child:Destroy()
			end
		end
		destroyMotor()
		handle.CFrame = rightArm.CFrame * CFrame.new(0, -1, 0)
		local m = Instance.new("Motor6D")
		m.Name = "Handle"
		m.Part0 = rightArm
		m.Part1 = handle
		m.C0 = CFrame.new(0, -1, 0)
		m.C1 = CFrame.identity
		m.Parent = rightArm
		activeMotor = m

		-- When Iron Arm Relic is equipped, mount the Bandit King's bolted Iron Right Arm (116825315775313) onto player's Right Arm!
		if spec.id == "IronArmRelic" then
			local armMesh: BasePart? = nil
			if cachedIronArmAcc then
				local cl = cachedIronArmAcc:Clone()
				local h = cl:FindFirstChild("Handle")
				if h and h:IsA("BasePart") then
					for _, sc in h:GetDescendants() do
						if sc:IsA("BaseScript") or sc:IsA("Weld") or sc:IsA("WeldConstraint") then
							sc:Destroy()
						end
					end
					h.Name = "IronArmRelicMesh"
					h.Anchored = false
					h.CanCollide = false
					h.CanQuery = false
					h.CanTouch = false
					h.Massless = true
					h.Parent = char
					weldTo(rightArm, h, CFrame.Angles(0, math.pi, 0))
					armMesh = h
				end
				cl:Destroy()
			end
			if not armMesh then
				local fallbackArm = makeWeaponPart("IronArmRelicMesh", rightArm.Size * 1.04, Color3.fromRGB(68, 72, 80), Enum.Material.Metal)
				fallbackArm.Parent = char
				weldTo(rightArm, fallbackArm, CFrame.identity)
				armMesh = fallbackArm
			end
			activeIronArmMesh = armMesh
			hiddenRightArm = rightArm
			rightArm.Transparency = 1
		end
	end)

	tool.Unequipped:Connect(function()
		destroyMotor()
		trail.Enabled = false
	end)

	tool.Destroying:Connect(function()
		destroyMotor()
	end)

	return tool
end

-- Slot 2: Pilgrammed Y-forked Magic Branch Tool with glowing cyan mana core
local function buildMagicBranchTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = CombatConfig.MagicBranchName
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	tool.Grip = CFrame.Angles(-math.pi / 2, 0, 0)
	tool:SetAttribute("WeaponId", CombatConfig.MagicBranchId)
	tool:SetAttribute("HotbarSlot", 2)

	local barkDark = Color3.fromRGB(96, 62, 36)
	local barkMid = Color3.fromRGB(118, 78, 46)
	local barkLight = Color3.fromRGB(134, 92, 56)
	local manaBlue = Color3.fromRGB(92, 224, 255)

	local handle = makeWeaponPart("Handle", Vector3.new(0.22, 0.22, 1.32), barkDark, Enum.Material.Wood)
	handle.Parent = tool

	local midStem = makeWeaponPart("BranchStem", Vector3.new(0.20, 0.20, 0.92), barkMid, Enum.Material.Wood)
	midStem.Parent = tool
	weldTo(handle, midStem, CFrame.new(0, 0.02, -0.96) * CFrame.Angles(math.rad(4), 0, 0))

	local forkL = makeWeaponPart("BranchForkLeft", Vector3.new(0.15, 0.15, 1.10), barkLight, Enum.Material.Wood)
	forkL.Parent = tool
	weldTo(midStem, forkL, CFrame.new(-0.28, 0.05, -0.82) * CFrame.Angles(math.rad(6), math.rad(28), 0))

	local forkR = makeWeaponPart("BranchForkRight", Vector3.new(0.15, 0.15, 1.10), barkLight, Enum.Material.Wood)
	forkR.Parent = tool
	weldTo(midStem, forkR, CFrame.new(0.28, -0.02, -0.82) * CFrame.Angles(math.rad(-4), math.rad(-28), 0))

	local twig = makeWeaponPart("BranchTwig", Vector3.new(0.10, 0.10, 0.45), barkDark, Enum.Material.Wood)
	twig.Parent = tool
	weldTo(forkL, twig, CFrame.new(-0.14, 0.06, -0.15) * CFrame.Angles(0, math.rad(42), 0))

	-- Soft glowing cyan mana wisp nestled right inside the Y-fork
	local glow = makeWeaponPart("BranchGlow", Vector3.new(0.36, 0.36, 0.36), manaBlue, Enum.Material.Neon, Enum.PartType.Ball)
	glow.Transparency = 0.18
	glow.Parent = tool
	weldTo(midStem, glow, CFrame.new(0, 0.04, -1.04))

	local light = Instance.new("PointLight")
	light.Color = manaBlue
	light.Brightness = 1.2
	light.Range = 6.5
	light.Shadows = false
	light.Parent = glow

	local castAtt = Instance.new("Attachment")
	castAtt.Name = "BladeTip"
	castAtt.Position = Vector3.zero
	castAtt.Parent = glow

	return tool
end

-- Health Potion Tool (red glass flask held in hand, drink on M1 to heal +45 HP)
local function buildHealthPotionTool(slotIndex: number): Tool
	local tool = Instance.new("Tool")
	tool.Name = CombatConfig.HealthPotionName
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	tool.Grip = CFrame.new(0, -0.25, 0)
	tool:SetAttribute("WeaponId", CombatConfig.HealthPotionId)
	tool:SetAttribute("HotbarSlot", slotIndex)

	local handle = makeWeaponPart("Handle", Vector3.new(0.55, 0.72, 0.55), Color3.fromRGB(232, 46, 56), Enum.Material.Glass, Enum.PartType.Cylinder)
	handle.CFrame = CFrame.Angles(0, 0, math.rad(90))
	handle.Parent = tool

	local neck = makeWeaponPart("FlaskNeck", Vector3.new(0.28, 0.28, 0.28), Color3.fromRGB(220, 232, 240), Enum.Material.Glass)
	neck.Transparency = 0.25
	neck.Parent = tool
	weldTo(handle, neck, CFrame.new(0, 0.44, 0))

	local cork = makeWeaponPart("FlaskCork", Vector3.new(0.24, 0.16, 0.24), Color3.fromRGB(148, 102, 58), Enum.Material.Wood)
	cork.Parent = tool
	weldTo(neck, cork, CFrame.new(0, 0.18, 0))

	return tool
end

local function rollCritDamage(player: Player, baseDamage: number): (number, string)
	local stats = StatEquipmentService.GetStats(player)
	local chance = stats.critChance
	if chance >= 1.0 then
		if critRng:NextNumber() <= (chance - 1.0) then
			return math.max(1, math.floor(baseDamage * stats.critDamage * 1.3 + 0.5)), "SuperCrit"
		end
		return math.max(1, math.floor(baseDamage * stats.critDamage + 0.5)), "Crit"
	elseif chance > 0 and critRng:NextNumber() <= chance then
		return math.max(1, math.floor(baseDamage * stats.critDamage + 0.5)), "Crit"
	end
	return math.max(1, math.floor(baseDamage + 0.5)), "Normal"
end

local function collectCombatTargets(): { Model }
	local out: { Model } = {}
	for _, folderName in { EnemyConfig.FolderName, "TrainingDummies" } do
		local f = workspace:FindFirstChild(folderName)
		if f then
			for _, m in f:GetChildren() do
				if m:IsA("Model") then
					table.insert(out, m)
				end
			end
		end
	end
	return out
end

local function findWeaponById(player: Player, weaponId: string): Tool?
	local char = player.Character
	if char then
		for _, child in char:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("WeaponId") == weaponId then
				return child
			end
		end
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then
		for _, child in bp:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("WeaponId") == weaponId then
				return child
			end
		end
	end
	return nil
end

local function getEquippedWeaponId(player: Player): string
	local char = player.Character
	if not char then
		return ""
	end
	for _, child in char:GetChildren() do
		if child:IsA("Tool") then
			local wid = child:GetAttribute("WeaponId")
			if typeof(wid) == "string" and wid ~= "" then
				return wid
			end
		end
	end
	return ""
end

local function findCastOrigin(character: Model, root: BasePart, dir: Vector3): Vector3
	local chestY = root.Position.Y + 0.65
	for _, child in character:GetChildren() do
		if child:IsA("Tool") then
			local tip = child:FindFirstChild("BladeTip", true)
			if tip and tip:IsA("Attachment") then
				local p = tip.WorldPosition
				return Vector3.new(p.X, math.clamp(p.Y, chestY - 0.5, chestY + 0.6), p.Z) + dir * 0.6
			end
		end
	end
	return Vector3.new(root.Position.X, chestY, root.Position.Z) + dir * 2.2
end

local function recomputeWalkSpeed(player: Player, character: Model?, hum: Humanoid?)
	if hum and hum.Health > 0 then
		PlayerSpeed.Apply(player, character or player.Character, hum)
	end
end

local function clearBlock(player: Player, character: Model?, hum: Humanoid?)
	player:SetAttribute(CombatConfig.AttrBlocking, false)
	player:SetAttribute(CombatConfig.AttrParryUntil, 0)
	if character then
		character:SetAttribute(CombatConfig.AttrBlocking, false)
		character:SetAttribute(CombatConfig.AttrParryUntil, 0)
	end
	recomputeWalkSpeed(player, character, hum)
end

local function applySwingSlow(player: Player, character: Model, hum: Humanoid, duration: number)
	local serverNow = workspace:GetServerTimeNow()
	local slowUntil = serverNow + math.max(0.08, duration)
	local prev = (character:GetAttribute(CombatConfig.AttrSwingSlowUntil) :: number?) or 0
	if slowUntil > prev then
		player:SetAttribute(CombatConfig.AttrSwingSlowUntil, slowUntil)
		character:SetAttribute(CombatConfig.AttrSwingSlowUntil, slowUntil)
	end
	recomputeWalkSpeed(player, character, hum)
	task.delay(duration + 0.03, function()
		if player.Parent and character.Parent and hum.Health > 0 then
			recomputeWalkSpeed(player, character, hum)
		end
	end)
end

local function grantLungeBudget(player: Player, state: PlayerCombatState, bonus: number, duration: number)
	state.dashBudgetToken += 1
	local tok = state.dashBudgetToken
	local cur = (player:GetAttribute("DashBudget") :: number?) or 0
	player:SetAttribute("DashBudget", math.max(cur, bonus))
	task.delay(duration, function()
		if state.dashBudgetToken == tok and player.Parent then
			player:SetAttribute("DashBudget", 0)
		end
	end)
end

local function broadcastCombatClip(character: Model, state: PlayerCombatState, clipName: string)
	local attrSeq = (character:GetAttribute(CombatConfig.AttrCombatSeq) :: number?) or 0
	state.combatSeq = math.max(state.combatSeq, attrSeq) + 1
	character:SetAttribute(CombatConfig.AttrCombatClip, clipName)
	character:SetAttribute(CombatConfig.AttrCombatSeq, state.combatSeq)
end

local function isEnemyInHitbox(
	originCF: CFrame,
	targetPos: Vector3,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	bodyRadius: number
): boolean
	local offset = targetPos - originCF.Position
	if math.abs(offset.Y) > heightTol then
		return false
	end
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local dist = flat.Magnitude
	if dist > reach + bodyRadius then
		return false
	end
	if dist < bodyRadius or halfAngleDeg >= 180 then
		return true
	end
	local look = Vector3.new(originCF.LookVector.X, 0, originCF.LookVector.Z)
	if look.Magnitude < 1e-4 then
		return true
	end
	local cosA = look.Unit:Dot(flat / dist)
	local extra = math.deg(math.asin(math.clamp(bodyRadius / dist, 0, 1)))
	return cosA >= math.cos(math.rad(halfAngleDeg + extra))
end

local function extractFlatDir(payload: unknown, fallback: Vector3): Vector3
	if typeof(payload) == "Vector3" then
		local x, z = payload.X, payload.Z
		if x == x and z == z and math.abs(x) < 1e6 and math.abs(z) < 1e6 then
			local flat = Vector3.new(x, 0, z)
			if flat.Magnitude > 1e-4 then
				return flat.Unit
			end
		end
	end
	local fb = Vector3.new(fallback.X, 0, fallback.Z)
	return if fb.Magnitude > 1e-4 then fb.Unit else Vector3.new(0, 0, -1)
end

-- Extract safe 3D spell direction (clamped pitch so spells can aim cleanly at targets without NaN/sky bugs)
local function extractSpellDir(payload: unknown, fallback: Vector3): Vector3
	if typeof(payload) == "Vector3" then
		local x, y, z = payload.X, payload.Y, payload.Z
		if x == x and y == y and z == z and math.abs(x) < 1e6 and math.abs(y) < 1e6 and math.abs(z) < 1e6 then
			local raw = Vector3.new(x, y, z)
			if raw.Magnitude > 1e-4 then
				local unit = raw.Unit
				local clampedY = math.clamp(unit.Y, -0.55, 0.55)
				local horiz = Vector3.new(unit.X, 0, unit.Z)
				if horiz.Magnitude > 1e-4 then
					return (horiz.Unit * math.sqrt(math.max(0.01, 1 - clampedY * clampedY)) + Vector3.new(0, clampedY, 0)).Unit
				end
			end
		end
	end
	return extractFlatDir(nil, fallback)
end

local function distPointToSegment(pt: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local lenSq = ab:Dot(ab)
	if lenSq < 1e-6 then
		return (pt - a).Magnitude
	end
	local t = math.clamp((pt - a):Dot(ab) / lenSq, 0, 1)
	return (pt - (a + ab * t)).Magnitude
end

local function detonateHeavyOrb(proj: ActiveProjectile, pos: Vector3)
	local heavyDef = CombatConfig.MagicBranchHeavy
	local stats = StatEquipmentService.GetStats(proj.owner)
	for _, enemy in collectCombatTargets() do
		local eHum = enemy:FindFirstChildOfClass("Humanoid")
		local eHrp = enemy:FindFirstChild("HumanoidRootPart")
		if eHum and eHum.Health > 0 and eHrp and eHrp:IsA("BasePart") then
			local diff = eHrp.Position - pos
			if diff.Magnitude <= heavyDef.explosionRadius + 1.8 then
				local flat = Vector3.new(diff.X, 0, diff.Z)
				local kbDir = if flat.Magnitude > 1e-4 then flat.Unit else extractFlatDir(proj.dir, Vector3.new(0, 0, -1))
				local dmg, cKind = rollCritDamage(proj.owner, heavyDef.explosionDamage * stats.magicDamageMult)
				DamageService.ApplyDamage(
					enemy,
					dmg,
					proj.ownerChar,
					kbDir,
					heavyDef.explosionKnockback,
					true,
					cKind
				)
			end
		end
	end
	projectileFX:FireAllClients("Explode", proj.id, pos, heavyDef.explosionRadius)
end

local function stepProjectiles(dt: number, now: number)
	local enemiesFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
	local i = 1
	while i <= #activeProjectiles do
		local proj = activeProjectiles[i]
		local remove = false

		local moveSpeed = proj.speed
		if proj.kind == "HeavyOrb" and proj.fuseEndAt then
			moveSpeed *= 0.25 -- slow down dramatically during final pre-explosion swell
		end

		local stepVec = proj.dir * (moveSpeed * dt)
		local nextPos = proj.pos + stepVec
		local stepDist = stepVec.Magnitude

		-- Environment wall/ground check (ignore caster & enemies)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		local filter: { Instance } = { proj.ownerChar }
		if enemiesFolder then
			table.insert(filter, enemiesFolder)
		end
		local dummiesFolder = workspace:FindFirstChild("TrainingDummies")
		if dummiesFolder then
			table.insert(filter, dummiesFolder)
		end
		rp.FilterDescendantsInstances = filter

		local wallHit = if stepDist > 1e-4 then workspace:Raycast(proj.pos, stepVec, rp) else nil
		if wallHit and wallHit.Instance and wallHit.Instance.CanCollide then
			nextPos = wallHit.Position
			if proj.kind == "HeavyOrb" then
				detonateHeavyOrb(proj, nextPos)
			else
				projectileFX:FireAllClients("End", proj.id, nextPos, "Wall")
			end
			remove = true
		end

		if not remove then
			local targets = collectCombatTargets()
			local stats = StatEquipmentService.GetStats(proj.owner)
			if proj.kind == "SmallOrb" then
				local hitEnemy: Model? = nil
				local hitPos = nextPos
				for _, enemy in targets do
					local eHum = enemy:FindFirstChildOfClass("Humanoid")
					local eHrp = enemy:FindFirstChild("HumanoidRootPart")
					if eHum and eHum.Health > 0 and eHrp and eHrp:IsA("BasePart") then
						local d = distPointToSegment(eHrp.Position, proj.pos, nextPos)
						if d <= proj.hitRadius + 1.6 then
							hitEnemy = enemy
							hitPos = eHrp.Position
							break
						end
					end
				end
				if hitEnemy then
					local flatDir = extractFlatDir(proj.dir, Vector3.new(0, 0, -1))
					local dmg, cKind = rollCritDamage(proj.owner, proj.damage * stats.magicDamageMult)
					DamageService.ApplyDamage(hitEnemy, dmg, proj.ownerChar, flatDir, proj.knockback, false, cKind, false)
					projectileFX:FireAllClients("End", proj.id, hitPos, "Hit")
					remove = true
				end
			else
				local heavyDef = CombatConfig.MagicBranchHeavy
				local flatDir = extractFlatDir(proj.dir, Vector3.new(0, 0, -1))
				for _, enemy in targets do
					local eHum = enemy:FindFirstChildOfClass("Humanoid")
					local eHrp = enemy:FindFirstChild("HumanoidRootPart")
					if eHum and eHum.Health > 0 and eHrp and eHrp:IsA("BasePart") then
						local d = distPointToSegment(eHrp.Position, proj.pos, nextPos)
						if d <= proj.hitRadius + 1.8 then
							local lastT = proj.lastHitByEnemy[enemy] or -math.huge
							if (now - lastT) >= heavyDef.tickInterval then
								proj.lastHitByEnemy[enemy] = now
								proj.totalPushHits += 1
								local dmg, cKind = rollCritDamage(proj.owner, heavyDef.pushDamage * stats.magicDamageMult)
								DamageService.ApplyDamage(
									enemy,
									dmg,
									proj.ownerChar,
									flatDir,
									heavyDef.pushKnockback,
									false,
									cKind
								)
								projectileFX:FireAllClients("PushHit", proj.id, eHrp.Position)
								if proj.totalPushHits >= heavyDef.maxPushHits and proj.fuseEndAt == nil then
									proj.fuseEndAt = now + 0.35
								end
							end
						end
					end
				end
			end
		end

		if not remove then
			proj.pos = nextPos
			proj.traveled += stepDist
			proj.elapsed += dt
			if proj.kind == "SmallOrb" then
				if proj.traveled >= proj.maxRange then
					projectileFX:FireAllClients("End", proj.id, proj.pos, "Expire")
					remove = true
				end
			else
				local fuseDone = proj.fuseEndAt ~= nil and now >= (proj.fuseEndAt :: number)
				if fuseDone or proj.elapsed >= proj.duration or proj.traveled >= proj.maxRange then
					detonateHeavyOrb(proj, proj.pos)
					remove = true
				end
			end
		end

		if remove then
			table.remove(activeProjectiles, i)
		else
			i += 1
		end
	end
end

local function executeServerHitbox(
	player: Player,
	character: Model,
	root: BasePart,
	hum: Humanoid,
	state: PlayerCombatState,
	token: number,
	expectedWeaponId: string,
	dir: Vector3,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	damage: number,
	knockback: number,
	isHeavy: boolean,
	allowHitstun: boolean
)
	if state.attackToken ~= token or not player.Parent or not character.Parent or hum.Health <= 0 then
		return
	end
	if getEquippedWeaponId(player) ~= expectedWeaponId then
		return
	end
	local stats = StatEquipmentService.GetStats(player)
	local originCF = CFrame.lookAt(root.Position, root.Position + dir)
	for _, enemy in collectCombatTargets() do
		local eHum = enemy:FindFirstChildOfClass("Humanoid")
		local eHrp = enemy:FindFirstChild("HumanoidRootPart")
		if eHum and eHum.Health > 0 and eHrp and eHrp:IsA("BasePart") then
			if isEnemyInHitbox(originCF, eHrp.Position, reach, halfAngleDeg, heightTol, 1.8) then
				local kbDir = dir
				if halfAngleDeg >= 180 then
					local radial = Vector3.new(eHrp.Position.X - root.Position.X, 0, eHrp.Position.Z - root.Position.Z)
					if radial.Magnitude > 1e-4 then
						kbDir = radial.Unit
					end
				end
				local finalDmg, cKind = rollCritDamage(player, damage * stats.meleeDamageMult)
				DamageService.ApplyDamage(enemy, finalDmg, character, kbDir, knockback, isHeavy, cKind, allowHitstun)
			end
		end
	end
	for _, hook in meleeHitHooks do
		hook(player, character, originCF, dir, reach, halfAngleDeg, heightTol, damage)
	end
end

local function bindToolEvents(player: Player, character: Model, hum: Humanoid, state: PlayerCombatState, tool: Tool, weaponId: string)
	tool.Equipped:Connect(function()
		state.attackToken += 1
		player:SetAttribute(CombatConfig.AttrEquippedWeapon, weaponId)
		character:SetAttribute(CombatConfig.AttrEquippedWeapon, weaponId)
		recomputeWalkSpeed(player, character, hum)
	end)
	tool.Unequipped:Connect(function()
		state.attackToken += 1
		if getEquippedWeaponId(player) == "" then
			player:SetAttribute(CombatConfig.AttrEquippedWeapon, "")
			character:SetAttribute(CombatConfig.AttrEquippedWeapon, "")
		end
		clearBlock(player, character, hum)
	end)
end

local function buildWeaponById(weaponId: string, slotIndex: number): Tool
	if weaponId == CombatConfig.MagicBranchId then
		local branch = buildMagicBranchTool()
		branch:SetAttribute("HotbarSlot", slotIndex)
		return branch
	elseif weaponId == CombatConfig.HealthPotionId then
		return buildHealthPotionTool(slotIndex)
	end
	return buildMeleeTool(weaponId, slotIndex)
end

local function syncSlotsToPlayer(player: Player, state: PlayerCombatState)
	for i = 1, CombatConfig.HotbarSlotCount do
		player:SetAttribute("SlotWeapon" .. tostring(i), state.ownedSlots[i] or "")
	end
	inventorySync:FireClient(player, state.ownedSlots)
end

function CombatService.HasWeapon(player: Player, weaponId: string): boolean
	local state = playerStates[player]
	if not state then
		return false
	end
	return table.find(state.ownedSlots, weaponId) ~= nil
end

function CombatService.GrantWeapon(player: Player, weaponId: string): (boolean, number?)
	if not WeaponCatalog.Get(weaponId) then
		return false, nil
	end
	local state = getState(player)
	if table.find(state.ownedSlots, weaponId) then
		return false, nil
	end
	if #state.ownedSlots >= CombatConfig.HotbarSlotCount then
		return false, nil
	end
	table.insert(state.ownedSlots, weaponId)
	local slotIdx = #state.ownedSlots
	local saveSlot = PlayerDataService.GetActiveSlot(player)
	if saveSlot and not table.find(saveSlot.ownedWeapons, weaponId) then
		table.insert(saveSlot.ownedWeapons, weaponId)
		PlayerDataService.MarkDirty(player)
	end

	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local bp = player:FindFirstChildOfClass("Backpack")
	if char and hum and bp then
		local existing = findWeaponById(player, weaponId)
		if existing then
			existing:Destroy()
		end
		local tool = buildWeaponById(weaponId, slotIdx)
		bindToolEvents(player, char, hum, state, tool, weaponId)
		tool.Parent = bp
	end
	syncSlotsToPlayer(player, state)
	return true, slotIdx
end

local function grantAndBindStarterWeapons(player: Player, character: Model)
	local state = getState(player)
	state.comboStep = 0
	state.attackToken += 1
	state.comboCooldownUntil = 0
	state.heavyCooldownUntil = 0
	state.branchNextM1At = 0
	state.branchCastIndex = 0
	state.branchHeavyCooldownUntil = 0
	state.attackLockUntil = 0
	state.lastAerialAt = -math.huge
	state.aerialUsedInAir = false
	state.parryCooldownUntil = 0
	state.guardBrokenUntil = 0
	state.hitstunUntil = 0
	state.hitstunChainCount = 0
	state.lastHitstunAt = -math.huge
	state.hitstunImmuneUntil = 0
	state.maxMana = (player:GetAttribute("MaxMana") :: number?) or CombatConfig.DefaultMaxMana
	state.mana = state.maxMana
	state.lastManaSpendAt = -math.huge

	player:SetAttribute(CombatConfig.AttrEquippedWeapon, "")
	player:SetAttribute(CombatConfig.AttrBlocking, false)
	player:SetAttribute(CombatConfig.AttrParryUntil, 0)
	player:SetAttribute(CombatConfig.AttrGuardBrokenUntil, 0)
	player:SetAttribute(CombatConfig.AttrHitstunUntil, 0)
	player:SetAttribute(CombatConfig.AttrSwingSlowUntil, 0)
	player:SetAttribute(CombatConfig.AttrComboCooldownUntil, 0)
	player:SetAttribute(CombatConfig.AttrHeavyCooldownUntil, 0)
	player:SetAttribute(CombatConfig.AttrBranchHeavyCooldownUntil, 0)
	character:SetAttribute(CombatConfig.AttrEquippedWeapon, "")
	character:SetAttribute(CombatConfig.AttrBlocking, false)
	character:SetAttribute(CombatConfig.AttrParryUntil, 0)
	character:SetAttribute(CombatConfig.AttrGuardBrokenUntil, 0)
	character:SetAttribute(CombatConfig.AttrHitstunUntil, 0)
	character:SetAttribute(CombatConfig.AttrSwingSlowUntil, 0)
	syncManaAttrs(player, state, true)

	local hum = character:WaitForChild("Humanoid", 10)
	if not (hum and hum:IsA("Humanoid")) then
		return
	end
	recomputeWalkSpeed(player, character, hum)
	local bp = player:WaitForChild("Backpack", 10)
	if not bp then
		return
	end

	-- Remove existing weapon tools cleanly before creating fresh copies for all owned slots
	for _, wid in state.ownedSlots do
		local existing = findWeaponById(player, wid)
		if existing then
			existing:Destroy()
		end
	end

	local firstTool: Tool? = nil
	for slotIdx, wid in state.ownedSlots do
		local tool = buildWeaponById(wid, slotIdx)
		bindToolEvents(player, character, hum, state, tool, wid)
		tool.Parent = bp
		if slotIdx == 1 then
			firstTool = tool
		end
	end
	syncSlotsToPlayer(player, state)

	-- Auto-equip Slot 1 Old Sword on spawn
	task.defer(function()
		if firstTool and player.Parent and character.Parent and hum.Health > 0 and firstTool.Parent == bp then
			hum:EquipTool(firstTool)
		end
	end)

	character:GetAttributeChangedSignal(CombatConfig.AttrGuardBrokenUntil):Connect(function()
		local gb = (character:GetAttribute(CombatConfig.AttrGuardBrokenUntil) :: number?) or 0
		local remain = gb - workspace:GetServerTimeNow()
		if remain > 0 then
			state.guardBrokenUntil = os.clock() + remain
			recomputeWalkSpeed(player, character, hum)
			task.delay(remain + 0.03, function()
				if player.Parent and character.Parent and hum.Health > 0 then
					recomputeWalkSpeed(player, character, hum)
				end
			end)
		else
			recomputeWalkSpeed(player, character, hum)
		end
	end)

	hum.Died:Connect(function()
		state.attackToken += 1
		clearBlock(player, character, hum)
	end)
end

local function setupPlayer(player: Player)
	getState(player)
	player.CharacterAdded:Connect(function(character: Model)
		task.spawn(grantAndBindStarterWeapons, player, character)
	end)
	if player.Character then
		task.spawn(grantAndBindStarterWeapons, player, player.Character)
	end
end

local started = false

function CombatService.Start()
	if started then
		return
	end
	started = true
	preloadIronArmRelicAsset()

	DamageService.RegisterParryResetHandler(function(player: Player)
		local state = playerStates[player]
		if state then
			state.parryCooldownUntil = 0
		end
		local character = player.Character
		local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
		clearBlock(player, character, hum)
	end)

	-- Brief player hitstun on unblocked hits (cancels in-flight attacks, with anti-stunlock poise grace)
	DamageService.RegisterPlayerHitHandler(function(player: Player, _sourceModel: Model?, isHeavy: boolean?, allowHitstun: boolean?)
		if allowHitstun == false then
			return
		end
		local state = playerStates[player]
		local character = player.Character
		local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if not (state and character and hum) or hum.Health <= 0 then
			return
		end
		local now = os.clock()
		if now < state.guardBrokenUntil or now < state.hitstunImmuneUntil then
			return
		end

		if (now - state.lastHitstunAt) > CombatConfig.PlayerHitstunChainWindow then
			state.hitstunChainCount = 0
		end
		state.hitstunChainCount += 1
		state.lastHitstunAt = now
		if state.hitstunChainCount >= CombatConfig.PlayerHitstunChainMax then
			state.hitstunChainCount = 0
			state.hitstunImmuneUntil = now + CombatConfig.PlayerHitstunImmuneDuration
		end

		local dur = if isHeavy == true then CombatConfig.PlayerHeavyHitstunDuration else CombatConfig.PlayerHitstunDuration
		local newHitstunUntil = math.max(state.hitstunUntil, now + dur)
		state.hitstunUntil = newHitstunUntil
		state.attackLockUntil = math.max(state.attackLockUntil, newHitstunUntil)
		state.attackToken += 1
		state.comboStep = 0
		clearBlock(player, character, hum)

		local remain = math.max(0, newHitstunUntil - now)
		local serverUntil = workspace:GetServerTimeNow() + remain
		player:SetAttribute(CombatConfig.AttrHitstunUntil, serverUntil)
		character:SetAttribute(CombatConfig.AttrHitstunUntil, serverUntil)
		recomputeWalkSpeed(player, character, hum)
		task.delay(remain + 0.03, function()
			if player.Parent and character.Parent and hum.Health > 0 then
				recomputeWalkSpeed(player, character, hum)
			end
		end)
	end)

	PlayerDataService.RegisterSlotActivated(function(player: Player, saveSlot: PlayerDataService.SaveSlotData)
		local st = getState(player)
		st.ownedSlots = table.clone(saveSlot.ownedWeapons)
		local stats = StatEquipmentService.GetStats(player)
		st.maxMana = stats.maxMana
		st.mana = stats.maxMana
		syncManaAttrs(player, st, true)
		if player.Character then
			task.spawn(grantAndBindStarterWeapons, player, player.Character)
		else
			syncSlotsToPlayer(player, st)
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	for _, p in Players:GetPlayers() do
		setupPlayer(p)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		playerStates[player] = nil
	end)

	-- Server Heartbeat: aerial ground reset, passive Mana regeneration, and authoritative projectile simulation
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()

		for player, state in playerStates do
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if hum and hum.Health > 0 then
				local liveMaxM = StatEquipmentService.GetStats(player).maxMana
				if liveMaxM ~= state.maxMana then
					state.maxMana = liveMaxM
					state.mana = math.min(state.mana, liveMaxM)
					syncManaAttrs(player, state, true)
				end
				if state.aerialUsedInAir and hum.FloorMaterial ~= Enum.Material.Air then
					state.aerialUsedInAir = false
				end
				if state.mana < state.maxMana and (now - state.lastManaSpendAt) >= CombatConfig.ManaRegenDelay then
					state.mana = math.min(state.maxMana, state.mana + CombatConfig.ManaRegenPerSecond * dt)
					syncManaAttrs(player, state, state.mana >= state.maxMana)
				end
			end
		end

		if #activeProjectiles > 0 then
			stepProjectiles(dt, now)
		end
	end)

	combatAction.OnServerEvent:Connect(function(player: Player, action: unknown, payload: unknown, ...: unknown)
		local now = os.clock()
		local state = getState(player)

		-- 1. Shape, type & allowlist checks first so BlockEnd ALWAYS releases blocking even under rapid F spam!
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		if #action > 20 or not ALLOWED_ACTIONS[action] then
			return
		end

		local character = player.Character
		local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if hum then hum.RootPart else nil
		if action == "BlockEnd" then
			if payload ~= nil then
				return
			end
			clearBlock(player, character, hum)
			return
		end

		-- 2. Rate limit for all other combat intents
		if isRateLimited(state, now) then
			return
		end

		-- 3. Context checks
		if not (character and hum and root) or hum.Health <= 0 then
			return
		end
		if hum.RigType ~= Enum.HumanoidRigType.R6 then
			return
		end
		if player:GetAttribute(MovementConfig.AttrLocked) == true or character:GetAttribute(MovementConfig.AttrLocked) == true then
			return
		end

		-- 4. Equip any Hotbar Slot (1..HotbarSlotCount)
		if action == "ToggleSlot" then
			if typeof(payload) ~= "number" or payload ~= math.floor(payload) or payload < 1 or payload > CombatConfig.HotbarSlotCount then
				return
			end
			local targetId = state.ownedSlots[payload]
			if not targetId or targetId == "" then
				return
			end
			local targetTool = findWeaponById(player, targetId)
			if not targetTool then
				return
			end
			if targetTool.Parent == character then
				hum:UnequipTools()
			else
				hum:EquipTool(targetTool)
			end
			return
		end

		local isClimbing = character:GetAttribute(MovementConfig.AttrWallClimbing) == true
		local isDiving = character:GetAttribute(MovementConfig.AttrDiving) == true

		-- Pilgrammed F Parry / Block works WITH ANY WEAPON OR COMPLETELY UNARMED!
		if action == "BlockStart" then
			if payload ~= nil then
				return
			end
			if isClimbing or isDiving or now < state.guardBrokenUntil or now < state.hitstunUntil then
				return
			end
			if now < state.attackLockUntil - 0.14 then
				return
			end

			local serverNow = workspace:GetServerTimeNow()
			player:SetAttribute(CombatConfig.AttrBlocking, true)
			character:SetAttribute(CombatConfig.AttrBlocking, true)
			recomputeWalkSpeed(player, character, hum)

			if now >= state.parryCooldownUntil then
				local parryUntil = serverNow + CombatConfig.ParryWindow
				player:SetAttribute(CombatConfig.AttrParryUntil, parryUntil)
				character:SetAttribute(CombatConfig.AttrParryUntil, parryUntil)
				state.parryCooldownUntil = now + CombatConfig.ParryCooldown
			else
				player:SetAttribute(CombatConfig.AttrParryUntil, 0)
				character:SetAttribute(CombatConfig.AttrParryUntil, 0)
			end
			return
		end

		local equippedId = getEquippedWeaponId(player)
		if equippedId == "" then
			return
		end

		if isClimbing or isDiving or now < state.guardBrokenUntil or now < state.hitstunUntil then
			return
		end
		if character:GetAttribute(CombatConfig.AttrBlocking) == true then
			clearBlock(player, character, hum)
		end

		local serverNow = workspace:GetServerTimeNow()

		local weaponSpec = WeaponCatalog.Get(equippedId)
		local pStats = StatEquipmentService.GetStats(player)

		-- ==================== HEALTH POTION CONSUMABLE ====================
		if action == "UsePotion" then
			if equippedId ~= CombatConfig.HealthPotionId then
				return
			end
			if now < state.potionCooldownUntil then
				return
			end
			local saveSlot = PlayerDataService.GetActiveSlot(player)
			if not saveSlot or saveSlot.potions <= 0 then
				rewardNotify:FireClient(player, "Quest", { text = "No Health Potions left! Buy more at the Blacksmith." })
				return
			end
			if hum.Health >= hum.MaxHealth then
				rewardNotify:FireClient(player, "Quest", { text = "Health is already full!" })
				return
			end
			saveSlot.potions -= 1
			state.potionCooldownUntil = now + CombatConfig.HealthPotionCooldown
			hum.Health = math.min(hum.MaxHealth, hum.Health + CombatConfig.HealthPotionHeal)
			player:SetAttribute("Potions", saveSlot.potions)
			broadcastCombatClip(character, state, "Consume_Drink")
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			rewardNotify:FireClient(player, "Quest", { text = "+" .. tostring(CombatConfig.HealthPotionHeal) .. " HP restored!" })
			return
		end

		-- ==================== IRON ARM RELIC GROUND-SLAM SUMMON ABILITY ====================
		local function tryIronArmSummon(showLowManaPopup: boolean): boolean
			if now < state.heavyCooldownUntil - CombatConfig.ServerPacingTolerance then
				return false
			end
			if now < state.attackLockUntil - 0.12 then
				return false
			end
			local cost = PlayerMinionService.ManaCost
			if state.mana < cost then
				if showLowManaPopup then
					combatFeedback:FireClient(player, "LowMana", character, nil, cost)
				end
				return false
			end
			state.mana = math.max(0, state.mana - cost)
			state.lastManaSpendAt = now
			syncManaAttrs(player, state, true)

			state.comboStep = 0
			state.heavyCooldownUntil = now + PlayerMinionService.Cooldown
			state.attackLockUntil = now + 0.56
			applySwingSlow(player, character, hum, 0.56)
			player:SetAttribute(CombatConfig.AttrHeavyCooldownUntil, serverNow + PlayerMinionService.Cooldown)

			broadcastCombatClip(character, state, "Sword_Combo3")
			state.attackToken += 1
			local token = state.attackToken
			task.delay(0.22, function()
				if state.attackToken ~= token or not player.Parent or not character.Parent or hum.Health <= 0 then
					return
				end
				local ok, variantName = PlayerMinionService.SummonForPlayer(player, character, root)
				if ok and variantName then
					rewardNotify:FireClient(player, "Quest", { text = string.format("Summoned %s!", variantName) })
				end
			end)
			return true
		end

		-- ==================== MELEE WEAPON ACTIONS (OldSword, IronSword, CopperSword, OldGreatsword, IronArmRelic) ====================
		if action == "M1" then
			if not weaponSpec or weaponSpec.kind ~= "Melee" then
				return
			end
			-- Iron Arm Relic: clicking triggers Ground-Slam Minion Summon when ready & below cap, otherwise throws heavy Iron Fist punches!
			if equippedId == "IronArmRelic"
				and PlayerMinionService.GetActiveCount(player) < PlayerMinionService.MaxPerPlayer
				and tryIronArmSummon(false)
			then
				return
			end
			if now < state.nextSwingAt - CombatConfig.ServerPacingTolerance then
				return
			end
			if now < state.comboCooldownUntil - CombatConfig.ServerPacingTolerance then
				return
			end

			if now - state.lastSwingAt > CombatConfig.ComboWindow then
				state.comboStep = 0
			end
			state.comboStep = (state.comboStep % #CombatConfig.ComboSteps) + 1
			local stepDef = CombatConfig.ComboSteps[state.comboStep]
			local spd = math.clamp(weaponSpec.speedMult * (1 + pStats.swingSpeedBonus), 0.55, 2.0)
			local hitT = stepDef.hitTime / spd
			local durT = stepDef.duration / spd
			local minGapT = stepDef.minGap / spd

			state.lastSwingAt = now
			state.nextSwingAt = now + minGapT
			local swingDur = durT * 0.78
			state.attackLockUntil = now + swingDur
			applySwingSlow(player, character, hum, swingDur)

			if state.comboStep == #CombatConfig.ComboSteps then
				local cdLen = durT * 0.50 + CombatConfig.PostComboCooldown / math.max(0.85, spd)
				state.comboCooldownUntil = now + cdLen
				state.comboStep = 0
				player:SetAttribute(CombatConfig.AttrComboCooldownUntil, serverNow + cdLen)
			end

			local aimDir = extractFlatDir(payload, root.CFrame.LookVector)
			grantLungeBudget(player, state, stepDef.lungeSpeed + 6, 0.35)
			broadcastCombatClip(character, state, stepDef.clipName)

			local dmg = math.max(1, math.floor(stepDef.damage * weaponSpec.damageMult + 0.5))
			local reach = stepDef.reach * weaponSpec.reachMult
			local kb = stepDef.knockback * weaponSpec.knockbackMult
			local isLastHit = (stepDef.step == #CombatConfig.ComboSteps)
			-- Brief hitstun ONLY on combo finisher (Last Hit) and Heavy Attack (R), never on M1 step 1/2!
			local allowHitstun = isLastHit

			state.attackToken += 1
			local token = state.attackToken
			task.delay(hitT, function()
				executeServerHitbox(
					player,
					character,
					root,
					hum,
					state,
					token,
					equippedId,
					aimDir,
					reach,
					stepDef.halfAngleDeg,
					stepDef.heightTol,
					dmg,
					kb,
					false,
					allowHitstun
				)
			end)
		elseif action == "AerialM1" then
			if not weaponSpec or weaponSpec.kind ~= "Melee" then
				return
			end
			local airDef = CombatConfig.Aerial
			local spd = math.clamp(weaponSpec.speedMult * (1 + pStats.swingSpeedBonus), 0.55, 2.0)
			if state.aerialUsedInAir then
				return
			end
			if now < state.lastAerialAt + (airDef.cooldown / spd) - CombatConfig.ServerPacingTolerance then
				return
			end
			if now < state.attackLockUntil - 0.14 then
				return
			end

			state.aerialUsedInAir = true
			state.lastAerialAt = now
			state.comboStep = 0
			state.attackLockUntil = now + (airDef.duration / spd) * 0.72

			local aimDir = extractFlatDir(payload, root.CFrame.LookVector)
			grantLungeBudget(player, state, airDef.forwardBoost + 8, 0.35)
			broadcastCombatClip(character, state, airDef.clipName)

			local dmg = math.max(1, math.floor(airDef.damage * weaponSpec.damageMult + 0.5))
			local reach = airDef.reach * weaponSpec.reachMult
			local kb = airDef.knockback * weaponSpec.knockbackMult
			local allowHitstun = false

			state.attackToken += 1
			local token = state.attackToken
			task.delay(airDef.hitTime / spd, function()
				executeServerHitbox(
					player,
					character,
					root,
					hum,
					state,
					token,
					equippedId,
					aimDir,
					reach,
					airDef.halfAngleDeg,
					airDef.heightTol,
					dmg,
					kb,
					false,
					allowHitstun
				)
			end)
		elseif action == "HeavySpin" then
			if not weaponSpec or weaponSpec.kind ~= "Melee" then
				return
			end
			-- Iron Arm Relic [R]: ALWAYS triggers floor-material Ground-Slam Minion Summon (with Mana + Cooldown check)!
			if equippedId == "IronArmRelic" then
				tryIronArmSummon(true)
				return
			end
			local heavyDef = CombatConfig.HeavySpin
			local spd = math.clamp(weaponSpec.speedMult * (1 + pStats.swingSpeedBonus), 0.55, 2.0)
			if now < state.heavyCooldownUntil - CombatConfig.ServerPacingTolerance then
				return
			end
			if now < state.attackLockUntil - 0.12 then
				return
			end

			state.comboStep = 0
			state.heavyCooldownUntil = now + heavyDef.cooldown
			local heavySwingDur = (heavyDef.duration / spd) * 0.80
			state.attackLockUntil = now + heavySwingDur
			applySwingSlow(player, character, hum, heavySwingDur)
			player:SetAttribute(CombatConfig.AttrHeavyCooldownUntil, serverNow + heavyDef.cooldown)

			local aimDir = extractFlatDir(payload, root.CFrame.LookVector)
			grantLungeBudget(player, state, heavyDef.lungeSpeed + 8, 0.75)
			broadcastCombatClip(character, state, heavyDef.clipName)

			local reach = heavyDef.reach * weaponSpec.reachMult
			state.attackToken += 1
			local token = state.attackToken
			local totalTicks = #heavyDef.hitTimes
			for tickIdx = 1, totalTicks do
				local hitAt = heavyDef.hitTimes[tickIdx] / spd
				local tickDmg = math.max(1, math.floor(heavyDef.hitDamages[tickIdx] * weaponSpec.damageMult + 0.5))
				local isFinal = (tickIdx == totalTicks)
				local tickKb = (if isFinal then heavyDef.finalKnockback else heavyDef.tickKnockback) * weaponSpec.knockbackMult
				task.delay(hitAt, function()
					executeServerHitbox(
						player,
						character,
						root,
						hum,
						state,
						token,
						equippedId,
						aimDir,
						reach,
						heavyDef.halfAngleDeg,
						heavyDef.heightTol,
						tickDmg,
						tickKb,
						isFinal,
						true
					)
				end)
			end

		-- ==================== MAGIC BRANCH ACTIONS (Slot 2 — consumes Mana!) ====================
		elseif action == "MagicM1" then
			if equippedId ~= CombatConfig.MagicBranchId then
				return
			end
			local m1Def = CombatConfig.MagicBranchM1
			if now < state.branchNextM1At - CombatConfig.ServerPacingTolerance then
				return
			end
			if not trySpendMana(player, state, m1Def.manaCost, now) then
				return
			end

			state.branchNextM1At = now + m1Def.cooldown
			local magicSwingDur = m1Def.cooldown * 0.65
			state.attackLockUntil = now + magicSwingDur
			applySwingSlow(player, character, hum, magicSwingDur)
			state.branchCastIndex = (state.branchCastIndex % #m1Def.clipNames) + 1
			broadcastCombatClip(character, state, m1Def.clipNames[state.branchCastIndex])

			local spellDir = extractSpellDir(payload, root.CFrame.LookVector)
			state.attackToken += 1
			local tok = state.attackToken
			task.delay(m1Def.castDelay, function()
				if state.attackToken ~= tok or not player.Parent or not character.Parent or hum.Health <= 0 then
					return
				end
				if getEquippedWeaponId(player) ~= CombatConfig.MagicBranchId then
					return
				end
				nextProjId += 1
				local origin = findCastOrigin(character, root, spellDir)
				local proj: ActiveProjectile = {
					id = nextProjId,
					kind = "SmallOrb",
					owner = player,
					ownerChar = character,
					pos = origin,
					dir = spellDir,
					speed = m1Def.speed,
					traveled = 0,
					maxRange = m1Def.maxRange,
					elapsed = 0,
					duration = m1Def.maxRange / m1Def.speed + 0.1,
					hitRadius = m1Def.hitRadius,
					damage = m1Def.damage,
					knockback = m1Def.knockback,
					totalPushHits = 0,
					lastHitByEnemy = {},
					fuseEndAt = nil,
				}
				table.insert(activeProjectiles, proj)
				projectileFX:FireAllClients("Spawn", proj.id, "SmallOrb", origin, spellDir, m1Def.speed, m1Def.maxRange, proj.duration)
			end)
		elseif action == "MagicHeavy" then
			if equippedId ~= CombatConfig.MagicBranchId then
				return
			end
			local heavyDef = CombatConfig.MagicBranchHeavy
			if now < state.branchHeavyCooldownUntil - CombatConfig.ServerPacingTolerance then
				return
			end
			if now < state.attackLockUntil - 0.12 then
				return
			end
			if not trySpendMana(player, state, heavyDef.manaCost, now) then
				return
			end

			state.branchHeavyCooldownUntil = now + heavyDef.cooldown
			state.attackLockUntil = now + 0.45
			applySwingSlow(player, character, hum, 0.45)
			player:SetAttribute(CombatConfig.AttrBranchHeavyCooldownUntil, serverNow + heavyDef.cooldown)
			broadcastCombatClip(character, state, heavyDef.clipName)

			local spellDir = extractSpellDir(payload, root.CFrame.LookVector)
			state.attackToken += 1
			local tok = state.attackToken
			task.delay(heavyDef.castDelay, function()
				if state.attackToken ~= tok or not player.Parent or not character.Parent or hum.Health <= 0 then
					return
				end
				if getEquippedWeaponId(player) ~= CombatConfig.MagicBranchId then
					return
				end
				nextProjId += 1
				local origin = findCastOrigin(character, root, spellDir) + spellDir * 1.4
				local proj: ActiveProjectile = {
					id = nextProjId,
					kind = "HeavyOrb",
					owner = player,
					ownerChar = character,
					pos = origin,
					dir = spellDir,
					speed = heavyDef.speed,
					traveled = 0,
					maxRange = heavyDef.maxRange,
					elapsed = 0,
					duration = heavyDef.duration,
					hitRadius = heavyDef.hitRadius,
					damage = heavyDef.pushDamage,
					knockback = heavyDef.pushKnockback,
					totalPushHits = 0,
					lastHitByEnemy = {},
					fuseEndAt = nil,
				}
				table.insert(activeProjectiles, proj)
				projectileFX:FireAllClients("Spawn", proj.id, "HeavyOrb", origin, spellDir, heavyDef.speed, heavyDef.maxRange, heavyDef.duration)
			end)
		end
	end)
end

return CombatService
