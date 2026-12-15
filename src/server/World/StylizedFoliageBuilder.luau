--!strict
-- Bloxy-Stylized RPG Foliage Builder (pilgrammed-world & make-map):
--   - Aligned to the Pilgrammed bloxy-stylized aesthetic (dark-brown trunks with flared roots
--     and angled boxy branches supporting crisp stepped/terraced boxy Grass-material canopies).
--   - 4 distinct mature tree silhouettes (Classic, LushWide, TallStep, SplitOak) so Prairie &
--     Forest groves read naturally varied instead of repetitive clones.
--   - Matching miniature bloxy Young Saplings (Tunas, un-choppable) & stepped bloxy Bushes
--     (with flush surface berries & subtle Mossbud crimson tell flowers).
--   - Zero Z-fighting (all interlocking blocks offset cleanly on every axis) and 100% compatible
--     with TreeGatheringService (stump + felling UpperTree) & BushGatheringService.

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

-- 4 rich earthy bloxy-stylized Prairie palettes (rich dark-chocolate bark + matte olive/meadow Grass greens)
local PRAIRIE_PALETTES: { TreePalette } = {
	{ -- Classic Earthy Olive (matches reference bloxy tree)
		barkMain = Color3.fromRGB(78, 49, 32),
		barkDark = Color3.fromRGB(60, 37, 24),
		leafShadow = Color3.fromRGB(52, 86, 34),
		leafMid = Color3.fromRGB(68, 108, 42),
		leafLight = Color3.fromRGB(86, 128, 52),
	},
	{ -- Warm Sunlit Meadow Oak
		barkMain = Color3.fromRGB(86, 54, 35),
		barkDark = Color3.fromRGB(66, 41, 26),
		leafShadow = Color3.fromRGB(60, 94, 38),
		leafMid = Color3.fromRGB(78, 118, 46),
		leafLight = Color3.fromRGB(98, 140, 58),
	},
	{ -- Deep Lush Prairie Green
		barkMain = Color3.fromRGB(72, 45, 29),
		barkDark = Color3.fromRGB(56, 34, 22),
		leafShadow = Color3.fromRGB(44, 78, 34),
		leafMid = Color3.fromRGB(58, 98, 42),
		leafLight = Color3.fromRGB(76, 120, 52),
	},
	{ -- Golden Sage-Olive Grove
		barkMain = Color3.fromRGB(90, 58, 37),
		barkDark = Color3.fromRGB(70, 44, 28),
		leafShadow = Color3.fromRGB(64, 92, 36),
		leafMid = Color3.fromRGB(84, 118, 46),
		leafLight = Color3.fromRGB(104, 138, 58),
	},
}

local FOREST_PALETTES: { TreePalette } = {
	{ -- Deep Woodland Oak
		barkMain = Color3.fromRGB(68, 42, 28),
		barkDark = Color3.fromRGB(52, 31, 20),
		leafShadow = Color3.fromRGB(36, 68, 34),
		leafMid = Color3.fromRGB(48, 88, 42),
		leafLight = Color3.fromRGB(66, 108, 50),
	},
	{ -- Mossy Pine-Oak
		barkMain = Color3.fromRGB(74, 46, 30),
		barkDark = Color3.fromRGB(58, 35, 22),
		leafShadow = Color3.fromRGB(34, 64, 38),
		leafMid = Color3.fromRGB(46, 84, 46),
		leafLight = Color3.fromRGB(62, 104, 54),
	},
	{ -- Shaded Glade Green
		barkMain = Color3.fromRGB(78, 50, 32),
		barkDark = Color3.fromRGB(62, 38, 24),
		leafShadow = Color3.fromRGB(42, 74, 34),
		leafMid = Color3.fromRGB(58, 96, 44),
		leafLight = Color3.fromRGB(76, 118, 54),
	},
}

local SAPLING_LEAF_SHADOW = Color3.fromRGB(68, 112, 42)
local SAPLING_LEAF_MID = Color3.fromRGB(88, 138, 52)
local SAPLING_LEAF_LIGHT = Color3.fromRGB(112, 162, 66)

local STUMP_TOP = Color3.fromRGB(178, 140, 94)
local APPLE_RED = Color3.fromRGB(208, 48, 48)
local BERRY_RED = Color3.fromRGB(224, 46, 54)
local BERRY_BLUE = Color3.fromRGB(56, 128, 238)
local MOSS_FLOWER_RED = Color3.fromRGB(204, 78, 76)
local MOSS_FLOWER_CORE = Color3.fromRGB(246, 206, 94)

