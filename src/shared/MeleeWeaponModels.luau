--!strict
-- Shared procedural R6 melee weapon builder for OldSword, CopperSword, IronSword, OldGreatsword,
-- WoodenDagger, OldPickaxe, and Handwraps.
-- All 4 swords follow the iconic Pilgrammed faceted low-poly sword silhouette:
--   - True 4-facet diamond cross-section blade with crisp central ridge & needle-sharp pointed tip
--   - Thick faceted dark angled crossguard aligned to the blade plane (±Y)
--   - Octagonal dark brown wood grip (-Z forward)
--   - Chunky dark faceted octagonal pommel at butt (+Z)
--   - Exact BladeBase -> BladeTip SwordTrail spanning guard root to razor tip
-- Used identically by Player Combat, Thief/Brute AI, and The Bandit King Boss (at 1.35x scale!).

export type BuiltMeleeModel = {
	handle: Part,
	blade: Part,
	trail: Trail,
}

type FacetedSwordSpec = {
	prefix: string,
	bodyLen: number,
	tipLen: number,
	bladeWidth: number,
	bladeThick: number,
	guardSpan: number,
	guardThick: number,
	guardDepth: number,
	gripLen: number,
	gripThick: number,
	pommelWidth: number,
	pommelThick: number,
	pommelLen: number,
	bladeMat: Enum.Material,
	bladeColA: Color3, -- bright facet bevel (catches key light like Pilgrammed Iron Sword!)
	bladeColB: Color3, -- shaded facet bevel (crisp two-tone central ridge contrast)
	bladeReflectance: number,
	guardMat: Enum.Material,
	guardCol: Color3,
	guardAccentCol: Color3,
	gripCol: Color3,
	rustCol: Color3?, -- optional weathered rust patches on OldSword / OldGreatsword
	trailCol0: Color3,
	trailCol1: Color3,
	trailLifetime: number,
}

local MeleeWeaponModels = {}

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function makeWedge(name: string, size: Vector3, color: Color3, material: Enum.Material): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.Color = color
	w.Material = material
	w.Anchored = false
	w.CanCollide = false
	w.CanQuery = false
	w.CanTouch = false
	w.Massless = true
	w.CastShadow = true
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	return w
end

local function weldTo(p0: BasePart, p1: BasePart, offset: CFrame)
	p1.CFrame = p0.CFrame * offset
	p1.Anchored = false
	p1.CanCollide = false
	p1.CanQuery = false
	p1.CanTouch = false
	p1.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = p0
	w.Part1 = p1
	w.Parent = p1
end

local function attachTrail(blade: Part, baseZ: number, tipZ: number, col0: Color3, col1: Color3, lifetime: number): Trail
	local baseAtt = Instance.new("Attachment")
	baseAtt.Name = "BladeBase"
	baseAtt.Position = Vector3.new(0, 0, baseZ)
	baseAtt.Parent = blade

	local tipAtt = Instance.new("Attachment")
	tipAtt.Name = "BladeTip"
	tipAtt.Position = Vector3.new(0, 0, tipZ)
	tipAtt.Parent = blade

	local trail = Instance.new("Trail")
	trail.Name = "SwordTrail"
	trail.Attachment0 = baseAtt
	trail.Attachment1 = tipAtt
	trail.Enabled = false
	trail.FaceCamera = false
	trail.Lifetime = lifetime
	trail.MinLength = 0.03
	trail.MaxLength = 0
	trail.LightEmission = 0.45
	trail.LightInfluence = 0.2
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, col0),
		ColorSequenceKeypoint.new(1, col1),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.55, 0.48),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.94),
		NumberSequenceKeypoint.new(0.7, 0.78),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	trail.Parent = blade
	return trail
end

