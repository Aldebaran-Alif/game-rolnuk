--!strict
-- Server-authoritative Cabinet Skill Tree, Equipment Visuals (R6 Weld-only), & FinalStats Calculator.
-- Follows pilgrammed-equipment & pilgrammed-progression:
--   - Never modifies Motor6D; all 3D armor/helmet/accessory parts are Massless, non-colliding Welds in Character.EquippedVisuals
--   - Validates SP recalculation server-side (zero yield between check & commit)
--   - Replicates compact stat attributes so CombatService, DamageService, Movement, and Client HUD stay synced.

local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IRON_ARM_ACCESSORY_ID = 116825315775313
local cachedIronArmAcc: Accessory? = nil
local ironArmLoading = false

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local Net = require(Shared:WaitForChild("Net"))
local SkillCatalog = require(Shared:WaitForChild("SkillCatalog"))
local StatFormula = require(Shared:WaitForChild("StatFormula"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local cabinetAction = Net.GetOrCreateCabinetActionEvent()
local menuOpen = Net.GetOrCreateMenuOpenEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

local StatEquipmentService = {}
local cachedStats: { [Player]: StatFormula.FinalStats } = {}
local lastReqAt: { [Player]: number } = {}

local function makeVisualPart(parent: Instance, name: string, size: Vector3, col: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = col
	p.Material = mat
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weldVisual(bodyPart: BasePart, gearPart: BasePart, offset: CFrame)
	gearPart.CFrame = bodyPart.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = bodyPart
	w.Part1 = gearPart
	w.Parent = gearPart
end

local function applyGearVisuals(character: Model, slot: PlayerDataService.SaveSlotData)
	local oldFolder = character:FindFirstChild("EquippedVisuals")
	if oldFolder then
		oldFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "EquippedVisuals"
	folder.Parent = character

	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild("Torso")
	local rArm = character:FindFirstChild("Right Arm")
	local lArm = character:FindFirstChild("Left Arm")
	local rLeg = character:FindFirstChild("Right Leg")
	local lLeg = character:FindFirstChild("Left Leg")

	-- Always restore default Right Arm visibility first so unequipping Iron Arm restores normal arm immediately
	if rArm and rArm:IsA("BasePart") then
		rArm.Transparency = 0
	end

	-- 1. Helmet visual
	local helmDef = EquipmentCatalog.Get(slot.equipped.helmet)
	if helmDef and head and head:IsA("BasePart") then
		if helmDef.visualStyle == "Bandana" then
			local mask = makeVisualPart(folder, "Gear_Bandana", Vector3.new(1.36, 0.44, 1.36), helmDef.primaryColor, Enum.Material.Fabric)
			weldVisual(head, mask, CFrame.new(0, -0.26, -0.02))
			local knot = makeVisualPart(folder, "Gear_BandanaKnot", Vector3.new(0.32, 0.28, 0.44), helmDef.primaryColor, Enum.Material.Fabric)
			weldVisual(head, knot, CFrame.new(0, -0.22, 0.72))
		elseif helmDef.visualStyle == "Hood" then
			local top = makeVisualPart(folder, "Gear_HoodTop", Vector3.new(1.44, 0.50, 1.48), helmDef.primaryColor, Enum.Material.Fabric)
			weldVisual(head, top, CFrame.new(0, 0.46, 0.04))
			local back = makeVisualPart(folder, "Gear_HoodBack", Vector3.new(1.44, 0.96, 0.56), helmDef.accentColor, Enum.Material.Fabric)
			weldVisual(head, back, CFrame.new(0, 0.0, 0.48))
		else
			-- Iron Helm
			local cap = makeVisualPart(folder, "Gear_HelmCap", Vector3.new(1.46, 0.62, 1.48), helmDef.primaryColor, Enum.Material.Metal)
			weldVisual(head, cap, CFrame.new(0, 0.42, 0))
			local visor = makeVisualPart(folder, "Gear_HelmRim", Vector3.new(1.52, 0.20, 1.54), helmDef.accentColor, Enum.Material.Metal)
			weldVisual(head, visor, CFrame.new(0, 0.14, 0))
		end
	end

	-- 2. Armor visual (animation-safe Weld overlays on Torso + Pauldrons)
	local armorDef = EquipmentCatalog.Get(slot.equipped.armor)
	if armorDef and torso and torso:IsA("BasePart") then
		local mat = if armorDef.visualStyle == "Plate" then Enum.Material.Metal else Enum.Material.Fabric
		local chest = makeVisualPart(folder, "Gear_Chest", Vector3.new(2.14, 1.92, 1.14), armorDef.primaryColor, mat)
		weldVisual(torso, chest, CFrame.new(0, 0.02, 0))
		local trim = makeVisualPart(folder, "Gear_BeltTrim", Vector3.new(2.20, 0.34, 1.20), armorDef.accentColor, Enum.Material.Metal)
		weldVisual(torso, trim, CFrame.new(0, -0.74, 0))
		if armorDef.visualStyle == "Plate" or armorDef.visualStyle == "Robe" then
			if rArm and rArm:IsA("BasePart") then
				local pR = makeVisualPart(folder, "Gear_PauldronR", Vector3.new(1.18, 0.44, 1.18), armorDef.accentColor, mat)
				weldVisual(rArm, pR, CFrame.new(0, 0.82, 0))
			end
			if lArm and lArm:IsA("BasePart") then
				local pL = makeVisualPart(folder, "Gear_PauldronL", Vector3.new(1.18, 0.44, 1.18), armorDef.accentColor, mat)
				weldVisual(lArm, pL, CFrame.new(0, 0.82, 0))
			end
		end
	end

	-- 3. Accessories visuals (Boots, Charm, Ring, Manual)
	for _, accId in slot.equipped.accessories do
		local def = EquipmentCatalog.Get(accId)
		if not def then
			continue
		end
		if def.visualStyle == "Boots" then
			if rLeg and rLeg:IsA("BasePart") then
				local bR = makeVisualPart(folder, "Gear_BootR", Vector3.new(1.12, 0.62, 1.14), def.primaryColor, Enum.Material.Leather)
				weldVisual(rLeg, bR, CFrame.new(0, -0.72, 0))
			end
			if lLeg and lLeg:IsA("BasePart") then
				local bL = makeVisualPart(folder, "Gear_BootL", Vector3.new(1.12, 0.62, 1.14), def.primaryColor, Enum.Material.Leather)
				weldVisual(lLeg, bL, CFrame.new(0, -0.72, 0))
			end
		elseif def.visualStyle == "Charm" and torso and torso:IsA("BasePart") then
			local gem = makeVisualPart(folder, "Gear_Charm", Vector3.new(0.42, 0.42, 0.22), def.primaryColor, Enum.Material.Neon)
			weldVisual(torso, gem, CFrame.new(0, 0.56, -0.58))
		elseif def.visualStyle == "Manual" and torso and torso:IsA("BasePart") then
			local book = makeVisualPart(folder, "Gear_Manual", Vector3.new(0.24, 0.72, 0.54), def.primaryColor, Enum.Material.Leather)
			weldVisual(torso, book, CFrame.new(-1.08, -0.68, 0.14) * CFrame.Angles(0, 0, math.rad(14)))
		elseif def.visualStyle == "Ring" and rArm and rArm:IsA("BasePart") then
			local band = makeVisualPart(folder, "Gear_RingBand", Vector3.new(1.08, 0.18, 1.08), def.primaryColor, Enum.Material.Metal)
			weldVisual(rArm, band, CFrame.new(0, -0.72, 0))
		elseif def.visualStyle == "IronArm" and rArm and rArm:IsA("BasePart") then
			-- Bolted prosthetic Iron Right Arm (116825315775313) welded directly over Right Arm while keeping hotbar weapons intact!
			local mounted = false
			if cachedIronArmAcc then
				local cl = cachedIronArmAcc:Clone()
				local h = cl:FindFirstChild("Handle")
				if h and h:IsA("BasePart") then
					for _, sc in h:GetDescendants() do
						if sc:IsA("BaseScript") or sc:IsA("Weld") or sc:IsA("WeldConstraint") then
							sc:Destroy()
						end
					end
					h.Name = "Gear_IronArm"
					h.Anchored = false
					h.CanCollide = false
					h.CanQuery = false
					h.CanTouch = false
					h.Massless = true
					h.Parent = folder
					weldVisual(rArm, h, CFrame.Angles(0, math.pi, 0))
					mounted = true
				end
				cl:Destroy()
			end
			if not mounted then
				local fallback = makeVisualPart(folder, "Gear_IronArm", rArm.Size * 1.05, def.primaryColor, Enum.Material.Metal)
				weldVisual(rArm, fallback, CFrame.identity)
			end
			rArm.Transparency = 1
		end
	end
end

local function isAccessoryEquippedInSlot(slot: PlayerDataService.SaveSlotData, itemId: string): boolean
	if not slot.equipped or not slot.equipped.accessories then
		return false
	end
	for _, accId in slot.equipped.accessories do
		if accId == itemId then
			return true
		end
	end
	return false
end

function StatEquipmentService.HasAccessoryEquipped(player: Player, itemId: string): boolean
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return false
	end
	return isAccessoryEquippedInSlot(slot, itemId)
end

function StatEquipmentService.GetStats(player: Player): StatFormula.FinalStats
	local cur = cachedStats[player]
	if cur then
		return cur
	end
	local fallback = StatFormula.Compute(1, {}, {})
	cachedStats[player] = fallback
	return fallback
end

function StatEquipmentService.Recalculate(player: Player, healFull: boolean?)
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end
	local equipDelta = EquipmentCatalog.AccumulateStats(slot.equipped)
	local skillDelta = SkillCatalog.AccumulateStats(slot.skills)
	local stats = StatFormula.Compute(slot.level, equipDelta, skillDelta)
	-- Fold active Boss Soul modifiers (e.g. Heavyweight: +DEF, +DR, -Attack Speed) cleanly into FinalStats!
	local soulDef = (player:GetAttribute("SoulFlatDef") :: number?) or 0
	local soulDr = (player:GetAttribute("SoulDR") :: number?) or 0
	local soulSwing = (player:GetAttribute("SoulSwingSpeedDelta") :: number?) or 0
	stats.flatDefense += soulDef
	stats.damageReduction = math.clamp(stats.damageReduction + soulDr, 0, 0.85)
	stats.swingSpeedBonus = math.clamp(stats.swingSpeedBonus + soulSwing, -0.45, 0.85)
	cachedStats[player] = stats

	local totalSP = StatFormula.MaxSkillPoints(slot.level)
	local usedSP = SkillCatalog.ComputeUsedPoints(slot.skills)
	local freeSP = math.max(0, totalSP - usedSP)

	player:SetAttribute("Level", slot.level)
	player:SetAttribute("Exp", slot.exp)
	player:SetAttribute("NextExp", StatFormula.ExpRequiredForLevel(slot.level))
	player:SetAttribute("Gold", slot.gold)
	player:SetAttribute("BankGold", slot.bankGold)
	player:SetAttribute("Potions", slot.potions)
	player:SetAttribute("TotalSP", totalSP)
	player:SetAttribute("FreeSP", freeSP)
	player:SetAttribute("MaxMana", stats.maxMana)
	player:SetAttribute("BonusWalkSpeed", stats.bonusWalkSpeed)
	player:SetAttribute("StatFlatDef", stats.flatDefense)
	player:SetAttribute("StatDR", stats.damageReduction)
	player:SetAttribute("StatParryBonus", stats.parryWindowBonus)
	player:SetAttribute("StatSwingBonus", stats.swingSpeedBonus)

	local hasIronArm = isAccessoryEquippedInSlot(slot, "iron_arm")
	player:SetAttribute("HasIronArmAccessory", hasIronArm)

	local char = player.Character
	if char then
		char:SetAttribute("HasIronArmAccessory", hasIronArm)
		char:SetAttribute("MaxMana", stats.maxMana)
		char:SetAttribute("StatFlatDef", stats.flatDefense)
		char:SetAttribute("StatDR", stats.damageReduction)
		char:SetAttribute("StatParryBonus", stats.parryWindowBonus)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			local prevMax = math.max(1, hum.MaxHealth)
			hum.MaxHealth = stats.maxHealth
			if healFull then
				hum.Health = stats.maxHealth
			else
				hum.Health = math.clamp(hum.Health * (stats.maxHealth / prevMax), 1, stats.maxHealth)
			end
		end
		if healFull then
			player:SetAttribute("Mana", stats.maxMana)
			char:SetAttribute("Mana", stats.maxMana)
		end
		applyGearVisuals(char, slot)
	end
end

function StatEquipmentService.GrantGear(player: Player, itemId: string): boolean
	local def = EquipmentCatalog.Get(itemId)
	local slot = PlayerDataService.GetActiveSlot(player)
	if not (def and slot) then
		return false
	end
	if slot.ownedGear[itemId] then
		return false
	end
	slot.ownedGear[itemId] = true
	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
	return true
end

-- Grants a permanent Accessory & auto-equips it into the first open accessory slot (or slot 1 if already unequipped)
function StatEquipmentService.GrantAndAutoEquipAccessory(player: Player, itemId: string): boolean
	local def = EquipmentCatalog.Get(itemId)
	local slot = PlayerDataService.GetActiveSlot(player)
	if not (def and slot and def.slot == "Accessory") then
		return false
	end
	local newlyGranted = not slot.ownedGear[itemId]
	slot.ownedGear[itemId] = true
	if not isAccessoryEquippedInSlot(slot, itemId) then
		local openKey: string? = nil
		for i = 1, EquipmentCatalog.AccessorySlots do
			local ks = tostring(i)
			if not slot.equipped.accessories[ks] then
				openKey = ks
				break
			end
		end
		slot.equipped.accessories[openKey or "1"] = itemId
	end
	PlayerDataService.MarkDirty(player)
	StatEquipmentService.Recalculate(player, false)
	PlayerDataService.PushProfileState(player)
	return newlyGranted
end

function StatEquipmentService.BindCabinetPrompt(prompt: ProximityPrompt)
	prompt.Triggered:Connect(function(player: Player)
		if not PlayerDataService.CanMutate(player) then
			return
		end
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if not (hrp and hrp:IsA("BasePart")) then
			return
		end
		if (hrp.Position - WorldZones.Stations.Cabinet.position).Magnitude > 18 then
			return
		end
		PlayerDataService.PushProfileState(player)
		menuOpen:FireClient(player, "Cabinet")
	end)
end

local function isNearCabinet(player: Player): boolean
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if hum then hum.RootPart else nil
	if not (hum and hrp) or hum.Health <= 0 then
		return false
	end
	return (hrp.Position - WorldZones.Stations.Cabinet.position).Magnitude <= 20
end

local started = false

function StatEquipmentService.Start()
	if started then
		return
	end
	started = true

	if not ironArmLoading then
		ironArmLoading = true
		task.spawn(function()
			local ok, m = pcall(InsertService.LoadAsset, InsertService, IRON_ARM_ACCESSORY_ID)
			if ok and typeof(m) == "Instance" then
				local acc = m:FindFirstChildOfClass("Accessory")
				if acc then
					acc.Parent = nil
					cachedIronArmAcc = acc
				end
				m:Destroy()
				-- Refresh visuals for any online player who already equipped iron_arm!
				for _, p in Players:GetPlayers() do
					if StatEquipmentService.HasAccessoryEquipped(p, "iron_arm") then
						StatEquipmentService.Recalculate(p, false)
					end
				end
			end
		end)
	end

	PlayerDataService.RegisterSlotActivated(function(player: Player, _slot: PlayerDataService.SaveSlotData)
		StatEquipmentService.Recalculate(player, true)
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		player.CharacterAdded:Connect(function(char: Model)
			local hum = char:WaitForChild("Humanoid", 8)
			if hum and hum:IsA("Humanoid") then
				task.defer(function()
					if player.Parent and char.Parent then
						StatEquipmentService.Recalculate(player, true)
					end
				end)
			end
		end)
	end)
	for _, p in Players:GetPlayers() do
		p.CharacterAdded:Connect(function(char: Model)
			local hum = char:WaitForChild("Humanoid", 8)
			if hum and hum:IsA("Humanoid") then
				task.defer(function()
					if p.Parent and char.Parent then
						StatEquipmentService.Recalculate(p, true)
					end
				end)
			end
		end)
	end

	Players.PlayerRemoving:Connect(function(p: Player)
		cachedStats[p] = nil
		lastReqAt[p] = nil
	end)

	cabinetAction.OnServerEvent:Connect(function(player: Player, action: unknown, a: unknown, b: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		local now = os.clock()
		if now - (lastReqAt[player] or -math.huge) < 0.14 then
			return
		end
		lastReqAt[player] = now

		if not PlayerDataService.CanMutate(player) then
			return
		end
		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			return
		end
		if not isNearCabinet(player) then
			rewardNotify:FireClient(player, "Quest", { text = "Stand near the Cabinet in Havenbrook Village!" })
			return
		end

		if action == "AllocateSkill" then
			if typeof(a) ~= "string" or typeof(b) ~= "number" then
				return
			end
			if b ~= b or math.abs(b) == math.huge or b ~= math.floor(b) or b < 0 or b > 2 then
				return
			end
			local def = SkillCatalog.Get(a)
			if not def then
				return
			end
			local curTier = slot.skills[a] or 0
			if b == curTier then
				return
			end
			-- Compute exact SP cost delta server-side without trusting client
			local maxSP = StatFormula.MaxSkillPoints(slot.level)
			local usedNow = SkillCatalog.ComputeUsedPoints(slot.skills)
			local curCost = SkillCatalog.GetTierCost(def, curTier)
			local nextCost = SkillCatalog.GetTierCost(def, b)
			if (usedNow - curCost + nextCost) > maxSP then
				rewardNotify:FireClient(player, "Quest", { text = "Not enough Skill Points!" })
				return
			end
			if b == 0 then
				slot.skills[a] = nil
			else
				slot.skills[a] = b
			end
			PlayerDataService.MarkDirty(player)
			StatEquipmentService.Recalculate(player, false)
			PlayerDataService.PushProfileState(player)
		elseif action == "ResetSkills" then
			table.clear(slot.skills)
			PlayerDataService.MarkDirty(player)
			StatEquipmentService.Recalculate(player, false)
			PlayerDataService.PushProfileState(player)
			rewardNotify:FireClient(player, "Quest", { text = "All Skill Points refunded!" })
		elseif action == "EquipGear" then
			if typeof(a) ~= "string" then
				return
			end
			local def = EquipmentCatalog.Get(a)
			if not def or not slot.ownedGear[a] then
				return
			end
			if def.slot == "Helmet" then
				slot.equipped.helmet = if slot.equipped.helmet == a then nil else a
			elseif def.slot == "Armor" then
				slot.equipped.armor = if slot.equipped.armor == a then nil else a
			elseif def.slot == "Accessory" then
				-- Toggle off if already equipped
				for k, v in slot.equipped.accessories do
					if v == a then
						slot.equipped.accessories[k] = nil
						PlayerDataService.MarkDirty(player)
						StatEquipmentService.Recalculate(player, false)
						PlayerDataService.PushProfileState(player)
						return
					end
				end
				-- Enforce mutual-exclusive group replacement
				if def.exclusiveGroup then
					for k, v in slot.equipped.accessories do
						local other = EquipmentCatalog.Get(v)
						if other and other.exclusiveGroup == def.exclusiveGroup then
							slot.equipped.accessories[k] = a
							PlayerDataService.MarkDirty(player)
							StatEquipmentService.Recalculate(player, false)
							PlayerDataService.PushProfileState(player)
							return
						end
					end
				end
				-- Pick first open accessory slot 1..3 (or replace slot 1)
				local targetKey = "1"
				for i = 1, EquipmentCatalog.AccessorySlots do
					local ks = tostring(i)
					if not slot.equipped.accessories[ks] then
						targetKey = ks
						break
					end
				end
				slot.equipped.accessories[targetKey] = a
			end
			PlayerDataService.MarkDirty(player)
			StatEquipmentService.Recalculate(player, false)
			PlayerDataService.PushProfileState(player)
		elseif action == "UnequipSlot" then
			if typeof(a) ~= "string" then
				return
			end
			if a == "Helmet" then
				slot.equipped.helmet = nil
			elseif a == "Armor" then
				slot.equipped.armor = nil
			elseif a == "Accessory" and typeof(b) == "string" then
				slot.equipped.accessories[b] = nil
			else
				return
			end
			PlayerDataService.MarkDirty(player)
			StatEquipmentService.Recalculate(player, false)
			PlayerDataService.PushProfileState(player)
		end
	end)
end

return StatEquipmentService
