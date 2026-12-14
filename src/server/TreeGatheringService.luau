--!strict
-- Server-Authoritative Varied-Size Choppable Pilgrammed Tree System (pilgrammed-economy-crafting):
--   - Builds iconic Pilgrammed Prairie trees (flared root base, stout bark trunk, angled Y-branches,
--     wide flat-layered blocky canopies, & visible hanging red Apples!) in 4 distinct size tiers:
--       Small (0.68x), Medium (1.00x), Large (1.38x), Giant (1.82x)
--   - Melee weapon swings chop trees cleanly (hooked via CombatService.RegisterMeleeHitHook)
--   - Chopped trees tip smoothly & fall over (leaving a wooden stump), dropping physical collectible
--     Wood Logs & Red Apples scaled proportionally to tree size (bigger tree = way more drops!)
--   - After 35-50s, stumps sprout & regrow into a brand-new randomly sized tree!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local PrairieTerrainBuilder = require(script.Parent:WaitForChild("PrairieTerrainBuilder"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

export type TreeTierName = "Small" | "Medium" | "Large" | "Giant"

type TreeTierSpec = {
	name: TreeTierName,
	displayLabel: string,
	weight: number,
	scale: number,
	trunkH: number,
	trunkW: number,
	canopyW: number,
	maxHp: number,
	woodMin: number,
	woodMax: number,
	appleMin: number,
	appleMax: number,
}

local TIER_LIST: { TreeTierSpec } = {
	{
		name = "Small",
		displayLabel = "Young Tree",
		weight = 26,
		scale = 0.68,
		trunkH = 9.0,
		trunkW = 1.65,
		canopyW = 8.8,
		maxHp = 30,
		woodMin = 2,
		woodMax = 3,
		appleMin = 1,
		appleMax = 1,
	},
	{
		name = "Medium",
		displayLabel = "Prairie Oak",
		weight = 34,
		scale = 1.00,
		trunkH = 13.5,
		trunkW = 2.35,
		canopyW = 13.2,
		maxHp = 55,
		woodMin = 4,
		woodMax = 6,
		appleMin = 1,
		appleMax = 2,
	},
	{
		name = "Large",
		displayLabel = "Tall Oak",
		weight = 24,
		scale = 1.38,
		trunkH = 18.5,
		trunkW = 3.2,
		canopyW = 18.2,
		maxHp = 85,
		woodMin = 7,
		woodMax = 10,
		appleMin = 2,
		appleMax = 3,
	},
	{
		name = "Giant",
		displayLabel = "Giant Great Oak",
		weight = 16,
		scale = 1.82,
		trunkH = 24.5,
		trunkW = 4.3,
		canopyW = 23.8,
		maxHp = 125,
		woodMin = 12,
		woodMax = 16,
		appleMin = 3,
		appleMax = 5,
	},
}

local TIER_BY_NAME: { [string]: TreeTierSpec } = {}
local TOTAL_WEIGHT = 0
for _, spec in TIER_LIST do
	TIER_BY_NAME[spec.name] = spec
	TOTAL_WEIGHT += spec.weight
end

local BARK_MAIN = Color3.fromRGB(66, 46, 32)
local BARK_DARK = Color3.fromRGB(50, 34, 24)
local STUMP_TOP = Color3.fromRGB(154, 122, 80)
local LEAF_A = Color3.fromRGB(56, 108, 56)
local LEAF_B = Color3.fromRGB(46, 94, 48)
local LEAF_C = Color3.fromRGB(72, 124, 64)
local APPLE_RED = Color3.fromRGB(204, 48, 50)
local APPLE_LEAF = Color3.fromRGB(68, 136, 56)

type UpperPartRef = {
	part: BasePart,
	relCF: CFrame,
}

type TreeNode = {
	id: number,
	basePos: Vector3,
	yawRad: number,
	tier: TreeTierSpec,
	state: "Alive" | "Falling" | "Stump",
	hp: number,
	maxHp: number,
	stumpH: number,
	trunkRadius: number,
	model: Model,
	upperFolder: Folder?,
	upperParts: { UpperPartRef },
	cutCF: CFrame,
	fallAxis: Vector3,
	fallDir: Vector3,
	fallStartedAt: number,
	regrowAt: number,
	lastHitBy: Player?,
	lastHitAt: number,
}

type PickupItem = {
	kind: "wood" | "apple",
	amount: number,
	model: Model,
	primary: BasePart,
	basePos: Vector3,
	spawnedAt: number,
	expiresAt: number,
	phase: number,
}

local TreeGatheringService = {}

local treesFolder: Folder? = nil
local dropsFolder: Folder? = nil
local nodes: { TreeNode } = {}
local pickups: { PickupItem } = {}
local rng = Random.new(202607)
local FALL_DURATION = 1.05
local PICKUP_RADIUS = 6.2
local PICKUP_LIFETIME = 48.0
local REGROW_MIN = 35.0
local REGROW_MAX = 50.0

local function pickRandomTier(forcedName: string?): TreeTierSpec
	if forcedName and TIER_BY_NAME[forcedName] then
		return TIER_BY_NAME[forcedName]
	end
	local roll = rng:NextNumber() * TOTAL_WEIGHT
	for _, spec in TIER_LIST do
		roll -= spec.weight
		if roll <= 0 then
			return spec
		end
	end
	return TIER_LIST[2]
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean?,
	castShadow: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	p.CanCollide = if canCollide ~= nil then canCollide else true
	p.CastShadow = if castShadow ~= nil then castShadow else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Build non-blocky stylized RPG tree geometry using clean MeshPart templates from
-- ReplicatedStorage.PrairieFoliageTemplates (PrairieTree_1/2/3), with organic rounded fallback!
-- Permanent tapered cylindrical stump remains on the ground while the stylized Trunk + Canopy + hanging Apples fall cleanly.
local STYLIZED_LEAF_TINTS = {
	Color3.fromRGB(78, 128, 56), -- lush meadow green
	Color3.fromRGB(64, 114, 50), -- deep woodland green
	Color3.fromRGB(96, 142, 62), -- sunlit prairie sage-green
}
local STYLIZED_BARK_TINTS = {
	Color3.fromRGB(92, 66, 46),
	Color3.fromRGB(78, 56, 40),
	Color3.fromRGB(102, 74, 52),
}

local function getStylizedTreeTemplate(variantIdx: number): Model?
	local folder = ReplicatedStorage:FindFirstChild("PrairieFoliageTemplates")
	if not folder then
		return nil
	end
	local idx = ((variantIdx - 1) % 3) + 1
	local tmpl = folder:FindFirstChild("PrairieTree_" .. tostring(idx))
	if tmpl and tmpl:IsA("Model") then
		return tmpl
	end
	return nil
end

local function populateTreeGeometry(node: TreeNode)
	-- Clear any previous stump or upper assembly
	for _, ch in node.model:GetChildren() do
		ch:Destroy()
	end
	table.clear(node.upperParts)

	local spec = node.tier
	local s = spec.scale
	local stumpH = 1.55 * s
	local trunkW = spec.trunkW
	local upperH = spec.trunkH - stumpH
	local canW = spec.canopyW
	-- Sink base slightly (-0.45) so stumps & roots hug rolling smooth terrain slopes with zero gap!
	local cf = CFrame.new(node.basePos - Vector3.new(0, 0.45, 0)) * CFrame.Angles(0, node.yawRad, 0)
	local cutCF = cf * CFrame.new(0, stumpH + 0.45, 0)

	node.stumpH = stumpH
	node.trunkRadius = math.max(1.15, trunkW * 0.62)
	node.cutCF = cutCF
	node.maxHp = spec.maxHp
	node.hp = spec.maxHp
	node.state = "Alive"

	local barkCol = STYLIZED_BARK_TINTS[(node.id % #STYLIZED_BARK_TINTS) + 1]
	local leafCol = STYLIZED_LEAF_TINTS[(node.id % #STYLIZED_LEAF_TINTS) + 1]

	-- Permanent Non-Blocky Tapered Cylindrical Ground Stump + Root Flare (remains when tree falls!)
	local stumpRad = math.max(1.05, trunkW * 0.66)
	local rootFlare = makePart(
		node.model,
		"StumpRootFlare",
		Vector3.new(stumpH * 0.62, stumpRad * 2.15, stumpRad * 2.15),
		cf * CFrame.new(0, stumpH * 0.30, 0) * CFrame.Angles(0, 0, math.rad(90)),
		BARK_DARK,
		Enum.Material.Wood,
		true,
		true
	)
	rootFlare.Shape = Enum.PartType.Cylinder

	local stump = makePart(
		node.model,
		"StumpTrunk",
		Vector3.new(stumpH + 0.45, stumpRad * 1.68, stumpRad * 1.68),
		cf * CFrame.new(0, (stumpH + 0.45) * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		barkCol,
		Enum.Material.Wood,
		true,
		true
	)
	stump.Shape = Enum.PartType.Cylinder

	local cutRing = makePart(
		node.model,
		"StumpCutRing",
		Vector3.new(0.14, stumpRad * 1.44, stumpRad * 1.44),
		cf * CFrame.new(0, stumpH + 0.43, 0) * CFrame.Angles(0, 0, math.rad(90)),
		STUMP_TOP,
		Enum.Material.WoodPlanks,
		false,
		false
	)
	cutRing.Shape = Enum.PartType.Cylinder
	node.model.PrimaryPart = stump

	-- Upper Felling Assembly (tips & falls over cleanly around cutCF!)
	local upper = Instance.new("Folder")
	upper.Name = "UpperTree"
	upper.Parent = node.model
	node.upperFolder = upper

	local tmpl = getStylizedTreeTemplate(node.id)
	local appleAnchorY = upperH - 1.0 * s
	local appleSpreadRad = canW * 0.34

	if tmpl then
		local cl = tmpl:Clone()
		-- Scale stylized tree naturally across the 4 tiers (Small ~15.5, Medium ~21.5, Large ~27.5, Giant ~34.5 studs)
		local targetHeight = math.clamp(spec.trunkH * 1.56, 14.5, 36.0)
		cl:ScaleTo(targetHeight / 20.0)
		-- Place slightly into stump base so seamless stylized trunk emerges directly out of ground!
		local tiltX = math.rad(((node.id * 17) % 7) - 3)
		local tiltZ = math.rad(((node.id * 29) % 7) - 3)
		local treeWorldCF = cf * CFrame.new(0, 0.15, 0) * CFrame.Angles(tiltX, 0, tiltZ)
		cl:PivotTo(treeWorldCF)

		local canopyPart: BasePart? = nil
		for _, desc in cl:GetChildren() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				local isCanopy = string.find(string.lower(desc.Name), "canopy", 1, true) ~= nil
				if isCanopy then
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
					desc.CastShadow = true
					desc.Material = Enum.Material.LeafyGrass
					desc.Color = leafCol
					canopyPart = desc
				else
					desc.CanCollide = true
					desc.CanQuery = true
					desc.CanTouch = false
					desc.CastShadow = true
					desc.Material = Enum.Material.Wood
					desc.Color = barkCol
				end
				desc.Parent = upper
				table.insert(node.upperParts, {
					part = desc,
					relCF = cutCF:ToObjectSpace(desc.CFrame),
				})
			end
		end
		if canopyPart then
			local relCanopy = cutCF:ToObjectSpace(canopyPart.CFrame).Position
			appleAnchorY = relCanopy.Y - canopyPart.Size.Y * 0.30
			appleSpreadRad = math.min(canopyPart.Size.X, canopyPart.Size.Z) * 0.30
		end
		cl:Destroy()
	else
		-- Clean organic non-blocky procedural fallback (cylindrical trunk + layered rounded Ball canopy clusters!)
		local function addUpper(name: string, size: Vector3, relCF: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType, collide: boolean?, shadow: boolean?)
			local p = makePart(upper, name, size, cutCF * relCF, col, mat, collide, shadow)
			p.Shape = shape
			table.insert(node.upperParts, { part = p, relCF = relCF })
		end

		addUpper("TrunkUpper", Vector3.new(upperH, trunkW * 0.92, trunkW * 0.92), CFrame.new(0, upperH * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), barkCol, Enum.Material.Wood, Enum.PartType.Cylinder, true, true)
		local crownY = upperH + 1.8 * s
		local puffs = {
			{ x = 0, y = crownY + 2.2 * s, z = 0, r = canW * 0.52, col = leafCol },
			{ x = canW * 0.28, y = crownY, z = canW * 0.14, r = canW * 0.42, col = LEAF_A },
			{ x = -canW * 0.28, y = crownY + 0.4 * s, z = -canW * 0.16, r = canW * 0.44, col = LEAF_B },
			{ x = 0.08 * canW, y = crownY + 0.2 * s, z = -canW * 0.28, r = canW * 0.38, col = LEAF_C },
			{ x = -0.10 * canW, y = crownY - 0.2 * s, z = canW * 0.28, r = canW * 0.38, col = leafCol },
		}
		for idx, pf in puffs do
			addUpper("CanopyPuff_" .. tostring(idx), Vector3.new(pf.r, pf.r * 0.78, pf.r), CFrame.new(pf.x, pf.y, pf.z), pf.col, Enum.Material.LeafyGrass, Enum.PartType.Ball, false, true)
		end
		appleAnchorY = crownY - canW * 0.18
	end

	-- Hanging bright red Apples peeking cleanly beneath the organic stylized canopy underside!
	local appleVisCount = if spec.name == "Giant" then 4 elseif spec.name == "Large" then 3 elseif spec.name == "Medium" then 2 else 1
	local appleSz = math.clamp(0.88 * s, 0.72, 1.32)
	for a = 1, appleVisCount do
		local ang = (a / appleVisCount) * math.pi * 2 + (node.id * 0.7)
		local ax = math.cos(ang) * appleSpreadRad
		local az = math.sin(ang) * appleSpreadRad
		local ay = appleAnchorY - appleSz * 0.25
		local ap = makePart(upper, "HangingApple" .. tostring(a), Vector3.new(appleSz, appleSz, appleSz), cutCF * CFrame.new(ax, ay, az), APPLE_RED, Enum.Material.SmoothPlastic, false, false)
		ap.Shape = Enum.PartType.Ball
		table.insert(node.upperParts, { part = ap, relCF = CFrame.new(ax, ay, az) })
	end

	node.model:SetAttribute("TreeTier", spec.name)
	node.model:SetAttribute("TreeLabel", spec.displayLabel)
	node.model:SetAttribute("TreeHp", node.hp)
	node.model:SetAttribute("TreeMaxHp", node.maxHp)
	node.model:SetAttribute("TreeState", "Alive")
end

-- Spawn physical glowing collectible Wood Logs & Red Apples around the fallen tree!
local function spawnDropPickup(kind: "wood" | "apple", amount: number, pos: Vector3)
	if not dropsFolder then
		return
	end
	local gy = PrairieTerrainBuilder.SampleWalkableGround(pos.X, pos.Z)
	local groundY = if gy then gy else pos.Y
	local spawnPos = Vector3.new(pos.X, groundY + 1.15, pos.Z)

	local m = Instance.new("Model")
	m.Name = if kind == "wood" then "Drop_Wood" else "Drop_Apple"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local primary: Part
	if kind == "wood" then
		primary = makePart(m, "WoodLog", Vector3.new(1.05, 0.95, 2.35), CFrame.new(spawnPos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), Color3.fromRGB(142, 92, 52), Enum.Material.Wood, false, false)
		makePart(m, "WoodEnd", Vector3.new(0.82, 0.75, 2.42), primary.CFrame, STUMP_TOP, Enum.Material.WoodPlanks, false, false)
	else
		primary = makePart(m, "AppleBody", Vector3.new(1.15, 1.15, 1.15), CFrame.new(spawnPos), APPLE_RED, Enum.Material.SmoothPlastic, false, false)
		primary.Shape = Enum.PartType.Ball
		makePart(m, "AppleLeaf", Vector3.new(0.45, 0.25, 0.35), CFrame.new(spawnPos + Vector3.new(0.18, 0.62, 0)) * CFrame.Angles(0, 0, math.rad(-25)), APPLE_LEAF, Enum.Material.Grass, false, false)
	end

	-- Crisp floating Pilgrammed pickup label
	local bb = Instance.new("BillboardGui")
	bb.Name = "DropLabel"
	bb.Adornee = primary
	bb.Size = UDim2.fromOffset(110, 26)
	bb.StudsOffset = Vector3.new(0, 1.55, 0)
	bb.MaxDistance = 42
	bb.Parent = primary

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Bodoni
	lbl.TextSize = 13
	lbl.TextColor3 = if kind == "wood" then Color3.fromRGB(246, 212, 146) else Color3.fromRGB(255, 134, 134)
	lbl.Text = if kind == "wood"
		then ("+" .. tostring(amount) .. " Wood")
		else ("+" .. tostring(amount) .. " Apple")
	lbl.Parent = bb
	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 1.6
	st.Parent = lbl

	m.PrimaryPart = primary
	m.Parent = dropsFolder

	local now = os.clock()
	table.insert(pickups, {
		kind = kind,
		amount = amount,
		model = m,
		primary = primary,
		basePos = spawnPos,
		spawnedAt = now,
		expiresAt = now + PICKUP_LIFETIME,
		phase = rng:NextNumber(0, math.pi * 2),
	})
end

local function spawnTreeLoot(node: TreeNode)
	local spec = node.tier
	local totalWood = rng:NextInteger(spec.woodMin, spec.woodMax)
	local totalApples = rng:NextInteger(spec.appleMin, spec.appleMax)

	-- Bundle Wood into 2..5 physical logs so Giant trees shower rich drops cleanly without part bloat!
	local woodBundles = if spec.name == "Giant" then 5 elseif spec.name == "Large" then 4 elseif spec.name == "Medium" then 3 else 2
	local basePerBundle = math.max(1, math.floor(totalWood / woodBundles))
	local remWood = totalWood - basePerBundle * woodBundles

	for i = 1, woodBundles do
		local qty = basePerBundle + (if i <= remWood then 1 else 0)
		local along = (i / (woodBundles + 1)) * (spec.trunkH * 0.72) + 2.5
		local side = rng:NextNumber(-3.2, 3.2)
		local perp = Vector3.new(-node.fallDir.Z, 0, node.fallDir.X)
		local dropPos = node.basePos + node.fallDir * along + perp * side
		spawnDropPickup("wood", qty, dropPos)
	end

	-- Scatter Red Apples right around where the fallen canopy crashes down!
	local canopyImpact = node.basePos + node.fallDir * (spec.trunkH * 0.86)
	for _ = 1, totalApples do
		local ang = rng:NextNumber(0, math.pi * 2)
		local rad = rng:NextNumber(1.8, spec.canopyW * 0.42)
		local dropPos = canopyImpact + Vector3.new(math.cos(ang) * rad, 0, math.sin(ang) * rad)
		spawnDropPickup("apple", 1, dropPos)
	end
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

	for _, node in nodes do
		if node.state ~= "Alive" then
			continue
		end
		-- Rate-guard per tree hit (prevents multi-tick spin from insta-deleting a tree on 1 frame)
		if (now - node.lastHitAt) < 0.14 then
			continue
		end

		local trunkMid = node.basePos + Vector3.new(0, 3.2, 0)
		local offset = trunkMid - originPos
		if math.abs(offset.Y) > (heightTol + 4.5) then
			continue
		end
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dist = flat.Magnitude
		local maxReach = reach + node.trunkRadius + 2.6
		if dist > maxReach then
			continue
		end
		if dist > node.trunkRadius + 0.5 and halfAngleDeg < 180 then
			local cosA = flatLook:Dot(flat / dist)
			local extra = math.deg(math.asin(math.clamp((node.trunkRadius + 1.2) / dist, 0, 1)))
			if cosA < math.cos(math.rad(halfAngleDeg + extra)) then
				continue
			end
		end

		node.lastHitAt = now
		node.lastHitBy = player
		local chopDmg = math.max(12, math.floor(damage + 0.5))
		node.hp = math.max(0, node.hp - chopDmg)
		node.model:SetAttribute("TreeHp", node.hp)
		node.model:SetAttribute("TreeHitT", workspace:GetServerTimeNow())

		local hitPos = node.basePos + Vector3.new(0, 3.4, 0) - flatLook * (node.trunkRadius * 0.7)
		combatFeedback:FireAllClients("TreeHit", node.model, hitPos, chopDmg)

		if node.hp <= 0 then
			node.state = "Falling"
			node.fallStartedAt = now
			-- Fall cleanly AWAY from the chopping player!
			local away = Vector3.new(node.basePos.X - originPos.X, 0, node.basePos.Z - originPos.Z)
			local fallDir = if away.Magnitude > 1e-3 then away.Unit else flatLook
			node.fallDir = fallDir
			-- Horizontal axis perpendicular to fallDir so positive rotation tips +Y toward fallDir
			node.fallAxis = Vector3.new(0, 1, 0):Cross(fallDir).Unit
			node.model:SetAttribute("TreeState", "Falling")

			-- Disable upper collision immediately during fall so players are never flung/trapped!
			for _, ref in node.upperParts do
				ref.part.CanCollide = false
				ref.part.CanQuery = false
			end
		end
	end
end

local function collectPickup(player: Player, item: PickupItem)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end
	if item.kind == "wood" then
		slot.materials.wood += item.amount
		player:SetAttribute("Mat_Wood", slot.materials.wood)
		rewardNotify:FireClient(player, "Quest", { text = "+" .. tostring(item.amount) .. " Wood (Total: " .. tostring(slot.materials.wood) .. ")" })
	else
		slot.materials.apple += item.amount
		player:SetAttribute("Mat_Apple", slot.materials.apple)
		rewardNotify:FireClient(player, "Quest", { text = "+" .. tostring(item.amount) .. " Apple (Press G to eat +20 HP)" })
	end
	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
end

local started = false

function TreeGatheringService.Start()
	if started then
		return
	end
	started = true

	local world = workspace:FindFirstChild("HavenbrookWorld")
	if not world then
		return
	end

	local oldTrees = world:FindFirstChild("06_ChoppableTrees")
	if oldTrees then
		oldTrees:Destroy()
	end
	local tf = Instance.new("Folder")
	tf.Name = "06_ChoppableTrees"
	tf.Parent = world
	treesFolder = tf

	local oldDrops = world:FindFirstChild("07_TreeDrops")
	if oldDrops then
		oldDrops:Destroy()
	end
	local df = Instance.new("Folder")
	df.Name = "07_TreeDrops"
	df.Parent = world
	dropsFolder = df

	-- Spawn ~70 varied-size choppable Pilgrammed trees flush across the expanded world!
	local sites = PrairieTerrainBuilder.GetTreeSites()
	local nextId = 1
	for _, site in sites do
		local gy = PrairieTerrainBuilder.SampleWalkableGround(site.x, site.z)
		if gy and gy >= 3.5 and gy <= 28.0 then
			local m = Instance.new("Model")
			m.Name = "ChoppableTree_" .. tostring(nextId)
			m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
			m.Parent = tf

			local tier = pickRandomTier(site.forcedTier)
			local node: TreeNode = {
				id = nextId,
				basePos = Vector3.new(site.x, gy, site.z),
				yawRad = rng:NextNumber(0, math.pi * 2),
				tier = tier,
				state = "Alive",
				hp = tier.maxHp,
				maxHp = tier.maxHp,
				stumpH = 1.55,
				trunkRadius = tier.trunkW * 0.65,
				model = m,
				upperFolder = nil,
				upperParts = {},
				cutCF = CFrame.new(site.x, gy + 1.55, site.z),
				fallAxis = Vector3.new(1, 0, 0),
				fallDir = Vector3.new(0, 0, 1),
				fallStartedAt = 0,
				regrowAt = 0,
				lastHitBy = nil,
				lastHitAt = 0,
			}
			populateTreeGeometry(node)
			table.insert(nodes, node)
			nextId += 1
		end
	end

	CombatService.RegisterMeleeHitHook(onMeleeSwing)

	-- Single shared Heartbeat driving timber fall, random-size regrowth, & physical pickup bob + collection!
	RunService.Heartbeat:Connect(function()
		local now = os.clock()

		-- 1. Step falling trees & stump regrowth
		for _, node in nodes do
			if node.state == "Falling" then
				local u = math.clamp((now - node.fallStartedAt) / FALL_DURATION, 0, 1)
				-- Realistic gravity acceleration (u^2) tipping 86 degrees around the stump cut line!
				local angle = (u * u) * math.rad(86)
				local pivotRot = CFrame.fromAxisAngle(node.fallAxis, angle)
				local rotatedCut = CFrame.new(node.cutCF.Position) * pivotRot * (node.cutCF - node.cutCF.Position)
				for _, ref in node.upperParts do
					ref.part.CFrame = rotatedCut * ref.relCF
				end
				if u >= 1 then
					node.state = "Stump"
					node.regrowAt = now + rng:NextNumber(REGROW_MIN, REGROW_MAX)
					node.model:SetAttribute("TreeState", "Stump")
					local impactPos = node.basePos + node.fallDir * (node.tier.trunkH * 0.72) + Vector3.new(0, 1.5, 0)
					combatFeedback:FireAllClients("TreeFell", node.model, impactPos, node.tier.scale)
					spawnTreeLoot(node)
					if node.upperFolder then
						node.upperFolder:Destroy()
						node.upperFolder = nil
					end
					table.clear(node.upperParts)
				end
			elseif node.state == "Stump" and now >= node.regrowAt then
				-- Regrow with a BRAND-NEW randomized Size Tier (Small / Medium / Large / Giant)!
				node.tier = pickRandomTier(nil)
				node.yawRad = rng:NextNumber(0, math.pi * 2)
				populateTreeGeometry(node)
			end
		end

		-- 2. Animate bobbing Wood & Apple drops + server-authoritative proximity auto-pickup
		if #pickups > 0 then
			local playerRoots: { { player: Player, pos: Vector3 } } = {}
			for _, p in Players:GetPlayers() do
				local ch = p.Character
				local hum = if ch then ch:FindFirstChildOfClass("Humanoid") else nil
				local hrp = if hum then hum.RootPart else nil
				if hum and hum.Health > 0 and hrp then
					table.insert(playerRoots, { player = p, pos = hrp.Position })
				end
			end

			local idx = 1
			while idx <= #pickups do
				local item = pickups[idx]
				local remove = false
				if not item.model.Parent or now >= item.expiresAt then
					remove = true
				else
					-- Smooth gentle bob & spin
					local age = now - item.spawnedAt
					local bobY = math.sin(age * 3.4 + item.phase) * 0.24
					local rotCF = CFrame.new(item.basePos + Vector3.new(0, bobY, 0)) * CFrame.Angles(0, age * 1.4 + item.phase, 0)
					item.model:PivotTo(rotCF)

					-- Allow pickup after 0.35s pop-in so players see the drops scatter cleanly first
					if age >= 0.35 then
						for _, pr in playerRoots do
							if (pr.pos - item.basePos).Magnitude <= PICKUP_RADIUS then
								collectPickup(pr.player, item)
								remove = true
								break
							end
						end
					end
				end

				if remove then
					if item.model.Parent then
						item.model:Destroy()
					end
					table.remove(pickups, idx)
				else
					idx += 1
				end
			end
		end
	end)
end

return TreeGatheringService
