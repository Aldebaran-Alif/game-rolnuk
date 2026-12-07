--!strict
-- Vast Expanded Multi-Elevation Pilgrammed-Inspired "The Prairie" + Western Mountain Range Builder:
--   - Expands BOTH deep (X = -430..+350) AND wide sideways (Z = -295..+265) for true open-world exploration!
--   - Towering Multi-Peak Western Mountain Range directly behind & connected to Elder-ton's Cave (Y = 50..122),
--     plus a walkable Stone Mountain Pass Staircase leading to a Highland Overlook!
--   - Wide Northern Windmill Highlands + Fenced Crop Farmstead + Upper Waterfall Bluff Pond
--   - Wide Southern Coastal Bluffs + Sheltered Sandy Cove & Fisherman's Pier + Southeast Apple Orchard Valley
--   - Vast Rolling Eastern Great Prairie with Pilgrammed low blocky turf steps, scattered dirt patches,
--     Ruined Watchtower & Bandit Camp, Southeast Bandit Outpost, & Bandit King's Den Gate!
--   - Exports SampleWalkableGround(x, z) and GetTreeSites() for varied-size choppable trees & elevation-aware Thieves!

local PrairieTerrainBuilder = {}

export type TreeSite = {
	x: number,
	z: number,
	forcedTier: string?, -- optional bias ("Small"|"Medium"|"Large"|"Giant") for scenic hero trees
}

-- Authentic Pilgrammed Prairie & Mountain palette (elevation-shifted grass hues + rich mountain slate)
local GRASS_LOW = Color3.fromRGB(88, 148, 72)
local GRASS_MID = Color3.fromRGB(98, 160, 78)
local GRASS_HIGH = Color3.fromRGB(110, 170, 86)
local CLIFF_ROCK = Color3.fromRGB(112, 114, 120)
local CLIFF_DARK = Color3.fromRGB(82, 88, 98)
local MTN_SLATE = Color3.fromRGB(94, 104, 118)
local MTN_PEAK = Color3.fromRGB(114, 124, 138)
local CLIFF_EARTH = Color3.fromRGB(128, 108, 86)
local DIRT_ROAD = Color3.fromRGB(168, 138, 98)
local DIRT_PATCH = Color3.fromRGB(132, 98, 66)
local SOIL_TILLED = Color3.fromRGB(78, 56, 38)
local SAND_COVE = Color3.fromRGB(224, 206, 152)
local WATER_OCEAN = Color3.fromRGB(58, 152, 208)
local WATER_RIVER = Color3.fromRGB(72, 174, 224)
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

-- Signature Pilgrammed stepped blocky terrain plateau: dark rock cliff base + overhanging thick grass turf cap!
local function buildSteppedPlateau(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yBase: number,
	yTop: number,
	grassCol: Color3?,
	cliffCol: Color3?,
	cliffMat: Enum.Material?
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

	-- Grass cap overhangs cliff slightly (+0.8 stud lip) for authentic Pilgrammed crisp blocky contour!
	makePart(
		parent,
		name .. "_Turf",
		Vector3.new(w + 0.8, turfH, d + 0.8),
		CFrame.new(cx, yTop - turfH * 0.5, cz),
		grassCol or GRASS_MID,
		Enum.Material.Grass,
		true,
		true
	)
end

-- Smooth walkable sloped Wedge ramp connecting two terrain elevation tiers!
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

-- Scattered natural blocky Pilgrammed dirt patch tiles (like real Pilgrammed Prairie paths!)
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
	sg.Name = "SignText"
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -16, 1, -12)
	lbl.Position = UDim2.fromOffset(8, 6)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = SERIF_FONT
	lbl.TextWrapped = true
	lbl.TextScaled = true
	lbl.TextColor3 = textCol
	lbl.Text = text
	lbl.Parent = sg

	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 2.0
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

