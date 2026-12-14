--!strict
-- Server-Authoritative Mineable Ore Rocks System (pilgrammed-economy-crafting / pilgrammed-world):
--   - Spawns Stone, Copper Ore, and Iron Ore deposits along Bandit Mine walls, mining side branches,
--     chasm floor, and Bandit King's Den perimeter alcoves (coords from BanditMineBuilder.GetOreSites).
--   - Validated server-side via CombatService.RegisterMeleeHitHook: requires Old Pickaxe (or any Pickaxe weapon)
--     with per-node hit rate guard, HP depletion, visual shatter & direct ore drop into player inventory/bag,
--     plus automatic timed respawn!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Net = require(Shared:WaitForChild("Net"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local BanditMineBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("BanditMineBuilder"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

type OreTier = BanditMineBuilder.OreTier

type OreSpec = {
	tier: OreTier,
	tierIndex: number,
	displayName: string,
	maxHp: number,
	rockColor: Color3,
	veinColor: Color3,
	veinMaterial: Enum.Material,
	veinReflectance: number,
	scale: number,
	primaryMin: number,
	primaryMax: number,
	bonusStone: number,
	respawnMin: number,
	respawnMax: number,
}

local ORE_SPECS: { [OreTier]: OreSpec } = {
	Stone = {
		tier = "Stone",
		tierIndex = 1,
		displayName = "Stone Deposit",
		maxHp = 45,
		rockColor = Color3.fromRGB(108, 106, 102),
		veinColor = Color3.fromRGB(168, 166, 158),
		veinMaterial = Enum.Material.Slate,
		veinReflectance = 0.04,
		scale = 1.0,
		primaryMin = 2,
		primaryMax = 4,
		bonusStone = 0,
		respawnMin = 26,
		respawnMax = 36,
	},
	Copper = {
		tier = "Copper",
		tierIndex = 2,
		displayName = "Copper Ore Vein",
		maxHp = 75,
		rockColor = Color3.fromRGB(82, 76, 72),
		veinColor = Color3.fromRGB(218, 128, 66),
		veinMaterial = Enum.Material.Metal,
		veinReflectance = 0.18,
		scale = 1.12,
		primaryMin = 2,
		primaryMax = 3,
		bonusStone = 1,
		respawnMin = 35,
		respawnMax = 46,
	},
	Iron = {
		tier = "Iron",
		tierIndex = 3,
		displayName = "Iron Ore Vein",
		maxHp = 110,
		rockColor = Color3.fromRGB(64, 66, 70),
		veinColor = Color3.fromRGB(204, 212, 224),
		veinMaterial = Enum.Material.Metal,
		veinReflectance = 0.28,
		scale = 1.24,
		primaryMin = 2,
		primaryMax = 3,
		bonusStone = 1,
		respawnMin = 44,
		respawnMax = 58,
	},
}

type OreNode = {
	id: number,
	spec: OreSpec,
	basePos: Vector3,
	yawRad: number,
	state: "Intact" | "Depleted",
	hp: number,
	maxHp: number,
	radius: number,
	model: Model,
	upperParts: { BasePart },
	lastHitAt: number,
	respawnAt: number,
}

local OreMiningService = {}

local nodes: { OreNode } = {}
local lastWrongToolToast: { [Player]: number } = {}
local rng = Random.new(202615)

local function isPickaxeEquipped(player: Player): boolean
	local eq = player:GetAttribute(CombatConfig.AttrEquippedWeapon)
	if typeof(eq) ~= "string" or eq == "" then
		return false
	end
	if eq == "OldPickaxe" then
		return true
	end
	local spec = WeaponCatalog.Get(eq)
	if spec and string.find(spec.classLabel, "Pickaxe", 1, true) ~= nil then
		return true
	end
	return false
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean,
	reflectance: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	p.CanCollide = canCollide
	p.CastShadow = false
	p.Reflectance = reflectance or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildOreNode(parent: Folder, id: number, site: BanditMineBuilder.OreSite): OreNode
	local spec = ORE_SPECS[site.tier] or ORE_SPECS.Stone
	local s = spec.scale
	local yawRad = math.rad(site.yawDeg)
	local cf = CFrame.new(site.pos) * CFrame.Angles(0, yawRad, 0)

	local m = Instance.new("Model")
	m.Name = string.format("OreDeposit_%s_%d", spec.tier, id)
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Flat rubble bed remains visible when depleted so miners recognize the deposit site
	local rubbleBase = makePart(
		m,
		"RubbleBase",
		Vector3.new(4.4 * s, 0.45, 4.0 * s),
		cf * CFrame.new(0, 0.18, 0),
		Color3.fromRGB(62, 58, 54),
		Enum.Material.Slate,
		false
	)
	m.PrimaryPart = rubbleBase

	local upper = Instance.new("Folder")
	upper.Name = "UpperOre"
	upper.Parent = m
	local upperParts: { BasePart } = {}

	local function addChunk(name: string, size: Vector3, relCF: CFrame, col: Color3, mat: Enum.Material, collide: boolean, refl: number?)
		local p = makePart(upper, name, size, cf * relCF, col, mat, collide, refl)
		table.insert(upperParts, p)
	end

	-- Multi-faceted Pilgrammed blocky boulder cluster
	addChunk("RockCore", Vector3.new(3.6 * s, 2.7 * s, 3.2 * s), CFrame.new(0, 1.35 * s, 0) * CFrame.Angles(0.06, 0.18, -0.05), spec.rockColor, Enum.Material.Rock, true)
	addChunk("RockShoulderA", Vector3.new(2.2 * s, 2.0 * s, 2.3 * s), CFrame.new(-1.35 * s, 0.95 * s, 0.75 * s) * CFrame.Angles(-0.14, 0.55, 0.12), spec.rockColor:Lerp(Color3.fromRGB(48, 46, 44), 0.25), Enum.Material.Slate, true)
	addChunk("RockShoulderB", Vector3.new(2.0 * s, 1.65 * s, 2.1 * s), CFrame.new(1.4 * s, 0.8 * s, -0.65 * s) * CFrame.Angles(0.18, -0.45, -0.10), spec.rockColor:Lerp(Color3.fromRGB(130, 124, 116), 0.18), Enum.Material.Rock, true)

	-- Protruding metallic mineral ore veins (clearly readable in torchlight!)
	addChunk("OreVeinTop", Vector3.new(1.55 * s, 1.15 * s, 1.45 * s), CFrame.new(0.25 * s, 2.55 * s, -0.15 * s) * CFrame.Angles(0.22, 0.6, -0.18), spec.veinColor, spec.veinMaterial, false, spec.veinReflectance)
	addChunk("OreVeinFront", Vector3.new(1.25 * s, 1.05 * s, 1.15 * s), CFrame.new(-0.85 * s, 1.55 * s, 1.45 * s) * CFrame.Angles(-0.28, 0.35, 0.24), spec.veinColor, spec.veinMaterial, false, spec.veinReflectance)
	addChunk("OreVeinSide", Vector3.new(1.15 * s, 0.95 * s, 1.25 * s), CFrame.new(1.55 * s, 1.42 * s, 0.55 * s) * CFrame.Angles(0.18, -0.7, 0.32), spec.veinColor, spec.veinMaterial, false, spec.veinReflectance)
	if spec.tier ~= "Stone" then
		addChunk("OreVeinBack", Vector3.new(1.05 * s, 0.95 * s, 1.05 * s), CFrame.new(-0.45 * s, 1.85 * s, -1.35 * s) * CFrame.Angles(0.3, 0.4, -0.25), spec.veinColor, spec.veinMaterial, false, spec.veinReflectance)
	end

	m:SetAttribute("OreTier", spec.tier)
	m:SetAttribute("OreDisplayName", spec.displayName)
	m:SetAttribute("OreState", "Intact")
	m:SetAttribute("OreHp", spec.maxHp)
	m:SetAttribute("OreMaxHp", spec.maxHp)
	m:SetAttribute("OreHitT", 0)
	m.Parent = parent

	return {
		id = id,
		spec = spec,
		basePos = site.pos,
		yawRad = yawRad,
		state = "Intact",
		hp = spec.maxHp,
		maxHp = spec.maxHp,
		radius = 2.35 * s,
		model = m,
		upperParts = upperParts,
		lastHitAt = 0,
		respawnAt = 0,
	}
end

local function setNodeIntact(node: OreNode, intact: boolean)
	node.state = if intact then "Intact" else "Depleted"
	node.hp = if intact then node.maxHp else 0
	node.model:SetAttribute("OreState", node.state)
	node.model:SetAttribute("OreHp", node.hp)
	for _, part in node.upperParts do
		if part.Parent then
			part.Transparency = if intact then 0 else 1
			part.CanQuery = intact
			part.CanCollide = intact and (string.sub(part.Name, 1, 4) == "Rock")
		end
	end
end

local function grantOreLoot(player: Player, spec: OreSpec)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end

	local primaryQty = rng:NextInteger(spec.primaryMin, spec.primaryMax)
	local summaryParts: { string } = {}
	if spec.tier == "Stone" then
		slot.materials.stone += primaryQty
		player:SetAttribute("Mat_Stone", slot.materials.stone)
		table.insert(summaryParts, string.format("+%d Stone (Total: %d)", primaryQty, slot.materials.stone))
	elseif spec.tier == "Copper" then
		slot.materials.copper_ore += primaryQty
		player:SetAttribute("Mat_CopperOre", slot.materials.copper_ore)
		table.insert(summaryParts, string.format("+%d Copper Ore (Total: %d)", primaryQty, slot.materials.copper_ore))
	else
		slot.materials.iron_ore += primaryQty
		player:SetAttribute("Mat_IronOre", slot.materials.iron_ore)
		table.insert(summaryParts, string.format("+%d Iron Ore (Total: %d)", primaryQty, slot.materials.iron_ore))
	end

	if spec.bonusStone > 0 then
		slot.materials.stone += spec.bonusStone
		player:SetAttribute("Mat_Stone", slot.materials.stone)
		table.insert(summaryParts, string.format("+%d Stone", spec.bonusStone))
	end

	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
	rewardNotify:FireClient(player, "Quest", { text = table.concat(summaryParts, ", ") })
end

local function onMeleeSwing(
	player: Player,
	_character: Model,
	originCF: CFrame,
	dir: Vector3,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	damage: number
)
	local now = os.clock()
	local originPos = originCF.Position
	local flatLook = Vector3.new(dir.X, 0, dir.Z)
	flatLook = if flatLook.Magnitude > 1e-4 then flatLook.Unit else Vector3.new(0, 0, -1)
	local hasPick = isPickaxeEquipped(player)

	for _, node in nodes do
		if node.state ~= "Intact" then
			continue
		end
		if (now - node.lastHitAt) < 0.14 then
			continue
		end

		local mid = node.basePos + Vector3.new(0, 1.6, 0)
		local offset = mid - originPos
		if math.abs(offset.Y) > (heightTol + 3.2) then
			continue
		end
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = flat.Magnitude
		local maxReach = reach + node.radius + 2.2
		if dist > maxReach then
			continue
		end
		if dist > node.radius + 0.4 and halfAngleDeg < 180 then
			local cosA = flatLook:Dot(flat / dist)
			local extra = math.deg(math.asin(math.clamp((node.radius + 1.0) / dist, 0, 1)))
			if cosA < math.cos(math.rad(halfAngleDeg + extra)) then
				continue
			end
		end

		local hitPos = mid - flatLook * (node.radius * 0.55)
		if not hasPick then
			node.lastHitAt = now
			combatFeedback:FireClient(player, "OreWrongTool", node.model, hitPos, 0)
			if now - (lastWrongToolToast[player] or -math.huge) >= 2.6 then
				lastWrongToolToast[player] = now
				rewardNotify:FireClient(player, "Quest", { text = "Equip your Old Pickaxe [3] to mine ore deposits!" })
			end
			continue
		end

		node.lastHitAt = now
		local mineDmg = math.max(18, math.floor(damage * 1.45 + 0.5))
		node.hp = math.max(0, node.hp - mineDmg)
		node.model:SetAttribute("OreHp", node.hp)
		node.model:SetAttribute("OreHitT", workspace:GetServerTimeNow())

		combatFeedback:FireAllClients("OreHit", node.model, hitPos, mineDmg)

		if node.hp <= 0 then
			node.respawnAt = now + rng:NextNumber(node.spec.respawnMin, node.spec.respawnMax)
			setNodeIntact(node, false)
			combatFeedback:FireAllClients("OreBreak", node.model, mid, node.spec.tierIndex)
			grantOreLoot(player, node.spec)
		end
	end
end

local started = false

function OreMiningService.Start()
	if started then
		return
	end
	started = true

	local world = workspace:FindFirstChild("HavenbrookWorld")
	if not world then
		return
	end
	local old = world:FindFirstChild("08_MineableOres")
	if old then
		old:Destroy()
	end
	local oreFolder = Instance.new("Folder")
	oreFolder.Name = "08_MineableOres"
	oreFolder.Parent = world

	for idx, site in BanditMineBuilder.GetOreSites() do
		local node = buildOreNode(oreFolder, idx, site)
		table.insert(nodes, node)
	end

	CombatService.RegisterMeleeHitHook(onMeleeSwing)

	Players.PlayerRemoving:Connect(function(p: Player)
		lastWrongToolToast[p] = nil
	end)

	local nextCheckAt = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextCheckAt then
			return
		end
		nextCheckAt = now + 0.5
		for _, node in nodes do
			if node.state == "Depleted" and now >= node.respawnAt then
				setNodeIntact(node, true)
			end
		end
	end)
end

return OreMiningService
