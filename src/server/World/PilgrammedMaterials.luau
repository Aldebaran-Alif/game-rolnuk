--!strict
-- Shared Authentic Pilgrammed Biome Palettes, Materials & Blocky Geometry Primitives.
-- Calibrated directly from Pilgrammed location reference screenshots (BigBay, Bay1-5, Dojo's Approach,
-- Vermeil, Prairie, Forest, Desert, DeadMansGrotto). Albedos stay above ~0.08 luminance so Roblox
-- Slate / Sand / Grass / WoodPlanks textures stay crisp even on mobile quality 1-3 (no shadows).

local PilgrammedMaterials = {}

local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Merriweather).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

-- Calibrated Pilgrammed Big Bay & Dojo's Approach Palette
PilgrammedMaterials.BigBay = {
	SandMain = Color3.fromRGB(174, 172, 134), -- Pale olive-beige beach sand (BigBay.png / Bay4.png)
	SandShore = Color3.fromRGB(162, 160, 124), -- Slightly deeper damp shoreline sand step
	SandStep = Color3.fromRGB(182, 180, 142), -- Subtle flat tonal step patches on beach
	CliffSlate = Color3.fromRGB(98, 104, 110), -- Cool matte Slate cliffs (Bay1-4.png)
	CliffDark = Color3.fromRGB(78, 84, 90), -- Deep shadowed Slate cliffs & inner ledges
	CliffLight = Color3.fromRGB(116, 122, 128), -- Sun-caught Slate spire & distant sea monument
	TurfDark = Color3.fromRGB(62, 96, 52), -- Thin dark-olive cliff-cap grass (Bay2-3.png)
	TurfMid = Color3.fromRGB(72, 108, 58), -- Slightly brighter grassy ledge variation
	WoodCharred = Color3.fromRGB(68, 54, 44), -- Signature dark espresso WoodPlanks with readable plank grain (Bay4-5.png)
	WoodDeep = Color3.fromRGB(52, 42, 34), -- Darker structural posts, masts, ladders, roof trim
	WoodDeck = Color3.fromRGB(84, 70, 58), -- Open pirate ship deck planks (readable against hull)
	PalmTrunk = Color3.fromRGB(50, 38, 28), -- Stepped straight dark palm trunk (BigBay.png)
	PalmFrond = Color3.fromRGB(64, 98, 44), -- Thick boxy dark-olive palm fronds
	Coconut = Color3.fromRGB(92, 62, 38), -- Hanging coconuts under palm crown
	CannonIron = Color3.fromRGB(44, 46, 52), -- Cast iron cannons & lodged cannonballs
	ScorchAsh = Color3.fromRGB(56, 46, 36), -- Crater blast scorch patches around cannonballs
	WaterCobalt = Color3.fromRGB(16, 126, 198), -- Crisp vibrant blue ocean (Bay4-5.png)
	PortalOrange = Color3.fromRGB(255, 118, 28), -- Northern headland Volcano portal glow
	DojoSlate = Color3.fromRGB(88, 102, 108), -- Interior Slate hall walls & pillars (Dojo's Approach.png)
	DojoFloor = Color3.fromRGB(72, 84, 90), -- Interior Slate floor tiles
	DojoDarkTrim = Color3.fromRGB(26, 32, 36), -- Dais, banners, beams & Kai Legion sigil
	DojoLightTeal = Color3.fromRGB(118, 198, 212), -- Soft overhead teal hall glow
}

-- Calibrated Pilgrammed Forest & Bjorn Cave Palette (Forest.png, Forest1-4.png, BjornCave.png, Simon's Cabin.png)
PilgrammedMaterials.Forest = {
	GrassLow = Color3.fromRGB(54, 102, 54), -- Deep Pilgrammed pine-meadow grass (Forest.png)
	GrassMid = Color3.fromRGB(62, 114, 58), -- Sunlit upper woodland shelf grass
	GrassDark = Color3.fromRGB(44, 88, 48), -- Shaded deep-canopy floor grass
	CliffSlate = Color3.fromRGB(82, 92, 96), -- Cool matte Slate forest cliffs (Forest.png & Forest4.png)
	CliffDark = Color3.fromRGB(64, 74, 80), -- Deep canyon walls & towering perimeter mega-cliffs
	CliffDistant = Color3.fromRGB(92, 106, 110), -- Horizon mountain cliff silhouettes fading into fog
	RuinStone = Color3.fromRGB(96, 102, 104), -- Fallen ancient temple pillars (Forest.png)
	RuinCracked = Color3.fromRGB(74, 62, 56), -- Dark mossy cracked stone ledges (Forest1.png)
	TrailDirt = Color3.fromRGB(114, 92, 68), -- Packed woodland earth trail
	BarkDark = Color3.fromRGB(56, 42, 32), -- Giant tree trunks & forked branches (Forest.png)
	CanopyA = Color3.fromRGB(54, 104, 62), -- Chunky blocky cube canopy main pine-green
	CanopyB = Color3.fromRGB(44, 90, 54), -- Deeper shadowed pine canopy
	CanopyC = Color3.fromRGB(66, 118, 68), -- Sunlit upper canopy tier
	CabinWood = Color3.fromRGB(72, 54, 42), -- Theodore's dark WoodPlanks cabin (Forest2.png)
	CabinDark = Color3.fromRGB(50, 38, 30), -- Cabin trim, roof, table & beams
	ShoreSand = Color3.fromRGB(186, 174, 132), -- Forest coastline sand (Forest3.png)
	BjornSlate = Color3.fromRGB(52, 82, 96), -- Moody Bjorn Cave rock walls (BjornCave.png)
	BjornSlime = Color3.fromRGB(42, 128, 208), -- Glowing blue slime stalactite drips (BjornCave.png)
}

function PilgrammedMaterials.MakePart(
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
	local collide = if canCollide ~= nil then canCollide else true
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = collide
	p.CastShadow = if castShadow ~= nil then castShadow else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function PilgrammedMaterials.MakeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean?,
	castShadow: boolean?
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size
	w.CFrame = cf
	w.Color = col
	w.Material = mat
	local collide = if canCollide ~= nil then canCollide else true
	w.CanCollide = collide
	w.CanTouch = false
	w.CanQuery = collide
	w.CastShadow = if castShadow ~= nil then castShadow else true
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

-- Authentic Pilgrammed stepped Slate cliff block with thin overhanging dark grass cap (Bay2.png & Bay3.png)
function PilgrammedMaterials.BuildCliffBlock(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yBase: number,
	yTop: number,
	topCol: Color3?,
	cliffCol: Color3?,
	withGrassCap: boolean?
): Part
	local w = math.abs(x2 - x1)
	local d = math.abs(z2 - z1)
	local h = yTop - yBase
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local addCap = if withGrassCap ~= nil then withGrassCap else true
	local capH = if addCap then math.min(0.65, math.max(0.45, h * 0.12)) else 0
	local rockH = math.max(0.5, h - capH)

	local cliff = PilgrammedMaterials.MakePart(
		parent,
		name .. "_Slate",
		Vector3.new(w, rockH, d),
		CFrame.new(cx, yBase + rockH * 0.5, cz),
		cliffCol or PilgrammedMaterials.BigBay.CliffSlate,
		Enum.Material.Slate,
		true,
		true
	)
	cliff:SetAttribute("IsCliffWall", true)

	if addCap then
		local cap = PilgrammedMaterials.MakePart(
			parent,
			name .. "_Turf",
			Vector3.new(w + 0.4, capH, d + 0.4),
			CFrame.new(cx, yTop - capH * 0.5, cz),
			topCol or PilgrammedMaterials.BigBay.TurfDark,
			Enum.Material.Grass,
			true,
			true
		)
		return cap
	end
	return cliff
end

-- Smooth walkable sloped Wedge ramp connecting two elevation tiers
function PilgrammedMaterials.BuildSlopeRamp(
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
): WedgePart
	local dx = math.abs(x2 - x1)
	local dz = math.abs(z2 - z1)
	local dy = yHigh - yLow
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
	return PilgrammedMaterials.MakeWedge(parent, name, size, CFrame.new(cx, cy, cz) * CFrame.Angles(0, rotY, 0), col, mat, true, true)
end

-- Climbable Pilgrammed dark-wood ladder (hidden TrussPart for smooth Roblox climbing + crisp visual rails & rungs)
function PilgrammedMaterials.BuildClimbableLadder(
	parent: Instance,
	name: string,
	bottomCenter: Vector3,
	height: number,
	facingYawDeg: number,
	width: number?
)
	local w = width or 2.8
	local cf = CFrame.new(bottomCenter + Vector3.new(0, height * 0.5, 0)) * CFrame.Angles(0, math.rad(facingYawDeg), 0)

	local truss = Instance.new("TrussPart")
	truss.Name = name .. "_ClimbTruss"
	truss.Anchored = true
	truss.CanCollide = true
	truss.Transparency = 1
	truss.Size = Vector3.new(2, height, 2)
	truss.CFrame = cf * CFrame.new(0, 0, -0.35)
	truss.Parent = parent

	local wood = PilgrammedMaterials.BigBay.WoodDeep
	PilgrammedMaterials.MakePart(parent, name .. "_RailL", Vector3.new(0.28, height, 0.34), cf * CFrame.new(-w * 0.45, 0, 0), wood, Enum.Material.Wood, false, true)
	PilgrammedMaterials.MakePart(parent, name .. "_RailR", Vector3.new(0.28, height, 0.34), cf * CFrame.new(w * 0.45, 0, 0), wood, Enum.Material.Wood, false, true)

	local rungCount = math.max(3, math.floor(height / 1.35))
	for i = 1, rungCount do
		local ry = -height * 0.5 + (i - 0.5) * (height / rungCount)
		PilgrammedMaterials.MakePart(parent, name .. "_Rung" .. tostring(i), Vector3.new(w, 0.24, 0.28), cf * CFrame.new(0, ry, 0), wood, Enum.Material.Wood, false, false)
	end
end

function PilgrammedMaterials.AttachBillboard(
	adornee: BasePart,
	title: string,
	sub: string,
	accent: Color3,
	yOffset: number?
)
	local bb = Instance.new("BillboardGui")
	bb.Name = "WorldTag"
	bb.Size = UDim2.fromOffset(180, 44)
	bb.StudsOffset = Vector3.new(0, yOffset or 3.6, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 54
	bb.Adornee = adornee
	bb.Parent = adornee

	local l1 = Instance.new("TextLabel")
	l1.Size = UDim2.new(1, 0, 0, 22)
	l1.BackgroundTransparency = 1
	l1.FontFace = SERIF_FONT
	l1.TextSize = 15
	l1.TextColor3 = accent
	l1.Text = title
	l1.Parent = bb
	local s1 = Instance.new("UIStroke")
	s1.Color = Color3.new(0, 0, 0)
	s1.Thickness = 2
	s1.Parent = l1

	if sub ~= "" then
		local l2 = Instance.new("TextLabel")
		l2.Position = UDim2.fromOffset(0, 22)
		l2.Size = UDim2.new(1, 0, 0, 18)
		l2.BackgroundTransparency = 1
		l2.FontFace = SERIF_FONT
		l2.TextSize = 12
		l2.TextColor3 = Color3.fromRGB(224, 232, 240)
		l2.Text = sub
		l2.Parent = bb
		local s2 = Instance.new("UIStroke")
		s2.Color = Color3.new(0, 0, 0)
		s2.Thickness = 1.6
		s2.Parent = l2
	end
end

function PilgrammedMaterials.AttachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SignText_" .. face.Name
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.06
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

return PilgrammedMaterials
