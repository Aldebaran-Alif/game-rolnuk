--!strict
-- Master Starter World Builder (Pilgrammed-style Multi-Elevation Prairie + Vermeil-Inspired Village + 6-Room Cave):
--   - Delegates vast stepped Prairie terrain, hills, Windmill, Ruined Watchtower, King's Den Gate, Waterfall & Pier
--     to PrairieTerrainBuilder (01_Terrain, 04_Landmarks, 05_Nature).
--   - Builds elevated 6-room Echoing Grotto Starter Cave inside Western Cliff Massif (02_Cave, Y=20..29 -> exits at Y=14).
--   - Builds 2-Tier Walled Havenbrook Village (03_Village: Lower Square Y=4.0, Upper Inn Terrace Y=8.0,
--     4 Corner Watchtowers, 3 Arched Gates, 2-Story THE INN + Beds, Cabinet, Hero Statue, Milo's Gear Shop,
--     Havenbrook Bank, Blacksmith Forge Shed, Training Dummy Yard, & 2 Fast-Travel Mirrors).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local EconomyService = require(script.Parent:WaitForChild("EconomyService"))
local PrairieTerrainBuilder = require(script.Parent:WaitForChild("PrairieTerrainBuilder"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))
local WorldTravelService = require(script.Parent:WaitForChild("WorldTravelService"))

local StarterWorldBuilder = {}
StarterWorldBuilder.SampleWalkableGround = PrairieTerrainBuilder.SampleWalkableGround

-- Palette harmonized with PrairieTerrainBuilder
local GRASS_HIGH = Color3.fromRGB(110, 170, 86)
local GRASS_MID = Color3.fromRGB(98, 160, 78)
local DIRT_PATH = Color3.fromRGB(168, 138, 98)
local COBBLE_MAIN = Color3.fromRGB(142, 144, 148)
local COBBLE_DARK = Color3.fromRGB(96, 100, 108)
local WALL_STONE = Color3.fromRGB(128, 130, 136)
local CAVE_SAND = Color3.fromRGB(164, 122, 86)
local CAVE_SAND_FLOOR = Color3.fromRGB(146, 106, 74)
local CAVE_SAND_DARK = Color3.fromRGB(122, 88, 62)
local CAVE_CHASM = Color3.fromRGB(92, 106, 122)
local CAVE_CHASM_DARK = Color3.fromRGB(66, 78, 92)
local CLIFF_ROCK = Color3.fromRGB(112, 114, 120)
local TIMBER_DARK = Color3.fromRGB(84, 52, 34)
local TIMBER_MID = Color3.fromRGB(128, 86, 52)
local TIMBER_LIGHT = Color3.fromRGB(164, 118, 74)
local SIGN_WOOD = Color3.fromRGB(128, 76, 46)
local ROOF_TERRACOTTA = Color3.fromRGB(166, 78, 56)
local ROOF_SLATE = Color3.fromRGB(64, 76, 96)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Merriweather).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	p.CanCollide = if canCollide ~= nil then canCollide else true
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

local function addCaveTutorialSign(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	face: Enum.NormalId,
	text: string
)
	local board = makePart(parent, name, size, cf, SIGN_WOOD, Enum.Material.WoodPlanks, false)
	attachSignLabel(board, face, text, Color3.fromRGB(252, 244, 224))
end

