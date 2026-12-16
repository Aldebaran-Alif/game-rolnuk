--!strict
-- Shared procedural R6 melee weapon builder for OldSword, WoodenDagger, and CopperSword.
-- Every weapon exposes identical Handle Motor6D axis (-Z forward), SwordBlade, BladeTip, and SwordTrail
-- so both Player Combat and Thief AI reuse one pipeline with zero Scripts inside Tools.

local OldSwordModel = require(script.Parent.OldSwordModel)

export type BuiltMeleeModel = {
	handle: Part,
	blade: Part,
	trail: Trail,
}

local MeleeWeaponModels = {}

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function weldTo(p0: BasePart, p1: BasePart, offset: CFrame)
	p1.CFrame = p0.CFrame * offset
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

local function buildCopperSword(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	local gripCol = Color3.fromRGB(76, 46, 30)
	local copperMain = Color3.fromRGB(214, 118, 62)
	local copperBright = Color3.fromRGB(242, 156, 94)
	local bronzeDark = Color3.fromRGB(132, 74, 42)
	local patinaAccent = Color3.fromRGB(88, 158, 134)

	local handle = makePart("Handle", Vector3.new(0.24, 0.24, 0.90), gripCol, Enum.Material.Leather)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local pommel = makePart("CopperPommel", Vector3.new(0.32, 0.34, 0.24), copperMain, Enum.Material.Metal)
	pommel.Parent = container
	weldTo(handle, pommel, CFrame.new(0, 0, 0.50))

	local guard = makePart("CopperGuard", Vector3.new(1.16, 0.30, 0.26), bronzeDark, Enum.Material.Metal)
	guard.Parent = container
	weldTo(handle, guard, CFrame.new(0, 0, -0.54))

	local guardJewel = makePart("CopperPatina", Vector3.new(0.30, 0.32, 0.29), patinaAccent, Enum.Material.Metal)
	guardJewel.Parent = container
	weldTo(guard, guardJewel, CFrame.identity)

	-- Broad gleaming forged Copper blade extending along -Z (~3.55 studs past guard)
	local blade = makePart("SwordBlade", Vector3.new(0.15, 0.52, 3.38), copperMain, Enum.Material.Metal)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -2.36))

	local fuller = makePart("CopperFuller", Vector3.new(0.18, 0.16, 3.04), bronzeDark, Enum.Material.Metal)
	fuller.Parent = container
	weldTo(blade, fuller, CFrame.new(0, 0, 0.10))

	local edge = makePart("CopperEdge", Vector3.new(0.10, 0.56, 3.28), copperBright, Enum.Material.Metal)
	edge.Parent = container
	weldTo(blade, edge, CFrame.new(0, 0, 0.02))

	local tip = makePart("CopperTip", Vector3.new(0.12, 0.34, 0.50), copperBright, Enum.Material.Metal)
	tip.Parent = container
	weldTo(blade, tip, CFrame.new(0, 0, -1.86))

	local tipPt = makePart("CopperTipPoint", Vector3.new(0.10, 0.16, 0.26), copperMain, Enum.Material.Metal)
	tipPt.Parent = container
	weldTo(blade, tipPt, CFrame.new(0, 0, -2.18))

	local trail = attachTrail(
		blade,
		1.64,
		-2.30,
		Color3.fromRGB(255, 224, 174),
		Color3.fromRGB(238, 128, 64),
		0.19
	)
	return { handle = handle, blade = blade, trail = trail }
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

local function buildIronSword(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	local gripCol = Color3.fromRGB(48, 42, 46)
	local guardCol = Color3.fromRGB(118, 126, 138)
	local ironMain = Color3.fromRGB(194, 206, 220)
	local ironEdge = Color3.fromRGB(234, 242, 252)
	local ironFuller = Color3.fromRGB(122, 134, 148)

	local handle = makePart("Handle", Vector3.new(0.23, 0.23, 0.88), gripCol, Enum.Material.Leather)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local pommel = makePart("IronPommel", Vector3.new(0.32, 0.32, 0.24), guardCol, Enum.Material.Metal)
	pommel.Parent = container
	weldTo(handle, pommel, CFrame.new(0, 0, 0.48))

	local guard = makePart("IronGuard", Vector3.new(1.12, 0.26, 0.22), guardCol, Enum.Material.Metal)
	guard.Parent = container
	weldTo(handle, guard, CFrame.new(0, 0, -0.50))

	local blade = makePart("SwordBlade", Vector3.new(0.13, 0.46, 3.25), ironMain, Enum.Material.Metal)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -2.24))

	local fuller = makePart("IronFuller", Vector3.new(0.16, 0.13, 2.86), ironFuller, Enum.Material.Metal)
	fuller.Parent = container
	weldTo(blade, fuller, CFrame.new(0, 0, 0.12))

	local edge = makePart("IronEdge", Vector3.new(0.08, 0.50, 3.16), ironEdge, Enum.Material.Metal)
	edge.Parent = container
	weldTo(blade, edge, CFrame.new(0, 0, 0.02))

	local tip = makePart("IronTip", Vector3.new(0.10, 0.28, 0.48), ironEdge, Enum.Material.Metal)
	tip.Parent = container
	weldTo(blade, tip, CFrame.new(0, 0, -1.78))

	local tipPt = makePart("IronTipPoint", Vector3.new(0.08, 0.14, 0.24), ironEdge, Enum.Material.Metal)
	tipPt.Parent = container
	weldTo(blade, tipPt, CFrame.new(0, 0, -2.06))

	local trail = attachTrail(
		blade,
		1.55,
		-2.18,
		Color3.fromRGB(238, 246, 255),
		Color3.fromRGB(148, 198, 248),
		0.17
	)
	return { handle = handle, blade = blade, trail = trail }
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

