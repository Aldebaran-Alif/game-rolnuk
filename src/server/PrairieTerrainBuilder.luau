--!strict
-- Vast Expanded Multi-Elevation Pilgrammed-Inspired Overworld Builder:
--   Player orientation exiting Echoing Grotto -> Havenbrook Village -> Bridge -> The Prairie is +X (Forward):
--     - BACK (-X): Towering Multi-Peak Western Mountain Range connected seamlessly to Echoing Grotto Cave
--     - CENTER (+X = +54..+440, Z = -310..+310): Vast Open Rolling Great Prairie (low blocky Pilgrammed grass steps,
--       scattered dirt patches, 3-Way Crossroads Signpost, Bandit Watchtower, NE Bandit King's Den Gate, Windmill, Waterfall)
--     - LEFT (-Z = -304..-495): BIG BAY — coastal cliff archway descending to sweeping golden beach, turquoise lagoon,
--       wooden harbor pier, moored sailboat, Jared's beach hut, sea-stack rock arch, palm trees & Big Bay Mirror!
--     - RIGHT (+Z = +304..+505): THE FOREST — iconic wide stepped stone canyon staircase carved between twin tall cliffs,
--       deep-emerald multi-tier woodland, giant trees, mossy ruins, ranger campfire, Björn Cave facade & Forest Mirror!
--     - FORWARD (+X = +434..+665): DESERT OF FOREBODING TERROR — towering layered sandstone cliffs & massive carved
--       canyon archway opening onto rolling golden dunes, desert oasis camp, saguaro cacti, ancient obelisks, distant
--       stepped Temple pyramid & Desert Gate Mirror!
--   Exports SampleWalkableGround(x, z) and GetTreeSites() for varied-size choppable trees & Thieves.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PrairieTerrainBuilder = {}
-- Auto-rebuild disabled: map & Smooth Terrain are baked permanently in Studio Edit Mode.
-- Set to true (or call Build(worldRoot, true)) only if you intentionally want to regenerate terrain at runtime.
PrairieTerrainBuilder.AUTO_REBUILD_TERRAIN = false
local BanditMineBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("BanditMineBuilder"))
local BigBayBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("BigBayBuilder"))
local ForestBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("ForestBuilder"))
local MountainBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("MountainBuilder"))
local StylizedFoliageBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("StylizedFoliageBuilder"))

export type TreeSite = {
	x: number,
	z: number,
	forcedTier: string?, -- optional bias ("Sapling"|"Medium"|"Large"|"Giant") for mature trees & young saplings
}

-- Authentic Pilgrammed Biome Palettes (calm eye-comfortable desaturated earthy greens, snowy Cold Trail slate & warm dirt)
local GRASS_LOW = Color3.fromRGB(64, 108, 52)
local GRASS_MID = Color3.fromRGB(74, 118, 58)
local GRASS_HIGH = Color3.fromRGB(86, 130, 66)
local FOREST_LOW = Color3.fromRGB(48, 102, 48)
local FOREST_MID = Color3.fromRGB(40, 92, 44)
local FOREST_HIGH = Color3.fromRGB(58, 114, 54)
local DESERT_SAND = Color3.fromRGB(220, 188, 124)
local DESERT_SAND_HIGH = Color3.fromRGB(230, 198, 136)
local DESERT_ROCK = Color3.fromRGB(174, 118, 76)
local DESERT_ROCK_DARK = Color3.fromRGB(134, 84, 54)
local CLIFF_ROCK = Color3.fromRGB(92, 104, 114)
local CLIFF_DARK = Color3.fromRGB(70, 82, 92)
local MTN_SLATE = Color3.fromRGB(80, 96, 110)
local MTN_PEAK = Color3.fromRGB(98, 114, 128)
local COLD_SNOW = Color3.fromRGB(204, 218, 226)
local COLD_SNOW_SHADOW = Color3.fromRGB(174, 194, 206)
local PINE_TRUNK = Color3.fromRGB(60, 48, 42)
local PINE_NEEDLE = Color3.fromRGB(58, 92, 96)
local CLIFF_EARTH = Color3.fromRGB(114, 96, 76)
local DIRT_ROAD = Color3.fromRGB(124, 94, 66)
local DIRT_PATCH = Color3.fromRGB(102, 74, 50)
local SOIL_TILLED = Color3.fromRGB(74, 54, 36)
local SAND_COVE = Color3.fromRGB(218, 202, 152)
local WATER_OCEAN = Color3.fromRGB(54, 144, 196)
local WATER_RIVER = Color3.fromRGB(66, 162, 212)
local WATER_BAY = Color3.fromRGB(60, 182, 214)
local TIMBER_DARK = Color3.fromRGB(66, 46, 32)
local TIMBER_MID = Color3.fromRGB(98, 76, 56)
local TIMBER_LIGHT = Color3.fromRGB(136, 104, 72)
local COBBLE_MAIN = Color3.fromRGB(124, 128, 134)
local COBBLE_DARK = Color3.fromRGB(82, 88, 96)
local ROOF_SLATE = Color3.fromRGB(60, 70, 84)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local terrainFolderRef: Folder? = nil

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

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size
	w.CFrame = cf
	w.Color = col
	w.Material = mat
	w.CanCollide = true
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

-- Signature Pilgrammed stepped blocky terrain plateau: cliff base + overhanging turf/sand cap
local function buildSteppedPlateau(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yBase: number,
	yTop: number,
	topCol: Color3?,
	cliffCol: Color3?,
	cliffMat: Enum.Material?,
	topMat: Enum.Material?
)
	local w = math.abs(x2 - x1)
	local d = math.abs(z2 - z1)
	local h = yTop - yBase
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local turfH = math.min(1.4, math.max(0.7, h * 0.35))
	local rockH = math.max(0.5, h - turfH)

	if rockH > 0.25 then
		local rock = makePart(
			parent,
			name .. "_Cliff",
			Vector3.new(w, rockH, d),
			CFrame.new(cx, yBase + rockH * 0.5, cz),
			cliffCol or CLIFF_ROCK,
			cliffMat or Enum.Material.Rock,
			true,
			true
		)
		rock:SetAttribute("IsCliffWall", true)
	end

	makePart(
		parent,
		name .. "_Turf",
		Vector3.new(w + 0.8, turfH, d + 0.8),
		CFrame.new(cx, yTop - turfH * 0.5, cz),
		topCol or GRASS_MID,
		topMat or Enum.Material.Grass,
		true,
		true
	)
end

-- Smooth walkable sloped Wedge ramp connecting two terrain elevation tiers
local function buildSlopeRamp(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yLow: number,
	yHigh: number,
	highDir: "+X" | "-X" | "+Z" | "-Z",
	col: Color3,
	mat: Enum.Material
)
	local dx = math.abs(x2 - x1)
	local dz = math.abs(z2 - z1)
	local dy = yHigh - yLow
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local cy = (yLow + yHigh) * 0.5

	local size: Vector3
	local rotY: number
	if highDir == "+Z" then
		size = Vector3.new(dx, dy, dz)
		rotY = 0
	elseif highDir == "-Z" then
		size = Vector3.new(dx, dy, dz)
		rotY = math.pi
	elseif highDir == "+X" then
		size = Vector3.new(dz, dy, dx)
		rotY = math.pi * 0.5
	else
		size = Vector3.new(dz, dy, dx)
		rotY = -math.pi * 0.5
	end
	makeWedge(parent, name, size, CFrame.new(cx, cy, cz) * CFrame.Angles(0, rotY, 0), col, mat)
end

-- Scattered natural blocky Pilgrammed dirt patch tiles (matching Prairie reference photos)
local function addDirtPatch(parent: Instance, name: string, pos: Vector3, sx: number, sz: number, yawDeg: number?)
	makePart(
		parent,
		name,
		Vector3.new(sx, 0.22, sz),
		CFrame.new(pos.X, pos.Y + 0.06, pos.Z) * CFrame.Angles(0, math.rad(yawDeg or 0), 0),
		DIRT_PATCH,
		Enum.Material.Ground,
		false,
		false
	)
end

local function attachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SignText_" .. face.Name
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.08
	sg.ZOffset = 0.08
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(640, 120)
	sg.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -24, 1, -16)
	lbl.Position = UDim2.fromOffset(12, 8)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = SERIF_FONT
	lbl.TextWrapped = true
	lbl.TextScaled = true
	lbl.TextColor3 = textCol
	lbl.Text = text
	lbl.Parent = sg

	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 3.0
	st.Parent = lbl
end

local function addLantern(parent: Instance, pos: Vector3)
	makePart(parent, "LanternPost", Vector3.new(0.42, 6.2, 0.42), CFrame.new(pos + Vector3.new(0, 3.1, 0)), TIMBER_DARK, Enum.Material.Wood)
	makePart(parent, "LanternCap", Vector3.new(1.15, 0.32, 1.15), CFrame.new(pos + Vector3.new(0, 6.45, 0)), COBBLE_DARK, Enum.Material.Metal, false)
	local lamp = makePart(parent, "LanternGlow", Vector3.new(0.75, 0.95, 0.75), CFrame.new(pos + Vector3.new(0, 5.85, 0)), Color3.fromRGB(255, 224, 140), Enum.Material.Neon, false, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 214, 134)
	pl.Brightness = 0.95
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = lamp
end

local function addCampfire(parent: Instance, name: string, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	for a = 0, 5 do
		local rad = math.rad(a * 60)
		makePart(m, "Stone" .. tostring(a), Vector3.new(1.3, 0.8, 1.1), CFrame.new(pos + Vector3.new(math.cos(rad) * 2.1, 0.4, math.sin(rad) * 2.1)) * CFrame.Angles(0, rad, 0), COBBLE_DARK, Enum.Material.Rock)
	end
	makePart(m, "LogA", Vector3.new(2.8, 0.55, 0.65), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0.5, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "LogB", Vector3.new(2.8, 0.55, 0.65), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, -0.6, 0), TIMBER_DARK, Enum.Material.Wood)
	local ember = makePart(m, "Ember", Vector3.new(1.2, 0.6, 1.2), CFrame.new(pos + Vector3.new(0, 0.55, 0)), Color3.fromRGB(255, 136, 36), Enum.Material.Neon, false, false)
	local fx = Instance.new("Fire")
	fx.Size = 3.8
	fx.Heat = 5
	fx.Parent = ember
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(255, 178, 88)
	fl.Brightness = 1.45
	fl.Range = 30
	fl.Shadows = false
	fl.Parent = ember
	m.Parent = parent
end

local function buildWoodenFenceRun(parent: Instance, fromPos: Vector3, toPos: Vector3)
	local diff = toPos - fromPos
	local length = diff.Magnitude
	if length < 1 then
		return
	end
	local mid = (fromPos + toPos) * 0.5
	local cf = CFrame.lookAt(mid, toPos)
	makePart(parent, "FenceRailTop", Vector3.new(0.28, 0.32, length), cf * CFrame.new(0, 2.4, 0), TIMBER_MID, Enum.Material.Wood)
	makePart(parent, "FenceRailLow", Vector3.new(0.28, 0.30, length), cf * CFrame.new(0, 1.2, 0), TIMBER_MID, Enum.Material.Wood)
	local posts = math.max(2, math.floor(length / 6) + 1)
	for i = 0, posts - 1 do
		local p = fromPos:Lerp(toPos, i / (posts - 1))
		makePart(parent, "FencePost", Vector3.new(0.55, 3.1, 0.55), CFrame.new(p + Vector3.new(0, 1.55, 0)), TIMBER_DARK, Enum.Material.Wood)
	end
end

local function buildFarmsteadPlot(parent: Instance, name: string, center: Vector3)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local y = center.Y
	buildWoodenFenceRun(m, center + Vector3.new(-14, 0, -10), center + Vector3.new(14, 0, -10))
	buildWoodenFenceRun(m, center + Vector3.new(-14, 0, -10), center + Vector3.new(-14, 0, 10))
	buildWoodenFenceRun(m, center + Vector3.new(14, 0, -10), center + Vector3.new(14, 0, 10))
	buildWoodenFenceRun(m, center + Vector3.new(-14, 0, 10), center + Vector3.new(-4, 0, 10))
	buildWoodenFenceRun(m, center + Vector3.new(4, 0, 10), center + Vector3.new(14, 0, 10))

	for row = 0, 3 do
		local rz = center.Z - 6.5 + row * 4.2
		makePart(m, "SoilRow" .. tostring(row), Vector3.new(22, 0.38, 2.3), CFrame.new(center.X, y + 0.16, rz), SOIL_TILLED, Enum.Material.Ground, false)
		for cx = -8.5, 8.5, 3.4 do
			local cropCol = if (row + math.floor(cx)) % 2 == 0 then Color3.fromRGB(76, 152, 62) else Color3.fromRGB(98, 174, 72)
			makePart(m, "Crop", Vector3.new(1.3, 1.1, 1.3), CFrame.new(center.X + cx, y + 0.85, rz), cropCol, Enum.Material.Grass, false, false)
		end
	end
	addLantern(m, center + Vector3.new(5.5, 0, 10.5))
	m.Parent = parent
end

-- Exact terrain height query (raycasts ONLY against 01_Terrain!) for flush trees, boulders, & Thieves
local NON_WALKABLE_NAMES: { [string]: boolean } = {
	CoastalSea = true,
	CoastalSea_Main = true,
	CoastalSea_FarWest = true,
	CoastalSea_FarEast = true,
	CoastalSea_FarNorth = true,
	RiverWater = true,
	HighlandPond = true,
	BayLagoonWater = true,
	OasisWater = true,
	SeaFloor = true,
	BigBaySeaFloor = true,
}

local prairieHeightAt: (x: number, z: number) -> number

-- Raycast walkable terrain/plateau surface at (x, z), rejecting cliffs, walls, roofs & ocean floor!
-- Falls back analytically to exact Smooth Prairie heightfield on frame 0 before Terrain physics broadphase flushes.
function PrairieTerrainBuilder.SampleWalkableGround(x: number, z: number): number?
	local tf = terrainFolderRef
	if not (tf and tf.Parent) then
		local w = workspace:FindFirstChild("HavenbrookWorld")
		local found = if w then w:FindFirstChild("01_Terrain") else nil
		tf = if found and found:IsA("Folder") then found else nil
		terrainFolderRef = tf
	end
	if not tf then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { tf, workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(x, 180, z), Vector3.new(0, -205, 0), params)
	if hit and hit.Instance then
		if hit.Instance == workspace.Terrain then
			if hit.Material == Enum.Material.Water or hit.Normal.Y < 0.70 or hit.Position.Y < 1.2 then
				return nil
			end
			return hit.Position.Y
		end
		if not NON_WALKABLE_NAMES[hit.Instance.Name] and hit.Instance:GetAttribute("IsCliffWall") ~= true then
			if hit.Normal.Y >= 0.78 and hit.Position.Y >= 1.2 then
				return hit.Position.Y
			end
		end
	end
	-- Analytical Smooth Prairie fallback (matches calibrated Terrain voxel top to within +-0.15 studs on frame 0!)
	if prairieHeightAt and x >= 52 and x <= 308 and z >= -428 and z <= 444 then
		local insideMineCutout = (x >= 288 and z <= -152)
		local insideWaterfallBluff = (x <= 86 and z >= -248 and z <= -112)
		if not insideMineCutout and not insideWaterfallBluff then
			local h = prairieHeightAt(x, z)
			if h >= 1.2 then
				return h
			end
		end
	end
	return nil
