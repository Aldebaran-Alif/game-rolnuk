--!strict
-- Builds the Pilgrammed-inspired starter world journey in Workspace:
--   1. Multi-Room Echoing Grotto (Starter Cave, X = -352..-194):
--      Room 1: Warm Awakening Alcove (table, bowl, chair, wall torch)
--      Room 2: Sprint ('CTRL') & Roll ('Q') sign corridors + Low Roll-Under Gap
--      Room 3: Cool Blue-Grey Stone Chasm ('Q' mid-air Dive across 14-stud gap + safety recovery stairs)
--      Room 4: Climbable 9-stud Sandstone Ledge ('Space / W' Wall Climb & Mantle)
--      Room 5: Circular Warm Campfire Chamber with seated Elder-ton + Crimson Exit Barrier
--      Room 6: Descending Torch-Lit Exit Tunnel opening out of the cliff face!
--   2. Sunlit Prairie (X = -194..-94): scenic grassy hillside overlooking Walled Havenbrook Village,
--      wooden fences, watch shack, road signpost, box-canopy trees, leading straight to West Village Gate.
--   3. Walled Havenbrook Village (Safe Zone, X = -94..+28): West & East Gates, THE INN (Beds),
--      Cabinet, Hero Statue, 3 Test Dummies Yard, Milo's Gear Shop, Teller's Bank, Mirrors.
--   4. Havenbrook Bridge -> Bandit Meadows (Combat Zone, X = +48..+184).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local EconomyService = require(script.Parent:WaitForChild("EconomyService"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))
local WorldTravelService = require(script.Parent:WaitForChild("WorldTravelService"))

local StarterWorldBuilder = {}

-- Stylised Pilgrammed palette
local GRASS_VILLAGE = Color3.fromRGB(98, 158, 78)
local GRASS_MEADOW = Color3.fromRGB(88, 146, 72)
local DIRT_PATH = Color3.fromRGB(164, 136, 98)
local COBBLE_MAIN = Color3.fromRGB(142, 144, 148)
local COBBLE_DARK = Color3.fromRGB(96, 100, 108)
local WALL_STONE = Color3.fromRGB(128, 130, 136)
local CAVE_SAND = Color3.fromRGB(164, 122, 86)
local CAVE_SAND_FLOOR = Color3.fromRGB(146, 106, 74)
local CAVE_SAND_DARK = Color3.fromRGB(122, 88, 62)
local CAVE_CHASM = Color3.fromRGB(92, 106, 122)
local CAVE_CHASM_DARK = Color3.fromRGB(66, 78, 92)
local CLIFF_ROCK = Color3.fromRGB(118, 122, 128)
local TIMBER_DARK = Color3.fromRGB(84, 52, 34)
local TIMBER_MID = Color3.fromRGB(128, 86, 52)
local TIMBER_LIGHT = Color3.fromRGB(164, 118, 74)
local SIGN_WOOD = Color3.fromRGB(128, 76, 46)
local ROOF_TERRACOTTA = Color3.fromRGB(166, 78, 56)
local ROOF_SLATE = Color3.fromRGB(64, 76, 96)
local WATER_BLUE = Color3.fromRGB(64, 154, 206)
local LEAF_BOX_A = Color3.fromRGB(72, 134, 62)
local LEAF_BOX_B = Color3.fromRGB(58, 116, 52)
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

local function attachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3, textSize: number?)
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
	if textSize then
		lbl.TextSize = textSize
		lbl.TextScaled = false
	else
		lbl.TextScaled = true
	end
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
	local arm = makePart(post, "Arm", Vector3.new(0.32, 0.32, 1.3), CFrame.new(pos + Vector3.new(0, 5.1, 0.5)), TIMBER_DARK, Enum.Material.Wood)
	local lamp = makePart(arm, "Lamp", Vector3.new(0.65, 0.8, 0.65), CFrame.new(pos + Vector3.new(0, 4.5, 1.0)), Color3.fromRGB(255, 224, 136), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 210, 128)
	pl.Brightness = 1.1
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = lamp
end

local function addWallTorch(parent: Instance, pos: Vector3, lightRange: number?, brightness: number?)
	local bracket = makePart(parent, "TorchStick", Vector3.new(0.30, 1.8, 0.30), CFrame.new(pos), TIMBER_DARK, Enum.Material.Wood, false)
	local flame = makePart(bracket, "Flame", Vector3.new(0.55, 0.65, 0.55), CFrame.new(pos + Vector3.new(0, 0.95, 0)), Color3.fromRGB(255, 186, 72), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 198, 118)
	pl.Brightness = brightness or 1.2
	pl.Range = lightRange or 28
	pl.Shadows = false
	pl.Parent = flame
end

local function buildPilgrammedTree(parent: Instance, pos: Vector3, height: number, wideVariant: boolean)
	local model = Instance.new("Model")
	model.Name = "PilgrammedTree"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local trunkH = height * 0.62
	makePart(model, "Trunk", Vector3.new(2.0, trunkH, 2.0), CFrame.new(pos + Vector3.new(0, trunkH * 0.5, 0)), TIMBER_DARK, Enum.Material.Wood)
	makePart(model, "RootFlare", Vector3.new(3.2, 1.0, 3.2), CFrame.new(pos + Vector3.new(0, 0.5, 0)), TIMBER_DARK, Enum.Material.Wood)

	local topY = trunkH + 1.4
	if wideVariant then
		makePart(model, "CanopyMain", Vector3.new(11.0, 4.2, 10.6), CFrame.new(pos + Vector3.new(0, topY, 0)), LEAF_BOX_A, Enum.Material.Grass)
		makePart(model, "CanopyTop", Vector3.new(7.4, 3.2, 7.2), CFrame.new(pos + Vector3.new(-0.8, topY + 2.8, 0.5)), LEAF_BOX_B, Enum.Material.Grass)
	else
		makePart(model, "CanopyLow", Vector3.new(9.2, 3.6, 9.2), CFrame.new(pos + Vector3.new(0, topY - 0.3, 0)), LEAF_BOX_B, Enum.Material.Grass)
		makePart(model, "CanopyMid", Vector3.new(7.0, 3.0, 7.0), CFrame.new(pos + Vector3.new(0.4, topY + 2.4, -0.4)), LEAF_BOX_A, Enum.Material.Grass)
		makePart(model, "CanopyCap", Vector3.new(4.2, 2.2, 4.2), CFrame.new(pos + Vector3.new(0, topY + 4.5, 0)), LEAF_BOX_B, Enum.Material.Grass)
	end
	model.Parent = parent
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
		local alpha = i / (posts - 1)
		local p = fromPos:Lerp(toPos, alpha)
		makePart(parent, "FencePost", Vector3.new(0.55, 3.1, 0.55), CFrame.new(p + Vector3.new(0, 1.55, 0)), TIMBER_DARK, Enum.Material.Wood)
	end
end

