--!strict
-- Client-predicted Multi-Weapon Player Combat Controller (Pilgrammed feel):
--   Slot 1 (key 1 / click): Old Sword (Hold/Tap M1 1-2-3 combo, Jump+M1 Aerial, R 720-deg Wind Spin, F Parry/Block)
--   Slot 2 (key 2 / click): Magic Branch (Hold/Tap M1 glowing blue orb [8 Mana], R large pushing exploding orb [24 Mana], F Parry/Block)
-- Mana is ONLY consumed by Magic Branch (never by Old Sword or movement!).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local KeyframePlayer = require(Shared:WaitForChild("KeyframePlayer"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))
local R6CombatClips = require(Shared:WaitForChild("R6CombatClips"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local PilgrammedHotbarHud = require(script.Parent:WaitForChild("PilgrammedHotbarHud"))
local PilgrammedVFX = require(script.Parent:WaitForChild("PilgrammedVFX"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

local LocalPlayer = Players.LocalPlayer

type CharCombatTracks = {
	SwordIdle: any,
	GreatswordIdle: any,
	SwordCarry: any,
	SwordDraw: any,
	Combo1: any,
	Combo2: any,
	Combo3: any,
	Aerial: any,
	HeavySpin: any,
	Block: any,
	ParryStart: any,
	ParrySuccess: any,
	UnarmedBlock: any,
	UnarmedParryStart: any,
	UnarmedParrySuccess: any,
	BranchIdle: any,
	BranchCarry: any,
	BranchCast1: any,
	BranchCast2: any,
	BranchHeavy: any,
	ConsumeDrink: any,
	ConsumeEat: any,
	ConsumeEatLeft: any,
}

local CombatClient = {}

local tracksByChar: { [Model]: CharCombatTracks } = {}
local activeAppleByChar: { [Model]: PilgrammedVFX.EatingAppleHandle? } = {}
local idleCarryMode: { [Model]: "Idle" | "Carry" } = {}
local airSinceByChar: { [Model]: number } = {}
local suppressedAnimators: { [Animator]: boolean } = {}
local activeSwingTrack: any? = nil
local blockingLocal = false
local blockKeyHeld = false
local m1Held = false

-- Old Sword local prediction timers
local comboStep = 0
local lastSwingAt = -math.huge
local nextSwingAt = 0
local comboCooldownEnd = 0
local comboCooldownTotal = CombatConfig.PostComboCooldown
local aerialUsedLocal = false
local aerialCooldownEnd = 0
local heavyCooldownEnd = 0

-- Magic Branch local prediction timers
local branchNextM1At = 0
local branchCastIndex = 0
local branchHeavyCooldownEnd = 0
local ironArmCooldownEnd = 0

-- Shared action locks
local attackLockEnd = 0
local swingSlowEnd = 0
local localParryReadyAt = 0
local potionCooldownEnd = 0
local bufferedM1At: number? = nil
local swingToken = 0
local lastBlockSyncAt = -math.huge

local combatAction: RemoteEvent? = nil
local hotbar: PilgrammedHotbarHud.HotbarHandle? = nil

local function isUiInputBlocked(): boolean
	return LocalPlayer:GetAttribute("ActiveSaveSlot") == nil
		or LocalPlayer:GetAttribute("MenuModalOpen") == true
end

local function getEffectiveMeleeSpeed(weaponId: string): number
	local spec = WeaponCatalog.Get(weaponId)
	local base = if spec then spec.speedMult else 1
	local bonus = (LocalPlayer:GetAttribute("StatSwingBonus") :: number?) or 0
	return math.clamp(base * (1 + bonus), 0.55, 2.2)
end

local function setCharSwordTrail(char: Model, enabled: boolean)
	for _, child in char:GetChildren() do
		if child:IsA("Tool") then
			local blade = child:FindFirstChild("SwordBlade")
			local tr = if blade then blade:FindFirstChild("SwordTrail") else nil
			if tr and tr:IsA("Trail") then
				tr.Enabled = enabled
			end
		end
	end
end

local function bindSwordTrailMarkers(char: Model, tracks: { any })
	local activeTrailOwner: any? = nil
	for _, tr in tracks do
		tr:GetMarkerReachedSignal("TrailOn"):Connect(function()
			activeTrailOwner = tr
			setCharSwordTrail(char, true)
		end)
		tr:GetMarkerReachedSignal("TrailOff"):Connect(function()
			if activeTrailOwner == tr then
				activeTrailOwner = nil
				setCharSwordTrail(char, false)
			end
		end)
		tr.Stopped:Connect(function()
			if activeTrailOwner == tr then
				activeTrailOwner = nil
				setCharSwordTrail(char, false)
			end
		end)
	end
end

-- Suppress default Roblox Animate toolnone / toolslash / toollunge tracks so they NEVER fight custom weapon idle!
local TOOL_OVERRIDE_IDS: { [string]: boolean } = {
	["182393478"] = true, -- R6 default toolnone
	["129967390"] = true, -- R6 default toolslash
	["129967478"] = true, -- R6 default toollunge
}

local function isDefaultToolHoldTrack(track: AnimationTrack): boolean
	local lowerName = string.lower(track.Name)
	if string.find(lowerName, "toolnone", 1, true)
		or string.find(lowerName, "toolslash", 1, true)
		or string.find(lowerName, "toollunge", 1, true)
	then
		return true
	end
	local anim = track.Animation
	if anim then
		local idNum = string.match(anim.AnimationId, "%d+")
		if idNum and TOOL_OVERRIDE_IDS[idNum] then
			return true
		end
	end
	return false
end

local function suppressDefaultToolAnims(char: Model, hum: Humanoid)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local function checkTrack(tr: AnimationTrack)
		if isDefaultToolHoldTrack(tr) then
			tr:AdjustWeight(0.001, 0)
			tr:Stop(0)
		end
	end
	for _, tr in animator:GetPlayingAnimationTracks() do
		checkTrack(tr)
	end
	if not suppressedAnimators[animator] then
		suppressedAnimators[animator] = true
		animator.AnimationPlayed:Connect(checkTrack)
		animator.AncestryChanged:Connect(function(_, parent)
			if not parent then
				suppressedAnimators[animator] = nil
			end
		end)
	end
	-- Also clean up any stray RightGrip weld if a Tool ever created one alongside our animated Handle Motor6D
	local rightArm = char:FindFirstChild("Right Arm")
	if rightArm then
		local hasHandleMotor = rightArm:FindFirstChild("Handle")
		if hasHandleMotor and hasHandleMotor:IsA("Motor6D") then
			local grip = rightArm:FindFirstChild("RightGrip")
			if grip and grip:IsA("JointInstance") then
				grip:Destroy()
			end
		end
	end
end

local function getOrLoadTracks(char: Model): CharCombatTracks?
	local existing = tracksByChar[char]
	if existing then
		return existing
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.RigType ~= Enum.HumanoidRigType.R6 then
		return nil
	end
	suppressDefaultToolAnims(char, hum)
	local loaded: CharCombatTracks = {
		SwordIdle = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Idle")),
		GreatswordIdle = KeyframePlayer.Load(char, R6CombatClips.Get("Greatsword_Idle")),
		SwordCarry = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Carry")),
		SwordDraw = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Draw")),
		Combo1 = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Combo1")),
		Combo2 = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Combo2")),
		Combo3 = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Combo3")),
		Aerial = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Aerial")),
		HeavySpin = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_HeavySpin")),
		Block = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_Block")),
		ParryStart = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_ParryStart")),
		ParrySuccess = KeyframePlayer.Load(char, R6CombatClips.Get("Sword_ParrySuccess")),
		UnarmedBlock = KeyframePlayer.Load(char, R6CombatClips.Get("Unarmed_Block")),
		UnarmedParryStart = KeyframePlayer.Load(char, R6CombatClips.Get("Unarmed_ParryStart")),
		UnarmedParrySuccess = KeyframePlayer.Load(char, R6CombatClips.Get("Unarmed_ParrySuccess")),
		BranchIdle = KeyframePlayer.Load(char, R6CombatClips.Get("Branch_Idle")),
		BranchCarry = KeyframePlayer.Load(char, R6CombatClips.Get("Branch_Carry")),
		BranchCast1 = KeyframePlayer.Load(char, R6CombatClips.Get("Branch_Cast1")),
		BranchCast2 = KeyframePlayer.Load(char, R6CombatClips.Get("Branch_Cast2")),
		BranchHeavy = KeyframePlayer.Load(char, R6CombatClips.Get("Branch_HeavyCast")),
		ConsumeDrink = KeyframePlayer.Load(char, R6CombatClips.Get("Consume_Drink")),
		ConsumeEat = KeyframePlayer.Load(char, R6CombatClips.Get("Consume_Eat")),
		ConsumeEatLeft = KeyframePlayer.Load(char, R6CombatClips.Get("Consume_EatLeft")),
	}
	bindSwordTrailMarkers(char, { loaded.Combo1, loaded.Combo2, loaded.Combo3, loaded.Aerial, loaded.HeavySpin })

	local function clearAppleProp()
		local h = activeAppleByChar[char]
		if h then
			h.Destroy()
			activeAppleByChar[char] = nil
		end
	end

	loaded.ConsumeDrink:GetMarkerReachedSignal("Vfx"):Connect(function(val: string)
		local isLocal = (char == LocalPlayer.Character)
		if val == "Drink_Gulp" then
			PilgrammedVFX.PlayDrinkGulp(char, isLocal)
		elseif val == "Drink_HealBurst" then
			PilgrammedVFX.PlayConsumeHealBurst(char, true, isLocal)
		end
	end)

	for _, eatTrack in { loaded.ConsumeEat, loaded.ConsumeEatLeft } do
		eatTrack:GetMarkerReachedSignal("Vfx"):Connect(function(val: string)
			local isLocal = (char == LocalPlayer.Character)
			if val == "Eat_Crunch1" then
				PilgrammedVFX.PlayAppleCrunch(char, isLocal)
				local h = activeAppleByChar[char]
				if h then
					h.SetBiteStage(1)
				end
			elseif val == "Eat_Crunch2" then
				PilgrammedVFX.PlayAppleCrunch(char, isLocal)
				local h = activeAppleByChar[char]
				if h then
					h.SetBiteStage(2)
					activeAppleByChar[char] = nil
				end
			elseif val == "Eat_HealBurst" then
				PilgrammedVFX.PlayConsumeHealBurst(char, false, isLocal)
			end
		end)
		eatTrack.Stopped:Connect(clearAppleProp)
		eatTrack.Ended:Connect(clearAppleProp)
	end

	tracksByChar[char] = loaded
	idleCarryMode[char] = "Idle"
	char.Destroying:Once(function()
		clearAppleProp()
		tracksByChar[char] = nil
		idleCarryMode[char] = nil
		airSinceByChar[char] = nil
	end)
	return loaded
end

local function getEquippedWeaponId(char: Model?): string
	if not char then
		return ""
	end
	local attr = char:GetAttribute(CombatConfig.AttrEquippedWeapon)
	if typeof(attr) == "string" and attr ~= "" then
		return attr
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

local function isDrawSword(weaponId: string): boolean
	local spec = WeaponCatalog.Get(weaponId)
	return spec ~= nil
		and spec.kind == "Melee"
		and string.find(spec.classLabel, "Sword", 1, true) ~= nil
end

local function playSwordDraw(char: Model, trs: CharCombatTracks)
	if trs.SwordDraw.IsPlaying then
		trs.SwordDraw:Stop(0)
	end
	local hidden: { [BasePart]: number } = {}
	local function setVisible(visible: boolean)
		for part, oldTransparency in hidden do
			if part.Parent then
				part.LocalTransparencyModifier = if visible then oldTransparency else 1
			end
		end
	end
	local equippedTool: Tool? = nil
	for _, child in char:GetChildren() do
		if child:IsA("Tool") then
			local weaponId = child:GetAttribute("WeaponId")
			if typeof(weaponId) == "string" and isDrawSword(weaponId) then
				equippedTool = child
				break
			end
		end
	end
	if equippedTool then
		for _, descendant in equippedTool:GetDescendants() do
			if descendant:IsA("BasePart") then
				hidden[descendant] = descendant.LocalTransparencyModifier
				descendant.LocalTransparencyModifier = 1
			end
		end
	end
	local revealConnection = trs.SwordDraw:GetMarkerReachedSignal("RevealSword"):Connect(function()
		setVisible(true)
	end)
	local endedConnection = trs.SwordDraw.Ended:Connect(function()
		setVisible(true)
		revealConnection:Disconnect()
		endedConnection:Disconnect()
	end)
	trs.SwordDraw.Looped = false
	trs.SwordDraw:Play(0.05, 1, 1)
end

local function playConsumeClipForChar(char: Model, clip: unknown): boolean
	if clip ~= "Consume_Drink" and clip ~= "Consume_Eat" then
		return false
	end
	local trs = getOrLoadTracks(char)
	if not trs then
		return false
	end
	local prevApple = activeAppleByChar[char]
	if prevApple then
		prevApple.Destroy()
		activeAppleByChar[char] = nil
	end
	if trs.ConsumeDrink.IsPlaying then
		trs.ConsumeDrink:Stop(0.05)
	end
	if trs.ConsumeEat.IsPlaying then
		trs.ConsumeEat:Stop(0.05)
	end
	if trs.ConsumeEatLeft.IsPlaying then
		trs.ConsumeEatLeft:Stop(0.05)
	end

	if clip == "Consume_Drink" then
		trs.ConsumeDrink.Looped = false
		trs.ConsumeDrink:Play(0.08, 1, 1)
		return true
	end

	-- Eating an Apple: use Left Arm if player currently holds a weapon/tool in Right Arm so it never clips the face
	local useLeft = (getEquippedWeaponId(char) ~= "")
	activeAppleByChar[char] = PilgrammedVFX.AttachEatingApple(char, useLeft, 1.35)
	local eatTrack = if useLeft then trs.ConsumeEatLeft else trs.ConsumeEat
	eatTrack.Looped = false
	eatTrack:Play(0.08, 1, 1)
	return true
end

function CombatClient.GetCooldowns(): (number, number)
	local now = os.clock()
	local char = LocalPlayer.Character
	local wid = getEquippedWeaponId(char)
	local heavyRatio = 1
	if wid == CombatConfig.MagicBranchId then
		local rem = math.max(0, branchHeavyCooldownEnd - now)
		heavyRatio = 1 - math.clamp(rem / CombatConfig.MagicBranchHeavy.cooldown, 0, 1)
	else
		local rem = math.max(0, heavyCooldownEnd - now)
		heavyRatio = 1 - math.clamp(rem / CombatConfig.HeavySpin.cooldown, 0, 1)
	end
	local parryRem = math.max(0, localParryReadyAt - now)
	local parryRatio = 1 - math.clamp(parryRem / CombatConfig.ParryCooldown, 0, 1)
	return heavyRatio, parryRatio
end

local function findEquippedWeaponGlowOrBlade(char: Model): BasePart?
	for _, child in char:GetChildren() do
		if child:IsA("Tool") then
			local p = child:FindFirstChild("SwordBlade") or child:FindFirstChild("BranchGlow")
			if p and p:IsA("BasePart") then
				return p
			end
		end
	end
	return nil
end

local function isMovementBlocked(char: Model): boolean
	return char:GetAttribute(MovementConfig.AttrWallClimbing) == true
		or char:GetAttribute(MovementConfig.AttrDiving) == true
		or char:GetAttribute(MovementConfig.AttrLocked) == true
		or LocalPlayer:GetAttribute(MovementConfig.AttrLocked) == true
end

local function isGuardBroken(char: Model): boolean
	local gb = (char:GetAttribute(CombatConfig.AttrGuardBrokenUntil) :: number?) or 0
	return workspace:GetServerTimeNow() < gb
end

local function isHitstunned(char: Model): boolean
	local hs = (char:GetAttribute(CombatConfig.AttrHitstunUntil) :: number?) or 0
	return workspace:GetServerTimeNow() < hs
end

local function getLocalMana(char: Model): number
	local m = (char:GetAttribute("Mana") :: number?) or (LocalPlayer:GetAttribute("Mana") :: number?)
	return if m ~= nil then m else CombatConfig.DefaultMaxMana
end

-- Drive rock-solid Weapon Idle (standing still) vs Carry (walking/jumping) with hysteresis & toolnone suppression
local function updateIdleCarryForChar(char: Model, hum: Humanoid, root: BasePart)
	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end
	local weaponId = getEquippedWeaponId(char)
	if weaponId ~= "" then
		suppressDefaultToolAnims(char, hum)
	end

	local shoulderCarry = weaponId == "OldGreatsword"
	local movingSpecial = char:GetAttribute(MovementConfig.AttrWallClimbing) == true
		or char:GetAttribute(MovementConfig.AttrDiving) == true
		or char:GetAttribute("LocalDiving") == true
		or char:GetAttribute("LocalRolling") == true
	local suppressStance = (movingSpecial and not shoulderCarry)
		or char:GetAttribute(MovementConfig.AttrLongIdleSitting) == true
		or char:GetAttribute(CombatConfig.AttrBlocking) == true
		or (char == LocalPlayer.Character and blockingLocal)

	local targetIdle: any? = nil
	local targetCarry: any? = nil
	if hum.Health > 0 and not suppressStance then
		if WeaponCatalog.IsMelee(weaponId) then
			targetIdle = if shoulderCarry then trs.GreatswordIdle else trs.SwordIdle
			targetCarry = trs.SwordCarry
		elseif weaponId == CombatConfig.MagicBranchId then
			targetIdle = trs.BranchIdle
			targetCarry = trs.BranchCarry
		end
	end

	local now = os.clock()
	local vel = root.AssemblyLinearVelocity
	local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local grounded = (hum.FloorMaterial ~= Enum.Material.Air)
	if grounded then
		airSinceByChar[char] = nil
	elseif not airSinceByChar[char] then
		airSinceByChar[char] = now
	end
	local airborneSustained = not grounded and (now - (airSinceByChar[char] or now)) >= 0.12

	-- Hysteresis prevents flicker between Idle & Carry on stairs/slopes/small bumps!
	local curMode: "Idle" | "Carry" = idleCarryMode[char] or "Idle"
	if curMode == "Idle" then
		if airborneSustained or flatSpeed >= 2.0 or hum.MoveDirection.Magnitude > 0.15 then
			curMode = "Carry"
		end
	else
		if grounded and flatSpeed <= 0.75 and hum.MoveDirection.Magnitude < 0.05 then
			curMode = "Idle"
		end
	end
	idleCarryMode[char] = curMode

	local wantTrack: any? = nil
	if targetIdle and targetCarry then
		wantTrack = if shoulderCarry or curMode == "Idle" then targetIdle else targetCarry
	end

	local carryRate = math.clamp(flatSpeed / MovementConfig.WalkBaseSpeed, 0.85, 1.15)
	local allIdleCarry = { trs.SwordIdle, trs.GreatswordIdle, trs.SwordCarry, trs.BranchIdle, trs.BranchCarry }
	for _, t in allIdleCarry do
		if t == wantTrack then
			local targetRate = if t == targetCarry then carryRate else 1
			if not t.IsPlaying then
				t.Looped = true
				t:Play(0.11, 1, targetRate)
			elseif t == targetCarry then
				t:AdjustSpeed(targetRate)
			end
		elseif t.IsPlaying then
			t:Stop(0.10)
		end
	end
end

-- Melee aim direction (flat XZ)
local function computeMeleeAimDir(root: BasePart): Vector3
	local cam = workspace.CurrentCamera
	local baseDir = root.CFrame.LookVector
	if cam and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		baseDir = cam.CFrame.LookVector
	end
	local flatBase = Vector3.new(baseDir.X, 0, baseDir.Z)
	flatBase = if flatBase.Magnitude > 1e-4 then flatBase.Unit else Vector3.new(0, 0, -1)

	local targetFolders: { Instance } = {}
	local enemiesFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemiesFolder then
		table.insert(targetFolders, enemiesFolder)
	end
	local dummiesFolder = workspace:FindFirstChild("TrainingDummies")
	if dummiesFolder then
		table.insert(targetFolders, dummiesFolder)
	end
	if #targetFolders > 0 then
		local bestDir: Vector3? = nil
		local bestDist = 14
		for _, folder in targetFolders do
			for _, enemy in folder:GetChildren() do
				if not enemy:IsA("Model") then
					continue
				end
				local eHum = enemy:FindFirstChildOfClass("Humanoid")
				local eHrp = enemy:FindFirstChild("HumanoidRootPart")
				if eHum and eHum.Health > 0 and eHrp and eHrp:IsA("BasePart") then
					local diff = Vector3.new(eHrp.Position.X - root.Position.X, 0, eHrp.Position.Z - root.Position.Z)
					local d = diff.Magnitude
					if d > 0.2 and d < bestDist then
						local unit = diff / d
						if unit:Dot(flatBase) > 0.25 then
							bestDist = d
							bestDir = unit
						end
					end
				end
			end
		end
		if bestDir then
			return bestDir
		end
	end
	return flatBase
end

-- Ranged Magic Branch aim direction: raycasts from cursor/crosshair to aim accurately at enemies
local function computeSpellAimDir(char: Model, root: BasePart): Vector3
	local origin = root.Position + Vector3.new(0, 0.55, 0)
	local cam = workspace.CurrentCamera
	if cam then
		local ray: Ray
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			local vp = cam.ViewportSize
			ray = cam:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
		else
			local m = UserInputService:GetMouseLocation()
			ray = cam:ViewportPointToRay(m.X, m.Y)
		end

		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { char }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 180, rp)
		local targetPos = if hit then hit.Position else (ray.Origin + ray.Direction * 90)
		local toTarget = targetPos - origin
		if toTarget.Magnitude > 1.5 then
			local unit = toTarget.Unit
			local clampedY = math.clamp(unit.Y, -0.45, 0.45)
			local horiz = Vector3.new(unit.X, 0, unit.Z)
			if horiz.Magnitude > 1e-4 then
				return (horiz.Unit * math.sqrt(math.max(0.01, 1 - clampedY * clampedY)) + Vector3.new(0, clampedY, 0)).Unit
			end
		end
	end
	local fb = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	return if fb.Magnitude > 1e-4 then fb.Unit else Vector3.new(0, 0, -1)
end

local function faceFlat(root: BasePart, dir: Vector3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude > 1e-4 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
end

function CombatClient.IsLocalBlocking(): boolean
	return blockingLocal
end

function CombatClient.IsLocalSwinging(now: number?): boolean
	return (now or os.clock()) < swingSlowEnd
end

local function stopLocalBlock(sendRemote: boolean)
	local char = LocalPlayer.Character
	local serverStillBlocking = (char ~= nil and char:GetAttribute(CombatConfig.AttrBlocking) == true)
		or (LocalPlayer:GetAttribute(CombatConfig.AttrBlocking) == true)
	if not blockingLocal and not serverStillBlocking then
		return
	end
	blockingLocal = false
	if char and char:GetAttribute("LocalBlocking") == true then
		char:SetAttribute("LocalBlocking", false)
	end
	local trs = if char then tracksByChar[char] else nil
	if trs then
		if trs.Block.IsPlaying then
			trs.Block:Stop(0.10)
		end
		if trs.UnarmedBlock.IsPlaying then
			trs.UnarmedBlock:Stop(0.10)
		end
		if trs.ParryStart.IsPlaying then
			trs.ParryStart:Stop(0.08)
		end
		if trs.UnarmedParryStart.IsPlaying then
			trs.UnarmedParryStart:Stop(0.08)
		end
	end
	if sendRemote and combatAction then
		lastBlockSyncAt = os.clock()
		combatAction:FireServer("BlockEnd")
	end
end

function CombatClient.PlayParrySuccess(targetModel: Model)
	local trs = getOrLoadTracks(targetModel)
	if not trs then
		return
	end
	if trs.Block.IsPlaying then
		trs.Block:Stop(0.04)
	end
	if trs.UnarmedBlock.IsPlaying then
		trs.UnarmedBlock:Stop(0.04)
	end
	if trs.ParryStart.IsPlaying then
		trs.ParryStart:Stop(0.03)
	end
	if trs.UnarmedParryStart.IsPlaying then
		trs.UnarmedParryStart:Stop(0.03)
	end
	local parryTrack = if getEquippedWeaponId(targetModel) == "" then trs.UnarmedParrySuccess else trs.ParrySuccess
	parryTrack.Looped = false
	parryTrack:Stop(0)
	parryTrack:Play(0.03, 1, 1)
	if not GuiService.ReducedMotionEnabled then
		parryTrack:AdjustSpeed(0)
		task.delay(0.065, function()
			if targetModel.Parent and parryTrack.IsPlaying then
				parryTrack:AdjustSpeed(1.18)
			end
		end)
	end

	if targetModel == LocalPlayer.Character then
		localParryReadyAt = 0
		blockKeyHeld = false
		stopLocalBlock(true)
	end
end

function CombatClient.OnGuardBroken(targetModel: Model)
	if targetModel == LocalPlayer.Character then
		stopLocalBlock(false)
	end
end

-- ==================== MELEE WEAPON CASTS (OldSword, WoodenDagger, CopperSword) ====================
local function performSwordM1(char: Model, hum: Humanoid, root: BasePart, now: number, weaponId: string)
	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end
	local spd = getEffectiveMeleeSpeed(weaponId)

	stopLocalBlock(true)

	local chained = (now - lastSwingAt) <= CombatConfig.ComboWindow
	if not chained then
		comboStep = 0
	end
	comboStep = (comboStep % #CombatConfig.ComboSteps) + 1
	local stepDef = CombatConfig.ComboSteps[comboStep]
	local hitT = stepDef.hitTime / spd
	local durT = stepDef.duration / spd
	local minGapT = stepDef.minGap / spd

	lastSwingAt = now
	nextSwingAt = now + minGapT
	local swingDur = durT * 0.78
	attackLockEnd = now + swingDur
	swingSlowEnd = math.max(swingSlowEnd, now + swingDur)

	if comboStep == #CombatConfig.ComboSteps then
		local cdLen = durT * 0.50 + CombatConfig.PostComboCooldown / math.max(0.85, spd)
		comboCooldownTotal = cdLen
		comboCooldownEnd = now + cdLen
		comboStep = 0
	end

	local aimDir = computeMeleeAimDir(root)
	faceFlat(root, aimDir)

	local track = if stepDef.step == 1 then trs.Combo1 elseif stepDef.step == 2 then trs.Combo2 else trs.Combo3
	if activeSwingTrack and activeSwingTrack ~= track and activeSwingTrack.IsPlaying then
		activeSwingTrack:Stop(0.07)
	end
	track.Looped = false
	track:Play(if chained then 0.055 else 0.08, 1, spd)
	activeSwingTrack = track

	-- Client-predicted instant sword swing SFX with gentle semitone combo climb (1.00 -> 1.06 -> 1.12)
	SfxController.Play("SwordSwing", nil, {
		isLocal = true,
		pitchMult = 1.0 + (stepDef.step - 1) * 0.06,
		volumeMult = if stepDef.step == 3 then 1.12 else 1.0,
	})

	swingToken += 1
	local tok = swingToken
	local stepIdx = stepDef.step

	task.delay(math.max(0.02, hitT - 0.05), function()
		if swingToken ~= tok or not char.Parent or hum.Health <= 0 then
			return
		end
		if hum.FloorMaterial ~= Enum.Material.Air then
			root.AssemblyLinearVelocity = aimDir * stepDef.lungeSpeed + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end
		if stepIdx == 3 then
			PilgrammedVFX.PlaySwordSlashArc(root, aimDir, stepIdx)
		end
		-- Client-predicted instant neutral hit contact against nearest living enemy inside swing reach
		local enemyFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
		if enemyFolder then
			local reach = (CombatConfig.MeleeRange or 9.5) + 1.5
			for _, enemy in enemyFolder:GetChildren() do
				if enemy:IsA("Model") then
					local eHum = enemy:FindFirstChildOfClass("Humanoid")
					local eRoot = enemy:FindFirstChild("HumanoidRootPart")
					if eHum and eHum.Health > 0 and eRoot and eRoot:IsA("BasePart") then
						local offset = eRoot.Position - root.Position
						if offset.Magnitude <= reach and offset.Unit:Dot(aimDir) >= 0.15 then
							SfxController.PlayPredictedHit(enemy)
							break
						end
					end
				end
			end
		end
	end)

	if combatAction then
		combatAction:FireServer("M1", aimDir)
	end
end

local function performSwordAerial(char: Model, hum: Humanoid, root: BasePart, now: number, weaponId: string)
	local airDef = CombatConfig.Aerial
	local spd = getEffectiveMeleeSpeed(weaponId)
	if aerialUsedLocal or now < aerialCooldownEnd or now < attackLockEnd - 0.14 then
		return
	end
	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end

	stopLocalBlock(true)
	bufferedM1At = nil
	aerialUsedLocal = true
	aerialCooldownEnd = now + airDef.cooldown / spd
	attackLockEnd = now + (airDef.duration / spd) * 0.72
	comboStep = 0

	local aimDir = computeMeleeAimDir(root)
	faceFlat(root, aimDir)

	if activeSwingTrack and activeSwingTrack.IsPlaying then
		activeSwingTrack:Stop(0.05)
	end
	trs.Aerial.Looped = false
	trs.Aerial:Stop(0)
	trs.Aerial:Play(0.05, 1, spd)
	activeSwingTrack = trs.Aerial
	SfxController.Play("SwordSwing", nil, { isLocal = true, pitchMult = 1.12, volumeMult = 1.08 })

	local curVel = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = aimDir * airDef.forwardBoost + Vector3.new(0, math.max(curVel.Y, airDef.airHopY), 0)

	swingToken += 1
	local tok = swingToken
	task.delay(math.max(0.02, (airDef.hitTime / spd) - 0.04), function()
		if swingToken ~= tok or not char.Parent or hum.Health <= 0 then
			return
		end
		PilgrammedVFX.PlayAerialSlash(root, aimDir)
	end)

	if combatAction then
		combatAction:FireServer("AerialM1", aimDir)
	end
end

local function performSwordHeavySpin(char: Model, hum: Humanoid, root: BasePart, now: number, weaponId: string)
	local heavyDef = CombatConfig.HeavySpin
	local spd = getEffectiveMeleeSpeed(weaponId)
	if now < heavyCooldownEnd or now < attackLockEnd - 0.10 then
		return
	end
	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end

	stopLocalBlock(true)
	bufferedM1At = nil
	comboStep = 0
	heavyCooldownEnd = now + heavyDef.cooldown
	local heavySwingDur = (heavyDef.duration / spd) * 0.80
	attackLockEnd = now + heavySwingDur
	swingSlowEnd = math.max(swingSlowEnd, now + heavySwingDur)

	local aimDir = computeMeleeAimDir(root)
	faceFlat(root, aimDir)

	if activeSwingTrack and activeSwingTrack.IsPlaying then
		activeSwingTrack:Stop(0.06)
	end
	trs.HeavySpin.Looped = false
	trs.HeavySpin:Stop(0)
	trs.HeavySpin:Play(0.06, 1, spd)
	activeSwingTrack = trs.HeavySpin

	PilgrammedVFX.PlayHeavyChargeRing(root, true)
	SfxController.Play("HeavyCharge", nil, { isLocal = true })
	local heavyBlade = findEquippedWeaponGlowOrBlade(char)
	if heavyBlade then
		PilgrammedVFX.PlayBladeGlint(heavyBlade, true)
	end

	swingToken += 1
	local tok = swingToken
	task.delay(heavyDef.windup / spd, function()
		if swingToken ~= tok or not char.Parent or hum.Health <= 0 then
			return
		end
		root.AssemblyLinearVelocity = aimDir * heavyDef.lungeSpeed + Vector3.new(0, math.max(root.AssemblyLinearVelocity.Y, 0), 0)
		PilgrammedVFX.PlaySpinWindGust(root, heavyDef.spinDuration / spd, true)
	end)

	if combatAction then
		combatAction:FireServer("HeavySpin", aimDir)
	end
end

-- ==================== MAGIC BRANCH CASTS (Slot 2 — consumes Mana!) ====================
local function performMagicM1(char: Model, root: BasePart, now: number)
	local m1Def = CombatConfig.MagicBranchM1
	if now < branchNextM1At then
		return
	end
	if getLocalMana(char) < m1Def.manaCost then
		branchNextM1At = now + 0.35
		if combatAction then
			combatAction:FireServer("MagicM1", computeSpellAimDir(char, root))
		end
		return
	end

	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end

	stopLocalBlock(true)
	branchNextM1At = now + m1Def.cooldown
	local magicSwingDur = m1Def.cooldown * 0.65
	attackLockEnd = now + magicSwingDur
	swingSlowEnd = math.max(swingSlowEnd, now + magicSwingDur)
	branchCastIndex = (branchCastIndex % 2) + 1

	local spellDir = computeSpellAimDir(char, root)
	faceFlat(root, spellDir)

	local track = if branchCastIndex == 1 then trs.BranchCast1 else trs.BranchCast2
	if activeSwingTrack and activeSwingTrack ~= track and activeSwingTrack.IsPlaying then
		activeSwingTrack:Stop(0.05)
	end
	track.Looped = false
	track:Stop(0)
	track:Play(0.05, 1, 1)
	activeSwingTrack = track
	SfxController.Play("MagicCast", nil, { isLocal = true })

	if combatAction then
		combatAction:FireServer("MagicM1", spellDir)
	end
end

local function performMagicHeavy(char: Model, root: BasePart, now: number)
	local heavyDef = CombatConfig.MagicBranchHeavy
	if now < branchHeavyCooldownEnd or now < attackLockEnd - 0.12 then
		return
	end
	if getLocalMana(char) < heavyDef.manaCost then
		if combatAction then
			combatAction:FireServer("MagicHeavy", computeSpellAimDir(char, root))
		end
		return
	end

	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end

	stopLocalBlock(true)
	bufferedM1At = nil
	branchHeavyCooldownEnd = now + heavyDef.cooldown
	attackLockEnd = now + 0.45
	swingSlowEnd = math.max(swingSlowEnd, now + 0.45)

	local spellDir = computeSpellAimDir(char, root)
	faceFlat(root, spellDir)

	if activeSwingTrack and activeSwingTrack.IsPlaying then
		activeSwingTrack:Stop(0.06)
	end
	trs.BranchHeavy.Looped = false
	trs.BranchHeavy:Stop(0)
	trs.BranchHeavy:Play(0.06, 1, 1)
	activeSwingTrack = trs.BranchHeavy
	PilgrammedVFX.PlayHeavyChargeRing(root, true)
	SfxController.Play("HeavyCharge", nil, { isLocal = true })
	SfxController.Play("MagicCast", nil, { isLocal = true, pitchMult = 0.84, volumeMult = 1.15 })

	if combatAction then
		combatAction:FireServer("MagicHeavy", spellDir)
	end
end

local function startLocalBlock(char: Model, hum: Humanoid, now: number)
	if blockingLocal or isMovementBlocked(char) or isGuardBroken(char) or isHitstunned(char) then
		return
	end
	if now < attackLockEnd - 0.14 or hum.Health <= 0 then
		return
	end
	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end

	local unarmed = (getEquippedWeaponId(char) == "")
	blockingLocal = true
	char:SetAttribute("LocalBlocking", true)
	bufferedM1At = nil

	if unarmed then
		if trs.Block.IsPlaying then
			trs.Block:Stop(0.05)
		end
		trs.UnarmedBlock.Looped = true
		trs.UnarmedBlock:Play(0.06, 1, 1)
	else
		if trs.UnarmedBlock.IsPlaying then
			trs.UnarmedBlock:Stop(0.05)
		end
		trs.Block.Looped = true
		trs.Block:Play(0.06, 1, 1)
	end

	if now >= localParryReadyAt then
		localParryReadyAt = now + CombatConfig.ParryCooldown
		SfxController.Play("BlockRaise", nil, { isLocal = true })
		-- Play snappy Parry Startup intercept snap right over the active parry window!
		local parryStartTrack = if unarmed then trs.UnarmedParryStart else trs.ParryStart
		parryStartTrack.Looped = false
		parryStartTrack:Play(0.03, 1, 1)
		local glintPart = findEquippedWeaponGlowOrBlade(char)
		if glintPart then
			PilgrammedVFX.PlayParryReadyGlint(glintPart)
		elseif hum.RootPart then
			-- Unarmed parry glint right in front of the crossed forearms
			PilgrammedVFX.PlayParryReadyGlint(hum.RootPart, Vector3.new(0, 0.55, -1.35))
		end
	end

	if combatAction then
		combatAction:FireServer("BlockStart")
	end
end

local function tryBasicAttack(char: Model, hum: Humanoid, root: BasePart, now: number, allowBuffer: boolean)
	if blockingLocal or isGuardBroken(char) or isHitstunned(char) or isMovementBlocked(char) or isUiInputBlocked() then
		return
	end
	local wid = getEquippedWeaponId(char)
	if wid == CombatConfig.HealthPotionId then
		if now >= potionCooldownEnd then
			local pots = (LocalPlayer:GetAttribute("Potions") :: number?) or 0
			local canHeal = pots > 0 and hum.Health < hum.MaxHealth
			potionCooldownEnd = now + (if canHeal then CombatConfig.HealthPotionCooldown else 0.5)
			if combatAction then
				combatAction:FireServer("UsePotion")
			end
		end
		return
	end
	if wid == CombatConfig.MagicBranchId then
		performMagicM1(char, root, now)
		return
	end
	if not WeaponCatalog.IsMelee(wid) then
		return
	end

	local airborne = (hum.FloorMaterial == Enum.Material.Air)
	if airborne then
		if not aerialUsedLocal and now >= aerialCooldownEnd and now >= attackLockEnd - 0.14 then
			performSwordAerial(char, hum, root, now, wid)
		end
		return
	end

	if now >= nextSwingAt and now >= comboCooldownEnd then
		bufferedM1At = nil
		performSwordM1(char, hum, root, now, wid)
	elseif allowBuffer then
		bufferedM1At = now
	end
end

local function bindRemoteCharacter(player: Player, char: Model)
	if player == LocalPlayer then
		return
	end
	local hum = char:WaitForChild("Humanoid", 5)
	if not (hum and hum:IsA("Humanoid")) then
		return
	end
	local trs = getOrLoadTracks(char)
	if not trs then
		return
	end
	local previousWeaponId = getEquippedWeaponId(char)
	if isDrawSword(previousWeaponId) then
		playSwordDraw(char, trs)
	end
	char:GetAttributeChangedSignal(CombatConfig.AttrEquippedWeapon):Connect(function()
		local nextId = getEquippedWeaponId(char)
		if previousWeaponId == "" and isDrawSword(nextId) then
			playSwordDraw(char, trs)
		elseif nextId == "" and trs.SwordDraw.IsPlaying then
			trs.SwordDraw:Stop(0.08)
		end
		previousWeaponId = nextId
	end)
	local rootInst = char:WaitForChild("HumanoidRootPart", 5)
	local root = if rootInst and rootInst:IsA("BasePart") then rootInst else nil

	char:GetAttributeChangedSignal(CombatConfig.AttrCombatSeq):Connect(function()
		local clip = char:GetAttribute(CombatConfig.AttrCombatClip)
		if playConsumeClipForChar(char, clip) then
			return
		end
		local rSpec = WeaponCatalog.Get(getEquippedWeaponId(char))
		local rSpd = if rSpec and rSpec.kind == "Melee" then rSpec.speedMult else 1
		if clip == "Sword_Combo1" then
			trs.Combo1:Stop(0)
			trs.Combo1:Play(0.05, 1, rSpd)
			if root then
				SfxController.Play("SwordSwing", root)
			end
		elseif clip == "Sword_Combo2" then
			trs.Combo2:Stop(0)
			trs.Combo2:Play(0.05, 1, rSpd)
			if root then
				SfxController.Play("SwordSwing", root, { pitchMult = 1.06 })
			end
		elseif clip == "Sword_Combo3" then
			trs.Combo3:Stop(0)
			trs.Combo3:Play(0.05, 1, rSpd)
			if root then
				SfxController.Play("SwordSwing", root, { pitchMult = 1.12 })
				task.delay(0.18 / rSpd, function()
					if root.Parent then
						PilgrammedVFX.PlaySwordSlashArc(root, root.CFrame.LookVector, 3)
					end
				end)
			end
		elseif clip == "Sword_Aerial" then
			trs.Aerial:Stop(0)
			trs.Aerial:Play(0.05, 1, rSpd)
			if root then
				SfxController.Play("SwordSwing", root, { pitchMult = 1.12 })
				task.delay(0.14 / rSpd, function()
					if root.Parent then
						PilgrammedVFX.PlayAerialSlash(root, root.CFrame.LookVector)
					end
				end)
			end
		elseif clip == "Sword_HeavySpin" then
			trs.HeavySpin:Stop(0)
			trs.HeavySpin:Play(0.06, 1, rSpd)
			if root then
				PilgrammedVFX.PlayHeavyChargeRing(root, false)
				SfxController.Play("HeavyCharge", root)
				task.delay(CombatConfig.HeavySpin.windup / rSpd, function()
					if root.Parent then
						PilgrammedVFX.PlaySpinWindGust(root, CombatConfig.HeavySpin.spinDuration / rSpd, false)
					end
				end)
			end
		elseif clip == "Branch_Cast1" then
			trs.BranchCast1:Stop(0)
			trs.BranchCast1:Play(0.05, 1, 1)
			if root then
				SfxController.Play("MagicCast", root)
			end
		elseif clip == "Branch_Cast2" then
			trs.BranchCast2:Stop(0)
			trs.BranchCast2:Play(0.05, 1, 1)
			if root then
				SfxController.Play("MagicCast", root)
			end
		elseif clip == "Branch_HeavyCast" then
			trs.BranchHeavy:Stop(0)
			trs.BranchHeavy:Play(0.06, 1, 1)
			if root then
				PilgrammedVFX.PlayHeavyChargeRing(root, false)
				SfxController.Play("MagicCast", root, { pitchMult = 0.85 })
			end
		end
	end)

	char:GetAttributeChangedSignal(CombatConfig.AttrBlocking):Connect(function()
		if char:GetAttribute(CombatConfig.AttrBlocking) == true then
			local unarmed = (getEquippedWeaponId(char) == "")
			if unarmed then
				if trs.Block.IsPlaying then
					trs.Block:Stop(0.05)
				end
				trs.UnarmedBlock.Looped = true
				trs.UnarmedBlock:Play(0.06, 1, 1)
			else
				if trs.UnarmedBlock.IsPlaying then
					trs.UnarmedBlock:Stop(0.05)
				end
				trs.Block.Looped = true
				trs.Block:Play(0.06, 1, 1)
			end
			local parryUntil = (char:GetAttribute(CombatConfig.AttrParryUntil) :: number?) or 0
			if parryUntil > workspace:GetServerTimeNow() then
				local pStart = if unarmed then trs.UnarmedParryStart else trs.ParryStart
				pStart.Looped = false
				pStart:Play(0.03, 1, 1)
			end
		else
			if trs.Block.IsPlaying then
				trs.Block:Stop(0.10)
			end
			if trs.UnarmedBlock.IsPlaying then
				trs.UnarmedBlock:Stop(0.10)
			end
			if trs.ParryStart.IsPlaying then
				trs.ParryStart:Stop(0.08)
			end
			if trs.UnarmedParryStart.IsPlaying then
				trs.UnarmedParryStart:Stop(0.08)
			end
		end
	end)
end

local function bindLocalCharacter(char: Model)
	stopLocalBlock(false)
	activeSwingTrack = nil
	comboStep = 0
	bufferedM1At = nil
	m1Held = false
	aerialUsedLocal = false
	swingToken += 1
	nextSwingAt = 0
	comboCooldownEnd = 0
	swingSlowEnd = 0
	aerialCooldownEnd = 0
	heavyCooldownEnd = 0
	branchNextM1At = 0
	branchCastIndex = 0
	branchHeavyCooldownEnd = 0
	ironArmCooldownEnd = 0
	attackLockEnd = 0
	localParryReadyAt = 0

	local humInst = char:WaitForChild("Humanoid", 10)
	local rootInst = char:WaitForChild("HumanoidRootPart", 10)
	if not (humInst and humInst:IsA("Humanoid") and rootInst and rootInst:IsA("BasePart")) then
		return
	end
	KeyframePlayer.SetImportant(char, true)
	getOrLoadTracks(char)

	local function refreshHotbar()
		if hotbar then
			hotbar.SetEquippedWeapon(getEquippedWeaponId(char))
		end
	end
	refreshHotbar()
	updateIdleCarryForChar(char, humInst, rootInst)

	char.ChildAdded:Connect(function(ch: Instance)
		if ch:IsA("Tool") then
			KeyframePlayer.MarkDirty(char)
			suppressDefaultToolAnims(char, humInst)
			task.defer(function()
				if char.Parent and humInst.Health > 0 then
					KeyframePlayer.MarkDirty(char)
					updateIdleCarryForChar(char, humInst, rootInst)
				end
			end)
		end
	end)

	local prevEquippedId = getEquippedWeaponId(char)
	if isDrawSword(prevEquippedId) then
		local trs = tracksByChar[char]
		if trs then
			playSwordDraw(char, trs)
		end
	end
	char:GetAttributeChangedSignal(CombatConfig.AttrEquippedWeapon):Connect(function()
		local nextId = getEquippedWeaponId(char)
		local previousId = prevEquippedId
		local shouldDrawSword = previousId == "" and isDrawSword(nextId)
		if nextId ~= prevEquippedId then
			if nextId ~= "" then
				SfxController.PlayUI("WeaponEquip")
			else
				SfxController.PlayUI("WeaponUnequip")
			end
			prevEquippedId = nextId
		end
		refreshHotbar()
		KeyframePlayer.MarkDirty(char)
		if nextId == "" then
			stopLocalBlock(false)
			bufferedM1At = nil
		end
		updateIdleCarryForChar(char, humInst, rootInst)
		local trs = tracksByChar[char]
		if shouldDrawSword and trs then
			playSwordDraw(char, trs)
		elseif nextId == "" and trs and trs.SwordDraw.IsPlaying then
			trs.SwordDraw:Stop(0.08)
		end
	end)

	char:GetAttributeChangedSignal(CombatConfig.AttrCombatSeq):Connect(function()
		local clip = char:GetAttribute(CombatConfig.AttrCombatClip)
		if clip == "Consume_Drink" or clip == "Consume_Eat" then
			if blockingLocal then
				stopLocalBlock(false)
			end
			playConsumeClipForChar(char, clip)
		end
	end)

	char:GetAttributeChangedSignal(MovementConfig.AttrActionSeq):Connect(function()
		if blockingLocal then
			stopLocalBlock(false)
		end
	end)
	char:GetAttributeChangedSignal("LocalRolling"):Connect(function()
		if char:GetAttribute("LocalRolling") == true and blockingLocal then
			stopLocalBlock(false)
		end
	end)
	char:GetAttributeChangedSignal("LocalDiving"):Connect(function()
		if char:GetAttribute("LocalDiving") == true and blockingLocal then
			stopLocalBlock(false)
		end
	end)
	char:GetAttributeChangedSignal(MovementConfig.AttrDiving):Connect(function()
		if char:GetAttribute(MovementConfig.AttrDiving) == true and blockingLocal then
			stopLocalBlock(false)
		end
	end)

	-- Brief player hitstun from unblocked enemy hits: immediately cancel active swing & lock inputs briefly
	char:GetAttributeChangedSignal(CombatConfig.AttrHitstunUntil):Connect(function()
		local srvEnd = (char:GetAttribute(CombatConfig.AttrHitstunUntil) :: number?) or 0
		local rem = srvEnd - workspace:GetServerTimeNow()
		if rem > 0 then
			swingToken += 1
			if activeSwingTrack and activeSwingTrack.IsPlaying then
				activeSwingTrack:Stop(0.05)
			end
			activeSwingTrack = nil
			bufferedM1At = nil
			comboStep = 0
			stopLocalBlock(false)
			attackLockEnd = math.max(attackLockEnd, os.clock() + rem)
		end
	end)

	LocalPlayer:GetAttributeChangedSignal(CombatConfig.AttrHeavyCooldownUntil):Connect(function()
		local srvEnd = (LocalPlayer:GetAttribute(CombatConfig.AttrHeavyCooldownUntil) :: number?) or 0
		local rem = srvEnd - workspace:GetServerTimeNow()
		if rem > 0 then
			heavyCooldownEnd = math.max(heavyCooldownEnd, os.clock() + rem)
		end
	end)
	LocalPlayer:GetAttributeChangedSignal(CombatConfig.AttrBranchHeavyCooldownUntil):Connect(function()
		local srvEnd = (LocalPlayer:GetAttribute(CombatConfig.AttrBranchHeavyCooldownUntil) :: number?) or 0
		local rem = srvEnd - workspace:GetServerTimeNow()
		if rem > 0 then
			branchHeavyCooldownEnd = math.max(branchHeavyCooldownEnd, os.clock() + rem)
		end
	end)
	LocalPlayer:GetAttributeChangedSignal(CombatConfig.AttrComboCooldownUntil):Connect(function()
		local srvEnd = (LocalPlayer:GetAttribute(CombatConfig.AttrComboCooldownUntil) :: number?) or 0
		local rem = srvEnd - workspace:GetServerTimeNow()
		if rem > 0 then
			comboCooldownEnd = math.max(comboCooldownEnd, os.clock() + rem)
		end
	end)
	LocalPlayer:GetAttributeChangedSignal(CombatConfig.AttrIronArmCooldownUntil):Connect(function()
		local srvEnd = (LocalPlayer:GetAttribute(CombatConfig.AttrIronArmCooldownUntil) :: number?) or 0
		local rem = srvEnd - workspace:GetServerTimeNow()
		if rem > 0 then
			ironArmCooldownEnd = math.max(ironArmCooldownEnd, os.clock() + rem)
		end
	end)
end

local started = false

function CombatClient.Start()
	if started then
		return
	end
	started = true

	R6CombatClips.PreloadAll()
	combatAction = Net.WaitForCombatActionEvent()

	-- Listen for server-authoritative Magic Branch projectile spawns, push hits, vanishments, and explosions
	local projectileFX = Net.WaitForProjectileFXEvent()
	projectileFX.OnClientEvent:Connect(function(
		eventKind: unknown,
		projId: unknown,
		a: unknown,
		b: unknown,
		c: unknown,
		d: unknown,
		e: unknown,
		f: unknown
	)
		if typeof(eventKind) ~= "string" or typeof(projId) ~= "number" then
			return
		end
		if eventKind == "Spawn" then
			if (a == "SmallOrb" or a == "HeavyOrb")
				and typeof(b) == "Vector3"
				and typeof(c) == "Vector3"
				and typeof(d) == "number"
				and typeof(e) == "number"
				and typeof(f) == "number"
			then
				PilgrammedVFX.SpawnMagicOrb(projId, a :: "SmallOrb" | "HeavyOrb", b, c, d, e, f)
			end
		elseif eventKind == "End" then
			if typeof(a) == "Vector3" and typeof(b) == "string" then
				PilgrammedVFX.EndMagicOrb(projId, a, b)
			end
		elseif eventKind == "PushHit" then
			if typeof(a) == "Vector3" then
				PilgrammedVFX.PulseMagicOrbPush(projId, a)
			end
		elseif eventKind == "Explode" then
			if typeof(a) == "Vector3" and typeof(b) == "number" then
				PilgrammedVFX.ExplodeMagicOrb(projId, a, b)
			end
		end
	end)

	hotbar = PilgrammedHotbarHud.Start(function(slotIndex: number)
		if slotIndex >= 1 and slotIndex <= CombatConfig.HotbarSlotCount and combatAction then
			combatAction:FireServer("ToggleSlot", slotIndex)
		end
	end)

	local inventorySync = Net.WaitForInventorySyncEvent()
	inventorySync.OnClientEvent:Connect(function(slots: unknown)
		if typeof(slots) == "table" and hotbar then
			hotbar.SetSlots(slots :: { string })
		end
	end)

	-- Sync any already-owned SlotWeapon attributes right after startup
	task.defer(function()
		local initialSlots: { string } = {}
		for i = 1, CombatConfig.HotbarSlotCount do
			local v = LocalPlayer:GetAttribute("SlotWeapon" .. tostring(i))
			if typeof(v) == "string" and v ~= "" then
				table.insert(initialSlots, v)
			end
		end
		if #initialSlots > 0 and hotbar then
			hotbar.SetSlots(initialSlots)
		end
	end)

	LocalPlayer.CharacterAdded:Connect(function(char: Model)
		task.spawn(bindLocalCharacter, char)
	end)
	if LocalPlayer.Character then
		task.spawn(bindLocalCharacter, LocalPlayer.Character)
	end

	local function watchPlayer(p: Player)
		if p == LocalPlayer then
			return
		end
		p.CharacterAdded:Connect(function(c: Model)
			task.spawn(bindRemoteCharacter, p, c)
		end)
		if p.Character then
			task.spawn(bindRemoteCharacter, p, p.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end

	local HOTBAR_KEY_MAP: { [Enum.KeyCode]: number } = {
		[Enum.KeyCode.One] = 1,
		[Enum.KeyCode.Two] = 2,
		[Enum.KeyCode.Three] = 3,
		[Enum.KeyCode.Four] = 4,
		[Enum.KeyCode.Five] = 5,
		[Enum.KeyCode.Six] = 6,
		[Enum.KeyCode.Seven] = 7,
		[Enum.KeyCode.Eight] = 8,
		[Enum.KeyCode.Nine] = 9,
	}

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or UserInputService:GetFocusedTextBox() or isUiInputBlocked() then
			return
		end
		local slotIdx = HOTBAR_KEY_MAP[input.KeyCode]
		if slotIdx then
			if combatAction then
				combatAction:FireServer("ToggleSlot", slotIdx)
			end
			return
		end

		local char = LocalPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local root = if hum then hum.RootPart else nil
		if not (char and hum and root) or hum.Health <= 0 then
			return
		end
		if isMovementBlocked(char) then
			return
		end

		local now = os.clock()
		if input.KeyCode == CombatConfig.BlockParryKey then
			blockKeyHeld = true
			startLocalBlock(char, hum, now)
			return
		end

		-- Iron Arm Accessory [C]: ground-slam summon 2 floor-material Filth minions (works with ANY weapon or unarmed!)
		if input.KeyCode == CombatConfig.IronArmKey then
			if LocalPlayer:GetAttribute("HasIronArmAccessory") ~= true then
				return
			end
			if isGuardBroken(char) or isHitstunned(char) or now < ironArmCooldownEnd or now < attackLockEnd - 0.10 then
				return
			end
			local curMana = (LocalPlayer:GetAttribute("Mana") :: number?) or 0
			if curMana < 22 then
				if combatAction then
					combatAction:FireServer("IronArmSummon")
				end
				return
			end
			stopLocalBlock(true)
			attackLockEnd = now + 0.52
			swingSlowEnd = math.max(swingSlowEnd, now + 0.52)
			ironArmCooldownEnd = now + 6.5
			local trs = getOrLoadTracks(char)
			if trs then
				if activeSwingTrack and activeSwingTrack ~= trs.Combo3 and activeSwingTrack.IsPlaying then
					activeSwingTrack:Stop(0.06)
				end
				trs.Combo3.Looped = false
				trs.Combo3:Stop(0)
				trs.Combo3:Play(0.04, 1, 1.0)
				activeSwingTrack = trs.Combo3
			end
			SfxController.Play("SwordSwing", root, { isLocal = true, pitchMult = 0.78 })
			if combatAction then
				combatAction:FireServer("IronArmSummon")
			end
			return
		end

		local wid = getEquippedWeaponId(char)
		if wid == "" then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			m1Held = true
			tryBasicAttack(char, hum, root, now, true)
		elseif input.KeyCode == CombatConfig.HeavyKey then
			if isGuardBroken(char) or isHitstunned(char) then
				return
			end
			if WeaponCatalog.IsMelee(wid) then
				performSwordHeavySpin(char, hum, root, now, wid)
			elseif wid == CombatConfig.MagicBranchId then
				performMagicHeavy(char, root, now)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			m1Held = false
		elseif input.KeyCode == CombatConfig.BlockParryKey then
			blockKeyHeld = false
			stopLocalBlock(true)
		end
	end)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()

		if hotbar then
			hotbar.UpdateHeavyCooldown(math.max(0, heavyCooldownEnd - now), CombatConfig.HeavySpin.cooldown)
			hotbar.UpdateComboCooldown(math.max(0, comboCooldownEnd - now), comboCooldownTotal)
			hotbar.UpdateBranchHeavyCooldown(math.max(0, branchHeavyCooldownEnd - now), CombatConfig.MagicBranchHeavy.cooldown)
		end

		for _, p in Players:GetPlayers() do
			local c = p.Character
			if c then
				local h = c:FindFirstChildOfClass("Humanoid")
				local r = if h then h.RootPart else nil
				if h and r then
					updateIdleCarryForChar(c, h, r)
				end
			end
		end

		local char = LocalPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local root = if hum then hum.RootPart else nil
		if not (char and hum and root) or hum.Health <= 0 then
			return
		end

		if aerialUsedLocal and hum.FloorMaterial ~= Enum.Material.Air then
			aerialUsedLocal = false
		end

		if isUiInputBlocked() then
			m1Held = false
			blockKeyHeld = false
			if blockingLocal then
				stopLocalBlock(true)
			end
			return
		end

		if m1Held then
			tryBasicAttack(char, hum, root, now, false)
		elseif bufferedM1At then
			if (now - bufferedM1At) > CombatConfig.InputBufferWindow then
				bufferedM1At = nil
			elseif hum.FloorMaterial ~= Enum.Material.Air then
				tryBasicAttack(char, hum, root, now, false)
			end
		end

		-- Anti-stuck watchdog: if F is released (or movement/stun cancels block), ensure local & server block always clear cleanly!
		if not blockKeyHeld then
			local srvBlocking = char:GetAttribute(CombatConfig.AttrBlocking) == true
				or LocalPlayer:GetAttribute(CombatConfig.AttrBlocking) == true
			if blockingLocal or (srvBlocking and (now - lastBlockSyncAt) >= 0.14) then
				stopLocalBlock(true)
			end
		elseif isMovementBlocked(char) or isGuardBroken(char) or isHitstunned(char) then
			if blockingLocal then
				stopLocalBlock(true)
			end
		end

		if blockKeyHeld and not blockingLocal and not isMovementBlocked(char) and not isGuardBroken(char) and not isHitstunned(char) then
			if now >= attackLockEnd - 0.08 then
				startLocalBlock(char, hum, now)
			end
		end
	end)
end

return CombatClient
