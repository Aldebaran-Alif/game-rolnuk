--!strict
-- Massive 10x Pilgrammed "The Forest" Biome Builder + Towering Foggy Perimeter Cliffs.
-- Matched directly to Pilgrammed reference photos:
--   Forest.png (stepped Slate cliffs, blocky cube-canopy giant trees, fallen stone temple pillars, heavy teal fog),
--   Forest1.png (cracked stone ledges & sea horizon), Forest2.png & Simon's Cabin.png (Theodore's cabin + cauldron),
--   Forest3.png (coastal campfire + Taurus + dock), Forest4.png (Pomme's red/blue checkered blanket + ruin walls),
--   BjornCave.png (walkable blue-fog slime cavern + hidden MYSTERY STORE doorway per forest.md).
-- Footprint: ~900 x 660 studs playable (X = -180..720, Z = 320..980, >10x old Forest) surrounded by
-- multi-tier 120-185 stud perimeter mega-cliffs vanishing into dense emerald-teal fog!

local PM = require(script.Parent:WaitForChild("PilgrammedMaterials"))
local F = PM.Forest
local B = PM.BigBay

local makePart = PM.MakePart
local makeWedge = PM.MakeWedge
local buildCliff = PM.BuildCliffBlock
local buildRamp = PM.BuildSlopeRamp

local ForestBuilder = {}

-- Authentic Pilgrammed Giant Forest Tree (Forest.png & Forest1.png):
-- Stout dark trunk + Y-branches + thick stepped voxel cube canopy (7 parts -> super mobile-friendly!)
local function buildPilgrammedForestTree(parent: Instance, pos: Vector3, height: number, variant: number)
	local m = Instance.new("Model")
	m.Name = "PilgrammedForestTree"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local s = math.clamp(height / 20.0, 0.85, 2.0)
	local tw = 3.6 * s
	local cw = 22.0 * s
	local ch = 10.5 * s
	local leaf = if variant == 1 then F.CanopyA elseif variant == 2 then F.CanopyB else F.CanopyC

	makePart(m, "TrunkBase", Vector3.new(tw * 1.45, 2.4 * s, tw * 1.45), CFrame.new(pos + Vector3.new(0, 1.2 * s, 0)), F.BarkDark, Enum.Material.Wood, true, true)
	makePart(m, "Trunk", Vector3.new(tw, height, tw), CFrame.new(pos + Vector3.new(0, height * 0.5, 0)), F.BarkDark, Enum.Material.Wood, true, true)
	makePart(m, "BranchL", Vector3.new(tw * 0.45, cw * 0.30, tw * 0.45), CFrame.new(pos + Vector3.new(-2.8 * s, height * 0.84, 0)) * CFrame.Angles(0, 0, math.rad(36)), F.BarkDark, Enum.Material.Wood, false, false)
	makePart(m, "BranchR", Vector3.new(tw * 0.45, cw * 0.30, tw * 0.45), CFrame.new(pos + Vector3.new(2.8 * s, height * 0.84, 0.5 * s)) * CFrame.Angles(0, 0, math.rad(-36)), F.BarkDark, Enum.Material.Wood, false, false)

	-- Iconic chunky stepped cube canopy from Forest.png (wide main cube + slightly inset crown cap + stepped side skirt)
	local canBaseY = pos.Y + height + ch * 0.36
	makePart(m, "CanopyCore", Vector3.new(cw, ch, cw * 0.94), CFrame.new(pos.X, canBaseY, pos.Z), leaf, Enum.Material.SmoothPlastic, false, true)
	makePart(m, "CanopyCrown", Vector3.new(cw * 0.72, ch * 0.42, cw * 0.70), CFrame.new(pos.X, canBaseY + ch * 0.62, pos.Z), F.CanopyC, Enum.Material.SmoothPlastic, false, true)
	makePart(m, "CanopySkirt", Vector3.new(cw * 1.12, ch * 0.42, cw * 0.76), CFrame.new(pos.X, canBaseY - ch * 0.10, pos.Z), F.CanopyB, Enum.Material.SmoothPlastic, false, false)

	m.Parent = parent
end

-- Fallen / leaning ancient temple pillar (signature focal detail in Forest.png!)
local function buildFallenPillar(parent: Instance, name: string, cf: CFrame, length: number, radius: number?)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local r = radius or 3.2
	makePart(m, "Shaft", Vector3.new(r, length, r), cf, F.RuinStone, Enum.Material.Slate, true, true)
	makePart(m, "Capital", Vector3.new(r * 1.45, 2.2, r * 1.45), cf * CFrame.new(0, length * 0.5, 0), F.CliffSlate, Enum.Material.Slate, true, true)
	makePart(m, "Base", Vector3.new(r * 1.45, 1.8, r * 1.45), cf * CFrame.new(0, -length * 0.5, 0), F.CliffDark, Enum.Material.Slate, true, true)

	m.Parent = parent
end

-- Cracked dark-stone ruin shelf (Forest1.png)
local function buildCrackedStoneShelf(parent: Instance, name: string, cf: CFrame, width: number, height: number, depth: number)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(m, "BaseSlab", Vector3.new(width, height * 0.55, depth), cf * CFrame.new(0, height * 0.27, 0), F.RuinCracked, Enum.Material.Cobblestone, true, true)
	makePart(m, "UpperSlab", Vector3.new(width * 0.84, height * 0.45, depth * 0.82), cf * CFrame.new(-width * 0.06, height * 0.72, 0) * CFrame.Angles(0, 0, math.rad(4)), F.RuinCracked, Enum.Material.Cobblestone, true, true)
	makeWedge(m, "EdgeRamp", Vector3.new(depth * 0.72, height * 0.42, width * 0.32), cf * CFrame.new(width * 0.62, height * 0.21, 0) * CFrame.Angles(0, math.rad(-90), 0), F.RuinCracked, Enum.Material.Cobblestone, true, false)
	m.Parent = parent
end

-- Simple R6 static Forest NPC (Theodore, Pomme, Taurus)
local function buildForestNpc(
	parent: Instance,
	name: string,
	title: string,
	sub: string,
	accent: Color3,
	cf: CFrame,
	opts: { head: Color3, torso: Color3, arms: Color3, legs: Color3, sitting: boolean?, horns: boolean?, beard: boolean?, stem: boolean? }
)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local sit = opts.sitting == true
	local ty = if sit then 1.0 else 3.0
	local torso = makePart(m, "Torso", Vector3.new(2.0, 2.0, 1.0), cf * CFrame.new(0, ty, 0), opts.torso, Enum.Material.SmoothPlastic, true, true)
	local head = makePart(m, "Head", Vector3.new(1.4, 1.4, 1.4), cf * CFrame.new(0, ty + 1.7, 0), opts.head, Enum.Material.SmoothPlastic, false, true)
	makePart(m, "ArmL", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(-1.5, ty, 0), opts.arms, Enum.Material.SmoothPlastic, false, true)
	makePart(m, "ArmR", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(1.5, ty, 0), opts.arms, Enum.Material.SmoothPlastic, false, true)

	if opts.stem then
		-- Apple stem on Pomme's head (Forest4.png!)
		makePart(m, "AppleStem", Vector3.new(0.22, 0.6, 0.22), cf * CFrame.new(0, ty + 2.6, 0), F.BarkDark, Enum.Material.Wood, false, false)
	end
	if opts.horns then
		-- Taurus horns + spear across back + white beard (Forest3.png!)
		makePart(m, "HornL", Vector3.new(0.32, 0.9, 0.32), cf * CFrame.new(-0.55, ty + 2.6, 0), opts.head, Enum.Material.SmoothPlastic, false, false)
		makePart(m, "HornR", Vector3.new(0.32, 0.9, 0.32), cf * CFrame.new(0.55, ty + 2.6, 0), opts.head, Enum.Material.SmoothPlastic, false, false)
		makePart(m, "Spear", Vector3.new(0.28, 7.2, 0.28), cf * CFrame.new(0, ty + 0.4, 0.65) * CFrame.Angles(0, 0, math.rad(32)), F.BarkDark, Enum.Material.Wood, false, false)
	end
	if opts.beard then
		makePart(m, "Beard", Vector3.new(0.75, 1.25, 0.35), cf * CFrame.new(0, ty + 0.95, -0.7), Color3.fromRGB(236, 236, 232), Enum.Material.SmoothPlastic, false, false)
	end

	if sit then
		makePart(m, "LegL", Vector3.new(0.95, 0.95, 1.8), cf * CFrame.new(-0.55, 0.48, -0.9), opts.legs, Enum.Material.SmoothPlastic, false, false)
		makePart(m, "LegR", Vector3.new(0.95, 0.95, 1.8), cf * CFrame.new(0.55, 0.48, -0.9), opts.legs, Enum.Material.SmoothPlastic, false, false)
	else
		makePart(m, "LegL", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(-0.52, 1.0, 0), opts.legs, Enum.Material.SmoothPlastic, false, true)
		makePart(m, "LegR", Vector3.new(0.95, 2.0, 0.95), cf * CFrame.new(0.52, 1.0, 0), opts.legs, Enum.Material.SmoothPlastic, false, true)
	end

	PM.AttachBillboard(head, title, sub, accent, 2.5)
	m.PrimaryPart = torso
	m.Parent = parent
end

-- Crossed-log Pilgrammed Campfire (Forest3.png)
local function buildForestCampfire(parent: Instance, name: string, pos: Vector3, withStoneRing: boolean)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	if withStoneRing then
		for a = 0, 5 do
			local rad = math.rad(a * 60)
			makePart(m, "Stone" .. tostring(a), Vector3.new(1.3, 0.8, 1.1), CFrame.new(pos + Vector3.new(math.cos(rad) * 2.2, 0.4, math.sin(rad) * 2.2)) * CFrame.Angles(0, rad, 0), F.CliffDark, Enum.Material.Slate, true, false)
		end
	end
	makePart(m, "LogA", Vector3.new(3.6, 0.65, 0.8), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, math.rad(45), 0), F.CabinWood, Enum.Material.Wood, false, false)
	makePart(m, "LogB", Vector3.new(3.6, 0.65, 0.8), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, math.rad(-45), 0), F.CabinWood, Enum.Material.Wood, false, false)
	local ember = makePart(m, "Ember", Vector3.new(1.3, 0.6, 1.3), CFrame.new(pos + Vector3.new(0, 0.55, 0)), Color3.fromRGB(255, 138, 36), Enum.Material.Neon, false, false)
	local fx = Instance.new("Fire")
	fx.Size = 4.2
	fx.Heat = 5.5
	fx.Parent = ember
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(255, 178, 86)
	fl.Brightness = 1.45
	fl.Range = 28
	fl.Shadows = false
	fl.Parent = ember

	m.Parent = parent
