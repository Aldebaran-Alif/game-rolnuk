--!strict
-- Client Controller for First Boss: The Bandit King (BANDIT KING'S DEN)
--   1. Procedural 60 FPS Articulated Cloak Physics (CloakJoint1..3 driven by gravity,
--      workspace.GlobalWind, boss velocity, aerial fall, dashes, and greatsword swings!)
--   2. Procedural 60 FPS R6 Boss Animations (V2 aerial plunge, 3-pt hero landing, iron-arm gate seal,
--      Old Greatsword slash combos, Heavy Yellow cleave, Unparryable Red Eye Flare slam, stagger/death).
--   3. V2 ULTRAKILL Entrance Cutscene: camera tilts up -> ceiling shatters with falling rock boulders
--      & slow-mo aerial drop -> instant 100% speed crater slam + screen shake + BossCeilingCrash SFX ->
--      clean small PilgrammedInkTheme dialogue "Looking for this?" right above HP & Mana bars ->
--      Iron-Arm Gate Seal slam -> Boss HP Bar + Poise Bar + Boss Battle Music!

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local ZoneAudioConfig = require(Shared:WaitForChild("ZoneAudioConfig"))

local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local PilgrammedVFX = require(script.Parent:WaitForChild("PilgrammedVFX"))
local PilgrammedVfxAssets = require(script.Parent:WaitForChild("PilgrammedVfxAssets"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))
local ZoneAudioController = require(script.Parent:WaitForChild("ZoneAudioController"))

local LocalPlayer = Players.LocalPlayer

local BanditKingBossClient = {}

-- ============================================================================
-- ACTIVE BOSS TRACKING, R6 RIG & PROCEDURAL CLOAK STATE
-- ============================================================================
type BossRigState = {
	model: Model,
	hum: Humanoid,
	root: BasePart,
	head: BasePart,
	torso: BasePart,
	rootJoint: Motor6D?,
	neck: Motor6D?,
	leftSh: Motor6D?,
	rightSh: Motor6D?,
	leftHip: Motor6D?,
	rightHip: Motor6D?,
	rightGrip: Motor6D?,
	cloakJoints: { Motor6D },
	cloakAnglesX: { number },
	cloakAnglesZ: { number },
	cloakVelX: { number },
	cloakVelZ: { number },
	lastPos: Vector3,
	conns: { RBXScriptConnection },
}

local activeBoss: BossRigState? = nil
local bossFightActive = false

-- Cutscene state
type CutsceneStage = "None" | "Lookup" | "Plunge" | "Land" | "GateSeal"
local cutsceneStage: CutsceneStage = "None"
local cutsceneStageAt = 0
local cutsceneCenter = Vector3.new(362, -42, -628)
local cutsceneCeilingY = -16.6
local cutsceneGateZ = -566.5
local cutsceneCamFrom = CFrame.identity
local cutsceneSlowMo = 1.0
local origFov = 70

-- Falling ceiling boulders (simulated with slow-mo time scale -> snaps to 100% speed on Boss impact!)
type FallingBoulder = {
	part: Part,
	pos: Vector3,
	vel: Vector3,
	rot: CFrame,
	rotVel: Vector3,
	age: number,
	maxAge: number,
}
local fallingBoulders: { FallingBoulder } = {}

-- Undertale Sans-style flickering red warning zones (Floor / Wall / Ceiling)
type ActiveBarrageWarn = {
	id: number,
	part: Part,
	box: SelectionBox,
	startedAt: number,
	duration: number,
}
local activeBarrageWarns: { ActiveBarrageWarn } = {}

local function spawnPlungeAirStreak(topPos: Vector3, bottomPos: Vector3, durationSec: number)
	local container = PilgrammedVfxAssets.GetContainer()
	local mid = topPos:Lerp(bottomPos, 0.5)
	local len = (topPos - bottomPos).Magnitude
	local streak = Instance.new("Part")
	streak.Name = "V2PlungeStreak"
	streak.Anchored = true
	streak.CanCollide = false
	streak.CanQuery = false
	streak.CanTouch = false
	streak.CastShadow = false
	streak.Material = Enum.Material.Neon
	streak.Color = Color3.fromRGB(255, 224, 158)
	streak.Transparency = 0.25
	streak.Size = Vector3.new(0.75, math.max(4, len), 0.75)
	streak.CFrame = CFrame.new(mid)
	streak.Parent = container
	TweenService:Create(streak, TweenInfo.new(durationSec, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Size = Vector3.new(2.2, math.max(4, len), 2.2),
	}):Play()
	Debris:AddItem(streak, durationSec + 0.08)
end

local function clearBarrageWarnById(id: number)
	local i = 1
	while i <= #activeBarrageWarns do
		local w = activeBarrageWarns[i]
		if w.id == id then
			if w.part.Parent then
				w.part:Destroy()
			end
			table.remove(activeBarrageWarns, i)
		else
			i += 1
		end
	end
end

local function spawnBarrageTelegraph(id: number, surface: string, zoneCF: CFrame, zoneSize: Vector3, duration: number)
	local container = PilgrammedVfxAssets.GetContainer()
	local part = Instance.new("Part")
	part.Name = "SansBarrageWarn_" .. tostring(id)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 34, 38)
	part.Transparency = 0.58

	-- Position a crisp red highlight plate/prism cleanly on Floor, Side Wall, or Ceiling!
	if surface == "Floor" then
		part.Size = Vector3.new(zoneSize.X, 0.35, zoneSize.Z)
		part.CFrame = zoneCF * CFrame.new(0, -zoneSize.Y * 0.5 + 0.25, 0)
	elseif surface == "Wall" then
		part.Size = Vector3.new(zoneSize.X, zoneSize.Y * 0.72, zoneSize.Z)
		part.CFrame = zoneCF
	else
		-- Ceiling warning prism highlighting the exact drop column & ceiling impact slab
		part.Size = Vector3.new(zoneSize.X, zoneSize.Y, zoneSize.Z)
		part.CFrame = zoneCF
	end
	part.Parent = container

	local sel = Instance.new("SelectionBox")
	sel.Adornee = part
	sel.Color3 = Color3.fromRGB(255, 52, 52)
	sel.SurfaceColor3 = Color3.fromRGB(255, 24, 30)
	sel.LineThickness = 0.14
	sel.Transparency = 0.05
	sel.SurfaceTransparency = 0.76
	sel.Parent = part

	table.insert(activeBarrageWarns, {
		id = id,
		part = part,
		box = sel,
		startedAt = os.clock(),
		duration = math.max(0.25, duration),
	})
end

local function stepBarrageWarns(now: number)
	local i = 1
	while i <= #activeBarrageWarns do
		local w = activeBarrageWarns[i]
		local elapsed = now - w.startedAt
		if not w.part.Parent or elapsed >= w.duration + 0.12 then
			if w.part.Parent then
				w.part:Destroy()
			end
			table.remove(activeBarrageWarns, i)
		else
			-- Classic Undertale Sans sharp red-white warning flicker (~13 Hz)!
			local flashOn = (math.floor(elapsed * 24) % 2) == 0
			local urg = math.clamp(elapsed / w.duration, 0, 1)
			w.part.Color = if flashOn then Color3.fromRGB(255, 42, 42) else Color3.fromRGB(255, 196, 172)
			w.part.Transparency = if flashOn then (0.48 - 0.16 * urg) else 0.78
			w.box.Color3 = if flashOn then Color3.fromRGB(255, 36, 40) else Color3.fromRGB(255, 224, 210)
			w.box.SurfaceTransparency = if flashOn then 0.68 else 0.90
			i += 1
		end
	end
end