-- Pilgrammed-style Fenced Farm / Garden Plot (Photo 11: tilled dark soil rows + low wooden fence + crops!)
local function buildFarmsteadPlot(parent: Instance, name: string, center: Vector3)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local y = center.Y
	-- Wooden perimeter fence with open front gate gap
	buildWoodenFenceRun(m, center + Vector3.new(-14, 0, -10), center + Vector3.new(14, 0, -10))
	buildWoodenFenceRun(m, center + Vector3.new(-14, 0, -10), center + Vector3.new(-14, 0, 10))
	buildWoodenFenceRun(m, center + Vector3.new(14, 0, -10), center + Vector3.new(14, 0, 10))
	buildWoodenFenceRun(m, center + Vector3.new(-14, 0, 10), center + Vector3.new(-4, 0, 10))
	buildWoodenFenceRun(m, center + Vector3.new(4, 0, 10), center + Vector3.new(14, 0, 10))

	-- 4 parallel tilled soil crop beds with leafy Pilgrammed sprouts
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

-- Exact terrain height query (raycasts ONLY against 01_Terrain!) for flush trees, boulders, & Thieves!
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
	local hit = workspace:Raycast(Vector3.new(x, 140, z), Vector3.new(0, -155, 0), params)
	if not (hit and hit.Instance) then
		return nil
	end
	local name = hit.Instance.Name
	if name == "CoastalSea" or name == "RiverWater" or name == "HighlandPond" or name == "SeaFloor" or hit.Instance:GetAttribute("IsCliffWall") == true then
		return nil
	end
	if hit.Normal.Y < 0.78 or hit.Position.Y < 1.2 then
		return nil
	end
	return hit.Position.Y
end

