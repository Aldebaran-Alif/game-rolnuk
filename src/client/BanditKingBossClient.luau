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

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local KeyframePlayer = require(Shared:WaitForChild("KeyframePlayer"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))
local R6BossClips = require(Shared:WaitForChild("R6BossClips"))
local R6Clips = require(Shared:WaitForChild("R6Clips"))
local R6EnemyClips = require(Shared:WaitForChild("R6EnemyClips"))
local swordMotion = require(Shared:WaitForChild("EnemySwordMotion"))
local ZoneAudioConfig = require(Shared:WaitForChild("ZoneAudioConfig"))

local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local PilgrammedVFX = require(script.Parent:WaitForChild("PilgrammedVFX"))
local PilgrammedVfxAssets = require(script.Parent:WaitForChild("PilgrammedVfxAssets"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))
local ZoneAudioController = require(script.Parent:WaitForChild("ZoneAudioController"))

local LocalPlayer = Players.LocalPlayer

local BanditKingBossClient = {}

-- ============================================================================
-- ACTIVE BOSS TRACKING, R6 KEYFRAMEPLAYER RIG & PROCEDURAL CLOAK STATE
-- ============================================================================
type SpinJointCache = {
	rootJoint: Motor6D?,
	neck: Motor6D?,
	rShoulder: Motor6D?,
	lShoulder: Motor6D?,
	rHip: Motor6D?,
	lHip: Motor6D?,
	handleJoint: Motor6D?,
	origC0: { [Motor6D]: CFrame },
}

