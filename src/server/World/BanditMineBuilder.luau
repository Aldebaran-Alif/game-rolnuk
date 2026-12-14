--!strict
-- Subterranean Pilgrammed-Style Bandit Mine & Bandit King's Den Builder (pilgrammed-world / make-map):
--   Carved seamlessly behind the Prairie's NE Bandit Den Archway (X = 288, Y = 14.0, Z = -172)
--   inside the towering Forest West Ridge & NW Mega-Cliff massif (strictly above Y = 16.5 east of X = 340
--   so zero overlap with ForestCentralCoreFloor Y = -4..16 or CoastalSea Y = -1.6!).
--
--   Walkthrough Flow (zero Z-fighting, zero void seams, smooth R6 walking/jumping):
--     1. Bandit Den Entrance Portal (X = 286..316, Z = -182..-162, Y = 14.0 -> 18.0)
--     2. Main Mine Gallery (X = 316..348, Z = -186..-292, undulating stepped elevation Y = 18 -> 23 -> 26 -> 29)
--        + Mining Branch 1: Eastern Copper Pocket (X = 348..388, Z = -204..-236, Y = 23 -> 26)
--        + Mining Branch 2: Deep Iron Vein Alcove (X = 348..396, Z = -260..-296, Y = 29 -> 31)
--     3. Chasm Suspension Bridge & Descending Passage (X = 314..384, Z = -292..-364, Y = 29 -> 24 -> 19)
--        + Walkable Ravine Floor (Y = 17.5) with rock escape ramp back up to Y = 24 (zero soft-locks!)
--     4. Bandit King's Den Circular Boss Arena (center X = 362, Z = -404, floor Y = 19.0, radius 40 studs)
--        + 16-sided stepped cavern walls & domed ceiling (Y = 38..52), 6 blazing stone braziers,
--          raised Bandit King's Throne Dais, glittering treasure hoards, crates/barrels & deep Iron Ore alcoves!

local CollectionService = game:GetService("CollectionService")

local BanditMineBuilder = {}

export type OreTier = "Stone" | "Copper" | "Iron"
export type OreSite = {
	pos: Vector3,
	tier: OreTier,
	yawDeg: number,
}

-- Warm-dark Pilgrammed cavern stone & weathered timber palette
local ROCK_SHELL = Color3.fromRGB(52, 48, 46)
local ROCK_WALL = Color3.fromRGB(68, 62, 58)
local ROCK_STEP = Color3.fromRGB(84, 76, 68)
local ROCK_FLOOR = Color3.fromRGB(74, 68, 62)
local ROCK_DIRT = Color3.fromRGB(92, 74, 56)
local ROCK_CEIL = Color3.fromRGB(58, 52, 48)
local CLIFF_EXT = Color3.fromRGB(62, 72, 80)
local CLIFF_GRASS = Color3.fromRGB(48, 86, 46)
local TIMBER_DARK = Color3.fromRGB(62, 44, 30)
local TIMBER_MID = Color3.fromRGB(94, 68, 46)
local TIMBER_PLANK = Color3.fromRGB(112, 82, 54)
local IRON_DARK = Color3.fromRGB(54, 58, 64)
local GOLD_COIN = Color3.fromRGB(204, 156, 44)
local GOLD_BRIGHT = Color3.fromRGB(224, 178, 56)
local BANNER_RED = Color3.fromRGB(156, 38, 36)
local FLAME_CORE = Color3.fromRGB(255, 168, 64)
local LANTERN_GLOW = Color3.fromRGB(255, 212, 118)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local ORE_SITES: { OreSite } = {
	-- Entrance Vestibule & Lower Gallery (Starter Stone deposits)
	{ pos = Vector3.new(321, 18.0, -163.5), tier = "Stone", yawDeg = 20 },
	{ pos = Vector3.new(342, 18.0, -179.5), tier = "Stone", yawDeg = -40 },
	{ pos = Vector3.new(320.5, 18.0, -193), tier = "Stone", yawDeg = 65 },
	{ pos = Vector3.new(343.5, 23.0, -214), tier = "Stone", yawDeg = -110 },
	{ pos = Vector3.new(320.5, 23.0, -222), tier = "Stone", yawDeg = 35 },
	{ pos = Vector3.new(320.5, 26.0, -242), tier = "Stone", yawDeg = 80 },
	{ pos = Vector3.new(343.5, 29.0, -280), tier = "Stone", yawDeg = -55 },

	-- Main Gallery + Branch 1: Eastern Copper Pocket (Y = 23..26)
	{ pos = Vector3.new(321, 23.0, -206), tier = "Copper", yawDeg = 15 },
	{ pos = Vector3.new(358, 23.0, -209), tier = "Copper", yawDeg = -25 },
	{ pos = Vector3.new(380, 26.0, -210.5), tier = "Copper", yawDeg = 135 },
	{ pos = Vector3.new(382, 26.0, -229.5), tier = "Copper", yawDeg = -145 },
	{ pos = Vector3.new(372, 26.0, -231.5), tier = "Stone", yawDeg = 45 },
	{ pos = Vector3.new(343, 26.0, -246), tier = "Copper", yawDeg = -90 },
	{ pos = Vector3.new(320.5, 29.0, -271), tier = "Copper", yawDeg = 50 },

	-- Branch 2: Deep Eastern Iron Vein Alcove (Y = 29..31)
	{ pos = Vector3.new(360, 29.0, -265.5), tier = "Copper", yawDeg = 25 },
	{ pos = Vector3.new(386, 31.0, -267.5), tier = "Iron", yawDeg = -120 },
	{ pos = Vector3.new(390, 31.0, -284.5), tier = "Iron", yawDeg = 155 },
	{ pos = Vector3.new(374, 31.0, -291), tier = "Copper", yawDeg = 70 },

	-- Chasm Floor Secret Veins (Y = 17.5, accessible via ravine rock ramp!)
	{ pos = Vector3.new(372, 17.5, -304), tier = "Iron", yawDeg = -60 },
	{ pos = Vector3.new(368, 17.5, -324), tier = "Iron", yawDeg = 115 },

	-- Bandit King's Den Outer Alcoves (Deep Iron Ore veins at Y = 19.0)
	{ pos = Vector3.new(330, 19.0, -396), tier = "Iron", yawDeg = 35 },
	{ pos = Vector3.new(394, 19.0, -396), tier = "Iron", yawDeg = -45 },
	{ pos = Vector3.new(388, 19.0, -424), tier = "Iron", yawDeg = -135 },
}

