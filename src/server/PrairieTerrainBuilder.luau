--!strict
-- Builds the vast multi-elevation Pilgrammed-inspired "The Prairie" landscape:
--   - Layered blocky stepped plateaus (rock cliffs + overhanging thick grass turf caps)
--   - Smooth walkable sloped ramps linking every elevation tier (Y = 1.4 -> 4 -> 8 -> 12 -> 14 -> 16)
--   - Western Cave Overlook Hills, Northern Windmill Hill, Northeastern Ruined Watchtower & Bandit Camp,
--     Eastern Overlook Mesa + King's Den Cliff Archway, River Gorge + Waterfall + Arched Timber Bridge,
--     and Southern Sandy Cove + Fisherman's Pier + Sailboat!
--   - Provides SampleWalkableGround(x, z) so trees, props, and Thief AI sit flush on every hill!

local PrairieTerrainBuilder = {}

-- Authentic Pilgrammed Prairie palette (3 elevation-shifted grass hues so contours read even without shadows!)
local GRASS_LOW = Color3.fromRGB(88, 148, 72)
local GRASS_MID = Color3.fromRGB(98, 160, 78)
local GRASS_HIGH = Color3.fromRGB(110, 170, 86)
local CLIFF_ROCK = Color3.fromRGB(112, 114, 120)
local CLIFF_DARK = Color3.fromRGB(84, 88, 96)
local CLIFF_EARTH = Color3.fromRGB(128, 108, 86)
local DIRT_ROAD = Color3.fromRGB(168, 138, 98)
local SAND_COVE = Color3.fromRGB(224, 206, 152)
local WATER_OCEAN = Color3.fromRGB(58, 152, 208)
local WATER_RIVER = Color3.fromRGB(72, 174, 224)
local TIMBER_DARK = Color3.fromRGB(84, 52, 34)
local TIMBER_MID = Color3.fromRGB(128, 86, 52)
local TIMBER_LIGHT = Color3.fromRGB(168, 126, 82)
local COBBLE_MAIN = Color3.fromRGB(138, 140, 146)
local COBBLE_DARK = Color3.fromRGB(96, 100, 108)
local ROOF_SLATE = Color3.fromRGB(74, 80, 94)
local LEAF_A = Color3.fromRGB(66, 130, 56)
local LEAF_B = Color3.fromRGB(52, 112, 48)
local LEAF_C = Color3.fromRGB(84, 148, 66)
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

local function attachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SignText"
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 38
	sg.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -12, 1, -8)
	lbl.Position = UDim2.fromOffset(6, 4)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = SERIF_FONT
	lbl.TextScaled = true
	lbl.TextColor3 = textCol
	lbl.Text = text
	lbl.Parent = sg

	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 2
	st.Parent = lbl
end

-- Signature Pilgrammed blocky stepped plateau: dark rock cliff base + overhanging thick grass turf cap!
local function buildSteppedPlateau(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	baseY: number,
	topY: number,
	grassCol: Color3,
	rockCol: Color3?
)
	local w = math.abs(x2 - x1)
	local d = math.abs(z2 - z1)
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local capThick = 1.4
	local cliffH = math.max(0.5, (topY - capThick) - baseY)

	-- Rock cliff body (inset slightly so the grass turf cap overhangs cleanly like Pilgrammed!)
	local cliff = makePart(
		parent,
		name .. "_Cliff",
		Vector3.new(math.max(2, w - 1.2), cliffH, math.max(2, d - 1.2)),
		CFrame.new(cx, baseY + cliffH * 0.5, cz),
		rockCol or CLIFF_ROCK,
		Enum.Material.Rock
	)
	cliff:SetAttribute("IsCliffWall", true)

	-- Thick overhanging grass turf cap (top surface = exact topY!)
	makePart(
		parent,
		name .. "_Grass",
		Vector3.new(w, capThick, d),
		CFrame.new(cx, topY - capThick * 0.5, cz),
		grassCol,
		Enum.Material.Grass
	)
end

-- Smooth walkable Wedge slope linking lowY up to highY along +X, -X, +Z, or -Z
-- highEdge = which side of the ramp is at highY ("+X" | "-X" | "+Z" | "-Z")
local function buildSlopeRamp(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	lowY: number,
	highY: number,
	highEdge: "+X" | "-X" | "+Z" | "-Z",
	col: Color3,
	mat: Enum.Material
)
	local h = highY - lowY
	if h <= 0.1 then
		return
	end
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local cy = (lowY + highY) * 0.5
	local dx = math.abs(x2 - x1)
	local dz = math.abs(z2 - z1)

	-- Standard Roblox WedgePart rises toward +Z (back vertical face is at +Z, low tip at -Z)
	local size: Vector3
	local yawDeg: number
	if highEdge == "+Z" then
		size = Vector3.new(dx, h, dz)
		yawDeg = 0
	elseif highEdge == "-Z" then
		size = Vector3.new(dx, h, dz)
		yawDeg = 180
	elseif highEdge == "+X" then
		size = Vector3.new(dz, h, dx)
		yawDeg = 90
	else -- "-X"
		size = Vector3.new(dz, h, dx)
		yawDeg = -90
	end
	makeWedge(parent, name, size, CFrame.new(cx, cy, cz) * CFrame.Angles(0, math.rad(yawDeg), 0), col, mat)
