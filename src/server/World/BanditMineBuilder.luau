--!strict
-- Subterranean Pilgrammed-Style Bandit Mine & Deep Bandit King's Den Builder (pilgrammed-world / make-map):
--   Preserves the warm-lit timbered Pilgrammed cavern aesthetic while expanding the dungeon into a true
--   deep multi-level exploration route so the Boss Arena is pushed far underground & completely hidden
--   from the entrance and first wooden bridge!
--
--   Complete Walkthrough Flow (0 Z-fighting, 0 void seams, smooth R6 walking/jumping):
--     UPPER MINE (Carved inside Forest West Ridge & NW Mega-Cliff, Y = 14..31):
--       1. Bandit Den Archway & Entry Ramp (X = 286..316, Z = -182..-162, Y = 14 -> 18)
--       2. Main Upper Mine Gallery (X = 316..348, Z = -294..-158, Y = 18 -> 23 -> 26 -> 29)
--          + Upper Branch 1: Eastern Copper Pocket (X = 348..392, Z = -234..-204, Y = 23 -> 26)
--          + Upper Branch 2: Upper Iron Alcove (X = 348..398, Z = -296..-260, Y = 29 -> 31)
--       3. First Chasm Suspension Bridge & Ravine (X = 316..384, Z = -346..-294, Bridge Y = 29 -> 24, Ravine Y = 17.5 + escape ramp)
--          * Solid stepped cliff wall closes straight North sightline at Z = -346 so Boss Den is NEVER visible here!
--     DEEP MINE DEPTHS (Descending cleanly below SeaFloor Y = -14.5 into deep bedrock Y = -28..-42):
--       4. Winding 2-Leg Deep Mine Shaft Descent:
--          - Leg 1 North (X = 316.5..339.5, Z = -346..-452, Y = 24 -> 11 -> -4)
--          - Leg 2 East  (X = 339.5..400,   Z = -452..-432, Y = -4 -> -15 -> -30)
--       5. Deep Mine Crossroads Hub (X = 400..436, Z = -458..-422, Y = -30.0) — 3-way junction!
--       6. Branch A — Deep Mining Cavern (Stoneman Spawn-Ready! X = 436..522, Z = -472..-408, Y = -30 -> -34, rich Copper & Iron veins)
--       7. Branch B — Bandit Outpost / Guardroom Warehouse (Thief/Brute Ready! South->West into X = 342..392, Z = -422..-364, Y = -30 -> -28)
--       8. King's Gauntlet (Winding Banner-Lit Boss Approach: North -> West -> North, Y = -30 -> -34 -> -38 -> -42)
--       9. Deep Bandit King's Den Circular Boss Arena (center X = 362, Z = -610, floor Y = -42.0, radius 44 studs / 88-stud diameter!)
--          + 16-sided stepped stone walls, 26-stud domed cavern ceiling (-42 -> -16), stalactites, 6 perimeter braziers,
--            raised Bandit King's Throne Dais, crimson banners, overflowing gold hoards & deep Iron Ore alcoves!

local CollectionService = game:GetService("CollectionService")

local BanditMineBuilder = {}

export type OreTier = "Stone" | "Copper" | "Iron"
export type OreSite = {
	pos: Vector3,
	tier: OreTier,
	yawDeg: number,
}

-- Warm-dark Pilgrammed cavern stone & weathered timber palette
local ROCK_SHELL = Color3.fromRGB(52, 48, 46)
local ROCK_WALL = Color3.fromRGB(68, 62, 58)
local ROCK_STEP = Color3.fromRGB(84, 76, 68)
local ROCK_FLOOR = Color3.fromRGB(74, 68, 62)
local ROCK_DIRT = Color3.fromRGB(92, 74, 56)
local ROCK_CEIL = Color3.fromRGB(58, 52, 48)
local CLIFF_EXT = Color3.fromRGB(62, 72, 80)
local CLIFF_GRASS = Color3.fromRGB(48, 86, 46)
local TIMBER_DARK = Color3.fromRGB(62, 44, 30)
local TIMBER_MID = Color3.fromRGB(94, 68, 46)
local TIMBER_PLANK = Color3.fromRGB(112, 82, 54)
local IRON_DARK = Color3.fromRGB(54, 58, 64)
local GOLD_COIN = Color3.fromRGB(204, 156, 44)
local GOLD_BRIGHT = Color3.fromRGB(224, 178, 56)
local BANNER_RED = Color3.fromRGB(156, 38, 36)
local CLOTH_BEDROLL = Color3.fromRGB(122, 68, 56)
local FLAME_CORE = Color3.fromRGB(255, 168, 64)
local LANTERN_GLOW = Color3.fromRGB(255, 212, 118)
local MOSS_DARK = Color3.fromRGB(36, 68, 30)
local MOSS_MID = Color3.fromRGB(52, 92, 38)
local MOSS_BRIGHT = Color3.fromRGB(70, 114, 46)
local MOSS_VINE = Color3.fromRGB(60, 102, 42)
local SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

-- 36 curated server-authoritative ore deposits distributed from entrance to Deep Boss Den
local ORE_SITES: { OreSite } = {
	-- 1. Entrance Vestibule & Upper Main Gallery (Starter Stone + early Copper)
	{ pos = Vector3.new(321, 18.0, -163.5), tier = "Stone", yawDeg = 20 },
	{ pos = Vector3.new(342, 18.0, -179.5), tier = "Stone", yawDeg = -40 },
	{ pos = Vector3.new(320.5, 18.0, -193), tier = "Stone", yawDeg = 65 },
	{ pos = Vector3.new(343.5, 23.0, -214), tier = "Stone", yawDeg = -110 },
	{ pos = Vector3.new(320.5, 23.0, -222), tier = "Stone", yawDeg = 35 },
	{ pos = Vector3.new(320.5, 26.0, -242), tier = "Stone", yawDeg = 80 },
	{ pos = Vector3.new(343.5, 29.0, -280), tier = "Stone", yawDeg = -55 },
	{ pos = Vector3.new(321, 23.0, -206), tier = "Copper", yawDeg = 15 },
	{ pos = Vector3.new(343, 26.0, -246), tier = "Copper", yawDeg = -90 },
	{ pos = Vector3.new(320.5, 29.0, -271), tier = "Copper", yawDeg = 50 },

	-- 2. Upper Branch 1: Eastern Copper Pocket (Y = 23..26)
	{ pos = Vector3.new(358, 23.0, -209), tier = "Copper", yawDeg = -25 },
	{ pos = Vector3.new(380, 26.0, -210.5), tier = "Copper", yawDeg = 135 },
	{ pos = Vector3.new(382, 26.0, -229.5), tier = "Copper", yawDeg = -145 },
	{ pos = Vector3.new(372, 26.0, -231.5), tier = "Stone", yawDeg = 45 },

	-- 3. Upper Branch 2: Upper Iron Alcove (Y = 29..31)
	{ pos = Vector3.new(360, 29.0, -265.5), tier = "Copper", yawDeg = 25 },
	{ pos = Vector3.new(386, 31.0, -267.5), tier = "Iron", yawDeg = -120 },
	{ pos = Vector3.new(390, 31.0, -284.5), tier = "Iron", yawDeg = 155 },
	{ pos = Vector3.new(374, 31.0, -291), tier = "Copper", yawDeg = 70 },

	-- 4. First Chasm Ravine Floor Secret Veins (Y = 17.5)
	{ pos = Vector3.new(372, 17.5, -304), tier = "Iron", yawDeg = -60 },
	{ pos = Vector3.new(368, 17.5, -324), tier = "Iron", yawDeg = 115 },

	-- 5. Deep Mine Shaft Descent Landings & Crossroads Hub
	{ pos = Vector3.new(335.5, 11.0, -388), tier = "Copper", yawDeg = -75 },
	{ pos = Vector3.new(321.5, -4.0, -447), tier = "Stone", yawDeg = 40 },
	{ pos = Vector3.new(405, -30.0, -453), tier = "Stone", yawDeg = 120 },

	-- 6. Branch A — Deep Mining Cavern (Stoneman Spawn-Ready! Rich Copper + Iron Cluster, Y = -34.0)
	{ pos = Vector3.new(472, -34.0, -415), tier = "Copper", yawDeg = 25 },
	{ pos = Vector3.new(492, -34.0, -414), tier = "Copper", yawDeg = -35 },
	{ pos = Vector3.new(513, -34.0, -422), tier = "Iron", yawDeg = -100 },
	{ pos = Vector3.new(515, -34.0, -440), tier = "Iron", yawDeg = 180 },
	{ pos = Vector3.new(512, -34.0, -458), tier = "Iron", yawDeg = 140 },
	{ pos = Vector3.new(492, -34.0, -465), tier = "Iron", yawDeg = 70 },
	{ pos = Vector3.new(472, -34.0, -464), tier = "Copper", yawDeg = 10 },
	{ pos = Vector3.new(456, -30.0, -428), tier = "Copper", yawDeg = -55 },

	-- 7. Branch B — Bandit Outpost / Supply Warehouse Alcove (Y = -28.0)
	{ pos = Vector3.new(348, -28.0, -371), tier = "Copper", yawDeg = 35 },
	{ pos = Vector3.new(348, -28.0, -414), tier = "Iron", yawDeg = 110 },

	-- 8. Deep Bandit King's Den Outer Boss Arena Alcoves (Expanded Radius 64, Center Z = -628, Y = -42.0)
	{ pos = Vector3.new(310, -42.0, -618), tier = "Iron", yawDeg = 35 },
	{ pos = Vector3.new(414, -42.0, -618), tier = "Iron", yawDeg = -45 },
	{ pos = Vector3.new(404, -42.0, -660), tier = "Iron", yawDeg = -135 },
}

export type ArenaSpec = {
	center: Vector3,
	radius: number,
	gateZ: number,
	ceilingY: number,
	triggerRadius: number,
	thronePos: Vector3,
}

local BOSS_ARENA_SPEC: ArenaSpec = {
	center = Vector3.new(362, -42.0, -628),
	radius = 64.0,
	gateZ = -566.5,
	ceilingY = -16.6,
	triggerRadius = 40.0,
	thronePos = Vector3.new(362, -42.0, -678),
}

function BanditMineBuilder.GetArenaSpec(): ArenaSpec
	return BOSS_ARENA_SPEC
end

function BanditMineBuilder.GetOreSites(): { OreSite }
	return ORE_SITES
end

local arenaGateModel: Model? = nil
local arenaGateParts: { { part: BasePart, closedCF: CFrame, openCF: CFrame } } = {}
local ceilingCapParts: { BasePart } = {}
local ceilingBreachVisuals: { BasePart } = {}
local ceilingBreachLights: { PointLight } = {}
local ceilingPatchVisuals: { BasePart } = {}
local ceilingRepairVisuals: { BasePart } = {}
local ceilingRepairLight: PointLight? = nil
local ceilingRepairAnchor: BasePart? = nil
local ceilingRepairPrompt: ProximityPrompt? = nil

local function ensureBound()
	if arenaGateModel and arenaGateModel.Parent and ceilingRepairPrompt and ceilingRepairPrompt.Parent then
		return
	end
	local world = workspace:FindFirstChild("HavenbrookWorld")
	if world then
		BanditMineBuilder.BindExisting(world)
	end
end

function BanditMineBuilder.SetArenaGateSealed(sealed: boolean)
	ensureBound()
	for _, entry in arenaGateParts do
		if entry.part.Parent then
			entry.part.CFrame = if sealed then entry.closedCF else entry.openCF
			entry.part.CanCollide = sealed
			entry.part.CanQuery = sealed
			entry.part.Transparency = if sealed then 0 else 1
		end
	end
	if arenaGateModel and arenaGateModel.Parent then
		arenaGateModel:SetAttribute("GateSealed", sealed)
	end
end

function BanditMineBuilder.SetCeilingBreached(breached: boolean)
	ensureBound()
	for _, p in ceilingCapParts do
		if p.Parent then
			p.Transparency = if breached then 1 else 0
			p.CanCollide = not breached
			p.CanQuery = not breached
		end
	end
	for _, p in ceilingBreachVisuals do
		if p.Parent then
			p.Transparency = if breached then 0 else 1
		end
	end
	for _, l in ceilingBreachLights do
		if l.Parent then
			l.Enabled = breached
		end
	end
	if breached then
		for _, p in ceilingPatchVisuals do
			if p.Parent then
				p.Transparency = 1
			end
		end
	end
end

function BanditMineBuilder.SetCeilingRepairPromptEnabled(enabled: boolean)
	ensureBound()
	for _, p in ceilingRepairVisuals do
		if p.Parent then
			p.Transparency = if enabled then 0 else 1
			p.CanCollide = false
		end
	end
	if ceilingRepairLight and ceilingRepairLight.Parent then
		ceilingRepairLight.Enabled = enabled
	end
	if ceilingRepairPrompt and ceilingRepairPrompt.Parent then
		ceilingRepairPrompt.Enabled = enabled
	end
end