type BossRigState = {
	model: Model,
	hum: Humanoid,
	root: BasePart,
	head: BasePart,
	torso: BasePart,
	tracks: { [string]: any },
	activeTrack: any?,
	activeAnimName: string,
	lastDashVfxAt: number,
	spinActive: boolean,
	spinStartedAt: number,
	spinBlend: number,
	spinAngle: number,
	spinJoints: SpinJointCache,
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

-- Entrance slow-mo state (NO camera takeover — CameraType stays Custom freely controllable by player!)
local cutsceneCenter = Vector3.new(362, -42, -628)
local cutsceneCeilingY = -16.6
local cutsceneGateZ = -566.5
local cutsceneSlowMo = 1.0
local slowMoToken = 0
local ENTRANCE_SFX_ID = "rbxassetid://94138990589559"
local ENTRANCE_ANIM_ID = "rbxassetid://136572321822031"
local entranceSound: Sound? = nil
local entranceAnimTrack: AnimationTrack? = nil

local function getOrCreateEntranceSound(): Sound
	if entranceSound and entranceSound.Parent then
		return entranceSound
	end
	local s = Instance.new("Sound")
	s.Name = "BanditKingEntranceSFX"
	s.SoundId = ENTRANCE_SFX_ID
	s.Volume = 0.85
	s.PlaybackSpeed = 1.0
	s.Looped = false
	local sfxGroup = SoundService:FindFirstChild("SFX")
	if sfxGroup and sfxGroup:IsA("SoundGroup") then
		s.SoundGroup = sfxGroup
	end
	s.Parent = SoundService
	entranceSound = s
	return s
end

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
-- SMOOTH 60 FPS R6 KEYFRAMEPLAYER ANIMATION & CLAMPED CLOAK PHYSICS
-- ============================================================================
-- ============================================================================
-- PROVEN R6 CLIP REUSE FOR BOSS (R6EnemyClips + R6Clips at Heavy ~0.85x Feel!)
--   Idle, Walk, Run, FrontRoll, BackRoll, SideDashL/R, HitFlinch, ParryRecoil,
--   Staggered, and GreatswordCombo1..3 / IronGripOverhead directly reuse the
--   proven Thief / Player R6 clips (zero twisted poses on 1.35x canonical R6!).
--   Only Boss-unique V2 cutscene & Iron-Arm ground moves use R6BossClips.
-- ============================================================================
local BOSS_LOOPED_ANIMS: { [string]: boolean } = {
	Idle = true,
	Walk = true,
	Run = true,
	AdvancingSpinLunge = true,
	Staggered = true,
	CeilingPlunge = true,
	EscapeJump = true,
}

local BOSS_HEAVY_SPEED_MULT: { [string]: number } = {
	Idle = 0.85,
	Walk = 0.85,
	Run = 0.85,
	FrontRoll = 0.85,
	BackRoll = 0.85,
	SideDashL = 0.85,
	SideDashR = 0.85,
	HitFlinch = 0.85,
	ParryRecoil = 0.45,
	Staggered = 0.82,
	-- Weighted Old Greatsword swings built on proven Thief_Combo1..3 & Thief_SpinSlash sword arcs!
	GreatswordCombo1 = 0.68,
	GreatswordCombo2 = 0.64,
	GreatswordCombo3 = 0.74,
	IronGripOverhead = 0.56,
	AdvancingSpinLunge = 1.24,
	SansBarrage = 1.0,
	IronGroundSlam = 1.0,
	CeilingPlunge = 1.0,
	HeroLand = 1.0,
	GateSealSlam = 1.0,
	EscapeKneel = 1.0,
	EscapeJump = 1.0,
}

local function getOrCreateEntranceAnimTrack(hum: Humanoid): AnimationTrack?
	if entranceAnimTrack and entranceAnimTrack.Parent then
		return entranceAnimTrack
	end
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local anim = Instance.new("Animation")
	anim.AnimationId = ENTRANCE_ANIM_ID
	local ok, tr = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	anim:Destroy()
	if ok and tr then
		tr.Priority = Enum.AnimationPriority.Action4
		tr.Looped = false
		entranceAnimTrack = tr
		return tr
	end
	return nil
end

local function setBossSwordTrail(model: Model, enabled: boolean)
	local blade = model:FindFirstChild("SwordBlade")
	local tr = if blade then blade:FindFirstChild("SwordTrail") else nil
	if tr and tr:IsA("Trail") then
		tr.Enabled = enabled
	end
end

local function cleanupBossRig()
	local st = activeBoss
	if not st then
		return
	end
	for _, tr in st.tracks do
		tr:Stop(0)
	end
	for _, c in st.conns do
		c:Disconnect()
	end
	activeBoss = nil
end

local function applyBossAnim(st: BossRigState)
	local m = st.model
	local rawName = (m:GetAttribute("BossAnim") :: string?) or "Idle"
	local tr = st.tracks[rawName] or st.tracks.Idle
	if not tr then
		return
	end
	local attrSpeed = (m:GetAttribute("BossAnimSpeed") :: number?) or 1.0
	local speed = attrSpeed * (BOSS_HEAVY_SPEED_MULT[rawName] or 0.85)
	local looped = BOSS_LOOPED_ANIMS[rawName] == true
	local t0 = (m:GetAttribute("BossAnimT") :: number?) or workspace:GetServerTimeNow()
	local offset = math.max(0, workspace:GetServerTimeNow() - t0)

	local idleTr = st.tracks.Idle

	-- Use Roblox Animator AnimationTrack (136572321822031) for V2 CeilingPlunge -> HeroLand without KeyframePlayer conflict!
	if rawName == "CeilingPlunge" or rawName == "HeroLand" then
		if st.activeTrack then
			st.activeTrack:Stop(0)
			st.activeTrack = nil
		end
		if idleTr and idleTr.IsPlaying then
			idleTr:Stop(0)
		end
		st.activeAnimName = rawName
		local et = getOrCreateEntranceAnimTrack(st.hum)
		if et then
			if rawName == "CeilingPlunge" and not et.IsPlaying then
				et:Play(0.05, 1, cutsceneSlowMo)
			elseif et.IsPlaying then
				et:AdjustSpeed(cutsceneSlowMo)
			end
		end
		return
	end

	if entranceAnimTrack and entranceAnimTrack.IsPlaying then
		entranceAnimTrack:Stop(0.1)
	end

	-- AdvancingSpinLunge uses a silky-smooth procedural RenderStepped two-handed grip & continuous RootJoint spin!
	if rawName == "AdvancingSpinLunge" then
		if st.activeTrack and st.activeTrack ~= idleTr then
			st.activeTrack:Stop(0.10)
		end
		if idleTr and idleTr.IsPlaying then
			idleTr:Stop(0.12)
		end
		st.activeTrack = nil
		st.activeAnimName = "AdvancingSpinLunge"
		st.spinActive = true
		st.spinStartedAt = os.clock() - math.min(offset, 0.35)
		st.spinAngle = 0
		setBossSwordTrail(m, true)
		return
	end

	-- Smoothly disengage procedural two-handed spin whenever transitioning to any other state
	st.spinActive = false

	-- Keep base Idle track alive at Idle priority so one-shots NEVER snap to T-pose when ending!
	if idleTr and not idleTr.IsPlaying then
		idleTr.Looped = true
		idleTr:Play(0.12, 1, BOSS_HEAVY_SPEED_MULT.Idle)
	end

	if rawName == "Idle" then
		setBossSwordTrail(m, false)
		if st.activeTrack and st.activeTrack ~= idleTr then
			st.activeTrack:Stop(0.16)
		end
		if idleTr then
			idleTr:AdjustSpeed(speed)
		end
		st.activeTrack = idleTr
		st.activeAnimName = "Idle"
		return
	end

	if st.activeTrack == tr and looped and tr.IsPlaying then
		tr:AdjustSpeed(speed)
		return
	end
	if st.activeTrack and st.activeTrack ~= tr and st.activeTrack ~= idleTr then
		st.activeTrack:Stop(if looped then 0.14 else 0.06)
	elseif not looped and tr.IsPlaying then
		tr:Stop(0)
	end

	tr.Looped = looped
	tr:Play(if looped then 0.14 else 0.06, 1, speed)
	if offset > 0.04 and tr.Length > 0 then
		if looped then
			tr.TimePosition = (offset * speed) % tr.Length
		else
			tr.TimePosition = math.min(offset * speed, math.max(0, tr.Length - 0.04))
		end
	end
	st.activeTrack = tr
	st.activeAnimName = rawName

	-- Keep Old Greatsword Trail blazing continuously throughout AdvancingSpinLunge, and cleanly clear on non-attack states!
	if rawName == "AdvancingSpinLunge" then
		setBossSwordTrail(m, true)
	elseif rawName == "Idle" or rawName == "Run" or rawName == "Walk" or rawName == "Staggered" or rawName == "ParryRecoil" then
		setBossSwordTrail(m, false)
	end

	-- Play clean low foot wind-wisp VFX + DashWhoosh SFX on every Boss Dash/Roll (deduplicated with BossDash remote!)
	if rawName == "FrontRoll" or rawName == "BackRoll" or rawName == "SideDashL" or rawName == "SideDashR" then
		local now = os.clock()
		if now - st.lastDashVfxAt > 0.18 then
			st.lastDashVfxAt = now
			local dAttr = m:GetAttribute("BossDashDir")
			local dir = if typeof(dAttr) == "Vector3" and dAttr.Magnitude > 0.1 then dAttr.Unit else st.root.CFrame.LookVector
			PilgrammedVFX.PlayRollDash(m, st.root, dir, false)
			SfxController.Play("DashWhoosh", st.root, { volumeMult = 0.85, pitchMult = 0.86 })
		end
	end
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
	if not (hum and hum:IsA("Humanoid") and root and root:IsA("BasePart") and head and head:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return
	end

	-- Remove any stray Animator tracks on Boss Humanoid so ZERO default animations ever fight KeyframePlayer!
	local strayAnim = hum:FindFirstChildOfClass("Animator")
	if strayAnim then
		for _, playing in strayAnim:GetPlayingAnimationTracks() do
			playing:Stop(0)
		end
	end

	-- Load PROVEN smooth R6 clips from R6EnemyClips & R6Clips (Thief / Player battle-tested choreography!)
	-- plus Boss-only V2 cutscene & Iron-Arm slam clips from R6BossClips.
	KeyframePlayer.SetImportant(model, true)
	KeyframePlayer.MarkDirty(model)
	local tracks: { [string]: any } = {
		-- Reused proven locomotion, mobility, reaction & stagger clips (~0.85x heavy boss cadence)
		Idle = KeyframePlayer.Load(model, R6BossClips.Get("Idle")),
		Walk = KeyframePlayer.Load(model, swordMotion(R6Clips.Get("Walk"), "OldGreatsword", true)),
		Run = KeyframePlayer.Load(model, swordMotion(R6EnemyClips.Get("Thief_Run"), "OldGreatsword", true)),
		FrontRoll = KeyframePlayer.Load(model, swordMotion(R6Clips.Get("Roll"), "OldGreatsword", true)),
		BackRoll = KeyframePlayer.Load(model, swordMotion(R6Clips.Get("Roll"), "OldGreatsword", true)),
		SideDashL = KeyframePlayer.Load(model, swordMotion(R6Clips.Get("DashLeft"), "OldGreatsword", true)),
		SideDashR = KeyframePlayer.Load(model, swordMotion(R6Clips.Get("DashRight"), "OldGreatsword", true)),
		HitFlinch = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_HitFlinch")),
		ParryRecoil = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_HitFlinch")),
		Staggered = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Stagger")),
		-- Reused proven sword slash arcs slowed to heavy Old Greatsword cadence (with built-in TrailOn/TrailOff!)
		GreatswordCombo1 = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo1")),
		GreatswordCombo2 = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo2")),
		GreatswordCombo3 = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo3")),
		IronGripOverhead = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo3")),
		AdvancingSpinLunge = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_SpinSlash")),
		-- Boss-specific Iron-Arm & V2 Cutscene clips (all canonical R6_ROOT aligned!)
		SansBarrage = KeyframePlayer.Load(model, R6BossClips.Get("SansBarrage")),
		IronGroundSlam = KeyframePlayer.Load(model, R6BossClips.Get("IronGroundSlam")),
		CeilingPlunge = KeyframePlayer.Load(model, R6BossClips.Get("CeilingPlunge")),
		HeroLand = KeyframePlayer.Load(model, R6BossClips.Get("HeroLand")),
		GateSealSlam = KeyframePlayer.Load(model, R6BossClips.Get("GateSealSlam")),
		EscapeKneel = KeyframePlayer.Load(model, R6BossClips.Get("EscapeKneel")),
		EscapeJump = KeyframePlayer.Load(model, R6BossClips.Get("EscapeJump")),
	}

	-- Drive Old Greatsword Trail ribbon cleanly from TrailOn / TrailOff KeyframeMarkers!
	local activeTrailOwner: any? = nil
	for _, swingName in { "GreatswordCombo1", "GreatswordCombo2", "GreatswordCombo3", "IronGripOverhead" } do
		local tr = tracks[swingName]
		if tr then
			tr:GetMarkerReachedSignal("TrailOn"):Connect(function()
				activeTrailOwner = tr
				setBossSwordTrail(model, true)
			end)
			tr:GetMarkerReachedSignal("TrailOff"):Connect(function()
				if activeTrailOwner == tr then
					activeTrailOwner = nil
					setBossSwordTrail(model, false)
				end
			end)
			tr.Stopped:Connect(function()
				if activeTrailOwner == tr then
					activeTrailOwner = nil
					setBossSwordTrail(model, false)
				end
			end)
		end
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

	-- Cache canonical R6 Motor6Ds & original C0s for procedural Two-Handed AdvancingSpinLunge!
	local rArmInst = model:FindFirstChild("Right Arm")
	local function findMotor(parent: Instance?, name: string): Motor6D?
		local inst = if parent then parent:FindFirstChild(name) else nil
		return if inst and inst:IsA("Motor6D") then inst else nil
	end
	local spinJoints: SpinJointCache = {
		rootJoint = findMotor(root, "RootJoint"),
		neck = findMotor(torso, "Neck"),
		rShoulder = findMotor(torso, "Right Shoulder"),
		lShoulder = findMotor(torso, "Left Shoulder"),
		rHip = findMotor(torso, "Right Hip"),
		lHip = findMotor(torso, "Left Hip"),
		handleJoint = findMotor(rArmInst, "Handle"),
		origC0 = {},
	}
	for _, m6d in {
		spinJoints.rootJoint,
		spinJoints.neck,
		spinJoints.rShoulder,
		spinJoints.lShoulder,
		spinJoints.rHip,
		spinJoints.lHip,
		spinJoints.handleJoint,
	} do
		if m6d then
			spinJoints.origC0[m6d] = m6d.C0
		end
	end

	local st: BossRigState = {
		model = model,
		hum = hum,
		root = root,
		head = head,
		torso = torso,
		tracks = tracks,
		activeTrack = nil,
		activeAnimName = "Idle",
		lastDashVfxAt = -math.huge,
		spinActive = false,
		spinStartedAt = 0,
		spinBlend = 0,
		spinAngle = 0,
		spinJoints = spinJoints,
		cloakJoints = cloakJoints,
		cloakAnglesX = { 0.06, 0.04, 0.04 },
		cloakAnglesZ = { 0, 0, 0 },
		cloakVelX = { 0, 0, 0 },
		cloakVelZ = { 0, 0, 0 },
		lastPos = root.Position,
		conns = {},
	}
	activeBoss = st

	-- React immediately to BossAnimT changes (exact Enemy Animation State Protocol!)
	table.insert(st.conns, model:GetAttributeChangedSignal("BossAnimT"):Connect(function()
		applyBossAnim(st)
	end))

	-- Non-interrupting HitFlinch overlay on normal player hits (reusing proven Thief_HitFlinch at 0.85x!)
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyFlinchT"):Connect(function()
		local stName = model:GetAttribute("EnemyState")
		if stName == "Staggered" or stName == "ParryRecoil" or stName == "Cutscene" or stName == "Escaping" or hum.Health <= 0 then
			return
		end
		local flinch = st.tracks.HitFlinch
		if flinch then
			flinch.Looped = false
			flinch:Stop(0)
			flinch:Play(0.05, 1, BOSS_HEAVY_SPEED_MULT.HitFlinch)
		end
	end))
	applyBossAnim(st)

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

