--!strict
-- Colossal Pilgrammed-Style Mountain Massif, Multi-Leg Alpine Ascent & Mountain Outpost Builder:
--   - Towers 300+ studs high and 900+ studs wide behind Havenbrook Village so the village looks cozy & small at its foot (Photos 1 & 3)
--   - Long, adventurous 5-leg walkable climb from Cold Trail (Y=29) -> Pine Shelf (Y=44) -> Glacier Ledge (Y=74)
--     -> Skyridge Overlook (Y=104) -> Blizzard Pass (Y=142) -> Overhanging Gorge Arch -> Mountain Outpost (Y=176)!
--   - Authentic Mountain Outpost Front Palisade + Tall Stepped Stone Gatehouse (Photo 4)
--   - Enclosed Snowy Outpost Courtyard with Staggered Plank Walkways, Giant Center Pine, Outdoor Forge,
--     Enterable 2-Story Furnished Lodge (with 2F Respawn Bed), Enterable Furnished Cabin, & 5 Editable R6 NPCs (Photo 5)!
--   - Strictly preserves Dead Man's Grotto clearance (X=-358..-192, Y=14..49, Z=-64..64).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MountainOutpostDialogues = require(Shared:WaitForChild("MountainOutpostDialogues"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local MountainBuilder = {}

-- Alpine & Outpost Palette (eye-comfortable desaturated slate, frost snow, weathered timber)
local COLD_SNOW = Color3.fromRGB(204, 218, 226)
local COLD_SNOW_SHADOW = Color3.fromRGB(174, 194, 206)
local MTN_SLATE = Color3.fromRGB(78, 94, 108)
local MTN_SLATE_DARK = Color3.fromRGB(58, 72, 86)
local MTN_PEAK = Color3.fromRGB(96, 112, 126)
local TRAIL_FROST = Color3.fromRGB(116, 132, 144)
local STONE_FORT = Color3.fromRGB(98, 106, 116)
local STONE_FORT_DARK = Color3.fromRGB(68, 76, 86)
local PINE_TRUNK = Color3.fromRGB(58, 46, 40)
local PINE_NEEDLE = Color3.fromRGB(56, 88, 94)
local TIMBER_DARK = Color3.fromRGB(60, 44, 34)
local TIMBER_WEATHERED = Color3.fromRGB(82, 68, 56)
local TIMBER_PLANK = Color3.fromRGB(108, 82, 58)
local TIMBER_INTERIOR = Color3.fromRGB(128, 96, 66)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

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
	end
	makePart(
		parent,
		name .. "_Snow",
		Vector3.new(w + 0.8, capH, d + 0.8),
		CFrame.new(cx, yTop - capH * 0.5, cz),
		topCol or COLD_SNOW,
		Enum.Material.Snow,
		true,
		true
	)
end

-- Supported walkable snow-slate mountain ramp with solid cliff skirt underneath (never floats!)
local function buildMountainRamp(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yBaseSupport: number,
	yLow: number,
	yHigh: number,
	highDir: "+X" | "-X" | "+Z" | "-Z",
	col: Color3?,
	mat: Enum.Material?
)
	local dx = math.abs(x2 - x1)
	local dz = math.abs(z2 - z1)
	local dy = yHigh - yLow
	local cx = (x1 + x2) * 0.5
	local cz = (z1 + z2) * 0.5
	local cy = (yLow + yHigh) * 0.5

	if yLow > yBaseSupport + 0.5 then
		local supH = yLow - yBaseSupport
		local sup = makePart(
			parent,
			name .. "_Support",
			Vector3.new(dx, supH, dz),
			CFrame.new(cx, yBaseSupport + supH * 0.5, cz),
			MTN_SLATE_DARK,
			Enum.Material.Slate,
			true,
			true
		)
		sup:SetAttribute("IsCliffWall", true)
	end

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
	makeWedge(parent, name, size, CFrame.new(cx, cy, cz) * CFrame.Angles(0, rotY, 0), col or TRAIL_FROST, mat or Enum.Material.Slate)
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

-- Authentic 5-Tier Blocky Snow Pine Tree (Photos 1, 2, 3, 4, 5!)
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

-- Warm Glowing Alpine Campfire / Waypoint Beacon cutting through the blizzard!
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

local function buildSignpost(parent: Instance, name: string, pos: Vector3, yawDeg: number, frontTxt: string, backTxt: string)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, name .. "_Post", Vector3.new(0.55, 5.4, 0.55), cf * CFrame.new(0, 2.7, 0), TIMBER_DARK, Enum.Material.Wood)
	local board = makePart(parent, name .. "_Board", Vector3.new(7.4, 1.85, 0.42), cf * CFrame.new(0, 4.7, 0), TIMBER_PLANK, Enum.Material.WoodPlanks, false)
	attachSignLabel(board, Enum.NormalId.Front, frontTxt, Color3.fromRGB(238, 248, 255))
	attachSignLabel(board, Enum.NormalId.Back, backTxt, Color3.fromRGB(255, 232, 186))
