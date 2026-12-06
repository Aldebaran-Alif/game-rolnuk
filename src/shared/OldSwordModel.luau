--!strict
-- Shared Pilgrammed "Old Sword" blocky model builder (Metal + rusted CorrodedMetal patches).
-- Used identically by CombatService (Player Slot 1 Tool) and ThiefService (Thief R6 enemies)
-- so blade length, rust blotches, Handle Motor6D axis (-Z forward), and SwordTrail always match.

local OldSwordModel = {}

local STEEL_MAIN = Color3.fromRGB(118, 124, 132)
local STEEL_DARK = Color3.fromRGB(78, 82, 90)
local STEEL_EDGE = Color3.fromRGB(146, 152, 160)
local RUST_WARM = Color3.fromRGB(168, 76, 34)
local RUST_DARK = Color3.fromRGB(116, 48, 24)
local GUARD_BRONZE = Color3.fromRGB(98, 72, 56)
local GRIP_LEATHER = Color3.fromRGB(64, 42, 28)

local function makePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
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

export type BuiltOldSword = {
	handle: Part,
	blade: Part,
	trail: Trail,
}

-- Attaches all Old Sword parts directly under `container` (Tool for player, Model for Thief)
function OldSwordModel.BuildInto(container: Instance, baseCFrame: CFrame?): BuiltOldSword
	local handle = makePart("Handle", Vector3.new(0.22, 0.22, 0.84), GRIP_LEATHER, Enum.Material.Leather)
	if baseCFrame then
		handle.CFrame = baseCFrame
	end
	handle.Parent = container

	-- Weathered iron pommel & collar
	local pommel = makePart("SwordPommel", Vector3.new(0.28, 0.30, 0.20), STEEL_DARK, Enum.Material.CorrodedMetal)
	pommel.Parent = container
	weldTo(handle, pommel, CFrame.new(0, 0, 0.45))

	local collar = makePart("SwordCollar", Vector3.new(0.26, 0.26, 0.14), RUST_DARK, Enum.Material.CorrodedMetal)
	collar.Parent = container
	weldTo(handle, collar, CFrame.new(0, 0, -0.36))

	-- Chunky Pilgrammed rusted iron-bronze crossguard
	local guard = makePart("SwordGuard", Vector3.new(0.96, 0.26, 0.22), GUARD_BRONZE, Enum.Material.CorrodedMetal)
	guard.Parent = container
	weldTo(handle, guard, CFrame.new(0, 0, -0.50))

	local guardBoss = makePart("SwordGuardBoss", Vector3.new(0.36, 0.30, 0.26), STEEL_DARK, Enum.Material.Metal)
	guardBoss.Parent = container
	weldTo(guard, guardBoss, CFrame.identity)

	local guardRust = makePart("SwordGuardRust", Vector3.new(0.24, 0.27, 0.23), RUST_WARM, Enum.Material.CorrodedMetal)
	guardRust.Parent = container
	weldTo(guard, guardRust, CFrame.new(0.32, 0, 0))

	-- Sleek corroded steel blade extending along -Z
	local blade = makePart("SwordBlade", Vector3.new(0.13, 0.42, 3.04), STEEL_MAIN, Enum.Material.CorrodedMetal)
	blade.Parent = container
	weldTo(handle, blade, CFrame.new(0, 0, -2.12))

	-- Central steel spine/fuller + slightly brighter worn edge band
	local spine = makePart("SwordSpine", Vector3.new(0.17, 0.14, 2.74), STEEL_DARK, Enum.Material.Metal)
	spine.Parent = container
	weldTo(blade, spine, CFrame.new(0, 0, 0.08))

	local edgeFront = makePart("SwordEdge", Vector3.new(0.09, 0.46, 2.94), STEEL_EDGE, Enum.Material.Metal)
	edgeFront.Parent = container
	weldTo(blade, edgeFront, CFrame.new(0, 0, 0.02))

	-- Tapered Old Sword tip
	local tip = makePart("SwordTip", Vector3.new(0.11, 0.28, 0.46), STEEL_MAIN, Enum.Material.CorrodedMetal)
	tip.Parent = container
	weldTo(blade, tip, CFrame.new(0, 0, -1.68))

	local tipPoint = makePart("SwordTipPoint", Vector3.new(0.09, 0.14, 0.24), RUST_DARK, Enum.Material.CorrodedMetal)
	tipPoint.Parent = container
	weldTo(blade, tipPoint, CFrame.new(0, 0, -1.96))

	-- Irregular Pilgrammed orange-brown rust blotches across both faces of the steel blade
	local rustBlotches: { { size: Vector3, offset: CFrame, col: Color3 } } = {
		{ size = Vector3.new(0.15, 0.28, 0.56), offset = CFrame.new(0, 0.08, 0.92), col = RUST_WARM },
		{ size = Vector3.new(0.14, 0.22, 0.42), offset = CFrame.new(0, -0.10, 0.36), col = RUST_DARK },
		{ size = Vector3.new(0.15, 0.30, 0.64), offset = CFrame.new(0, 0.06, -0.26), col = RUST_WARM },
		{ size = Vector3.new(0.14, 0.20, 0.48), offset = CFrame.new(0, -0.09, -0.88), col = RUST_WARM },
		{ size = Vector3.new(0.13, 0.24, 0.34), offset = CFrame.new(0, 0.05, -1.36), col = RUST_DARK },
	}
	for i, patch in rustBlotches do
		local rp = makePart("BladeRust" .. tostring(i), patch.size, patch.col, Enum.Material.CorrodedMetal)
		rp.Parent = container
		weldTo(blade, rp, patch.offset)
	end

	-- Trail attachments spanning full blade length
	local baseAtt = Instance.new("Attachment")
	baseAtt.Name = "BladeBase"
	baseAtt.Position = Vector3.new(0, 0, 1.46)
	baseAtt.Parent = blade

	local tipAtt = Instance.new("Attachment")
	tipAtt.Name = "BladeTip"
	tipAtt.Position = Vector3.new(0, 0, -2.06)
	tipAtt.Parent = blade

	-- Crisp Pilgrammed translucent white blade ribbon driven by TrailOn/TrailOff markers
	local trail = Instance.new("Trail")
	trail.Name = "SwordTrail"
	trail.Attachment0 = baseAtt
	trail.Attachment1 = tipAtt
	trail.Enabled = false
	trail.FaceCamera = false
	trail.Lifetime = 0.17
	trail.MinLength = 0.03
	trail.MaxLength = 0
	trail.LightEmission = 0.45
	trail.LightInfluence = 0.2
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 253, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 224, 238)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.55, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.96),
		NumberSequenceKeypoint.new(0.7, 0.80),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	trail.Parent = blade

	return {
		handle = handle,
		blade = blade,
		trail = trail,
	}
end

return OldSwordModel