local function attachStationBillboard(adornee: BasePart, title: string, subtitle: string, col: Color3, heightOffset: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "StationTag"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(180, 40)
	bb.StudsOffset = Vector3.new(0, heightOffset, 0)
	bb.MaxDistance = 72
	bb.AlwaysOnTop = false
	bb.Parent = adornee

	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromOffset(180, 22)
	t.BackgroundTransparency = 1
	t.FontFace = SERIF_FONT
	t.TextSize = 15
	t.TextColor3 = col
	t.Text = title
	t.Parent = bb
	local ts = Instance.new("UIStroke")
	ts.Color = Color3.new(0, 0, 0)
	ts.Thickness = 1.6
	ts.Parent = t

	local s = Instance.new("TextLabel")
	s.Position = UDim2.fromOffset(0, 20)
	s.Size = UDim2.fromOffset(180, 16)
	s.BackgroundTransparency = 1
	s.FontFace = SERIF_FONT
	s.TextSize = 11
	s.TextColor3 = Color3.fromRGB(236, 238, 244)
	s.Text = subtitle
	s.Parent = bb
	local ss = Instance.new("UIStroke")
	ss.Color = Color3.new(0, 0, 0)
	ss.Thickness = 1.3
	ss.Parent = s
end

local function addLantern(parent: Instance, pos: Vector3)
	local post = makePart(parent, "LanternPost", Vector3.new(0.45, 5.4, 0.45), CFrame.new(pos + Vector3.new(0, 2.7, 0)), TIMBER_DARK, Enum.Material.Wood)
	local arm = makePart(post, "Arm", Vector3.new(0.32, 0.32, 1.3), CFrame.new(pos + Vector3.new(0, 5.1, 0.5)), TIMBER_DARK, Enum.Material.Wood, false)
	local lamp = makePart(arm, "Lamp", Vector3.new(0.65, 0.8, 0.65), CFrame.new(pos + Vector3.new(0, 4.5, 1.0)), Color3.fromRGB(255, 224, 136), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 210, 128)
	pl.Brightness = 1.05
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = lamp
end

local function addWallTorch(parent: Instance, pos: Vector3, lightRange: number?, brightness: number?)
	local bracket = makePart(parent, "TorchStick", Vector3.new(0.30, 1.8, 0.30), CFrame.new(pos), TIMBER_DARK, Enum.Material.Wood, false)
	local flame = makePart(bracket, "Flame", Vector3.new(0.55, 0.65, 0.55), CFrame.new(pos + Vector3.new(0, 0.95, 0)), Color3.fromRGB(255, 186, 72), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 198, 118)
	pl.Brightness = brightness or 1.15
	pl.Range = lightRange or 28
	pl.Shadows = false
	pl.Parent = flame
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

local function buildStoneWallSegment(parent: Instance, name: string, center: Vector3, size: Vector3, merlonAxis: "X" | "Z")
	local wall = makePart(parent, name, size, CFrame.new(center), WALL_STONE, Enum.Material.Cobblestone)
	wall:SetAttribute("NoParkour", false)
	local topY = center.Y + size.Y * 0.5
	if merlonAxis == "X" then
		local x = center.X - size.X * 0.5 + 2
		while x <= center.X + size.X * 0.5 - 2 do
			makePart(parent, "Merlon", Vector3.new(2.6, 1.6, size.Z + 0.3), CFrame.new(x, topY + 0.8, center.Z), COBBLE_DARK, Enum.Material.Slate)
			x += 6.0
		end
	else
		local z = center.Z - size.Z * 0.5 + 2
		while z <= center.Z + size.Z * 0.5 - 2 do
			makePart(parent, "Merlon", Vector3.new(size.X + 0.3, 1.6, 2.6), CFrame.new(center.X, topY + 0.8, z), COBBLE_DARK, Enum.Material.Slate)
			z += 6.0
		end
	end
end

-- ============================================================================
-- ELEVATED 6-ROOM ECHOING GROTTO STARTER CAVE (Y = 20..29 -> exits onto Y = 14 Overlook!)
-- ============================================================================
local function buildMultiRoomStarterCave(worldRoot: Folder)
	local caveFolder = Instance.new("Folder")
	caveFolder.Name = "02_Cave"
	caveFolder.Parent = worldRoot

	local cave = Instance.new("Model")
	cave.Name = "EchoingGrottoCave"
	cave.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Vertical offset (+10 studs vs flat map) so the cave sits high inside the Western Cliff Massif!
	local YO = 10.0
	local function box(name: string, x1: number, x2: number, y1: number, y2: number, z1: number, z2: number, col: Color3, mat: Enum.Material, collide: boolean?): Part
		local size = Vector3.new(math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1))
		local center = Vector3.new((x1 + x2) * 0.5, (y1 + y2) * 0.5 + YO, (z1 + z2) * 0.5)
		return makePart(cave, name, size, CFrame.new(center), col, mat, collide)
	end

	-- Room 1: Cozy Awakening Alcove (floor Y = 20)
	box("R1_Floor", -350, -326, 6, 10, -42, -22, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R1_Ceiling", -350, -326, 22, 26, -42, -22, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R1_WallWest", -350, -348, 10, 22, -42, -22, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_WallNorth", -350, -326, 10, 22, -42, -40, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_WallSouth", -350, -326, 10, 22, -24, -22, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_DoorN", -328, -326, 10, 22, -42, -36, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_DoorS", -328, -326, 10, 22, -28, -22, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_DoorTop", -328, -326, 20, 22, -36, -28, CAVE_SAND, Enum.Material.Sandstone)

	makePart(cave, "R1_TableTop", Vector3.new(4.6, 0.4, 2.8), CFrame.new(-342, 12.6 + YO, -34), TIMBER_DARK, Enum.Material.Wood)
	for _, tx in { -344, -340 } do
		for _, tz in { -35.1, -32.9 } do
			makePart(cave, "R1_TableLeg", Vector3.new(0.4, 2.4, 0.4), CFrame.new(tx, 11.2 + YO, tz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(cave, "R1_Bowl", Vector3.new(1.1, 0.45, 1.1), CFrame.new(-341.2, 13.0 + YO, -34.2), Color3.fromRGB(218, 208, 194), Enum.Material.SmoothPlastic, false)
	makePart(cave, "R1_Cup", Vector3.new(0.55, 0.65, 0.55), CFrame.new(-343.0, 13.1 + YO, -33.7), Color3.fromRGB(142, 92, 54), Enum.Material.Wood, false)
	makePart(cave, "R1_ChairSeat", Vector3.new(1.8, 0.35, 1.8), CFrame.new(-342, 11.5 + YO, -31.2), TIMBER_MID, Enum.Material.Wood)
	makePart(cave, "R1_ChairBack", Vector3.new(1.8, 2.2, 0.35), CFrame.new(-342, 12.6 + YO, -30.4), TIMBER_MID, Enum.Material.Wood)
	for _, cx in { -342.7, -341.3 } do
		for _, cz in { -31.9, -30.5 } do
			makePart(cave, "R1_ChairLeg", Vector3.new(0.28, 1.4, 0.28), CFrame.new(cx, 10.7 + YO, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addWallTorch(cave, Vector3.new(-338, 15.2 + YO, -39.5), 32, 1.25)

	-- Room 2A: Sprint Sign Hall
	box("R2A_Floor", -328, -304, 6, 10, -39, -25, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2A_Ceiling", -328, -304, 22, 26, -39, -25, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2A_WallN", -328, -304, 10, 22, -39, -37, CAVE_SAND, Enum.Material.Sandstone)
	box("R2A_WallE", -306, -304, 10, 22, -39, -25, CAVE_SAND, Enum.Material.Sandstone)
	box("R2A_WallS", -328, -316, 10, 22, -27, -25, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_Sprint", Vector3.new(0.35, 3.6, 6.8), CFrame.new(-306.2, 15.2 + YO, -32), Enum.NormalId.Left, "Press 'CTRL' to\ntoggle sprinting.")
	addWallTorch(cave, Vector3.new(-306.8, 15.4 + YO, -36.0), 28, 1.15)

	-- Room 2B: Roll Sign Hall
	box("R2B_Floor", -318, -304, 6, 10, -27, -4, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2B_Ceiling", -318, -304, 22, 26, -27, -4, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2B_WallW", -318, -316, 10, 22, -27, -4, CAVE_SAND, Enum.Material.Sandstone)
	box("R2B_WallE", -306, -304, 10, 22, -27, -16, CAVE_SAND, Enum.Material.Sandstone)
	box("R2B_WallS", -318, -304, 10, 22, -6, -4, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_Roll", Vector3.new(6.8, 3.6, 0.35), CFrame.new(-311, 15.2 + YO, -6.2), Enum.NormalId.Front, "Press 'Q' to roll\nforward and go a\nlittle faster.")
	makePart(cave, "R2B_Crate", Vector3.new(2.2, 2.2, 2.2), CFrame.new(-314.4, 11.1 + YO, -7.8), TIMBER_MID, Enum.Material.WoodPlanks)
	addWallTorch(cave, Vector3.new(-307.2, 15.2 + YO, -6.8), 28, 1.15)

	-- Room 2C + 2D: Long Sprint Hall + Low Roll-Under Gap
	box("R2C_Floor", -306, -274, 6, 10, -18, -4, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2C_Ceiling", -306, -274, 22, 26, -18, -4, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2C_WallN", -306, -274, 10, 22, -18, -16, CAVE_SAND, Enum.Material.Sandstone)
	box("R2C_WallE", -276, -274, 10, 22, -18, 6, CAVE_SAND, Enum.Material.Sandstone)
	box("R2C_WallS", -306, -286, 10, 22, -6, -4, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_SprintFree", Vector3.new(0.35, 3.6, 6.8), CFrame.new(-276.2, 15.2 + YO, -11), Enum.NormalId.Left, "You'll want to be\nsprinting all the\ntime. It's free!")
	addWallTorch(cave, Vector3.new(-292, 15.2 + YO, -15.5), 28, 1.1)

	box("R2D_Floor", -288, -274, 6, 10, -6, 6, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2D_Ceiling", -288, -274, 22, 26, -6, 6, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2D_WallW", -288, -286, 10, 22, -6, 6, CAVE_SAND, Enum.Material.Sandstone)
	local lowBeam = box("R2D_LowBeam", -286, -276, 15.35, 22, -3.5, 1.5, CAVE_SAND_DARK, Enum.Material.Sandstone)
	lowBeam:SetAttribute("NoParkour", true)
	addCaveTutorialSign(cave, "Sign_RollGap", Vector3.new(6.0, 2.6, 0.35), CFrame.new(-281, 17.5 + YO, -3.7), Enum.NormalId.Front, "Press 'Q' to roll\nunder this gap.")
	addWallTorch(cave, Vector3.new(-285.5, 14.2 + YO, -4.2), 26, 1.1)

	-- Room 3: Cool Blue-Grey Stone Chasm Air-Dive Chamber
	box("R3_Ceiling", -300, -262, 28, 32, 4, 42, CAVE_CHASM_DARK, Enum.Material.Rock)
	box("R3_WallW", -300, -298, 0, 28, 4, 42, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallS", -300, -262, 0, 28, 40, 42, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallN_W", -300, -286, 10, 28, 4, 6, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallN_E", -276, -262, 10, 28, 4, 6, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallN_Top", -286, -276, 22, 28, 4, 6, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallE_N", -264, -262, 0, 28, 4, 30, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallE_S", -264, -262, 0, 28, 38, 42, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallE_Top", -264, -262, 21, 28, 30, 38, CAVE_CHASM, Enum.Material.Rock)
	box("R3_LedgeNorth", -298, -264, 0, 10, 4, 15, CAVE_CHASM, Enum.Material.Slate)
	box("R3_JumpBlock", -284, -278, 10, 11.2, 12.2, 15.0, CAVE_CHASM_DARK, Enum.Material.Rock)
	box("R3_PitFloor", -298, -264, -2, 2, 15, 29, CAVE_CHASM_DARK, Enum.Material.Rock)
	makeWedge(cave, "R3_RecoveryRamp", Vector3.new(6.0, 8.0, 13.5), CFrame.new(-294.5, 6.0 + YO, 21.75), CAVE_CHASM, Enum.Material.Slate)
	box("R3_LedgeSouth", -298, -264, 0, 10, 29, 40, CAVE_CHASM, Enum.Material.Slate)
	addCaveTutorialSign(cave, "Sign_DiveGap", Vector3.new(0.35, 3.6, 6.8), CFrame.new(-264.3, 15.2 + YO, 11.4), Enum.NormalId.Left, "Press 'Q' in\nmid-air to dive\nacross the gap.")
	addWallTorch(cave, Vector3.new(-274, 14.5 + YO, 14.2), 34, 1.25)
	addWallTorch(cave, Vector3.new(-274, 14.5 + YO, 30.0), 34, 1.25)
	local chasmLight = makePart(cave, "ChasmLight", Vector3.new(6, 0.6, 6), CFrame.new(-281, 27.6 + YO, 22), Color3.fromRGB(168, 214, 246), Enum.Material.Neon, false)
	local cpl = Instance.new("PointLight")
	cpl.Color = Color3.fromRGB(168, 214, 246)
	cpl.Brightness = 1.35
	cpl.Range = 40
	cpl.Shadows = false
	cpl.Parent = chasmLight

	-- Room 4: Ledge Wall-Climb Chamber
	box("R4_LowFloor", -264, -248, 6, 10, 28, 42, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	local climbLedge = box("R4_ClimbLedge", -248, -234, 6, 19, 28, 42, CAVE_SAND, Enum.Material.Sandstone)
	climbLedge:SetAttribute("NoParkour", false)
	box("R4_Ceiling", -264, -232, 31, 35, 26, 42, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R4_WallS", -264, -232, 10, 31, 40, 42, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_WallE", -234, -232, 10, 31, 26, 42, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_WallN_W", -262, -248, 10, 31, 26, 28, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_ConnFloor", -248, -234, 15, 19, 20, 28, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R4_ConnCeil", -248, -234, 31, 35, 20, 28, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R4_ConnWallW", -250, -248, 19, 31, 20, 28, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_ConnWallE", -236, -234, 19, 31, 20, 28, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_Climb", Vector3.new(0.35, 3.6, 6.2), CFrame.new(-248.2, 14.8 + YO, 31.8), Enum.NormalId.Left, "Jump & hold 'W'\nnear a ledge to\nclimb up!")
	addWallTorch(cave, Vector3.new(-248.6, 15.0 + YO, 38.2), 30, 1.15)
	addWallTorch(cave, Vector3.new(-236.5, 24.0 + YO, 24.0), 28, 1.1)

	-- Room 5: Elder-ton's Campfire Chamber (floor Y = 29.0)
	box("R5_Floor", -262, -222, 15, 19, -16, 22, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R5_Ceiling", -262, -222, 33, 37, -16, 22, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R5_WallW", -262, -260, 19, 33, -16, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallN", -262, -222, 19, 33, -16, -14, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallS_W", -262, -248, 19, 33, 20, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallS_E", -236, -222, 19, 33, 20, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallE_N", -224, -222, 19, 33, -16, -2, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallE_S", -224, -222, 19, 33, 8, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallE_Top", -224, -222, 30, 33, -2, 8, CAVE_SAND, Enum.Material.Sandstone)

	for _, corner in {
		CFrame.new(-258, 26 + YO, -12) * CFrame.Angles(0, math.rad(45), 0),
		CFrame.new(-258, 26 + YO, 18) * CFrame.Angles(0, math.rad(-45), 0),
		CFrame.new(-226, 26 + YO, -12) * CFrame.Angles(0, math.rad(-45), 0),
		CFrame.new(-226, 26 + YO, 18) * CFrame.Angles(0, math.rad(45), 0),
	} do
		makePart(cave, "R5_CornerRock", Vector3.new(7.5, 14.2, 4.0), corner, CAVE_SAND_DARK, Enum.Material.Sandstone)
	end
	makePart(cave, "R5_Crate1", Vector3.new(2.8, 2.8, 2.8), CFrame.new(-254, 20.4 + YO, -7), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(cave, "R5_Crate2", Vector3.new(2.6, 2.6, 2.6), CFrame.new(-251, 20.3 + YO, -9.5), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(cave, "R5_Crate3", Vector3.new(2.2, 2.2, 2.2), CFrame.new(-253.6, 22.9 + YO, -7.4) * CFrame.Angles(0, 0.3, 0), TIMBER_MID, Enum.Material.WoodPlanks)

	local firePos = WorldZones.TutorNpc.campfirePos
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		makePart(cave, "FireStone" .. tostring(i), Vector3.new(0.85, 0.65, 0.85), CFrame.new(firePos + Vector3.new(math.cos(ang) * 1.65, 0, math.sin(ang) * 1.65)), COBBLE_DARK, Enum.Material.Rock)
	end
	makePart(cave, "FireLogA", Vector3.new(2.8, 0.55, 0.65), CFrame.new(firePos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, math.rad(28), 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(cave, "FireLogB", Vector3.new(2.8, 0.55, 0.65), CFrame.new(firePos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, math.rad(-36), 0), TIMBER_DARK, Enum.Material.Wood)
	local ember = makePart(cave, "CampfireEmber", Vector3.new(1.5, 0.8, 1.5), CFrame.new(firePos + Vector3.new(0, 0.35, 0)), Color3.fromRGB(255, 132, 32), Enum.Material.Neon, false)
	local fireFx = Instance.new("Fire")
	fireFx.Size = 4.6
	fireFx.Heat = 6
	fireFx.Color = Color3.fromRGB(255, 152, 44)
	fireFx.SecondaryColor = Color3.fromRGB(255, 224, 96)
	fireFx.Parent = ember
	local fireLight = Instance.new("PointLight")
	fireLight.Color = Color3.fromRGB(255, 178, 86)
	fireLight.Brightness = 1.85
	fireLight.Range = 36
	fireLight.Shadows = false
	fireLight.Parent = ember

	addWallTorch(cave, Vector3.new(-225.2, 24.5 + YO, -4.5), 28, 1.0)
	addWallTorch(cave, Vector3.new(-225.2, 24.5 + YO, 10.5), 28, 1.0)

	local barrier = makePart(cave, "CaveExitBarrier", Vector3.new(1.0, 11.0, 10.0), CFrame.new(-223.2, 24.5 + YO, 3.0), Color3.fromRGB(224, 42, 42), Enum.Material.ForceField, true)
	barrier.Transparency = 0.52
	attachSignLabel(barrier, Enum.NormalId.Left, "Speak with\nElder-ton first!", Color3.fromRGB(255, 232, 224))

	-- Room 6: Descending Stone Exit Tunnel sloping smoothly from (-224, Y=29.0) down to (-194, Y=14.0)!
	local runLen = 30.0
	local dropH = 15.0
	local slopeLen = math.sqrt(runLen * runLen + dropH * dropH)
	local slopeAng = math.atan2(dropH, runLen)
	local rampMidX = -209.0
	local rampMidY = (29.0 + 14.0) * 0.5 - 0.5

	makePart(cave, "R6_ExitRamp", Vector3.new(slopeLen + 1.5, 1.2, 12.0), CFrame.new(rampMidX, rampMidY, 3.0) * CFrame.Angles(0, 0, -slopeAng), CAVE_CHASM_DARK, Enum.Material.Slate, true)
	for step = 1, 14 do
		local t = step / 15
		local sx = -224 + runLen * t
		local sy = 29.0 - dropH * t
		makePart(cave, "R6_Step" .. tostring(step), Vector3.new(2.2, 0.35, 11.4), CFrame.new(sx, sy - 0.1, 3.0), COBBLE_MAIN, Enum.Material.Cobblestone, false)
	end
	box("R6_WallN", -224, -193, 2, 34, -5, -3, CAVE_SAND_DARK, Enum.Material.Rock)
	box("R6_WallS", -224, -193, 2, 34, 9, 11, CAVE_SAND_DARK, Enum.Material.Rock)
	makePart(cave, "R6_Ceiling", Vector3.new(slopeLen + 4, 4.0, 16.0), CFrame.new(rampMidX, rampMidY + 12.5, 3.0) * CFrame.Angles(0, 0, -slopeAng), CAVE_SAND_DARK, Enum.Material.Rock, true)
	addWallTorch(cave, Vector3.new(-214, 19.5 + YO, -2.5), 28, 1.15)
	addWallTorch(cave, Vector3.new(-203, 13.5 + YO, 8.5), 28, 1.15)

	-- Towering Western Cliff Massif enclosing the entire 6-room Cave seamlessly (open cave mouth Z=-3..+9, Y=14..26!)
	makePart(cave, "CliffFaceN", Vector3.new(12, 50, 62), CFrame.new(-198, 24, -34), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffFaceS", Vector3.new(12, 50, 56), CFrame.new(-198, 24, 37), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffArchTop", Vector3.new(12, 23, 12), CFrame.new(-198, 37.5, 3), CLIFF_ROCK, Enum.Material.Rock)
	-- Sculpted stepped Pilgrammed rock buttresses & grassy ledges breaking up the Western Cliff silhouette!
	makePart(cave, "CliffButtressS1", Vector3.new(14, 20, 34), CFrame.new(-191, 24, 34), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffButtressS1Grass", Vector3.new(16, 1.8, 36), CFrame.new(-191, 34.4, 34), GRASS_HIGH, Enum.Material.Grass)
	makePart(cave, "CliffButtressS2", Vector3.new(10, 12, 20), CFrame.new(-188, 20, 48), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffButtressS2Grass", Vector3.new(12, 1.6, 22), CFrame.new(-188, 26.4, 48), GRASS_MID, Enum.Material.Grass)
	makePart(cave, "CliffButtressN1", Vector3.new(12, 26, 36), CFrame.new(-192, 27, -42), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffButtressN1Grass", Vector3.new(14, 1.8, 38), CFrame.new(-192, 40.4, -42), GRASS_HIGH, Enum.Material.Grass)
	makePart(cave, "CliffCaveBrow", Vector3.new(8, 4.5, 22), CFrame.new(-192, 29.0, 3), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffCaveBrowGrass", Vector3.new(9.5, 1.5, 23.5), CFrame.new(-192, 31.6, 3), GRASS_HIGH, Enum.Material.Grass)
	-- Multi-tiered grassy mountain cap over the cave massif (stepped blocky Pilgrammed peak!)
	makePart(cave, "CliffGrassMain", Vector3.new(166, 3.0, 128), CFrame.new(-274, 49.5, 0), GRASS_HIGH, Enum.Material.Grass)
	makePart(cave, "CliffPeakTop", Vector3.new(92, 12, 74), CFrame.new(-294, 56.5, -8), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffPeakGrass", Vector3.new(94, 2.0, 76), CFrame.new(-294, 63.0, -8), GRASS_HIGH, Enum.Material.Grass)
	makePart(cave, "CliffOuterN", Vector3.new(164, 50, 6), CFrame.new(-274, 24, -62), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffOuterS", Vector3.new(164, 50, 6), CFrame.new(-274, 24, 62), CLIFF_ROCK, Enum.Material.Rock)
	makePart(cave, "CliffOuterW", Vector3.new(6, 50, 128), CFrame.new(-356, 24, 0), CLIFF_ROCK, Enum.Material.Rock)

	cave.Parent = caveFolder
end

-- ============================================================================
-- 2-TIER VERMEIL-INSPIRED WALLED HAVENBROOK VILLAGE (Lower Y=4.0, Upper Inn Terrace Y=8.0)
-- ============================================================================
local function buildCornerWatchtower(parent: Instance, name: string, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
	makePart(m, "TowerBody", Vector3.new(9.5, 16, 9.5), cf * CFrame.new(0, 8.0, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "TowerTrim", Vector3.new(10.6, 1.4, 10.6), cf * CFrame.new(0, 16.4, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "TowerRoofA", Vector3.new(11.4, 2.2, 11.4), cf * CFrame.new(0, 18.2, 0), ROOF_SLATE, Enum.Material.Slate)
	makePart(m, "TowerRoofB", Vector3.new(7.4, 2.2, 7.4), cf * CFrame.new(0, 20.4, 0), ROOF_SLATE, Enum.Material.Slate)
	makePart(m, "TowerWin", Vector3.new(2.0, 2.8, 9.8), cf * CFrame.new(0, 12.0, 0), Color3.fromRGB(255, 224, 144), Enum.Material.Neon, false)
	m.Parent = parent
end

local function buildVillageInn(parent: Instance): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "HavenbrookInn"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Perched proudly on the Upper Town Terrace (base Y = 8.0!)
	local centerCF = CFrame.new(-42, 8.0, -41) * CFrame.Angles(0, math.rad(180), 0)
	local w, h, d = 30, 12.5, 22

	makePart(m, "Foundation", Vector3.new(w + 1.8, 0.8, d + 1.8), centerCF * CFrame.new(0, 0.4, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "InnWoodFloor", Vector3.new(w - 0.6, 0.25, d - 0.6), centerCF * CFrame.new(0, 0.88, 0), TIMBER_LIGHT, Enum.Material.WoodPlanks)

	local wallY = 0.8 + h * 0.5
	makePart(m, "WallBack", Vector3.new(w, h, 1.0), centerCF * CFrame.new(0, wallY, d * 0.5 - 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallLeft", Vector3.new(1.0, h, d), centerCF * CFrame.new(-w * 0.5 + 0.5, wallY, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallRight", Vector3.new(1.0, h, d), centerCF * CFrame.new(w * 0.5 - 0.5, wallY, 0), TIMBER_MID, Enum.Material.WoodPlanks)

	local doorW = 8.4
	local sideW = (w - doorW) * 0.5
	makePart(m, "WallFrontL", Vector3.new(sideW, h, 1.0), centerCF * CFrame.new(-(w * 0.5 - sideW * 0.5), wallY, -d * 0.5 + 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontR", Vector3.new(sideW, h, 1.0), centerCF * CFrame.new(w * 0.5 - sideW * 0.5, wallY, -d * 0.5 + 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "DoorHeader", Vector3.new(doorW + 0.6, 3.6, 1.1), centerCF * CFrame.new(0, 0.8 + h - 1.8, -d * 0.5 + 0.5), TIMBER_DARK, Enum.Material.Wood)

	-- Decorative 2nd-story horizontal timber beam + overhanging eave + "THE INN" sign
	makePart(m, "SecondFloorTrim", Vector3.new(w + 1.2, 0.8, d + 1.2), centerCF * CFrame.new(0, 8.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	local sign = makePart(m, "InnSign", Vector3.new(9.6, 2.2, 0.4), centerCF * CFrame.new(0, 0.8 + h - 1.2, -d * 0.5 - 0.25), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Front, "THE INN", Color3.fromRGB(255, 232, 168))

	for _, cx in { -w * 0.5 + 0.3, w * 0.5 - 0.3 } do
		for _, cz in { -d * 0.5 + 0.3, d * 0.5 - 0.3 } do
			makePart(m, "Beam", Vector3.new(0.95, h + 0.4, 0.95), centerCF * CFrame.new(cx, wallY, cz), TIMBER_DARK, Enum.Material.Wood)
		end
		local win = makePart(m, "Window", Vector3.new(0.3, 3.2, 4.0), centerCF * CFrame.new(cx, wallY + 0.5, 0), Color3.fromRGB(255, 224, 146), Enum.Material.Neon, false)
		win.Transparency = 0.14
	end

	-- Pitched terracotta gabled roof + solid triangular front/back gable ends
	local roofTopY = 0.8 + h
	makeWedge(m, "RoofL", Vector3.new(d + 2.8, 5.4, w * 0.5 + 1.6), centerCF * CFrame.new(-w * 0.25 - 0.3, roofTopY + 2.6, 0) * CFrame.Angles(0, math.rad(90), 0), ROOF_TERRACOTTA, Enum.Material.Slate)
	makeWedge(m, "RoofR", Vector3.new(d + 2.8, 5.4, w * 0.5 + 1.6), centerCF * CFrame.new(w * 0.25 + 0.3, roofTopY + 2.6, 0) * CFrame.Angles(0, math.rad(-90), 0), ROOF_TERRACOTTA, Enum.Material.Slate)
	for _, gz in { -d * 0.5 + 0.5, d * 0.5 - 0.5 } do
		makeWedge(m, "GableL", Vector3.new(1.0, 5.1, w * 0.5), centerCF * CFrame.new(-w * 0.25, roofTopY + 2.45, gz) * CFrame.Angles(0, math.rad(90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
		makeWedge(m, "GableR", Vector3.new(1.0, 5.1, w * 0.5), centerCF * CFrame.new(w * 0.25, roofTopY + 2.45, gz) * CFrame.Angles(0, math.rad(-90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	end
	makePart(m, "RoofRidge", Vector3.new(0.85, 0.85, d + 3.0), centerCF * CFrame.new(0, roofTopY + 5.3, 0), TIMBER_DARK, Enum.Material.Wood)

	-- Stone chimney on back-left corner
	makePart(m, "InnChimney", Vector3.new(3.2, 18.5, 3.2), centerCF * CFrame.new(-w * 0.5 - 0.6, 9.5, 4.5), COBBLE_DARK, Enum.Material.Cobblestone)

	local ceilLamp = makePart(m, "InnLamp", Vector3.new(1.2, 1.0, 1.2), centerCF * CFrame.new(0, roofTopY - 1.4, 0), Color3.fromRGB(255, 226, 152), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 214, 140)
	pl.Brightness = 1.6
	pl.Range = 30
	pl.Shadows = false
	pl.Parent = ceilLamp

	local function makeBed(name: string, pos: Vector3, withPrompt: boolean, bedDisplayName: string): ProximityPrompt?
		local cf = CFrame.new(pos.X, 8.95, pos.Z)
		makePart(m, name .. "_Frame", Vector3.new(4.2, 1.0, 7.0), cf * CFrame.new(0, 0.5, 0), TIMBER_DARK, Enum.Material.Wood)
		makePart(m, name .. "_Headboard", Vector3.new(4.4, 2.5, 0.45), cf * CFrame.new(0, 1.5, -3.3), TIMBER_MID, Enum.Material.Wood)
		makePart(m, name .. "_Mattress", Vector3.new(3.8, 0.75, 6.2), cf * CFrame.new(0, 1.25, 0.1), Color3.fromRGB(240, 236, 228), Enum.Material.Fabric)
		local blanket = makePart(m, name .. "_Blanket", Vector3.new(3.9, 0.82, 4.2), cf * CFrame.new(0, 1.32, 1.1), Color3.fromRGB(178, 48, 48), Enum.Material.Fabric)
		makePart(m, name .. "_Pillow", Vector3.new(2.8, 0.55, 1.4), cf * CFrame.new(0, 1.85, -2.0), Color3.fromRGB(248, 248, 252), Enum.Material.Fabric)
		if withPrompt then
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "BedPrompt"
			pr.ActionText = "Set Spawn"
			pr.ObjectText = bedDisplayName
			pr.KeyboardKeyCode = Enum.KeyCode.E
			pr.GamepadKeyCode = Enum.KeyCode.ButtonY
			pr.HoldDuration = 0
			pr.MaxActivationDistance = 12
			pr.RequiresLineOfSight = false
			pr.Parent = blanket
			return pr
		end
		return nil
	end

	local bedDef = WorldZones.Beds.havenbrook_inn_bed
	local primaryPrompt = makeBed("PrimaryBed", bedDef.interactPos, true, bedDef.displayName)
	makeBed("GuestBedA", Vector3.new(-34, 8.95, -45), false, "")
	makeBed("GuestBedB", Vector3.new(-52, 8.95, -45), false, "")

	m.Parent = parent
	return primaryPrompt :: ProximityPrompt
end

local function buildCabinetStation(parent: Instance): ProximityPrompt
	local spec = WorldZones.Stations.Cabinet
	local m = Instance.new("Model")
	m.Name = "HavenbrookCabinet"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Sits cleanly on Upper Terrace (Y = 8.0) under a cozy timber roof awning!
	local cf = CFrame.new(spec.position.X, 8.0, spec.position.Z)
	makePart(m, "Base", Vector3.new(5.8, 0.5, 3.2), cf * CFrame.new(0, 0.25, 0), TIMBER_DARK, Enum.Material.Wood)
	local body = makePart(m, "Body", Vector3.new(5.0, 6.8, 2.4), cf * CFrame.new(0, 3.9, 0), Color3.fromRGB(72, 46, 30), Enum.Material.WoodPlanks)
	makePart(m, "Crown", Vector3.new(5.6, 0.65, 2.9), cf * CFrame.new(0, 7.55, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "DoorL", Vector3.new(2.1, 5.6, 0.2), cf * CFrame.new(-1.15, 3.9, 1.25), TIMBER_MID, Enum.Material.Wood, false)
	makePart(m, "DoorR", Vector3.new(2.1, 5.6, 0.2), cf * CFrame.new(1.15, 3.9, 1.25), TIMBER_MID, Enum.Material.Wood, false)
	makePart(m, "HandleL", Vector3.new(0.24, 0.7, 0.28), cf * CFrame.new(-0.32, 3.9, 1.42), Color3.fromRGB(236, 198, 92), Enum.Material.Metal, false)
	makePart(m, "HandleR", Vector3.new(0.24, 0.7, 0.28), cf * CFrame.new(0.32, 3.9, 1.42), Color3.fromRGB(236, 198, 92), Enum.Material.Metal, false)
	attachStationBillboard(body, "Cabinet", "Skills & Equipment [E]", Color3.fromRGB(255, 226, 128), 4.8)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CabinetPrompt"
	prompt.ActionText = "Open Cabinet"
	prompt.ObjectText = "Skills & Equipment"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	m.Parent = parent
	return prompt
end

local function buildStationNpc(
	parent: Instance,
	name: string,
	cf: CFrame,
	shirtCol: Color3,
	pantsCol: Color3,
	skinCol: Color3,
	hatCol: Color3
): BasePart
	local torso = makePart(parent, name .. "_Torso", Vector3.new(2.0, 2.0, 1.0), cf, shirtCol, Enum.Material.Fabric, true)
	local head = makePart(parent, name .. "_Head", Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 1.6, 0), skinCol, Enum.Material.SmoothPlastic, true)
	makePart(parent, name .. "_Hat", Vector3.new(1.45, 0.45, 1.45), head.CFrame * CFrame.new(0, 0.65, 0), hatCol, Enum.Material.Fabric, false)
	makePart(parent, name .. "_ArmL", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(-1.5, 0, 0), shirtCol, Enum.Material.Fabric, false)
	makePart(parent, name .. "_ArmR", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(1.5, 0, 0), shirtCol, Enum.Material.Fabric, false)
	makePart(parent, name .. "_LegL", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(-0.5, -2.0, 0), pantsCol, Enum.Material.Fabric, true)
	makePart(parent, name .. "_LegR", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(0.5, -2.0, 0), pantsCol, Enum.Material.Fabric, true)
	for _, ex in { -0.22, 0.22 } do
		makePart(parent, name .. "_Eye", Vector3.new(0.14, 0.16, 0.06), head.CFrame * CFrame.new(ex, 0.10, -0.59), Color3.fromRGB(22, 20, 26), Enum.Material.SmoothPlastic, false)
	end
	return torso
end

local function buildShopStall(parent: Instance): ProximityPrompt
	local spec = WorldZones.Stations.Shop
	local m = Instance.new("Model")
	m.Name = "MiloGearShop"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(spec.position.X, 4.0, spec.position.Z) * CFrame.Angles(0, math.rad(spec.yawDeg or 0), 0)
	makePart(m, "FloorDeck", Vector3.new(15, 0.5, 10), cf * CFrame.new(0, 0.25, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	local counter = makePart(m, "Counter", Vector3.new(12.5, 3.0, 2.2), cf * CFrame.new(0, 2.0, -2.6), TIMBER_DARK, Enum.Material.Wood)
	for _, px in { -6.4, 6.4 } do
		for _, pz in { -4.0, 4.0 } do
			makePart(m, "Post", Vector3.new(0.65, 9.4, 0.65), cf * CFrame.new(px, 5.0, pz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	for i = -2, 2 do
		local col = if (i % 2 == 0) then Color3.fromRGB(178, 56, 52) else Color3.fromRGB(238, 228, 206)
		makePart(m, "Awning" .. tostring(i), Vector3.new(2.8, 0.5, 10.6), cf * CFrame.new(i * 2.8, 9.8, 0) * CFrame.Angles(math.rad(8), 0, 0), col, Enum.Material.Fabric)
	end
	local sign = makePart(m, "ShopSign", Vector3.new(8.8, 1.8, 0.35), cf * CFrame.new(0, 8.4, -4.3), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Front, "GEAR SHOP", Color3.fromRGB(255, 224, 118))

	for px = -3.4, -1.6, 0.9 do
		makePart(m, "DisplayPotion", Vector3.new(0.45, 0.85, 0.45), cf * CFrame.new(px, 3.9, -2.6), Color3.fromRGB(238, 54, 68), Enum.Material.Neon, false)
	end
	makePart(m, "DisplayCopperBlade", Vector3.new(2.8, 0.25, 0.55), cf * CFrame.new(2.6, 3.65, -2.6), Color3.fromRGB(224, 128, 68), Enum.Material.Metal, false)

	local miloTorso = buildStationNpc(
		m,
		"Milo",
		cf * CFrame.new(0, 3.2, 0.4),
		Color3.fromRGB(54, 108, 72),
		Color3.fromRGB(54, 48, 42),
		Color3.fromRGB(236, 202, 168),
		Color3.fromRGB(132, 82, 42)
	)
	attachStationBillboard(miloTorso, "Milo", "Early-Game Shop [E]", Color3.fromRGB(144, 242, 168), 3.6)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Browse Shop"
	prompt.ObjectText = "Milo's Gear Shop"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	m.Parent = parent
	return prompt
end

local function buildBankStation(parent: Instance): ProximityPrompt
	local spec = WorldZones.Stations.Bank
	local m = Instance.new("Model")
	m.Name = "HavenbrookBank"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(spec.position.X, 4.0, spec.position.Z) * CFrame.Angles(0, math.rad(spec.yawDeg or 0), 0)
	makePart(m, "Foundation", Vector3.new(18, 0.8, 12), cf * CFrame.new(0, 0.4, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "WallBack", Vector3.new(17, 10, 1.0), cf * CFrame.new(0, 5.8, 5.2), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "WallL", Vector3.new(1.0, 10, 11), cf * CFrame.new(-8.0, 5.8, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "WallR", Vector3.new(1.0, 10, 11), cf * CFrame.new(8.0, 5.8, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "Roof", Vector3.new(19.6, 1.4, 13.4), cf * CFrame.new(0, 11.4, 0), ROOF_SLATE, Enum.Material.Slate)

	local counter = makePart(m, "BankCounter", Vector3.new(14.8, 3.2, 2.2), cf * CFrame.new(0, 2.4, -3.4), TIMBER_DARK, Enum.Material.Wood)
	for _, bx in { -6.0, -4.6, 4.6, 6.0 } do
		makePart(m, "Bar", Vector3.new(0.24, 6.0, 0.24), cf * CFrame.new(bx, 6.8, -3.4), Color3.fromRGB(48, 52, 62), Enum.Material.Metal, false)
	end
	makePart(m, "VaultGold", Vector3.new(3.2, 2.0, 2.4), cf * CFrame.new(5.2, 1.8, 2.8), Color3.fromRGB(246, 204, 64), Enum.Material.Metal)

	local sign = makePart(m, "BankSign", Vector3.new(9.5, 2.0, 0.35), cf * CFrame.new(0, 9.6, -5.8), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Front, "BANK", Color3.fromRGB(255, 224, 88))

	local tellerTorso = buildStationNpc(
		m,
		"Teller",
		cf * CFrame.new(0, 3.4, -0.6),
		Color3.fromRGB(44, 54, 88),
		Color3.fromRGB(32, 34, 42),
		Color3.fromRGB(238, 212, 184),
		Color3.fromRGB(36, 42, 66)
	)
	attachStationBillboard(tellerTorso, "Teller", "Store Gold Safely [E]", Color3.fromRGB(255, 224, 88), 3.6)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BankPrompt"
	prompt.ActionText = "Access Bank"
	prompt.ObjectText = "Havenbrook Bank"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	m.Parent = parent
	return prompt
end

local function buildForgeShed(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "VillageForgeShed"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(-68, 4.0, -14) * CFrame.Angles(0, math.rad(90), 0)
	makePart(m, "Floor", Vector3.new(13, 0.6, 10), cf * CFrame.new(0, 0.3, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	for _, px in { -5.6, 5.6 } do
		for _, pz in { -4.2, 4.2 } do
			makePart(m, "Post", Vector3.new(0.7, 8.6, 0.7), cf * CFrame.new(px, 4.6, pz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "Roof", Vector3.new(14.5, 1.0, 11.5), cf * CFrame.new(0, 9.2, 0) * CFrame.Angles(math.rad(-8), 0, 0), ROOF_SLATE, Enum.Material.Slate)
	makePart(m, "Furnace", Vector3.new(4.2, 11.5, 3.6), cf * CFrame.new(-3.6, 5.75, 2.2), COBBLE_MAIN, Enum.Material.Cobblestone)
	local hearth = makePart(m, "HearthGlow", Vector3.new(2.2, 1.8, 0.8), cf * CFrame.new(-3.6, 2.2, 0.3), Color3.fromRGB(255, 128, 36), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 148, 56)
	pl.Brightness = 1.4
	pl.Range = 20
	pl.Shadows = false
	pl.Parent = hearth
	-- Iron anvil
	makePart(m, "AnvilBase", Vector3.new(2.2, 1.6, 1.4), cf * CFrame.new(2.4, 1.4, -0.5), Color3.fromRGB(54, 58, 66), Enum.Material.Metal)
	makePart(m, "AnvilTop", Vector3.new(3.2, 0.8, 1.5), cf * CFrame.new(2.4, 2.5, -0.5), Color3.fromRGB(68, 72, 82), Enum.Material.Metal)
	m.Parent = parent
end

local function buildHeroStatue(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "HavenbrookHeroStatue"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(-28, 4.0, 0) * CFrame.Angles(0, math.rad(-90), 0)
	makePart(m, "PedestalBase", Vector3.new(9.6, 1.2, 9.6), cf * CFrame.new(0, 0.6, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "PedestalMid", Vector3.new(7.0, 3.4, 7.0), cf * CFrame.new(0, 2.9, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "PedestalCap", Vector3.new(7.6, 0.7, 7.6), cf * CFrame.new(0, 4.95, 0), COBBLE_MAIN, Enum.Material.Slate)

	local stCol = Color3.fromRGB(162, 166, 172)
	makePart(m, "Legs", Vector3.new(2.8, 3.2, 1.8), cf * CFrame.new(0, 6.9, 0), stCol, Enum.Material.Slate)
	makePart(m, "Torso", Vector3.new(3.2, 3.4, 1.9), cf * CFrame.new(0, 10.2, 0), stCol, Enum.Material.Slate)
	makePart(m, "Head", Vector3.new(2.0, 2.0, 2.0), cf * CFrame.new(0, 12.9, 0), stCol, Enum.Material.Slate)
	makePart(m, "ArmL", Vector3.new(1.3, 3.2, 1.4), cf * CFrame.new(-2.25, 10.1, -0.3) * CFrame.Angles(math.rad(16), 0, 0), stCol, Enum.Material.Slate)
	makePart(m, "ArmR", Vector3.new(1.3, 3.2, 1.4), cf * CFrame.new(2.25, 10.1, -0.3) * CFrame.Angles(math.rad(16), 0, 0), stCol, Enum.Material.Slate)
	makePart(m, "StatueBlade", Vector3.new(0.65, 6.8, 0.32), cf * CFrame.new(0, 8.6, -1.6), Color3.fromRGB(190, 194, 200), Enum.Material.Slate)
	makePart(m, "StatueGuard", Vector3.new(2.4, 0.45, 0.55), cf * CFrame.new(0, 11.4, -1.6), COBBLE_DARK, Enum.Material.Slate)
	m.Parent = parent
end

local function buildMirrorModel(parent: Instance, def: WorldZones.MirrorDef, groundY: number): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "MirrorShrine_" .. def.id
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(def.interactPos.X, groundY, def.interactPos.Z) * CFrame.Angles(0, math.rad(if def.unlockedByDefault then -35 else -145), 0)
	makePart(m, "Plinth", Vector3.new(7.4, 0.9, 7.4), cf * CFrame.new(0, 0.45, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "Step", Vector3.new(5.4, 0.6, 5.4), cf * CFrame.new(0, 1.2, 0), COBBLE_DARK, Enum.Material.Slate)
	makePart(m, "FrameL", Vector3.new(0.65, 6.2, 0.7), cf * CFrame.new(-2.1, 4.5, 0), Color3.fromRGB(54, 58, 70), Enum.Material.Metal)
	makePart(m, "FrameR", Vector3.new(0.65, 6.2, 0.7), cf * CFrame.new(2.1, 4.5, 0), Color3.fromRGB(54, 58, 70), Enum.Material.Metal)
	makePart(m, "FrameTop", Vector3.new(5.2, 0.85, 0.8), cf * CFrame.new(0, 7.6, 0), Color3.fromRGB(72, 82, 102), Enum.Material.Metal)
	local glass = makePart(m, "MirrorGlass", Vector3.new(3.6, 5.8, 0.3), cf * CFrame.new(0, 4.5, 0), Color3.fromRGB(132, 226, 255), Enum.Material.Neon, false)
	glass.Transparency = 0.24

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(142, 228, 255)
	pl.Brightness = 1.45
	pl.Range = 20
	pl.Shadows = false
	pl.Parent = glass

	attachStationBillboard(glass, "Mirror: " .. def.displayName, "Fast Travel [E]", Color3.fromRGB(178, 240, 255), 4.4)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MirrorPrompt"
	prompt.ActionText = "Use Mirror"
	prompt.ObjectText = def.displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = glass

	m.Parent = parent
	return prompt
end

local function buildTerraceStairs(parent: Instance, name: string, centerX: number)
	-- Smooth invisible walk-ramp + crisp cobblestone steps climbing from Y=4.0 (Z=-16) up to Y=8.0 (Z=-24)
	makeWedge(parent, name .. "_Ramp", Vector3.new(11.0, 4.0, 8.4), CFrame.new(centerX, 6.0, -20.0) * CFrame.Angles(0, math.rad(180), 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	for s = 1, 5 do
		local t = s / 6
		makePart(parent, name .. "_Step" .. tostring(s), Vector3.new(11.4, 0.4, 1.5), CFrame.new(centerX, 4.0 + 4.0 * t, -16.0 - 8.0 * t), COBBLE_DARK, Enum.Material.Slate, false)
	end
	for _, side in { -5.8, 5.8 } do
		makePart(parent, name .. "_Rail", Vector3.new(0.8, 4.8, 8.8), CFrame.new(centerX + side, 6.8, -20.0), COBBLE_DARK, Enum.Material.Cobblestone)
	end
end

local function relocateMovementTestCourse()
	local course = workspace:FindFirstChild("MovementTestCourse")
	if not course then
		return
	end
	if course:GetAttribute("RelocatedForHavenbrook") == true then
		return
	end
	course:SetAttribute("RelocatedForHavenbrook", true)
	for _, d in course:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + Vector3.new(-220, -140, -260)
		end
	end
end

function StarterWorldBuilder.BuildAndBind()
	pcall(function()
		workspace.StreamingEnabled = true
		workspace.StreamingMinRadius = 64
		workspace.StreamingTargetRadius = 1024
		workspace.ModelStreamingBehavior = Enum.ModelStreamingBehavior.Improved
		workspace.StreamOutBehavior = Enum.StreamOutBehavior.Opportunistic
	end)

	relocateMovementTestCourse()

	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Position = Vector3.new(0, -20, 0)
		baseplate.Color = Color3.fromRGB(48, 124, 174)
		baseplate.Material = Enum.Material.SmoothPlastic
	end

	local sp = workspace:FindFirstChild("SpawnLocation")
	if sp and sp:IsA("SpawnLocation") then
		sp.Position = WorldZones.CaveSpawnCFrame.Position - Vector3.new(0, 3.1, 0)
		sp.Size = Vector3.new(8, 1, 8)
		sp.Transparency = 1
		sp.CanCollide = false
		for _, ch in sp:GetChildren() do
			if ch:IsA("Decal") then
				ch:Destroy()
			end
		end
	end

	local old = workspace:FindFirstChild("HavenbrookWorld")
	if old then
		old:Destroy()
	end

	local worldRoot = Instance.new("Folder")
	worldRoot.Name = "HavenbrookWorld"
	worldRoot.Parent = workspace -- Parent early so PrairieTerrainBuilder raycasts work immediately!

	-- 1. Vast Multi-Elevation Prairie, Hills, Windmill, Watchtower, King's Den Gate, Waterfall & Coastal Pier
	PrairieTerrainBuilder.Build(worldRoot)

	-- 2. Elevated 6-Room Echoing Grotto Starter Cave inside the Western Cliff Massif
	buildMultiRoomStarterCave(worldRoot)

	-- 3. 2-Tier Vermeil-Inspired Walled Havenbrook Village (Lower Square Y=4.0, Upper Terrace Y=8.0)
	local villageFolder = Instance.new("Folder")
	villageFolder.Name = "03_Village"
	villageFolder.Parent = worldRoot

	-- Lower Square Roads & Plaza Cobblestones (Y = 4.0)
	makePart(villageFolder, "RoadFromWestGate", Vector3.new(66, 0.22, 14), CFrame.new(-60, 4.05, 0), DIRT_PATH, Enum.Material.Ground, false)
	makePart(villageFolder, "PlazaCobble", Vector3.new(48, 0.24, 42), CFrame.new(-16, 4.06, 2), COBBLE_MAIN, Enum.Material.Cobblestone, false)
	makePart(villageFolder, "RoadEastToBridge", Vector3.new(30, 0.24, 14), CFrame.new(19, 4.06, 0), COBBLE_MAIN, Enum.Material.Cobblestone, false)
	makePart(villageFolder, "RoadSouthToGate", Vector3.new(14, 0.22, 48), CFrame.new(-19, 4.05, 45), COBBLE_MAIN, Enum.Material.Cobblestone, false)
	makePart(villageFolder, "RoadToShop", Vector3.new(26, 0.22, 14), CFrame.new(-52, 4.05, 18), DIRT_PATH, Enum.Material.Ground, false)
	makePart(villageFolder, "DummyYardPad", Vector3.new(28, 0.22, 20), CFrame.new(4, 4.05, 38), DIRT_PATH, Enum.Material.Ground, false)
	-- Upper Terrace Cobble Promenade (Y = 8.0)
	makePart(villageFolder, "UpperPromenade", Vector3.new(78, 0.22, 16), CFrame.new(-22, 8.05, -29), COBBLE_MAIN, Enum.Material.Cobblestone, false)

	-- 2 Wide Cobblestone Staircases connecting Lower Square (Y=4) <-> Upper Terrace (Y=8)
	buildTerraceStairs(villageFolder, "StairsWest", -48)
	buildTerraceStairs(villageFolder, "StairsEast", -8)

	-- Cobblestone Perimeter Walls + 4 Corner Watchtowers + 3 Arched Village Gates!
	local wallsModel = Instance.new("Model")
	wallsModel.Name = "VillagePerimeterWalls"
	wallsModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- North Wall (sits atop Y = 4..14)
	buildStoneWallSegment(wallsModel, "WallNorth", Vector3.new(-30, 9.5, -67), Vector3.new(126, 11.0, 3.4), "X")
	-- South Walls flanking South Gate (centered at X = -19, opening -27..-11 -> straight unobstructed shot from Plaza to Cove & Pier!)
	buildStoneWallSegment(wallsModel, "WallSouthW", Vector3.new(-60, 8.8, 67), Vector3.new(66, 9.6, 3.4), "X")
	buildStoneWallSegment(wallsModel, "WallSouthE", Vector3.new(11, 8.8, 67), Vector3.new(44, 9.6, 3.4), "X")
	makePart(wallsModel, "SouthGatePillarW", Vector3.new(4.8, 13.5, 4.8), CFrame.new(-28.0, 10.75, 67), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "SouthGatePillarE", Vector3.new(4.8, 13.5, 4.8), CFrame.new(-10.0, 10.75, 67), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "SouthGateBeam", Vector3.new(21.0, 2.6, 4.2), CFrame.new(-19, 15.8, 67), TIMBER_DARK, Enum.Material.Wood)
	local southSign = makePart(wallsModel, "SouthGateSign", Vector3.new(13.0, 2.3, 0.45), CFrame.new(-19, 15.8, 69.5), TIMBER_MID, Enum.Material.Wood, false)
	attachSignLabel(southSign, Enum.NormalId.Back, "HAVENBROOK COVE", Color3.fromRGB(196, 238, 255))

	-- West Walls flanking West Gate (X = -93, opening Z = -8..+8)
	buildStoneWallSegment(wallsModel, "WallWestN", Vector3.new(-93, 8.8, -38), Vector3.new(3.4, 9.6, 60), "Z")
	buildStoneWallSegment(wallsModel, "WallWestS", Vector3.new(-93, 8.8, 38), Vector3.new(3.4, 9.6, 60), "Z")
	makePart(wallsModel, "WestGatePillarN", Vector3.new(5.4, 14.0, 5.4), CFrame.new(-93, 11.0, -9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "WestGatePillarS", Vector3.new(5.4, 14.0, 5.4), CFrame.new(-93, 11.0, 9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "WestGateBeam", Vector3.new(4.4, 2.8, 22.4), CFrame.new(-93, 16.4, 0), TIMBER_DARK, Enum.Material.Wood)
	local westSign = makePart(wallsModel, "WestGateSign", Vector3.new(0.45, 2.5, 12.6), CFrame.new(-95.8, 16.4, 0), TIMBER_MID, Enum.Material.Wood, false)
	attachSignLabel(westSign, Enum.NormalId.Left, "HAVENBROOK VILLAGE", Color3.fromRGB(255, 232, 148))

	-- East Walls flanking East Gate (X = +33, opening Z = -8..+8) -> Havenbrook Bridge & The Prairie!
	buildStoneWallSegment(wallsModel, "WallEastN", Vector3.new(33, 8.8, -38), Vector3.new(3.4, 9.6, 60), "Z")
	buildStoneWallSegment(wallsModel, "WallEastS", Vector3.new(33, 8.8, 38), Vector3.new(3.4, 9.6, 60), "Z")
	makePart(wallsModel, "EastGatePillarN", Vector3.new(5.4, 14.0, 5.4), CFrame.new(33, 11.0, -9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "EastGatePillarS", Vector3.new(5.4, 14.0, 5.4), CFrame.new(33, 11.0, 9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "EastGateBeam", Vector3.new(4.4, 2.8, 22.4), CFrame.new(33, 16.4, 0), TIMBER_DARK, Enum.Material.Wood)
	local eastSign = makePart(wallsModel, "EastGateSign", Vector3.new(0.45, 2.5, 12.6), CFrame.new(30.2, 16.4, 0), TIMBER_MID, Enum.Material.Wood, false)
	attachSignLabel(eastSign, Enum.NormalId.Left, "THE PRAIRIE  ->", Color3.fromRGB(172, 246, 154))

	-- 4 Stone Corner Watchtowers framing Havenbrook's skyline
	buildCornerWatchtower(wallsModel, "TowerNW", Vector3.new(-93, 4.0, -67))
	buildCornerWatchtower(wallsModel, "TowerNE", Vector3.new(33, 4.0, -67))
	buildCornerWatchtower(wallsModel, "TowerSW", Vector3.new(-93, 4.0, 67))
	buildCornerWatchtower(wallsModel, "TowerSE", Vector3.new(33, 4.0, 67))
	wallsModel.Parent = villageFolder

	-- Fenced Training Dummy Yard & Road Fences (Lower Square Y = 4.0)
	buildWoodenFenceRun(villageFolder, Vector3.new(-10, 4.0, 48), Vector3.new(18, 4.0, 48))
	buildWoodenFenceRun(villageFolder, Vector3.new(-10, 4.0, 28), Vector3.new(-10, 4.0, 48))
	buildWoodenFenceRun(villageFolder, Vector3.new(18, 4.0, 28), Vector3.new(18, 4.0, 48))
	buildWoodenFenceRun(villageFolder, Vector3.new(-88, 4.0, -9), Vector3.new(-62, 4.0, -9))
	buildWoodenFenceRun(villageFolder, Vector3.new(-88, 4.0, 9), Vector3.new(-74, 4.0, 9))

	-- Interactive Village Buildings & Landmarks
	local innBedPrompt = buildVillageInn(villageFolder)
	WorldTravelService.BindBedPrompt("havenbrook_inn_bed", innBedPrompt)

	local cabinetPrompt = buildCabinetStation(villageFolder)
	StatEquipmentService.BindCabinetPrompt(cabinetPrompt)

	local shopPrompt = buildShopStall(villageFolder)
	EconomyService.BindShopPrompt(shopPrompt)

	local bankPrompt = buildBankStation(villageFolder)
	EconomyService.BindBankPrompt(bankPrompt)

	buildForgeShed(villageFolder)
	buildHeroStatue(villageFolder)

	-- Warm Village Street Lanterns & Framing Town Trees
	for _, lp in {
		Vector3.new(-10, 4.0, -11),
		Vector3.new(-10, 4.0, 11),
		Vector3.new(22, 4.0, -9),
		Vector3.new(-38, 8.0, -26),
		Vector3.new(-6, 8.0, -26),
		Vector3.new(-74, 4.0, -7),
	} do
		addLantern(villageFolder, lp)
	end
	for _, tc in {
		{ pos = Vector3.new(-78, 8.0, -52), h = 13, v = 1 },
		{ pos = Vector3.new(-80, 4.0, 50), h = 14, v = 2 },
		{ pos = Vector3.new(20, 4.0, 54), h = 13, v = 3 },
		{ pos = Vector3.new(24, 4.0, -54), h = 14, v = 1 },
	} do
		PrairieTerrainBuilder.BuildTree(villageFolder, tc.pos, tc.h, tc.v)
	end

	-- 4. Build Both Fast-Travel Mirrors at their exact elevated terrace heights!
	local plazaMirrorPrompt = buildMirrorModel(villageFolder, WorldZones.Mirrors.havenbrook_plaza_mirror, 8.0)
	WorldTravelService.BindMirrorPrompt("havenbrook_plaza_mirror", plazaMirrorPrompt)

	local prairieMirrorPrompt = buildMirrorModel(worldRoot, WorldZones.Mirrors.bandit_overlook_mirror, 12.0)
	WorldTravelService.BindMirrorPrompt("bandit_overlook_mirror", prairieMirrorPrompt)

	-- 5. Crisp Sunlit Pilgrammed Initial Atmosphere Baseline
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Density = 0.21
		atmo.Haze = 0.36
		atmo.Offset = 0.14
	end
end

return StarterWorldBuilder