end

-- Authentic Pilgrammed Cross-Pane Window (`+` mullions cleanly layered proud of the frame — exact Photo 5!)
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
	-- Iconic crisp `+` mullions sitting cleanly in front of the warm glass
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

	-- Crisp eyes + warm winter hood/helm & scarf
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
	prompt.Parent = torso

	m.PrimaryPart = hrp
	m.Parent = parent
	return {
		npcId = npcId,
		root = hrp,
		prompt = prompt,
	}
end

-- ============================================================================
-- ENTERABLE 2-STORY MOUNTAIN OUTPOST LODGE (Photo 5 Center-Left House + Interior!)
-- ============================================================================
local function buildOutpostLodge(parent: Instance): (ProximityPrompt, { OutpostNpcRef })
	local m = Instance.new("Model")
	m.Name = "MountainOutpostLodge"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local basePos = Vector3.new(-584, 176.0, -232)
	local cf = CFrame.new(basePos)
	local w, d = 34, 26
	local f1H = 11.4
	local f2H = 10.6
	local totalH = f1H + f2H
	local wallMidY = 0.8 + totalH * 0.5
	local roofY = 0.8 + totalH

	-- Stone foundation & warm wooden Floor 1 (top Y = 176.9)
	makePart(m, "Foundation", Vector3.new(w + 2.2, 0.85, d + 2.2), cf * CFrame.new(0, 0.42, 0), STONE_FORT_DARK, Enum.Material.Cobblestone)
	makePart(m, "Floor1Wood", Vector3.new(w - 0.8, 0.25, d - 0.8), cf * CFrame.new(0, 0.9, 0), TIMBER_INTERIOR, Enum.Material.WoodPlanks)

	-- Exterior Walls (Back -Z, West -X, East +X)
	makePart(m, "WallBack", Vector3.new(w, totalH, 1.1), cf * CFrame.new(0, wallMidY, -d * 0.5 + 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallWest", Vector3.new(1.1, totalH, d), cf * CFrame.new(-w * 0.5 + 0.55, wallMidY, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallEast", Vector3.new(1.1, totalH, d), cf * CFrame.new(w * 0.5 - 0.55, wallMidY, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)

	-- South Front Wall (+Z) with warm open 7.4x8.6 doorway (Photo 5 glowing lodge entrance!)
	local doorW = 7.4
	local doorH = 8.6
	local sideW = (w - doorW) * 0.5
	makePart(m, "WallFrontL", Vector3.new(sideW, totalH, 1.1), cf * CFrame.new(-(w * 0.5 - sideW * 0.5), wallMidY, d * 0.5 - 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "WallFrontR", Vector3.new(sideW, totalH, 1.1), cf * CFrame.new(w * 0.5 - sideW * 0.5, wallMidY, d * 0.5 - 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	local aboveH = totalH - doorH
	makePart(m, "WallFrontTop", Vector3.new(doorW + 0.4, aboveH, 1.1), cf * CFrame.new(0, 0.8 + doorH + aboveH * 0.5, d * 0.5 - 0.55), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(m, "DoorHeader", Vector3.new(doorW + 1.6, 0.9, 1.5), cf * CFrame.new(0, 0.8 + doorH + 0.35, d * 0.5 - 0.4), TIMBER_DARK, Enum.Material.Wood)

	-- Corner beams, story divider & Photo-5 iconic `+` cross-pane windows!
	makePart(m, "StoryBeam", Vector3.new(w + 1.4, 0.9, d + 1.4), cf * CFrame.new(0, 12.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	for _, cx in { -w * 0.5 + 0.25, w * 0.5 - 0.25 } do
		for _, cz in { -d * 0.5 + 0.25, d * 0.5 - 0.25 } do
			makePart(m, "CornerTimber", Vector3.new(1.15, totalH + 0.5, 1.15), cf * CFrame.new(cx, wallMidY, cz), TIMBER_DARK, Enum.Material.Wood)
		end
	end
	-- Front Floor 2 twin `+` windows + Floor 1 flanking windows (exact Photo 5 facade!)
	addCrossPaneWindow(m, "WinF2_L", cf * CFrame.new(-7.5, 16.8, d * 0.5 + 0.1), 4.0, 3.8, true)
	addCrossPaneWindow(m, "WinF2_R", cf * CFrame.new(7.5, 16.8, d * 0.5 + 0.1), 4.0, 3.8, true)
	addCrossPaneWindow(m, "WinF1_L", cf * CFrame.new(-10.5, 5.8, d * 0.5 + 0.1), 3.6, 3.2, true)
	addCrossPaneWindow(m, "WinF1_R", cf * CFrame.new(10.5, 5.8, d * 0.5 + 0.1), 3.6, 3.2, true)
	addCrossPaneWindow(m, "WinSideE", cf * CFrame.new(w * 0.5 + 0.1, 16.8, 0) * CFrame.Angles(0, math.rad(90), 0), 4.0, 3.6, true)

	-- Heavy Snow-Blanketed Slate Roof + Stone Chimney (solid ceiling so snow never falls indoors!)
	makePart(m, "RoofEave", Vector3.new(w + 2.6, 1.0, d + 2.6), cf * CFrame.new(0, roofY + 0.4, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "RoofDeck", Vector3.new(w + 2.2, 1.8, d + 2.2), cf * CFrame.new(0, roofY + 1.6, 0), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(m, "RoofSnowA", Vector3.new(w + 2.4, 1.5, d + 2.4), cf * CFrame.new(0, roofY + 3.0, 0), COLD_SNOW, Enum.Material.Snow)
	makePart(m, "RoofSnowB", Vector3.new(w - 4.0, 1.3, d - 4.0), cf * CFrame.new(0, roofY + 4.3, 0), COLD_SNOW, Enum.Material.Snow)
	makePart(m, "LodgeChimney", Vector3.new(4.2, 30.0, 4.2), cf * CFrame.new(6.0, 16.0, -d * 0.5 - 0.5), STONE_FORT_DARK, Enum.Material.Cobblestone)

	-- FLOOR 1 COZY INTERIOR: Roaring Stone Fireplace, War Table, Benches, Bookshelf, Crates, Chandelier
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

	-- Long War Table + Benches + Map Scroll + Warm Overhead Lantern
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

	-- FLOOR 2 LOFT & WALKABLE INTERIOR STAIRCASE (West Wall climbing North -> Y = 188.4)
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

	-- Floor 2 Highland Beds (Interactive Respawn Bed bound to WorldZones.Beds.mountain_outpost_bed!)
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
			pr.Parent = blanket
			return pr
		end
		return nil
	end
	local bedPrompt = addLodgeBed("OutpostBedMain", bedDef.interactPos, true)
	addLodgeBed("OutpostBedGuest", Vector3.new(-576, 188.4, -236), false)

	-- 2 Interior R6 NPCs inside the Lodge!
	local npcs: { OutpostNpcRef } = {}
	table.insert(
		npcs,
		buildOutpostNpc(
			m,
			"outpost_commander",
			Vector3.new(-581.5, 180.0, -234.0),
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
			Vector3.new(-573.5, 180.0, -238.5),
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
-- ENTERABLE SECONDARY OUTPOST CABIN (Photo 5 Right House + Interior NPC!)
-- ============================================================================
local function buildOutpostCabin(parent: Instance): OutpostNpcRef
	local m = Instance.new("Model")
	m.Name = "MountainOutpostCabin"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local basePos = Vector3.new(-526, 176.0, -216)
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

	-- Snow-Capped Flat Roof (Photo 5 right house!)
	makePart(m, "RoofEave", Vector3.new(w + 2.2, 0.9, d + 2.2), cf * CFrame.new(0, roofY + 0.4, 0), TIMBER_DARK, Enum.Material.Wood)
	makePart(m, "RoofSlate", Vector3.new(w + 1.8, 1.4, d + 1.8), cf * CFrame.new(0, roofY + 1.4, 0), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(m, "RoofSnow", Vector3.new(w + 2.0, 1.3, d + 2.0), cf * CFrame.new(0, roofY + 2.6, 0), COLD_SNOW, Enum.Material.Snow)

	-- Cozy Interior: Supply Counter, Shelves, Crates, Rug & Warm Lantern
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

	-- Interior Quartermaster NPC behind Counter!
	local qm = buildOutpostNpc(
		m,
		"outpost_quartermaster",
		Vector3.new(-526.0, 180.0, -220.4),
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
-- MASTER MOUNTAIN & MOUNTAIN OUTPOST BUILD ENTRYPOINT
-- ============================================================================
function MountainBuilder.Build(terrainFolder: Folder, landmarksFolder: Folder, natureFolder: Folder): MountainBuildResult
	local mtn = Instance.new("Model")
	mtn.Name = "ColossalWesternMountainRange"
	mtn.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Persistent lightweight skyline massif so the colossal 368-stud mountain peaks NEVER stream out when viewed from Havenbrook or The Prairie!
	local skylineMtn = Instance.new("Model")
	skylineMtn.Name = "MountainSkylineMassif"
	skylineMtn.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	skylineMtn.Parent = terrainFolder

	local bedPrompts: { [string]: ProximityPrompt } = {}
	local outpostNpcs: { OutpostNpcRef } = {}

	-- ========================================================================
	-- 1. COLOSSAL MULTI-TIER MOUNTAIN MASSIF (368 Studs High, 900+ Studs Wide! Photos 1 & 3)
	--    Strictly clears Dead Man's Grotto (X=-358..-192, Y=14..49, Z=-64..64)
	-- ========================================================================
	-- Cave-massif seal plugs & lower mountain skirts
	makePart(mtn, "WestMtnSeamPlugS", Vector3.new(178, 30, 56), CFrame.new(-305, 36, 90), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "WestMtnSeamPlugN", Vector3.new(178, 26, 48), CFrame.new(-305, 38, -86), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "WestMtnRearCore", Vector3.new(72, 54, 240), CFrame.new(-392, 24, 0), MTN_SLATE_DARK, Enum.Material.Slate)

	-- Stepped Mid-Skyline Mountain Core ABOVE Dead Man's Grotto Roof (strictly clear of Leg 3 X=-402..-368!)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier1", -415, -222, -112, 112, 49.0, 74.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier2", -364, -258, -86, 86, 74.0, 108.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier3", -472, -404, -112, 26, 74.0, 158.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "WestMtnCenterTier4", -472, -412, -94, 10, 158.0, 214.0, COLD_SNOW, MTN_PEAK)

	-- Towering Northern Mountain Range Wings (Z = -460..-148, strictly north of Outpost Courtyard Z=-282..-148!)
	buildSnowPlateau(skylineMtn, "MtnNorthBase", -440, -188, -455, -148, -2.0, 44.0, COLD_SNOW_SHADOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnNorthTier2", -474, -228, -430, -188, 44.0, 96.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnNorthTier3", -530, -276, -415, -286, 96.0, 156.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnNorthTier4", -620, -334, -410, -288, 156.0, 218.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnNorthSpirePeak", -680, -405, -395, -296, 218.0, 282.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnNorthCrown", -620, -470, -372, -312, 282.0, 316.0, COLD_SNOW, MTN_PEAK)

	-- Towering Southern Mountain Range Wings (Z = 66..455, rising to Y = 368! Photo 3 left-center mega peaks!)
	buildSnowPlateau(skylineMtn, "MtnSouthBase", -445, -188, 66, 445, -2.0, 36.0, COLD_SNOW_SHADOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnSouthTier2", -490, -228, 96, 415, 36.0, 88.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSouthTier3", -560, -276, 134, 385, 88.0, 148.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnSouthTier4", -640, -342, 162, 352, 148.0, 212.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(skylineMtn, "MtnSouthPeakHigh", -710, -412, 188, 316, 212.0, 272.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSouthCrownSpire", -660, -482, 212, 288, 272.0, 308.0, COLD_SNOW, MTN_PEAK)

	-- Colossal Far-West Mountain Spine Behind Mountain Outpost (X = -810..-652, Z = -410..310, Y = 176..368!)
	buildSnowPlateau(skylineMtn, "MtnFarWestWall", -810, -650, -410, 260, -2.0, 238.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnFarWestRidge", -825, -692, -350, 180, 238.0, 288.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnFarWestSummit", -795, -720, -220, 60, 288.0, 326.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Jagged Iconic Stepped Pilgrammed Summit Spires breaking up the high mountain skyline (Photo 3!)
	buildSnowPlateau(skylineMtn, "MtnSpireSouthPeakA", -618, -518, 224, 276, 308.0, 344.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSpireSouthPeakB", -596, -544, 236, 264, 344.0, 368.0, COLD_SNOW, MTN_PEAK)
	buildSnowPlateau(skylineMtn, "MtnSpireNorthPeakA", -592, -496, -362, -322, 316.0, 348.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(skylineMtn, "MtnSpireCenterHorn", -780, -734, -120, -56, 326.0, 362.0, COLD_SNOW, MTN_PEAK)

	-- ========================================================================
	-- 2. LONG 5-LEG WALKABLE ALPINE ASCENT (Cold Trail Y=29 -> Mountain Outpost Y=176!)
	-- ========================================================================
	-- LEG 1: Cold Trail Balcony (Y=29) -> Lower Pine Shelf (Y=44)
	buildSnowPlateau(terrainFolder, "WestShoulderButtress", -222, -182, -74, -38, 4.0, 44.0, COLD_SNOW, MTN_SLATE_DARK)
	buildMountainRamp(terrainFolder, "AscentRamp_Leg1", -182, -164, -74, -38, 4.0, 29.0, 44.0, "-Z", TRAIL_FROST, Enum.Material.Slate)
	buildSnowPlateau(terrainFolder, "MtnTerrace1_PineShelf", -254, -154, -148, -74, 4.0, 44.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Secondary approach stairs from North Windmill Meadow (Y=10 -> Y=44)
	buildMountainRamp(terrainFolder, "NorthFoothillAscent", -188, -160, -206, -148, 4.0, 10.0, 44.0, "+Z", TRAIL_FROST, Enum.Material.Cobblestone)
	buildSignpost(landmarksFolder, "Sign_Leg1Start", Vector3.new(-165.5, 29.0, -34), 18, "MOUNTAIN OUTPOST ↑", "COLD TRAIL")
	buildSignpost(landmarksFolder, "Sign_Leg1Top", Vector3.new(-244, 44.0, -112), 90, "THE MOUNTAIN ↑", "↓ COLD TRAIL")

	-- LEG 2: Lower Pine Shelf (Y=44) -> Glacier Ledge Terrace (Y=74) climbing WEST
	buildMountainRamp(terrainFolder, "AscentRamp_Leg2", -336, -254, -146, -118, 4.0, 44.0, 74.0, "-X", TRAIL_FROST, Enum.Material.Slate)
	buildSnowPlateau(terrainFolder, "MtnTerrace2_GlacierLedge", -418, -336, -188, -78, 4.0, 74.0, COLD_SNOW, MTN_SLATE)
	buildAlpineCampfire(landmarksFolder, "MountainCampfire_2", Vector3.new(-362, 74.0, -124), true)
	buildFenceRun(natureFolder, Vector3.new(-338, 74.0, -112), Vector3.new(-338, 74.0, -82))
	buildSignpost(landmarksFolder, "Sign_Leg2", Vector3.new(-368, 74.0, -86), 180, "SKYRIDGE TRAIL ↑", "↓ PINE SHELF")

	-- LEG 3: Glacier Ledge (Y=74) -> Skyridge Overlook (Y=104) sweeping SOUTH across the high massif!
	buildMountainRamp(terrainFolder, "AscentRamp_Leg3", -402, -368, -78, 18, 4.0, 74.0, 104.0, "+Z", TRAIL_FROST, Enum.Material.Slate)
	buildSnowPlateau(terrainFolder, "MtnTerrace3_Skyridge", -444, -340, 18, 134, 52.0, 104.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Solid deep support under Skyridge strictly outside Dead Man's Grotto (X < -360 & Z > 66)
	makePart(mtn, "SkyridgeSupportW", Vector3.new(84, 56, 116), CFrame.new(-402, 25, 76), MTN_SLATE_DARK, Enum.Material.Slate)
	-- Dramatic High-Mountain Stone Archway spanning across Skyridge (Photo 2!)
	makePart(mtn, "SkyridgeArchW", Vector3.new(7, 22, 7), CFrame.new(-406, 115, 34), MTN_SLATE_DARK, Enum.Material.Slate)
	makePart(mtn, "SkyridgeArchE", Vector3.new(7, 22, 7), CFrame.new(-364, 115, 34), MTN_SLATE_DARK, Enum.Material.Slate)
	makePart(mtn, "SkyridgeArchTop", Vector3.new(50, 6.2, 8.2), CFrame.new(-385, 127.5, 34), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "SkyridgeArchSnow", Vector3.new(51, 1.8, 8.8), CFrame.new(-385, 131.2, 34), COLD_SNOW, Enum.Material.Snow)
	buildAlpineCampfire(landmarksFolder, "MountainCampfire_3", Vector3.new(-376, 104.0, 74), true)
	buildFenceRun(natureFolder, Vector3.new(-342, 104.0, 24), Vector3.new(-342, 104.0, 126))
	buildSignpost(landmarksFolder, "Sign_Leg3", Vector3.new(-436, 104.0, 34), 90, "BLIZZARD PASS ↑", "↓ SKYRIDGE")

	-- LEG 4: Skyridge Overlook (Y=104) -> Blizzard Pass Terrace (Y=142) climbing deeper WEST!
	buildMountainRamp(terrainFolder, "AscentRamp_Leg4", -540, -444, 36, 68, -2.0, 104.0, 142.0, "-X", TRAIL_FROST, Enum.Material.Slate)
	buildSnowPlateau(terrainFolder, "MtnTerrace4_BlizzardPass", -616, -536, -12, 94, -2.0, 142.0, COLD_SNOW, MTN_SLATE)
	buildAlpineCampfire(landmarksFolder, "MountainCampfire_4", Vector3.new(-564, 142.0, 52), true)
	-- Weathered Alpine Timber Bridge decking leading toward the final Gorge Ascent!
	makePart(mtn, "BlizzardPassPlanks", Vector3.new(18, 0.45, 30), CFrame.new(-565, 142.22, 12), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	buildFenceRun(natureFolder, Vector3.new(-574, 142.0, -4), Vector3.new(-574, 142.0, 28))
	buildFenceRun(natureFolder, Vector3.new(-556, 142.0, -4), Vector3.new(-556, 142.0, 28))
	buildSignpost(landmarksFolder, "Sign_Leg4", Vector3.new(-553, 142.0, -8), 0, "MOUNTAIN OUTPOST ↑", "↓ BLIZZARD PASS")

	-- LEG 5: Blizzard Pass (Y=142) -> Mountain Outpost Plateau (Y=176) through ICONIC OVERHANGING GORGE ARCH (Photo 4!)
	buildMountainRamp(terrainFolder, "AscentRamp_Leg5", -584, -546, -102, -12, -2.0, 142.0, 176.0, "-Z", COLD_SNOW_SHADOW, Enum.Material.Snow)
	-- Towering Left & Right Gorge Cliff Walls framing Leg 5 (Z=-102..-10) opening cleanly into the wide Approach Clearing at Z=-102!
	buildSnowPlateau(terrainFolder, "OutpostGorgeWallW", -652, -584, -102, -10, 142.0, 246.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(terrainFolder, "OutpostGorgeWallE", -546, -472, -102, -10, 142.0, 242.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Wide Outer Cliffs framing the Outpost Approach Clearing (Z=-152..-102, strictly outside Palisades & Fortress Wall!)
	buildSnowPlateau(terrainFolder, "OutpostApproachCliffW", -672, -632, -152, -102, 142.0, 246.0, COLD_SNOW, MTN_SLATE_DARK)
	buildSnowPlateau(terrainFolder, "OutpostApproachCliffE", -498, -448, -152, -102, 142.0, 242.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Massive overhanging rock bridge spanning the gorge at Z=-86..-62, Y=214..240 (clear 38-stud vertical opening!)
	makePart(mtn, "GorgeArchMain", Vector3.new(68, 22, 26), CFrame.new(-565, 224, -74), MTN_SLATE_DARK, Enum.Material.Slate)
	makePart(mtn, "GorgeArchDropL", Vector3.new(16, 14, 24), CFrame.new(-580, 210, -74), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "GorgeArchDropR", Vector3.new(16, 14, 24), CFrame.new(-550, 210, -74), MTN_SLATE, Enum.Material.Slate)
	makePart(mtn, "GorgeArchSnow", Vector3.new(70, 2.5, 28), CFrame.new(-565, 236, -74), COLD_SNOW, Enum.Material.Snow)
	-- Twin giant silhouetted Snow Pines perched above the gorge archway (exact Photo 4 skyline!)
	buildSnowPine(natureFolder, Vector3.new(-590, 246.0, -84), 1.50)
	buildSnowPine(natureFolder, Vector3.new(-540, 242.0, -84), 1.45)

	-- ========================================================================
	-- 3. MOUNTAIN OUTPOST APPROACH & FRONT FORTIFICATION (Y = 176.0, EXACT PHOTO 4!)
	-- ========================================================================
	buildSnowPlateau(terrainFolder, "MountainOutpostBase", -652, -476, -286, -102, -2.0, 176.0, COLD_SNOW, MTN_SLATE_DARK)
	-- Enclosing Sheer Snowy Mountain Sanctuary Cliffs around West, North, & East of the Outpost Courtyard (Photo 5!)
	buildSnowPlateau(terrainFolder, "OutpostCliffEast", -476, -422, -296, -138, 142.0, 244.0, COLD_SNOW, MTN_SLATE)
	buildSnowPlateau(terrainFolder, "OutpostCliffNorth", -668, -422, -330, -284, 142.0, 258.0, COLD_SNOW, MTN_SLATE_DARK)

	-- Jagged Angled Timber Palisade Barricades guarding the Outpost front approach (Photo 4 `WWWWWW`!)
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
			local tiltX = math.rad(18) -- leaning outward toward approaching climber!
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
	buildPalisadeWing(-596, -574, -132)
	buildPalisadeWing(-556, -534, -132)

	-- Warm Glowing Entrance Torch Brazier in front of the left palisade (exact Photo 4 orange glow on snow!)
	makePart(frontModel, "GateBrazierPost", Vector3.new(1.4, 4.4, 1.4), CFrame.new(-576.5, 178.2, -129.5), STONE_FORT_DARK, Enum.Material.Cobblestone)
	local gateEmber = makePart(frontModel, "GateBrazierFlame", Vector3.new(1.2, 0.7, 1.2), CFrame.new(-576.5, 180.7, -129.5), Color3.fromRGB(255, 134, 34), Enum.Material.Neon, false)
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

	-- Tall Stepped Stone Fortress Wall & Iconic Narrow Tall Central Entryway (`Z = -148`, Photo 4!)
	makePart(frontModel, "FortWallLeftOuter", Vector3.new(54, 22, 6.5), CFrame.new(-605, 187, -148), STONE_FORT, Enum.Material.Cobblestone)
	makePart(frontModel, "FortWallRightOuter", Vector3.new(54, 22, 6.5), CFrame.new(-525, 187, -148), STONE_FORT, Enum.Material.Cobblestone)
	makePart(frontModel, "FortWallSnowL", Vector3.new(55, 1.4, 7.0), CFrame.new(-605, 198.6, -148), COLD_SNOW, Enum.Material.Snow)
	makePart(frontModel, "FortWallSnowR", Vector3.new(55, 1.4, 7.0), CFrame.new(-525, 198.6, -148), COLD_SNOW, Enum.Material.Snow)
	-- Tall Stepped Gatehouse Bastion Pillars flanking the crisp 10-stud-wide x 18-stud-tall central portal
	makePart(frontModel, "GatePillarL", Vector3.new(8.0, 28.0, 8.2), CFrame.new(-574, 190, -148), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(frontModel, "GatePillarR", Vector3.new(8.0, 28.0, 8.2), CFrame.new(-556, 190, -148), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(frontModel, "GateHeader", Vector3.new(28.0, 7.5, 8.6), CFrame.new(-565, 198.2, -148), STONE_FORT, Enum.Material.Slate)
	makePart(frontModel, "GateCrown", Vector3.new(18.0, 4.5, 9.0), CFrame.new(-565, 204.2, -148), STONE_FORT_DARK, Enum.Material.Slate)
	makePart(frontModel, "GateCrownSnow", Vector3.new(18.6, 1.4, 9.4), CFrame.new(-565, 207.1, -148), COLD_SNOW, Enum.Material.Snow)
	local gateSign = makePart(frontModel, "OutpostGateSign", Vector3.new(13.5, 2.4, 0.45), CFrame.new(-565, 196.4, -143.4), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(gateSign, Enum.NormalId.Back, "MOUNTAIN OUTPOST", Color3.fromRGB(238, 248, 255))
	frontModel.Parent = landmarksFolder

	-- ========================================================================
	-- 4. INSIDE MOUNTAIN OUTPOST COURTYARD (Y = 176.0, EXACT PHOTO 5!)
	-- ========================================================================
	local courtModel = Instance.new("Model")
	courtModel.Name = "MountainOutpostCourtyard"
	courtModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	-- Iconic Staggered Raised Weathered Wood-Plank Walkways on the Snow (Photo 5 foreground!)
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
			CFrame.new(plank[1], 176.22, plank[2]) * CFrame.Angles(0, math.rad(plank[5]), 0),
			if idx % 2 == 0 then TIMBER_WEATHERED else TIMBER_PLANK,
			Enum.Material.WoodPlanks
		)
	end

	-- Central Warm Courtyard Hearth + Giant Iconic Centerpiece 5-Tier Snow Pine (Photo 5 center!)
	buildAlpineCampfire(courtModel, "OutpostCentralHearth", Vector3.new(-565, 176.0, -186), true)
	buildSnowPine(courtModel, Vector3.new(-552, 176.0, -206), 1.38)

	-- Outdoor Left Courtyard Forge & Anvil Station + Crates (Photo 5 far-left!)
	local forgeCF = CFrame.new(-614, 176.0, -194) * CFrame.Angles(0, math.rad(82), 0)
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
	makePart(courtModel, "OutpostCrate1", Vector3.new(2.8, 2.8, 2.8), CFrame.new(-624, 177.4, -184), TIMBER_DARK, Enum.Material.WoodPlanks)
	makePart(courtModel, "OutpostCrate2", Vector3.new(2.4, 2.4, 2.4), CFrame.new(-621, 177.2, -181) * CFrame.Angles(0, 0.35, 0), TIMBER_WEATHERED, Enum.Material.WoodPlanks)
	makePart(courtModel, "OutpostCrate3", Vector3.new(2.6, 2.6, 2.6), CFrame.new(-572, 177.3, -215), TIMBER_DARK, Enum.Material.WoodPlanks)

	-- Courtyard NPCs: Smith (far-left Anvil) + Frost Watchman (front of Lodge!)
	table.insert(
		outpostNpcs,
		buildOutpostNpc(
			courtModel,
			"outpost_smith",
			Vector3.new(-614.0, 179.4, -196.2),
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
			Vector3.new(-569.5, 179.2, -211.0),
			-162,
			Color3.fromRGB(58, 76, 86),
			Color3.fromRGB(36, 42, 48),
			Color3.fromRGB(238, 212, 184),
			Color3.fromRGB(44, 56, 66),
			Color3.fromRGB(204, 224, 236),
			"Lantern"
		)
	)

	-- Enterable 2-Story Lodge (Center-Left) + Enterable Cabin (Right) + Interior NPCs & Bed!
	local lodgeBedPrompt, lodgeNpcs = buildOutpostLodge(courtModel)
	bedPrompts["mountain_outpost_bed"] = lodgeBedPrompt
	for _, npcRef in lodgeNpcs do
		table.insert(outpostNpcs, npcRef)
	end
	table.insert(outpostNpcs, buildOutpostCabin(courtModel))

	courtModel.Parent = landmarksFolder

	-- ========================================================================
	-- 5. DOZENS OF SKYLINE & ASCENT 5-TIER SNOW PINES (Exact Photos 1, 2, 3 Silhouette!)
	-- ========================================================================
	local pineCoords: { { x: number, y: number, z: number, sc: number } } = {
		-- Trail Ascent Pines (Leg 1 -> Leg 4)
		{ x = -212, y = 44.0, z = -96, sc = 1.10 },
		{ x = -172, y = 44.0, z = -126, sc = 1.15 },
		{ x = -238, y = 44.0, z = -88, sc = 1.05 },
		{ x = -346, y = 74.0, z = -168, sc = 1.20 },
		{ x = -396, y = 74.0, z = -152, sc = 1.25 },
		{ x = -404, y = 74.0, z = -98, sc = 1.10 },
		{ x = -354, y = 104.0, z = 48, sc = 1.15 },
		{ x = -426, y = 104.0, z = 88, sc = 1.30 },
		{ x = -362, y = 104.0, z = 114, sc = 1.20 },
		{ x = -418, y = 104.0, z = 118, sc = 1.15 },
		{ x = -596, y = 142.0, z = 24, sc = 1.25 },
		{ x = -546, y = 142.0, z = 74, sc = 1.20 },
		{ x = -602, y = 142.0, z = 78, sc = 1.35 },
		-- Outpost Courtyard Perimeter Pines
		{ x = -628, y = 176.0, z = -256, sc = 1.25 },
		{ x = -504, y = 176.0, z = -254, sc = 1.20 },
		{ x = -618, y = 176.0, z = -124, sc = 1.15 },
		{ x = -516, y = 176.0, z = -124, sc = 1.15 },
		-- Colossal Skyline Ridge Pines visible from Havenbrook Village & The Prairie (Photos 1 & 3!)
		{ x = -246, y = 74.0, z = -54, sc = 1.30 },
		{ x = -252, y = 74.0, z = 54, sc = 1.35 },
		{ x = -286, y = 108.0, z = -56, sc = 1.45 },
		{ x = -284, y = 108.0, z = 44, sc = 1.50 },
		{ x = -426, y = 158.0, z = -102, sc = 1.50 },
		{ x = -432, y = 214.0, z = -42, sc = 1.65 },
		{ x = -454, y = 214.0, z = -10, sc = 1.70 },
		-- Northern Mega-Wing Skyline Pines
		{ x = -248, y = 96.0, z = -236, sc = 1.35 },
		{ x = -268, y = 96.0, z = -318, sc = 1.40 },
		{ x = -318, y = 156.0, z = -278, sc = 1.55 },
		{ x = -348, y = 156.0, z = -352, sc = 1.50 },
		{ x = -382, y = 218.0, z = -322, sc = 1.65 },
		{ x = -442, y = 218.0, z = -362, sc = 1.70 },
		{ x = -456, y = 282.0, z = -336, sc = 1.80 },
		{ x = -530, y = 282.0, z = -356, sc = 1.75 },
		-- Southern Mega-Wing Skyline Pines
		{ x = -248, y = 88.0, z = 148, sc = 1.35 },
		{ x = -268, y = 88.0, z = 248, sc = 1.45 },
		{ x = -254, y = 88.0, z = 342, sc = 1.35 },
		{ x = -312, y = 148.0, z = 196, sc = 1.55 },
		{ x = -342, y = 148.0, z = 294, sc = 1.50 },
		{ x = -386, y = 212.0, z = 228, sc = 1.65 },
		{ x = -452, y = 212.0, z = 304, sc = 1.70 },
		{ x = -466, y = 272.0, z = 246, sc = 1.80 },
		{ x = -542, y = 272.0, z = 266, sc = 1.75 },
	}
	for _, p in pineCoords do
		buildSnowPine(natureFolder, Vector3.new(p.x, p.y, p.z), p.sc)
	end

	-- Extra overhead snow canopies across open mountain ascent & open courtyard (strictly outside Lodge/Cabin roofs!)
	for idx, spec in {
		{ pos = Vector3.new(-372, 108, -124), sz = Vector3.new(100, 2, 100) },
		{ pos = Vector3.new(-386, 138, 66), sz = Vector3.new(100, 2, 100) },
		{ pos = Vector3.new(-565, 174, 34), sz = Vector3.new(96, 2, 96) },
		{ pos = Vector3.new(-565, 212, -168), sz = Vector3.new(86, 2, 42) },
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