local function buildWoodenDagger(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	local gripCol = Color3.fromRGB(92, 62, 38)
	local wrapCol = Color3.fromRGB(196, 174, 134)
	local woodMain = Color3.fromRGB(168, 118, 66)
	local woodEdge = Color3.fromRGB(198, 148, 88)
	local woodDark = Color3.fromRGB(118, 78, 42)

	local handle = makePart("Handle", Vector3.new(0.20, 0.20, 0.72), gripCol, Enum.Material.Leather)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local pommel = makePart("DaggerPommel", Vector3.new(0.24, 0.24, 0.16), woodDark, Enum.Material.Wood)
	pommel.Parent = container
	weldTo(handle, pommel, CFrame.new(0, 0, 0.40))

	local wrap = makePart("DaggerWrap", Vector3.new(0.23, 0.23, 0.22), wrapCol, Enum.Material.Fabric)
	wrap.Parent = container
	weldTo(handle, wrap, CFrame.new(0, 0, -0.05))

	local guard = makePart("DaggerGuard", Vector3.new(0.58, 0.20, 0.16), woodDark, Enum.Material.Wood)
	guard.Parent = container
	weldTo(handle, guard, CFrame.new(0, 0, -0.40))

	-- Compact carved wooden dagger blade (~1.65 studs past guard)
	local blade = makePart("SwordBlade", Vector3.new(0.11, 0.30, 1.54), woodMain, Enum.Material.Wood)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -1.24))

	local ridge = makePart("DaggerRidge", Vector3.new(0.14, 0.10, 1.38), woodDark, Enum.Material.Wood)
	ridge.Parent = container
	weldTo(blade, ridge, CFrame.new(0, 0, 0.04))

	local edge = makePart("DaggerEdge", Vector3.new(0.08, 0.34, 1.44), woodEdge, Enum.Material.Wood)
	edge.Parent = container
	weldTo(blade, edge, CFrame.new(0, 0, 0.02))

	local tip = makePart("DaggerTip", Vector3.new(0.09, 0.18, 0.34), woodEdge, Enum.Material.Wood)
	tip.Parent = container
	weldTo(blade, tip, CFrame.new(0, 0, -0.88))

	local trail = attachTrail(
		blade,
		0.72,
		-1.08,
		Color3.fromRGB(255, 246, 224),
		Color3.fromRGB(224, 198, 152),
		0.13
	)
	return { handle = handle, blade = blade, trail = trail }
end