function BanditMineBuilder.SetCeilingPatched(patched: boolean)
	ensureBound()
	if patched then
		BanditMineBuilder.SetCeilingBreached(false)
		BanditMineBuilder.SetCeilingRepairPromptEnabled(false)
	end
	for _, p in ceilingPatchVisuals do
		if p.Parent then
			p.Transparency = if patched then 0 else 1
		end
	end
end

function BanditMineBuilder.GetCeilingRepairPrompt(): ProximityPrompt?
	ensureBound()
	return ceilingRepairPrompt
end

function BanditMineBuilder.GetCeilingRepairAnchor(): BasePart?
	ensureBound()
	return ceilingRepairAnchor
end

local function clearDynamicRefs()
	arenaGateModel = nil
	table.clear(arenaGateParts)
	table.clear(ceilingCapParts)
	table.clear(ceilingBreachVisuals)
	table.clear(ceilingBreachLights)
	table.clear(ceilingPatchVisuals)
	table.clear(ceilingRepairVisuals)
	ceilingRepairLight = nil
	ceilingRepairAnchor = nil
	ceilingRepairPrompt = nil
end

-- Re-index Arena Gate, Ceiling Breach slabs, Ceiling Patch & Repair Prompt from an already-baked Workspace map!
function BanditMineBuilder.BindExisting(worldRoot: Instance): boolean
	clearDynamicRefs()
	local mineModel = worldRoot:FindFirstChild("BanditMineAndKingsDen", true)
	if not (mineModel and mineModel:IsA("Model")) then
		return false
	end

	local gate = mineModel:FindFirstChild("BossArenaGate")
	if gate and gate:IsA("Model") then
		arenaGateModel = gate
		local isSealed = gate:GetAttribute("GateSealed") == true
		for _, ch in gate:GetChildren() do
			if ch:IsA("BasePart") then
				local attrClosed = ch:GetAttribute("ClosedCF")
				local attrOpen = ch:GetAttribute("OpenCF")
				local closedCF: CFrame
				local openCF: CFrame
				if typeof(attrClosed) == "CFrame" and typeof(attrOpen) == "CFrame" then
					closedCF = attrClosed
					openCF = attrOpen
				elseif isSealed or ch.Transparency < 0.5 then
					closedCF = ch.CFrame
					openCF = ch.CFrame * CFrame.new(0, -24, 0)
				else
					openCF = ch.CFrame
					closedCF = ch.CFrame * CFrame.new(0, 24, 0)
				end
				table.insert(arenaGateParts, {
					part = ch,
					closedCF = closedCF,
					openCF = openCF,
				})
			end
		end
	end

	local capFolder = mineModel:FindFirstChild("BossArenaCeilingCap")
	if capFolder then
		for _, ch in capFolder:GetChildren() do
			if ch:IsA("BasePart") then
				table.insert(ceilingCapParts, ch)
			end
		end
	end

	local details = mineModel:FindFirstChild("03_MineSupportsAndProps")
	if details then
		for _, ch in details:GetChildren() do
			if ch:IsA("BasePart") then
				if string.sub(ch.Name, 1, 16) == "BreachJaggedRim_" then
					table.insert(ceilingBreachVisuals, ch)
				elseif ch.Name == "BreachShaftGlow" then
					local pl = ch:FindFirstChildOfClass("PointLight")
					if pl then
						table.insert(ceilingBreachLights, pl)
					end
				end
			end
		end
	end

	local patchFolder = mineModel:FindFirstChild("BossArenaCeilingPatch")
	if patchFolder then
		for _, ch in patchFolder:GetChildren() do
			if ch:IsA("BasePart") then
				table.insert(ceilingPatchVisuals, ch)
			end
		end
	end

	local repairFolder = mineModel:FindFirstChild("CeilingRepairStation")
	if repairFolder then
		for _, ch in repairFolder:GetChildren() do
			if ch:IsA("BasePart") then
				table.insert(ceilingRepairVisuals, ch)
				if ch.Name == "CeilingRepairAnchor" then
					ceilingRepairAnchor = ch
					ceilingRepairLight = ch:FindFirstChildOfClass("PointLight")
					local pr = ch:FindFirstChild("PatchCeilingPrompt")
					if pr and pr:IsA("ProximityPrompt") then
						ceilingRepairPrompt = pr
					end
				end
			end
		end
	end

	return true
end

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
	p.CastShadow = if castShadow ~= nil then castShadow else false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function mossHash(n: number): number
	local x = math.sin(n * 127.1 + 311.7) * 43758.5453123
	return x - math.floor(x)
end

-- Bloxy-stylized damp ceiling moss pads + stepped hanging bloxy moss vines (CanCollide=false, CanQuery=false)
local function addCeilingMossCluster(
	parent: Instance,
	ceilPos: Vector3,
	spanX: number,
	spanZ: number,
	maxDrop: number,
	seed: number
)
	local padBaseH = 0.72 + mossHash(seed * 1.7) * 0.42
	local flip = if mossHash(seed * 2.9) > 0.5 then 1 else -1

	local function makeMossPart(name: string, size: Vector3, pos: Vector3, col: Color3)
		local p = makePart(parent, name, size, CFrame.new(pos), col, Enum.Material.Grass, false, false)
		p.CanQuery = false
		p.CanTouch = false
		return p
	end

	-- 3 stepped interlocking ceiling moss slabs (offset slightly on every axis -> crisp bloxy notches, 0 Z-fighting!)
	makeMossPart(
		"CeilMossPadA",
		Vector3.new(spanX, padBaseH, spanZ * 0.72),
		Vector3.new(ceilPos.X, ceilPos.Y - padBaseH * 0.42, ceilPos.Z),
		MOSS_DARK
	)
	makeMossPart(
		"CeilMossPadB",
		Vector3.new(spanX * 0.70, padBaseH + 0.24, spanZ),
		Vector3.new(ceilPos.X + flip * spanX * 0.08, ceilPos.Y - (padBaseH + 0.24) * 0.44, ceilPos.Z - flip * spanZ * 0.06),
		MOSS_MID
	)
	makeMossPart(
		"CeilMossPadC",
		Vector3.new(spanX * 0.46, padBaseH + 0.56, spanZ * 0.48),
		Vector3.new(ceilPos.X - flip * spanX * 0.16, ceilPos.Y - (padBaseH + 0.56) * 0.46, ceilPos.Z + flip * spanZ * 0.14),
		MOSS_BRIGHT
	)

	-- Stepped hanging bloxy moss vines dripping downward from the ceiling moss pads
	local vineCount = math.clamp(math.floor((spanX + spanZ) * 0.26), 3, 7)
	for vIdx = 1, vineCount do
		local s = seed * 19.3 + vIdx * 7.1
		local ox = (mossHash(s + 1.1) - 0.5) * spanX * 0.84
		local oz = (mossHash(s + 2.7) - 0.5) * spanZ * 0.84
		local totalLen = math.max(1.4, maxDrop * (0.44 + mossHash(s + 4.3) * 0.56))
		local segs = if totalLen >= 5.5 then 4 elseif totalLen >= 3.2 then 3 else 2

		local curX = ceilPos.X + ox
		local curZ = ceilPos.Z + oz
		local curY = ceilPos.Y - padBaseH * 0.65
		local segLen = totalLen / segs

		for seg = 1, segs do
			local w = math.max(0.32, (0.68 - (seg - 1) * 0.11) * (0.86 + mossHash(s + seg * 3.3) * 0.26))
			local d = math.max(0.32, w * (0.84 + mossHash(s + seg * 5.9) * 0.30))
			local col = if seg == segs then MOSS_BRIGHT elseif seg % 2 == 0 then MOSS_VINE else MOSS_MID
			makeMossPart(
				"MossVine_" .. tostring(vIdx) .. "_" .. tostring(seg),
				Vector3.new(w, segLen + 0.14, d),
				Vector3.new(curX, curY - segLen * 0.5, curZ),
				col
			)
			curY -= segLen
			-- Subtle bloxy stair-step drift between hanging segments
			curX += (mossHash(s + seg * 8.1) - 0.5) * 0.34
			curZ += (mossHash(s + seg * 11.7) - 0.5) * 0.34
		end
	end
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
	w.CastShadow = false
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

-- Smooth sloped ramp connecting two cave floor tiers (highDir points toward yHigh)
local function buildRamp(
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
)
	local dx = math.abs(x2 - x1)
	local dz = math.abs(z2 - z1)
	local dy = math.abs(yHigh - yLow)
	if dy < 0.05 then
		return
	end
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
	makeWedge(parent, name, size, CFrame.new(cx, cy, cz) * CFrame.Angles(0, rotY, 0), col, mat)
end

-- Exact box helper using explicit bounds (x1..x2, y1..y2, z1..z2) to eliminate off-by-half gaps!
local function box(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	y1: number,
	y2: number,
	z1: number,
	z2: number,
	col: Color3,
	mat: Enum.Material,
	canCollide: boolean?
): Part
	return makePart(
		parent,
		name,
		Vector3.new(math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1)),
		CFrame.new((x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5),
		col,
		mat,
		canCollide,
		false
	)
end

local function attachSignLabel(parent: BasePart, face: Enum.NormalId, text: string, textCol: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SignText_" .. face.Name
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.12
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

local function addWallTorch(parent: Instance, pos: Vector3, normalDir: Vector3, brightness: number?, range: number?)
	local look = Vector3.new(normalDir.X, 0, normalDir.Z)
	if look.Magnitude < 1e-4 then
		look = Vector3.new(1, 0, 0)
	else
		look = look.Unit
	end
	local cf = CFrame.lookAt(pos, pos + look)
	makePart(parent, "TorchBracket", Vector3.new(0.45, 0.55, 0.6), cf * CFrame.new(0, 0, -0.1), IRON_DARK, Enum.Material.Metal, false)
	makePart(parent, "TorchStick", Vector3.new(0.32, 2.2, 0.32), cf * CFrame.new(0, 0.65, -0.55) * CFrame.Angles(math.rad(-26), 0, 0), TIMBER_DARK, Enum.Material.Wood, false)
	local ember = makePart(parent, "TorchFlame", Vector3.new(0.55, 0.72, 0.55), cf * CFrame.new(0, 1.75, -1.05), FLAME_CORE, Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 2.0
	fire.Heat = 3.5
	fire.Color = Color3.fromRGB(255, 146, 42)
	fire.SecondaryColor = Color3.fromRGB(255, 224, 112)
	fire.Parent = ember

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 178, 86)
	pl.Brightness = brightness or 1.85
	pl.Range = range or 36
	pl.Shadows = false
	pl.Parent = ember
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
end

local function addHangingLantern(parent: Instance, anchorPos: Vector3, dropLen: number, brightness: number?, range: number?)
	makePart(parent, "LanternChain", Vector3.new(0.16, dropLen, 0.16), CFrame.new(anchorPos - Vector3.new(0, dropLen * 0.5, 0)), IRON_DARK, Enum.Material.Metal, false)
	local bulbPos = anchorPos - Vector3.new(0, dropLen + 0.5, 0)
	makePart(parent, "LanternCap", Vector3.new(1.05, 0.28, 1.05), CFrame.new(bulbPos + Vector3.new(0, 0.55, 0)), IRON_DARK, Enum.Material.Metal, false)
	local glow = makePart(parent, "LanternCore", Vector3.new(0.72, 0.88, 0.72), CFrame.new(bulbPos), LANTERN_GLOW, Enum.Material.Neon, false)
	makePart(parent, "LanternBase", Vector3.new(0.95, 0.22, 0.95), CFrame.new(bulbPos - Vector3.new(0, 0.52, 0)), IRON_DARK, Enum.Material.Metal, false)

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 198, 108)
	pl.Brightness = brightness or 1.65
	pl.Range = range or 34
	pl.Shadows = false
	pl.Parent = glow
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
end