local function spawnBarrageStrike(id: number, surface: string, zoneCF: CFrame, zoneSize: Vector3)
	clearBarrageWarnById(id)
	local container = PilgrammedVfxAssets.GetContainer()
	local impactPos = zoneCF.Position
	SfxController.Play("BossGateSeal", nil, { isLocal = true, volumeMult = 0.85, pitchMult = 1.18 })
	PilgrammedVfxAssets.TriggerCameraShake(0.46, impactPos, 115)

	if surface == "Floor" then
		-- 8 jagged Iron & Stone Earthspikes erupting upward along the lane!
		local count = 8
		for idx = 1, count do
			local u = ((idx - 0.5) / count) - 0.5
			local ox = (if idx % 2 == 0 then 2.2 else -2.2) + (math.random() - 0.5) * 1.4
			local oz = u * (zoneSize.Z - 2.6)
			local spikeH = 9.5 + (idx % 3) * 2.4
			local spikeW = 2.6 + (idx % 2) * 0.8
			local isIron = (idx % 2 == 0)

			local sp = Instance.new("Part")
			sp.Name = "EarthspikePillar_" .. tostring(idx)
			sp.Anchored = true
			sp.CanCollide = false
			sp.CanQuery = false
			sp.CanTouch = false
			sp.CastShadow = false
			sp.Size = Vector3.new(spikeW, spikeH, spikeW)
			sp.Color = if isIron then Color3.fromRGB(64, 68, 76) else Color3.fromRGB(88, 78, 68)
			sp.Material = if isIron then Enum.Material.Metal else Enum.Material.Rock
			local baseY = -zoneSize.Y * 0.5
			local tilt = CFrame.Angles(math.rad((math.random() - 0.5) * 14), math.rad(idx * 35), math.rad((math.random() - 0.5) * 14))
			local startCF = zoneCF * CFrame.new(ox, baseY - spikeH * 0.5, oz) * tilt
			local peakCF = zoneCF * CFrame.new(ox, baseY + spikeH * 0.44, oz) * tilt
			sp.CFrame = startCF
			sp.Parent = container

			TweenService:Create(sp, TweenInfo.new(0.11, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = peakCF }):Play()
			task.delay(0.55, function()
				if sp.Parent then
					TweenService:Create(sp, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						CFrame = startCF,
						Transparency = 1,
					}):Play()
				end
			end)
			Debris:AddItem(sp, 0.90)
		end
		PilgrammedVFX.PlayRockSlamImpact(zoneCF * Vector3.new(0, -zoneSize.Y * 0.5, 0), 11.0)
	elseif surface == "Wall" then
		-- 6 heavy Iron & Rock Wall Pillars blasting horizontally across the arena lane!
		local count = 6
		for idx = 1, count do
			local row = math.floor((idx - 1) / 3) -- 0 or 1
			local col = (idx - 1) % 3 - 1 -- -1, 0, 1
			local ox = col * 3.4 + (math.random() - 0.5) * 0.8
			local oy = (if row == 0 then -2.0 else 2.0) + (math.random() - 0.5) * 0.7
			local len = zoneSize.Z * (0.88 + (idx % 2) * 0.14)
			local isIron = (idx % 2 == 1)

			local sp = Instance.new("Part")
			sp.Name = "WallIronPillar_" .. tostring(idx)
			sp.Anchored = true
			sp.CanCollide = false
			sp.CanQuery = false
			sp.CanTouch = false
			sp.CastShadow = false
			sp.Size = Vector3.new(2.2, 2.2, len)
			sp.Color = if isIron then Color3.fromRGB(68, 72, 82) else Color3.fromRGB(86, 76, 68)
			sp.Material = if isIron then Enum.Material.Metal else Enum.Material.Rock
			-- Shoot forward along -Z of zoneCF (zoneCF looks along shootDir!)
			local startCF = zoneCF * CFrame.new(ox, oy, zoneSize.Z * 0.65)
			local peakCF = zoneCF * CFrame.new(ox, oy, 0)
			sp.CFrame = startCF
			sp.Parent = container

			TweenService:Create(sp, TweenInfo.new(0.12, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), { CFrame = peakCF }):Play()
			task.delay(0.54, function()
				if sp.Parent then
					TweenService:Create(sp, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						CFrame = startCF,
						Transparency = 1,
					}):Play()
				end
			end)
			Debris:AddItem(sp, 0.90)
		end
	else
		-- Ceiling Stalactite Iron-Rock Barrage plunging straight down from above!
		local count = 7
		for idx = 1, count do
			local ang = (idx / count) * math.pi * 2
			local rad = if idx == 1 then 0 else (3.6 + (idx % 2) * 2.2)
			local ox = math.cos(ang) * rad
			local oz = math.sin(ang) * rad
			local h = 11.5 + (idx % 3) * 2.5
			local isIron = (idx % 2 == 0)

			local sp = Instance.new("Part")
			sp.Name = "CeilingRockSpike_" .. tostring(idx)
			sp.Anchored = true
			sp.CanCollide = false
			sp.CanQuery = false
			sp.CanTouch = false
			sp.CastShadow = false
			sp.Size = Vector3.new(2.6, h, 2.6)
			sp.Color = if isIron then Color3.fromRGB(64, 68, 76) else Color3.fromRGB(84, 74, 66)
			sp.Material = if isIron then Enum.Material.Metal else Enum.Material.Rock
			local startCF = zoneCF * CFrame.new(ox, zoneSize.Y * 0.5 + 3.0, oz) * CFrame.Angles(0, ang, 0)
			local peakCF = zoneCF * CFrame.new(ox, -zoneSize.Y * 0.5 + h * 0.44, oz) * CFrame.Angles(0, ang, 0)
			sp.CFrame = startCF
			sp.Parent = container

			TweenService:Create(sp, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = peakCF }):Play()
			task.delay(0.60, function()
				if sp.Parent then
					TweenService:Create(sp, TweenInfo.new(0.28), { Transparency = 1 }):Play()
				end
			end)
			Debris:AddItem(sp, 0.95)
		end
		task.delay(0.12, function()
			PilgrammedVFX.PlayRockSlamImpact(zoneCF * Vector3.new(0, -zoneSize.Y * 0.5, 0), 12.5)
		end)
	end
end

-- ============================================================================
-- PILGRAMMED INK THEME BOSS HUD (Top-Center HP + Poise Bar & Above-Vitals Dialogue)
-- ============================================================================
local bossGui: ScreenGui? = nil
local bossBarWrap: Frame? = nil
local bossNameLbl: TextLabel? = nil
local bossSubLbl: TextLabel? = nil
local hpFill: Frame? = nil
local hpGhost: Frame? = nil
local hpValLbl: TextLabel? = nil
local poiseFill: Frame? = nil
local dialogueWrap: Frame? = nil
local dialogueLbl: TextLabel? = nil
local dialogueStroke: UIStroke? = nil
local victoryWrap: Frame? = nil
local victoryLbl: TextLabel? = nil

local displayHpRatio = 1
local ghostHpRatio = 1
local displayPoiseRatio = 1
local dialogueHideToken = 0

