--!strict
-- Authentic Pilgrammed Big Bay & Dojo's Approach Biome Builder (Phase 1 Overworld Overhaul).
-- Matched directly to Pilgrammed reference photos:
--   BigBay.png, Bay1.png, Bay2.png, Bay3.png, Bay4.png, Bay5.png, Dojo's Approach.png
--   + wiki lore (big_bay.md, dojo_s_approach.md, jared.md) & pilgrammed-world standards:
--   - Swimmable Roblox Terrain Water basin (cobalt blue, zero overlap with CoastalSea)
--   - Stepped matte-Slate cliffs with thin dark-olive grass caps & 2 natural openings from The Prairie
--   - Wide pale olive-beige crescent beach with 5 smoldering cannonball craters, 3 dark-wood house ruins,
--     Campfire, Standard Boat Dock, & 16 vertical-trunk cross-frond Pilgrammed Palm Trees
--   - Jared's dark-plank house tucked against the West cliff (housing big_bay_mirror + bed_big_bay_inn)
--     with low dark-plank pier & sitting NPC Jared
--   - Two full-scale dark-timber voxel Pirate Ships moored offshore (bare twin masts + cross-yards, climbable)
--   - Northern Headland (Mondo Squid grass+sand arena), 3-tier climbable Redbird Slate Spire, Volcano Portal,
--     and Persistent distant pillared sea monument silhouette on the horizon
--   - Western multi-tier Slate cliff climb -> Broken House (bed_big_bay_dojo) & Ore Deposits -> Dojo's Approach hall

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PM = require(script.Parent:WaitForChild("PilgrammedMaterials"))
local C = PM.BigBay

local makePart = PM.MakePart
local makeWedge = PM.MakeWedge
local buildCliff = PM.BuildCliffBlock
local buildRamp = PM.BuildSlopeRamp

export type BigBayBuildResult = {
	bedPrompts: { [string]: ProximityPrompt },
}

local BigBayBuilder = {}