local function buildOldGreatsword(container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	local gripCol = Color3.fromRGB(58, 38, 28)
	local wrapCol = Color3.fromRGB(122, 84, 56)
	local ironDark = Color3.fromRGB(64, 62, 66)
	local steelWorn = Color3.fromRGB(124, 126, 134)
	local steelEdge = Color3.fromRGB(178, 180, 188)
	local rustPatch = Color3.fromRGB(124, 72, 46)

	local handle = makePart("Handle", Vector3.new(0.28, 0.28, 1.48), gripCol, Enum.Material.Leather)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	local wrap = makePart("GSWrap", Vector3.new(0.31, 0.31, 0.56), wrapCol, Enum.Material.Fabric)
	wrap.Parent = container
	weldTo(handle, wrap, CFrame.new(0, 0, -0.10))

	local pommel = makePart("GSPommel", Vector3.new(0.46, 0.46, 0.36), ironDark, Enum.Material.CorrodedMetal)
	pommel.Parent = container
	weldTo(handle, pommel, CFrame.new(0, 0, 0.82))

	local guard = makePart("GSGuard", Vector3.new(1.88, 0.40, 0.36), ironDark, Enum.Material.CorrodedMetal)
	guard.Parent = container
	weldTo(handle, guard, CFrame.new(0, 0, -0.82))

	local guardBolt = makePart("GSGuardBolt", Vector3.new(0.56, 0.46, 0.42), rustPatch, Enum.Material.CorrodedMetal)
	guardBolt.Parent = container
	weldTo(guard, guardBolt, CFrame.identity)

	-- Massive weathered Heavy Greatsword blade (~4.8 studs past crossguard)
	local blade = makePart("SwordBlade", Vector3.new(0.22, 0.88, 4.48), steelWorn, Enum.Material.CorrodedMetal)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -3.18))

	local fuller = makePart("GSFuller", Vector3.new(0.26, 0.28, 3.86), ironDark, Enum.Material.CorrodedMetal)
	fuller.Parent = container
	weldTo(blade, fuller, CFrame.new(0, 0, 0.20))

	local rustBand = makePart("GSRust", Vector3.new(0.24, 0.82, 1.05), rustPatch, Enum.Material.CorrodedMetal)
	rustBand.Parent = container
	weldTo(blade, rustBand, CFrame.new(0, 0.02, 0.96))

	local edge = makePart("GSEdge", Vector3.new(0.14, 0.96, 4.30), steelEdge, Enum.Material.Metal)
	edge.Parent = container
	weldTo(blade, edge, CFrame.new(0, 0, -0.02))

	local tipA = makePart("GSTipA", Vector3.new(0.18, 0.56, 0.72), steelWorn, Enum.Material.CorrodedMetal)
	tipA.Parent = container
	weldTo(blade, tipA, CFrame.new(0, 0, -2.52))

	local tipB = makePart("GSTipB", Vector3.new(0.14, 0.28, 0.42), steelEdge, Enum.Material.Metal)
	tipB.Parent = container
	weldTo(blade, tipB, CFrame.new(0, 0, -2.98))

	local trail = attachTrail(
		blade,
		2.08,
		-3.15,
		Color3.fromRGB(255, 228, 178),
		Color3.fromRGB(184, 126, 74),
		0.22
	)
	return { handle = handle, blade = blade, trail = trail }
end

function MeleeWeaponModels.BuildInto(weaponId: string, container: Instance, baseCFrame: CFrame?): BuiltMeleeModel
	if weaponId == "OldGreatsword" then
		return buildOldGreatsword(container, baseCFrame)
	elseif weaponId == "WoodenDagger" then
		return buildWoodenDagger(container, baseCFrame)
	elseif weaponId == "CopperSword" then
		return buildCopperSword(container, baseCFrame)
	elseif weaponId == "OldPickaxe" then
		return buildOldPickaxe(container, baseCFrame)
	elseif weaponId == "IronSword" then
		return buildIronSword(container, baseCFrame)
	elseif weaponId == "Handwraps" then
		return buildHandwraps(container, baseCFrame)
	end
	return OldSwordModel.BuildInto(container, baseCFrame)
end

return MeleeWeaponModels