end

-- ============================================================================
-- DECORATIVE BIOME FLORA (Saguaro Cacti, Giant Forest Canopies)
-- (Big Bay Palm Trees live in server/World/BigBayBuilder.luau)
-- ============================================================================
local function buildCactus(parent: Instance, pos: Vector3, height: number, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = "DesertCactus"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local col = Color3.fromRGB(78, 134, 68)
	makePart(m, "Stem", Vector3.new(1.8, height, 1.8), cf * CFrame.new(0, height * 0.5, 0), col, Enum.Material.Grass)
	makePart(m, "ArmL_H", Vector3.new(2.6, 1.3, 1.3), cf * CFrame.new(-1.8, height * 0.56, 0), col, Enum.Material.Grass)
	makePart(m, "ArmL_V", Vector3.new(1.3, height * 0.34, 1.3), cf * CFrame.new(-2.8, height * 0.56 + height * 0.16, 0), col, Enum.Material.Grass)
	makePart(m, "ArmR_H", Vector3.new(2.4, 1.3, 1.3), cf * CFrame.new(1.7, height * 0.42, 0), col, Enum.Material.Grass)
	makePart(m, "ArmR_V", Vector3.new(1.3, height * 0.28, 1.3), cf * CFrame.new(2.6, height * 0.42 + height * 0.14, 0), col, Enum.Material.Grass)
	m.Parent = parent
end

-- ============================================================================
-- ICONIC PRAIRIE & BIOME LANDMARKS
-- ============================================================================
local function buildWindmill(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "PrairieWindmill"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(15), 0)
	makePart(m, "StoneBase", Vector3.new(13, 6.5, 13), cf * CFrame.new(0, 3.25, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "TowerMid", Vector3.new(10.6, 11, 10.6), cf * CFrame.new(0, 12.0, 0), Color3.fromRGB(228, 218, 198), Enum.Material.SmoothPlastic)
	makePart(m, "TowerTop", Vector3.new(8.8, 7.5, 8.8), cf * CFrame.new(0, 21.25, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "RoofCap", Vector3.new(10.4, 2.4, 10.4), cf * CFrame.new(0, 26.2, 0), ROOF_SLATE, Enum.Material.Slate)
	makePart(m, "RoofSpire", Vector3.new(5.6, 2.6, 5.6), cf * CFrame.new(0, 28.6, 0), ROOF_SLATE, Enum.Material.Slate)

	for _, cx in { -5.2, 5.2 } do
		for _, cz in { -5.2, 5.2 } do
			makePart(m, "Brace", Vector3.new(0.85, 11.4, 0.85), cf * CFrame.new(cx, 12.0, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "MillDoor", Vector3.new(3.6, 5.6, 0.4), cf * CFrame.new(0, 2.8, 6.6), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "MillWindow", Vector3.new(2.4, 2.8, 0.4), cf * CFrame.new(0, 13.5, 5.4), Color3.fromRGB(255, 224, 146), Enum.Material.Neon, false)

	local hubCF = cf * CFrame.new(0, 21.5, 5.2) * CFrame.Angles(0, 0, math.rad(22))
	makePart(m, "Hub", Vector3.new(2.2, 2.2, 2.6), hubCF, TIMBER_DARK, Enum.Material.Wood)
	for _, ang in { 0, 90, 180, 270 } do
		local bladeCF = hubCF * CFrame.Angles(0, 0, math.rad(ang))
		makePart(m, "Spar" .. tostring(ang), Vector3.new(0.65, 16.5, 0.55), bladeCF * CFrame.new(0, 8.2, 0.8), TIMBER_DARK, Enum.Material.Wood, false)
		makePart(m, "Sail" .. tostring(ang), Vector3.new(3.4, 12.0, 0.25), bladeCF * CFrame.new(1.7, 9.4, 0.9), Color3.fromRGB(240, 232, 210), Enum.Material.Fabric, false)
	end

	makePart(m, "GrainCrateA", Vector3.new(2.6, 2.4, 2.6), cf * CFrame.new(-8.2, 1.2, 4.0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "GrainCrateB", Vector3.new(2.2, 2.0, 2.2), cf * CFrame.new(-8.4, 3.4, 3.8) * CFrame.Angles(0, 0.35, 0), TIMBER_LIGHT, Enum.Material.WoodPlanks)
	m.Parent = parent
end

local function buildBanditCamp(parent: Instance, name: string, pos: Vector3, withWatchtower: boolean)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
	-- Deep stone foundation skirt sunk 3.2 studs into smooth rolling hillside so zero corners ever float!
	if withWatchtower then
		makePart(m, "TowerFoundation", Vector3.new(14.2, 4.8, 14.2), cf * CFrame.new(0, -0.8, 0), COBBLE_DARK, Enum.Material.Rock)
		makePart(m, "TowerBase", Vector3.new(13, 1.6, 13), cf * CFrame.new(0, 0.8, 0), COBBLE_DARK, Enum.Material.Cobblestone)
		makePart(m, "WallN", Vector3.new(11.6, 18, 1.4), cf * CFrame.new(0, 10.6, -5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallW", Vector3.new(1.4, 15, 11.6), cf * CFrame.new(-5.2, 9.1, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallE", Vector3.new(1.4, 12, 11.6), cf * CFrame.new(5.2, 7.6, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallS_L", Vector3.new(3.6, 10, 1.4), cf * CFrame.new(-4.0, 6.6, 5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallS_R", Vector3.new(3.6, 7.5, 1.4), cf * CFrame.new(4.0, 5.35, 5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "RubbleA", Vector3.new(3.2, 2.2, 2.8), cf * CFrame.new(7.5, 0.7, 5.2) * CFrame.Angles(0, 0.5, 0), COBBLE_DARK, Enum.Material.Rock)
		makePart(m, "RubbleB", Vector3.new(2.2, 1.8, 2.2), cf * CFrame.new(9.2, 0.5, 2.6) * CFrame.Angles(0, -0.3, 0), COBBLE_MAIN, Enum.Material.Rock)
	end

	local tentWorld = pos + Vector3.new(-12, 0, 8)
	local tentY = PrairieTerrainBuilder.SampleWalkableGround(tentWorld.X, tentWorld.Z) or pos.Y
	local tentCF = CFrame.new(tentWorld.X, tentY - 0.35, tentWorld.Z) * CFrame.Angles(0, math.rad(28), 0)
	makeWedge(m, "TentL", Vector3.new(8.5, 5.4, 4.4), tentCF * CFrame.new(-2.2, 2.7, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(152, 54, 48), Enum.Material.Fabric)
	makeWedge(m, "TentR", Vector3.new(8.5, 5.4, 4.4), tentCF * CFrame.new(2.2, 2.7, 0) * CFrame.Angles(0, math.rad(-90), 0), Color3.fromRGB(132, 46, 42), Enum.Material.Fabric)

	local firePos = pos + Vector3.new(-4, 0, 12)
	local fireY = PrairieTerrainBuilder.SampleWalkableGround(firePos.X, firePos.Z) or pos.Y
	addCampfire(m, "CampFire", Vector3.new(firePos.X, fireY - 0.15, firePos.Z))

	for bx = -10, 8, 6 do
		local barPos = pos + Vector3.new(bx, 0, 20)
		local barY = PrairieTerrainBuilder.SampleWalkableGround(barPos.X, barPos.Z) or pos.Y
		makePart(m, "Barricade", Vector3.new(4.8, 3.2, 0.7), CFrame.new(barPos.X, barY + 1.1, barPos.Z) * CFrame.Angles(math.rad(-14), 0, 0), TIMBER_DARK, Enum.Material.WoodPlanks)
	end
	m.Parent = parent
end

local function buildBanditDenGate(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "BanditDenArchway"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
	makePart(m, "DenPillarN", Vector3.new(4.8, 15, 4.8), cf * CFrame.new(0, 7.5, -8.5), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "DenPillarS", Vector3.new(4.8, 15, 4.8), cf * CFrame.new(0, 7.5, 8.5), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "DenLintel", Vector3.new(5.6, 4.2, 22.0), cf * CFrame.new(0, 15.6, 0), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "DenShadowWall", Vector3.new(2.0, 13.5, 14.0), cf * CFrame.new(2.2, 6.75, 0), Color3.fromRGB(16, 14, 20), Enum.Material.SmoothPlastic)

	local sign = makePart(m, "DenSign", Vector3.new(0.45, 2.5, 13.4), cf * CFrame.new(-3.0, 15.6, 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Left, "BANDIT KING'S DEN", Color3.fromRGB(255, 148, 96))

	for _, bz in { -10.5, 10.5 } do
		makePart(m, "BrazierBase", Vector3.new(2.4, 3.2, 2.4), cf * CFrame.new(-3.6, 1.6, bz), COBBLE_DARK, Enum.Material.Slate)
		local flame = makePart(m, "BrazierFire", Vector3.new(1.5, 1.0, 1.5), cf * CFrame.new(-3.6, 3.5, bz), Color3.fromRGB(255, 140, 38), Enum.Material.Neon, false, false)
		local f = Instance.new("Fire")
		f.Size = 3.4
		f.Heat = 4
		f.Parent = flame
	end
	m.Parent = parent
end

-- 3-Way Pilgrammed Crossroads Signpost at the Heart of The Prairie (Left = Big Bay, Forward = Desert, Right = Forest!)
local function buildCrossroadsSignpost(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "PrairieCrossroadsSignpost"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makePart(m, "StoneBase", Vector3.new(3.4, 1.0, 3.4), CFrame.new(pos + Vector3.new(0, 0.5, 0)), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "MainPost", Vector3.new(0.85, 12.6, 0.85), CFrame.new(pos + Vector3.new(0, 6.3, 0)), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "PostCap", Vector3.new(1.4, 0.5, 1.4), CFrame.new(pos + Vector3.new(0, 12.8, 0)), COBBLE_DARK, Enum.Material.Slate, false)

	-- Top Center Board (facing -X directly at player coming from Havenbrook Village!): FORWARD -> THE FOREST (CENTRAL HUB)!
	local desBoard = makePart(m, "SignDesert", Vector3.new(0.45, 2.2, 12.2), CFrame.new(pos + Vector3.new(-0.55, 11.2, 0)), Color3.fromRGB(128, 82, 46), Enum.Material.WoodPlanks, false)
	attachSignLabel(desBoard, Enum.NormalId.Left, "^  THE FOREST (HUB)  ^", Color3.fromRGB(148, 244, 138))
	attachSignLabel(desBoard, Enum.NormalId.Right, "^  HAVENBROOK  ^", Color3.fromRGB(255, 236, 174))

	-- Left Board (-Z): LEFT -> BANDIT KING'S DEN
	local bayBoard = makePart(m, "SignBigBay", Vector3.new(0.42, 2.1, 10.4), CFrame.new(pos + Vector3.new(0, 8.4, -5.4)), Color3.fromRGB(116, 74, 46), Enum.Material.WoodPlanks, false)
	attachSignLabel(bayBoard, Enum.NormalId.Left, "<-  BANDIT DEN", Color3.fromRGB(255, 168, 118))
	attachSignLabel(bayBoard, Enum.NormalId.Right, "BANDIT DEN  ->", Color3.fromRGB(255, 168, 118))

	-- Right Board (+Z): RIGHT -> ORCHARD / OUTPOST
	local forBoard = makePart(m, "SignForest", Vector3.new(0.42, 2.1, 10.6), CFrame.new(pos + Vector3.new(0, 5.6, 5.5)), Color3.fromRGB(108, 70, 44), Enum.Material.WoodPlanks, false)
	attachSignLabel(forBoard, Enum.NormalId.Left, "BIG BAY / DESERT (VIA FOREST) ->", Color3.fromRGB(168, 238, 255))
	attachSignLabel(forBoard, Enum.NormalId.Right, "<-  BIG BAY / DESERT (VIA FOREST)", Color3.fromRGB(168, 238, 255))

	addLantern(m, pos + Vector3.new(-3.2, 0, -3.2))
	m.Parent = parent
end

local function buildWaterfall(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "PrairieWaterfall"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makePart(m, "FallsCliffBack", Vector3.new(33.2, 25.4, 20), CFrame.new(45, 10.7, -112), CLIFF_ROCK, Enum.Material.Rock)
	makePart(m, "FallsCliffL", Vector3.new(10, 22, 14), CFrame.new(32, 9, -98), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "FallsCliffR", Vector3.new(10, 22, 14), CFrame.new(58, 9, -98), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "FallsGrassTop", Vector3.new(36, 1.6, 22), CFrame.new(45, 24.8, -112), GRASS_HIGH, Enum.Material.Grass)
	local lipWater = makePart(m, "FallsTopStream", Vector3.new(13.0, 1.4, 18.0), CFrame.new(45, 24.4, -109.5), WATER_RIVER, Enum.Material.SmoothPlastic, false, false)
	lipWater.Transparency = 0.2

	local sheet = makePart(m, "WaterSheet", Vector3.new(12.6, 25.0, 1.8), CFrame.new(45, 11.4, -101.2), Color3.fromRGB(98, 202, 244), Enum.Material.SmoothPlastic, false, false)
	sheet.Transparency = 0.24
	for idx, fx in { 40.8, 44.6, 48.8 } do
		local foamStripe = makePart(m, "FoamStream" .. tostring(idx), Vector3.new(1.7, 24.2, 0.45), CFrame.new(fx, 11.4, -100.1), Color3.fromRGB(232, 246, 255), Enum.Material.SmoothPlastic, false, false)
		foamStripe.Transparency = 0.16
	end
	local foamOuter = makePart(m, "SplashFoamOuter", Vector3.new(18.0, 0.9, 8.5), CFrame.new(45, -0.2, -97.8), Color3.fromRGB(224, 245, 255), Enum.Material.SmoothPlastic, false, false)
	foamOuter.Transparency = 0.24
	local foamInner = makePart(m, "SplashFoamCore", Vector3.new(13.0, 1.4, 4.6), CFrame.new(45, 0.15, -99.6), Color3.fromRGB(244, 250, 255), Enum.Material.SmoothPlastic, false, false)
	foamInner.Transparency = 0.12
	m.Parent = parent
end

local function buildSailboatModel(parent: Instance, name: string, boatCF: CFrame)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makePart(m, "Hull", Vector3.new(7.4, 2.2, 15.0), boatCF, TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "HullTrim", Vector3.new(7.8, 0.6, 15.4), boatCF * CFrame.new(0, 1.2, 0), TIMBER_DARK, Enum.Material.Wood)
	makeWedge(m, "Bow", Vector3.new(7.4, 2.2, 4.6), boatCF * CFrame.new(0, 0, -9.8) * CFrame.Angles(math.rad(180), 0, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "Mast", Vector3.new(0.65, 13.5, 0.65), boatCF * CFrame.new(0, 7.6, -1.0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "Boom", Vector3.new(0.45, 0.45, 9.2), boatCF * CFrame.new(0, 4.8, 3.2), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "BoatSail", Vector3.new(0.35, 9.5, 8.2), boatCF * CFrame.new(0.3, 9.5, 2.8), Color3.fromRGB(246, 242, 232), Enum.Material.Fabric, false)
	m.Parent = parent
end

local function buildCoastalPierAndBoat(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "CoastalPierAndBoat"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makeWedge(m, "PierEntryRamp", Vector3.new(11, 0.8, 4.0), CFrame.new(-19, 1.8, 102.0) * CFrame.Angles(0, math.rad(180), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "PierDeck", Vector3.new(11, 0.8, 44), CFrame.new(-19, 1.8, 126), TIMBER_MID, Enum.Material.WoodPlanks)
	for pz = 108, 146, 12 do
		for _, px in { -23.8, -14.2 } do
			makePart(m, "PierPiling", Vector3.new(0.95, 6.2, 0.95), CFrame.new(px, 0.4, pz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addLantern(m, Vector3.new(-23.2, 2.2, 144))
	addLantern(m, Vector3.new(-14.8, 2.2, 118))
	buildSailboatModel(m, "CoveSailboat", CFrame.new(-4, 0.1, 136) * CFrame.Angles(0, math.rad(-18), 0))
	m.Parent = parent
end

-- ============================================================================
-- COLD TRAIL SNOWY MOUNTAIN RANGE & ALPINE PINE PROPS (Fused to Dead Man's Grotto!)
-- ============================================================================
-- Authentic 5-tier stacked blocky Pilgrammed Cold Trail Snow Pine (Photos 1 & 2!)
local function buildSnowPineTree(parent: Instance, pos: Vector3, scale: number)
	local m = Instance.new("Model")
	m.Name = "ColdTrailPine"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local s = scale
	local trunkW = 2.0 * s
	local trunkH = 7.4 * s
	makePart(m, "Trunk", Vector3.new(trunkW, trunkH, trunkW), CFrame.new(pos + Vector3.new(0, trunkH * 0.5, 0)), PINE_TRUNK, Enum.Material.Wood)

	local tiers: { { w: number, h: number, y: number } } = {
		{ w = 9.4 * s, h = 2.6 * s, y = 7.4 * s },
		{ w = 7.6 * s, h = 2.5 * s, y = 10.1 * s },
		{ w = 5.8 * s, h = 2.4 * s, y = 12.7 * s },
		{ w = 4.0 * s, h = 2.3 * s, y = 15.2 * s },
		{ w = 2.3 * s, h = 2.2 * s, y = 17.6 * s },
	}
	for idx, tier in tiers do
		makePart(
			m,
			"PineTier" .. tostring(idx),
			Vector3.new(tier.w, tier.h, tier.w),
			CFrame.new(pos + Vector3.new(0, tier.y, 0)),
			PINE_NEEDLE,
			Enum.Material.Grass,
			false
		)
		makePart(
			m,
			"PineSnow" .. tostring(idx),
			Vector3.new(tier.w + 0.25 * s, 0.55 * s, tier.w + 0.25 * s),
			CFrame.new(pos + Vector3.new(0, tier.y + tier.h * 0.5 + 0.22 * s, 0)),
			COLD_SNOW,
			Enum.Material.Snow,
			false
		)
	end
	m.Parent = parent
end

-- Cozy glowing orange Cold Trail Campfire + snow-dusted sit logs (Photo 2!)
local function buildColdTrailCampfire(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "ColdTrailCampfire"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	for i = 0, 6 do
		local ang = math.rad(i * (360 / 7))
		makePart(
			m,
			"RingStone" .. tostring(i),
			Vector3.new(0.95, 0.65, 0.95),
			CFrame.new(pos + Vector3.new(math.cos(ang) * 1.9, 0.3, math.sin(ang) * 1.9)),
			CLIFF_DARK,
			Enum.Material.Slate
		)
	end
	makePart(m, "LogA", Vector3.new(3.0, 0.52, 0.62), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, math.rad(25), 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "LogB", Vector3.new(3.0, 0.52, 0.62), CFrame.new(pos + Vector3.new(0, 0.48, 0)) * CFrame.Angles(0, math.rad(-35), 0), TIMBER_DARK, Enum.Material.Wood)
	local ember = makePart(m, "EmberCore", Vector3.new(1.4, 0.7, 1.4), CFrame.new(pos + Vector3.new(0, 0.55, 0)), Color3.fromRGB(255, 134, 34), Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 3.8
	fire.Heat = 5.0
	fire.Color = Color3.fromRGB(255, 142, 32)
	fire.SecondaryColor = Color3.fromRGB(255, 218, 86)
	fire.Parent = ember
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 152, 56)
	pl.Brightness = 2.0
	pl.Range = 32
	pl.Shadows = false
	pl.Parent = ember
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")

	-- Flanking fallen timber benches dusted with snow
	makePart(m, "SitLogA", Vector3.new(5.4, 1.0, 1.15), CFrame.new(pos + Vector3.new(-4.8, 0.5, 1.4)) * CFrame.Angles(0, math.rad(16), 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "SitLogB", Vector3.new(5.0, 1.0, 1.15), CFrame.new(pos + Vector3.new(4.4, 0.5, -2.0)) * CFrame.Angles(0, math.rad(-22), 0), TIMBER_DARK, Enum.Material.Wood)
	m.Parent = parent
end

local function buildWesternMountainRange(terrainFolder: Folder, landmarksFolder: Folder)
	local mtn = Instance.new("Model")
	mtn.Name = "WesternCaveMountains"
	mtn.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Central Cold Trail Mountain Massif crowning cleanly ABOVE Dead Man's Grotto (Y = 49..118 — NEVER overlaps Cave interior!)
	buildSteppedPlateau(terrainFolder, "WestMtnCenterTier1", -415, -226, -110, 110, 49.0, 74.0, COLD_SNOW, MTN_SLATE, Enum.Material.Slate, Enum.Material.Snow)
	makePart(mtn, "WestMtnSeamPlugS", Vector3.new(178, 28, 48), CFrame.new(-305, 36, 86), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "WestMtnSeamPlugN", Vector3.new(178, 24, 48), CFrame.new(-305, 38, -86), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "WestMtnRearCore", Vector3.new(59, 52, 220), CFrame.new(-385.5, 24, 0), CLIFF_DARK, Enum.Material.Slate)
	buildSteppedPlateau(terrainFolder, "WestMtnCenterTier2", -420, -264, -84, 78, 74.0, 98.0, COLD_SNOW, MTN_PEAK, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnSummitSpire", -410, -310, -44, 36, 98.0, 118.0, COLD_SNOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)
	makePart(mtn, "CentralRidgeN", Vector3.new(34, 44, 46), CFrame.new(-228, 71, -72), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "CentralRidgeNSnow", Vector3.new(35, 2.0, 47), CFrame.new(-228, 93.8, -72), COLD_SNOW, Enum.Material.Snow)
	makePart(mtn, "CentralRidgeS", Vector3.new(36, 38, 48), CFrame.new(-234, 68, 74), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "CentralRidgeSSnow", Vector3.new(37, 2.0, 49), CFrame.new(-234, 87.8, 74), COLD_SNOW, Enum.Material.Snow)
	makePart(mtn, "SummitCragA", Vector3.new(28, 22, 28), CFrame.new(-344, 128, -12), MTN_PEAK, Enum.Material.Slate)
	makePart(mtn, "SummitCragASnow", Vector3.new(29, 2.2, 29), CFrame.new(-344, 139.8, -12), COLD_SNOW, Enum.Material.Snow)
	makePart(mtn, "SummitCragB", Vector3.new(24, 16, 26), CFrame.new(-308, 108, 48), MTN_SLATE, Enum.Material.Slate)

	-- Northern Cold Trail Alpine Wing
	buildSteppedPlateau(terrainFolder, "WestMtnNorthBase", -395, -188, -265, -62, -2.0, 26.0, COLD_SNOW_SHADOW, MTN_SLATE, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthMid", -405, -220, -250, -92, 26.0, 56.0, COLD_SNOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthPeak", -395, -266, -226, -120, 56.0, 88.0, COLD_SNOW, MTN_PEAK, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthSpire", -375, -304, -196, -142, 88.0, 106.0, COLD_SNOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)

	buildSlopeRamp(terrainFolder, "MtnPassRamp", -188, -162, -162, -138, 10.0, 26.0, "-X", COBBLE_MAIN, Enum.Material.Slate)
	for s = 1, 10 do
		local t = s / 11
		local sx = -162 - 26 * t
		local sy = 10.0 + 16.0 * t
		makePart(mtn, "MtnPassStep" .. tostring(s), Vector3.new(2.2, 0.5, 23.0), CFrame.new(sx, sy - 0.1, -150), COBBLE_DARK, Enum.Material.Slate, false)
	end
	makePart(mtn, "MtnPassPillarN", Vector3.new(7, 22, 8), CFrame.new(-174, 24, -167), CLIFF_DARK, Enum.Material.Slate)
	makePart(mtn, "MtnPassPillarS", Vector3.new(7, 22, 8), CFrame.new(-174, 24, -133), CLIFF_DARK, Enum.Material.Slate)

	-- Southern Cold Trail Alpine Wing
	buildSteppedPlateau(terrainFolder, "WestMtnSouthBase", -395, -188, 62, 245, -2.0, 22.0, COLD_SNOW_SHADOW, MTN_SLATE, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthMid", -405, -224, 88, 228, 22.0, 50.0, COLD_SNOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthPeak", -392, -268, 114, 202, 50.0, 82.0, COLD_SNOW, MTN_PEAK, Enum.Material.Slate, Enum.Material.Snow)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthSpire", -368, -304, 134, 182, 82.0, 98.0, COLD_SNOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)
	buildSlopeRamp(terrainFolder, "SouthMtnRamp", -188, -164, 128, 152, 12.0, 22.0, "-X", COLD_SNOW_SHADOW, Enum.Material.Snow)

	-- Scenic skyline Snow Pines crowning the Cold Trail ridges (visible from Village & Prairie!)
	for _, pSpec in {
		{ pos = Vector3.new(-244, 74.0, -48), sc = 1.15 },
		{ pos = Vector3.new(-252, 74.0, 44), sc = 1.25 },
		{ pos = Vector3.new(-234, 56.0, -118), sc = 1.10 },
		{ pos = Vector3.new(-204, 26.0, -112), sc = 1.05 },
		{ pos = Vector3.new(-214, 26.0, -188), sc = 1.20 },
		{ pos = Vector3.new(-238, 50.0, 116), sc = 1.15 },
		{ pos = Vector3.new(-208, 22.0, 108), sc = 1.05 },
		{ pos = Vector3.new(-214, 22.0, 174), sc = 1.20 },
	} do
		buildSnowPineTree(mtn, pSpec.pos, pSpec.sc)
	end
	mtn.Parent = landmarksFolder
end

-- ============================================================================
-- 1. LEFT PATH (-Z): BIG BAY & DOJO'S APPROACH -> Delegated to World/BigBayBuilder.luau
-- ============================================================================

-- ============================================================================
-- 2. RIGHT PATH (+Z): MASSIVE 10x THE FOREST -> Delegated to World/ForestBuilder.luau
-- ============================================================================

-- ============================================================================
-- 3. FORWARD PATH (+X PAST CENTRAL FOREST): DESERT OF FOREBODING TERROR (supports worldOffset!)
-- ============================================================================
local function buildDesertRegion(parentTerrain: Folder, parentLandmarks: Folder, parentNature: Folder, worldOffset: Vector3?)
	local offset = worldOffset or Vector3.zero
	local terrainFolder = Instance.new("Folder")
	local landmarksFolder = Instance.new("Folder")
	local natureFolder = Instance.new("Folder")

	-- TOWERING LAYERED SANDSTONE CANYON CLIFFS & PHOTO-1 CARVED ROCK ARCHWAY (connects flush to ForestToDesertRamp!)
	buildSteppedPlateau(terrainFolder, "DesertMesaWallN_Base", 428, 480, -240, -24, -2, 38.0, DESERT_ROCK, DESERT_ROCK_DARK, Enum.Material.Sandstone, Enum.Material.Sandstone)
	buildSteppedPlateau(terrainFolder, "DesertMesaWallN_Mid", 434, 476, -210, -34, 38.0, 58.0, DESERT_SAND, DESERT_ROCK, Enum.Material.Sandstone, Enum.Material.Sandstone)
	buildSteppedPlateau(terrainFolder, "DesertMesaWallN_Peak", 442, 472, -160, -56, 58.0, 74.0, DESERT_SAND_HIGH, DESERT_ROCK_DARK, Enum.Material.Sandstone, Enum.Material.Sandstone)

	buildSteppedPlateau(terrainFolder, "DesertMesaWallS_Base", 428, 480, 24, 240, -2, 38.0, DESERT_ROCK, DESERT_ROCK_DARK, Enum.Material.Sandstone, Enum.Material.Sandstone)
	buildSteppedPlateau(terrainFolder, "DesertMesaWallS_Mid", 434, 476, 34, 210, 38.0, 56.0, DESERT_SAND, DESERT_ROCK, Enum.Material.Sandstone, Enum.Material.Sandstone)
	buildSteppedPlateau(terrainFolder, "DesertMesaWallS_Peak", 442, 472, 56, 158, 56.0, 72.0, DESERT_SAND_HIGH, DESERT_ROCK_DARK, Enum.Material.Sandstone, Enum.Material.Sandstone)

	-- Massive Photo-1 Natural Rock Bridge crowning OVER the 48-stud-wide Desert Canyon Pass (Y = 30..46, clear 18-stud tunnel!)
	local archModel = Instance.new("Model")
	archModel.Name = "DesertCanyonArchway"
	archModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(archModel, "ArchSpanCore", Vector3.new(38, 12, 56), CFrame.new(454, 36.0, 0), DESERT_ROCK, Enum.Material.Sandstone)
	makePart(archModel, "ArchSpanCrown", Vector3.new(30, 8, 66), CFrame.new(454, 45.0, 0), DESERT_ROCK_DARK, Enum.Material.Sandstone)
	makePart(archModel, "ArchShoulderN", Vector3.new(40, 8, 12), CFrame.new(454, 28.0, -24), DESERT_ROCK_DARK, Enum.Material.Sandstone)
	makePart(archModel, "ArchShoulderS", Vector3.new(40, 8, 12), CFrame.new(454, 28.0, 24), DESERT_ROCK_DARK, Enum.Material.Sandstone)
	local dSign = makePart(archModel, "DesertGateSign", Vector3.new(0.6, 3.6, 24.0), CFrame.new(434.4, 33.5, 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(dSign, Enum.NormalId.Left, "DESERT OF FOREBODING TERROR  ->", Color3.fromRGB(255, 218, 118))
	addLantern(archModel, Vector3.new(432, 12.0, -20))
	addLantern(archModel, Vector3.new(432, 12.0, 20))
	archModel.Parent = landmarksFolder

	-- Vast Rolling Golden Desert Dunes (X = 434..665, Z = -215..+215, Base Y = 12.0!)
	buildSteppedPlateau(terrainFolder, "DesertMainDunesBase", 434, 665, -215, 215, -2, 12.0, DESERT_SAND, DESERT_ROCK, Enum.Material.Sandstone, Enum.Material.Sand)

	-- Stepped Golden Dune Terraces (North, South, & East) with smooth walkable sand ramps
	buildSteppedPlateau(terrainFolder, "DesertDuneN_Mid", 492, 620, -196, -74, 12.0, 18.0, DESERT_SAND_HIGH, DESERT_ROCK, Enum.Material.Sandstone, Enum.Material.Sand)
	buildSlopeRamp(terrainFolder, "DesertDuneNRamp", 516, 558, -74, -52, 12.0, 18.0, "-Z", DESERT_SAND_HIGH, Enum.Material.Sand)
	buildSteppedPlateau(terrainFolder, "DesertDuneN_High", 538, 616, -184, -112, 18.0, 24.0, DESERT_SAND_HIGH, DESERT_ROCK_DARK, Enum.Material.Sandstone, Enum.Material.Sand)

	buildSteppedPlateau(terrainFolder, "DesertDuneS_Mid", 492, 626, 72, 198, 12.0, 18.0, DESERT_SAND_HIGH, DESERT_ROCK, Enum.Material.Sandstone, Enum.Material.Sand)
	buildSlopeRamp(terrainFolder, "DesertDuneSRamp", 516, 558, 50, 72, 12.0, 18.0, "+Z", DESERT_SAND_HIGH, Enum.Material.Sand)
	buildSteppedPlateau(terrainFolder, "DesertDuneS_High", 542, 618, 114, 186, 18.0, 24.0, DESERT_SAND_HIGH, DESERT_ROCK_DARK, Enum.Material.Sandstone, Enum.Material.Sand)

	-- Desert Outpost Oasis Camp & Weathered Temple Ruins (X = 496..648, Y = 12.0)
	local desertModel = Instance.new("Model")
	desertModel.Name = "DesertOutpostAndTemple"
	desertModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Shimmering Oasis Pool right beside the Outpost & Desert Mirror (X = 532, Z = 18)
	makePart(desertModel, "OasisRim", Vector3.new(32, 0.8, 26), CFrame.new(534, 12.2, 20), DESERT_ROCK, Enum.Material.Sandstone)
	local oasis = makePart(terrainFolder, "OasisWater", Vector3.new(26, 0.9, 20), CFrame.new(534, 12.35, 20), WATER_BAY, Enum.Material.SmoothPlastic, true, false)
	oasis.Transparency = 0.14
	addCampfire(desertModel, "DesertOasisCampfire", Vector3.new(506, 12.0, 10))

	-- Merchant Outpost Canopies (warm crimson & gold Pilgrammed Deserted Paradise vibe!)
	for idx, tc in {
		{ x = 498, z = 26, col = Color3.fromRGB(184, 62, 46) },
		{ x = 526, z = -32, col = Color3.fromRGB(204, 146, 48) },
	} do
		local cPos = Vector3.new(tc.x, 12.0, tc.z)
		for _, dx in { -5.5, 5.5 } do
			for _, dz in { -4.2, 4.2 } do
				makePart(desertModel, "TentPole" .. tostring(idx), Vector3.new(0.45, 7.6, 0.45), CFrame.new(cPos + Vector3.new(dx, 3.8, dz)), TIMBER_DARK, Enum.Material.Wood)
			end
		end
		makePart(desertModel, "TentCanopy" .. tostring(idx), Vector3.new(12.6, 0.65, 9.8), CFrame.new(cPos + Vector3.new(0, 7.8, 0)) * CFrame.Angles(math.rad(6), 0, 0), tc.col, Enum.Material.Fabric)
		makePart(desertModel, "TentRug" .. tostring(idx), Vector3.new(9.5, 0.18, 7.0), CFrame.new(cPos + Vector3.new(0, 0.1, 0)), Color3.fromRGB(142, 48, 42), Enum.Material.Fabric, false)
	end

	-- Ancient Sandstone Obelisks flanking the road to the Temple of Foreboding Terror!
	for _, oz in { -18, 18 } do
		for _, ox in { 566, 594 } do
			makePart(desertModel, "ObeliskBase", Vector3.new(5.2, 2.2, 5.2), CFrame.new(ox, 13.1, oz), DESERT_ROCK_DARK, Enum.Material.Sandstone)
			makePart(desertModel, "ObeliskShaft", Vector3.new(3.4, 15.0, 3.4), CFrame.new(ox, 21.6, oz), DESERT_ROCK, Enum.Material.Sandstone)
			makePart(desertModel, "ObeliskCap", Vector3.new(2.2, 2.4, 2.2), CFrame.new(ox, 30.2, oz), DESERT_SAND_HIGH, Enum.Material.Sandstone)
		end
	end

	-- Distant Towering Stepped Sandstone Pyramid Silhouette ("Temple of Foreboding Terror", X = 636, Z = 0)
	makePart(desertModel, "TempleTier1", Vector3.new(44, 10, 68), CFrame.new(636, 17.0, 0), DESERT_ROCK, Enum.Material.Sandstone)
	makePart(desertModel, "TempleTier2", Vector3.new(32, 12, 50), CFrame.new(640, 28.0, 0), DESERT_ROCK_DARK, Enum.Material.Sandstone)
	makePart(desertModel, "TempleTier3", Vector3.new(20, 12, 32), CFrame.new(644, 40.0, 0), DESERT_ROCK, Enum.Material.Sandstone)
	makePart(desertModel, "TempleSummit", Vector3.new(12, 10, 18), CFrame.new(646, 51.0, 0), DESERT_SAND_HIGH, Enum.Material.Sandstone)
	makePart(desertModel, "TempleDoorVoid", Vector3.new(2.4, 12, 14), CFrame.new(614.2, 18.0, 0), Color3.fromRGB(16, 12, 10), Enum.Material.SmoothPlastic)
	local tSign = makePart(desertModel, "TempleSign", Vector3.new(0.5, 2.6, 16.0), CFrame.new(613.2, 25.5, 0), DESERT_ROCK_DARK, Enum.Material.Sandstone, false)
	attachSignLabel(tSign, Enum.NormalId.Left, "TEMPLE OF FOREBODING TERROR", Color3.fromRGB(255, 206, 114))
	desertModel.Parent = landmarksFolder

	-- Oasis Palms & Scattered Desert Saguaro Cacti
	for _, dp in {
		{ x = 522, y = 12.0, z = 34, h = 15, yaw = 20 },
		{ x = 548, y = 12.0, z = 32, h = 16, yaw = -120 },
		{ x = 546, y = 12.0, z = 4, h = 14, yaw = 110 },
	} do
		BigBayBuilder.BuildPalmTree(natureFolder, Vector3.new(dp.x, dp.y, dp.z), dp.h, dp.yaw)
	end
	for _, cc in {
		{ x = 488, y = 12.0, z = -42, h = 9.5, yaw = 25 },
		{ x = 502, y = 12.0, z = -66, h = 11.0, yaw = 90 },
		{ x = 556, y = 18.0, z = -98, h = 10.5, yaw = -40 },
		{ x = 584, y = 12.0, z = -48, h = 12.0, yaw = 145 },
		{ x = 490, y = 12.0, z = 54, h = 10.0, yaw = -20 },
		{ x = 562, y = 18.0, z = 96, h = 11.5, yaw = 65 },
		{ x = 588, y = 12.0, z = 52, h = 9.0, yaw = 170 },
		{ x = 602, y = 18.0, z = -132, h = 12.5, yaw = 10 },
		{ x = 606, y = 18.0, z = 136, h = 11.0, yaw = -85 },
	} do
		buildCactus(natureFolder, Vector3.new(cc.x, cc.y, cc.z), cc.h, cc.yaw)
	end

	-- Translate entire Desert biome cleanly past Central Forest by worldOffset!
	if offset ~= Vector3.zero then
		for _, bucket in { terrainFolder, landmarksFolder, natureFolder } do
			for _, desc in bucket:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.CFrame = desc.CFrame + offset
				end
			end
		end
	end
	for _, ch in terrainFolder:GetChildren() do ch.Parent = parentTerrain end
	for _, ch in landmarksFolder:GetChildren() do ch.Parent = parentLandmarks end
	for _, ch in natureFolder:GetChildren() do ch.Parent = parentNature end
	terrainFolder:Destroy()
	landmarksFolder:Destroy()
	natureFolder:Destroy()
end

-- ============================================================================
-- CURATED CHOPPABLE TREE SITES (~110 varied-size Pilgrammed trees across Prairie & Forest!)
-- ============================================================================
local TREE_SITES: { TreeSite } = {
	-- Western Foothills below Cold Trail snowline (keep snowy Cold Trail reserved for Snow Pines!)
	{ x = -142, z = -42, forcedTier = "Giant" },
	{ x = -138, z = 36, forcedTier = "Medium" },
	{ x = -114, z = -48, forcedTier = "Small" },
	{ x = -112, z = 44, forcedTier = "Large" },
	{ x = -126, z = -26, forcedTier = "Medium" },
	-- Northwest Meadow & Foothill Pass
	{ x = -152, z = -96, forcedTier = "Large" },
	{ x = -134, z = -136, forcedTier = "Medium" },
	{ x = -154, z = -188, forcedTier = "Giant" },
	{ x = -124, z = -212, forcedTier = "Medium" },
	{ x = -102, z = -168, forcedTier = "Small" },
	-- Northern Windmill Highlands & North Farmstead
	{ x = -72, z = -136, forcedTier = "Large" },
	{ x = -46, z = -152, forcedTier = "Medium" },
	{ x = -68, z = -206, forcedTier = "Giant" },
	{ x = -18, z = -222, forcedTier = "Large" },
	{ x = 14, z = -166, forcedTier = "Small" },
	{ x = 18, z = -218, forcedTier = "Medium" },
	{ x = 22, z = -94, forcedTier = "Medium" },
	-- Upper Waterfall Highlands
	{ x = 76, z = -162, forcedTier = "Large" },
	{ x = 104, z = -188, forcedTier = "Giant" },
	{ x = 68, z = -224, forcedTier = "Medium" },
	-- =========================================================================
	-- NATURAL PRAIRIE GROVES (12 perimeter hillside & bluff groves across Z=-355..+375!)
	-- Clustered densely along hillsides, riverbanks & cliff edges; center fighting plains stay wide open!
	-- Mix of Mature choppable trees (Medium/Large/Giant) & Young un-choppable Saplings (Tunas) on grove fringes!
	-- =========================================================================
	-- Grove 1: Bridge East Entrance & North Riverbank Copse
	{ x = 84, z = -36, forcedTier = "Large" },
	{ x = 98, z = -50, forcedTier = "Medium" },
	{ x = 76, z = -56, forcedTier = "Sapling" },
	{ x = 82, z = -78, forcedTier = "Large" },
	{ x = 98, z = -88, forcedTier = "Medium" },
	{ x = 112, z = -66, forcedTier = "Sapling" },
	-- Grove 2: Bridge South Riverbank & West Coastline Grove
	{ x = 82, z = 44, forcedTier = "Giant" },
	{ x = 96, z = 58, forcedTier = "Medium" },
	{ x = 74, z = 68, forcedTier = "Sapling" },
	{ x = 112, z = 52, forcedTier = "Medium" },
	{ x = 86, z = 96, forcedTier = "Large" },
	{ x = 104, z = 106, forcedTier = "Sapling" },
	-- Grove 3: Northwest Watchtower Hill Grove (flanking Watchtower at 142, -148)
	{ x = 112, z = -132, forcedTier = "Giant" },
	{ x = 122, z = -166, forcedTier = "Large" },
	{ x = 104, z = -152, forcedTier = "Sapling" },
	{ x = 166, z = -174, forcedTier = "Medium" },
	{ x = 118, z = -196, forcedTier = "Large" },
	{ x = 136, z = -206, forcedTier = "Sapling" },
	-- Grove 4: Far North Sea-Bluff Groves (Z = -258..-348 framing the Northern Ocean!)
	{ x = 114, z = -274, forcedTier = "Giant" },
	{ x = 134, z = -290, forcedTier = "Large" },
	{ x = 104, z = -296, forcedTier = "Medium" },
	{ x = 148, z = -272, forcedTier = "Sapling" },
	{ x = 228, z = -286, forcedTier = "Large" },
	{ x = 248, z = -302, forcedTier = "Medium" },
	{ x = 236, z = -324, forcedTier = "Sapling" },
	{ x = 266, z = -290, forcedTier = "Giant" },
	{ x = 278, z = -314, forcedTier = "Medium" },
	-- Grove 5: Bandit Mine Ridge & Eastern Cliff Fringe (framing Mine entrance at 288, -172)
	{ x = 248, z = -130, forcedTier = "Large" },
	{ x = 268, z = -122, forcedTier = "Medium" },
	{ x = 284, z = -104, forcedTier = "Large" },
	{ x = 258, z = -108, forcedTier = "Sapling" },
	{ x = 244, z = -214, forcedTier = "Giant" },
	{ x = 266, z = -224, forcedTier = "Medium" },
	{ x = 278, z = -246, forcedTier = "Large" },
	{ x = 254, z = -242, forcedTier = "Sapling" },
	-- Grove 6: Eastern Forest Foothill Border Groves (hugging X = 256..294 north & south of Forest Stairs)
	{ x = 262, z = -54, forcedTier = "Giant" },
	{ x = 282, z = -48, forcedTier = "Large" },
	{ x = 254, z = -72, forcedTier = "Sapling" },
	{ x = 286, z = -76, forcedTier = "Medium" },
	{ x = 268, z = 48, forcedTier = "Large" },
	{ x = 288, z = 62, forcedTier = "Giant" },
	{ x = 256, z = 66, forcedTier = "Sapling" },
	{ x = 282, z = 96, forcedTier = "Medium" },
	{ x = 272, z = 128, forcedTier = "Large" },
	{ x = 288, z = 148, forcedTier = "Sapling" },
	-- Grove 7: Vista Arch Western Shoulder Copse (keeps open south-central lawn wide open!)
	{ x = 134, z = 114, forcedTier = "Large" },
	{ x = 148, z = 132, forcedTier = "Medium" },
	{ x = 122, z = 136, forcedTier = "Sapling" },
	-- Grove 8: Southwest Coastal Meadow Grove (hugging western sea bluff)
	{ x = 86, z = 178, forcedTier = "Giant" },
	{ x = 104, z = 194, forcedTier = "Medium" },
	{ x = 78, z = 204, forcedTier = "Sapling" },
	{ x = 116, z = 178, forcedTier = "Large" },
	{ x = 90, z = 236, forcedTier = "Large" },
	{ x = 106, z = 252, forcedTier = "Sapling" },
	-- Grove 9: South Bandit Outpost & SE Cliff Woodland Fringe (around Outpost at 236, 248)
	{ x = 274, z = 208, forcedTier = "Giant" },
	{ x = 288, z = 234, forcedTier = "Large" },
	{ x = 276, z = 276, forcedTier = "Large" },
	{ x = 260, z = 296, forcedTier = "Medium" },
	{ x = 288, z = 296, forcedTier = "Sapling" },
	{ x = 248, z = 308, forcedTier = "Sapling" },
	-- Grove 10: Far Southern Sea-Breeze Coastal Groves (Z = +308..+368 framing the Southern Sea!)
	{ x = 98, z = 310, forcedTier = "Large" },
	{ x = 116, z = 326, forcedTier = "Medium" },
	{ x = 88, z = 336, forcedTier = "Sapling" },
	{ x = 216, z = 336, forcedTier = "Giant" },
	{ x = 236, z = 348, forcedTier = "Medium" },
	{ x = 202, z = 356, forcedTier = "Sapling" },
	-- Grove 11: Mid-North Rolling Meadow Copses (fills empty north-central stretches while keeping trails & arenas clear!)
	{ x = 148, z = -76, forcedTier = "Medium" },
	{ x = 166, z = -92, forcedTier = "Large" },
	{ x = 152, z = -104, forcedTier = "Sapling" },
	{ x = 222, z = -98, forcedTier = "Large" },
	{ x = 236, z = -112, forcedTier = "Sapling" },
	{ x = 192, z = -224, forcedTier = "Giant" },
	{ x = 212, z = -240, forcedTier = "Medium" },
	{ x = 178, z = -248, forcedTier = "Sapling" },
	{ x = 166, z = -302, forcedTier = "Medium" },
	{ x = 192, z = -318, forcedTier = "Large" },
	-- Grove 12: Mid-South & East-Central Open Meadow Clusters (breaks up empty southern plains, keeps sightlines open!)
	{ x = 136, z = 38, forcedTier = "Medium" },
	{ x = 152, z = 54, forcedTier = "Sapling" },
	{ x = 224, z = 92, forcedTier = "Large" },
	{ x = 240, z = 112, forcedTier = "Medium" },
	{ x = 222, z = 128, forcedTier = "Sapling" },
	{ x = 166, z = 186, forcedTier = "Giant" },
	{ x = 184, z = 204, forcedTier = "Medium" },
	{ x = 154, z = 214, forcedTier = "Sapling" },
	{ x = 136, z = 258, forcedTier = "Large" },
	{ x = 158, z = 278, forcedTier = "Medium" },
	{ x = 176, z = 296, forcedTier = "Sapling" },
	{ x = 138, z = 326, forcedTier = "Medium" },
	-- Southwest Coastal Bluffs below Cold Trail snowline
	{ x = -152, z = 98, forcedTier = "Large" },
	{ x = -124, z = 112, forcedTier = "Medium" },
	{ x = -156, z = 152, forcedTier = "Giant" },
	{ x = -118, z = 164, forcedTier = "Small" },
	{ x = -144, z = 198, forcedTier = "Large" },
	{ x = -104, z = 198, forcedTier = "Medium" },
	-- Deep Central 10x Forest Choppable Groves (X = 370..1070, Z = -380..+400!)
	{ x = 398, z = -42, forcedTier = "Large" },
	{ x = 446, z = -126, forcedTier = "Giant" },
	{ x = 432, z = 48, forcedTier = "Large" },
	{ x = 492, z = 144, forcedTier = "Medium" },
	{ x = 516, z = -212, forcedTier = "Giant" },
	{ x = 606, z = -274, forcedTier = "Large" },
	{ x = 668, z = -324, forcedTier = "Giant" },
	{ x = 768, z = -288, forcedTier = "Large" },
	{ x = 834, z = -216, forcedTier = "Medium" },
	{ x = 636, z = -18, forcedTier = "Large" },
	{ x = 796, z = -28, forcedTier = "Large" },
	{ x = 656, z = 74, forcedTier = "Giant" },
	{ x = 784, z = 62, forcedTier = "Medium" },
	{ x = 936, z = -268, forcedTier = "Large" },
	{ x = 1002, z = -256, forcedTier = "Giant" },
	{ x = 948, z = -34, forcedTier = "Large" },
	{ x = 1018, z = 38, forcedTier = "Large" },
	{ x = 468, z = 286, forcedTier = "Giant" },
	{ x = 576, z = 312, forcedTier = "Large" },
	{ x = 658, z = 316, forcedTier = "Medium" },
	{ x = 774, z = 314, forcedTier = "Giant" },
	{ x = 892, z = 294, forcedTier = "Large" },
	{ x = 986, z = 304, forcedTier = "Large" },
	{ x = 1044, z = 256, forcedTier = "Giant" },
	{ x = 858, z = 148, forcedTier = "Large" },
	{ x = 532, z = -336, forcedTier = "Giant" },
	{ x = 744, z = -376, forcedTier = "Large" },
	{ x = 896, z = -342, forcedTier = "Medium" },
	{ x = 744, z = 384, forcedTier = "Large" },
	{ x = 472, z = 368, forcedTier = "Giant" },
}

function PrairieTerrainBuilder.GetTreeSites(): { TreeSite }
	return TREE_SITES
end

-- R6-Matched Stylized RPG Tree (delegates cleanly to StylizedFoliageBuilder!)
function PrairieTerrainBuilder.BuildTree(parent: Instance, pos: Vector3, height: number, variant: number)
	local biome: "Prairie" | "Forest" = if pos.X > 330 then "Forest" else "Prairie"
	StylizedFoliageBuilder.BuildStaticTree(parent, "StylizedPrairieTree", pos, height, variant, biome)
end

-- ============================================================================
-- SMOOTH WORKSPACE.TERRAIN ROLLING PRAIRIE GENERATOR (Grass + GlobalWind + Dirt Trails!)
-- Spans X = 52..308, Z = -428..+444 (872 studs N-S open-world rolling grasslands opening to North & South Seas!)
-- ============================================================================
local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / math.max(1e-5, edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function distToSegment2D(px: number, pz: number, ax: number, az: number, bx: number, bz: number): number
	local abx = bx - ax
	local abz = bz - az
	local lenSq = abx * abx + abz * abz
	if lenSq < 1e-5 then
		return math.sqrt((px - ax) * (px - ax) + (pz - az) * (pz - az))
	end
	local t = math.clamp(((px - ax) * abx + (pz - az) * abz) / lenSq, 0, 1)
	local cx = ax + abx * t
	local cz = az + abz * t
	return math.sqrt((px - cx) * (px - cx) + (pz - cz) * (pz - cz))
end

local PRAIRIE_TRAIL_SEGMENTS: { { number } } = {
	-- Main curved East-West Highway: Havenbrook Bridge (56,0) -> Crossroads (204,0) -> Forest Stairs (304,0)
	{ 54, 0, 128, -6 },
	{ 128, -6, 204, 0 },
	{ 204, 0, 260, 6 },
	{ 260, 6, 306, 0 },
	-- North Trail: Crossroads (204,0) -> Bandit Mine Entrance (286,-172)
	{ 204, 0, 200, -98 },
	{ 200, -98, 224, -158 },
	{ 224, -158, 286, -172 },
	-- Northwest Spur: Watchtower Ruin (142,-148)
	{ 200, -98, 162, -128 },
	{ 162, -128, 146, -142 },
	-- South Trail: Crossroads (204,0) -> South Bandit Outpost (236,248) -> South Sea Overlook (154,358)
	{ 204, 0, 206, 118 },
	{ 206, 118, 226, 234 },
	{ 226, 234, 186, 318 },
	{ 186, 318, 158, 354 },
	-- North Sea Bluff Trail: North fork toward Northern Ocean Campfire (162,-324)
	{ 200, -158, 178, -248 },
	{ 178, -248, 164, -320 },
}

prairieHeightAt = function(x: number, z: number): number
	-- Smooth rolling Prairie heightfield; WriteVoxels applies exact -2.0 marching-cubes calibration so top matches anchors!
	local n1 = math.noise(x * 0.0062, z * 0.0062, 11.4)
	local n2 = math.noise(x * 0.0155, z * 0.0155, 43.2)
	local h = 6.2 + n1 * 4.2 + n2 * 1.45

	-- Broad Central Crossroads Knoll at (204, 0) for panoramic open-world sightlines
	local dCross = math.sqrt((x - 204) ^ 2 + (z - 0) ^ 2)
	local crossW = 1 - smoothstep(14, 78, dCross)
	h = h * (1 - crossW * 0.72) + 10.6 * (crossW * 0.72)

	-- Gentle Watchtower Hill at (142, -148)
	local dTower = math.sqrt((x - 142) ^ 2 + (z + 148) ^ 2)
	local towerW = 1 - smoothstep(14, 52, dTower)
	h = h * (1 - towerW * 0.75) + 10.2 * (towerW * 0.75)

	-- Gentle South Outpost Knoll at (236, 248)
	local dSouthCamp = math.sqrt((x - 236) ^ 2 + (z - 248) ^ 2)
	local southCampW = 1 - smoothstep(14, 54, dSouthCamp)
	h = h * (1 - southCampW * 0.75) + 10.0 * (southCampW * 0.75)

	-- Exact Anchor 1: Havenbrook Bridge East Apron (X = 54..76, Z = -26..+26 -> Y = 4.0 flush!)
	local bridgeX = 1 - smoothstep(58, 84, x)
	local bridgeZ = 1 - smoothstep(12, 34, math.abs(z))
	local bridgeW = bridgeX * bridgeZ
	h = h * (1 - bridgeW) + 4.0 * bridgeW

	-- Soft organic West Riverbank slope along Havenbrook River (X = 52..64, outside bridge deck)
	if x < 64 and z > -110 and z < 110 then
		local bankT = 1 - smoothstep(54, 64, x)
		local nonBridge = smoothstep(8, 20, math.abs(z))
		local bankW = bankT * nonBridge
		h = h * (1 - bankW) + 1.2 * bankW
	end

	-- West edge soft drop into Sea south of River (Z > 110, X = 52..72) & north of Waterfall (Z < -246, X = 52..76)
	if z > 108 and x < 76 then
		local westCoastW = 1 - smoothstep(52, 76, x)
		h = h * (1 - westCoastW) + (-3.4) * westCoastW
	elseif z < -244 and x < 76 then
		local nwCoastW = 1 - smoothstep(52, 76, x)
		h = h * (1 - nwCoastW) + (-3.4) * nwCoastW
	end

	-- Exact Anchor 2: Forest West Staircase Apron (X = 282..308, Z = -34..+34 -> Y = 8.0 flush!)
	local forestX = smoothstep(276, 300, x)
	local forestZ = 1 - smoothstep(26, 46, math.abs(z))
	local forestW = forestX * forestZ
	h = h * (1 - forestW) + 8.0 * forestW

	-- Exact Anchor 3: Bandit Mine Archway Hillside (X = 248..292, Z = -204..-142 -> exact Y = 14.0 at (286, -172)!)
	local mineX = smoothstep(244, 282, x)
	local mineZ = 1 - smoothstep(14, 38, math.abs(z + 172))
	local mineW = mineX * mineZ
	h = h * (1 - mineW) + 14.0 * mineW

	-- Gentle East coastal/foothill taper outside Forest & Bandit Mine
	if x > 286 and z > 320 then
		local seEdgeW = smoothstep(286, 306, x)
		h = h * (1 - seEdgeW) + (-3.2) * seEdgeW
	elseif x > 286 and z < -312 then
		local neEdgeW = smoothstep(286, 304, x)
		h = h * (1 - neEdgeW) + (-3.2) * neEdgeW
	end

	-- Open North Ocean Shoreline (Z = -342..-420 smoothly sloping down to golden beach & Northern Sea!)
	if z < -342 then
		local northShore = 1 - smoothstep(-420, -342, z)
		h = h * (1 - northShore) + (-3.6) * northShore
	end

	-- Open South Ocean Shoreline (Z = +356..+434 smoothly sloping down to golden beach & Southern Sea!)
	if z > 356 then
		local southShore = smoothstep(356, 434, z)
		h = h * (1 - southShore) + (-3.6) * southShore
	end

	return h
end

local function minPrairieTrailDistance(x: number, z: number): number
	local minD = math.huge
	for _, seg in PRAIRIE_TRAIL_SEGMENTS do
		local d = distToSegment2D(x, z, seg[1], seg[2], seg[3], seg[4])
		if d < minD then
			minD = d
		end
	end
	return minD
end

local function isOnPrairieTrail(x: number, z: number): boolean
	local dither = math.noise(x * 0.08, z * 0.08, 7.1) * 2.4
	return minPrairieTrailDistance(x, z) <= (6.8 + dither)
end

function PrairieTerrainBuilder.IsOnPrairieTrail(x: number, z: number): boolean
	return isOnPrairieTrail(x, z)
end

-- Natural Multi-Material Surface Patch Painter for The Prairie:
-- Breaks up uniform long grass by blending swaying Grass (~60%) with short mossy LeafyGrass clearings,
-- worn packed-earth Ground around trails/camps/bridge, and thin weathered Rock outcrops along cliffs & knolls!
local function pickPrairieSurfaceMaterial(wx: number, wz: number, h: number): Enum.Material
	if h <= 2.45 then
		return Enum.Material.Sand
	end

	local dither = math.noise(wx * 0.075, wz * 0.075, 7.1) * 2.4
	local rockNoise = math.noise(wx * 0.048, wz * 0.048, 33.7)
	local gladeNoise = math.noise(wx * 0.017, wz * 0.017, 91.4) + math.noise(wx * 0.045, wz * 0.045, 17.8) * 0.35

	-- 1. Dirt Footpaths + Short LeafyGrass Verge flanking every trail
	local trailD = minPrairieTrailDistance(wx, wz)
	if trailD <= (5.8 + dither) then
		return Enum.Material.Ground
	elseif trailD <= (11.2 + dither * 1.4) then
		if rockNoise > 0.36 and (wx > 270 or wx < 84) then
			return Enum.Material.Rock
		end
		return Enum.Material.LeafyGrass
	end

	-- 2. Bandit Camps, Coastal Campfires & Landmark Footing (worn earth core + cleared short LeafyGrass ring!)
	local dWatchtower = math.sqrt((wx - 142) ^ 2 + (wz + 148) ^ 2)
	if dWatchtower <= (14.5 + dither) then
		return Enum.Material.Ground
	elseif dWatchtower <= (26.0 + dither * 1.6) then
		return Enum.Material.LeafyGrass
	end

	local dSouthCamp = math.sqrt((wx - 236) ^ 2 + (wz - 248) ^ 2)
	if dSouthCamp <= (14.5 + dither) then
		return Enum.Material.Ground
	elseif dSouthCamp <= (26.0 + dither * 1.6) then
		return Enum.Material.LeafyGrass
	end

	local dMirror = math.sqrt((wx - 188) ^ 2 + (wz + 42) ^ 2)
	if dMirror <= (11.5 + dither) then
		return if dMirror <= 6.2 and rockNoise > 0.12 then Enum.Material.Rock else Enum.Material.LeafyGrass
	end

	local dArch = math.sqrt((wx - 168) ^ 2 + (wz - 82) ^ 2)
	if dArch <= (16.0 + dither) then
		return if rockNoise > 0.16 then Enum.Material.Rock else Enum.Material.LeafyGrass
	end

	local dNorthFire = math.sqrt((wx - 162) ^ 2 + (wz + 324) ^ 2)
	local dSouthFire = math.sqrt((wx - 154) ^ 2 + (wz - 358) ^ 2)
	if dNorthFire <= (10.5 + dither * 0.8) or dSouthFire <= (10.5 + dither * 0.8) then
		return if math.min(dNorthFire, dSouthFire) <= 5.5 then Enum.Material.Ground else Enum.Material.LeafyGrass
	end

	-- 3. Town/Bridge Entrance Apron & Forest Staircase Footing (short worn turf + subtle stone patches!)
	if wx < 92 and math.abs(wz) < 54 then
		if rockNoise > 0.34 and wx < 70 then
			return Enum.Material.Rock
		elseif gladeNoise > -0.18 then
			return Enum.Material.LeafyGrass
		end
	end
	if wx > 274 and math.abs(wz) < 42 then
		if rockNoise > 0.24 then
			return Enum.Material.Rock
		end
		return Enum.Material.LeafyGrass
	end

	-- 4. Cliff Toes & Hillside Rock Outcrops (Bandit Mine ridge, Forest eastern cliff toe, Waterfall Bluff toe)
	local nearBanditRidge = (wx > 268 and wz >= -240 and wz <= -126)
	local nearForestCliff = (wx > 282 and math.abs(wz) <= 325)
	local nearWaterfallToe = (wx < 106 and wz >= -254 and wz <= -108)
	if nearBanditRidge or nearForestCliff or nearWaterfallToe then
		if rockNoise > 0.06 then
			return Enum.Material.Rock
		elseif rockNoise > -0.26 then
			return Enum.Material.LeafyGrass
		end
	end

	-- 5. Subtle Natural Surface Variation Across Open Prairie Meadows
	if rockNoise > 0.44 and h > 7.2 then
		return Enum.Material.Rock
	end
	if gladeNoise > 0.18 then
		-- Natural sunlit short-turf glades & grove clearings (~32% of open meadow — breaks up solid tall grass!)
		return Enum.Material.LeafyGrass
	end
	if gladeNoise < -0.44 and rockNoise < -0.15 then
		-- Occasional small worn earth dips
		return Enum.Material.Ground
	end

	return Enum.Material.Grass
end

local function buildSmoothPrairieTerrain()
	local terrain = workspace.Terrain

	-- Subtle crisp meadow breeze tuned for shorter bloxy-stylized Terrain Grass
	workspace.GlobalWind = Vector3.new(6.5, 0, 3.0)
	pcall(function()
		terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(82, 120, 48))
		terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(96, 128, 56))
		terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(118, 90, 60))
		terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(210, 194, 144))
		terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(98, 104, 112))
	end)
	-- Safe edit-mode/plugin guard (Decoration & GrassLength are persisted directly on the Place in Studio!)
	pcall(function()
		(terrain :: any).Decoration = true
		(terrain :: any).GrassLength = 0.36
	end)

	local CELL = 4
	local minX, maxX = 52, 308
	local minY, maxY = -8, 24
	local minZ, maxZ = -428, 444

	-- Clear ONLY Prairie bounds first for idempotent rebuilds (strictly clear of Big Bay Terrain Water!)
	local clearRegion = Region3.new(Vector3.new(minX, minY, minZ), Vector3.new(maxX, maxY, maxZ)):ExpandToGrid(CELL)
	terrain:FillRegion(clearRegion, CELL, Enum.Material.Air)

	-- Chunked voxel write along Z (64 x 8 x 56 = 28,672 voxels/chunk — fast & well below 4M engine limit!)
	local CHUNK_Z = 224
	for cz = minZ, maxZ - 1, CHUNK_Z do
		local zEnd = math.min(cz + CHUNK_Z, maxZ)
		local region = Region3.new(Vector3.new(minX, minY, cz), Vector3.new(maxX, maxY, zEnd)):ExpandToGrid(CELL)
		local size = region.Size / CELL
		local corner = region.CFrame.Position - region.Size * 0.5
		local sx = math.floor(size.X + 0.5)
		local sy = math.floor(size.Y + 0.5)
		local sz = math.floor(size.Z + 0.5)

		local mats: { { { Enum.Material } } } = table.create(sx)
		local occs: { { { number } } } = table.create(sx)
		for ix = 1, sx do
			local wx = corner.X + (ix - 0.5) * CELL
			local mX: { { Enum.Material } } = table.create(sy)
			local oX: { { number } } = table.create(sy)
			for iy = 1, sy do
				local cellBottom = corner.Y + (iy - 1) * CELL
				local mY: { Enum.Material } = table.create(sz)
				local oY: { number } = table.create(sz)
				for iz = 1, sz do
					local wz = corner.Z + (iz - 0.5) * CELL
					-- Keep Bandit Mine cave interior (X >= 288, Z <= -152) 100% free of Terrain voxels!
					local insideMineCutout = (wx >= 288 and wz <= -152)
					-- Keep Waterfall Highland bluff (X <= 86, Z = -248..-112) cleanly part-built!
					local insideWaterfallBluff = (wx <= 86 and wz >= -248 and wz <= -112)
					if insideMineCutout or insideWaterfallBluff then
						mY[iz] = Enum.Material.Air
						oY[iz] = 0
					else
						local h = prairieHeightAt(wx, wz)
						-- Exact -2.0 stud calibration for Roblox 4-stud smooth marching-cubes isosurface so top matches anchors!
						local occ = math.clamp(((h - 2.0) - cellBottom) / CELL, 0, 1)
						oY[iz] = occ
						if occ <= 0 then
							mY[iz] = Enum.Material.Air
						else
							local depthBelowSurface = (h - 2.0) - (cellBottom + CELL * 0.5)
							if depthBelowSurface > 4.2 then
								mY[iz] = Enum.Material.Rock
							else
								mY[iz] = pickPrairieSurfaceMaterial(wx, wz, h)
							end
						end
					end
				end
				mX[iy] = mY
				oX[iy] = oY
			end
			mats[ix] = mX
			occs[ix] = oX
		end
		terrain:WriteVoxels(region, CELL, mats, occs)
	end
end

-- Distant Open-World Horizon Islands, Misty Coastal Headlands & Sea Silhouettes (ModelStreamingMode.Persistent!)
-- Breaks any boxed-in feeling by opening expansive sunlit ocean vistas to the North, South & Southwest!
local function buildPrairieHorizonVistas(landmarksFolder: Folder)
	local m = Instance.new("Model")
	m.Name = "PrairieOpenHorizonVistas"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local mistSlate = Color3.fromRGB(76, 106, 120)
	local mistDeep = Color3.fromRGB(58, 86, 102)
	local mistGreen = Color3.fromRGB(58, 102, 70)
	local mistSand = Color3.fromRGB(196, 186, 146)

	local firstPart: BasePart? = nil
	local function addHorizonIsland(name: string, cx: number, cz: number, sx: number, sz: number, peakH: number, yawDeg: number)
		local cf = CFrame.new(cx, -2.0, cz) * CFrame.Angles(0, math.rad(yawDeg), 0)
		local shore = makePart(m, name .. "_Shore", Vector3.new(sx, 6.0, sz), cf * CFrame.new(0, 2.5, 0), mistSand, Enum.Material.Sand, false, false)
		if not firstPart then
			firstPart = shore
		end
		makePart(m, name .. "_Base", Vector3.new(sx * 0.82, peakH * 0.52, sz * 0.78), cf * CFrame.new(0, 4.0 + peakH * 0.24, 0), mistSlate, Enum.Material.Slate, false, false)
		makePart(m, name .. "_Turf", Vector3.new(sx * 0.78, 3.5, sz * 0.74), cf * CFrame.new(0, 4.0 + peakH * 0.50, 0), mistGreen, Enum.Material.Grass, false, false)
		makePart(m, name .. "_Peak", Vector3.new(sx * 0.48, peakH * 0.62, sz * 0.44), cf * CFrame.new(-sx * 0.08, 4.0 + peakH * 0.72, sz * 0.05), mistDeep, Enum.Material.Slate, false, false)
		makePart(m, name .. "_PeakTurf", Vector3.new(sx * 0.44, 3.0, sz * 0.40), cf * CFrame.new(-sx * 0.08, 4.0 + peakH * 1.02, sz * 0.05), mistGreen, Enum.Material.Grass, false, false)
	end

	-- Southern Open-Sea Horizon Archipelago (bold silhouettes readable from Central & Southern Prairie!)
	addHorizonIsland("SouthHorizonIsleW", 12, 650, 170, 108, 66, 18)
	addHorizonIsland("SouthHorizonIsleMid", 218, 760, 240, 138, 102, -14)
	addHorizonIsland("SouthHorizonIsleE", 445, 695, 195, 120, 78, 24)
	-- Scenic Southern Sea Stack Arch just offshore past the golden beach
	makePart(m, "SouthSeaStackL", Vector3.new(20, 44, 20), CFrame.new(112, 18, 562), mistDeep, Enum.Material.Slate, false, false)
	makePart(m, "SouthSeaStackR", Vector3.new(22, 50, 22), CFrame.new(152, 21, 570), mistDeep, Enum.Material.Slate, false, false)
	makePart(m, "SouthSeaStackSpan", Vector3.new(58, 10, 18), CFrame.new(132, 39, 566), mistSlate, Enum.Material.Slate, false, false)
	makePart(m, "SouthSeaStackTurf", Vector3.new(54, 2.4, 16), CFrame.new(132, 44.5, 566), mistGreen, Enum.Material.Grass, false, false)

	-- Southwestern Distant Lighthouse Island (visible from Havenbrook Pier & SW Prairie!)
	addHorizonIsland("SWLighthouseIsle", -260, 520, 145, 105, 44, -22)
	makePart(m, "HorizonLighthouseShaft", Vector3.new(9, 36, 9), CFrame.new(-244, 40, 502), Color3.fromRGB(224, 220, 208), Enum.Material.SmoothPlastic, false, false)
	makePart(m, "HorizonLighthouseCap", Vector3.new(11, 5, 11), CFrame.new(-244, 60, 502), Color3.fromRGB(148, 54, 48), Enum.Material.Slate, false, false)
	makePart(m, "HorizonLighthouseGlow", Vector3.new(6.5, 4.5, 6.5), CFrame.new(-244, 55.5, 502), Color3.fromRGB(255, 228, 138), Enum.Material.Neon, false, false)

	-- Northern Open-Sea Horizon Headlands (clearly readable from Watchtower, Windmill & North Sea Bluff!)
	addHorizonIsland("NorthHorizonIsleW", -45, -670, 210, 125, 82, -16)
	addHorizonIsland("NorthHorizonIsleMid", 178, -765, 250, 140, 108, 12)
	makePart(m, "NorthSeaStackA", Vector3.new(24, 52, 24), CFrame.new(88, 22, -558), mistDeep, Enum.Material.Slate, false, false)
	makePart(m, "NorthSeaStackB", Vector3.new(18, 36, 18), CFrame.new(122, 14, -572), mistSlate, Enum.Material.Slate, false, false)

	if firstPart then
		m.PrimaryPart = firstPart
	end
	m.Parent = landmarksFolder
end

-- ============================================================================
-- BAKED-MAP REBIND ENTRYPOINT (zero Terrain clearing or geometry rebuilding!)
-- ============================================================================
function PrairieTerrainBuilder.BindExisting(worldRoot: Folder): boolean
	local tf = worldRoot:FindFirstChild("01_Terrain")
	terrainFolderRef = if tf and tf:IsA("Folder") then tf else nil
	-- Keep gentle meadow wind active for swaying grass without overwriting user Terrain edits
	workspace.GlobalWind = Vector3.new(6.5, 0, 3.0)
	BanditMineBuilder.BindExisting(worldRoot)
	return terrainFolderRef ~= nil
end

-- ============================================================================
-- MASTER BUILD ENTRYPOINT (called by StarterWorldBuilder.BakeMapGeometry)
-- ============================================================================
function PrairieTerrainBuilder.Build(worldRoot: Folder, forceRebuild: boolean?)
	if not forceRebuild and not PrairieTerrainBuilder.AUTO_REBUILD_TERRAIN then
		local existingTerrain = worldRoot:FindFirstChild("01_Terrain")
		if existingTerrain and existingTerrain:IsA("Folder") then
			PrairieTerrainBuilder.BindExisting(worldRoot)
			return {
				bedPrompts = {},
				outpostNpcs = {},
			}
		end
	end

	local terrainFolder = Instance.new("Folder")
	terrainFolder.Name = "01_Terrain"
	terrainFolder.Parent = worldRoot
	terrainFolderRef = terrainFolder

	local landmarksFolder = Instance.new("Folder")
	landmarksFolder.Name = "04_Landmarks"
	landmarksFolder.Parent = worldRoot

	local natureFolder = Instance.new("Folder")
	natureFolder.Name = "05_Nature"
	natureFolder.Parent = worldRoot

	-- ---------------------------------------------------------------- 1. Vast Continental Ocean & River Gorge Water
	-- Overlap 12 studs under shifted Big Bay Terrain Water basin (X = 340..1140, Z = -1000..-524) so zero seam shows!
	-- Cut a hidden shaft opening strictly underneath solid MegaCliffNW_Corner (X = 314..418, Z = -456..-336)
	-- so Bandit Mine's deep descent tunnel passes cleanly below SeaFloor without any water/sand slice inside the cave!
	local function buildSlabWithHole(
		namePrefix: string,
		x1: number,
		x2: number,
		z1: number,
		z2: number,
		yCenter: number,
		thickness: number,
		hx1: number,
		hx2: number,
		hz1: number,
		hz2: number,
		col: Color3,
		mat: Enum.Material,
		transparency: number
	)
		local strips = {
			{ suf = "W", sx1 = x1, sx2 = hx1, sz1 = z1, sz2 = z2 },
			{ suf = "E", sx1 = hx2, sx2 = x2, sz1 = z1, sz2 = z2 },
			{ suf = "N", sx1 = hx1, sx2 = hx2, sz1 = z1, sz2 = hz1 },
			{ suf = "S", sx1 = hx1, sx2 = hx2, sz1 = hz2, sz2 = z2 },
		}
		for _, st in strips do
			local w = st.sx2 - st.sx1
			local d = st.sz2 - st.sz1
			if w > 0.5 and d > 0.5 then
				local p = makePart(
					terrainFolder,
					namePrefix .. "_" .. st.suf,
					Vector3.new(w, thickness, d),
					CFrame.new((st.sx1 + st.sx2) * 0.5, yCenter, (st.sz1 + st.sz2) * 0.5),
					col,
					mat,
					true,
					false
				)
				if transparency > 0 then
					p.Transparency = transparency
				end
			end
		end
	end
	buildSlabWithHole("SeaFloor", -1800, 2600, -2000, 2000, -13.5, 2, 314, 418, -456, -336, Color3.fromRGB(164, 156, 118), Enum.Material.Sand, 0)
	buildSlabWithHole("CoastalSea_Main", -1800, 2600, -536, 2000, -1.6, 2, 314, 418, -456, -336, WATER_OCEAN, Enum.Material.SmoothPlastic, 0.08)
	local seaWest = makePart(terrainFolder, "CoastalSea_FarWest", Vector3.new(2152, 2, 1476), CFrame.new(-724, -1.35, -1262), Color3.fromRGB(16, 126, 198), Enum.Material.SmoothPlastic, true, false)
	seaWest.Transparency = 0.06
	local seaEast = makePart(terrainFolder, "CoastalSea_FarEast", Vector3.new(1472, 2, 1476), CFrame.new(1864, -1.35, -1262), Color3.fromRGB(16, 126, 198), Enum.Material.SmoothPlastic, true, false)
	seaEast.Transparency = 0.06
	local seaNorth = makePart(terrainFolder, "CoastalSea_FarNorth", Vector3.new(776, 2, 1012), CFrame.new(740, -1.35, -1494), Color3.fromRGB(16, 126, 198), Enum.Material.SmoothPlastic, true, false)
	seaNorth.Transparency = 0.06
	local river = makePart(terrainFolder, "RiverWater", Vector3.new(26, 2.0, 232), CFrame.new(45, -1.3, 12), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	river.Transparency = 0.06

	-- ---------------------------------------------------------------- 2. COLD TRAIL — Snowy Cliff Overlook fused to Dead Man's Grotto!
	buildSteppedPlateau(terrainFolder, "WestValleyBase", -196, -98, -245, 220, -2, 4.0, GRASS_LOW)
	-- Snowy high-cliff balcony right outside Dead Man's Grotto exit (Y = 29.0 -> climbs North to The Mountain & drops South to Village!)
	buildSteppedPlateau(terrainFolder, "CaveHighCliffBalcony", -202, -164, -38, 36, 4.0, 29.0, COLD_SNOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)
	-- Mid-Cliff Snowy Switchback Terrace (Y = 19.0) descending cleanly into grassy foothills (Y = 9 -> 4)!
	buildSteppedPlateau(terrainFolder, "WestShoulderS", -206, -156, 36, 94, 4.0, 19.0, COLD_SNOW_SHADOW, CLIFF_DARK, Enum.Material.Slate, Enum.Material.Snow)
	buildSlopeRamp(terrainFolder, "CaveCliffRamp_29to19", -184, -164, 36, 62, 19.0, 29.0, "-Z", COBBLE_MAIN, Enum.Material.Slate)
	buildSlopeRamp(terrainFolder, "CaveCliffRamp_19to9", -156, -130, 42, 62, 9.0, 19.0, "-X", COBBLE_MAIN, Enum.Material.Cobblestone)
	buildSteppedPlateau(terrainFolder, "WestMidTier", -150, -122, -62, 66, 4.0, 9.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestRamp2to1", -122, -102, -22, 22, 4.0, 9.0, "-X", GRASS_LOW, Enum.Material.Grass)

	buildSteppedPlateau(terrainFolder, "WestNorthMeadow", -192, -94.2, -245, -84, 4.0, 10.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestNorthRampS", -144, -112, -84, -62, 4.0, 10.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestNorthKnoll", -176, -126, -236, -172, 10.0, 14.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WestNorthKnollRamp", -158, -134, -172, -156, 10.0, 14.0, "-Z", GRASS_HIGH, Enum.Material.Grass)

	buildSteppedPlateau(terrainFolder, "WestSouthBluffMid", -192, -84, 76, 218, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestSouthRampN", -144, -114, 64, 76, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestSouthBluffHigh", -188, -126, 118, 198, 8.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WestSouthBluffRamp", -162, -136, 102, 118, 8.0, 12.0, "+Z", GRASS_HIGH, Enum.Material.Grass)

	-- Colossal 300+ Stud Western Mountain Range, 5-Leg Alpine Ascent & Fortified Mountain Outpost!
	local mtnRes = MountainBuilder.Build(terrainFolder, landmarksFolder, natureFolder)

	-- Cold Trail frosted slate path leading from Dead Man's Grotto exit through the snowy cliff arch down to the switchback!
	local FROST_TRAIL = Color3.fromRGB(118, 134, 146)
	makePart(terrainFolder, "Road_WestCliffBalcony", Vector3.new(26, 0.22, 14), CFrame.new(-181, 29.06, 3), FROST_TRAIL, Enum.Material.Slate, false)
	makePart(terrainFolder, "Road_WestCliffTurn", Vector3.new(14, 0.22, 26), CFrame.new(-174, 29.06, 23), FROST_TRAIL, Enum.Material.Slate, false)
	makePart(terrainFolder, "Road_WestMid", Vector3.new(28, 0.22, 58), CFrame.new(-136, 9.06, 24), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp2to1", -121.8, -102.2, -7, 7, 4.10, 9.10, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestGateApproach", Vector3.new(16, 0.22, 14), CFrame.new(-98, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)

	-- Iconic Cold Trail Stone Cliff Archway spanning over the snowy switchback path (Photo 1!)
	local archM = Instance.new("Model")
	archM.Name = "ColdTrailStoneArch"
	archM.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(archM, "ArchPillarW", Vector3.new(5.2, 15.0, 5.2), CFrame.new(-184.5, 36.5, 16), CLIFF_DARK, Enum.Material.Slate)
	makePart(archM, "ArchPillarE", Vector3.new(4.6, 15.0, 5.0), CFrame.new(-165.0, 36.5, 16), CLIFF_DARK, Enum.Material.Slate)
	makePart(archM, "ArchLintle", Vector3.new(25.5, 4.4, 6.0), CFrame.new(-174.8, 43.2, 16), MTN_SLATE, Enum.Material.Slate)
	makePart(archM, "ArchSnowCap", Vector3.new(26.2, 1.4, 6.6), CFrame.new(-174.8, 46.0, 16), COLD_SNOW, Enum.Material.Snow)
	archM.Parent = landmarksFolder

	-- Cozy Warm Orange Cold Trail Campfire Clearing + Snow-Capped Alpine Shelter (Photo 2!)
	buildColdTrailCampfire(landmarksFolder, Vector3.new(-179, 29.0, -14))
	local shackCF = CFrame.new(-190, 29.0, -29)
	makePart(landmarksFolder, "ColdTrailShelterBody", Vector3.new(9.2, 6.6, 8.2), shackCF * CFrame.new(0, 3.3, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(landmarksFolder, "ColdTrailShelterRoof", Vector3.new(10.8, 1.3, 9.8), shackCF * CFrame.new(0, 7.1, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(landmarksFolder, "ColdTrailShelterSnow", Vector3.new(10.4, 1.2, 9.4), shackCF * CFrame.new(0, 8.2, 0), COLD_SNOW, Enum.Material.Snow)
	local sWin = makePart(landmarksFolder, "ColdTrailShelterWin", Vector3.new(0.3, 1.8, 1.8), shackCF * CFrame.new(4.65, 3.6, 0), Color3.fromRGB(246, 186, 94), Enum.Material.Neon, false, false)
	sWin.Transparency = 0.18

	-- Authentic 5-Tier Blocky Snow Pine Trees framing Cold Trail & cliffside descent (keeping Leg 1 ramp entrance wide open!)
	for _, pine in {
		{ pos = Vector3.new(-194, 29.0, -14), sc = 0.92 },
		{ pos = Vector3.new(-188, 29.0, 26), sc = 0.96 },
		{ pos = Vector3.new(-194, 44.0, -58), sc = 1.15 },
		{ pos = Vector3.new(-194, 19.0, 48), sc = 1.10 },
		{ pos = Vector3.new(-192, 19.0, 78), sc = 1.20 },
		{ pos = Vector3.new(-170, 19.0, 82), sc = 0.95 },
		{ pos = Vector3.new(-161, 19.0, 72), sc = 0.85 },
	} do
		buildSnowPineTree(natureFolder, pine.pos, pine.sc)
	end

	-- Sculpted snowy rock outcrops beside the Cold Trail shoulder (strictly clear of AscentRamp_Leg1!)
	for idx, crag in {
		{ x = -194, y = 36.0, z = -36.8, sx = 10, sy = 14, sz = 6.0 },
		{ x = -156, y = 26.5, z = -44.0, sx = 7, sy = 18, sz = 14.0 },
	} do
		makePart(landmarksFolder, "ColdTrailCrag_" .. tostring(idx), Vector3.new(crag.sx, crag.sy, crag.sz), CFrame.new(crag.x, crag.y, crag.z), CLIFF_DARK, Enum.Material.Slate)
		makePart(landmarksFolder, "ColdTrailCragSnow_" .. tostring(idx), Vector3.new(crag.sx + 0.5, 1.1, crag.sz + 0.5), CFrame.new(crag.x, crag.y + crag.sy * 0.5 + 0.5, crag.z), COLD_SNOW, Enum.Material.Snow)
	end

	-- Invisible Client-Only Snowfall Canopies hovering right above Cold Trail (immediate eye-level snowfall!)
	for idx, snowPos in {
		Vector3.new(-182, 46, -6),
		Vector3.new(-174, 42, 46),
		Vector3.new(-182, 58, -58),
	} do
		local snowBox = makePart(natureFolder, "ColdTrailSnowCanopy_" .. tostring(idx), Vector3.new(56, 2, 56), CFrame.new(snowPos), COLD_SNOW, Enum.Material.SmoothPlastic, false, false)
		snowBox.Transparency = 1
		snowBox.CanQuery = false
		snowBox.CanTouch = false
		CollectionService:AddTag(snowBox, "ColdTrailSnowZone")
	end

	-- High-cliff safety railings along the snowy Cold Trail overlook (with clear unobstructed panorama down to Havenbrook & Prairie!)
	buildWoodenFenceRun(natureFolder, Vector3.new(-165, 29.0, -34), Vector3.new(-165, 29.0, 32))
	buildWoodenFenceRun(natureFolder, Vector3.new(-158, 19.0, 64), Vector3.new(-158, 19.0, 88))
	buildWoodenFenceRun(natureFolder, Vector3.new(-148, 9.0, -10), Vector3.new(-124, 9.0, -10))
	buildWoodenFenceRun(natureFolder, Vector3.new(-148, 9.0, 10), Vector3.new(-124, 9.0, 10))
	makePart(natureFolder, "CliffSignPost", Vector3.new(0.55, 5.2, 0.55), CFrame.new(-167.4, 31.6, 28), TIMBER_DARK, Enum.Material.Wood)
	local cliffSign = makePart(natureFolder, "CliffSignBoard", Vector3.new(7.4, 1.8, 0.4), CFrame.new(-168.0, 34.4, 28) * CFrame.Angles(0, math.rad(15), 0), Color3.fromRGB(106, 68, 42), Enum.Material.WoodPlanks, false)
	attachSignLabel(cliffSign, Enum.NormalId.Front, "COLD TRAIL DOWN ->", Color3.fromRGB(224, 244, 255))
	attachSignLabel(cliffSign, Enum.NormalId.Back, "<- DEAD MAN'S GROTTO", Color3.fromRGB(255, 232, 186))
	makePart(natureFolder, "RoadSignPost", Vector3.new(0.5, 5.4, 0.5), CFrame.new(-132, 11.7, -9.2), TIMBER_DARK, Enum.Material.Wood)
	local signBoard = makePart(natureFolder, "RoadSignBoard", Vector3.new(6.8, 1.6, 0.38), CFrame.new(-132, 13.7, -9.2) * CFrame.Angles(0, math.rad(110), 0), Color3.fromRGB(106, 68, 42), Enum.Material.WoodPlanks, false)
	attachSignLabel(signBoard, Enum.NormalId.Front, "HAVENBROOK & PRAIRIE ->", Color3.fromRGB(246, 242, 214))
	attachSignLabel(signBoard, Enum.NormalId.Back, "<- COLD TRAIL", Color3.fromRGB(204, 236, 250))
	addLantern(natureFolder, Vector3.new(-168, 29.0, -6))
	addLantern(natureFolder, Vector3.new(-168, 29.0, 16))
	addLantern(natureFolder, Vector3.new(-164, 19.0, 66))
	addLantern(natureFolder, Vector3.new(-146, 9.0, 8.5))
	addLantern(natureFolder, Vector3.new(-100, 4.0, -8.5))

	-- ---------------------------------------------------------------- 3. Havenbrook Village Base + Upper Terrace (Y = 4.0 & Y = 8.0)
	buildSteppedPlateau(terrainFolder, "VillageBaseLower", -98, 36, -72, 72, -2, 4.0, GRASS_LOW)
	buildSteppedPlateau(terrainFolder, "VillageUpperTerrace", -88, 22, -62, -24, 4.0, 8.0, GRASS_MID, COBBLE_MAIN)

	-- ---------------------------------------------------------------- 4. Northern Windmill Highlands + Farmstead + Upper Waterfall Bluff
	buildSteppedPlateau(terrainFolder, "WindmillBaseMid", -94, 34, -265, -72, -2, 10.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WindmillRampWest", -114, -94, -104, -76, 4.0, 10.0, "+X", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WindmillSummit", -52, 16, -156, -88, 10.0, 16.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WindmillRampTop", -72, -52, -132, -100, 10.0, 16.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildWindmill(landmarksFolder, Vector3.new(-16, 16.0, -114))
	buildWoodenFenceRun(natureFolder, Vector3.new(-46, 16.0, -90), Vector3.new(12, 16.0, -90))
	buildFarmsteadPlot(landmarksFolder, "NorthWindmillFarmstead", Vector3.new(-36, 10.0, -196))

	buildSteppedPlateau(terrainFolder, "WaterfallHighlandBase", 32, 92, -252, -112, -2, 12.0, GRASS_MID)
	buildSteppedPlateau(terrainFolder, "WaterfallHighlandUpper", 28, 86, -248, -114, 12.0, 24.0, GRASS_HIGH, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "WaterfallHighlandRampE", 86, 108, -190, -162, 10.0, 24.0, "-X", GRASS_HIGH, Enum.Material.Grass)
	local pond = makePart(terrainFolder, "HighlandPond", Vector3.new(34, 1.4, 58), CFrame.new(50, 23.6, -150), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	pond.Transparency = 0.14

	-- ---------------------------------------------------------------- 5. Sheltered Southern Sandy Cove & Fisherman's Pier
	makePart(terrainFolder, "SouthernCoveSand", Vector3.new(124, 3.6, 40), CFrame.new(-24, -0.4, 90), SAND_COVE, Enum.Material.Sand)
	buildSlopeRamp(terrainFolder, "SouthGateRamp", -28, -10, 72, 84, 1.4, 4.0, "-Z", COBBLE_MAIN, Enum.Material.Cobblestone)
	buildCoastalPierAndBoat(landmarksFolder)

	-- ---------------------------------------------------------------- 6. MODERNIZED OPEN-WORLD SMOOTH-TERRAIN THE PRAIRIE!
	-- Rolling Smooth workspace.Terrain (Grass + Decoration + GlobalWind + Painted Dirt Trails + North/South Sea Shores!)
	-- Spans X = +52..+308, Z = -428..+444 opening freely onto the Northern & Southern Oceans + softened Forest foothills!
	buildSmoothPrairieTerrain()

	-- Build Bandit Mine & Bandit King's Den (carved cleanly inside NE ridge at X = 288, Y = 14.0, Z = -172!)
	BanditMineBuilder.Build(terrainFolder, landmarksFolder)

	-- Open-World Distant Ocean Horizon Silhouettes (Islands, Sea Stacks & SW Lighthouse!)
	buildPrairieHorizonVistas(landmarksFolder)

	-- Grounded Prairie Landmarks spaced generously across the expanded rolling hills (all snapped via SampleWalkableGround!)
	local function groundAt(x: number, z: number, fallback: number): number
		return PrairieTerrainBuilder.SampleWalkableGround(x, z) or fallback
	end

	-- 6A. Central 3-Way Prairie Crossroads Signpost on the gentle central crest (204, 0)
	buildCrossroadsSignpost(landmarksFolder, Vector3.new(204, groundAt(204, 0, 10.2) - 0.25, 0))

	-- 6B. Natural Stone Vista Arch on the sunny Southern slope (168, 82) framing the open South Sea & Horizon Isles!
	local archLegNY = groundAt(168, 66, 7.2)
	local archLegSY = groundAt(168, 98, 7.2)
	local archBaseY = math.min(archLegNY, archLegSY)
	local pArch = Instance.new("Model")
	pArch.Name = "PrairieVistaArch"
	pArch.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(pArch, "ArchLegN", Vector3.new(8.5, 25.0, 8.5), CFrame.new(168, archBaseY + 9.5, 66), CLIFF_ROCK, Enum.Material.Rock)
	makePart(pArch, "ArchLegS", Vector3.new(9.5, 26.0, 9.5), CFrame.new(168, archBaseY + 10.0, 98), CLIFF_ROCK, Enum.Material.Rock)
	makePart(pArch, "ArchSpan", Vector3.new(9.0, 6.2, 38.0), CFrame.new(168, archBaseY + 23.2, 82), CLIFF_ROCK, Enum.Material.Rock)
	makePart(pArch, "ArchTopTurf", Vector3.new(9.4, 1.5, 38.6), CFrame.new(168, archBaseY + 26.8, 82), GRASS_HIGH, Enum.Material.Grass)
	pArch.Parent = landmarksFolder

	-- 6C. Northwestern Bandit Watchtower Ruin (pushed out to 142, -148 for generous breathing room!)
	buildBanditCamp(landmarksFolder, "BanditWatchtowerRuin", Vector3.new(142, groundAt(142, -148, 10.0), -148), true)

	-- 6D. Southern Prairie Bandit Outpost (pushed out to 236, 248 in the expanded southern rolling plains!)
	buildBanditCamp(landmarksFolder, "SouthEastBanditOutpost", Vector3.new(236, groundAt(236, 248, 10.0), 248), false)

	-- 6E. Scenic Coastal Overlook Campfires facing the open Northern & Southern Oceans!
	addCampfire(landmarksFolder, "NorthSeaBluffCampfire", Vector3.new(162, groundAt(162, -324, 6.5) - 0.15, -324))
	addCampfire(landmarksFolder, "SouthSeaOverlookCampfire", Vector3.new(154, groundAt(154, 358, 6.5) - 0.15, 358))

	-- ---------------------------------------------------------------- 7. CENTRAL FOREST HUB + NORTH BIG BAY + EAST DESERT!
	local BIG_BAY_OFFSET = Vector3.new(520, 0, -140)
	local DESERT_OFFSET = Vector3.new(680, 0, 0)
	ForestBuilder.Build(terrainFolder, landmarksFolder, natureFolder)
	local bigBayRes = BigBayBuilder.Build(terrainFolder, landmarksFolder, natureFolder, BIG_BAY_OFFSET)
	buildDesertRegion(terrainFolder, landmarksFolder, natureFolder, DESERT_OFFSET)

	-- ---------------------------------------------------------------- 8. Outer Biome Dirt Patches (Prairie roads are painted directly into Smooth Terrain!)
	makePart(terrainFolder, "DesertRoad_ArchPass", Vector3.new(76, 0.22, 18), CFrame.new(474 + DESERT_OFFSET.X, 12.08, 0), Color3.fromRGB(204, 166, 102), Enum.Material.Sand, false)

	local dirtPatchCoords: { { number } } = {
		{ 334, 8.0, -26, 12, 9, -10 },
		{ 368, 8.0, 28, 13, 10, 18 },
		{ 398, 8.0, -18, 11, 8, 6 },
		{ -136, 10.0, -124, 11, 9, -14 },
		{ -134, 8.0, 126, 10, 8, 18 },
	}
	for idx, dp in dirtPatchCoords do
		addDirtPatch(terrainFolder, "DirtPatch_" .. tostring(idx), Vector3.new(dp[1], dp[2], dp[3]), dp[4], dp[5], dp[6])
	end

	-- Waterfall & Arched Timber Bridge crossing the River Gorge
	buildWaterfall(landmarksFolder)
	local bridge = Instance.new("Model")
	bridge.Name = "HavenbrookBridge"
	bridge.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(bridge, "Deck", Vector3.new(24, 0.85, 12), CFrame.new(45, 4.45, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makeWedge(bridge, "RampWest", Vector3.new(12, 0.85, 4), CFrame.new(31, 4.40, 0) * CFrame.Angles(0, math.rad(-90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makeWedge(bridge, "RampEast", Vector3.new(12, 0.85, 4), CFrame.new(59, 4.40, 0) * CFrame.Angles(0, math.rad(90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	for _, bz in { -5.6, 5.6 } do
		makePart(bridge, "Rail", Vector3.new(24, 0.48, 0.48), CFrame.new(45, 6.2, bz), TIMBER_DARK, Enum.Material.Wood)
		for _, bx in { 34, 45, 56 } do
			makePart(bridge, "Post", Vector3.new(0.7, 3.0, 0.7), CFrame.new(bx, 5.5, bz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	bridge.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 9. Grounded Boulders, Wildflowers & Trail Lanterns
	local seedRng = Random.new(202606)

	for i = 1, 68 do
		local rx = seedRng:NextNumber(-176, 1295)
		local rz = seedRng:NextNumber(-410, 435)
		local inVillage = (rx > -98 and rx < 42 and rz > -76 and rz < 76)
		local onMainRoad = (math.abs(rz) < 18 and rx > -186 and rx < 1260)
			or (math.abs(rx - 196) < 22 and math.abs(rz) < 270)
			or (math.abs(rx - 716) < 26 and math.abs(rz) < 445)
			or (math.abs(rx - 868) < 22 and rz < -150 and rz > -460)
		local inColdTrail = (rx < -148)
		if not inVillage and not onMainRoad and not inColdTrail and not isOnPrairieTrail(rx, rz) then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(rx, rz)
			if gy and gy >= 3.2 and gy <= 28 then
				local s = seedRng:NextNumber(2.8, 6.4)
				local isDesert = rx > 1110
				makePart(
					natureFolder,
					"Boulder_" .. tostring(i),
					Vector3.new(s, s * 0.62, s * seedRng:NextNumber(0.85, 1.25)),
					CFrame.new(rx, gy + s * 0.18, rz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi * 2), 0),
					if isDesert then DESERT_ROCK elseif i % 2 == 0 then CLIFF_ROCK else COBBLE_MAIN,
					if isDesert then Enum.Material.Sandstone else Enum.Material.Rock
				)
			end
		end
	end

	local flowerCols = {
		Color3.fromRGB(230, 210, 96),
		Color3.fromRGB(234, 236, 238),
		Color3.fromRGB(164, 192, 234),
		Color3.fromRGB(224, 148, 164),
	}
	for i = 1, 130 do
		local fx = seedRng:NextNumber(-176, 1085)
		local fz = seedRng:NextNumber(-405, 425)
		local inVillage = (fx > -94 and fx < 36 and fz > -68 and fz < 68)
		local inColdTrail = (fx < -148)
		if not inVillage and not inColdTrail then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(fx, fz)
			if gy and gy >= 3.5 and gy <= 28 then
				local inSmoothPrairie = (fx >= 52 and fx <= 308 and fz >= -428 and fz <= 444)
				local isTuft = (i % 3 == 0)
				if inSmoothPrairie and isTuft then
					-- Smooth Prairie grass & interactive Berry/Ambush Bushes are managed cleanly by Terrain & BushGatheringService!
				else
					makePart(
						natureFolder,
						if isTuft then "GrassTuft" else "Flower",
						if isTuft then Vector3.new(1.5, 0.75, 1.5) else Vector3.new(0.85, 0.55, 0.85),
						CFrame.new(fx, gy + (if inSmoothPrairie then 0.35 else 0.25), fz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi), 0),
						if isTuft then (if fx > 335 then FOREST_HIGH else GRASS_HIGH) else flowerCols[(i % #flowerCols) + 1],
						if isTuft then Enum.Material.Grass else Enum.Material.SmoothPlastic,
						false,
						false
					)
				end
			end
		end
	end

	-- Natural Red Mossbud-Matching Flowers scattered across The Prairie (blends seamlessly with burrowed Mossbuds!)
	local redFlowersFolder = Instance.new("Folder")
	redFlowersFolder.Name = "PrairieRedFlowers"
	redFlowersFolder.Parent = natureFolder

	local npcModels = ReplicatedStorage:FindFirstChild("ModelEnemies/NPC")
	local pebbleRef = if npcModels then npcModels:FindFirstChild("Pebble") else nil
	local flowerTemplate: BasePart? = nil
	if pebbleRef then
		local fl = pebbleRef:FindFirstChild("Flower", true)
		if fl and fl:IsA("BasePart") then
			flowerTemplate = fl
		end
	end

	local redFlowerRng = Random.new(202614)
	local mossStemCol = Color3.fromRGB(48, 108, 42)
	local redFallbackCols = {
		Color3.fromRGB(190, 104, 98),
		Color3.fromRGB(198, 92, 86),
		Color3.fromRGB(178, 86, 84),
	}

	local function placeOneRedFlower(fx: number, fz: number, gy: number, idx: number)
		local yaw = redFlowerRng:NextNumber(0, math.pi * 2)
		local scaleMul = redFlowerRng:NextNumber(0.84, 1.06)

		-- Subtle mossy base tuft under each red flower (sits flush on the grass)
		makePart(
			redFlowersFolder,
			"RedFlowerBase_" .. tostring(idx),
			Vector3.new(1.15 * scaleMul, 0.28, 1.15 * scaleMul),
			CFrame.new(fx, gy + 0.10, fz) * CFrame.Angles(0, yaw, 0),
			mossStemCol,
			Enum.Material.Grass,
			false,
			false
		)

		if flowerTemplate then
			local cl = flowerTemplate:Clone()
			cl.Name = "PrairieRedFlower_" .. tostring(idx)
			for _, ch in cl:GetChildren() do
				if ch:IsA("WeldConstraint") or ch:IsA("Weld") or ch:IsA("Motor6D") then
					ch:Destroy()
				end
			end
			cl.Anchored = true
			cl.CanCollide = false
			cl.CanQuery = false
			cl.CanTouch = false
			cl.CastShadow = false
			cl.Size = flowerTemplate.Size * scaleMul
			-- Slightly higher stem offset (+0.44) so crimson Mossbud-matching blooms peek gracefully above tall swaying grass!
			cl.CFrame = CFrame.new(fx, gy + 0.44 * scaleMul, fz) * CFrame.Angles(0, yaw, 0)
			cl.Parent = redFlowersFolder
		else
			makePart(
				redFlowersFolder,
				"PrairieRedFlower_" .. tostring(idx),
				Vector3.new(2.2 * scaleMul, 0.36, 2.2 * scaleMul),
				CFrame.new(fx, gy + 0.42, fz) * CFrame.Angles(0, yaw, 0),
				redFallbackCols[(idx % #redFallbackCols) + 1],
				Enum.Material.Grass,
				false,
				false
			)
		end
	end

	local redCount = 0
	for _cluster = 1, 46 do
		local cx = redFlowerRng:NextNumber(76, 290)
		local cz = redFlowerRng:NextNumber(-335, 345)
		if not isOnPrairieTrail(cx, cz) then
			local countInCluster = redFlowerRng:NextInteger(1, 3)
			for j = 1, countInCluster do
				local ox = if j == 1 then 0 else redFlowerRng:NextNumber(-9.5, 9.5)
				local oz = if j == 1 then 0 else redFlowerRng:NextNumber(-9.5, 9.5)
				local fx = cx + ox
				local fz = cz + oz
				if not isOnPrairieTrail(fx, fz) then
					local gy = PrairieTerrainBuilder.SampleWalkableGround(fx, fz)
					if gy and gy >= 3.2 and gy <= 16.5 then
						redCount += 1
						placeOneRedFlower(fx, fz, gy, redCount)
					end
				end
			end
		end
	end

	-- Guiding Trail Lanterns across Smooth Prairie -> Central Forest Hub -> Big Bay / Desert / South Frontier!
	for _, lp in {
		Vector3.new(72, groundAt(72, 10, 4.0) - 0.15, 10),
		Vector3.new(118, groundAt(118, -14, 6.0) - 0.15, -14),
		Vector3.new(164, groundAt(164, -12, 8.0) - 0.15, -12),
		Vector3.new(248, groundAt(248, -10, 9.0) - 0.15, -10),
		Vector3.new(294, groundAt(294, 12, 8.0) - 0.15, 12),
		Vector3.new(190, groundAt(190, -56, 9.5) - 0.15, -56),
		Vector3.new(212, groundAt(212, -148, 9.5) - 0.15, -148),
		Vector3.new(258, groundAt(258, -162, 12.0) - 0.15, -162),
		Vector3.new(194, groundAt(194, 118, 8.0) - 0.15, 118),
		Vector3.new(216, groundAt(216, 224, 9.0) - 0.15, 224),
		Vector3.new(366, 16.0, -14),
		Vector3.new(500, 16.0, -14),
		Vector3.new(698, 22.0, -18),
		Vector3.new(734, 22.0, 18),
		Vector3.new(702, 16.0, -396),
		Vector3.new(1068, 16.0, -14),
		Vector3.new(702, 16.0, 408),
		Vector3.new(1172, 12.0, -10),
	} do
		addLantern(natureFolder, lp)
	end

	local mergedBeds: { [string]: ProximityPrompt } = {}
	if bigBayRes and bigBayRes.bedPrompts then
		for bid, pr in bigBayRes.bedPrompts do
			mergedBeds[bid] = pr
		end
	end
	if mtnRes and mtnRes.bedPrompts then
		for bid, pr in mtnRes.bedPrompts do
			mergedBeds[bid] = pr
		end
	end
	return {
		bedPrompts = mergedBeds,
		outpostNpcs = if mtnRes then mtnRes.outpostNpcs else {},
	}
end

return PrairieTerrainBuilder