function BanditMineBuilder.GetOreSites(): { OreSite }
	return ORE_SITES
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
	p.CastShadow = if castShadow ~= nil then castShadow else false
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
	w.CastShadow = false
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

-- Smooth sloped ramp connecting two cave floor tiers (highDir points toward yHigh)
local function buildRamp(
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
	local dy = math.abs(yHigh - yLow)
	if dy < 0.05 then
		return
	end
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

-- Exact box helper using explicit bounds (x1..x2, y1..y2, z1..z2) to eliminate off-by-half gaps!
local function box(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	y1: number,
	y2: number,
	z1: number,
	z2: number,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean?
): Part
	return makePart(
		parent,
		name,
		Vector3.new(math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1)),
		CFrame.new((x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5),
		col,
		mat,
		canCollide,
		false
	)
end

local function attachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SignText_" .. face.Name
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.12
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

-- Warm flickering wall torch guiding players cleanly through the mine
local function addWallTorch(parent: Instance, pos: Vector3, normalDir: Vector3, brightness: number?, range: number?)
	local look = Vector3.new(normalDir.X, 0, normalDir.Z)
	if look.Magnitude < 1e-4 then
		look = Vector3.new(1, 0, 0)
	else
		look = look.Unit
	end
	local cf = CFrame.lookAt(pos, pos + look)
	makePart(parent, "TorchBracket", Vector3.new(0.45, 0.55, 0.6), cf * CFrame.new(0, 0, -0.1), IRON_DARK, Enum.Material.Metal, false)
	makePart(parent, "TorchStick", Vector3.new(0.32, 2.2, 0.32), cf * CFrame.new(0, 0.65, -0.55) * CFrame.Angles(math.rad(-26), 0, 0), TIMBER_DARK, Enum.Material.Wood, false)
	local ember = makePart(parent, "TorchFlame", Vector3.new(0.55, 0.72, 0.55), cf * CFrame.new(0, 1.75, -1.05), FLAME_CORE, Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 2.0
	fire.Heat = 3.5
	fire.Color = Color3.fromRGB(255, 146, 42)
	fire.SecondaryColor = Color3.fromRGB(255, 224, 112)
	fire.Parent = ember

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 178, 86)
	pl.Brightness = brightness or 1.85
	pl.Range = range or 34
	pl.Shadows = false
	pl.Parent = ember
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
end

-- Hanging warm brass mine lantern suspended from timber support crossbeams
local function addHangingLantern(parent: Instance, anchorPos: Vector3, dropLen: number, brightness: number?, range: number?)
	makePart(parent, "LanternChain", Vector3.new(0.16, dropLen, 0.16), CFrame.new(anchorPos - Vector3.new(0, dropLen * 0.5, 0)), IRON_DARK, Enum.Material.Metal, false)
	local bulbPos = anchorPos - Vector3.new(0, dropLen + 0.5, 0)
	makePart(parent, "LanternCap", Vector3.new(1.05, 0.28, 1.05), CFrame.new(bulbPos + Vector3.new(0, 0.55, 0)), IRON_DARK, Enum.Material.Metal, false)
	local glow = makePart(parent, "LanternCore", Vector3.new(0.72, 0.88, 0.72), CFrame.new(bulbPos), LANTERN_GLOW, Enum.Material.Neon, false)
	makePart(parent, "LanternBase", Vector3.new(0.95, 0.22, 0.95), CFrame.new(bulbPos - Vector3.new(0, 0.52, 0)), IRON_DARK, Enum.Material.Metal, false)

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 198, 108)
	pl.Brightness = brightness or 1.65
	pl.Range = range or 32
	pl.Shadows = false
	pl.Parent = glow
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
end

