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
	vWrap.Size = UDim2.fromOffset(480, 56)
	vWrap.BackgroundTransparency = 1
	vWrap.Visible = false
	vWrap.Parent = sg
	victoryWrap = vWrap

	local vLbl = Instance.new("TextLabel")
	vLbl.Name = "VictoryText"
	vLbl.Size = UDim2.fromScale(1, 1)
	vLbl.BackgroundTransparency = 1
	vLbl.FontFace = InkTheme.FONT_TITLE
	vLbl.TextSize = 30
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
		-- 3-point superhero crater kneel -> rises menacingly to full height!
		local rise = math.clamp((elapsed - 0.35) / 0.65, 0, 1)
		local k = 1 - (rise * rise * (3 - 2 * rise))
		rootTf = CFrame.new(0, 0, -1.65 * k) * CFrame.Angles(math.rad(-38 * k), math.rad(-18 * k), 0)
		neckTf = CFrame.Angles(math.rad(34 * k), math.rad(14 * k), 0)
		rShTf = CFrame.Angles(math.rad(-18 * k + 28 * (1 - k)), math.rad(-16), math.rad(14))
		lShTf = CFrame.Angles(math.rad(68 * k - 12 * (1 - k)), math.rad(14 * k), math.rad(-20 * k))
		rHipTf = CFrame.Angles(math.rad(72 * k), 0, math.rad(12 * k))
		lHipTf = CFrame.Angles(math.rad(-42 * k), 0, math.rad(-12 * k))
		actionSwayX = 0.55 * k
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
	elseif anim == "Dash" then
		rootTf = CFrame.Angles(math.rad(-28), math.rad(16), 0)
		rShTf = CFrame.Angles(math.rad(-68), math.rad(-24), math.rad(22))
		lShTf = CFrame.Angles(math.rad(40), 0, math.rad(-22))
		rHipTf = CFrame.Angles(math.rad(34), 0, 0)
		lHipTf = CFrame.Angles(math.rad(-42), 0, 0)
		actionSwayX = 0.85
	elseif anim == "GreatswordSlash1" then
		local u = math.clamp(elapsed / 1.02, 0, 1)
		if u < 0.42 then
			local w = u / 0.42
			rootTf = CFrame.Angles(math.rad(8 * w), math.rad(-36 * w), 0)
			rShTf = CFrame.Angles(math.rad(-95 * w), math.rad(-44 * w), math.rad(35 * w))
			lShTf = CFrame.Angles(math.rad(24 * w), math.rad(22 * w), math.rad(-18 * w))
		elseif u < 0.62 then
			local s = (u - 0.42) / 0.20
			rootTf = CFrame.Angles(math.rad(8 - 22 * s), math.rad(-36 + 84 * s), 0)
			rShTf = CFrame.Angles(math.rad(-95 + 165 * s), math.rad(-44 + 88 * s), math.rad(35 - 50 * s))
			lShTf = CFrame.Angles(math.rad(24 - 44 * s), 0, math.rad(-18))
			actionSwayZ = 0.58 * s
			actionSwayX = 0.32 * s
		else
			local r = (u - 0.62) / 0.38
			rootTf = CFrame.Angles(math.rad(-14 * (1 - r)), math.rad(48 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(70 * (1 - r)), math.rad(44 * (1 - r)), math.rad(-15 * (1 - r)))
		end
	elseif anim == "GreatswordSlash2" then
		local u = math.clamp(elapsed / 1.05, 0, 1)
		if u < 0.40 then
			local w = u / 0.40
			rootTf = CFrame.Angles(math.rad(6 * w), math.rad(42 * w), 0)
			rShTf = CFrame.Angles(math.rad(65 * w), math.rad(48 * w), math.rad(-22 * w))
		elseif u < 0.60 then
			local s = (u - 0.40) / 0.20
			rootTf = CFrame.Angles(math.rad(6 - 20 * s), math.rad(42 - 90 * s), 0)
			rShTf = CFrame.Angles(math.rad(65 - 155 * s), math.rad(48 - 92 * s), math.rad(-22 + 54 * s))
			actionSwayZ = -0.58 * s
			actionSwayX = 0.34 * s
		else
			local r = (u - 0.60) / 0.40
			rootTf = CFrame.Angles(math.rad(-14 * (1 - r)), math.rad(-48 * (1 - r)), 0)
			rShTf = CFrame.Angles(math.rad(-90 * (1 - r)), math.rad(-44 * (1 - r)), math.rad(32 * (1 - r)))
		end
	elseif anim == "HeavyOverheadCleave" then
		local u = math.clamp(elapsed / 1.50, 0, 1)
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
	elseif anim == "IronArmEarthshatter" then
		-- UNPARRYABLE Iron Right Arm Seismic Slam!
		local u = math.clamp(elapsed / 1.62, 0, 1)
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
		-- Camera smoothly tilts UPWARD toward the trembling cavern ceiling!
		local t = math.clamp(elapsed / 0.65, 0, 1)
		local ease = if reduced then 1 else (1 - (1 - t) ^ 3)
		local standPos = cutsceneCenter + Vector3.new(0, 7.0, 26.0)
		local lookTarget = Vector3.new(cutsceneCenter.X, cutsceneCeilingY + 1.0, cutsceneCenter.Z)
		local goalCF = CFrame.lookAt(standPos, lookTarget)
		cam.CFrame = cutsceneCamFrom:Lerp(goalCF, ease)
		cam.FieldOfView = origFov - 4 * ease
	elseif cutsceneStage == "Plunge" then
		-- Dramatic slow-mo tracking shot as the Bandit King smashes through the ceiling & falls in slow-mo!
		local bossPos = if activeBoss and activeBoss.root.Parent
			then activeBoss.root.Position
			else Vector3.new(cutsceneCenter.X, cutsceneCeilingY - 8, cutsceneCenter.Z)
		local camPos = cutsceneCenter + Vector3.new(10.5, 6.2, 24.0)
		local goalCF = CFrame.lookAt(camPos, bossPos + Vector3.new(0, 1.2, 0))
		cam.CFrame = cam.CFrame:Lerp(goalCF, math.min(1, dt * 11))
		-- Tight dramatic slow-mo FOV zoom!
		local targetFov = if reduced then origFov else 58
		cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * math.min(1, dt * 8)
	elseif cutsceneStage == "Land" then
		-- Instant 100% speed snap -> dramatic low hero angle as Boss rises & says "Looking for this?"
		local bossPos = if activeBoss and activeBoss.root.Parent
			then activeBoss.root.Position
			else (cutsceneCenter + Vector3.new(0, 4.0, 0))
		local camPos = cutsceneCenter + Vector3.new(6.8, 3.6, 17.5)
		local goalCF = CFrame.lookAt(camPos, bossPos + Vector3.new(0, 1.4, 0))
		cam.CFrame = cam.CFrame:Lerp(goalCF, math.min(1, dt * 9))
		local targetFov = if reduced then origFov else 72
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

			if isLocalPlayerNearArena() then
				cutsceneStage = "Plunge"
				cutsceneStageAt = now
				-- Iconic V2 ULTRAKILL slow-mo while plunging through shattered ceiling debris!
				cutsceneSlowMo = 0.24
				spawnCeilingBreachDebris(breachPos, 16)
				PilgrammedVFX.PlayRockAmbushWarn(breachPos, true)
				SfxController.Play("LivingRockCrack", nil, { isLocal = true, volumeMult = 1.30, pitchMult = 0.65 })
				PilgrammedVfxAssets.TriggerCameraShake(0.45, breachPos, 120)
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
				PilgrammedVFX.PlayRockSlamImpact(landPos, 18.0)
				SfxController.Play("BossCeilingCrash", nil, { isLocal = true })
				PilgrammedVfxAssets.TriggerCameraShake(0.88, landPos, 140)

				-- Crisp small PilgrammedInkTheme dialogue right above HP & Mana bars: "Looking for this?"
				local line = if typeof(data.dialogue) == "string" then data.dialogue else "Looking for this?"
				task.delay(0.32, function()
					showBossDialogueLine(line, 2.35)
				end)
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
				local gold = tonumber(data.goldReward) or 150
				SfxController.Play("BossGateSeal", nil, { isLocal = true, pitchMult = 0.85, volumeMult = 0.72 })
				showVictoryBanner(string.format("%s Defeated  (+%dG)", bName, gold))
			end
		elseif kind == "FightReset" then
			releaseCutsceneCamera()
			bossFightActive = false
			hideBossHud()
			ZoneAudioController.SetBossMusicOverride(nil, 1.20)
		end
	end)

	-- Unified 60 FPS RenderStepped loop: Cloak physics + Boss procedural poses + Cutscene camera + Falling boulders + Boss HUD!
	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		stepBossRigAndCloak(dt, now)
		stepFallingBoulders(dt)
		stepCutsceneCamera(dt, now)
		stepBossHudBars(dt)
	end)
end

return BanditKingBossClient