-- Unified Pilgrammed Low-Poly Faceted Sword Builder:
--   - Exact -Z forward blade axis, ±Y broad cutting-edge & crossguard span, ±X blade thickness
--   - True 4-WedgePart diamond cross-section main blade + 4-WedgePart needle-sharp faceted tip
--   - Chunky faceted dark angled crossguard & octagonal pommel + dark brown wood octagonal grip
--   - Invisible SwordBlade bounding anchor carries exact BladeBase -> BladeTip SwordTrail
local function buildFacetedSword(
	spec: FacetedSwordSpec,
	container: Instance,
	baseCFrame: CFrame?,
	scaleOpt: number?
): BuiltMeleeModel
	local s = scaleOpt or 1.0
	local bodyLen = spec.bodyLen * s
	local tipLen = spec.tipLen * s
	local bladeW = spec.bladeWidth * s
	local bladeT = spec.bladeThick * s
	local halfW = bladeW * 0.5
	local halfT = bladeT * 0.5
	local guardSpan = spec.guardSpan * s
	local guardT = spec.guardThick * s
	local guardD = spec.guardDepth * s
	local gripLen = spec.gripLen * s
	local gripT = spec.gripThick * s
	local pomW = spec.pommelWidth * s
	local pomT = spec.pommelThick * s
	local pomL = spec.pommelLen * s

	-- 1. Octagonal Dark Brown Wood Grip ("Handle" — always positioned BEFORE any WeldConstraints!)
	local handle = makePart("Handle", Vector3.new(gripT, gripT, gripLen), spec.gripCol, Enum.Material.Wood)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local gripOct = makePart(spec.prefix .. "GripOct", Vector3.new(gripT * 0.98, gripT * 0.98, gripLen * 0.98), spec.gripCol, Enum.Material.Wood)
	gripOct.Parent = container
	weldTo(handle, gripOct, CFrame.Angles(0, 0, math.rad(45)))

	-- 2. Chunky Dark Faceted Octagonal Pommel (+Z butt of grip)
	local pomZ = gripLen * 0.5 + pomL * 0.46
	local pomA = makePart(spec.prefix .. "PommelA", Vector3.new(pomT, pomW, pomL), spec.guardCol, spec.guardMat)
	pomA.Parent = container
	weldTo(handle, pomA, CFrame.new(0, 0, pomZ))

	local pomB = makePart(spec.prefix .. "PommelB", Vector3.new(pomT * 0.96, pomW * 0.96, pomL * 0.96), spec.guardAccentCol, spec.guardMat)
	pomB.Parent = container
	weldTo(handle, pomB, CFrame.new(0, 0, pomZ) * CFrame.Angles(0, 0, math.rad(45)))

	local pomCap = makePart(spec.prefix .. "PommelCap", Vector3.new(pomT * 0.72, pomW * 0.72, pomL * 0.24), spec.guardCol, spec.guardMat)
	pomCap.Parent = container
	weldTo(handle, pomCap, CFrame.new(0, 0, pomZ + pomL * 0.52) * CFrame.Angles(0, 0, math.rad(45)))

	-- 3. Chunky Thick Dark Angled Crossguard aligned strictly to the BLADE PLANE (±Y)!
	local guardZ = -(gripLen * 0.5 + guardD * 0.46)
	local guardCoreLen = guardSpan * 0.72
	local guardTipH = guardSpan * 0.16

	local guardCore = makePart(spec.prefix .. "GuardCore", Vector3.new(guardT, guardCoreLen, guardD), spec.guardCol, spec.guardMat)
	guardCore.Parent = container
	weldTo(handle, guardCore, CFrame.new(0, 0, guardZ))

	-- Chunky octagonal center boss & angled chamfered outer quillon tips (matches Pilgrammed Iron Sword!)
	local guardCenter = makePart(spec.prefix .. "GuardCenter", Vector3.new(guardT * 1.08, bladeW * 1.12, guardD * 1.08), spec.guardAccentCol, spec.guardMat)
	guardCenter.Parent = container
	weldTo(handle, guardCenter, CFrame.new(0, 0, guardZ))

	for _, ySign in { 1, -1 } do
		local tag = if ySign > 0 then "Top" else "Bot"
		local endY = ySign * (guardCoreLen * 0.5 + guardTipH * 0.44)
		-- Tapered octagonal outer quillon cap (clean angled corners, zero detached pieces)
		local endBlock = makePart(
			spec.prefix .. "GuardEnd" .. tag,
			Vector3.new(guardT * 0.88, guardTipH, guardD * 0.82),
			spec.guardCol,
			spec.guardMat
		)
		endBlock.Parent = container
		weldTo(handle, endBlock, CFrame.new(0, endY, guardZ))

		local tipCap = makePart(
			spec.prefix .. "GuardTip" .. tag,
			Vector3.new(guardT * 0.74, guardTipH * 0.55, guardD * 0.62),
			spec.guardAccentCol,
			spec.guardMat
		)
		tipCap.Parent = container
		weldTo(handle, tipCap, CFrame.new(0, endY + ySign * (guardTipH * 0.55), guardZ))
	end

	-- 4. Invisible SwordBlade Anchor spanning full guard-root -> needle-tip (holds Trail & Glint VFX cleanly!)
	local bladeStartZ = guardZ - guardD * 0.48
	local bodyEndZ = bladeStartZ - bodyLen
	local tipApexZ = bodyEndZ - tipLen
	local totalBladeLen = bodyLen + tipLen
	local bladeMidZ = (bladeStartZ + tipApexZ) * 0.5

	local blade = makePart("SwordBlade", Vector3.new(bladeT, bladeW, totalBladeLen), spec.bladeColA, spec.bladeMat)
	blade.Transparency = 1
	blade.CastShadow = false
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, bladeMidZ))

	-- 5. True 4-Facet Diamond Cross-Section Blade Body (crisp central ridge splitting light like the photo!)
	--    Local WedgePart right-angle sits at (-Y, +Z), hypotenuse faces (+Y, -Z):
	--      (+X,+Y): R = Ry(-90)          -> local X->+Z, Y->+Y, -Z->+X
	--      (-X,+Y): R = Ry(+90)          -> local X->-Z, Y->+Y, -Z->-X
	--      (+X,-Y): R = Rz(180)*Ry(+90)  -> local X->-Z, Y->-Y, -Z->+X
	--      (-X,-Y): R = Rz(180)*Ry(-90)  -> local X->+Z, Y->-Y, -Z->-X
	local bodyMidRelZ = ((bladeStartZ + bodyEndZ) * 0.5) - bladeMidZ
	local bodyQuads: { { name: string, pos: Vector3, rot: CFrame, col: Color3 } } = {
		{ name = "FacetRU", pos = Vector3.new(halfT * 0.5, halfW * 0.5, bodyMidRelZ), rot = CFrame.Angles(0, math.rad(-90), 0), col = spec.bladeColA },
		{ name = "FacetLU", pos = Vector3.new(-halfT * 0.5, halfW * 0.5, bodyMidRelZ), rot = CFrame.Angles(0, math.rad(90), 0), col = spec.bladeColA },
		{ name = "FacetRL", pos = Vector3.new(halfT * 0.5, -halfW * 0.5, bodyMidRelZ), rot = CFrame.Angles(0, 0, math.rad(180)) * CFrame.Angles(0, math.rad(90), 0), col = spec.bladeColB },
		{ name = "FacetLL", pos = Vector3.new(-halfT * 0.5, -halfW * 0.5, bodyMidRelZ), rot = CFrame.Angles(0, 0, math.rad(180)) * CFrame.Angles(0, math.rad(-90), 0), col = spec.bladeColB },
	}
	for _, q in bodyQuads do
		local fw = makeWedge(spec.prefix .. q.name, Vector3.new(bodyLen, halfW, halfT), q.col, spec.bladeMat)
		fw.Reflectance = spec.bladeReflectance
		fw.Parent = container
		weldTo(blade, fw, CFrame.new(q.pos) * q.rot)
	end

	-- 6. Razor-Sharp Needle-Pointed Faceted Tip (ZERO blunt square cap — tapers cleanly to Y = 0 needle apex!)
	--    Outer cutting-edge wedges span full ±halfW to needle apex; inner spine wedges preserve the 3D diamond ridge!
	local tipMidRelZ = ((bodyEndZ + tipApexZ) * 0.5) - bladeMidZ
	local tipUpper = makeWedge(spec.prefix .. "TipUpper", Vector3.new(bladeT * 0.42, halfW, tipLen), spec.bladeColA, spec.bladeMat)
	tipUpper.Reflectance = spec.bladeReflectance
	tipUpper.Parent = container
	weldTo(blade, tipUpper, CFrame.new(0, halfW * 0.5, tipMidRelZ))

	local tipLower = makeWedge(spec.prefix .. "TipLower", Vector3.new(bladeT * 0.42, halfW, tipLen), spec.bladeColB, spec.bladeMat)
	tipLower.Reflectance = spec.bladeReflectance
	tipLower.Parent = container
	weldTo(blade, tipLower, CFrame.new(0, -halfW * 0.5, tipMidRelZ) * CFrame.Angles(0, 0, math.rad(180)))

	local spineTipLen = tipLen * 0.90
	local spineTipMidRelZ = (bodyEndZ - spineTipLen * 0.5) - bladeMidZ
	local tipSpineU = makeWedge(spec.prefix .. "TipSpineU", Vector3.new(bladeT * 0.84, halfW * 0.48, spineTipLen), spec.bladeColA, spec.bladeMat)
	tipSpineU.Reflectance = spec.bladeReflectance
	tipSpineU.Parent = container
	weldTo(blade, tipSpineU, CFrame.new(0, halfW * 0.24, spineTipMidRelZ))

	local tipSpineL = makeWedge(spec.prefix .. "TipSpineL", Vector3.new(bladeT * 0.84, halfW * 0.48, spineTipLen), spec.bladeColB, spec.bladeMat)
	tipSpineL.Reflectance = spec.bladeReflectance
	tipSpineL.Parent = container
	weldTo(blade, tipSpineL, CFrame.new(0, -halfW * 0.24, spineTipMidRelZ) * CFrame.Angles(0, 0, math.rad(180)))

	-- 7. Optional subtle weathered rust accent bevels for OldSword & OldGreatsword (flush with facet silhouette!)
	if spec.rustCol then
		local rustSpecs = {
			{ zFrac = 0.24, lenFrac = 0.22, ySign = 1 },
			{ zFrac = -0.18, lenFrac = 0.20, ySign = -1 },
		}
		for idx, rs in rustSpecs do
			local rLen = bodyLen * rs.lenFrac
			local rZ = bodyMidRelZ + bodyLen * rs.zFrac
			local rPosY = rs.ySign * (halfW * 0.42)
			for _, xSign in { 1, -1 } do
				local rp = makeWedge(
					spec.prefix .. "Rust" .. tostring(idx) .. (if xSign > 0 then "R" else "L"),
					Vector3.new(rLen, halfW * 0.84, halfT * 0.88),
					spec.rustCol,
					Enum.Material.CorrodedMetal
				)
				rp.Parent = container
				local rot: CFrame
				if rs.ySign > 0 then
					rot = CFrame.Angles(0, math.rad(if xSign > 0 then -90 else 90), 0)
				else
					rot = CFrame.Angles(0, 0, math.rad(180)) * CFrame.Angles(0, math.rad(if xSign > 0 then 90 else -90), 0)
				end
				weldTo(blade, rp, CFrame.new(xSign * (halfT * 0.48), rPosY, rZ) * rot)
			end
		end
	end

	-- 8. Exact Trail from Crossguard Root -> Needle Tip Apex!
	local trail = attachTrail(
		blade,
		totalBladeLen * 0.5,
		-totalBladeLen * 0.5,
		spec.trailCol0,
		spec.trailCol1,
		spec.trailLifetime
	)
	return { handle = handle, blade = blade, trail = trail }
