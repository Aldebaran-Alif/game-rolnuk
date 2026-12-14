--!strict
-- Massive 10x Pilgrammed "The Forest" — CENTRAL CONTINENTAL HUB Builder!
-- Sits right in the heart of the world (X = 336..1120, Z = -440..+440 = ~690,000 sq studs, >11x old Forest)
-- acting as the misty wooded bridge connecting ALL outer realms:
--   - WEST  (-X, X = 304..344, Z = -28..+28): Twin-Cliff Stone Canyon Staircase from The Prairie (Y = 8 -> 16)
--   - NORTH (-Z, Z = -448, X = 692..740 & 850..886): 2 Natural Cliff Pass Ramps descending into BIG BAY (Y = 16 -> 4)
--   - EAST  (+X, X = 1114, Z = -28..+28): Canyon Pass descending into DESERT OF FOREBODING TERROR (Y = 16 -> 12)
--   - SOUTH (+Z, Z = +440, X = 692..744): Southern Frontier Gateway Arch for future realms + SE Forest Coast Dock
-- Preserves all Pilgrammed Forest landmarks (Forest.png, Forest1-4.png, BjornCave.png, Simon's Cabin.png).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PM = require(script.Parent:WaitForChild("PilgrammedMaterials"))
local F = PM.Forest
local B = PM.BigBay

local makePart = PM.MakePart
local makeWedge = PM.MakeWedge
local buildCliff = PM.BuildCliffBlock
local buildRamp = PM.BuildSlopeRamp

local ForestBuilder = {}

-- Non-Blocky Stylized RPG Forest Tree using ReplicatedStorage.PrairieFoliageTemplates (PrairieTree_1/2/3),
-- tinted in rich deep woodland greens so the Forest skyline harmonizes seamlessly with The Prairie!
local function buildPilgrammedForestTree(parent: Instance, pos: Vector3, height: number, variant: number)
	local pack = ReplicatedStorage:FindFirstChild("PrairieFoliageTemplates")
	local tmplIdx = ((variant - 1) % 3) + 1
	local tmpl = if pack then pack:FindFirstChild("PrairieTree_" .. tostring(tmplIdx)) else nil
	local leaf = if variant == 1 then Color3.fromRGB(58, 108, 50) elseif variant == 2 then Color3.fromRGB(48, 96, 48) else Color3.fromRGB(72, 118, 56)

	if tmpl and tmpl:IsA("Model") then
		local cl = tmpl:Clone()
		cl.Name = "PilgrammedForestTree"
		cl.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local targetH = math.clamp(height * 1.48, 22.0, 50.0)
		cl:ScaleTo(targetH / 20.0)
		local yaw = math.rad(((math.floor(pos.X * 7 + pos.Z * 13) % 360) + 360) % 360)
		cl:PivotTo(CFrame.new(pos - Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, yaw, 0))
		for _, desc in cl:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				local isCanopy = string.find(string.lower(desc.Name), "canopy", 1, true) ~= nil
				if isCanopy then
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
					desc.CastShadow = true
					desc.Material = Enum.Material.LeafyGrass
					desc.Color = leaf
				else
					desc.CanCollide = true
					desc.CanQuery = true
					desc.CanTouch = false
					desc.CastShadow = true
					desc.Material = Enum.Material.Wood
					desc.Color = F.BarkDark
				end
			end
		end
		cl.Parent = parent
		return
	end

	-- Organic rounded non-blocky fallback (cylindrical trunk + ball canopy clusters)
	local m = Instance.new("Model")
	m.Name = "PilgrammedForestTree"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local s = math.clamp(height / 20.0, 0.85, 2.0)
	local tw = 3.2 * s
	local cw = 20.0 * s
	local trunk = makePart(m, "Trunk", Vector3.new(height, tw, tw), CFrame.new(pos + Vector3.new(0, height * 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), F.BarkDark, Enum.Material.Wood, true, true)
	trunk.Shape = Enum.PartType.Cylinder
	local crownY = pos.Y + height + 1.5 * s
	for idx, pf in {
		{ x = 0, y = 2.6 * s, z = 0, r = cw * 0.56 },
		{ x = cw * 0.28, y = 0, z = cw * 0.14, r = cw * 0.44 },
		{ x = -cw * 0.28, y = 0.4 * s, z = -cw * 0.16, r = cw * 0.46 },
		{ x = 0.10 * cw, y = 0.2 * s, z = -cw * 0.26, r = cw * 0.40 },
		{ x = -0.10 * cw, y = -0.2 * s, z = cw * 0.26, r = cw * 0.40 },
	} do
		local puff = makePart(m, "Canopy_" .. tostring(idx), Vector3.new(pf.r, pf.r * 0.78, pf.r), CFrame.new(pos.X + pf.x, crownY + pf.y, pos.Z + pf.z), leaf, Enum.Material.LeafyGrass, false, true)
		puff.Shape = Enum.PartType.Ball
	end
	m.Parent = parent
end

-- Fallen / leaning ancient stone temple pillar (Forest.png)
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
		makePart(m, "AppleStem", Vector3.new(0.22, 0.6, 0.22), cf * CFrame.new(0, ty + 2.6, 0), F.BarkDark, Enum.Material.Wood, false, false)
	end
	if opts.horns then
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

-- Pomme's Red & Blue Checkered Blanket & Low Stone Ruin Walls (Forest4.png)
local function buildPommeStand(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "PommeFruitBlanket"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos)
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

-- Theodore's Vampire Cabin with 4-pane window, blood vials table & Alchemy Cauldron (Forest2.png)
local function buildTheodoreCabin(parent: Instance, pos: Vector3, yawDeg: number)
	local m = Instance.new("Model")
	m.Name = "TheodoresForestCabin"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(m, "Floor", Vector3.new(20, 0.9, 18), cf * CFrame.new(0, 0.45, 0), F.CabinDark, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallBack", Vector3.new(20, 11, 1.1), cf * CFrame.new(0, 6.0, -8.45), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallLeft", Vector3.new(1.1, 11, 18), cf * CFrame.new(-9.45, 6.0, 0), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightLow", Vector3.new(1.1, 3.8, 18), cf * CFrame.new(9.45, 2.4, 0), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightTop", Vector3.new(1.1, 3.2, 18), cf * CFrame.new(9.45, 9.9, 0), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightS", Vector3.new(1.1, 4.4, 5.5), cf * CFrame.new(9.45, 6.4, 6.25), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallRightN", Vector3.new(1.1, 4.4, 5.5), cf * CFrame.new(9.45, 6.4, -6.25), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WinMullionV", Vector3.new(0.8, 4.4, 0.7), cf * CFrame.new(9.45, 6.4, 0), F.CabinDark, Enum.Material.Wood, false, false)
	makePart(m, "WinMullionH", Vector3.new(0.8, 0.7, 7.2), cf * CFrame.new(9.45, 6.4, 0), F.CabinDark, Enum.Material.Wood, false, false)
	makePart(m, "WallFrontL", Vector3.new(6.8, 11, 1.1), cf * CFrame.new(-6.6, 6.0, 8.45), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "WallFrontR", Vector3.new(6.8, 11, 1.1), cf * CFrame.new(6.6, 6.0, 8.45), F.CabinWood, Enum.Material.WoodPlanks, true, true)
	makePart(m, "DoorLintel", Vector3.new(6.6, 2.8, 1.2), cf * CFrame.new(0, 10.1, 8.45), F.CabinDark, Enum.Material.WoodPlanks, true, true)
	makePart(m, "RoofLow", Vector3.new(22.4, 1.2, 20.4), cf * CFrame.new(0, 11.9, 0), F.CabinDark, Enum.Material.WoodPlanks, true, true)
	makePart(m, "RoofTop", Vector3.new(19.0, 1.0, 17.0), cf * CFrame.new(0, 12.9, 0), F.CabinDark, Enum.Material.WoodPlanks, true, true)

	makePart(m, "TableTop", Vector3.new(4.8, 0.5, 3.6), cf * CFrame.new(-5.2, 3.3, -3.2), F.CabinDark, Enum.Material.WoodPlanks, true, false)
	for _, tx in { -7.0, -3.4 } do
		for _, tz in { -4.6, -1.8 } do
			makePart(m, "TableLeg", Vector3.new(0.55, 2.4, 0.55), cf * CFrame.new(tx, 1.9, tz), F.CabinDark, Enum.Material.Wood, false, false)
		end
	end
	makePart(m, "BloodVialA", Vector3.new(0.45, 1.25, 0.45), cf * CFrame.new(-6.2, 4.15, -3.8), Color3.fromRGB(186, 28, 32), Enum.Material.Neon, false, false)
	makePart(m, "BloodVialB", Vector3.new(0.45, 1.25, 0.45), cf * CFrame.new(-4.4, 4.15, -3.8), Color3.fromRGB(186, 28, 32), Enum.Material.Neon, false, false)

	local cauld = makePart(m, "AlchemyCauldron", Vector3.new(4.2, 3.4, 4.2), cf * CFrame.new(5.8, 2.6, -2.5), Color3.fromRGB(54, 62, 70), Enum.Material.Metal, true, true)
	makePart(m, "CauldronBrew", Vector3.new(3.4, 0.4, 3.4), cf * CFrame.new(5.8, 4.15, -2.5), Color3.fromRGB(78, 176, 124), Enum.Material.Neon, false, false)
	PM.AttachBillboard(cauld, "Alchemy Cauldron", "Theodore's Cabin", Color3.fromRGB(168, 242, 186), 3.4)

	makePart(m, "PaintingFrame", Vector3.new(3.4, 2.8, 0.3), cf * CFrame.new(2.2, 6.8, -7.75), F.CabinDark, Enum.Material.Wood, false, false)
	makePart(m, "PaintingArt", Vector3.new(2.8, 2.2, 0.14), cf * CFrame.new(2.2, 6.8, -7.56), Color3.fromRGB(196, 112, 42), Enum.Material.SmoothPlastic, false, false)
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

-- Walkable Moody Blue-Fog Bjorn Cave Interior + Hidden MYSTERY STORE (BjornCave.png)
-- Carved into the Northwest Forest Mega-Cliff (X = 420..520, Z = -465..-385, opening South into Forest at Z = -385!)
local function buildBjornCaveAndMysteryStore(parent: Instance)
	local m = Instance.new("Model")
	m.Name = "BjornCaveComplex"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cx, cz, yFloor = 470, -425, 16.0
	local h = 28.0
	local yMid = yFloor + h * 0.5

	makePart(m, "BjornFloor", Vector3.new(84, 3.0, 84), CFrame.new(cx, yFloor - 1.40, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornCeiling", Vector3.new(86, 4.0, 86), CFrame.new(cx, yFloor + h + 2.0, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornWallN", Vector3.new(86, h + 4, 4.0), CFrame.new(cx, yMid, -467), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornWallW", Vector3.new(4.0, h + 4, 86), CFrame.new(428, yMid, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	makePart(m, "BjornWallE", Vector3.new(4.0, h + 4, 86), CFrame.new(512, yMid, cz), F.BjornSlate, Enum.Material.Slate, true, true)
	-- South Cave Mouth Wall (Z = -383) with wide 22x18 entrance opening at X = 459..481
	makePart(m, "BjornMouthW", Vector3.new(30, h + 4, 4.0), CFrame.new(444, yMid, -383), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "BjornMouthE", Vector3.new(30, h + 4, 4.0), CFrame.new(496, yMid, -383), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "BjornMouthTop", Vector3.new(26, 12.0, 5.0), CFrame.new(cx, yFloor + 23.0, -383), F.CliffDark, Enum.Material.Slate, true, true)

	-- Stepped rock platforms inside Bjorn Cave (BjornCave.png)
	makePart(m, "BjornShelfMid", Vector3.new(28, 3.6, 30), CFrame.new(470, yFloor + 1.8, -420), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(m, "BjornShelfDeep", Vector3.new(40, 6.0, 26), CFrame.new(466, yFloor + 3.0, -450), F.CliffDark, Enum.Material.Slate, true, true)
	buildRamp(m, "BjornRampInner", 460, 480, -440, -430, yFloor + 3.6, yFloor + 6.0, "-Z", F.CliffSlate, Enum.Material.Slate)

	-- Hanging glowing blue slime drips (BjornCave.png)
	for idx, drip in {
		{ 452, -405, 13 }, { 486, -418, 15 }, { 460, -438, 11 }, { 488, -448, 14 }, { 446, -432, 10 },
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

	for _, lz in { -408, -446 } do
		local anc = makePart(m, "BjornLightAnchor", Vector3.new(1, 0.5, 1), CFrame.new(cx, yFloor + h - 2.0, lz), F.BjornSlime, Enum.Material.SmoothPlastic, false, false)
		anc.Transparency = 1
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(48, 152, 224)
		pl.Brightness = 2.0
		pl.Range = 58
		pl.Shadows = false
		pl.Parent = anc
	end

	local signPost = makePart(m, "BjornSignPost", Vector3.new(0.7, 6.2, 0.7), CFrame.new(455, yFloor + 3.1, -376), F.CabinDark, Enum.Material.Wood, true, false)
	PM.AttachBillboard(signPost, "Bjorn Cave", "Slime Cavern", Color3.fromRGB(118, 212, 255), 4.0)

	-- Hidden MYSTERY STORE doorway tucked behind a cliff boulder just right (+X) of Bjorn Cave entrance (forest.md)
	local mDoor = makePart(m, "MysteryStoreDoor", Vector3.new(5.2, 8.2, 1.2), CFrame.new(524, yFloor + 4.1, -381), Color3.fromRGB(38, 28, 44), Enum.Material.WoodPlanks, true, true)
	makePart(m, "MysteryScreenRock", Vector3.new(12.0, 14.0, 6.0), CFrame.new(524, yFloor + 7.0, -371), F.CliffDark, Enum.Material.Slate, true, true)
	PM.AttachBillboard(mDoor, "???", "Hidden Door", Color3.fromRGB(196, 152, 255), 5.2)

	m.Parent = parent
end

-- 4-Way Central Hub Crossroads Signpost right in the heart of The Forest (X = 716, Y = 22.0, Z = 0)
local function buildForestHubSignpost(parent: Instance, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "ForestHubCrossroadsSignpost"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	makePart(m, "Base", Vector3.new(3.8, 1.0, 3.8), CFrame.new(pos + Vector3.new(0, 0.5, 0)), F.CliffDark, Enum.Material.Cobblestone, true, true)
	makePart(m, "Post", Vector3.new(0.95, 14.0, 0.95), CFrame.new(pos + Vector3.new(0, 7.0, 0)), F.CabinDark, Enum.Material.Wood, true, true)

	-- Board 1 (Facing -X toward players arriving from Prairie): DESERT AHEAD ->
	local bEast = makePart(m, "SignDesert", Vector3.new(0.45, 2.2, 11.4), CFrame.new(pos + Vector3.new(-0.7, 12.2, 0)), F.CabinWood, Enum.Material.WoodPlanks, false, false)
	PM.AttachSignLabel(bEast, Enum.NormalId.Left, "^  DESERT AHEAD  ^", Color3.fromRGB(255, 214, 112))
	PM.AttachSignLabel(bEast, Enum.NormalId.Right, "^  THE PRAIRIE  ^", Color3.fromRGB(172, 246, 154))

	-- Board 2 (Left / North -Z): <- BIG BAY
	local bNorth = makePart(m, "SignBigBay", Vector3.new(0.42, 2.1, 9.4), CFrame.new(pos + Vector3.new(0, 9.4, -4.9)), F.CabinWood, Enum.Material.WoodPlanks, false, false)
	PM.AttachSignLabel(bNorth, Enum.NormalId.Left, "<-  BIG BAY", Color3.fromRGB(142, 238, 255))
	PM.AttachSignLabel(bNorth, Enum.NormalId.Right, "BIG BAY  ->", Color3.fromRGB(142, 238, 255))

	-- Board 3 (Right / South +Z): SOUTHERN FRONTIER ->
	local bSouth = makePart(m, "SignSouth", Vector3.new(0.42, 2.1, 10.6), CFrame.new(pos + Vector3.new(0, 6.6, 5.5)), F.CabinWood, Enum.Material.WoodPlanks, false, false)
	PM.AttachSignLabel(bSouth, Enum.NormalId.Left, "FRONTIER / COAST  ->", Color3.fromRGB(214, 244, 184))
	PM.AttachSignLabel(bSouth, Enum.NormalId.Right, "<-  FRONTIER / COAST", Color3.fromRGB(214, 244, 184))

	m.Parent = parent
end

-- ============================================================================
-- MASTER CENTRAL 10x FOREST BUILD ENTRYPOINT
-- ============================================================================
function ForestBuilder.Build(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder)
	-- ---------------------------------------------------------------- 1. WEST ENTRY: Soft Wooded Foothills & Stone Staircase from The Prairie!
	-- Climbs East (+X) from Prairie Smooth Grass (X = 304, Y = 8.0) up into The Forest (X = 344, Y = 16.0), Z = -28..+28.
	-- Softened from towering 76-stud sheer walls into gentle 18..26-stud wooded foothills so The Prairie feels open & breathable!
	-- Note: Z = -320..-152 is hollowed out to house the walkable Bandit Mine & Bandit King's Den (BanditMineBuilder.luau)!
	buildCliff(terrainFolder, "ForestWestGateCliffN", 316, 358, -152, -28, -4, 22.0, F.GrassMid, F.CliffSlate)
	buildCliff(terrainFolder, "ForestWestGateCliffN_Top", 332, 358, -148, -48, 22.0, 28.0, F.GrassLow, F.CliffDark)
	buildCliff(terrainFolder, "ForestWestGateCliffS", 316, 358, 28, 320, -4, 22.0, F.GrassMid, F.CliffSlate)
	buildCliff(terrainFolder, "ForestWestGateCliffS_Top", 332, 358, 48, 304, 22.0, 28.0, F.GrassLow, F.CliffDark)

	buildRamp(terrainFolder, "ForestPassStairRamp", 304, 344, -28, 28, 8.0, 16.0, "+X", F.RuinStone, Enum.Material.Cobblestone)
	local stairs = Instance.new("Model")
	stairs.Name = "ForestCanyonStaircase"
	stairs.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for s = 1, 10 do
		local t = s / 11
		makePart(stairs, "StepTread" .. tostring(s), Vector3.new(3.2, 0.55, 55.4), CFrame.new(304 + 40 * t, 8.0 + 8.0 * t - 0.12, 0), F.CliffDark, Enum.Material.Slate, false, false)
	end
	makePart(stairs, "StairWallN", Vector3.new(42, 16.0, 3.2), CFrame.new(324, 14.0, -26.8), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(stairs, "StairWallS", Vector3.new(42, 16.0, 3.2), CFrame.new(324, 14.0, 26.8), F.CliffDark, Enum.Material.Slate, true, true)
	-- Wooden Forest Trailhead Archway facing West (-X) welcoming players from The Prairie
	makePart(stairs, "ForestArchPostN", Vector3.new(3.6, 16.5, 3.6), CFrame.new(348, 24.2, -24), F.CabinDark, Enum.Material.Wood, true, true)
	makePart(stairs, "ForestArchPostS", Vector3.new(3.6, 16.5, 3.6), CFrame.new(348, 24.2, 24), F.CabinDark, Enum.Material.Wood, true, true)
	makePart(stairs, "ForestArchBeam", Vector3.new(4.0, 3.0, 54), CFrame.new(348, 32.0, 0), F.CabinDark, Enum.Material.Wood, true, true)
	local fSign = makePart(stairs, "ForestSignBoard", Vector3.new(0.5, 2.8, 18.0), CFrame.new(345.4, 32.0, 0), F.CabinWood, Enum.Material.WoodPlanks, false, false)
	PM.AttachSignLabel(fSign, Enum.NormalId.Left, "THE FOREST", Color3.fromRGB(152, 246, 146))
	stairs.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 2. MASSIVE CENTRAL CONTINENTAL FOREST FLOOR (754 x 860 studs!)
	-- Spans X = 340..1094, Z = -420..+440 at Y = 16.0 (flush with North Big Bay ramps at Z=-420 & East Desert ramp at X=1094!)
	buildCliff(terrainFolder, "ForestCentralCoreFloor", 340, 1094, -420, 440, -4.0, 16.0, F.GrassLow, F.CliffSlate)

	-- 4 CARDINAL EXIT RAMPS & BRIDGES TO OTHER BIOMES:
	-- (A) NORTH EXITS (-Z -> BIG BAY at Z = -450, Y = 4.0): 2 wide natural cliff descent passes flush with Z = -420!
	buildRamp(terrainFolder, "ForestToBigBayRampW", 692, 740, -450, -420, 4.0, 16.0, "+Z", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "ForestToBigBayRampE", 850, 886, -450, -420, 4.0, 16.0, "+Z", F.TrailDirt, Enum.Material.Ground)

	-- (B) EAST EXIT (+X -> DESERT OF FOREBODING TERROR at X = 1114, Y = 12.0): wide sandy canyon pass flush with X = 1094!
	buildRamp(terrainFolder, "ForestToDesertRamp", 1094, 1116, -28, 28, 12.0, 16.0, "-X", B.SandMain, Enum.Material.Sand)

	-- (C) SOUTH GATEWAY (+Z -> FUTURE REALMS at Z = +440, X = 692..744): grand frontier stone archway!
	local southGate = Instance.new("Model")
	southGate.Name = "ForestSouthernFrontierGate"
	southGate.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(southGate, "GatePillarW", Vector3.new(6.5, 22, 6.5), CFrame.new(688, 27, 434), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(southGate, "GatePillarE", Vector3.new(6.5, 22, 6.5), CFrame.new(748, 27, 434), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(southGate, "GateLintel", Vector3.new(70, 5.5, 7.5), CFrame.new(718, 39, 434), F.CliffDark, Enum.Material.Slate, true, true)
	local sSign = makePart(southGate, "FrontierSign", Vector3.new(0.5, 3.0, 24.0), CFrame.new(718, 39, 429.6) * CFrame.Angles(0, math.rad(90), 0), F.CabinDark, Enum.Material.WoodPlanks, false, false)
	PM.AttachSignLabel(sSign, Enum.NormalId.Left, "SOUTHERN FRONTIER", Color3.fromRGB(218, 244, 178))
	southGate.Parent = landmarksFolder

	-- (D) SOUTHEAST FOREST SANDY COASTLINE (Forest3.png! X = 1094..1210, Z = 220..420, Y = 16 -> 8 -> 1.8)
	buildRamp(terrainFolder, "ForestCoastRamp1", 1094, 1124, 286, 340, 8.0, 16.0, "-X", F.TrailDirt, Enum.Material.Ground)
	buildCliff(terrainFolder, "ForestCoastMidStep", 1124, 1152, 230, 420, -4.0, 8.0, F.GrassLow, F.CliffSlate)
	buildRamp(terrainFolder, "ForestCoastRamp2", 1152, 1172, 294, 342, 1.8, 8.0, "-X", F.ShoreSand, Enum.Material.Sand)
	makePart(terrainFolder, "ForestSandyBeach", Vector3.new(62, 5.8, 210), CFrame.new(1200, -1.1, 325), F.ShoreSand, Enum.Material.Sand, true, true)

	-- ---------------------------------------------------------------- 3. MULTI-TIER INTERIOR WOODLAND SHELVES & CENTRAL CROSSROADS
	-- Central Ancient Pillars Hub Mesa (X = 560..870, Z = -160..+160, Y = 22.0) — 4-way ramp hub!
	buildCliff(terrainFolder, "ForestCenterMesa", 560, 870, -160, 160, 16.0, 22.0, F.GrassMid, F.CliffSlate)
	buildRamp(terrainFolder, "CenterMesaRampW", 532, 560, -24, 24, 16.0, 22.0, "+X", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "CenterMesaRampE", 870, 898, -24, 24, 16.0, 22.0, "-X", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "CenterMesaRampN", 694, 740, -188, -160, 16.0, 22.0, "+Z", F.TrailDirt, Enum.Material.Ground)
	buildRamp(terrainFolder, "CenterMesaRampS", 694, 740, 160, 188, 16.0, 22.0, "-Z", F.TrailDirt, Enum.Material.Ground)

	-- Pomme's Elevated Ruins Shelf in Central Mesa (Y = 27.0)
	buildCliff(terrainFolder, "ForestPommePlateau", 600, 688, -124, -36, 22.0, 27.0, F.GrassMid, F.CliffDark)
	buildRamp(terrainFolder, "ForestPommeRamp", 630, 662, -36, -16, 22.0, 27.0, "-Z", F.CliffSlate, Enum.Material.Slate)

	-- Southwest Ancient Redwood Terrace hosting Theodore's Vampire Cabin (X = 410..630, Z = 200..390, Y = 24.0 -> 30.0)
	buildCliff(terrainFolder, "ForestSWRidge", 410, 630, 200, 390, 16.0, 24.0, F.GrassMid, F.CliffSlate)
	buildRamp(terrainFolder, "ForestSWRidgeRampN", 494, 536, 174, 200, 16.0, 24.0, "+Z", F.TrailDirt, Enum.Material.Ground)
	buildCliff(terrainFolder, "ForestTheodoreTerrace", 450, 580, 250, 360, 24.0, 30.0, F.GrassMid, F.CliffDark)
	buildRamp(terrainFolder, "ForestTheodoreRamp", 580, 602, 286, 322, 24.0, 30.0, "-X", F.CliffSlate, Enum.Material.Slate)

	-- Northeast Woodland Crags (X = 890..1080, Z = -360..-140, Y = 24.0)
	buildCliff(terrainFolder, "ForestNERidge", 890, 1080, -360, -140, 16.0, 24.0, F.GrassLow, F.CliffSlate)
	buildRamp(terrainFolder, "ForestNERidgeRampW", 864, 890, -274, -234, 16.0, 24.0, "+X", F.CliffSlate, Enum.Material.Slate)

	-- Southeast Ancient Grove Overlook (X = 830..1060, Z = 190..390, Y = 26.0)
	buildCliff(terrainFolder, "ForestSERidge", 830, 1060, 190, 390, 16.0, 26.0, F.GrassDark, F.CliffSlate)
	buildRamp(terrainFolder, "ForestSERidgeRampW", 802, 830, 264, 304, 16.0, 26.0, "+X", F.CliffSlate, Enum.Material.Slate)

	-- 4-WAY CONTINENTAL DIRT HIGHWAYS crisscrossing The Forest!
	-- West-East Main Spine: Prairie Stairs (344) -> Center Hub (716) -> Desert Canyon Arch (1114)!
	makePart(terrainFolder, "ForestHighway_W", Vector3.new(190, 0.22, 20), CFrame.new(439, 16.08, 0), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestHighway_CenterWE", Vector3.new(310, 0.22, 20), CFrame.new(715, 22.08, 0), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestHighway_E", Vector3.new(202, 0.22, 20), CFrame.new(997, 16.08, 0), F.TrailDirt, Enum.Material.Ground, false, false)
	-- North-South Spine: Big Bay Pass (-412) -> Center Hub (0) -> Southern Frontier Gate (+434)!
	makePart(terrainFolder, "ForestHighway_N", Vector3.new(20, 0.22, 226), CFrame.new(716, 16.08, -300), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestHighway_CenterN", Vector3.new(20, 0.22, 150), CFrame.new(716, 22.08, -85), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestHighway_CenterS", Vector3.new(20, 0.22, 150), CFrame.new(716, 22.08, 85), F.TrailDirt, Enum.Material.Ground, false, false)
	makePart(terrainFolder, "ForestHighway_S", Vector3.new(20, 0.22, 250), CFrame.new(716, 16.08, 312), F.TrailDirt, Enum.Material.Ground, false, false)
	-- Branch to Big Bay East Pass (X = 868)
	makePart(terrainFolder, "ForestHighway_NEBay", Vector3.new(142, 0.22, 16), CFrame.new(797, 16.08, -386), F.TrailDirt, Enum.Material.Ground, false, false)

	-- ---------------------------------------------------------------- 4. COLOSSAL TOWERING FOGGY PERIMETER CLIFFS (Scale Illusion!)
	-- Leaves all 4 cardinal exits wide open while surrounding every corner with 75-185 stud mega-cliffs!
	-- North Rim Cliffs flanking Big Bay passes (Z = -450..-395, plus above Bjorn Cave at X = 420..520)
	-- MegaCliffNW_Corner houses Bandit King's Den below Y = 56, so keep solid grassy cap Y = 56..62 + stepped eastern ridge!
	buildCliff(terrainFolder, "MegaCliffNW_CornerRoof", 310, 424, -468, -310, 56, 62, F.GrassMid, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffNW_CornerEast", 414, 424, -468, -310, -4, 56, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffNW_Peak", 360, 424, -460, -338, 62, 82, F.GrassLow, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffN_AboveBjorn", 420, 526, -474, -380, 46, 118, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffN_AboveBjornPeak", 432, 514, -468, -390, 118, 174, F.GrassLow, F.CliffDistant)
	buildCliff(terrainFolder, "MegaCliffN_MidW", 528, 691.5, -458, -408, -4, 68, F.GrassDark, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffN_MidE", 740.5, 849.5, -458, -408, -4, 64, F.GrassDark, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffNE_Corner", 886.5, 1140, -468, -365, -4, 76, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffNE_Peak", 930, 1125, -458, -380, 76, 148, F.GrassLow, F.CliffDistant)

	-- South Colossal Horizon Cliff Wall flanking the Southern Frontier Gate (pulled East past X=390 so Prairie South Sea stays wide open!)
	buildCliff(terrainFolder, "MegaCliffS_WestShoulder", 342, 396, 425, 510, -4, 34, F.GrassMid, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffS_West", 392, 686, 425, 540, -4, 82, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffS_WestPeak", 436, 650, 460, 585, 82, 162, F.GrassLow, F.CliffDistant)
	buildCliff(terrainFolder, "MegaCliffS_East", 750, 1160, 425, 540, -4, 82, F.GrassDark, F.CliffSlate)
	buildCliff(terrainFolder, "MegaCliffS_EastPeak", 790, 1120, 460, 595, 82, 174, F.GrassLow, F.CliffDistant)

	-- East Shoulder Cliffs framing Desert Archway & Forest Coast (X = 1105..1170, leaving Z = -28..+28 & Coast Z = 220..420 open!)
	buildCliff(terrainFolder, "MegaCliffE_NorthWall", 1096, 1146, -370, -28, -4, 66, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "MegaCliffE_SouthWall", 1096, 1146, 28, 232, -4, 66, F.GrassDark, F.CliffDark)
	buildCliff(terrainFolder, "ForestCoastBackdropCliff", 1188, 1244, 180, 245, -4, 58, F.GrassDark, F.CliffDark)

	-- Far Distant Foggy Horizon Peaks (Persistent silhouettes creating vast continental scale!)
	local horizon = Instance.new("Model")
	horizon.Name = "ForestDistantHorizonCliffs"
	horizon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	makePart(horizon, "FarPeakSW", Vector3.new(260, 215, 180), CFrame.new(410, 95, 720), F.CliffDistant, Enum.Material.Slate, false, false)
	makePart(horizon, "FarPeakSE", Vector3.new(310, 235, 190), CFrame.new(1020, 104, 740), F.CliffDistant, Enum.Material.Slate, false, false)
	makePart(horizon, "FarPeakFarEast", Vector3.new(220, 185, 180), CFrame.new(1460, 78, 420), F.CliffDistant, Enum.Material.Slate, false, false)
	horizon.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 5. ALL PILGRAMMED FOREST LANDMARKS
	-- West Trailhead Ranger Campfire (right beside forest_trail_mirror!)
	buildForestCampfire(landmarksFolder, "ForestTrailheadCampfire", Vector3.new(382, 16.0, -18), true)
	-- Central 4-Way Hub Crossroads Signpost (guides players to Big Bay, Desert, Prairie & Southern Frontier!)
	buildForestHubSignpost(landmarksFolder, Vector3.new(716, 22.0, 0))

	-- Pomme's Checkered Blanket & Fruit Ruins (Forest4.png)
	buildPommeStand(landmarksFolder, Vector3.new(642, 27.0, -82))

	-- Fallen & Leaning Ancient Stone Temple Pillars (Forest.png!)
	buildFallenPillar(landmarksFolder, "FallenPillar_1", CFrame.new(548, 20.5, -56) * CFrame.Angles(math.rad(14), math.rad(18), math.rad(46)), 20, 3.4)
	buildFallenPillar(landmarksFolder, "FallenPillar_2", CFrame.new(776, 23.6, -78) * CFrame.Angles(math.rad(88), math.rad(35), 0), 22, 3.2)
	buildFallenPillar(landmarksFolder, "FallenPillar_3", CFrame.new(614, 23.2, 86) * CFrame.Angles(math.rad(22), math.rad(-24), math.rad(-54)), 24, 3.6)
	buildFallenPillar(landmarksFolder, "FallenPillar_4", CFrame.new(812, 23.6, 98) * CFrame.Angles(math.rad(86), math.rad(-18), 0), 26, 3.8)
	buildFallenPillar(landmarksFolder, "FallenPillar_5", CFrame.new(938, 27.8, 286) * CFrame.Angles(math.rad(18), math.rad(42), math.rad(50)), 22, 3.4)
	makePart(landmarksFolder, "RuinPillarTallA", Vector3.new(4.2, 24, 4.2), CFrame.new(664, 34, 120), F.RuinStone, Enum.Material.Slate, true, true)
	makePart(landmarksFolder, "RuinPillarTallB", Vector3.new(4.2, 18, 4.2), CFrame.new(768, 31, 120), F.RuinStone, Enum.Material.Slate, true, true)

	-- Cracked dark-stone ruin ledges (Forest1.png)
	buildCrackedStoneShelf(landmarksFolder, "CrackedLedge_1", CFrame.new(958, 24.0, -252) * CFrame.Angles(0, math.rad(-18), 0), 24, 8.5, 11)
	buildCrackedStoneShelf(landmarksFolder, "CrackedLedge_2", CFrame.new(982, 26.0, 326) * CFrame.Angles(0, math.rad(28), 0), 26, 9.5, 12)
	buildCrackedStoneShelf(landmarksFolder, "CrackedLedge_3", CFrame.new(466, 16.0, -142) * CFrame.Angles(0, math.rad(-32), 0), 22, 8.5, 11)

	-- Walkable Bjorn Cave + Hidden MYSTERY STORE (NW Cliff, BjornCave.png)
	buildBjornCaveAndMysteryStore(landmarksFolder)

	-- Theodore's Vampire Cabin + Alchemy Cauldron (SW Redwood Terrace, Forest2.png)
	buildTheodoreCabin(landmarksFolder, Vector3.new(515, 30.0, 305), 0)

	-- Elite Knight Barracks Cliff Crevice Entrance (East Wall, forest.md)
	local ekb = Instance.new("Model")
	ekb.Name = "EliteBarracksCrevice"
	ekb.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local ekbDoor = makePart(ekb, "CreviceVoid", Vector3.new(2.0, 14, 9), CFrame.new(1095, 23.0, 134), Color3.fromRGB(16, 18, 22), Enum.Material.SmoothPlastic, true, false)
	makePart(ekb, "CreviceFrameN", Vector3.new(4.2, 16, 3.2), CFrame.new(1094, 24.0, 128), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(ekb, "CreviceFrameS", Vector3.new(4.2, 16, 3.2), CFrame.new(1094, 24.0, 140), F.CliffDark, Enum.Material.Slate, true, true)
	makePart(ekb, "CreviceLintel", Vector3.new(4.6, 4.0, 16), CFrame.new(1094, 32.0, 134), F.CliffDark, Enum.Material.Slate, true, true)
	PM.AttachBillboard(ekbDoor, "Elite Knight Barracks", "Cliff Crevice Entrance", Color3.fromRGB(238, 212, 148), 9.0)
	ekb.Parent = landmarksFolder

	-- Southeast Forest Shore: Campfire + Taurus + Standard Boat Dock (Forest3.png!)
	buildForestCampfire(landmarksFolder, "ForestShoreCampfire", Vector3.new(1200, 1.8, 260), false)
	buildForestNpc(landmarksFolder, "TaurusNPC", "Taurus", "Cobalt Cavern Seeker", Color3.fromRGB(152, 224, 248), CFrame.new(1192, 1.8, 258) * CFrame.Angles(0, math.rad(-55), 0), {
		head = Color3.fromRGB(82, 118, 128),
		torso = Color3.fromRGB(36, 38, 42),
		arms = Color3.fromRGB(36, 38, 42),
		legs = Color3.fromRGB(28, 30, 34),
		horns = true,
		beard = true,
	})
	local dock = Instance.new("Model")
	dock.Name = "ForestStandardDock"
	dock.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(dock, "DockDeck", Vector3.new(26, 0.75, 10), CFrame.new(1240, 2.0, 346), B.WoodCharred, Enum.Material.WoodPlanks, true, true)
	for _, dx in { 1232, 1242, 1252 } do
		for _, dz in { 341.6, 350.4 } do
			makePart(dock, "DockPost", Vector3.new(0.95, 6.2, 0.95), CFrame.new(dx, -1.2, dz), B.WoodDeep, Enum.Material.Wood, true, true)
		end
	end
	local dPost = makePart(dock, "DockSignPost", Vector3.new(0.65, 4.8, 0.65), CFrame.new(1232, 4.4, 341.6), B.WoodDeep, Enum.Material.Wood, true, false)
	PM.AttachBillboard(dPost, "Forest Dock", "Standard Boat Dock", Color3.fromRGB(168, 240, 174), 3.0)
	dock.Parent = landmarksFolder

	-- ---------------------------------------------------------------- 6. GIANT PILGRAMMED BLOCKY-CANOPY FOREST TREES (~54 trees!)
	local giantTrees: { { number } } = {
		-- West Trailhead & West Glades
		{ 408, 16.0, -74, 24, 1 }, { 414, 16.0, 76, 26, 2 }, { 478, 16.0, -96, 28, 3 }, { 486, 16.0, 92, 26, 1 },
		{ 424, 16.0, -214, 28, 2 }, { 496, 16.0, -276, 30, 1 }, { 596, 16.0, -326, 28, 3 }, { 642, 16.0, -242, 26, 2 },
		-- Central Ancient Pillars Hub Mesa (Forest.png dense layered silhouettes!)
		{ 594, 22.0, -138, 24, 1 }, { 774, 22.0, -124, 26, 2 }, { 836, 22.0, -64, 28, 3 }, { 824, 22.0, 68, 26, 1 },
		{ 764, 22.0, 134, 28, 2 }, { 622, 22.0, 136, 26, 3 }, { 588, 22.0, 52, 24, 1 }, { 674, 27.0, -112, 22, 2 },
		-- North Corridor toward Big Bay
		{ 654, 16.0, -356, 26, 1 }, { 778, 16.0, -342, 28, 2 }, { 812, 16.0, -248, 26, 3 }, { 662, 16.0, -284, 24, 1 },
		-- Northeast Ridge
		{ 924, 24.0, -312, 28, 2 }, { 1018, 24.0, -326, 30, 1 }, { 1034, 24.0, -206, 28, 3 }, { 926, 24.0, -182, 26, 2 },
		-- East Approach toward Desert Canyon
		{ 948, 16.0, -76, 26, 1 }, { 1034, 16.0, -84, 28, 2 }, { 958, 16.0, 82, 28, 3 }, { 1038, 16.0, 74, 26, 1 },
		-- Southwest Ancient Grove & Theodore's Cabin Terrace
		{ 442, 24.0, 228, 30, 2 }, { 436, 24.0, 342, 32, 1 }, { 604, 24.0, 232, 28, 3 }, { 596, 24.0, 356, 30, 2 },
		{ 474, 30.0, 274, 22, 1 }, { 556, 30.0, 338, 24, 3 }, { 662, 16.0, 268, 28, 2 }, { 656, 16.0, 368, 30, 1 },
		-- Southeast Grove & Frontier
		{ 772, 16.0, 258, 28, 3 }, { 768, 16.0, 368, 30, 2 }, { 868, 26.0, 226, 32, 1 }, { 1016, 26.0, 224, 30, 2 },
		{ 874, 26.0, 354, 32, 3 }, { 1018, 26.0, 358, 30, 1 }, { 948, 26.0, 276, 28, 2 },
		-- High Cliff Crown Silhouettes (perched atop the eastern perimeter cliffs, Bandit Mine ridge & softened western wooded hills!)
		{ 342, 28.0, -110, 22, 1 }, { 342, 28.0, 110, 22, 2 }, { 334, 51.0, -210, 22, 2 }, { 336, 51.0, -278, 24, 3 }, { 386, 82.0, -392, 26, 1 },
		{ 610, 68.0, -432, 28, 2 }, { 980, 76.0, -418, 30, 3 }, { 510, 82.0, 475, 34, 1 },
		{ 920, 82.0, 475, 34, 2 }, { 1122, 66.0, -180, 28, 3 }, { 1122, 66.0, 150, 28, 1 },
	}
	for _, t in giantTrees do
		buildPilgrammedForestTree(natureFolder, Vector3.new(t[1], t[2], t[3]), t[4], t[5])
	end

	-- Berry Bushes & Copper/Zinc Ore Deposits (forest.md)
	for idx, bp in {
		{ 598, 22.0, -130, true }, { 768, 22.0, -118, false }, { 628, 22.0, 128, true },
		{ 932, 24.0, -176, false }, { 874, 26.0, 234, true }, { 450, 24.0, 236, false },
	} do
		local bCol = if bp[4] then Color3.fromRGB(196, 42, 46) else Color3.fromRGB(54, 114, 212)
		makePart(natureFolder, "ForestBerryBush" .. tostring(idx), Vector3.new(2.6, 1.4, 2.6), CFrame.new(bp[1], bp[2] + 0.7, bp[3]), F.CanopyB, Enum.Material.Grass, false, false)
		makePart(natureFolder, "ForestBerry" .. tostring(idx), Vector3.new(0.7, 0.7, 0.7), CFrame.new(bp[1] + 0.7, bp[2] + 1.35, bp[3] + 0.4), bCol, Enum.Material.SmoothPlastic, false, false)
	end
	for idx, ore in {
		{ 412, 16.0, -342, Color3.fromRGB(198, 122, 74) }, -- Copper
		{ 556, 16.0, -372, Color3.fromRGB(168, 182, 194) }, -- Zinc
		{ 1046, 24.0, -280, Color3.fromRGB(198, 122, 74) }, -- Copper
		{ 996, 26.0, 282, Color3.fromRGB(168, 182, 194) }, -- Zinc
	} do
		makePart(natureFolder, "ForestOreRock" .. tostring(idx), Vector3.new(3.6, 2.4, 3.2), CFrame.new(ore[1], ore[2] + 1.1, ore[3]), F.CliffDark, Enum.Material.Slate, true, false)
		makePart(natureFolder, "ForestOreVein" .. tostring(idx), Vector3.new(1.5, 1.3, 1.4), CFrame.new(ore[1] + 0.7, ore[2] + 2.0, ore[3] + 0.3), ore[4], Enum.Material.Metal, false, false)
	end
end

return ForestBuilder