local function hashUnit(n: number): number
	local x = math.sin(n * 127.1 + 311.7) * 43758.5453123
	return x - math.floor(x)
end

local function shiftColor(c: Color3, dr: number, dg: number, db: number): Color3
	return Color3.fromRGB(
		math.clamp(math.floor(c.R * 255 + dr + 0.5), 0, 255),
		math.clamp(math.floor(c.G * 255 + dg + 0.5), 0, 255),
		math.clamp(math.floor(c.B * 255 + db + 0.5), 0, 255)
	)
end

function StylizedFoliageBuilder.GetPalette(seed: number, biome: "Prairie" | "Forest"): TreePalette
	local list = if biome == "Forest" then FOREST_PALETTES else PRAIRIE_PALETTES
	return list[((math.abs(math.floor(seed)) % #list) + 1)]
end

local function makeBox(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean,
	canQuery: boolean,
	castShadow: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = canCollide
	p.CanQuery = canQuery
	p.CanTouch = false
	p.CastShadow = castShadow
	p.Parent = parent
	return p
end

local function addBarkSegment(
	parent: Instance,
	name: string,
	fromPos: Vector3,
	toPos: Vector3,
	thickness: number,
	col: Color3,
	canCollide: boolean,
	canQuery: boolean
): Part
	local diff = toPos - fromPos
	local len = math.max(0.2, diff.Magnitude)
	local mid = (fromPos + toPos) * 0.5
	local cf = CFrame.lookAt(mid, toPos)
	return makeBox(parent, name, Vector3.new(thickness, thickness, len + thickness * 0.25), cf, col, Enum.Material.Wood, canCollide, canQuery, true)
end

-- Build a notched, multi-tier bloxy stepped foliage cluster centered at localOffset relative to baseCF!
-- Returns the list of created leaf parts so apples/tracking can attach cleanly.
local function buildSteppedCanopyCluster(
	parent: Instance,
	baseCF: CFrame,
	localCenter: Vector3,
	widthX: number,
	heightY: number,
	depthZ: number,
	pal: TreePalette,
	seed: number,
	tagPrefix: string,
	outTrack: ((p: BasePart) -> ())?,
	outLowerSlabs: { BasePart }?
)
	-- Subtle per-tree organic color shift while keeping matte bloxy Grass readability
	local dr = (hashUnit(seed * 3.1 + 1.7) - 0.5) * 14
	local dg = (hashUnit(seed * 5.7 + 2.3) - 0.5) * 16
	local db = (hashUnit(seed * 8.9 + 4.1) - 0.5) * 10
	local cShadow = shiftColor(pal.leafShadow, dr, dg, db)
	local cMid = shiftColor(pal.leafMid, dr, dg, db)
	local cLight = shiftColor(pal.leafLight, dr, dg, db)

	local function addLeaf(suffix: string, ox: number, oy: number, oz: number, sx: number, sy: number, sz: number, col: Color3, isLower: boolean)
		local p = makeBox(
			parent,
			tagPrefix .. "_" .. suffix,
			Vector3.new(sx, sy, sz),
			baseCF * CFrame.new(localCenter.X + ox, localCenter.Y + oy, localCenter.Z + oz),
			col,
			Enum.Material.Grass,
			false,
			false,
			true
		)
		if outTrack then
			outTrack(p)
		end
		if isLower and outLowerSlabs then
			table.insert(outLowerSlabs, p)
		end
	end

	-- 1. Recessed flat-bottomed underside terrace (sits directly atop the diagonal boxy branches)
	addLeaf("Under", 0, -heightY * 0.34, 0, widthX * 0.80, heightY * 0.34, depthZ * 0.80, cShadow, true)

	-- 2. Main stepped boxy cross-core (X-wing + Z-wing staggered slightly in Y so zero coplanar Z-fighting!)
	addLeaf("CoreX", 0, -heightY * 0.04, 0, widthX * 1.00, heightY * 0.50, depthZ * 0.72, cMid, true)
	addLeaf("CoreZ", 0, 0.04, 0, widthX * 0.72, heightY * 0.54, depthZ * 1.00, cMid, true)

	-- 3. Asymmetric corner notch blocks (gives that authentic hand-built Pilgrammed stepped edge silhouette!)
	local n1 = if hashUnit(seed * 2.1) > 0.5 then 1 else -1
	local n2 = if hashUnit(seed * 4.3) > 0.5 then 1 else -1
	addLeaf(
		"StepA",
		n1 * widthX * 0.24,
		heightY * 0.10,
		n2 * depthZ * 0.24,
		widthX * 0.46,
		heightY * 0.44,
		depthZ * 0.46,
		cMid,
		false
	)
	addLeaf(
		"StepB",
		-n1 * widthX * 0.22,
		-heightY * 0.08,
		-n2 * depthZ * 0.22,
		widthX * 0.44,
		heightY * 0.42,
		depthZ * 0.44,
		cShadow,
		true
	)

	-- 4. Stepped upper crown cap (slightly narrower + brighter sunlit top green!)
	addLeaf("CrownMid", n1 * widthX * 0.04, heightY * 0.28, -n2 * depthZ * 0.03, widthX * 0.78, heightY * 0.34, depthZ * 0.76, cLight, false)
	addLeaf("CrownTop", -n1 * widthX * 0.05, heightY * 0.44, n2 * depthZ * 0.04, widthX * 0.54, heightY * 0.24, depthZ * 0.52, cLight, false)
end

-- Build 4 crisp flared dark-brown boxy roots gripping the ground around the stump base
local function buildFlaredRoots(
	parent: Instance,
	baseCF: CFrame,
	trunkW: number,
	s: number,
	col: Color3,
	seed: number,
	count: number,
	canCollide: boolean
)
	local baseAngle = hashUnit(seed * 1.9) * math.pi * 0.5
	for i = 1, count do
		local ang = baseAngle + ((i - 1) / count) * math.pi * 2 + (hashUnit(seed * 3.7 + i * 2.1) - 0.5) * 0.32
		local dx = math.cos(ang)
		local dz = math.sin(ang)
		local reach = (trunkW * 0.85 + 1.05 * s) * (0.88 + hashUnit(seed * 6.3 + i) * 0.26)
		local rootH = (1.35 + hashUnit(seed * 9.1 + i) * 0.45) * s
		local rootW = math.max(0.45, trunkW * 0.44)

		-- Root buttress stepping down and outward from lower trunk into terrain (-0.95 sink prevents hillside floating)
		local startLocal = Vector3.new(dx * (trunkW * 0.28), rootH * 0.88, dz * (trunkW * 0.28))
		local endLocal = Vector3.new(dx * reach, -0.85 * s, dz * reach)
		local p1 = baseCF:PointToWorldSpace(startLocal)
		local p2 = baseCF:PointToWorldSpace(endLocal)
		addBarkSegment(parent, "FlaredRoot_" .. tostring(i), p1, p2, rootW, col, canCollide, false)

		-- Flat boxy root toe hugging the grass just like the left reference tree
		local toePos = baseCF:PointToWorldSpace(Vector3.new(dx * (reach * 0.86), 0.18 * s, dz * (reach * 0.86)))
		makeBox(
			parent,
			"RootToe_" .. tostring(i),
			Vector3.new(rootW * 0.92, 0.72 * s, reach * 0.55),
			CFrame.lookAt(toePos, baseCF:PointToWorldSpace(Vector3.new(0, 0.18 * s, 0))),
			col,
			Enum.Material.Wood,
			false,
			false,
			true
		)
	end
end

-- Build a choppable Mature Bloxy Tree directly inside `model`!
-- Supports 4 distinct bloxy silhouettes:
--   0 = Classic  (exact match to left reference tree: dark trunk + flared roots + angled branches + stepped boxy crown)
--   1 = LushWide (wide multi-tiered lush stepped canopy)
--   2 = TallStep (taller, slender trunk + compact vertically stacked stepped foliage tiers)
--   3 = SplitOak (forked trunk with two asymmetric staggered stepped foliage clusters)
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
	local styleIdx = math.abs(math.floor(variantSeed)) % 4

	-- Subtle organic height/width variation per tree instance
	local sizeJitter = 0.93 + hashUnit(variantSeed * 5.3) * 0.15
	local hs = s * sizeJitter
	local stumpH = 1.75 * s

	local trunkW = if styleIdx == 1
		then 2.55 * s
		elseif styleIdx == 2 then 1.95 * s
		elseif styleIdx == 3 then 2.35 * s
		else 2.25 * s
	local trunkRad = trunkW * 0.62

	-- Slight natural lean (<= 2.2 deg) so trunks still feel crisp & bloxy
	local leanX = math.rad((hashUnit(variantSeed * 7.3) - 0.5) * 3.8)
	local leanZ = math.rad((hashUnit(variantSeed * 11.9) - 0.5) * 3.8)
	local groundCF = CFrame.new(basePos) * CFrame.Angles(0, yawRad, 0)
	local cutCF = CFrame.new(basePos + Vector3.new(0, stumpH, 0)) * CFrame.Angles(0, yawRad, 0)
	local treeCF = cutCF * CFrame.Angles(leanX, 0, leanZ)

	-- 1. Anchored Boxy Stump & Flared Roots (stays cleanly planted in the ground when tree is felled!)
	local stumpSink = 1.05 * s
	local stump = makeBox(
		model,
		"StumpTrunk",
		Vector3.new(trunkW * 1.06, stumpH + stumpSink, trunkW * 1.06),
		groundCF * CFrame.new(0, (stumpH - stumpSink) * 0.5, 0),
		pal.barkDark,
		Enum.Material.Wood,
		true,
		true,
		true
	)
	model.PrimaryPart = stump

	-- Cut wood surface hidden inside the seam until the upper tree topples off
	makeBox(
		model,
		"StumpCutTop",
		Vector3.new(trunkW * 0.88, 0.12, trunkW * 0.88),
		groundCF * CFrame.new(0, stumpH - 0.04, 0),
		STUMP_TOP,
		Enum.Material.WoodPlanks,
		false,
		false,
		false
	)

	-- 4 flared blocky roots gripping the hillside around the stump
	buildFlaredRoots(model, groundCF, trunkW, s, pal.barkDark, variantSeed, 4, false)

	-- 2. Upper Felling Assembly (tips smoothly around cutCF when chopped in TreeGatheringService!)
	local upper = Instance.new("Folder")
	upper.Name = "UpperTree"
	upper.Parent = model

	local upperParts: { { part: BasePart, relCF: CFrame } } = {}
	local lowerSlabs: { BasePart } = {}

	local function track(p: BasePart)
		table.insert(upperParts, {
			part = p,
			relCF = cutCF:ToObjectSpace(p.CFrame),
		})
	end

	local canopyCenterRelY = 12.0 * hs
	local canopyRadius = 8.5 * hs

	if styleIdx == 0 then
		-- ====================================================================
		-- VARIANT 0: CLASSIC BLOXY OAK (Direct match to left reference tree!)
		-- ====================================================================
		local lowerH = 5.4 * hs
		local upperH = 4.6 * hs
		local trunkTopY = lowerH + upperH

		local tLow = makeBox(upper, "TrunkLower", Vector3.new(trunkW, lowerH + 0.15, trunkW), treeCF * CFrame.new(0, lowerH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tLow)
		local tHigh = makeBox(upper, "TrunkUpper", Vector3.new(trunkW * 0.86, upperH + 0.4, trunkW * 0.86), treeCF * CFrame.new(0, lowerH + upperH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tHigh)

		-- 3 crisp diagonal boxy branches cradling the flat underside of the stepped crown
		local branchAngles = { 0.35, 2.45, 4.45 }
		for bIdx, ang in branchAngles do
			local bx = math.cos(ang)
			local bz = math.sin(ang)
			local bStart = treeCF:PointToWorldSpace(Vector3.new(bx * trunkW * 0.20, trunkTopY - 3.6 * hs, bz * trunkW * 0.20))
			local bEnd = treeCF:PointToWorldSpace(Vector3.new(bx * 3.4 * hs, trunkTopY + 0.8 * hs, bz * 3.4 * hs))
			local br = addBarkSegment(upper, "Branch_" .. tostring(bIdx), bStart, bEnd, trunkW * 0.44, pal.barkDark, false, false)
			track(br)
		end

		local crownCenterY = trunkTopY + 2.9 * hs
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(0, crownCenterY, 0),
			14.4 * hs,
			6.6 * hs,
			13.6 * hs,
			pal,
			variantSeed,
			"ClassicLeaf",
			track,
			lowerSlabs
		)
		canopyCenterRelY = crownCenterY
		canopyRadius = 7.8 * hs
	elseif styleIdx == 1 then
		-- ====================================================================
		-- VARIANT 1: LUSH WIDE (Broad multi-tiered shady stepped oak!)
		-- ====================================================================
		local lowerH = 4.8 * hs
		local upperH = 4.4 * hs
		local trunkTopY = lowerH + upperH

		local tLow = makeBox(upper, "TrunkLower", Vector3.new(trunkW, lowerH + 0.2, trunkW), treeCF * CFrame.new(0, lowerH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tLow)
		local tHigh = makeBox(upper, "TrunkUpper", Vector3.new(trunkW * 0.88, upperH + 0.4, trunkW * 0.88), treeCF * CFrame.new(0, lowerH + upperH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tHigh)

		-- 4 spreading boxy limbs supporting the wide overhanging stepped canopy
		for bIdx = 1, 4 do
			local ang = (bIdx - 1) * (math.pi * 0.5) + 0.45
			local bx = math.cos(ang)
			local bz = math.sin(ang)
			local bStart = treeCF:PointToWorldSpace(Vector3.new(bx * trunkW * 0.22, trunkTopY - 3.4 * hs, bz * trunkW * 0.22))
			local bEnd = treeCF:PointToWorldSpace(Vector3.new(bx * 4.8 * hs, trunkTopY + 0.9 * hs, bz * 4.8 * hs))
			local br = addBarkSegment(upper, "WideBranch_" .. tostring(bIdx), bStart, bEnd, trunkW * 0.46, pal.barkDark, false, false)
			track(br)
		end

		-- Wide main lower tier + stepped lush upper crown
		local crownY = trunkTopY + 2.6 * hs
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(0, crownY, 0),
			18.4 * hs,
			6.4 * hs,
			17.2 * hs,
			pal,
			variantSeed + 11,
			"LushBase",
			track,
			lowerSlabs
		)
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(1.1 * hs, crownY + 3.6 * hs, -0.8 * hs),
			11.6 * hs,
			4.6 * hs,
			11.0 * hs,
			pal,
			variantSeed + 29,
			"LushTop",
			track,
			nil
		)
		canopyCenterRelY = crownY + 1.4 * hs
		canopyRadius = 9.8 * hs
	elseif styleIdx == 2 then
		-- ====================================================================
		-- VARIANT 2: TALL STEP (Slender tall trunk + stacked stepped tiers!)
		-- ====================================================================
		local lowerH = 7.4 * hs
		local upperH = 6.2 * hs
		local trunkTopY = lowerH + upperH

		local tLow = makeBox(upper, "TrunkLower", Vector3.new(trunkW, lowerH + 0.15, trunkW), treeCF * CFrame.new(0, lowerH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tLow)
		local tHigh = makeBox(upper, "TrunkUpper", Vector3.new(trunkW * 0.82, upperH + 0.4, trunkW * 0.82), treeCF * CFrame.new(0, lowerH + upperH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tHigh)

		-- 2 crisp steep branches near the upper trunk
		for bIdx, ang in { 0.8, 3.9 } do
			local bx = math.cos(ang)
			local bz = math.sin(ang)
			local bStart = treeCF:PointToWorldSpace(Vector3.new(bx * trunkW * 0.18, trunkTopY - 4.0 * hs, bz * trunkW * 0.18))
			local bEnd = treeCF:PointToWorldSpace(Vector3.new(bx * 2.5 * hs, trunkTopY + 0.4 * hs, bz * 2.5 * hs))
			local br = addBarkSegment(upper, "TallBranch_" .. tostring(bIdx), bStart, bEnd, trunkW * 0.42, pal.barkDark, false, false)
			track(br)
		end

		-- Lower narrow stepped shelf + upper tall tapering bloxy tier
		local lowerCrownY = trunkTopY + 1.8 * hs
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(0, lowerCrownY, 0),
			11.2 * hs,
			5.4 * hs,
			10.6 * hs,
			pal,
			variantSeed + 7,
			"TallLow",
			track,
			lowerSlabs
		)
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(-0.35 * hs, lowerCrownY + 4.4 * hs, 0.3 * hs),
			7.8 * hs,
			4.8 * hs,
			7.4 * hs,
			pal,
			variantSeed + 23,
			"TallHigh",
			track,
			nil
		)
		canopyCenterRelY = lowerCrownY + 2.2 * hs
		canopyRadius = 6.2 * hs
	else
		-- ====================================================================
		-- VARIANT 3: SPLIT OAK (Forking dual-limb asymmetric bloxy canopy!)
		-- ====================================================================
		local baseH = 5.4 * hs
		local tBase = makeBox(upper, "TrunkBase", Vector3.new(trunkW, baseH + 0.15, trunkW), treeCF * CFrame.new(0, baseH * 0.5, 0), pal.barkMain, Enum.Material.Wood, true, true, true)
		track(tBase)

		-- Tall primary fork limb (+X, +Z slight)
		local pFork = treeCF:PointToWorldSpace(Vector3.new(0, baseH - 0.5 * hs, 0))
		local pMainTop = treeCF:PointToWorldSpace(Vector3.new(2.2 * hs, baseH + 6.4 * hs, 0.8 * hs))
		local limbMain = addBarkSegment(upper, "ForkLimbMain", pFork, pMainTop, trunkW * 0.72, pal.barkMain, true, true)
		track(limbMain)

		-- Lower secondary side limb (-X, -Z)
		local pSideTop = treeCF:PointToWorldSpace(Vector3.new(-3.8 * hs, baseH + 3.8 * hs, -1.6 * hs))
		local limbSide = addBarkSegment(upper, "ForkLimbSide", pFork, pSideTop, trunkW * 0.58, pal.barkDark, false, false)
		track(limbSide)

		-- Small support twig off primary limb
		local pTwigStart = treeCF:PointToWorldSpace(Vector3.new(1.5 * hs, baseH + 3.6 * hs, 0.5 * hs))
		local pTwigEnd = treeCF:PointToWorldSpace(Vector3.new(4.2 * hs, baseH + 6.2 * hs, -1.4 * hs))
		local twig = addBarkSegment(upper, "ForkTwig", pTwigStart, pTwigEnd, trunkW * 0.40, pal.barkDark, false, false)
		track(twig)

		-- Staggered twin stepped canopies (big high main crown + compact lower side crown!)
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(2.3 * hs, baseH + 8.6 * hs, 0.7 * hs),
			12.6 * hs,
			5.8 * hs,
			12.0 * hs,
			pal,
			variantSeed + 17,
			"SplitMain",
			track,
			lowerSlabs
		)
		buildSteppedCanopyCluster(
			upper,
			treeCF,
			Vector3.new(-4.1 * hs, baseH + 5.6 * hs, -1.7 * hs),
			9.4 * hs,
			4.6 * hs,
			9.0 * hs,
			pal,
			variantSeed + 41,
			"SplitSide",
			track,
			lowerSlabs
		)
		canopyCenterRelY = baseH + 7.2 * hs
		canopyRadius = 8.8 * hs
	end

	-- Tuck crisp boxy red apples directly beneath lower stepped leaf slabs!
	if appleCount > 0 and #lowerSlabs > 0 then
		local appleSz = math.clamp(0.76 * math.sqrt(s), 0.64, 1.05)
		for a = 1, appleCount do
			local host = lowerSlabs[((a * 2 + variantSeed) % #lowerSlabs) + 1]
			if host then
				local ox = (hashUnit(variantSeed * 3.3 + a * 5.1) - 0.5) * host.Size.X * 0.65
				local oz = (hashUnit(variantSeed * 7.1 + a * 2.9) - 0.5) * host.Size.Z * 0.65
				local appleCF = host.CFrame * CFrame.new(ox, -host.Size.Y * 0.5 - appleSz * 0.35, oz)
				local ap = makeBox(upper, "HangingApple_" .. tostring(a), Vector3.new(appleSz, appleSz, appleSz), appleCF, APPLE_RED, Enum.Material.SmoothPlastic, false, false, false)
				track(ap)
			end
		end
	end

	return {
		stumpPart = stump,
		upperParts = upperParts,
		canopyCenterRelY = canopyCenterRelY,
		canopyRadius = canopyRadius,
		trunkRadius = math.max(1.45, trunkRad * 1.4),
		stumpH = stumpH,
	}
end

-- Build a miniature Bloxy Young Tree / Sapling (Tunas)!
-- Visually unmistakable vs Mature Trees (~6.5-8.5 studs tall, brighter tender spring green,
-- non-collidable, un-choppable in TreeGatheringService!).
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
	local groundCF = CFrame.new(basePos - Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, yawRad, 0)

	-- Soft boxy soil bed around the young sapling root
	local mound = makeBox(
		model,
		"SaplingSoilBed",
		Vector3.new(2.2 * s, 0.36 * s, 2.2 * s),
		groundCF * CFrame.new(0, 0.14 * s, 0),
		Color3.fromRGB(106, 80, 52),
		Enum.Material.Ground,
		false,
		false,
		false
	)

	-- Boxy weathered dark-brown stump beside a regrowing sapling (shows a mature tree was freshly felled!)
	if showWeatheredStump then
		local stumpOffset = groundCF * CFrame.new(1.55 * s, 0, 0.55 * s)
		makeBox(model, "OldStumpRemnant", Vector3.new(1.55 * s, 1.35 * s, 1.55 * s), stumpOffset * CFrame.new(0, 0.52 * s, 0), pal.barkDark, Enum.Material.Wood, false, false, true)
		makeBox(model, "OldStumpTop", Vector3.new(1.28 * s, 0.12, 1.28 * s), stumpOffset * CFrame.new(0, 1.21 * s, 0), STUMP_TOP, Enum.Material.WoodPlanks, false, false, false)
		buildFlaredRoots(model, stumpOffset, 1.2 * s, 0.62 * s, pal.barkDark, variantSeed + 5, 3, false)
	end

	-- Slender young bloxy trunk + mini flared roots
	local stemH = (3.4 + hashUnit(variantSeed * 3.7) * 0.9) * s
	local stemW = 0.78 * s
	local stem = makeBox(
		model,
		"SaplingStem",
		Vector3.new(stemW, stemH + 0.5, stemW),
		groundCF * CFrame.new(0, stemH * 0.5 - 0.15, 0),
		pal.barkMain,
		Enum.Material.Wood,
		false,
		false,
		true
	)
	buildFlaredRoots(model, groundCF, stemW, 0.42 * s, pal.barkDark, variantSeed + 2, 3, false)

	-- Crisp miniature 3-tier bloxy stepped leaf cap in bright tender green
	local topY = stemH + 0.95 * s
	makeBox(model, "SaplingLeafLow", Vector3.new(4.0 * s, 1.55 * s, 3.6 * s), groundCF * CFrame.new(0, topY, 0), SAPLING_LEAF_SHADOW, Enum.Material.Grass, false, false, true)
	makeBox(model, "SaplingLeafMid", Vector3.new(3.2 * s, 1.65 * s, 4.1 * s), groundCF * CFrame.new(0.15 * s, topY + 0.25 * s, -0.10 * s), SAPLING_LEAF_MID, Enum.Material.Grass, false, false, true)
	makeBox(model, "SaplingLeafCap", Vector3.new(2.4 * s, 1.15 * s, 2.5 * s), groundCF * CFrame.new(-0.12 * s, topY + 1.25 * s, 0.12 * s), SAPLING_LEAF_LIGHT, Enum.Material.Grass, false, false, true)

	model.PrimaryPart = stem
	return mound
end

-- Build a static decorative bloxy tree (used by ForestBuilder & PrairieTerrainBuilder.BuildTree)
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

	local scale = math.clamp(height / 20.0, 0.82, 1.85)
	local yaw = math.rad(((math.floor(pos.X * 11 + pos.Z * 17 + variantSeed * 43) % 360) + 360) % 360)
	StylizedFoliageBuilder.PopulateChoppableMatureTree(m, pos, yaw, scale, variantSeed, 0, biome)
	m.Parent = parent
	return m
end

-- Build a Matching Bloxy-Stylized Stepped Prairie Bush!
-- Interlocking stepped boxy Grass blocks in natural meadow-olive tones, flush surface berries,
-- and subtle crimson Mossbud tell-flower perched cleanly atop Ambush Bushes!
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
	local s = math.clamp(scale, 0.72, 1.40) * (0.92 + hashUnit(seed * 4.7) * 0.16)
	local groundCF = CFrame.new(pos - Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, yawRad, 0)

	local dr = (hashUnit(seed * 2.9 + 1) - 0.5) * 16
	local dg = (hashUnit(seed * 6.1 + 3) - 0.5) * 18
	local db = (hashUnit(seed * 9.3 + 5) - 0.5) * 12
	local cShadow = shiftColor(pal.leafShadow, dr, dg, db)
	local cMid = shiftColor(pal.leafMid, dr, dg, db)
	local cLight = shiftColor(pal.leafLight, dr, dg, db)

	local leafParts: { BasePart } = {}
	local berryParts: { BasePart } = {}

	-- Tiny hidden woody base core grounding the stepped shrub into Smooth Terrain
	makeBox(m, "BushWoodBase", Vector3.new(1.5 * s, 0.9 * s, 1.5 * s), groundCF * CFrame.new(0, 0.25 * s, 0), pal.barkDark, Enum.Material.Wood, false, false, false)

	-- 6 interlocking stepped boxy leaf blocks (varied sizes & offsets -> notched bloxy shrub, 0 Z-fighting!)
	local flip = if hashUnit(seed * 4.1) > 0.5 then 1 else -1
	local bushSpecs = {
		{ name = "BushBaseX", size = Vector3.new(4.6, 1.7, 3.3), off = Vector3.new(0, 0.95, 0), col = cShadow, shadow = true },
		{ name = "BushBaseZ", size = Vector3.new(3.3, 1.85, 4.5), off = Vector3.new(0.10 * flip, 1.05, -0.08 * flip), col = cMid, shadow = true },
		{ name = "BushStepA", size = Vector3.new(2.5, 1.65, 2.3), off = Vector3.new(1.05 * flip, 1.35, 0.75 * flip), col = cMid, shadow = false },
		{ name = "BushStepB", size = Vector3.new(2.3, 1.55, 2.6), off = Vector3.new(-1.05 * flip, 1.25, -0.70 * flip), col = cShadow, shadow = false },
		{ name = "BushCrownMid", size = Vector3.new(3.1, 1.40, 2.9), off = Vector3.new(-0.15 * flip, 2.05, 0.12 * flip), col = cLight, shadow = true },
		{ name = "BushCrownTop", size = Vector3.new(1.9, 0.95, 2.0), off = Vector3.new(0.22 * flip, 2.65, -0.15 * flip), col = cLight, shadow = false },
	}

	for _, sp in bushSpecs do
		local p = makeBox(
			m,
			sp.name,
			sp.size * s,
			groundCF * CFrame.new(sp.off * s),
			sp.col,
			Enum.Material.Grass,
			false,
			false,
			sp.shadow
		)
		table.insert(leafParts, p)
	end

	local bbCF, bbSz = m:GetBoundingBox()
	local centerPos = bbCF.Position
	local crownTopY = bbCF.Position.Y + bbSz.Y * 0.5

	-- Attach 6 crisp boxy berry clusters flush on the outer stepped faces of the bush blocks!
	if berryKind ~= "None" then
		local bCol = if berryKind == "Red" then BERRY_RED else BERRY_BLUE
		local berrySpots = {
			Vector3.new(2.32, 1.15, 0.45),
			Vector3.new(-2.32, 1.10, -0.35),
			Vector3.new(0.55, 1.25, 2.26),
			Vector3.new(-0.60, 1.30, -2.26),
			Vector3.new(1.42 * flip, 2.18, 1.02 * flip),
			Vector3.new(-1.35 * flip, 2.24, -0.92 * flip),
		}
		for bIdx, localPos in berrySpots do
			local bSz = (0.38 + (bIdx % 2) * 0.08) * s
			local b = makeBox(
				m,
				"Berry_" .. tostring(bIdx),
				Vector3.new(bSz, bSz, bSz),
				groundCF * CFrame.new(localPos * s) * CFrame.Angles(0, math.rad(bIdx * 23), 0),
				bCol,
				Enum.Material.SmoothPlastic,
				false,
				false,
				false
			)
			table.insert(berryParts, b)
		end
	end

	-- Subtle crimson bloxy Mossbud tell-flower perched cleanly atop Ambush Bushes!
	local tellFlower: BasePart? = nil
	if withMossbudTell then
		local flCF = CFrame.new(centerPos.X, crownTopY + 0.06 * s, centerPos.Z) * CFrame.Angles(0, yawRad + math.rad(20), 0)
		local flA = makeBox(m, "MossbudTellFlower", Vector3.new(1.32 * s, 0.30 * s, 0.54 * s), flCF, MOSS_FLOWER_RED, Enum.Material.Grass, false, false, false)
		makeBox(m, "MossbudTellPetalB", Vector3.new(0.54 * s, 0.32 * s, 1.32 * s), flCF, MOSS_FLOWER_RED, Enum.Material.Grass, false, false, false)
		makeBox(m, "MossbudTellCore", Vector3.new(0.42 * s, 0.38 * s, 0.42 * s), flCF * CFrame.new(0, 0.06 * s, 0), MOSS_FLOWER_CORE, Enum.Material.Grass, false, false, false)
		tellFlower = flA
	end

	-- Invisible centered prompt anchor so ProximityPrompt sits cleanly in the middle of the bush!
	local anchor = Instance.new("Part")
	anchor.Name = "BushAnchor"
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(centerPos.X, pos.Y + 1.45 * s, centerPos.Z)
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Parent = m

	m.PrimaryPart = anchor
	m.Parent = parent
	return {
		model = m,
		primary = anchor,
		berryParts = berryParts,
		tellFlowerPart = tellFlower,
		leafParts = leafParts,
	}
end

return StylizedFoliageBuilder
