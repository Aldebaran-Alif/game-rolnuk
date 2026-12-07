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

local PrairieTerrainBuilder = {}

export type TreeSite = {
	x: number,
	z: number,
	forcedTier: string?, -- optional bias ("Small"|"Medium"|"Large"|"Giant") for scenic hero trees
}

-- Authentic Pilgrammed Biome Palettes (1 dominant hue + 1 accent hue per biome, zero "zone soup")
local GRASS_LOW = Color3.fromRGB(88, 148, 72)
local GRASS_MID = Color3.fromRGB(98, 160, 78)
local GRASS_HIGH = Color3.fromRGB(110, 170, 86)
local FOREST_LOW = Color3.fromRGB(52, 114, 50)
local FOREST_MID = Color3.fromRGB(44, 102, 46)
local FOREST_HIGH = Color3.fromRGB(62, 126, 56)
local DESERT_SAND = Color3.fromRGB(228, 194, 126)
local DESERT_SAND_HIGH = Color3.fromRGB(238, 206, 140)
local DESERT_ROCK = Color3.fromRGB(184, 124, 78)
local DESERT_ROCK_DARK = Color3.fromRGB(142, 88, 56)
local CLIFF_ROCK = Color3.fromRGB(112, 114, 120)
local CLIFF_DARK = Color3.fromRGB(82, 88, 98)
local MTN_SLATE = Color3.fromRGB(94, 104, 118)
local MTN_PEAK = Color3.fromRGB(114, 124, 138)
local CLIFF_EARTH = Color3.fromRGB(128, 108, 86)
local DIRT_ROAD = Color3.fromRGB(168, 138, 98)
local DIRT_PATCH = Color3.fromRGB(132, 98, 66)
local SOIL_TILLED = Color3.fromRGB(78, 56, 38)
local SAND_COVE = Color3.fromRGB(228, 210, 156)
local WATER_OCEAN = Color3.fromRGB(58, 152, 208)
local WATER_RIVER = Color3.fromRGB(72, 174, 224)
local WATER_BAY = Color3.fromRGB(64, 192, 226)
local TIMBER_DARK = Color3.fromRGB(84, 52, 34)
local TIMBER_MID = Color3.fromRGB(128, 86, 52)
local TIMBER_LIGHT = Color3.fromRGB(168, 126, 82)
local COBBLE_MAIN = Color3.fromRGB(138, 140, 146)
local COBBLE_DARK = Color3.fromRGB(96, 100, 108)
local ROOF_SLATE = Color3.fromRGB(74, 80, 94)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Merriweather).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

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
	RiverWater = true,
	HighlandPond = true,
	BayLagoonWater = true,
	OasisWater = true,
	SeaFloor = true,
}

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
	params.FilterDescendantsInstances = { tf }
	local hit = workspace:Raycast(Vector3.new(x, 180, z), Vector3.new(0, -205, 0), params)
	if not (hit and hit.Instance) then
		return nil
	end
	if NON_WALKABLE_NAMES[hit.Instance.Name] or hit.Instance:GetAttribute("IsCliffWall") == true then
		return nil
	end
	if hit.Normal.Y < 0.78 or hit.Position.Y < 1.2 then
		return nil
	end
	return hit.Position.Y
end

-- ============================================================================
-- DECORATIVE BIOME FLORA (Palm Trees, Saguaro Cacti, Giant Forest Canopies)
-- ============================================================================
local function buildPalmTree(parent: Instance, pos: Vector3, height: number, leanYawDeg: number)
	local m = Instance.new("Model")
	m.Name = "BigBayPalm"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local yaw = math.rad(leanYawDeg)
	local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	local segs = 5
	local segH = height / segs
	local cur = pos
	for s = 1, segs do
		local lean = (s / segs) * 2.2
		local nextP = cur + Vector3.new(dir.X * (lean * 0.45), segH, dir.Z * (lean * 0.45))
		local mid = (cur + nextP) * 0.5
		local w = 1.65 - s * 0.12
		makePart(m, "Trunk" .. tostring(s), Vector3.new(w, segH + 0.4, w), CFrame.lookAt(mid, nextP) * CFrame.Angles(math.pi * 0.5, 0, 0), Color3.fromRGB(132, 96, 62), Enum.Material.Wood)
		cur = nextP
	end
	for f = 0, 5 do
		local a = math.rad(f * 60 + leanYawDeg)
		local frondCF = CFrame.new(cur) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 0, -4.6)
		makePart(m, "Frond" .. tostring(f), Vector3.new(2.2, 0.45, 9.2), frondCF, Color3.fromRGB(72, 162, 74), Enum.Material.Grass, false)
	end
	makePart(m, "Crown", Vector3.new(2.6, 1.4, 2.6), CFrame.new(cur), Color3.fromRGB(84, 174, 78), Enum.Material.Grass, false)
	m.Parent = parent
end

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