-- ============================================================================
-- ICONIC PRAIRIE LANDMARKS (Windmill, Ruined Watchtower, King's Den Gate, Waterfall, Pier, Mountain Pass)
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

	local firePos = pos + Vector3.new(-4, 0.35, 12)
	makePart(m, "CampLogA", Vector3.new(2.6, 0.5, 0.6), CFrame.new(firePos) * CFrame.Angles(0, 0.5, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "CampLogB", Vector3.new(2.6, 0.5, 0.6), CFrame.new(firePos) * CFrame.Angles(0, -0.6, 0), TIMBER_DARK, Enum.Material.Wood)
	local ember = makePart(m, "CampEmber", Vector3.new(1.2, 0.6, 1.2), CFrame.new(firePos + Vector3.new(0, 0.25, 0)), Color3.fromRGB(255, 132, 32), Enum.Material.Neon, false, false)
	local fx = Instance.new("Fire")
	fx.Size = 3.8
	fx.Heat = 5
	fx.Parent = ember
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(255, 174, 84)
	fl.Brightness = 1.4
	fl.Range = 28
	fl.Shadows = false
	fl.Parent = ember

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

	local boatCF = CFrame.new(-4, 0.1, 136) * CFrame.Angles(0, math.rad(-18), 0)
	makePart(m, "Hull", Vector3.new(7.4, 2.2, 15.0), boatCF, TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "HullTrim", Vector3.new(7.8, 0.6, 15.4), boatCF * CFrame.new(0, 1.2, 0), TIMBER_DARK, Enum.Material.Wood)
	makeWedge(m, "Bow", Vector3.new(7.4, 2.2, 4.6), boatCF * CFrame.new(0, 0, -9.8) * CFrame.Angles(math.rad(180), 0, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "Mast", Vector3.new(0.65, 13.5, 0.65), boatCF * CFrame.new(0, 7.6, -1.0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "Boom", Vector3.new(0.45, 0.45, 9.2), boatCF * CFrame.new(0, 4.8, 3.2), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "BoatSail", Vector3.new(0.35, 9.5, 8.2), boatCF * CFrame.new(0.3, 9.5, 2.8), Color3.fromRGB(246, 242, 232), Enum.Material.Fabric, false)

	m.Parent = parent
end

-- Towering Pilgrammed Multi-Peak Mountain Range behind & seamlessly connected to Elder-ton's Cave (Photos 9 & 15!)
local function buildWesternMountainRange(terrainFolder: Folder, landmarksFolder: Folder)
	local mtn = Instance.new("Model")
	mtn.Name = "WesternCaveMountains"
	mtn.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Massive stepped peaks crowning directly above & behind Elder-ton's Cave (X = -425..-210, Z = -255..+245)
	-- Central Mountain Spire crowning cleanly ABOVE the Cave roof (Y = 49..118 — NEVER overlaps hollow Cave interior Y = 14..49!)
	buildSteppedPlateau(terrainFolder, "WestMtnCenterTier1", -415, -226, -110, 110, 49.0, 74.0, GRASS_HIGH, MTN_SLATE)
	-- Solid rock flank plugs strictly OUTSIDE the Cave outer walls (Z < -62, Z > +62, X < -356) so zero side seams!
	makePart(mtn, "WestMtnSeamPlugS", Vector3.new(178, 28, 48), CFrame.new(-305, 36, 86), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "WestMtnSeamPlugN", Vector3.new(178, 24, 48), CFrame.new(-305, 38, -86), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "WestMtnRearCore", Vector3.new(59, 52, 220), CFrame.new(-385.5, 24, 0), CLIFF_DARK, Enum.Material.Rock)
	buildSteppedPlateau(terrainFolder, "WestMtnCenterTier2", -420, -264, -84, 78, 74.0, 98.0, GRASS_HIGH, MTN_PEAK)
	buildSteppedPlateau(terrainFolder, "WestMtnSummitSpire", -410, -310, -44, 36, 98.0, 118.0, GRASS_HIGH, CLIFF_DARK)
	-- Craggy stone ridge buttresses stepping down on the front of the central massif
	makePart(mtn, "CentralRidgeN", Vector3.new(34, 44, 46), CFrame.new(-228, 71, -72), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "CentralRidgeS", Vector3.new(36, 38, 48), CFrame.new(-234, 68, 74), MTN_SLATE, Enum.Material.Rock)
	makePart(mtn, "SummitCragA", Vector3.new(28, 22, 28), CFrame.new(-344, 128, -12), MTN_PEAK, Enum.Material.Rock)
	makePart(mtn, "SummitCragB", Vector3.new(24, 16, 26), CFrame.new(-308, 108, 48), MTN_SLATE, Enum.Material.Rock)

	-- Northern Mountain Wing (connected seamlessly to Cave North wall -> stretches wide to Z = -265!)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthBase", -395, -188, -265, -62, -2.0, 26.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthMid", -405, -220, -250, -92, 26.0, 56.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthPeak", -395, -266, -226, -120, 56.0, 88.0, GRASS_HIGH, MTN_PEAK)
	buildSteppedPlateau(terrainFolder, "WestMtnNorthSpire", -375, -304, -196, -142, 88.0, 106.0, GRASS_HIGH, CLIFF_DARK)

	-- Iconic Walkable Stone Mountain Pass Staircase (Photo 15!) climbing from NW Prairie (Y=10) -> Mountain Overlook (Y=26)!
	buildSlopeRamp(terrainFolder, "MtnPassRamp", -188, -162, -162, -138, 10.0, 26.0, "-X", COBBLE_MAIN, Enum.Material.Cobblestone)
	for s = 1, 10 do
		local t = s / 11
		local sx = -162 - 26 * t
		local sy = 10.0 + 16.0 * t
		makePart(mtn, "MtnPassStep" .. tostring(s), Vector3.new(2.2, 0.5, 23.0), CFrame.new(sx, sy - 0.1, -150), COBBLE_DARK, Enum.Material.Slate, false)
	end
	makePart(mtn, "MtnPassPillarN", Vector3.new(7, 22, 8), CFrame.new(-174, 24, -167), CLIFF_DARK, Enum.Material.Rock)
	makePart(mtn, "MtnPassPillarS", Vector3.new(7, 22, 8), CFrame.new(-174, 24, -133), CLIFF_DARK, Enum.Material.Rock)

	-- Southern Mountain Wing (connected seamlessly to Cave South wall -> stretches wide to Z = +245!)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthBase", -395, -188, 62, 245, -2.0, 22.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthMid", -405, -224, 88, 228, 22.0, 50.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthPeak", -392, -268, 114, 202, 50.0, 82.0, GRASS_HIGH, MTN_PEAK)
	buildSteppedPlateau(terrainFolder, "WestMtnSouthSpire", -368, -304, 134, 182, 82.0, 98.0, GRASS_HIGH, CLIFF_DARK)
	-- Walkable ramp connecting Southwest Prairie Bluffs (Y=12) up onto Southern Mountain Shoulder (Y=22)!
	buildSlopeRamp(terrainFolder, "SouthMtnRamp", -188, -164, 128, 152, 12.0, 22.0, "-X", GRASS_HIGH, Enum.Material.Grass)

	mtn.Parent = landmarksFolder
end

-- Curated ~76 varied-size choppable tree sites spanning EVERY expanded region of the world!
-- (TreeGatheringService reads these & spawns Small/Medium/Large/Giant choppable Pilgrammed trees flush via SampleWalkableGround!)
local TREE_SITES: { TreeSite } = {
	-- Western Prairie & Cave Overlook Foothills (right outside the Cave & along road to Village!)
	{ x = -175, z = 28, forcedTier = "Medium" },
	{ x = -176, z = -38, forcedTier = "Large" },
	{ x = -142, z = -42, forcedTier = "Giant" },
	{ x = -138, z = 36, forcedTier = "Medium" },
	{ x = -114, z = -48, forcedTier = "Small" },
	{ x = -112, z = 44, forcedTier = "Large" },
	-- Northwest Meadow & Mountain Pass Overlook (Z = -240 .. -80)
	{ x = -152, z = -96, forcedTier = "Large" },
	{ x = -134, z = -136, forcedTier = "Medium" },
	{ x = -154, z = -188, forcedTier = "Giant" },
	{ x = -124, z = -212, forcedTier = "Medium" },
	{ x = -204, z = -150, forcedTier = "Large" }, -- atop Mountain Pass Overlook!
	{ x = -206, z = -194, forcedTier = "Medium" },
	{ x = -102, z = -168, forcedTier = "Small" },
	-- Northern Windmill Highlands & North Farmstead (Z = -255 .. -90)
	{ x = -72, z = -136, forcedTier = "Large" },
	{ x = -46, z = -152, forcedTier = "Medium" },
	{ x = -68, z = -206, forcedTier = "Giant" },
	{ x = -18, z = -222, forcedTier = "Large" },
	{ x = 14, z = -166, forcedTier = "Small" },
	{ x = 18, z = -218, forcedTier = "Medium" },
	{ x = 22, z = -94, forcedTier = "Medium" },
	-- Upper Waterfall Highlands (Z = -260 .. -132)
	{ x = 76, z = -162, forcedTier = "Large" },
	{ x = 104, z = -188, forcedTier = "Giant" },
	{ x = 68, z = -224, forcedTier = "Medium" },
	{ x = 112, z = -238, forcedTier = "Small" },
	-- Far Northeast Prairie & Bandit Wilds (X = 130..274, Z = -245..-118)
	{ x = 152, z = -154, forcedTier = "Large" },
	{ x = 192, z = -142, forcedTier = "Medium" },
	{ x = 232, z = -158, forcedTier = "Giant" },
	{ x = 172, z = -198, forcedTier = "Small" },
	{ x = 216, z = -214, forcedTier = "Large" },
	{ x = 258, z = -196, forcedTier = "Medium" },
	{ x = 262, z = -128, forcedTier = "Giant" },
	-- Central Great Prairie Hills (X = 64..274, Z = -114..+86)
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
	{ x = 176, z = -96, forcedTier = "Giant" },
	{ x = 204, z = -48, forcedTier = "Medium" },
	{ x = 218, z = -18, forcedTier = "Large" },
	{ x = 214, z = 42, forcedTier = "Small" },
	{ x = 254, z = -58, forcedTier = "Large" },
	{ x = 258, z = 44, forcedTier = "Medium" },
	{ x = 248, z = -14, forcedTier = "Giant" },
	-- Southwest Coastal Bluffs & South Mountain Shoulder (X = -205..-94, Z = +86..+215)
	{ x = -152, z = 98, forcedTier = "Large" },
	{ x = -124, z = 112, forcedTier = "Medium" },
	{ x = -156, z = 152, forcedTier = "Giant" },
	{ x = -118, z = 164, forcedTier = "Small" },
	{ x = -144, z = 198, forcedTier = "Large" },
	{ x = -104, z = 198, forcedTier = "Medium" },
	{ x = -204, z = 144, forcedTier = "Large" },
	-- Southeast Rolling Prairie & Apple Orchard Valley (X = 64..274, Z = +92..+240)
	{ x = 74, z = 118, forcedTier = "Large" },
	{ x = 108, z = 104, forcedTier = "Medium" },
	{ x = 146, z = 114, forcedTier = "Giant" },
	{ x = 188, z = 96, forcedTier = "Small" },
	{ x = 228, z = 106, forcedTier = "Large" },
	{ x = 264, z = 96, forcedTier = "Medium" },
	{ x = 84, z = 162, forcedTier = "Giant" },
	{ x = 126, z = 158, forcedTier = "Medium" },
	{ x = 156, z = 198, forcedTier = "Large" },
	{ x = 218, z = 154, forcedTier = "Small" },
	{ x = 254, z = 168, forcedTier = "Giant" },
	{ x = 98, z = 212, forcedTier = "Medium" },
	{ x = 142, z = 228, forcedTier = "Large" },
	{ x = 198, z = 216, forcedTier = "Medium" },
	{ x = 248, z = 218, forcedTier = "Large" },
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

	-- ---------------------------------------------------------------- 1. Vast Ocean & River Gorge Water
	makePart(terrainFolder, "SeaFloor", Vector3.new(2400, 2, 2200), CFrame.new(-30, -6.5, 0), Color3.fromRGB(164, 156, 118), Enum.Material.Sand, true, false)
	local sea = makePart(terrainFolder, "CoastalSea", Vector3.new(2400, 2, 2200), CFrame.new(-30, -1.6, 0), WATER_OCEAN, Enum.Material.SmoothPlastic, true, false)
	sea.Transparency = 0.08
	local river = makePart(terrainFolder, "RiverWater", Vector3.new(26, 2.0, 232), CFrame.new(45, -1.3, 12), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	river.Transparency = 0.06

	-- ---------------------------------------------------------------- 2. Western Prairie Hillside & Expanded North/South West Wings
	-- Core Western Valley Base (widened far north & south!)
	buildSteppedPlateau(terrainFolder, "WestValleyBase", -196, -94, -245, 220, -2, 4.0, GRASS_LOW)
	-- Tier 3: Cave Mouth Overlook Terrace (Y = 14.0)
	buildSteppedPlateau(terrainFolder, "CaveOverlookTier", -202, -168, -46, 46, 4.0, 14.0, GRASS_HIGH)
	buildSteppedPlateau(terrainFolder, "WestShoulderN", -202, -148, -96, -46, 4.0, 18.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestShoulderS", -202, -154, 46, 94, 4.0, 15.0, GRASS_MID, CLIFF_DARK)
	buildSlopeRamp(terrainFolder, "WestRamp3to2", -168, -150, -26, 26, 9.0, 14.0, "-X", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestMidTier", -150, -122, -62, 62, 4.0, 9.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestRamp2to1", -122, -102, -22, 22, 4.0, 9.0, "-X", GRASS_LOW, Enum.Material.Grass)

	-- Expanded Northwest Whispering Meadow (Z = -245..-84, connecting Cave Shoulder <-> Windmill <-> Mountain Pass!)
	buildSteppedPlateau(terrainFolder, "WestNorthMeadow", -192, -92, -245, -84, 4.0, 10.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestNorthRampS", -144, -112, -84, -62, 4.0, 10.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestNorthKnoll", -176, -126, -236, -172, 10.0, 14.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WestNorthKnollRamp", -158, -134, -172, -156, 10.0, 14.0, "-Z", GRASS_HIGH, Enum.Material.Grass)

	-- Expanded Southwest Coastal Bluffs (Z = +72..+220, lush green rolling terraces west of Sandy Cove!)
	buildSteppedPlateau(terrainFolder, "WestSouthBluffMid", -192, -84, 72, 218, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WestSouthRampN", -144, -114, 58, 72, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WestSouthBluffHigh", -188, -126, 118, 198, 8.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WestSouthBluffRamp", -162, -136, 102, 118, 8.0, 12.0, "+Z", GRASS_HIGH, Enum.Material.Grass)

	-- Towering Western Mountain Range directly behind & connected to Elder-ton's Cave!
	buildWesternMountainRange(terrainFolder, landmarksFolder)

	-- Continuous packed-dirt road flowing smoothly down both Western Prairie slopes into Havenbrook Gate
	makePart(terrainFolder, "Road_WestTerrace", Vector3.new(26, 0.22, 14), CFrame.new(-181, 14.06, 2), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp3to2", -168, -150, -7, 7, 9.08, 14.08, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestMid", Vector3.new(28, 0.22, 14), CFrame.new(-136, 9.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp2to1", -122, -102, -7, 7, 4.08, 9.08, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestGateApproach", Vector3.new(16, 0.22, 14), CFrame.new(-98, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)

	-- Rustic Cave-Watch Shack, Fences & Double-Sided Signpost on Cave Overlook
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

	-- ---------------------------------------------------------------- 4. Expanded Northern Windmill Highlands + Farmstead + Upper Waterfall Bluff!
	buildSteppedPlateau(terrainFolder, "WindmillBaseMid", -94, 34, -265, -72, -2, 10.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WindmillRampWest", -114, -94, -104, -76, 4.0, 10.0, "+X", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WindmillSummit", -52, 16, -156, -88, 10.0, 16.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WindmillRampTop", -72, -52, -132, -100, 10.0, 16.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildWindmill(landmarksFolder, Vector3.new(-16, 16.0, -114))
	buildWoodenFenceRun(natureFolder, Vector3.new(-46, 16.0, -90), Vector3.new(12, 16.0, -90))
	-- North Prairie Fenced Crop Farmstead (Photo 11!) behind Windmill Hill
	buildFarmsteadPlot(landmarksFolder, "NorthWindmillFarmstead", Vector3.new(-36, 10.0, -196))

	-- Upper Waterfall Highland Plateau & Scenic Pond (Z = -275..-112, feeding the Waterfall!)
	buildSteppedPlateau(terrainFolder, "WaterfallHighlandBase", 32, 128, -275, -112, -2, 12.0, GRASS_MID)
	buildSteppedPlateau(terrainFolder, "WaterfallHighlandUpper", 28, 86, -248, -114, 12.0, 24.0, GRASS_HIGH, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "WaterfallHighlandRampE", 86, 110, -190, -162, 12.0, 24.0, "-X", GRASS_HIGH, Enum.Material.Grass)
	local pond = makePart(terrainFolder, "HighlandPond", Vector3.new(34, 1.4, 58), CFrame.new(50, 23.6, -150), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	pond.Transparency = 0.14

	-- ---------------------------------------------------------------- 5. Sheltered Southern Sandy Cove & Fisherman's Pier
	makePart(terrainFolder, "SouthernCoveSand", Vector3.new(124, 3.6, 40), CFrame.new(-24, -0.4, 90), SAND_COVE, Enum.Material.Sand)
	buildSlopeRamp(terrainFolder, "SouthGateRamp", -28, -10, 72, 84, 1.4, 4.0, "-Z", COBBLE_MAIN, Enum.Material.Cobblestone)
	buildCoastalPierAndBoat(landmarksFolder)

	-- ---------------------------------------------------------------- 6. THE GREAT PRAIRIE — Vast Wide + Deep Rolling Eastern Grasslands!
	-- Expansive Base Meadow (X = +54..+294, Z = -265..+255 -> 240 × 520 studs of open Prairie!!)
	buildSteppedPlateau(terrainFolder, "PrairieEastBase", 54, 294, -265, 255, -2, 4.0, GRASS_LOW)

	-- Pilgrammed-style low stepped grass terraces (1.8–4 stud blocky shelves like Photos 8 & 14!)
	buildSteppedPlateau(terrainFolder, "PrairieStepPadNW", 62, 98, -10, 18, 4.0, 5.8, GRASS_MID)
	buildSlopeRamp(terrainFolder, "StepPadNWRamp", 56, 62, -4, 12, 4.0, 5.8, "+X", DIRT_ROAD, Enum.Material.Ground)

	-- Hill A: Near-East Rolling Knoll (Y = 8.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillA", 70, 116, -72, -24, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillARampS", 78, 106, -24, -10, 4.0, 8.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "HillARampW", 58, 70, -56, -34, 4.0, 8.0, "+X", GRASS_MID, Enum.Material.Grass)

	-- Hill B: South-Central Rolling Twin-Tier Ridge (Y = 8.0 -> Y = 12.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillB_Low", 76, 152, 24, 86, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillBRampN", 88, 126, 10, 24, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "PrairieHillB_High", 104, 146, 46, 82, 8.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "HillBRampTop", 88, 104, 52, 74, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)

	-- Hill C: Central-East Stepped Highway Plateau (Y = 8.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillC", 128, 178, -36, 22, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillCRampW", 112, 128, -14, 14, 4.0, 8.0, "+X", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "HillCRampS", 136, 166, 22, 34, 4.0, 8.0, "-Z", GRASS_MID, Enum.Material.Grass)

	-- Hill D: Northeastern Bandit Camp & Ruined Watchtower Plateau (Y = 12.0)
	buildSteppedPlateau(terrainFolder, "PrairieBanditRidge", 116, 186, -114, -56, 4.0, 12.0, GRASS_HIGH, CLIFF_EARTH)
	buildSlopeRamp(terrainFolder, "BanditRidgeRampW", 100, 116, -70, -56, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "BanditRidgeRampS", 132, 162, -56, -36, 8.0, 12.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildBanditCamp(landmarksFolder, "BanditWatchtowerRuin", Vector3.new(152, 12.0, -86), true)

	-- Far Northeast Prairie Terraces (Z = -252 .. -114)
	buildSteppedPlateau(terrainFolder, "NorthEastPlainsMid", 126, 238, -242, -130, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "NorthEastRampS", 156, 188, -130, -114, 8.0, 12.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "NorthEastMesa", 204, 280, -234, -146, 8.0, 14.0, GRASS_HIGH, CLIFF_ROCK)
	buildSlopeRamp(terrainFolder, "NorthEastMesaRamp", 186, 204, -196, -172, 8.0, 14.0, "+X", GRASS_HIGH, Enum.Material.Grass)

	-- Hill E: Expanded Eastern Overlook Mesa (Y = 12.0) -> Prairie Overlook Mirror + Bandit King's Den Gate!
	buildSteppedPlateau(terrainFolder, "PrairieEastOverlook", 176, 290, -72, 62, 4.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "EastOverlookRampW", 160, 176, -16, 16, 8.0, 12.0, "+X", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "EastOverlookRampN", 176, 206, -90, -72, 4.0, 12.0, "+Z", GRASS_HIGH, Enum.Material.Grass)
	buildBanditDenGate(landmarksFolder, Vector3.new(284, 12.0, 12))

	-- Vast Southeast Rolling Prairie & Apple Orchard Valley (Z = +86 .. +248!)
	buildSteppedPlateau(terrainFolder, "SouthEastOrchardMid", 64, 268, 96, 240, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "SouthEastOrchardRampN", 84, 118, 82, 96, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "SouthEastBanditMesa", 162, 248, 134, 204, 8.0, 12.0, GRASS_HIGH, CLIFF_EARTH)
	buildSlopeRamp(terrainFolder, "SouthEastMesaRampW", 144, 162, 152, 178, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildBanditCamp(landmarksFolder, "SouthEastBanditOutpost", Vector3.new(198, 12.0, 166), false)
	-- Southern Scenic Coastal Watchcliff (Y = 16.0 overlooking southern sea & orchard!)
	buildSteppedPlateau(terrainFolder, "SouthCoastWatchcliff", 218, 286, 66, 128, 4.0, 16.0, GRASS_HIGH, CLIFF_DARK)
	buildSlopeRamp(terrainFolder, "SouthCoastWatchRamp", 200, 218, 84, 110, 8.0, 16.0, "+X", GRASS_HIGH, Enum.Material.Grass)

	-- Towering Pilgrammed Blocky Eastern Mountain Range Backdrop spanning the ENTIRE widened map (Z = -268..+258!)
	buildSteppedPlateau(terrainFolder, "EastMountainTier1", 288, 348, -268, 258, 4.0, 26.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "EastMountainPeakN", 298, 348, -242, -62, 26.0, 42.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "EastMountainPeakS", 298, 348, 62, 232, 26.0, 40.0, GRASS_HIGH, MTN_SLATE)
	buildSteppedPlateau(terrainFolder, "EastMountainPeakMid", 306, 348, -68, 68, 26.0, 52.0, GRASS_HIGH, CLIFF_DARK)

	-- Packed-dirt highways & natural Pilgrammed blocky dirt patches across the Prairie (Photos 8, 10, 11, 14!)
	makePart(terrainFolder, "PrairieRoad_Low", Vector3.new(58, 0.20, 14), CFrame.new(84, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_Mid", Vector3.new(34, 0.20, 14), CFrame.new(145, 8.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_High", Vector3.new(98, 0.20, 14), CFrame.new(228, 12.06, 8), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_Mirror", Vector3.new(12, 0.20, 42), CFrame.new(188, 12.06, -16), DIRT_ROAD, Enum.Material.Ground, false)

	local dirtPatchCoords: { { number } } = {
		{ 102, 4.0, 18, 9, 7, 12 },
		{ 118, 4.0, -18, 10, 8, -18 },
		{ 152, 8.0, 14, 8, 8, 24 },
		{ 178, 12.0, -24, 9, 7, -8 },
		{ 222, 12.0, 26, 11, 9, 15 },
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

	-- ---------------------------------------------------------------- 7. Grounded Boulders, Wildflowers & Road Lanterns
	-- (Choppable varied-size trees are spawned & managed live by TreeGatheringService!)
	local seedRng = Random.new(202606)

	for i = 1, 34 do
		local rx = seedRng:NextNumber(-176, 266)
		local rz = seedRng:NextNumber(-230, 224)
		local inVillage = (rx > -98 and rx < 42 and rz > -76 and rz < 76)
		local onRoad = (math.abs(rz) < 12 and rx > -186 and rx < 274)
		if not inVillage and not onRoad then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(rx, rz)
			if gy and gy >= 3.5 and gy <= 26 then
				local s = seedRng:NextNumber(2.8, 6.2)
				makePart(
					natureFolder,
					"Boulder_" .. tostring(i),
					Vector3.new(s, s * 0.62, s * seedRng:NextNumber(0.85, 1.25)),
					CFrame.new(rx, gy + s * 0.25, rz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi * 2), 0),
					if i % 2 == 0 then CLIFF_ROCK else COBBLE_MAIN,
					Enum.Material.Rock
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
	for i = 1, 82 do
		local fx = seedRng:NextNumber(-176, 268)
		local fz = seedRng:NextNumber(-232, 226)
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
					if isTuft then GRASS_HIGH else flowerCols[(i % #flowerCols) + 1],
					if isTuft then Enum.Material.Grass else Enum.Material.SmoothPlastic,
					false,
					false
				)
			end
		end
	end

	-- Prairie trail lanterns guiding players across the elevated roads
	for _, lp in {
		Vector3.new(72, 4.0, 9),
		Vector3.new(108, 4.0, -9),
		Vector3.new(146, 8.0, -9),
		Vector3.new(192, 12.0, -4),
		Vector3.new(238, 12.0, 2),
		Vector3.new(186, 12.0, -28),
	} do
		addLantern(natureFolder, lp)
	end
end

return PrairieTerrainBuilder
