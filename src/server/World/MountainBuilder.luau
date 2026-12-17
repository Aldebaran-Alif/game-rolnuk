--!strict
-- Colossal Pilgrammed-Style Mountain Massif, Rocky Cliff-Climbing Puzzles & Mountain Outpost Builder:
--   - Towers 368 studs high and 900+ studs wide behind Havenbrook Village (Persistent skyline massif!).
--   - ZERO easy wedge ramps! All 5 elevation climbs are natural jagged snow-capped rock-climbing puzzles
--     (with branching spurs & false perches) designed for Jump, Double Jump, Dive, and Wall-Climb/Mantle.
--   - 4 Enlarged Combat Arenas (Pine Shelf, Glacier Ledge, Skyridge Overlook, and a MASSIVE 176x128 Frozen
--     Gauntlet Arena immediately after the dramatic Snow Bridge!) ready for future Ice Assassin & Ice Golem spawns.
--   - Authentic Mountain Outpost Front Palisades + Stepped Stone Gatehouse + Enclosed Courtyard + Forge +
--     Enterable 2-Story Lodge (with 2F Bed) + Enterable Cabin + 5 Editable R6 NPCs.
--   - Strictly preserves Dead Man's Grotto clearance (X=-358..-192, Y=14..49, Z=-64..64).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MountainOutpostDialogues = require(Shared:WaitForChild("MountainOutpostDialogues"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local MountainBuilder = {}

-- Alpine & Outpost Palette
local COLD_SNOW = Color3.fromRGB(204, 218, 226)
local COLD_SNOW_SHADOW = Color3.fromRGB(174, 194, 206)
local MTN_SLATE = Color3.fromRGB(78, 94, 108)
local MTN_SLATE_DARK = Color3.fromRGB(58, 72, 86)
local MTN_PEAK = Color3.fromRGB(96, 112, 126)
local GLACIAL_ICE = Color3.fromRGB(154, 212, 236)
local GLACIAL_ICE_DEEP = Color3.fromRGB(112, 174, 208)
local STONE_FORT = Color3.fromRGB(98, 106, 116)
local STONE_FORT_DARK = Color3.fromRGB(68, 76, 86)
local PINE_TRUNK = Color3.fromRGB(58, 46, 40)
local PINE_NEEDLE = Color3.fromRGB(56, 88, 94)
local TIMBER_DARK = Color3.fromRGB(60, 44, 34)
local TIMBER_WEATHERED = Color3.fromRGB(82, 68, 56)
local TIMBER_PLANK = Color3.fromRGB(108, 82, 58)
local TIMBER_INTERIOR = Color3.fromRGB(128, 96, 66)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

-- Mountain Outpost shifted -74 Z cleanly to make room for the massive post-Snow-Bridge Ice Gauntlet Arena!
local OUTPOST_Z_SHIFT = -74

export type OutpostNpcRef = {
	npcId: string,
	root: BasePart,
	prompt: ProximityPrompt,
}

export type MountainBuildResult = {
	bedPrompts: { [string]: ProximityPrompt },
	outpostNpcs: { OutpostNpcRef },
}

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
	p.CastShadow = if castShadow ~= nil then castShadow else true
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
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

local function buildSnowPlateau(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yBase: number,
	yTop: number,
	topCol: Color3?,
	cliffCol: Color3?
)
	local w = math.abs(x2 - x1)
	local d = math.abs(z2 - z1)
	local h = yTop - yBase
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local capH = math.min(2.0, math.max(0.9, h * 0.25))
	local rockH = math.max(0.5, h - capH)

	if rockH > 0.25 then
		local rock = makePart(
			parent,
			name .. "_Cliff",
			Vector3.new(w, rockH, d),
			CFrame.new(cx, yBase + rockH * 0.5, cz),
			cliffCol or MTN_SLATE,
			Enum.Material.Slate,
			true,
			true
		)
		rock:SetAttribute("IsCliffWall", true)
		rock:SetAttribute("NoParkour", false)
	end
	local snow = makePart(
		parent,
		name .. "_Snow",
		Vector3.new(w + 0.8, capH, d + 0.8),
		CFrame.new(cx, yTop - capH * 0.5, cz),
		topCol or COLD_SNOW,
		Enum.Material.Snow,
		true,
		true
	)
	snow:SetAttribute("NoParkour", false)
end

-- Grounded Jagged Climbable Rock Ledge / Boulder Column (ZERO floating rocks, 100% Wall-Climb & Mantle friendly!)
local function buildRockLedge(
	parent: Instance,
	name: string,
	x: number,
	z: number,
	w: number,
	d: number,
	yBase: number,
	yTop: number,
	yawDeg: number?,
	darkTone: boolean?
)
	local h = math.max(1.5, yTop - yBase)
	local capH = math.min(1.15, math.max(0.65, h * 0.16))
	local bodyH = math.max(0.8, h - capH)
	local rot = CFrame.Angles(0, math.rad(yawDeg or 0), 0)

	local body = makePart(
		parent,
		name .. "_Rock",
		Vector3.new(w, bodyH, d),
		CFrame.new(x, yBase + bodyH * 0.5, z) * rot,
		if darkTone then MTN_SLATE_DARK else MTN_SLATE,
		Enum.Material.Slate,
		true,
		true
	)
	body:SetAttribute("IsCliffWall", true)
	body:SetAttribute("NoParkour", false)

	local cap = makePart(
		parent,
		name .. "_SnowCap",
		Vector3.new(w + 0.5, capH, d + 0.5),
		CFrame.new(x, yTop - capH * 0.5, z) * rot,
		if darkTone then COLD_SNOW_SHADOW else COLD_SNOW,
		Enum.Material.Snow,
		true,
		true
	)
	cap:SetAttribute("NoParkour", false)
end

-- Stacked Stone Wayfinder Cairn (subtle atmospheric exploration clue instead of explicit arrows!)
local function buildStoneCairn(parent: Instance, name: string, pos: Vector3)
	makePart(parent, name .. "_Base", Vector3.new(2.2, 0.9, 2.2), CFrame.new(pos + Vector3.new(0, 0.45, 0)), STONE_FORT_DARK, Enum.Material.Rock)
	makePart(parent, name .. "_Mid", Vector3.new(1.5, 0.75, 1.5), CFrame.new(pos + Vector3.new(0.1, 1.25, -0.05)) * CFrame.Angles(0, 0.35, 0), STONE_FORT, Enum.Material.Rock)
	makePart(parent, name .. "_Top", Vector3.new(0.95, 0.65, 0.95), CFrame.new(pos + Vector3.new(0, 1.92, 0)) * CFrame.Angles(0, -0.25, 0), COLD_SNOW, Enum.Material.Snow)
end

-- Sculpted Glacial Ice Crystal Spire Cluster (thematic arena cover for future Ice Golem & Ice Assassin!)
local function buildGlacialCrystalCluster(parent: Instance, name: string, pos: Vector3, scale: number, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local s = scale
	local main = makePart(parent, name .. "_IceMain", Vector3.new(3.4 * s, 9.2 * s, 3.2 * s), cf * CFrame.new(0, 4.4 * s, 0) * CFrame.Angles(math.rad(6), 0, math.rad(-5)), GLACIAL_ICE, Enum.Material.Ice)
	main.Transparency = 0.16
	local sideA = makePart(parent, name .. "_IceSideA", Vector3.new(2.4 * s, 6.2 * s, 2.4 * s), cf * CFrame.new(2.2 * s, 2.9 * s, 0.8 * s) * CFrame.Angles(math.rad(-10), math.rad(22), math.rad(14)), GLACIAL_ICE_DEEP, Enum.Material.Ice)
	sideA.Transparency = 0.18
	local sideB = makePart(parent, name .. "_IceSideB", Vector3.new(2.0 * s, 4.6 * s, 2.0 * s), cf * CFrame.new(-1.9 * s, 2.2 * s, -0.9 * s) * CFrame.Angles(math.rad(12), math.rad(-18), math.rad(-16)), GLACIAL_ICE, Enum.Material.Ice)
	sideB.Transparency = 0.16
	makePart(parent, name .. "_RockBase", Vector3.new(5.8 * s, 1.8 * s, 5.2 * s), cf * CFrame.new(0, 0.85 * s, 0), MTN_SLATE_DARK, Enum.Material.Slate)
end

local function attachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SignText"
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 36
	sg.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -12, 1, -8)
	lbl.Position = UDim2.fromOffset(6, 4)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = SERIF_FONT
	lbl.TextWrapped = true
	lbl.TextScaled = true
	lbl.TextColor3 = textCol
	lbl.Text = text
	lbl.Parent = sg

	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 2.0
	st.Parent = lbl
end