end

local SWORD_SPECS: { [string]: FacetedSwordSpec } = {
	-- 1. Iron Sword: Exact Pilgrammed Reference (wide faceted light-grey brushed steel blade, thick dark angled guard & pommel, dark brown wood grip)
	IronSword = {
		prefix = "Iron",
		bodyLen = 2.46,
		tipLen = 0.88,
		bladeWidth = 0.70,
		bladeThick = 0.24,
		guardSpan = 1.62,
		guardThick = 0.40,
		guardDepth = 0.42,
		gripLen = 0.90,
		gripThick = 0.26,
		pommelWidth = 0.54,
		pommelThick = 0.48,
		pommelLen = 0.42,
		bladeMat = Enum.Material.Slate,
		bladeColA = Color3.fromRGB(168, 170, 174),
		bladeColB = Color3.fromRGB(124, 126, 132),
		bladeReflectance = 0,
		guardMat = Enum.Material.Slate,
		guardCol = Color3.fromRGB(46, 46, 50),
		guardAccentCol = Color3.fromRGB(58, 58, 64),
		gripCol = Color3.fromRGB(68, 42, 26),
		rustCol = nil,
		trailCol0 = Color3.fromRGB(244, 248, 255),
		trailCol1 = Color3.fromRGB(162, 204, 244),
		trailLifetime = 0.17,
	},
	-- 2. Old Sword: Slightly slimmer & weathered/rusted version of the exact same silhouette
	OldSword = {
		prefix = "Old",
		bodyLen = 2.28,
		tipLen = 0.78,
		bladeWidth = 0.58,
		bladeThick = 0.20,
		guardSpan = 1.38,
		guardThick = 0.34,
		guardDepth = 0.36,
		gripLen = 0.84,
		gripThick = 0.23,
		pommelWidth = 0.46,
		pommelThick = 0.42,
		pommelLen = 0.36,
		bladeMat = Enum.Material.CorrodedMetal,
		bladeColA = Color3.fromRGB(128, 128, 130),
		bladeColB = Color3.fromRGB(98, 98, 102),
		bladeReflectance = 0,
		guardMat = Enum.Material.CorrodedMetal,
		guardCol = Color3.fromRGB(56, 50, 48),
		guardAccentCol = Color3.fromRGB(68, 60, 56),
		gripCol = Color3.fromRGB(88, 66, 48),
		rustCol = Color3.fromRGB(136, 74, 42),
		trailCol0 = Color3.fromRGB(250, 250, 248),
		trailCol1 = Color3.fromRGB(198, 204, 214),
		trailLifetime = 0.17,
	},
	-- 3. Copper Sword: Same bold faceted silhouette in warm forged copper + dark bronze guard/pommel
	CopperSword = {
		prefix = "Copper",
		bodyLen = 2.52,
		tipLen = 0.90,
		bladeWidth = 0.72,
		bladeThick = 0.25,
		guardSpan = 1.66,
		guardThick = 0.41,
		guardDepth = 0.43,
		gripLen = 0.92,
		gripThick = 0.26,
		pommelWidth = 0.56,
		pommelThick = 0.50,
		pommelLen = 0.42,
		bladeMat = Enum.Material.Slate,
		bladeColA = Color3.fromRGB(224, 126, 62),
		bladeColB = Color3.fromRGB(176, 86, 38),
		bladeReflectance = 0,
		guardMat = Enum.Material.Slate,
		guardCol = Color3.fromRGB(82, 52, 34),
		guardAccentCol = Color3.fromRGB(102, 66, 44),
		gripCol = Color3.fromRGB(64, 40, 24),
		rustCol = nil,
		trailCol0 = Color3.fromRGB(255, 224, 174),
		trailCol1 = Color3.fromRGB(236, 128, 62),
		trailLifetime = 0.19,
	},
	-- 4. Old Greatsword: Longer, wider, imposing dark weathered/rusted heavy greatsword (Player 1.0x & Boss 1.35x!)
	OldGreatsword = {
		prefix = "OldGS",
		bodyLen = 3.82,
		tipLen = 1.28,
		bladeWidth = 1.04,
		bladeThick = 0.32,
		guardSpan = 2.34,
		guardThick = 0.50,
		guardDepth = 0.52,
		gripLen = 1.48,
		gripThick = 0.30,
		pommelWidth = 0.72,
		pommelThick = 0.64,
		pommelLen = 0.54,
		bladeMat = Enum.Material.CorrodedMetal,
		bladeColA = Color3.fromRGB(112, 114, 120),
		bladeColB = Color3.fromRGB(78, 82, 88),
		bladeReflectance = 0,
		guardMat = Enum.Material.CorrodedMetal,
		guardCol = Color3.fromRGB(40, 40, 46),
		guardAccentCol = Color3.fromRGB(52, 52, 58),
		gripCol = Color3.fromRGB(56, 34, 22),
		rustCol = Color3.fromRGB(118, 64, 38),
		trailCol0 = Color3.fromRGB(255, 226, 174),
		trailCol1 = Color3.fromRGB(192, 126, 70),
		trailLifetime = 0.22,
	},
}