-- Per-tier tight cloak angle bounds (radians): ALWAYS positive outward behind back (+Z), NEVER clips into body!
local CLOAK_MIN_X = { 0.04, 0.02, 0.02 }
local CLOAK_MAX_X = { 0.42, 0.36, 0.34 }
local CLOAK_MAX_Z = { 0.15, 0.19, 0.23 }

local function stepBossCloak(dt: number, now: number)
	local st = activeBoss
	if not (st and st.model.Parent and st.root.Parent and st.torso.Parent) then
		return
	end

	local clampedDt = math.min(dt, 0.035)
	local posNow = st.root.Position
	local worldVel = if clampedDt > 1e-4 then (posNow - st.lastPos) / clampedDt else Vector3.zero
	st.lastPos = posNow

	local anim = st.activeAnimName
	local torsoCF = st.torso.CFrame
	local localVel = torsoCF:VectorToObjectSpace(worldVel)
	local localWind = torsoCF:VectorToObjectSpace(workspace.GlobalWind)

	-- Forward velocity (-Z in torso space) and falling speed (-Y) billow the cloak cleanly BACKWARD (+Z)!
	local forwardSpd = math.max(0, -localVel.Z)
	local fallSpd = math.max(0, -localVel.Y)
	local strafeSpd = localVel.X

	local actionFlareX = 0
	local actionSwayZ = 0
	if anim == "CeilingPlunge" then
		actionFlareX = 0.28
	elseif anim == "FrontRoll" or anim == "BackRoll" then
		actionFlareX = 0.24
	elseif anim == "SideDashL" then
		actionFlareX = 0.18
		actionSwayZ = 0.16
	elseif anim == "SideDashR" then
		actionFlareX = 0.18
		actionSwayZ = -0.16
	elseif anim == "GreatswordCombo1" or anim == "GreatswordCombo3" then
		actionFlareX = 0.14
		actionSwayZ = 0.12
	elseif anim == "GreatswordCombo2" then
		actionFlareX = 0.14
		actionSwayZ = -0.12
	elseif anim == "IronGripOverhead" or anim == "IronGroundSlam" or anim == "SansBarrage" then
		actionFlareX = 0.18
	elseif anim == "AdvancingSpinLunge" then
		actionFlareX = 0.34
		actionSwayZ = 0.22
	elseif anim == "Run" then
		actionFlareX = 0.12
	end

	for i = 1, 3 do
		local joint = st.cloakJoints[i]
		if not joint or not joint.Parent then
			continue
		end
		local minX = CLOAK_MIN_X[i]
		local maxX = CLOAK_MAX_X[i]
		local maxZ = CLOAK_MAX_Z[i]

		-- Subtle phase-delayed cavern breeze using workspace.GlobalWind + gentle harmonic wave
		local windMag = math.max(2.0, workspace.GlobalWind.Magnitude)
		local waveX = (0.5 + 0.5 * math.sin(now * (2.4 + windMag * 0.05) - i * 0.90)) * (0.03 + math.min(0.05, windMag * 0.003))
		local waveZ = math.cos(now * 2.0 - i * 1.10) * (0.025 + math.min(0.04, windMag * 0.0025))
		local windPushX = math.clamp(localWind.Z * 0.006, 0, 0.10)
		local windPushZ = math.clamp(-localWind.X * 0.006, -0.08, 0.08)

		local speedFlare = math.clamp(forwardSpd * 0.011 + fallSpd * 0.014, 0, 0.28)
		local targetX = math.clamp(minX + speedFlare + actionFlareX + waveX + windPushX, minX, maxX)
		local targetZ = math.clamp(-strafeSpd * 0.007 + actionSwayZ + waveZ + windPushZ, -maxZ, maxZ)

		-- Smooth overdamped spring per cloak tier (weighted fabric feel — zero erratic jitter!)
		local stiffness = 28 - i * 4
		local damping = 9.0 - i * 0.7
		local ax = (targetX - st.cloakAnglesX[i]) * stiffness - st.cloakVelX[i] * damping
		local az = (targetZ - st.cloakAnglesZ[i]) * stiffness - st.cloakVelZ[i] * damping
		st.cloakVelX[i] += ax * clampedDt
		st.cloakVelZ[i] += az * clampedDt
		st.cloakAnglesX[i] = math.clamp(st.cloakAnglesX[i] + st.cloakVelX[i] * clampedDt, minX, maxX)
		st.cloakAnglesZ[i] = math.clamp(st.cloakAnglesZ[i] + st.cloakVelZ[i] * clampedDt, -maxZ, maxZ)

		-- RIGHT-HAND RULE: NEGATIVE X rotation tilts bottom (-Y) cleanly BACKWARD toward +Z (ZERO leg/torso clipping!)
		joint.Transform = CFrame.Angles(-st.cloakAnglesX[i], 0, st.cloakAnglesZ[i])
	end