local function attachBillboard(adornee: BasePart, title: string, subtitle: string, col: Color3, yOffset: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "OutpostTag"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(186, 40)
	bb.StudsOffset = Vector3.new(0, yOffset, 0)
	bb.MaxDistance = 68
	bb.AlwaysOnTop = false
	bb.Parent = adornee

	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromOffset(186, 22)
	t.BackgroundTransparency = 1
	t.FontFace = SERIF_FONT
	t.TextSize = 15
	t.TextColor3 = col
	t.Text = title
	t.Parent = bb
	local ts = Instance.new("UIStroke")
	ts.Color = Color3.new(0, 0, 0)
	ts.Thickness = 1.6
	ts.Parent = t

	local s = Instance.new("TextLabel")
	s.Position = UDim2.fromOffset(0, 20)
	s.Size = UDim2.fromOffset(186, 16)
	s.BackgroundTransparency = 1
	s.FontFace = SERIF_FONT
	s.TextSize = 11
	s.TextColor3 = Color3.fromRGB(232, 238, 244)
	s.Text = subtitle
	s.Parent = bb
	local ss = Instance.new("UIStroke")
	ss.Color = Color3.new(0, 0, 0)
	ss.Thickness = 1.3
	ss.Parent = s
end

local function buildFenceRun(parent: Instance, fromPos: Vector3, toPos: Vector3)
	local diff = toPos - fromPos
	local len = diff.Magnitude
	if len < 1 then
		return
	end
	local mid = (fromPos + toPos) * 0.5
	local cf = CFrame.lookAt(mid, toPos)
	makePart(parent, "AlpineRailTop", Vector3.new(0.28, 0.30, len), cf * CFrame.new(0, 2.4, 0), TIMBER_WEATHERED, Enum.Material.Wood)
	makePart(parent, "AlpineRailLow", Vector3.new(0.28, 0.28, len), cf * CFrame.new(0, 1.2, 0), TIMBER_WEATHERED, Enum.Material.Wood)
	local posts = math.max(2, math.floor(len / 7) + 1)
	for i = 0, posts - 1 do
		local p = fromPos:Lerp(toPos, i / (posts - 1))
		makePart(parent, "AlpinePost", Vector3.new(0.55, 3.1, 0.55), CFrame.new(p + Vector3.new(0, 1.55, 0)), TIMBER_DARK, Enum.Material.Wood)
	end
end

-- Authentic 5-Tier Blocky Snow Pine Tree
local function buildSnowPine(parent: Instance, pos: Vector3, scale: number)
	local m = Instance.new("Model")
	m.Name = "MountainSnowPine"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local s = scale
	local trunkW = 2.1 * s
	local trunkH = 7.6 * s
	makePart(m, "Trunk", Vector3.new(trunkW, trunkH, trunkW), CFrame.new(pos + Vector3.new(0, trunkH * 0.5, 0)), PINE_TRUNK, Enum.Material.Wood)

	local tiers: { { w: number, h: number, y: number } } = {
		{ w = 9.8 * s, h = 2.7 * s, y = 7.6 * s },
		{ w = 7.9 * s, h = 2.6 * s, y = 10.4 * s },
		{ w = 6.0 * s, h = 2.5 * s, y = 13.1 * s },
		{ w = 4.2 * s, h = 2.4 * s, y = 15.7 * s },
		{ w = 2.4 * s, h = 2.3 * s, y = 18.2 * s },
	}
	for idx, tier in tiers do
		makePart(m, "Needle" .. tostring(idx), Vector3.new(tier.w, tier.h, tier.w), CFrame.new(pos + Vector3.new(0, tier.y, 0)), PINE_NEEDLE, Enum.Material.Grass, false)
		makePart(m, "SnowCap" .. tostring(idx), Vector3.new(tier.w + 0.25 * s, 0.58 * s, tier.w + 0.25 * s), CFrame.new(pos + Vector3.new(0, tier.y + tier.h * 0.5 + 0.22 * s, 0)), COLD_SNOW, Enum.Material.Snow, false)
	end
	m.Parent = parent
end

-- Warm Glowing Alpine Campfire cutting through the blizzard
local function buildAlpineCampfire(parent: Instance, name: string, pos: Vector3, withLogs: boolean)
	local m = Instance.new("Model")
	m.Name = name
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	for i = 0, 6 do
		local ang = math.rad(i * (360 / 7))
		makePart(m, "Stone" .. tostring(i), Vector3.new(0.95, 0.65, 0.95), CFrame.new(pos + Vector3.new(math.cos(ang) * 1.9, 0.3, math.sin(ang) * 1.9)), MTN_SLATE_DARK, Enum.Material.Slate)
	end
	makePart(m, "LogA", Vector3.new(3.0, 0.52, 0.62), CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, math.rad(25), 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "LogB", Vector3.new(3.0, 0.52, 0.62), CFrame.new(pos + Vector3.new(0, 0.48, 0)) * CFrame.Angles(0, math.rad(-35), 0), TIMBER_DARK, Enum.Material.Wood)
	local ember = makePart(m, "Ember", Vector3.new(1.5, 0.75, 1.5), CFrame.new(pos + Vector3.new(0, 0.55, 0)), Color3.fromRGB(255, 134, 34), Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 4.2
	fire.Heat = 5.5
	fire.Color = Color3.fromRGB(255, 142, 30)
	fire.SecondaryColor = Color3.fromRGB(255, 220, 88)
	fire.Parent = ember
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 148, 52)
	pl.Brightness = 2.2
	pl.Range = 34
	pl.Shadows = false
	pl.Parent = ember
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")

	if withLogs then
		makePart(m, "SitLogA", Vector3.new(5.4, 1.0, 1.15), CFrame.new(pos + Vector3.new(-4.8, 0.5, 1.4)) * CFrame.Angles(0, math.rad(16), 0), TIMBER_DARK, Enum.Material.Wood)
		makePart(m, "SitLogB", Vector3.new(5.0, 1.0, 1.15), CFrame.new(pos + Vector3.new(4.4, 0.5, -2.0)) * CFrame.Angles(0, math.rad(-22), 0), TIMBER_DARK, Enum.Material.Wood)
	end
	m.Parent = parent
end

-- Authentic Pilgrammed Cross-Pane Window (`+` mullions cleanly proud of the frame!)
local function addCrossPaneWindow(parent: Instance, name: string, cf: CFrame, w: number, h: number, lit: boolean)
	makePart(parent, name .. "_Frame", Vector3.new(w + 0.55, h + 0.55, 0.24), cf, TIMBER_DARK, Enum.Material.Wood, false)
	local glass = makePart(
		parent,
		name .. "_Glass",
		Vector3.new(w, h, 0.16),
		cf * CFrame.new(0, 0, 0.14),
		if lit then Color3.fromRGB(238, 194, 118) else Color3.fromRGB(76, 92, 106),
		if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		false
	)
	glass.Transparency = if lit then 0.22 else 0.35
	makePart(parent, name .. "_MullV", Vector3.new(0.36, h + 0.2, 0.16), cf * CFrame.new(0, 0, 0.22), TIMBER_DARK, Enum.Material.Wood, false)
	makePart(parent, name .. "_MullH", Vector3.new(w + 0.2, 0.36, 0.16), cf * CFrame.new(0, 0, 0.22), TIMBER_DARK, Enum.Material.Wood, false)
end

-- Stylized R6 Mountain Outpost NPC wired cleanly to MountainOutpostDialogues.luau!
local function buildOutpostNpc(
	parent: Instance,
	npcId: string,
	pos: Vector3,
	yawDeg: number,
	coatCol: Color3,
	pantsCol: Color3,
	skinCol: Color3,
	hatCol: Color3,
	scarfCol: Color3?,
	heldProp: ("Hammer" | "Lantern" | "Scroll" | "Sword")?
): OutpostNpcRef
	local def = MountainOutpostDialogues[npcId]
	local displayName = if def then def.displayName else npcId
	local roleTitle = if def then def.roleTitle else "Outpost Resident"

	local m = Instance.new("Model")
	m.Name = "OutpostNPC_" .. npcId
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local hrp = makePart(m, "HumanoidRootPart", Vector3.new(2, 2, 1), cf, coatCol, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	local torso = makePart(m, "Torso", Vector3.new(2.0, 2.0, 1.0), cf, coatCol, Enum.Material.Fabric, true)
	local head = makePart(m, "Head", Vector3.new(1.22, 1.22, 1.22), cf * CFrame.new(0, 1.62, 0), skinCol, Enum.Material.SmoothPlastic, true)
	makePart(m, "ArmL", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(-1.5, 0, 0), coatCol, Enum.Material.Fabric, false)
	makePart(m, "ArmR", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(1.5, 0, 0), coatCol, Enum.Material.Fabric, false)
	makePart(m, "LegL", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(-0.5, -2.0, 0), pantsCol, Enum.Material.Fabric, true)
	makePart(m, "LegR", Vector3.new(1.0, 2.0, 1.0), cf * CFrame.new(0.5, -2.0, 0), pantsCol, Enum.Material.Fabric, true)

	for _, ex in { -0.22, 0.22 } do
		makePart(m, "Eye", Vector3.new(0.14, 0.16, 0.06), head.CFrame * CFrame.new(ex, 0.10, -0.60), Color3.fromRGB(22, 20, 26), Enum.Material.SmoothPlastic, false)
	end
	makePart(m, "WinterCap", Vector3.new(1.42, 0.54, 1.42), head.CFrame * CFrame.new(0, 0.58, 0.04), hatCol, Enum.Material.Fabric, false)
	if scarfCol then
		makePart(m, "WinterScarf", Vector3.new(2.14, 0.42, 1.18), cf * CFrame.new(0, 0.88, 0), scarfCol, Enum.Material.Fabric, false)
	end
	if heldProp == "Hammer" then
		makePart(m, "SmithHammerHandle", Vector3.new(0.24, 2.0, 0.24), cf * CFrame.new(1.5, -0.7, -0.8) * CFrame.Angles(math.rad(78), 0, 0), TIMBER_DARK, Enum.Material.Wood, false)
		makePart(m, "SmithHammerHead", Vector3.new(0.7, 0.65, 1.25), cf * CFrame.new(1.5, -0.5, -1.7), Color3.fromRGB(78, 84, 94), Enum.Material.Metal, false)
	elseif heldProp == "Sword" then
		makePart(m, "GuardSwordBlade", Vector3.new(0.22, 3.8, 0.46), cf * CFrame.new(1.55, -0.3, -0.95) * CFrame.Angles(math.rad(14), 0, 0), Color3.fromRGB(168, 178, 192), Enum.Material.Metal, false)
		makePart(m, "GuardSwordGuard", Vector3.new(0.85, 0.24, 0.34), cf * CFrame.new(1.55, -0.9, -0.82), TIMBER_DARK, Enum.Material.Metal, false)
	elseif heldProp == "Lantern" then
		local lmp = makePart(m, "HeldLantern", Vector3.new(0.55, 0.72, 0.55), cf * CFrame.new(-1.5, -0.95, -0.55), Color3.fromRGB(255, 196, 98), Enum.Material.Neon, false)
		local lpl = Instance.new("PointLight")
		lpl.Color = Color3.fromRGB(255, 178, 86)
		lpl.Brightness = 1.0
		lpl.Range = 16
		lpl.Shadows = false
		lpl.Parent = lmp
	elseif heldProp == "Scroll" then
		makePart(m, "HeldScroll", Vector3.new(0.26, 0.9, 0.26), cf * CFrame.new(1.5, -0.85, -0.45) * CFrame.Angles(0, 0, math.rad(25)), Color3.fromRGB(236, 224, 194), Enum.Material.SmoothPlastic, false)
	end

	attachBillboard(head, displayName, roleTitle .. " [E]", Color3.fromRGB(232, 244, 255), 2.5)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DialoguePrompt"
	prompt.ActionText = "Talk"
	prompt.ObjectText = displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OutpostNpcId", npcId)
	prompt.Parent = torso

	m:SetAttribute("OutpostNpcId", npcId)
	m.PrimaryPart = hrp
	m.Parent = parent
	return {
		npcId = npcId,
		root = hrp,
		prompt = prompt,
	}
end

-- ============================================================================
-- ENTERABLE 2-STORY MOUNTAIN OUTPOST LODGE (Center-Left House + Interior!)
-- ============================================================================
local function buildOutpostLodge(parent: Instance): (ProximityPrompt, { OutpostNpcRef })
	local m = Instance.new("Model")
	m.Name = "MountainOutpostLodge"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local basePos = Vector3.new(-584, 176.0, -232 + OUTPOST_Z_SHIFT)
	local cf = CFrame.new(basePos)
	local w, d = 34, 26
	local f1H = 11.4
	local f2H = 10.6
	local totalH = f1H + f2H
	local wallMidY = 0.8 + totalH * 0.5
	local roofY = 0.8 + totalH

	makePart(m, "Foundation", Vector3.new(w + 2.2, 0.85, d + 2.2), cf * CFrame.new(0, 0.42, 0), STONE_FORT_DARK, Enum.Material.Cobblestone)
	makePart(m, "Floor1Wood", Vector3.new(w - 0.8, 0.25, d - 0.8), cf * CFrame.new(0, 0.9, 0), TIMBER_INTERIOR, Enum.Material.WoodPlanks)

	makePart(m, "WallBack", Vector3.new(w, totalH, 1.1), cf * CFrame.new(0, wallMidY, -d * 0.5 + 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallWest", Vector3.new(1.1, totalH, d), cf * CFrame.new(-w * 0.5 + 0.55, wallMidY, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallEast", Vector3.new(1.1, totalH, d), cf * CFrame.new(w * 0.5 - 0.55, wallMidY, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)

	local doorW = 7.4
	local doorH = 8.6
	local sideW = (w - doorW) * 0.5
	makePart(m, "WallFrontL", Vector3.new(sideW, totalH, 1.1), cf * CFrame.new(-(w * 0.5 - sideW * 0.5), wallMidY, d * 0.5 - 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontR", Vector3.new(sideW, totalH, 1.1), cf * CFrame.new(w * 0.5 - sideW * 0.5, wallMidY, d * 0.5 - 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	local aboveH = totalH - doorH
	makePart(m, "WallFrontTop", Vector3.new(doorW + 0.4, aboveH, 1.1), cf * CFrame.new(0, 0.8 + doorH + aboveH * 0.5, d * 0.5 - 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "DoorHeader", Vector3.new(doorW + 1.6, 0.9, 1.5), cf * CFrame.new(0, 0.8 + doorH + 0.35, d * 0.5 - 0.4), TIMBER_DARK, Enum.Material.Wood)

	makePart(m, "StoryBeam", Vector3.new(w + 1.4, 0.9, d + 1.4), cf * CFrame.new(0, 12.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	for _, cx in { -w * 0.5 + 0.25, w * 0.5 - 0.25 } do
		for _, cz in { -d * 0.5 + 0.25, d * 0.5 - 0.25 } do
			makePart(m, "CornerTimber", Vector3.new(1.15, totalH + 0.5, 1.15), cf * CFrame.new(cx, wallMidY, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addCrossPaneWindow(m, "WinF2_L", cf * CFrame.new(-7.5, 16.8, d * 0.5 + 0.1), 4.0, 3.8, true)
	addCrossPaneWindow(m, "WinF2_R", cf * CFrame.new(7.5, 16.8, d * 0.5 + 0.1), 4.0, 3.8, true)
	addCrossPaneWindow(m, "WinF1_L", cf * CFrame.new(-10.5, 5.8, d * 0.5 + 0.1), 3.6, 3.2, true)
	addCrossPaneWindow(m, "WinF1_R", cf * CFrame.new(10.5, 5.8, d * 0.5 + 0.1), 3.6, 3.2, true)
	addCrossPaneWindow(m, "WinSideE", cf * CFrame.new(w * 0.5 + 0.1, 16.8, 0) * CFrame.Angles(0, math.rad(90), 0), 4.0, 3.6, true)

	makePart(m, "RoofEave", Vector3.new(w + 2.6, 1.0, d + 2.6), cf * CFrame.new(0, roofY + 0.4, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "RoofDeck", Vector3.new(w + 2.2, 1.8, d + 2.2), cf * CFrame.new(0, roofY + 1.6, 0), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(m, "RoofSnowA", Vector3.new(w + 2.4, 1.5, d + 2.4), cf * CFrame.new(0, roofY + 3.0, 0), COLD_SNOW, Enum.Material.Snow)
	makePart(m, "RoofSnowB", Vector3.new(w - 4.0, 1.3, d - 4.0), cf * CFrame.new(0, roofY + 4.3, 0), COLD_SNOW, Enum.Material.Snow)
	makePart(m, "LodgeChimney", Vector3.new(4.2, 30.0, 4.2), cf * CFrame.new(6.0, 16.0, -d * 0.5 - 0.5), STONE_FORT_DARK, Enum.Material.Cobblestone)

	-- FLOOR 1 COZY INTERIOR
	local hearthCF = cf * CFrame.new(6.0, 1.0, -d * 0.5 + 2.2)
	makePart(m, "FireplaceBack", Vector3.new(6.8, 7.6, 2.2), hearthCF * CFrame.new(0, 3.8, -0.5), STONE_FORT_DARK, Enum.Material.Cobblestone)
	makePart(m, "FireplaceMantel", Vector3.new(7.4, 0.7, 2.8), hearthCF * CFrame.new(0, 5.2, 0), TIMBER_DARK, Enum.Material.Wood)
	local fpEmber = makePart(m, "FireplaceEmber", Vector3.new(2.8, 0.8, 1.6), hearthCF * CFrame.new(0, 0.6, 0.3), Color3.fromRGB(255, 134, 34), Enum.Material.Neon, false)
	local fpFire = Instance.new("Fire")
	fpFire.Size = 3.6
	fpFire.Heat = 4.5
	fpFire.Color = Color3.fromRGB(255, 136, 28)
	fpFire.SecondaryColor = Color3.fromRGB(255, 218, 82)
	fpFire.Parent = fpEmber
	local fpLight = Instance.new("PointLight")
	fpLight.Color = Color3.fromRGB(255, 168, 78)
	fpLight.Brightness = 1.9
	fpLight.Range = 36
	fpLight.Shadows = false
	fpLight.Parent = fpEmber
	CollectionService:AddTag(fpLight, "PilgrammedWarmFlame")

	makePart(m, "WarTableTop", Vector3.new(10.5, 0.45, 4.4), cf * CFrame.new(2.5, 3.7, 2.5), TIMBER_DARK, Enum.Material.WoodPlanks)
	for _, lx in { -4.4, 4.4 } do
		for _, lz in { -1.6, 1.6 } do
			makePart(m, "WarTableLeg", Vector3.new(0.5, 2.7, 0.5), cf * CFrame.new(2.5 + lx, 2.25, 2.5 + lz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	makePart(m, "TableMap", Vector3.new(3.6, 0.08, 2.4), cf * CFrame.new(2.5, 3.98, 2.5), Color3.fromRGB(228, 214, 184), Enum.Material.SmoothPlastic, false)
	makePart(m, "BenchN", Vector3.new(8.6, 0.4, 1.5), cf * CFrame.new(2.5, 2.3, -1.0), TIMBER_PLANK, Enum.Material.Wood)
	makePart(m, "BenchS", Vector3.new(8.6, 0.4, 1.5), cf * CFrame.new(2.5, 2.3, 6.0), TIMBER_PLANK, Enum.Material.Wood)
	makePart(m, "LodgeRug1F", Vector3.new(14.0, 0.12, 9.5), cf * CFrame.new(3.0, 1.06, 2.0), Color3.fromRGB(114, 44, 48), Enum.Material.Fabric, false)
	makePart(m, "Bookshelf", Vector3.new(5.2, 7.2, 1.6), cf * CFrame.new(13.2, 4.6, -10.4), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(m, "CrateA", Vector3.new(2.6, 2.6, 2.6), cf * CFrame.new(14.2, 2.3, 8.8), TIMBER_PLANK, Enum.Material.WoodPlanks)
	makePart(m, "CrateB", Vector3.new(2.2, 2.2, 2.2), cf * CFrame.new(14.0, 4.7, 8.8) * CFrame.Angles(0, 0.25, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	local lamp1 = makePart(m, "LodgeLamp1F", Vector3.new(1.2, 1.0, 1.2), cf * CFrame.new(1.0, 10.8, 1.5), Color3.fromRGB(255, 214, 128), Enum.Material.Neon, false)
	local pl1 = Instance.new("PointLight")
	pl1.Color = Color3.fromRGB(255, 198, 118)
	pl1.Brightness = 1.45
	pl1.Range = 32
	pl1.Shadows = false
	pl1.Parent = lamp1

	-- FLOOR 2 LOFT & INTERIOR STAIRCASE
	makePart(m, "Floor2Main", Vector3.new(25.5, 0.8, 24.6), cf * CFrame.new(3.6, 12.0, 0), TIMBER_INTERIOR, Enum.Material.WoodPlanks)
	makePart(m, "Floor2Landing", Vector3.new(7.4, 0.8, 6.2), cf * CFrame.new(-12.8, 12.0, -9.2), TIMBER_INTERIOR, Enum.Material.WoodPlanks)
	makeWedge(m, "LodgeStairRamp", Vector3.new(6.2, 11.4, 16.6), cf * CFrame.new(-12.8, 6.7, 2.0) * CFrame.Angles(0, math.rad(180), 0), TIMBER_PLANK, Enum.Material.WoodPlanks)
	for s = 1, 10 do
		local t = s / 11
		makePart(m, "StairTread" .. tostring(s), Vector3.new(6.4, 0.32, 1.4), cf * CFrame.new(-12.8, 1.0 + 11.4 * t, 10.3 - 16.6 * t), TIMBER_DARK, Enum.Material.Wood, false)
	end
	makePart(m, "StairRailTop", Vector3.new(0.45, 0.4, 18.2), cf * CFrame.new(-9.4, 15.2, 3.0), TIMBER_DARK, Enum.Material.Wood)
	for rz = -5.5, 11.0, 3.5 do
		makePart(m, "StairBaluster", Vector3.new(0.38, 3.0, 0.38), cf * CFrame.new(-9.4, 13.7, rz), TIMBER_PLANK, Enum.Material.Wood)
	end
	local lamp2 = makePart(m, "LodgeLamp2F", Vector3.new(1.2, 1.0, 1.2), cf * CFrame.new(2.0, 21.4, 0), Color3.fromRGB(255, 214, 128), Enum.Material.Neon, false)
	local pl2 = Instance.new("PointLight")
	pl2.Color = Color3.fromRGB(255, 198, 118)
	pl2.Brightness = 1.45
	pl2.Range = 34
	pl2.Shadows = false
	pl2.Parent = lamp2

	local bedDef = WorldZones.Beds.mountain_outpost_bed
	local function addLodgeBed(bName: string, worldPos: Vector3, withPrompt: boolean): ProximityPrompt?
		local bcf = CFrame.new(worldPos.X, 188.4, worldPos.Z)
		makePart(m, bName .. "_Frame", Vector3.new(4.2, 1.0, 7.0), bcf * CFrame.new(0, 0.5, 0), TIMBER_DARK, Enum.Material.Wood)
		makePart(m, bName .. "_Headboard", Vector3.new(4.4, 2.4, 0.45), bcf * CFrame.new(0, 1.5, -3.3), TIMBER_PLANK, Enum.Material.Wood)
		makePart(m, bName .. "_Mattress", Vector3.new(3.8, 0.75, 6.2), bcf * CFrame.new(0, 1.25, 0.1), Color3.fromRGB(232, 228, 222), Enum.Material.Fabric)
		local blanket = makePart(m, bName .. "_Blanket", Vector3.new(3.96, 0.84, 4.15), bcf * CFrame.new(0, 1.36, 1.12), Color3.fromRGB(58, 92, 128), Enum.Material.Fabric)
		makePart(m, bName .. "_Pillow", Vector3.new(2.8, 0.55, 1.4), bcf * CFrame.new(0, 1.85, -2.0), Color3.fromRGB(246, 246, 250), Enum.Material.Fabric)
		if withPrompt then
			attachBillboard(blanket, "Outpost Bed (2F)", "Set Respawn Point [E]", Color3.fromRGB(186, 226, 255), 3.4)
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "BedPrompt"
			pr.ActionText = "Set Spawn"
			pr.ObjectText = bedDef.displayName
			pr.KeyboardKeyCode = Enum.KeyCode.E
			pr.GamepadKeyCode = Enum.KeyCode.ButtonY
			pr.HoldDuration = 0
			pr.MaxActivationDistance = 12
			pr.RequiresLineOfSight = false
			pr:SetAttribute("BedId", bedDef.id)
			pr.Parent = blanket
			return pr
		end
		return nil
	end
	local bedPrompt = addLodgeBed("OutpostBedMain", bedDef.interactPos, true)
	addLodgeBed("OutpostBedGuest", Vector3.new(-576, 188.4, -236 + OUTPOST_Z_SHIFT), false)

	local npcs: { OutpostNpcRef } = {}
	table.insert(
		npcs,
		buildOutpostNpc(
			m,
			"outpost_commander",
			Vector3.new(-581.5, 180.0, -234.0 + OUTPOST_Z_SHIFT),
			180,
			Color3.fromRGB(52, 62, 78),
			Color3.fromRGB(36, 38, 46),
			Color3.fromRGB(232, 202, 174),
			Color3.fromRGB(44, 52, 68),
			Color3.fromRGB(142, 46, 48),
			"Sword"
		)
	)
	table.insert(
		npcs,
		buildOutpostNpc(
			m,
			"outpost_scholar",
			Vector3.new(-573.5, 180.0, -238.5 + OUTPOST_Z_SHIFT),
			-145,
			Color3.fromRGB(64, 54, 72),
			Color3.fromRGB(40, 38, 48),
			Color3.fromRGB(238, 214, 188),
			Color3.fromRGB(48, 42, 58),
			Color3.fromRGB(186, 162, 114),
			"Scroll"
		)
	)

	m.Parent = parent
	return bedPrompt :: ProximityPrompt, npcs
end

-- ============================================================================
-- ENTERABLE SECONDARY OUTPOST CABIN (Right House + Interior NPC!)
-- ============================================================================
local function buildOutpostCabin(parent: Instance): OutpostNpcRef
	local m = Instance.new("Model")
	m.Name = "MountainOutpostCabin"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local basePos = Vector3.new(-526, 176.0, -216 + OUTPOST_Z_SHIFT)
	local cf = CFrame.new(basePos)
	local w, d, h = 22, 18, 10.6
	local wallMidY = 0.8 + h * 0.5
	local roofY = 0.8 + h

	makePart(m, "Foundation", Vector3.new(w + 1.8, 0.85, d + 1.8), cf * CFrame.new(0, 0.42, 0), STONE_FORT_DARK, Enum.Material.Cobblestone)
	makePart(m, "FloorWood", Vector3.new(w - 0.8, 0.25, d - 0.8), cf * CFrame.new(0, 0.9, 0), TIMBER_INTERIOR, Enum.Material.WoodPlanks)

	makePart(m, "WallBack", Vector3.new(w, h, 1.0), cf * CFrame.new(0, wallMidY, -d * 0.5 + 0.5), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallEast", Vector3.new(1.0, h, d), cf * CFrame.new(w * 0.5 - 0.5, wallMidY, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallWest", Vector3.new(1.0, h, d), cf * CFrame.new(-w * 0.5 + 0.5, wallMidY, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)

	local doorW = 6.2
	local doorH = 8.0
	local sideW = (w - doorW) * 0.5
	makePart(m, "WallFrontL", Vector3.new(sideW, h, 1.0), cf * CFrame.new(-(w * 0.5 - sideW * 0.5), wallMidY, d * 0.5 - 0.5), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontR", Vector3.new(sideW, h, 1.0), cf * CFrame.new(w * 0.5 - sideW * 0.5, wallMidY, d * 0.5 - 0.5), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontTop", Vector3.new(doorW + 0.4, h - doorH, 1.0), cf * CFrame.new(0, 0.8 + doorH + (h - doorH) * 0.5, d * 0.5 - 0.5), TIMBER_WEATHERED, Enum.Material.WoodPlanks)

	for _, cx in { -w * 0.5 + 0.25, w * 0.5 - 0.25 } do
		for _, cz in { -d * 0.5 + 0.25, d * 0.5 - 0.25 } do
			makePart(m, "CornerPost", Vector3.new(0.95, h + 0.4, 0.95), cf * CFrame.new(cx, wallMidY, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	addCrossPaneWindow(m, "CabinWinF", cf * CFrame.new(6.2, 5.4, d * 0.5 + 0.08), 3.0, 2.8, true)
	addCrossPaneWindow(m, "CabinWinW", cf * CFrame.new(-w * 0.5 - 0.08, 5.4, 0) * CFrame.Angles(0, math.rad(-90), 0), 3.2, 2.8, true)

	makePart(m, "RoofEave", Vector3.new(w + 2.2, 0.9, d + 2.2), cf * CFrame.new(0, roofY + 0.4, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "RoofSlate", Vector3.new(w + 1.8, 1.4, d + 1.8), cf * CFrame.new(0, roofY + 1.4, 0), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(m, "RoofSnow", Vector3.new(w + 2.0, 1.3, d + 2.0), cf * CFrame.new(0, roofY + 2.6, 0), COLD_SNOW, Enum.Material.Snow)

	makePart(m, "SupplyCounter", Vector3.new(10.5, 3.1, 2.2), cf * CFrame.new(0, 2.55, -1.6), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "CounterTop", Vector3.new(11.0, 0.4, 2.6), cf * CFrame.new(0, 4.2, -1.6), TIMBER_PLANK, Enum.Material.WoodPlanks)
	makePart(m, "CabinRug", Vector3.new(9.2, 0.12, 6.2), cf * CFrame.new(0, 1.06, 3.2), Color3.fromRGB(66, 92, 108), Enum.Material.Fabric, false)
	makePart(m, "ShelfBack", Vector3.new(12.0, 6.8, 1.5), cf * CFrame.new(0, 4.4, -7.4), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(m, "CrateL", Vector3.new(2.4, 2.4, 2.4), cf * CFrame.new(-7.6, 2.2, -5.2), TIMBER_PLANK, Enum.Material.WoodPlanks)
	makePart(m, "CrateR", Vector3.new(2.4, 2.4, 2.4), cf * CFrame.new(7.6, 2.2, 4.5), TIMBER_PLANK, Enum.Material.WoodPlanks)
	local lamp = makePart(m, "CabinLamp", Vector3.new(1.1, 0.9, 1.1), cf * CFrame.new(0, 9.8, 0.8), Color3.fromRGB(255, 214, 128), Enum.Material.Neon, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 196, 114)
	pl.Brightness = 1.45
	pl.Range = 28
	pl.Shadows = false
	pl.Parent = lamp

	local qm = buildOutpostNpc(
		m,
		"outpost_quartermaster",
		Vector3.new(-526.0, 180.0, -220.4 + OUTPOST_Z_SHIFT),
		180,
		Color3.fromRGB(82, 62, 48),
		Color3.fromRGB(46, 42, 40),
		Color3.fromRGB(238, 208, 180),
		Color3.fromRGB(94, 52, 48),
		Color3.fromRGB(218, 224, 232),
		"Lantern"
	)

	m.Parent = parent
	return qm
end

-- ============================================================================
-- MASTER MOUNTAIN, ROCK-CLIMB PUZZLES, ENEMY ARENAS & OUTPOST ENTRYPOINT
-- ============================================================================
function MountainBuilder.Build(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder): MountainBuildResult
	local mtn = Instance.new("Model")
	mtn.Name = "ColossalWesternMountainRange"
	mtn.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Persistent lightweight skyline massif so the colossal 368-stud peaks NEVER stream out from The Prairie!
	local skylineMtn = Instance.new("Model")
	skylineMtn.Name = "MountainSkylineMassif"
	skylineMtn.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	skylineMtn.Parent = terrainFolder

	local bedPrompts: { [string]: ProximityPrompt } = {}
	local outpostNpcs: { OutpostNpcRef } = {}

	-- ========================================================================
	-- 1. COLOSSAL MULTI-TIER MOUNTAIN MASSIF (368 Studs High, 900+ Studs Wide!)
	--    Strictly clears Dead Man's Grotto (X=-358..-192, Y=14..49, Z=-64..64)
	-- ========================================================================
	makePart(mtn, "WestMtnSeamPlugS", Vector3.new(178, 29.2, 56), CFrame.new(-305, 35.6, 90), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "WestMtnSeamPlugN", Vector3.new(178, 25.2, 48), CFrame.new(-305, 37.6, -86), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "WestMtnRearCore", Vector3.new(72, 54, 240), CFrame.new(-392, 24, 0), MTN_SLATE_DARK, Enum.Material.Slate)

	-- Central Skyline Peaks ABOVE Dead Man's Grotto Roof (strictly clear of Arena 1/2/3 & Climb 2/3!)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier1", -415, -222, -66, 112, 49.0, 74.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier2", -318, -258, -66, 86, 74.0, 108.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier3", -476, -424, -74, 10, 74.0, 158.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier4", -476, -430, -64, 4, 158.0, 216.0, COLD_SNOW, MTN_PEAK)

	-- Towering Northern Mountain Range Wings (strictly East/North of shifted Outpost Courtyard Z=-360..-222!)
	buildSnowPlateau(skylineMtn, "MtnNorthBase", -445, -188, -495, -182, -2.0, 44.0, COLD_SNOW_SHADOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnNorthTier2", -474, -228, -475, -210, 44.0, 96.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnNorthTier3", -530, -276, -485, -362, 96.0, 156.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnNorthTier4", -620, -334, -475, -364, 156.0, 218.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnNorthSpirePeak", -680, -405, -468, -370, 218.0, 282.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnNorthCrown", -620, -470, -446, -384, 282.0, 316.0, COLD_SNOW, MTN_PEAK)

	-- Towering Southern Mountain Range Wings (Z = 66..455, rising to Y = 368!)
	buildSnowPlateau(skylineMtn, "MtnSouthBase", -445, -188, 66, 445, -2.0, 36.0, COLD_SNOW_SHADOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnSouthTier2", -490, -228, 120, 415, 36.0, 88.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSouthTier3", -560, -276, 160, 385, 88.0, 148.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnSouthTier4", -640, -342, 182, 352, 148.0, 212.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnSouthPeakHigh", -710, -412, 200, 316, 212.0, 272.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSouthCrownSpire", -660, -482, 222, 294, 272.0, 308.0, COLD_SNOW, MTN_PEAK)

	-- Colossal Far-West Mountain Spine Behind Ice Gauntlet & Mountain Outpost (X = -820..-656, Y = 176..368!)
	buildSnowPlateau(skylineMtn, "MtnFarWestWall", -820, -656, -480, 260, -2.0, 238.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnFarWestRidge", -830, -692, -420, 180, 238.0, 288.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnFarWestSummit", -798, -720, -290, 60, 288.0, 326.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSpireSouthPeakA", -618, -518, 230, 284, 308.0, 344.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSpireSouthPeakB", -596, -544, 242, 270, 344.0, 368.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnSpireNorthPeakA", -592, -496, -436, -396, 316.0, 348.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSpireCenterHorn", -780, -734, -195, -125, 326.0, 362.0, COLD_SNOW, MTN_PEAK)

	-- ========================================================================
	-- 2. ENLARGED COMBAT ARENAS & ROCKY CLIFF-CLIMBING PUZZLES (ZERO WEDGE RAMPS!)
	-- ========================================================================

	-- -------- CLIMB 1 (Y = 29 -> 44): Jagged Cold Trail Rock Scramble onto Enlarged Arena 1 --------
	buildSnowPlateau(terrainFolder, "WestShoulderButtress", -228, -188, -68, -38, 4.0, 44.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Winding rock-climb ledges (4..5 stud vertical hops + wall-climbable slate faces!)
	buildRockLedge(terrainFolder, "Climb1_RockA", -174, -42, 13, 10, 4.0, 33.5, 10, false)
	buildRockLedge(terrainFolder, "Climb1_RockB", -183, -50, 12, 10, 4.0, 38.0, -14, true)
	buildRockLedge(terrainFolder, "Climb1_RockC", -172, -59, 14, 11, 4.0, 42.0, 8, false)
	-- Puzzling East decoy rock spur (leads to scenic pine cliff perch; forces explorer to scan West!)
	buildRockLedge(terrainFolder, "Climb1_DecoyA", -160, -45, 10, 9, 4.0, 34.5, -18, true)
	buildRockLedge(terrainFolder, "Climb1_DecoyB", -154, -55, 10, 10, 4.0, 39.2, 22, false)
	buildStoneCairn(landmarksFolder, "Cairn_Climb1", Vector3.new(-174, 33.5, -42))

	-- Secondary rocky climb from North Windmill Meadow (Y = 10 -> 44, zero ramps!)
	buildRockLedge(terrainFolder, "NorthClimb_1", -176, -214, 14, 12, 4.0, 15.0, 12, false)
	buildRockLedge(terrainFolder, "NorthClimb_2", -164, -206, 13, 12, 4.0, 20.5, -15, true)
	buildRockLedge(terrainFolder, "NorthClimb_3", -174, -198, 14, 11, 4.0, 26.0, 8, false)
	buildRockLedge(terrainFolder, "NorthClimb_4", -184, -190, 13, 12, 4.0, 31.5, -10, true)
	buildRockLedge(terrainFolder, "NorthClimb_5", -170, -186, 15, 11, 4.0, 37.5, 14, false)
	buildRockLedge(terrainFolder, "NorthClimb_6", -158, -182, 14, 10, 4.0, 42.0, -8, true)

	-- ENLARGED ARENA 1: Lower Pine Shelf (138 x 114 studs! Ready for Ice Assassin spawns)
	buildSnowPlateau(terrainFolder, "MtnTerrace1_PineShelf", -280, -142, -182, -68, 4.0, 44.0, COLD_SNOW, MTN_SLATE_DARK)
	buildRockLedge(landmarksFolder, "Arena1_CoverRockA", -232, -124, 11, 9, 44.0, 49.5, 24, true)
	buildRockLedge(landmarksFolder, "Arena1_CoverRockB", -196, -146, 10, 8, 44.0, 48.2, -18, false)

	-- -------- CLIMB 2 (Y = 44 -> 74): Puzzling Zig-Zag Cliff Rock Wall onto Enlarged Arena 2 --------
	-- Main hidden winding North-West rocky cliff path (6 stepped grounded ledges, max 5.5 stud rise!)
	buildRockLedge(terrainFolder, "Climb2_RockA", -286, -112, 15, 14, 4.0, 49.0, -8, false)
	buildRockLedge(terrainFolder, "Climb2_RockB", -296, -128, 15, 14, 4.0, 54.2, 14, true)
	buildRockLedge(terrainFolder, "Climb2_RockC", -286, -146, 14, 14, 4.0, 59.4, -12, false)
	buildRockLedge(terrainFolder, "Climb2_RockD", -298, -162, 16, 14, 4.0, 64.6, 18, true)
	buildRockLedge(terrainFolder, "Climb2_RockE", -306, -146, 16, 14, 4.0, 69.5, -10, false)
	buildRockLedge(terrainFolder, "Climb2_RockF", -308, -128, 14, 16, 4.0, 72.8, 6, true)
	-- Puzzling South dead-end decoy crags (looks promising at first, ends at scenic icy spire!)
	buildRockLedge(terrainFolder, "Climb2_DecoyA", -286, -88, 14, 12, 4.0, 49.5, 16, true)
	buildRockLedge(terrainFolder, "Climb2_DecoyB", -298, -78, 14, 12, 4.0, 55.2, -20, false)
	buildRockLedge(terrainFolder, "Climb2_DecoyC", -294, -68, 12, 10, 4.0, 61.0, 10, true)
	buildStoneCairn(landmarksFolder, "Cairn_Climb2", Vector3.new(-286, 49.0, -112))

	-- ENLARGED ARENA 2: Glacier Ledge Battlefield (140 x 140 studs! Ready for Ice Assassin & Ice Golem)
	buildSnowPlateau(terrainFolder, "MtnTerrace2_GlacierLedge", -450, -310, -210, -70, 4.0, 74.0, COLD_SNOW, MTN_SLATE)
	buildAlpineCampfire(landmarksFolder, "MountainCampfire_2", Vector3.new(-344, 74.0, -106), true)
	buildGlacialCrystalCluster(landmarksFolder, "Arena2_IceCrystalA", Vector3.new(-418, 74.0, -168), 1.05, 32)
	buildGlacialCrystalCluster(landmarksFolder, "Arena2_IceCrystalB", Vector3.new(-356, 74.0, -176), 0.90, -48)
	buildFenceRun(natureFolder, Vector3.new(-312, 74.0, -108), Vector3.new(-312, 74.0, -76))

	-- -------- CLIMB 3 (Y = 74 -> 104): Sheer Canyon Cliff Crag Scramble onto Enlarged Arena 3 --------
	-- Strictly west of Dead Man's Grotto (X = -426..-368, Z = -70..+10), zig-zagging across rocky spires!
	buildRockLedge(terrainFolder, "Climb3_RockA", -388, -62, 16, 14, 4.0, 79.2, 10, false)
	buildRockLedge(terrainFolder, "Climb3_RockB", -404, -50, 15, 14, 4.0, 84.4, -14, true)
	buildRockLedge(terrainFolder, "Climb3_RockC", -384, -36, 16, 14, 4.0, 89.6, 12, false)
	buildRockLedge(terrainFolder, "Climb3_RockD", -400, -22, 16, 14, 4.0, 94.8, -16, true)
	buildRockLedge(terrainFolder, "Climb3_RockE", -412, -8, 16, 14, 4.0, 99.6, 8, false)
	buildRockLedge(terrainFolder, "Climb3_RockF", -398, 4, 18, 14, 4.0, 102.8, -6, true)
	-- Puzzling East cliff-edge decoy ledges overlooking the tiny village far below!
	buildRockLedge(terrainFolder, "Climb3_DecoyA", -372, -52, 12, 11, 4.0, 79.5, -22, true)
	buildRockLedge(terrainFolder, "Climb3_DecoyB", -368, -38, 11, 11, 4.0, 85.0, 18, false)
	buildStoneCairn(landmarksFolder, "Cairn_Climb3", Vector3.new(-388, 79.2, -62))

	-- ENLARGED ARENA 3: Skyridge Overlook Arena (150 x 150 studs! Wide open combat terrace under Stone Arch)
	buildSnowPlateau(terrainFolder, "MtnTerrace3_Skyridge", -470, -320, 10, 160, 52.0, 104.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Solid deep support strictly outside Dead Man's Grotto (X < -360 & Z > 66)
	makePart(mtn, "SkyridgeSupportW", Vector3.new(108, 56, 150), CFrame.new(-416, 25, 85), MTN_SLATE_DARK, Enum.Material.Slate)
	-- Iconic Skyridge Stone Archway
	makePart(mtn, "SkyridgeArchW", Vector3.new(7.5, 24, 7.5), CFrame.new(-422, 116, 36), MTN_SLATE_DARK, Enum.Material.Slate)
	makePart(mtn, "SkyridgeArchE", Vector3.new(7.5, 24, 7.5), CFrame.new(-372, 116, 36), MTN_SLATE_DARK, Enum.Material.Slate)
	makePart(mtn, "SkyridgeArchTop", Vector3.new(58, 6.5, 8.6), CFrame.new(-397, 129.5, 36), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "SkyridgeArchSnow", Vector3.new(59, 1.8, 9.2), CFrame.new(-397, 133.4, 36), COLD_SNOW, Enum.Material.Snow)
	buildAlpineCampfire(landmarksFolder, "MountainCampfire_3", Vector3.new(-360, 104.0, 62), true)
	buildGlacialCrystalCluster(landmarksFolder, "Arena3_IceCrystalA", Vector3.new(-440, 104.0, 128), 1.15, -24)
	buildGlacialCrystalCluster(landmarksFolder, "Arena3_IceCrystalB", Vector3.new(-348, 104.0, 134), 0.95, 40)
	buildFenceRun(natureFolder, Vector3.new(-322, 104.0, 22), Vector3.new(-322, 104.0, 148))

	-- -------- CLIMB 4 (Y = 104 -> 142): Epic 7-Ledge Alpine Crag Puzzle up to Snow Bridgehead --------
	buildRockLedge(terrainFolder, "Climb4_RockA", -478, 68, 16, 14, -2.0, 109.5, 12, false)
	buildRockLedge(terrainFolder, "Climb4_RockB", -490, 86, 16, 14, -2.0, 115.0, -16, true)
	buildRockLedge(terrainFolder, "Climb4_RockC", -506, 98, 16, 15, -2.0, 120.4, 10, false)
	buildRockLedge(terrainFolder, "Climb4_RockD", -520, 82, 16, 15, -2.0, 125.8, -14, true)
	buildRockLedge(terrainFolder, "Climb4_RockE", -510, 62, 16, 14, -2.0, 131.2, 18, false)
	buildRockLedge(terrainFolder, "Climb4_RockF", -526, 72, 16, 15, -2.0, 136.6, -8, true)
	buildRockLedge(terrainFolder, "Climb4_RockG", -534, 86, 16, 16, -2.0, 140.8, 4, false)
	-- Puzzling North decoy ledge hitting a tall sheer ice-crusted rock wall (guides explorer South!)
	buildRockLedge(terrainFolder, "Climb4_DecoyA", -482, 46, 14, 12, -2.0, 110.0, -18, true)
	buildRockLedge(terrainFolder, "Climb4_DecoyB", -498, 38, 14, 12, -2.0, 115.8, 15, false)
	buildRockLedge(terrainFolder, "Climb4_DecoyBlocker", -516, 36, 16, 22, 104.0, 146.0, 6, true)
	buildStoneCairn(landmarksFolder, "Cairn_Climb4", Vector3.new(-478, 109.5, 68))

	-- -------- DRAMATIC SNOW BRIDGE & HUGE FROZEN GAUNTLET ARENA (Y = 142.0!) --------
	-- Bridge South Approach Pad (Campfire recovery before crossing Snow Bridge!)
	buildSnowPlateau(terrainFolder, "BridgeSouthPad", -602, -532, 58, 116, -2.0, 142.0, COLD_SNOW, MTN_SLATE_DARK)
	buildAlpineCampfire(landmarksFolder, "MountainCampfire_4", Vector3.new(-584, 142.0, 92), true)
	buildFenceRun(natureFolder, Vector3.new(-600, 142.0, 60), Vector3.new(-576, 142.0, 60))
	buildFenceRun(natureFolder, Vector3.new(-554, 142.0, 60), Vector3.new(-534, 142.0, 60))

	-- REAL ELEVATED SNOW BRIDGE spanning cleanly across a 44-stud frosty chasm (Z = 14..58, X = -574..-556)!
	local bridgeM = Instance.new("Model")
	bridgeM.Name = "MountainSnowBridge"
	bridgeM.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	makePart(bridgeM, "BridgeDeck", Vector3.new(18, 1.1, 46), CFrame.new(-565, 141.7, 36), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	-- Crossbeams & snow patches dusted across the timber bridge deck
	for bz = 18, 54, 6 do
		makePart(bridgeM, "BridgeBeam", Vector3.new(19.2, 0.7, 1.2), CFrame.new(-565, 140.9, bz), TIMBER_DARK, Enum.Material.Wood)
	end
	makePart(bridgeM, "BridgeSnowA", Vector3.new(6.5, 0.25, 11.0), CFrame.new(-570, 142.32, 26) * CFrame.Angles(0, 0.12, 0), COLD_SNOW, Enum.Material.Snow, false)
	makePart(bridgeM, "BridgeSnowB", Vector3.new(5.8, 0.25, 13.0), CFrame.new(-560, 142.32, 44) * CFrame.Angles(0, -0.15, 0), COLD_SNOW, Enum.Material.Snow, false)
	-- Deep stone bridge support piers dropping down into the snowy ravine
	for _, pierZ in { 24, 48 } do
		makePart(bridgeM, "BridgePierW", Vector3.new(3.2, 54, 3.6), CFrame.new(-572.2, 114, pierZ), STONE_FORT_DARK, Enum.Material.Cobblestone)
		makePart(bridgeM, "BridgePierE", Vector3.new(3.2, 54, 3.6), CFrame.new(-557.8, 114, pierZ), STONE_FORT_DARK, Enum.Material.Cobblestone)
	end
	buildFenceRun(bridgeM, Vector3.new(-573.8, 142.2, 14), Vector3.new(-573.8, 142.2, 58))
	buildFenceRun(bridgeM, Vector3.new(-556.2, 142.2, 14), Vector3.new(-556.2, 142.2, 58))
	bridgeM.Parent = landmarksFolder

	-- HUGE ARENA 4 IMMEDIATELY AFTER THE SNOW BRIDGE: Frozen Glacier Gauntlet (176 x 128 studs!! Ice Golem & Ice Assassin Arena!)
	buildSnowPlateau(terrainFolder, "IceGauntletArena", -656, -480, -114, 14, -2.0, 142.0, COLD_SNOW, MTN_SLATE)
	-- Thematic glacial ice crystal clusters & ancient stone battle pillars framing the perimeter (leaving huge center open!)
	buildGlacialCrystalCluster(landmarksFolder, "GauntletIce_NW", Vector3.new(-634, 142.0, -90), 1.45, 22)
	buildGlacialCrystalCluster(landmarksFolder, "GauntletIce_NE", Vector3.new(-500, 142.0, -92), 1.35, -35)
	buildGlacialCrystalCluster(landmarksFolder, "GauntletIce_SW", Vector3.new(-636, 142.0, -12), 1.30, 54)
	buildGlacialCrystalCluster(landmarksFolder, "GauntletIce_SE", Vector3.new(-502, 142.0, -14), 1.25, -18)
	buildGlacialCrystalCluster(landmarksFolder, "GauntletIce_W", Vector3.new(-642, 142.0, -52), 1.50, 8)
	buildGlacialCrystalCluster(landmarksFolder, "GauntletIce_E", Vector3.new(-496, 142.0, -52), 1.40, -62)
	-- Weathered sunken stone battle-ring tiles marking the grand Ice Golem / Ice Assassin fighting floor
	for idx, tile in {
		{ -565, -52, 28, 28, 0 },
		{ -596, -52, 14, 16, 12 },
		{ -534, -52, 14, 16, -12 },
		{ -565, -20, 16, 14, 6 },
		{ -565, -84, 16, 14, -6 },
	} do
		makePart(
			landmarksFolder,
			"GauntletArenaSlab_" .. tostring(idx),
			Vector3.new(tile[3], 0.28, tile[4]),
			CFrame.new(tile[1], 142.08, tile[2]) * CFrame.Angles(0, math.rad(tile[5]), 0),
			STONE_FORT,
			Enum.Material.Slate,
			false
		)
	end
	-- Broken ancient stone columns around the outer combat ring for Ice Assassin dodge/cover play
	for idx, colPos in {
		{ x = -606, z = -76, h = 11.5 },
		{ x = -524, z = -76, h = 9.0 },
		{ x = -608, z = -26, h = 8.5 },
		{ x = -522, z = -26, h = 10.5 },
	} do
		makePart(landmarksFolder, "GauntletPillar_" .. tostring(idx), Vector3.new(4.2, colPos.h, 4.2), CFrame.new(colPos.x, 142.0 + colPos.h * 0.5, colPos.z), STONE_FORT_DARK, Enum.Material.Cobblestone)
		makePart(landmarksFolder, "GauntletPillarSnow_" .. tostring(idx), Vector3.new(4.5, 0.9, 4.5), CFrame.new(colPos.x, 142.0 + colPos.h + 0.4, colPos.z), COLD_SNOW, Enum.Material.Snow)
	end
	buildFenceRun(natureFolder, Vector3.new(-652, 142.0, 12), Vector3.new(-576, 142.0, 12))
	buildFenceRun(natureFolder, Vector3.new(-554, 142.0, 12), Vector3.new(-484, 142.0, 12))

	-- -------- CLIMB 5 (Y = 142 -> 176): FINAL PUZZLING GORGE ROCK-CLIMB THROUGH OVERHANGING ARCH (Photo 4!) --------
	-- Towering Gorge Cliff Walls framing a 58-stud-wide rocky canyon (Z = -176..-114)
	buildSnowPlateau(terrainFolder, "OutpostGorgeWallW", -656, -594, -176, -114, 142.0, 246.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(terrainFolder, "OutpostGorgeWallE", -536, -472, -176, -114, 142.0, 242.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Wide Outer Cliffs framing the Outpost Approach Clearing (Z = -226..-176.5)
	buildSnowPlateau(terrainFolder, "OutpostApproachCliffW", -672, -632, -226, -176.5, 142.0, 246.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(terrainFolder, "OutpostApproachCliffE", -498, -448, -226, -176.5, 142.0, 242.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Massive overhanging rock bridge spanning the gorge at Z = -160..-136 (clear 38-stud vertical opening!)
	makePart(mtn, "GorgeArchMain", Vector3.new(72, 22, 26), CFrame.new(-565, 224, -148), MTN_SLATE_DARK, Enum.Material.Slate)
	makePart(mtn, "GorgeArchDropL", Vector3.new(16, 14, 24), CFrame.new(-584, 210, -148), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "GorgeArchDropR", Vector3.new(16, 14, 24), CFrame.new(-546, 210, -148), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "GorgeArchSnow", Vector3.new(74, 2.5, 28), CFrame.new(-565, 236, -148), COLD_SNOW, Enum.Material.Snow)
	-- Twin giant silhouetted Snow Pines perched above the gorge archway (Photo 4!)
	buildSnowPine(natureFolder, Vector3.new(-598, 246.0, -158), 1.50)
	buildSnowPine(natureFolder, Vector3.new(-532, 242.0, -158), 1.45)

	-- Puzzling Zig-Zag Canyon Boulder Ascent (Y = 142 -> 176, ZERO ramps — climb East -> leap West under Arch -> crest North!)
	buildRockLedge(terrainFolder, "Climb5_RockA", -546, -120, 15, 13, 140.0, 147.2, -10, false)
	buildRockLedge(terrainFolder, "Climb5_RockB", -554, -132, 15, 13, 140.0, 152.5, 14, true)
	buildRockLedge(terrainFolder, "Climb5_RockC", -570, -138, 16, 13, 140.0, 157.8, -12, false)
	buildRockLedge(terrainFolder, "Climb5_RockD", -582, -150, 15, 14, 140.0, 163.0, 16, true)
	buildRockLedge(terrainFolder, "Climb5_RockE", -566, -158, 16, 13, 140.0, 168.2, -8, false)
	buildRockLedge(terrainFolder, "Climb5_RockF", -554, -168, 16, 13, 140.0, 173.0, 10, true)
	-- West-side decoy rocky perch (forces explorer to spot the East start or cross mid-gorge!)
	buildRockLedge(terrainFolder, "Climb5_DecoyA", -584, -122, 14, 12, 140.0, 147.8, 18, true)
	buildRockLedge(terrainFolder, "Climb5_DecoyB", -586, -134, 12, 11, 140.0, 153.2, -15, false)
	buildStoneCairn(landmarksFolder, "Cairn_Climb5", Vector3.new(-546, 147.2, -120))

	-- ========================================================================
	-- 3. MOUNTAIN OUTPOST APPROACH & FRONT FORTIFICATION (Y = 176.0, PHOTO 4!)
	-- ========================================================================
	buildSnowPlateau(terrainFolder, "MountainOutpostBase", -652, -476, -286 + OUTPOST_Z_SHIFT, -102 + OUTPOST_Z_SHIFT, -2.0, 176.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(terrainFolder, "OutpostCliffEast", -475.5, -422.5, -296 + OUTPOST_Z_SHIFT, -138 + OUTPOST_Z_SHIFT, 142.5, 244.5, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(terrainFolder, "OutpostCliffNorth", -668, -422, -330 + OUTPOST_Z_SHIFT, -284 + OUTPOST_Z_SHIFT, 142.0, 258.0, COLD_SNOW, MTN_SLATE_DARK)

	local frontModel = Instance.new("Model")
	frontModel.Name = "MountainOutpostFrontGate"
	frontModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local function buildPalisadeWing(startX: number, endX: number, zPos: number)
		local step = 2.0
		local idx = 0
		local x = startX
		while x <= endX do
			idx += 1
			local tiltZ = if idx % 2 == 0 then math.rad(14) else math.rad(-12)
			local tiltX = math.rad(18)
			local h = 5.4 + (idx % 3) * 0.9
			makePart(
				frontModel,
				"PalisadeStake",
				Vector3.new(1.15, h, 1.15),
				CFrame.new(x, 176.0 + h * 0.45, zPos) * CFrame.Angles(tiltX, 0, tiltZ),
				TIMBER_DARK,
				Enum.Material.Wood
			)
			x += step
		end
		makePart(frontModel, "PalisadeCrossbar", Vector3.new(math.abs(endX - startX) + 1.5, 0.75, 0.75), CFrame.new((startX + endX) * 0.5, 178.4, zPos - 0.5), TIMBER_WEATHERED, Enum.Material.Wood)
	end
	buildPalisadeWing(-596, -574, -132 + OUTPOST_Z_SHIFT)
	buildPalisadeWing(-556, -534, -132 + OUTPOST_Z_SHIFT)

	makePart(frontModel, "GateBrazierPost", Vector3.new(1.4, 4.4, 1.4), CFrame.new(-576.5, 178.2, -129.5 + OUTPOST_Z_SHIFT), STONE_FORT_DARK, Enum.Material.Cobblestone)
	local gateEmber = makePart(frontModel, "GateBrazierFlame", Vector3.new(1.2, 0.7, 1.2), CFrame.new(-576.5, 180.7, -129.5 + OUTPOST_Z_SHIFT), Color3.fromRGB(255, 134, 34), Enum.Material.Neon, false)
	local gf = Instance.new("Fire")
	gf.Size = 3.2
	gf.Heat = 4.0
	gf.Color = Color3.fromRGB(255, 138, 28)
	gf.SecondaryColor = Color3.fromRGB(255, 220, 84)
	gf.Parent = gateEmber
	local gpl = Instance.new("PointLight")
	gpl.Color = Color3.fromRGB(255, 146, 52)
	gpl.Brightness = 2.1
	gpl.Range = 28
	gpl.Shadows = false
	gpl.Parent = gateEmber
	CollectionService:AddTag(gpl, "PilgrammedWarmFlame")

	local wallZ = -148 + OUTPOST_Z_SHIFT
	makePart(frontModel, "FortWallLeftOuter", Vector3.new(54, 22, 6.5), CFrame.new(-605, 187, wallZ), STONE_FORT, Enum.Material.Cobblestone)
	makePart(frontModel, "FortWallRightOuter", Vector3.new(54, 22, 6.5), CFrame.new(-525, 187, wallZ), STONE_FORT, Enum.Material.Cobblestone)
	makePart(frontModel, "FortWallSnowL", Vector3.new(55, 1.4, 7.0), CFrame.new(-605, 198.6, wallZ), COLD_SNOW, Enum.Material.Snow)
	makePart(frontModel, "FortWallSnowR", Vector3.new(55, 1.4, 7.0), CFrame.new(-525, 198.6, wallZ), COLD_SNOW, Enum.Material.Snow)
	makePart(frontModel, "GatePillarL", Vector3.new(8.0, 28.0, 8.2), CFrame.new(-574, 190, wallZ), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(frontModel, "GatePillarR", Vector3.new(8.0, 28.0, 8.2), CFrame.new(-556, 190, wallZ), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(frontModel, "GateHeader", Vector3.new(28.0, 7.5, 8.6), CFrame.new(-565, 198.2, wallZ), STONE_FORT, Enum.Material.Slate)
	makePart(frontModel, "GateCrown", Vector3.new(18.0, 4.5, 9.0), CFrame.new(-565, 204.2, wallZ), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(frontModel, "GateCrownSnow", Vector3.new(18.6, 1.4, 9.4), CFrame.new(-565, 207.1, wallZ), COLD_SNOW, Enum.Material.Snow)
	local gateSign = makePart(frontModel, "OutpostGateSign", Vector3.new(13.5, 2.4, 0.45), CFrame.new(-565, 196.4, wallZ + 4.6), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(gateSign, Enum.NormalId.Back, "MOUNTAIN OUTPOST", Color3.fromRGB(238, 248, 255))
	frontModel.Parent = landmarksFolder

	-- ========================================================================
	-- 4. INSIDE MOUNTAIN OUTPOST COURTYARD (Y = 176.0, PHOTO 5!)
	-- ========================================================================
	local courtModel = Instance.new("Model")
	courtModel.Name = "MountainOutpostCourtyard"
	courtModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	for idx, plank in {
		{ -565, -156, 12, 9, 0 },
		{ -572, -166, 11, 7, 4 },
		{ -554, -168, 12, 7, -3 },
		{ -564, -177, 14, 7, 2 },
		{ -582, -184, 15, 7, -4 },
		{ -598, -190, 14, 8, 2 },
		{ -578, -198, 13, 8, -2 },
		{ -582, -210, 14, 10, 0 },
		{ -546, -184, 14, 7, 5 },
		{ -532, -196, 13, 8, -3 },
		{ -526, -204, 12, 7, 0 },
		{ -524, -174, 24, 7, 0 },
	} do
		makePart(
			courtModel,
			"SnowPlank_" .. tostring(idx),
			Vector3.new(plank[3], 0.52, plank[4]),
			CFrame.new(plank[1], 176.22, plank[2] + OUTPOST_Z_SHIFT) * CFrame.Angles(0, math.rad(plank[5]), 0),
			if idx % 2 == 0 then TIMBER_WEATHERED else TIMBER_PLANK,
			Enum.Material.WoodPlanks
		)
	end

	buildAlpineCampfire(courtModel, "OutpostCentralHearth", Vector3.new(-565, 176.0, -186 + OUTPOST_Z_SHIFT), true)
	buildSnowPine(courtModel, Vector3.new(-552, 176.0, -206 + OUTPOST_Z_SHIFT), 1.38)

	local forgeCF = CFrame.new(-614, 176.0, -194 + OUTPOST_Z_SHIFT) * CFrame.Angles(0, math.rad(82), 0)
	makePart(courtModel, "OutpostForgePad", Vector3.new(13, 0.35, 11), forgeCF * CFrame.new(0, 0.16, 0), STONE_FORT, Enum.Material.Cobblestone)
	makePart(courtModel, "AnvilBase", Vector3.new(2.2, 1.3, 1.5), forgeCF * CFrame.new(0, 1.0, -1.2), Color3.fromRGB(54, 58, 66), Enum.Material.Metal)
	makePart(courtModel, "AnvilTop", Vector3.new(3.5, 0.78, 1.5), forgeCF * CFrame.new(0, 2.05, -1.2), Color3.fromRGB(76, 82, 92), Enum.Material.Metal)
	makePart(courtModel, "OutpostForgeHearth", Vector3.new(3.0, 2.4, 3.0), forgeCF * CFrame.new(-3.4, 1.5, -1.4), STONE_FORT_DARK, Enum.Material.Cobblestone)
	local ofCoal = makePart(courtModel, "OutpostForgeCoal", Vector3.new(2.2, 0.45, 2.2), forgeCF * CFrame.new(-3.4, 2.75, -1.4), Color3.fromRGB(255, 124, 30), Enum.Material.Neon, false)
	local ofFire = Instance.new("Fire")
	ofFire.Size = 2.6
	ofFire.Heat = 3.5
	ofFire.Parent = ofCoal
	local ofLight = Instance.new("PointLight")
	ofLight.Color = Color3.fromRGB(255, 152, 58)
	ofLight.Brightness = 1.5
	ofLight.Range = 22
	ofLight.Shadows = false
	ofLight.Parent = ofCoal
	CollectionService:AddTag(ofLight, "PilgrammedWarmFlame")
	makePart(courtModel, "OutpostCrate1", Vector3.new(2.8, 2.8, 2.8), CFrame.new(-624, 177.4, -184 + OUTPOST_Z_SHIFT), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(courtModel, "OutpostCrate2", Vector3.new(2.4, 2.4, 2.4), CFrame.new(-621, 177.2, -181 + OUTPOST_Z_SHIFT) * CFrame.Angles(0, 0.35, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(courtModel, "OutpostCrate3", Vector3.new(2.6, 2.6, 2.6), CFrame.new(-572, 177.3, -215 + OUTPOST_Z_SHIFT), TIMBER_DARK, Enum.Material.WoodPlanks)

	table.insert(
		outpostNpcs,
		buildOutpostNpc(
			courtModel,
			"outpost_smith",
			Vector3.new(-614.0, 179.4, -196.2 + OUTPOST_Z_SHIFT),
			-8,
			Color3.fromRGB(68, 74, 84),
			Color3.fromRGB(42, 44, 52),
			Color3.fromRGB(232, 200, 172),
			Color3.fromRGB(84, 90, 100),
			Color3.fromRGB(118, 72, 44),
			"Hammer"
		)
	)
	table.insert(
		outpostNpcs,
		buildOutpostNpc(
			courtModel,
			"outpost_scout",
			Vector3.new(-569.5, 179.2, -211.0 + OUTPOST_Z_SHIFT),
			-162,
			Color3.fromRGB(58, 76, 86),
			Color3.fromRGB(36, 42, 48),
			Color3.fromRGB(238, 212, 184),
			Color3.fromRGB(44, 56, 66),
			Color3.fromRGB(204, 224, 236),
			"Lantern"
		)
	)

	local lodgeBedPrompt, lodgeNpcs = buildOutpostLodge(courtModel)
	bedPrompts["mountain_outpost_bed"] = lodgeBedPrompt
	for _, npcRef in lodgeNpcs do
		table.insert(outpostNpcs, npcRef)
	end
	table.insert(outpostNpcs, buildOutpostCabin(courtModel))

	courtModel.Parent = landmarksFolder

	-- ========================================================================
	-- 5. SKYLINE & PERIMETER 5-TIER SNOW PINES (Keeping Arena Centers Open!)
	-- ========================================================================
	local pineCoords: { { x: number, y: number, z: number, sc: number } } = {
		-- Arena 1 Perimeter Pines
		{ x = -268, y = 44.0, z = -170, sc = 1.15 },
		{ x = -152, y = 44.0, z = -168, sc = 1.15 },
		{ x = -264, y = 44.0, z = -78, sc = 1.10 },
		-- Arena 2 Perimeter Pines
		{ x = -438, y = 74.0, z = -196, sc = 1.25 },
		{ x = -324, y = 74.0, z = -198, sc = 1.20 },
		{ x = -436, y = 74.0, z = -82, sc = 1.15 },
		-- Arena 3 Perimeter Pines
		{ x = -456, y = 104.0, z = 144, sc = 1.30 },
		{ x = -336, y = 104.0, z = 146, sc = 1.20 },
		{ x = -454, y = 104.0, z = 24, sc = 1.15 },
		-- Bridgehead & Arena 4 Perimeter Pines
		{ x = -594, y = 142.0, z = 106, sc = 1.25 },
		{ x = -542, y = 142.0, z = 104, sc = 1.20 },
		{ x = -646, y = 142.0, z = -104, sc = 1.35 },
		{ x = -490, y = 142.0, z = -104, sc = 1.30 },
		{ x = -646, y = 142.0, z = 4, sc = 1.25 },
		{ x = -490, y = 142.0, z = 4, sc = 1.25 },
		-- Outpost Courtyard Perimeter Pines
		{ x = -628, y = 176.0, z = -256 + OUTPOST_Z_SHIFT, sc = 1.25 },
		{ x = -504, y = 176.0, z = -254 + OUTPOST_Z_SHIFT, sc = 1.20 },
		{ x = -618, y = 176.0, z = -124 + OUTPOST_Z_SHIFT, sc = 1.15 },
		{ x = -516, y = 176.0, z = -124 + OUTPOST_Z_SHIFT, sc = 1.15 },
		-- Colossal Skyline Ridge Pines visible from Havenbrook Village & The Prairie!
		{ x = -246, y = 74.0, z = -54, sc = 1.30 },
		{ x = -252, y = 74.0, z = 54, sc = 1.35 },
		{ x = -286, y = 108.0, z = -56, sc = 1.45 },
		{ x = -284, y = 108.0, z = 44, sc = 1.50 },
		{ x = -448, y = 216.0, z = -42, sc = 1.65 },
		{ x = -462, y = 216.0, z = -12, sc = 1.70 },
		{ x = -248, y = 96.0, z = -256, sc = 1.35 },
		{ x = -268, y = 96.0, z = -348, sc = 1.40 },
		{ x = -318, y = 156.0, z = -388, sc = 1.55 },
		{ x = -348, y = 156.0, z = -442, sc = 1.50 },
		{ x = -382, y = 218.0, z = -402, sc = 1.65 },
		{ x = -442, y = 218.0, z = -438, sc = 1.70 },
		{ x = -456, y = 282.0, z = -412, sc = 1.80 },
		{ x = -530, y = 282.0, z = -430, sc = 1.75 },
		{ x = -248, y = 88.0, z = 178, sc = 1.35 },
		{ x = -268, y = 88.0, z = 258, sc = 1.45 },
		{ x = -254, y = 88.0, z = 342, sc = 1.35 },
		{ x = -312, y = 148.0, z = 206, sc = 1.55 },
		{ x = -342, y = 148.0, z = 294, sc = 1.50 },
		{ x = -386, y = 212.0, z = 238, sc = 1.65 },
		{ x = -452, y = 212.0, z = 304, sc = 1.70 },
		{ x = -466, y = 272.0, z = 252, sc = 1.80 },
		{ x = -542, y = 272.0, z = 266, sc = 1.75 },
	}
	for _, p in pineCoords do
		buildSnowPine(natureFolder, Vector3.new(p.x, p.y, p.z), p.sc)
	end

	-- Extra overhead snow canopies across open mountain arenas & open Outpost Courtyard (clear of Lodge/Cabin roofs!)
	for idx, spec in {
		{ pos = Vector3.new(-372, 108, -138), sz = Vector3.new(110, 2, 110) },
		{ pos = Vector3.new(-394, 138, 84), sz = Vector3.new(110, 2, 110) },
		{ pos = Vector3.new(-568, 174, -50), sz = Vector3.new(140, 2, 110) },
		{ pos = Vector3.new(-565, 212, -168 + OUTPOST_Z_SHIFT), sz = Vector3.new(86, 2, 42) },
	} do
		local snowBox = makePart(natureFolder, "MountainSnowCanopy_" .. tostring(idx), spec.sz, CFrame.new(spec.pos), COLD_SNOW, Enum.Material.SmoothPlastic, false, false)
		snowBox.Transparency = 1
		snowBox.CanQuery = false
		snowBox.CanTouch = false
		CollectionService:AddTag(snowBox, "ColdTrailSnowZone")
	end

	mtn.Parent = landmarksFolder
	return {
		bedPrompts = bedPrompts,
		outpostNpcs = outpostNpcs,
	}
end

return MountainBuilder