local function buildCopperSword(container: Instance, baseCFrame: CFrame?, scaleOpt: number?): BuiltMeleeModel
	return buildFacetedSword(SWORD_SPECS.CopperSword, container, baseCFrame, scaleOpt)
end

local function buildOldPickaxe(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	local woodShaft = Color3.fromRGB(122, 86, 52)
	local woodGrip = Color3.fromRGB(84, 56, 34)
	local ironHead = Color3.fromRGB(132, 138, 146)
	local ironTip = Color3.fromRGB(168, 174, 182)
	local ironRust = Color3.fromRGB(98, 92, 86)

	local handle = makePart("Handle", Vector3.new(0.24, 0.24, 1.05), woodGrip, Enum.Material.Wood)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local shaft = makePart("PickShaft", Vector3.new(0.22, 0.22, 2.25), woodShaft, Enum.Material.Wood)
	shaft.Parent = container
	weldTo(handle, shaft, CFrame.new(0, 0, -1.55))

	local collar = makePart("PickCollar", Vector3.new(0.36, 0.36, 0.36), ironRust, Enum.Material.Metal)
	collar.Parent = container
	weldTo(handle, collar, CFrame.new(0, 0, -2.55))

	-- Classic Pilgrammed curved iron pickaxe head (SwordBlade anchor for trail/hit VFX)
	local blade = makePart("SwordBlade", Vector3.new(0.20, 1.65, 0.32), ironHead, Enum.Material.Metal)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -2.62))

	local topSpike = makePart("PickSpikeTop", Vector3.new(0.16, 0.85, 0.22), ironTip, Enum.Material.Metal)
	topSpike.Parent = container
	weldTo(blade, topSpike, CFrame.new(0, 1.08, 0.16) * CFrame.Angles(math.rad(-22), 0, 0))

	local botSpike = makePart("PickSpikeBot", Vector3.new(0.16, 0.72, 0.24), ironTip, Enum.Material.Metal)
	botSpike.Parent = container
	weldTo(blade, botSpike, CFrame.new(0, -0.98, 0.14) * CFrame.Angles(math.rad(20), 0, 0))

	local trail = attachTrail(
		blade,
		0.45,
		-0.95,
		Color3.fromRGB(224, 224, 220),
		Color3.fromRGB(162, 158, 150),
		0.14
	)
	return { handle = handle, blade = blade, trail = trail }
