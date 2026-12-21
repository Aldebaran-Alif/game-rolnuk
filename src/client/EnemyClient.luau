--!strict
-- Client enemy visual controller:
-- Plays smooth 60 FPS R6 enemy animations via KeyframePlayer reacting to EnemyAnimT
-- (Enemy Animation State Protocol), shows Pilgrammed serif overhead HP bar & "!" alert,
-- Old Sword telegraph glints + 360-deg SpinSlash VFX, Player HeavyHit recoil animation,
-- micro camera shake on heavy hits, and DODGE! / -DMG floating popups.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local KeyframePlayer = require(Shared:WaitForChild("KeyframePlayer"))
local Net = require(Shared:WaitForChild("Net"))
local R6Clips = require(Shared:WaitForChild("R6Clips"))
local R6EnemyClips = require(Shared:WaitForChild("R6EnemyClips"))
local swordMotion = require(Shared:WaitForChild("EnemySwordMotion"))

local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local PilgrammedStatusHud = require(script.Parent:WaitForChild("PilgrammedStatusHud"))
local PilgrammedVFX = require(script.Parent:WaitForChild("PilgrammedVFX"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

local LocalPlayer = Players.LocalPlayer

-- Classic Pilgrammed literary RPG serif typography for combat numbers and enemy nameplates
local PILGRAMMED_FONT = InkTheme.FONT_BOLD

type MossRigState = {
	bodyMotor: Motor6D,
	bodyOrigC0: CFrame,
	leftLegMotor: Motor6D?,
	leftLegOrigC0: CFrame?,
	rightLegMotor: Motor6D?,
	rightLegOrigC0: CFrame?,
	nameplate: BillboardGui?,
	animName: string,
	animSpeed: number,
	animStartedAt: number,
	flinchUntil: number,
	phaseOffset: number,
}

type GolemRigState = {
	bodyMotor: Motor6D,
	bodyOrigC0: CFrame,
	headMotor: Motor6D?,
	headOrigC0: CFrame?,
	leftArmMotor: Motor6D?,
	leftArmOrigC0: CFrame?,
	rightArmMotor: Motor6D?,
	rightArmOrigC0: CFrame?,
	leftLegMotor: Motor6D?,
	leftLegOrigC0: CFrame?,
	rightLegMotor: Motor6D?,
	rightLegOrigC0: CFrame?,
	nameplate: BillboardGui?,
	animName: string,
	animSpeed: number,
	animStartedAt: number,
	flinchUntil: number,
	phaseOffset: number,
}

type TrackedEnemy = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	archetype: string,
	tracks: { [string]: any },
	activeTrack: any?,
	mossRig: MossRigState?,
	golemRig: GolemRigState?,
	activeTelegraphCancel: (() -> ())?,
	conns: { RBXScriptConnection },
}

local EnemyClient = {}
local trackedEnemies: { [Model]: TrackedEnemy } = {}
local mossbudAgents: { [Model]: TrackedEnemy } = {}
local golemAgents: { [Model]: TrackedEnemy } = {}
local playerHeavyHitTracks: { [Model]: any } = {}
local activeShakeTask: RBXScriptConnection? = nil

-- Micro camera shake when local player eats a Heavy attack
local function triggerHeavyCameraShake(intensity: number, duration: number)
	if activeShakeTask then
		activeShakeTask:Disconnect()
		activeShakeTask = nil
	end
	local hum = if LocalPlayer.Character then LocalPlayer.Character:FindFirstChildOfClass("Humanoid") else nil
	if not hum then
		return
	end
	local t0 = os.clock()
	activeShakeTask = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - t0
		if elapsed >= duration or not hum.Parent then
			if hum.Parent then
				hum.CameraOffset = Vector3.zero
			end
			if activeShakeTask then
				activeShakeTask:Disconnect()
				activeShakeTask = nil
			end
			return
		end
		local decay = (1 - elapsed / duration) ^ 1.6
		local mag = intensity * decay
		hum.CameraOffset = Vector3.new(
			(math.random() * 2 - 1) * mag,
			(math.random() * 2 - 1) * mag * 0.75,
			0
		)
	end)
end

-- Play the R6 HeavyHit stagger/recoil animation on a hit player character
local function playPlayerHeavyHitAnim(targetModel: Model, lightFlinch: boolean?)
	local hum = targetModel:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.RigType ~= Enum.HumanoidRigType.R6 then
		return
	end
	local tr = playerHeavyHitTracks[targetModel]
	if not tr then
		tr = KeyframePlayer.Load(targetModel, R6Clips.Get("HeavyHit"))
		playerHeavyHitTracks[targetModel] = tr
		targetModel.Destroying:Once(function()
			playerHeavyHitTracks[targetModel] = nil
		end)
	end
	tr.Looped = false
	tr:Stop(0)
	if lightFlinch == true then
		tr:Play(0.03, 0.72, 1.85)
	else
		tr:Play(0.04, 1, 1)
	end
end

