--!strict
-- R6-Matched Matte Stylized RPG Foliage Builder (pilgrammed-world & pilgrammed-economy-crafting):
--   - Builds cohesive hand-crafted stylized RPG trees, young saplings (tunas), and organic bushes
--     harmonized directly with classic Roblox R6 proportions & Smooth Grass Terrain:
--       * Gently curved, organically forked warm matte Wood trunks & roots (zero plastic glare, zero photo-bark)
--       * Layered matte foliage cloud clusters (PartType.Ball with Grass / LeafyGrass material — zero shiny
--         plastic balloon highlights, zero flat blocky cubes!) in 3 warm sunlit green gradients
--       * 3 distinct tree silhouettes (Broad Oak, Tall Meadow, Windswept Arch) + cute young Sapling (Tunas)
--       * Fluffy matte multi-cluster Bushes with vibrant glossy Red/Blue Berries & hidden Mossbud tell flower!

local StylizedFoliageBuilder = {}

export type TreePalette = {
	barkMain: Color3,
	barkDark: Color3,
	leafShadow: Color3,
	leafMid: Color3,
	leafLight: Color3,
}

export type BuiltTreeResult = {
	stumpPart: BasePart,
	upperParts: { { part: BasePart, relCF: CFrame } },
	canopyCenterRelY: number,
	canopyRadius: number,
	trunkRadius: number,
	stumpH: number,
}

export type BuiltBushResult = {
	model: Model,
	primary: BasePart,
	berryParts: { BasePart },
	tellFlowerPart: BasePart?,
	leafParts: { BasePart },
}

-- Warm sunlit RPG palettes matched to R6 characters & The Prairie / Forest daylight
local PRAIRIE_PALETTES: { TreePalette } = {
	{ -- Warm Sunlit Meadow Oak
		barkMain = Color3.fromRGB(118, 84, 54),
		barkDark = Color3.fromRGB(90, 62, 38),
		leafShadow = Color3.fromRGB(56, 102, 46),
		leafMid = Color3.fromRGB(86, 140, 56),
		leafLight = Color3.fromRGB(122, 168, 68),
	},
	{ -- Lush Emerald Grove
		barkMain = Color3.fromRGB(104, 74, 48),
		barkDark = Color3.fromRGB(78, 54, 34),
		leafShadow = Color3.fromRGB(46, 92, 48),
		leafMid = Color3.fromRGB(72, 126, 56),
		leafLight = Color3.fromRGB(106, 158, 70),
	},
	{ -- Golden Warm Sage Oak
		barkMain = Color3.fromRGB(126, 90, 58),
		barkDark = Color3.fromRGB(96, 66, 42),
		leafShadow = Color3.fromRGB(66, 108, 44),
		leafMid = Color3.fromRGB(98, 146, 56),
		leafLight = Color3.fromRGB(136, 174, 72),
	},
}

local FOREST_PALETTES: { TreePalette } = {
	{ -- Deep Woodland Emerald
		barkMain = Color3.fromRGB(86, 62, 42),
		barkDark = Color3.fromRGB(64, 44, 30),
		leafShadow = Color3.fromRGB(38, 78, 44),
		leafMid = Color3.fromRGB(56, 106, 52),
		leafLight = Color3.fromRGB(84, 132, 64),
	},
	{ -- Mossy Pine-Oak
		barkMain = Color3.fromRGB(78, 58, 40),
		barkDark = Color3.fromRGB(58, 42, 28),
		leafShadow = Color3.fromRGB(36, 72, 48),
		leafMid = Color3.fromRGB(50, 98, 56),
		leafLight = Color3.fromRGB(78, 124, 68),
	},
	{ -- Sun-Dappled Glade
		barkMain = Color3.fromRGB(96, 70, 46),
		barkDark = Color3.fromRGB(72, 50, 34),
		leafShadow = Color3.fromRGB(46, 86, 46),
		leafMid = Color3.fromRGB(68, 118, 54),
		leafLight = Color3.fromRGB(98, 146, 66),
	},
}