local function addMineSupportArch(
	parent: Instance,
	centerPos: Vector3,
	spanWidth: number,
	clearHeight: number,
	yawDeg: number,
	withLantern: boolean?
)
	local cf = CFrame.new(centerPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local halfW = spanWidth * 0.5 - 0.8
	local postW = 1.45

	makePart(parent, "SupportPostL", Vector3.new(postW, clearHeight, postW), cf * CFrame.new(-halfW, clearHeight * 0.5, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "SupportPostR", Vector3.new(postW, clearHeight, postW), cf * CFrame.new(halfW, clearHeight * 0.5, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "SupportBeam", Vector3.new(spanWidth + 1.2, 1.55, 1.65), cf * CFrame.new(0, clearHeight + 0.55, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)

	local braceLen = 4.0
	makePart(
		parent,
		"BraceL",
		Vector3.new(0.85, braceLen, 0.85),
		cf * CFrame.new(-halfW + 1.45, clearHeight - 1.45, 0) * CFrame.Angles(0, 0, math.rad(-42)),
		TIMBER_MID,
		Enum.Material.Wood,
		false
	)
	makePart(
		parent,
		"BraceR",
		Vector3.new(0.85, braceLen, 0.85),
		cf * CFrame.new(halfW - 1.45, clearHeight - 1.45, 0) * CFrame.Angles(0, 0, math.rad(42)),
		TIMBER_MID,
		Enum.Material.Wood,
		false
	)

	if withLantern then
		local lPos = (cf * CFrame.new(0, clearHeight - 0.2, 0)).Position
		addHangingLantern(parent, lPos, 1.6, 1.75, 36)
	end
end

local function addCrateBarrelCluster(parent: Instance, pos: Vector3, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "MineCrateA", Vector3.new(2.5, 2.4, 2.5), cf * CFrame.new(0, 1.2, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "MineCrateTrimA", Vector3.new(2.62, 0.28, 2.62), cf * CFrame.new(0, 1.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	makePart(parent, "MineCrateB", Vector3.new(1.9, 1.8, 1.9), cf * CFrame.new(0.15, 3.3, -0.1) * CFrame.Angles(0, 0.42, 0), TIMBER_PLANK, Enum.Material.WoodPlanks, true)

	local barrel = makePart(parent, "MineBarrel", Vector3.new(2.3, 1.75, 1.75), cf * CFrame.new(2.35, 1.15, 0.55) * CFrame.Angles(0, 0, math.rad(90)), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	barrel.Shape = Enum.PartType.Cylinder
	local band = makePart(parent, "BarrelBand", Vector3.new(0.24, 1.82, 1.82), cf * CFrame.new(2.35, 1.15, 0.55) * CFrame.Angles(0, 0, math.rad(90)), IRON_DARK, Enum.Material.Metal, false)
	band.Shape = Enum.PartType.Cylinder
end

local function addMinecart(parent: Instance, pos: Vector3, yawDeg: number, tilted: boolean?)
	local tiltRad = if tilted then math.rad(28) else 0
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), tiltRad)
	makePart(parent, "CartFloor", Vector3.new(3.6, 0.35, 5.0), cf * CFrame.new(0, 1.0, 0), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallL", Vector3.new(0.32, 1.8, 5.0), cf * CFrame.new(-1.68, 2.0, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallR", Vector3.new(0.32, 1.8, 5.0), cf * CFrame.new(1.68, 2.0, 0), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallF", Vector3.new(3.6, 1.8, 0.32), cf * CFrame.new(0, 2.0, -2.36), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartWallB", Vector3.new(3.6, 1.8, 0.32), cf * CFrame.new(0, 2.0, 2.36), TIMBER_MID, Enum.Material.WoodPlanks, true)
	makePart(parent, "CartOrePile", Vector3.new(2.6, 1.1, 3.4), cf * CFrame.new(0, 2.1, 0), ROCK_STEP, Enum.Material.Rock, false)
	makePart(parent, "CartCopperChunk", Vector3.new(0.95, 0.75, 0.95), cf * CFrame.new(0.45, 2.65, -0.5) * CFrame.Angles(0.3, 0.5, 0.2), Color3.fromRGB(204, 122, 62), Enum.Material.Metal, false)
	for _, wx in { -1.45, 1.45 } do
		for _, wz in { -1.55, 1.55 } do
			local wheel = makePart(parent, "CartWheel", Vector3.new(0.35, 0.95, 0.95), cf * CFrame.new(wx, 0.48, wz), IRON_DARK, Enum.Material.Metal, false)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
end

-- Crimson Bandit King war banner (marks guardrooms & Boss Gauntlet approach!)
local function addBanditBanner(parent: Instance, pos: Vector3, yawDeg: number, height: number?)
	local h = height or 11.0
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "BannerPole", Vector3.new(0.5, h, 0.5), cf * CFrame.new(0, h * 0.5, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "BannerCross", Vector3.new(3.6, 0.42, 0.42), cf * CFrame.new(0, h - 0.6, 0), IRON_DARK, Enum.Material.Metal, false)
	makePart(parent, "BannerCloth", Vector3.new(2.9, h * 0.58, 0.22), cf * CFrame.new(0, h * 0.64, 0.20), BANNER_RED, Enum.Material.Fabric, false)
	makePart(parent, "BannerTrim", Vector3.new(2.9, 0.52, 0.26), cf * CFrame.new(0, h * 0.36, 0.22), GOLD_COIN, Enum.Material.Metal, false)
end

-- Bandit wooden war/loot table with tabletop warm lantern & wooden stools (for Bandit Outpost branch!)
local function addBanditTable(parent: Instance, pos: Vector3, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "TableTop", Vector3.new(8.2, 0.52, 4.0), cf * CFrame.new(0, 3.0, 0), TIMBER_PLANK, Enum.Material.WoodPlanks, true)
	for _, lx in { -3.5, 3.5 } do
		for _, lz in { -1.5, 1.5 } do
			makePart(parent, "TableLeg", Vector3.new(0.55, 2.8, 0.55), cf * CFrame.new(lx, 1.4, lz), TIMBER_DARK, Enum.Material.Wood, true)
		end
	end
	-- Warm brass lantern & stacked loot coin pouch on table
	local lCore = makePart(parent, "TableLantern", Vector3.new(0.62, 0.85, 0.62), cf * CFrame.new(-1.8, 3.68, 0.2), LANTERN_GLOW, Enum.Material.Neon, false)
	makePart(parent, "TableLanternCap", Vector3.new(0.86, 0.22, 0.86), cf * CFrame.new(-1.8, 4.18, 0.2), IRON_DARK, Enum.Material.Metal, false)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 194, 102)
	pl.Brightness = 1.65
	pl.Range = 32
	pl.Shadows = false
	pl.Parent = lCore
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
	-- Map parchment & gold bars on the bandit planning table
	makePart(parent, "BanditMap", Vector3.new(2.8, 0.08, 2.0), cf * CFrame.new(1.0, 3.30, 0) * CFrame.Angles(0, 0.14, 0), Color3.fromRGB(224, 206, 168), Enum.Material.SmoothPlastic, false)
	makePart(parent, "LootGoldBar", Vector3.new(0.95, 0.35, 0.52), cf * CFrame.new(2.8, 3.44, -0.6) * CFrame.Angles(0, -0.3, 0), GOLD_BRIGHT, Enum.Material.Metal, false)
	-- Stools around table
	for _, sx in { -2.2, 2.2 } do
		makePart(parent, "StoolSeat", Vector3.new(1.6, 0.35, 1.6), cf * CFrame.new(sx, 1.7, 3.1), TIMBER_MID, Enum.Material.WoodPlanks, true)
		makePart(parent, "StoolBase", Vector3.new(0.75, 1.55, 0.75), cf * CFrame.new(sx, 0.78, 3.1), TIMBER_DARK, Enum.Material.Wood, true)
	end
end

-- Wooden weapon rack & bedroll props for Bandit Outpost
local function addWeaponRack(parent: Instance, pos: Vector3, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "RackPostL", Vector3.new(0.45, 5.2, 0.45), cf * CFrame.new(-2.4, 2.6, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "RackPostR", Vector3.new(0.45, 5.2, 0.45), cf * CFrame.new(2.4, 2.6, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(parent, "RackBarTop", Vector3.new(5.4, 0.42, 0.55), cf * CFrame.new(0, 4.4, 0), TIMBER_MID, Enum.Material.Wood, false)
	makePart(parent, "RackBarBot", Vector3.new(5.4, 0.55, 1.2), cf * CFrame.new(0, 0.55, 0), TIMBER_DARK, Enum.Material.Wood, true)
	for _, bx in { -1.5, 0, 1.5 } do
		makePart(parent, "RackBlade", Vector3.new(0.28, 3.6, 0.14), cf * CFrame.new(bx, 2.8, 0.2) * CFrame.Angles(math.rad(-8), 0, 0), Color3.fromRGB(162, 170, 180), Enum.Material.Metal, false)
		makePart(parent, "RackHilt", Vector3.new(0.95, 0.22, 0.22), cf * CFrame.new(bx, 1.5, 0.32), TIMBER_DARK, Enum.Material.Wood, false)
	end
end

local function addGrandBrazier(parent: Instance, pos: Vector3)
	makePart(parent, "BrazierPedestal", Vector3.new(3.6, 1.4, 3.6), CFrame.new(pos + Vector3.new(0, 0.7, 0)), ROCK_SHELL, Enum.Material.Slate, true)
	makePart(parent, "BrazierStem", Vector3.new(2.4, 2.4, 2.4), CFrame.new(pos + Vector3.new(0, 2.6, 0)), ROCK_WALL, Enum.Material.Rock, true)
	makePart(parent, "BrazierBowl", Vector3.new(3.8, 1.1, 3.8), CFrame.new(pos + Vector3.new(0, 4.3, 0)), IRON_DARK, Enum.Material.Metal, true)
	local core = makePart(parent, "BrazierEmber", Vector3.new(2.5, 0.85, 2.5), CFrame.new(pos + Vector3.new(0, 4.95, 0)), FLAME_CORE, Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 5.2
	fire.Heat = 6.5
	fire.Color = Color3.fromRGB(255, 138, 32)
	fire.SecondaryColor = Color3.fromRGB(255, 224, 96)
	fire.Parent = core

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 168, 72)
	pl.Brightness = 2.55
	pl.Range = 54
	pl.Shadows = false
	pl.Parent = core
	CollectionService:AddTag(pl, "PilgrammedWarmFlame")
end

local function addTreasureHoard(parent: Instance, pos: Vector3, yawDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(parent, "GoldMoundBase", Vector3.new(7.4, 1.1, 5.4), cf * CFrame.new(0, 0.55, 0), GOLD_COIN, Enum.Material.Metal, false)
	makePart(parent, "GoldMoundTop", Vector3.new(4.8, 1.0, 3.6), cf * CFrame.new(0.3, 1.5, -0.2) * CFrame.Angles(0, 0.25, 0), GOLD_BRIGHT, Enum.Material.Metal, false)
	makePart(parent, "ChestBody", Vector3.new(3.2, 1.8, 2.1), cf * CFrame.new(-1.1, 1.8, 0.2) * CFrame.Angles(0, 0.22, 0), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	makePart(parent, "ChestLid", Vector3.new(3.3, 0.72, 2.2), cf * CFrame.new(-1.1, 2.95, 0.2) * CFrame.Angles(0, 0.22, 0), TIMBER_MID, Enum.Material.Wood, true)
	makePart(parent, "ChestClasp", Vector3.new(0.45, 0.65, 2.28), cf * CFrame.new(-1.1, 2.55, 0.2) * CFrame.Angles(0, 0.22, 0), GOLD_BRIGHT, Enum.Material.Metal, false)
end

local function addRockRib(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	y1: number,
	y2: number,
	z1: number,
	z2: number,
	col: Color3?
)
	box(parent, name, x1, x2, y1, y2, z1, z2, col or ROCK_STEP, Enum.Material.Rock, true)
end

function BanditMineBuilder.Build(terrainFolder: Folder, landmarksFolder: Folder)
	clearDynamicRefs()
	local mineModel = Instance.new("Model")
	mineModel.Name = "BanditMineAndKingsDen"
	mineModel.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local shell = Instance.new("Folder")
	shell.Name = "01_CaveShellAndCliffs"
	shell.Parent = mineModel

	local floors = Instance.new("Folder")
	floors.Name = "02_FloorsAndRamps"
	floors.Parent = mineModel

	local details = Instance.new("Folder")
	details.Name = "03_MineSupportsAndProps"
	details.Parent = mineModel

	-- ============================================================================
	-- 0. EXTERIOR CLIFF FACADE & WOODED HILLSIDE CROWN (fuses seamlessly to Smooth Prairie!)
	-- Soft stepped grassy ridge (topY 49 instead of sheer 76-stud gray box) + deep -6 foundations (zero edge gap!)
	-- ============================================================================
	box(shell, "ExtCliff_GalleryCrown", 312, 358, 44.0, 49.5, -310, -152, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_GalleryCrownTurf", 311.4, 358.6, 49.5, 51.0, -310.6, -151.4, CLIFF_GRASS, Enum.Material.Grass, true)
	box(shell, "ExtCliff_BranchSpurRoof", 356, 408, 42.0, 50.0, -308, -196, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_BranchSpurTurf", 355.5, 408.5, 50.0, 51.3, -308.5, -195.5, CLIFF_GRASS, Enum.Material.Grass, true)
	box(shell, "ExtCliff_BranchSpurWallE", 398, 408, 16.0, 42.0, -308, -196, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_BranchSpurWallS", 356, 408, 16.0, 42.0, -202, -196, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_BranchSpurWallN", 356, 408, 16.0, 42.0, -308, -300, CLIFF_EXT, Enum.Material.Slate, true)
	-- Deeply rooted (-6.0) exterior mine flank walls + grassy mid-ledge shelf so zero void gap shows against Smooth Prairie!
	box(shell, "ExtCliff_WestMouthNorth", 306, 314, -6.0, 36.0, -312, -182, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_WestMouthNorthTurf", 305.4, 314.6, 36.0, 37.3, -312.4, -181.6, CLIFF_GRASS, Enum.Material.Grass, true)
	box(shell, "ExtCliff_WestMouthSouth", 306, 314, -6.0, 34.0, -162, -152, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_WestMouthSouthTurf", 305.4, 314.6, 34.0, 35.3, -162.4, -151.6, CLIFF_GRASS, Enum.Material.Grass, true)
	box(shell, "ExtCliff_WestMouthHeader", 306, 314, 28.0, 36.0, -182, -162, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_WestMouthHeaderTurf", 305.4, 314.6, 36.0, 37.3, -182.2, -161.8, CLIFF_GRASS, Enum.Material.Grass, true)
	-- Solid outer mountain walls enclosing the NW Mega-Cliff (Ravine + Upper Shaft, X = 310..414, Z = -468..-310, strictly above Deep Level ceiling -14.5!)
	box(shell, "ExtCliff_NWShellWest", 308, 316, -14.5, 56.0, -468, -310, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_NWShellNorth", 308, 414, -14.5, 56.0, -468, -454, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_NWShellEast", 406, 414, 16.0, 56.0, -454, -308, CLIFF_EXT, Enum.Material.Slate, true)
	box(shell, "ExtCliff_MouthFoundation", 296, 344, -6.0, 14.0, -188, -154, ROCK_SHELL, Enum.Material.Rock, true)

	-- ============================================================================
	-- 1. PINTU MASUK: BANDIT MINE & KING'S DEN ARCHWAY (X = 286..316, Z = -182..-162, Y = 14 -> 18)
	-- ============================================================================
	local gateCF = CFrame.new(288, 14.0, -172)
	makePart(details, "DenPillarN", Vector3.new(5.2, 16.0, 5.2), gateCF * CFrame.new(0, 8.0, -9.5), CLIFF_EXT, Enum.Material.Rock, true)
	makePart(details, "DenPillarS", Vector3.new(5.2, 16.0, 5.2), gateCF * CFrame.new(0, 8.0, 9.5), CLIFF_EXT, Enum.Material.Rock, true)
	makePart(details, "DenLintel", Vector3.new(6.2, 4.8, 24.4), gateCF * CFrame.new(0.4, 16.2, 0), CLIFF_EXT, Enum.Material.Rock, true)
	addMineSupportArch(details, Vector3.new(291.5, 14.0, -172), 16.5, 11.8, 90, true)

	local sign = makePart(details, "DenSign", Vector3.new(0.5, 2.6, 15.6), gateCF * CFrame.new(-3.2, 16.2, 0), TIMBER_DARK, Enum.Material.Wood, false)
	attachSignLabel(sign, Enum.NormalId.Left, "BANDIT MINE & KING'S DEN", Color3.fromRGB(255, 174, 102))

	for _, bz in { -11.5, 11.5 } do
		makePart(details, "EntryBrazierBase", Vector3.new(2.6, 3.2, 2.6), gateCF * CFrame.new(-4.0, 1.6, bz), ROCK_SHELL, Enum.Material.Slate, true)
		local flame = makePart(details, "EntryBrazierFire", Vector3.new(1.6, 1.0, 1.6), gateCF * CFrame.new(-4.0, 3.55, bz), FLAME_CORE, Enum.Material.Neon, false)
		local f = Instance.new("Fire")
		f.Size = 3.8
		f.Heat = 4.5
		f.Color = Color3.fromRGB(255, 142, 34)
		f.SecondaryColor = Color3.fromRGB(255, 222, 96)
		f.Parent = flame
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 166, 72)
		pl.Brightness = 2.0
		pl.Range = 32
		pl.Shadows = false
		pl.Parent = flame
		CollectionService:AddTag(pl, "PilgrammedWarmFlame")
	end
	addCrateBarrelCluster(details, Vector3.new(283.5, 14.0, -162.5), -35)
	addMinecart(details, Vector3.new(298, 14.0, -180.5), 18, true)

	box(floors, "EntryFloorStart", 286, 296, 12.6, 14.0, -183, -161, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "EntryRampUp", 295.5, 316.5, -182.5, -161.5, 14.0, 18.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(shell, "EntryWallN", 288, 316, 13.0, 31.0, -185, -182, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "EntryWallS", 288, 316, 13.0, 31.0, -162, -159, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "EntryCeilA", 288, 304, 27.6, 31.5, -185, -159, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "EntryCeilB", 303, 318, 29.8, 34.0, -185, -159, ROCK_SHELL, Enum.Material.Rock, true)
	addRockRib(shell, "EntryRibN1", 294, 306, 14.0, 21.0, -182, -180.6, ROCK_STEP)
	addRockRib(shell, "EntryRibS1", 298, 312, 15.0, 23.0, -163.4, -162, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(305, 16.0, -172), 18.0, 11.4, 90, false)
	addWallTorch(details, Vector3.new(297, 20.0, -162.4), Vector3.new(0, 0, -1))
	addWallTorch(details, Vector3.new(310, 22.0, -181.6), Vector3.new(0, 0, 1))

	-- ============================================================================
	-- 2. UPPER MAIN MINE GALLERY + UPPER BRANCHES 1 & 2 (X = 316..398, Z = -296..-158, Y = 18..31)
	-- ============================================================================
	box(floors, "MainGalleryFloor_0", 315.5, 349.0, 16.4, 18.0, -196.5, -157.5, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "MainGallerySouthWall", 314, 352, 16.0, 38.0, -159, -155, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MainGalleryEastWall_0", 347.5, 356, 16.0, 42.0, -206, -155, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MainGalleryWestWall_0", 311, 316.5, 16.0, 48.0, -294, -182, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MainGalleryCeil_0", 312, 353, 33.0, 48.0, -202, -155, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "MainGalleryCeil_1", 312, 353, 37.0, 48.0, -248, -201, ROCK_SHELL, Enum.Material.Rock, true)
	box(shell, "MainGalleryCeil_2", 312, 353, 41.5, 48.0, -296, -247, ROCK_CEIL, Enum.Material.Slate, true)

	buildRamp(floors, "GalleryRamp_18to23", 316, 348.5, -212.5, -196.0, 18.0, 23.0, "-Z", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "MainGalleryFloor_1", 315.5, 349.0, 16.4, 23.0, -236.5, -212.0, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "MainGalleryEastWall_Mid", 347.5, 358, 16.0, 44.0, -262, -232, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1HeaderRock", 347.5, 358, 35.0, 46.0, -234, -204, ROCK_CEIL, Enum.Material.Slate, true)

	buildRamp(floors, "GalleryRamp_23to26", 316, 348.5, -248.5, -236.0, 23.0, 26.0, "-Z", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "MainGalleryFloor_2", 315.5, 349.0, 16.4, 26.0, -262.5, -248.0, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "GalleryRamp_26to29", 316, 348.5, -274.5, -262.0, 26.0, 29.0, "-Z", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "MainGalleryFloor_3", 315.5, 349.0, 16.4, 29.0, -294.5, -274.0, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "Branch2HeaderRock", 347.5, 358, 41.0, 48.0, -292, -260, ROCK_CEIL, Enum.Material.Slate, true)

	addRockRib(shell, "GalRibW1", 316.5, 319.2, 18.0, 27.5, -196, -184, ROCK_STEP)
	addRockRib(shell, "GalRibW2", 316.5, 318.8, 23.0, 31.0, -232, -214, ROCK_SHELL)
	addRockRib(shell, "GalRibW3", 316.5, 319.4, 26.0, 36.0, -266, -248, ROCK_STEP)
	addRockRib(shell, "GalRibW4", 316.5, 319.0, 29.0, 39.0, -290, -276, ROCK_SHELL)
	addRockRib(shell, "GalRibE1", 344.8, 347.5, 18.0, 29.0, -192, -166, ROCK_STEP)
	addRockRib(shell, "GalRibE2", 345.0, 347.5, 25.0, 35.0, -258, -236, ROCK_STEP)
	addRockRib(shell, "GalCeilStrata1", 316.5, 347.5, 31.2, 33.4, -184, -176, ROCK_STEP)
	addRockRib(shell, "GalCeilStrata2", 316.5, 347.5, 35.0, 37.4, -222, -214, ROCK_STEP)
	addRockRib(shell, "GalCeilStrata3", 316.5, 347.5, 39.2, 41.8, -266, -258, ROCK_STEP)

	addMineSupportArch(details, Vector3.new(332, 18.0, -188), 26.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(332, 23.0, -218), 26.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(332, 26.0, -252), 26.0, 12.4, 0, true)
	addMineSupportArch(details, Vector3.new(332, 29.0, -282), 26.0, 12.0, 0, true)

	addWallTorch(details, Vector3.new(347.2, 23.0, -170), Vector3.new(-1, 0, 0))
	addWallTorch(details, Vector3.new(316.8, 25.5, -203), Vector3.new(1, 0, 0))
	addWallTorch(details, Vector3.new(347.2, 29.5, -240), Vector3.new(-1, 0, 0))
	addWallTorch(details, Vector3.new(316.8, 33.5, -268), Vector3.new(1, 0, 0))
	addWallTorch(details, Vector3.new(316.8, 34.5, -288), Vector3.new(1, 0, 0))

	for rz = -192, -166, 6 do
		makePart(details, "RailTieA", Vector3.new(4.2, 0.14, 0.55), CFrame.new(332, 18.08, rz), TIMBER_DARK, Enum.Material.Wood, false)
	end
	makePart(details, "RailSteelL0", Vector3.new(0.22, 0.18, 28), CFrame.new(330.4, 18.18, -179), IRON_DARK, Enum.Material.Metal, false)
	makePart(details, "RailSteelR0", Vector3.new(0.22, 0.18, 28), CFrame.new(333.6, 18.18, -179), IRON_DARK, Enum.Material.Metal, false)
	addCrateBarrelCluster(details, Vector3.new(343.5, 18.0, -162.5), -110)
	addMinecart(details, Vector3.new(332, 18.0, -166), 6, false)
	addCrateBarrelCluster(details, Vector3.new(321.0, 23.0, -231), 24)
	addCrateBarrelCluster(details, Vector3.new(342.5, 26.0, -255), -65)

	-- Upper Branch 1: Eastern Copper Pocket
	box(floors, "Branch1FloorLow", 348.0, 362.5, 16.5, 23.0, -234.5, -204.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "Branch1RampUp", 362.0, 374.0, -233.5, -205.5, 23.0, 26.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "Branch1FloorHigh", 373.5, 392.5, 16.5, 26.0, -234.5, -204.5, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "Branch1WallN", 348, 396, 16.5, 42.0, -238, -234, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1WallS", 348, 396, 16.5, 42.0, -204.5, -201, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1WallE", 392, 398, 16.5, 42.0, -238, -201, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch1Ceil", 348, 398, 36.5, 42.5, -238, -201, ROCK_CEIL, Enum.Material.Slate, true)
	addRockRib(shell, "Branch1RibE", 389.5, 392.0, 26.0, 34.5, -228, -210, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(354, 23.0, -219), 24.0, 11.4, 90, true)
	addMineSupportArch(details, Vector3.new(376, 26.0, -219), 22.0, 9.8, 90, false)
	addWallTorch(details, Vector3.new(391.6, 30.5, -219), Vector3.new(-1, 0, 0), 1.85, 36)
	addMinecart(details, Vector3.new(385.5, 26.0, -219), 82, true)
	addCrateBarrelCluster(details, Vector3.new(357, 23.0, -230), 15)

	-- Upper Branch 2: Upper Iron Alcove
	box(floors, "Branch2FloorLow", 348.0, 368.5, 16.5, 29.0, -296.5, -260.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "Branch2RampUp", 368.0, 378.0, -295.5, -261.5, 29.0, 31.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "Branch2FloorHigh", 377.5, 398.5, 16.5, 31.0, -296.5, -260.5, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "Branch2WallN", 348, 402, 16.5, 44.0, -300, -296, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch2WallS", 348, 402, 16.5, 44.0, -261, -257, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch2WallE", 398, 404, 16.5, 44.0, -300, -257, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Branch2Ceil", 348, 404, 41.0, 45.0, -300, -257, ROCK_CEIL, Enum.Material.Slate, true)
	addRockRib(shell, "Branch2RibN", 360, 386, 29.0, 38.0, -296, -293.8, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(356, 29.0, -278), 28.0, 11.2, 90, true)
	addWallTorch(details, Vector3.new(397.6, 35.5, -278), Vector3.new(-1, 0, 0), 1.9, 36)
	addCrateBarrelCluster(details, Vector3.new(388, 31.0, -276), -140)

	-- ============================================================================
	-- 3. FIRST CHASM WOODEN BRIDGE & RAVINE (X = 316..384, Z = -348..-294, Bridge Y = 29 -> 24)
	--    Solid rock wall at Z = -348 blocks straight-ahead view; mine turns down into Deep Shafts!
	-- ============================================================================
	box(shell, "RavineWallW", 313, 317.5, 16.5, 54.0, -350, -292, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "RavineWallE", 384, 406, 16.5, 54.0, -352, -294, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "RavineWallS_East", 348, 386, 16.5, 54.0, -298, -292, ROCK_WALL, Enum.Material.Rock, true)
	-- Solid sightline blocker at North of Ravine Landing (leaves ONLY X = 317..339.5 open to Deep Shaft!)
	box(shell, "RavineWallN_SightBlocker", 339.5, 406, 16.5, 54.0, -354, -346.5, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "RavineShaftHeader", 313, 342, 38.0, 56.0, -354, -345.5, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "RavineCeil", 313, 406, 50.5, 56.5, -352, -292, ROCK_CEIL, Enum.Material.Slate, true)
	addRockRib(shell, "RavineRibW1", 317.5, 321.0, 17.5, 34.0, -334, -304, ROCK_STEP)
	addRockRib(shell, "RavineRibE1", 380.0, 384.0, 17.5, 38.0, -340, -302, ROCK_STEP)
	addRockRib(shell, "RavineRibN1", 342.0, 378.0, 24.0, 36.0, -346.5, -344.2, ROCK_STEP)

	box(floors, "RavineFloorBed", 316, 386, 16.2, 17.5, -342, -293, ROCK_SHELL, Enum.Material.Rock, true)
	local pool = makePart(details, "RavineWaterPool", Vector3.new(18, 0.25, 22), CFrame.new(330, 17.58, -314), Color3.fromRGB(46, 108, 128), Enum.Material.SmoothPlastic, false)
	pool.Transparency = 0.25
	buildRamp(floors, "RavineEscapeRamp", 356, 378, -342, -316, 17.5, 24.0, "-Z", ROCK_STEP, Enum.Material.Rock)

	local bridgeLen = 40.0
	local bridgeRise = 5.0
	local bridgeHyp = math.sqrt(bridgeLen * bridgeLen + bridgeRise * bridgeRise)
	local bridgePitch = math.atan2(bridgeRise, bridgeLen)
	makePart(
		floors,
		"ChasmBridgeDeck",
		Vector3.new(15.6, 0.9, bridgeHyp + 0.6),
		CFrame.new(334, 26.5, -314) * CFrame.Angles(-bridgePitch, 0, 0),
		TIMBER_PLANK,
		Enum.Material.WoodPlanks,
		true
	)
	for i = 0, 14 do
		local u = i / 14
		local pz = -294 - bridgeLen * u
		local py = 29.0 - bridgeRise * u
		makePart(details, "BridgePlank_" .. tostring(i), Vector3.new(16.2, 0.26, 2.2), CFrame.new(334, py + 0.42, pz) * CFrame.Angles(-bridgePitch, 0, 0), if i % 2 == 0 then TIMBER_MID else TIMBER_PLANK, Enum.Material.WoodPlanks, false)
	end
	for _, bx in { 326.2, 341.8 } do
		makePart(details, "BridgeRail", Vector3.new(0.65, 0.55, bridgeHyp + 0.4), CFrame.new(bx, 29.6, -314) * CFrame.Angles(-bridgePitch, 0, 0), TIMBER_DARK, Enum.Material.Wood, true)
		for pIdx = 0, 4 do
			local u = pIdx / 4
			local pz = -294.5 - (bridgeLen - 1.0) * u
			local py = 29.0 - bridgeRise * u
			makePart(details, "BridgePost", Vector3.new(0.85, 3.6, 0.85), CFrame.new(bx, py + 1.8, pz), TIMBER_DARK, Enum.Material.Wood, true)
			if pIdx == 0 or pIdx == 2 or pIdx == 4 then
				makePart(details, "BridgeLanternPost", Vector3.new(0.42, 4.2, 0.42), CFrame.new(bx, py + 5.2, pz), TIMBER_DARK, Enum.Material.Wood, false)
				addHangingLantern(details, Vector3.new(bx + (if bx < 334 then 0.6 else -0.6), py + 7.1, pz), 0.7, 1.55, 30)
			end
		end
	end
	for _, stZ in { -304, -324 } do
		local u = (-294 - stZ) / bridgeLen
		local topY = 29.0 - bridgeRise * u - 0.3
		local h = topY - 17.5
		makePart(details, "BridgeStiltL", Vector3.new(1.5, h, 1.5), CFrame.new(327.5, 17.5 + h * 0.5, stZ), TIMBER_DARK, Enum.Material.Wood, true)
		makePart(details, "BridgeStiltR", Vector3.new(1.5, h, 1.5), CFrame.new(340.5, 17.5 + h * 0.5, stZ), TIMBER_DARK, Enum.Material.Wood, true)
	end

	-- North Bridge Landing Terrace (Y = 24.0) leading cleanly into the timbered Deep Shaft Tunnel!
	box(floors, "BridgeNorthLanding", 317, 384, 16.5, 24.0, -347.5, -333.5, ROCK_FLOOR, Enum.Material.Rock, true)
	addMineSupportArch(details, Vector3.new(328, 24.0, -346.5), 21.0, 12.2, 0, true)
	addWallTorch(details, Vector3.new(352, 29.0, -344.0), Vector3.new(0, 0, 1))
	addCrateBarrelCluster(details, Vector3.new(347, 24.0, -342), -150)

	-- ============================================================================
	-- 4. WINDING 2-LEG DEEP MINE SHAFT DESCENT (Y = 24.0 -> 11.0 -> -4.0 -> -15.0 -> -30.0!)
	--    Leg 1 drops North (-Z) inside X = 316.5..339.5; Leg 2 bends East (+X) along Z = -452..-432!
	-- ============================================================================
	-- Leg 1 Enclosing Shell (West X=313..316.5, East X=339.5..343.5 leaving Z=-452..-432 open East, North Z=-456..-452)
	box(shell, "Shaft1WallW", 313, 316.5, -8.0, 42.0, -456, -346, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Shaft1WallE_Upper", 339.5, 343.5, -8.0, 42.0, -432, -346, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Shaft1WallN", 313, 344, -8.0, 26.0, -456, -452, ROCK_WALL, Enum.Material.Rock, true)
	-- Stepped descending ceiling slabs (guaranteed 14+ stud headroom along entire slope!)
	box(shell, "Shaft1CeilA", 313, 343.5, 38.0, 43.0, -366, -346, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "Shaft1CeilB", 313, 343.5, 31.0, 40.0, -384, -365, ROCK_SHELL, Enum.Material.Rock, true)
	box(shell, "Shaft1CeilC", 313, 343.5, 25.5, 33.0, -408, -383, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "Shaft1CeilD", 313, 343.5, 19.0, 27.0, -424, -407, ROCK_SHELL, Enum.Material.Rock, true)
	box(shell, "Shaft1CeilE", 313, 343.5, 11.8, 21.0, -456, -423, ROCK_CEIL, Enum.Material.Slate, true)

	-- Leg 1 Walkable Ramps & Mid-Landing (gentle ~19.5 deg slope!)
	buildRamp(floors, "ShaftRamp1A", 316.5, 339.5, -382.5, -346.5, 11.0, 24.0, "+Z", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "ShaftRamp1A_Under", 316.0, 340.0, 9.0, 11.0, -382.5, -346.5, ROCK_SHELL, Enum.Material.Rock, true)
	box(floors, "ShaftMidLanding", 316.0, 340.0, 9.0, 11.0, -394.5, -382.0, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "ShaftRamp1B", 316.5, 339.5, -434.5, -394.0, -4.0, 11.0, "+Z", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "ShaftRamp1B_Under", 316.0, 340.0, -6.0, -4.0, -434.5, -394.0, ROCK_SHELL, Enum.Material.Rock, true)
	box(floors, "ShaftLowerElbow", 316.0, 340.0, -6.5, -4.0, -452.5, -434.0, ROCK_FLOOR, Enum.Material.Rock, true)

	addRockRib(shell, "Shaft1RibW1", 316.5, 318.6, 11.0, 25.0, -388, -372, ROCK_STEP)
	addRockRib(shell, "Shaft1RibE1", 337.4, 339.5, -4.0, 12.0, -428, -406, ROCK_STEP)
	addMineSupportArch(details, Vector3.new(328, 17.5, -364), 21.0, 11.8, 0, true)
	addMineSupportArch(details, Vector3.new(328, 11.0, -388), 21.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(328, 3.5, -414), 21.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(328, -4.0, -442), 21.0, 13.0, 0, true)
	addWallTorch(details, Vector3.new(317.0, 16.5, -384), Vector3.new(1, 0, 0))
	addWallTorch(details, Vector3.new(328, 2.0, -451.6), Vector3.new(0, 0, 1), 1.9, 38)
	addCrateBarrelCluster(details, Vector3.new(320.5, 11.0, -389), 20)
	addMinecart(details, Vector3.new(321.5, -4.0, -438), 12, true)

	-- Leg 2 Eastward Descent (X = 339.5..400, Z = -452..-432, Y = -4.0 -> -15.0 -> -30.0)
	box(shell, "Shaft2WallN", 339.0, 402.0, -33.0, 16.0, -456, -452, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Shaft2WallS", 339.0, 402.0, -33.0, 16.0, -432, -428, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "Shaft2CeilA", 339.0, 356.0, 11.5, 16.5, -456, -428, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "Shaft2CeilB", 355.0, 370.0, 4.5, 12.5, -456, -428, ROCK_SHELL, Enum.Material.Rock, true)
	box(shell, "Shaft2CeilC", 369.0, 384.0, -1.0, 6.0, -456, -428, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "Shaft2CeilD", 383.0, 396.0, -8.5, 0.5, -456, -428, ROCK_SHELL, Enum.Material.Rock, true)
	box(shell, "Shaft2CeilE", 395.0, 402.0, -16.5, -7.5, -456, -428, ROCK_CEIL, Enum.Material.Slate, true)

	buildRamp(floors, "ShaftRamp2A", 339.5, 366.5, -452.0, -432.0, -15.0, -4.0, "-X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "ShaftRamp2A_Under", 339.5, 366.5, -17.5, -15.0, -452.5, -431.5, ROCK_SHELL, Enum.Material.Rock, true)
	box(floors, "Shaft2MidShelf", 366.0, 374.5, -17.5, -15.0, -452.5, -431.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "ShaftRamp2B", 374.0, 400.5, -452.0, -432.0, -30.0, -15.0, "-X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "ShaftRamp2B_Under", 374.0, 400.5, -32.5, -30.0, -452.5, -431.5, ROCK_SHELL, Enum.Material.Rock, true)

	addMineSupportArch(details, Vector3.new(352, -9.5, -442), 18.5, 11.8, 90, true)
	addMineSupportArch(details, Vector3.new(370, -15.0, -442), 18.5, 12.2, 90, true)
	addMineSupportArch(details, Vector3.new(388, -23.0, -442), 18.5, 12.0, 90, true)
	addWallTorch(details, Vector3.new(360, -7.5, -451.6), Vector3.new(0, 0, 1))
	addWallTorch(details, Vector3.new(384, -18.5, -432.4), Vector3.new(0, 0, -1))

	-- ============================================================================
	-- 5. DEEP MINE CROSSROADS HUB (X = 400..436, Z = -458..-422, floor Y = -30.0, ceil Y = -16.5)
	--    3-Way Underground Junction: EAST = Mining Cavern | SOUTH = Bandit Outpost | NORTH = Boss Gauntlet!
	-- ============================================================================
	box(floors, "DeepHubFloor", 399.5, 436.5, -32.5, -30.0, -458.5, -421.5, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "DeepHubCeil", 398, 438, -16.5, -14.8, -460, -420, ROCK_CEIL, Enum.Material.Slate, true)
	-- 4 Corner Pillars enclosing the Hub while leaving West (Shaft), East (Mining), South (Outpost), North (Gauntlet) open!
	box(shell, "DeepHubCornerNW", 398, 406, -32.5, -16.0, -460, -452, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "DeepHubCornerSW", 398, 406, -32.5, -16.0, -432, -420, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "DeepHubCornerNE", 428, 438, -32.5, -16.0, -460, -450, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "DeepHubCornerSE", 428, 438, -32.5, -16.0, -428, -420, ROCK_WALL, Enum.Material.Rock, true)

	addMineSupportArch(details, Vector3.new(403, -30.0, -442), 18.5, 11.8, 90, true)
	addMineSupportArch(details, Vector3.new(433, -30.0, -439), 20.0, 11.8, 90, true)
	addMineSupportArch(details, Vector3.new(417, -30.0, -424), 20.0, 11.8, 0, true)
	addMineSupportArch(details, Vector3.new(417, -30.0, -456), 20.0, 11.8, 0, true)
	addCrateBarrelCluster(details, Vector3.new(404, -30.0, -426), 35)
	addMinecart(details, Vector3.new(428, -30.0, -452), -45, false)
	-- Warm central hanging lantern replaces old wooden signpost so players explore naturally by torchlight!
	addHangingLantern(details, Vector3.new(418, -16.8, -440), 3.6, 1.9, 40)

	-- ============================================================================
	-- 6. CABANG A — DEEP MINING CAVERN (Stoneman Spawn-Ready! X = 436..522, Z = -472..-408, Y = -30 -> -34)
	-- ============================================================================
	box(floors, "MiningCavernEntry", 436.0, 452.5, -36.0, -30.0, -451.0, -427.0, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "MiningCavernRamp", 452.0, 466.5, -451.0, -427.0, -34.0, -30.0, "-X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "MiningCavernFloor", 466.0, 522.5, -36.5, -34.0, -472.5, -407.5, ROCK_FLOOR, Enum.Material.Rock, true)
	-- Inner stone mining ring & ceiling dome strictly <= -16.0 (below SeaFloor -14.5!)
	box(shell, "MiningCavernCeil", 436, 526, -16.5, -14.8, -476, -404, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "MiningCavernWallN", 462, 526, -36.5, -16.0, -476, -472, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MiningCavernWallS", 462, 526, -36.5, -16.0, -408, -404, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MiningCavernWallE", 522, 526, -36.5, -16.0, -476, -404, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MiningCavernEntryWallN", 436, 466, -36.5, -16.0, -476, -450.5, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "MiningCavernEntryWallS", 436, 466, -36.5, -16.0, -427.5, -404, ROCK_WALL, Enum.Material.Rock, true)
	-- Stepped Pilgrammed rock ledges & ceiling stalactites inside Deep Mining Cavern!
	addRockRib(shell, "MineCavRibN", 472, 514, -34.0, -23.0, -472, -468.5, ROCK_STEP)
	addRockRib(shell, "MineCavRibS", 474, 512, -34.0, -24.0, -411.5, -408, ROCK_STEP)
	addRockRib(shell, "MineCavRibE", 518.5, 522, -34.0, -21.0, -464, -416, ROCK_SHELL)
	addRockRib(shell, "MineCavPillarA", 478, 484, -34.0, -16.5, -456, -450, ROCK_WALL)
	addRockRib(shell, "MineCavPillarB", 478, 484, -34.0, -16.5, -428, -422, ROCK_WALL)
	addMineSupportArch(details, Vector3.new(448, -30.0, -439), 21.0, 11.8, 90, true)
	addHangingLantern(details, Vector3.new(494, -16.8, -440), 4.2, 2.1, 46)
	addWallTorch(details, Vector3.new(484.2, -26.5, -453), Vector3.new(1, 0, 0), 1.9, 38)
	addWallTorch(details, Vector3.new(484.2, -26.5, -425), Vector3.new(1, 0, 0), 1.9, 38)
	addWallTorch(details, Vector3.new(518.0, -26.0, -440), Vector3.new(-1, 0, 0), 2.1, 42)
	addMinecart(details, Vector3.new(486, -34.0, -460), 40, true)
	addCrateBarrelCluster(details, Vector3.new(469, -34.0, -420), -25)

	-- ============================================================================
	-- 7. CABANG B — BANDIT OUTPOST / GUDANG BANDIT (Thief & Brute Guardroom-Ready!)
	--    South corridor (X=406..428, Z=-422..-384) turns West into Guardroom (X=342..394, Z=-422..-364, Y=-28)!
	-- ============================================================================
	box(floors, "OutpostCorridorFloor", 405.5, 428.5, -32.5, -30.0, -422.5, -382.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "OutpostStepUpRamp", 393.5, 406.0, -408.0, -386.0, -30.0, -28.0, "-X", TIMBER_PLANK, Enum.Material.WoodPlanks)
	box(floors, "OutpostGuardFloor", 342.0, 394.0, -32.5, -28.0, -422.5, -363.5, ROCK_FLOOR, Enum.Material.Cobblestone, true)
	-- Solid sealed shell strictly <= -16.0
	box(shell, "OutpostCeil", 338, 432, -16.5, -14.8, -426, -360, ROCK_CEIL, Enum.Material.Slate, true)
	box(shell, "OutpostWallE", 428, 432, -32.5, -16.0, -422, -380, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "OutpostCorrWallS", 392, 432, -32.5, -16.0, -384, -380, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "OutpostCorrWallW_N", 394, 406, -32.5, -16.0, -426, -408, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "OutpostWallN", 338, 396, -32.5, -16.0, -426, -422, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "OutpostWallS", 338, 396, -32.5, -16.0, -364, -360, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "OutpostWallW", 338, 342.5, -32.5, -16.0, -426, -360, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "OutpostWallE_S", 393.5, 398, -32.5, -16.0, -386, -360, ROCK_WALL, Enum.Material.Rock, true)
	addRockRib(shell, "OutpostRibW", 342.5, 345.0, -28.0, -18.5, -412, -374, ROCK_STEP)

	-- Guardroom Storytelling Props: War Table, Weapon Rack, Supply Crates/Barrels, Bedrolls, Crimson Banners & Torches!
	addMineSupportArch(details, Vector3.new(417, -30.0, -402), 20.0, 11.8, 0, true)
	addMineSupportArch(details, Vector3.new(395, -28.0, -397), 20.0, 10.6, 90, false)
	addBanditTable(details, Vector3.new(374, -28.0, -394), -12)
	addWeaponRack(details, Vector3.new(352, -28.0, -392), 90)
	addCrateBarrelCluster(details, Vector3.new(386, -28.0, -416), -120)
	addCrateBarrelCluster(details, Vector3.new(385, -28.0, -370), 45)
	addCrateBarrelCluster(details, Vector3.new(356, -28.0, -369), 15)
	addBanditBanner(details, Vector3.new(346, -28.0, -382), 90, 10.2)
	addBanditBanner(details, Vector3.new(346, -28.0, -404), 90, 10.2)
	-- Bandit sleeping bedrolls in the back corner
	for i, bz in { -414, -408 } do
		makePart(details, "Bedroll_" .. tostring(i), Vector3.new(6.2, 0.42, 3.0), CFrame.new(365, -27.78, bz) * CFrame.Angles(0, math.rad(i * 6 - 4), 0), CLOTH_BEDROLL, Enum.Material.Fabric, false)
		makePart(details, "Pillow_" .. tostring(i), Vector3.new(1.3, 0.58, 2.4), CFrame.new(362.5, -27.55, bz), Color3.fromRGB(186, 174, 152), Enum.Material.Fabric, false)
	end
	addWallTorch(details, Vector3.new(368, -22.0, -421.6), Vector3.new(0, 0, 1), 1.9, 38)
	addWallTorch(details, Vector3.new(368, -22.0, -364.4), Vector3.new(0, 0, -1), 1.9, 38)
	addWallTorch(details, Vector3.new(343.0, -22.0, -393), Vector3.new(1, 0, 0), 1.85, 36)

	-- ============================================================================
	-- 8. LORONG BERKELOK MENUJU GERBANG BOSS: THE KING'S GAUNTLET
	--    North (Z = -458..-514, Y = -30 -> -34) -> West (X = 406..348, Y = -34 -> -38) -> North (Z = -514..-566, Y = -38 -> -42)
	-- ============================================================================
	-- Gauntlet Leg A (North -Z, X = 406..428, Z = -514..-458)
	box(floors, "GauntletA_Start", 405.5, 428.5, -36.5, -30.0, -464.5, -457.5, ROCK_FLOOR, Enum.Material.Rock, true)
	buildRamp(floors, "GauntletA_Ramp", 406.0, 428.0, -488.5, -464.0, -34.0, -30.0, "+Z", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "GauntletA_Elbow", 404.0, 428.5, -36.5, -34.0, -514.5, -488.0, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "GauntletA_WallW", 402, 406.0, -36.5, -16.0, -492, -458, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletA_WallE", 428.0, 432, -36.5, -16.0, -518, -458, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletA_WallN", 402, 432, -36.5, -16.0, -518, -514, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletA_Ceil", 402, 432, -16.5, -14.8, -518, -458, ROCK_CEIL, Enum.Material.Slate, true)
	addMineSupportArch(details, Vector3.new(417, -32.0, -476), 20.0, 12.2, 0, true)
	addMineSupportArch(details, Vector3.new(417, -34.0, -502), 20.0, 13.0, 0, true)
	addBanditBanner(details, Vector3.new(425.5, -34.0, -506), -90, 11.2)
	addWallTorch(details, Vector3.new(417, -27.5, -513.6), Vector3.new(0, 0, 1), 1.95, 38)
	addCrateBarrelCluster(details, Vector3.new(423.5, -34.0, -510), -135)

	-- Gauntlet Leg B (West -X, X = 346..406, Z = -514..-492, Y = -34 -> -38)
	buildRamp(floors, "GauntletB_Ramp", 374.0, 404.5, -514.0, -492.0, -38.0, -34.0, "+X", ROCK_DIRT, Enum.Material.Slate)
	box(floors, "GauntletB_Under", 374.0, 404.5, -40.5, -38.0, -514.5, -491.5, ROCK_SHELL, Enum.Material.Rock, true)
	box(floors, "GauntletB_Turn", 345.5, 374.5, -40.5, -38.0, -514.5, -491.5, ROCK_FLOOR, Enum.Material.Rock, true)
	box(shell, "GauntletB_WallS", 342, 406, -40.5, -16.0, -492, -488, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletB_WallN_East", 378, 406, -40.5, -16.0, -518, -514, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletB_WallW", 342, 346.0, -40.5, -16.0, -518, -488, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletB_Ceil", 342, 406, -16.5, -14.8, -518, -488, ROCK_CEIL, Enum.Material.Slate, true)
	addMineSupportArch(details, Vector3.new(389, -36.0, -503), 20.0, 13.0, 90, true)
	addMineSupportArch(details, Vector3.new(362, -38.0, -503), 20.0, 14.0, 90, true)
	addBanditBanner(details, Vector3.new(386, -35.8, -494), 180, 11.2)
	addBanditBanner(details, Vector3.new(362, -38.0, -494), 180, 11.5)
	addWallTorch(details, Vector3.new(346.4, -31.5, -503), Vector3.new(1, 0, 0), 2.0, 40)

	-- Gauntlet Leg C (Ceremonial Descending Boss Approach North -Z, X = 346..378, Z = -568..-514, Y = -38 -> -42!)
	box(floors, "GauntletC_Top", 345.5, 378.5, -44.5, -38.0, -522.5, -513.5, ROCK_FLOOR, Enum.Material.Cobblestone, true)
	buildRamp(floors, "GauntletC_StairRamp", 346.0, 378.0, -552.5, -522.0, -42.0, -38.0, "+Z", ROCK_STEP, Enum.Material.Cobblestone)
	box(floors, "GauntletC_Landing", 345.5, 378.5, -44.5, -42.0, -570.0, -552.0, ROCK_FLOOR, Enum.Material.Cobblestone, true)
	box(shell, "GauntletC_WallW", 341.5, 346.0, -44.5, -16.0, -572, -514, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletC_WallE", 378.0, 382.5, -44.5, -16.0, -572, -514, ROCK_WALL, Enum.Material.Rock, true)
	box(shell, "GauntletC_Ceil", 341.5, 382.5, -16.5, -14.8, -572, -514, ROCK_CEIL, Enum.Material.Slate, true)

	-- Crimson Banner Corridor & Grand Boss Gate Framing!
	for _, bz in { -524, -540, -556 } do
		local by = if bz == -524 then -38.3 elseif bz == -540 then -40.4 else -42.0
		addBanditBanner(details, Vector3.new(348.5, by, bz), 90, 12.0)
		addBanditBanner(details, Vector3.new(375.5, by, bz), -90, 12.0)
	end
	addWallTorch(details, Vector3.new(346.4, -33.5, -532), Vector3.new(1, 0, 0), 2.1, 42)
	addWallTorch(details, Vector3.new(377.6, -33.5, -532), Vector3.new(-1, 0, 0), 2.1, 42)
	addWallTorch(details, Vector3.new(346.4, -35.5, -556), Vector3.new(1, 0, 0), 2.1, 42)
	addWallTorch(details, Vector3.new(377.6, -35.5, -556), Vector3.new(-1, 0, 0), 2.1, 42)

	-- Grand Iron-Bound Boss Gate Archway at Z = -566 (pure crimson banners + warm lanterns, zero wooden signs!)
	addMineSupportArch(details, Vector3.new(362, -42.0, -566), 30.0, 17.5, 0, true)

	-- ============================================================================
	-- 9. EXPANDED DEEP CIRCULAR BOSS ARENA: BANDIT KING'S DEN
	--    Center: (362, -42.0, -628), Radius: 64 studs (128-stud spacious fighting arena!)
	--    Preserves Bandit King's Throne Dais + overflowing Gold hoards at North Rim (Z = -678),
	--    adds smashable Ceiling Breach Cap for V2 entrance, and Iron/Stone Gate Barrier at Z = -566.5!
	-- ============================================================================
	table.clear(arenaGateParts)
	table.clear(ceilingCapParts)
	table.clear(ceilingBreachVisuals)
	table.clear(ceilingBreachLights)

	local arenaCenter = BOSS_ARENA_SPEC.center
	local arenaRadius = BOSS_ARENA_SPEC.radius

	box(floors, "BossArenaSubFloor", 292, 432, -45.2, -42.15, -698, -562, ROCK_SHELL, Enum.Material.Rock, true)
	local arenaDisk = makePart(
		floors,
		"BossArenaFloorDisk",
		Vector3.new(0.40, arenaRadius * 2 + 2.0, arenaRadius * 2 + 2.0),
		CFrame.new(arenaCenter.X, -42.20, arenaCenter.Z) * CFrame.Angles(0, 0, math.rad(90)),
		ROCK_FLOOR,
		Enum.Material.Cobblestone,
		true
	)
	arenaDisk.Shape = Enum.PartType.Cylinder
	local innerRing = makePart(
		details,
		"BossArenaDirtRing",
		Vector3.new(0.10, 78.0, 78.0),
		CFrame.new(arenaCenter.X, -41.98, arenaCenter.Z) * CFrame.Angles(0, 0, math.rad(90)),
		ROCK_DIRT,
		Enum.Material.Ground,
		false
	)
	innerRing.Shape = Enum.PartType.Cylinder

	-- 20-Sided Stepped Circular Cavern Walls & Vaulted Ceiling Dome (leaves South Boss Gate wide open!)
	local segCount = 20
	for i = 0, segCount - 1 do
		local ang = (i / segCount) * math.pi * 2
		local sinA = math.sin(ang)
		local cosA = math.cos(ang)
		local isEntryOpening = (sinA > 0.89 and math.abs(cosA) < 0.36)

		local segWidth = (2 * math.pi * arenaRadius / segCount) + 6.5
		local wallPos = Vector3.new(arenaCenter.X + cosA * (arenaRadius + 2.6), arenaCenter.Y, arenaCenter.Z + sinA * (arenaRadius + 2.6))
		local lookInCF = CFrame.lookAt(wallPos, arenaCenter)

		if not isEntryOpening then
			makePart(
				shell,
				"ArenaWallLow_" .. tostring(i),
				Vector3.new(segWidth, 16.5, 6.8),
				lookInCF * CFrame.new(0, 7.8, 0),
				if i % 2 == 0 then ROCK_WALL else ROCK_SHELL,
				Enum.Material.Rock,
				true
			)
			makePart(
				shell,
				"ArenaWallHigh_" .. tostring(i),
				Vector3.new(segWidth * 0.96, 15.0, 7.0),
				lookInCF * CFrame.new(0, 20.5, -2.8),
				if i % 2 == 0 then ROCK_STEP else ROCK_WALL,
				Enum.Material.Slate,
				true
			)
		else
			makePart(
				shell,
				"ArenaEntryHeader_" .. tostring(i),
				Vector3.new(segWidth + 3.0, 12.0, 7.5),
				lookInCF * CFrame.new(0, 22.0, -1.5),
				ROCK_CEIL,
				Enum.Material.Slate,
				true
			)
		end

		-- Vaulted stepped ceiling ring spanning outer cavern rim (leaves central 22x22 breach zone clear!)
		local ceilPos = Vector3.new(arenaCenter.X + cosA * 40.0, -18.2 + (i % 2) * 1.0, arenaCenter.Z + sinA * 40.0)
		local ceilCF = CFrame.lookAt(ceilPos, Vector3.new(arenaCenter.X, ceilPos.Y, arenaCenter.Z))
		makePart(shell, "ArenaDomeRing_" .. tostring(i), Vector3.new(25.0, 3.2, 42.0), ceilCF, ROCK_CEIL, Enum.Material.Rock, true)
	end

	-- 4 Solid Outer Dome Cap Quadrants framing the central 22x22 smashable V2 Ceiling Breach Hole!
	-- Hole bounds: X = 351..373, Z = -639..-617 (centered right on arenaCenter 362, -628!)
	box(shell, "BossArenaDomeCapW", 290, 351, -16.6, -14.8, -698, -560, ROCK_SHELL, Enum.Material.Slate, true)
	box(shell, "BossArenaDomeCapE", 373, 434, -16.6, -14.8, -698, -560, ROCK_SHELL, Enum.Material.Slate, true)
	box(shell, "BossArenaDomeCapN", 351, 373, -16.6, -14.8, -698, -639, ROCK_SHELL, Enum.Material.Slate, true)
	box(shell, "BossArenaDomeCapS", 351, 373, -16.6, -14.8, -617, -560, ROCK_SHELL, Enum.Material.Slate, true)

	-- Dark Rocky Upper Breach Chimney directly above the central hole (zero sky leak from any camera angle!)
	local breachHoleX, breachHoleZ = arenaCenter.X, arenaCenter.Z
	box(shell, "BreachShaftWallW", 344, 351, -16.2, 6.0, -646, -610, Color3.fromRGB(24, 21, 20), Enum.Material.Rock, false)
	box(shell, "BreachShaftWallE", 373, 380, -16.2, 6.0, -646, -610, Color3.fromRGB(24, 21, 20), Enum.Material.Rock, false)
	box(shell, "BreachShaftWallN", 344, 380, -16.2, 6.0, -646, -639, Color3.fromRGB(24, 21, 20), Enum.Material.Rock, false)
	box(shell, "BreachShaftWallS", 344, 380, -16.2, 6.0, -617, -610, Color3.fromRGB(24, 21, 20), Enum.Material.Rock, false)
	box(shell, "BreachShaftTopCap", 340, 384, 4.5, 8.0, -650, -606, Color3.fromRGB(10, 9, 10), Enum.Material.SmoothPlastic, false)

	-- Breakable Ceiling Keystone Slabs (intact before entrance -> shattered away during V2 crash-in!)
	local capFolder = Instance.new("Folder")
	capFolder.Name = "BossArenaCeilingCap"
	capFolder.Parent = mineModel
	local capSpecs = {
		{ x1 = 350.5, x2 = 362.5, z1 = -639.5, z2 = -627.5 },
		{ x1 = 361.5, x2 = 373.5, z1 = -639.5, z2 = -627.5 },
		{ x1 = 350.5, x2 = 362.5, z1 = -628.5, z2 = -616.5 },
		{ x1 = 361.5, x2 = 373.5, z1 = -628.5, z2 = -616.5 },
		{ x1 = 356.0, x2 = 368.0, z1 = -634.0, z2 = -622.0 },
	}
	for idx, cs in capSpecs do
		local slab = box(
			capFolder,
			"CeilingCapSlab_" .. tostring(idx),
			cs.x1,
			cs.x2,
			-16.65 - (idx % 2) * 0.12,
			-14.8,
			cs.z1,
			cs.z2,
			if idx == 5 then ROCK_STEP else ROCK_SHELL,
			Enum.Material.Slate,
			true
		)
		table.insert(ceilingCapParts, slab)
	end

	-- Jagged fractured rock chunks ringing the smashed breach hole (revealed when Boss crashes through!)
	for rIdx = 1, 10 do
		local ang = (rIdx / 10) * math.pi * 2 + 0.18
		local rx = breachHoleX + math.cos(ang) * 10.6
		local rz = breachHoleZ + math.sin(ang) * 10.6
		local rimChunk = makePart(
			details,
			"BreachJaggedRim_" .. tostring(rIdx),
			Vector3.new(3.8 + (rIdx % 3) * 1.1, 2.4 + (rIdx % 2) * 1.2, 3.2),
			CFrame.new(rx, -16.8, rz) * CFrame.Angles(math.rad((rIdx % 3 - 1) * 14), ang, math.rad((rIdx % 2) * 18 - 9)),
			ROCK_STEP,
			Enum.Material.Rock,
			false
		)
		rimChunk.Transparency = 1
		table.insert(ceilingBreachVisuals, rimChunk)
	end
	local shaftLightPart = makePart(
		details,
		"BreachShaftGlow",
		Vector3.new(1, 1, 1),
		CFrame.new(breachHoleX, -15.5, breachHoleZ),
		Color3.fromRGB(255, 220, 170),
		Enum.Material.SmoothPlastic,
		false
	)
	shaftLightPart.Transparency = 1
	local shaftPl = Instance.new("PointLight")
	shaftPl.Color = Color3.fromRGB(210, 224, 245)
	shaftPl.Brightness = 1.65
	shaftPl.Range = 36
	shaftPl.Shadows = false
	shaftPl.Enabled = false
	shaftPl.Parent = shaftLightPart
	table.insert(ceilingBreachLights, shaftPl)

	-- Sturdy criss-crossed timber & iron ceiling patch slats (revealed once player completes Patch Ceiling step!)
	local patchFolder = Instance.new("Folder")
	patchFolder.Name = "BossArenaCeilingPatch"
	patchFolder.Parent = mineModel
	for pIdx = 1, 5 do
		local pz = breachHoleZ - 9.0 + (pIdx - 1) * 4.5
		local plank = makePart(
			patchFolder,
			"CeilingPatchBeamX_" .. tostring(pIdx),
			Vector3.new(23.5, 1.0, 2.2),
			CFrame.new(breachHoleX, -17.1, pz),
			if pIdx % 2 == 0 then TIMBER_PLANK else TIMBER_MID,
			Enum.Material.WoodPlanks,
			false
		)
		plank.Transparency = 1
		table.insert(ceilingPatchVisuals, plank)
	end
	for bIdx = -1, 1, 2 do
		local brace = makePart(
			patchFolder,
			"CeilingPatchBrace_" .. tostring(bIdx),
			Vector3.new(2.0, 1.1, 23.0),
			CFrame.new(breachHoleX + bIdx * 5.8, -17.6, breachHoleZ),
			IRON_DARK,
			Enum.Material.Metal,
			false
		)
		brace.Transparency = 1
		table.insert(ceilingPatchVisuals, brace)
	end

	-- Interactive Ceiling Repair Bundle & ProximityPrompt right below the breach hole (enabled after Boss escapes!)
	local repairFolder = Instance.new("Folder")
	repairFolder.Name = "CeilingRepairStation"
	repairFolder.Parent = mineModel
	local repPos = Vector3.new(breachHoleX, -41.2, breachHoleZ)
	local repAnchor = makePart(
		repairFolder,
		"CeilingRepairAnchor",
		Vector3.new(3.8, 1.4, 3.0),
		CFrame.new(repPos) * CFrame.Angles(0, math.rad(14), 0),
		TIMBER_PLANK,
		Enum.Material.WoodPlanks,
		false
	)
	repAnchor.Transparency = 1
	repAnchor.CanQuery = false
	ceilingRepairAnchor = repAnchor
	table.insert(ceilingRepairVisuals, repAnchor)

	local repPlank2 = makePart(
		repairFolder,
		"CeilingRepairPlanks",
		Vector3.new(4.4, 0.7, 1.6),
		CFrame.new(repPos + Vector3.new(0.2, 0.9, -0.2)) * CFrame.Angles(0, math.rad(-18), math.rad(8)),
		TIMBER_MID,
		Enum.Material.Wood,
		false
	)
	repPlank2.Transparency = 1
	repPlank2.CanQuery = false
	table.insert(ceilingRepairVisuals, repPlank2)

	local repIron = makePart(
		repairFolder,
		"CeilingRepairIronStraps",
		Vector3.new(1.5, 0.8, 1.5),
		CFrame.new(repPos + Vector3.new(-1.3, 0.7, 0.5)),
		IRON_DARK,
		Enum.Material.Metal,
		false
	)
	repIron.Transparency = 1
	repIron.CanQuery = false
	table.insert(ceilingRepairVisuals, repIron)

	local repLight = Instance.new("PointLight")
	repLight.Color = Color3.fromRGB(255, 224, 138)
	repLight.Brightness = 1.9
	repLight.Range = 22
	repLight.Shadows = false
	repLight.Enabled = false
	repLight.Parent = repAnchor
	ceilingRepairLight = repLight

	local repPrompt = Instance.new("ProximityPrompt")
	repPrompt.Name = "PatchCeilingPrompt"
	repPrompt.ActionText = "Patch Ceiling Hole"
	repPrompt.ObjectText = "Smashed Den Ceiling"
	repPrompt.KeyboardKeyCode = Enum.KeyCode.E
	repPrompt.HoldDuration = 1.0
	repPrompt.MaxActivationDistance = 18
	repPrompt.RequiresLineOfSight = false
	repPrompt.Enabled = false
	repPrompt.Parent = repAnchor
	ceilingRepairPrompt = repPrompt

	-- Iron-Arm Arena Gate Barrier across South Archway (X = 346..378, Z = -566.5, Y = -42..-24)!
	-- Slams shut when Boss channels his Iron Right Arm; opens cleanly on Boss defeat or arena reset!
	local gateModel = Instance.new("Model")
	gateModel.Name = "BossArenaGate"
	gateModel:SetAttribute("GateSealed", false)
	gateModel.Parent = mineModel
	arenaGateModel = gateModel

	local function addGatePiece(name: string, size: Vector3, closedCF: CFrame, col: Color3, mat: Enum.Material)
		local openCF = closedCF * CFrame.new(0, -24, 0)
		local p = makePart(gateModel, name, size, openCF, col, mat, false, false)
		p.Transparency = 1
		p.CanQuery = false
		p:SetAttribute("ClosedCF", closedCF)
		p:SetAttribute("OpenCF", openCF)
		table.insert(arenaGateParts, {
			part = p,
			closedCF = closedCF,
			openCF = openCF,
		})
	end

	-- Main jagged boulder & bolted iron barricade sealing the archway 100% air-tight edge-to-edge (X = 340..384!)
	addGatePiece("GateCoreWall", Vector3.new(44.0, 20.5, 4.2), CFrame.new(362, -32.2, -566.5), ROCK_SHELL, Enum.Material.Rock)
	for gIdx = 1, 9 do
		local gx = 342.8 + (gIdx - 1) * 4.8
		local barH = 20.4 + (gIdx % 2) * 1.4
		addGatePiece("GateIronBar_" .. tostring(gIdx), Vector3.new(1.55, barH, 4.8), CFrame.new(gx, -32.2, -566.5), IRON_DARK, Enum.Material.Metal)
		addGatePiece("GateIronBolt_" .. tostring(gIdx), Vector3.new(2.1, 1.3, 5.2), CFrame.new(gx, -36.5 + (gIdx % 3) * 3.8, -566.5), Color3.fromRGB(78, 82, 90), Enum.Material.Metal)
	end
	addGatePiece("GateCrossBeamLow", Vector3.new(44.5, 1.8, 5.2), CFrame.new(362, -37.2, -566.5), IRON_DARK, Enum.Material.Metal)
	addGatePiece("GateCrossBeamMid", Vector3.new(44.5, 2.0, 5.2), CFrame.new(362, -31.0, -566.5), IRON_DARK, Enum.Material.Metal)
	addGatePiece("GateCrossBeamTop", Vector3.new(44.5, 1.8, 5.2), CFrame.new(362, -25.2, -566.5), IRON_DARK, Enum.Material.Metal)
	for rIdx = 1, 8 do
		local rx = 344.5 + (rIdx - 1) * 5.0
		addGatePiece(
			"GateJaggedRock_" .. tostring(rIdx),
			Vector3.new(5.6, 6.0 + (rIdx % 3) * 2.2, 5.6),
			CFrame.new(rx, -39.0 + (rIdx % 2) * 1.5, -566.5) * CFrame.Angles(0, math.rad((rIdx - 4) * 11), math.rad((rIdx % 2) * 14 - 7)),
			if rIdx % 2 == 0 then ROCK_WALL else ROCK_STEP,
			Enum.Material.Rock
		)
	end

	-- Hanging cave stalactites around expanded outer dome rim (keeping central breach 100% unobstructed!)
	for sIdx = 1, 16 do
		local ang = (sIdx / 16) * math.pi * 2 + 0.22
		local rad = 30 + (sIdx % 3) * 10.5
		local h = 4.6 + (sIdx % 4) * 1.8
		makePart(
			details,
			"Stalactite_" .. tostring(sIdx),
			Vector3.new(2.4, h, 2.4),
			CFrame.new(arenaCenter.X + math.cos(ang) * rad, -16.6 - h * 0.5, arenaCenter.Z + math.sin(ang) * rad) * CFrame.Angles(0, ang, 0),
			ROCK_STEP,
			Enum.Material.Rock,
			false
		)
	end

	-- 8 Grand Blazing Stone Braziers ringing the expanded 64-stud perimeter (South entrance sightline unobstructed!)
	for _, deg in { 42, 10, -24, -58, -122, -156, 170, 138 } do
		local ang = math.rad(deg)
		local bPos = Vector3.new(arenaCenter.X + math.cos(ang) * 49.0, -42.0, arenaCenter.Z + math.sin(ang) * 49.0)
		addGrandBrazier(details, bPos)
	end

	-- Grand Bandit King's Throne Dais & Overflowing Treasure Hoards PRESERVED at North Rim (Z = -678, facing South +Z!)
	local daisPos = BOSS_ARENA_SPEC.thronePos
	box(floors, "ThroneDaisStep1", 342, 382, -42.0, -40.4, -690, -666, ROCK_STEP, Enum.Material.Slate, true)
	box(floors, "ThroneDaisStep2", 348, 376, -40.4, -38.8, -689, -671, ROCK_WALL, Enum.Material.Cobblestone, true)
	local tCF = CFrame.new(362, -38.8, -680.5)
	makePart(details, "ThroneSeat", Vector3.new(7.4, 2.2, 5.8), tCF * CFrame.new(0, 1.1, 0), TIMBER_DARK, Enum.Material.Wood, true)
	makePart(details, "ThroneBack", Vector3.new(7.0, 10.4, 1.3), tCF * CFrame.new(0, 6.0, -2.4), TIMBER_DARK, Enum.Material.WoodPlanks, true)
	makePart(details, "ThroneCrown", Vector3.new(8.2, 2.0, 1.5), tCF * CFrame.new(0, 11.6, -2.4), IRON_DARK, Enum.Material.Metal, true)
	makePart(details, "ThroneGoldCrest", Vector3.new(2.5, 2.5, 0.55), tCF * CFrame.new(0, 8.8, -1.65) * CFrame.Angles(0, 0, math.rad(45)), GOLD_BRIGHT, Enum.Material.Metal, false)
	makePart(details, "ThroneArmL", Vector3.new(1.3, 3.6, 5.6), tCF * CFrame.new(-3.5, 1.9, 0), TIMBER_MID, Enum.Material.Wood, true)
	makePart(details, "ThroneArmR", Vector3.new(1.3, 3.6, 5.6), tCF * CFrame.new(3.5, 1.9, 0), TIMBER_MID, Enum.Material.Wood, true)
	for _, bx in { -12.5, 12.5 } do
		addBanditBanner(details, daisPos + Vector3.new(bx, 0, -5.5), 0, 15.0)
	end
	addTreasureHoard(details, Vector3.new(338, -42.0, -666), 28)
	addTreasureHoard(details, Vector3.new(386, -42.0, -665), -34)
	addTreasureHoard(details, Vector3.new(362, -40.4, -670.5), 8)
	addTreasureHoard(details, Vector3.new(324, -42.0, -654), 52)
	addTreasureHoard(details, Vector3.new(400, -42.0, -654), -48)
	addCrateBarrelCluster(details, Vector3.new(316, -42.0, -638), 45)
	addCrateBarrelCluster(details, Vector3.new(408, -42.0, -638), -50)

	-- ============================================================================
	-- 10. BLOXY CEILING MOSS & HANGING MOSS VINES (Damp Subterranean Atmosphere!)
	--     Every vine clears floor + 8.5+ studs so walking/combat sightlines stay crisp!
	-- ============================================================================
	local mossSpecs: { { pos: Vector3, sx: number, sz: number, drop: number } } = {
		-- 1. Entry Archway & Ramp (ceil 27.6..29.8, floor 14..18)
		{ pos = Vector3.new(296, 27.6, -176), sx = 7.5, sz = 6.5, drop = 4.2 },
		{ pos = Vector3.new(309, 29.8, -168), sx = 8.0, sz = 7.0, drop = 4.6 },
		-- 2. Upper Main Mine Gallery (ceil 33.0, 37.0, 41.5, floor 18..29)
		{ pos = Vector3.new(324, 33.0, -172), sx = 10.5, sz = 9.0, drop = 5.4 },
		{ pos = Vector3.new(340, 33.0, -190), sx = 9.5, sz = 8.5, drop = 5.2 },
		{ pos = Vector3.new(326, 37.0, -210), sx = 11.0, sz = 10.0, drop = 5.5 },
		{ pos = Vector3.new(339, 37.0, -234), sx = 10.0, sz = 9.5, drop = 4.8 },
		{ pos = Vector3.new(325, 41.5, -258), sx = 11.5, sz = 10.5, drop = 5.6 },
		{ pos = Vector3.new(339, 41.5, -284), sx = 10.0, sz = 9.0, drop = 4.5 },
		-- Upper Branches 1 & 2 (ceil 36.5 & 41.0)
		{ pos = Vector3.new(364, 36.5, -218), sx = 10.5, sz = 9.5, drop = 4.0 },
		{ pos = Vector3.new(384, 36.5, -222), sx = 9.0, sz = 9.0, drop = 3.2 },
		{ pos = Vector3.new(368, 41.0, -278), sx = 10.5, sz = 9.5, drop = 3.8 },
		{ pos = Vector3.new(388, 41.0, -282), sx = 9.5, sz = 8.5, drop = 3.0 },
		-- 3. First Chasm Suspension Bridge & Ravine (high vaulted ceil 50.5 -> dramatic moss curtains!)
		{ pos = Vector3.new(324, 50.5, -306), sx = 12.5, sz = 11.5, drop = 11.5 },
		{ pos = Vector3.new(346, 50.5, -318), sx = 13.5, sz = 12.0, drop = 12.5 },
		{ pos = Vector3.new(368, 50.5, -308), sx = 12.0, sz = 11.0, drop = 13.0 },
		{ pos = Vector3.new(334, 50.5, -334), sx = 11.5, sz = 10.5, drop = 11.0 },
		{ pos = Vector3.new(366, 50.5, -336), sx = 12.0, sz = 10.0, drop = 11.5 },
		-- 4. Winding 2-Leg Deep Mine Shaft Descent
		{ pos = Vector3.new(324, 38.0, -356), sx = 8.5, sz = 7.5, drop = 4.0 },
		{ pos = Vector3.new(333, 31.0, -374), sx = 8.5, sz = 7.5, drop = 4.2 },
		{ pos = Vector3.new(326, 25.5, -396), sx = 9.0, sz = 8.5, drop = 4.4 },
		{ pos = Vector3.new(332, 19.0, -415), sx = 8.5, sz = 7.5, drop = 4.0 },
		{ pos = Vector3.new(326, 11.8, -440), sx = 9.5, sz = 9.0, drop = 4.6 },
		{ pos = Vector3.new(348, 11.5, -442), sx = 8.0, sz = 8.0, drop = 4.2 },
		{ pos = Vector3.new(363, 4.5, -440), sx = 7.5, sz = 8.0, drop = 4.0 },
		{ pos = Vector3.new(377, -1.0, -444), sx = 7.5, sz = 8.0, drop = 4.2 },
		{ pos = Vector3.new(390, -8.5, -440), sx = 7.5, sz = 8.0, drop = 4.4 },
		-- 5. Deep Mine Crossroads Hub (ceil -16.5, floor -30.0)
		{ pos = Vector3.new(410, -16.5, -448), sx = 10.5, sz = 9.5, drop = 4.2 },
		{ pos = Vector3.new(425, -16.5, -432), sx = 10.5, sz = 9.5, drop = 4.4 },
		-- 6. Branch A — Deep Mining Cavern (ceil -16.5, floor -34.0 -> lush damp moss!)
		{ pos = Vector3.new(452, -16.5, -439), sx = 10.0, sz = 9.5, drop = 4.4 },
		{ pos = Vector3.new(476, -16.5, -424), sx = 12.0, sz = 11.0, drop = 6.8 },
		{ pos = Vector3.new(478, -16.5, -456), sx = 12.0, sz = 11.0, drop = 6.8 },
		{ pos = Vector3.new(504, -16.5, -434), sx = 13.0, sz = 12.0, drop = 7.2 },
		{ pos = Vector3.new(506, -16.5, -456), sx = 11.5, sz = 10.5, drop = 6.4 },
		-- 7. Branch B — Bandit Outpost (ceil -16.5, floor -28..-30)
		{ pos = Vector3.new(416, -16.5, -402), sx = 9.5, sz = 9.0, drop = 4.0 },
		{ pos = Vector3.new(382, -16.5, -408), sx = 10.5, sz = 9.5, drop = 3.2 },
		{ pos = Vector3.new(358, -16.5, -380), sx = 11.0, sz = 10.0, drop = 3.4 },
		-- 8. King's Gauntlet Boss Approach (ceil -16.5, floor -30..-42)
		{ pos = Vector3.new(416, -16.5, -478), sx = 10.0, sz = 10.0, drop = 5.2 },
		{ pos = Vector3.new(417, -16.5, -504), sx = 10.5, sz = 9.5, drop = 6.0 },
		{ pos = Vector3.new(388, -16.5, -503), sx = 10.5, sz = 9.5, drop = 6.8 },
		{ pos = Vector3.new(360, -16.5, -503), sx = 11.0, sz = 10.0, drop = 7.6 },
		{ pos = Vector3.new(356, -16.5, -534), sx = 11.0, sz = 10.5, drop = 8.4 },
		{ pos = Vector3.new(368, -16.5, -554), sx = 11.5, sz = 10.0, drop = 8.8 },
	}
	for mIdx, ms in mossSpecs do
		addCeilingMossCluster(details, ms.pos, ms.sx, ms.sz, ms.drop, mIdx * 13 + 7)
	end

	-- Outer Boss Arena Dome Rim Moss Curtains (around expanded perimeter radius ~42, central breach kept 100% clear!)
	for aIdx = 1, 10 do
		local ang = (aIdx / 10) * math.pi * 2 + 0.35
		local mx = arenaCenter.X + math.cos(ang) * 42.0
		local mz = arenaCenter.Z + math.sin(ang) * 42.0
		addCeilingMossCluster(details, Vector3.new(mx, -17.6, mz), 12.5, 11.5, 9.4, 200 + aIdx * 17)
	end

	mineModel.Parent = landmarksFolder
	if terrainFolder then
		mineModel:SetAttribute("BuiltInOverworld", true)
	end
end

return BanditMineBuilder