end

local function buildIronSword(container: Instance, baseCFrame: CFrame?, scaleOpt: number?): BuiltMeleeModel
	return buildFacetedSword(SWORD_SPECS.IronSword, container, baseCFrame, scaleOpt)
end

local function buildHandwraps(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	local clothMain = Color3.fromRGB(236, 226, 204)
	local clothBand = Color3.fromRGB(198, 184, 156)
	local clothTie = Color3.fromRGB(168, 66, 62)

	-- Compact cloth fist wrap centered around right hand (placeholder ready for custom model later)
	local handle = makePart("Handle", Vector3.new(1.06, 0.42, 1.06), clothMain, Enum.Material.Fabric)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local blade = makePart("SwordBlade", Vector3.new(1.10, 0.24, 1.10), clothBand, Enum.Material.Fabric)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0.22, 0))

	local accent = makePart("WrapTie", Vector3.new(1.12, 0.14, 1.12), clothTie, Enum.Material.Fabric)
	accent.Parent = container
	weldTo(handle, accent, CFrame.new(0, 0.42, 0))

	local trail = attachTrail(
		blade,
		0.35,
		-0.55,
		Color3.fromRGB(255, 248, 232),
		Color3.fromRGB(224, 212, 188),
		0.11
	)
	return { handle = handle, blade = blade, trail = trail }