-- Crisp floating Pilgrammed serif popup ("DODGE!", "-14", "-22", "!")
local function spawnPopup(
	adornee: BasePart,
	text: string,
	color: Color3,
	textSize: number,
	riseStuds: number,
	duration: number
)
	if not adornee.Parent then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "CombatPopup"
	bb.Adornee = adornee
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(156, 40)
	bb.StudsOffset = Vector3.new((math.random() - 0.5) * 1.4, 2.8, 0)
	bb.MaxDistance = 90
	bb.Parent = adornee

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = PILGRAMMED_FONT
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.Text = text
	lbl.Parent = bb

	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 2
	st.Parent = lbl

	local riseInfo = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(bb, riseInfo, { StudsOffset = bb.StudsOffset + Vector3.new(0, riseStuds, 0) }):Play()
	task.delay(duration * 0.45, function()
		if lbl.Parent then
			local fadeInfo = TweenInfo.new(duration * 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(lbl, fadeInfo, { TextTransparency = 1 }):Play()
			TweenService:Create(st, fadeInfo, { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(bb, duration + 0.1)
end

-- Authentic Pilgrammed retro-RPG overhead "AIRBORNE" status badge (sharp 0px dark ink + white/black border)
local function showAirborneBadge(targetModel: Model, adornee: BasePart, duration: number)
	if not adornee.Parent then
		return
	end
	local old = adornee:FindFirstChild("AirborneBadge")
	if old then
		old:Destroy()
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "AirborneBadge"
	bb.Adornee = adornee
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(132, 30)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.MaxDistance = 110
	bb.Parent = adornee

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(14, 13, 16)
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 1
	frame.BorderColor3 = Color3.new(0, 0, 0)
	frame.Parent = bb

	local border = Instance.new("UIStroke")
	border.Color = Color3.new(1, 1, 1)
	border.Thickness = 1.5
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = frame

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = PILGRAMMED_FONT
	lbl.TextSize = 17
	lbl.TextColor3 = Color3.fromRGB(168, 236, 255)
	lbl.Text = "AIRBORNE"
	lbl.Parent = frame

	local txtStroke = Instance.new("UIStroke")
	txtStroke.Color = Color3.new(0, 0, 0)
	txtStroke.Thickness = 2
	txtStroke.Parent = lbl

	local dismissed = false
	local floorConn: RBXScriptConnection? = nil
	local function dismiss()
		if dismissed then
			return
		end
		dismissed = true
		if floorConn then
			floorConn:Disconnect()
			floorConn = nil
		end
		if not bb.Parent then
			return
		end
		if GuiService.ReducedMotionEnabled then
			bb:Destroy()
			return
		end
		local fade = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(frame, fade, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(border, fade, { Transparency = 1 }):Play()
		TweenService:Create(lbl, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(txtStroke, fade, { Transparency = 1 }):Play()
		Debris:AddItem(bb, 0.25)
	end

	-- Dismiss cleanly shortly after the launched enemy lands (min 0.55s display so player always reads it)
	local hum = targetModel:FindFirstChildOfClass("Humanoid")
	local startedAt = os.clock()
	if hum then
		floorConn = hum:GetPropertyChangedSignal("FloorMaterial"):Connect(function()
			if (os.clock() - startedAt) >= 0.55 and hum.FloorMaterial ~= Enum.Material.Air then
				task.delay(0.25, dismiss)
			end
		end)
		bb.Destroying:Once(function()
			if floorConn then
				floorConn:Disconnect()
				floorConn = nil
			end
		end)
	end

	task.delay(duration, dismiss)
	Debris:AddItem(bb, duration + 0.5)
end

-- Compact Pilgrammed-style overhead NPC nameplate & HP bar
local function attachNameplate(model: Model, head: BasePart, hum: Humanoid): BillboardGui
	local existing = head:FindFirstChild("EnemyNameplate")
	if existing then
		existing:Destroy()
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "EnemyNameplate"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(162, 36)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.MaxDistance = 58
	bb.AlwaysOnTop = false
	bb.Parent = head

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Position = UDim2.fromOffset(0, 0)
	nameLbl.Size = UDim2.fromOffset(162, 19)
	nameLbl.BackgroundTransparency = 1
	nameLbl.FontFace = PILGRAMMED_FONT
	nameLbl.TextSize = 14
	nameLbl.TextColor3 = Color3.new(1, 1, 1)
	nameLbl.Text = (model:GetAttribute("EnemyDisplayName") :: string?) or model.Name
	nameLbl.Parent = bb

	local ns = Instance.new("UIStroke")
	ns.Color = Color3.new(0, 0, 0)
	ns.Thickness = 1.6
	ns.Parent = nameLbl

	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.fromOffset(33, 21)
	barBg.Size = UDim2.fromOffset(96, 10)
	barBg.BackgroundColor3 = Color3.fromRGB(22, 20, 26)
	barBg.BorderSizePixel = 0
	barBg.Parent = bb

	local bs = Instance.new("UIStroke")
	bs.Color = Color3.new(0, 0, 0)
	bs.Thickness = 1.6
	bs.Parent = barBg

	local isFriendlyMinion = model:GetAttribute("IsPlayerMinion") == true
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = if isFriendlyMinion then Color3.fromRGB(78, 214, 128) else Color3.fromRGB(224, 52, 52)
	fill.BorderSizePixel = 0
	fill.Parent = barBg

	local hpTxt = Instance.new("TextLabel")
	hpTxt.Size = UDim2.fromScale(1, 1)
	hpTxt.BackgroundTransparency = 1
	hpTxt.FontFace = PILGRAMMED_FONT
	hpTxt.TextSize = 9
	hpTxt.TextColor3 = Color3.new(1, 1, 1)
	hpTxt.ZIndex = 2
	hpTxt.Parent = barBg
	local hs = Instance.new("UIStroke")
	hs.Color = Color3.new(0, 0, 0)
	hs.Thickness = 1.2
	hs.Parent = hpTxt

	local function refresh()
		local maxH = math.max(1, hum.MaxHealth)
		local r = math.clamp(hum.Health / maxH, 0, 1)
		fill.Size = UDim2.fromScale(r, 1)
		hpTxt.Text = string.format("%d/%d", math.ceil(math.max(0, hum.Health)), math.floor(maxH + 0.5))
		local isHiddenBurrow = (model:GetAttribute("EnemyState") == "Burrowed")
		bb.Enabled = hum.Health > 0 and not isHiddenBurrow
	end
	refresh()
	hum.HealthChanged:Connect(refresh)
	return bb
end

local function cleanupEnemy(model: Model)
	local st = trackedEnemies[model]
	if not st then
		return
	end
	if st.activeTelegraphCancel then
		st.activeTelegraphCancel()
		st.activeTelegraphCancel = nil
	end
	for _, tr in st.tracks do
		tr:Stop(0)
	end
	for _, c in st.conns do
		c:Disconnect()
	end
	mossbudAgents[model] = nil
	golemAgents[model] = nil
	trackedEnemies[model] = nil
end

-- Shared 60 FPS procedural Motor6D animator for Mossbuds & Cave Pebbles (Burrowed, Emerge, Run patter, Headbutt, Spinning Forward Roll!)
local function stepMossbudPose(st: TrackedEnemy, now: number)
	local rig = st.mossRig
	if not rig or not rig.bodyMotor.Parent then
		return
	end
	local anim = rig.animName
	local action = string.gsub(anim, "^[^_]+_", "")
	local spd = math.max(0.3, rig.animSpeed)
	local elapsed = math.max(0, (now - rig.animStartedAt) * spd)
	local phase = rig.phaseOffset

	local bodyDelta = CFrame.identity
	local leftDelta = CFrame.identity
	local rightDelta = CFrame.identity

	if action == "Burrowed" then
		-- Hide rocky body & eyes underground; leave red flower + slight rocky crown peeking out with gentle breeze sway!
		local swayX = math.sin(now * 1.65 + phase) * 0.035
		local swayZ = math.cos(now * 1.25 + phase) * 0.042
		bodyDelta = CFrame.new(0, -3.42, 0) * CFrame.Angles(swayX, 0, swayZ)
	elseif action == "Emerge" then
		-- ~0.50s springy jump pop-out from underground!
		local u = math.clamp(elapsed / 0.50, 0, 1)
		local yOff: number
		local pitch = 0
		if u < 0.25 then
			local a = u / 0.25
			yOff = -3.42 + (1.85 - -3.42) * (1 - (1 - a) ^ 2)
			pitch = -0.22 * a
		elseif u < 0.80 then
			local a = (u - 0.25) / 0.55
			yOff = 1.85 * (1 - a) + 1.05 * math.sin(a * math.pi)
			pitch = math.sin(a * math.pi * 2) * 0.26
			local kick = math.sin(a * math.pi * 5) * 0.55
			leftDelta = CFrame.Angles(kick, 0, 0)
			rightDelta = CFrame.Angles(-kick, 0, 0)
		else
			local a = (u - 0.80) / 0.20
			yOff = -0.24 * math.sin(a * math.pi)
			pitch = -0.10 * math.sin(a * math.pi)
		end
		bodyDelta = CFrame.new(0, yOff, 0) * CFrame.Angles(pitch, 0, 0)
	elseif action == "Burrow" then
		-- 0.42s digging wiggle back into soil
		local u = math.clamp(elapsed / 0.42, 0, 1)
		local eased = u * u
		local wiggle = math.sin(u * 26) * 0.20 * (1 - u * 0.5)
		bodyDelta = CFrame.new(0, -3.42 * eased, 0) * CFrame.Angles(0.14 * (1 - u), wiggle, wiggle * 0.6)
	elseif action == "Run" then
		local stride = now * 11.5 * spd + phase
		local legSwing = math.sin(stride) * 0.72
		local hop = math.abs(math.sin(stride)) * 0.34
		local sway = math.cos(stride) * 0.08
		bodyDelta = CFrame.new(0, hop, 0) * CFrame.Angles(-0.14, 0, sway)
		leftDelta = CFrame.Angles(legSwing, 0, 0)
		rightDelta = CFrame.Angles(-legSwing, 0, 0)
	elseif action == "MossHeadbutt" then
		if elapsed < 0.30 then
			local u = elapsed / 0.30
			bodyDelta = CFrame.new(0, -0.15 * u, 0.55 * u) * CFrame.Angles(0.34 * u, 0, 0)
		elseif elapsed < 0.46 then
			local u = (elapsed - 0.30) / 0.16
			bodyDelta = CFrame.new(0, 0.25 * math.sin(u * math.pi), 0.55 - 1.50 * u) * CFrame.Angles(0.34 - 0.80 * u, 0, 0)
		else
			local u = math.clamp((elapsed - 0.46) / 0.28, 0, 1)
			bodyDelta = CFrame.new(0, 0, -0.95 * (1 - u)) * CFrame.Angles(-0.46 * (1 - u), 0, 0)
		end
	elseif action == "MossSpinRoll" then
		local isPebble = (st.archetype == "Pebble")
		local windEnd = if isPebble then 0.44 else 0.48
		local rollEnd = if isPebble then 1.12 else 1.40
		local recSpan = if isPebble then 0.44 else 0.48
		if elapsed < windEnd then
			local u = elapsed / windEnd
			local shakeX = math.sin(elapsed * 60) * (0.08 + 0.10 * u)
			local shakeZ = math.cos(elapsed * 52) * (0.06 + 0.08 * u)
			bodyDelta = CFrame.new(shakeX, -0.36 * u, 0.25 * u) * CFrame.Angles(0.24 * u, 0, shakeZ)
			leftDelta = CFrame.Angles(0.35 * u, 0, 0)
			rightDelta = CFrame.Angles(0.35 * u, 0, 0)
		elseif elapsed <= rollEnd then
			local rollT = elapsed - windEnd
			local spinAngle = rollT * (math.pi * 2 * 4.4)
			local bounce = math.abs(math.sin(spinAngle)) * 0.16
			-- Negative X angle curls +Y forward toward -Z (true forward boulder roll!)
			bodyDelta = CFrame.new(0, -0.32 + bounce, 0) * CFrame.Angles(-spinAngle, 0, 0)
			leftDelta = CFrame.new(0, 0.45, 0) * CFrame.Angles(0.68, 0, 0)
			rightDelta = CFrame.new(0, 0.45, 0) * CFrame.Angles(0.68, 0, 0)
		else
			local u = math.clamp((elapsed - rollEnd) / recSpan, 0, 1)
			local damp = (1 - u)
			local wobble = math.sin(u * 14) * 0.24 * damp
			bodyDelta = CFrame.new(0, -0.25 * damp, 0) * CFrame.Angles(wobble, 0, wobble * 0.5)
			leftDelta = CFrame.new(0, 0.45 * damp, 0) * CFrame.Angles(0.68 * damp, 0, 0)
			rightDelta = CFrame.new(0, 0.45 * damp, 0) * CFrame.Angles(0.68 * damp, 0, 0)
		end
	elseif action == "HitFlinch" then
		-- Brief crisp parry recoil / hit flinch knock-back tilt
		local u = math.clamp(elapsed / 0.48, 0, 1)
		local damp = (1 - u)
		local recoil = math.sin(u * math.pi)
		bodyDelta = CFrame.new(0, -0.10 * recoil, 0.34 * damp) * CFrame.Angles(0.42 * damp, 0, math.sin(u * 16) * 0.14 * damp)
		leftDelta = CFrame.Angles(-0.30 * damp, 0, -0.14 * damp)
		rightDelta = CFrame.Angles(-0.30 * damp, 0, 0.14 * damp)
	elseif action == "Stagger" then
		local wob = math.sin(now * 9.5 + phase) * 0.24
		bodyDelta = CFrame.new(0, -0.18, 0.20) * CFrame.Angles(0.36, 0, wob)
		leftDelta = CFrame.Angles(-0.35, 0, -0.25)
		rightDelta = CFrame.Angles(-0.35, 0, 0.25)
	else
		-- Idle
		local bob = math.sin(now * 3.1 + phase) * 0.09
		bodyDelta = CFrame.new(0, bob, 0) * CFrame.Angles(0, 0, math.cos(now * 2.1 + phase) * 0.03)
	end

	-- Non-interrupting hit flinch recoil overlay
	if now < rig.flinchUntil and action ~= "Burrowed" and action ~= "MossSpinRoll" and action ~= "HitFlinch" then
		local flinchFade = math.clamp((rig.flinchUntil - now) / 0.22, 0, 1)
		bodyDelta = bodyDelta * CFrame.Angles(0.30 * flinchFade, 0, math.sin(flinchFade * 12) * 0.12)
	end

	-- Apply bodyDelta in canonical HRP forward (-Z) space before bodyOrigC0.Rotation (which flips Pebble's Body mesh 180 deg)
	rig.bodyMotor.C0 = CFrame.new(rig.bodyOrigC0.Position) * bodyDelta * rig.bodyOrigC0.Rotation
	if rig.leftLegMotor and rig.leftLegOrigC0 then
		rig.leftLegMotor.C0 = rig.leftLegOrigC0 * leftDelta
	end
	if rig.rightLegMotor and rig.rightLegOrigC0 then
		rig.rightLegMotor.C0 = rig.rightLegOrigC0 * rightDelta
	end
end

-- Shared 60 FPS procedural Motor6D animator for Living Rock Ambush Stone Golems
local function stepGolemPose(st: TrackedEnemy, now: number)
	local rig = st.golemRig
	if not rig or not rig.bodyMotor.Parent then
		return
	end
	local anim = rig.animName
	local spd = math.max(0.3, rig.animSpeed)
	local elapsed = math.max(0, (now - rig.animStartedAt) * spd)
	local phase = rig.phaseOffset

	local bodyDelta = CFrame.identity
	local headDelta = CFrame.identity
	local lArmDelta = CFrame.Angles(0, 0, 0.14)
	local rArmDelta = CFrame.Angles(0, 0, -0.14)
	local lLegDelta = CFrame.identity
	local rLegDelta = CFrame.identity

	local floorDisguiseBody = CFrame.new(0, -3.55, 0) * CFrame.Angles(-0.55, 0, 0)
	local floorDisguiseHead = CFrame.new(0, -0.85, 0.25) * CFrame.Angles(-0.48, 0, 0)
	local floorDisguiseLArm = CFrame.new(0.45, 0.35, -0.25) * CFrame.Angles(0.52, 0, -0.26)
	local floorDisguiseRArm = CFrame.new(-0.45, 0.35, -0.25) * CFrame.Angles(0.52, 0, 0.26)
	local floorDisguiseLeg = CFrame.new(0, 1.25, 0)

	local ceilDisguiseBody = CFrame.new(0, 1.45, 0) * CFrame.Angles(math.pi, 0, 0)
	local ceilDisguiseHead = CFrame.new(0, -0.85, 0)
	local ceilDisguiseLArm = CFrame.new(0.55, 0.65, 0) * CFrame.Angles(0.62, 0, -0.32)
	local ceilDisguiseRArm = CFrame.new(-0.55, 0.65, 0) * CFrame.Angles(0.62, 0, 0.32)
	local ceilDisguiseLeg = CFrame.new(0, 1.65, 0)

	if anim == "LivingRock_DisguisedFloor" then
		bodyDelta = floorDisguiseBody
		headDelta = floorDisguiseHead
		lArmDelta = floorDisguiseLArm
		rArmDelta = floorDisguiseRArm
		lLegDelta = floorDisguiseLeg
		rLegDelta = floorDisguiseLeg
	elseif anim == "LivingRock_DisguisedCeiling" then
		bodyDelta = ceilDisguiseBody
		headDelta = ceilDisguiseHead
		lArmDelta = ceilDisguiseLArm
		rArmDelta = ceilDisguiseRArm
		lLegDelta = ceilDisguiseLeg
		rLegDelta = ceilDisguiseLeg
	elseif anim == "LivingRock_WarnFloor" then
		local u = math.clamp(elapsed / 0.54, 0, 1)
		local vibX = math.sin(elapsed * 64) * (0.10 + 0.14 * u)
		local vibZ = math.cos(elapsed * 56) * (0.08 + 0.12 * u)
		bodyDelta = CFrame.new(vibX, -3.55 + 0.65 * u, vibZ) * CFrame.Angles(-0.55 + 0.20 * u, 0, vibX * 0.4)
		headDelta = floorDisguiseHead:Lerp(CFrame.identity, u * 0.35)
		lArmDelta = floorDisguiseLArm:Lerp(CFrame.Angles(0.4, 0, 0.25), u * 0.45)
		rArmDelta = floorDisguiseRArm:Lerp(CFrame.Angles(0.4, 0, -0.25), u * 0.45)
		lLegDelta = floorDisguiseLeg:Lerp(CFrame.identity, u * 0.35)
		rLegDelta = floorDisguiseLeg:Lerp(CFrame.identity, u * 0.35)
	elseif anim == "LivingRock_WarnCeiling" then
		local u = math.clamp(elapsed / 0.54, 0, 1)
		local vibX = math.sin(elapsed * 68) * (0.12 + 0.16 * u)
		local vibZ = math.cos(elapsed * 60) * (0.10 + 0.12 * u)
		bodyDelta = CFrame.new(vibX, 1.45 - 0.45 * u, vibZ) * CFrame.Angles(math.pi, 0, vibX * 0.45)
		headDelta = ceilDisguiseHead
		lArmDelta = ceilDisguiseLArm
		rArmDelta = ceilDisguiseRArm
		lLegDelta = ceilDisguiseLeg
		rLegDelta = ceilDisguiseLeg
	elseif anim == "LivingRock_EmergeFloor" then
		if elapsed < 0.34 then
			local u = 1 - (1 - elapsed / 0.34) ^ 2
			bodyDelta = CFrame.new(0, -2.90 + 3.30 * u, 0) * CFrame.Angles(-0.35 * (1 - u) + 0.16 * u, 0, 0)
			headDelta = floorDisguiseHead:Lerp(CFrame.identity, u)
			lArmDelta = CFrame.Angles(1.15 * u, 0, 0.55 * u)
			rArmDelta = CFrame.Angles(1.15 * u, 0, -0.55 * u)
			lLegDelta = floorDisguiseLeg:Lerp(CFrame.identity, u)
			rLegDelta = floorDisguiseLeg:Lerp(CFrame.identity, u)
		else
			local u = math.clamp((elapsed - 0.34) / 0.20, 0, 1)
			local slam = math.sin(u * math.pi)
			bodyDelta = CFrame.new(0, 0.40 * (1 - u) - 0.35 * slam, 0) * CFrame.Angles(0.16 * (1 - u) - 0.20 * slam, 0, 0)
			lArmDelta = CFrame.Angles(1.15 * (1 - u) + 0.35 * slam, 0, 0.55 - 0.41 * u)
			rArmDelta = CFrame.Angles(1.15 * (1 - u) + 0.35 * slam, 0, -0.55 + 0.41 * u)
		end
	elseif anim == "LivingRock_DropCeiling" then
		if elapsed < 0.28 then
			local u = elapsed / 0.28
			local flip = math.pi * (1 - u)
			bodyDelta = CFrame.new(0, 1.0 * (1 - u), 0) * CFrame.Angles(flip, 0, 0)
			lArmDelta = CFrame.Angles(1.85 * u, 0, 0.38 * u)
			rArmDelta = CFrame.Angles(1.85 * u, 0, -0.38 * u)
			lLegDelta = ceilDisguiseLeg:Lerp(CFrame.Angles(-0.25, 0, 0), u)
			rLegDelta = ceilDisguiseLeg:Lerp(CFrame.Angles(-0.25, 0, 0), u)
		elseif elapsed < 0.40 then
			local u = (elapsed - 0.28) / 0.12
			local impact = math.sin(u * math.pi * 0.5)
			bodyDelta = CFrame.new(0, -0.95 * impact, 0) * CFrame.Angles(-0.36 * impact, 0, 0)
			lArmDelta = CFrame.Angles(0.65, 0, 0.34)
			rArmDelta = CFrame.Angles(0.65, 0, -0.34)
			lLegDelta = CFrame.new(0, 0.35 * impact, 0) * CFrame.Angles(-0.22 * impact, 0, 0)
			rLegDelta = CFrame.new(0, 0.35 * impact, 0) * CFrame.Angles(-0.22 * impact, 0, 0)
		else
			local u = math.clamp((elapsed - 0.40) / 0.14, 0, 1)
			bodyDelta = CFrame.new(0, -0.95 * (1 - u), 0) * CFrame.Angles(-0.36 * (1 - u), 0, 0)
			lArmDelta = CFrame.Angles(0.65 * (1 - u), 0, 0.34 - 0.20 * u)
			rArmDelta = CFrame.Angles(0.65 * (1 - u), 0, -0.34 + 0.20 * u)
			lLegDelta = CFrame.new(0, 0.35 * (1 - u), 0)
			rLegDelta = CFrame.new(0, 0.35 * (1 - u), 0)
		end
	elseif anim == "LivingRock_ReturnFloor" then
		local u = math.clamp(elapsed / 0.56, 0, 1)
		local eased = u * u
		bodyDelta = CFrame.identity:Lerp(floorDisguiseBody, eased)
		headDelta = CFrame.identity:Lerp(floorDisguiseHead, eased)
		lArmDelta = lArmDelta:Lerp(floorDisguiseLArm, eased)
		rArmDelta = rArmDelta:Lerp(floorDisguiseRArm, eased)
		lLegDelta = CFrame.identity:Lerp(floorDisguiseLeg, eased)
		rLegDelta = CFrame.identity:Lerp(floorDisguiseLeg, eased)
	elseif anim == "LivingRock_ReturnCeiling" then
		local u = math.clamp(elapsed / 0.56, 0, 1)
		local eased = 1 - (1 - u) ^ 2
		bodyDelta = CFrame.new(0, 1.45 * eased, 0) * CFrame.Angles(math.pi * eased, 0, 0)
		headDelta = CFrame.identity:Lerp(ceilDisguiseHead, eased)
		lArmDelta = lArmDelta:Lerp(ceilDisguiseLArm, eased)
		rArmDelta = rArmDelta:Lerp(ceilDisguiseRArm, eased)
		lLegDelta = CFrame.identity:Lerp(ceilDisguiseLeg, eased)
		rLegDelta = CFrame.identity:Lerp(ceilDisguiseLeg, eased)
	elseif anim == "LivingRock_Run" then
		-- Heavy lumbering stone colossus stride (solid torso, zero jelly sway!)
		local stride = now * 5.2 * spd + phase
		local legSw = math.sin(stride) * 0.56
		local armSw = math.sin(stride) * 0.44
		local stompBob = math.abs(math.sin(stride)) * 0.24
		local yawTw = math.sin(stride) * 0.09
		bodyDelta = CFrame.new(0, stompBob, 0) * CFrame.Angles(-0.10, yawTw, 0)
		lArmDelta = CFrame.Angles(-armSw + 0.14, 0, 0.18)
		rArmDelta = CFrame.Angles(armSw + 0.14, 0, -0.18)
		lLegDelta = CFrame.Angles(legSw, 0, 0)
		rLegDelta = CFrame.Angles(-legSw, 0, 0)
	elseif anim == "LivingRock_GolemRightSwipe" then
		-- 0..0.50s weighty Right boulder arm windup -> 0.50..0.74s crushing diagonal right-to-left slam/swipe -> 0.74..1.14s recovery
		if elapsed < 0.50 then
			local u = 1 - (1 - elapsed / 0.50) ^ 2
			bodyDelta = CFrame.new(0, -0.14 * u, 0.34 * u) * CFrame.Angles(0.12 * u, -0.82 * u, 0)
			headDelta = CFrame.Angles(0.08 * u, 0.32 * u, 0)
			rArmDelta = CFrame.Angles(1.32 * u, -0.18 * u, -0.14 - 0.74 * u)
			lArmDelta = CFrame.Angles(0.55 * u, 0, 0.14 + 0.14 * u)
		elseif elapsed < 0.74 then
			local u = (elapsed - 0.50) / 0.24
			local snap = 1 - (1 - u) ^ 3
			local yaw = -0.82 + 1.72 * snap
			bodyDelta = CFrame.new(0, -0.14 - 0.18 * snap, 0.34 - 0.98 * snap) * CFrame.Angles(0.12 - 0.36 * snap, yaw, 0)
			headDelta = CFrame.Angles(0.08 - 0.18 * snap, 0.32 - 0.62 * snap, 0)
			rArmDelta = CFrame.Angles(1.32 - 0.44 * snap, -0.18 + 0.76 * snap, -0.88 + 1.44 * snap)
			lArmDelta = CFrame.Angles(0.55 - 1.05 * snap, 0, 0.28 + 0.24 * snap)
		else
			local u = math.clamp((elapsed - 0.74) / 0.40, 0, 1)
			local d = 1 - u
			bodyDelta = CFrame.new(0, -0.32 * d, -0.64 * d) * CFrame.Angles(-0.24 * d, 0.90 * d, 0)
			headDelta = CFrame.Angles(-0.10 * d, -0.30 * d, 0)
			rArmDelta = CFrame.Angles(0.88 * d, 0.58 * d, -0.14 + 0.70 * d)
			lArmDelta = CFrame.Angles(-0.50 * d, 0, 0.14 + 0.38 * d)
		end
	elseif anim == "LivingRock_GolemLeftSwipe" then
		-- 0..0.50s weighty Left boulder arm windup -> 0.50..0.74s crushing diagonal left-to-right slam/swipe -> 0.74..1.14s recovery
		if elapsed < 0.50 then
			local u = 1 - (1 - elapsed / 0.50) ^ 2
			bodyDelta = CFrame.new(0, -0.14 * u, 0.34 * u) * CFrame.Angles(0.12 * u, 0.82 * u, 0)
			headDelta = CFrame.Angles(0.08 * u, -0.32 * u, 0)
			lArmDelta = CFrame.Angles(1.32 * u, 0.18 * u, 0.14 + 0.74 * u)
			rArmDelta = CFrame.Angles(0.55 * u, 0, -0.14 - 0.14 * u)
		elseif elapsed < 0.74 then
			local u = (elapsed - 0.50) / 0.24
			local snap = 1 - (1 - u) ^ 3
			local yaw = 0.82 - 1.72 * snap
			bodyDelta = CFrame.new(0, -0.14 - 0.18 * snap, 0.34 - 0.98 * snap) * CFrame.Angles(0.12 - 0.36 * snap, yaw, 0)
			headDelta = CFrame.Angles(0.08 - 0.18 * snap, -0.32 + 0.62 * snap, 0)
			lArmDelta = CFrame.Angles(1.32 - 0.44 * snap, 0.18 - 0.76 * snap, 0.88 - 1.44 * snap)
			rArmDelta = CFrame.Angles(0.55 - 1.05 * snap, 0, -0.28 - 0.24 * snap)
		else
			local u = math.clamp((elapsed - 0.74) / 0.40, 0, 1)
			local d = 1 - u
			bodyDelta = CFrame.new(0, -0.32 * d, -0.64 * d) * CFrame.Angles(-0.24 * d, -0.90 * d, 0)
			headDelta = CFrame.Angles(-0.10 * d, 0.30 * d, 0)
			lArmDelta = CFrame.Angles(0.88 * d, -0.58 * d, 0.14 - 0.70 * d)
			rArmDelta = CFrame.Angles(-0.50 * d, 0, -0.14 - 0.38 * d)
		end
	elseif anim == "LivingRock_GolemOverheadSmash" then
		-- 0..0.72s raise twin boulder fists high overhead -> 0.72..0.94s earth-shattering slam -> 0.94..1.54s heavy lift
		if elapsed < 0.72 then
			local u = 1 - (1 - elapsed / 0.72) ^ 2
			bodyDelta = CFrame.new(0, 0.24 * u, 0.35 * u) * CFrame.Angles(0.24 * u, 0, 0)
			headDelta = CFrame.Angles(0.18 * u, 0, 0)
			lArmDelta = CFrame.Angles(2.65 * u, 0, 0.14 + 0.16 * u)
			rArmDelta = CFrame.Angles(2.65 * u, 0, -0.14 - 0.16 * u)
		elseif elapsed < 0.94 then
			local u = (elapsed - 0.72) / 0.22
			local snap = u * u * (3 - 2 * u)
			bodyDelta = CFrame.new(0, 0.24 - 0.96 * snap, 0.35 - 0.90 * snap) * CFrame.Angles(0.24 - 0.72 * snap, 0, 0)
			headDelta = CFrame.Angles(0.18 - 0.42 * snap, 0, 0)
			lArmDelta = CFrame.Angles(2.65 - 2.12 * snap, 0, 0.30 - 0.12 * snap)
			rArmDelta = CFrame.Angles(2.65 - 2.12 * snap, 0, -0.30 + 0.12 * snap)
			lLegDelta = CFrame.new(0, 0.25 * snap, 0)
			rLegDelta = CFrame.new(0, 0.25 * snap, 0)
		else
			local u = math.clamp((elapsed - 0.94) / 0.60, 0, 1)
			local d = 1 - u
			bodyDelta = CFrame.new(0, -0.72 * d, -0.55 * d) * CFrame.Angles(-0.48 * d, 0, 0)
			headDelta = CFrame.Angles(-0.24 * d, 0, 0)
			lArmDelta = CFrame.Angles(0.53 * d, 0, 0.14 + 0.04 * d)
			rArmDelta = CFrame.Angles(0.53 * d, 0, -0.14 - 0.04 * d)
			lLegDelta = CFrame.new(0, 0.25 * d, 0)
			rLegDelta = CFrame.new(0, 0.25 * d, 0)
		end
	elseif anim == "LivingRock_HitFlinch" then
		-- Brief heavy stone parry recoil (~0.46s) when Basic Right/Left Swipe is parried
		local u = math.clamp(elapsed / 0.46, 0, 1)
		local damp = (1 - u)
		local jolt = math.sin(u * math.pi)
		bodyDelta = CFrame.new(0, -0.18 * jolt, 0.36 * damp) * CFrame.Angles(0.24 * damp, 0.14 * damp, math.sin(u * 14) * 0.06 * damp)
		headDelta = CFrame.Angles(0.20 * damp, 0, 0)
		lArmDelta = CFrame.Angles(0.55 * damp, 0, 0.38 * damp)
		rArmDelta = CFrame.Angles(0.55 * damp, 0, -0.38 * damp)
	elseif anim == "LivingRock_Stagger" then
		-- Heavy dazed stone kneel when Heavy Overhead Smash is parried or full Poise breaks!
		local wob = math.sin(now * 6.5 + phase) * 0.12
		bodyDelta = CFrame.new(0, -0.78, 0.28) * CFrame.Angles(-0.34, wob * 0.6, wob)
		headDelta = CFrame.Angles(-0.28, -wob, 0)
		lArmDelta = CFrame.Angles(-0.24, 0, 0.32)
		rArmDelta = CFrame.Angles(-0.24, 0, -0.32)
		lLegDelta = CFrame.new(0, 0.38, 0) * CFrame.Angles(-0.25, 0, 0)
		rLegDelta = CFrame.new(0, 0.38, 0) * CFrame.Angles(-0.25, 0, 0)
	else
		-- LivingRock_Idle: slow heavy monolithic breathing
		local breath = math.sin(now * 1.9 + phase) * 0.12
		bodyDelta = CFrame.new(0, breath, 0) * CFrame.Angles(-0.07, 0, 0)
		lArmDelta = CFrame.Angles(0.08 + breath * 0.3, 0, 0.16)
		rArmDelta = CFrame.Angles(0.08 + breath * 0.3, 0, -0.16)
	end

	-- Tiny rigid stone tremor on hit (never interrupts attacks or disguises!)
	if now < rig.flinchUntil
		and anim ~= "LivingRock_DisguisedFloor"
		and anim ~= "LivingRock_DisguisedCeiling"
		and anim ~= "LivingRock_GolemRightSwipe"
		and anim ~= "LivingRock_GolemLeftSwipe"
		and anim ~= "LivingRock_GolemOverheadSmash"
	then
		local f = math.clamp((rig.flinchUntil - now) / 0.16, 0, 1)
		bodyDelta = bodyDelta * CFrame.Angles(0.08 * f, 0, math.sin(f * 18) * 0.05)
	end

	rig.bodyMotor.C0 = rig.bodyOrigC0 * bodyDelta
	if rig.headMotor and rig.headOrigC0 then
		rig.headMotor.C0 = rig.headOrigC0 * headDelta
	end
	if rig.leftArmMotor and rig.leftArmOrigC0 then
		rig.leftArmMotor.C0 = rig.leftArmOrigC0 * lArmDelta
	end
	if rig.rightArmMotor and rig.rightArmOrigC0 then
		rig.rightArmMotor.C0 = rig.rightArmOrigC0 * rArmDelta
	end
	if rig.leftLegMotor and rig.leftLegOrigC0 then
		rig.leftLegMotor.C0 = rig.leftLegOrigC0 * lLegDelta
	end
	if rig.rightLegMotor and rig.rightLegOrigC0 then
		rig.rightLegMotor.C0 = rig.rightLegOrigC0 * rLegDelta
	end
end

local function applyEnemyAnim(st: TrackedEnemy)
	local m = st.model
	local animName = (m:GetAttribute("EnemyAnim") :: string?) or ""
	if st.mossRig then
		local speed = (m:GetAttribute("EnemyAnimSpeed") :: number?) or 1
		local t0 = (m:GetAttribute("EnemyAnimT") :: number?) or workspace:GetServerTimeNow()
		local offset = math.max(0, workspace:GetServerTimeNow() - t0)
		local fallbackAnim = if st.archetype == "Pebble" then "Pebble_Idle" else "Mossbud_Idle"
		st.mossRig.animName = if animName ~= "" then animName else fallbackAnim
		st.mossRig.animSpeed = speed
		st.mossRig.animStartedAt = os.clock() - offset
		if animName == "Mossbud_HitFlinch" or animName == "Pebble_HitFlinch" then
			st.mossRig.flinchUntil = os.clock() + 0.24
		end
		stepMossbudPose(st, os.clock())
		return
	end
	if st.golemRig then
		local speed = (m:GetAttribute("EnemyAnimSpeed") :: number?) or 1
		local t0 = (m:GetAttribute("EnemyAnimT") :: number?) or workspace:GetServerTimeNow()
		local offset = math.max(0, workspace:GetServerTimeNow() - t0)
		st.golemRig.animName = if animName ~= "" then animName else "LivingRock_Idle"
		st.golemRig.animSpeed = speed
		st.golemRig.animStartedAt = os.clock() - offset
		stepGolemPose(st, os.clock())
		return
	end
	if animName == "" then
		if st.activeTrack then
			st.activeTrack:Stop(0.15)
			st.activeTrack = nil
		end
		return
	end

	local tr = st.tracks[animName]
	if not tr then
		return
	end
	local speed = (m:GetAttribute("EnemyAnimSpeed") :: number?) or 1
	local loop = m:GetAttribute("EnemyAnimLoop") == true
	local t0 = (m:GetAttribute("EnemyAnimT") :: number?) or workspace:GetServerTimeNow()
	local offset = math.max(0, workspace:GetServerTimeNow() - t0)

	if not loop and tr.Length > 0 and offset > tr.Length / math.max(speed, 0.05) then
		return
	end

	if st.activeTrack and st.activeTrack ~= tr then
		st.activeTrack:Stop(0.10)
	elseif not loop and tr.IsPlaying then
		tr:Stop(0)
	end
	tr.Looped = loop
	tr:Play(if loop then 0.16 else 0.06, 1, speed)
	if offset > 0.05 and tr.Length > 0 then
		if loop then
			tr.TimePosition = (offset * speed) % tr.Length
		else
			tr.TimePosition = math.min(offset * speed, math.max(0, tr.Length - 0.05))
		end
	end
	st.activeTrack = tr
	local headInst = m:FindFirstChild("Head")
	local filthTrail = if headInst then headInst:FindFirstChild("FilthHeadTrail") else nil
	if filthTrail and filthTrail:IsA("Trail") then
		filthTrail.Enabled = (animName == "Filth_PounceLeap")
	end

	if animName == "Thief_Backstep" then
		local dirAttr = m:GetAttribute("EnemyBackstepDir")
		local dashDir = if typeof(dirAttr) == "Vector3" and dirAttr.Magnitude > 0.1 then dirAttr.Unit else st.root.CFrame.LookVector
		PilgrammedVFX.PlayRollDash(m, st.root, dashDir, false)
		SfxController.Play("DashWhoosh", st.root, { isLocal = false, pitchMult = 1.04 })
	elseif animName == "Filth_PounceLeap" then
		local pounceDir = st.root.CFrame.LookVector
		PilgrammedVFX.PlayRollDash(m, st.root, pounceDir, false)
		SfxController.Play("DashWhoosh", st.root, { isLocal = false, pitchMult = 1.24 })
	end
end

local function trackEnemy(model: Instance)
	if not model:IsA("Model") or trackedEnemies[model] or model:GetAttribute("IsBoss") == true then
		return
	end
	local hum = model:WaitForChild("Humanoid", 5)
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local head = model:WaitForChild("Head", 5)
	if not (hum and hum:IsA("Humanoid") and root and root:IsA("BasePart") and head and head:IsA("BasePart")) then
		return
	end

	local archetype = (model:GetAttribute("EnemyArchetype") :: string?) or "Thief"
	local tracks: { [string]: any } = {}
	local mossRig: MossRigState? = nil
	local golemRig: GolemRigState? = nil
	if archetype == "Mossbud" or archetype == "Pebble" then
		local bodyMotorInst = root:FindFirstChild("Body")
		local bodyPart = model:FindFirstChild("Body")
		local leftLegInst = if bodyPart then bodyPart:FindFirstChild("LeftLeg") else nil
		local rightLegInst = if bodyPart then bodyPart:FindFirstChild("RightLeg") else nil
		if bodyMotorInst and bodyMotorInst:IsA("Motor6D") then
			local leftM = if leftLegInst and leftLegInst:IsA("Motor6D") then leftLegInst else nil
			local rightM = if rightLegInst and rightLegInst:IsA("Motor6D") then rightLegInst else nil
			mossRig = {
				bodyMotor = bodyMotorInst,
				bodyOrigC0 = bodyMotorInst.C0,
				leftLegMotor = leftM,
				leftLegOrigC0 = if leftM then leftM.C0 else nil,
				rightLegMotor = rightM,
				rightLegOrigC0 = if rightM then rightM.C0 else nil,
				nameplate = nil,
				animName = (model:GetAttribute("EnemyAnim") :: string?)
					or (if archetype == "Pebble" then "Pebble_Idle" else "Mossbud_Burrowed"),
				animSpeed = 1,
				animStartedAt = os.clock(),
				flinchUntil = 0,
				phaseOffset = math.random() * math.pi * 2,
			}
		end
	elseif archetype == "LivingRock" then
		local bodyMotorInst = root:FindFirstChild("BodyMotor")
		local torsoPart = model:FindFirstChild("Torso")
		local function getMotor(parent: Instance?, name: string): Motor6D?
			local inst = if parent then parent:FindFirstChild(name) else nil
			return if inst and inst:IsA("Motor6D") then inst else nil
		end
		if bodyMotorInst and bodyMotorInst:IsA("Motor6D") then
			local headM = getMotor(torsoPart, "HeadMotor")
			local lArmM = getMotor(torsoPart, "LeftArmMotor")
			local rArmM = getMotor(torsoPart, "RightArmMotor")
			local lLegM = getMotor(torsoPart, "LeftLegMotor")
			local rLegM = getMotor(torsoPart, "RightLegMotor")
			golemRig = {
				bodyMotor = bodyMotorInst,
				bodyOrigC0 = bodyMotorInst.C0,
				headMotor = headM,
				headOrigC0 = if headM then headM.C0 else nil,
				leftArmMotor = lArmM,
				leftArmOrigC0 = if lArmM then lArmM.C0 else nil,
				rightArmMotor = rArmM,
				rightArmOrigC0 = if rArmM then rArmM.C0 else nil,
				leftLegMotor = lLegM,
				leftLegOrigC0 = if lLegM then lLegM.C0 else nil,
				rightLegMotor = rLegM,
				rightLegOrigC0 = if rLegM then rLegM.C0 else nil,
				nameplate = nil,
				animName = (model:GetAttribute("EnemyAnim") :: string?) or "LivingRock_DisguisedFloor",
				animSpeed = 1,
				animStartedAt = os.clock(),
				flinchUntil = 0,
				phaseOffset = math.random() * math.pi * 2,
			}
		end
	elseif archetype == "Ston" or archetype == "Filth" then
		-- ULTRAKILL Filth-style armless hunched minion (both Boss Stons and Player floor-material summons!)
		local filthIdle = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_Idle"))
		local filthRun = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_Run"))
		local filthWindup = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_PounceWindup"))
		local filthLeap = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_PounceLeap"))
		local filthRecover = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_PounceRecover"))
		local filthStagger = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_Stagger"))
		local filthFlinch = KeyframePlayer.Load(model, R6EnemyClips.Get("Filth_HitFlinch"))
		tracks = {
			Filth_Idle = filthIdle,
			Filth_Run = filthRun,
			Filth_PounceWindup = filthWindup,
			Filth_PounceLeap = filthLeap,
			Filth_PounceRecover = filthRecover,
			Filth_Stagger = filthStagger,
			Filth_HitFlinch = filthFlinch,
			-- Safe legacy aliases
			Ston_Idle = filthIdle,
			Ston_Run = filthRun,
			Ston_Stagger = filthStagger,
			Ston_HitFlinch = filthFlinch,
		}
	else
		local weapon = model:GetAttribute("WeaponId") :: string?
		tracks = {
			Thief_Idle = KeyframePlayer.Load(model, swordMotion(R6EnemyClips.Get("Thief_Idle"), weapon)),
			Thief_Run = KeyframePlayer.Load(model, swordMotion(R6EnemyClips.Get("Thief_Run"), weapon)),
			Thief_Backstep = KeyframePlayer.Load(model, swordMotion(R6Clips.Get("Roll"), weapon)),
			Thief_Combo1 = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo1")),
			Thief_Combo2 = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo2")),
			Thief_Combo3 = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Combo3")),
			Thief_SpinSlash = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_SpinSlash")),
			Thief_Stagger = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Stagger")),
			Thief_HitFlinch = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_HitFlinch")),
		}
	end

	-- Drive Thief Old Sword Trail ribbon cleanly from TrailOn/TrailOff KeyframeMarkers
	local function setEnemyTrail(enabled: boolean)
		local blade = model:FindFirstChild("SwordBlade")
		local tr = if blade then blade:FindFirstChild("SwordTrail") else nil
		if tr and tr:IsA("Trail") then
			tr.Enabled = enabled
		end
	end
	if archetype ~= "Mossbud" and archetype ~= "Pebble" and archetype ~= "LivingRock" and archetype ~= "Ston" then
		local activeTrailOwner: any? = nil
		for _, swingTr in { tracks.Thief_Combo1, tracks.Thief_Combo2, tracks.Thief_Combo3, tracks.Thief_SpinSlash } do
			swingTr:GetMarkerReachedSignal("TrailOn"):Connect(function()
				activeTrailOwner = swingTr
				setEnemyTrail(true)
			end)
			swingTr:GetMarkerReachedSignal("TrailOff"):Connect(function()
				if activeTrailOwner == swingTr then
					activeTrailOwner = nil
					setEnemyTrail(false)
				end
			end)
			swingTr.Stopped:Connect(function()
				if activeTrailOwner == swingTr then
					activeTrailOwner = nil
					setEnemyTrail(false)
				end
			end)
		end
	end

	local st: TrackedEnemy = {
		model = model,
		humanoid = hum,
		root = root,
		archetype = archetype,
		tracks = tracks,
		activeTrack = nil,
		mossRig = mossRig,
		golemRig = golemRig,
		activeTelegraphCancel = nil,
		conns = {},
	}
	trackedEnemies[model] = st
	if mossRig then
		mossbudAgents[model] = st
	elseif golemRig then
		golemAgents[model] = st
	end

	local nameplate = attachNameplate(model, head, hum)
	if mossRig then
		mossRig.nameplate = nameplate
	elseif golemRig then
		golemRig.nameplate = nameplate
	end

	-- React to AnimT changes (written last by server per Enemy Animation State Protocol)
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyAnimT"):Connect(function()
		applyEnemyAnim(st)
	end))

	-- Aggro "!" alert indicator, Burrowed camouflage nameplate toggle, & telegraph cancellation on Stagger/Hitstun/Dead
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyState"):Connect(function()
		local stateName = model:GetAttribute("EnemyState")
		if st.mossRig and st.mossRig.nameplate and st.mossRig.nameplate.Parent then
			st.mossRig.nameplate.Enabled = (hum.Health > 0) and (stateName ~= "Burrowed")
		elseif st.golemRig and st.golemRig.nameplate and st.golemRig.nameplate.Parent then
			st.golemRig.nameplate.Enabled = (hum.Health > 0) and (stateName ~= "Burrowed")
		end
		if stateName == "Alert" or stateName == "Emerging" then
			spawnPopup(head, "!", Color3.fromRGB(255, 224, 72), 26, 1.8, 0.55)
		elseif stateName == "Staggered" or stateName == "Hitstun" or stateName == "ParryRecoil" or stateName == "Dead" then
			local fTrail = head:FindFirstChild("FilthHeadTrail")
			if fTrail and fTrail:IsA("Trail") then
				fTrail.Enabled = false
			end
			if st.activeTelegraphCancel then
				st.activeTelegraphCancel()
				st.activeTelegraphCancel = nil
			end
			if stateName == "Dead" and st.activeTrack then
				st.activeTrack:Stop(0.1)
				st.activeTrack = nil
			end
		end
	end))

	-- Non-interrupting hit flinch overlay (skipped while Staggered or Dead per reaction ladder)
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyFlinchT"):Connect(function()
		local stName = model:GetAttribute("EnemyState")
		if stName == "Staggered" or stName == "Dead" or hum.Health <= 0 then
			return
		end
		if st.mossRig then
			st.mossRig.flinchUntil = os.clock() + 0.22
			return
		elseif st.golemRig then
			st.golemRig.flinchUntil = os.clock() + 0.16
			return
		end
		local flinch = st.tracks.Thief_HitFlinch or st.tracks.Ston_HitFlinch
		if flinch then
			flinch.Looped = false
			flinch:Stop(0)
			flinch:Play(0.05, 1, 1)
		end
	end))

	-- Enemy attack telegraph VFX: Sword glints + SpinSlash wind gust + Mossbud/Pebble SpinRoll + Living Rock Heavy Slams!
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyTelegraphT"):Connect(function()
		if st.activeTelegraphCancel then
			st.activeTelegraphCancel()
			st.activeTelegraphCancel = nil
		end
		local atkId = model:GetAttribute("EnemyTelegraph")
		if atkId == "" or atkId == nil then
			return
		end
		local isUnparryable = (model:GetAttribute("EnemyTelegraphUnparryable") == true)
		local isHeavyAttr = (model:GetAttribute("EnemyTelegraphHeavy") == true)
		local windupDurAttr = model:GetAttribute("EnemyTelegraphWindup")
		local windupDur = if typeof(windupDurAttr) == "number" and windupDurAttr > 0.15 then windupDurAttr else 0.72

		-- Reusable Unparryable Telegraph (works for Living Rock Ground Slam & ANY future enemy/boss attack!):
		--   Crisp 4-pt Red Eye Flare at head/eye area + brief Red Body Highlight + Unparryable SFX (ZERO ground rings!)
		if isUnparryable then
			PilgrammedVFX.PlayUnparryableEyeFlare(model, windupDur)
			SfxController.Play("UnparryableTelegraph", head)
			return
		end

		if atkId == "MossSpinRoll" then
			local body = model:FindFirstChild("Body")
			if body and body:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(body, true, false)
			end
			PilgrammedVFX.PlayHeavyBodyHighlight(model, windupDur, false)
			local windDur = if archetype == "Pebble" then 0.44 else 0.48
			st.activeTelegraphCancel = PilgrammedVFX.PlayMossRollDust(model, root, windDur, true)
			return
		elseif atkId == "GolemRightSwipe" then
			local rightArm = model:FindFirstChild("RightArm")
			if rightArm and rightArm:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(rightArm, false)
			end
			return
		elseif atkId == "GolemLeftSwipe" then
			local leftArm = model:FindFirstChild("LeftArm")
			if leftArm and leftArm:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(leftArm, false)
			end
			return
		elseif atkId == "GolemOverheadSmash" then
			-- Fallback only if ever switched back to parryable Heavy (still zero ground ring!)
			PilgrammedVFX.PlayBladeGlint(head, true, false)
			PilgrammedVFX.PlayHeavyBodyHighlight(model, windupDur, false)
			return
		elseif atkId == "Backstep" or atkId == "ApproachDash" then
			-- Brief readable crouch/dust telegraph cue before the Thief/Brute launches into the evasive or approach roll
			PilgrammedVFX.PlayDodgeFlash(model, root, false)
			return
		elseif atkId == "MossHeadbutt" then
			local body = model:FindFirstChild("Body")
			if body and body:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(body, false)
			end
			return
		end
		local blade = model:FindFirstChild("SwordBlade") or model:FindFirstChild("DaggerBlade")
		local isHeavySpin = (atkId == "SpinSlash") or isHeavyAttr
		if blade and blade:IsA("BasePart") then
			PilgrammedVFX.PlayBladeGlint(blade, isHeavySpin, false)
		elseif isHeavySpin then
			PilgrammedVFX.PlayBladeGlint(head, true, false)
		end
		if isHeavySpin then
			PilgrammedVFX.PlayHeavyChargeRing(root, false, false)
			local startT = model:GetAttribute("EnemyTelegraphT")
			local spd = (model:GetAttribute("EnemyAnimSpeed") :: number?) or 1
			task.delay(0.55 / math.max(0.5, spd), function()
				if model.Parent and root.Parent and hum.Health > 0
					and model:GetAttribute("EnemyState") == "Attack"
					and model:GetAttribute("EnemyTelegraphT") == startT
				then
					PilgrammedVFX.PlaySpinWindGust(root, 0.62 / math.max(0.5, spd), false)
				end
			end)
		end
	end))

	table.insert(st.conns, hum.Died:Connect(function()
		SfxController.Play("EnemyDeath", root)
		-- Immediately stop all KeyframePlayer tracks & weapon/head trails so ragdoll BallSocketConstraints fall freely
		if st.activeTrack then
			st.activeTrack:Stop(0)
			st.activeTrack = nil
		end
		for _, tr in st.tracks do
			pcall(function()
				tr:Stop(0)
			end)
		end
		setEnemyTrail(false)
		local fTrail = head:FindFirstChild("FilthHeadTrail")
		if fTrail and fTrail:IsA("Trail") then
			fTrail.Enabled = false
		end
		if st.activeTelegraphCancel then
			st.activeTelegraphCancel()
			st.activeTelegraphCancel = nil
		end
		if nameplate and nameplate.Parent then
			nameplate.Enabled = false
		end
	end))

	table.insert(st.conns, model.Destroying:Connect(function()
		cleanupEnemy(model)
	end))

	-- Initial sync (supports late joiners & already-spawned enemies)
	applyEnemyAnim(st)