-- Heavy Pilgrammed mine timber support arch (two stout posts + crossbeam + diagonal knee braces + optional hanging lantern)
local function addMineSupportArch(
	parent: Instance,
	centerPos: Vector3,
	spanWidth: number,
	clearHeight: number,
	yawDeg: number,
	withLantern: boolean?
)
	local cf = CFrame.new(centerPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local halfW = spanWidth * 0.5 - 0.8
	local postW = 1.45

	makePart(parent, "SupportPostL", Vector3.new(postW, clearHeight, postW), cf * CFrame.new(-halfW, clearHeight * 0.5, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "SupportPostR", Vector3.new(postW, clearHeight, postW), cf * CFrame.new(halfW, clearHeight * 0.5, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "SupportBeam", Vector3.new(spanWidth + 1.2, 1.55, 1.65), cf * CFrame.new(0, clearHeight + 0.55, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)

	-- Diagonal timber knee braces
	local braceLen = 4.2
	makePart(
		parent,
		"BraceL",
		Vector3.new(0.85, braceLen, 0.85),
		cf * CFrame.new(-halfW + 1.5, clearHeight - 1.5, 0) * CFrame.Angles(0, 0, math.rad(-42)),
		TIMBER_MID,
		Enum.Material.Wood,
		false
	)
	makePart(
		parent,
		"BraceR",
		Vector3.new(0.85, braceLen, 0.85),
		cf * CFrame.new(halfW - 1.5, clearHeight - 1.5, 0) * CFrame.Angles(0, 0, math.rad(42)),
		TIMBER_MID,
		Enum.Material.Wood,
		false
	)

	if withLantern then
		local lPos = (cf * CFrame.new(0, clearHeight - 0.2, 0)).Position
		addHangingLantern(parent, lPos, 1.8, 1.75, 34)
	end
end

-- Weathered wooden crate & barrel cluster props
local function addCrateBarrelCluster(parent: Instance, pos: Vector3, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "MineCrateA", Vector3.new(2.5, 2.4, 2.5), cf * CFrame.new(0, 1.2, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "MineCrateTrimA", Vector3.new(2.62, 0.28, 2.62), cf * CFrame.new(0, 1.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	makePart(parent, "MineCrateB", Vector3.new(1.9, 1.8, 1.9), cf * CFrame.new(0.15, 3.3, -0.1) * CFrame.Angles(0, 0.42, 0), TIMBER_PLANK, Enum.Material.WoodPlanks, true)

	local barrel = makePart(parent, "MineBarrel", Vector3.new(2.3, 1.75, 1.75), cf * CFrame.new(2.35, 1.15, 0.55) * CFrame.Angles(0, 0, math.rad(90)), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	barrel.Shape = Enum.PartType.Cylinder
	local band = makePart(parent, "BarrelBand", Vector3.new(0.24, 1.82, 1.82), cf * CFrame.new(2.35, 1.15, 0.55) * CFrame.Angles(0, 0, math.rad(90)), IRON_DARK, Enum.Material.Metal, false)
	band.Shape = Enum.PartType.Cylinder
end

-- Wooden minecart prop (optionally tilted/overturned for environmental storytelling!)
local function addMinecart(parent: Instance, pos: Vector3, yawDeg: number, tilted: boolean?)
	local tiltRad = if tilted then math.rad(28) else 0
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), tiltRad)
	makePart(parent, "CartFloor", Vector3.new(3.6, 0.35, 5.0), cf * CFrame.new(0, 1.0, 0), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallL", Vector3.new(0.32, 1.8, 5.0), cf * CFrame.new(-1.68, 2.0, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallR", Vector3.new(0.32, 1.8, 5.0), cf * CFrame.new(1.68, 2.0, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallF", Vector3.new(3.6, 1.8, 0.32), cf * CFrame.new(0, 2.0, -2.36), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallB", Vector3.new(3.6, 1.8, 0.32), cf * CFrame.new(0, 2.0, 2.36), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartOrePile", Vector3.new(2.6, 1.1, 3.4), cf * CFrame.new(0, 2.1, 0), ROCK_STEP, Enum.Material.Rock, false)
	makePart(parent, "CartCopperChunk", Vector3.new(0.95, 0.75, 0.95), cf * CFrame.new(0.45, 2.65, -0.5) * CFrame.Angles(0.3, 0.5, 0.2), Color3.fromRGB(204, 122, 62), Enum.Material.Metal, false)
	for _, wx in { -1.45, 1.45 } do
		for _, wz in { -1.55, 1.55 } do
			local wheel = makePart(parent, "CartWheel", Vector3.new(0.35, 0.95, 0.95), cf * CFrame.new(wx, 0.48, wz), IRON_DARK, Enum.Material.Metal, false)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
end

-- Grand Boss Den stone brazier with roaring orange fire & warm cave light pool
local function addGrandBrazier(parent: Instance, pos: Vector3)
	makePart(parent, "BrazierPedestal", Vector3.new(3.6, 1.4, 3.6), CFrame.new(pos + Vector3.new(0, 0.7, 0)), ROCK_SHELL, Enum.Material.Slate, true)
	makePart(parent, "BrazierStem", Vector3.new(2.4, 2.4, 2.4), CFrame.new(pos + Vector3.new(0, 2.6, 0)), ROCK_WALL, Enum.Material.Rock, true)
	makePart(parent, "BrazierBowl", Vector3.new(3.8, 1.1, 3.8), CFrame.new(pos + Vector3.new(0, 4.3, 0)), IRON_DARK, Enum.Material.Metal, true)
	local core = makePart(parent, "BrazierEmber", Vector3.new(2.5, 0.85, 2.5), CFrame.new(pos + Vector3.new(0, 4.95, 0)), FLAME_CORE, Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 5.2
	fire.Heat = 6.5
	fire.Color = Color3.fromRGB(255, 138, 32)
	fire.SecondaryColor = Color3.fromRGB(255, 224, 96)
	fire.Parent = core

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 168, 72)
	pl.Brightness = 2.65
	pl.Range = 54
	pl.Shadows = false
	pl.Parent = core
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
end

-- Glittering gold coin & treasure chest hoard for Bandit King's Den
local function addTreasureHoard(parent: Instance, pos: Vector3, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "GoldMoundBase", Vector3.new(7.4, 1.1, 5.4), cf * CFrame.new(0, 0.55, 0), GOLD_COIN, Enum.Material.Metal, false)
	makePart(parent, "GoldMoundTop", Vector3.new(4.8, 1.0, 3.6), cf * CFrame.new(0.3, 1.5, -0.2) * CFrame.Angles(0, 0.25, 0), GOLD_BRIGHT, Enum.Material.Metal, false)
	-- Banded wooden treasure chest resting on the coins
	makePart(parent, "ChestBody", Vector3.new(3.2, 1.8, 2.1), cf * CFrame.new(-1.1, 1.8, 0.2) * CFrame.Angles(0, 0.22, 0), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	makePart(parent, "ChestLid", Vector3.new(3.3, 0.72, 2.2), cf * CFrame.new(-1.1, 2.95, 0.2) * CFrame.Angles(0, 0.22, 0), TIMBER_MID, Enum.Material.Wood, true)
	makePart(parent, "ChestClasp", Vector3.new(0.45, 0.65, 2.28), cf * CFrame.new(-1.1, 2.55, 0.2) * CFrame.Angles(0, 0.22, 0), GOLD_BRIGHT, Enum.Material.Metal, false)
end

-- Layered Pilgrammed stepped rock rib lining cave walls (always proud of shell wall to avoid coplanar Z-fighting!)
local function addRockRib(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	y1: number,
	y2: number,
	z1: number,
	z2: number,
	col: Color3?
)
	box(parent, name, x1, x2, y1, y2, z1, z2, col or ROCK_STEP, Enum.Material.Rock, true)
end

function BanditMineBuilder.Build(terrainFolder: Folder, landmarksFolder: Folder)
	local mineModel = Instance.new("Model")
	mineModel.Name = "BanditMineAndKingsDen"
	mineModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local shell = Instance.new("Folder")
	shell.Name = "01_CaveShellAndCliffs"
	shell.Parent = mineModel

	local floors = Instance.new("Folder")
	floors.Name = "02_FloorsAndRamps"
	floors.Parent = mineModel

	local details = Instance.new("Folder")
	details.Name = "03_MineSupportsAndProps"
	details.Parent = mineModel

	-- ============================================================================
	-- 0. EXTERIOR CLIFF FACADE & MOUNTAIN CROWN (fuses seamlessly to Prairie & Forest!)
	--    Covers X = 306..414, Z = -468..-152 with a hollow interior, zero gaps to void!
	-- ============================================================================
	-- Upper mountain crown capping the Main Gallery (Y = 48..76, matching ForestWestGateCliffN_Top!)
	box(shell, "ExtCliff_GalleryCrown", 308, 358, 48.0, 75.0, -310, -152, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_GalleryCrownTurf", 307.4, 358.6, 75.0, 76.4, -310.6, -151.4, CLIFF_GRASS, Enum.Material.Grass, true)
	-- East Forest-facing cliff skirt covering Branches 1 & 2 (X = 358..406, Z = -310..-196, Y = 16.0..48.0)
	box(shell, "ExtCliff_BranchSpurRoof", 356, 408, 42.0, 52.0, -308, -196, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_BranchSpurTurf", 355.5, 408.5, 52.0, 53.3, -308.5, -195.5, CLIFF_GRASS, Enum.Material.Grass, true)
	box(shell, "ExtCliff_BranchSpurWallE", 398, 408, 16.0, 42.0, -308, -196, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_BranchSpurWallS", 356, 408, 16.0, 42.0, -202, -196, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_BranchSpurWallN", 356, 408, 16.0, 42.0, -308, -300, CLIFF_EXT, Enum.Material.Slate, true)
	-- Solid West Prairie-facing cliff facade flanking the cave mouth (X = 306..314, leaving Z = -182..-162, Y = 14..28 OPEN!)
	box(shell, "ExtCliff_WestMouthNorth", 306, 314, 4.0, 48.0, -312, -182, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_WestMouthSouth", 306, 314, 4.0, 48.0, -162, -152, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_WestMouthHeader", 306, 314, 28.0, 48.0, -182, -162, CLIFF_EXT, Enum.Material.Slate, true)
	-- Solid outer perimeter walls enclosing the NW Mega-Cliff (Ravine + Boss Den, X = 310..414, Z = -468..-310, Y = 15..56)
	box(shell, "ExtCliff_NWShellWest", 308, 316, -2.0, 56.0, -468, -310, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_NWShellNorth", 308, 414, -2.0, 56.0, -468, -454, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_NWShellEast", 406, 414, 16.0, 56.0, -454, -308, CLIFF_EXT, Enum.Material.Slate, true)
	-- Under-floor rock foundation below entrance ramp (Prairie side Y = 4..14)
	box(shell, "ExtCliff_MouthFoundation", 304, 344, 4.0, 14.0, -186, -156, ROCK_SHELL, Enum.Material.Rock, true)

	-- ============================================================================
	-- 1. PINTU MASUK: BANDIT MINE & KING'S DEN ARCHWAY (X = 286..316, Z = -182..-162, Y = 14 -> 18)
	-- ============================================================================
	local gateCF = CFrame.new(288, 14.0, -172)
	makePart(details, "DenPillarN", Vector3.new(5.2, 16.0, 5.2), gateCF * CFrame.new(0, 8.0, -9.5), CLIFF_EXT, Enum.Material.Rock, true)
	makePart(details, "DenPillarS", Vector3.new(5.2, 16.0, 5.2), gateCF * CFrame.new(0, 8.0, 9.5), CLIFF_EXT, Enum.Material.Rock, true)
	makePart(details, "DenLintel", Vector3.new(6.2, 4.8, 24.4), gateCF * CFrame.new(0.4, 16.2, 0), CLIFF_EXT, Enum.Material.Rock, true)
	-- Weathered timber mine mouth frame inside the stone arch
	addMineSupportArch(details, Vector3.new(291.5, 14.0, -172), 16.5, 11.8, 90, true)

	local sign = makePart(details, "DenSign", Vector3.new(0.5, 2.6, 15.6), gateCF * CFrame.new(-3.2, 16.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Left, "BANDIT MINE & KING'S DEN", Color3.fromRGB(255, 174, 102))

	-- Flanking entrance stone braziers & spilled ore cart welcoming explorers
	for _, bz in { -11.5, 11.5 } do
		makePart(details, "EntryBrazierBase", Vector3.new(2.6, 3.2, 2.6), gateCF * CFrame.new(-4.0, 1.6, bz), ROCK_SHELL, Enum.Material.Slate, true)
		local flame = makePart(details, "EntryBrazierFire", Vector3.new(1.6, 1.0, 1.6), gateCF * CFrame.new(-4.0, 3.55, bz), FLAME_CORE, Enum.Material.Neon, false)
		local f = Instance.new("Fire")
		f.Size = 3.8
		f.Heat = 4.5
		f.Color = Color3.fromRGB(255, 142, 34)
		f.SecondaryColor = Color3.fromRGB(255, 222, 96)
		f.Parent = flame
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 166, 72)
		pl.Brightness = 2.0
		pl.Range = 32
		pl.Shadows = false
		pl.Parent = flame
		CollectionService:AddTag(pl, "PilgrammedWarmFlame")
	end
	addCrateBarrelCluster(details, Vector3.new(283.5, 14.0, -162.5), -35)
	addMinecart(details, Vector3.new(298, 14.0, -180.5), 18, true)

	-- Entry Vestibule Tunnel (X = 288..318, Z = -182..-162, floor ramps smoothly Y = 14.0 -> 18.0!)
	box(floors, "EntryFloorStart", 286, 296, 12.6, 14.0, -183, -161, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "EntryRampUp", 295.5, 316.5, -182.5, -161.5, 14.0, 18.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(shell, "EntryWallN", 288, 316, 13.0, 31.0, -185, -182, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "EntryWallS", 288, 316, 13.0, 31.0, -162, -159, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "EntryCeilA", 288, 304, 27.6, 31.5, -185, -159, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "EntryCeilB", 303, 318, 29.8, 34.0, -185, -159, ROCK_SHELL, Enum.Material.Rock, true)
	-- Stepped Pilgrammed rock ledges along entry walls
	addRockRib(shell, "EntryRibN1", 294, 306, 14.0, 21.0, -182, -180.6, ROCK_STEP)
	addRockRib(shell, "EntryRibS1", 298, 312, 15.0, 23.0, -163.4, -162, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(305, 16.0, -172), 18.0, 11.4, 90, false)
	addWallTorch(details, Vector3.new(297, 20.0, -162.4), Vector3.new(0, 0, -1))
	addWallTorch(details, Vector3.new(310, 22.0, -181.6), Vector3.new(0, 0, 1))

	-- ============================================================================
	-- 2. LORONG TAMBANG UTAMA YANG LUAS (X = 316..348, Z = -186..-292)
	--    Multi-elevation stepped mine corridor (Y = 18 -> 23 -> 26 -> 29) turning North (-Z)!
	-- ============================================================================
	-- Landing Hall (X = 316..348, Z = -196..-158, Y = 18.0)
	box(floors, "MainGalleryFloor_0", 315.5, 349.0, 16.4, 18.0, -196.5, -157.5, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "MainGallerySouthWall", 314, 352, 16.0, 38.0, -159, -155, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MainGalleryEastWall_0", 347.5, 356, 16.0, 42.0, -206, -155, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MainGalleryWestWall_0", 311, 316.5, 16.0, 48.0, -294, -182, ROCK_WALL, Enum.Material.Rock, true)
	-- Layered stepped ceiling vaults (staggered heights for dramatic organic cave silhouette!)
	box(shell, "MainGalleryCeil_0", 312, 353, 33.0, 48.0, -202, -155, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "MainGalleryCeil_1", 312, 353, 37.0, 48.0, -248, -201, ROCK_SHELL, Enum.Material.Rock, true)
	box(shell, "MainGalleryCeil_2", 312, 353, 41.5, 48.0, -296, -247, ROCK_CEIL, Enum.Material.Slate, true)

	-- Stepped Floor Ramp 1: Y = 18.0 -> 23.0 (Z = -196..-212)
	buildRamp(floors, "GalleryRamp_18to23", 316, 348.5, -212.5, -196.0, 18.0, 23.0, "-Z", ROCK_DIRT, Enum.Material.Slate)
	-- Mid Plateau 1: Y = 23.0 (Z = -212..-236, opens East into Branch 1 Copper Pocket!)
	box(floors, "MainGalleryFloor_1", 315.5, 349.0, 16.4, 23.0, -236.5, -212.0, ROCK_FLOOR, Enum.Material.Rock, true)
	-- East wall between Branch 1 (Z=-206..-232) and Branch 2 (Z=-262..-290)
	box(shell, "MainGalleryEastWall_Mid", 347.5, 358, 16.0, 44.0, -262, -232, ROCK_WALL, Enum.Material.Rock, true)
	-- Header rock above Branch 1 opening (Z = -232..-206, Y = 35..44)
	box(shell, "Branch1HeaderRock", 347.5, 358, 35.0, 46.0, -234, -204, ROCK_CEIL, Enum.Material.Slate, true)

	-- Stepped Floor Ramp 2: Y = 23.0 -> 26.0 (Z = -236..-248)
	buildRamp(floors, "GalleryRamp_23to26", 316, 348.5, -248.5, -236.0, 23.0, 26.0, "-Z", ROCK_DIRT, Enum.Material.Slate)
	-- Upper Shelf 2: Y = 26.0 (Z = -248..-262)
	box(floors, "MainGalleryFloor_2", 315.5, 349.0, 16.4, 26.0, -262.5, -248.0, ROCK_FLOOR, Enum.Material.Rock, true)
	-- Stepped Floor Ramp 3: Y = 26.0 -> 29.0 (Z = -262..-274)
	buildRamp(floors, "GalleryRamp_26to29", 316, 348.5, -274.5, -262.0, 26.0, 29.0, "-Z", ROCK_DIRT, Enum.Material.Slate)
	-- High Gallery Overlook: Y = 29.0 (Z = -274..-294, opens East into Branch 2 Iron Vein & North onto Chasm Bridge!)
	box(floors, "MainGalleryFloor_3", 315.5, 349.0, 16.4, 29.0, -294.5, -274.0, ROCK_FLOOR, Enum.Material.Rock, true)
	-- Header rock above Branch 2 opening (Z = -290..-262, Y = 41..48)
	box(shell, "Branch2HeaderRock", 347.5, 358, 41.0, 48.0, -292, -260, ROCK_CEIL, Enum.Material.Slate, true)

	-- Organic stepped Pilgrammed wall ledges & ceiling ribs inside Main Gallery (zero coplanar overlap!)
	addRockRib(shell, "GalRibW1", 316.5, 319.2, 18.0, 27.5, -196, -184, ROCK_STEP)
	addRockRib(shell, "GalRibW2", 316.5, 318.8, 23.0, 31.0, -232, -214, ROCK_SHELL)
	addRockRib(shell, "GalRibW3", 316.5, 319.4, 26.0, 36.0, -266, -248, ROCK_STEP)
	addRockRib(shell, "GalRibW4", 316.5, 319.0, 29.0, 39.0, -290, -276, ROCK_SHELL)
	addRockRib(shell, "GalRibE1", 344.8, 347.5, 18.0, 29.0, -192, -166, ROCK_STEP)
	addRockRib(shell, "GalRibE2", 345.0, 347.5, 25.0, 35.0, -258, -236, ROCK_STEP)
	-- Stepped ceiling strata beams (visual depth overhead!)
	addRockRib(shell, "GalCeilStrata1", 316.5, 347.5, 31.2, 33.4, -184, -176, ROCK_STEP)
	addRockRib(shell, "GalCeilStrata2", 316.5, 347.5, 35.0, 37.4, -222, -214, ROCK_STEP)
	addRockRib(shell, "GalCeilStrata3", 316.5, 347.5, 39.2, 41.8, -266, -258, ROCK_STEP)

	-- Wooden Mine Support Arches + Hanging Lanterns + Wall Torches + Rusted Rails + Props along Main Gallery!
	addMineSupportArch(details, Vector3.new(332, 18.0, -188), 26.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(332, 23.0, -218), 26.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(332, 26.0, -252), 26.0, 12.4, 0, true)
	addMineSupportArch(details, Vector3.new(332, 29.0, -282), 26.0, 12.0, 0, true)

	addWallTorch(details, Vector3.new(347.2, 23.0, -170), Vector3.new(-1, 0, 0))
	addWallTorch(details, Vector3.new(316.8, 25.5, -203), Vector3.new(1, 0, 0))
	addWallTorch(details, Vector3.new(347.2, 29.5, -240), Vector3.new(-1, 0, 0))
	addWallTorch(details, Vector3.new(316.8, 33.5, -268), Vector3.new(1, 0, 0))
	addWallTorch(details, Vector3.new(316.8, 34.5, -288), Vector3.new(1, 0, 0))

	-- Minecart rail ties & rusted iron tracks running along the gallery floor
	for rz = -192, -166, 6 do
		makePart(details, "RailTieA", Vector3.new(4.2, 0.14, 0.55), CFrame.new(332, 18.08, rz), TIMBER_DARK, Enum.Material.Wood, false)
	end
	makePart(details, "RailSteelL0", Vector3.new(0.22, 0.18, 28), CFrame.new(330.4, 18.18, -179), IRON_DARK, Enum.Material.Metal, false)
	makePart(details, "RailSteelR0", Vector3.new(0.22, 0.18, 28), CFrame.new(333.6, 18.18, -179), IRON_DARK, Enum.Material.Metal, false)

	addCrateBarrelCluster(details, Vector3.new(343.5, 18.0, -162.5), -110)
	addMinecart(details, Vector3.new(332, 18.0, -166), 6, false)
	addCrateBarrelCluster(details, Vector3.new(321.0, 23.0, -231), 24)
	addCrateBarrelCluster(details, Vector3.new(342.5, 26.0, -255), -65)

	-- ============================================================================
	-- 2A. CABANG MINING 1: EASTERN COPPER POCKET (X = 348..392, Z = -234..-204, Y = 23 -> 26)
	-- ============================================================================
	box(floors, "Branch1FloorLow", 348.0, 362.5, 16.5, 23.0, -234.5, -204.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "Branch1RampUp", 362.0, 374.0, -233.5, -205.5, 23.0, 26.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "Branch1FloorHigh", 373.5, 392.5, 16.5, 26.0, -234.5, -204.5, ROCK_FLOOR, Enum.Material.Rock, true)
	-- Solid inner walls & stepped ceiling enclosing Branch 1 (zero void gaps!)
	box(shell, "Branch1WallN", 348, 396, 16.5, 42.0, -238, -234, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1WallS", 348, 396, 16.5, 42.0, -204.5, -201, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1WallE", 392, 398, 16.5, 42.0, -238, -201, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1Ceil", 348, 398, 36.5, 42.5, -238, -201, ROCK_CEIL, Enum.Material.Slate, true)
	addRockRib(shell, "Branch1RibE", 389.5, 392.0, 26.0, 34.5, -228, -210, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(354, 23.0, -219), 24.0, 11.4, 90, true)
	addMineSupportArch(details, Vector3.new(376, 26.0, -219), 22.0, 9.8, 90, false)
	addWallTorch(details, Vector3.new(391.6, 30.5, -219), Vector3.new(-1, 0, 0), 1.85, 36)
	addMinecart(details, Vector3.new(385.5, 26.0, -219), 82, true)
	addCrateBarrelCluster(details, Vector3.new(357, 23.0, -230), 15)

	-- ============================================================================
	-- 2B. CABANG MINING 2: DEEP IRON VEIN ALCOVE (X = 348..398, Z = -296..-260, Y = 29 -> 31)
	-- ============================================================================
	box(floors, "Branch2FloorLow", 348.0, 368.5, 16.5, 29.0, -296.5, -260.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "Branch2RampUp", 368.0, 378.0, -295.5, -261.5, 29.0, 31.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "Branch2FloorHigh", 377.5, 398.5, 16.5, 31.0, -296.5, -260.5, ROCK_FLOOR, Enum.Material.Rock, true)
	-- Solid inner walls & ceiling enclosing Branch 2
	box(shell, "Branch2WallN", 348, 402, 16.5, 44.0, -300, -296, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch2WallS", 348, 402, 16.5, 44.0, -261, -257, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch2WallE", 398, 404, 16.5, 44.0, -300, -257, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch2Ceil", 348, 404, 41.0, 45.0, -300, -257, ROCK_CEIL, Enum.Material.Slate, true)
	addRockRib(shell, "Branch2RibN", 360, 386, 29.0, 38.0, -296, -293.8, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(356, 29.0, -278), 28.0, 11.2, 90, true)
	addWallTorch(details, Vector3.new(397.6, 35.5, -278), Vector3.new(-1, 0, 0), 1.9, 36)
	addCrateBarrelCluster(details, Vector3.new(388, 31.0, -276), -140)

	-- ============================================================================
	-- 3. JEMBATAN & JALUR MENURUN: SUBTERRANEAN RAVINE & BRIDGE (X = 316..384, Z = -294..-366)
	--    Bridge slopes down smoothly Y = 29.0 -> 24.0; Ravine floor Y = 17.5 has rock ramp up to Y = 24!
	--    Then descending stone ramp slopes Y = 24.0 -> 19.0 straight into Bandit King's Den!
	-- ============================================================================
	-- Ravine enclosing shell (West wall X=314..317, East wall X=384..406, Ceil Y=50..56)
	box(shell, "RavineWallW", 313, 317.5, 16.5, 54.0, -368, -292, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "RavineWallE", 384, 406, 16.5, 54.0, -368, -294, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "RavineWallS_East", 348, 386, 16.5, 54.0, -298, -292, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "RavineCeil", 313, 406, 50.5, 56.5, -368, -292, ROCK_CEIL, Enum.Material.Slate, true)
	-- Stepped ravine rock strata for epic vertical scale!
	addRockRib(shell, "RavineRibW1", 317.5, 321.0, 17.5, 34.0, -338, -304, ROCK_STEP)
	addRockRib(shell, "RavineRibE1", 380.0, 384.0, 17.5, 38.0, -342, -302, ROCK_STEP)

	-- Ravine Floor strictly above ForestCentralCoreFloor (Y = 17.5, solid slab 16.2..17.5)
	box(floors, "RavineFloorBed", 316, 386, 16.2, 17.5, -340, -293, ROCK_SHELL, Enum.Material.Rock, true)
	-- Glowing subterranean mineral pool accent in west corner of ravine (non-lethal decorative puddle)
	local pool = makePart(details, "RavineWaterPool", Vector3.new(18, 0.25, 22), CFrame.new(330, 17.58, -314), Color3.fromRGB(46, 108, 128), Enum.Material.SmoothPlastic, false)
	pool.Transparency = 0.25

	-- Walkable rock escape ramp from Ravine Floor (Y = 17.5) up to North Bridge Landing (Y = 24.0) so player is NEVER stuck!
	buildRamp(floors, "RavineEscapeRamp", 356, 378, -342, -316, 17.5, 24.0, "-Z", ROCK_STEP, Enum.Material.Rock)

	-- Sturdy Descending Timber Bridge spanning Ravine: Z = -294 (Y = 29.0) -> Z = -334 (Y = 24.0), X = 326..342 (16 studs wide!)
	local bridgeLen = 40.0
	local bridgeRise = 5.0
	local bridgeHyp = math.sqrt(bridgeLen * bridgeLen + bridgeRise * bridgeRise)
	local bridgePitch = math.atan2(bridgeRise, bridgeLen) -- slopes down toward -Z
	local bridgeMidPos = Vector3.new(334, 26.5, -314)
	-- Smooth invisible collision deck + visible weathered wooden planks & guide rails
	makePart(
		floors,
		"ChasmBridgeDeck",
		Vector3.new(15.6, 0.9, bridgeHyp + 0.6),
		CFrame.new(bridgeMidPos) * CFrame.Angles(-bridgePitch, 0, 0),
		TIMBER_PLANK,
		Enum.Material.WoodPlanks,
		true
	)
	for i = 0, 14 do
		local u = i / 14
		local pz = -294 - bridgeLen * u
		local py = 29.0 - bridgeRise * u
		makePart(details, "BridgePlank_" .. tostring(i), Vector3.new(16.2, 0.26, 2.2), CFrame.new(334, py + 0.42, pz) * CFrame.Angles(-bridgePitch, 0, 0), if i % 2 == 0 then TIMBER_MID else TIMBER_PLANK, Enum.Material.WoodPlanks, false)
	end
	for _, bx in { 326.2, 341.8 } do
		makePart(details, "BridgeRail", Vector3.new(0.65, 0.55, bridgeHyp + 0.4), CFrame.new(bx, 29.6, -314) * CFrame.Angles(-bridgePitch, 0, 0), TIMBER_DARK, Enum.Material.Wood, true)
		for pIdx = 0, 4 do
			local u = pIdx / 4
			local pz = -294.5 - (bridgeLen - 1.0) * u
			local py = 29.0 - bridgeRise * u
			makePart(details, "BridgePost", Vector3.new(0.85, 3.6, 0.85), CFrame.new(bx, py + 1.8, pz), TIMBER_DARK, Enum.Material.Wood, true)
			if pIdx == 0 or pIdx == 2 or pIdx == 4 then
				-- Tall lantern hangers right on the bridge posts!
				makePart(details, "BridgeLanternPost", Vector3.new(0.42, 4.2, 0.42), CFrame.new(bx, py + 5.2, pz), TIMBER_DARK, Enum.Material.Wood, false)
				addHangingLantern(details, Vector3.new(bx + (if bx < 334 then 0.6 else -0.6), py + 7.1, pz), 0.7, 1.55, 30)
			end
		end
	end
	-- Heavy timber bridge support stilts anchored firmly to the ravine floor
	for _, stZ in { -304, -324 } do
		local u = (-294 - stZ) / bridgeLen
		local topY = 29.0 - bridgeRise * u - 0.3
		local h = topY - 17.5
		makePart(details, "BridgeStiltL", Vector3.new(1.5, h, 1.5), CFrame.new(327.5, 17.5 + h * 0.5, stZ), TIMBER_DARK, Enum.Material.Wood, true)
		makePart(details, "BridgeStiltR", Vector3.new(1.5, h, 1.5), CFrame.new(340.5, 17.5 + h * 0.5, stZ), TIMBER_DARK, Enum.Material.Wood, true)
	end

	-- North Bridge Landing Terrace (X = 317..384, Z = -346..-334, Y = 24.0)
	box(floors, "BridgeNorthLanding", 317, 384, 16.5, 24.0, -346.5, -333.5, ROCK_FLOOR, Enum.Material.Rock, true)
	-- Wide Descending Stone Stair/Ramp from Y = 24.0 -> Y = 19.0 into the Boss Arena (X = 342..382, Z = -368..-346)
	buildRamp(floors, "BossApproachRamp", 342, 382, -368.0, -346.0, 19.0, 24.0, "+Z", ROCK_STEP, Enum.Material.Cobblestone)
	box(shell, "ApproachWallW", 317, 342.5, 16.5, 52.0, -370, -346, ROCK_WALL, Enum.Material.Rock, true)
	-- Grand Torchlit Boss Den Entry Archway at Z = -365 (framing the circular arena ahead!)
	addMineSupportArch(details, Vector3.new(362, 19.0, -365), 32.0, 16.5, 0, true)
	addWallTorch(details, Vector3.new(343.2, 25.0, -356), Vector3.new(1, 0, 0), 2.0, 38)
	addWallTorch(details, Vector3.new(382.8, 25.0, -356), Vector3.new(-1, 0, 0), 2.0, 38)

	-- ============================================================================
	-- 4. RUANG ARENA BOSS MELINGKAR YANG LUAS: BANDIT KING'S DEN
	--    Center: (362, 19.0, -404), Radius: 40 studs (80-stud circular fighting arena!)
	-- ============================================================================
	local arenaCenter = Vector3.new(362, 19.0, -404)
	local arenaRadius = 40.0

	-- Solid seamless rock floor slab spanning entire circular Boss Arena (Y = 16.5..19.0)
	box(floors, "BossArenaSubFloor", 316, 408, 16.5, 18.85, -452, -366, ROCK_SHELL, Enum.Material.Rock, true)
	-- Smooth circular cobblestone fighting floor (Cylinder rotated flat at Y = 19.0 top!)
	local arenaDisk = makePart(
		floors,
		"BossArenaFloorDisk",
		Vector3.new(0.40, arenaRadius * 2 + 2.0, arenaRadius * 2 + 2.0),
		CFrame.new(arenaCenter.X, 18.80, arenaCenter.Z) * CFrame.Angles(0, 0, math.rad(90)),
		ROCK_FLOOR,
		Enum.Material.Cobblestone,
		true
	)
	arenaDisk.Shape = Enum.PartType.Cylinder
	-- Inner worn-earth combat ring decal (slightly proud by 0.04 studs, zero Z-fighting!)
	local innerRing = makePart(
		details,
		"BossArenaDirtRing",
		Vector3.new(0.10, 48.0, 48.0),
		CFrame.new(arenaCenter.X, 19.02, arenaCenter.Z) * CFrame.Angles(0, 0, math.rad(90)),
		ROCK_DIRT,
		Enum.Material.Ground,
		false
	)
	innerRing.Shape = Enum.PartType.Cylinder

	-- 16-Sided Stepped Circular Cavern Walls & Domed Layered Ceiling (leaves South entry Z = -364 wide open!)
	local segCount = 16
	for i = 0, segCount - 1 do
		local ang = (i / segCount) * math.pi * 2
		-- South entry sits at +Z (sin(ang) > 0.86, i.e., ang around +90 deg = pi/2)
		local sinA = math.sin(ang)
		local cosA = math.cos(ang)
		local isEntryOpening = (sinA > 0.82 and math.abs(cosA) < 0.56)

		local segWidth = (2 * math.pi * arenaRadius / segCount) + 4.8
		local wallPos = Vector3.new(arenaCenter.X + cosA * (arenaRadius + 2.4), arenaCenter.Y, arenaCenter.Z + sinA * (arenaRadius + 2.4))
		local lookInCF = CFrame.lookAt(wallPos, arenaCenter)

		if not isEntryOpening then
			-- Tier 1 lower rugged rock wall (Y = 18..36)
			makePart(
				shell,
				"ArenaWallLow_" .. tostring(i),
				Vector3.new(segWidth, 22.0, 6.0),
				lookInCF * CFrame.new(0, 10.0, 0),
				if i % 2 == 0 then ROCK_WALL else ROCK_SHELL,
				Enum.Material.Rock,
				true
			)
			-- Tier 2 stepped inward upper wall ledge (Y = 35..54) — authentic Pilgrammed terraced cavern!
			makePart(
				shell,
				"ArenaWallHigh_" .. tostring(i),
				Vector3.new(segWidth * 0.94, 20.0, 6.2),
				lookInCF * CFrame.new(0, 27.5, -2.8),
				if i % 2 == 0 then ROCK_STEP else ROCK_WALL,
				Enum.Material.Slate,
				true
			)
		else
			-- Over-arch cliff header spanning cleanly above the Arena South Entrance (Y = 36..56)
			makePart(
				shell,
				"ArenaEntryHeader_" .. tostring(i),
				Vector3.new(segWidth + 2.0, 20.0, 7.0),
				lookInCF * CFrame.new(0, 27.5, -1.5),
				ROCK_CEIL,
				Enum.Material.Slate,
				true
			)
		end

		-- Stepped radial domed ceiling tier ring (Y = 47..52)
		local ceilPos = Vector3.new(arenaCenter.X + cosA * 25.0, 48.5 + (i % 2) * 1.4, arenaCenter.Z + sinA * 25.0)
		local ceilCF = CFrame.lookAt(ceilPos, Vector3.new(arenaCenter.X, ceilPos.Y, arenaCenter.Z))
		makePart(shell, "ArenaDomeRing_" .. tostring(i), Vector3.new(17.5, 4.2, 22.0), ceilCF, ROCK_CEIL, Enum.Material.Rock, true)
	end
	-- Solid keystone roof cap sealing the top of the Boss Arena dome completely (Y = 51..56)
	box(shell, "BossArenaDomeCap", 316, 408, 51.5, 56.5, -456, -360, ROCK_SHELL, Enum.Material.Slate, true)

	-- Hanging cave stalactites around upper rim for dramatic cavern silhouette
	for sIdx = 1, 10 do
		local ang = (sIdx / 10) * math.pi * 2 + 0.3
		local rad = 18 + (sIdx % 3) * 6.5
		local h = 5.5 + (sIdx % 4) * 2.2
		makePart(
			details,
			"Stalactite_" .. tostring(sIdx),
			Vector3.new(2.2, h, 2.2),
			CFrame.new(arenaCenter.X + math.cos(ang) * rad, 51.0 - h * 0.5, arenaCenter.Z + math.sin(ang) * rad) * CFrame.Angles(0, ang, 0),
			ROCK_STEP,
			Enum.Material.Rock,
			false
		)
	end

	-- 6 Grand Blazing Stone Braziers ringing the Boss Arena (framed cleanly around perimeter leaving South entry wide open!)
	for _, deg in { 32, -16, -56, -124, -164, 148 } do
		local ang = math.rad(deg)
		local bPos = Vector3.new(arenaCenter.X + math.cos(ang) * 29.5, 19.0, arenaCenter.Z + math.sin(ang) * 29.5)
		addGrandBrazier(details, bPos)
	end

	-- Grand Bandit King's Throne Dais & Overflowing Treasure Hoard at North Rim (Z = -434, facing South +Z toward incoming player!)
	local daisPos = Vector3.new(362, 19.0, -434)
	box(floors, "ThroneDaisStep1", 346, 378, 19.0, 20.6, -444, -424, ROCK_STEP, Enum.Material.Slate, true)
	box(floors, "ThroneDaisStep2", 351, 373, 20.6, 22.2, -443, -428, ROCK_WALL, Enum.Material.Cobblestone, true)
	-- Rough-hewn Bandit King's Timber & Iron Throne
	local tCF = CFrame.new(362, 22.2, -436.5)
	makePart(details, "ThroneSeat", Vector3.new(6.8, 2.0, 5.4), tCF * CFrame.new(0, 1.0, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(details, "ThroneBack", Vector3.new(6.4, 9.5, 1.2), tCF * CFrame.new(0, 5.5, -2.2), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	makePart(details, "ThroneCrown", Vector3.new(7.4, 1.8, 1.4), tCF * CFrame.new(0, 10.6, -2.2), IRON_DARK, Enum.Material.Metal, true)
	makePart(details, "ThroneGoldCrest", Vector3.new(2.2, 2.2, 0.5), tCF * CFrame.new(0, 8.2, -1.5) * CFrame.Angles(0, 0, math.rad(45)), GOLD_BRIGHT, Enum.Material.Metal, false)
	makePart(details, "ThroneArmL", Vector3.new(1.2, 3.4, 5.2), tCF * CFrame.new(-3.2, 1.8, 0), TIMBER_MID, Enum.Material.Wood, true)
	makePart(details, "ThroneArmR", Vector3.new(1.2, 3.4, 5.2), tCF * CFrame.new(3.2, 1.8, 0), TIMBER_MID, Enum.Material.Wood, true)
	-- Crimson Bandit Banners flanking the Throne
	for _, bx in { -9.5, 9.5 } do
		makePart(details, "BannerPole", Vector3.new(0.55, 14.0, 0.55), CFrame.new(daisPos + Vector3.new(bx, 7.0, -5.5)), TIMBER_DARK, Enum.Material.Wood, true)
		makePart(details, "BannerCross", Vector3.new(4.2, 0.45, 0.45), CFrame.new(daisPos + Vector3.new(bx, 13.4, -5.5)), IRON_DARK, Enum.Material.Metal, false)
		makePart(details, "BannerCloth", Vector3.new(3.4, 8.4, 0.25), CFrame.new(daisPos + Vector3.new(bx, 9.0, -5.3)), BANNER_RED, Enum.Material.Fabric, false)
		makePart(details, "BannerTrim", Vector3.new(3.4, 0.65, 0.30), CFrame.new(daisPos + Vector3.new(bx, 5.2, -5.25)), GOLD_COIN, Enum.Material.Metal, false)
	end
	-- Glittering treasure hoards, crates & barrels framing the Bandit King's strongroom!
	addTreasureHoard(details, Vector3.new(344, 19.0, -424), 28)
	addTreasureHoard(details, Vector3.new(380, 19.0, -423), -34)
	addTreasureHoard(details, Vector3.new(362, 20.6, -426.5), 8)
	addCrateBarrelCluster(details, Vector3.new(335, 19.0, -412), 45)
	addCrateBarrelCluster(details, Vector3.new(388, 19.0, -412), -50)

	mineModel.Parent = landmarksFolder
	-- Ensure terrain folder reference stays recognized for streaming & raycasts
	if terrainFolder then
		mineModel:SetAttribute("BuiltInOverworld", true)
	end
end

return BanditMineBuilder