end

-- ============================================================================
-- PROCEDURAL TWO-HANDED CONTINUOUS SPIN POSE (RenderStepped, Ease-In -> Fast -> Ease-Out!)
-- ============================================================================
local R6_ROOT_ROT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R6_R_ROT = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R6_L_ROT = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

local function smoothstep01(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function r6PoseDelta(c0Rot: CFrame, rxDeg: number, ryDeg: number, rzDeg: number, px: number?, py: number?, pz: number?): CFrame
	return c0Rot:Inverse()
		* CFrame.new(px or 0, py or 0, pz or 0)
		* CFrame.Angles(math.rad(rxDeg), math.rad(ryDeg), math.rad(rzDeg))
		* c0Rot
end

local function stepBossTwoHandedSpin(dt: number, now: number)
	local st = activeBoss
	if not (st and st.model.Parent) then
		return
	end
	local sj = st.spinJoints
	local clampedDt = math.min(dt, 0.04)

	-- Late-bind Handle joint if Old Greatsword finished attaching right after rig creation
	if not sj.handleJoint then
		local rArm = st.model:FindFirstChild("Right Arm")
		local h = if rArm then rArm:FindFirstChild("Handle") else nil
		if h and h:IsA("Motor6D") then
			sj.handleJoint = h
			sj.origC0[h] = h.C0
		end
	end

	if not st.spinActive and st.spinBlend <= 0.001 then
		return
	end

	local SPIN_TOTAL = 2.04
	local COIL_END = 0.50
	local SPIN_END = 1.90
	local elapsed = now - st.spinStartedAt
	local targetYawDeg = 0
	local torsoPitchDeg = -14
	local torsoDropY = -0.26

	if st.spinActive then
		if elapsed < COIL_END then
			-- 0.00 -> 0.50s: Smooth ease-in two-handed coil windup (both arms lock onto Old Greatsword hilt!)
			local cu = smoothstep01(elapsed / COIL_END)
			st.spinBlend = math.min(1, st.spinBlend + clampedDt * 5.2)
			targetYawDeg = 56 * cu
			torsoPitchDeg = -10 - 6 * cu
			torsoDropY = -0.22 - 0.14 * cu
		elseif elapsed <= SPIN_END then
			-- 0.50 -> 1.90s: Continuous spin with gradual Ease-In -> Fast Peak -> Ease-Out angular velocity!
			local u = math.clamp((elapsed - COIL_END) / (SPIN_END - COIL_END), 0, 1)
			local omegaEnv: number
			if u < 0.22 then
				omegaEnv = smoothstep01(u / 0.22)
			elseif u <= 0.72 then
				omegaEnv = 1.0
			else
				omegaEnv = 1.0 - smoothstep01((u - 0.72) / 0.28)
			end
			-- Integrates cleanly to ~4 full 360-deg sweeping spins across 1.40s!
			local OMEGA_PEAK = 24.0 -- rad/s
			st.spinAngle -= OMEGA_PEAK * omegaEnv * clampedDt
			st.spinBlend = if u > 0.88 then (1 - smoothstep01((u - 0.88) / 0.12)) else 1.0
			targetYawDeg = 56 * (1 - smoothstep01(u / 0.15)) + math.deg(st.spinAngle)
			torsoPitchDeg = -16 * (0.45 + 0.55 * omegaEnv)
			torsoDropY = -0.30 * (0.4 + 0.6 * omegaEnv)
		else
			-- 1.90 -> 2.04s: Gentle blend back to neutral stance (zero snap!)
			local eu = math.clamp((elapsed - SPIN_END) / math.max(0.05, SPIN_TOTAL - SPIN_END), 0, 1)
			st.spinBlend = math.max(0, 1 - smoothstep01(eu))
			targetYawDeg = math.deg(st.spinAngle)
			if st.spinBlend <= 0.005 then
				st.spinActive = false
			end
		end
	else
		-- Smooth ease-out if interrupted (e.g. Poise broken into Staggered or Boss ends attack)
		st.spinBlend = math.max(0, st.spinBlend - clampedDt * 7.5)
		targetYawDeg = math.deg(st.spinAngle)
	end

	local b = math.clamp(st.spinBlend, 0, 1)

	local function applyJoint(m6d: Motor6D?, targetDelta: CFrame)
		if not (m6d and m6d.Parent) then
			return
		end
		local orig = sj.origC0[m6d]
		if not orig then
			return
		end
		if b <= 0.001 then
			m6d.C0 = orig
		else
			m6d.C0 = orig * CFrame.identity:Lerp(targetDelta, b)
		end
	end

	-- Smoothly blend residual yaw back to 0 deg during exit/interrupt so RootJoint NEVER snaps!
	local appliedYawDeg = targetYawDeg
	if (not st.spinActive) or elapsed > SPIN_END or (elapsed > COIL_END and ((elapsed - COIL_END) / (SPIN_END - COIL_END)) > 0.88) then
		local wrapped = ((targetYawDeg + 180) % 360) - 180
		appliedYawDeg = wrapped * b
	end

	-- Continuous RootJoint spin around vertical Y-axis + forward charge lean!
	local rootSpinRot = R6_ROOT_ROT:Inverse()
		* CFrame.new(0, torsoDropY * b, 0)
		* CFrame.Angles(0, math.rad(appliedYawDeg), 0)
		* CFrame.Angles(math.rad(torsoPitchDeg * b), 0, 0)
		* R6_ROOT_ROT
	if sj.rootJoint and sj.rootJoint.Parent and sj.origC0[sj.rootJoint] then
		if b <= 0.001 then
			sj.rootJoint.C0 = sj.origC0[sj.rootJoint]
		else
			sj.rootJoint.C0 = sj.origC0[sj.rootJoint] * rootSpinRot
		end
	end

	-- Two-Handed Grip on Old Greatsword:
	-- Right Arm extends forward-inward across chest; Left Arm reaches across to clasp the exact same hilt!
	applyJoint(sj.rShoulder, r6PoseDelta(R6_R_ROT, 86, 26, -12, -0.18, 0.06, -0.22))
	applyJoint(sj.lShoulder, r6PoseDelta(R6_L_ROT, 82, -46, 16, 0.34, 0.02, -0.34))

	-- Old Greatsword blade angled WIDE & HORIZONTAL out to the side for massive 360-deg sweeping arc!
	applyJoint(sj.handleJoint, CFrame.Angles(math.rad(-74), math.rad(14), math.rad(-84)))

	-- Head levels forward & legs brace athletically into the spin!
	applyJoint(sj.neck, r6PoseDelta(R6_ROOT_ROT, 12, 0, 0))
	applyJoint(sj.rHip, r6PoseDelta(R6_R_ROT, 22, 0, 8))
	applyJoint(sj.lHip, r6PoseDelta(R6_L_ROT, -20, 0, -8))
end

-- ============================================================================
-- V2 ENTRANCE SLOW-MO (NO CAMERA TAKEOVER — FREE CUSTOM CAMERA FOR PLAYER!)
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

local function applyPlayerAndBossSlowMo(scale: number)
	cutsceneSlowMo = math.clamp(scale, 0.15, 1.0)
	-- Slows BOTH Player R6 animations AND Boss R6 animations together via KeyframePlayer!
	KeyframePlayer.SetGlobalTimeScale(cutsceneSlowMo)

	local char = LocalPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if char and hum then
		if cutsceneSlowMo < 0.99 then
			LocalPlayer:SetAttribute("BossSlowMoScale", cutsceneSlowMo)
			char:SetAttribute("BossSlowMoScale", cutsceneSlowMo)
		else
			LocalPlayer:SetAttribute("BossSlowMoScale", nil)
			char:SetAttribute("BossSlowMoScale", nil)
		end
		PlayerSpeed.Apply(LocalPlayer, char, hum)
		-- Also slow/restore any Roblox Animator tracks on LocalPlayer if present
		local anim = hum:FindFirstChildOfClass("Animator")
		if anim then
			for _, tr in anim:GetPlayingAnimationTracks() do
				tr:AdjustSpeed(cutsceneSlowMo)
			end
		end
	end
end

local function clearBossSlowMo()
	slowMoToken += 1
	LocalPlayer:SetAttribute("BossCutsceneActive", false)
	applyPlayerAndBossSlowMo(1.0)
	if entranceSound and entranceSound.IsPlaying then
		entranceSound.PlaybackSpeed = 1.0
	end
	if entranceAnimTrack and entranceAnimTrack.IsPlaying then
		entranceAnimTrack:AdjustSpeed(1.0)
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
	return false -- Free Custom camera always (zero camera takeover!)
end

function BanditKingBossClient.Start()
	if started then
		return
	end
	started = true
	buildBossHud()
	task.spawn(function()
		local s = getOrCreateEntranceSound()
		pcall(ContentProvider.PreloadAsync, ContentProvider, { s })
	end)

	-- Always ensure slow-mo resets cleanly if player respawns
	LocalPlayer.CharacterAdded:Connect(function()
		clearBossSlowMo()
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

			-- NO camera takeover (CameraType stays Custom!) — ceiling tremor & dust trickling down!
			if isLocalPlayerNearArena() then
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
			local slowDur = tonumber(data.slowMoDur) or 0.62

			if isLocalPlayerNearArena() then
				-- Brief ULTRAKILL slow-mo (~0.62s) applied to BOTH Boss AND Player (WalkSpeed + Animations), free camera!
				slowMoToken += 1
				local myTok = slowMoToken
				applyPlayerAndBossSlowMo(0.24)
				local es = getOrCreateEntranceSound()
				es:Stop()
				es.TimePosition = 0
				es.PlaybackSpeed = 0.45
				es:Play()
				spawnCeilingBreachDebris(breachPos, 20)
				spawnPlungeAirStreak(breachPos + Vector3.new(0, 4, 0), landPos + Vector3.new(0, 2, 0), slowDur)
				PilgrammedVFX.PlayRockAmbushWarn(breachPos, true)
				SfxController.Play("LivingRockCrack", nil, { isLocal = true, volumeMult = 1.32, pitchMult = 0.62 })
				PilgrammedVfxAssets.TriggerCameraShake(0.48, breachPos, 120)
				-- Hard safety restore cap so player can NEVER get stuck slow if BossLand packet is delayed!
				task.delay(math.min(1.15, slowDur + 0.35), function()
					if slowMoToken == myTok then
						clearBossSlowMo()
					end
				end)
			end
		elseif kind == "BossLand" then
			if typeof(data.bossModel) == "Instance" and data.bossModel:IsA("Model") then
				attachBossRig(data.bossModel)
			end
			local landPos = if typeof(data.landPos) == "Vector3" then data.landPos else cutsceneCenter
			-- INSTANT SNAP BACK TO 100% SPEED FOR BOTH BOSS & PLAYER ON IMPACT!
			clearBossSlowMo()

			if isLocalPlayerNearArena() then
				PilgrammedVFX.PlayRockSlamImpact(landPos, 19.0)
				SfxController.Play("BossCeilingCrash", nil, { isLocal = true })
				PilgrammedVfxAssets.TriggerCameraShake(0.92, landPos, 140)

				local line = if typeof(data.dialogue) == "string" then data.dialogue else "Looking for this?"
				task.delay(0.32, function()
					showBossDialogueLine(line, 2.30)
				end)
			end
		elseif kind == "BossEnrageSummon" then
			if isLocalPlayerNearArena() then
				local slamPos = if typeof(data.pos) == "Vector3" then data.pos else cutsceneCenter
				local line = if typeof(data.dialogue) == "string" then data.dialogue else "Rise, Stons!"
				showBossDialogueLine(line, 2.10)
				PilgrammedVFX.PlayRockSlamImpact(slamPos, 16.0)
				SfxController.Play("LivingRockSlam", nil, { isLocal = true, volumeMult = 1.10, pitchMult = 0.85 })
				PilgrammedVfxAssets.TriggerCameraShake(0.75, slamPos, 130)
			end
		elseif kind == "StonErupt" then
			if isLocalPlayerNearArena() and typeof(data.positions) == "table" then
				for _, pos in data.positions do
					if typeof(pos) == "Vector3" then
						PilgrammedVFX.PlayRockSlamImpact(pos, 7.0)
					end
				end
				SfxController.Play("LivingRockCrack", nil, { isLocal = true, volumeMult = 1.0, pitchMult = 0.92 })
			end
		elseif kind == "IronArmDropped" then
			if isLocalPlayerNearArena() then
				local dropPos = if typeof(data.pos) == "Vector3" then data.pos else cutsceneCenter
				PilgrammedVFX.PlayBlockSparks(dropPos + Vector3.new(0, 1.0, 0), true)
				SfxController.Play("BlockClank", nil, { isLocal = true, volumeMult = 1.05, pitchMult = 0.72 })
			end
		elseif kind == "BossSpinPulse" then
			-- Advancing Spin Lunge rhythmic circular greatsword slash + foot wind wisps + blade cleave SFX!
			local m = data.bossModel
			local dir = if typeof(data.dir) == "Vector3" then data.dir else Vector3.new(0, 0, 1)
			local spinIdx = tonumber(data.spinIndex) or 1
			if typeof(m) == "Instance" and m:IsA("Model") then
				local r = m:FindFirstChild("HumanoidRootPart")
				if r and r:IsA("BasePart") then
					setBossSwordTrail(m, true)
					PilgrammedVFX.PlaySpinSlashArc(r)
					PilgrammedVFX.PlayRollDash(m, r, dir, false)
					if spinIdx == 1 then
						PilgrammedVFX.PlaySpinWindGust(r, 1.35, false)
					end
					SfxController.Play("HeavySpin", r, { volumeMult = 0.86, pitchMult = 0.78 + spinIdx * 0.04 })
				end
			end
		elseif kind == "BossDash" then
			local m = data.bossModel
			local dir = if typeof(data.dir) == "Vector3" then data.dir else Vector3.new(0, 0, 1)
			if typeof(m) == "Instance" and m:IsA("Model") then
				if activeBoss and activeBoss.model == m then
					if (now - activeBoss.lastDashVfxAt) <= 0.18 then
						return
					end
					activeBoss.lastDashVfxAt = now
				end
				local r = m:FindFirstChild("HumanoidRootPart")
				if r and r:IsA("BasePart") then
					PilgrammedVFX.PlayRollDash(m, r, dir, false)
					SfxController.Play("DashWhoosh", r, { volumeMult = 0.85, pitchMult = 0.86 })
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
				PilgrammedVFX.PlayRockSlamImpact(gatePos, 14.5)
				SfxController.Play("BossGateSeal", nil, { isLocal = true })
				PilgrammedVfxAssets.TriggerCameraShake(0.62, gatePos, 130)
			end
		elseif kind == "FightStart" then
			if typeof(data.bossModel) == "Instance" and data.bossModel:IsA("Model") then
				attachBossRig(data.bossModel)
			end
			clearBossSlowMo()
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
			clearBossSlowMo()
			bossFightActive = false
			hideBossHud()
			ZoneAudioController.SetBossMusicOverride(nil, 1.60)
			if isLocalPlayerNearArena() then
				local bName = tostring(data.bossName or "The Bandit King")
				local gold = tonumber(data.goldReward) or 200
				local gatePos = if typeof(data.gatePos) == "Vector3" then data.gatePos else Vector3.new(cutsceneCenter.X, cutsceneCenter.Y, cutsceneGateZ)
				PilgrammedVFX.PlayRockSlamImpact(gatePos, 14.0)
				SfxController.Play("BossGateSeal", nil, { isLocal = true, pitchMult = 0.85, volumeMult = 0.80 })
				showVictoryBanner(string.format("%s Driven Off! (+%dG, Old Greatsword, Heavyweight Soul — Pick up his Iron Arm!)", bName, gold))
			end
		elseif kind == "FightReset" then
			clearBossSlowMo()
			bossFightActive = false
			hideBossHud()
			ZoneAudioController.SetBossMusicOverride(nil, 1.20)
		end
	end)

	-- Cloak spring physics runs on PreSimulation right alongside KeyframePlayer (zero 1-frame torso lag!)
	RunService.PreSimulation:Connect(function(dt: number)
		stepBossCloak(dt, os.clock())
	end)

	-- Unified 60 FPS RenderStepped loop: Two-Handed Continuous Boss Spin + Falling boulders + Sans Barrage warns + Boss HUD!
	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		stepBossTwoHandedSpin(dt, now)
		stepFallingBoulders(dt)
		stepBarrageWarns(now)
		stepBossHudBars(dt)
	end)
end

return BanditKingBossClient