local function buildBossHud()
	if bossGui and bossGui.Parent then
		return
	end
	local pg = LocalPlayer:WaitForChild("PlayerGui")
	local existing = pg:FindFirstChild("PilgrammedBossHud")
	if existing then
		existing:Destroy()
	end

	local sg = Instance.new("ScreenGui")
	sg.Name = "PilgrammedBossHud"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 16
	sg.Parent = pg
	bossGui = sg

	-- 1. Top-Center Boss HP Bar + Poise Bar (PilgrammedInkTheme)
	local wrap = Instance.new("Frame")
	wrap.Name = "BossBarContainer"
	wrap.AnchorPoint = Vector2.new(0.5, 0)
	wrap.Position = UDim2.new(0.5, 0, 0, 44)
	wrap.Size = UDim2.fromOffset(520, 76)
	wrap.BackgroundTransparency = 1
	wrap.Visible = false
	wrap.Parent = sg
	bossBarWrap = wrap

	local title = Instance.new("TextLabel")
	title.Name = "BossTitle"
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 0)
	title.Size = UDim2.new(1, 0, 0, 26)
	title.BackgroundTransparency = 1
	title.FontFace = InkTheme.FONT_TITLE
	title.TextSize = 24
	title.TextColor3 = InkTheme.COLORS.InkWhite
	title.Text = "The Bandit King"
	title.ZIndex = 5
	title.Parent = wrap
	InkTheme.AddInkTextStroke(title, 2.2)
	bossNameLbl = title

	local sub = Instance.new("TextLabel")
	sub.Name = "BossSubtitle"
	sub.AnchorPoint = Vector2.new(0.5, 0)
	sub.Position = UDim2.new(0.5, 0, 0, 23)
	sub.Size = UDim2.new(1, 0, 0, 16)
	sub.BackgroundTransparency = 1
	sub.FontFace = InkTheme.FONT_ITALIC_REG
	sub.TextSize = 13
	sub.TextColor3 = Color3.fromRGB(224, 198, 162)
	sub.Text = "Sovereign of Iron"
	sub.ZIndex = 5
	sub.Parent = wrap
	InkTheme.AddInkTextStroke(sub, 1.4)
	bossSubLbl = sub

	-- HP Bar frame with Pilgrammed ink border & corner filigree
	local hpOuter = Instance.new("Frame")
	hpOuter.Name = "BossHpOuter"
	hpOuter.AnchorPoint = Vector2.new(0.5, 0)
	hpOuter.Position = UDim2.new(0.5, 0, 0, 42)
	hpOuter.Size = UDim2.new(1, 0, 0, 20)
	hpOuter.BackgroundTransparency = 1
	hpOuter.BorderSizePixel = 0
	hpOuter.ZIndex = 3
	hpOuter.Parent = wrap

	InkTheme.CreateSketchBarFrame(hpOuter, 3, Color3.fromRGB(18, 14, 16), InkTheme.COLORS.InkWhite, 0.04, false)

	local hpClip = Instance.new("Frame")
	hpClip.Name = "HpClip"
	hpClip.Size = UDim2.fromScale(1, 1)
	hpClip.BackgroundTransparency = 1
	hpClip.ClipsDescendants = true
	hpClip.ZIndex = 4
	hpClip.Parent = hpOuter

	local ghost = Instance.new("Frame")
	ghost.Name = "GhostFill"
	ghost.Size = UDim2.fromScale(1, 1)
	ghost.BackgroundColor3 = Color3.fromRGB(255, 198, 120)
	ghost.BorderSizePixel = 0
	ghost.ZIndex = 4
	ghost.Parent = hpClip
	hpGhost = ghost

	local fill = Instance.new("Frame")
	fill.Name = "HpFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(194, 34, 38)
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = hpClip
	hpFill = fill

	local hpGrad = Instance.new("UIGradient")
	hpGrad.Rotation = 90
	hpGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(235, 215, 215)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 120, 124)),
	})
	hpGrad.Parent = fill

	local hpTxt = Instance.new("TextLabel")
	hpTxt.Name = "HpText"
	hpTxt.Size = UDim2.fromScale(1, 1)
	hpTxt.BackgroundTransparency = 1
	hpTxt.FontFace = InkTheme.FONT_BOLD
	hpTxt.TextSize = 13
	hpTxt.TextColor3 = InkTheme.COLORS.InkWhite
	hpTxt.Text = "520 / 520"
	hpTxt.ZIndex = 10
	hpTxt.Parent = hpOuter
	InkTheme.AddInkTextStroke(hpTxt, 1.5)
	hpValLbl = hpTxt

	-- Poise Bar directly beneath Boss HP Bar (amber-gold with Pilgrammed sketch bar frame!)
	local poiseOuter = Instance.new("Frame")
	poiseOuter.Name = "BossPoiseOuter"
	poiseOuter.AnchorPoint = Vector2.new(0.5, 0)
	poiseOuter.Position = UDim2.new(0.5, 0, 0, 66)
	poiseOuter.Size = UDim2.new(0.76, 0, 0, 9)
	poiseOuter.BackgroundTransparency = 1
	poiseOuter.BorderSizePixel = 0
	poiseOuter.ZIndex = 3
	poiseOuter.Parent = wrap

	InkTheme.CreateSketchBarFrame(poiseOuter, 3, Color3.fromRGB(18, 16, 18), Color3.fromRGB(235, 210, 148), 0.06, true)

	local poiseClip = Instance.new("Frame")
	poiseClip.Name = "PoiseClip"
	poiseClip.Size = UDim2.fromScale(1, 1)
	poiseClip.BackgroundTransparency = 1
	poiseClip.ClipsDescendants = true
	poiseClip.ZIndex = 4
	poiseClip.Parent = poiseOuter

	local pFill = Instance.new("Frame")
	pFill.Name = "PoiseFill"
	pFill.Size = UDim2.fromScale(1, 1)
	pFill.BackgroundColor3 = Color3.fromRGB(242, 194, 68)
	pFill.BorderSizePixel = 0
	pFill.ZIndex = 5
	pFill.Parent = poiseClip
	poiseFill = pFill

	-- 2. Crisp Small Boss Dialogue Line right ABOVE HP Bar & Mana Bar (PilgrammedInkTheme!)
	--    HP & Mana bars sit near bottom -104px; dialogue sits cleanly right above at bottom -142px!
	local dWrap = Instance.new("Frame")
	dWrap.Name = "BossDialogueLine"
	dWrap.AnchorPoint = Vector2.new(0.5, 1)
	dWrap.Position = UDim2.new(0.5, 0, 1, -138)
	dWrap.Size = UDim2.fromOffset(360, 32)
	dWrap.BackgroundTransparency = 1
	dWrap.Visible = false
	dWrap.Parent = sg
	dialogueWrap = dWrap

	local dLbl = Instance.new("TextLabel")
	dLbl.Name = "LineText"
	dLbl.Size = UDim2.fromScale(1, 1)
	dLbl.BackgroundTransparency = 1
	dLbl.FontFace = InkTheme.FONT_ITALIC
	dLbl.TextSize = 19
	dLbl.TextColor3 = Color3.fromRGB(248, 240, 224)
	dLbl.TextTransparency = 1
	dLbl.Text = ""
	dLbl.ZIndex = 8
	dLbl.Parent = dWrap
	dialogueLbl = dLbl

	local dSt = InkTheme.AddInkTextStroke(dLbl, 2.0, 1)
	dialogueStroke = dSt

	-- 3. Victory Banner
	local vWrap = Instance.new("Frame")
	vWrap.Name = "BossVictoryBanner"
	vWrap.AnchorPoint = Vector2.new(0.5, 0.5)
	vWrap.Position = UDim2.new(0.5, 0, 0.30, 0)
	vWrap.Size = UDim2.fromOffset(640, 68)
	vWrap.BackgroundTransparency = 1
	vWrap.Visible = false
	vWrap.Parent = sg
	victoryWrap = vWrap

	local vLbl = Instance.new("TextLabel")
	vLbl.Name = "VictoryText"
	vLbl.Size = UDim2.fromScale(1, 1)
	vLbl.BackgroundTransparency = 1
	vLbl.FontFace = InkTheme.FONT_TITLE
	vLbl.TextSize = 26
	vLbl.TextWrapped = true
	vLbl.TextColor3 = Color3.fromRGB(255, 226, 128)
	vLbl.Text = ""
	vLbl.ZIndex = 9
	vLbl.Parent = vWrap
	InkTheme.AddInkTextStroke(vLbl, 2.6)
	victoryLbl = vLbl
end