local STUMP_TOP = Color3.fromRGB(186, 150, 102)
local APPLE_RED = Color3.fromRGB(214, 52, 54)
local BERRY_RED = Color3.fromRGB(228, 44, 56)
local BERRY_BLUE = Color3.fromRGB(58, 130, 244)
local MOSS_FLOWER_RED = Color3.fromRGB(204, 84, 82)
local MOSS_FLOWER_CORE = Color3.fromRGB(246, 206, 98)

function StylizedFoliageBuilder.GetPalette(seed: number, biome: "Prairie" | "Forest"): TreePalette
	local list = if biome == "Forest" then FOREST_PALETTES else PRAIRIE_PALETTES
	return list[((math.abs(math.floor(seed)) % #list) + 1)]
end

-- Matte stylized foliage ball cluster (Grass/LeafyGrass on native PartType.Ball = ZERO glossy plastic sheen!)
local function makeMatteFoliageBall(
	parent: Instance,
	name: string,
	diameter: number,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material,
	castShadow: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.Size = Vector3.new(diameter, diameter, diameter)
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = castShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Crisp glossy accent ball (for ripe Apples & Berries so fruit pops vividly against matte foliage!)
local function makeFruitBall(parent: Instance, name: string, diameter: number, cf: CFrame, col: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.Size = Vector3.new(diameter, diameter, diameter)
	p.CFrame = cf
	p.Color = col
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Align a cylindrical limb cleanly between two 3D points in local tree space
local function makeSegmentCF(a: Vector3, b: Vector3): (CFrame, number)
	local delta = b - a
	local len = math.max(0.2, delta.Magnitude)
	local mid = (a + b) * 0.5
	local dir = delta / len
	local upRef = if math.abs(dir.Y) > 0.98 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)
	local zAxis = dir:Cross(upRef).Unit
	local yAxis = zAxis:Cross(dir).Unit
	return CFrame.fromMatrix(mid, dir, yAxis, zAxis), len
end

local function makeLimbPart(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	radius: number,
	worldAnchorCF: CFrame,
	col: Color3,
	canCollide: boolean,
	castShadow: boolean
): (Part, CFrame)
	local localCF, len = makeSegmentCF(a, b)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.Size = Vector3.new(len + radius * 0.45, radius * 2, radius * 2)
	p.CFrame = worldAnchorCF * localCF
	p.Color = col
	p.Material = Enum.Material.Wood
	p.CanCollide = canCollide
	p.CanQuery = canCollide
	p.CanTouch = false
	p.CastShadow = castShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p, localCF
end

local function makeBarkKnuckle(
	parent: Instance,
	name: string,
	pos: Vector3,
	radius: number,
	worldAnchorCF: CFrame,
	col: Color3,
	castShadow: boolean
): (Part, CFrame)
	local localCF = CFrame.new(pos)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.Size = Vector3.new(radius * 2.02, radius * 2.02, radius * 2.02)
	p.CFrame = worldAnchorCF * localCF
	p.Color = col
	p.Material = Enum.Material.Wood
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = castShadow
	p.Parent = parent
	return p, localCF
end

type CanopyBallSpec = {
	pos: Vector3,
	diam: number,
	tone: "shadow" | "mid" | "light",
}

-- 3 curated wide layered silhouettes made of overlapping matte Grass/LeafyGrass foliage clusters!
-- Broad multi-puff horizontal canopies avoid lollipop shapes while keeping zero plastic shine & zero blocky cubes.
local function getSilhouetteRecipe(variantIdx: number, s: number): (Vector3, Vector3, { { Vector3 } }, { CanopyBallSpec })
	local v = ((math.abs(math.floor(variantIdx)) % 3) + 1)
	if v == 1 then
		-- Variant 1: Broad Prairie Oak (gentle S-curve trunk + 3 spreading limbs + wide layered cloud crown)
		local mid = Vector3.new(0.42 * s, 4.1 * s, 0.18 * s)
		local fork = Vector3.new(0.14 * s, 8.1 * s, -0.14 * s)
		local branches = {
			{ fork, Vector3.new(-3.5 * s, 11.1 * s, 1.5 * s) },
			{ fork, Vector3.new(3.6 * s, 11.4 * s, -1.1 * s) },
			{ fork, Vector3.new(-0.2 * s, 12.1 * s, -3.0 * s) },
		}
		local puffs: { CanopyBallSpec } = {
			-- Lower wide shaded canopy rim (6 broad overlapping clusters)
			{ pos = Vector3.new(-4.1 * s, 11.4 * s, 1.8 * s), diam = 5.4 * s, tone = "shadow" },
			{ pos = Vector3.new(4.2 * s, 11.6 * s, -1.2 * s), diam = 5.5 * s, tone = "shadow" },
			{ pos = Vector3.new(0.4 * s, 11.2 * s, 3.4 * s), diam = 5.0 * s, tone = "shadow" },
			{ pos = Vector3.new(-0.4 * s, 11.6 * s, -3.5 * s), diam = 5.3 * s, tone = "shadow" },
			{ pos = Vector3.new(-3.2 * s, 11.5 * s, -2.2 * s), diam = 4.8 * s, tone = "shadow" },
			{ pos = Vector3.new(3.1 * s, 11.3 * s, 2.3 * s), diam = 4.7 * s, tone = "shadow" },
			-- Mid vibrant lush meadow body (5 clusters)
			{ pos = Vector3.new(-2.4 * s, 13.0 * s, 1.1 * s), diam = 5.6 * s, tone = "mid" },
			{ pos = Vector3.new(2.7 * s, 13.2 * s, -0.6 * s), diam = 5.6 * s, tone = "mid" },
			{ pos = Vector3.new(-0.1 * s, 13.3 * s, -2.3 * s), diam = 5.4 * s, tone = "mid" },
			{ pos = Vector3.new(0.6 * s, 12.9 * s, 2.2 * s), diam = 5.0 * s, tone = "mid" },
			{ pos = Vector3.new(0.0 * s, 12.6 * s, 0.0 * s), diam = 5.8 * s, tone = "mid" },
			-- Sunlit top crown highlights (3-4 lighter puffs)
			{ pos = Vector3.new(0.2 * s, 15.0 * s, -0.2 * s), diam = 5.4 * s, tone = "light" },
			{ pos = Vector3.new(-2.1 * s, 14.5 * s, 0.8 * s), diam = 4.3 * s, tone = "light" },
			{ pos = Vector3.new(2.3 * s, 14.6 * s, -0.9 * s), diam = 4.2 * s, tone = "light" },
		}
		return mid, fork, branches, puffs
	elseif v == 2 then
		-- Variant 2: Tall Tiered Meadow Tree (graceful curve + distinct lower side bough & tall crown!)
		local mid = Vector3.new(-0.35 * s, 5.1 * s, 0.24 * s)
		local fork = Vector3.new(0.24 * s, 10.2 * s, -0.10 * s)
		local branches = {
			{ mid + Vector3.new(0, 2.1 * s, 0), Vector3.new(-3.3 * s, 10.2 * s, 1.9 * s) },
			{ fork, Vector3.new(3.1 * s, 13.4 * s, 0.9 * s) },
			{ fork, Vector3.new(-1.8 * s, 14.3 * s, -2.3 * s) },
		}
		local puffs: { CanopyBallSpec } = {
			-- Lower side bough cluster
			{ pos = Vector3.new(-4.0 * s, 10.6 * s, 2.2 * s), diam = 4.4 * s, tone = "shadow" },
			{ pos = Vector3.new(-2.8 * s, 10.9 * s, 1.4 * s), diam = 4.2 * s, tone = "mid" },
			{ pos = Vector3.new(-3.5 * s, 12.1 * s, 1.8 * s), diam = 3.5 * s, tone = "light" },
			-- Main upper crown lower rim
			{ pos = Vector3.new(3.5 * s, 13.2 * s, 1.1 * s), diam = 5.0 * s, tone = "shadow" },
			{ pos = Vector3.new(-2.1 * s, 13.6 * s, -2.7 * s), diam = 5.0 * s, tone = "shadow" },
			{ pos = Vector3.new(0.8 * s, 13.0 * s, -2.3 * s), diam = 4.8 * s, tone = "shadow" },
			{ pos = Vector3.new(0.5 * s, 13.1 * s, 2.5 * s), diam = 4.6 * s, tone = "shadow" },
			-- Mid upper crown
			{ pos = Vector3.new(2.2 * s, 14.7 * s, 0.6 * s), diam = 5.2 * s, tone = "mid" },
			{ pos = Vector3.new(-1.6 * s, 15.0 * s, -1.4 * s), diam = 5.2 * s, tone = "mid" },
			{ pos = Vector3.new(0.2 * s, 14.7 * s, 1.4 * s), diam = 5.0 * s, tone = "mid" },
			{ pos = Vector3.new(0.1 * s, 14.4 * s, -0.3 * s), diam = 5.2 * s, tone = "mid" },
			-- Sunlit high peak puffs
			{ pos = Vector3.new(0.0 * s, 16.8 * s, -0.3 * s), diam = 5.0 * s, tone = "light" },
			{ pos = Vector3.new(1.7 * s, 16.1 * s, 0.5 * s), diam = 3.9 * s, tone = "light" },
			{ pos = Vector3.new(-1.3 * s, 16.3 * s, -0.9 * s), diam = 3.8 * s, tone = "light" },
		}
		return mid, fork, branches, puffs
	else
		-- Variant 3: Windswept Asymmetric RPG Oak (charming leaning trunk + twin distinct asymmetric canopies!)
		local mid = Vector3.new(1.00 * s, 4.3 * s, -0.28 * s)
		local fork = Vector3.new(1.50 * s, 8.5 * s, -0.44 * s)
		local branches = {
			{ mid + Vector3.new(-0.1 * s, 1.7 * s, 0.1 * s), Vector3.new(-2.9 * s, 9.7 * s, 1.6 * s) },
			{ fork, Vector3.new(4.7 * s, 11.6 * s, -1.4 * s) },
			{ fork, Vector3.new(0.4 * s, 12.6 * s, -2.5 * s) },
		}
		local puffs: { CanopyBallSpec } = {
			-- Lower-left overhanging bough
			{ pos = Vector3.new(-3.6 * s, 9.9 * s, 2.0 * s), diam = 4.6 * s, tone = "shadow" },
			{ pos = Vector3.new(-2.3 * s, 10.2 * s, 1.2 * s), diam = 4.4 * s, tone = "mid" },
			{ pos = Vector3.new(-3.0 * s, 11.4 * s, 1.5 * s), diam = 3.8 * s, tone = "light" },
			-- Main right-leaning windswept crown rim
			{ pos = Vector3.new(5.2 * s, 11.6 * s, -1.5 * s), diam = 5.2 * s, tone = "shadow" },
			{ pos = Vector3.new(0.8 * s, 11.8 * s, -3.0 * s), diam = 5.0 * s, tone = "shadow" },
			{ pos = Vector3.new(2.5 * s, 11.5 * s, 1.5 * s), diam = 4.8 * s, tone = "shadow" },
			{ pos = Vector3.new(4.0 * s, 11.7 * s, 0.8 * s), diam = 4.5 * s, tone = "shadow" },
			-- Mid windswept crown
			{ pos = Vector3.new(3.4 * s, 13.2 * s, -1.0 * s), diam = 5.6 * s, tone = "mid" },
			{ pos = Vector3.new(0.8 * s, 13.5 * s, -1.8 * s), diam = 5.2 * s, tone = "mid" },
			{ pos = Vector3.new(2.2 * s, 13.0 * s, 0.3 * s), diam = 5.2 * s, tone = "mid" },
			-- Sunlit top puffs
			{ pos = Vector3.new(2.2 * s, 15.0 * s, -1.0 * s), diam = 5.2 * s, tone = "light" },
			{ pos = Vector3.new(4.2 * s, 14.2 * s, -1.3 * s), diam = 4.1 * s, tone = "light" },
			{ pos = Vector3.new(0.7 * s, 14.7 * s, -1.4 * s), diam = 3.9 * s, tone = "light" },
		}
		return mid, fork, branches, puffs
	end
end

-- Build a full Mature Choppable Stylized Tree split cleanly into Permanent Stump + Falling UpperTree!
function StylizedFoliageBuilder.PopulateChoppableMatureTree(
	model: Model,
	basePos: Vector3,
	yawRad: number,
	scale: number,
	variantSeed: number,
	appleCount: number,
	biome: "Prairie" | "Forest"
): BuiltTreeResult
	local pal = StylizedFoliageBuilder.GetPalette(variantSeed, biome)
	local s = math.clamp(scale, 0.72, 2.0)
	local stumpH = 1.65 * s
	local trunkRad = math.clamp(0.92 * s, 0.78, 1.95)

	-- Sink base -0.55 into rolling Smooth Terrain so roots hug slopes with zero floating gap!
	local groundCF = CFrame.new(basePos - Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, yawRad, 0)
	local cutCF = groundCF * CFrame.new(0, stumpH + 0.55, 0)

	-- Permanent Matte Wood Flared Stump (seamless diameter match with lower trunk!)
	local stump = Instance.new("Part")
	stump.Name = "StumpTrunk"
	stump.Shape = Enum.PartType.Cylinder
	stump.Anchored = true
	stump.Size = Vector3.new(stumpH + 0.75, trunkRad * 1.92, trunkRad * 1.92)
	stump.CFrame = groundCF * CFrame.new(0, (stumpH + 0.55) * 0.5, 0) * CFrame.Angles(0, 0, math.rad(90))
	stump.Color = pal.barkMain
	stump.Material = Enum.Material.Wood
	stump.CanCollide = true
	stump.CanQuery = true
	stump.CastShadow = true
	stump.TopSurface = Enum.SurfaceType.Smooth
	stump.BottomSurface = Enum.SurfaceType.Smooth
	stump.Parent = model

	-- 3 stylized angled surface roots hugging the hillside
	for rIdx = 1, 3 do
		local ang = (rIdx / 3) * math.pi * 2 + (variantSeed * 0.6)
		local rStart = Vector3.new(math.cos(ang) * trunkRad * 0.42, 1.25 * s, math.sin(ang) * trunkRad * 0.42)
		local rEnd = Vector3.new(math.cos(ang) * trunkRad * 2.05, -0.10, math.sin(ang) * trunkRad * 2.05)
		makeLimbPart(model, "RootFlare_" .. tostring(rIdx), rStart, rEnd, trunkRad * 0.52, groundCF, pal.barkDark, false, true)
	end

	-- Pale cut-wood ring inside the stump top (only peeks once felled!)
	local cutRing = Instance.new("Part")
	cutRing.Name = "StumpCutRing"
	cutRing.Shape = Enum.PartType.Cylinder
	cutRing.Anchored = true
	cutRing.Size = Vector3.new(0.12, trunkRad * 1.62, trunkRad * 1.62)
	cutRing.CFrame = cutCF * CFrame.new(0, -0.04, 0) * CFrame.Angles(0, 0, math.rad(90))
	cutRing.Color = STUMP_TOP
	cutRing.Material = Enum.Material.WoodPlanks
	cutRing.CanCollide = false
	cutRing.CanQuery = false
	cutRing.CastShadow = false
	cutRing.Parent = model
	model.PrimaryPart = stump

	-- Upper Felling Assembly (tips cleanly around cutCF when chopped!)
	local upper = Instance.new("Folder")
	upper.Name = "UpperTree"
	upper.Parent = model

	local upperParts: { { part: BasePart, relCF: CFrame } } = {}
	local function track(p: BasePart, relCF: CFrame)
		table.insert(upperParts, { part = p, relCF = relCF })
	end

	local midPt, forkPt, branches, puffs = getSilhouetteRecipe(variantSeed, s)
	local baseOrigin = Vector3.new(0, -0.22, 0)

	-- Smooth bark collar hiding the cut line seamlessly while alive
	local collar, collarCF = makeBarkKnuckle(upper, "TrunkCollar", Vector3.new(0, -0.04, 0), trunkRad * 0.94, cutCF, pal.barkMain, true)
	track(collar, collarCF)

	local t1, t1CF = makeLimbPart(upper, "TrunkLower", baseOrigin, midPt, trunkRad * 0.92, cutCF, pal.barkMain, true, true)
	track(t1, t1CF)
	local kn1, kn1CF = makeBarkKnuckle(upper, "TrunkKnuckleMid", midPt, trunkRad * 0.88, cutCF, pal.barkMain, true)
	track(kn1, kn1CF)

	local t2, t2CF = makeLimbPart(upper, "TrunkUpper", midPt, forkPt, trunkRad * 0.78, cutCF, pal.barkMain, true, true)
	track(t2, t2CF)
	local kn2, kn2CF = makeBarkKnuckle(upper, "TrunkKnuckleFork", forkPt, trunkRad * 0.78, cutCF, pal.barkDark, true)
	track(kn2, kn2CF)

	for bIdx, br in branches do
		local bp, bCF = makeLimbPart(upper, "Branch_" .. tostring(bIdx), br[1], br[2], trunkRad * 0.44, cutCF, pal.barkDark, false, true)
		track(bp, bCF)
	end

	-- Matte warm foliage clusters (Grass on shadow/mid + LeafyGrass on sunlit highlights -> zero balloon shine!)
	local shadowPuffs: { CanopyBallSpec } = {}
	for pIdx, pf in puffs do
		local col = if pf.tone == "shadow" then pal.leafShadow elseif pf.tone == "mid" then pal.leafMid else pal.leafLight
		local mat = if pf.tone == "light" then Enum.Material.LeafyGrass else Enum.Material.Grass
		local relCF = CFrame.new(pf.pos)
		local puff = makeMatteFoliageBall(upper, "CanopyPuff_" .. tostring(pIdx), pf.diam, cutCF * relCF, col, mat, pf.tone ~= "light")
		track(puff, relCF)
		if pf.tone == "shadow" then
			table.insert(shadowPuffs, pf)
		end
	end

	-- Tuck hanging crisp red Apples directly underneath actual lower canopy puffs (ZERO floating apples!)
	local appleSz = math.clamp(0.88 * math.sqrt(s), 0.72, 1.24)
	for a = 1, appleCount do
		local anchor = shadowPuffs[((a - 1) % math.max(1, #shadowPuffs)) + 1]
		if anchor then
			local aPos = Vector3.new(anchor.pos.X * 0.86, anchor.pos.Y - anchor.diam * 0.44, anchor.pos.Z * 0.86)
			local relCF = CFrame.new(aPos)
			local ap = makeFruitBall(upper, "HangingApple_" .. tostring(a), appleSz, cutCF * relCF, APPLE_RED)
			track(ap, relCF)
		end
	end

	return {
		stumpPart = stump,
		upperParts = upperParts,
		canopyCenterRelY = 12.5 * s,
		canopyRadius = 7.5 * s,
		trunkRadius = math.max(1.15, trunkRad * 1.25),
		stumpH = stumpH,
	}
end

-- Build a cute non-choppable Young Tree / Sapling (Tunas) with matte leaves!
function StylizedFoliageBuilder.PopulateSapling(
	model: Model,
	basePos: Vector3,
	yawRad: number,
	scale: number,
	variantSeed: number,
	showWeatheredStump: boolean
): BasePart
	local pal = StylizedFoliageBuilder.GetPalette(variantSeed, "Prairie")
	local s = math.clamp(scale, 0.72, 1.25)
	local groundCF = CFrame.new(basePos - Vector3.new(0, 0.30, 0)) * CFrame.Angles(0, yawRad, 0)

	local mound = Instance.new("Part")
	mound.Name = "SaplingSoilMound"
	mound.Shape = Enum.PartType.Cylinder
	mound.Anchored = true
	mound.Size = Vector3.new(0.45 * s, 2.0 * s, 2.0 * s)
	mound.CFrame = groundCF * CFrame.new(0, 0.14 * s, 0) * CFrame.Angles(0, 0, math.rad(90))
	mound.Color = Color3.fromRGB(110, 84, 56)
	mound.Material = Enum.Material.Ground
	mound.CanCollide = false
	mound.CanQuery = false
	mound.CastShadow = false
	mound.Parent = model

	if showWeatheredStump then
		local st = Instance.new("Part")
		st.Name = "OldStumpRemnant"
		st.Shape = Enum.PartType.Cylinder
		st.Anchored = true
		st.Size = Vector3.new(1.05 * s, 1.45 * s, 1.45 * s)
		st.CFrame = groundCF * CFrame.new(1.05 * s, 0.38 * s, 0.35 * s) * CFrame.Angles(0, 0, math.rad(90))
		st.Color = pal.barkDark
		st.Material = Enum.Material.Wood
		st.CanCollide = false
		st.CanQuery = false
		st.CastShadow = true
		st.Parent = model

		local ring = Instance.new("Part")
		ring.Name = "OldStumpTop"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.Size = Vector3.new(0.10, 1.22 * s, 1.22 * s)
		ring.CFrame = groundCF * CFrame.new(1.05 * s, 0.90 * s, 0.35 * s) * CFrame.Angles(0, 0, math.rad(90))
		ring.Color = STUMP_TOP
		ring.Material = Enum.Material.WoodPlanks
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CastShadow = false
		ring.Parent = model
	end

	local bendX = (if variantSeed % 2 == 0 then 0.32 else -0.28) * s
	local stemMid = Vector3.new(bendX * 0.55, 2.0 * s, 0.12 * s)
	local stemTop = Vector3.new(bendX, 4.1 * s, -0.08 * s)
	local stemA = makeLimbPart(model, "SaplingStemA", Vector3.new(0, 0, 0), stemMid, 0.24 * s, groundCF, pal.barkMain, false, true)
	makeLimbPart(model, "SaplingStemB", stemMid, stemTop, 0.18 * s, groundCF, Color3.fromRGB(114, 126, 66), false, true)
	makeLimbPart(model, "SaplingTwig", stemMid + Vector3.new(0, 0.6 * s, 0), Vector3.new(-bendX * 1.4, 3.3 * s, 0.55 * s), 0.13 * s, groundCF, pal.barkMain, false, false)

	-- Matte fresh sprout foliage puffs (4 small overlapping Grass/LeafyGrass puffs!)
	makeMatteFoliageBall(model, "SaplingLeafBase", 2.3 * s, groundCF * CFrame.new(stemTop + Vector3.new(0, 0.35 * s, 0)), pal.leafShadow, Enum.Material.Grass, true)
	makeMatteFoliageBall(model, "SaplingLeafMain", 2.1 * s, groundCF * CFrame.new(stemTop + Vector3.new(-0.35 * s, 0.95 * s, 0.25 * s)), pal.leafMid, Enum.Material.Grass, false)
	makeMatteFoliageBall(model, "SaplingLeafTop", 1.8 * s, groundCF * CFrame.new(stemTop + Vector3.new(0.35 * s, 1.35 * s, -0.20 * s)), pal.leafLight, Enum.Material.LeafyGrass, false)
	makeMatteFoliageBall(model, "SaplingLeafSide", 1.7 * s, groundCF * CFrame.new(-bendX * 1.45, 3.55 * s, 0.58 * s), pal.leafLight, Enum.Material.LeafyGrass, false)

	model.PrimaryPart = stemA
	return mound
end

function StylizedFoliageBuilder.BuildStaticTree(
	parent: Instance,
	name: string,
	pos: Vector3,
	height: number,
	variantSeed: number,
	biome: "Prairie" | "Forest"
): Model
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local scale = math.clamp(height / 18.0, 0.85, 2.15)
	local yaw = math.rad(((math.floor(pos.X * 11 + pos.Z * 17 + variantSeed * 43) % 360) + 360) % 360)
	StylizedFoliageBuilder.PopulateChoppableMatureTree(m, pos, yaw, scale, variantSeed, 0, biome)
	m.Parent = parent
	return m
end

-- Build a fluffy matte R6-Matched Stylized Bush (7 overlapping Grass/LeafyGrass clusters + vibrant berries!)
function StylizedFoliageBuilder.BuildStylizedBush(
	parent: Instance,
	name: string,
	pos: Vector3,
	scale: number,
	yawRad: number,
	seed: number,
	berryKind: "None" | "Red" | "Blue",
	withMossbudTell: boolean
): BuiltBushResult
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local pal = StylizedFoliageBuilder.GetPalette(seed, "Prairie")
	local s = math.clamp(scale, 0.72, 1.45)
	local cf = CFrame.new(pos - Vector3.new(0, 0.28, 0)) * CFrame.Angles(0, yawRad, 0)

	local leafParts: { BasePart } = {}
	local berryParts: { BasePart } = {}

	local core = makeMatteFoliageBall(m, "BushCore", 2.9 * s, cf * CFrame.new(0, 1.15 * s, 0), pal.leafShadow, Enum.Material.Grass, true)
	table.insert(leafParts, core)

	local puffs = {
		{ pos = Vector3.new(-1.35 * s, 0.95 * s, 0.65 * s), d = 2.35 * s, col = pal.leafMid, mat = Enum.Material.Grass },
		{ pos = Vector3.new(1.38 * s, 1.02 * s, -0.52 * s), d = 2.45 * s, col = pal.leafMid, mat = Enum.Material.Grass },
		{ pos = Vector3.new(0.28 * s, 0.92 * s, 1.32 * s), d = 2.25 * s, col = pal.leafShadow, mat = Enum.Material.Grass },
		{ pos = Vector3.new(-0.35 * s, 0.98 * s, -1.28 * s), d = 2.20 * s, col = pal.leafShadow, mat = Enum.Material.Grass },
		{ pos = Vector3.new(-0.62 * s, 1.88 * s, 0.22 * s), d = 2.20 * s, col = pal.leafLight, mat = Enum.Material.LeafyGrass },
		{ pos = Vector3.new(0.65 * s, 1.82 * s, -0.18 * s), d = 2.05 * s, col = pal.leafLight, mat = Enum.Material.LeafyGrass },
	}
	for idx, pf in puffs do
		local p = makeMatteFoliageBall(m, "BushLeaf_" .. tostring(idx), pf.d, cf * CFrame.new(pf.pos), pf.col, pf.mat, idx <= 2)
		table.insert(leafParts, p)
	end

	-- Vibrant glossy Red or Blue Berries nestled cleanly on the outer matte bush puffs!
	if berryKind ~= "None" then
		local bCol = if berryKind == "Red" then BERRY_RED else BERRY_BLUE
		local berryOffsets = {
			Vector3.new(-1.75 * s, 1.42 * s, 1.32 * s),
			Vector3.new(-0.68 * s, 2.55 * s, 0.78 * s),
			Vector3.new(1.88 * s, 1.48 * s, 0.42 * s),
			Vector3.new(0.92 * s, 2.42 * s, -0.82 * s),
			Vector3.new(-1.35 * s, 1.35 * s, -1.52 * s),
			Vector3.new(0.32 * s, 1.42 * s, 2.15 * s),
		}
		for bIdx, off in berryOffsets do
			local bSz = (0.44 + (bIdx % 2) * 0.08) * s
			local b = makeFruitBall(m, "Berry_" .. tostring(bIdx), bSz, cf * CFrame.new(off), bCol)
			table.insert(berryParts, b)
		end
	end

	-- Subtle matte crimson Mossbud tell-flower peeking from the crown of Ambush Bushes!
	local tellFlower: BasePart? = nil
	if withMossbudTell then
		local fl = Instance.new("Part")
		fl.Name = "MossbudTellFlower"
		fl.Shape = Enum.PartType.Cylinder
		fl.Anchored = true
		fl.Size = Vector3.new(0.28 * s, 1.35 * s, 1.35 * s)
		fl.CFrame = cf * CFrame.new(0.05 * s, 2.86 * s, 0.05 * s) * CFrame.Angles(math.rad(6), math.rad(20), math.rad(84))
		fl.Color = MOSS_FLOWER_RED
		fl.Material = Enum.Material.Grass
		fl.CanCollide = false
		fl.CanQuery = false
		fl.CanTouch = false
		fl.CastShadow = false
		fl.Parent = m

		local stamen = makeFruitBall(m, "MossbudTellCore", 0.42 * s, cf * CFrame.new(0.06 * s, 2.98 * s, 0.05 * s), MOSS_FLOWER_CORE)
		stamen.Material = Enum.Material.Grass
		tellFlower = fl
	end

	m.PrimaryPart = core
	m.Parent = parent
	return {
		model = m,
		primary = core,
		berryParts = berryParts,
		tellFlowerPart = tellFlower,
		leafParts = leafParts,
	}
end

return StylizedFoliageBuilder
