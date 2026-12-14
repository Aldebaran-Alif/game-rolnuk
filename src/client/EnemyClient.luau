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

local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local PilgrammedStatusHud = require(script.Parent:WaitForChild("PilgrammedStatusHud"))
local PilgrammedVFX = require(script.Parent:WaitForChild("PilgrammedVFX"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

local LocalPlayer = Players.LocalPlayer

-- Classic Pilgrammed literary RPG serif typography for combat numbers and enemy nameplates
local PILGRAMMED_FONT = InkTheme.FONT_BOLD

type TrackedEnemy = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	archetype: string,
	tracks: { [string]: any },
	activeTrack: any?,
	activeTelegraphCancel: (() -> ())?,
	conns: { RBXScriptConnection },
}

local EnemyClient = {}
local trackedEnemies: { [Model]: TrackedEnemy } = {}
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
local function attachNameplate(model: Model, head: BasePart, hum: Humanoid)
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

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(224, 52, 52)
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
		bb.Enabled = hum.Health > 0
	end
	refresh()
	hum.HealthChanged:Connect(refresh)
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
	trackedEnemies[model] = nil
end

local function applyEnemyAnim(st: TrackedEnemy)
	local m = st.model
	local animName = (m:GetAttribute("EnemyAnim") :: string?) or ""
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
	if animName == "Thief_Backstep" then
		local dirAttr = m:GetAttribute("EnemyBackstepDir")
		local dashDir = if typeof(dirAttr) == "Vector3" and dirAttr.Magnitude > 0.1 then dirAttr.Unit else st.root.CFrame.LookVector
		PilgrammedVFX.PlayRollDash(m, st.root, dashDir, false)
		SfxController.Play("DashWhoosh", st.root, { isLocal = false, pitchMult = 1.04 })
	end
end

local function trackEnemy(model: Instance)
	if not model:IsA("Model") or trackedEnemies[model] then
		return
	end
	local hum = model:WaitForChild("Humanoid", 5)
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local head = model:WaitForChild("Head", 5)
	if not (hum and hum:IsA("Humanoid") and root and root:IsA("BasePart") and head and head:IsA("BasePart")) then
		return
	end

	local archetype = (model:GetAttribute("EnemyArchetype") :: string?) or "Thief"
	local tracks: { [string]: any }
	if archetype == "Slime" then
		tracks = {
			Slime_Idle = KeyframePlayer.Load(model, R6EnemyClips.Get("Slime_Idle")),
			Slime_Run = KeyframePlayer.Load(model, R6EnemyClips.Get("Slime_Run")),
			Slime_SlimeHop = KeyframePlayer.Load(model, R6EnemyClips.Get("Slime_SlimeHop")),
			Slime_SlimeJumpSlam = KeyframePlayer.Load(model, R6EnemyClips.Get("Slime_SlimeJumpSlam")),
			Slime_Stagger = KeyframePlayer.Load(model, R6EnemyClips.Get("Slime_Stagger")),
			Slime_HitFlinch = KeyframePlayer.Load(model, R6EnemyClips.Get("Slime_HitFlinch")),
		}
	else
		tracks = {
			Thief_Idle = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Idle")),
			Thief_Run = KeyframePlayer.Load(model, R6EnemyClips.Get("Thief_Run")),
			Thief_Backstep = KeyframePlayer.Load(model, R6Clips.Get("Roll")),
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
	if archetype ~= "Slime" then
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
		activeTelegraphCancel = nil,
		conns = {},
	}
	trackedEnemies[model] = st

	attachNameplate(model, head, hum)

	-- React to AnimT changes (written last by server per Enemy Animation State Protocol)
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyAnimT"):Connect(function()
		applyEnemyAnim(st)
	end))

	-- Aggro "!" alert indicator & telegraph cancellation on Stagger/Hitstun/Dead
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyState"):Connect(function()
		local stateName = model:GetAttribute("EnemyState")
		if stateName == "Alert" then
			spawnPopup(head, "!", Color3.fromRGB(255, 224, 72), 26, 1.8, 0.55)
		elseif stateName == "Staggered" or stateName == "Hitstun" or stateName == "Dead" then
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
		local flinch = if archetype == "Slime" then st.tracks.Slime_HitFlinch else st.tracks.Thief_HitFlinch
		if flinch then
			flinch.Looped = false
			flinch:Stop(0)
			flinch:Play(0.05, 1, 1)
		end
	end))

	-- Enemy attack telegraph VFX: Sword glints + SpinSlash wind gust + Prairie Slime Ground Telegraph Ring!
	table.insert(st.conns, model:GetAttributeChangedSignal("EnemyTelegraphT"):Connect(function()
		if st.activeTelegraphCancel then
			st.activeTelegraphCancel()
			st.activeTelegraphCancel = nil
		end
		local atkId = model:GetAttribute("EnemyTelegraph")
		if atkId == "" or atkId == nil then
			return
		end
		if atkId == "SlimeJumpSlam" then
			local torso = model:FindFirstChild("Torso")
			if torso and torso:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(torso, true)
			end
			PilgrammedVFX.PlayHeavyChargeRing(root, false)
			local tPos = model:GetAttribute("EnemyTelegraphPos")
			local tRad = (model:GetAttribute("EnemyTelegraphRadius") :: number?) or 10.5
			local tDur = (model:GetAttribute("EnemyTelegraphDur") :: number?) or 1.05
			local ringPos = if typeof(tPos) == "Vector3" then tPos else root.Position
			st.activeTelegraphCancel = PilgrammedVFX.PlayGroundTelegraphRing(ringPos, tRad, tDur, Color3.fromRGB(255, 222, 68))
			return
		elseif atkId == "Backstep" or atkId == "ApproachDash" then
			-- Brief readable crouch/dust telegraph cue before the Thief/Brute launches into the evasive or approach roll
			PilgrammedVFX.PlayDodgeFlash(model, root, false)
			return
		elseif atkId == "SlimeHop" then
			local torso = model:FindFirstChild("Torso")
			if torso and torso:IsA("BasePart") then
				PilgrammedVFX.PlayBladeGlint(torso, false)
			end
			return
		end
		local blade = model:FindFirstChild("SwordBlade") or model:FindFirstChild("DaggerBlade")
		local isHeavySpin = (atkId == "SpinSlash")
		if blade and blade:IsA("BasePart") then
			PilgrammedVFX.PlayBladeGlint(blade, isHeavySpin)
		end
		if isHeavySpin then
			PilgrammedVFX.PlayHeavyChargeRing(root, false)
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
		if typeof(kind) ~= "string" or typeof(targetModel) ~= "Instance" or not targetModel:IsA("Model") then
			return
		end
		local hrpInst = targetModel:FindFirstChild("HumanoidRootPart")
		local root = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
		if not root then
			return
		end
		local isLocal = (targetModel == LocalPlayer.Character)
		local heavy = (isHeavy == true)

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
			spawnPopup(root, "PARRY!", Color3.fromRGB(255, 228, 92), 25, 3.0, 0.85)
			if isLocal then
				triggerHeavyCameraShake(0.45, 0.16)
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