end

local function buildWoodenFenceRun(parent: Instance, fromPos: Vector3, toPos: Vector3)
	local diff = toPos - fromPos
	local length = diff.Magnitude
	if length < 1 then
		return
	end
	local mid = (fromPos + toPos) * 0.5
	local cf = CFrame.lookAt(mid, toPos)

	makePart(parent, "FenceRailTop", Vector3.new(0.28, 0.30, length), cf * CFrame.new(0, 2.3, 0), TIMBER_MID, Enum.Material.Wood)
	makePart(parent, "FenceRailLow", Vector3.new(0.28, 0.28, length), cf * CFrame.new(0, 1.15, 0), TIMBER_MID, Enum.Material.Wood)

	local posts = math.max(2, math.floor(length / 6.5) + 1)
	for i = 0, posts - 1 do
		local alpha = i / (posts - 1)
		local p = fromPos:Lerp(toPos, alpha)
		makePart(parent, "FencePost", Vector3.new(0.55, 3.0, 0.55), CFrame.new(p + Vector3.new(0, 1.5, 0)), TIMBER_DARK, Enum.Material.Wood)
	end
end

local function addLantern(parent: Instance, pos: Vector3)
	local post = makePart(parent, "LanternPost", Vector3.new(0.45, 5.4, 0.45), CFrame.new(pos + Vector3.new(0, 2.7, 0)), TIMBER_DARK, Enum.Material.Wood)
	local arm = makePart(post, "Arm", Vector3.new(0.30, 0.30, 1.25), CFrame.new(pos + Vector3.new(0, 5.1, 0.48)), TIMBER_DARK, Enum.Material.Wood, false, false)
	local lamp = makePart(arm, "Lamp", Vector3.new(0.62, 0.78, 0.62), CFrame.new(pos + Vector3.new(0, 4.5, 0.96)), Color3.fromRGB(255, 224, 136), Enum.Material.Neon, false, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 212, 132)
	pl.Brightness = 1.05
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = lamp
end

-- Iconic Pilgrammed blocky multi-tier tree (chunky trunk + layered cube foliage clusters)
function PrairieTerrainBuilder.BuildTree(parent: Instance, pos: Vector3, height: number, variant: number)
	local model = Instance.new("Model")
	model.Name = "PilgrammedTree"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local trunkH = height * 0.58
	local trunkW = if height >= 14 then 2.2 else 1.8
	makePart(model, "Trunk", Vector3.new(trunkW, trunkH, trunkW), CFrame.new(pos + Vector3.new(0, trunkH * 0.5 - 0.2, 0)), TIMBER_DARK, Enum.Material.Wood)
	makePart(model, "RootFlare", Vector3.new(trunkW + 1.2, 1.0, trunkW + 1.2), CFrame.new(pos + Vector3.new(0, 0.3, 0)), TIMBER_DARK, Enum.Material.Wood, false)

	local topY = trunkH + 1.2
	local colA = if variant == 1 then LEAF_A elseif variant == 2 then LEAF_B else LEAF_C
	local colB = if variant == 2 then LEAF_A else LEAF_B

	if variant == 1 then
		-- Classic wide Pilgrammed Oak box-canopy
		makePart(model, "CanopyA", Vector3.new(11.4, 4.2, 10.8), CFrame.new(pos + Vector3.new(0, topY, 0)), colA, Enum.Material.Grass)
		makePart(model, "CanopyB", Vector3.new(7.8, 3.2, 7.6), CFrame.new(pos + Vector3.new(-1.0, topY + 2.8, 0.6)), colB, Enum.Material.Grass)
		makePart(model, "CanopyC", Vector3.new(4.4, 2.2, 4.4), CFrame.new(pos + Vector3.new(1.8, topY + 2.2, -1.6)), LEAF_C, Enum.Material.Grass, false)
	elseif variant == 2 then
		-- Tall tiered Prairie Pine
		makePart(model, "CanopyLow", Vector3.new(9.6, 3.6, 9.6), CFrame.new(pos + Vector3.new(0, topY - 0.5, 0)), colB, Enum.Material.Grass)
		makePart(model, "CanopyMid", Vector3.new(7.2, 3.2, 7.2), CFrame.new(pos + Vector3.new(0.4, topY + 2.4, -0.3)), colA, Enum.Material.Grass)
		makePart(model, "CanopyCap", Vector3.new(4.4, 2.4, 4.4), CFrame.new(pos + Vector3.new(0, topY + 4.8, 0)), colB, Enum.Material.Grass, false)
	else
		-- Asymmetric twin-crown Pilgrammed Meadow tree
		makePart(model, "CanopyMain", Vector3.new(10.0, 4.0, 9.4), CFrame.new(pos + Vector3.new(-0.6, topY, 0)), colA, Enum.Material.Grass)
		makePart(model, "CanopySide", Vector3.new(6.4, 3.2, 6.4), CFrame.new(pos + Vector3.new(3.2, topY - 0.6, 1.4)), colB, Enum.Material.Grass, false)
		makePart(model, "CanopyTop", Vector3.new(5.8, 2.6, 5.8), CFrame.new(pos + Vector3.new(-1.0, topY + 2.8, -0.5)), LEAF_C, Enum.Material.Grass, false)
	end

	model.Parent = parent