-- Signature Pilgrammed Palm Tree (BigBay.png, Bay2-3.png, Bay5.png):
-- Straight 3-segment dark-wood trunk + 4 thick boxy fronds in a crisp "+" cross + coconuts
local function buildPilgrammedPalm(parent: Instance, pos: Vector3, height: number, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = "PilgrammedPalm"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local baseH = height * 0.24
	local midH = height * 0.36
	local topH = height * 0.40

	-- Stepped straight dark trunk
	makePart(m, "TrunkBase", Vector3.new(2.6, baseH, 2.6), cf * CFrame.new(0, baseH * 0.5, 0), C.PalmTrunk, Enum.Material.Wood, true, true)
	makePart(m, "TrunkMid", Vector3.new(2.0, midH, 2.0), cf * CFrame.new(0, baseH + midH * 0.5, 0), C.PalmTrunk, Enum.Material.Wood, true, true)
	makePart(m, "TrunkTop", Vector3.new(1.5, topH, 1.5), cf * CFrame.new(0, baseH + midH + topH * 0.5, 0), C.PalmTrunk, Enum.Material.Wood, true, true)

	local crownY = height
	-- Blocky central crown cap
	makePart(m, "Crown", Vector3.new(3.2, 1.4, 3.2), cf * CFrame.new(0, crownY + 0.4, 0), C.PalmFrond, Enum.Material.Grass, false, true)

	-- 4 thick boxy Pilgrammed "+" fronds slightly drooping downward
	local frondLen = math.clamp(height * 0.52, 6.8, 9.4)
	for i = 0, 3 do
		local ang = math.rad(i * 90)
		local frondCF = cf * CFrame.new(0, crownY + 0.25, 0) * CFrame.Angles(0, ang, 0) * CFrame.Angles(math.rad(-14), 0, 0) * CFrame.new(0, 0, -frondLen * 0.52)
		makePart(m, "Frond" .. tostring(i), Vector3.new(2.6, 0.85, frondLen), frondCF, C.PalmFrond, Enum.Material.Grass, false, true)
	end

	-- 2 blocky coconuts tucked under the crown (big_bay.md fruit lore)
	makePart(m, "CoconutA", Vector3.new(1.1, 1.1, 1.1), cf * CFrame.new(1.05, crownY - 0.85, 0.85), C.Coconut, Enum.Material.Wood, false, false)
	makePart(m, "CoconutB", Vector3.new(1.05, 1.05, 1.05), cf * CFrame.new(-0.95, crownY - 0.95, -0.8), C.Coconut, Enum.Material.Wood, false, false)

	m.Parent = parent
end

BigBayBuilder.BuildPalmTree = buildPilgrammedPalm

-- Smoldering cannonball impact crater on the beach (BigBay.png)
local function buildCannonCrater(parent: Instance, name: string, pos: Vector3, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	-- Stepped dark scorched ash & blasted plank patches
	makePart(m, "ScorchCore", Vector3.new(4.6, 0.24, 4.6), cf * CFrame.new(0, 0.10, 0), C.WoodDeep, Enum.Material.WoodPlanks, false, false)
	makePart(m, "ScorchRimA", Vector3.new(2.8, 0.20, 2.4), cf * CFrame.new(2.4, 0.08, -1.6), C.ScorchAsh, Enum.Material.Ground, false, false)
	makePart(m, "ScorchRimB", Vector3.new(2.2, 0.20, 2.0), cf * CFrame.new(-2.1, 0.08, 1.8), C.ScorchAsh, Enum.Material.Ground, false, false)

	-- Lodged black cast-iron cannonball
	local ball = Instance.new("Part")
	ball.Name = "Cannonball"
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = true
	ball.CanTouch = false
	ball.Size = Vector3.new(2.4, 2.4, 2.4)
	ball.CFrame = cf * CFrame.new(0, 0.85, 0)
	ball.Color = C.CannonIron
	ball.Material = Enum.Material.Metal
	ball.Parent = m
	CollectionService:AddTag(ball, "BayCannonSmoke")

	m.Parent = parent
end

-- Destroyed dark-wood beach house ruin with scattered planks (BigBay.png, Bay3.png)
local function buildDestroyedHouseRuin(parent: Instance, name: string, pos: Vector3, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(m, "RuinFloor", Vector3.new(11.5, 0.6, 9.5), cf * CFrame.new(0, 0.3, 0), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	-- Jagged partially standing dark walls
	makePart(m, "WallBack", Vector3.new(11.2, 6.2, 1.0), cf * CFrame.new(0, 3.4, -4.2), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallBackGap", Vector3.new(4.4, 2.2, 1.0), cf * CFrame.new(-3.0, 7.2, -4.2), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallLeftLow", Vector3.new(1.0, 5.4, 8.2), cf * CFrame.new(-5.2, 3.0, 0), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightStub", Vector3.new(1.0, 3.2, 4.6), cf * CFrame.new(5.2, 1.9, -2.0), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallFrontStub", Vector3.new(3.8, 3.4, 1.0), cf * CFrame.new(-3.4, 2.0, 4.2), C.WoodCharred, Enum.Material.WoodPlanks, true, true)

	-- Scattered broken dark planks around the blast radius
	for idx, pl in {
		{ 6.8, 2.4, 24, 4.2 },
		{ 8.2, -1.5, -18, 3.6 },
		{ 2.5, 6.2, 42, 4.6 },
		{ -1.8, 6.8, -32, 3.4 },
		{ -7.4, 3.2, 14, 3.8 },
		{ 4.6, 5.4, 72, 2.8 },
	} do
		makePart(
			m,
			"DebrisPlank" .. tostring(idx),
			Vector3.new(pl[4], 0.32, 0.95),
			cf * CFrame.new(pl[1], 0.16, pl[2]) * CFrame.Angles(0, math.rad(pl[3]), 0),
			C.WoodDeep,
			Enum.Material.WoodPlanks,
			false,
			false
		)
	end

	m.Parent = parent
end

-- Interactive Pilgrammed Bed prop (returns ProximityPrompt bound to WorldTravelService)
local function buildInteractiveBed(parent: Instance, bedDef: WorldZones.BedDef, floorY: number, yawDeg: number): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "Bed_" .. bedDef.id
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(bedDef.interactPos.X, floorY, bedDef.interactPos.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(m, "Frame", Vector3.new(4.4, 1.0, 7.6), cf * CFrame.new(0, 0.6, 0), C.WoodDeep, Enum.Material.Wood, true, true)
	makePart(m, "Headboard", Vector3.new(4.6, 2.6, 0.55), cf * CFrame.new(0, 1.4, -3.6), C.WoodCharred, Enum.Material.Wood, true, true)
	local mattress = makePart(m, "Mattress", Vector3.new(4.0, 0.75, 6.8), cf * CFrame.new(0, 1.45, 0.1), Color3.fromRGB(224, 218, 206), Enum.Material.Fabric, true, false)
	makePart(m, "Blanket", Vector3.new(4.1, 0.45, 4.5), cf * CFrame.new(0, 1.72, 1.25), Color3.fromRGB(168, 56, 52), Enum.Material.Fabric, false, false)
	makePart(m, "Pillow", Vector3.new(2.8, 0.55, 1.4), cf * CFrame.new(0, 1.95, -2.3), Color3.fromRGB(242, 240, 234), Enum.Material.Fabric, false, false)

	PM.AttachBillboard(mattress, bedDef.displayName, "Set Spawn [E]", Color3.fromRGB(255, 224, 128), 2.8)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BedPrompt"
	prompt.ActionText = "Set Spawn"
	prompt.ObjectText = bedDef.displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("BedId", bedDef.id)
	prompt.Parent = mattress

	m.Parent = parent
	return prompt
end

-- Simple R6-proportioned static landmark NPC (Jared sitting, Kai Guy standing)
local function buildStaticR6Npc(
	parent: Instance,
	name: string,
	title: string,
	subtitle: string,
	accent: Color3,
	cf: CFrame,
	opts: {
		skin: Color3,
		shirt: Color3,
		vest: Color3?,
		pants: Color3,
		hair: Color3,
		sitting: boolean?,
		headband: Color3?,
	}
)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local sit = opts.sitting == true
	local torsoY = if sit then 1.0 else 3.0
	local torso = makePart(m, "Torso", Vector3.new(2.0, 2.0, 1.0), cf * CFrame.new(0, torsoY, 0), opts.shirt, Enum.Material.SmoothPlastic, true, true)
	if opts.vest then
		makePart(m, "Vest", Vector3.new(2.08, 1.6, 1.08), cf * CFrame.new(0, torsoY + 0.05, 0), opts.vest, Enum.Material.Fabric, false, false)
	end

	local head = makePart(m, "Head", Vector3.new(1.3, 1.3, 1.3), cf * CFrame.new(0, torsoY + 1.65, 0), opts.skin, Enum.Material.SmoothPlastic, false, true)
	makePart(m, "HairTop", Vector3.new(1.42, 0.55, 1.42), cf * CFrame.new(0, torsoY + 2.22, -0.05), opts.hair, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "HairBack", Vector3.new(1.38, 1.0, 0.38), cf * CFrame.new(0, torsoY + 1.72, -0.62), opts.hair, Enum.Material.SmoothPlastic, false, false)
	if opts.headband then
		makePart(m, "Headband", Vector3.new(1.38, 0.28, 1.38), cf * CFrame.new(0, torsoY + 2.02, 0), opts.headband, Enum.Material.Fabric, false, false)
	end

	-- Eyes on +Z front face (local -Z is CFrame LookVector; build facing -Z)
	makePart(m, "EyeL", Vector3.new(0.18, 0.22, 0.08), cf * CFrame.new(-0.28, torsoY + 1.74, -0.66), Color3.fromRGB(24, 24, 28), Enum.Material.SmoothPlastic, false, false)
	makePart(m, "EyeR", Vector3.new(0.18, 0.22, 0.08), cf * CFrame.new(0.28, torsoY + 1.74, -0.66), Color3.fromRGB(24, 24, 28), Enum.Material.SmoothPlastic, false, false)

	-- Arms
	makePart(m, "ArmL", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(-1.5, torsoY, 0), opts.skin, Enum.Material.SmoothPlastic, false, true)
	makePart(m, "ArmR", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(1.5, torsoY, 0), opts.skin, Enum.Material.SmoothPlastic, false, true)

	if sit then
		-- Legs extended forward & bent down over pier edge (Bay4.png Jared pose!)
		makePart(m, "ThighL", Vector3.new(0.95, 0.95, 1.4), cf * CFrame.new(-0.52, 0.45, -1.0), opts.pants, Enum.Material.SmoothPlastic, false, true)
		makePart(m, "ThighR", Vector3.new(0.95, 0.95, 1.4), cf * CFrame.new(0.52, 0.45, -1.0), opts.pants, Enum.Material.SmoothPlastic, false, true)
		makePart(m, "ShinL", Vector3.new(0.92, 1.5, 0.92), cf * CFrame.new(-0.52, -0.45, -1.55), opts.pants, Enum.Material.SmoothPlastic, false, false)
		makePart(m, "ShinR", Vector3.new(0.92, 1.5, 0.92), cf * CFrame.new(0.52, -0.45, -1.55), opts.pants, Enum.Material.SmoothPlastic, false, false)
	else
		makePart(m, "LegL", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(-0.52, 1.0, 0), opts.pants, Enum.Material.SmoothPlastic, false, true)
		makePart(m, "LegR", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(0.52, 1.0, 0), opts.pants, Enum.Material.SmoothPlastic, false, true)
	end

	PM.AttachBillboard(head, title, subtitle, accent, 2.4)
	m.PrimaryPart = torso
	m.Parent = parent
end

-- Authentic Pilgrammed Dark-Timber Voxel Pirate Ship (BigBay.png & Bay5.png):
-- Stepped blocky hull, open deck, dual stern stairs, 2 tall masts with bare horizontal cross-yards (no sails!)
local function buildPirateShip(parent: Instance, name: string, shipCF: CFrame, scale: number, captainName: string?)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local s = scale
	local L = 46 * s -- hull length along Z (bow = -Z, stern = +Z)
	local W = 20 * s -- hull beam along X

	-- Stepped voxel lower & main hull (exact silhouette of Bay5.png)
	makePart(m, "KeelCore", Vector3.new(W * 0.72, 4.5 * s, L * 0.76), shipCF * CFrame.new(0, -1.2 * s, 0), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	makePart(m, "HullMid", Vector3.new(W, 6.2 * s, L * 0.72), shipCF * CFrame.new(0, 2.6 * s, 1.0 * s), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	-- Tapered stepped bow sections (-Z)
	makePart(m, "BowStep1", Vector3.new(W * 0.76, 6.4 * s, 7.5 * s), shipCF * CFrame.new(0, 2.8 * s, -L * 0.42), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "BowStep2", Vector3.new(W * 0.46, 6.6 * s, 5.5 * s), shipCF * CFrame.new(0, 3.0 * s, -L * 0.54), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "BowspritTip", Vector3.new(3.2 * s, 2.4 * s, 4.2 * s), shipCF * CFrame.new(0, 5.2 * s, -L * 0.62), C.WoodDeep, Enum.Material.WoodPlanks, true, true)

	-- Main walkable open wooden deck
	local deckY = 5.9 * s
	makePart(m, "MainDeck", Vector3.new(W - 2.2 * s, 0.9 * s, L * 0.74), shipCF * CFrame.new(0, deckY, -0.5 * s), C.WoodDeck, Enum.Material.WoodPlanks, true, true)

	-- Gunwales (perimeter railings)
	local railH = 2.6 * s
	makePart(m, "GunwaleL", Vector3.new(1.3 * s, railH, L * 0.72), shipCF * CFrame.new(-W * 0.5 + 0.65 * s, deckY + railH * 0.5, 1.0 * s), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	makePart(m, "GunwaleR", Vector3.new(1.3 * s, railH, L * 0.72), shipCF * CFrame.new(W * 0.5 - 0.65 * s, deckY + railH * 0.5, 1.0 * s), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	makePart(m, "GunwaleBow", Vector3.new(W * 0.78, railH + 0.6 * s, 1.4 * s), shipCF * CFrame.new(0, deckY + railH * 0.55, -L * 0.42), C.WoodDeep, Enum.Material.WoodPlanks, true, true)

	-- Raised Stern Quarterdeck + Dual Side Staircases (exact Bay5.png detail!)
	local sternY = deckY + 3.4 * s
	makePart(m, "SternDeck", Vector3.new(W - 1.2 * s, 3.6 * s, 11.5 * s), shipCF * CFrame.new(0, deckY + 1.8 * s, L * 0.28), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "SternBackWall", Vector3.new(W, railH + 1.6 * s, 1.6 * s), shipCF * CFrame.new(0, sternY + railH * 0.5, L * 0.40), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	for _, side in { -1, 1 } do
		local sx = side * (W * 0.5 - 2.6 * s)
		makeWedge(m, "SternStairRamp" .. tostring(side), Vector3.new(3.2 * s, 3.4 * s, 5.2 * s), shipCF * CFrame.new(sx, deckY + 1.7 * s, L * 0.12), C.WoodDeck, Enum.Material.WoodPlanks, true, true)
	end

	-- Two Tall Dark Masts with Bare Horizontal Cross-Yards (exact Bay5.png silhouette!)
	local mastSpecs = {
		{ z = -L * 0.16, h = 36 * s, yardTop = 32 * s, yardLow = 14 * s, span = 24 * s },
		{ z = L * 0.14, h = 30 * s, yardTop = 26 * s, yardLow = 0, span = 19 * s },
	}
	for idx, ms in mastSpecs do
		makePart(m, "Mast" .. tostring(idx), Vector3.new(2.1 * s, ms.h, 2.1 * s), shipCF * CFrame.new(0, deckY + ms.h * 0.5, ms.z), C.WoodDeep, Enum.Material.Wood, true, true)
		makePart(m, "YardTop" .. tostring(idx), Vector3.new(ms.span, 1.3 * s, 1.3 * s), shipCF * CFrame.new(0, deckY + ms.yardTop, ms.z - 0.9 * s), C.WoodDeep, Enum.Material.Wood, false, true)
		if ms.yardLow > 0 then
			makePart(m, "YardLow" .. tostring(idx), Vector3.new(ms.span * 1.12, 1.1 * s, 1.1 * s), shipCF * CFrame.new(0, deckY + ms.yardLow, ms.z - 0.9 * s), C.WoodDeep, Enum.Material.Wood, false, true)
		end
	end

	-- Cast-iron cannons along both gunwales + deck cargo crates
	for _, cz in { -L * 0.22, -L * 0.02 } do
		for _, side in { -1, 1 } do
			makePart(m, "Cannon", Vector3.new(3.6 * s, 1.4 * s, 1.4 * s), shipCF * CFrame.new(side * (W * 0.5 + 0.6 * s), deckY + 1.9 * s, cz), C.CannonIron, Enum.Material.Metal, true, false)
		end
	end
	makePart(m, "CrateA", Vector3.new(3.2 * s, 3.0 * s, 3.2 * s), shipCF * CFrame.new(-4.5 * s, deckY + 1.9 * s, 2.5 * s), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "CrateB", Vector3.new(2.8 * s, 2.6 * s, 2.8 * s), shipCF * CFrame.new(4.8 * s, deckY + 1.7 * s, -L * 0.26), C.WoodCharred, Enum.Material.WoodPlanks, true, true)

	-- Warm orange deck lantern glow (matches warm glow on deck in Bay5.png)
	local lamp = makePart(m, "DeckLantern", Vector3.new(1.1, 1.3, 1.1), shipCF * CFrame.new(W * 0.34, deckY + 1.4 * s, -L * 0.14), Color3.fromRGB(255, 152, 54), Enum.Material.Neon, false, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 156, 72)
	pl.Brightness = 1.6
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = lamp

	-- Climbable boarding ladders on both flanks so swimming players can board cleanly
	for _, side in { -1, 1 } do
		local ladderBase = (shipCF * CFrame.new(side * (W * 0.5 + 0.35), -0.8, 0)).Position
		local _, yaw, _ = shipCF:ToEulerAnglesYXZ()
		local faceDeg = math.deg(yaw) + (if side == 1 then 90 else -90)
		PM.BuildClimbableLadder(m, "BoardLadder" .. tostring(side), ladderBase, deckY + railH + 1.2, faceDeg, 2.6)
	end

	if captainName then
		PM.AttachBillboard(lamp, captainName, "Pirate Ship", Color3.fromRGB(255, 194, 118), 7.5)
	end

	m.Parent = parent
end

-- Big Bay Beach Campfire
local function buildBeachCampfire(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "BigBayCampfire"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	for a = 0, 5 do
		local rad = math.rad(a * 60)
		makePart(m, "Stone" .. tostring(a), Vector3.new(1.3, 0.8, 1.1), CFrame.new(pos + Vector3.new(math.cos(rad) * 2.1, 0.4, math.sin(rad) * 2.1)) * CFrame.Angles(0, rad, 0), C.CliffDark, Enum.Material.Slate, true, false)
	end
	makePart(m, "LogA", Vector3.new(2.8, 0.55, 0.65), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0.5, 0), C.WoodDeep, Enum.Material.Wood, false, false)
	makePart(m, "LogB", Vector3.new(2.8, 0.55, 0.65), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, -0.6, 0), C.WoodDeep, Enum.Material.Wood, false, false)
	local ember = makePart(m, "Ember", Vector3.new(1.2, 0.6, 1.2), CFrame.new(pos + Vector3.new(0, 0.55, 0)), Color3.fromRGB(255, 136, 36), Enum.Material.Neon, false, false)
	local fx = Instance.new("Fire")
	fx.Size = 3.8
	fx.Heat = 5
	fx.Parent = ember
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(255, 178, 88)
	fl.Brightness = 1.4
	fl.Range = 28
	fl.Shadows = false
	fl.Parent = ember

	m.Parent = parent
end

-- Cliff Ore Deposit node (Zinc / Iron / Sulfur per big_bay.md)
local function buildOreNode(parent: Instance, name: string, pos: Vector3, oreColor: Color3)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(m, "RockBase", Vector3.new(3.6, 2.4, 3.2), CFrame.new(pos + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, 0.4, 0), C.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "OreChunkA", Vector3.new(1.4, 1.3, 1.3), CFrame.new(pos + Vector3.new(0.8, 2.1, 0.4)) * CFrame.Angles(0.3, 0.5, 0.2), oreColor, Enum.Material.Metal, false, false)
	makePart(m, "OreChunkB", Vector3.new(1.2, 1.1, 1.2), CFrame.new(pos + Vector3.new(-0.9, 1.8, -0.5)) * CFrame.Angles(-0.2, 0.8, 0.4), oreColor, Enum.Material.Metal, false, false)
	m.Parent = parent
end

-- Jared's Dark-Plank House, Low Boardwalk Pier & Sitting Jared (Bay4.png)
local function buildJaredHouseAndPier(parent: Instance): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "JaredsFishermanHouse"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- House perched on West Beach Arm (Y = 1.4), backed against Slate cliff at X = 96, facing East (+X) toward bay
	local hx, hy, hz = 110, 1.4, -432
	makePart(m, "HouseFloor", Vector3.new(18, 0.7, 16), CFrame.new(hx, hy + 0.35, hz), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	-- Back wall (West), Side walls (North & South)
	makePart(m, "WallWest", Vector3.new(1.1, 9.2, 16), CFrame.new(hx - 8.45, hy + 5.2, hz), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallNorth", Vector3.new(18, 9.2, 1.1), CFrame.new(hx, hy + 5.2, hz - 7.45), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallSouth", Vector3.new(18, 9.2, 1.1), CFrame.new(hx, hy + 5.2, hz + 7.45), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	-- East Front wall with centered open doorway (Z = -435.5..-428.5 -> directly frames Big Bay Mirror inside like Bay4.png!)
	makePart(m, "WallEastN", Vector3.new(1.1, 9.2, 4.5), CFrame.new(hx + 8.45, hy + 5.2, hz - 5.75), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallEastS", Vector3.new(1.1, 9.2, 4.5), CFrame.new(hx + 8.45, hy + 5.2, hz + 5.75), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	makePart(m, "DoorHeader", Vector3.new(1.2, 2.0, 7.2), CFrame.new(hx + 8.45, hy + 8.8, hz), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	-- Flat stepped dark Pilgrammed roof (Bay4.png)
	makePart(m, "RoofLower", Vector3.new(20.0, 0.9, 18.0), CFrame.new(hx, hy + 10.2, hz), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	makePart(m, "RoofCap", Vector3.new(17.2, 0.8, 15.2), CFrame.new(hx, hy + 11.0, hz), C.WoodDeep, Enum.Material.WoodPlanks, true, true)
	-- Small entry threshold plank outside doorway (Bay4.png)
	makePart(m, "DoorStepPlank", Vector3.new(2.2, 0.35, 6.2), CFrame.new(hx + 10.0, hy + 0.18, hz), C.WoodDeep, Enum.Material.WoodPlanks, true, false)

	-- Interior decorative Cutlass mounted on South wall (jared.md lore!)
	makePart(m, "WallCutlassBlade", Vector3.new(3.4, 0.35, 0.16), CFrame.new(hx + 1.5, hy + 5.5, hz + 6.75), Color3.fromRGB(186, 194, 204), Enum.Material.Metal, false, false)
	makePart(m, "WallCutlassHilt", Vector3.new(0.8, 0.65, 0.24), CFrame.new(hx - 0.3, hy + 5.5, hz + 6.75), C.WoodDeep, Enum.Material.Wood, false, false)

	-- Warm interior lamp so Jared's House & Mirror read welcomingly from the boardwalk
	local lamp = makePart(m, "InteriorLamp", Vector3.new(0.9, 0.9, 0.9), CFrame.new(hx + 4.5, hy + 8.2, hz + 4.5), Color3.fromRGB(255, 214, 134), Enum.Material.Neon, false, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 206, 128)
	pl.Brightness = 1.25
	pl.Range = 20
	pl.Shadows = false
	pl.Parent = lamp

	-- Interactive Bed #1 inside Jared's House (WorldZones.Beds.bed_big_bay_inn)
	local innBedPrompt = buildInteractiveBed(m, WorldZones.Beds.bed_big_bay_inn, hy + 0.7, 90)

	-- Jared's Low Dark-Plank Boardwalk jutting straight from sand edge into blue Terrain Water (Bay4.png!)
	makePart(m, "JaredPierDeck", Vector3.new(28, 0.75, 11.0), CFrame.new(160, 1.85, hz), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	for _, px in { 150, 161, 172 } do
		for _, pz in { hz - 4.6, hz + 4.6 } do
			makePart(m, "PierLeg", Vector3.new(1.0, 6.4, 1.0), CFrame.new(px, -1.6, pz), C.WoodDeep, Enum.Material.Wood, true, true)
		end
	end

	-- Static NPC Jared sitting peacefully on the seaward edge of his pier facing East (+X) over the water (Bay4.png!)
	buildStaticR6Npc(
		m,
		"JaredNPC",
		"Jared",
		"Retired Swashbuckler & Fisherman",
		Color3.fromRGB(168, 238, 255),
		CFrame.new(172.6, 2.25, hz) * CFrame.Angles(0, math.rad(-90), 0),
		{
			skin = Color3.fromRGB(238, 204, 78),
			shirt = Color3.fromRGB(224, 224, 224),
			vest = Color3.fromRGB(108, 38, 42),
			pants = Color3.fromRGB(48, 52, 62),
			hair = Color3.fromRGB(54, 48, 48),
			sitting = true,
		}
	)

	m.Parent = parent
	return innBedPrompt
end

-- Standard Boat Dock on Big Bay south-central shore (pilgrammed-world 1.3)
local function buildStandardBoatDock(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "BigBayStandardDock"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makePart(m, "DockDeck", Vector3.new(9.5, 0.75, 22), CFrame.new(pos.X, 1.65, pos.Z - 9), C.WoodCharred, Enum.Material.WoodPlanks, true, true)
	for _, dz in { -2, -10, -18 } do
		for _, dx in { -4.0, 4.0 } do
			makePart(m, "DockPost", Vector3.new(0.95, 6.0, 0.95), CFrame.new(pos.X + dx, -1.5, pos.Z + dz), C.WoodDeep, Enum.Material.Wood, true, true)
		end
	end
	local bollard = makePart(m, "DockSignPost", Vector3.new(0.65, 4.8, 0.65), CFrame.new(pos.X - 4.0, 4.1, pos.Z - 2), C.WoodDeep, Enum.Material.Wood, true, false)
	PM.AttachBillboard(bollard, "Big Bay Dock", "Standard Boat Dock", Color3.fromRGB(154, 232, 255), 3.0)
	m.Parent = parent
end

-- 3-Tier Climbable Slate Spire & Redbird Perch (Bay1.png)
local function buildRedbirdSpire(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "RedbirdStoneSpire"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local sx, sz = 446, -528
	-- Rugged stone causeway connecting Northern Headland (X = 410, Y = 10) down/across to Spire base (Y = 10)
	makePart(m, "CausewayStepA", Vector3.new(14, 14, 11), CFrame.new(418, 3.0, sz), C.CliffSlate, Enum.Material.Slate, true, true)
	makePart(m, "CausewayStepB", Vector3.new(12, 14, 11), CFrame.new(430, 3.0, sz), C.CliffDark, Enum.Material.Slate, true, true)

	-- 3 stepped square Slate tower tiers (exact silhouette of Bay1.png!)
	makePart(m, "SpireTier1", Vector3.new(26, 14, 26), CFrame.new(sx, 3.0, sz), C.CliffSlate, Enum.Material.Slate, true, true)
	makePart(m, "SpireTier2", Vector3.new(15, 24, 15), CFrame.new(sx, 22.0, sz), C.CliffLight, Enum.Material.Slate, true, true)
	makePart(m, "SpireTier3", Vector3.new(9, 34, 9), CFrame.new(sx, 51.0, sz), C.CliffSlate, Enum.Material.Slate, true, true)

	-- Climbable ladders on West face (-X) of Tier 2 (Y = 10..34) and Tier 3 (Y = 34..68)
	PM.BuildClimbableLadder(m, "SpireLadder1", Vector3.new(sx - 7.7, 10.0, sz), 24.0, 90, 2.6)
	PM.BuildClimbableLadder(m, "SpireLadder2", Vector3.new(sx - 4.7, 34.0, sz), 34.0, 90, 2.4)

	-- Horizontal dark wooden perch beam sticking out from summit of Tier 3 (-Z / north-west side like Bay1.png)
	makePart(m, "RedbirdPerchBeam", Vector3.new(1.0, 0.9, 10.5), CFrame.new(sx - 1.5, 65.8, sz - 9.2), C.WoodDeep, Enum.Material.Wood, true, true)

	-- Stylized chunky Redbird perched on the beam tip (Bay1.png!)
	local bx, by, bz = sx - 1.5, 67.4, sz - 13.0
	local body = makePart(m, "RedbirdBody", Vector3.new(3.0, 3.2, 3.2), CFrame.new(bx, by, bz), Color3.fromRGB(142, 42, 38), Enum.Material.SmoothPlastic, false, true)
	makePart(m, "RedbirdHead", Vector3.new(2.2, 2.2, 2.4), CFrame.new(bx, by + 2.3, bz - 0.3), Color3.fromRGB(164, 48, 42), Enum.Material.SmoothPlastic, false, true)
	makePart(m, "RedbirdBeak", Vector3.new(0.8, 0.7, 1.3), CFrame.new(bx, by + 2.2, bz - 1.8), Color3.fromRGB(228, 178, 62), Enum.Material.SmoothPlastic, false, false)
	PM.AttachBillboard(body, "Redbird", "Cloud City Perch", Color3.fromRGB(255, 164, 148), 4.6)

	m.Parent = parent
end

-- Distant Pillared Sea Monument Silhouette on the Northern Horizon (BigBay.png & Bay1.png far right!)
local function buildDistantSeaMonument(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "DistantSeaMonument"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- Hero horizon silhouette > 500 studs (pilgrammed-world 3.1)

	local mx, mz = 340, -830
	local cols = {
		{ -25, 0, -14 },
		{ -13, -3, -6 },
		{ -2, 3, 2 },
		{ 9, -2, 6 },
		{ 20, 3, 12 },
		{ 29, -2, 18 },
	}
	for idx, c in cols do
		makePart(
			m,
			"SeaCol" .. tostring(idx),
			Vector3.new(7.4, 58, 7.8),
			CFrame.new(mx + c[1], 25, mz + c[2]) * CFrame.Angles(0, 0, math.rad(c[3])),
			C.CliffLight,
			Enum.Material.Slate,
			true,
			false
		)
	end
	makePart(m, "SeaMonumentLintel", Vector3.new(70, 6.5, 16), CFrame.new(mx + 2, 54.5, mz), C.CliffLight, Enum.Material.Slate, true, false)

	m.Parent = parent
end

-- Enclosed Moody Slate Dojo's Approach Hall (Dojo's Approach.png & dojo_s_approach.md)
local function buildDojosApproach(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "DojosApproachHall"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Carved inside the Western Cliff: X = -38..+40 (78 long), Z = -536..-484 (52 wide), Y = 30.0..58.0 (28 tall)
	local cx, cz = 1, -510
	local yFloor = 30.0
	local hallH = 28.0
	local yMid = yFloor + hallH * 0.5

	-- Floor, Ceiling, Back (West), North & South walls
	makePart(m, "DojoFloor", Vector3.new(80, 2.0, 54), CFrame.new(cx, yFloor - 0.92, cz), C.DojoFloor, Enum.Material.Slate, true, true)
	makePart(m, "DojoCeiling", Vector3.new(80, 3.0, 56), CFrame.new(cx, yFloor + hallH + 1.5, cz), C.DojoSlate, Enum.Material.Slate, true, true)
	makePart(m, "DojoWallWest", Vector3.new(3.0, hallH + 2, 56), CFrame.new(-39.5, yMid, cz), C.DojoSlate, Enum.Material.Slate, true, true)
	makePart(m, "DojoWallNorth", Vector3.new(80, hallH + 2, 3.0), CFrame.new(cx, yMid, cz - 27.5), C.DojoSlate, Enum.Material.Slate, true, true)
	makePart(m, "DojoWallSouth", Vector3.new(80, hallH + 2, 3.0), CFrame.new(cx, yMid, cz + 27.5), C.DojoSlate, Enum.Material.Slate, true, true)

	-- East Entry Wall (X = +40) with tall grand archway opening (Z = -520..-500, 20 wide x 20 tall)
	makePart(m, "DojoEntryN", Vector3.new(3.0, hallH + 2, 18), CFrame.new(40.5, yMid, cz - 19), C.DojoSlate, Enum.Material.Slate, true, true)
	makePart(m, "DojoEntryS", Vector3.new(3.0, hallH + 2, 18), CFrame.new(40.5, yMid, cz + 19), C.DojoSlate, Enum.Material.Slate, true, true)
	makePart(m, "DojoEntryLintel", Vector3.new(3.4, 9.0, 22), CFrame.new(40.5, yFloor + 24.5, cz), C.DojoDarkTrim, Enum.Material.Slate, true, true)

	-- Exterior massive Slate mountain casing enclosing & supporting the Dojo from outside (never floats!)
	buildCliff(m, "DojoMountainFoundation", -46, 44, -544, -476, -4.0, yFloor - 1.5, C.TurfDark, C.CliffDark, false)
	buildCliff(m, "DojoMountainCap", -46, 44, -544, -476, yFloor + hallH + 2.5, 76.0, C.TurfDark, C.CliffDark, true)

	-- 8 Tall Square Slate Pillars (4 North, 4 South) with plinth bases & capitals (Dojo's Approach.png!)
	for _, px in { 24, 8, -8, -24 } do
		for _, side in { -1, 1 } do
			local pz = cz + side * 16.5
			makePart(m, "PillarBase", Vector3.new(4.4, 1.8, 4.4), CFrame.new(px, yFloor + 0.9, pz), C.DojoFloor, Enum.Material.Slate, true, true)
			makePart(m, "PillarShaft", Vector3.new(3.2, hallH - 3.6, 3.2), CFrame.new(px, yMid, pz), C.DojoSlate, Enum.Material.Slate, true, true)
			makePart(m, "PillarCap", Vector3.new(4.4, 1.8, 4.4), CFrame.new(px, yFloor + hallH - 0.9, pz), C.DojoFloor, Enum.Material.Slate, true, true)
		end
	end

	-- Overhead dark cross-beam near East entrance + 2 hanging tattered black banners (Dojo's Approach.png!)
	makePart(m, "BannerBeam", Vector3.new(1.6, 1.6, 52), CFrame.new(26, yFloor + hallH - 1.6, cz), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, true)
	for _, side in { -1, 1 } do
		local bz = cz + side * 16.5
		makePart(m, "BannerMain", Vector3.new(0.45, 7.2, 4.6), CFrame.new(26.6, yFloor + hallH - 5.4, bz), C.DojoDarkTrim, Enum.Material.Fabric, false, false)
		-- 3 tattered hanging strips at banner bottom (exact Dojo's Approach.png detail!)
		makePart(m, "BannerStripL", Vector3.new(0.42, 2.2, 1.0), CFrame.new(26.6, yFloor + hallH - 9.9, bz - 1.5), C.DojoDarkTrim, Enum.Material.Fabric, false, false)
		makePart(m, "BannerStripM", Vector3.new(0.42, 3.4, 1.2), CFrame.new(26.6, yFloor + hallH - 10.5, bz), C.DojoDarkTrim, Enum.Material.Fabric, false, false)
		makePart(m, "BannerStripR", Vector3.new(0.42, 2.0, 1.0), CFrame.new(26.6, yFloor + hallH - 9.8, bz + 1.5), C.DojoDarkTrim, Enum.Material.Fabric, false, false)
	end

	-- Raised Dark Sparring Dais at the West end (Dojo's Approach.png)
	makePart(m, "DaisStep1", Vector3.new(14, 1.1, 28), CFrame.new(-24, yFloor + 0.55, cz), C.DojoDarkTrim, Enum.Material.Slate, true, true)
	makePart(m, "DaisStep2", Vector3.new(11, 1.1, 22), CFrame.new(-24.5, yFloor + 1.65, cz), C.DojoDarkTrim, Enum.Material.Slate, true, true)

	-- Iconic Geometric Kai Legion Wall Sigil on the West back wall (X = -37.8, exact Dojo's Approach.png!)
	local sx, sy = -37.8, yFloor + 13.0
	makePart(m, "SigilSpine", Vector3.new(0.45, 11.5, 0.9), CFrame.new(sx, sy + 0.6, cz), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilTopBar", Vector3.new(0.45, 0.9, 5.4), CFrame.new(sx, sy + 2.2, cz), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilForkL", Vector3.new(0.45, 4.4, 0.9), CFrame.new(sx, sy + 4.2, cz - 2.3), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilForkR", Vector3.new(0.45, 4.4, 0.9), CFrame.new(sx, sy + 4.2, cz + 2.3), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilMidBar", Vector3.new(0.45, 0.9, 4.6), CFrame.new(sx, sy - 0.8, cz), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilLowBar", Vector3.new(0.45, 0.9, 3.8), CFrame.new(sx, sy - 3.2, cz), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilLegL", Vector3.new(0.45, 2.4, 0.85), CFrame.new(sx, sy - 4.4, cz - 1.5), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)
	makePart(m, "SigilLegR", Vector3.new(0.45, 2.4, 0.85), CFrame.new(sx, sy - 4.4, cz + 1.5), C.DojoDarkTrim, Enum.Material.SmoothPlastic, false, false)

	-- Soft cool-teal ceiling bounce lights (2 unshadowed lights = crisp Dojo's Approach mood, mobile-safe)
	for _, lx in { 10, -18 } do
		local lamp = makePart(m, "DojoTealLightAnchor", Vector3.new(1, 0.4, 1), CFrame.new(lx, yFloor + hallH - 1.2, cz), C.DojoLightTeal, Enum.Material.SmoothPlastic, false, false)
		lamp.Transparency = 1
		local pl = Instance.new("PointLight")
		pl.Color = C.DojoLightTeal
		pl.Brightness = 1.9
		pl.Range = 54
		pl.Shadows = false
		pl.Parent = lamp
	end

	-- Static NPC Kai Guy standing at attention on the Dais facing East (+X)
	buildStaticR6Npc(
		m,
		"KaiGuyNPC",
		"Kai Guy",
		"Master of the Kai Legion",
		Color3.fromRGB(142, 232, 242),
		CFrame.new(-24.5, yFloor + 2.2, cz) * CFrame.Angles(0, math.rad(-90), 0),
		{
			skin = Color3.fromRGB(242, 206, 78),
			shirt = Color3.fromRGB(48, 56, 68),
			vest = Color3.fromRGB(30, 36, 44),
			pants = Color3.fromRGB(36, 42, 52),
			hair = Color3.fromRGB(242, 206, 78),
			headband = Color3.fromRGB(32, 38, 44),
		}
	)

	m.Parent = parent
end

-- ============================================================================
-- MASTER BIG BAY BUILD ENTRYPOINT (supports clean worldOffset translation!)
-- ============================================================================
function BigBayBuilder.Build(
	parentTerrain: Folder,
	parentLandmarks: Folder,
	parentNature: Folder,
	worldOffset: Vector3?
): BigBayBuildResult
	local offset = worldOffset or Vector3.zero
	local bedPrompts: { [string]: ProximityPrompt } = {}

	-- Build into temporary local buckets so a single clean post-shift moves every part by worldOffset!
	local terrainFolder = Instance.new("Folder")
	local landmarksFolder = Instance.new("Folder")
	local natureFolder = Instance.new("Folder")

	-- ---------------------------------------------------------------- 1. Swimmable Cobalt-Blue Terrain Water Basin
	-- Clear stale voxels first (both legacy and shifted basins) for idempotent rebuilds
	local terrain = workspace.Terrain
	terrain.WaterColor = C.WaterCobalt
	terrain.WaterWaveSize = 0.08
	terrain.WaterWaveSpeed = 8
	terrain.WaterTransparency = 0.25
	terrain.WaterReflectance = 0.28

	terrain:FillBlock(CFrame.new(220, -6.0, -622), Vector3.new(800, 20, 476), Enum.Material.Air)
	terrain:FillBlock(CFrame.new(Vector3.new(220, -6.0, -622) + offset), Vector3.new(800, 20, 476), Enum.Material.Air)
	terrain:FillBlock(CFrame.new(Vector3.new(220, -6.0, -622) + offset), Vector3.new(800, 12, 476), Enum.Material.Water)

	-- Solid sandy seafloor below Big Bay swimming basin so players underwater never hit void
	makePart(terrainFolder, "BigBaySeaFloor", Vector3.new(820, 2.0, 496), CFrame.new(220, -12.8, -622), C.SandShore, Enum.Material.Sand, true, false)

	-- ---------------------------------------------------------------- 2. Stepped Slate Cliffs & 2 Natural Prairie Openings
	-- Opening 1 (West Main Pass from Prairie Road_ToBigBay_3 at X = 196): X = 172..220
	-- Opening 2 (East Secondary Cliff Pass): X = 330..366
	makePart(terrainFolder, "BigBayPassWestGround", Vector3.new(52, 6.0, 32), CFrame.new(196, 1.0, -324), C.SandMain, Enum.Material.Sand, true, true)
	buildRamp(terrainFolder, "BigBayPassWestRamp", 172, 220, -354, -338, 2.4, 4.0, "+Z", C.SandMain, Enum.Material.Sand)

	makePart(terrainFolder, "BigBayPassEastGround", Vector3.new(40, 6.0, 32), CFrame.new(348, 1.0, -324), C.SandMain, Enum.Material.Sand, true, true)
	buildRamp(terrainFolder, "BigBayPassEastRamp", 330, 366, -354, -338, 2.4, 4.0, "+Z", C.SandMain, Enum.Material.Sand)

	-- Towering Stepped Matte-Slate Cliffs enclosing the south/landward edge (Bay3.png silhouette!)
	-- Southwest Massif
	buildCliff(terrainFolder, "BayCliffSW_T1", 46, 172, -346, -298, -4.0, 20.0, C.TurfDark, C.CliffSlate)
	buildCliff(terrainFolder, "BayCliffSW_T2", 42, 160, -336, -298, 20.0, 36.0, C.TurfDark, C.CliffDark)
	buildCliff(terrainFolder, "BayCliffSW_T3", 38, 146, -326, -298, 36.0, 52.0, C.TurfMid, C.CliffSlate)

	-- Central Cliff Divider between Opening 1 and Opening 2
	buildCliff(terrainFolder, "BayCliffMid_T1", 220, 330, -342, -298, -4.0, 22.0, C.TurfDark, C.CliffSlate)
	buildCliff(terrainFolder, "BayCliffMid_T2", 232, 318, -334, -302, 22.0, 38.0, C.TurfMid, C.CliffDark)

	-- East Cliff Wing framing the eastern bay flank
	buildCliff(terrainFolder, "BayCliffEast_T1", 366, 444, -404, -298, -4.0, 22.0, C.TurfDark, C.CliffSlate)
	buildCliff(terrainFolder, "BayCliffEast_T2", 382, 444, -396, -304, 22.0, 38.0, C.TurfDark, C.CliffDark)
	buildCliff(terrainFolder, "BayCliffEast_T3", 400, 444, -384, -310, 38.0, 52.0, C.TurfMid, C.CliffSlate)

	-- ---------------------------------------------------------------- 3. Sweeping Pale Olive-Beige Crescent Beach (BigBay.png)
	-- Upper beach terrace (Y = 2.4, tucked flush into SW/West/East cliff skirts so zero water peeks at corners)
	makePart(terrainFolder, "BigBayBeachUpper", Vector3.new(286, 6.4, 66), CFrame.new(237, -0.8, -377), C.SandMain, Enum.Material.Sand, true, true)
	-- Lower shoreline crescent (Y = 1.4 -> crisp 1-stud Pilgrammed step down from Y = 2.4, smoothly walkable!)
	makePart(terrainFolder, "BigBayBeachCenterLow", Vector3.new(164, 5.4, 34), CFrame.new(231, -1.3, -422), C.SandMain, Enum.Material.Sand, true, true)
	-- West beach arm hosting Jared's House & Boardwalk (X = 96..148, Z = -476..-400, Y = 1.4)
	makePart(terrainFolder, "BigBayBeachWestArm", Vector3.new(54, 5.4, 78), CFrame.new(122, -1.3, -438), C.SandMain, Enum.Material.Sand, true, true)
	-- East beach arm curving toward the Northern Headland (X = 314..394, Z = -486..-396, Y = 1.4)
	makePart(terrainFolder, "BigBayBeachEastArm", Vector3.new(82, 5.4, 92), CFrame.new(354, -1.3, -441), C.SandMain, Enum.Material.Sand, true, true)

	-- Subtle flat Pilgrammed tonal sand-step tiles on beach (matching geometric light/mid sand patches in BigBay.png)
	for idx, st in {
		{ 186, 2.4, -372, 44, 28, C.SandStep },
		{ 268, 2.4, -384, 52, 32, C.SandShore },
		{ 326, 2.4, -368, 36, 26, C.SandStep },
		{ 216, 1.4, -418, 42, 20, C.SandStep },
		{ 348, 1.4, -434, 38, 34, C.SandShore },
	} do
		makePart(terrainFolder, "BaySandTile" .. tostring(idx), Vector3.new(st[4], 0.16, st[5]), CFrame.new(st[1], st[2] + 0.04, st[3]), st[6], Enum.Material.Sand, false, false)
	end

	-- ---------------------------------------------------------------- 4. Western Cliff Climb -> Dojo's Approach (Bay2/3.png)
	-- Towering back cliff wall framing West Beach (stops cleanly at Z = -478 so Dojo interior stays open!)
	buildCliff(terrainFolder, "BayWestWallBack", 16, 54, -478, -346, -4.0, 50.0, C.TurfDark, C.CliffDark)
	-- Side cliff flank beside Ramp 2 so Jared's House has a continuous 20-stud Slate backdrop (Bay4.png)
	buildCliff(terrainFolder, "BayJaredFlankCliff", 86, 98, -432, -408, -4.0, 20.0, C.TurfDark, C.CliffSlate)
	-- Terrace 2 main plateau (X = 54..98, Z = -476..-432, Y = 20.0) directly behind & above Jared's House
	buildCliff(terrainFolder, "DojoClimbTerrace2", 54, 98, -476, -432, -4.0, 20.0, C.TurfDark, C.CliffSlate)

	-- Climbable Tier 1: Ramp from West Beach (Y = 2.4) up to Terrace 1 (Y = 10.0)
	buildCliff(terrainFolder, "DojoClimbTerrace1", 54, 102, -408, -346, -4.0, 10.0, C.TurfDark, C.CliffSlate)
	buildRamp(terrainFolder, "DojoClimbRamp1", 100, 120, -382, -362, 2.4, 10.0, "-X", C.CliffSlate, Enum.Material.Slate)
	makePart(terrainFolder, "Terrace1SandPatch", Vector3.new(20, 0.18, 22), CFrame.new(78, 10.05, -376), C.SandMain, Enum.Material.Sand, false, false)

	-- Climbable Tier 2: Ramp from Terrace 1 (Y = 10.0) up to Terrace 2 (Y = 20.0) -> Broken House + Bed #2 + Ores!
	buildRamp(terrainFolder, "DojoClimbRamp2", 62, 86, -432, -408, 10.0, 20.0, "-Z", C.CliffSlate, Enum.Material.Slate)
	-- Broken House Ruin hosting bed_big_bay_dojo (travel_and_interactables.md: "Broken houses dekat Dojo's Approach")
	buildDestroyedHouseRuin(landmarksFolder, "DojoCliffBrokenHouse", Vector3.new(82, 20.0, -450), -90)
	bedPrompts["bed_big_bay_dojo"] = buildInteractiveBed(landmarksFolder, WorldZones.Beds.bed_big_bay_dojo, 20.6, 0)

	-- High-cliff Ore Deposits (Zinc, Iron, Sulfur per big_bay.md!)
	buildOreNode(natureFolder, "BigBayOre_Zinc", Vector3.new(90, 20.0, -470), Color3.fromRGB(168, 182, 194))
	buildOreNode(natureFolder, "BigBayOre_Iron", Vector3.new(60, 20.0, -464), Color3.fromRGB(198, 178, 152))
	buildOreNode(natureFolder, "BigBayOre_Sulfur", Vector3.new(388, 22.0, -382), Color3.fromRGB(224, 204, 88))

	-- Climbable Tier 3: Ramp from Terrace 2 (Y = 20.0) up to Dojo Threshold Terrace (Y = 30.0)
	buildCliff(terrainFolder, "DojoThresholdTerrace", 40, 94, -536, -496, -4.0, 30.0, C.TurfDark, C.CliffSlate)
	buildRamp(terrainFolder, "DojoClimbRamp3", 54, 76, -496, -476, 20.0, 30.0, "-Z", C.CliffSlate, Enum.Material.Slate)

	-- Iconic dark-wood cliffside timber gate frame mid-cliff (visible in Bay3.png!)
	local cliffGate = Instance.new("Model")
	cliffGate.Name = "DojoCliffTimberGate"
	cliffGate.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(cliffGate, "GatePostL", Vector3.new(1.8, 14, 1.8), CFrame.new(54, 37.0, -496), C.WoodDeep, Enum.Material.Wood, true, true)
	makePart(cliffGate, "GatePostR", Vector3.new(1.8, 14, 1.8), CFrame.new(76, 37.0, -496), C.WoodDeep, Enum.Material.Wood, true, true)
	makePart(cliffGate, "GateBeam", Vector3.new(25, 1.8, 2.0), CFrame.new(65, 43.8, -496), C.WoodDeep, Enum.Material.Wood, false, true)
	cliffGate.Parent = landmarksFolder

	-- Enclosed Dojo's Approach Interior Hall carved into the cliff west of Threshold Terrace
	buildDojosApproach(landmarksFolder)

	-- ---------------------------------------------------------------- 5. Northern Rocky Headland (Mondo Squid Arena, Bay2.png)
	buildCliff(terrainFolder, "BayHeadlandLow", 336, 412, -558, -482, -4.0, 10.0, C.TurfDark, C.CliffSlate)
	buildRamp(terrainFolder, "BayHeadlandRamp1", 352, 376, -482, -462, 1.4, 10.0, "-Z", C.CliffSlate, Enum.Material.Slate)
	buildCliff(terrainFolder, "BayHeadlandArena", 342, 406, -552, -502, 10.0, 18.0, C.TurfDark, C.CliffDark)
	buildRamp(terrainFolder, "BayHeadlandRamp2", 356, 378, -502, -484, 10.0, 18.0, "-Z", C.CliffSlate, Enum.Material.Slate)

	-- Iconic beige sand patch inlay on top of the grassy headland (exact Bay2.png Mondo Squid arena!)
	makePart(terrainFolder, "HeadlandSandRingA", Vector3.new(26, 0.18, 22), CFrame.new(374, 17.99, -526), C.SandMain, Enum.Material.Sand, false, false)
	makePart(terrainFolder, "HeadlandSandRingB", Vector3.new(16, 0.18, 30), CFrame.new(374, 18.06, -526), C.SandMain, Enum.Material.Sand, false, false)
	makePart(terrainFolder, "HeadlandGrassCenter", Vector3.new(10, 0.22, 10), CFrame.new(374, 18.14, -526), C.TurfDark, Enum.Material.Grass, false, false)

	-- Orange Volcano Portal east of the headland (big_bay.md)
	local portal = Instance.new("Model")
	portal.Name = "BigBayVolcanoPortal"
	portal.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local px, py, pz = 404, 10.0, -490
	makePart(portal, "PortalBase", Vector3.new(9.5, 1.4, 4.2), CFrame.new(px, py + 0.7, pz), C.CliffDark, Enum.Material.Slate, true, true)
	makePart(portal, "PortalPillarL", Vector3.new(1.8, 10.5, 2.2), CFrame.new(px - 3.6, py + 6.4, pz), C.CliffDark, Enum.Material.Slate, true, true)
	makePart(portal, "PortalPillarR", Vector3.new(1.8, 10.5, 2.2), CFrame.new(px + 3.6, py + 6.4, pz), C.CliffDark, Enum.Material.Slate, true, true)
	makePart(portal, "PortalTop", Vector3.new(9.6, 2.0, 2.4), CFrame.new(px, py + 11.8, pz), C.CliffDark, Enum.Material.Slate, true, true)
	local glow = makePart(portal, "PortalCore", Vector3.new(5.6, 9.2, 0.6), CFrame.new(px, py + 6.2, pz), C.PortalOrange, Enum.Material.Neon, false, false)
	glow.Transparency = 0.15
	local ppl = Instance.new("PointLight")
	ppl.Color = C.PortalOrange
	ppl.Brightness = 1.6
	ppl.Range = 20
	ppl.Shadows = false
	ppl.Parent = glow
	PM.AttachBillboard(glow, "Volcano Portal", "Cruel Caverns (Soon)", Color3.fromRGB(255, 174, 96), 8.2)
	portal.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 6. Landmarks: Jared's House, Docks, Ships, Spire & Horizon
	bedPrompts["bed_big_bay_inn"] = buildJaredHouseAndPier(landmarksFolder)
	buildStandardBoatDock(landmarksFolder, Vector3.new(182, 1.4, -438))

	-- Two Full-Scale Dark-Timber Pirate Ships moored in the bay (BigBay.png & Bay5.png)
	buildPirateShip(landmarksFolder, "BigBayPirateShipSouth", CFrame.new(212, 0.2, -498) * CFrame.Angles(0, math.rad(16), 0), 0.96, nil)
	buildPirateShip(landmarksFolder, "BigBayPopOffPirateShip", CFrame.new(294, 0.2, -536) * CFrame.Angles(0, math.rad(-22), 0), 1.08, "Pop Off Pirate's Ship")

	buildRedbirdSpire(landmarksFolder)
	buildDistantSeaMonument(landmarksFolder)

	-- ---------------------------------------------------------------- 7. Beach Invasion Storytelling Props (BigBay.png & Bay3.png)
	buildBeachCampfire(landmarksFolder, Vector3.new(204, 2.4, -366))

	-- 5 Smoldering Cannonball Craters across the crescent beach
	buildCannonCrater(landmarksFolder, "BayCannonCrater1", Vector3.new(178, 2.4, -384), 12)
	buildCannonCrater(landmarksFolder, "BayCannonCrater2", Vector3.new(232, 2.4, -396), -28)
	buildCannonCrater(landmarksFolder, "BayCannonCrater3", Vector3.new(266, 1.4, -420), 40)
	buildCannonCrater(landmarksFolder, "BayCannonCrater4", Vector3.new(152, 1.4, -412), -14)
	buildCannonCrater(landmarksFolder, "BayCannonCrater5", Vector3.new(322, 2.4, -390), 22)

	-- 3 Destroyed Wooden Beach House Ruins with scattered planks
	buildDestroyedHouseRuin(landmarksFolder, "BayHouseRuinCenter", Vector3.new(274, 2.4, -374), -14)
	buildDestroyedHouseRuin(landmarksFolder, "BayHouseRuinWest", Vector3.new(136, 2.4, -368), 18)
	buildDestroyedHouseRuin(landmarksFolder, "BayHouseRuinEast", Vector3.new(340, 1.4, -418), -36)

	-- ---------------------------------------------------------------- 8. Authentic Pilgrammed Palm Trees & Sparse Beach Stones
	local palmSpots: { { number } } = {
		-- Crescent shoreline & beach palms (BigBay.png)
		{ 148, 2.4, -384, 14, 15 },
		{ 130, 1.4, -408, 15, 42 },
		{ 126, 1.4, -460, 14, -20 },
		{ 222, 1.4, -428, 14, 10 },
		{ 294, 1.4, -424, 15, -35 },
		{ 354, 1.4, -404, 14, 25 },
		{ 372, 1.4, -446, 15, -12 },
		{ 364, 2.4, -366, 16, 60 },
		-- Upper cliff terraces & headland palms (Bay2.png & Bay3.png)
		{ 374, 18.0, -542, 14, 0 },
		{ 76, 10.0, -364, 15, 30 },
		{ 68, 20.0, -438, 15, -25 },
		{ 118, 20.0, -328, 16, 18 },
		{ 268, 22.0, -324, 15, -40 },
		{ 304, 22.0, -328, 16, 12 },
		{ 396, 22.0, -356, 15, -15 },
		{ 74, 30.0, -520, 14, 48 },
	}
	for _, p in palmSpots do
		buildPilgrammedPalm(natureFolder, Vector3.new(p[1], p[2], p[3]), p[4], p[5])
	end

	-- Sparse small flat Slate beach stones & stray dark planks (keeps clean Pilgrammed negative space)
	local beachDetails: { { number } } = {
		{ 166, 2.4, -396, 2.4, 0.7, 2.0, 15, 0 },
		{ 208, 1.4, -416, 2.0, 0.6, 1.8, -22, 0 },
		{ 248, 2.4, -382, 3.8, 0.3, 0.9, 32, 1 },
		{ 288, 1.4, -412, 2.6, 0.7, 2.2, 8, 0 },
		{ 312, 2.4, -378, 3.4, 0.3, 0.8, -44, 1 },
		{ 192, 2.4, -358, 3.6, 0.3, 0.85, 18, 1 },
		{ 142, 1.4, -446, 2.8, 0.75, 2.4, -12, 0 },
		{ 346, 1.4, -460, 3.0, 0.8, 2.5, 28, 0 },
	}
	for idx, d in beachDetails do
		local isPlank = d[8] == 1
		makePart(
			natureFolder,
			if isPlank then ("BayStrayPlank" .. tostring(idx)) else ("BayBeachStone" .. tostring(idx)),
			Vector3.new(d[4], d[5], d[6]),
			CFrame.new(d[1], d[2] + d[5] * 0.45, d[3]) * CFrame.Angles(0, math.rad(d[7]), 0),
			if isPlank then C.WoodDeep else C.CliffSlate,
			if isPlank then Enum.Material.WoodPlanks else Enum.Material.Slate,
			false,
			false
		)
	end

	-- Translate all Big Bay geometry cleanly by worldOffset (skip Bed_* models whose WorldZones.Beds coords are already world-space!)
	if offset ~= Vector3.zero then
		local function shiftBucket(bucket: Folder)
			for _, desc in bucket:GetDescendants() do
				if desc:IsA("BasePart") then
					local par = desc.Parent
					if not (par and par:IsA("Model") and string.sub(par.Name, 1, 4) == "Bed_") then
						desc.CFrame = desc.CFrame + offset
					end
				end
			end
		end
		shiftBucket(terrainFolder)
		shiftBucket(landmarksFolder)
		shiftBucket(natureFolder)
	end

	for _, ch in terrainFolder:GetChildren() do
		ch.Parent = parentTerrain
	end
	for _, ch in landmarksFolder:GetChildren() do
		ch.Parent = parentLandmarks
	end
	for _, ch in natureFolder:GetChildren() do
		ch.Parent = parentNature
	end
	terrainFolder:Destroy()
	landmarksFolder:Destroy()
	natureFolder:Destroy()

	return {
		bedPrompts = bedPrompts,
	}
end

return BigBayBuilder
