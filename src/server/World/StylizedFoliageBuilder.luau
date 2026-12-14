--!strict
-- Reference-Model Stylized RPG Foliage Builder (pilgrammed-world & pilgrammed-economy-crafting):
--   - Uses the user's curated reference models in ReplicatedStorage.Pepohonan ("Tree" & "Bush")
--     with automatic script-stripping, Anchored = true enforcement, natural rotation/scale/green
--     gradient variations, surface-hugging Berries, subtle Mossbud ambush tell flowers, and
--     Mature (choppable) vs Young Sapling (tunas, un-choppable) differentiation!
--   - Keeps a clean matte procedural fallback only if ReplicatedStorage.Pepohonan is ever absent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

-- 4 rich natural Prairie green gradients + 3 deep Forest woodland gradients
local PRAIRIE_PALETTES: { TreePalette } = {
	{ -- Warm Sunlit Meadow Green
		barkMain = Color3.fromRGB(108, 86, 72),
		barkDark = Color3.fromRGB(86, 66, 54),
		leafShadow = Color3.fromRGB(38, 108, 58),
		leafMid = Color3.fromRGB(64, 136, 66),
		leafLight = Color3.fromRGB(104, 166, 76),
	},
	{ -- Classic Lush Emerald
		barkMain = Color3.fromRGB(98, 78, 66),
		barkDark = Color3.fromRGB(78, 60, 48),
		leafShadow = Color3.fromRGB(34, 98, 60),
		leafMid = Color3.fromRGB(48, 128, 70),
		leafLight = Color3.fromRGB(84, 156, 82),
	},
	{ -- Golden Olive-Sage
		barkMain = Color3.fromRGB(116, 92, 74),
		barkDark = Color3.fromRGB(92, 72, 56),
		leafShadow = Color3.fromRGB(52, 112, 54),
		leafMid = Color3.fromRGB(82, 142, 62),
		leafLight = Color3.fromRGB(124, 174, 74),
	},
	{ -- Fresh Coastal Spring
		barkMain = Color3.fromRGB(104, 84, 70),
		barkDark = Color3.fromRGB(82, 64, 52),
		leafShadow = Color3.fromRGB(42, 104, 62),
		leafMid = Color3.fromRGB(68, 138, 74),
		leafLight = Color3.fromRGB(108, 168, 84),
	},
}

local FOREST_PALETTES: { TreePalette } = {
	{ -- Deep Woodland Emerald
		barkMain = Color3.fromRGB(88, 70, 58),
		barkDark = Color3.fromRGB(66, 50, 40),
		leafShadow = Color3.fromRGB(30, 82, 50),
		leafMid = Color3.fromRGB(44, 108, 60),
		leafLight = Color3.fromRGB(72, 134, 70),
	},
	{ -- Mossy Pine-Oak
		barkMain = Color3.fromRGB(82, 66, 56),
		barkDark = Color3.fromRGB(60, 46, 38),
		leafShadow = Color3.fromRGB(28, 76, 54),
		leafMid = Color3.fromRGB(40, 102, 64),
		leafLight = Color3.fromRGB(68, 128, 74),
	},
	{ -- Sun-Dappled Glade
		barkMain = Color3.fromRGB(96, 76, 62),
		barkDark = Color3.fromRGB(74, 56, 44),
		leafShadow = Color3.fromRGB(38, 88, 52),
		leafMid = Color3.fromRGB(56, 118, 62),
		leafLight = Color3.fromRGB(86, 148, 72),
	},
}

local STUMP_TOP = Color3.fromRGB(186, 150, 102)
local APPLE_RED = Color3.fromRGB(214, 52, 54)
local BERRY_RED = Color3.fromRGB(228, 44, 56)
local BERRY_BLUE = Color3.fromRGB(58, 130, 244)
local MOSS_FLOWER_RED = Color3.fromRGB(204, 84, 82)
local MOSS_FLOWER_CORE = Color3.fromRGB(246, 206, 98)