end

local function buildIronArmRelic(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	-- Hidden compact fist anchor (the bolted prosthetic Right Arm 116825315775313 is welded directly to Right Arm in CombatService!)
	local handle = makePart("Handle", Vector3.new(0.42, 0.42, 0.42), Color3.fromRGB(74, 78, 86), Enum.Material.Metal)
	handle.Transparency = 1
	handle.CastShadow = false
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local blade = makePart("SwordBlade", Vector3.new(0.55, 0.55, 0.55), Color3.fromRGB(74, 78, 86), Enum.Material.Metal)
	blade.Transparency = 1
	blade.CastShadow = false
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -0.35))

	local trail = attachTrail(
		blade,
		0.32,
		-0.48,
		Color3.fromRGB(255, 224, 152),
		Color3.fromRGB(204, 138, 66),
		0.14
	)
	return { handle = handle, blade = blade, trail = trail }
end

local function buildOldSword(container: Instance, baseCFrame: CFrame?, scaleOpt: number?): BuiltMeleeModel
	return buildFacetedSword(SWORD_SPECS.OldSword, container, baseCFrame, scaleOpt)
end

local triangle = require(script.Parent.WeaponGeometry)
local function classic(great: boolean, container: Instance, base: CFrame?, scale: number?): BuiltMeleeModel
 local s = scale or 1
 local V,rgb = Vector3.new,Color3.fromRGB
 local mat = if great then Enum.Material.Wood else Enum.Material.CorrodedMetal
 local spec = if great then SWORD_SPECS.OldGreatsword else SWORD_SPECS.OldSword
 local grip = if great then .78 else .52
 local guard = if great then 1.44 else .901
 local length = if great then 6.27512 else 4.2
 local h = makePart("Handle",V(.185,.225,if great then 1.13 else .62)*s,rgb(72,43,29),Enum.Material.Wood)
 h.CFrame = base or CFrame.identity
 h.Parent = container
 h:SetAttribute("SwordDesign",if great then "WoodenGreatsword" else "RustedSword")
 local function pos(x:number,y:number,z:number): Vector3
  return V(x,y,grip-z)*s
 end
 local dark = if great then rgb(121,52,16) else rgb(81,53,39)
 local function block(name:string,size:Vector3,center:Vector3,angle:number)
  local p=makePart(name,size*s,dark,mat)
  p.Parent=container
  weldTo(h,p,CFrame.new(center)*CFrame.Angles(angle,0,0))
 end
 local span=if great then 1.3932 else 1.1556
 local depth=if great then .30 else .26
 block("Crossguard",V(depth,span*.5,.23),pos(0,0,guard),0)
 for _,k in {-1,1} do
  block("GuardWing",V(depth*.86,span*.27,.195),pos(0,k*span*.37,guard+.026),-k*.165)
 end
 local pom=if great then .383 else .434
 block("Pommel",V(.25,pom,.176),pos(0,0,.12),0)
 block("PommelCap",V(.204,pom*.78,.05),pos(0,0,.025),0)
 block("PommelCollar",V(.205,pom*.79,.04),pos(0,0,.214),0)
 local profile={{.182,.082,.90},{.158,.072,1.66},{.203,.087,3.49},{.136,.066,3.98},{0,0,4.20}}
 for _,face in {-1,1} do
  for _,side in {-1,1} do
   local col=if great then (if side==face then rgb(196,105,45) else rgb(147,71,26)) else (if side==face then rgb(100,82,70) else rgb(67,54,47))
   local function ring(q:{number}):(Vector3,Vector3)
    local z=if great then (if q[3]<1 then guard else 1.53912+(q[3]-1)*1.48) else q[3]
    return pos(face*q[2]*(if great then 1.16 else 1),0,z),pos(0,side*q[1]*(if great then 1.29 else 1.08),z)
   end
   for j=1,4 do
    local a,b=ring(profile[j])
    local c,d=ring(profile[j+1])
    triangle(h,container,a,b,c,col,mat,.012*s)
    if j<4 then triangle(h,container,b,d,c,col,mat,.012*s) end
   end
  end
 end
 local start=guard+.10
 local blade=makePart("SwordBlade",V(.17,.42,length-start)*s,dark,mat)
 blade.Transparency=1
 blade.CastShadow=false
 blade.Parent=container
 weldTo(h,blade,CFrame.new(pos(0,0,(start+length)/2)))
 local half=(length-start)*s/2
 local trail=attachTrail(blade,half,-half,spec.trailCol0,spec.trailCol1,spec.trailLifetime)
 return {handle=h,blade=blade,trail=trail}
end

function MeleeWeaponModels.BuildInto(
	weaponId: string,
	container: Instance,
	baseCFrame: CFrame?,
	scaleOpt: number?
): BuiltMeleeModel
	if weaponId == "OldSword" or weaponId == "OldGreatsword" then
		return classic(weaponId == "OldGreatsword", container, baseCFrame, scaleOpt)
	end
	if weaponId == "WoodenDagger" then
		return buildWoodenDagger(container, baseCFrame)
	elseif weaponId == "CopperSword" then
		return buildCopperSword(container, baseCFrame, scaleOpt)
	elseif weaponId == "OldPickaxe" then
		return buildOldPickaxe(container, baseCFrame)
	elseif weaponId == "IronSword" then
		return buildIronSword(container, baseCFrame, scaleOpt)
	elseif weaponId == "Handwraps" then
		return buildHandwraps(container, baseCFrame)
	end
	return buildOldSword(container, baseCFrame, scaleOpt)
end

return MeleeWeaponModels
