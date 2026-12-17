--!strict
-- Master Starter World Builder (Pilgrammed-style Multi-Elevation Prairie + Vermeil-Inspired Village + 6-Room Cave):
--   - Delegates vast stepped Prairie terrain, hills, Windmill, Ruined Watchtower, King's Den Gate, Waterfall & Pier
--     to PrairieTerrainBuilder (01_Terrain, 04_Landmarks, 05_Nature).
--   - Builds elevated 6-room Echoing Grotto Starter Cave inside Western Cliff Massif (02_Cave, Y=20..29 -> exits at Y=14).
--   - Builds 2-Tier Walled Havenbrook Village (03_Village: Lower Square Y=4.0, Upper Inn Terrace Y=8.0,
--     4 Corner Watchtowers, 3 Arched Gates, 2-Story THE INN + Beds, Cabinet, Hero Statue, Milo's Gear Shop,
--     Havenbrook Bank, Blacksmith Forge Shed, Training Dummy Yard, & 2 Fast-Travel Mirrors).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PrairieTerrainBuilder = require(script.Parent:WaitForChild("PrairieTerrainBuilder"))

local StarterWorldBuilder = {}
-- Auto-rebuild disabled: map is baked permanently in Studio Edit Mode.
-- Runtime Play binds stations, beds, mirrors, Boss Arena hooks & Outpost NPCs directly to Workspace.HavenbrookWorld!
StarterWorldBuilder.AUTO_REBUILD_MAP = false
StarterWorldBuilder.SampleWalkableGround = PrairieTerrainBuilder.SampleWalkableGround

-- Palette harmonized with PrairieTerrainBuilder (earthy low-glare Pilgrammed tones)
local GRASS_HIGH = Color3.fromRGB(86, 130, 66)
local GRASS_MID = Color3.fromRGB(74, 118, 58)
local GRASS_MOSS = Color3.fromRGB(70, 110, 50)
local DIRT_PATH = Color3.fromRGB(122, 92, 64)
local DIRT_DARK = Color3.fromRGB(98, 72, 50)
local COBBLE_MAIN = Color3.fromRGB(124, 126, 130)
local COBBLE_DARK = Color3.fromRGB(82, 86, 94)
local WALL_STONE = Color3.fromRGB(110, 114, 120)
local CAVE_SAND = Color3.fromRGB(74, 56, 42)
local CAVE_SAND_FLOOR = Color3.fromRGB(60, 45, 34)
local CAVE_SAND_DARK = Color3.fromRGB(44, 32, 24)
local CAVE_CHASM = Color3.fromRGB(68, 82, 96)
local CAVE_CHASM_DARK = Color3.fromRGB(48, 58, 70)
local CLIFF_ROCK = Color3.fromRGB(84, 100, 114)
local COLD_SNOW = Color3.fromRGB(204, 218, 226)
local TIMBER_DARK = Color3.fromRGB(66, 46, 32)
local TIMBER_MID = Color3.fromRGB(98, 76, 56)
local TIMBER_LIGHT = Color3.fromRGB(134, 102, 70)
local SIGN_WOOD = Color3.fromRGB(106, 68, 42)
local ROOF_TERRACOTTA = Color3.fromRGB(132, 72, 54)
local ROOF_SLATE = Color3.fromRGB(58, 68, 82)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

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
	local lamp = makePart(arm, "Lamp", Vector3.new(0.62, 0.76, 0.62), CFrame.new(pos + Vector3.new(0, 4.5, 1.0)), Color3.fromRGB(246, 206, 116), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 198, 112)
	pl.Brightness = 0.85
	pl.Range = 20
	pl.Shadows = false
	pl.Parent = lamp
end