-- Native heights of the user's ReplicatedStorage.Pepohonan templates
local TEMPLATE_TREE_HEIGHT = 38.35

local function getPepohonanTemplate(kind: "Tree" | "Bush"): Model?
	local folder = ReplicatedStorage:FindFirstChild("Pepohonan")
	if not folder then
		return nil
	end
	local tmpl = folder:FindFirstChild(kind)
	if tmpl and tmpl:IsA("Model") then
		return tmpl
	end
	return nil
end

function StylizedFoliageBuilder.GetPalette(seed: number, biome: "Prairie" | "Forest"): TreePalette
	local list = if biome == "Forest" then FOREST_PALETTES else PRAIRIE_PALETTES
	return list[((math.abs(math.floor(seed)) % #list) + 1)]
end

local function hashUnit(seed: number): number
	local x = math.sin(seed * 12.9898 + 78.233) * 43758.5453
	return x - math.floor(x)
end

local function shiftColor(col: Color3, dR: number, dG: number, dB: number): Color3
	return Color3.new(
		math.clamp(col.R + dR / 255, 0, 1),
		math.clamp(col.G + dG / 255, 0, 1),
		math.clamp(col.B + dB / 255, 0, 1)
	)
end

-- Crisp glossy fruit ball (for hanging Apples & surface Berries!)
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

-- Strip any stray scripts/cameras/welds from a cloned reference template and return its BaseParts cleanly
local function sanitizeClonedTemplate(clone: Model): { BasePart }
	local parts: { BasePart } = {}
	for _, d in clone:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Camera") or d:IsA("Weld") or d:IsA("WeldConstraint") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			table.insert(parts, d)
		end
	end
	return parts
end

-- Place a cloned template so its bottom-center rests cleanly at targetCF (works regardless of template pivot!)
local function placeTemplateAtBottom(clone: Model, targetCF: CFrame, uniformScale: number, anchorPartName: string?)
	clone:ScaleTo(math.clamp(uniformScale, 0.12, 2.5))
	local bbCF, bbSz = clone:GetBoundingBox()
	local anchorPart = if anchorPartName then clone:FindFirstChild(anchorPartName, true) else nil
	local baseX = if anchorPart and anchorPart:IsA("BasePart") then anchorPart.Position.X else bbCF.Position.X
	local baseZ = if anchorPart and anchorPart:IsA("BasePart") then anchorPart.Position.Z else bbCF.Position.Z
	local baseY = bbCF.Position.Y - bbSz.Y * 0.5
	local currentBaseCF = CFrame.new(baseX, baseY, baseZ)

	-- Move every part relative to currentBaseCF -> targetCF cleanly without relying on WorldPivot/PrimaryPart quirks!
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = targetCF * currentBaseCF:ToObjectSpace(d.CFrame)
		end
	end
end

-- Apply natural height-based multi-tone green gradient + subtle bark hue shift across a cloned Pepohonan.Tree!
local function tintClonedTree(
	parts: { BasePart },
	baseY: number,
	pal: TreePalette,
	seed: number,
	isSapling: boolean,
	canCollideBark: boolean
): (BasePart?, { BasePart }, number)
	local barkPart: BasePart? = nil
	local leafParts: { BasePart } = {}
	local minLeafY = math.huge
	local maxLeafY = -math.huge

	for _, p in parts do
		if string.find(string.lower(p.Name), "bark", 1, true) then
			barkPart = p
		else
			table.insert(leafParts, p)
			if p.Position.Y < minLeafY then
				minLeafY = p.Position.Y
			end
			if p.Position.Y > maxLeafY then
				maxLeafY = p.Position.Y
			end
		end
	end

	local barkJitter = (hashUnit(seed * 3.1 + 1) - 0.5) * 16
	if barkPart then
		barkPart.Anchored = true
		barkPart.CanCollide = canCollideBark
		barkPart.CanQuery = canCollideBark
		barkPart.CanTouch = false
		barkPart.CastShadow = true
		barkPart.Color = shiftColor(pal.barkMain, barkJitter, barkJitter * 0.8, barkJitter * 0.6)
	end

	local spanY = math.max(1.0, maxLeafY - minLeafY)
	for idx, lp in leafParts do
		lp.Anchored = true
		lp.CanCollide = false
		lp.CanQuery = false
		lp.CanTouch = false
		lp.CastShadow = not isSapling
		local u = math.clamp((lp.Position.Y - minLeafY) / spanY, 0, 1)
		local col: Color3
		if isSapling then
			-- Tender fresh spring-green tones make Young Saplings unmistakable at a glance!
			local youngMid = shiftColor(pal.leafMid, 16, 18, 6)
			local youngTop = shiftColor(pal.leafLight, 18, 16, 8)
			col = youngMid:Lerp(youngTop, u)
		else
			if u < 0.48 then
				col = pal.leafShadow:Lerp(pal.leafMid, u / 0.48)
			else
				col = pal.leafMid:Lerp(pal.leafLight, (u - 0.48) / 0.52)
			end
		end
		local j = (hashUnit(seed * 17.3 + idx * 5.7) - 0.5) * 14
		lp.Color = shiftColor(col, j * 0.6, j, j * 0.4)
	end

	return barkPart, leafParts, math.max(2.0, minLeafY - baseY)
end

-- Build a full Mature Choppable Tree using ReplicatedStorage.Pepohonan.Tree!
-- Permanent rooted stump sits neatly at ground base while the cloned Bark + 35 Leaves + Apples fall cleanly around cutCF.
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
	local trunkRad = math.clamp(1.05 * s, 0.85, 2.15)

	-- Sink tree base -0.75 into rolling Smooth Terrain so roots never float on hillsides!
	local leanX = math.rad((hashUnit(variantSeed * 7.3) - 0.5) * 5.0)
	local leanZ = math.rad((hashUnit(variantSeed * 11.9) - 0.5) * 5.0)
	local groundCF = CFrame.new(basePos - Vector3.new(0, 0.75, 0)) * CFrame.Angles(leanX, yawRad, leanZ)
	local cutCF = CFrame.new(basePos + Vector3.new(0, stumpH, 0)) * CFrame.Angles(0, yawRad, 0)

	-- Invisible ground anchor while sculpted Pepohonan Bark stands cleanly on the hillside
	-- (revealed only if a tree is felled during its brief fall arc before becoming a regrowing Sapling!)
	local stump = Instance.new("Part")
	stump.Name = "StumpTrunk"
	stump.Shape = Enum.PartType.Cylinder
	stump.Anchored = true
	stump.Size = Vector3.new(stumpH + 0.4, trunkRad * 1.15, trunkRad * 1.15)
	stump.CFrame = CFrame.new(basePos + Vector3.new(0, (stumpH - 0.25) * 0.5, 0)) * CFrame.Angles(0, yawRad, math.rad(90))
	stump.Color = pal.barkMain
	stump.Material = Enum.Material.Slate
	stump.Transparency = 1
	stump.CanCollide = false
	stump.CanQuery = false
	stump.CastShadow = false
	stump.Parent = model
	model.PrimaryPart = stump

	-- Upper Felling Assembly (tips smoothly when felled!)
	local upper = Instance.new("Folder")
	upper.Name = "UpperTree"
	upper.Parent = model

	local upperParts: { { part: BasePart, relCF: CFrame } } = {}
	local function track(p: BasePart)
		table.insert(upperParts, {
			part = p,
			relCF = cutCF:ToObjectSpace(p.CFrame),
		})
	end

	local tmpl = getPepohonanTemplate("Tree")
	if tmpl then
		local cl = tmpl:Clone()
		local parts = sanitizeClonedTemplate(cl)

		-- Natural size variety: Medium ~22-25 studs, Large ~28-32 studs, Giant ~35-40 studs
		local jitter = 0.94 + hashUnit(variantSeed * 5.3) * 0.12
		local targetHeight = math.clamp((23.0 * s) * jitter, 19.5, 41.0)
		local scaleFactor = targetHeight / TEMPLATE_TREE_HEIGHT
		placeTemplateAtBottom(cl, groundCF, scaleFactor, "Bark")

		local _bark, leafParts, lowLeafY = tintClonedTree(parts, basePos.Y, pal, variantSeed, false, true)
		for _, p in parts do
			p.Parent = upper
			track(p)
		end

		-- Tuck hanging crisp Red Apples directly beneath actual lower Leaves MeshParts!
		if appleCount > 0 and #leafParts > 0 then
			-- Sort lowest leaf clusters first so apples hang naturally within sight under the canopy
			table.sort(leafParts, function(a: BasePart, b: BasePart)
				return a.Position.Y < b.Position.Y
			end)
			local poolCount = math.min(#leafParts, 10)
			local appleSz = math.clamp(0.92 * math.sqrt(s), 0.76, 1.28)
			for a = 1, appleCount do
				local pickIdx = ((a * 3 + variantSeed) % poolCount) + 1
				local host = leafParts[pickIdx]
				if host then
					local aPos = Vector3.new(host.Position.X, host.Position.Y - host.Size.Y * 0.42, host.Position.Z)
					local ap = makeFruitBall(upper, "HangingApple_" .. tostring(a), appleSz, CFrame.new(aPos), APPLE_RED)
					track(ap)
				end
			end
		end

		cl:Destroy()
		return {
			stumpPart = stump,
			upperParts = upperParts,
			canopyCenterRelY = lowLeafY + 4.0 * s,
			canopyRadius = 11.0 * s,
			trunkRadius = math.max(1.55, trunkRad * 1.45),
			stumpH = stumpH,
		}
	end

	-- Matte fallback only if ReplicatedStorage.Pepohonan.Tree is missing
	local trunk = Instance.new("Part")
	trunk.Name = "FallbackTrunk"
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Anchored = true
	trunk.Size = Vector3.new(12 * s, trunkRad * 1.8, trunkRad * 1.8)
	trunk.CFrame = cutCF * CFrame.new(0, 6 * s, 0) * CFrame.Angles(0, 0, math.rad(90))
	trunk.Color = pal.barkMain
	trunk.Material = Enum.Material.Wood
	trunk.Parent = upper
	track(trunk)

	local crown = Instance.new("Part")
	crown.Name = "FallbackCrown"
	crown.Shape = Enum.PartType.Ball
	crown.Anchored = true
	crown.Size = Vector3.new(10 * s, 10 * s, 10 * s)
	crown.CFrame = cutCF * CFrame.new(0, 12.5 * s, 0)
	crown.Color = pal.leafMid
	crown.Material = Enum.Material.Grass
	crown.CanCollide = false
	crown.Parent = upper
	track(crown)

	return {
		stumpPart = stump,
		upperParts = upperParts,
		canopyCenterRelY = 12.5 * s,
		canopyRadius = 8.0 * s,
		trunkRadius = math.max(1.25, trunkRad * 1.25),
		stumpH = stumpH,
	}
end

-- Build a cute Young Tree / Sapling (Tunas) using ReplicatedStorage.Pepohonan.Tree at small sapling scale!
-- Visually unmistakable vs Mature Trees (9-12 studs tall, brighter tender green leaves, non-collidable, un-choppable!).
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
	local groundCF = CFrame.new(basePos - Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, yawRad, 0)

	-- Soft soil mound around the young sapling root
	local mound = Instance.new("Part")
	mound.Name = "SaplingSoilMound"
	mound.Shape = Enum.PartType.Cylinder
	mound.Anchored = true
	mound.Size = Vector3.new(0.42 * s, 2.2 * s, 2.2 * s)
	mound.CFrame = groundCF * CFrame.new(0, 0.14 * s, 0) * CFrame.Angles(0, 0, math.rad(90))
	mound.Color = Color3.fromRGB(110, 84, 56)
	mound.Material = Enum.Material.Ground
	mound.CanCollide = false
	mound.CanQuery = false
	mound.CastShadow = false
	mound.Parent = model

	-- Small weathered stump beside a regrowing sapling (shows a mature tree was freshly felled here!)
	if showWeatheredStump then
		local st = Instance.new("Part")
		st.Name = "OldStumpRemnant"
		st.Shape = Enum.PartType.Cylinder
		st.Anchored = true
		st.Size = Vector3.new(1.1 * s, 1.65 * s, 1.65 * s)
		st.CFrame = groundCF * CFrame.new(1.45 * s, 0.42 * s, 0.45 * s) * CFrame.Angles(0, 0, math.rad(90))
		st.Color = pal.barkDark
		st.Material = Enum.Material.Slate
		st.CanCollide = false
		st.CanQuery = false
		st.CastShadow = true
		st.Parent = model

		local ring = Instance.new("Part")
		ring.Name = "OldStumpTop"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.Size = Vector3.new(0.10, 1.38 * s, 1.38 * s)
		ring.CFrame = groundCF * CFrame.new(1.45 * s, 0.96 * s, 0.45 * s) * CFrame.Angles(0, 0, math.rad(90))
		ring.Color = STUMP_TOP
		ring.Material = Enum.Material.WoodPlanks
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CastShadow = false
		ring.Parent = model
	end

	local tmpl = getPepohonanTemplate("Tree")
	if tmpl then
		local cl = tmpl:Clone()
		local parts = sanitizeClonedTemplate(cl)
		-- Cute small young sapling (~8.5 to 11.8 studs tall — less than half of a Mature Tree!)
		local sapHeight = math.clamp((9.8 * s) * (0.92 + hashUnit(variantSeed * 3.7) * 0.16), 8.2, 12.2)
		placeTemplateAtBottom(cl, groundCF, sapHeight / TEMPLATE_TREE_HEIGHT, "Bark")

		local barkPart = tintClonedTree(parts, basePos.Y, pal, variantSeed, true, false)
		for _, p in parts do
			p.Parent = model
		end
		cl:Destroy()
		model.PrimaryPart = barkPart or mound
		return mound
	end

	model.PrimaryPart = mound
	return mound
end

-- Build a static decorative tree (used by ForestBuilder & PrairieTerrainBuilder.BuildTree)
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

-- Build a Stylized Prairie Bush using ReplicatedStorage.Pepohonan.Bush!
-- Preserves its sculpted multi-part Grass geometry with natural green variation, surface-hugging Berries,
-- and subtle crimson Mossbud tell-flower perched cleanly on top of Ambush Bushes!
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

	local s = math.clamp(scale, 0.72, 1.40)
	local groundCF = CFrame.new(pos - Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, yawRad, 0)

	local leafParts: { BasePart } = {}
	local berryParts: { BasePart } = {}
	local primaryPart: BasePart? = nil

	local tmpl = getPepohonanTemplate("Bush")
	if tmpl then
		local cl = tmpl:Clone()
		local parts = sanitizeClonedTemplate(cl)
		-- Native Bush is 8.15 x 4.79 x 8.18 -> scale 0.62 * s gives ~5.0 x 3.0 x 5.0 natural RPG bush!
		local scaleFactor = 0.62 * s * (0.92 + hashUnit(seed * 4.7) * 0.16)
		placeTemplateAtBottom(cl, groundCF, scaleFactor, nil)

		-- Gentle per-bush green tint shift preserving built-in multi-shade leaf contrast!
		local tintR = (hashUnit(seed * 2.9 + 1) - 0.5) * 20
		local tintG = (hashUnit(seed * 6.1 + 3) - 0.5) * 24
		local tintB = (hashUnit(seed * 9.3 + 5) - 0.5) * 14
		local largestVol = -1
		for idx, p in parts do
			p.Name = "BushMesh_" .. tostring(idx)
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = (idx <= 3)
			p.Color = shiftColor(p.Color, tintR, tintG, tintB)
			p.Parent = m
			table.insert(leafParts, p)
			local vol = p.Size.X * p.Size.Y * p.Size.Z
			if vol > largestVol then
				largestVol = vol
				primaryPart = p
			end
		end
		cl:Destroy()
	else
		local pal = StylizedFoliageBuilder.GetPalette(seed, "Prairie")
		local fallback = Instance.new("Part")
		fallback.Name = "BushFallback"
		fallback.Shape = Enum.PartType.Ball
		fallback.Anchored = true
		fallback.Size = Vector3.new(3.6 * s, 3.6 * s, 3.6 * s)
		fallback.CFrame = groundCF * CFrame.new(0, 1.3 * s, 0)
		fallback.Color = pal.leafMid
		fallback.Material = Enum.Material.Grass
		fallback.CanCollide = false
		fallback.CanQuery = false
		fallback.Parent = m
		primaryPart = fallback
		table.insert(leafParts, fallback)
	end

	local bbCF, bbSz = m:GetBoundingBox()
	local centerPos = bbCF.Position
	local crownTopY = bbCF.Position.Y + bbSz.Y * 0.5

	-- Attach 6-7 plump Red or Blue Berries directly onto the outer surfaces of the cloned Bush MeshParts!
	if berryKind ~= "None" and #leafParts > 0 then
		local bCol = if berryKind == "Red" then BERRY_RED else BERRY_BLUE
		local bCount = math.min(7, math.max(6, #leafParts))
		for bIdx = 1, bCount do
			local host = leafParts[((bIdx - 1) % #leafParts) + 1]
			local radial = Vector3.new(host.Position.X - centerPos.X, 0, host.Position.Z - centerPos.Z)
			local dirXZ: Vector3
			if radial.Magnitude > 0.25 then
				dirXZ = radial.Unit
			else
				local ang = (bIdx / bCount) * math.pi * 2 + yawRad
				dirXZ = Vector3.new(math.cos(ang), 0, math.sin(ang))
			end
			-- Nest each berry right on the outer upper-side curve of its host MeshPart so zero berries float or bury!
			local outR = math.max(host.Size.X, host.Size.Z) * 0.36
			local upY = host.Size.Y * (if bIdx % 2 == 0 then 0.32 else 0.14)
			local bPos = host.Position + dirXZ * outR + Vector3.new(0, upY, 0)
			local bSz = (0.42 + (bIdx % 2) * 0.08) * s
			local b = makeFruitBall(m, "Berry_" .. tostring(bIdx), bSz, CFrame.new(bPos), bCol)
			table.insert(berryParts, b)
		end
	end

	-- Subtle crimson Mossbud tell-flower perched cleanly atop the crown of Ambush Bushes!
	local tellFlower: BasePart? = nil
	if withMossbudTell then
		local fl = Instance.new("Part")
		fl.Name = "MossbudTellFlower"
		fl.Shape = Enum.PartType.Cylinder
		fl.Anchored = true
		fl.Size = Vector3.new(0.28 * s, 1.38 * s, 1.38 * s)
		fl.CFrame = CFrame.new(centerPos.X, crownTopY - 0.12, centerPos.Z) * CFrame.Angles(math.rad(6), yawRad, math.rad(84))
		fl.Color = MOSS_FLOWER_RED
		fl.Material = Enum.Material.Grass
		fl.CanCollide = false
		fl.CanQuery = false
		fl.CanTouch = false
		fl.CastShadow = false
		fl.Parent = m

		local stamen = makeFruitBall(m, "MossbudTellCore", 0.42 * s, CFrame.new(centerPos.X, crownTopY + 0.02, centerPos.Z), MOSS_FLOWER_CORE)
		stamen.Material = Enum.Material.Grass
		tellFlower = fl
	end

	-- Invisible centered prompt anchor so ProximityPrompt sits cleanly in the middle of the bush!
	local anchor = Instance.new("Part")
	anchor.Name = "BushAnchor"
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(centerPos.X, pos.Y + 1.5 * s, centerPos.Z)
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