end

-- Pomme's Red & Blue Checkered Blanket & Low Stone Ruin Walls (exact Forest4.png!)
local function buildPommeStand(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "PommeFruitBlanket"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
	-- 4x4 checkered red & slate-blue fabric blanket
	for gx = 0, 3 do
		for gz = 0, 3 do
			local isRed = (gx + gz) % 2 == 0
			makePart(
				m,
				"Tile",
				Vector3.new(2.2, 0.34, 2.2),
				cf * CFrame.new((gx - 1.5) * 2.25, 0.17, (gz - 1.5) * 2.25),
				if isRed then Color3.fromRGB(88, 26, 26) else Color3.fromRGB(68, 84, 102),
				Enum.Material.Fabric,
				false,
				false
			)
		end
	end
	-- Low dark Slate ruin walls behind Pomme (Forest4.png)
	makePart(m, "RuinBlockBack", Vector3.new(12, 3.6, 2.4), cf * CFrame.new(0, 1.8, -7.2), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "RuinBlockSide", Vector3.new(5.5, 3.2, 2.4), cf * CFrame.new(10.5, 1.6, -7.2), F.CliffDark, Enum.Material.Slate, true, true)

	buildForestNpc(m, "PommeNPC", "Pomme", "Fruit & Alchemy Seller", Color3.fromRGB(255, 138, 128), cf * CFrame.new(-0.8, 0.34, -0.4) * CFrame.Angles(0, math.rad(165), 0), {
		head = Color3.fromRGB(196, 36, 34),
		torso = Color3.fromRGB(72, 32, 42),
		arms = Color3.fromRGB(196, 36, 34),
		legs = Color3.fromRGB(28, 28, 34),
		sitting = true,
		stem = true,
	})

	m.Parent = parent
end

-- Theodore's Vampire Cabin with 4-pane window, blood vials table & Alchemy Cauldron (Forest2.png & Simon's Cabin.png)
local function buildTheodoreCabin(parent: Instance, pos: Vector3, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = "TheodoresForestCabin"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(m, "Floor", Vector3.new(20, 0.9, 18), cf * CFrame.new(0, 0.45, 0), F.CabinDark, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallBack", Vector3.new(20, 11, 1.1), cf * CFrame.new(0, 6.0, -8.45), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallLeft", Vector3.new(1.1, 11, 18), cf * CFrame.new(-9.45, 6.0, 0), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	-- Right wall with iconic 4-pane open window (Forest2.png!)
	makePart(m, "WallRightLow", Vector3.new(1.1, 3.8, 18), cf * CFrame.new(9.45, 2.4, 0), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightTop", Vector3.new(1.1, 3.2, 18), cf * CFrame.new(9.45, 9.9, 0), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightS", Vector3.new(1.1, 4.4, 5.5), cf * CFrame.new(9.45, 6.4, 6.25), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightN", Vector3.new(1.1, 4.4, 5.5), cf * CFrame.new(9.45, 6.4, -6.25), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WinMullionV", Vector3.new(0.8, 4.4, 0.7), cf * CFrame.new(9.45, 6.4, 0), F.CabinDark, Enum.Material.Wood, false, false)
	makePart(m, "WinMullionH", Vector3.new(0.8, 0.7, 7.2), cf * CFrame.new(9.45, 6.4, 0), F.CabinDark, Enum.Material.Wood, false, false)
	-- Front wall (+Z) with open doorway
	makePart(m, "WallFrontL", Vector3.new(6.8, 11, 1.1), cf * CFrame.new(-6.6, 6.0, 8.45), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallFrontR", Vector3.new(6.8, 11, 1.1), cf * CFrame.new(6.6, 6.0, 8.45), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "DoorLintel", Vector3.new(6.6, 2.8, 1.2), cf * CFrame.new(0, 10.1, 8.45), F.CabinDark, Enum.Material.WoodPlanks, true, true)
	-- Roof
	makePart(m, "RoofLow", Vector3.new(22.4, 1.2, 20.4), cf * CFrame.new(0, 11.9, 0), F.CabinDark, Enum.Material.WoodPlanks, true, true)
	makePart(m, "RoofTop", Vector3.new(19.0, 1.0, 17.0), cf * CFrame.new(0, 12.9, 0), F.CabinDark, Enum.Material.WoodPlanks, true, true)

	-- Interior Table with 2 red blood vials (Forest2.png!)
	makePart(m, "TableTop", Vector3.new(4.8, 0.5, 3.6), cf * CFrame.new(-5.2, 3.3, -3.2), F.CabinDark, Enum.Material.WoodPlanks, true, false)
	for _, tx in { -7.0, -3.4 } do
		for _, tz in { -4.6, -1.8 } do
			makePart(m, "TableLeg", Vector3.new(0.55, 2.4, 0.55), cf * CFrame.new(tx, 1.9, tz), F.CabinDark, Enum.Material.Wood, false, false)
		end
	end
	makePart(m, "BloodVialA", Vector3.new(0.45, 1.25, 0.45), cf * CFrame.new(-6.2, 4.15, -3.8), Color3.fromRGB(186, 28, 32), Enum.Material.Neon, false, false)
	makePart(m, "BloodVialB", Vector3.new(0.45, 1.25, 0.45), cf * CFrame.new(-4.4, 4.15, -3.8), Color3.fromRGB(186, 28, 32), Enum.Material.Neon, false, false)

	-- Dark Iron Alchemy Cauldron (Forest2.png right side!)
	local cauld = makePart(m, "AlchemyCauldron", Vector3.new(4.2, 3.4, 4.2), cf * CFrame.new(5.8, 2.6, -2.5), Color3.fromRGB(54, 62, 70), Enum.Material.Metal, true, true)
	makePart(m, "CauldronBrew", Vector3.new(3.4, 0.4, 3.4), cf * CFrame.new(5.8, 4.15, -2.5), Color3.fromRGB(78, 176, 124), Enum.Material.Neon, false, false)
	PM.AttachBillboard(cauld, "Alchemy Cauldron", "Theodore's Cabin", Color3.fromRGB(168, 242, 186), 3.4)

	-- Wall painting + soft warm cabin lamp
	makePart(m, "PaintingFrame", Vector3.new(3.4, 2.8, 0.3), cf * CFrame.new(2.2, 6.8, -7.75), F.CabinDark, Enum.Material.Wood, false, false)
	makePart(m, "PaintingArt", Vector3.new(2.8, 2.2, 0.34), cf * CFrame.new(2.2, 6.8, -7.72), Color3.fromRGB(196, 112, 42), Enum.Material.SmoothPlastic, false, false)
	local lamp = makePart(m, "CabinLamp", Vector3.new(0.8, 0.8, 0.8), cf * CFrame.new(0, 9.8, 0), Color3.fromRGB(255, 214, 146), Enum.Material.Neon, false, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 206, 136)
	pl.Brightness = 1.25
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = lamp

	buildForestNpc(m, "TheodoreNPC", "Theodore", "Vampire Alchemist", Color3.fromRGB(238, 144, 152), cf * CFrame.new(-1.5, 0.9, -5.2) * CFrame.Angles(0, math.rad(180), 0), {
		head = Color3.fromRGB(224, 224, 214),
		torso = Color3.fromRGB(26, 26, 30),
		arms = Color3.fromRGB(214, 214, 220),
		legs = Color3.fromRGB(24, 24, 28),
	})

	m.Parent = parent
end

-- Walkable Moody Blue-Fog Bjorn Cave Interior + Hidden MYSTERY STORE Doorway (BjornCave.png & forest.md)
local function buildBjornCaveAndMysteryStore(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "BjornCaveComplex"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Carved deep into Western Forest Cliff Wall (X = -215..-115, Z = 540..620, floor Y = 18.0 -> 22.0)
	local cx, cz, yFloor = -165, 580, 18.0
	local h = 28.0
	local yMid = yFloor + h * 0.5

	makePart(m, "BjornFloor", Vector3.new(104, 3.0, 84), CFrame.new(cx, yFloor - 1.5, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornCeiling", Vector3.new(104, 4.0, 86), CFrame.new(cx, yFloor + h + 2.0, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornWallW", Vector3.new(4.0, h + 4, 86), CFrame.new(-217, yMid, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornWallN", Vector3.new(104, h + 4, 4.0), CFrame.new(cx, yMid, cz - 42), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornWallS", Vector3.new(104, h + 4, 4.0), CFrame.new(cx, yMid, cz + 42), F.BjornSlate, Enum.Material.Slate, true, true)
	-- East Cave Mouth Wall (X = -115) with wide 22x18 entrance opening at Z = 569..591
	makePart(m, "BjornMouthN", Vector3.new(4.0, h + 4, 29), CFrame.new(-115, yMid, 554.5), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "BjornMouthS", Vector3.new(4.0, h + 4, 29), CFrame.new(-115, yMid, 605.5), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "BjornMouthTop", Vector3.new(5.0, 12.0, 26), CFrame.new(-115, yFloor + 23.0, cz), F.CliffDark, Enum.Material.Slate, true, true)

	-- Stepped rock platforms inside Bjorn Cave (BjornCave.png)
	makePart(m, "BjornShelfMid", Vector3.new(34, 3.6, 26), CFrame.new(-156, yFloor + 1.8, 578), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "BjornShelfDeep", Vector3.new(32, 6.0, 38), CFrame.new(-194, yFloor + 3.0, 586), F.CliffDark, Enum.Material.Slate, true, true)
	buildRamp(m, "BjornRampInner", -180, -170, 576, 594, yFloor + 3.6, yFloor + 6.0, "-X", F.CliffSlate, Enum.Material.Slate)

	-- Hanging glowing blue slime drips from cavern ceiling (signature detail of BjornCave.png!)
	for idx, drip in {
		{ -138, 566, 13 },
		{ -154, 594, 15 },
		{ -174, 572, 11 },
		{ -192, 596, 14 },
		{ -164, 560, 10 },
	} do
		local dLen = drip[3]
		local sy = yFloor + h - dLen * 0.5
		makePart(m, "SlimeStrand" .. tostring(idx), Vector3.new(0.85, dLen, 0.85), CFrame.new(drip[1], sy, drip[2]), F.BjornSlime, Enum.Material.Glass, false, false)
		local bulb = Instance.new("Part")
		bulb.Name = "SlimeBulb" .. tostring(idx)
		bulb.Shape = Enum.PartType.Ball
		bulb.Anchored = true
		bulb.CanCollide = false
		bulb.CanTouch = false
		bulb.CastShadow = false
		bulb.Size = Vector3.new(2.2, 2.6, 2.2)
		bulb.CFrame = CFrame.new(drip[1], yFloor + h - dLen - 0.6, drip[2])
		bulb.Color = F.BjornSlime
		bulb.Material = Enum.Material.Neon
		bulb.Transparency = 0.25
		bulb.Parent = m
	end

	-- 2 Soft deep-blue cavern ambient lights
	for _, lx in { -145, -188 } do
		local anc = makePart(m, "BjornLightAnchor", Vector3.new(1, 0.5, 1), CFrame.new(lx, yFloor + h - 2.0, cz), F.BjornSlime, Enum.Material.SmoothPlastic, false, false)
		anc.Transparency = 1
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(48, 152, 224)
		pl.Brightness = 2.0
		pl.Range = 58
		pl.Shadows = false
		pl.Parent = anc
	end

	-- Sign outside Bjorn Cave entrance ("BJORN CAVE")
	local signPost = makePart(m, "BjornSignPost", Vector3.new(0.7, 6.2, 0.7), CFrame.new(-108, yFloor + 3.1, 566), F.CabinDark, Enum.Material.Wood, true, false)
	PM.AttachBillboard(signPost, "Bjorn Cave", "Slime Cavern", Color3.fromRGB(118, 212, 255), 4.0)

	-- Hidden MYSTERY STORE doorway tucked behind rock crevice right of Bjorn Cave entrance (forest.md!)
	local mDoor = makePart(m, "MysteryStoreDoor", Vector3.new(1.2, 8.2, 5.2), CFrame.new(-112.5, yFloor + 4.1, 536), Color3.fromRGB(38, 28, 44), Enum.Material.WoodPlanks, true, true)
	makePart(m, "MysteryScreenRock", Vector3.new(6.0, 14.0, 12.0), CFrame.new(-103, yFloor + 7.0, 534), F.CliffDark, Enum.Material.Slate, true, true)
	PM.AttachBillboard(mDoor, "???", "Hidden Door", Color3.fromRGB(196, 152, 255), 5.2)

	m.Parent = parent
end

-- ============================================================================
-- MASTER 10x FOREST BUILD ENTRYPOINT
-- ============================================================================
function ForestBuilder.Build(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder)
	-- ---------------------------------------------------------------- 1. Iconic Twin-Cliff Forest Entrance Staircase (Z = 290..346)
	buildCliff(terrainFolder, "ForestGateCliffW", -160, 168, 296, 354, -4, 42.0, F.GrassMid, F.CliffSlate)
	buildCliff(terrainFolder, "ForestGateCliffW_Upper", -180, 148, 304, 348, 42.0, 72.0, F.GrassLow, F.CliffDark)
	buildCliff(terrainFolder, "ForestGateCliffE", 224, 580, 296, 354, -4, 42.0, F.GrassMid, F.CliffSlate)
	buildCliff(terrainFolder, "ForestGateCliffE_Upper", 244, 560, 304, 348, 42.0, 72.0, F.GrassLow, F.CliffDark)

	-- Smooth stone canyon staircase climbing from Prairie (Y = 4.0) up into The Forest (Y = 16.0)
	buildRamp(terrainFolder, "ForestPassStairRamp", 168, 224, 290, 332, 4.0, 16.0, "+Z", F.RuinStone, Enum.Material.Cobblestone)
	local stairs = Instance.new("Model")
	stairs.Name = "ForestCanyonStaircase"
	stairs.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for s = 1, 12 do
		local t = s / 13
		makePart(stairs, "StepTread" .. tostring(s), Vector3.new(55.4, 0.55, 3.2), CFrame.new(196, 4.0 + 12.0 * t - 0.12, 290 + 42 * t), F.CliffDark, Enum.Material.Slate, false, false)
	end
	makePart(stairs, "StairWallW", Vector3.new(3.2, 16.0, 44), CFrame.new(169.2, 12.0, 311), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(stairs, "StairWallE", Vector3.new(3.2, 16.0, 44), CFrame.new(222.8, 12.0, 311), F.CliffDark, Enum.Material.Slate, true, true)
	-- Wooden Forest Trailhead Archway at top of stairs
	makePart(stairs, "ForestArchPostW", Vector3.new(3.6, 16.5, 3.6), CFrame.new(172, 24.2, 336), F.CabinDark, Enum.Material.Wood, true, true)
	makePart(stairs, "ForestArchPostE", Vector3.new(3.6, 16.5, 3.6), CFrame.new(220, 24.2, 336), F.CabinDark, Enum.Material.Wood, true, true)
	makePart(stairs, "ForestArchBeam", Vector3.new(54, 3.0, 4.0), CFrame.new(196, 32.0, 336), F.CabinDark, Enum.Material.Wood, true, true)
	local fSign = makePart(stairs, "ForestSignBoard", Vector3.new(0.5, 2.8, 16.0), CFrame.new(196, 32.0, 333.4) * CFrame.Angles(0, math.rad(-90), 0), F.CabinWood, Enum.Material.WoodPlanks, false, false)
	PM.AttachSignLabel(fSign, Enum.NormalId.Left, "THE FOREST", Color3.fromRGB(152, 246, 146))
	stairs.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 2. MASSIVE 10x MULTI-TIER PLAYABLE FOREST TERRAIN
	-- ~900 x 660 studs playable (X = -180..720, Z = 328..980 = ~594,000 sq studs, >10x old Forest!)
	-- Main Valley Floor Base (Y = 16.0): spans entire core valley (hosts forest_trail_mirror at 196, 16, 368!)
	buildCliff(terrainFolder, "ForestCoreFloor", -120, 620, 328, 960, -4.0, 16.0, F.GrassLow, F.CliffSlate)

	-- Stepped Woodland Glades & Ridges (multi-tier Slate+Grass shelves matching Forest.png!)
	-- District A: Central Ancient Pillars Terrace (Y = 22.0)
	buildCliff(terrainFolder, "ForestCentralShelf", 40, 340, 430, 660, 16.0, 22.0, F.GrassMid, F.CliffSlate)
	buildRamp(terrainFolder, "ForestCentralRampN", 174, 218, 404, 430, 16.0, 22.0, "+Z", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "ForestCentralRampS", 174, 218, 660, 686, 16.0, 22.0, "-Z", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "ForestCentralRampW", 16, 40, 520, 560, 16.0, 22.0, "+X", F.GrassLow, Enum.Material.Grass)
	buildRamp(terrainFolder, "ForestCentralRampE", 340, 366, 520, 560, 16.0, 22.0, "-X", F.GrassLow, Enum.Material.Grass)

	-- Higher Pomme Ruins Plateau inside Central Glade (Y = 27.0)
	buildCliff(terrainFolder, "ForestPommePlateau", 110, 250, 495, 595, 22.0, 27.0, F.GrassMid, F.CliffDark)
	buildRamp(terrainFolder, "ForestPommeRampN", 164, 198, 474, 495, 22.0, 27.0, "+Z", F.CliffSlate, Enum.Material.Slate)

	-- District B: Western Deep Canyon & Bjorn Cave Approach (X = -120..40, Z = 400..880, Y = 16 -> 18 -> 26)
	buildCliff(terrainFolder, "ForestWestCanyonFloor", -120, 20, 460, 700, 16.0, 18.0, F.GrassDark, F.CliffDark)
	buildRamp(terrainFolder, "ForestWestCanyonRampN", -64, -20, 444, 460, 16.0, 18.0, "+Z", F.TrailDirt, Enum.Material.Ground)
	buildCliff(terrainFolder, "ForestWestHighBluff", -120, 30, 710, 920, 16.0, 28.0, F.GrassMid, F.CliffSlate)
	buildRamp(terrainFolder, "ForestWestBluffRamp", -68, -28, 682, 710, 18.0, 28.0, "+Z", F.CliffSlate, Enum.Material.Slate)

	-- District C: Eastern Woodland Ridge (Theodore's Cabin + Elite Barracks Crevice, X = 370..620, Z = 380..750)
	buildCliff(terrainFolder, "ForestEastRidgeLow", 370, 620, 390, 740, 16.0, 24.0, F.GrassMid, F.CliffSlate)
	buildRamp(terrainFolder, "ForestEastRidgeRampW", 344, 370, 446, 488, 16.0, 24.0, "+X", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "ForestEastRidgeRampS", 468, 514, 740, 768, 16.0, 24.0, "-Z", F.TrailDirt, Enum.Material.Ground)
	buildCliff(terrainFolder, "ForestTheodoreTerrace", 440, 590, 450, 580, 24.0, 30.0, F.GrassMid, F.CliffDark)
	buildRamp(terrainFolder, "ForestTheodoreRamp", 418, 440, 496, 534, 24.0, 30.0, "+X", F.CliffSlate, Enum.Material.Slate)

	-- District D: Southern Ancient Grove Amphitheater (X = 30..470, Z = 700..960, Y = 16 -> 26 -> 36)
	buildCliff(terrainFolder, "ForestSouthGroveMid", 50, 460, 710, 940, 16.0, 26.0, F.GrassLow, F.CliffSlate)
	buildRamp(terrainFolder, "ForestSouthGroveRampN", 174, 224, 682, 710, 16.0, 26.0, "+Z", F.TrailDirt, Enum.Material.Ground)
	buildCliff(terrainFolder, "ForestSouthOverlookHigh", 120, 380, 810, 930, 26.0, 36.0, F.GrassMid, F.CliffDark)
	buildRamp(terrainFolder, "ForestSouthOverlookRamp", 218, 262, 782, 810, 26.0, 36.0, "+Z", F.CliffSlate, Enum.Material.Slate)

	-- District E: Southeast Sandy Forest Coastline (Forest3.png! X = 540..735, Z = 760..960, Y = 16 -> 8 -> 1.8)
	buildRamp(terrainFolder, "ForestCoastRamp1", 618, 654, 790, 844, 8.0, 16.0, "-X", F.TrailDirt, Enum.Material.Ground)
	buildCliff(terrainFolder, "ForestCoastMidStep", 654, 686, 760, 950, -4.0, 8.0, F.GrassLow, F.CliffSlate)
	buildRamp(terrainFolder, "ForestCoastRamp2", 686, 708, 800, 848, 1.8, 8.0, "-X", F.ShoreSand, Enum.Material.Sand)
	makePart(terrainFolder, "ForestSandyBeach", Vector3.new(66, 5.8, 210), CFrame.new(732, -1.1, 860), F.ShoreSand, Enum.Material.Sand, true, true)

	-- Winding Main Earth Woodland Trails guiding exploration across all districts
	makePart(terrainFolder, "ForestMainTrail1", Vector3.new(20, 0.22, 78), CFrame.new(196, 16.08, 370), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestMainTrail2", Vector3.new(18, 0.22, 92), CFrame.new(196, 22.08, 616), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestTrailToWest", Vector3.new(164, 0.22, 16), CFrame.new(-32, 16.08, 418), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestTrailToEast", Vector3.new(170, 0.22, 16), CFrame.new(278, 16.08, 418), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestTrailToCoast", Vector3.new(148, 0.22, 16), CFrame.new(548, 16.08, 818), F.TrailDirt, Enum.Material.Ground, false, false)

	-- ---------------------------------------------------------------- 3. COLOSSAL TOWERING FOGGY PERIMETER CLIFFS (Scale Illusion!)
	-- Multi-layered 60 -> 115 -> 180 stud stepped Slate mountain walls fading into thick emerald-teal fog
	-- West Mega-Cliff Wall (houses Bjorn Cave at X = -115, Z = 540..620, Y = 18..46 — leaves Mystery Store crevice open at Z = 528..540!)
	buildCliff(terrainFolder, "MegaCliffW_North", -260, -120, 320, 526, -4, 68, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffW_NorthPeak", -320, -170, 330, 520, 68, 132, F.GrassLow, F.CliffDistant)
	buildCliff(terrainFolder, "MegaCliffW_AboveBjorn", -280, -114, 528, 632, 48, 118, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffW_AboveBjornPeak", -330, -165, 535, 625, 118, 178, F.GrassLow, F.CliffDistant)
	buildCliff(terrainFolder, "MegaCliffW_South", -260, -120, 626, 980, -4, 74, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffW_SouthPeak", -330, -175, 650, 990, 74, 148, F.GrassLow, F.CliffDistant)

	-- Far South Colossal Horizon Cliff Range (Z = 950..1220, climbing up to Y = 186 into the fog!)
	buildCliff(terrainFolder, "MegaCliffS_West", -240, 140, 950, 1090, -4, 78, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffS_WestSpire", -210, 110, 1010, 1170, 78, 154, F.GrassLow, F.CliffDistant)
	buildCliff(terrainFolder, "MegaCliffS_Center", 120, 520, 955, 1110, -4, 88, F.GrassDark, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffS_CenterPeak", 160, 480, 1030, 1210, 88, 184, F.GrassLow, F.CliffDistant)
	buildCliff(terrainFolder, "MegaCliffS_East", 480, 710, 955, 1095, -4, 68, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffS_EastPeak", 510, 680, 1020, 1180, 68, 136, F.GrassLow, F.CliffDistant)

	-- East Mega-Cliff Wall (Z = 340..765 — leaves Southeast Coast open at Z = 765..960 for the sandy shore & sea vista!)
	buildCliff(terrainFolder, "MegaCliffE_Main", 620, 760, 340, 765, -4, 72, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffE_Peak", 665, 835, 360, 745, 72, 142, F.GrassLow, F.CliffDistant)
	-- Dramatic sea-side dark cliff backdrop behind Taurus's campfire (Forest3.png!)
	buildCliff(terrainFolder, "ForestCoastBackdropCliff", 695, 755, 725, 788, -4, 58, F.GrassDark, F.CliffDark)

	-- Far Distant Foggy Horizon Silhouette Peaks (Persistent so players ALWAYS feel vast scale!)
	local horizon = Instance.new("Model")
	horizon.Name = "ForestDistantHorizonCliffs"
	horizon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	makePart(horizon, "FarPeakSW", Vector3.new(260, 220, 180), CFrame.new(-360, 95, 1140), F.CliffDistant, Enum.Material.Slate, false, false)
	makePart(horizon, "FarPeakS", Vector3.new(340, 245, 190), CFrame.new(310, 108, 1340), F.CliffDistant, Enum.Material.Slate, false, false)
	makePart(horizon, "FarPeakSE", Vector3.new(220, 175, 160), CFrame.new(960, 72, 1020), F.CliffDistant, Enum.Material.Slate, false, false)
	horizon.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 4. LANDMARKS INSPIRED BY LOCATIONS/ SCREENSHOTS
	-- Ranger Campfire near trailhead
	buildForestCampfire(landmarksFolder, "ForestTrailheadCampfire", Vector3.new(170, 16.0, 386), true)

	-- Pomme's Checkered Blanket & Ruins on Central Plateau (Forest4.png)
	buildPommeStand(landmarksFolder, Vector3.new(182, 27.0, 542))

	-- Fallen & Leaning Ancient Stone Temple Pillars scattered through Central Glade & Southern Grove (Forest.png!)
	buildFallenPillar(landmarksFolder, "FallenPillar_1", CFrame.new(136, 20.5, 428) * CFrame.Angles(math.rad(14), math.rad(18), math.rad(46)), 20, 3.4)
	buildFallenPillar(landmarksFolder, "FallenPillar_2", CFrame.new(258, 23.6, 512) * CFrame.Angles(math.rad(88), math.rad(35), 0), 22, 3.2)
	buildFallenPillar(landmarksFolder, "FallenPillar_3", CFrame.new(78, 19.2, 620) * CFrame.Angles(math.rad(22), math.rad(-24), math.rad(-54)), 24, 3.6)
	buildFallenPillar(landmarksFolder, "FallenPillar_4", CFrame.new(312, 27.6, 756) * CFrame.Angles(math.rad(86), math.rad(-18), 0), 26, 3.8)
	buildFallenPillar(landmarksFolder, "FallenPillar_5", CFrame.new(186, 37.8, 868) * CFrame.Angles(math.rad(18), math.rad(42), math.rad(50)), 22, 3.4)
	-- Standing weathered temple ruins flanking the Southern Grove overlook
	makePart(landmarksFolder, "RuinPillarTallA", Vector3.new(4.2, 24, 4.2), CFrame.new(210, 48, 850), F.RuinStone, Enum.Material.Slate, true, true)
	makePart(landmarksFolder, "RuinPillarTallB", Vector3.new(4.2, 18, 4.2), CFrame.new(274, 45, 850), F.RuinStone, Enum.Material.Slate, true, true)

	-- Cracked dark-stone ruin ledges (Forest1.png!)
	buildCrackedStoneShelf(landmarksFolder, "CrackedLedge_1", CFrame.new(294, 22.0, 466) * CFrame.Angles(0, math.rad(-18), 0), 22, 8.5, 11)
	buildCrackedStoneShelf(landmarksFolder, "CrackedLedge_2", CFrame.new(540, 24.0, 680) * CFrame.Angles(0, math.rad(28), 0), 26, 9.5, 12)
	buildCrackedStoneShelf(landmarksFolder, "CrackedLedge_3", CFrame.new(96, 26.0, 780) * CFrame.Angles(0, math.rad(-32), 0), 24, 9.0, 12)

	-- Walkable Bjorn Cave Interior + Hidden MYSTERY STORE doorway in Western Canyon (BjornCave.png!)
	buildBjornCaveAndMysteryStore(landmarksFolder)

	-- Theodore's Vampire Cabin + Alchemy Cauldron on Eastern Terrace (Forest2.png!)
	buildTheodoreCabin(landmarksFolder, Vector3.new(520, 30.0, 514), -90)

	-- Elite Knight Barracks Cliff Crevice Entrance on East Mega-Cliff wall (forest.md!)
	local ekb = Instance.new("Model")
	ekb.Name = "EliteBarracksCrevice"
	ekb.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local ekbDoor = makePart(ekb, "CreviceVoid", Vector3.new(2.0, 14, 9), CFrame.new(619, 31.0, 636), Color3.fromRGB(16, 18, 22), Enum.Material.SmoothPlastic, true, false)
	makePart(ekb, "CreviceFrameN", Vector3.new(4.2, 16, 3.2), CFrame.new(618, 32.0, 630), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(ekb, "CreviceFrameS", Vector3.new(4.2, 16, 3.2), CFrame.new(618, 32.0, 642), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(ekb, "CreviceLintel", Vector3.new(4.6, 4.0, 16), CFrame.new(618, 40.0, 636), F.CliffDark, Enum.Material.Slate, true, true)
	PM.AttachBillboard(ekbDoor, "Elite Knight Barracks", "Cliff Crevice Entrance", Color3.fromRGB(238, 212, 148), 9.0)
	ekb.Parent = landmarksFolder

	-- Southeast Forest Shore: Campfire + Taurus + Standard Boat Dock + Moored Boat (Forest3.png!)
	buildForestCampfire(landmarksFolder, "ForestShoreCampfire", Vector3.new(732, 1.8, 796), false)
	buildForestNpc(landmarksFolder, "TaurusNPC", "Taurus", "Cobalt Cavern Seeker", Color3.fromRGB(152, 224, 248), CFrame.new(724, 1.8, 794) * CFrame.Angles(0, math.rad(-55), 0), {
		head = Color3.fromRGB(82, 118, 128),
		torso = Color3.fromRGB(36, 38, 42),
		arms = Color3.fromRGB(36, 38, 42),
		legs = Color3.fromRGB(28, 30, 34),
		horns = true,
		beard = true,
	})
	-- Forest Standard Boat Dock (travel_and_interactables.md)
	local dock = Instance.new("Model")
	dock.Name = "ForestStandardDock"
	dock.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(dock, "DockDeck", Vector3.new(26, 0.75, 10), CFrame.new(774, 2.0, 882), B.WoodCharred, Enum.Material.WoodPlanks, true, true)
	for _, dx in { 766, 776, 786 } do
		for _, dz in { 877.6, 886.4 } do
			makePart(dock, "DockPost", Vector3.new(0.95, 6.2, 0.95), CFrame.new(dx, -1.2, dz), B.WoodDeep, Enum.Material.Wood, true, true)
		end
	end
	local dPost = makePart(dock, "DockSignPost", Vector3.new(0.65, 4.8, 0.65), CFrame.new(766, 4.4, 877.6), B.WoodDeep, Enum.Material.Wood, true, false)
	PM.AttachBillboard(dPost, "Forest Dock", "Standard Boat Dock", Color3.fromRGB(168, 240, 174), 3.0)
	dock.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 5. MASSIVE PILGRAMMED BLOCKY-CANOPY GIANT FOREST TREES (~48 trees!)
	-- Distributed across all tiers + perched high on cliff ridges for dense layered misty silhouettes (Forest.png!)
	local giantTrees: { { number } } = {
		-- North Entry & Trailhead Rim
		{ 126, 16.0, 368, 22, 1 }, { 268, 16.0, 372, 24, 2 }, { 64, 16.0, 388, 26, 3 }, { 326, 16.0, 384, 24, 1 },
		{ -28, 16.0, 380, 26, 2 }, { -86, 16.0, 412, 28, 1 }, { 424, 24.0, 416, 26, 2 }, { 540, 24.0, 412, 28, 3 },
		-- Central Ancient Pillars Glade (Forest.png dense canopy layer)
		{ 84, 22.0, 466, 24, 1 }, { 148, 22.0, 456, 26, 2 }, { 246, 22.0, 454, 25, 3 }, { 312, 22.0, 502, 27, 1 },
		{ 68, 22.0, 548, 28, 2 }, { 296, 22.0, 594, 24, 3 }, { 130, 22.0, 628, 26, 1 }, { 242, 22.0, 636, 28, 2 },
		{ 132, 27.0, 514, 22, 3 }, { 228, 27.0, 568, 24, 1 },
		-- Western Deep Canyon & High Bluff
		{ -62, 18.0, 496, 28, 2 }, { -32, 18.0, 568, 26, 1 }, { -78, 18.0, 642, 30, 3 }, { 6, 16.0, 668, 25, 2 },
		{ -82, 28.0, 764, 30, 1 }, { -22, 28.0, 822, 28, 2 }, { -76, 28.0, 884, 32, 3 },
		-- Eastern Ridge & Around Theodore's Cabin
		{ 398, 24.0, 512, 26, 1 }, { 416, 24.0, 616, 28, 2 }, { 564, 24.0, 620, 26, 3 }, { 474, 24.0, 696, 30, 1 },
		{ 572, 24.0, 706, 26, 2 }, { 468, 30.0, 474, 22, 3 }, { 568, 30.0, 554, 24, 1 },
		-- Southern Ancient Grove Cathedral (deepest giant redwoods!)
		{ 86, 26.0, 744, 32, 2 }, { 154, 26.0, 738, 30, 1 }, { 286, 26.0, 736, 32, 3 }, { 398, 26.0, 748, 30, 2 },
		{ 74, 26.0, 858, 34, 1 }, { 418, 26.0, 868, 32, 3 }, { 154, 36.0, 846, 28, 2 }, { 338, 36.0, 852, 30, 1 },
		{ 246, 36.0, 902, 34, 2 },
		-- High Cliff Crown Silhouette Trees (perched atop the 42-88 stud perimeter cliffs for insane foggy depth!)
		{ 84, 42.0, 324, 24, 1 }, { 312, 42.0, 324, 26, 2 }, { -168, 68.0, 452, 28, 1 },
		{ -174, 74.0, 760, 30, 2 }, { 668, 72.0, 520, 28, 3 }, { 248, 88.0, 990, 34, 1 }, { 420, 88.0, 996, 32, 2 },
	}
	for _, t in giantTrees do
		buildPilgrammedForestTree(natureFolder, Vector3.new(t[1], t[2], t[3]), t[4], t[5])
	end

	-- Berry Clusters & Forest Ore Deposits (Copper & Zinc per forest.md)
	for idx, bp in {
		{ 152, 22.0, 464, true }, { 242, 22.0, 462, false }, { 82, 22.0, 556, true },
		{ 404, 24.0, 520, false }, { 158, 26.0, 746, true }, { 282, 26.0, 744, false },
	} do
		local bCol = if bp[4] then Color3.fromRGB(196, 42, 46) else Color3.fromRGB(54, 114, 212)
		makePart(natureFolder, "ForestBerryBush" .. tostring(idx), Vector3.new(2.6, 1.4, 2.6), CFrame.new(bp[1], bp[2] + 0.7, bp[3]), F.CanopyB, Enum.Material.Grass, false, false)
		makePart(natureFolder, "ForestBerry" .. tostring(idx), Vector3.new(0.7, 0.7, 0.7), CFrame.new(bp[1] + 0.7, bp[2] + 1.35, bp[3] + 0.4), bCol, Enum.Material.SmoothPlastic, false, false)
	end
	for idx, ore in {
		{ -96, 18.0, 520, Color3.fromRGB(198, 122, 74) }, -- Copper
		{ -46, 28.0, 738, Color3.fromRGB(168, 182, 194) }, -- Zinc
		{ 594, 24.0, 570, Color3.fromRGB(198, 122, 74) }, -- Copper
		{ 358, 36.0, 896, Color3.fromRGB(168, 182, 194) }, -- Zinc
	} do
		makePart(natureFolder, "ForestOreRock" .. tostring(idx), Vector3.new(3.6, 2.4, 3.2), CFrame.new(ore[1], ore[2] + 1.1, ore[3]), F.CliffDark, Enum.Material.Slate, true, false)
		makePart(natureFolder, "ForestOreVein" .. tostring(idx), Vector3.new(1.5, 1.3, 1.4), CFrame.new(ore[1] + 0.7, ore[2] + 2.0, ore[3] + 0.3), ore[4], Enum.Material.Metal, false, false)
	end
end

return ForestBuilder