local function showBossDialogueLine(text: string, durationSec: number)
	buildBossHud()
	if not (dialogueWrap and dialogueLbl and dialogueStroke) then
		return
	end
	dialogueHideToken += 1
	local tok = dialogueHideToken
	dialogueWrap.Visible = true
	dialogueLbl.Text = '"' .. text .. '"'
	dialogueLbl.TextTransparency = 1
	dialogueStroke.Transparency = 1
	dialogueWrap.Position = UDim2.new(0.5, 0, 1, -132)

	TweenService:Create(dialogueWrap, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 1, -142),
	}):Play()
	TweenService:Create(dialogueLbl, TweenInfo.new(0.22), { TextTransparency = 0 }):Play()
	TweenService:Create(dialogueStroke, TweenInfo.new(0.22), { Transparency = 0 }):Play()

	task.delay(durationSec, function()
		if dialogueHideToken ~= tok or not (dialogueWrap and dialogueLbl and dialogueStroke) then
			return
		end
		TweenService:Create(dialogueLbl, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		TweenService:Create(dialogueStroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		task.delay(0.38, function()
			if dialogueHideToken == tok and dialogueWrap then
				dialogueWrap.Visible = false
			end
		end)
	end)
end

local function showBossHud(name: string, subtitle: string, hp: number, maxHp: number, poise: number, maxPoise: number)
	buildBossHud()
	if not (bossBarWrap and bossNameLbl and bossSubLbl and hpFill and hpGhost and hpValLbl and poiseFill) then
		return
	end
	bossNameLbl.Text = name
	bossSubLbl.Text = subtitle
	displayHpRatio = math.clamp(hp / math.max(1, maxHp), 0, 1)
	ghostHpRatio = displayHpRatio
	displayPoiseRatio = math.clamp(poise / math.max(1, maxPoise), 0, 1)
	hpFill.Size = UDim2.fromScale(displayHpRatio, 1)
	hpGhost.Size = UDim2.fromScale(ghostHpRatio, 1)
	poiseFill.Size = UDim2.fromScale(displayPoiseRatio, 1)
	hpValLbl.Text = string.format("%d / %d", math.max(0, math.floor(hp + 0.5)), math.floor(maxHp + 0.5))
	bossBarWrap.Visible = true
end

local function hideBossHud()
	if bossBarWrap then
		bossBarWrap.Visible = false
	end
end

local function showVictoryBanner(text: string)
	buildBossHud()
	if not (victoryWrap and victoryLbl) then
		return
	end
	victoryLbl.Text = text
	victoryLbl.TextTransparency = 1
	victoryWrap.Visible = true
	TweenService:Create(victoryLbl, TweenInfo.new(0.32), { TextTransparency = 0 }):Play()
	task.delay(3.2, function()
		if victoryLbl and victoryWrap then
			TweenService:Create(victoryLbl, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
			task.delay(0.48, function()
				if victoryWrap then
					victoryWrap.Visible = false
				end
			end)
		end
	end)
end

-- ============================================================================
-- FALLING CEILING DEBRIS (Slow-Mo -> Instant 100% Speed Snap!)
-- ============================================================================
local function spawnCeilingBreachDebris(breachPos: Vector3, count: number)
	local container = PilgrammedVfxAssets.GetContainer()
	for i = 1, count do
		local sz = 1.2 + math.random() * 2.1
		local p = Instance.new("Part")
		p.Name = "BossBreachBoulder_" .. tostring(i)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(sz, sz * (0.65 + math.random() * 0.55), sz * (0.75 + math.random() * 0.45))
		p.Color = if i % 2 == 0 then Color3.fromRGB(68, 62, 58) else Color3.fromRGB(84, 76, 68)
		p.Material = if i % 3 == 0 then Enum.Material.Slate else Enum.Material.Rock
		local ang = (i / count) * math.pi * 2 + math.random() * 0.4
		local rad = 1.5 + math.random() * 9.5
		local startPos = breachPos + Vector3.new(math.cos(ang) * rad, -0.5 + math.random() * 2.0, math.sin(ang) * rad)
		p.CFrame = CFrame.new(startPos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		p.Parent = container
		Debris:AddItem(p, 4.0)

		table.insert(fallingBoulders, {
			part = p,
			pos = startPos,
			vel = Vector3.new(math.cos(ang) * (4 + math.random() * 9), -12 - math.random() * 14, math.sin(ang) * (4 + math.random() * 9)),
			rot = p.CFrame - p.CFrame.Position,
			rotVel = Vector3.new(math.random(-5, 5), math.random(-5, 5), math.random(-5, 5)),
			age = 0,
			maxAge = 2.6 + math.random() * 0.8,
		})
	end
end

local function stepFallingBoulders(dt: number)
	if #fallingBoulders == 0 then
		return
	end
	local effDt = dt * cutsceneSlowMo
	local floorY = cutsceneCenter.Y + 0.6
	local i = 1
	while i <= #fallingBoulders do
		local b = fallingBoulders[i]
		b.age += effDt
		if not b.part.Parent or b.age >= b.maxAge then
			if b.part.Parent then
				b.part:Destroy()
			end
			table.remove(fallingBoulders, i)
		else
			b.vel += Vector3.new(0, -62 * effDt, 0)
			b.pos += b.vel * effDt
			if b.pos.Y <= floorY then
				b.pos = Vector3.new(b.pos.X, floorY, b.pos.Z)
				b.vel = Vector3.new(b.vel.X * 0.42, math.abs(b.vel.Y) * 0.22, b.vel.Z * 0.42)
				b.rotVel *= 0.65
			end
			b.rot *= CFrame.Angles(b.rotVel.X * effDt, b.rotVel.Y * effDt, b.rotVel.Z * effDt)
			b.part.CFrame = CFrame.new(b.pos) * b.rot
			if b.age > b.maxAge * 0.68 then
				b.part.Transparency = math.clamp((b.age - b.maxAge * 0.68) / (b.maxAge * 0.32), 0, 1)
			end
			i += 1
		end
	end
end

-- ============================================================================
-- PROCEDURAL 60 FPS R6 BOSS ANIMATION & CLOAK PHYSICS
-- ============================================================================
local function findMotor(parent: Instance, name: string): Motor6D?
	local inst = parent:FindFirstChild(name)
	return if inst and inst:IsA("Motor6D") then inst else nil
end

local function cleanupBossRig()
	local st = activeBoss
	if not st then
		return
	end
	for _, c in st.conns do
		c:Disconnect()
	end
	activeBoss = nil
end

local function attachBossRig(model: Model)
	if activeBoss and activeBoss.model == model then
		return
	end
	cleanupBossRig()

	local hum = model:WaitForChild("Humanoid", 5)
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local head = model:WaitForChild("Head", 5)
	local torso = model:WaitForChild("Torso", 5)
	local rightArm = model:WaitForChild("Right Arm", 5)
	if not (hum and hum:IsA("Humanoid") and root and root:IsA("BasePart") and head and head:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return
	end

	-- Gather Cloak Motor6Ds (CloakJoint1 on Torso, CloakJoint2 on CloakSeg1, CloakJoint3 on CloakSeg2)
	local cloakJoints: { Motor6D } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and string.sub(d.Name, 1, 10) == "CloakJoint" then
			local idx = tonumber(string.sub(d.Name, 11))
			if idx then
				cloakJoints[idx] = d
			end
		end
	end

	local st: BossRigState = {
		model = model,
		hum = hum,
		root = root,
		head = head,
		torso = torso,
		rootJoint = findMotor(root, "RootJoint"),
		neck = findMotor(torso, "Neck"),
		leftSh = findMotor(torso, "Left Shoulder"),
		rightSh = findMotor(torso, "Right Shoulder"),
		leftHip = findMotor(torso, "Left Hip"),
		rightHip = findMotor(torso, "Right Hip"),
		rightGrip = if rightArm then findMotor(rightArm, "RightGrip") else nil,
		cloakJoints = cloakJoints,
		cloakAnglesX = { 0, 0, 0 },
		cloakAnglesZ = { 0, 0, 0 },
		cloakVelX = { 0, 0, 0 },
		cloakVelZ = { 0, 0, 0 },
		lastPos = root.Position,
		conns = {},
	}
	activeBoss = st

	-- Listen to Boss telegraph attributes -> Red Eye Flare (Unparryable) / 4-Pt Yellow Heavy Flash!
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyTelegraphT"):Connect(function()
		local atkId = model:GetAttribute("EnemyTelegraph")
		if atkId == "" or atkId == nil then
			return
		end
		local isUnparry = (model:GetAttribute("EnemyTelegraphUnparryable") == true)
		local isHeavy = (model:GetAttribute("EnemyTelegraphHeavy") == true)
		local wAttr = model:GetAttribute("EnemyTelegraphWindup")
		local windup = if typeof(wAttr) == "number" and wAttr > 0.15 then wAttr else 0.72

		if isUnparry then
			PilgrammedVFX.PlayUnparryableEyeFlare(model, windup)
			SfxController.Play("UnparryableTelegraph", head)
		elseif isHeavy then
			local blade = model:FindFirstChild("SwordBlade")
			if blade and blade:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(blade, true, false)
			else
				PilgrammedVFX.PlayBladeGlint(head, true, false)
			end
			PilgrammedVFX.PlayHeavyBodyHighlight(model, windup, false)
			SfxController.Play("HeavyCharge", root)
		else
			local blade = model:FindFirstChild("SwordBlade")
			if blade and blade:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(blade, false, false)
			end
		end
	end))

	table.insert(st.conns, model.Destroying:Connect(function()
		if activeBoss == st then
			cleanupBossRig()
		end
	end))
end

local function stepBossRigAndCloak(dt: number, now: number)
	local st = activeBoss
	if not (st and st.model.Parent and st.root.Parent) then
		return
	end

	local anim = (st.model:GetAttribute("BossAnim") :: string?) or "Idle"
	local animT = (st.model:GetAttribute("BossAnimT") :: number?) or now
	local elapsed = math.max(0, workspace:GetServerTimeNow() - animT)

	local rootTf = CFrame.identity
	local neckTf = CFrame.identity
	local lShTf = CFrame.identity
	local rShTf = CFrame.identity
	local lHipTf = CFrame.identity
	local rHipTf = CFrame.identity
	local gripTf = CFrame.identity
	local actionSwayX = 0
	local actionSwayZ = 0

	if anim == "CeilingPlunge" then
		-- Iconic V2 ULTRAKILL aerial drop pose: leaning forward, right knee tucked, Greatsword cocked back!
		rootTf = CFrame.new(0, 0, -0.35) * CFrame.Angles(math.rad(-26), math.rad(14), 0)
		neckTf = CFrame.Angles(math.rad(22), math.rad(-10), 0)
		rShTf = CFrame.Angles(math.rad(-135), math.rad(-22), math.rad(25))
		lShTf = CFrame.Angles(math.rad(42), math.rad(18), math.rad(-32))
		rHipTf = CFrame.Angles(math.rad(55), 0, math.rad(8))
		lHipTf = CFrame.Angles(math.rad(-22), 0, math.rad(-8))
		actionSwayX = 0.95 -- Cloak whips dramatically upward behind him while falling!
	elseif anim == "HeroLand" then
		-- Exact V2 ULTRAKILL landing sequence:
		--   0.00..0.40s: Deep 3-point crater kneel
		--   0.40..1.00s: Smooth slow rise to towering height facing player
		--   1.00..1.65s: Confident bolted Iron Right Arm raise/gesture ("Looking for this?")
		if elapsed < 1.00 then
			local rise = math.clamp((elapsed - 0.40) / 0.60, 0, 1)
			local k = 1 - (rise * rise * (3 - 2 * rise))
			rootTf = CFrame.new(0, 0, -1.75 * k) * CFrame.Angles(math.rad(-40 * k), math.rad(-18 * k), 0)
			neckTf = CFrame.Angles(math.rad(36 * k), math.rad(14 * k), 0)
			rShTf = CFrame.Angles(math.rad(-18 * k - 12 * (1 - k)), math.rad(-16), math.rad(14))
			lShTf = CFrame.Angles(math.rad(70 * k - 8 * (1 - k)), math.rad(14 * k), math.rad(-20 * k))
			rHipTf = CFrame.Angles(math.rad(74 * k), 0, math.rad(12 * k))
			lHipTf = CFrame.Angles(math.rad(-44 * k), 0, math.rad(-12 * k))
			actionSwayX = 0.60 * k
		else
			local g = math.clamp((elapsed - 1.00) / 0.32, 0, 1)
			local easeG = 1 - (1 - g) * (1 - g)
			rootTf = CFrame.Angles(math.rad(4 * easeG), math.rad(-14 * easeG), 0)
			neckTf = CFrame.Angles(math.rad(-4 * easeG), math.rad(14 * easeG), 0)
			-- Raises bolted Iron Right Arm forward showing off the stolen Iron Relic!
			rShTf = CFrame.Angles(math.rad(-12 + 96 * easeG), math.rad(-14 + 10 * easeG), math.rad(14 + 12 * easeG))
			lShTf = CFrame.Angles(math.rad(-8 + 14 * easeG), math.rad(8), math.rad(-14))
			gripTf = CFrame.Angles(math.rad(-20 * easeG), 0, 0)
			actionSwayX = 0.16 * easeG
		end
	elseif anim == "GateSealSlam" then
		-- Raises bolted Iron Right Arm high -> slams seismic shockwave to seal the Arena Gate!
		local u = math.clamp(elapsed / 0.72, 0, 1)
		if u < 0.42 then
			local w = u / 0.42
			rootTf = CFrame.Angles(math.rad(14 * w), math.rad(-22 * w), 0)
			rShTf = CFrame.Angles(math.rad(-160 * w), math.rad(-12), math.rad(18))
			lShTf = CFrame.Angles(math.rad(-20 * w), 0, math.rad(-18 * w))
		else
			local s = math.clamp((u - 0.42) / 0.25, 0, 1)
			rootTf = CFrame.Angles(math.rad(14 - 46 * s), math.rad(-22 + 48 * s), 0)
			rShTf = CFrame.Angles(math.rad(-160 + 235 * s), math.rad(15 * s), math.rad(10))
			lShTf = CFrame.Angles(math.rad(-35 * s), 0, math.rad(-24))
			actionSwayX = 0.48 * s
		end
	elseif anim == "Run" then
		local ph = now * 7.2
		local sw = math.sin(ph)
		rootTf = CFrame.new(0, 0, math.abs(sw) * 0.14) * CFrame.Angles(math.rad(-12), math.rad(sw * 6), 0)
		rShTf = CFrame.Angles(math.rad(-24 + sw * 14), math.rad(-12), math.rad(16))
		lShTf = CFrame.Angles(math.rad(-sw * 34), 0, math.rad(-10))
		rHipTf = CFrame.Angles(math.rad(-sw * 38), 0, 0)
		lHipTf = CFrame.Angles(math.rad(sw * 38), 0, 0)
		actionSwayX = 0.36
	elseif anim == "FrontRoll" then
		local u = math.clamp(elapsed / 0.38, 0, 1)
		local tuck = math.sin(u * math.pi)
		rootTf = CFrame.new(0, 0, -1.25 * tuck) * CFrame.Angles(math.rad(-360 * u), 0, 0)
		rShTf = CFrame.Angles(math.rad(55 * tuck), 0, math.rad(18 * tuck))
		lShTf = CFrame.Angles(math.rad(55 * tuck), 0, math.rad(-18 * tuck))
		rHipTf = CFrame.Angles(math.rad(68 * tuck), 0, 0)
		lHipTf = CFrame.Angles(math.rad(68 * tuck), 0, 0)
		actionSwayX = 1.05
	elseif anim == "BackRoll" then
		local u = math.clamp(elapsed / 0.38, 0, 1)
		local tuck = math.sin(u * math.pi)
		rootTf = CFrame.new(0, 0, -1.15 * tuck) * CFrame.Angles(math.rad(360 * u), 0, 0)
		rShTf = CFrame.Angles(math.rad(45 * tuck), 0, math.rad(18 * tuck))
		lShTf = CFrame.Angles(math.rad(45 * tuck), 0, math.rad(-18 * tuck))
		rHipTf = CFrame.Angles(math.rad(60 * tuck), 0, 0)
		lHipTf = CFrame.Angles(math.rad(60 * tuck), 0, 0)
		actionSwayX = 0.95
	elseif anim == "SideDashL" or anim == "SideDashR" or anim == "Dash" then
		local dirSign = if anim == "SideDashL" then -1 elseif anim == "SideDashR" then 1 else 0
		rootTf = CFrame.new(0, 0, -0.35) * CFrame.Angles(math.rad(-20), math.rad(dirSign * -18), math.rad(dirSign * -22))
		rShTf = CFrame.Angles(math.rad(-58), math.rad(-20), math.rad(24))
		lShTf = CFrame.Angles(math.rad(36), 0, math.rad(-26))
		rHipTf = CFrame.Angles(math.rad(30), 0, math.rad(dirSign * 14))
		lHipTf = CFrame.Angles(math.rad(-32), 0, math.rad(dirSign * 14))
		actionSwayX = 0.72
		actionSwayZ = -dirSign * 0.62
	elseif anim == "GreatswordCombo1" or anim == "GreatswordSlash1" then
		-- Right -> Left horizontal lunge cleave
		local u = math.clamp(elapsed / 0.92, 0, 1)
		if u < 0.44 then
			local w = u / 0.44
			rootTf = CFrame.Angles(math.rad(8 * w), math.rad(-40 * w), 0)
			rShTf = CFrame.Angles(math.rad(-98 * w), math.rad(-48 * w), math.rad(36 * w))
			lShTf = CFrame.Angles(math.rad(26 * w), math.rad(24 * w), math.rad(-18 * w))
		elseif u < 0.64 then
			local s = (u - 0.44) / 0.20
			rootTf = CFrame.Angles(math.rad(8 - 24 * s), math.rad(-40 + 92 * s), 0)
			rShTf = CFrame.Angles(math.rad(-98 + 174 * s), math.rad(-48 + 94 * s), math.rad(36 - 52 * s))
			lShTf = CFrame.Angles(math.rad(26 - 46 * s), 0, math.rad(-18))
			actionSwayZ = 0.62 * s
			actionSwayX = 0.36 * s
		else
			local r = (u - 0.64) / 0.36
			rootTf = CFrame.Angles(math.rad(-16 * (1 - r)), math.rad(52 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(76 * (1 - r)), math.rad(46 * (1 - r)), math.rad(-16 * (1 - r)))
		end
	elseif anim == "GreatswordCombo2" or anim == "GreatswordSlash2" then
		-- Left -> Right sweeping counter-cleave
		local u = math.clamp(elapsed / 0.90, 0, 1)
		if u < 0.40 then
			local w = u / 0.40
			rootTf = CFrame.Angles(math.rad(6 * w), math.rad(46 * w), 0)
			rShTf = CFrame.Angles(math.rad(70 * w), math.rad(52 * w), math.rad(-22 * w))
		elseif u < 0.60 then
			local s = (u - 0.40) / 0.20
			rootTf = CFrame.Angles(math.rad(6 - 22 * s), math.rad(46 - 98 * s), 0)
			rShTf = CFrame.Angles(math.rad(70 - 166 * s), math.rad(52 - 98 * s), math.rad(-22 + 56 * s))
			actionSwayZ = -0.62 * s
			actionSwayX = 0.38 * s
		else
			local r = (u - 0.60) / 0.40
			rootTf = CFrame.Angles(math.rad(-16 * (1 - r)), math.rad(-52 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(-96 * (1 - r)), math.rad(-46 * (1 - r)), math.rad(34 * (1 - r)))
		end
	elseif anim == "GreatswordCombo3" then
		-- Heavy 3rd-Hit Finisher: Right -> Left spinning wide lunge sweep!
		local u = math.clamp(elapsed / 1.06, 0, 1)
		if u < 0.42 then
			local w = u / 0.42
			rootTf = CFrame.Angles(math.rad(12 * w), math.rad(-54 * w), 0)
			rShTf = CFrame.Angles(math.rad(-124 * w), math.rad(-52 * w), math.rad(44 * w))
			lShTf = CFrame.Angles(math.rad(34 * w), math.rad(28 * w), math.rad(-24 * w))
		elseif u < 0.62 then
			local s = (u - 0.42) / 0.20
			rootTf = CFrame.Angles(math.rad(12 - 34 * s), math.rad(-54 + 124 * s), 0)
			rShTf = CFrame.Angles(math.rad(-124 + 210 * s), math.rad(-52 + 108 * s), math.rad(44 - 66 * s))
			lShTf = CFrame.Angles(math.rad(34 - 58 * s), 0, math.rad(-24))
			actionSwayZ = 0.78 * s
			actionSwayX = 0.56 * s
		else
			local r = (u - 0.62) / 0.38
			rootTf = CFrame.Angles(math.rad(-22 * (1 - r)), math.rad(70 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(86 * (1 - r)), math.rad(56 * (1 - r)), math.rad(-22 * (1 - r)))
		end
	elseif anim == "IronGripOverhead" or anim == "HeavyOverheadCleave" then
		local u = math.clamp(elapsed / 1.48, 0, 1)
		if u < 0.48 then
			local w = u / 0.48
			rootTf = CFrame.Angles(math.rad(22 * w), math.rad(-14 * w), 0)
			rShTf = CFrame.Angles(math.rad(-172 * w), math.rad(-14 * w), math.rad(16 * w))
			lShTf = CFrame.Angles(math.rad(-145 * w), math.rad(28 * w), math.rad(-22 * w))
		elseif u < 0.64 then
			local s = (u - 0.48) / 0.16
			rootTf = CFrame.Angles(math.rad(22 - 58 * s), math.rad(-14 + 26 * s), 0)
			rShTf = CFrame.Angles(math.rad(-172 + 258 * s), math.rad(12 * s), math.rad(6))
			lShTf = CFrame.Angles(math.rad(-145 + 210 * s), math.rad(12 * s), math.rad(-10))
			actionSwayX = 0.65 * s
		else
			local r = (u - 0.64) / 0.36
			rootTf = CFrame.Angles(math.rad(-36 * (1 - r)), math.rad(12 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(86 * (1 - r)), 0, 0)
			lShTf = CFrame.Angles(math.rad(65 * (1 - r)), 0, 0)
		end
	elseif anim == "SansBarrage" then
		-- Channels Iron Relic Arm skyward -> snaps iron fist downward to erupt Earthspikes / Wall Pillars / Ceiling Rocks!
		local u = math.clamp(elapsed / 1.52, 0, 1)
		if u < 0.52 then
			local w = u / 0.52
			rootTf = CFrame.Angles(math.rad(16 * w), math.rad(-24 * w), 0)
			rShTf = CFrame.Angles(math.rad(-164 * w), math.rad(-10 * w), math.rad(26 * w))
			lShTf = CFrame.Angles(math.rad(-26 * w), math.rad(12 * w), math.rad(-28 * w))
			actionSwayX = 0.35 * w
		elseif u < 0.64 then
			local s = (u - 0.52) / 0.12
			rootTf = CFrame.Angles(math.rad(16 - 42 * s), math.rad(-24 + 46 * s), 0)
			rShTf = CFrame.Angles(math.rad(-164 + 250 * s), math.rad(14 * s), math.rad(8))
			lShTf = CFrame.Angles(math.rad(-26 + 44 * s), 0, math.rad(-22))
			actionSwayX = 0.72 * s
		else
			local r = (u - 0.64) / 0.36
			rootTf = CFrame.Angles(math.rad(-26 * (1 - r)), math.rad(22 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(86 * (1 - r)), math.rad(14 * (1 - r)), 0)
		end
	elseif anim == "IronGroundSlam" or anim == "IronArmEarthshatter" then
		-- Close-range UNPARRYABLE Iron Right Arm Seismic Slam (ZERO ground ring!)
		local u = math.clamp(elapsed / 1.56, 0, 1)
		if u < 0.50 then
			local w = u / 0.50
			rootTf = CFrame.new(0, 0, 0.25 * w) * CFrame.Angles(math.rad(26 * w), math.rad(-26 * w), 0)
			rShTf = CFrame.Angles(math.rad(-176 * w), math.rad(-20 * w), math.rad(24 * w))
			lShTf = CFrame.Angles(math.rad(32 * w), math.rad(14 * w), math.rad(-26 * w))
			gripTf = CFrame.Angles(math.rad(-25 * w), 0, 0)
		elseif u < 0.64 then
			local s = (u - 0.50) / 0.14
			rootTf = CFrame.new(0, 0, -1.35 * s) * CFrame.Angles(math.rad(26 - 70 * s), math.rad(-26 + 44 * s), 0)
			rShTf = CFrame.Angles(math.rad(-176 + 264 * s), math.rad(16 * s), math.rad(12))
			rHipTf = CFrame.Angles(math.rad(48 * s), 0, 0)
			lHipTf = CFrame.Angles(math.rad(-34 * s), 0, 0)
			actionSwayX = 0.82 * s
		else
			local r = (u - 0.64) / 0.36
			rootTf = CFrame.new(0, 0, -1.35 * (1 - r)) * CFrame.Angles(math.rad(-44 * (1 - r)), math.rad(18 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(88 * (1 - r)), 0, 0)
			rHipTf = CFrame.Angles(math.rad(48 * (1 - r)), 0, 0)
			lHipTf = CFrame.Angles(math.rad(-34 * (1 - r)), 0, 0)
		end
	elseif anim == "EscapeKneel" then
		-- 0% HP Escape Beat: drops onto one knee, glares up at player, tenses legs to leap back up through the hole!
		local k = math.clamp(elapsed / 0.30, 0, 1)
		rootTf = CFrame.new(0, 0, -1.45 * k) * CFrame.Angles(math.rad(-28 * k), math.rad(-16 * k), 0)
		neckTf = CFrame.Angles(math.rad(28 * k), math.rad(16 * k), 0)
		rShTf = CFrame.Angles(math.rad(22 * k), math.rad(-24 * k), math.rad(18 * k))
		lShTf = CFrame.Angles(math.rad(56 * k), math.rad(18 * k), math.rad(-20 * k))
		rHipTf = CFrame.Angles(math.rad(64 * k), 0, math.rad(10 * k))
		lHipTf = CFrame.Angles(math.rad(-38 * k), 0, math.rad(-10 * k))
	elseif anim == "EscapeJump" then
		-- V2-style explosive vertical rocket leap straight back up through the breached ceiling!
		rootTf = CFrame.Angles(math.rad(16), math.rad(8), 0)
		neckTf = CFrame.Angles(math.rad(-24), 0, 0)
		rShTf = CFrame.Angles(math.rad(-148), math.rad(-10), math.rad(18))
		lShTf = CFrame.Angles(math.rad(-132), math.rad(10), math.rad(-18))
		rHipTf = CFrame.Angles(math.rad(-28), 0, math.rad(6))
		lHipTf = CFrame.Angles(math.rad(44), 0, math.rad(-6))
		actionSwayX = 0.05 -- Cloak streams straight down behind him as he rockets skyward!
	elseif anim == "ParryRecoil" then
		local u = math.clamp(elapsed / 0.95, 0, 1)
		local k = math.sin(u * math.pi)
		rootTf = CFrame.Angles(math.rad(22 * k), math.rad(-24 * k), 0)
		rShTf = CFrame.Angles(math.rad(-64 * k), math.rad(-34 * k), math.rad(26 * k))
		lShTf = CFrame.Angles(math.rad(-22 * k), 0, math.rad(-22 * k))
	elseif anim == "Staggered" then
		local wob = math.sin(now * 5.2) * 8
		rootTf = CFrame.new(0, 0, -0.75) * CFrame.Angles(math.rad(-26), math.rad(wob), math.rad(wob * 0.5))
		neckTf = CFrame.Angles(math.rad(-18), math.rad(-wob), 0)
		rShTf = CFrame.Angles(math.rad(26), math.rad(8), math.rad(24))
		lShTf = CFrame.Angles(math.rad(24), math.rad(-8), math.rad(-24))
		rHipTf = CFrame.Angles(math.rad(34), 0, 0)
		lHipTf = CFrame.Angles(math.rad(-18), 0, 0)
	elseif anim == "Dead" then
		local k = math.clamp(elapsed / 0.75, 0, 1)
		rootTf = CFrame.new(0, 0, -2.5 * k) * CFrame.Angles(math.rad(86 * k), 0, math.rad(10 * k))
		rShTf = CFrame.Angles(math.rad(40 * k), 0, math.rad(55 * k))
		lShTf = CFrame.Angles(math.rad(32 * k), 0, math.rad(-48 * k))
	else
		-- Menacing Idle Stance (Old Greatsword angled ready on Iron Right Arm, muscular chest open!)
		local breath = math.sin(now * 2.2)
		rootTf = CFrame.Angles(math.rad(-4 + breath * 1.4), math.rad(-10), 0)
		neckTf = CFrame.Angles(math.rad(4 - breath * 1.2), math.rad(10), 0)
		rShTf = CFrame.Angles(math.rad(-18 + breath * 2.5), math.rad(-14), math.rad(16))
		lShTf = CFrame.Angles(math.rad(10 - breath * 2.0), math.rad(6), math.rad(-12))
	end

	if st.rootJoint then st.rootJoint.Transform = rootTf end
	if st.neck then st.neck.Transform = neckTf end
	if st.leftSh then st.leftSh.Transform = lShTf end
	if st.rightSh then st.rightSh.Transform = rShTf end
	if st.leftHip then st.leftHip.Transform = lHipTf end
	if st.rightHip then st.rightHip.Transform = rHipTf end
	if st.rightGrip then st.rightGrip.Transform = gripTf end

	-- ========================================================================
	-- PROCEDURAL CLOAK PHYSICS SOLVER (Gravity + workspace.GlobalWind + Velocity/Action!)
	-- ========================================================================
	local clampedDt = math.min(dt, 0.04)
	local posNow = st.root.Position
	local worldVel = if clampedDt > 1e-4 then (posNow - st.lastPos) / clampedDt else Vector3.zero
	st.lastPos = posNow

	local torsoCF = st.torso.CFrame
	local localVel = torsoCF:VectorToObjectSpace(worldVel)
	local localWind = torsoCF:VectorToObjectSpace(workspace.GlobalWind)
	-- Local gravity vector in Torso space (so cloak hangs straight down under gravity!)
	local localDown = torsoCF:VectorToObjectSpace(Vector3.new(0, -1, 0))

	-- Forward speed (-Z in torso space) pushes cloak back (+X hinge rotation lifts hem outward!)
	local forwardSpd = math.max(0, -localVel.Z)
	local fallSpd = math.max(0, -localVel.Y)
	local strafeSpd = localVel.X

	for i = 1, 3 do
		local joint = st.cloakJoints[i]
		if not joint then
			continue
		end
		-- Phase-delayed subtle cavern draft ripple using workspace.GlobalWind + time
		local windMag = math.max(2.5, workspace.GlobalWind.Magnitude)
		local windWaveX = math.sin(now * (2.6 + windMag * 0.08) - i * 0.95) * (0.045 + math.min(0.14, windMag * 0.008)) * i
		local windWaveZ = math.cos(now * 2.1 - i * 1.15) * (0.035 + math.min(0.10, windMag * 0.006)) * i
		local windPushX = math.clamp(localWind.Z * 0.012, -0.18, 0.28)
		local windPushZ = math.clamp(-localWind.X * 0.012, -0.22, 0.22)

		-- Gravity pull counteracts torso pitch so cloak hangs cleanly downward
		local gravTiltX = math.clamp(-localDown.Z * 0.55, -0.25, 0.65)
		local speedFlareX = math.clamp(forwardSpd * 0.022 + fallSpd * 0.028, 0, 0.95) * (0.55 + i * 0.22)
		local targetX = math.clamp(
			gravTiltX + speedFlareX + actionSwayX * (0.45 + i * 0.28) + windWaveX + windPushX,
			-0.18,
			1.28
		)
		local targetZ = math.clamp(
			-strafeSpd * 0.016 + actionSwayZ * (0.45 + i * 0.26) + windWaveZ + windPushZ,
			-0.65,
			0.65
		)

		-- Damped harmonic spring per cloak tier (heavier top -> lighter trailing hem!)
		local stiffness = 36 - i * 5
		local damping = 7.5 - i * 0.8
		local ax = (targetX - st.cloakAnglesX[i]) * stiffness - st.cloakVelX[i] * damping
		local az = (targetZ - st.cloakAnglesZ[i]) * stiffness - st.cloakVelZ[i] * damping
		st.cloakVelX[i] += ax * clampedDt
		st.cloakVelZ[i] += az * clampedDt
		st.cloakAnglesX[i] = math.clamp(st.cloakAnglesX[i] + st.cloakVelX[i] * clampedDt, -0.25, 1.35)
		st.cloakAnglesZ[i] = math.clamp(st.cloakAnglesZ[i] + st.cloakVelZ[i] * clampedDt, -0.75, 0.75)

		-- Positive X rotation tilts bottom of back-panel outward (+Z away from legs — zero leg clipping!)
		joint.Transform = CFrame.Angles(st.cloakAnglesX[i], 0, st.cloakAnglesZ[i])
	end
end

-- ============================================================================
-- V2 ENTRANCE CUTSCENE CAMERA & LIFECYCLE
-- ============================================================================
local function isLocalPlayerNearArena(): boolean
	local char = LocalPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not (hrp and hrp:IsA("BasePart")) then
		return false
	end
	local d = (hrp.Position - cutsceneCenter).Magnitude
	return d <= 92
end

local function releaseCutsceneCamera()
	cutsceneStage = "None"
	cutsceneSlowMo = 1.0
	LocalPlayer:SetAttribute("BossCutsceneActive", false)
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = origFov
	end
end

local function stepCutsceneCamera(dt: number, now: number)
	if cutsceneStage == "None" then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local reduced = GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
	local elapsed = now - cutsceneStageAt

	-- Keep player character safely anchored/still only visually; never touch physics
	cam.CameraType = Enum.CameraType.Scriptable

	if cutsceneStage == "Lookup" then
		-- V2 Video 00:00-00:03: Wide hall framing looking straight ahead -> smooth tilt UP to ceiling crack!
		local t = math.clamp(elapsed / 0.62, 0, 1)
		local ease = if reduced then 1 else (t * t * (3 - 2 * t))
		local standPos = cutsceneCenter + Vector3.new(0, 6.2, 30.0)
		local forwardTarget = cutsceneCenter + Vector3.new(0, 5.5, -16.0)
		local ceilTarget = Vector3.new(cutsceneCenter.X, cutsceneCeilingY + 1.5, cutsceneCenter.Z)
		local lookTarget = forwardTarget:Lerp(ceilTarget, ease)
		local goalCF = CFrame.lookAt(standPos, lookTarget)
		cam.CFrame = cutsceneCamFrom:Lerp(goalCF, math.clamp(elapsed / 0.25, 0, 1))
		cam.FieldOfView = origFov - 4 * ease
	elseif cutsceneStage == "Plunge" then
		-- V2 Video 00:04-00:05: Tight slow-mo tracking shot as Boss smashes through ceiling & hangs mid-air!
		local bossPos = if activeBoss and activeBoss.root.Parent
			then activeBoss.root.Position
			else Vector3.new(cutsceneCenter.X, cutsceneCeilingY - 8, cutsceneCenter.Z)
		local camPos = cutsceneCenter + Vector3.new(9.0, 5.2, 23.5)
		local goalCF = CFrame.lookAt(camPos, bossPos + Vector3.new(0, 0.8, 0))
		cam.CFrame = cam.CFrame:Lerp(goalCF, math.min(1, dt * 13))
		local targetFov = if reduced then origFov else 56
		cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * math.min(1, dt * 9)
	elseif cutsceneStage == "Land" then
		-- V2 Video 00:05-00:09: Instant 100% speed crater crouch -> slow stand -> dramatic low-angle Iron Arm gesture ("Looking for this?")
		local bossPos = if activeBoss and activeBoss.root.Parent
			then activeBoss.root.Position
			else (cutsceneCenter + Vector3.new(0, 4.0, 0))
		local pushIn = math.clamp((elapsed - 0.55) / 0.80, 0, 1)
		local camPos = cutsceneCenter + Vector3.new(6.2 - 1.8 * pushIn, 3.2 + 0.8 * pushIn, 18.0 - 4.2 * pushIn)
		local goalCF = CFrame.lookAt(camPos, bossPos + Vector3.new(0, 1.5, 0))
		cam.CFrame = cam.CFrame:Lerp(goalCF, math.min(1, dt * 10))
		local targetFov = if reduced then origFov else (72 - 8 * pushIn)
		cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * math.min(1, dt * 10)
	elseif cutsceneStage == "GateSeal" then
		-- Brief dramatic angle framing Boss's Iron Right Arm + the slamming Stone/Iron Arena Gate!
		local gateMid = Vector3.new(cutsceneCenter.X, cutsceneCenter.Y + 8.5, cutsceneGateZ)
		local bossPos = if activeBoss and activeBoss.root.Parent
			then activeBoss.root.Position
			else (cutsceneCenter + Vector3.new(0, 4.0, 0))
		local camPos = cutsceneCenter + Vector3.new(18.0, 8.5, 16.0)
		local focus = bossPos:Lerp(gateMid, 0.45)
		local goalCF = CFrame.lookAt(camPos, focus)
		cam.CFrame = cam.CFrame:Lerp(goalCF, math.min(1, dt * 8))
		cam.FieldOfView = cam.FieldOfView + (origFov - cam.FieldOfView) * math.min(1, dt * 6)
	end
end

local function stepBossHudBars(dt: number)
	if not (bossFightActive and activeBoss and activeBoss.model.Parent and activeBoss.hum) then
		return
	end
	local hum = activeBoss.hum
	local maxHp = math.max(1, hum.MaxHealth)
	local curHp = math.clamp(hum.Health, 0, maxHp)
	local targetHp = curHp / maxHp
	displayHpRatio += (targetHp - displayHpRatio) * math.min(1, dt * 14)
	if ghostHpRatio > displayHpRatio then
		ghostHpRatio = math.max(displayHpRatio, ghostHpRatio - dt * 0.28)
	else
		ghostHpRatio = displayHpRatio
	end

	local maxPoise = (activeBoss.model:GetAttribute("EnemyMaxPoise") :: number?) or 180
	local curPoise = (activeBoss.model:GetAttribute("EnemyPoise") :: number?) or maxPoise
	local targetPoise = math.clamp(curPoise / math.max(1, maxPoise), 0, 1)
	displayPoiseRatio += (targetPoise - displayPoiseRatio) * math.min(1, dt * 12)

	if hpFill then hpFill.Size = UDim2.fromScale(displayHpRatio, 1) end
	if hpGhost then hpGhost.Size = UDim2.fromScale(ghostHpRatio, 1) end
	if poiseFill then poiseFill.Size = UDim2.fromScale(displayPoiseRatio, 1) end
	if hpValLbl then
		hpValLbl.Text = string.format("%d / %d", math.max(0, math.floor(curHp + 0.5)), math.floor(maxHp + 0.5))
	end
end

local started = false

function BanditKingBossClient.IsCutsceneActive(): boolean
	return cutsceneStage ~= "None"
end

function BanditKingBossClient.Start()
	if started then
		return
	end
	started = true
	buildBossHud()

	-- Always restore camera cleanly if player respawns during cutscene
	LocalPlayer.CharacterAdded:Connect(function()
		if cutsceneStage ~= "None" then
			releaseCutsceneCamera()
		end
	end)

	-- Track Boss model automatically if already spawned or added to workspace.Enemies
	local function checkEnemyChild(inst: Instance)
		if inst:IsA("Model") and inst:GetAttribute("IsBoss") == true then
			task.spawn(attachBossRig, inst)
		end
	end
	task.spawn(function()
		local enemiesFolder = workspace:WaitForChild("Enemies", 15)
		if enemiesFolder then
			enemiesFolder.ChildAdded:Connect(checkEnemyChild)
			for _, ch in enemiesFolder:GetChildren() do
				checkEnemyChild(ch)
			end
		end
	end)

	-- Handle server-authoritative Boss Encounter Events
	local bossEvent = Net.WaitForBossEvent()
	bossEvent.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if typeof(kind) ~= "string" or typeof(payload) ~= "table" then
			return
		end
		local data = payload :: { [string]: any }
		local now = os.clock()

		if kind == "CutsceneStart" then
			if typeof(data.center) == "Vector3" then cutsceneCenter = data.center end
			if typeof(data.ceilingY) == "number" then cutsceneCeilingY = data.ceilingY end
			if typeof(data.gateZ) == "number" then cutsceneGateZ = data.gateZ end

			if isLocalPlayerNearArena() then
				local cam = workspace.CurrentCamera
				if cam then
					origFov = cam.FieldOfView
					cutsceneCamFrom = cam.CFrame
				end
				cutsceneStage = "Lookup"
				cutsceneStageAt = now
				cutsceneSlowMo = 1.0
				LocalPlayer:SetAttribute("BossCutsceneActive", true)

				-- Ceiling tremor & dust trickling down right before he smashes through!
				local breachTop = Vector3.new(cutsceneCenter.X, cutsceneCeilingY, cutsceneCenter.Z)
				PilgrammedVFX.PlayRockAmbushWarn(breachTop, true)
				SfxController.Play("LivingRockCrack", nil, { isLocal = true, volumeMult = 1.15, pitchMult = 0.78 })
				PilgrammedVfxAssets.TriggerCameraShake(0.28, breachTop, 110)
			end
		elseif kind == "CeilingBreach" then
			if typeof(data.bossModel) == "Instance" and data.bossModel:IsA("Model") then
				attachBossRig(data.bossModel)
			end
			local breachPos = if typeof(data.breachPos) == "Vector3"
				then data.breachPos
				else Vector3.new(cutsceneCenter.X, cutsceneCeilingY, cutsceneCenter.Z)
			local landPos = if typeof(data.landPos) == "Vector3" then data.landPos else cutsceneCenter

			if isLocalPlayerNearArena() then
				cutsceneStage = "Plunge"
				cutsceneStageAt = now
				-- Iconic V2 ULTRAKILL slow-mo while plunging through shattered ceiling debris + bright plunge air-streak!
				cutsceneSlowMo = 0.22
				spawnCeilingBreachDebris(breachPos, 20)
				spawnPlungeAirStreak(breachPos + Vector3.new(0, 4, 0), landPos + Vector3.new(0, 2, 0), 0.72)
				PilgrammedVFX.PlayRockAmbushWarn(breachPos, true)
				SfxController.Play("LivingRockCrack", nil, { isLocal = true, volumeMult = 1.32, pitchMult = 0.62 })
				PilgrammedVfxAssets.TriggerCameraShake(0.48, breachPos, 120)
			end
		elseif kind == "BossLand" then
			if typeof(data.bossModel) == "Instance" and data.bossModel:IsA("Model") then
				attachBossRig(data.bossModel)
			end
			local landPos = if typeof(data.landPos) == "Vector3" then data.landPos else cutsceneCenter
			-- INSTANT SNAP BACK TO 100% SPEED ON IMPACT!
			cutsceneSlowMo = 1.0

			if isLocalPlayerNearArena() then
				cutsceneStage = "Land"
				cutsceneStageAt = now
				PilgrammedVFX.PlayRockSlamImpact(landPos, 19.0)
				SfxController.Play("BossCeilingCrash", nil, { isLocal = true })
				PilgrammedVfxAssets.TriggerCameraShake(0.92, landPos, 140)

				-- Show "Looking for this?" right as Boss finishes slow rise & raises his Iron Right Arm (~0.92s after land)!
				local line = if typeof(data.dialogue) == "string" then data.dialogue else "Looking for this?"
				task.delay(0.88, function()
					showBossDialogueLine(line, 2.30)
				end)
			end
		elseif kind == "BossDash" then
			local m = data.bossModel
			local dir = if typeof(data.dir) == "Vector3" then data.dir else Vector3.new(0, 0, 1)
			if typeof(m) == "Instance" and m:IsA("Model") then
				local r = m:FindFirstChild("HumanoidRootPart")
				if r and r:IsA("BasePart") then
					PilgrammedVFX.PlayRollDash(m, r, dir, false)
					SfxController.Play("DashWhoosh", r, { volumeMult = 0.82, pitchMult = 0.85 })
				end
			end
		elseif kind == "BarrageTelegraph" then
			if isLocalPlayerNearArena() then
				local id = tonumber(data.id) or 0
				local surf = tostring(data.surface or "Floor")
				local zCF = if typeof(data.zoneCF) == "CFrame" then data.zoneCF else CFrame.new(cutsceneCenter)
				local zSz = if typeof(data.zoneSize) == "Vector3" then data.zoneSize else Vector3.new(10, 10, 20)
				local dur = tonumber(data.telegraphDur) or 0.74
				spawnBarrageTelegraph(id, surf, zCF, zSz, dur)
			end
		elseif kind == "BarrageStrike" then
			if isLocalPlayerNearArena() then
				local id = tonumber(data.id) or 0
				local surf = tostring(data.surface or "Floor")
				local zCF = if typeof(data.zoneCF) == "CFrame" then data.zoneCF else CFrame.new(cutsceneCenter)
				local zSz = if typeof(data.zoneSize) == "Vector3" then data.zoneSize else Vector3.new(10, 10, 20)
				spawnBarrageStrike(id, surf, zCF, zSz)
			end
		elseif kind == "BossEscaping" then
			bossFightActive = false
			hideBossHud()
			ZoneAudioController.SetBossMusicOverride(nil, 1.80)
			if isLocalPlayerNearArena() then
				local line = if typeof(data.dialogue) == "string" then data.dialogue else "Heh... keep the scrap. We're not done yet."
				showBossDialogueLine(line, 2.60)
				SfxController.Play("StaggerBreak", nil, { isLocal = true, volumeMult = 0.85, pitchMult = 0.88 })
			end
		elseif kind == "BossEscapeLeap" then
			if isLocalPlayerNearArena() then
				local fromPos = if typeof(data.fromPos) == "Vector3" then data.fromPos else cutsceneCenter
				local breachPos = if typeof(data.breachPos) == "Vector3" then data.breachPos else Vector3.new(cutsceneCenter.X, cutsceneCeilingY, cutsceneCenter.Z)
				PilgrammedVFX.PlayRockSlamImpact(fromPos, 15.0)
				spawnPlungeAirStreak(breachPos + Vector3.new(0, 6, 0), fromPos, 0.58)
				spawnCeilingBreachDebris(breachPos, 10)
				SfxController.Play("BossCeilingCrash", nil, { isLocal = true, pitchMult = 1.15, volumeMult = 0.90 })
				PilgrammedVfxAssets.TriggerCameraShake(0.70, fromPos, 130)
			end
		elseif kind == "GateSeal" then
			local gatePos = if typeof(data.gatePos) == "Vector3"
				then data.gatePos
				else Vector3.new(cutsceneCenter.X, cutsceneCenter.Y, cutsceneGateZ)
			if isLocalPlayerNearArena() then
				cutsceneStage = "GateSeal"
				cutsceneStageAt = now
				PilgrammedVFX.PlayRockSlamImpact(gatePos, 14.5)
				SfxController.Play("BossGateSeal", nil, { isLocal = true })
				PilgrammedVfxAssets.TriggerCameraShake(0.62, gatePos, 130)
			end
		elseif kind == "FightStart" then
			if typeof(data.bossModel) == "Instance" and data.bossModel:IsA("Model") then
				attachBossRig(data.bossModel)
			end
			releaseCutsceneCamera()
			if isLocalPlayerNearArena() then
				bossFightActive = true
				showBossHud(
					tostring(data.bossName or "The Bandit King"),
					tostring(data.subtitle or "Sovereign of Iron"),
					tonumber(data.hp) or 520,
					tonumber(data.maxHp) or 520,
					tonumber(data.poise) or 180,
					tonumber(data.maxPoise) or 180
				)
				ZoneAudioController.SetBossMusicOverride(ZoneAudioConfig.BossTracks.bandit_king, 0.70)
			end
		elseif kind == "BossDefeated" then
			releaseCutsceneCamera()
			bossFightActive = false
			hideBossHud()
			ZoneAudioController.SetBossMusicOverride(nil, 1.60)
			if isLocalPlayerNearArena() then
				local bName = tostring(data.bossName or "The Bandit King")
				local gold = tonumber(data.goldReward) or 200
				local gatePos = if typeof(data.gatePos) == "Vector3" then data.gatePos else Vector3.new(cutsceneCenter.X, cutsceneCenter.Y, cutsceneGateZ)
				PilgrammedVFX.PlayRockSlamImpact(gatePos, 14.0)
				SfxController.Play("BossGateSeal", nil, { isLocal = true, pitchMult = 0.85, volumeMult = 0.80 })
				showVictoryBanner(string.format("%s Driven Off! (+%dG, Old Greatsword, Heavyweight Soul)", bName, gold))
			end
		elseif kind == "FightReset" then
			releaseCutsceneCamera()
			bossFightActive = false
			hideBossHud()
			ZoneAudioController.SetBossMusicOverride(nil, 1.20)
		end
	end)

	-- Unified 60 FPS RenderStepped loop: Cloak physics + Boss procedural poses + Cutscene camera + Falling boulders + Sans Barrage warns + Boss HUD!
	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		stepBossRigAndCloak(dt, now)
		stepFallingBoulders(dt)
		stepBarrageWarns(now)
		stepCutsceneCamera(dt, now)
		stepBossHudBars(dt)
	end)
end

return BanditKingBossClient