end

-- Exact terrain height query (raycasts ONLY against 01_Terrain!) for flush tree/prop/Thief placement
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
	local hit = workspace:Raycast(Vector3.new(x, 78, z), Vector3.new(0, -90, 0), params)
	if not (hit and hit.Instance) then
		return nil
	end
	local name = hit.Instance.Name
	if name == "CoastalSea" or name == "RiverWater" or name == "SeaFloor" or hit.Instance:GetAttribute("IsCliffWall") == true then
		return nil
	end
	if hit.Normal.Y < 0.78 or hit.Position.Y < 1.2 then
		return nil
	end
	return hit.Position.Y
end

-- ============================================================================
-- ICONIC PRAIRIE LANDMARKS (Windmill, Ruined Watchtower, King's Den Gate, Waterfall, Pier)
-- ============================================================================
local function buildWindmill(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "PrairieWindmill"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(15), 0)
	-- Stone base + tapered timber tower (~28 studs tall -> skyline hero!)
	makePart(m, "StoneBase", Vector3.new(13, 6.5, 13), cf * CFrame.new(0, 3.25, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "TowerMid", Vector3.new(10.6, 11, 10.6), cf * CFrame.new(0, 12.0, 0), Color3.fromRGB(228, 218, 198), Enum.Material.SmoothPlastic)
	makePart(m, "TowerTop", Vector3.new(8.8, 7.5, 8.8), cf * CFrame.new(0, 21.25, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "RoofCap", Vector3.new(10.4, 2.4, 10.4), cf * CFrame.new(0, 26.2, 0), ROOF_SLATE, Enum.Material.Slate)
	makePart(m, "RoofSpire", Vector3.new(5.6, 2.6, 5.6), cf * CFrame.new(0, 28.6, 0), ROOF_SLATE, Enum.Material.Slate)

	-- Timber corner braces & warm doorway/window
	for _, cx in { -5.2, 5.2 } do
		for _, cz in { -5.2, 5.2 } do
			makePart(m, "Brace", Vector3.new(0.85, 11.4, 0.85), cf * CFrame.new(cx, 12.0, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "MillDoor", Vector3.new(3.6, 5.6, 0.4), cf * CFrame.new(0, 2.8, 6.6), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "MillWindow", Vector3.new(2.4, 2.8, 0.4), cf * CFrame.new(0, 13.5, 5.4), Color3.fromRGB(255, 224, 146), Enum.Material.Neon, false)

	-- Iconic huge crossed Wooden Windmill Sails facing south toward Havenbrook Village!
	local hubCF = cf * CFrame.new(0, 21.5, 5.2) * CFrame.Angles(0, 0, math.rad(22))
	makePart(m, "Hub", Vector3.new(2.2, 2.2, 2.6), hubCF, TIMBER_DARK, Enum.Material.Wood)
	for _, ang in { 0, 90, 180, 270 } do
		local bladeCF = hubCF * CFrame.Angles(0, 0, math.rad(ang))
		makePart(m, "Spar" .. tostring(ang), Vector3.new(0.65, 16.5, 0.55), bladeCF * CFrame.new(0, 8.2, 0.8), TIMBER_DARK, Enum.Material.Wood, false)
		makePart(m, "Sail" .. tostring(ang), Vector3.new(3.4, 12.0, 0.25), bladeCF * CFrame.new(1.7, 9.4, 0.9), Color3.fromRGB(240, 232, 210), Enum.Material.Fabric, false)
	end

	-- Story props around base (grain sacks & crates)
	makePart(m, "GrainCrateA", Vector3.new(2.6, 2.4, 2.6), cf * CFrame.new(-8.2, 1.2, 4.0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "GrainCrateB", Vector3.new(2.2, 2.0, 2.2), cf * CFrame.new(-8.4, 3.4, 3.8) * CFrame.Angles(0, 0.35, 0), TIMBER_LIGHT, Enum.Material.WoodPlanks)
	m.Parent = parent
end

local function buildBanditRuinedTower(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "BanditWatchtowerRuin"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
	-- Weathered cobblestone ruin tower with crumbled battlements
	makePart(m, "TowerBase", Vector3.new(13, 1.6, 13), cf * CFrame.new(0, 0.8, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "WallN", Vector3.new(11.6, 18, 1.4), cf * CFrame.new(0, 10.6, -5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "WallW", Vector3.new(1.4, 15, 11.6), cf * CFrame.new(-5.2, 9.1, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "WallE", Vector3.new(1.4, 12, 11.6), cf * CFrame.new(5.2, 7.6, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "WallS_L", Vector3.new(3.6, 10, 1.4), cf * CFrame.new(-4.0, 6.6, 5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "WallS_R", Vector3.new(3.6, 7.5, 1.4), cf * CFrame.new(4.0, 5.35, 5.2), COBBLE_MAIN, Enum.Material.Cobblestone)
	-- Crumbled stone debris beside ruin
	makePart(m, "RubbleA", Vector3.new(3.2, 1.8, 2.8), cf * CFrame.new(7.5, 0.9, 5.2) * CFrame.Angles(0, 0.5, 0), COBBLE_DARK, Enum.Material.Rock)
	makePart(m, "RubbleB", Vector3.new(2.2, 1.4, 2.2), cf * CFrame.new(9.2, 0.7, 2.6) * CFrame.Angles(0, -0.3, 0), COBBLE_MAIN, Enum.Material.Rock)

	-- Bandit Camp Tent & Campfire nearby
	local tentCF = cf * CFrame.new(-14, 0, 10) * CFrame.Angles(0, math.rad(28), 0)
	makeWedge(m, "TentL", Vector3.new(8.5, 5.4, 4.4), tentCF * CFrame.new(-2.2, 2.7, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(152, 54, 48), Enum.Material.Fabric)
	makeWedge(m, "TentR", Vector3.new(8.5, 5.4, 4.4), tentCF * CFrame.new(2.2, 2.7, 0) * CFrame.Angles(0, math.rad(-90), 0), Color3.fromRGB(132, 46, 42), Enum.Material.Fabric)

	local firePos = pos + Vector3.new(-6, 0.35, 14)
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

	-- Wooden bandit spike barricade facing south
	for bx = -10, 8, 6 do
		makePart(m, "Barricade", Vector3.new(4.8, 2.6, 0.7), cf * CFrame.new(bx, 1.3, 22) * CFrame.Angles(math.rad(-14), 0, 0), TIMBER_DARK, Enum.Material.WoodPlanks)
	end

	m.Parent = parent
end

-- Dramatic Eastern Cliff Bandit Den Entrance ("THE DEN" — ready for future Thief King boss!)
local function buildBanditDenGate(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "BanditDenArchway"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
	-- Massive dark slate pillars & shadowed cave mouth carved into the east cliff
	makePart(m, "DenPillarN", Vector3.new(4.8, 15, 4.8), cf * CFrame.new(0, 7.5, -8.5), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "DenPillarS", Vector3.new(4.8, 15, 4.8), cf * CFrame.new(0, 7.5, 8.5), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "DenLintel", Vector3.new(5.6, 4.2, 22.0), cf * CFrame.new(0, 15.6, 0), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "DenShadowWall", Vector3.new(2.0, 13.5, 14.0), cf * CFrame.new(2.2, 6.75, 0), Color3.fromRGB(16, 14, 20), Enum.Material.SmoothPlastic)

	local sign = makePart(m, "DenSign", Vector3.new(0.4, 2.4, 13.0), cf * CFrame.new(-3.0, 15.6, 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Left, "BANDIT KING'S DEN", Color3.fromRGB(255, 148, 96))

	-- Twin flaming braziers flanking the den entrance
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

	-- Stepped rock waterfall cliff at north end of River Gorge (X = 34..56, Z = -126..-92)
	makePart(m, "FallsCliffBack", Vector3.new(34, 26, 20), CFrame.new(45, 11, -112), CLIFF_ROCK, Enum.Material.Rock)
	makePart(m, "FallsCliffL", Vector3.new(10, 22, 14), CFrame.new(32, 9, -98), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "FallsCliffR", Vector3.new(10, 22, 14), CFrame.new(58, 9, -98), CLIFF_DARK, Enum.Material.Rock)
	makePart(m, "FallsGrassTop", Vector3.new(36, 1.6, 22), CFrame.new(45, 24.8, -112), GRASS_HIGH, Enum.Material.Grass)
	-- River source stream pouring over the top lip
	local lipWater = makePart(m, "FallsTopStream", Vector3.new(13.0, 1.4, 12.0), CFrame.new(45, 24.4, -106.5), WATER_RIVER, Enum.Material.SmoothPlastic, false, false)
	lipWater.Transparency = 0.2

	-- Authentic Pilgrammed layered rushing water curtain + vertical white foam streams (no blinding solid neon!)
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

	-- Long wooden fisherman's pier aligned directly with Havenbrook South Gate & Cove Avenue (X = -19, Z = 104..148)
	makeWedge(m, "PierEntryRamp", Vector3.new(11, 0.8, 4.0), CFrame.new(-19, 1.8, 102.0) * CFrame.Angles(0, math.rad(180), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "PierDeck", Vector3.new(11, 0.8, 44), CFrame.new(-19, 1.8, 126), TIMBER_MID, Enum.Material.WoodPlanks)
	for pz = 108, 146, 12 do
		for _, px in { -23.8, -14.2 } do
			makePart(m, "PierPiling", Vector3.new(0.95, 6.2, 0.95), CFrame.new(px, 0.4, pz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addLantern(m, Vector3.new(-23.2, 2.2, 144))
	addLantern(m, Vector3.new(-14.8, 2.2, 118))

	-- Stylized blocky Pilgrammed Sailboat moored cleanly beside the pier!
	local boatCF = CFrame.new(-4, 0.1, 136) * CFrame.Angles(0, math.rad(-18), 0)
	makePart(m, "Hull", Vector3.new(7.4, 2.2, 15.0), boatCF, TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "HullTrim", Vector3.new(7.8, 0.6, 15.4), boatCF * CFrame.new(0, 1.2, 0), TIMBER_DARK, Enum.Material.Wood)
	makeWedge(m, "Bow", Vector3.new(7.4, 2.2, 4.6), boatCF * CFrame.new(0, 0, -9.8) * CFrame.Angles(math.rad(180), 0, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "Mast", Vector3.new(0.65, 13.5, 0.65), boatCF * CFrame.new(0, 7.6, -1.0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "Boom", Vector3.new(0.45, 0.45, 9.2), boatCF * CFrame.new(0, 4.8, 3.2), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "BoatSail", Vector3.new(0.35, 9.5, 8.2), boatCF * CFrame.new(0.3, 9.5, 2.8), Color3.fromRGB(246, 242, 232), Enum.Material.Fabric, false)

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

	-- ---------------------------------------------------------------- 1. Ocean & River Gorge Water
	makePart(terrainFolder, "SeaFloor", Vector3.new(1350, 2, 1200), CFrame.new(-20, -6.5, 0), Color3.fromRGB(164, 156, 118), Enum.Material.Sand, true, false)
	local sea = makePart(terrainFolder, "CoastalSea", Vector3.new(1350, 2, 1200), CFrame.new(-20, -1.6, 0), WATER_OCEAN, Enum.Material.SmoothPlastic, true, false)
	sea.Transparency = 0.08
	local river = makePart(terrainFolder, "RiverWater", Vector3.new(26, 2.0, 224), CFrame.new(45, -1.3, 4), WATER_RIVER, Enum.Material.SmoothPlastic, true, false)
	river.Transparency = 0.06

	-- ---------------------------------------------------------------- 2. Western Prairie Hillside (Cave Mouth Y=14 -> Mid Y=9 -> Village Y=4)
	-- Base foundation under entire west side
	buildSteppedPlateau(terrainFolder, "WestValleyBase", -196, -94, -84, 84, -2, 4.0, GRASS_LOW)
	-- Tier 3: Cave Mouth Overlook Terrace (Y = 14.0)
	buildSteppedPlateau(terrainFolder, "CaveOverlookTier", -202, -168, -46, 46, 4.0, 14.0, GRASS_HIGH)
	-- Flanking rocky mountain shoulders framing the Cave Overlook
	buildSteppedPlateau(terrainFolder, "WestShoulderN", -202, -148, -96, -46, 4.0, 18.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "WestShoulderS", -202, -154, 46, 94, 4.0, 15.0, GRASS_MID, CLIFF_DARK)
	-- Smooth Ramp 3 -> 2 (Y = 14 -> 9)
	buildSlopeRamp(terrainFolder, "WestRamp3to2", -168, -150, -26, 26, 9.0, 14.0, "-X", GRASS_MID, Enum.Material.Grass)
	-- Tier 2: Mid Prairie Terrace (Y = 9.0)
	buildSteppedPlateau(terrainFolder, "WestMidTier", -150, -122, -62, 62, 4.0, 9.0, GRASS_MID)
	-- Smooth Ramp 2 -> 1 (Y = 9 -> 4) leading straight into Havenbrook West Gate!
	buildSlopeRamp(terrainFolder, "WestRamp2to1", -122, -102, -22, 22, 4.0, 9.0, "-X", GRASS_LOW, Enum.Material.Grass)

	-- Continuous packed-dirt road strips flowing seamlessly down both Western Prairie slopes into Havenbrook Gate!
	makePart(terrainFolder, "Road_WestTerrace", Vector3.new(26, 0.22, 14), CFrame.new(-181, 14.06, 2), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp3to2", -168, -150, -7, 7, 9.08, 14.08, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestMid", Vector3.new(28, 0.22, 14), CFrame.new(-136, 9.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	buildSlopeRamp(terrainFolder, "Road_WestRamp2to1", -122, -102, -7, 7, 4.08, 9.08, "-X", DIRT_ROAD, Enum.Material.Ground)
	makePart(terrainFolder, "Road_WestGateApproach", Vector3.new(16, 0.22, 14), CFrame.new(-98, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)

	-- Rustic Cave-Watch Shack & Signpost on Cave Overlook (Y = 14.0)
	local shackCF = CFrame.new(-182, 14.0, -22)
	makePart(landmarksFolder, "OverlookShackBody", Vector3.new(9.5, 6.6, 8.5), shackCF * CFrame.new(0, 3.3, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(landmarksFolder, "OverlookShackRoof", Vector3.new(11.0, 1.3, 10.0), shackCF * CFrame.new(0, 7.2, 0), TIMBER_DARK, Enum.Material.Slate)
	makePart(landmarksFolder, "OverlookShackWin", Vector3.new(0.3, 1.8, 1.8), shackCF * CFrame.new(4.8, 3.6, 0), Color3.fromRGB(255, 200, 102), Enum.Material.Neon, false, false)

	-- Wooden fences along the Cave Overlook & Mid Terrace (you can sprint down road OR Air-Dive right over them!)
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
	-- Northern Upper Terrace inside Village for THE INN, Cabinet & Plaza Mirror (Y = 8.0)
	buildSteppedPlateau(terrainFolder, "VillageUpperTerrace", -88, 22, -62, -24, 4.0, 8.0, GRASS_MID, COBBLE_MAIN)

	-- ---------------------------------------------------------------- 4. Northern Windmill Hill (Y = 4 -> 10 -> 16)
	buildSteppedPlateau(terrainFolder, "WindmillBaseMid", -92, 30, -148, -72, -2, 10.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "WindmillRampWest", -114, -92, -104, -76, 4.0, 10.0, "+X", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "WindmillSummit", -52, 16, -142, -88, 10.0, 16.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "WindmillRampTop", -72, -52, -126, -98, 10.0, 16.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildWindmill(landmarksFolder, Vector3.new(-16, 16.0, -114))
	buildWoodenFenceRun(natureFolder, Vector3.new(-46, 16.0, -90), Vector3.new(12, 16.0, -90))

	-- ---------------------------------------------------------------- 5. Southern Sandy Cove & Coastal Fisherman's Pier (Y = 4 -> 1.4)
	makePart(terrainFolder, "SouthernCoveSand", Vector3.new(124, 3.6, 40), CFrame.new(-24, -0.4, 90), SAND_COVE, Enum.Material.Sand)
	buildSlopeRamp(terrainFolder, "SouthGateRamp", -28, -10, 72, 84, 1.4, 4.0, "-Z", COBBLE_MAIN, Enum.Material.Cobblestone)
	buildCoastalPierAndBoat(landmarksFolder)

	-- ---------------------------------------------------------------- 6. THE GREAT PRAIRIE — Vast Rolling Multi-Elevation Eastern Wilds!
	-- Base Prairie Meadow (X = +54..+248, Z = -126..+114, top Y = 4.0)
	buildSteppedPlateau(terrainFolder, "PrairieEastBase", 54, 248, -126, 114, -2, 4.0, GRASS_LOW)

	-- Hill A: Near-East Rolling Knoll (Y = 8.0) with South & East slopes
	buildSteppedPlateau(terrainFolder, "PrairieHillA", 70, 116, -72, -24, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillARampS", 78, 106, -24, -10, 4.0, 8.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "HillARampW", 58, 70, -56, -34, 4.0, 8.0, "+X", GRASS_MID, Enum.Material.Grass)

	-- Hill B: South-Central Rolling Twin-Tier Ridge (Y = 8.0 -> Y = 12.0)
	buildSteppedPlateau(terrainFolder, "PrairieHillB_Low", 76, 152, 24, 86, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillBRampN", 88, 126, 10, 24, 4.0, 8.0, "+Z", GRASS_MID, Enum.Material.Grass)
	buildSteppedPlateau(terrainFolder, "PrairieHillB_High", 104, 146, 46, 82, 8.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "HillBRampTop", 88, 104, 52, 74, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)

	-- Hill C: Central-East Stepped Highway Plateau (Y = 8.0) carrying main road east!
	buildSteppedPlateau(terrainFolder, "PrairieHillC", 128, 178, -36, 22, 4.0, 8.0, GRASS_MID)
	buildSlopeRamp(terrainFolder, "HillCRampW", 112, 128, -14, 14, 4.0, 8.0, "+X", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "HillCRampS", 136, 166, 22, 34, 4.0, 8.0, "-Z", GRASS_MID, Enum.Material.Grass)

	-- Hill D: Northeastern Bandit Camp & Ruined Stone Watchtower Plateau (Y = 12.0)
	buildSteppedPlateau(terrainFolder, "PrairieBanditRidge", 116, 186, -114, -56, 4.0, 12.0, GRASS_HIGH, CLIFF_EARTH)
	buildSlopeRamp(terrainFolder, "BanditRidgeRampW", 100, 116, -70, -56, 8.0, 12.0, "+X", GRASS_HIGH, Enum.Material.Grass)
	buildSlopeRamp(terrainFolder, "BanditRidgeRampS", 132, 162, -56, -36, 8.0, 12.0, "-Z", GRASS_MID, Enum.Material.Grass)
	buildBanditRuinedTower(landmarksFolder, Vector3.new(152, 12.0, -86))

	-- Hill E: Eastern Overlook Mesa (Y = 12.0) -> Prairie Overlook Mirror + Bandit King's Den Gate!
	buildSteppedPlateau(terrainFolder, "PrairieEastOverlook", 176, 244, -62, 58, 4.0, 12.0, GRASS_HIGH)
	buildSlopeRamp(terrainFolder, "EastOverlookRampW", 160, 176, -16, 16, 8.0, 12.0, "+X", DIRT_ROAD, Enum.Material.Ground)
	buildSlopeRamp(terrainFolder, "EastOverlookRampN", 176, 206, -80, -62, 4.0, 12.0, "+Z", GRASS_HIGH, Enum.Material.Grass)
	buildBanditDenGate(landmarksFolder, Vector3.new(236, 12.0, 12))

	-- Southern Cliff Overlook Spur (Y = 8.0 -> Y = 14.0 scenic rocky coast)
	buildSteppedPlateau(terrainFolder, "SouthEastCliff", 168, 242, 66, 112, 4.0, 14.0, GRASS_HIGH, CLIFF_DARK)
	buildSlopeRamp(terrainFolder, "SouthEastRamp", 152, 168, 72, 98, 4.0, 14.0, "+X", GRASS_MID, Enum.Material.Grass)

	-- Towering Pilgrammed Blocky Eastern Mountain Range Backdrop (steps Y = 20 -> 30 -> 42!)
	buildSteppedPlateau(terrainFolder, "EastMountainTier1", 240, 286, -132, 118, 4.0, 24.0, GRASS_HIGH, CLIFF_DARK)
	buildSteppedPlateau(terrainFolder, "EastMountainPeakN", 248, 286, -118, -28, 24.0, 38.0, GRASS_HIGH, CLIFF_ROCK)
	buildSteppedPlateau(terrainFolder, "EastMountainPeakS", 248, 286, 28, 108, 24.0, 36.0, GRASS_HIGH, CLIFF_ROCK)
	buildSteppedPlateau(terrainFolder, "EastMountainPeakMid", 256, 286, -34, 34, 24.0, 44.0, GRASS_HIGH, CLIFF_DARK)

	-- Packed-dirt roads winding across the terraced Prairie elevations
	makePart(terrainFolder, "PrairieRoad_Low", Vector3.new(58, 0.20, 14), CFrame.new(84, 4.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_Mid", Vector3.new(34, 0.20, 14), CFrame.new(145, 8.06, 0), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_High", Vector3.new(58, 0.20, 14), CFrame.new(205, 12.06, 8), DIRT_ROAD, Enum.Material.Ground, false)
	makePart(terrainFolder, "PrairieRoad_Mirror", Vector3.new(12, 0.20, 42), CFrame.new(188, 12.06, -16), DIRT_ROAD, Enum.Material.Ground, false)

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

	-- ---------------------------------------------------------------- 7. Grounded Pilgrammed Nature Dressing (Seeded & Flush on Every Hill!)
	local seedRng = Random.new(202606)

	-- Hand-curated scenic hero trees framing vistas across every elevation tier
	local treeCoords: { { x: number, z: number, h: number, v: number } } = {
		-- Western Prairie & Cave Overlook
		{ x = -175, z = 28, h = 14, v = 1 },
		{ x = -176, z = -38, h = 13, v = 2 },
		{ x = -142, z = -42, h = 15, v = 1 },
		{ x = -138, z = 36, h = 14, v = 3 },
		{ x = -114, z = -48, h = 13, v = 2 },
		{ x = -112, z = 44, h = 14, v = 1 },
		-- Northern Windmill Hill
		{ x = -44, z = -128, h = 15, v = 1 },
		{ x = 8, z = -130, h = 14, v = 2 },
		{ x = -80, z = -118, h = 13, v = 3 },
		{ x = 22, z = -92, h = 14, v = 1 },
		-- Great Prairie Rolling Hills (Y=4, 8, 12, 14)
		{ x = 66, z = -88, h = 15, v = 2 },
		{ x = 82, z = -54, h = 14, v = 1 },
		{ x = 104, z = -34, h = 13, v = 3 },
		{ x = 72, z = 46, h = 15, v = 1 },
		{ x = 86, z = 72, h = 14, v = 2 },
		{ x = 128, z = 64, h = 16, v = 1 },
		{ x = 144, z = 28, h = 13, v = 3 },
		{ x = 166, z = -22, h = 15, v = 1 },
		{ x = 124, z = -98, h = 14, v = 2 },
		{ x = 176, z = -96, h = 15, v = 3 },
		{ x = 204, z = -48, h = 14, v = 1 },
		{ x = 216, z = -18, h = 15, v = 2 },
		{ x = 214, z = 42, h = 14, v = 1 },
		{ x = 188, z = 84, h = 15, v = 3 },
		{ x = 224, z = 92, h = 16, v = 2 },
		{ x = 68, z = -18, h = 13, v = 3 },
		{ x = 96, z = 18, h = 14, v = 1 },
		{ x = 160, z = 88, h = 14, v = 2 },
		{ x = 114, z = -112, h = 15, v = 1 },
		-- Southern Cove & Riverbanks
		{ x = -66, z = 94, h = 13, v = 2 },
		{ x = 12, z = 92, h = 14, v = 1 },
		{ x = 66, z = 96, h = 13, v = 3 },
	}
	for _, tc in treeCoords do
		local gy = PrairieTerrainBuilder.SampleWalkableGround(tc.x, tc.z)
		if gy then
			PrairieTerrainBuilder.BuildTree(natureFolder, Vector3.new(tc.x, gy, tc.z), tc.h, tc.v)
		end
	end

	-- Seeded Boulder Outcrops, Wildflower Clusters & Grass Tufts (non-colliding decor for mobile perf!)
	local flowerPalette = {
		Color3.fromRGB(252, 224, 92),
		Color3.fromRGB(238, 108, 104),
		Color3.fromRGB(178, 152, 246),
		Color3.fromRGB(246, 246, 248),
	}
	for i = 1, 22 do
		local rx = seedRng:NextNumber(66, 224)
		local rz = seedRng:NextNumber(-104, 96)
		if math.abs(rz) > 12 then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(rx, rz)
			if gy then
				local sx = seedRng:NextNumber(4.0, 8.0)
				local sy = seedRng:NextNumber(2.2, 4.6)
				local sz = seedRng:NextNumber(3.8, 7.2)
				makePart(
					natureFolder,
					"PrairieBoulder_" .. tostring(i),
					Vector3.new(sx, sy, sz),
					CFrame.new(rx, gy + sy * 0.35, rz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi), 0),
					if i % 2 == 0 then CLIFF_ROCK else CLIFF_DARK,
					Enum.Material.Rock
				)
			end
		end
	end

	for i = 1, 56 do
		local fx = seedRng:NextNumber(-176, 226)
		local fz = seedRng:NextNumber(-112, 92)
		-- Keep Village plaza interior clear of random meadow flowers
		if not (fx > -94 and fx < 34 and fz > -68 and fz < 68) and math.abs(fz) > 9 then
			local gy = PrairieTerrainBuilder.SampleWalkableGround(fx, fz)
			if gy then
				local isFlower = (i % 3 ~= 0)
				local p = makePart(
					natureFolder,
					if isFlower then "Wildflower" else "GrassTuft",
					if isFlower then Vector3.new(0.65, 0.55, 0.65) else Vector3.new(1.3, 0.75, 1.3),
					CFrame.new(fx, gy + 0.24, fz) * CFrame.Angles(0, seedRng:NextNumber(0, math.pi), 0),
					if isFlower then flowerPalette[(i % #flowerPalette) + 1] else GRASS_HIGH,
					if isFlower then Enum.Material.SmoothPlastic else Enum.Material.Grass,
					false,
					false
				)
				p.CanTouch = false
				p.CanQuery = false
			end
		end
	end

	-- Road lanterns along Great Prairie Highway & Overlook Mirror
	for _, lp in {
		Vector3.new(64, 4.0, -8.5),
		Vector3.new(104, 4.0, 8.5),
		Vector3.new(146, 8.0, -8.5),
		Vector3.new(188, 12.0, -14.0),
		Vector3.new(218, 12.0, 0.5),
	} do
		addLantern(natureFolder, lp)
	end
end

return PrairieTerrainBuilder