-- Towering Deep-Emerald Forest Redwood/Oak (framing The Forest borders for authentic lush canopy depth)
local function buildTallForestTree(parent: Instance, pos: Vector3, height: number, variant: number)
	local m = Instance.new("Model")
	m.Name = "AncientForestTree"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local s = math.clamp(height / 18.0, 0.85, 1.65)
	local trunkW = 3.2 * s
	local canW = 19.0 * s
	local canH = 4.2 * s
	local bark = Color3.fromRGB(58, 38, 24)
	local barkDark = Color3.fromRGB(44, 28, 18)
	local leafA = Color3.fromRGB(34, 92, 42)
	local leafB = Color3.fromRGB(28, 78, 36)
	local leafC = Color3.fromRGB(46, 112, 48)
	local col1 = if variant == 1 then leafA elseif variant == 2 then leafB else leafC
	local col2 = if variant == 1 then leafC elseif variant == 2 then leafA else leafB

	makePart(m, "RootBase", Vector3.new(trunkW * 1.45, 2.2 * s, trunkW * 1.45), CFrame.new(pos + Vector3.new(0, 1.1 * s, 0)), barkDark, Enum.Material.Wood)
	makePart(m, "Trunk", Vector3.new(trunkW, height, trunkW), CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), bark, Enum.Material.Wood)
	makePart(m, "BranchL", Vector3.new(trunkW * 0.5, canW * 0.28, trunkW * 0.5), CFrame.new(pos + Vector3.new(-2.0 * s, height * 0.84, 0)) * CFrame.Angles(0, 0, math.rad(34)), barkDark, Enum.Material.Wood, false)
	makePart(m, "BranchR", Vector3.new(trunkW * 0.5, canW * 0.28, trunkW * 0.5), CFrame.new(pos + Vector3.new(2.0 * s, height * 0.84, 0.5 * s)) * CFrame.Angles(0, 0, math.rad(-34)), barkDark, Enum.Material.Wood, false)
	makePart(m, "CanopyLow", Vector3.new(canW, canH, canW * 0.94), CFrame.new(pos + Vector3.new(0, height + canH * 0.15, 0)), col1, Enum.Material.Grass, false)
	makePart(m, "CanopyMid", Vector3.new(canW * 0.78, canH * 0.92, canW * 0.80), CFrame.new(pos + Vector3.new(0.6 * s, height + canH * 0.95, -0.4 * s)), col2, Enum.Material.Grass, false)
	makePart(m, "CanopyTop", Vector3.new(canW * 0.48, canH * 0.74, canW * 0.50), CFrame.new(pos + Vector3.new(-0.4 * s, height + canH * 1.65, 0.3 * s)), leafC, Enum.Material.Grass, false)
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
	if withWatchtower then
		makePart(m, "TowerBase", Vector3.new(13, 1.6, 13), cf * CFrame.new(0, 0.8, 0), COBBLE_DARK, Enum.Material.Cobblestone)
		makePart(m, "WallN", Vector3.new(11.6, 18, 1.4), cf * CFrame.new(0, 10.6, -5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallW", Vector3.new(1.4, 15, 11.6), cf * CFrame.new(-5.2, 9.1, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallE", Vector3.new(1.4, 12, 11.6), cf * CFrame.new(5.2, 7.6, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallS_L", Vector3.new(3.6, 10, 1.4), cf * CFrame.new(-4.0, 6.6, 5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "WallS_R", Vector3.new(3.6, 7.5, 1.4), cf * CFrame.new(4.0, 5.35, 5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(m, "RubbleA", Vector3.new(3.2, 1.8, 2.8), cf * CFrame.new(7.5, 0.9, 5.2) * CFrame.Angles(0, 0.5, 0), COBBLE_DARK, Enum.Material.Rock)
		makePart(m, "RubbleB", Vector3.new(2.2, 1.4, 2.2), cf * CFrame.new(9.2, 0.7, 2.6) * CFrame.Angles(0, -0.3, 0), COBBLE_MAIN, Enum.Material.Rock)
	end

	local tentCF = cf * CFrame.new(-12, 0, 8) * CFrame.Angles(0, math.rad(28), 0)
	makeWedge(m, "TentL", Vector3.new(8.5, 5.4, 4.4), tentCF * CFrame.new(-2.2, 2.7, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(152, 54, 48), Enum.Material.Fabric)
	makeWedge(m, "TentR", Vector3.new(8.5, 5.4, 4.4), tentCF * CFrame.new(2.2, 2.7, 0) * CFrame.Angles(0, math.rad(-90), 0), Color3.fromRGB(132, 46, 42), Enum.Material.Fabric)

	addCampfire(m, "CampFire", pos + Vector3.new(-4, 0, 12))

	for bx = -10, 8, 6 do
		makePart(m, "Barricade", Vector3.new(4.8, 2.6, 0.7), cf * CFrame.new(bx, 1.3, 20) * CFrame.Angles(math.rad(-14), 0, 0), TIMBER_DARK, Enum.Material.WoodPlanks)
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

	-- Top Center Board (facing -X directly at player coming from Havenbrook Village!): FORWARD -> DESERT
	local desBoard = makePart(m, "SignDesert", Vector3.new(0.45, 2.2, 10.6), CFrame.new(pos + Vector3.new(-0.55, 11.2, 0)), Color3.fromRGB(128, 82, 46), Enum.Material.WoodPlanks, false)
	attachSignLabel(desBoard, Enum.NormalId.Left, "^  DESERT AHEAD  ^", Color3.fromRGB(255, 214, 112))
	attachSignLabel(desBoard, Enum.NormalId.Right, "^  HAVENBROOK  ^", Color3.fromRGB(255, 236, 174))

	-- Left Board (-Z): LEFT -> BIG BAY
	local bayBoard = makePart(m, "SignBigBay", Vector3.new(0.42, 2.1, 8.6), CFrame.new(pos + Vector3.new(0, 8.4, -4.5)), Color3.fromRGB(116, 74, 46), Enum.Material.WoodPlanks, false)
	attachSignLabel(bayBoard, Enum.NormalId.Left, "<-  BIG BAY", Color3.fromRGB(142, 238, 255))
	attachSignLabel(bayBoard, Enum.NormalId.Right, "BIG BAY  ->", Color3.fromRGB(142, 238, 255))

	-- Right Board (+Z): RIGHT -> THE FOREST
	local forBoard = makePart(m, "SignForest", Vector3.new(0.42, 2.1, 8.8), CFrame.new(pos + Vector3.new(0, 5.6, 4.6)), Color3.fromRGB(108, 70, 44), Enum.Material.WoodPlanks, false)
	attachSignLabel(forBoard, Enum.NormalId.Left, "THE FOREST  ->", Color3.fromRGB(148, 244, 138))
	attachSignLabel(forBoard, Enum.NormalId.Right, "<-  THE FOREST", Color3.fromRGB(148, 244, 138))

	addLantern(m, pos + Vector3.new(-3.2, 0, -3.2))
	m.Parent = parent
end

local function buildWaterfall(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "PrairieWaterfall"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makePart(m, "FallsCliffBack", Vector3.new(34, 26, 20), CFrame.new(45, 11, -112), CLIFF_ROCK, Enum.Material.Rock)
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
-- WESTERN MOUNTAIN RANGE BEHIND ELDER-TON'S CAVE (Preserved exact cave clearances!)
-- ============================================================================
local function buildWesternMountainRange(terrainFolder: Folder, landmarksFolder: Folder)
	local mtn = Instance.new("Model")
	mtn.Name = "WesternCaveMountains"
	mtn.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Central Mountain Spire crowning cleanly ABOVE the Cave roof (Y = 49..118 — NEVER overlaps Cave interior Y = 14..49!)
	buildSteppedPlateau(terrainFolder, "WestMtnCenterTier1", -415, -226, -110, 110, 49.0, 74.0, GRASS_HIGH, MTN_SLATE)
	makePart(mtn, "WestMtnSeamPlugS", Vector3.new(178, 28, 48), CFrame.new(-305, 36, 86), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "WestMtnSeamPlugN", Vector3.new(178, 24, 48), CFrame.new(-305, 38, -86), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "WestMtnRearCore", Vector3.new(59, 52, 220), CFrame.new(-385.5, 24, 0), CLIFF_DARK, Enum.Material.Rock)
	buildSteppedPlateau(terrainFolder, "WestMtnCenterTier2", -420, -264, -84, 78, 74.0, 98.0, GRASS_HIGH, MTN_PEAK)
	buildSteppedPlateau(terrainFolder, "WestMtnSummitSpire", -410, -310, -44, 36, 98.0, 118.0, GRASS_HIGH, CLIFF_DARK)
	makePart(mtn, "CentralRidgeN", Vector3.new(34, 44, 46), CFrame.new(-228, 71, -72), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "CentralRidgeS", Vector3.new(36, 38, 48), CFrame.new(-234, 68, 74), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "SummitCragA", Vector3.new(28, 22, 28), CFrame.new(-344, 128, -12), MTN_PEAK, Enum.Material.Rock)
	makePart(mtn, "SummitCragB", Vector3.new(24, 16, 26), CFrame.new(-308, 108, 48), MTN_SLATE, Enum.Material.Rock)

	-- Northern Mountain Wing
	buildSteppedPlateau(terrainFolder, "WestMtnNorthBase", -395, -188, -265, -62, -2.0, 26.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthMid", -405, -220, -250, -92, 26.0, 56.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthPeak", -395, -266, -226, -120, 56.0, 88.0, GRASS_HIGH, MTN_PEAK)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthSpire", -375, -304, -196, -142, 88.0, 106.0, GRASS_HIGH, CLIFF_DARK)

	buildSlopeRamp(terrainFolder, "MtnPassRamp", -188, -162, -162, -138, 10.0, 26.0, "-X", COBBLE_MAIN, Enum.Material.Cobblestone)
	for s = 1, 10 do
		local t = s / 11
		local sx = -162 - 26 * t
		local sy = 10.0 + 16.0 * t
		makePart(mtn, "MtnPassStep" .. tostring(s), Vector3.new(2.2, 0.5, 23.0), CFrame.new(sx, sy - 0.1, -150), COBBLE_DARK, Enum.Material.Slate, false)
	end
	makePart(mtn, "MtnPassPillarN", Vector3.new(7, 22, 8), CFrame.new(-174, 24, -167), CLIFF_DARK, Enum.Material.Rock)
	makePart(mtn, "MtnPassPillarS", Vector3.new(7, 22, 8), CFrame.new(-174, 24, -133), CLIFF_DARK, Enum.Material.Rock)

	-- Southern Mountain Wing
	buildSteppedPlateau(terrainFolder, "WestMtnSouthBase", -395, -188, 62, 245, -2.0, 22.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthMid", -405, -224, 88, 228, 22.0, 50.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthPeak", -392, -268, 114, 202, 50.0, 82.0, GRASS_HIGH, MTN_PEAK)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthSpire", -368, -304, 134, 182, 82.0, 98.0, GRASS_HIGH, CLIFF_DARK)
	buildSlopeRamp(terrainFolder, "SouthMtnRamp", -188, -164, 128, 152, 12.0, 22.0, "-X", GRASS_HIGH, Enum.Material.Grass)
	mtn.Parent = landmarksFolder
end

-- ============================================================================
-- 1. LEFT PATH (-Z): BIG BAY APPROACH & NORTHERN COASTAL HARBOR (Z = -295..-495)
-- ============================================================================
local function buildBigBayRegion(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder)
	-- Coastal cliff gate framing the Big Bay pass (Z = -294..-324, open corridor X = 166..226 at Y = 4.0!)
	buildSteppedPlateau(terrainFolder, "BigBayCliffGateW", 60, 166, -334, -296, -2, 24.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "BigBayCliffGateW_Top", 72, 154, -330, -302, 24.0, 36.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "BigBayCliffGateE", 226, 362, -334, -296, -2, 24.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "BigBayCliffGateE_Top", 238, 348, -330, -302, 24.0, 34.0, GRASS_HIGH, MTN_SLATE)

	-- Overhead weathered timber harbor gateway archway spanning the Big Bay Pass (X = 166..226, Z = -310)
	local gate = Instance.new("Model")
	gate.Name = "BigBayGatewayArch"
	gate.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(gate, "ArchPillarW", Vector3.new(4.2, 18, 4.2), CFrame.new(168, 13.0, -310), TIMBER_DARK, Enum.Material.Wood)
	makePart(gate, "ArchPillarE", Vector3.new(4.2, 18, 4.2), CFrame.new(224, 13.0, -310), TIMBER_DARK, Enum.Material.Wood)
	makePart(gate, "ArchBeam", Vector3.new(62, 3.2, 4.6), CFrame.new(196, 21.8, -310), TIMBER_DARK, Enum.Material.Wood)
	local sign = makePart(gate, "BigBayGateSign", Vector3.new(0.5, 3.0, 18.0), CFrame.new(196, 21.8, -307.2) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(116, 76, 48), Enum.Material.WoodPlanks, false)
	attachSignLabel(sign, Enum.NormalId.Left, "BIG BAY  HARBOR", Color3.fromRGB(152, 242, 255))
	addLantern(gate, Vector3.new(172, 4.0, -306))
	addLantern(gate, Vector3.new(220, 4.0, -306))
	gate.Parent = landmarksFolder

	-- Upper Sandy Promenade Terrace (Y = 4.0, X = 120..280, Z = -370..-306) -> hosts Big Bay Mirror at (196, 8.0, -362)!
	buildSteppedPlateau(terrainFolder, "BigBayUpperPromenade", 120, 280, -370, -306, -2, 4.0, SAND_COVE, CLIFF_EARTH, Enum.Material.Rock, Enum.Material.Sand)
	makePart(terrainFolder, "BigBayPassRoad", Vector3.new(20, 0.22, 68), CFrame.new(196, 4.08, -334), DIRT_ROAD, Enum.Material.Ground, false)

	-- Smooth Beach Ramp descending from Promenade (Y = 4.0) down onto Sweeping Crescent Golden Beach (Y = 1.6)!
	buildSlopeRamp(terrainFolder, "BigBayBeachRamp", 156, 236, -386, -370, 1.6, 4.0, "+Z", SAND_COVE, Enum.Material.Sand)
	makePart(terrainFolder, "BigBayCrescentBeachCenter", Vector3.new(240, 3.6, 48), CFrame.new(196, -0.2, -396), SAND_COVE, Enum.Material.Sand)
	-- Curved Sandy Headlands embracing the turquoise bay on West & East!
	buildSteppedPlateau(terrainFolder, "BigBayHeadlandW", 44, 128, -468, -328, -2, 10.0, GRASS_MID, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "BigBayHeadlandRampW", 112, 130, -370, -342, 4.0, 10.0, "-X", SAND_COVE, Enum.Material.Sand)
	buildSteppedPlateau(terrainFolder, "BigBayHeadlandW_Peak", 50, 106, -456, -356, 10.0, 22.0, GRASS_HIGH, MTN_SLATE)

	buildSteppedPlateau(terrainFolder, "BigBayHeadlandE", 274, 368, -468, -328, -2, 12.0, GRASS_MID, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "BigBayHeadlandRampE", 268, 284, -370, -342, 4.0, 12.0, "+X", SAND_COVE, Enum.Material.Sand)
	buildSteppedPlateau(terrainFolder, "BigBayHeadlandE_Peak", 296, 360, -452, -352, 12.0, 26.0, GRASS_HIGH, MTN_SLATE)

	-- Shimmering Turquoise Bay Lagoon Water Sheet (slightly elevated translucent accent over CoastalSea)
	local lagoon = makePart(terrainFolder, "BayLagoonWater", Vector3.new(220, 1.4, 120), CFrame.new(196, -1.2, -454), WATER_BAY, Enum.Material.SmoothPlastic, true, false)
	lagoon.Transparency = 0.14

	-- Big Bay Wooden Harbor Pier, Moored Sailboat, & Jared's Beach Fishing Hut!
	local harbor = Instance.new("Model")
	harbor.Name = "BigBayHarbor"
	harbor.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makeWedge(harbor, "HarborPierRamp", Vector3.new(14, 0.9, 5), CFrame.new(196, 2.05, -408), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(harbor, "HarborPierMain", Vector3.new(14, 0.9, 58), CFrame.new(196, 2.05, -439), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(harbor, "HarborPierTee", Vector3.new(44, 0.9, 12), CFrame.new(196, 2.05, -468), TIMBER_MID, Enum.Material.WoodPlanks)
	for pz = -414, -468, 12 do
		for _, px in { 189.6, 202.4 } do
			makePart(harbor, "PierPost", Vector3.new(1.0, 7.0, 1.0), CFrame.new(px, 0.2, pz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addLantern(harbor, Vector3.new(176, 2.5, -468))
	addLantern(harbor, Vector3.new(216, 2.5, -468))
	addLantern(harbor, Vector3.new(190, 2.5, -430))
	buildSailboatModel(harbor, "BigBaySailboat", CFrame.new(224, 0.1, -452) * CFrame.Angles(0, math.rad(28), 0))

	-- Jared's Beachside Fishing Shack on the Western Beach Terrace (X = 148, Y = 4.0, Z = -348)
	local hutCF = CFrame.new(148, 4.0, -348) * CFrame.Angles(0, math.rad(22), 0)
	makePart(harbor, "HutFloor", Vector3.new(16, 1.2, 13), hutCF * CFrame.new(0, 0.6, 0), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(harbor, "HutWallBack", Vector3.new(15, 8.5, 1.0), hutCF * CFrame.new(0, 5.4, -5.8), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(harbor, "HutWallL", Vector3.new(1.0, 8.5, 12.0), hutCF * CFrame.new(-7.0, 5.4, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(harbor, "HutWallR", Vector3.new(1.0, 8.5, 12.0), hutCF * CFrame.new(7.0, 5.4, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(harbor, "HutRoof", Vector3.new(18.5, 1.4, 15.5), hutCF * CFrame.new(0, 10.2, 0), Color3.fromRGB(168, 136, 74), Enum.Material.Grass)
	local hutSign = makePart(harbor, "HutSign", Vector3.new(0.45, 2.1, 11.0), hutCF * CFrame.new(0, 9.2, 7.8) * CFrame.Angles(0, math.rad(90), 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(hutSign, Enum.NormalId.Left, "BIG BAY OUTPOST", Color3.fromRGB(255, 236, 166))
	addCampfire(harbor, "BigBayCampfire", Vector3.new(168, 1.6, -396))

	-- Iconic Sea-Stack Rock Archway rising dramatically out in the Northern Bay horizon!
	makePart(harbor, "SeaArchPillarW", Vector3.new(16, 32, 16), CFrame.new(166, 12, -502), CLIFF_ROCK, Enum.Material.Rock)
	makePart(harbor, "SeaArchPillarE", Vector3.new(16, 36, 16), CFrame.new(228, 14, -502), CLIFF_ROCK, Enum.Material.Rock)
	makePart(harbor, "SeaArchSpan", Vector3.new(76, 10, 15), CFrame.new(197, 30, -502), CLIFF_DARK, Enum.Material.Rock)
	makePart(harbor, "SeaArchTopTurf", Vector3.new(78, 2.0, 16), CFrame.new(197, 35.8, -502), GRASS_MID, Enum.Material.Grass)
	harbor.Parent = landmarksFolder

	-- Scenic Palm Trees ringing the crescent beach & promontories
	for _, palm in {
		{ x = 132, y = 4.0, z = -356, h = 15, yaw = 35 },
		{ x = 152, y = 1.6, z = -392, h = 17, yaw = 140 },
		{ x = 236, y = 1.6, z = -394, h = 16, yaw = -45 },
		{ x = 258, y = 4.0, z = -356, h = 18, yaw = -110 },
		{ x = 286, y = 12.0, z = -384, h = 15, yaw = -150 },
		{ x = 108, y = 10.0, z = -388, h = 16, yaw = 70 },
	} do
		buildPalmTree(natureFolder, Vector3.new(palm.x, palm.y, palm.z), palm.h, palm.yaw)
	end
end

-- ============================================================================
-- 2. RIGHT PATH (+Z): THE FOREST — PHOTO-4 STEPPED STONE STAIRCASE & DEEP WOODLAND (Z = +290..+510)
-- ============================================================================
local function buildForestRegion(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder)
	-- ICONIC PHOTO-4 TWIN CLIFF WALLS flanking a wide carved stone staircase climbing Y = 4.0 -> Y = 16.0!
	buildSteppedPlateau(terrainFolder, "ForestCliffGateW", 44, 168, 294, 344, -2, 34.0, FOREST_HIGH, CLIFF_ROCK)
	buildSteppedPlateau(terrainFolder, "ForestCliffGateW_Top", 54, 152, 302, 340, 34.0, 48.0, FOREST_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "ForestCliffGateE", 224, 370, 294, 344, -2, 34.0, FOREST_HIGH, CLIFF_ROCK)
	buildSteppedPlateau(terrainFolder, "ForestCliffGateE_Top", 240, 358, 302, 340, 34.0, 48.0, FOREST_HIGH, CLIFF_DARK)

	-- Wide smooth walkable stone ramp + 12 crisp horizontal stone stair treads (exact Photo 4 silhouette!)
	buildSlopeRamp(terrainFolder, "ForestPassStairRamp", 168, 224, 290, 332, 4.0, 16.0, "+Z", COBBLE_MAIN, Enum.Material.Cobblestone)
	local stairsModel = Instance.new("Model")
	stairsModel.Name = "ForestCanyonStaircase"
	stairsModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for s = 1, 12 do
		local t = s / 13
		local sz = 290 + 42 * t
		local sy = 4.0 + 12.0 * t
		makePart(stairsModel, "StepTread" .. tostring(s), Vector3.new(55.4, 0.55, 3.2), CFrame.new(196, sy - 0.12, sz), COBBLE_DARK, Enum.Material.Slate, false)
	end
	makePart(stairsModel, "StairBannisterW", Vector3.new(3.2, 16.0, 44), CFrame.new(169.2, 12.0, 311), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(stairsModel, "StairBannisterE", Vector3.new(3.2, 16.0, 44), CFrame.new(222.8, 12.0, 311), COBBLE_DARK, Enum.Material.Cobblestone)

	-- Wooden Forest Trailhead Archway at top of the stone staircase (Z = 334, Y = 16.0)
	makePart(stairsModel, "ForestArchPostW", Vector3.new(3.6, 16.5, 3.6), CFrame.new(172, 24.2, 336), TIMBER_DARK, Enum.Material.Wood)
	makePart(stairsModel, "ForestArchPostE", Vector3.new(3.6, 16.5, 3.6), CFrame.new(220, 24.2, 336), TIMBER_DARK, Enum.Material.Wood)
	makePart(stairsModel, "ForestArchBeam", Vector3.new(54, 3.0, 4.0), CFrame.new(196, 32.0, 336), TIMBER_DARK, Enum.Material.Wood)
	local fSign = makePart(stairsModel, "ForestSignBoard", Vector3.new(0.5, 2.8, 16.0), CFrame.new(196, 32.0, 333.4) * CFrame.Angles(0, math.rad(-90), 0), Color3.fromRGB(96, 62, 38), Enum.Material.WoodPlanks, false)
	attachSignLabel(fSign, Enum.NormalId.Left, "THE FOREST", Color3.fromRGB(142, 244, 134))
	addLantern(stairsModel, Vector3.new(174, 4.0, 286))
	addLantern(stairsModel, Vector3.new(218, 4.0, 286))
	addLantern(stairsModel, Vector3.new(174, 16.0, 342))
	addLantern(stairsModel, Vector3.new(218, 16.0, 342))
	stairsModel.Parent = landmarksFolder

	-- Lush Multi-Tier Emerald Forest Plateau (X = 40..374, Z = 330..505, Y = 16.0 -> 20.0 -> 24.0)
	buildSteppedPlateau(terrainFolder, "ForestBasePlateau", 40, 374, 330, 505, -2, 16.0, FOREST_LOW, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "ForestWestGlade", 52, 152, 366, 488, 16.0, 20.0, FOREST_MID, CLIFF_EARTH)
	buildSlopeRamp(terrainFolder, "ForestWestGladeRamp", 152, 168, 396, 428, 16.0, 20.0, "-X", FOREST_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "ForestEastRidge", 244, 358, 368, 492, 16.0, 22.0, FOREST_HIGH, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "ForestEastRidgeRamp", 226, 244, 404, 436, 16.0, 22.0, "+X", FOREST_HIGH, Enum.Material.Grass)

	-- Packed earthy woodland trail from top of staircase to Forest Mirror & Ranger Camp
	makePart(terrainFolder, "ForestTrailMain", Vector3.new(18, 0.22, 124), CFrame.new(196, 16.08, 398), DIRT_PATCH, Enum.Material.Ground, false)

	-- Ranger Outpost Campfire, Mossy Stone Pillars & Björn Cave Cavern Entrance Facade at far south ridge!
	local forestProps = Instance.new("Model")
	forestProps.Name = "ForestLandmarks"
	forestProps.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	addCampfire(forestProps, "ForestRangerCampfire", Vector3.new(178, 16.0, 386))
	makeWedge(forestProps, "RangerTentL", Vector3.new(9.0, 5.8, 4.6), CFrame.new(166, 18.9, 392) * CFrame.Angles(0, math.rad(115), 0), Color3.fromRGB(54, 98, 56), Enum.Material.Fabric)
	makeWedge(forestProps, "RangerTentR", Vector3.new(9.0, 5.8, 4.6), CFrame.new(169.5, 18.9, 394.5) * CFrame.Angles(0, math.rad(-65), 0), Color3.fromRGB(44, 82, 48), Enum.Material.Fabric)

	-- Mossy ancient ruins pillars along the Forest trail
	for _, rp in {
		Vector3.new(178, 16.0, 424),
		Vector3.new(214, 16.0, 424),
		Vector3.new(178, 16.0, 452),
		Vector3.new(214, 16.0, 452),
	} do
		makePart(forestProps, "MossPillarBase", Vector3.new(4.2, 2.2, 4.2), CFrame.new(rp + Vector3.new(0, 1.1, 0)), COBBLE_DARK, Enum.Material.Cobblestone)
		makePart(forestProps, "MossPillarShaft", Vector3.new(3.0, 9.6, 3.0), CFrame.new(rp + Vector3.new(0, 7.0, 0)), COBBLE_MAIN, Enum.Material.Cobblestone)
		makePart(forestProps, "MossCap", Vector3.new(3.6, 1.0, 3.6), CFrame.new(rp + Vector3.new(0, 12.1, 0)), FOREST_HIGH, Enum.Material.Grass)
	end

	-- Southern Forest Back Ridge & Mysterious Björn Cave Entrance Facade (Z = 486..512)
	buildSteppedPlateau(terrainFolder, "ForestBackRidge", 46, 368, 486, 520, 16.0, 42.0, FOREST_HIGH, CLIFF_DARK)
	makePart(forestProps, "BjornCaveArchL", Vector3.new(7, 17, 7), CFrame.new(184, 24.5, 482), CLIFF_DARK, Enum.Material.Rock)
	makePart(forestProps, "BjornCaveArchR", Vector3.new(7, 17, 7), CFrame.new(208, 24.5, 482), CLIFF_DARK, Enum.Material.Rock)
	makePart(forestProps, "BjornCaveLintel", Vector3.new(32, 6, 8), CFrame.new(196, 34.5, 482), CLIFF_DARK, Enum.Material.Rock)
	makePart(forestProps, "BjornCaveShadow", Vector3.new(18, 15, 2.5), CFrame.new(196, 23.5, 486), Color3.fromRGB(12, 14, 16), Enum.Material.SmoothPlastic)
	local caveSign = makePart(forestProps, "BjornCaveSign", Vector3.new(0.45, 2.2, 12.0), CFrame.new(196, 33.8, 477.5) * CFrame.Angles(0, math.rad(-90), 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(caveSign, Enum.NormalId.Left, "BJORN CAVE", Color3.fromRGB(204, 236, 186))
	forestProps.Parent = landmarksFolder

	-- Towering Deep-Emerald Canopy Border Trees (dense authentic Forest atmosphere + Photo 4 treetops!)
	for idx, ft in {
		{ x = 136, y = 34.0, z = 318, h = 18 }, -- perched atop Photo-4 West Cliff!
		{ x = 258, y = 34.0, z = 318, h = 19 }, -- perched atop Photo-4 East Cliff!
		{ x = 74, y = 20.0, z = 386, h = 23 },
		{ x = 92, y = 20.0, z = 442, h = 26 },
		{ x = 128, y = 20.0, z = 466, h = 22 },
		{ x = 272, y = 22.0, z = 392, h = 24 },
		{ x = 316, y = 22.0, z = 438, h = 27 },
		{ x = 286, y = 22.0, z = 468, h = 22 },
		{ x = 152, y = 16.0, z = 354, h = 21 },
		{ x = 238, y = 16.0, z = 356, h = 22 },
	} do
		buildTallForestTree(natureFolder, Vector3.new(ft.x, ft.y, ft.z), ft.h, (idx % 3) + 1)
	end
end

-- ============================================================================
-- 3. FORWARD PATH (+X): DESERT OF FOREBODING TERROR — PHOTO-1 CANYON ARCH & GOLDEN DUNES (X = +434..+665)
-- ============================================================================
local function buildDesertRegion(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder)
	-- Smooth transitional ramp from Eastern Great Prairie (Y = 8.0) -> Sandstone Canyon Gate (Y = 12.0)
	buildSlopeRamp(terrainFolder, "DesertGateApproachRamp", 414, 436, -28, 28, 8.0, 12.0, "+X", DESERT_SAND, Enum.Material.Sand)

	-- TOWERING LAYERED SANDSTONE CANYON CLIFFS & PHOTO-1 CARVED ROCK ARCHWAY (X = 434..472, visible across whole Prairie!)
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
		buildPalmTree(natureFolder, Vector3.new(dp.x, dp.y, dp.z), dp.h, dp.yaw)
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
end

-- ============================================================================
-- CURATED CHOPPABLE TREE SITES (~110 varied-size Pilgrammed trees across Prairie & Forest!)
-- ============================================================================
local TREE_SITES: { TreeSite } = {
	-- Western Prairie & Cave Overlook Foothills
	{ x = -175, z = 28, forcedTier = "Medium" },
	{ x = -176, z = -38, forcedTier = "Large" },
	{ x = -142, z = -42, forcedTier = "Giant" },
	{ x = -138, z = 36, forcedTier = "Medium" },
	{ x = -114, z = -48, forcedTier = "Small" },
	{ x = -112, z = 44, forcedTier = "Large" },
	-- Northwest Meadow & Mountain Pass Overlook
	{ x = -152, z = -96, forcedTier = "Large" },
	{ x = -134, z = -136, forcedTier = "Medium" },
	{ x = -154, z = -188, forcedTier = "Giant" },
	{ x = -124, z = -212, forcedTier = "Medium" },
	{ x = -204, z = -150, forcedTier = "Large" },
	{ x = -206, z = -194, forcedTier = "Medium" },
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
	{ x = 112, z = -238, forcedTier = "Small" },
	-- Northern Prairie & Approach toward Big Bay (-Z)
	{ x = 142, z = -154, forcedTier = "Large" },
	{ x = 144, z = -210, forcedTier = "Giant" },
	{ x = 128, z = -268, forcedTier = "Medium" },
	{ x = 236, z = -156, forcedTier = "Large" },
	{ x = 248, z = -218, forcedTier = "Medium" },
	{ x = 246, z = -272, forcedTier = "Giant" },
	{ x = 296, z = -192, forcedTier = "Small" },
	{ x = 312, z = -256, forcedTier = "Large" },
	{ x = 368, z = -254, forcedTier = "Medium" },
	-- Central Great Prairie (X = 64..280)
	{ x = 66, z = -88, forcedTier = "Medium" },
	{ x = 82, z = -54, forcedTier = "Large" },
	{ x = 104, z = -34, forcedTier = "Small" },
	{ x = 74, z = -18, forcedTier = "Medium" },
	{ x = 72, z = 46, forcedTier = "Giant" },
	{ x = 86, z = 72, forcedTier = "Medium" },
	{ x = 128, z = 64, forcedTier = "Large" },
	{ x = 144, z = 28, forcedTier = "Small" },
	{ x = 166, z = -22, forcedTier = "Large" },
	{ x = 124, z = -98, forcedTier = "Medium" },
	{ x = 228, z = -48, forcedTier = "Medium" },
	{ x = 248, z = -22, forcedTier = "Large" },
	{ x = 238, z = 38, forcedTier = "Small" },
	{ x = 272, z = -56, forcedTier = "Giant" },
	{ x = 272, z = 46, forcedTier = "Medium" },
	-- Expanded Deep Eastern Prairie Plains (X = 296..412, approach to Desert Archway!)
	{ x = 318, z = -44, forcedTier = "Large" },
	{ x = 336, z = -96, forcedTier = "Giant" },
	{ x = 356, z = -42, forcedTier = "Medium" },
	{ x = 384, z = -78, forcedTier = "Small" },
	{ x = 398, z = -128, forcedTier = "Large" },
	{ x = 324, z = 46, forcedTier = "Giant" },
	{ x = 348, z = 92, forcedTier = "Medium" },
	{ x = 372, z = 44, forcedTier = "Large" },
	{ x = 392, z = 88, forcedTier = "Small" },
	{ x = 396, z = 152, forcedTier = "Medium" },
	{ x = 342, z = 186, forcedTier = "Large" },
	{ x = 384, z = 224, forcedTier = "Giant" },
	{ x = 326, z = 252, forcedTier = "Medium" },
	-- Southwest Coastal Bluffs & South Mountain Shoulder
	{ x = -152, z = 98, forcedTier = "Large" },
	{ x = -124, z = 112, forcedTier = "Medium" },
	{ x = -156, z = 152, forcedTier = "Giant" },
	{ x = -118, z = 164, forcedTier = "Small" },
	{ x = -144, z = 198, forcedTier = "Large" },
	{ x = -104, z = 198, forcedTier = "Medium" },
	{ x = -204, z = 144, forcedTier = "Large" },
	-- Southern Prairie & Apple Orchard Valley approaching Forest (+Z)
	{ x = 74, z = 118, forcedTier = "Large" },
	{ x = 108, z = 104, forcedTier = "Medium" },
	{ x = 144, z = 118, forcedTier = "Giant" },
	{ x = 144, z = 178, forcedTier = "Large" },
	{ x = 132, z = 248, forcedTier = "Medium" },
	{ x = 236, z = 108, forcedTier = "Large" },
	{ x = 238, z = 238, forcedTier = "Giant" },
	{ x = 84, z = 162, forcedTier = "Giant" },
	{ x = 118, z = 204, forcedTier = "Small" },
	{ x = 88, z = 248, forcedTier = "Large" },
	{ x = 278, z = 258, forcedTier = "Medium" },
	-- Deep Forest Choppable Grove (inside The Forest plateau Z = 345..475!)
	{ x = 118, z = 384, forcedTier = "Large" },
	{ x = 84, z = 416, forcedTier = "Giant" },
	{ x = 136, z = 434, forcedTier = "Large" },
	{ x = 164, z = 456, forcedTier = "Medium" },
	{ x = 228, z = 382, forcedTier = "Giant" },
	{ x = 256, z = 418, forcedTier = "Large" },
	{ x = 294, z = 408, forcedTier = "Giant" },
	{ x = 246, z = 456, forcedTier = "Large" },
	{ x = 326, z = 468, forcedTier = "Medium" },
	{ x = 108, z = 472, forcedTier = "Large" },
}

function PrairieTerrainBuilder.GetTreeSites(): { TreeSite }
	return TREE_SITES
end

-- Decorative Pilgrammed village tree (flared base, stout trunk, Y-branches, flat-layered wide canopy)
function PrairieTerrainBuilder.BuildTree(parent: Instance, pos: Vector3, height: number, variant: number)
	local m = Instance.new("Model")
	m.Name = "PilgrammedVillageTree"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local s = math.clamp(height / 13.5, 0.7, 1.45)
	local trunkW = 2.3 * s
	local canW = 12.6 * s
	local canH = 3.0 * s
	local barkMain = Color3.fromRGB(72, 46, 28)
	local barkDark = Color3.fromRGB(54, 34, 20)
	local leafA = Color3.fromRGB(56, 124, 52)
	local leafB = Color3.fromRGB(44, 106, 44)
	local leafC = Color3.fromRGB(76, 146, 62)
	local colMain = if variant == 1 then leafA elseif variant == 2 then leafB else leafC
	local colTop = if variant == 1 then leafC elseif variant == 2 then leafA else leafB

	makePart(m, "TrunkBase", Vector3.new(trunkW * 1.38, 1.4 * s, trunkW * 1.38), CFrame.new(pos + Vector3.new(0, 0.7 * s, 0)), barkDark, Enum.Material.Wood)
	makePart(m, "Trunk", Vector3.new(trunkW, height, trunkW), CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), barkMain, Enum.Material.Wood)
	makePart(m, "BranchL", Vector3.new(trunkW * 0.5, canW * 0.28, trunkW * 0.5), CFrame.new(pos + Vector3.new(-1.4 * s, height * 0.84, 0)) * CFrame.Angles(0, 0, math.rad(32)), barkDark, Enum.Material.Wood, false)
	makePart(m, "BranchR", Vector3.new(trunkW * 0.5, canW * 0.28, trunkW * 0.5), CFrame.new(pos + Vector3.new(1.4 * s, height * 0.84, 0.3 * s)) * CFrame.Angles(0, 0, math.rad(-32)), barkDark, Enum.Material.Wood, false)
	makePart(m, "CanopyMain", Vector3.new(canW, canH, canW * 0.94), CFrame.new(pos + Vector3.new(0, height + canH * 0.22, 0)), colMain, Enum.Material.Grass, false)
	makePart(m, "CanopyTop", Vector3.new(canW * 0.72, canH * 0.82, canW * 0.74), CFrame.new(pos + Vector3.new(0.4 * s, height + canH * 0.95, -0.3 * s)), colTop, Enum.Material.Grass, false)
	m.Parent = parent
end

-- ============================================================================
-- MASTER BUILD ENTRYPOINT (called by StarterWorldBuilder.BuildAndBind)
-- ============================================================================
function PrairieTerrainBuilder.Build(worldRoot: Folder)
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

	-- ---------------------------------------------------------------- 1. Vast Expanded Ocean & River Gorge Water
	makePart(terrainFolder, "SeaFloor", Vector3.new(3800, 2, 3400), CFrame.new(120, -6.5, 0), Color3.fromRGB(164, 156, 118), Enum.Material.Sand, true, false)
	local sea = makePart(terrainFolder, "CoastalSea", Vector3.new(3800, 2, 3400), CFrame.new(120, -1.6, 0), WATER_OCEAN, Enum.Material.SmoothPlastic, true, false)
	sea.Transparency = 0.08
	local river = makePart(terrainFolder, "RiverWater", Vector3.new(26, 2.0, 232), CFrame.new(45, -1.3, 12), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	river.Transparency = 0.06

	-- ---------------------------------------------------------------- 2. Western Prairie Hillside & Western Mountain Range
	buildSteppedPlateau(terrainFolder, "WestValleyBase", -196, -94, -245, 220, -2, 4.0, GRASS_LOW)
	buildSteppedPlateau(terrainFolder, "CaveOverlookTier", -202, -168, -46, 46, 4.0, 14.0, GRASS_HIGH)
	buildSteppedPlateau(terrainFolder, "WestShoulderN", -202, -148, -96, -46, 4.0, 18.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestShoulderS", -202, -154, 46, 94, 4.0, 15.0, GRASS_MID, CLIFF_DARK)
	buildSlopeRamp(terrainFolder, "WestRamp3to2", -168, -150, -26, 26, 9.0, 14.0, "-X", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestMidTier", -150, -122, -62, 62, 4.0, 9.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestRamp2to1", -122, -102, -22, 22, 4.0, 9.0, "-X", GRASS_LOW, Enum.Material.Grass)

	buildSteppedPlateau(terrainFolder, "WestNorthMeadow", -192, -92, -245, -84, 4.0, 10.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestNorthRampS", -144, -112, -84, -62, 4.0, 10.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestNorthKnoll", -176, -126, -236, -172, 10.0, 14.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WestNorthKnollRamp", -158, -134, -172, -156, 10.0, 14.0, "-Z", GRASS_HIGH, Enum.Material.Grass)

	buildSteppedPlateau(terrainFolder, "WestSouthBluffMid", -192, -84, 72, 218, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestSouthRampN", -144, -114, 58, 72, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestSouthBluffHigh", -188, -126, 118, 198, 8.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WestSouthBluffRamp", -162, -136, 102, 118, 8.0, 12.0, "+Z", GRASS_HIGH, Enum.Material.Grass)

	buildWesternMountainRange(terrainFolder, landmarksFolder)

	makePart(terrainFolder, "Road_WestTerrace", Vector3.new(26, 0.22, 14), CFrame.new(-181, 14.06, 2), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp3to2", -168, -150, -7, 7, 9.08, 14.08, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestMid", Vector3.new(28, 0.22, 14), CFrame.new(-136, 9.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp2to1", -122, -102, -7, 7, 4.08, 9.08, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestGateApproach", Vector3.new(16, 0.22, 14), CFrame.new(-98, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)

	local shackCF = CFrame.new(-182, 14.0, -22)
	makePart(landmarksFolder, "OverlookShackBody", Vector3.new(9.5, 6.6, 8.5), shackCF * CFrame.new(0, 3.3, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(landmarksFolder, "OverlookShackRoof", Vector3.new(11.0, 1.3, 10.0), shackCF * CFrame.new(0, 7.2, 0), TIMBER_DARK, Enum.Material.Slate)
	makePart(landmarksFolder, "OverlookShackWin", Vector3.new(0.3, 1.8, 1.8), shackCF * CFrame.new(4.8, 3.6, 0), Color3.fromRGB(255, 200, 102), Enum.Material.Neon, false, false)

	buildWoodenFenceRun(natureFolder, Vector3.new(-169, 14.0, -34), Vector3.new(-169, 14.0, -10))
	buildWoodenFenceRun(natureFolder, Vector3.new(-169, 14.0, 14), Vector3.new(-169, 14.0, 36))
	buildWoodenFenceRun(natureFolder, Vector3.new(-148, 9.0, -10), Vector3.new(-124, 9.0, -10))
	buildWoodenFenceRun(natureFolder, Vector3.new(-148, 9.0, 10), Vector3.new(-124, 9.0, 10))
	makePart(natureFolder, "RoadSignPost", Vector3.new(0.5, 5.4, 0.5), CFrame.new(-132, 11.7, -9.2), TIMBER_DARK, Enum.Material.Wood)
	local signBoard = makePart(natureFolder, "RoadSignBoard", Vector3.new(6.2, 1.6, 0.38), CFrame.new(-132, 13.7, -9.2) * CFrame.Angles(0, math.rad(110), 0), Color3.fromRGB(128, 76, 46), Enum.Material.WoodPlanks, false)
	attachSignLabel(signBoard, Enum.NormalId.Front, "HAVENBROOK ->", Color3.fromRGB(255, 238, 186))
	attachSignLabel(signBoard, Enum.NormalId.Back, "<- ECHOING GROTTO", Color3.fromRGB(255, 238, 186))
	addLantern(natureFolder, Vector3.new(-170, 14.0, -8))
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

	buildSteppedPlateau(terrainFolder, "WaterfallHighlandBase", 32, 128, -275, -112, -2, 12.0, GRASS_MID)
	buildSteppedPlateau(terrainFolder, "WaterfallHighlandUpper", 28, 86, -248, -114, 12.0, 24.0, GRASS_HIGH, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "WaterfallHighlandRampE", 86, 110, -190, -162, 12.0, 24.0, "-X", GRASS_HIGH, Enum.Material.Grass)
	local pond = makePart(terrainFolder, "HighlandPond", Vector3.new(34, 1.4, 58), CFrame.new(50, 23.6, -150), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	pond.Transparency = 0.14

	-- ---------------------------------------------------------------- 5. Sheltered Southern Sandy Cove & Fisherman's Pier
	makePart(terrainFolder, "SouthernCoveSand", Vector3.new(124, 3.6, 40), CFrame.new(-24, -0.4, 90), SAND_COVE, Enum.Material.Sand)
	buildSlopeRamp(terrainFolder, "SouthGateRamp", -28, -10, 72, 84, 1.4, 4.0, "-Z", COBBLE_MAIN, Enum.Material.Cobblestone)
	buildCoastalPierAndBoat(landmarksFolder)

	-- ---------------------------------------------------------------- 6. THE GREAT PRAIRIE — Vastly Expanded Open Rolling Grasslands!
	-- Expanded to X = +54..+440, Z = -310..+310 (386 × 620 studs of open Pilgrammed Prairie!)
	buildSteppedPlateau(terrainFolder, "PrairieEastBase", 54, 440, -310, 310, -2, 4.0, GRASS_LOW)

	-- Iconic low Pilgrammed blocky grass step shelves (like Photo 1 & Photo 5!)
	buildSteppedPlateau(terrainFolder, "PrairieStepPadNW", 62, 98, -10, 18, 4.0, 5.8, GRASS_MID)
	buildSlopeRamp(terrainFolder, "StepPadNWRamp", 56, 62, -4, 12, 4.0, 5.8, "+X", DIRT_ROAD, Enum.Material.Ground)

	-- Hill A: Near-East Rolling Knoll (Y = 8.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillA", 70, 116, -72, -24, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillARampS", 78, 106, -24, -10, 4.0, 8.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "HillARampW", 58, 70, -56, -34, 4.0, 8.0, "+X", GRASS_MID, Enum.Material.Grass)

	-- Hill B: South-Central Rolling Twin-Tier Ridge (Y = 8.0 -> 12.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillB_Low", 76, 152, 24, 86, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillBRampN", 88, 126, 10, 24, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "PrairieHillB_High", 104, 146, 46, 82, 8.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "HillBRampTop", 88, 104, 52, 74, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)

	-- Hill C: Central-East Stepped Highway Plateau (Y = 8.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillC", 128, 178, -36, 22, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillCRampW", 112, 128, -14, 14, 4.0, 8.0, "+X", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "HillCRampS", 136, 166, 22, 34, 4.0, 8.0, "-Z", GRASS_MID, Enum.Material.Grass)

	-- Hill D: Northwestern Bandit Camp & Ruined Watchtower Plateau (Y = 12.0)
	buildSteppedPlateau(terrainFolder, "PrairieBanditRidge", 116, 174, -114, -56, 4.0, 12.0, GRASS_HIGH, CLIFF_EARTH)
	buildSlopeRamp(terrainFolder, "BanditRidgeRampW", 100, 116, -70, -56, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "BanditRidgeRampS", 132, 162, -56, -36, 8.0, 12.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildBanditCamp(landmarksFolder, "BanditWatchtowerRuin", Vector3.new(146, 12.0, -86), true)

	-- Hill E: Central Crossroads Mesa (Y = 12.0) -> Prairie Overlook Mirror + 3-Way Crossroads Signpost!
	buildSteppedPlateau(terrainFolder, "PrairieEastOverlook", 176, 290, -72, 62, 4.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "EastOverlookRampW", 160, 176, -16, 16, 8.0, 12.0, "+X", DIRT_ROAD, Enum.Material.Ground)
	-- Left (-Z) Road descent toward Big Bay
	buildSlopeRamp(terrainFolder, "EastOverlookRampN", 176, 216, -96, -72, 4.0, 12.0, "+Z", DIRT_ROAD, Enum.Material.Ground)
	-- Right (+Z) Road descent toward The Forest
	buildSlopeRamp(terrainFolder, "SouthForestRoadRamp1", 176, 216, 62, 82, 4.0, 12.0, "-Z", DIRT_ROAD, Enum.Material.Ground)
	-- Forward (+X) Road descent onto Expanded Eastern Prairie Plains (Y = 8.0) toward Desert Archway!
	buildSlopeRamp(terrainFolder, "EastPrairieDropE", 290, 312, -26, 26, 8.0, 12.0, "-X", DIRT_ROAD, Enum.Material.Ground)
	buildCrossroadsSignpost(landmarksFolder, Vector3.new(204, 12.0, 0))

	-- NORTHERN PRAIRIE CORRIDOR (LEFT / -Z) leading seamlessly into BIG BAY!
	buildSteppedPlateau(terrainFolder, "NorthEastPlainsMid", 126, 276, -242, -130, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "NorthBayRoadRamp1", 176, 216, -130, -112, 4.0, 8.0, "-Z", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "NorthBayRoadRamp2", 176, 216, -262, -242, 4.0, 8.0, "+Z", DIRT_ROAD, Enum.Material.Ground)
	buildSteppedPlateau(terrainFolder, "NorthEastMesa", 242, 312, -234, -146, 8.0, 14.0, GRASS_HIGH, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "NorthEastMesaRamp", 224, 242, -196, -172, 8.0, 14.0, "+X", GRASS_HIGH, Enum.Material.Grass)

	-- EXPANDED EASTERN PRAIRIE PLAINS (FORWARD / +X, X = 312..436) leading straight into DESERT CANYON ARCHWAY!
	buildSteppedPlateau(terrainFolder, "EastPrairiePlains", 312, 436, -262, 262, 4.0, 8.0, GRASS_MID)
	-- Low Pilgrammed blocky turf steps across the wide eastern plains (Photo 1 & Photo 5 feel!)
	buildSteppedPlateau(terrainFolder, "EastStepShelfN", 326, 396, -112, -46, 8.0, 10.0, GRASS_HIGH)
	buildSteppedPlateau(terrainFolder, "EastStepShelfS", 322, 392, 48, 124, 8.0, 10.0, GRASS_HIGH)
	-- Bandit King's Den Gate relocated cleanly to Northeast Prairie Mesa (X = 376, Z = -172, Y = 14.0) so Desert road stays wide open!
	buildSteppedPlateau(terrainFolder, "BanditDenMesa", 330, 412, -224, -128, 8.0, 14.0, GRASS_HIGH, CLIFF_DARK)
	buildSlopeRamp(terrainFolder, "BanditDenRampW", 314, 330, -186, -158, 8.0, 14.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildBanditDenGate(landmarksFolder, Vector3.new(392, 14.0, -172))

	-- SOUTHERN PRAIRIE CORRIDOR (RIGHT / +Z) leading straight to PHOTO-4 FOREST CANYON STAIRCASE!
	buildSteppedPlateau(terrainFolder, "SouthEastOrchardMid", 64, 312, 96, 240, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "SouthEastOrchardRampN", 84, 118, 82, 96, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "SouthForestRoadRamp2", 176, 216, 82, 96, 4.0, 8.0, "+Z", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "SouthForestRoadRamp3", 176, 216, 240, 258, 4.0, 8.0, "-Z", DIRT_ROAD, Enum.Material.Ground)
	-- SouthEast Bandit Outpost offset cleanly east of the Forest Highway (X = 248..336, Z = 136..206)
	buildSteppedPlateau(terrainFolder, "SouthEastBanditMesa", 248, 336, 136, 206, 8.0, 12.0, GRASS_HIGH, CLIFF_EARTH)
	buildSlopeRamp(terrainFolder, "SouthEastMesaRampW", 232, 248, 156, 184, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildBanditCamp(landmarksFolder, "SouthEastBanditOutpost", Vector3.new(286, 12.0, 168), false)

	-- ---------------------------------------------------------------- 7. BUILD THE 3 EXPANSION BIOMES (LEFT, RIGHT, FORWARD)!
	buildBigBayRegion(terrainFolder, landmarksFolder, natureFolder)
	buildForestRegion(terrainFolder, landmarksFolder, natureFolder)
	buildDesertRegion(terrainFolder, landmarksFolder, natureFolder)

	-- ---------------------------------------------------------------- 8. Continuous Packed-Dirt Highways Connecting All 3 Branches!
	-- Main Forward (+X) Highway: Bridge -> Crossroads -> Desert Canyon Archway -> Desert Outpost!
	makePart(terrainFolder, "PrairieRoad_Low", Vector3.new(58, 0.20, 14), CFrame.new(84, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_Mid", Vector3.new(34, 0.20, 14), CFrame.new(145, 8.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_Crossroads", Vector3.new(112, 0.20, 16), CFrame.new(234, 12.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_EastPlains", Vector3.new(104, 0.20, 16), CFrame.new(364, 8.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "DesertRoad_ArchPass", Vector3.new(76, 0.22, 18), CFrame.new(474, 12.08, 0), Color3.fromRGB(204, 166, 102), Enum.Material.Sand, false)
	-- Left (-Z) Highway: Crossroads -> North Prairie -> Big Bay Gate
	makePart(terrainFolder, "Road_ToBigBay_1", Vector3.new(14, 0.20, 74), CFrame.new(196, 12.06, -36), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "Road_ToBigBay_2", Vector3.new(14, 0.20, 112), CFrame.new(196, 8.06, -186), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "Road_ToBigBay_3", Vector3.new(16, 0.20, 52), CFrame.new(196, 4.06, -286), DIRT_ROAD, Enum.Material.Ground, false)
	-- Right (+Z) Highway: Crossroads -> South Prairie -> Photo-4 Forest Canyon Staircase
	makePart(terrainFolder, "Road_ToForest_1", Vector3.new(14, 0.20, 64), CFrame.new(196, 12.06, 31), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "Road_ToForest_2", Vector3.new(14, 0.20, 144), CFrame.new(196, 8.06, 168), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "Road_ToForest_3", Vector3.new(16, 0.20, 36), CFrame.new(196, 4.06, 274), DIRT_ROAD, Enum.Material.Ground, false)

	-- Scattered Pilgrammed blocky dirt patches across the expanded Prairie (Photos 1 & 5)
	local dirtPatchCoords: { { number } } = {
		{ 102, 4.0, 18, 9, 7, 12 },
		{ 118, 4.0, -18, 10, 8, -18 },
		{ 152, 8.0, 14, 8, 8, 24 },
		{ 178, 12.0, -24, 9, 7, -8 },
		{ 232, 12.0, 26, 11, 9, 15 },
		{ 334, 8.0, -26, 12, 9, -10 },
		{ 368, 8.0, 28, 13, 10, 18 },
		{ 398, 8.0, -18, 11, 8, 6 },
		{ 104, 8.0, 128, 12, 9, -12 },
		{ 138, 8.0, 156, 10, 8, 20 },
		{ 168, 8.0, -164, 11, 9, 14 },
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

	for i = 1, 52 do
		local rx = seedRng:NextNumber(-176, 610)
		local rz = seedRng:NextNumber(-420, 455)
		local inVillage = (rx > -98 and rx < 42 and rz > -76 and rz < 76)
		local onMainRoad = (math.abs(rz) < 16 and rx > -186 and rx < 520) or (math.abs(rx - 196) < 22 and math.abs(rz) < 420)
		if not inVillage and not onMainRoad then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(rx, rz)
			if gy and gy >= 3.5 and gy <= 26 then
				local s = seedRng:NextNumber(2.8, 6.4)
				local isDesert = rx > 432
				makePart(
					natureFolder,
					"Boulder_" .. tostring(i),
					Vector3.new(s, s * 0.62, s * seedRng:NextNumber(0.85, 1.25)),
					CFrame.new(rx, gy + s * 0.25, rz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi * 2), 0),
					if isDesert then DESERT_ROCK elseif i % 2 == 0 then CLIFF_ROCK else COBBLE_MAIN,
					if isDesert then Enum.Material.Sandstone else Enum.Material.Rock
				)
			end
		end
	end

	local flowerCols = {
		Color3.fromRGB(248, 224, 86),
		Color3.fromRGB(246, 246, 250),
		Color3.fromRGB(168, 198, 255),
		Color3.fromRGB(246, 148, 168),
	}
	for i = 1, 110 do
		local fx = seedRng:NextNumber(-176, 412)
		local fz = seedRng:NextNumber(-292, 465)
		local inVillage = (fx > -94 and fx < 36 and fz > -68 and fz < 68)
		if not inVillage then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(fx, fz)
			if gy and gy >= 3.5 and gy <= 26 then
				local isTuft = (i % 3 == 0)
				makePart(
					natureFolder,
					if isTuft then "GrassTuft" else "Flower",
					if isTuft then Vector3.new(1.5, 0.75, 1.5) else Vector3.new(0.85, 0.55, 0.85),
					CFrame.new(fx, gy + 0.25, fz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi), 0),
					if isTuft then (if fz > 325 then FOREST_HIGH else GRASS_HIGH) else flowerCols[(i % #flowerCols) + 1],
					if isTuft then Enum.Material.Grass else Enum.Material.SmoothPlastic,
					false,
					false
				)
			end
		end
	end

	-- Guiding Trail Lanterns across the Prairie Crossroads & all 3 Biome Approaches!
	for _, lp in {
		Vector3.new(72, 4.0, 9),
		Vector3.new(108, 4.0, -9),
		Vector3.new(146, 8.0, -9),
		Vector3.new(252, 12.0, -9),
		Vector3.new(334, 8.0, 9),
		Vector3.new(392, 8.0, -9),
		Vector3.new(186, 12.0, -28),
		Vector3.new(186, 8.0, -172),
		Vector3.new(206, 8.0, -222),
		Vector3.new(186, 8.0, 146),
		Vector3.new(206, 8.0, 212),
		Vector3.new(492, 12.0, -10),
	} do
		addLantern(natureFolder, lp)
	end
end

return PrairieTerrainBuilder