end

local started = false

function EnemyClient.Start()
	if started then
		return
	end
	started = true
	R6EnemyClips.PreloadAll()
	R6Clips.Get("HeavyHit")
	R6Clips.Get("Roll")

	local combatFeedback = Net.WaitForCombatFeedbackEvent()
	combatFeedback.OnClientEvent:Connect(function(
		kind: unknown,
		targetModel: unknown,
		sourceModel: unknown,
		amount: unknown,
		kbDir: unknown,
		kbPower: unknown,
		isHeavy: unknown,
		critKind: unknown
	)
		if typeof(kind) ~= "string" then
			return
		end
		-- Handle DeathPoof directly (does not require HumanoidRootPart to still exist on the fading model!)
		if kind == "DeathPoof" then
			local poofPos: Vector3? = if typeof(sourceModel) == "Vector3" then sourceModel else nil
			if not poofPos and typeof(targetModel) == "Instance" and targetModel:IsA("Model") then
				local core = targetModel:FindFirstChild("Torso")
					or targetModel:FindFirstChild("Body")
					or targetModel:FindFirstChild("HumanoidRootPart")
				if core and core:IsA("BasePart") then
					poofPos = core.Position
				end
			end
			if poofPos then
				local scale = if typeof(amount) == "number" then math.clamp(amount / 100, 0.55, 2.2) else 1.0
				local isLocalDeath = (targetModel == LocalPlayer.Character)
				PilgrammedVFX.PlayDeathSmokePoof(poofPos, scale)
				SfxController.Play("DeathPoof", poofPos, { isLocal = isLocalDeath })
			end
			return
		end

		if typeof(targetModel) ~= "Instance" or not targetModel:IsA("Model") then
			return
		end
		local hrpInst = targetModel:FindFirstChild("HumanoidRootPart")
		local root = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
		if not root then
			return
		end
		local isLocal = (targetModel == LocalPlayer.Character)
		local heavy = (isHeavy == true)

		if kind == "PlayerRagdoll" then
			if isLocal then
				local hum = targetModel:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.PlatformStand = true
					hum.AutoRotate = false
					pcall(function()
						hum:ChangeState(Enum.HumanoidStateType.Physics)
					end)
				end
				local torso = targetModel:FindFirstChild("Torso")
				local bodyPart: BasePart = if torso and torso:IsA("BasePart") then torso else root
				local pushDir = if typeof(sourceModel) == "Vector3" and sourceModel.Magnitude > 1e-4
					then Vector3.new(sourceModel.X, 0, sourceModel.Z).Unit
					else -bodyPart.CFrame.LookVector
				local pushSpd = if typeof(amount) == "number" then math.clamp(amount / 10, 8, 30) else 14
				local upLift = if kbDir == true then 6.5 else 4.2
				bodyPart.AssemblyLinearVelocity = pushDir * pushSpd + Vector3.new(0, upLift, 0)
				bodyPart.AssemblyAngularVelocity = Vector3.new(
					(math.random() - 0.5) * 4.8,
					(math.random() - 0.5) * 2.6,
					(math.random() - 0.5) * 4.8
				)
			end
			return
		end

		if kind == "Dodge" then
			PilgrammedVFX.PlayDodgeFlash(targetModel, root, isLocal)
			SfxController.Play("DashWhoosh", root, { isLocal = isLocal, pitchMult = 1.18, volumeMult = 0.85 })
			spawnPopup(root, "DODGE!", Color3.fromRGB(160, 244, 255), 22, 2.6, 0.72)
		elseif kind == "LowMana" then
			if isLocal then
				spawnPopup(root, "LOW MANA", Color3.fromRGB(108, 198, 255), 17, 1.8, 0.55)
			end
		elseif kind == "Parry" then
			CombatClient.PlayParrySuccess(targetModel)
			PilgrammedVFX.PlayParryFlash(root, isLocal)
			SfxController.Play("ParryClang", root, { isLocal = isLocal })
			if isLocal then
				triggerHeavyCameraShake(0.45, 0.16)
			end
		elseif kind == "AmbushAlert" then
			-- Crisp Pilgrammed ink/serif '!' BillboardGui pop above the ambushed player's head + custom alert SFX!
			PilgrammedVFX.PlayAmbushExclamation(targetModel, 0.90)
			SfxController.Play("AmbushAlert", if isLocal then nil else root, { isLocal = isLocal })
		elseif kind == "MossPopOut" then
			PilgrammedVFX.PlayMossBurrowBurst(root.Position, true)
			SfxController.Play("MossPopOut", root)
		elseif kind == "MossBurrow" then
			PilgrammedVFX.PlayMossBurrowBurst(root.Position, false)
			SfxController.Play("MossBurrow", root)
		elseif kind == "MossRollStart" then
			local dur = if typeof(amount) == "number" then math.max(0.3, amount / 10) else 0.92
			PilgrammedVFX.PlayMossRollDust(targetModel, root, dur, false)
			SfxController.Play("MossSpinRoll", root)
		elseif kind == "RockAmbushWarn" then
			local warnPos = if typeof(sourceModel) == "Vector3" then sourceModel else root.Position
			local isCeil = (amount == 1)
			PilgrammedVFX.PlayRockAmbushWarn(warnPos, isCeil)
			SfxController.Play("LivingRockCrack", root)
		elseif kind == "RockAmbushSlam" then
			local slamPos = if typeof(sourceModel) == "Vector3" then sourceModel else root.Position
			PilgrammedVFX.PlayRockSlamImpact(slamPos, 10.0)
			SfxController.Play("LivingRockSlam", root)
			local myChar = LocalPlayer.Character
			local myHrp = if myChar then myChar:FindFirstChild("HumanoidRootPart") else nil
			if myHrp and myHrp:IsA("BasePart") and (myHrp.Position - slamPos).Magnitude <= 36 then
				triggerHeavyCameraShake(0.36, 0.20)
			end
		elseif kind == "GolemSwipe" then
			local hitPos = if typeof(sourceModel) == "Vector3" then sourceModel else root.Position
			PilgrammedVFX.PlayRockSlamImpact(hitPos, 5.8)
			SfxController.Play("LivingRockStep", root, { pitchMult = 0.85, volumeMult = 1.25 })
			local myChar = LocalPlayer.Character
			local myHrp = if myChar then myChar:FindFirstChild("HumanoidRootPart") else nil
			if myHrp and myHrp:IsA("BasePart") and (myHrp.Position - hitPos).Magnitude <= 26 then
				triggerHeavyCameraShake(0.22, 0.14)
			end
		elseif kind == "GolemSlam" then
			local slamPos = if typeof(sourceModel) == "Vector3" then sourceModel else root.Position
			local rad = if typeof(amount) == "number" then math.max(6, amount / 10) else 11.0
			PilgrammedVFX.PlayRockSlamImpact(slamPos, rad)
			SfxController.Play("LivingRockSlam", root)
			local myChar = LocalPlayer.Character
			local myHrp = if myChar then myChar:FindFirstChild("HumanoidRootPart") else nil
			if myHrp and myHrp:IsA("BasePart") and (myHrp.Position - slamPos).Magnitude <= 38 then
				triggerHeavyCameraShake(0.42, 0.22)
			end
		elseif kind == "SlimeSlam" then
			local rad = if typeof(amount) == "number" then math.max(5, amount / 10) else 10.5
			PilgrammedVFX.PlaySlimeSlamImpact(root.Position, rad)
			SfxController.Play("SlimeSlam", root)
			local myChar = LocalPlayer.Character
			local myHrp = if myChar then myChar:FindFirstChild("HumanoidRootPart") else nil
			if myHrp and myHrp:IsA("BasePart") and (myHrp.Position - root.Position).Magnitude <= 26 then
				triggerHeavyCameraShake(0.32, 0.16)
			end
		elseif kind == "FilthBite" then
			local bitePos = if typeof(sourceModel) == "Vector3" then sourceModel else root.Position
			PilgrammedVFX.PlayFilthBite2D(targetModel, bitePos)
			SfxController.Play("FilthBite", root, { isLocal = isLocal })
		elseif kind == "ParryRecoil" then
			-- Brief Basic Attack parry recoil (no spinning stars / no full STAGGERED banner!)
			PilgrammedVFX.PlayBlockSparks(root.Position + Vector3.new(0, 0.5, 0), false)
		elseif kind == "Stagger" then
			local headInst = targetModel:FindFirstChild("Head")
			local dur = if typeof(amount) == "number" then math.max(0.8, amount / 10) else 2.2
			SfxController.Play("EnemyStagger", root, { isLocal = (sourceModel == LocalPlayer.Character) })
			if headInst and headInst:IsA("BasePart") then
				PilgrammedVFX.PlayStaggerStars(headInst, dur)
				spawnPopup(headInst, "STAGGERED!", Color3.fromRGB(255, 214, 72), 21, 2.5, 0.95)
			else
				spawnPopup(root, "STAGGERED!", Color3.fromRGB(255, 214, 72), 21, 2.5, 0.95)
			end
		elseif kind == "Airborne" then
			local headInst = targetModel:FindFirstChild("Head")
			local dur = if typeof(amount) == "number" then math.max(0.7, amount / 10) else 1.1
			local badgeAdornee: BasePart = if headInst and headInst:IsA("BasePart") then headInst else root
			PilgrammedVFX.PlayDoubleJump(targetModel, root, isLocal)
			showAirborneBadge(targetModel, badgeAdornee, dur)
			if isLocal and typeof(kbPower) == "number" and kbPower > 0 then
				local flat = if typeof(kbDir) == "Vector3" then Vector3.new(kbDir.X, 0, kbDir.Z) else Vector3.zero
				local horiz = if flat.Magnitude > 1e-4 then flat.Unit * 16 else Vector3.zero
				root.AssemblyLinearVelocity = horiz + Vector3.new(0, kbPower, 0)
			end
		elseif kind == "Block" then
			local dmg = if typeof(amount) == "number" then math.floor(amount + 0.5) else 0
			PilgrammedVFX.PlayBlockSparks(root.Position + Vector3.new(0, 0.4, 0), false)
			SfxController.Play("BlockClank", root, { isLocal = isLocal or (sourceModel == LocalPlayer.Character) })
			spawnPopup(root, "BLOCKED -" .. tostring(dmg), Color3.fromRGB(166, 216, 255), 18, 2.0, 0.65)
			if isLocal and typeof(kbDir) == "Vector3" and typeof(kbPower) == "number" and kbPower > 0 then
				local flat = Vector3.new(kbDir.X, 0, kbDir.Z)
				if flat.Magnitude > 1e-4 then
					root.AssemblyLinearVelocity = flat.Unit * kbPower
				end
			end
		elseif kind == "GuardBreak" then
			local dmg = if typeof(amount) == "number" then math.floor(amount + 0.5) else 0
			CombatClient.OnGuardBroken(targetModel)
			PilgrammedVFX.PlayBlockSparks(root.Position + Vector3.new(0, 0.4, 0), true)
			SfxController.Play("GuardBreak", root, { isLocal = isLocal or (sourceModel == LocalPlayer.Character) })
			spawnPopup(root, "GUARD BREAK! -" .. tostring(dmg), Color3.fromRGB(255, 138, 56), 22, 2.8, 0.85)
			playPlayerHeavyHitAnim(targetModel)
			if isLocal then
				triggerHeavyCameraShake(0.68, 0.28)
				if typeof(kbDir) == "Vector3" and typeof(kbPower) == "number" and kbPower > 0 then
					local flat = Vector3.new(kbDir.X, 0, kbDir.Z)
					if flat.Magnitude > 1e-4 then
						root.AssemblyLinearVelocity = flat.Unit * kbPower + Vector3.new(0, 10, 0)
					end
				end
			end
		elseif kind == "Hit" then
			local dmg = if typeof(amount) == "number" then math.floor(amount + 0.5) else 0
			PilgrammedVFX.PlayHitSparks(root.Position, isLocal or heavy)
			local dealtByLocal = (sourceModel == LocalPlayer.Character) and (not isLocal)
			if isLocal then
				SfxController.Play("PlayerHurt", nil, { isLocal = true, volumeMult = if heavy then 1.18 else 1.0 })
			elseif dealtByLocal then
				local wasPredicted = SfxController.ConsumePredictedHit(targetModel)
				if critKind == "Crit" or critKind == "SuperCrit" then
					SfxController.Play("HitCrit", nil, {
						isLocal = true,
						pitchMult = if critKind == "SuperCrit" then 1.08 else 1.0,
					})
				elseif not wasPredicted then
					SfxController.Play("HitNormal", nil, {
						isLocal = true,
						volumeMult = if heavy then 1.15 else 1.0,
						pitchMult = if heavy then 0.92 else 1.0,
					})
				end
			else
				SfxController.Play("HitNormal", root)
			end
			if dealtByLocal and dmg > 0 then
				PilgrammedStatusHud.RecordDamage(dmg)
			end
			local showDmgNums = LocalPlayer:GetAttribute("SettingDamageNumbers") ~= false
			if dmg > 0 and showDmgNums then
				if isLocal then
					-- Incoming hit on local player: crimson "-DMG"
					spawnPopup(
						root,
						"-" .. tostring(dmg),
						if heavy then Color3.fromRGB(255, 118, 68) else Color3.fromRGB(255, 68, 68),
						if heavy then 25 else 21,
						if heavy then 2.8 else 2.2,
						if heavy then 0.78 else 0.65
					)
				else
					-- Authentic Pilgrammed bold orange / yellow crit / pink super-crit numbers (video 00:29!)
					local popupText = tostring(dmg)
					local popupCol = Color3.fromRGB(255, 164, 66)
					local popupSize = if heavy then 30 else 27
					if critKind == "SuperCrit" then
						popupText = tostring(dmg) .. "!!"
						popupCol = Color3.fromRGB(255, 102, 204)
						popupSize = 36
					elseif critKind == "Crit" then
						popupText = tostring(dmg) .. "!"
						popupCol = Color3.fromRGB(255, 226, 56)
						popupSize = 32
					end
					spawnPopup(
						root,
						popupText,
						popupCol,
						popupSize,
						if heavy or critKind == "SuperCrit" then 3.2 else 2.5,
						0.82
					)
				end
			end
			if heavy then
				playPlayerHeavyHitAnim(targetModel, false)
				if isLocal then
					triggerHeavyCameraShake(0.62, 0.24)
				end
			elseif Players:GetPlayerFromCharacter(targetModel) ~= nil then
				playPlayerHeavyHitAnim(targetModel, true)
				if isLocal then
					triggerHeavyCameraShake(0.22, 0.12)
				end
			end
			if isLocal and typeof(kbDir) == "Vector3" and typeof(kbPower) == "number" and kbPower > 0 then
				local flat = Vector3.new(kbDir.X, 0, kbDir.Z)
				if flat.Magnitude > 1e-4 then
					local liftY = if heavy then 10 elseif kbPower >= 14 then 6 else 0
					root.AssemblyLinearVelocity = flat.Unit * kbPower + Vector3.new(0, liftY, 0)
				end
			end
		end
	end)

	RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else nil
		local now = os.clock()
		for model, st in mossbudAgents do
			if not model.Parent or not st.root.Parent or st.humanoid.Health <= 0 or model:GetAttribute("IsRagdolled") == true then
				continue
			end
			if not camPos or (st.root.Position - camPos).Magnitude <= 165 then
				stepMossbudPose(st, now)
			end
		end
		for model, st in golemAgents do
			if not model.Parent or not st.root.Parent or st.humanoid.Health <= 0 or model:GetAttribute("IsRagdolled") == true then
				continue
			end
			if not camPos or (st.root.Position - camPos).Magnitude <= 175 then
				stepGolemPose(st, now)
			end
		end
	end)

	task.spawn(function()
		local folder = workspace:WaitForChild(EnemyConfig.FolderName, 15)
		if not folder then
			return
		end
		folder.ChildAdded:Connect(trackEnemy)
		for _, child in folder:GetChildren() do
			task.spawn(trackEnemy, child)
		end
	end)

	-- Track player-summoned Iron Arm minions (Ston / Turf / Frost / etc.) for smooth bare-fist R6 animations & friendly nameplate!
	task.spawn(function()
		local function bindMinions(folder: Instance)
			folder.ChildAdded:Connect(trackEnemy)
			for _, child in folder:GetChildren() do
				task.spawn(trackEnemy, child)
			end
		end
		local existing = workspace:FindFirstChild("PlayerMinions")
		if existing then
			bindMinions(existing)
		else
			workspace.ChildAdded:Connect(function(ch: Instance)
				if ch.Name == "PlayerMinions" and ch:IsA("Folder") then
					bindMinions(ch)
				end
			end)
		end
	end)

	-- Track Straw Training Dummies in Havenbrook Village so they show Pilgrammed Test Dummy nameplates!
	local function trackDummy(model: Instance)
		if not model:IsA("Model") then
			return
		end
		local hum = model:WaitForChild("Humanoid", 5)
		local head = model:WaitForChild("Head", 5)
		if hum and hum:IsA("Humanoid") and head and head:IsA("BasePart") then
			attachNameplate(model, head, hum)
		end
	end
	task.spawn(function()
		local dFolder = workspace:WaitForChild("TrainingDummies", 15)
		if not dFolder then
			return
		end
		dFolder.ChildAdded:Connect(trackDummy)
		for _, child in dFolder:GetChildren() do
			task.spawn(trackDummy, child)
		end
	end)
end

return EnemyClient