local function addWallTorch(parent: Instance, pos: Vector3, lightRange: number?, brightness: number?)
	-- Authentic Dead Man's Grotto wall torch: iron sconce + wooden handle + flickering orange Fire + intimate warm light pool
	local bracket = makePart(parent, "TorchStick", Vector3.new(0.28, 1.9, 0.28), CFrame.new(pos), TIMBER_DARK, Enum.Material.Wood, false)
	makePart(bracket, "TorchCollar", Vector3.new(0.44, 0.28, 0.44), CFrame.new(pos + Vector3.new(0, 0.68, 0)), Color3.fromRGB(48, 50, 56), Enum.Material.Metal, false)
	local flame = makePart(bracket, "Flame", Vector3.new(0.42, 0.46, 0.42), CFrame.new(pos + Vector3.new(0, 1.02, 0)), Color3.fromRGB(255, 146, 40), Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 2.0
	fire.Heat = 3.5
	fire.Color = Color3.fromRGB(255, 122, 20)
	fire.SecondaryColor = Color3.fromRGB(255, 208, 66)
	fire.Parent = flame
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 144, 56)
	pl.Brightness = math.min(1.25, brightness or 1.15)
	pl.Range = math.min(18, lightRange or 16)
	pl.Shadows = true
	pl.Parent = flame
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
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

	-- Vertical offset (+10 studs vs flat map) for Room 5 & 6 compatibility, plus world-Y helper for Rooms 1-4
	local YO = 10.0
	local function box(name: string, x1: number, x2: number, y1: number, y2: number, z1: number, z2: number, col: Color3, mat: Enum.Material, collide: boolean?): Part
		local size = Vector3.new(math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1))
		local center = Vector3.new((x1 + x2) * 0.5, (y1 + y2) * 0.5 + YO, (z1 + z2) * 0.5)
		return makePart(cave, name, size, CFrame.new(center), col, mat, collide)
	end
	local function wbox(name: string, x1: number, x2: number, y1: number, y2: number, z1: number, z2: number, col: Color3, mat: Enum.Material, collide: boolean?): Part
		local size = Vector3.new(math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1))
		local center = Vector3.new((x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5)
		return makePart(cave, name, size, CFrame.new(center), col, mat, collide)
	end

	-- =========================================================================
	-- ROOM 1: Cozy Awakening Alcove (World Floor Y = 24.0, Ceiling Y = 36.0)
	-- =========================================================================
	wbox("R1_Floor", -348, -326, 20, 24, -57, -37, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R1_Ceiling", -348, -326, 36, 40, -57, -37, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R1_WallWest", -348, -346, 24, 36, -57, -37, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R1_WallNorth", -348, -326, 24, 36, -57, -55, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R1_WallSouth", -348, -326, 24, 36, -39, -37, CAVE_SAND, Enum.Material.Sandstone)
	-- Wide 10-stud doorway facing +X (Z = -52 .. -42, Y = 24 .. 34)
	wbox("R1_DoorN", -328, -326, 24, 36, -57, -52, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R1_DoorS", -328, -326, 24, 36, -42, -37, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R1_DoorTop", -328, -326, 34, 36, -52, -42, CAVE_SAND, Enum.Material.Sandstone)

	makePart(cave, "R1_TableTop", Vector3.new(4.6, 0.4, 2.8), CFrame.new(-342, 26.6, -49), TIMBER_DARK, Enum.Material.Wood)
	for _, tx in { -344, -340 } do
		for _, tz in { -50.1, -47.9 } do
			makePart(cave, "R1_TableLeg", Vector3.new(0.4, 2.4, 0.4), CFrame.new(tx, 25.2, tz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(cave, "R1_Bowl", Vector3.new(1.1, 0.45, 1.1), CFrame.new(-341.2, 27.0, -49.2), Color3.fromRGB(218, 208, 194), Enum.Material.SmoothPlastic, false)
	makePart(cave, "R1_Cup", Vector3.new(0.55, 0.65, 0.55), CFrame.new(-343.0, 27.1, -48.7), Color3.fromRGB(142, 92, 54), Enum.Material.Wood, false)
	makePart(cave, "R1_ChairSeat", Vector3.new(1.8, 0.35, 1.8), CFrame.new(-342, 25.5, -46.2), TIMBER_MID, Enum.Material.Wood)
	makePart(cave, "R1_ChairBack", Vector3.new(1.8, 2.2, 0.35), CFrame.new(-342, 26.6, -45.4), TIMBER_MID, Enum.Material.Wood)
	for _, cx in { -342.7, -341.3 } do
		for _, cz in { -46.9, -45.5 } do
			makePart(cave, "R1_ChairLeg", Vector3.new(0.28, 1.4, 0.28), CFrame.new(cx, 24.7, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(cave, "R1_FloorPlankA", Vector3.new(4.2, 0.16, 1.2), CFrame.new(-334, 24.08, -45.5) * CFrame.Angles(0, math.rad(14), 0), TIMBER_DARK, Enum.Material.WoodPlanks, false)
	makePart(cave, "R1_FloorPlankB", Vector3.new(3.6, 0.16, 1.1), CFrame.new(-330.5, 24.08, -50.2) * CFrame.Angles(0, math.rad(-22), 0), TIMBER_MID, Enum.Material.WoodPlanks, false)
	addWallTorch(cave, Vector3.new(-337, 29.4, -54.5), 25, 1.45)

	-- =========================================================================
	-- SEGMENT 2A: East Sprint Hall with Subtle Step-Down (Y = 24.0 -> 22.0)
	-- =========================================================================
	wbox("R2A_FloorUpper", -326, -312, 18, 24.0, -54, -40, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2A_Step1", -313, -310, 22.0, 23.0, -52, -42, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2A_FloorLower", -312, -298, 18, 22.0, -54, -40, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2A_Ceiling", -326, -298, 34, 38, -54, -40, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R2A_WallN", -326, -298, 22, 34, -54, -52, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2A_WallE", -300, -298, 22, 34, -54, -40, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2A_WallS", -326, -310, 22, 34, -42, -40, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_Sprint", Vector3.new(0.35, 3.6, 6.8), CFrame.new(-300.2, 27.2, -47), Enum.NormalId.Left, "Press 'CTRL' to\ntoggle sprinting.")
	addWallTorch(cave, Vector3.new(-300.8, 27.4, -50.8), 26, 1.15)

	-- =========================================================================
	-- SEGMENT 2B: South Undulating Hall (Y = 22.0 -> 23.0 ridge -> 20.5 drop)
	-- =========================================================================
	wbox("R2B_FloorN", -312, -298, 18, 22.0, -40, -30, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2B_StepUp", -310, -300, 22.0, 22.5, -33.5, -32.0, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2B_Ridge", -310, -300, 22.0, 23.0, -32.0, -28.0, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2B_StepDown1", -310, -300, 20.5, 22.2, -28.0, -26.5, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2B_StepDown2", -310, -300, 20.5, 21.3, -26.5, -25.0, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2B_FloorS", -312, -298, 16, 20.5, -30, -18, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2B_Ceiling", -312, -298, 33, 37, -40, -18, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R2B_WallE", -300, -298, 20.5, 34, -40, -18, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2B_WallS", -312, -298, 20.5, 33, -20, -18, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2B_WallW", -312, -310, 20.5, 34, -40, -30, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_Roll", Vector3.new(6.8, 3.6, 0.35), CFrame.new(-305, 25.8, -20.2), Enum.NormalId.Front, "Press 'Q' to roll\nforward and go a\nlittle faster.")
	makePart(cave, "R2B_Crate", Vector3.new(2.2, 2.2, 2.2), CFrame.new(-308.5, 21.6, -21.5), TIMBER_MID, Enum.Material.WoodPlanks)
	addWallTorch(cave, Vector3.new(-301.0, 26.0, -20.8), 26, 1.15)

	-- =========================================================================
	-- SEGMENT 2C: Twisting West Hall (Y = 20.5 -> 19.0)
	-- =========================================================================
	wbox("R2C_FloorE", -326, -310, 16, 20.5, -32, -18, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2C_Step", -328, -325, 19.0, 19.75, -30, -20, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2C_FloorW", -342, -326, 15, 19.0, -32, -18, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2C_Ceiling", -342, -310, 32, 36, -32, -18, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R2C_WallN", -342, -310, 19, 32, -32, -30, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2C_WallW", -342, -340, 19, 32, -32, -18, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2C_WallS", -330, -310, 19, 32, -20, -18, CAVE_SAND, Enum.Material.Sandstone)
	makePart(cave, "R2C_Plank", Vector3.new(3.8, 0.16, 1.2), CFrame.new(-322, 20.58, -25) * CFrame.Angles(0, math.rad(-18), 0), TIMBER_DARK, Enum.Material.WoodPlanks, false)
	addWallTorch(cave, Vector3.new(-326, 25.2, -29.5), 26, 1.1)

	-- =========================================================================
	-- SEGMENT 2D: S-Bend South + Long East Sprint Hall (Y = 19.0 -> 20.2 -> 19.0)
	-- =========================================================================
	wbox("R2DS_Floor", -342, -328, 15, 19.0, -18, 4, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2DS_StepN", -340, -330, 19.0, 19.6, -12.5, -11.0, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DS_Rise", -340, -330, 19.0, 20.2, -11.0, -6.5, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DS_StepS", -340, -330, 19.0, 19.6, -6.5, -5.0, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DS_Ceiling", -342, -328, 31, 35, -18, 4, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R2DS_WallW", -342, -340, 19, 31, -18, 4, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DS_WallS", -342, -328, 19, 31, 2, 4, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DS_WallE", -330, -328, 19, 31, -18, -7, CAVE_SAND, Enum.Material.Sandstone)
	addWallTorch(cave, Vector3.new(-339.2, 24.4, 1.2), 26, 1.1)

	wbox("R2DE_Floor", -330, -286, 15, 19.0, -9, 4, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2DE_Ceiling", -330, -286, 31, 35, -9, 4, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R2DE_WallN", -330, -286, 19, 31, -9, -7, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DE_WallE", -288, -286, 19, 31, -9, 4, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2DE_WallS", -330, -298, 19, 31, 2, 4, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_SprintFree", Vector3.new(0.35, 3.6, 6.8), CFrame.new(-288.2, 24.2, -2.5), Enum.NormalId.Left, "You'll want to be\nsprinting all the\ntime. It's free!")
	addWallTorch(cave, Vector3.new(-310, 24.4, -6.5), 26, 1.1)
	addWallTorch(cave, Vector3.new(-288.8, 24.4, -6.0), 26, 1.1)

	-- =========================================================================
	-- SEGMENT 2E: Low Roll-Under Gap Tunnel (Y = 19.0 -> 18.5)
	-- =========================================================================
	wbox("R2E_Floor", -300, -286, 14.5, 18.5, 4, 14, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R2E_Ceiling", -300, -286, 31, 35, 4, 14, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R2E_WallW", -300, -298, 18.5, 31, 4, 14, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R2E_WallE", -288, -286, 18.5, 31, 4, 14, CAVE_SAND, Enum.Material.Sandstone)
	local lowBeam = wbox("R2E_LowBeam", -298, -288, 23.85, 31, 5.5, 10.0, CAVE_SAND_DARK, Enum.Material.Sandstone)
	lowBeam:SetAttribute("NoParkour", true)
	addCaveTutorialSign(cave, "Sign_RollGap", Vector3.new(6.0, 2.6, 0.35), CFrame.new(-293, 26.2, 5.3), Enum.NormalId.Front, "Press 'Q' to roll\nunder this gap.")
	addWallTorch(cave, Vector3.new(-297.5, 22.8, 4.8), 24, 1.05)

	-- =========================================================================
	-- ROOM 3: Cool Blue-Slate 30-Stud Air-Dive Chasm (Double Jump falls short!)
	-- North Launch Ledge Z = 12..20, CLEAR AIR GAP Z = 20..50 (30 studs!), South Ledge Z = 50..57.5
	-- =========================================================================
	wbox("R3_Ceiling", -312, -274, 38, 42, 12, 59.5, CAVE_CHASM_DARK, Enum.Material.Rock)
	wbox("R3_WallW", -312, -310, 8, 38, 12, 59.5, CAVE_CHASM, Enum.Material.Rock)
	wbox("R3_WallS", -312, -274, 8, 38, 57.5, 59.5, CAVE_CHASM, Enum.Material.Rock)
	-- North Wall with clean 10-stud doorway from 2E (X = -298..-288, Y = 18.5..31)
	wbox("R3_WallN_W", -312, -298, 18.5, 38, 12, 14, CAVE_CHASM, Enum.Material.Rock)
	wbox("R3_WallN_E", -288, -274, 18.5, 38, 12, 14, CAVE_CHASM, Enum.Material.Rock)
	wbox("R3_WallN_Top", -298, -288, 31, 38, 12, 14, CAVE_CHASM, Enum.Material.Rock)
	-- East Wall with clean South exit doorway into 3B-East (Z = 50..57.5, Y = 18.5..29.5)
	wbox("R3_WallE_N", -276, -274, 8, 38, 12, 50, CAVE_CHASM, Enum.Material.Rock)
	wbox("R3_WallE_Top", -276, -274, 29.5, 38, 50, 59.5, CAVE_CHASM, Enum.Material.Rock)

	wbox("R3_LedgeNorth", -310, -276, 8, 18.5, 12, 20.0, CAVE_CHASM, Enum.Material.Slate)
	local jumpPed = wbox("R3_JumpBlock", -296.5, -289.5, 18.5, 19.7, 17.0, 20.0, CAVE_CHASM_DARK, Enum.Material.Rock)
	jumpPed:SetAttribute("NoParkour", true)
	wbox("R3_PitFloor", -310, -276, 5, 8.0, 20.0, 50.0, CAVE_CHASM_DARK, Enum.Material.Rock)
	-- Decorative sunken slate pillar deep below the gap (adds dramatic chasm depth without aiding jump)
	local spire = wbox("R3_AbyssSpire", -286, -281, 8.0, 12.2, 33, 38, CAVE_CHASM, Enum.Material.Rock)
	spire:SetAttribute("NoParkour", true)
	-- West-wall Recovery Ramp (sloping UP from Pit Z = +44 back to North Launch Ledge Z = +20 so falling players retry!)
	makeWedge(
		cave,
		"R3_RecoveryRamp",
		Vector3.new(6.0, 10.5, 24.0),
		CFrame.new(-307.0, 13.25, 32.0) * CFrame.Angles(0, math.rad(180), 0),
		CAVE_CHASM,
		Enum.Material.Slate
	)
	wbox("R3_LedgeSouth", -310, -276, 8, 18.5, 50.0, 57.5, CAVE_CHASM, Enum.Material.Slate)
	addCaveTutorialSign(cave, "Sign_DiveGap", Vector3.new(0.35, 3.8, 7.2), CFrame.new(-276.4, 23.8, 17.5), Enum.NormalId.Left, "Press 'Q' in\nmid-air to dive\nacross the gap.")
	addWallTorch(cave, Vector3.new(-284, 23.0, 19.2), 38, 1.55)
	addWallTorch(cave, Vector3.new(-302, 23.0, 19.2), 36, 1.45)
	addWallTorch(cave, Vector3.new(-284, 23.0, 50.8), 38, 1.55)
	addWallTorch(cave, Vector3.new(-302, 23.0, 50.8), 36, 1.45)
	local chasmLight = makePart(cave, "ChasmLight", Vector3.new(7, 0.6, 12), CFrame.new(-293, 37.4, 35), Color3.fromRGB(148, 196, 234), Enum.Material.Neon, false)
	chasmLight.Transparency = 0.2
	local cpl = Instance.new("PointLight")
	cpl.Color = Color3.fromRGB(148, 196, 234)
	cpl.Brightness = 1.8
	cpl.Range = 60
	cpl.Shadows = false
	cpl.Parent = chasmLight
	-- Mid-cavern & abyssal cool slate fill lights so North launch pedestal, 30-stud gap, recovery ramp & far South ledge stay crystal clear!
	for idx, lpos in {
		Vector3.new(-293, 24.5, 22.0),
		Vector3.new(-293, 15.0, 35.0),
		Vector3.new(-293, 24.5, 48.0),
	} do
		local node = makePart(cave, "ChasmFillLight" .. tostring(idx), Vector3.new(1, 1, 1), CFrame.new(lpos), Color3.fromRGB(142, 192, 232), Enum.Material.SmoothPlastic, false)
		node.Transparency = 1
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(142, 192, 232)
		pl.Brightness = 1.65
		pl.Range = 46
		pl.Shadows = false
		pl.Parent = node
	end

	-- =========================================================================
	-- SEGMENT 3B: Descending Twisting Hall Into Tall Climb Shaft (Y = 18.5 -> 15.5 -> 12.0)
	-- =========================================================================
	wbox("R3BE_FloorW", -276, -264, 14, 18.5, 48, 59.5, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R3BE_Step", -265, -262, 15.5, 17.0, 50, 57.5, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R3BE_FloorE", -264, -250, 12, 15.5, 48, 59.5, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R3BE_Ceiling", -276, -250, 29.5, 33.5, 48, 59.5, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R3BE_WallN", -276, -262, 15.5, 29.5, 48, 50, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R3BE_WallS", -276, -250, 15.5, 29.5, 57.5, 59.5, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R3BE_WallE", -252, -250, 15.5, 29.5, 48, 59.5, CAVE_SAND, Enum.Material.Sandstone)
	addWallTorch(cave, Vector3.new(-252.8, 21.0, 56.5), 26, 1.15)

	wbox("R3BN_FloorS", -264, -250, 11, 15.5, 44, 50, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R3BN_Step", -262, -252, 12.0, 13.75, 42, 44.5, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R3BN_FloorN", -264, -250, 8, 12.0, 38, 42.5, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R3BN_Ceiling", -264, -250, 29.5, 33.5, 38, 48, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R3BN_WallW", -264, -262, 12, 29.5, 40, 48, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R3BN_WallE", -252, -250, 12, 29.5, 40, 48, CAVE_SAND, Enum.Material.Sandstone)

	-- =========================================================================
	-- ROOM 4: Tall 17-Stud Vertical Wall-Climb Ledge Chamber (Y = 12.0 -> Y = 29.0!)
	-- Double Jump reaches ~14.5 studs max, so players MUST Wall-Climb + Ledge Mantle!
	-- =========================================================================
	wbox("R4_LowFloor", -264, -248, 8, 12.0, 26, 40, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	local climbLedge = wbox("R4_ClimbLedge", -248, -234, 8, 29.0, 26, 40, CAVE_SAND, Enum.Material.Sandstone)
	climbLedge:SetAttribute("NoParkour", false)
	-- Subtle sandstone rim highlighting the high climbable lip at Y = 29.0 (non-collidable so WallClimb flows!)
	wbox("R4_ClimbLipHighlight", -248.18, -247.8, 28.4, 29.0, 28.2, 37.8, CAVE_SAND_FLOOR, Enum.Material.Sandstone, false)
	wbox("R4_Ceiling", -264, -232, 41, 45, 26, 40, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R4_WallW", -264, -262, 12, 41, 26, 40, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R4_WallN_W", -264, -248, 12, 41, 26, 28, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R4_WallS_E", -252, -232, 12, 41, 38, 40, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R4_WallS_Top", -264, -252, 29.5, 41, 38, 40, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R4_WallE", -234, -232, 12, 41, 26, 40, CAVE_SAND, Enum.Material.Sandstone)
	-- Upper Connector Hall at Y = 29.0 seamlessly joining Room 5 (Campfire Chamber doorway X = -248..-236, Z = 20..22)
	wbox("R4_ConnFloor", -248, -234, 25, 29.0, 20, 26, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	wbox("R4_ConnCeil", -248, -234, 41, 45, 20, 26, CAVE_SAND_DARK, Enum.Material.Sandstone)
	wbox("R4_ConnWallW", -250, -248, 29, 41, 20, 26, CAVE_SAND, Enum.Material.Sandstone)
	wbox("R4_ConnWallE", -236, -234, 29, 41, 20, 26, CAVE_SAND, Enum.Material.Sandstone)
	addCaveTutorialSign(cave, "Sign_Climb", Vector3.new(0.35, 3.8, 6.6), CFrame.new(-248.2, 17.5, 32.0), Enum.NormalId.Left, "Press the jump\nbutton & hold 'W'\non a ledge to\nclimb up.")
	addWallTorch(cave, Vector3.new(-261.2, 18.2, 33.0), 30, 1.15)
	addWallTorch(cave, Vector3.new(-248.6, 20.0, 36.8), 32, 1.2)
	addWallTorch(cave, Vector3.new(-248.6, 32.5, 29.2), 28, 1.15)
	addWallTorch(cave, Vector3.new(-236.5, 34.0, 23.0), 28, 1.1)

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

	makePart(cave, "R5_FloorPlankA", Vector3.new(4.8, 0.16, 1.3), CFrame.new(-234.5, 19.08 + YO, 11.2) * CFrame.Angles(0, math.rad(26), 0), TIMBER_DARK, Enum.Material.WoodPlanks, false)
	makePart(cave, "R5_FloorPlankB", Vector3.new(4.2, 0.16, 1.2), CFrame.new(-249.5, 19.08 + YO, 7.8) * CFrame.Angles(0, math.rad(-18), 0), TIMBER_MID, Enum.Material.WoodPlanks, false)
	makePart(cave, "R5_CeilRibA", Vector3.new(38, 2.2, 3.0), CFrame.new(-242, 32.0 + YO, -6), CAVE_SAND_DARK, Enum.Material.Sandstone, false)
	makePart(cave, "R5_CeilRibB", Vector3.new(38, 2.2, 3.0), CFrame.new(-242, 32.0 + YO, 12), CAVE_SAND_DARK, Enum.Material.Sandstone, false)

	local firePos = WorldZones.TutorNpc.campfirePos
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		makePart(cave, "FireStone" .. tostring(i), Vector3.new(0.85, 0.65, 0.85), CFrame.new(firePos + Vector3.new(math.cos(ang) * 1.65, 0, math.sin(ang) * 1.65)), COBBLE_DARK, Enum.Material.Rock)
	end
	makePart(cave, "FireLogA", Vector3.new(2.8, 0.55, 0.65), CFrame.new(firePos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, math.rad(28), 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(cave, "FireLogB", Vector3.new(2.8, 0.55, 0.65), CFrame.new(firePos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, math.rad(-36), 0), TIMBER_DARK, Enum.Material.Wood)
	local ember = makePart(cave, "CampfireEmber", Vector3.new(1.5, 0.8, 1.5), CFrame.new(firePos + Vector3.new(0, 0.35, 0)), Color3.fromRGB(255, 126, 26), Enum.Material.Neon, false)
	local fireFx = Instance.new("Fire")
	fireFx.Size = 4.2
	fireFx.Heat = 5.5
	fireFx.Color = Color3.fromRGB(255, 136, 32)
	fireFx.SecondaryColor = Color3.fromRGB(255, 218, 86)
	fireFx.Parent = ember
	local fireLight = Instance.new("PointLight")
	fireLight.Color = Color3.fromRGB(255, 138, 44)
	fireLight.Brightness = 1.95
	fireLight.Range = 22
	fireLight.Shadows = true
	fireLight.Parent = ember
	CollectionService:AddTag(fireLight, "PilgrammedWarmFlame")

	addWallTorch(cave, Vector3.new(-225.2, 24.5 + YO, -4.5), 16, 1.15)
	addWallTorch(cave, Vector3.new(-225.2, 24.5 + YO, 10.5), 16, 1.15)

	local barrier = makePart(cave, "CaveExitBarrier", Vector3.new(1.0, 11.0, 10.0), CFrame.new(-223.2, 24.5 + YO, 3.0), Color3.fromRGB(224, 42, 42), Enum.Material.ForceField, true)
	barrier.Transparency = 0.52
	attachSignLabel(barrier, Enum.NormalId.Left, "Speak with\nElder-ton first!", Color3.fromRGB(255, 232, 224))

	-- Room 6: High-Cliff Cave Exit Tunnel staying LEVEL at Y = 29.0 and bursting straight out onto the snowy Cold Trail Cliff!
	box("R6_Floor", -224, -193, 15, 19, -5, 11, CAVE_SAND_FLOOR, Enum.Material.Slate)
	box("R6_WallN", -224, -193, 19, 33, -5, -3, CAVE_SAND_DARK, Enum.Material.Slate)
	box("R6_WallS", -224, -193, 19, 33, 9, 11, CAVE_SAND_DARK, Enum.Material.Slate)
	box("R6_Ceiling", -224, -193, 31, 35, -5, 11, CAVE_SAND_DARK, Enum.Material.Slate)
	-- Rugged snowy slate cliff-mouth arch framing the Cold Trail exit overlooking Havenbrook & The Prairie below!
	makePart(cave, "R6_CliffMouthPillarN", Vector3.new(5.5, 17, 5.5), CFrame.new(-194, 37.5, -5.5), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "R6_CliffMouthPillarS", Vector3.new(5.5, 17, 5.5), CFrame.new(-194, 37.5, 11.5), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "R6_CliffMouthBrow", Vector3.new(6.8, 5.2, 22.5), CFrame.new(-193.5, 44.5, 3.0), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "R6_CliffMouthSnow", Vector3.new(7.4, 1.4, 23.2), CFrame.new(-193.5, 47.4, 3.0), COLD_SNOW, Enum.Material.Snow)
	addWallTorch(cave, Vector3.new(-214, 24.5 + YO, -2.5), 22, 1.30)
	addWallTorch(cave, Vector3.new(-202, 24.5 + YO, 8.5), 22, 1.25)

	-- Towering Cold Trail Snowy Cliff Massif seamlessly enclosing Dead Man's Grotto (open mouth Z=-3..+9, Y=29..41!)
	makePart(cave, "CliffFaceN", Vector3.new(12, 50, 62), CFrame.new(-198, 24, -34), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "CliffFaceS", Vector3.new(12, 50, 56), CFrame.new(-198, 24, 37), CLIFF_ROCK, Enum.Material.Slate)
	-- Arch header cleanly ABOVE the Y = 29..41 exit tunnel (never blocks the cave mouth!)
	makePart(cave, "CliffArchTop", Vector3.new(12, 8.0, 12), CFrame.new(-198, 45.0, 3), CLIFF_ROCK, Enum.Material.Slate)
	-- Sculpted stepped Pilgrammed Cold Trail snowy rock buttresses flanking the cave mouth
	makePart(cave, "CliffButtressN1", Vector3.new(12, 26, 36), CFrame.new(-192, 35, -52), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "CliffButtressN1Snow", Vector3.new(14, 1.8, 38), CFrame.new(-192, 48.4, -52), COLD_SNOW, Enum.Material.Snow)
	makePart(cave, "CliffCaveBrow", Vector3.new(8, 4.5, 22), CFrame.new(-192, 45.5, 3), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "CliffCaveBrowSnow", Vector3.new(9.5, 1.5, 23.5), CFrame.new(-192, 48.1, 3), COLD_SNOW, Enum.Material.Snow)
	-- Multi-tiered snowy alpine mountain cap over the Dead Man's Grotto massif
	makePart(cave, "CliffSnowMain", Vector3.new(166, 3.0, 132), CFrame.new(-274, 49.5, 1), COLD_SNOW, Enum.Material.Snow)
	makePart(cave, "CliffPeakTop", Vector3.new(92, 12, 74), CFrame.new(-294, 56.5, -8), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "CliffPeakSnow", Vector3.new(94, 2.0, 76), CFrame.new(-294, 63.0, -8), COLD_SNOW, Enum.Material.Snow)
	makePart(cave, "CliffOuterN", Vector3.new(164, 50, 6), CFrame.new(-274, 24, -62), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "CliffOuterS", Vector3.new(164, 50, 6), CFrame.new(-274, 24, 63.5), CLIFF_ROCK, Enum.Material.Slate)
	makePart(cave, "CliffOuterW", Vector3.new(6, 50, 132), CFrame.new(-356, 24, 1), CLIFF_ROCK, Enum.Material.Slate)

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
	makePart(m, "TowerRoofA", Vector3.new(11.4, 2.0, 11.4), cf * CFrame.new(0, 18.1, 0), ROOF_SLATE, Enum.Material.Slate)
	makePart(m, "TowerRoofMoss", Vector3.new(10.6, 1.2, 10.6), cf * CFrame.new(0, 19.5, 0), GRASS_MOSS, Enum.Material.Grass)
	makePart(m, "TowerRoofCap", Vector3.new(6.8, 1.6, 6.8), cf * CFrame.new(0, 20.8, 0), GRASS_MID, Enum.Material.Grass)
	local win = makePart(m, "TowerWin", Vector3.new(1.8, 2.6, 9.8), cf * CFrame.new(0, 12.0, 0), Color3.fromRGB(238, 198, 118), Enum.Material.Neon, false)
	win.Transparency = 0.22
	m.Parent = parent
end

-- Authentic Vermeil-style mossy-roofed weathered timber cottage (Photos 3 & 9!)
local function buildVermeilCottage(parent: Instance, name: string, pos: Vector3, sizeW: number, sizeD: number, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local wallH = 8.4
	makePart(m, "Foundation", Vector3.new(sizeW + 1.0, 0.9, sizeD + 1.0), cf * CFrame.new(0, 0.45, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "Body", Vector3.new(sizeW, wallH, sizeD), cf * CFrame.new(0, 0.9 + wallH * 0.5, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	for _, cx in { -sizeW * 0.5, sizeW * 0.5 } do
		for _, cz in { -sizeD * 0.5, sizeD * 0.5 } do
			makePart(m, "CornerPost", Vector3.new(0.85, wallH + 0.5, 0.85), cf * CFrame.new(cx, 0.9 + wallH * 0.5, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	-- Heavy dark weathered roof eave + thick stepped mossy grass roof (exact Vermeil silhouette!)
	local eaveY = 0.9 + wallH + 0.45
	makePart(m, "RoofEave", Vector3.new(sizeW + 1.8, 0.9, sizeD + 1.8), cf * CFrame.new(0, eaveY, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "MossRoofBase", Vector3.new(sizeW + 1.4, 1.5, sizeD + 1.4), cf * CFrame.new(0, eaveY + 1.15, 0), GRASS_MOSS, Enum.Material.Grass)
	makePart(m, "MossRoofTop", Vector3.new(sizeW - 1.4, 1.1, sizeD - 1.4), cf * CFrame.new(0, eaveY + 2.35, 0), GRASS_MID, Enum.Material.Grass)
	-- Recessed framed front window & dark timber door trim
	makePart(m, "DoorFrame", Vector3.new(3.2, 5.4, 0.45), cf * CFrame.new(-sizeW * 0.18, 3.6, sizeD * 0.5 + 0.12), TIMBER_DARK, Enum.Material.Wood, false)
	makePart(m, "DoorPlanks", Vector3.new(2.4, 4.9, 0.3), cf * CFrame.new(-sizeW * 0.18, 3.35, sizeD * 0.5 + 0.18), Color3.fromRGB(54, 38, 26), Enum.Material.WoodPlanks, false)
	makePart(m, "WinFrame", Vector3.new(3.2, 2.8, 0.45), cf * CFrame.new(sizeW * 0.22, 5.2, sizeD * 0.5 + 0.12), TIMBER_DARK, Enum.Material.Wood, false)
	local wGlow = makePart(m, "WinGlass", Vector3.new(2.2, 1.9, 0.28), cf * CFrame.new(sizeW * 0.22, 5.2, sizeD * 0.5 + 0.20), Color3.fromRGB(238, 198, 122), Enum.Material.Neon, false)
	wGlow.Transparency = 0.28
	makePart(m, "SideCrate", Vector3.new(2.0, 2.0, 2.0), cf * CFrame.new(sizeW * 0.5 + 1.15, 1.0, sizeD * 0.22), TIMBER_LIGHT, Enum.Material.WoodPlanks)
	m.Parent = parent
end

-- Sculpted multi-block Pilgrammed mossy stone boulder cluster (exact Photo 3 foreground accents!)
local function buildMossyBoulder(parent: Instance, name: string, pos: Vector3, scale: number, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local w = 3.6 * scale
	local h = 2.5 * scale
	local d = 3.0 * scale
	makePart(parent, name .. "_RockA", Vector3.new(w, h, d), cf * CFrame.new(0, h * 0.42, 0) * CFrame.Angles(0, 0, math.rad(4)), COBBLE_DARK, Enum.Material.Rock)
	makePart(parent, name .. "_MossA", Vector3.new(w * 0.90, h * 0.34, d * 0.90), cf * CFrame.new(0, h * 0.86, 0) * CFrame.Angles(0, 0, math.rad(4)), GRASS_MOSS, Enum.Material.Grass)
	-- Overlapping smaller companion boulder for natural stepped silhouette
	local w2 = 2.4 * scale
	local h2 = 1.65 * scale
	local d2 = 2.2 * scale
	local sideCF = cf * CFrame.new(w * 0.48, 0, d * 0.24) * CFrame.Angles(0, math.rad(28), math.rad(-5))
	makePart(parent, name .. "_RockB", Vector3.new(w2, h2, d2), sideCF * CFrame.new(0, h2 * 0.42, 0), WALL_STONE, Enum.Material.Rock)
	makePart(parent, name .. "_MossB", Vector3.new(w2 * 0.88, h2 * 0.36, d2 * 0.88), sideCF * CFrame.new(0, h2 * 0.86, 0), GRASS_MID, Enum.Material.Grass)
end

-- True 2-Story Walkable Pilgrammed Inn (inspired by Photo 12):
--   Floor 1 (Y = 9.0): Spacious lobby, Inn Counter with Captain Bram (Quest Giver), Cabinet, Tavern Table, & Interior Wooden Stairs
--   Floor 2 (Y = 20.4): Bright upstairs loft with protective stair balustrade & 3 Red Beds (Set Spawn!)
local function buildVillageInn(parent: Instance): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "HavenbrookInn"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Unrotated world-aligned CFrame: +Z = South (front door), -Z = North (back wall), -X = West (stairs), +X = East (Cabinet)
	local basePos = Vector3.new(-42, 8.0, -42)
	local cf = CFrame.new(basePos)
	local w, d = 36, 26
	local f1H = 11.4 -- Floor 1 ceiling bottom at +11.6 (10.6 stud headroom above wood floor!)
	local f2H = 10.6 -- Total wall height = 22.0 studs (+0.8 .. +22.8 above Y=8.0)
	local totalH = f1H + f2H
	local wallMidY = 0.8 + totalH * 0.5
	local roofTopY = 0.8 + totalH

	-- Stone foundation & Floor 1 warm wood floor (top Y = 9.0)
	makePart(m, "Foundation", Vector3.new(w + 2.0, 0.8, d + 2.0), cf * CFrame.new(0, 0.4, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "Floor1Wood", Vector3.new(w - 0.8, 0.25, d - 0.8), cf * CFrame.new(0, 0.88, 0), TIMBER_LIGHT, Enum.Material.WoodPlanks)

	-- Exterior Perimeter Walls (Back -Z, West -X, East +X)
	makePart(m, "WallBack", Vector3.new(w, totalH, 1.0), cf * CFrame.new(0, wallMidY, -d * 0.5 + 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallWest", Vector3.new(1.0, totalH, d), cf * CFrame.new(-w * 0.5 + 0.5, wallMidY, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallEast", Vector3.new(1.0, totalH, d), cf * CFrame.new(w * 0.5 - 0.5, wallMidY, 0), TIMBER_MID, Enum.Material.WoodPlanks)

	-- South Front Wall (+Z = -29.0) with wide 9-stud open entrance doorway (height 8.6 studs!)
	local doorW = 9.0
	local doorH = 8.6
	local sideW = (w - doorW) * 0.5
	makePart(m, "WallFrontL", Vector3.new(sideW, totalH, 1.0), cf * CFrame.new(-(w * 0.5 - sideW * 0.5), wallMidY, d * 0.5 - 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontR", Vector3.new(sideW, totalH, 1.0), cf * CFrame.new(w * 0.5 - sideW * 0.5, wallMidY, d * 0.5 - 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	local upperFrontH = totalH - doorH
	makePart(m, "WallFrontAboveDoor", Vector3.new(doorW + 0.4, upperFrontH, 1.0), cf * CFrame.new(0, 0.8 + doorH + upperFrontH * 0.5, d * 0.5 - 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "DoorFrameTop", Vector3.new(doorW + 1.4, 0.9, 1.4), cf * CFrame.new(0, 0.8 + doorH + 0.35, d * 0.5 - 0.5), TIMBER_DARK, Enum.Material.Wood)

	-- Authentic Pilgrammed 2-Story exterior trim beams, stone-framed warm windows & crisp "THE INN" plaque (Photo 12!)
	makePart(m, "StoryDividerBeam", Vector3.new(w + 1.4, 0.95, d + 1.4), cf * CFrame.new(0, 12.0, 0), TIMBER_DARK, Enum.Material.Wood, false)
	makePart(m, "RoofEaveTrim", Vector3.new(w + 1.4, 0.8, d + 1.4), cf * CFrame.new(0, roofTopY, 0), TIMBER_DARK, Enum.Material.Wood, false)
	local sign = makePart(m, "InnSign", Vector3.new(10.8, 2.3, 0.45), cf * CFrame.new(0, 10.6, d * 0.5 + 0.45), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Back, "THE INN", Color3.fromRGB(255, 232, 168))

	for _, cx in { -w * 0.5 + 0.3, w * 0.5 - 0.3 } do
		for _, cz in { -d * 0.5 + 0.3, d * 0.5 - 0.3 } do
			makePart(m, "CornerBeam", Vector3.new(1.05, totalH + 0.4, 1.05), cf * CFrame.new(cx, wallMidY, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	-- Warm glowing front & side windows on BOTH Floor 1 and Floor 2
	for _, wx in { -11.5, 11.5 } do
		for _, wy in { 5.6, 17.2 } do
			makePart(m, "WinFrameF", Vector3.new(4.2, 3.6, 0.55), cf * CFrame.new(wx, wy, d * 0.5 + 0.12), TIMBER_DARK, Enum.Material.Wood, false)
			local glow = makePart(m, "WinGlowF", Vector3.new(3.2, 2.6, 0.35), cf * CFrame.new(wx, wy, d * 0.5 + 0.25), Color3.fromRGB(255, 214, 132), Enum.Material.Neon, false)
			glow.Transparency = 0.12
		end
	end
	for _, sideX in { -w * 0.5 - 0.15, w * 0.5 + 0.15 } do
		for _, wy in { 5.8, 17.2 } do
			local sw = makePart(m, "SideWin", Vector3.new(0.35, 3.0, 4.4), cf * CFrame.new(sideX, wy, 0), Color3.fromRGB(255, 214, 132), Enum.Material.Neon, false)
			sw.Transparency = 0.14
		end
	end

	-- Floor 2 Walkable Wood Deck (top Y = 20.4 -> local +12.4) with open West Stairwell!
	-- East main deck: local X = -10.5 .. +17.5 (w = 28.0, cx = +3.5), full Z = -12.5 .. +12.5 (d = 25.0)
	makePart(m, "Floor2DeckMain", Vector3.new(28.0, 0.8, 25.0), cf * CFrame.new(3.5, 12.0, 0), TIMBER_LIGHT, Enum.Material.WoodPlanks)
	-- West top stair landing: local X = -17.5 .. -10.5 (w = 7.0, cx = -14.0), North Z = -12.5 .. -6.5 (d = 6.0, cz = -9.5)
	makePart(m, "Floor2Landing", Vector3.new(7.0, 0.8, 6.0), cf * CFrame.new(-14.0, 12.0, -9.5), TIMBER_LIGHT, Enum.Material.WoodPlanks)

	-- Smooth Walkable Interior Wooden Staircase (West wall, climbing North from Floor 1 Y=9.0 up to Floor 2 Y=20.4!)
	-- Local X = -14.0 (width 6.4), Z = +10.5 (low Y=1.0) -> Z = -6.5 (high Y=12.4), run = 17.0, rise = 11.4!
	makeWedge(m, "InteriorStairRamp", Vector3.new(6.4, 11.4, 17.0), cf * CFrame.new(-14.0, 6.7, 2.0) * CFrame.Angles(0, math.rad(180), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	for s = 1, 11 do
		local t = s / 12
		makePart(m, "StairTread" .. tostring(s), Vector3.new(6.6, 0.35, 1.4), cf * CFrame.new(-14.0, 1.0 + 11.4 * t, 10.5 - 17.0 * t), TIMBER_DARK, Enum.Material.Wood, false)
	end
	-- Protective wooden balustrade railing guarding the Floor 2 stairwell opening
	makePart(m, "StairRailTop", Vector3.new(0.45, 0.4, 18.8), cf * CFrame.new(-10.5, 15.2, 3.0), TIMBER_DARK, Enum.Material.Wood)
	for rz = -6.0, 11.5, 3.5 do
		makePart(m, "StairBaluster", Vector3.new(0.4, 3.0, 0.4), cf * CFrame.new(-10.5, 13.7, rz), TIMBER_MID, Enum.Material.Wood)
	end
	local stairSign = makePart(m, "StairsSign", Vector3.new(0.3, 1.5, 6.0), cf * CFrame.new(-10.4, 7.2, 9.2), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(stairSign, Enum.NormalId.Right, "2F: BEDS (SPAWN) ->", Color3.fromRGB(255, 228, 146))

	-- Floor 1 Interior Tavern Furnishings: Quest Counter (in front of Captain Bram at -42, 12, -47) + Cozy Table + Lamp
	makePart(m, "QuestCounterTop", Vector3.new(13.0, 0.55, 2.6), cf * CFrame.new(0, 4.15, -2.0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "QuestCounterBase", Vector3.new(12.2, 3.1, 2.0), cf * CFrame.new(0, 2.5, -2.0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "TavernTableTop", Vector3.new(5.4, 0.4, 4.0), cf * CFrame.new(7.5, 3.6, 5.5), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "TavernTableLeg", Vector3.new(1.0, 2.6, 1.0), cf * CFrame.new(7.5, 2.2, 5.5), TIMBER_DARK, Enum.Material.Wood)
	for _, ox in { 4.2, 10.8 } do
		makePart(m, "TavernStool", Vector3.new(1.4, 1.8, 1.4), cf * CFrame.new(ox, 1.9, 5.5), TIMBER_MID, Enum.Material.Wood)
	end
	-- Warm Floor 1 ceiling lantern
	local lamp1 = makePart(m, "InnLamp1F", Vector3.new(1.3, 1.0, 1.3), cf * CFrame.new(1.5, 10.9, 1.5), Color3.fromRGB(255, 224, 146), Enum.Material.Neon, false)
	local pl1 = Instance.new("PointLight")
	pl1.Color = Color3.fromRGB(255, 214, 140)
	pl1.Brightness = 1.65
	pl1.Range = 34
	pl1.Shadows = false
	pl1.Parent = lamp1

	-- Pitched terracotta gabled roof + airtight triangular gable walls + tall cobblestone chimney
	makeWedge(m, "RoofL", Vector3.new(d + 3.0, 6.2, w * 0.5 + 1.8), cf * CFrame.new(-w * 0.25 - 0.3, roofTopY + 3.0, 0) * CFrame.Angles(0, math.rad(90), 0), ROOF_TERRACOTTA, Enum.Material.Slate)
	makeWedge(m, "RoofR", Vector3.new(d + 3.0, 6.2, w * 0.5 + 1.8), cf * CFrame.new(w * 0.25 + 0.3, roofTopY + 3.0, 0) * CFrame.Angles(0, math.rad(-90), 0), ROOF_TERRACOTTA, Enum.Material.Slate)
	for _, gz in { -d * 0.5 + 0.5, d * 0.5 - 0.5 } do
		makeWedge(m, "GableL", Vector3.new(1.0, 5.9, w * 0.5), cf * CFrame.new(-w * 0.25, roofTopY + 2.85, gz) * CFrame.Angles(0, math.rad(90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
		makeWedge(m, "GableR", Vector3.new(1.0, 5.9, w * 0.5), cf * CFrame.new(w * 0.25, roofTopY + 2.85, gz) * CFrame.Angles(0, math.rad(-90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	end
	makePart(m, "RoofRidge", Vector3.new(0.95, 0.95, d + 3.2), cf * CFrame.new(0, roofTopY + 6.1, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "InnChimney", Vector3.new(3.4, 29.0, 3.4), cf * CFrame.new(w * 0.5 + 0.6, 14.8, -5.0), COBBLE_DARK, Enum.Material.Cobblestone)

	-- Floor 2 Cozy Rug, Warm Lantern & 3 Upstairs Red Beds (top of Floor 2 deck = Y = 20.4!)
	makePart(m, "Floor2Rug", Vector3.new(18.0, 0.14, 10.0), cf * CFrame.new(2.0, 12.48, 2.0), Color3.fromRGB(132, 46, 48), Enum.Material.Fabric, false)
	local lamp2 = makePart(m, "InnLamp2F", Vector3.new(1.3, 1.0, 1.3), cf * CFrame.new(2.0, 21.6, 0), Color3.fromRGB(255, 224, 146), Enum.Material.Neon, false)
	local pl2 = Instance.new("PointLight")
	pl2.Color = Color3.fromRGB(255, 214, 140)
	pl2.Brightness = 1.65
	pl2.Range = 36
	pl2.Shadows = false
	pl2.Parent = lamp2

	local function makeBed(name: string, worldPos: Vector3, withPrompt: boolean, bedDisplayName: string): ProximityPrompt?
		local bcf = CFrame.new(worldPos.X, 20.4, worldPos.Z)
		makePart(m, name .. "_Frame", Vector3.new(4.2, 1.0, 7.0), bcf * CFrame.new(0, 0.5, 0), TIMBER_DARK, Enum.Material.Wood)
		makePart(m, name .. "_Headboard", Vector3.new(4.4, 2.5, 0.45), bcf * CFrame.new(0, 1.5, -3.3), TIMBER_MID, Enum.Material.Wood)
		makePart(m, name .. "_Mattress", Vector3.new(3.8, 0.75, 6.2), bcf * CFrame.new(0, 1.25, 0.1), Color3.fromRGB(240, 236, 228), Enum.Material.Fabric)
		local blanket = makePart(m, name .. "_Blanket", Vector3.new(3.96, 0.84, 4.15), bcf * CFrame.new(0, 1.36, 1.12), Color3.fromRGB(178, 48, 48), Enum.Material.Fabric)
		makePart(m, name .. "_Pillow", Vector3.new(2.8, 0.55, 1.4), bcf * CFrame.new(0, 1.85, -2.0), Color3.fromRGB(248, 248, 252), Enum.Material.Fabric)
		if withPrompt then
			attachStationBillboard(blanket, "Inn Bed (2F)", "Set Respawn Point [E]", Color3.fromRGB(255, 186, 178), 3.4)
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "BedPrompt"
			pr.ActionText = "Set Spawn"
			pr.ObjectText = bedDisplayName
			pr.KeyboardKeyCode = Enum.KeyCode.E
			pr.GamepadKeyCode = Enum.KeyCode.ButtonY
			pr.HoldDuration = 0
			pr.MaxActivationDistance = 12
			pr.RequiresLineOfSight = false
			pr:SetAttribute("BedId", "havenbrook_inn_bed")
			pr.Parent = blanket
			return pr
		end
		return nil
	end

	local bedDef = WorldZones.Beds.havenbrook_inn_bed
	local primaryPrompt = makeBed("PrimaryBed", bedDef.interactPos, true, bedDef.displayName)
	makeBed("GuestBedW", Vector3.new(-48, 20.4, -49), false, "")
	makeBed("GuestBedE", Vector3.new(-31, 20.4, -49), false, "")

	m.Parent = parent
	return primaryPrompt :: ProximityPrompt
end

local function buildCabinetStation(parent: Instance): ProximityPrompt
	local spec = WorldZones.Stations.Cabinet
	local m = Instance.new("Model")
	m.Name = "HavenbrookCabinet"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Moved INSIDE Floor 1 of the 2-Story Inn (Floor 1 wood floor Y = 9.0, facing -X inward toward Inn lobby!)
	local cf = CFrame.new(spec.position.X, 9.0, spec.position.Z) * CFrame.Angles(0, math.rad(-90), 0)
	makePart(m, "Base", Vector3.new(5.8, 0.5, 3.2), cf * CFrame.new(0, 0.25, 0), TIMBER_DARK, Enum.Material.Wood)
	local body = makePart(m, "Body", Vector3.new(5.0, 6.8, 2.4), cf * CFrame.new(0, 3.9, 0), Color3.fromRGB(72, 46, 30), Enum.Material.WoodPlanks)
	makePart(m, "Crown", Vector3.new(5.6, 0.65, 2.9), cf * CFrame.new(0, 7.55, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "DoorL", Vector3.new(2.1, 5.6, 0.2), cf * CFrame.new(-1.15, 3.9, 1.25), TIMBER_MID, Enum.Material.Wood, false)
	makePart(m, "DoorR", Vector3.new(2.1, 5.6, 0.2), cf * CFrame.new(1.15, 3.9, 1.25), TIMBER_MID, Enum.Material.Wood, false)
	makePart(m, "HandleL", Vector3.new(0.24, 0.7, 0.28), cf * CFrame.new(-0.32, 3.9, 1.42), Color3.fromRGB(236, 198, 92), Enum.Material.Metal, false)
	makePart(m, "HandleR", Vector3.new(0.24, 0.7, 0.28), cf * CFrame.new(0.32, 3.9, 1.42), Color3.fromRGB(236, 198, 92), Enum.Material.Metal, false)
	attachStationBillboard(body, "Cabinet", "Skills & Equipment [E]", Color3.fromRGB(255, 226, 128), 4.6)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CabinetPrompt"
	prompt.ActionText = "Open Cabinet"
	prompt.ObjectText = "Skills & Equipment"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("StationRole", "Cabinet")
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

-- Authentic Pilgrammed Open-Air Blacksmith Forging Station (Photo 10!) — replaces Milo & sells all gear + buys Wood/Apples!
local function buildShopStall(parent: Instance): ProximityPrompt
	local spec = WorldZones.Stations.Shop
	local m = Instance.new("Model")
	m.Name = "BlacksmithForgeShop"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Oriented cleanly toward Village Central Square
	local basePos = Vector3.new(spec.position.X, 4.0, spec.position.Z)
	local cf = CFrame.lookAt(basePos, Vector3.new(-28, 4.0, 8))

	-- Dirt path surround + soft weathered pale stone forge courtyard slab (exact Photo 9!)
	makePart(m, "ForgeDirtPad", Vector3.new(19.5, 0.18, 17.5), cf * CFrame.new(0, 0.05, 0), DIRT_DARK, Enum.Material.Ground, false)
	makePart(m, "ForgeStonePad", Vector3.new(14.5, 0.38, 12.5), cf * CFrame.new(0, 0.19, 0), Color3.fromRGB(178, 174, 168), Enum.Material.Cobblestone)
	-- Cozy timber forge-side fences framing the courtyard (Photo 9 left!)
	buildWoodenFenceRun(m, (cf * CFrame.new(-9.6, 0, -5.5)).Position, (cf * CFrame.new(-9.6, 0, 5.5)).Position)

	-- Heavy Iron Anvil in center-front + glowing orange-hot billet on top!
	local anvilCF = cf * CFrame.new(0.4, 0.38, -1.6)
	makePart(m, "AnvilBase", Vector3.new(2.2, 1.3, 1.5), anvilCF * CFrame.new(0, 0.65, 0), Color3.fromRGB(54, 58, 66), Enum.Material.Metal)
	makePart(m, "AnvilWaist", Vector3.new(1.5, 0.7, 1.1), anvilCF * CFrame.new(0, 1.55, 0), Color3.fromRGB(48, 52, 60), Enum.Material.Metal)
	local anvilTop = makePart(m, "AnvilTop", Vector3.new(3.6, 0.75, 1.55), anvilCF * CFrame.new(0, 2.25, 0), Color3.fromRGB(76, 80, 90), Enum.Material.Metal)
	local hotIngot = makePart(m, "HotIngot", Vector3.new(1.5, 0.28, 0.55), anvilCF * CFrame.new(0.1, 2.74, 0), Color3.fromRGB(255, 126, 32), Enum.Material.Neon, false)
	local hotGlow = Instance.new("PointLight")
	hotGlow.Color = Color3.fromRGB(255, 148, 52)
	hotGlow.Brightness = 1.1
	hotGlow.Range = 14
	hotGlow.Shadows = false
	hotGlow.Parent = hotIngot

	-- Stone Coal Forge Basin with glowing embers, Fire & diagonal tongs (Photo 10 center-left!)
	local hearthCF = cf * CFrame.new(-3.2, 0.38, -2.0)
	makePart(m, "ForgeBasin", Vector3.new(3.2, 2.6, 3.2), hearthCF * CFrame.new(0, 1.3, 0), Color3.fromRGB(132, 124, 118), Enum.Material.Cobblestone)
	local coals = makePart(m, "ForgeCoals", Vector3.new(2.4, 0.45, 2.4), hearthCF * CFrame.new(0, 2.55, 0), Color3.fromRGB(255, 114, 28), Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 3.2
	fire.Heat = 4
	fire.Color = Color3.fromRGB(255, 152, 42)
	fire.SecondaryColor = Color3.fromRGB(255, 224, 96)
	fire.Parent = coals
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(255, 164, 72)
	fl.Brightness = 1.6
	fl.Range = 24
	fl.Shadows = false
	fl.Parent = coals
	-- Iron tongs resting diagonally out of the glowing coal basin
	makePart(m, "ForgeTongs", Vector3.new(0.22, 3.2, 0.22), hearthCF * CFrame.new(0.9, 3.1, 0.2) * CFrame.Angles(0, 0, math.rad(-32)), Color3.fromRGB(122, 76, 48), Enum.Material.Metal, false)

	-- Wooden Water Quench Bucket with bright blue water gleaming cleanly on top (Photo 10 far-left!)
	local bucketCF = cf * CFrame.new(-6.0, 0.38, -0.4)
	makePart(m, "QuenchTub", Vector3.new(2.5, 2.0, 2.5), bucketCF * CFrame.new(0, 1.0, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "QuenchRim", Vector3.new(2.7, 0.32, 2.7), bucketCF * CFrame.new(0, 1.92, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "QuenchWater", Vector3.new(2.15, 0.22, 2.15), bucketCF * CFrame.new(0, 2.10, 0), Color3.fromRGB(32, 162, 238), Enum.Material.SmoothPlastic, false)

	-- Wooden Smith Workbench Table behind forge with glowing ingots & display Copper Blade (Photo 10 back!)
	local benchCF = cf * CFrame.new(-1.8, 0.38, 3.4)
	makePart(m, "BenchTop", Vector3.new(6.8, 0.45, 3.0), benchCF * CFrame.new(0, 2.6, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	for _, lx in { -2.9, 2.9 } do
		for _, lz in { -1.1, 1.1 } do
			makePart(m, "BenchLeg", Vector3.new(0.45, 2.4, 0.45), benchCF * CFrame.new(lx, 1.2, lz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "IngotStack", Vector3.new(1.5, 0.55, 0.9), benchCF * CFrame.new(-1.6, 3.1, 0.2), Color3.fromRGB(238, 128, 48), Enum.Material.Metal, false)
	makePart(m, "DisplaySword", Vector3.new(3.2, 0.24, 0.6), benchCF * CFrame.new(1.4, 2.95, -0.2) * CFrame.Angles(0, math.rad(16), 0), Color3.fromRGB(224, 132, 72), Enum.Material.Metal, false)

	-- Armored R6 Blacksmith NPC rigged with live Hammering Motor6D (animated smoothly on Client!)
	local smith = Instance.new("Model")
	smith.Name = "BlacksmithNpc"
	smith.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local smithCF = cf * CFrame.new(0.4, 3.38, 0.65)
	local armorCol = Color3.fromRGB(76, 82, 92)
	local darkIron = Color3.fromRGB(46, 50, 58)
	local apronCol = Color3.fromRGB(92, 58, 38)

	local hrp = makePart(smith, "HumanoidRootPart", Vector3.new(2, 2, 1), smithCF, armorCol, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1

	local function makeUnanchoredPart(pname: string, sz: Vector3, cfr: CFrame, col: Color3, mat: Enum.Material, collide: boolean): Part
		local p = makePart(smith, pname, sz, cfr, col, mat, collide)
		p.Anchored = false
		p.Massless = true
		return p
	end

	local torso = makeUnanchoredPart("Torso", Vector3.new(2.0, 2.0, 1.0), smithCF, armorCol, Enum.Material.Metal, true)
	local head = makeUnanchoredPart("Head", Vector3.new(1.25, 1.25, 1.25), smithCF * CFrame.new(0, 1.62, 0), Color3.fromRGB(118, 124, 134), Enum.Material.Metal, true)
	local armR = makeUnanchoredPart("Right Arm", Vector3.new(1.0, 2.0, 1.0), smithCF * CFrame.new(1.5, 0, 0), darkIron, Enum.Material.Metal, false)
	local armL = makeUnanchoredPart("Left Arm", Vector3.new(1.0, 2.0, 1.0), smithCF * CFrame.new(-1.5, 0, 0), darkIron, Enum.Material.Metal, false)
	local legR = makeUnanchoredPart("Right Leg", Vector3.new(1.0, 2.0, 1.0), smithCF * CFrame.new(0.5, -2.0, 0), darkIron, Enum.Material.Fabric, true)
	local legL = makeUnanchoredPart("Left Leg", Vector3.new(1.0, 2.0, 1.0), smithCF * CFrame.new(-0.5, -2.0, 0), darkIron, Enum.Material.Fabric, true)

	-- Knight Visor Helmet crest & leather smithing apron welded cleanly
	local function weldDetail(p0: BasePart, p1: BasePart, rel: CFrame)
		p1.CFrame = p0.CFrame * rel
		local w = Instance.new("WeldConstraint")
		w.Part0 = p0
		w.Part1 = p1
		w.Parent = p1
	end
	local visor = makeUnanchoredPart("HelmetVisor", Vector3.new(1.05, 0.26, 0.25), head.CFrame, Color3.fromRGB(24, 24, 30), Enum.Material.Metal, false)
	weldDetail(head, visor, CFrame.new(0, 0.04, -0.58))
	local crest = makeUnanchoredPart("HelmetCrest", Vector3.new(0.28, 0.55, 1.1), head.CFrame, Color3.fromRGB(168, 174, 184), Enum.Material.Metal, false)
	weldDetail(head, crest, CFrame.new(0, 0.72, 0.05))
	local apron = makeUnanchoredPart("LeatherApron", Vector3.new(1.85, 1.65, 0.16), torso.CFrame, apronCol, Enum.Material.Leather, false)
	weldDetail(torso, apron, CFrame.new(0, -0.25, -0.54))

	-- Forging Hammer welded into Blacksmith's Right Hand!
	local hammerHandle = makeUnanchoredPart("HammerHandle", Vector3.new(0.26, 2.2, 0.26), armR.CFrame, TIMBER_DARK, Enum.Material.Wood, false)
	weldDetail(armR, hammerHandle, CFrame.new(0, -0.95, -0.85) * CFrame.Angles(math.rad(82), 0, 0))
	local hammerHead = makeUnanchoredPart("HammerHead", Vector3.new(0.75, 0.75, 1.45), hammerHandle.CFrame, Color3.fromRGB(84, 88, 98), Enum.Material.Metal, false)
	weldDetail(hammerHandle, hammerHead, CFrame.new(0, 1.05, 0))

	local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	local function addMotor(mName: string, p0: BasePart, p1: BasePart, c0: CFrame, c1: CFrame)
		local mot = Instance.new("Motor6D")
		mot.Name = mName
		mot.Part0 = p0
		mot.Part1 = p1
		mot.C0 = c0
		mot.C1 = c1
		mot.Parent = p0
	end
	addMotor("RootJoint", hrp, torso, R6_ROOT, R6_ROOT)
	addMotor("Neck", torso, head, CFrame.new(0, 1, 0) * R6_ROOT, CFrame.new(0, -0.5, 0) * R6_ROOT)
	addMotor("Right Shoulder", torso, armR, CFrame.new(1, 0.5, 0) * R6_R, CFrame.new(-0.5, 0.5, 0) * R6_R)
	addMotor("Left Shoulder", torso, armL, CFrame.new(-1, 0.5, 0) * R6_L, CFrame.new(0.5, 0.5, 0) * R6_L)
	addMotor("Right Hip", torso, legR, CFrame.new(1, -1, 0) * R6_R, CFrame.new(0.5, 1, 0) * R6_R)
	addMotor("Left Hip", torso, legL, CFrame.new(-1, -1, 0) * R6_L, CFrame.new(-0.5, 1, 0) * R6_L)

	smith.PrimaryPart = hrp
	smith:SetAttribute("AnvilPos", hotIngot.Position)
	smith.Parent = m
	CollectionService:AddTag(smith, "AnimatedBlacksmith")

	attachStationBillboard(head, "Blacksmith", "Forge & Gear Shop [E]", Color3.fromRGB(255, 198, 118), 2.8)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Browse Forge Shop"
	prompt.ObjectText = "Blacksmith's Forge"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("StationRole", "Shop")
	prompt.Parent = anvilTop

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
	makePart(m, "WallBack", Vector3.new(17, 10, 1.0), cf * CFrame.new(0, 5.8, 5.2), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallL", Vector3.new(1.0, 10, 11), cf * CFrame.new(-8.0, 5.8, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallR", Vector3.new(1.0, 10, 11), cf * CFrame.new(8.0, 5.8, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	for _, cx in { -8.3, 8.3 } do
		for _, cz in { -5.3, 5.3 } do
			makePart(m, "BankPost", Vector3.new(0.95, 10.6, 0.95), cf * CFrame.new(cx, 5.8, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "RoofEave", Vector3.new(19.6, 1.0, 13.4), cf * CFrame.new(0, 11.2, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "RoofMossBase", Vector3.new(19.0, 1.5, 12.8), cf * CFrame.new(0, 12.35, 0), GRASS_MOSS, Enum.Material.Grass)
	makePart(m, "RoofMossTop", Vector3.new(15.4, 1.0, 9.6), cf * CFrame.new(0, 13.5, 0), GRASS_MID, Enum.Material.Grass)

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
	prompt:SetAttribute("StationRole", "Bank")
	prompt.Parent = counter

	m.Parent = parent
	return prompt
end

-- Authentic Pilgrammed Fenced Village Crop Garden (Photo 11!) on lower-west village grass
local function buildForgeShed(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "VillageCropGarden"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local center = Vector3.new(-68, 4.0, -14)
	buildWoodenFenceRun(m, center + Vector3.new(-12, 0, -7), center + Vector3.new(12, 0, -7))
	buildWoodenFenceRun(m, center + Vector3.new(-12, 0, -7), center + Vector3.new(-12, 0, 7))
	buildWoodenFenceRun(m, center + Vector3.new(12, 0, -7), center + Vector3.new(12, 0, 7))
	buildWoodenFenceRun(m, center + Vector3.new(-12, 0, 7), center + Vector3.new(-3.5, 0, 7))
	buildWoodenFenceRun(m, center + Vector3.new(3.5, 0, 7), center + Vector3.new(12, 0, 7))

	for row = 0, 2 do
		local rz = center.Z - 4.0 + row * 4.0
		makePart(m, "GardenSoil" .. tostring(row), Vector3.new(19.5, 0.36, 2.2), CFrame.new(center.X, 4.14, rz), Color3.fromRGB(78, 56, 38), Enum.Material.Ground, false)
		for cx = -7.5, 7.5, 3.0 do
			local cropCol = if (row + math.floor(cx)) % 2 == 0 then Color3.fromRGB(74, 152, 62) else Color3.fromRGB(98, 174, 72)
			makePart(m, "CropSprout", Vector3.new(1.25, 1.0, 1.25), CFrame.new(center.X + cx, 4.78, rz), cropCol, Enum.Material.Grass, false)
		end
	end
	addLantern(m, center + Vector3.new(4.8, 0, 7.6))
	m.Parent = parent
end

local function buildHeroStatue(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "HavenbrookHeroStatue"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Authentic Vermeil Hero Statue centerpiece (Photo 3!): 3 stepped weathered cobblestone plinths + shoulder-rested broadsword!
	local cf = CFrame.new(-28, 4.0, 0) * CFrame.Angles(0, math.rad(-90), 0)
	makePart(m, "PedestalStep1", Vector3.new(12.6, 0.9, 12.6), cf * CFrame.new(0, 0.45, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "PedestalStep2", Vector3.new(9.6, 1.0, 9.6), cf * CFrame.new(0, 1.40, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "PedestalStep3", Vector3.new(6.8, 1.1, 6.8), cf * CFrame.new(0, 2.45, 0), COBBLE_DARK, Enum.Material.Slate)
	makePart(m, "PedestalCap", Vector3.new(5.4, 0.65, 5.4), cf * CFrame.new(0, 3.30, 0), COBBLE_MAIN, Enum.Material.Slate)

	local stCol = Color3.fromRGB(118, 124, 130)
	local stDark = Color3.fromRGB(88, 94, 100)
	makePart(m, "Legs", Vector3.new(2.7, 3.6, 1.8), cf * CFrame.new(0, 5.4, 0), stCol, Enum.Material.Slate)
	makePart(m, "Torso", Vector3.new(3.3, 3.8, 2.0), cf * CFrame.new(0, 9.1, 0), stCol, Enum.Material.Slate)
	makePart(m, "Cape", Vector3.new(3.1, 5.6, 0.45), cf * CFrame.new(0, 7.6, 1.2) * CFrame.Angles(math.rad(6), 0, 0), stDark, Enum.Material.Slate)
	makePart(m, "Head", Vector3.new(2.1, 2.1, 2.1), cf * CFrame.new(0, 12.0, 0), stCol, Enum.Material.Slate)
	makePart(m, "HairCrestA", Vector3.new(2.4, 0.8, 2.3), cf * CFrame.new(0, 13.0, 0.15) * CFrame.Angles(math.rad(-10), 0, 0), stDark, Enum.Material.Slate)
	makePart(m, "ArmL", Vector3.new(1.3, 3.3, 1.4), cf * CFrame.new(-2.3, 9.0, 0.1) * CFrame.Angles(math.rad(10), 0, math.rad(10)), stCol, Enum.Material.Slate)
	makePart(m, "ArmR", Vector3.new(1.3, 3.3, 1.4), cf * CFrame.new(2.2, 9.5, -0.3) * CFrame.Angles(math.rad(-26), 0, math.rad(-18)), stCol, Enum.Material.Slate)
	-- Iconic diagonal shoulder-rested Pilgrammed greatsword silhouette tucked cleanly across shoulder (Photo 3!)
	makePart(m, "StatueHilt", Vector3.new(0.45, 2.0, 0.45), cf * CFrame.new(1.85, 9.5, -0.55) * CFrame.Angles(0, 0, math.rad(-32)), stDark, Enum.Material.Slate)
	makePart(m, "StatueGuard", Vector3.new(2.1, 0.40, 0.52), cf * CFrame.new(2.40, 10.35, -0.52) * CFrame.Angles(0, 0, math.rad(-32)), stDark, Enum.Material.Slate)
	makePart(m, "StatueBlade", Vector3.new(0.68, 6.2, 0.28), cf * CFrame.new(4.15, 13.05, -0.48) * CFrame.Angles(0, 0, math.rad(-32)), Color3.fromRGB(152, 158, 166), Enum.Material.Slate)
	makePart(m, "StatueBladeTip", Vector3.new(0.44, 1.1, 0.24), cf * CFrame.new(5.85, 15.75, -0.46) * CFrame.Angles(0, 0, math.rad(-32)), Color3.fromRGB(152, 158, 166), Enum.Material.Slate)
	m.Parent = parent
end

local function buildMirrorModel(parent: Instance, def: WorldZones.MirrorDef, groundY: number, yawDeg: number?): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "MirrorShrine_" .. def.id
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local angleDeg = if yawDeg ~= nil then yawDeg else (if def.unlockedByDefault then -35 else -145)
	local cf = CFrame.new(def.interactPos.X, groundY, def.interactPos.Z) * CFrame.Angles(0, math.rad(angleDeg), 0)
	local plinthSize = if def.id == "big_bay_mirror" then 5.2 else 7.4
	local stepSize = if def.id == "big_bay_mirror" then 4.2 else 5.4
	makePart(m, "Plinth", Vector3.new(plinthSize, 0.9, plinthSize), cf * CFrame.new(0, 0.45, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "Step", Vector3.new(stepSize, 0.6, stepSize), cf * CFrame.new(0, 1.2, 0), COBBLE_DARK, Enum.Material.Slate)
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
	prompt:SetAttribute("MirrorId", def.id)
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

-- Pure static world geometry baker (100% Edit-Mode safe — creates ZERO runtime Remotes or service connections!)
function StarterWorldBuilder.BakeMapGeometry(forceRebuild: boolean?): Folder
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
		if not forceRebuild and not StarterWorldBuilder.AUTO_REBUILD_MAP and old:IsA("Folder") and old:FindFirstChild("01_Terrain") then
			return old
		end
		old:Destroy()
	end

	local worldRoot = Instance.new("Folder")
	worldRoot.Name = "HavenbrookWorld"
	worldRoot:SetAttribute("BakedMapVersion", 1)
	worldRoot.Parent = workspace -- Parent early so PrairieTerrainBuilder raycasts work immediately!

	-- 1. Vast Multi-Elevation Prairie, Colossal Mountain & Outpost, Windmill, Watchtower, King's Den Gate, Waterfall & Coastal Biomes
	PrairieTerrainBuilder.Build(worldRoot, true)

	-- 2. Elevated 6-Room Echoing Grotto Starter Cave inside the Western Cliff Massif
	buildMultiRoomStarterCave(worldRoot)

	-- 3. 2-Tier Vermeil-Inspired Walled Havenbrook Village (Lower Square Y=4.0, Upper Terrace Y=8.0)
	local villageFolder = Instance.new("Folder")
	villageFolder.Name = "03_Village"
	villageFolder.Parent = worldRoot

	-- Lower Square Organic Vermeil Earth Paths & Staggered Stepping Flagstones around Hero Statue (Photo 3!)
	makePart(villageFolder, "RoadFromWestGate", Vector3.new(56, 0.20, 11.5), CFrame.new(-64, 4.05, 0), DIRT_PATH, Enum.Material.Ground, false)
	makePart(villageFolder, "RoadEastToBridge", Vector3.new(44, 0.20, 11.5), CFrame.new(11, 4.05, 0), DIRT_PATH, Enum.Material.Ground, false)
	makePart(villageFolder, "RoadSouthToGate", Vector3.new(11.5, 0.20, 56), CFrame.new(-19, 4.05, 39), DIRT_PATH, Enum.Material.Ground, false)
	makePart(villageFolder, "RoadToShop", Vector3.new(28, 0.20, 11.0), CFrame.new(-52, 4.05, 16), DIRT_PATH, Enum.Material.Ground, false)
	makePart(villageFolder, "DummyYardPad", Vector3.new(28, 0.20, 20), CFrame.new(4, 4.05, 38), DIRT_DARK, Enum.Material.Ground, false)
	-- Staggered warm-earth stepping flagstones organically encircling the Hero Statue & leading to Inn Stairs
	for idx, slab in {
		{ -28, 0, 19, 19, 0 },
		{ -41, -7, 11, 7, 6 },
		{ -40, 8, 11, 8, -5 },
		{ -14, -7, 13, 8, -4 },
		{ -14, 9, 13, 8, 5 },
		{ -28, -14, 18, 7, 2 },
		{ -42, -14, 12, 8, -3 },
		{ -8, -14, 12, 8, 3 },
		{ -22, 16, 13, 9, -2 },
		{ -36, 18, 12, 8, 6 },
		{ -6, 1, 14, 11, 0 },
	} do
		makePart(
			villageFolder,
			"PlazaSteppingSlab_" .. tostring(idx),
			Vector3.new(slab[3], 0.22, slab[4]),
			CFrame.new(slab[1], 4.06, slab[2]) * CFrame.Angles(0, math.rad(slab[5]), 0),
			if idx % 2 == 0 then DIRT_DARK else DIRT_PATH,
			Enum.Material.Ground,
			false
		)
	end
	-- Upper Terrace Promenade (Y = 8.0, weathered cobble + dirt edging in front of the 2-Story Inn!)
	makePart(villageFolder, "UpperPromenade", Vector3.new(82, 0.22, 6.4), CFrame.new(-22, 8.05, -26.4), COBBLE_MAIN, Enum.Material.Cobblestone, false)

	-- 2 Wide Cobblestone Staircases connecting Lower Square (Y=4) <-> Upper Terrace (Y=8)
	buildTerraceStairs(villageFolder, "StairsWest", -42)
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

	-- Interactive Village Buildings & Landmarks (runtime prompts are bound cleanly by BindExistingWorld!)
	buildVillageInn(villageFolder)
	buildCabinetStation(villageFolder)
	buildShopStall(villageFolder)
	buildBankStation(villageFolder)

	buildForgeShed(villageFolder)
	buildHeroStatue(villageFolder)

	-- Authentic Vermeil Mossy-Roof Timber Cottages & Mossy Boulders framing the Square & Blacksmith Forge (Photos 3 & 9!)
	buildVermeilCottage(villageFolder, "VermeilCottage_ForgeSW", Vector3.new(-74, 4.0, 44), 15, 11, 180)
	buildVermeilCottage(villageFolder, "VermeilCottage_PlazaNE", Vector3.new(14, 4.0, -14), 14, 10, 0)
	buildVermeilCottage(villageFolder, "VermeilCottage_PlazaSE", Vector3.new(20, 4.0, 16), 13, 10, 180)
	buildVermeilCottage(villageFolder, "VermeilCottage_UpperW", Vector3.new(-74, 8.0, -42), 14, 11, 0)

	buildMossyBoulder(villageFolder, "VillageMossBoulder1", Vector3.new(-49, 4.0, -10.5), 1.15, 22)
	buildMossyBoulder(villageFolder, "VillageMossBoulder2", Vector3.new(-35, 4.0, 13.5), 0.95, -35)
	buildMossyBoulder(villageFolder, "VillageMossBoulder3", Vector3.new(4.5, 4.0, -13.0), 1.10, 48)
	buildMossyBoulder(villageFolder, "VillageMossBoulder4", Vector3.new(-54, 4.0, 38.0), 1.25, -18)
	buildMossyBoulder(villageFolder, "VillageMossBoulder5", Vector3.new(8.0, 4.0, 13.5), 0.90, 14)

	-- Warm Village Street Lanterns & Towering Framing Pilgrammed Trees (Photo 3 & Photo 9 skyline!)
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
		{ pos = Vector3.new(-78, 8.0, -57), h = 16, v = 1 },
		{ pos = Vector3.new(-80, 4.0, 56), h = 15, v = 2 },
		{ pos = Vector3.new(22, 4.0, 56), h = 15, v = 3 },
		{ pos = Vector3.new(25, 4.0, -56), h = 16, v = 1 },
		-- Towering Y-branch trees rising right behind the north village walls (exact Photo 3 & Photo 9 misty skyline!)
		{ pos = Vector3.new(-56, 10.0, -78), h = 21, v = 2 },
		{ pos = Vector3.new(-16, 10.0, -76), h = 23, v = 1 },
		{ pos = Vector3.new(16, 10.0, -78), h = 20, v = 3 },
	} do
		PrairieTerrainBuilder.BuildTree(villageFolder, tc.pos, tc.h, tc.v)
	end

	-- 4. Build All 6 Fast-Travel Mirrors at their exact elevated terrace heights!
	buildMirrorModel(villageFolder, WorldZones.Mirrors.havenbrook_plaza_mirror, 8.0)

	local prairieMirrorDef = WorldZones.Mirrors.bandit_overlook_mirror
	local prairieMirrorY = PrairieTerrainBuilder.SampleWalkableGround(
		prairieMirrorDef.interactPos.X,
		prairieMirrorDef.interactPos.Z
	) or 10.0
	prairieMirrorDef.interactPos = Vector3.new(
		prairieMirrorDef.interactPos.X,
		prairieMirrorY + 4.0,
		prairieMirrorDef.interactPos.Z
	)
	local warpBaseY = PrairieTerrainBuilder.SampleWalkableGround(
		prairieMirrorDef.warpCFrame.Position.X,
		prairieMirrorDef.warpCFrame.Position.Z
	) or prairieMirrorY
	prairieMirrorDef.warpCFrame = CFrame.new(
		prairieMirrorDef.warpCFrame.Position.X,
		warpBaseY + 3.6,
		prairieMirrorDef.warpCFrame.Position.Z
	) * CFrame.Angles(0, math.rad(145), 0)
	buildMirrorModel(worldRoot, prairieMirrorDef, prairieMirrorY)

	buildMirrorModel(worldRoot, WorldZones.Mirrors.big_bay_mirror, 2.1, 90)
	buildMirrorModel(worldRoot, WorldZones.Mirrors.forest_trail_mirror, 16.0)
	buildMirrorModel(worldRoot, WorldZones.Mirrors.desert_gate_mirror, 12.0)
	buildMirrorModel(worldRoot, WorldZones.Mirrors.mountain_outpost_mirror, 176.0, -90)

	-- 4B. Deterministic Post-Build Coplanar Z-Fighting Eliminator
	-- Shrinks/offsets any remaining overlapping same-side faces on axis-aligned static blocks
	-- by 0.075 studs so zero textures flicker anywhere across cave, village, cliffs, or biomes.
	local function resolveCoplanarZFighting(root: Instance)
		local function isCardinal(v: Vector3): boolean
			local ax, ay, az = math.abs(v.X), math.abs(v.Y), math.abs(v.Z)
			return (ax > 0.999 and ay < 0.005 and az < 0.005)
				or (ay > 0.999 and ax < 0.005 and az < 0.005)
				or (az > 0.999 and ax < 0.005 and ay < 0.005)
		end

		local PROTECTED_WORDS = {
			"CoastalSea",
			"RiverWater",
			"SeaFloor",
			"WaterSheet",
			"Foam",
			"Splash",
			"Sign",
			"Mirror",
			"Glass",
			"Portal",
		}

		local function isProtectedPart(p: Part): boolean
			local n = p.Name
			for _, w in PROTECTED_WORDS do
				if string.find(n, w, 1, true) then
					return true
				end
			end
			for _, ch in p:GetChildren() do
				if
					ch:IsA("SurfaceGui")
					or ch:IsA("Decal")
					or ch:IsA("Texture")
					or ch:IsA("ProximityPrompt")
					or ch:IsA("Attachment")
				then
					return true
				end
			end
			return false
		end

		type BoxRec = {
			part: Part,
			name: string,
			protected: boolean,
			vol: number,
			minX: number,
			maxX: number,
			minY: number,
			maxY: number,
			minZ: number,
			maxZ: number,
		}

		local function refreshBox(rec: BoxRec)
			local p = rec.part
			local cf = p.CFrame
			local s = p.Size
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local hx = (math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z) * 0.5
			local hy = (math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z) * 0.5
			local hz = (math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z) * 0.5
			local pos = cf.Position
			rec.minX, rec.maxX = pos.X - hx, pos.X + hx
			rec.minY, rec.maxY = pos.Y - hy, pos.Y + hy
			rec.minZ, rec.maxZ = pos.Z - hz, pos.Z + hz
			rec.vol = s.X * s.Y * s.Z
		end

		-- Shrink ONLY the specified world face inward by `amount` (preserving the other 5 faces!)
		local function shrinkFaceInward(rec: BoxRec, axis: "X" | "Y" | "Z", isMaxFace: boolean, amount: number): boolean
			local p = rec.part
			local cf = p.CFrame
			local s = p.Size
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local dx, dy, dz = 0, 0, 0
			local sx, sy, sz = s.X, s.Y, s.Z

			local function pickLocal(rx: number, ux: number, lx: number): boolean
				if math.abs(rx) > 0.99 then
					if sx - amount < 0.30 then
						return false
					end
					sx -= amount
					return true
				elseif math.abs(ux) > 0.99 then
					if sy - amount < 0.30 then
						return false
					end
					sy -= amount
					return true
				elseif math.abs(lx) > 0.99 then
					if sz - amount < 0.30 then
						return false
					end
					sz -= amount
					return true
				end
				return false
			end

			local shift = if isMaxFace then -amount * 0.5 else amount * 0.5
			if axis == "X" then
				if not pickLocal(r.X, u.X, l.X) then
					return false
				end
				dx = shift
			elseif axis == "Y" then
				if not pickLocal(r.Y, u.Y, l.Y) then
					return false
				end
				dy = shift
			else
				if not pickLocal(r.Z, u.Z, l.Z) then
					return false
				end
				dz = shift
			end

			p.Size = Vector3.new(sx, sy, sz)
			p.CFrame = CFrame.new(dx, dy, dz) * cf
			refreshBox(rec)
			return true
		end

		local function liftY(rec: BoxRec, amount: number)
			rec.part.CFrame = CFrame.new(0, amount, 0) * rec.part.CFrame
			refreshBox(rec)
		end

		local boxes: { BoxRec } = {}
		for _, inst in root:GetDescendants() do
			if inst.ClassName == "Part" then
				local p = inst :: Part
				if p.Anchored and p.Shape == Enum.PartType.Block and p.Transparency < 0.95 then
					local cf = p.CFrame
					if isCardinal(cf.RightVector) and isCardinal(cf.UpVector) and isCardinal(cf.LookVector) then
						local rec: BoxRec = {
							part = p,
							name = p.Name,
							protected = isProtectedPart(p),
							vol = 0,
							minX = 0,
							maxX = 0,
							minY = 0,
							maxY = 0,
							minZ = 0,
							maxZ = 0,
						}
						refreshBox(rec)
						table.insert(boxes, rec)
					end
				end
			end
		end

		local EPS = 0.048
		local MIN_OV = 0.06
		local OFFSET = 0.075

		for _pass = 1, 4 do
			table.sort(boxes, function(a, b)
				return a.minX < b.minX
			end)
			local fixed = 0
			local n = #boxes
			for i = 1, n do
				local a = boxes[i]
				for j = i + 1, n do
					local b = boxes[j]
					if b.minX > a.maxX + EPS then
						break
					end
					local ox = math.min(a.maxX, b.maxX) - math.max(a.minX, b.minX)
					local oy = math.min(a.maxY, b.maxY) - math.max(a.minY, b.minY)
					local oz = math.min(a.maxZ, b.maxZ) - math.max(a.minZ, b.minZ)
					if oy < -EPS or oz < -EPS then
						continue
					end

					local function resolveFace(axis: "X" | "Y" | "Z", isMaxFace: boolean, gap: number, u: number, v: number, planeVal: number)
						if gap > EPS or u <= MIN_OV or v <= MIN_OV then
							return
						end
						if axis == "Y" and not isMaxFace and planeVal <= 2.0 then
							return
						end
						if a.protected and b.protected then
							return
						end

						-- Special case: Top(+Y) thin road/slab/carpet overlay -> lift thin overlay up cleanly
						if axis == "Y" and isMaxFace then
							local aThin = (a.maxY - a.minY) <= 0.35
							local bThin = (b.maxY - b.minY) <= 0.35
							if aThin and not bThin and not a.protected then
								liftY(a, 0.065)
								fixed += 1
								return
							elseif bThin and not aThin and not b.protected then
								liftY(b, 0.065)
								fixed += 1
								return
							elseif aThin and bThin then
								local victim = if a.protected then b elseif b.protected then a elseif a.vol <= b.vol then a else b
								liftY(victim, 0.065)
								fixed += 1
								return
							end
						end

						-- Choose primary victim (unprotected, smaller volume; tie-break by name)
						local first: BoxRec
						local second: BoxRec
						if a.protected then
							first, second = b, a
						elseif b.protected then
							first, second = a, b
						elseif a.vol < b.vol or (a.vol == b.vol and a.name > b.name) then
							first, second = a, b
						else
							first, second = b, a
						end

						if shrinkFaceInward(first, axis, isMaxFace, OFFSET) then
							fixed += 1
						elseif not second.protected and shrinkFaceInward(second, axis, isMaxFace, OFFSET) then
							fixed += 1
						end
					end

					if ox > MIN_OV and oz > MIN_OV then
						resolveFace("Y", true, math.abs(a.maxY - b.maxY), ox, oz, a.maxY)
						resolveFace("Y", false, math.abs(a.minY - b.minY), ox, oz, a.minY)
					end
					if oy > MIN_OV and oz > MIN_OV then
						resolveFace("X", true, math.abs(a.maxX - b.maxX), oy, oz, a.maxX)
						resolveFace("X", false, math.abs(a.minX - b.minX), oy, oz, a.minX)
					end
					if ox > MIN_OV and oy > MIN_OV then
						resolveFace("Z", true, math.abs(a.maxZ - b.maxZ), ox, oy, a.maxZ)
						resolveFace("Z", false, math.abs(a.minZ - b.minZ), ox, oy, a.minZ)
					end
				end
			end
			if fixed == 0 then
				break
			end
		end
	end
	resolveCoplanarZFighting(worldRoot)

	-- 5. Authentic Pilgrammed Misty Teal-Aqua Initial Atmosphere Baseline
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		local base = WorldZones.DefaultZone
		atmo.Density = base.atmoDensity
		atmo.Haze = base.atmoHaze
		atmo.Offset = base.atmoOffset
		atmo.Glare = base.atmoGlare
		atmo.Color = base.atmoColor
		atmo.Decay = base.atmoDecay
	end

	return worldRoot
end

local function findAncestorModel(inst: Instance): Model?
	local cur: Instance? = inst.Parent
	while cur do
		if cur:IsA("Model") then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

-- Runtime binding pass: connects Beds, Mirrors, Cabinet, Shop, Bank, Outpost NPCs & Boss Arena hooks
-- directly onto the permanently baked Workspace.HavenbrookWorld without wiping or rebuilding map geometry!
function StarterWorldBuilder.BindExistingWorld(worldRoot: Folder)
	PrairieTerrainBuilder.BindExisting(worldRoot)

	if not RunService:IsRunning() then
		return
	end

	local EconomyService = require(script.Parent:WaitForChild("EconomyService"))
	local QuestDialogueService = require(script.Parent:WaitForChild("QuestDialogueService"))
	local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))
	local WorldTravelService = require(script.Parent:WaitForChild("WorldTravelService"))

	-- Sync bandit_overlook_mirror warp CFrame cleanly to baked Smooth Terrain surface
	local prairieMirrorDef = WorldZones.Mirrors.bandit_overlook_mirror
	if prairieMirrorDef then
		local warpBaseY = PrairieTerrainBuilder.SampleWalkableGround(
			prairieMirrorDef.warpCFrame.Position.X,
			prairieMirrorDef.warpCFrame.Position.Z
		)
		if warpBaseY then
			prairieMirrorDef.warpCFrame = CFrame.new(
				prairieMirrorDef.warpCFrame.Position.X,
				warpBaseY + 3.6,
				prairieMirrorDef.warpCFrame.Position.Z
			) * CFrame.Angles(0, math.rad(145), 0)
		end
	end

	local boundBeds = 0
	local boundMirrors = 0
	local boundOutpostNpcs = 0
	local boundStations = 0

	for _, desc in worldRoot:GetDescendants() do
		if not desc:IsA("ProximityPrompt") then
			continue
		end
		local prompt = desc :: ProximityPrompt
		local parentPart = if prompt.Parent and prompt.Parent:IsA("BasePart") then prompt.Parent :: BasePart else nil
		local ancestorModel = findAncestorModel(prompt)

		-- 1. Interactive Beds
		local bedIdAttr = prompt:GetAttribute("BedId")
		local bedId: string? = if typeof(bedIdAttr) == "string" then bedIdAttr else nil
		if not bedId and prompt.Name == "BedPrompt" and ancestorModel then
			if ancestorModel.Name == "HavenbrookInn" then
				bedId = "havenbrook_inn_bed"
			elseif ancestorModel.Name == "MountainOutpostLodge" then
				bedId = "mountain_outpost_bed"
			elseif ancestorModel.Name == "JaredsFishermanHouse" then
				bedId = "bed_big_bay_inn"
			elseif string.sub(ancestorModel.Name, 1, 4) == "Bed_" then
				bedId = string.sub(ancestorModel.Name, 5)
			end
		end
		if bedId and WorldZones.Beds[bedId] then
			if parentPart then
				WorldZones.Beds[bedId].interactPos = parentPart.Position
			end
			WorldTravelService.BindBedPrompt(bedId, prompt)
			boundBeds += 1
			continue
		end

		-- 2. Fast-Travel Mirrors
		local mirrorIdAttr = prompt:GetAttribute("MirrorId")
		local mirrorId: string? = if typeof(mirrorIdAttr) == "string" then mirrorIdAttr else nil
		if not mirrorId and prompt.Name == "MirrorPrompt" and ancestorModel and string.sub(ancestorModel.Name, 1, 13) == "MirrorShrine_" then
			mirrorId = string.sub(ancestorModel.Name, 14)
		end
		if mirrorId and WorldZones.Mirrors[mirrorId] then
			if parentPart then
				WorldZones.Mirrors[mirrorId].interactPos = parentPart.Position
			end
			WorldTravelService.BindMirrorPrompt(mirrorId, prompt)
			boundMirrors += 1
			continue
		end

		-- 3. Village Interactive Stations (Cabinet, Blacksmith Shop, Bank)
		local stationRoleAttr = prompt:GetAttribute("StationRole")
		local stationRole: string? = if typeof(stationRoleAttr) == "string" then stationRoleAttr else nil
		if stationRole == "Cabinet" or prompt.Name == "CabinetPrompt" then
			StatEquipmentService.BindCabinetPrompt(prompt)
			boundStations += 1
			continue
		elseif stationRole == "Shop" or prompt.Name == "ShopPrompt" then
			EconomyService.BindShopPrompt(prompt)
			boundStations += 1
			continue
		elseif stationRole == "Bank" or prompt.Name == "BankPrompt" then
			EconomyService.BindBankPrompt(prompt)
			boundStations += 1
			continue
		end

		-- 4. Mountain Outpost Static Dialogue NPCs
		local outpostNpcAttr = prompt:GetAttribute("OutpostNpcId")
		local npcId: string? = if typeof(outpostNpcAttr) == "string" then outpostNpcAttr else nil
		if not npcId and prompt.Name == "DialoguePrompt" and ancestorModel and string.sub(ancestorModel.Name, 1, 11) == "OutpostNPC_" then
			npcId = string.sub(ancestorModel.Name, 12)
		end
		if npcId and ancestorModel then
			local hrp = ancestorModel:FindFirstChild("HumanoidRootPart")
			local rootPart: BasePart? = if hrp and hrp:IsA("BasePart")
				then hrp
				elseif ancestorModel.PrimaryPart then ancestorModel.PrimaryPart
				else parentPart
			if rootPart then
				QuestDialogueService.RegisterDialogueNpc(npcId, rootPart, prompt)
				boundOutpostNpcs += 1
			end
		end
	end

	print(
		string.format(
			"[StarterWorldBuilder] Bound baked world: %d beds, %d mirrors, %d stations, %d outpost NPCs",
			boundBeds,
			boundMirrors,
			boundStations,
			boundOutpostNpcs
		)
	)
end

function StarterWorldBuilder.BuildAndBind()
	pcall(function()
		workspace.StreamingEnabled = true
		workspace.StreamingMinRadius = 64
		workspace.StreamingTargetRadius = 1024
		workspace.ModelStreamingBehavior = Enum.ModelStreamingBehavior.Improved
		workspace.StreamOutBehavior = Enum.StreamOutBehavior.Opportunistic
	end)

	local existing = workspace:FindFirstChild("HavenbrookWorld")
	if not StarterWorldBuilder.AUTO_REBUILD_MAP and existing and existing:IsA("Folder") and existing:FindFirstChild("01_Terrain") then
		StarterWorldBuilder.BindExistingWorld(existing)
		return
	end

	local worldRoot = StarterWorldBuilder.BakeMapGeometry(true)
	StarterWorldBuilder.BindExistingWorld(worldRoot)
end

return StarterWorldBuilder