local function buildStoneWallSegment(parent: Instance, name: string, center: Vector3, size: Vector3, merlonAxis: "X" | "Z")
	local wall = makePart(parent, name, size, CFrame.new(center), WALL_STONE, Enum.Material.Cobblestone)
	wall:SetAttribute("NoParkour", false)
	local topY = center.Y + size.Y * 0.5
	if merlonAxis == "X" then
		local xStart = center.X - size.X * 0.5 + 2
		local xEnd = center.X + size.X * 0.5 - 2
		local x = xStart
		while x <= xEnd do
			makePart(parent, "Merlon", Vector3.new(2.6, 1.6, size.Z + 0.3), CFrame.new(x, topY + 0.8, center.Z), COBBLE_DARK, Enum.Material.Slate)
			x += 6.0
		end
	else
		local zStart = center.Z - size.Z * 0.5 + 2
		local zEnd = center.Z + size.Z * 0.5 - 2
		local z = zStart
		while z <= zEnd do
			makePart(parent, "Merlon", Vector3.new(size.X + 0.3, 1.6, 2.6), CFrame.new(center.X, topY + 0.8, z), COBBLE_DARK, Enum.Material.Slate)
			z += 6.0
		end
	end
end

-- ============================================================================
-- MULTI-ROOM ECHOING GROTTO (PILGRAMMED-STYLE CAVE JOURNEY: 00:00 - 00:44)
-- ============================================================================
local function buildMultiRoomStarterCave(worldRoot: Folder)
	local cave = Instance.new("Model")
	cave.Name = "EchoingGrottoCave"
	cave.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Helper for axis-aligned box by min/max bounds (zero alignment math bugs!)
	local function box(name: string, x1: number, x2: number, y1: number, y2: number, z1: number, z2: number, col: Color3, mat: Enum.Material, collide: boolean?): Part
		local size = Vector3.new(math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1))
		local center = Vector3.new((x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5)
		return makePart(cave, name, size, CFrame.new(center), col, mat, collide)
	end

	-- ---------------------------------------------------------------- Room 1: Cozy Awakening Alcove (X=-348..-328, Z=-40..-24, Floor Y=10)
	box("R1_Floor", -350, -326, 6, 10, -42, -22, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R1_Ceiling", -350, -326, 22, 26, -42, -22, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R1_WallWest", -350, -348, 10, 22, -42, -22, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_WallNorth", -350, -326, 10, 22, -42, -40, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_WallSouth", -350, -326, 10, 22, -24, -22, CAVE_SAND, Enum.Material.Sandstone)
	-- East doorway into Corridor A (open Z = -36..-28, Y = 10..20)
	box("R1_DoorN", -328, -326, 10, 22, -42, -36, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_DoorS", -328, -326, 10, 22, -28, -22, CAVE_SAND, Enum.Material.Sandstone)
	box("R1_DoorTop", -328, -326, 20, 22, -36, -28, CAVE_SAND, Enum.Material.Sandstone)

	-- Cozy wooden table, bowl, mug & chair behind player spawn (matching video 00:00)
	makePart(cave, "R1_TableTop", Vector3.new(4.6, 0.4, 2.8), CFrame.new(-342, 12.6, -34), TIMBER_DARK, Enum.Material.Wood)
	for _, tx in { -344, -340 } do
		for _, tz in { -35.1, -32.9 } do
			makePart(cave, "R1_TableLeg", Vector3.new(0.4, 2.4, 0.4), CFrame.new(tx, 11.2, tz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(cave, "R1_Bowl", Vector3.new(1.1, 0.45, 1.1), CFrame.new(-341.2, 13.0, -34.2), Color3.fromRGB(218, 208, 194), Enum.Material.SmoothPlastic, false)
	makePart(cave, "R1_Cup", Vector3.new(0.55, 0.65, 0.55), CFrame.new(-343.0, 13.1, -33.7), Color3.fromRGB(142, 92, 54), Enum.Material.Wood, false)
	-- Small chair beside table (grounded cleanly with 4 legs)
	makePart(cave, "R1_ChairSeat", Vector3.new(1.8, 0.35, 1.8), CFrame.new(-342, 11.5, -31.2), TIMBER_MID, Enum.Material.Wood)
	makePart(cave, "R1_ChairBack", Vector3.new(1.8, 2.2, 0.35), CFrame.new(-342, 12.6, -30.4), TIMBER_MID, Enum.Material.Wood)
	for _, cx in { -342.7, -341.3 } do
		for _, cz in { -31.9, -30.5 } do
			makePart(cave, "R1_ChairLeg", Vector3.new(0.28, 1.4, 0.28), CFrame.new(cx, 10.7, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addWallTorch(cave, Vector3.new(-338, 15.2, -39.5), 32, 1.3)

	-- ---------------------------------------------------------------- Room 2A: Sprint Sign Hall (X=-328..-306, Z=-37..-27, Floor Y=10)
	box("R2A_Floor", -328, -304, 6, 10, -39, -25, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2A_Ceiling", -328, -304, 22, 26, -39, -25, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2A_WallN", -328, -304, 10, 22, -39, -37, CAVE_SAND, Enum.Material.Sandstone)
	box("R2A_WallE", -306, -304, 10, 22, -39, -25, CAVE_SAND, Enum.Material.Sandstone)
	box("R2A_WallS", -328, -316, 10, 22, -27, -25, CAVE_SAND, Enum.Material.Sandstone)

	addCaveTutorialSign(
		cave,
		"Sign_Sprint",
		Vector3.new(0.35, 3.6, 6.8),
		CFrame.new(-306.2, 15.2, -32),
		Enum.NormalId.Left,
		"Press 'CTRL' to\ntoggle sprinting."
	)
	addWallTorch(cave, Vector3.new(-306.8, 15.4, -36.0), 28, 1.2)

	-- ---------------------------------------------------------------- Room 2B: Roll Sign Hall (X=-316..-306, Z=-27..-6, Floor Y=10)
	box("R2B_Floor", -318, -304, 6, 10, -27, -4, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2B_Ceiling", -318, -304, 22, 26, -27, -4, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2B_WallW", -318, -316, 10, 22, -27, -4, CAVE_SAND, Enum.Material.Sandstone)
	box("R2B_WallE", -306, -304, 10, 22, -27, -16, CAVE_SAND, Enum.Material.Sandstone)
	box("R2B_WallS", -318, -304, 10, 22, -6, -4, CAVE_SAND, Enum.Material.Sandstone)

	addCaveTutorialSign(
		cave,
		"Sign_Roll",
		Vector3.new(6.8, 3.6, 0.35),
		CFrame.new(-311, 15.2, -6.2),
		Enum.NormalId.Front,
		"Press 'Q' to roll\nforward and go a\nlittle faster."
	)
	makePart(cave, "R2B_Crate", Vector3.new(2.2, 2.2, 2.2), CFrame.new(-314.4, 11.1, -7.8), TIMBER_MID, Enum.Material.WoodPlanks)
	addWallTorch(cave, Vector3.new(-307.2, 15.2, -6.8), 28, 1.2)

	-- ---------------------------------------------------------------- Room 2C: Long Sprint Hall + Low Roll-Under Gap (X=-306..-276, Z=-16..-6)
	box("R2C_Floor", -306, -274, 6, 10, -18, -4, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2C_Ceiling", -306, -274, 22, 26, -18, -4, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2C_WallN", -306, -274, 10, 22, -18, -16, CAVE_SAND, Enum.Material.Sandstone)
	box("R2C_WallE", -276, -274, 10, 22, -18, 6, CAVE_SAND, Enum.Material.Sandstone)
	box("R2C_WallS", -306, -286, 10, 22, -6, -4, CAVE_SAND, Enum.Material.Sandstone)

	addCaveTutorialSign(
		cave,
		"Sign_SprintFree",
		Vector3.new(0.35, 3.6, 6.8),
		CFrame.new(-276.2, 15.2, -11),
		Enum.NormalId.Left,
		"You'll want to be\nsprinting all the\ntime. It's free!"
	)
	addWallTorch(cave, Vector3.new(-292, 15.2, -15.5), 28, 1.1)

	-- Low Roll-Under Gap Corridor (X=-286..-276, Z=-6..+4)
	box("R2D_Floor", -288, -274, 6, 10, -6, 6, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R2D_Ceiling", -288, -274, 22, 26, -6, 6, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R2D_WallW", -288, -286, 10, 22, -6, 6, CAVE_SAND, Enum.Material.Sandstone)
	-- Dramatic low sandstone beam (bottom at Y = 15.35 -> crisp 5.35-stud clearance so Q-Roll glides cleanly under!)
	local lowBeam = box("R2D_LowBeam", -286, -276, 15.35, 22, -3.5, 1.5, CAVE_SAND_DARK, Enum.Material.Sandstone)
	lowBeam:SetAttribute("NoParkour", true)
	addCaveTutorialSign(
		cave,
		"Sign_RollGap",
		Vector3.new(6.0, 2.6, 0.35),
		CFrame.new(-281, 17.5, -3.7),
		Enum.NormalId.Front,
		"Press 'Q' to roll\nunder this gap."
	)
	addWallTorch(cave, Vector3.new(-285.5, 14.2, -4.2), 26, 1.1)

	-- ---------------------------------------------------------------- Room 3: Cool Blue-Grey Stone Chasm Air-Dive Chamber (X=-298..-264, Z=+4..+40)
	-- Outer chasm box shell
	box("R3_Ceiling", -300, -262, 28, 32, 4, 42, CAVE_CHASM_DARK, Enum.Material.Rock)
	box("R3_WallW", -300, -298, 0, 28, 4, 42, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallS", -300, -262, 0, 28, 40, 42, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallN_W", -300, -286, 10, 28, 4, 6, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallN_E", -276, -262, 10, 28, 4, 6, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallN_Top", -286, -276, 22, 28, 4, 6, CAVE_CHASM, Enum.Material.Rock)
	-- East wall with tall archway at Z = +30..+38 into Room 4
	box("R3_WallE_N", -264, -262, 0, 28, 4, 30, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallE_S", -264, -262, 0, 28, 38, 42, CAVE_CHASM, Enum.Material.Rock)
	box("R3_WallE_Top", -264, -262, 21, 28, 30, 38, CAVE_CHASM, Enum.Material.Rock)

	-- North Takeoff Ledge (Z = 4..15, top Y = 10) + raised takeoff rock block!
	box("R3_LedgeNorth", -298, -264, 0, 10, 4, 15, CAVE_CHASM, Enum.Material.Slate)
	box("R3_JumpBlock", -284, -278, 10, 11.2, 12.2, 15.0, CAVE_CHASM_DARK, Enum.Material.Rock)
	-- Deep Chasm Pit Floor (Z = 15..29, top Y = 2)
	box("R3_PitFloor", -298, -264, -2, 2, 15, 29, CAVE_CHASM_DARK, Enum.Material.Rock)
	-- Kid-friendly Safety Recovery Ramp along the West pit wall (climb back up to North Ledge if anyone misses Dive!)
	makeWedge(cave, "R3_RecoveryRamp", Vector3.new(6.0, 8.0, 13.5), CFrame.new(-294.5, 6.0, 21.75), CAVE_CHASM, Enum.Material.Slate)
	-- South Landing Ledge (Z = 29..40, top Y = 10)
	box("R3_LedgeSouth", -298, -264, 0, 10, 29, 40, CAVE_CHASM, Enum.Material.Slate)

	addCaveTutorialSign(
		cave,
		"Sign_DiveGap",
		Vector3.new(0.35, 3.6, 6.8),
		CFrame.new(-264.3, 15.2, 11.4),
		Enum.NormalId.Left,
		"Press 'Q' in\nmid-air to dive\nacross the gap."
	)
	-- Cool atmospheric lights illuminating the stone chasm
	addWallTorch(cave, Vector3.new(-274, 14.5, 14.2), 34, 1.3)
	addWallTorch(cave, Vector3.new(-274, 14.5, 30.0), 34, 1.3)
	local chasmSkyLight = makePart(cave, "ChasmLight", Vector3.new(6, 0.6, 6), CFrame.new(-281, 27.6, 22), Color3.fromRGB(168, 214, 246), Enum.Material.Neon, false)
	local cpl = Instance.new("PointLight")
	cpl.Color = Color3.fromRGB(168, 214, 246)
	cpl.Brightness = 1.4
	cpl.Range = 40
	cpl.Shadows = false
	cpl.Parent = chasmSkyLight

	-- ---------------------------------------------------------------- Room 4: Ledge Wall-Climb / Mantle Chamber (X=-264..-234, Z=+28..+40)
	-- Lower area (X=-264..-248, floor Y=10) + 9-stud Climbable Cliff Ledge (X=-248..-234, top Y=19)
	box("R4_LowFloor", -264, -248, 6, 10, 28, 42, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	local climbLedge = box("R4_ClimbLedge", -248, -234, 6, 19, 28, 42, CAVE_SAND, Enum.Material.Sandstone)
	climbLedge:SetAttribute("NoParkour", false)
	box("R4_Ceiling", -264, -232, 31, 35, 26, 42, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R4_WallS", -264, -232, 10, 31, 40, 42, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_WallE", -234, -232, 10, 31, 26, 42, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_WallN_W", -262, -248, 10, 31, 26, 28, CAVE_SAND, Enum.Material.Sandstone)
	-- North opening from upper ledge (X=-248..-236, Y=19..31) connecting into Room 5 Campfire Chamber!
	box("R4_ConnFloor", -248, -234, 15, 19, 20, 28, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R4_ConnCeil", -248, -234, 31, 35, 20, 28, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R4_ConnWallW", -250, -248, 19, 31, 20, 28, CAVE_SAND, Enum.Material.Sandstone)
	box("R4_ConnWallE", -236, -234, 19, 31, 20, 28, CAVE_SAND, Enum.Material.Sandstone)

	addCaveTutorialSign(
		cave,
		"Sign_Climb",
		Vector3.new(0.35, 3.6, 6.2),
		CFrame.new(-248.2, 14.8, 31.8),
		Enum.NormalId.Left,
		"Jump & hold 'W'\nnear a ledge to\nclimb up!"
	)
	addWallTorch(cave, Vector3.new(-248.6, 15.0, 38.2), 30, 1.2)
	addWallTorch(cave, Vector3.new(-236.5, 24.0, 24.0), 28, 1.1)

	-- ---------------------------------------------------------------- Room 5: Elder-ton's Campfire Chamber (X=-260..-224, Z=-14..+20, Floor Y=19)
	box("R5_Floor", -262, -222, 15, 19, -16, 22, CAVE_SAND_FLOOR, Enum.Material.Sandstone)
	box("R5_Ceiling", -262, -222, 33, 37, -16, 22, CAVE_SAND_DARK, Enum.Material.Sandstone)
	box("R5_WallW", -262, -260, 19, 33, -16, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallN", -262, -222, 19, 33, -16, -14, CAVE_SAND, Enum.Material.Sandstone)
	-- South wall with wide entry from Room 4 upper tunnel (X = -248..-236)
	box("R5_WallS_W", -262, -248, 19, 33, 20, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallS_E", -236, -222, 19, 33, 20, 22, CAVE_SAND, Enum.Material.Sandstone)
	-- East wall with Exit Archway (Z = -2..+8, Y = 19..30) leading into Room 6 Descending Tunnel!
	box("R5_WallE_N", -224, -222, 19, 33, -16, -2, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallE_S", -224, -222, 19, 33, 8, 22, CAVE_SAND, Enum.Material.Sandstone)
	box("R5_WallE_Top", -224, -222, 30, 33, -2, 8, CAVE_SAND, Enum.Material.Sandstone)

	-- Organic angled rock corner pillars giving Room 5 its cozy circular cavern silhouette
	for _, corner in {
		CFrame.new(-258, 26, -12) * CFrame.Angles(0, math.rad(45), 0),
		CFrame.new(-258, 26, 18) * CFrame.Angles(0, math.rad(-45), 0),
		CFrame.new(-226, 26, -12) * CFrame.Angles(0, math.rad(-45), 0),
		CFrame.new(-226, 26, 18) * CFrame.Angles(0, math.rad(45), 0),
	} do
		makePart(cave, "R5_CornerRock", Vector3.new(7.5, 14.2, 4.0), corner, CAVE_SAND_DARK, Enum.Material.Sandstone)
	end

	-- Stacked wooden crates in northwest corner (matching video 00:24)
	makePart(cave, "R5_Crate1", Vector3.new(2.8, 2.8, 2.8), CFrame.new(-254, 20.4, -7), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(cave, "R5_Crate2", Vector3.new(2.6, 2.6, 2.6), CFrame.new(-251, 20.3, -9.5), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(cave, "R5_Crate3", Vector3.new(2.2, 2.2, 2.2), CFrame.new(-253.6, 22.9, -7.4) * CFrame.Angles(0, 0.3, 0), TIMBER_MID, Enum.Material.WoodPlanks)

	-- Crackling Campfire right in the middle of Room 5 (Elder-ton sits right beside it!)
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
	fireLight.Brightness = 1.9
	fireLight.Range = 36
	fireLight.Shadows = false
	fireLight.Parent = ember

	addWallTorch(cave, Vector3.new(-225.2, 24.5, -4.5), 28, 1.0)
	addWallTorch(cave, Vector3.new(-225.2, 24.5, 10.5), 28, 1.0)

	-- Crimson Energy Barrier sealing Exit Archway until player talks to Elder-ton (toggled per-player on client!)
	local barrier = makePart(
		cave,
		"CaveExitBarrier",
		Vector3.new(1.0, 11.0, 10.0),
		CFrame.new(-223.2, 24.5, 3.0),
		Color3.fromRGB(224, 42, 42),
		Enum.Material.ForceField,
		true
	)
	barrier.Transparency = 0.52
	attachSignLabel(barrier, Enum.NormalId.Left, "Speak with\nElder-ton first!", Color3.fromRGB(255, 232, 224))

	-- ---------------------------------------------------------------- Room 6: Descending Stone Exit Tunnel (X=-224..-194, Z=-3..+9, Y=19 -> 3.6)
	-- Smooth walkable ramp sloping cleanly from (-224, 19.0) down to (-194, 3.6) (drop = 15.4, run = 30)
	local runLen = 30.0
	local dropH = 15.4
	local slopeLen = math.sqrt(runLen * runLen + dropH * dropH)
	local slopeAng = math.atan2(dropH, runLen)
	local rampMidX = -209.0
	local rampMidY = (19.0 + 3.6) * 0.5 - 0.5

	makePart(
		cave,
		"R6_ExitRamp",
		Vector3.new(slopeLen + 1.5, 1.2, 12.0),
		CFrame.new(rampMidX, rampMidY, 3.0) * CFrame.Angles(0, 0, -slopeAng),
		CAVE_CHASM_DARK,
		Enum.Material.Slate,
		true
	)
	-- Cosmetic stone stair ridges along ramp (CanCollide = false so sprinting/rolling never snags!)
	for step = 1, 14 do
		local t = step / 15
		local sx = -224 + runLen * t
		local sy = 19.0 - dropH * t
		makePart(cave, "R6_Step" .. tostring(step), Vector3.new(2.2, 0.35, 11.4), CFrame.new(sx, sy - 0.1, 3.0), COBBLE_MAIN, Enum.Material.Cobblestone, false)
	end
	-- Solid tunnel side walls & sloping ceiling framing the bright sunlit exit ahead!
	box("R6_WallN", -224, -193, 2, 34, -5, -3, CAVE_SAND_DARK, Enum.Material.Rock)
	box("R6_WallS", -224, -193, 2, 34, 9, 11, CAVE_SAND_DARK, Enum.Material.Rock)
	makePart(
		cave,
		"R6_Ceiling",
		Vector3.new(slopeLen + 4, 4.0, 16.0),
		CFrame.new(rampMidX, rampMidY + 12.5, 3.0) * CFrame.Angles(0, 0, -slopeAng),
		CAVE_SAND_DARK,
		Enum.Material.Rock,
		true
	)
	addWallTorch(cave, Vector3.new(-214, 19.5, -2.5), 28, 1.2)
	addWallTorch(cave, Vector3.new(-203, 13.5, 8.5), 28, 1.2)

	-- ---------------------------------------------------------------- Exterior Cliff Mountain Shell (visible when looking back from Sunlit Prairie!)
	-- Tall Pilgrammed blocky cliff surrounding the Cave Mouth at X = -194 (open doorway Z = -3..+9, Y = 3.6..15.5)
	box("CliffFaceN", -204, -192, 0, 38, -56, -3, CLIFF_ROCK, Enum.Material.Rock)
	box("CliffFaceS", -204, -192, 0, 38, 9, 56, CLIFF_ROCK, Enum.Material.Rock)
	box("CliffArchTop", -204, -192, 16, 38, -3, 9, CLIFF_ROCK, Enum.Material.Rock)
	-- Grassy mountain cap over the entire cave massif (no exposed sandstone roofs from outside!)
	box("CliffGrassCap", -356, -191, 37, 41, -58, 58, GRASS_VILLAGE, Enum.Material.Grass)
	box("CliffOuterN", -356, -192, 0, 38, -58, -54, CLIFF_ROCK, Enum.Material.Rock)
	box("CliffOuterS", -356, -192, 0, 38, 54, 58, CLIFF_ROCK, Enum.Material.Rock)
	box("CliffOuterW", -358, -354, 0, 38, -58, 58, CLIFF_ROCK, Enum.Material.Rock)

	cave.Parent = worldRoot
end

-- ============================================================================
-- SUNLIT PRAIRIE APPROACH (CAVE MOUTH -> HAVENBROOK WEST GATE: 00:44 - 00:50)
-- ============================================================================
local function buildSunlitPrairie(worldRoot: Folder)
	local prairie = Instance.new("Model")
	prairie.Name = "SunlitPrairie"
	prairie.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Base green grassland connecting cliff (-198) straight to Havenbrook Village (-94), top Y = 0.6
	makePart(prairie, "PrairieLawn", Vector3.new(108, 4, 124), CFrame.new(-146, -1.4, 0), GRASS_VILLAGE, Enum.Material.Grass)
	makePart(prairie, "PrairieCliffTrim", Vector3.new(110, 2.4, 126), CFrame.new(-146, -2.5, 0), COBBLE_DARK, Enum.Material.Slate)

	-- Elevated grassy hillside terrace directly outside the Cave Mouth (X = -196..-174, top Y = 3.6)
	makePart(prairie, "CaveMouthTerrace", Vector3.new(24, 3.0, 56), CFrame.new(-184, 2.1, 2), GRASS_VILLAGE, Enum.Material.Grass)
	-- Wide smooth grassy ramp sloping down toward Havenbrook Village (X = -172..-158, Y = 3.6 -> 0.6)
	makeWedge(prairie, "PrairieSlope", Vector3.new(56, 3.0, 14), CFrame.new(-165, 2.1, 2) * CFrame.Angles(0, math.rad(-90), 0), GRASS_VILLAGE, Enum.Material.Grass)

	-- Dirt trail from the ramp foot straight into Havenbrook West Village Gate!
	makePart(prairie, "PrairieDirtRoad", Vector3.new(72, 0.20, 14), CFrame.new(-128, 0.62, 0), DIRT_PATH, Enum.Material.Ground)

	-- Charming wooden fences along the hillside & trail (matching video 00:45-00:48!)
	buildWoodenFenceRun(prairie, Vector3.new(-174, 3.6, -14), Vector3.new(-174, 3.6, -4))
	buildWoodenFenceRun(prairie, Vector3.new(-174, 3.6, 10), Vector3.new(-174, 3.6, 22))
	buildWoodenFenceRun(prairie, Vector3.new(-156, 0.6, -10), Vector3.new(-106, 0.6, -10))
	buildWoodenFenceRun(prairie, Vector3.new(-156, 0.6, 10), Vector3.new(-106, 0.6, 10))

	-- Small rustic cave-watch wooden shack beside the cliff exit (matching video 00:46!)
	local shackCF = CFrame.new(-182, 3.6, -18)
	makePart(prairie, "ShackBody", Vector3.new(9, 6.4, 8), shackCF * CFrame.new(0, 3.2, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(prairie, "ShackRoof", Vector3.new(10.5, 1.2, 9.5), shackCF * CFrame.new(0, 7.0, 0), TIMBER_DARK, Enum.Material.Slate)
	makePart(prairie, "ShackWindow", Vector3.new(0.3, 1.8, 1.8), shackCF * CFrame.new(4.55, 3.6, 0), Color3.fromRGB(255, 194, 96), Enum.Material.Neon, false)

	-- Wooden road signpost pointing straight to Havenbrook Village
	makePart(prairie, "SignPost", Vector3.new(0.5, 5.4, 0.5), CFrame.new(-154, 3.3, -8.5), TIMBER_DARK, Enum.Material.Wood)
	local signBoard = makePart(prairie, "SignBoard", Vector3.new(5.2, 1.4, 0.3), CFrame.new(-154, 5.2, -8.5) * CFrame.Angles(0, math.rad(-25), 0), SIGN_WOOD, Enum.Material.WoodPlanks, false)
	attachSignLabel(signBoard, Enum.NormalId.Front, "HAVENBROOK ->", Color3.fromRGB(255, 238, 186))

	-- Pilgrammed box-canopy trees & boulders framing the vista toward Havenbrook Village
	local prairieTrees: { { pos: Vector3, h: number, wide: boolean } } = {
		{ pos = Vector3.new(-178, 3.6, 20), h = 13, wide = true },
		{ pos = Vector3.new(-144, 0.6, -34), h = 14, wide = false },
		{ pos = Vector3.new(-140, 0.6, 36), h = 13, wide = true },
		{ pos = Vector3.new(-116, 0.6, -36), h = 12, wide = true },
		{ pos = Vector3.new(-118, 0.6, 34), h = 14, wide = false },
	}
	for _, t in prairieTrees do
		buildPilgrammedTree(prairie, t.pos, t.h, t.wide)
	end

	addLantern(prairie, Vector3.new(-158, 0.6, -8.5))
	addLantern(prairie, Vector3.new(-126, 0.6, 8.5))
	addLantern(prairie, Vector3.new(-102, 0.6, -8.5))

	prairie.Parent = worldRoot
end

-- Cozy Wooden-Plank THE INN (with 3 red-quilt beds inside!)
local function buildVillageInn(worldRoot: Folder): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "HavenbrookInn"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local centerCF = CFrame.new(-42, 0.6, -35) * CFrame.Angles(0, math.rad(180), 0)
	local w, h, d = 28, 11, 20

	makePart(m, "Foundation", Vector3.new(w + 1.6, 0.8, d + 1.6), centerCF * CFrame.new(0, 0.4, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "InnWoodFloor", Vector3.new(w - 0.6, 0.25, d - 0.6), centerCF * CFrame.new(0, 0.88, 0), TIMBER_LIGHT, Enum.Material.WoodPlanks)

	local wallY = 0.8 + h * 0.5
	makePart(m, "WallBack", Vector3.new(w, h, 1.0), centerCF * CFrame.new(0, wallY, d * 0.5 - 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallLeft", Vector3.new(1.0, h, d), centerCF * CFrame.new(-w * 0.5 + 0.5, wallY, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallRight", Vector3.new(1.0, h, d), centerCF * CFrame.new(w * 0.5 - 0.5, wallY, 0), TIMBER_MID, Enum.Material.WoodPlanks)

	local doorW = 8.0
	local sideW = (w - doorW) * 0.5
	makePart(m, "WallFrontL", Vector3.new(sideW, h, 1.0), centerCF * CFrame.new(-(w * 0.5 - sideW * 0.5), wallY, -d * 0.5 + 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontR", Vector3.new(sideW, h, 1.0), centerCF * CFrame.new(w * 0.5 - sideW * 0.5, wallY, -d * 0.5 + 0.5), TIMBER_MID, Enum.Material.WoodPlanks)
	makePart(m, "DoorHeader", Vector3.new(doorW + 0.6, 2.4, 1.1), centerCF * CFrame.new(0, 0.8 + h - 1.2, -d * 0.5 + 0.5), TIMBER_DARK, Enum.Material.Wood)

	local sign = makePart(m, "InnSign", Vector3.new(9.0, 2.0, 0.4), centerCF * CFrame.new(0, 0.8 + h - 0.8, -d * 0.5 - 0.25), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Front, "THE INN", Color3.fromRGB(255, 232, 168))

	for _, cx in { -w * 0.5 + 0.3, w * 0.5 - 0.3 } do
		for _, cz in { -d * 0.5 + 0.3, d * 0.5 - 0.3 } do
			makePart(m, "Beam", Vector3.new(0.95, h + 0.4, 0.95), centerCF * CFrame.new(cx, wallY, cz), TIMBER_DARK, Enum.Material.Wood)
		end
		local win = makePart(m, "Window", Vector3.new(0.3, 3.0, 3.6), centerCF * CFrame.new(cx, wallY + 0.5, 0), Color3.fromRGB(255, 224, 146), Enum.Material.Neon, false)
		win.Transparency = 0.15
	end

	local roofTopY = 0.8 + h
	makeWedge(m, "RoofL", Vector3.new(d + 2.6, 4.8, w * 0.5 + 1.5), centerCF * CFrame.new(-w * 0.25 - 0.3, roofTopY + 2.3, 0) * CFrame.Angles(0, math.rad(90), 0), ROOF_TERRACOTTA, Enum.Material.Slate)
	makeWedge(m, "RoofR", Vector3.new(d + 2.6, 4.8, w * 0.5 + 1.5), centerCF * CFrame.new(w * 0.25 + 0.3, roofTopY + 2.3, 0) * CFrame.Angles(0, math.rad(-90), 0), ROOF_TERRACOTTA, Enum.Material.Slate)
	makePart(m, "RoofRidge", Vector3.new(0.8, 0.8, d + 2.8), centerCF * CFrame.new(0, roofTopY + 4.7, 0), TIMBER_DARK, Enum.Material.Wood)

	local ceilLamp = makePart(m, "InnLamp", Vector3.new(1.2, 1.0, 1.2), centerCF * CFrame.new(0, roofTopY - 1.2, 0), Color3.fromRGB(255, 226, 152), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 214, 140)
	pl.Brightness = 1.6
	pl.Range = 28
	pl.Shadows = false
	pl.Parent = ceilLamp

	local function makeBed(name: string, pos: Vector3, withPrompt: boolean, bedDisplayName: string): ProximityPrompt?
		local cf = CFrame.new(pos.X, 1.0, pos.Z)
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
	makeBed("GuestBedA", Vector3.new(-35, 1.0, -39), false, "")
	makeBed("GuestBedB", Vector3.new(-52, 1.0, -39), false, "")

	m.Parent = worldRoot
	return primaryPrompt :: ProximityPrompt
end

local function buildCabinetStation(worldRoot: Folder): ProximityPrompt
	local spec = WorldZones.Stations.Cabinet
	local m = Instance.new("Model")
	m.Name = "HavenbrookCabinet"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(spec.position.X, 0.6, spec.position.Z)
	makePart(m, "Base", Vector3.new(5.6, 0.5, 3.0), cf * CFrame.new(0, 0.25, 0), TIMBER_DARK, Enum.Material.Wood)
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

	m.Parent = worldRoot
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

local function buildShopStall(worldRoot: Folder): ProximityPrompt
	local spec = WorldZones.Stations.Shop
	local m = Instance.new("Model")
	m.Name = "MiloGearShop"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(spec.position.X, 0.6, spec.position.Z) * CFrame.Angles(0, math.rad(spec.yawDeg or 0), 0)
	makePart(m, "FloorDeck", Vector3.new(14, 0.5, 9), cf * CFrame.new(0, 0.25, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	local counter = makePart(m, "Counter", Vector3.new(12, 3.0, 2.2), cf * CFrame.new(0, 2.0, -2.4), TIMBER_DARK, Enum.Material.Wood)
	for _, px in { -6.0, 6.0 } do
		for _, pz in { -3.6, 3.6 } do
			makePart(m, "Post", Vector3.new(0.65, 9.2, 0.65), cf * CFrame.new(px, 5.0, pz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	for i = -2, 2 do
		local col = if (i % 2 == 0) then Color3.fromRGB(178, 56, 52) else Color3.fromRGB(238, 228, 206)
		makePart(m, "Awning" .. tostring(i), Vector3.new(2.6, 0.5, 9.8), cf * CFrame.new(i * 2.6, 9.6, 0) * CFrame.Angles(math.rad(8), 0, 0), col, Enum.Material.Fabric)
	end
	local sign = makePart(m, "ShopSign", Vector3.new(8.5, 1.8, 0.35), cf * CFrame.new(0, 8.2, -3.9), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Front, "GEAR SHOP", Color3.fromRGB(255, 224, 118))

	for px = -3.4, -1.6, 0.9 do
		makePart(m, "DisplayPotion", Vector3.new(0.45, 0.85, 0.45), cf * CFrame.new(px, 3.9, -2.4), Color3.fromRGB(238, 54, 68), Enum.Material.Neon, false)
	end
	makePart(m, "DisplayCopperBlade", Vector3.new(2.8, 0.25, 0.55), cf * CFrame.new(2.6, 3.65, -2.4), Color3.fromRGB(224, 128, 68), Enum.Material.Metal, false)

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

	m.Parent = worldRoot
	return prompt
end

local function buildBankStation(worldRoot: Folder): ProximityPrompt
	local spec = WorldZones.Stations.Bank
	local m = Instance.new("Model")
	m.Name = "HavenbrookBank"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(spec.position.X, 0.6, spec.position.Z) * CFrame.Angles(0, math.rad(spec.yawDeg or 0), 0)
	makePart(m, "Foundation", Vector3.new(18, 0.8, 12), cf * CFrame.new(0, 0.4, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "WallBack", Vector3.new(17, 10, 1.0), cf * CFrame.new(0, 5.8, 5.2), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "WallL", Vector3.new(1.0, 10, 11), cf * CFrame.new(-8.0, 5.8, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "WallR", Vector3.new(1.0, 10, 11), cf * CFrame.new(8.0, 5.8, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "Roof", Vector3.new(19, 1.4, 13), cf * CFrame.new(0, 11.4, 0), ROOF_SLATE, Enum.Material.Slate)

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

	m.Parent = worldRoot
	return prompt
end

local function buildHeroStatue(worldRoot: Folder)
	local m = Instance.new("Model")
	m.Name = "HavenbrookHeroStatue"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(-22, 0.6, 0) * CFrame.Angles(0, math.rad(-90), 0)
	makePart(m, "PedestalBase", Vector3.new(9.2, 1.2, 9.2), cf * CFrame.new(0, 0.6, 0), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(m, "PedestalMid", Vector3.new(6.8, 3.4, 6.8), cf * CFrame.new(0, 2.9, 0), WALL_STONE, Enum.Material.Cobblestone)
	makePart(m, "PedestalCap", Vector3.new(7.4, 0.7, 7.4), cf * CFrame.new(0, 4.95, 0), COBBLE_MAIN, Enum.Material.Slate)

	local stCol = Color3.fromRGB(162, 166, 172)
	makePart(m, "Legs", Vector3.new(2.8, 3.2, 1.8), cf * CFrame.new(0, 6.9, 0), stCol, Enum.Material.Slate)
	makePart(m, "Torso", Vector3.new(3.2, 3.4, 1.9), cf * CFrame.new(0, 10.2, 0), stCol, Enum.Material.Slate)
	makePart(m, "Head", Vector3.new(2.0, 2.0, 2.0), cf * CFrame.new(0, 12.9, 0), stCol, Enum.Material.Slate)
	makePart(m, "ArmL", Vector3.new(1.3, 3.2, 1.4), cf * CFrame.new(-2.25, 10.1, -0.3) * CFrame.Angles(math.rad(16), 0, 0), stCol, Enum.Material.Slate)
	makePart(m, "ArmR", Vector3.new(1.3, 3.2, 1.4), cf * CFrame.new(2.25, 10.1, -0.3) * CFrame.Angles(math.rad(16), 0, 0), stCol, Enum.Material.Slate)
	makePart(m, "StatueBlade", Vector3.new(0.65, 6.8, 0.32), cf * CFrame.new(0, 8.6, -1.6), Color3.fromRGB(190, 194, 200), Enum.Material.Slate)
	makePart(m, "StatueGuard", Vector3.new(2.4, 0.45, 0.55), cf * CFrame.new(0, 11.4, -1.6), COBBLE_DARK, Enum.Material.Slate)

	m.Parent = worldRoot
end

local function buildMirrorModel(parent: Instance, def: WorldZones.MirrorDef): ProximityPrompt
	local m = Instance.new("Model")
	m.Name = "MirrorShrine_" .. def.id
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local basePos = Vector3.new(def.interactPos.X, 0.6, def.interactPos.Z)
	local cf = CFrame.new(basePos) * CFrame.Angles(0, math.rad(if def.unlockedByDefault then -35 else -145), 0)

	makePart(m, "Plinth", Vector3.new(7.4, 0.9, 7.4), cf * CFrame.new(0, 0.45, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(m, "Step", Vector3.new(5.4, 0.6, 5.4), cf * CFrame.new(0, 1.2, 0), COBBLE_DARK, Enum.Material.Slate)
	makePart(m, "FrameL", Vector3.new(0.65, 6.2, 0.7), cf * CFrame.new(-2.1, 4.5, 0), Color3.fromRGB(54, 58, 70), Enum.Material.Metal)
	makePart(m, "FrameR", Vector3.new(0.65, 6.2, 0.7), cf * CFrame.new(2.1, 4.5, 0), Color3.fromRGB(54, 58, 70), Enum.Material.Metal)
	makePart(m, "FrameTop", Vector3.new(5.2, 0.85, 0.8), cf * CFrame.new(0, 7.6, 0), Color3.fromRGB(72, 82, 102), Enum.Material.Metal)
	local glass = makePart(m, "MirrorGlass", Vector3.new(3.6, 5.8, 0.3), cf * CFrame.new(0, 4.5, 0), Color3.fromRGB(132, 226, 255), Enum.Material.Neon, false)
	glass.Transparency = 0.24

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(142, 228, 255)
	pl.Brightness = 1.5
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
			d.CFrame = d.CFrame + Vector3.new(-165, 0, -220)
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
		baseplate.Position = Vector3.new(0, -14, 0)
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

	-- 1. Surrounding Coastal Sea spanning the full Cave Mountain -> Sunlit Prairie -> Village -> Bandit Meadows island
	makePart(worldRoot, "CoastalSea", Vector3.new(900, 2, 620), CFrame.new(-70, -1.6, 0), WATER_BLUE, Enum.Material.SmoothPlastic)

	-- 2. Multi-Room Echoing Grotto (Rooms 1-6) + Western Cliff Mountain
	buildMultiRoomStarterCave(worldRoot)

	-- 3. Sunlit Prairie Approach between Cave Exit (-194) & Havenbrook Village West Gate (-94)
	buildSunlitPrairie(worldRoot)

	-- 4. Walled Havenbrook Village Island Ground (X = -94..+28, Z = -62..+62, Top Y = 0.6)
	makePart(worldRoot, "VillageLawn", Vector3.new(124, 4, 124), CFrame.new(-33, -1.4, 0), GRASS_VILLAGE, Enum.Material.Grass)
	makePart(worldRoot, "VillageCliffTrim", Vector3.new(126, 2.4, 126), CFrame.new(-33, -2.5, 0), COBBLE_DARK, Enum.Material.Slate)

	makePart(worldRoot, "RoadFromWestGate", Vector3.new(74, 0.22, 14), CFrame.new(-58, 0.62, 0), DIRT_PATH, Enum.Material.Ground)
	makePart(worldRoot, "PlazaCobble", Vector3.new(44, 0.24, 40), CFrame.new(-14, 0.63, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(worldRoot, "RoadEastToBridge", Vector3.new(28, 0.24, 14), CFrame.new(15, 0.63, 0), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(worldRoot, "RoadToInn", Vector3.new(16, 0.22, 22), CFrame.new(-42, 0.61, -15), DIRT_PATH, Enum.Material.Ground)
	makePart(worldRoot, "RoadToShop", Vector3.new(14, 0.22, 24), CFrame.new(-54, 0.61, 14), DIRT_PATH, Enum.Material.Ground)
	makePart(worldRoot, "RoadToBank", Vector3.new(16, 0.22, 24), CFrame.new(-34, 0.61, 24), COBBLE_MAIN, Enum.Material.Cobblestone)
	makePart(worldRoot, "DummyYardPad", Vector3.new(26, 0.22, 18), CFrame.new(2, 0.62, 35), DIRT_PATH, Enum.Material.Ground)

	-- 5. Stone Village Perimeter Walls + Grand West Gate (from Prairie) + Grand East Gate (to Bandit Meadows)
	local wallsModel = Instance.new("Model")
	wallsModel.Name = "VillagePerimeterWalls"
	wallsModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	buildStoneWallSegment(wallsModel, "WallNorth", Vector3.new(-33, 5.2, -59), Vector3.new(122, 9.4, 3.2), "X")
	buildStoneWallSegment(wallsModel, "WallSouth", Vector3.new(-33, 5.2, 59), Vector3.new(122, 9.4, 3.2), "X")
	-- West walls flanking the 16-stud West Village Gate (from Sunlit Prairie!)
	buildStoneWallSegment(wallsModel, "WallWestN", Vector3.new(-93, 5.2, -34), Vector3.new(3.2, 9.4, 52), "Z")
	buildStoneWallSegment(wallsModel, "WallWestS", Vector3.new(-93, 5.2, 34), Vector3.new(3.2, 9.4, 52), "Z")
	makePart(wallsModel, "WestGatePillarN", Vector3.new(5.2, 13.5, 5.2), CFrame.new(-93, 7.2, -9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "WestGatePillarS", Vector3.new(5.2, 13.5, 5.2), CFrame.new(-93, 7.2, 9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "WestGateBeam", Vector3.new(4.4, 2.8, 22.0), CFrame.new(-93, 12.6, 0), TIMBER_DARK, Enum.Material.Wood)
	local westSign = makePart(wallsModel, "WestGateSign", Vector3.new(0.4, 2.1, 13.5), CFrame.new(-95.4, 12.6, 0), TIMBER_MID, Enum.Material.Wood, false)
	attachSignLabel(westSign, Enum.NormalId.Left, "HAVENBROOK VILLAGE", Color3.fromRGB(255, 232, 148))

	-- East walls flanking the 16-stud East Village Gate onto Havenbrook Bridge!
	buildStoneWallSegment(wallsModel, "WallEastN", Vector3.new(26, 5.2, -34), Vector3.new(3.2, 9.4, 52), "Z")
	buildStoneWallSegment(wallsModel, "WallEastS", Vector3.new(26, 5.2, 34), Vector3.new(3.2, 9.4, 52), "Z")
	makePart(wallsModel, "EastGatePillarN", Vector3.new(5.2, 13.5, 5.2), CFrame.new(26, 7.2, -9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "EastGatePillarS", Vector3.new(5.2, 13.5, 5.2), CFrame.new(26, 7.2, 9.2), COBBLE_DARK, Enum.Material.Cobblestone)
	makePart(wallsModel, "EastGateBeam", Vector3.new(4.4, 2.8, 22.0), CFrame.new(26, 12.6, 0), TIMBER_DARK, Enum.Material.Wood)
	local gateSign = makePart(wallsModel, "GateSign", Vector3.new(0.4, 2.0, 12.0), CFrame.new(23.6, 12.6, 0), TIMBER_MID, Enum.Material.Wood, false)
	attachSignLabel(gateSign, Enum.NormalId.Left, "BANDIT MEADOWS  ->", Color3.fromRGB(255, 214, 126))
	wallsModel.Parent = worldRoot

	-- 6. Fenced Training Dummy Yard & Road Fences
	buildWoodenFenceRun(worldRoot, Vector3.new(-11, 0.6, 44), Vector3.new(15, 0.6, 44))
	buildWoodenFenceRun(worldRoot, Vector3.new(-11, 0.6, 26), Vector3.new(-11, 0.6, 44))
	buildWoodenFenceRun(worldRoot, Vector3.new(15, 0.6, 26), Vector3.new(15, 0.6, 44))
	buildWoodenFenceRun(worldRoot, Vector3.new(-88, 0.6, -9), Vector3.new(-58, 0.6, -9))
	buildWoodenFenceRun(worldRoot, Vector3.new(-88, 0.6, 9), Vector3.new(-66, 0.6, 9))

	-- 7. Village Buildings & Interactive RPG Stations
	local innBedPrompt = buildVillageInn(worldRoot)
	WorldTravelService.BindBedPrompt("havenbrook_inn_bed", innBedPrompt)

	local cabinetPrompt = buildCabinetStation(worldRoot)
	StatEquipmentService.BindCabinetPrompt(cabinetPrompt)

	local shopPrompt = buildShopStall(worldRoot)
	EconomyService.BindShopPrompt(shopPrompt)

	local bankPrompt = buildBankStation(worldRoot)
	EconomyService.BindBankPrompt(bankPrompt)

	buildHeroStatue(worldRoot)

	-- 8. Bandit Meadows Island Ground (X = +48..+184, Z = -74..+74, Top Y = 0.6)
	makePart(worldRoot, "MeadowLawn", Vector3.new(138, 4, 148), CFrame.new(116, -1.4, 0), GRASS_MEADOW, Enum.Material.Grass)
	makePart(worldRoot, "MeadowCliffTrim", Vector3.new(140, 2.4, 150), CFrame.new(116, -2.5, 0), COBBLE_DARK, Enum.Material.Slate)
	makePart(worldRoot, "BanditTrail", Vector3.new(96, 0.18, 14), CFrame.new(94, 0.61, 0), DIRT_PATH, Enum.Material.Ground)
	makePart(worldRoot, "BanditTrailMirror", Vector3.new(12, 0.18, 38), CFrame.new(146, 0.61, -18), DIRT_PATH, Enum.Material.Ground)

	-- 9. Havenbrook Arched Timber Bridge over the creek (X = 28..48, Z = -7..+7)
	local bridge = Instance.new("Model")
	bridge.Name = "HavenbrookBridge"
	bridge.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(bridge, "Deck", Vector3.new(22, 0.8, 12), CFrame.new(38, 1.0, 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makeWedge(bridge, "RampWest", Vector3.new(12, 0.8, 4), CFrame.new(25, 0.9, 0) * CFrame.Angles(0, math.rad(-90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	makeWedge(bridge, "RampEast", Vector3.new(12, 0.8, 4), CFrame.new(51, 0.9, 0) * CFrame.Angles(0, math.rad(90), 0), TIMBER_MID, Enum.Material.WoodPlanks)
	for _, bz in { -5.6, 5.6 } do
		makePart(bridge, "Rail", Vector3.new(22, 0.45, 0.45), CFrame.new(38, 2.7, bz), TIMBER_DARK, Enum.Material.Wood)
		for _, bx in { 28, 38, 48 } do
			makePart(bridge, "Post", Vector3.new(0.65, 2.6, 0.65), CFrame.new(bx, 2.0, bz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	bridge.Parent = worldRoot

	-- 10. Lanterns, Trees & Landmarks
	addLantern(worldRoot, Vector3.new(-8, 0.6, -12))
	addLantern(worldRoot, Vector3.new(-8, 0.6, 12))
	addLantern(worldRoot, Vector3.new(18, 0.6, -9))
	addLantern(worldRoot, Vector3.new(-32, 0.6, -18))
	addLantern(worldRoot, Vector3.new(56, 0.6, -8))
	addLantern(worldRoot, Vector3.new(-74, 0.6, -7))

	local treeSpecs: { { pos: Vector3, h: number, wide: boolean } } = {
		{ pos = Vector3.new(-76, 0.6, -42), h = 13, wide = true },
		{ pos = Vector3.new(-76, 0.6, 44), h = 14, wide = false },
		{ pos = Vector3.new(-6, 0.6, -46), h = 13, wide = true },
		{ pos = Vector3.new(16, 0.6, 46), h = 12, wide = false },
		{ pos = Vector3.new(-58, 0.6, 44), h = 13, wide = true },
		{ pos = Vector3.new(72, 0.6, -46), h = 14, wide = true },
		{ pos = Vector3.new(96, 0.6, 48), h = 15, wide = false },
		{ pos = Vector3.new(138, 0.6, 46), h = 14, wide = true },
		{ pos = Vector3.new(166, 0.6, -10), h = 13, wide = false },
		{ pos = Vector3.new(124, 0.6, -50), h = 14, wide = true },
		{ pos = Vector3.new(162, 0.6, 32), h = 14, wide = false },
	}
	for _, t in treeSpecs do
		buildPilgrammedTree(worldRoot, t.pos, t.h, t.wide)
	end

	local props: { { size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material } } = {
		{ size = Vector3.new(7, 3.6, 6), cf = CFrame.new(94, 2.2, -26) * CFrame.Angles(0, 0.4, 0), col = COBBLE_DARK, mat = Enum.Material.Slate },
		{ size = Vector3.new(6.5, 3.2, 5.5), cf = CFrame.new(122, 2.0, 28) * CFrame.Angles(0, -0.5, 0), col = COBBLE_DARK, mat = Enum.Material.Slate },
		{ size = Vector3.new(2.6, 2.4, 2.6), cf = CFrame.new(76, 1.8, 22), col = TIMBER_MID, mat = Enum.Material.WoodPlanks },
		{ size = Vector3.new(2.4, 2.2, 2.4), cf = CFrame.new(112, 1.7, -18), col = TIMBER_MID, mat = Enum.Material.WoodPlanks },
		{ size = Vector3.new(2.6, 2.4, 2.6), cf = CFrame.new(-70, 1.8, -14), col = TIMBER_MID, mat = Enum.Material.WoodPlanks },
	}
	for i, pr in props do
		makePart(worldRoot, "Prop" .. tostring(i), pr.size, pr.cf, pr.col, pr.mat)
	end

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Density = 0.14
		atmo.Haze = 0.18
	end

	for mirrorId, mirrorDef in WorldZones.Mirrors do
		local prompt = buildMirrorModel(worldRoot, mirrorDef)
		WorldTravelService.BindMirrorPrompt(mirrorId, prompt)
	end

	worldRoot.Parent = workspace
end

return StarterWorldBuilder
