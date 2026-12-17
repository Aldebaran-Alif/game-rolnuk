--!strict
-- Centralized Pilgrammed Hand-Painted VFX Asset Registry, Object Pool,
-- Catch-Up Hit-Stop, and Nyquist Trauma^2 Camera Shake (pilgrammed-animation-vfx-sfx).
-- All 10 textures are authentic transparent RGBA PNGs uploaded to Roblox Asset Server.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer

local PilgrammedVfxAssets = {}

-- Verified Roblox Asset Server IDs (uploaded from assets/vfx/*.png)
PilgrammedVfxAssets.Textures = table.freeze({
	SlashCrescent = "rbxassetid://112742397124420",
	WindSwirlRing = "rbxassetid://72366523256443",
	WindStreak = "rbxassetid://132127651788871",
	CloudPuff = "rbxassetid://122557015541192",
	SparkFleck = "rbxassetid://132117725363131",
	ParryStarburst = "rbxassetid://82762978279114",
	GlintStar = "rbxassetid://93429070725748",
	HeavyStar4PtYellow = "rbxassetid://131307472521740",
	UnparryableStar4PtRed = "rbxassetid://121879650529417",
	ShockwaveRing = "rbxassetid://140572884210506",
	BlockShield = "rbxassetid://89926159387304",
	GroundCrack = "rbxassetid://78685398171897",
	BiteJawUpper = "rbxassetid://115306726730030",
	BiteJawLower = "rbxassetid://84739431919795",
})

local PARK_CFRAME = CFrame.new(0, -10000, 0)
local MAX_ANCHOR_POOL = 48
local MAX_PLANE_POOL = 40
local MAX_BILLBOARD_POOL = 24

local preloaded = false
function PilgrammedVfxAssets.PreloadAll()
	if preloaded then
		return
	end
	preloaded = true
	task.spawn(function()
		local urls: { string } = {}
		for _, url in PilgrammedVfxAssets.Textures do
			table.insert(urls, url)
		end
		pcall(function()
			ContentProvider:PreloadAsync(urls)
		end)
	end)
end

function PilgrammedVfxAssets.IsReducedMotion(): boolean
	return GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
end

-- Respects mobile Touch particle budget (0.65x) & SettingVfxQuality if set
function PilgrammedVfxAssets.GetDeviceBudgetScalar(): number
	local userQ = LocalPlayer:GetAttribute("SettingVfxQuality")
	local q = if typeof(userQ) == "number" then math.clamp(userQ, 0.4, 1.0) else 1.0
	local lastInput = UserInputService:GetLastInputType()
	if lastInput == Enum.UserInputType.Touch then
		q *= 0.65
	end
	if PilgrammedVfxAssets.IsReducedMotion() then
		q *= 0.60
	end
	return q
end

-- Dedicated pooled VFX folder in Workspace
function PilgrammedVfxAssets.GetContainer(): Folder
	local existing = workspace:FindFirstChild("_PilgrammedVFX")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_PilgrammedVFX"
	f.Parent = workspace
	return f
end

-- ============================================================================
-- 1. OBJECT POOLS (Anchors with ParticleEmitter, Double-Sided Decal Planes, & Billboard Sprites)
-- ============================================================================
export type PooledAnchor = {
	part: Part,
	emitter: ParticleEmitter,
}

export type PooledPlane = {
	part: Part,
	topGui: SurfaceGui,
	botGui: SurfaceGui,
	topImg: ImageLabel,
	botImg: ImageLabel,
}

export type PooledBillboard = {
	part: Part,
	gui: BillboardGui,
	img: ImageLabel,
}

local anchorPool: { PooledAnchor } = {}
local planePool: { PooledPlane } = {}
local billboardPool: { PooledBillboard } = {}

local function makeBaseHiddenPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = PARK_CFRAME
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

function PilgrammedVfxAssets.AcquireAnchor(): PooledAnchor
	local item = table.remove(anchorPool)
	if item and item.part.Parent then
		item.emitter.Enabled = false
		item.emitter:Clear()
		return item
	end
	local p = makeBaseHiddenPart("PooledBurstAnchor")
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "VfxEmitter"
	pe.Enabled = false
	pe.LockedToPart = false
	pe.Parent = p
	p.Parent = PilgrammedVfxAssets.GetContainer()
	return { part = p, emitter = pe }
end

function PilgrammedVfxAssets.ReleaseAnchor(item: PooledAnchor)
	if not item.part.Parent then
		return
	end
	item.emitter.Enabled = false
	item.emitter:Clear()
	item.part.CFrame = PARK_CFRAME
	if #anchorPool < MAX_ANCHOR_POOL then
		table.insert(anchorPool, item)
	else
		item.part:Destroy()
	end
end

local function makePlaneSurface(parent: BasePart, face: Enum.NormalId): (SurfaceGui, ImageLabel)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Tex_" .. face.Name
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(256, 256)
	sg.LightInfluence = 0
	sg.Brightness = 1.75
	sg.ClipsDescendants = false
	sg.AlwaysOnTop = false
	sg.Enabled = false
	sg.Parent = parent

	local img = Instance.new("ImageLabel")
	img.Name = "Sprite"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ImageTransparency = 1
	img.ScaleType = Enum.ScaleType.Stretch
	img.Parent = sg
	return sg, img
end

function PilgrammedVfxAssets.AcquirePlane(): PooledPlane
	local item = table.remove(planePool)
	if item and item.part.Parent then
		item.topGui.Enabled = true
		item.botGui.Enabled = true
		item.topGui.LightInfluence = 0
		item.botGui.LightInfluence = 0
		item.topGui.Brightness = 1.75
		item.botGui.Brightness = 1.75
		item.topImg.ImageTransparency = 1
		item.botImg.ImageTransparency = 1
		return item
	end
	local p = makeBaseHiddenPart("PooledVfxPlane")
	p.Size = Vector3.new(2, 0.05, 2)
	local topGui, topImg = makePlaneSurface(p, Enum.NormalId.Top)
	local botGui, botImg = makePlaneSurface(p, Enum.NormalId.Bottom)
	topGui.Enabled = true
	botGui.Enabled = true
	p.Parent = PilgrammedVfxAssets.GetContainer()
	return { part = p, topGui = topGui, botGui = botGui, topImg = topImg, botImg = botImg }
end

function PilgrammedVfxAssets.ReleasePlane(item: PooledPlane)
	if not item.part.Parent then
		return
	end
	item.topGui.Enabled = false
	item.botGui.Enabled = false
	item.topImg.ImageTransparency = 1
	item.botImg.ImageTransparency = 1
	item.part.CFrame = PARK_CFRAME
	if #planePool < MAX_PLANE_POOL then
		table.insert(planePool, item)
	else
		item.part:Destroy()
	end
end

function PilgrammedVfxAssets.AcquireBillboard(): PooledBillboard
	local item = table.remove(billboardPool)
	if item and item.part.Parent then
		item.gui.Enabled = true
		item.img.ImageTransparency = 0
		item.img.Rotation = 0
		return item
	end
	local p = makeBaseHiddenPart("PooledBillboardAnchor")
	local bb = Instance.new("BillboardGui")
	bb.Name = "VfxSpriteBB"
	bb.Adornee = p
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.Brightness = 2.2
	bb.Size = UDim2.fromScale(2, 2)
	bb.Parent = p
	local img = Instance.new("ImageLabel")
	img.Name = "Sprite"
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = bb
	p.Parent = PilgrammedVfxAssets.GetContainer()
	return { part = p, gui = bb, img = img }
end

function PilgrammedVfxAssets.ReleaseBillboard(item: PooledBillboard)
	if not item.part.Parent then
		return
	end
	item.gui.Enabled = false
	item.img.ImageTransparency = 1
	item.part.CFrame = PARK_CFRAME
	if #billboardPool < MAX_BILLBOARD_POOL then
		table.insert(billboardPool, item)
	else
		item.part:Destroy()
	end
end

-- ============================================================================
-- 2. NYQUIST-CLAMPED TRAUMA^2 CAMERA SHAKE (RenderPriority.Camera + 1, Auto-Unbind Idle!)
-- ============================================================================
local SHAKE_BIND_NAME = "PilgrammedVfxCamShake"
local shakeTrauma = 0
local shakeBound = false
local shakeTime = 0
local shakeSeed = 17.3
local smoothedFps = 60

local function unbindCameraShake()
	if shakeBound then
		shakeBound = false
		RunService:UnbindFromRenderStep(SHAKE_BIND_NAME)
	end
end

local function stepCameraShake(dt: number)
	local safeDt = math.clamp(dt, 1 / 240, 0.1)
	smoothedFps = smoothedFps * 0.88 + (1 / safeDt) * 0.12

	if shakeTrauma <= 0.002 or PilgrammedVfxAssets.IsReducedMotion() then
		shakeTrauma = 0
		unbindCameraShake()
		return
	end

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	-- Nyquist cap <= 0.4 * smoothedFps prevents mobile 30fps aliasing jitter
	local maxFreq = math.min(26, 0.4 * smoothedFps)
	shakeTime += safeDt * maxFreq

	local shakeSq = shakeTrauma * shakeTrauma
	local shakeScaleAttr = LocalPlayer:GetAttribute("SettingShakeScale")
	local userScale = if typeof(shakeScaleAttr) == "number" then math.clamp(shakeScaleAttr, 0, 1.5) else 1.0
	local amp = shakeSq * userScale

	local pitchDeg = math.noise(shakeTime, shakeSeed, 1.1) * 2.4 * amp
	local yawDeg = math.noise(shakeTime, shakeSeed + 11.7, 2.3) * 2.4 * amp
	local rollDeg = math.noise(shakeTime, shakeSeed + 23.4, 3.7) * 3.1 * amp
	local posOff = Vector3.new(
		math.noise(shakeTime * 0.85, shakeSeed + 31.1, 4.9) * 0.42 * amp,
		math.noise(shakeTime * 0.85, shakeSeed + 47.2, 6.1) * 0.42 * amp,
		0
	)

	cam.CFrame = cam.CFrame * CFrame.new(posOff) * CFrame.Angles(math.rad(pitchDeg), math.rad(yawDeg), math.rad(rollDeg))

	-- Crisp decay (~0.24s - 0.38s depending on trauma)
	shakeTrauma = math.max(0, shakeTrauma - safeDt * 2.35)
end

-- Distance-attenuated smoothstep (30..150 studs) trauma punch
function PilgrammedVfxAssets.TriggerCameraShake(traumaAdd: number, originPos: Vector3?, maxDist: number?)
	if traumaAdd <= 0 or PilgrammedVfxAssets.IsReducedMotion() then
		return
	end
	local scalar = 1.0
	if originPos then
		local cam = workspace.CurrentCamera
		if cam then
			local dist = (originPos - cam.CFrame.Position).Magnitude
			local far = maxDist or 140
			if dist >= far then
				return
			elseif dist > 26 then
				local u = math.clamp((dist - 26) / math.max(1, far - 26), 0, 1)
				scalar = 1 - (u * u * (3 - 2 * u))
			end
		end
	end

	local nextTrauma = math.clamp(shakeTrauma + traumaAdd * scalar, 0, 1.0)
	if nextTrauma <= 0.01 then
		return
	end
	shakeTrauma = nextTrauma
	if not shakeBound then
		shakeBound = true
		shakeSeed = (os.clock() * 13.7) % 100
		RunService:BindToRenderStep(SHAKE_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, stepCameraShake)
	end
end

-- ============================================================================
-- 3. CATCH-UP HIT-STOP (pilgrammed-animation-vfx-sfx §3.4: Light 0ms, Heavy 66-90ms, Parry 95-135ms)
-- ============================================================================
local lastHitStopAt = -math.huge
local hitStopActiveUntil = -math.huge
local activeHitStopDepth = 0

function PilgrammedVfxAssets.IsHitStopActive(): boolean
	return os.clock() < hitStopActiveUntil
end

function PilgrammedVfxAssets.TriggerHitStop(hitStrength: number, character: Model?)
	if PilgrammedVfxAssets.IsReducedMotion() then
		return
	end
	-- Light M1 (< 0.35): strictly 0 ms so flurries feel crisp & responsive
	if hitStrength < 0.35 then
		return
	end
	local now = os.clock()
	-- Rolling cooldown window prevents chain-freezing on multi-target AoEs
	if (now - lastHitStopAt) < 0.22 or activeHitStopDepth > 0 then
		return
	end
	lastHitStopAt = now

	local dur: number
	if hitStrength >= 0.75 then
		dur = 0.095 + math.clamp((hitStrength - 0.75) / 0.25, 0, 1) * 0.040 -- 95..135 ms (Parry / Block Break / Stomp)
	else
		dur = 0.066 + math.clamp((hitStrength - 0.35) / 0.40, 0, 1) * 0.024 -- 66..90 ms (Heavy / Finisher)
	end
	dur = math.min(dur, 0.16)
	hitStopActiveUntil = now + dur

	local targetChar = character or LocalPlayer.Character
	local hum = if targetChar then targetChar:FindFirstChildOfClass("Humanoid") else nil
	local animator = if hum then hum:FindFirstChildOfClass("Animator") else nil
	if not animator then
		return
	end

	local frozenTracks: { { track: AnimationTrack, speed: number } } = {}
	for _, tr in animator:GetPlayingAnimationTracks() do
		if tr.IsPlaying and tr.Speed ~= 0 then
			table.insert(frozenTracks, { track = tr, speed = tr.Speed })
			tr:AdjustSpeed(0)
		end
	end
	if #frozenTracks == 0 then
		return
	end

	activeHitStopDepth += 1
	task.delay(dur, function()
		activeHitStopDepth = math.max(0, activeHitStopDepth - 1)
		for _, item in frozenTracks do
			if item.track.IsPlaying then
				item.track:AdjustSpeed(item.speed)
			end
		end
	end)
end

-- ============================================================================
-- 4. CAPPED MODEL HIGHLIGHT (pilgrammed-animation-vfx-sfx §3.4: strict cap <= 10, destroyed when done!)
-- ============================================================================
local MAX_ACTIVE_HIGHLIGHTS = 10
type ActiveHighlightEntry = {
	model: Model,
	highlight: Highlight,
	token: number,
}
local activeHighlights: { ActiveHighlightEntry } = {}
local highlightSeq = 0

function PilgrammedVfxAssets.FlashModelHighlight(
	model: Model,
	duration: number,
	fillColor: Color3,
	outlineColor: Color3,
	peakFillTrans: number?,
	peakOutlineTrans: number?
)
	if not model.Parent then
		return
	end

	-- Remove any previous telegraph highlight on the same model first
	for i = #activeHighlights, 1, -1 do
		if activeHighlights[i].model == model then
			local old = table.remove(activeHighlights, i)
			if old and old.highlight.Parent then
				old.highlight:Destroy()
			end
		end
	end

	-- Enforce strict Roblox engine Highlight cap (evict oldest if full; never leave disabled Highlights around)
	while #activeHighlights >= MAX_ACTIVE_HIGHLIGHTS do
		local oldest = table.remove(activeHighlights, 1)
		if oldest and oldest.highlight.Parent then
			oldest.highlight:Destroy()
		end
	end

	local hl = Instance.new("Highlight")
	hl.Name = "_PilgrammedHeavyHighlight"
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.FillColor = fillColor
	hl.OutlineColor = outlineColor
	hl.FillTransparency = 1
	hl.OutlineTransparency = 1
	hl.Adornee = model
	hl.Parent = model

	highlightSeq += 1
	local myTok = highlightSeq
	local entry: ActiveHighlightEntry = {
		model = model,
		highlight = hl,
		token = myTok,
	}
	table.insert(activeHighlights, entry)

	local targetFill = peakFillTrans or 0.72
	local targetOut = peakOutlineTrans or 0.14
	local totalDur = math.max(0.20, duration)
	local startAt = os.clock()

	local conn: RBXScriptConnection? = nil
	local function cleanup()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		for i = #activeHighlights, 1, -1 do
			if activeHighlights[i].token == myTok then
				table.remove(activeHighlights, i)
				break
			end
		end
		if hl.Parent then
			hl:Destroy()
		end
	end

	conn = RunService.Heartbeat:Connect(function()
		if not (model.Parent and hl.Parent) then
			cleanup()
			return
		end
		local t = (os.clock() - startAt) / totalDur
		if t >= 1 then
			cleanup()
			return
		end
		-- Snappy rise (0..0.16), steady readable golden aura (0.16..0.62), smooth fade out (0.62..1.0)
		local intensity: number
		if t < 0.16 then
			intensity = t / 0.16
		elseif t < 0.62 then
			intensity = 1.0
		else
			local u = (t - 0.62) / 0.38
			intensity = (1 - u) * (1 - u)
		end
		hl.FillTransparency = 1 - (1 - targetFill) * intensity
		hl.OutlineTransparency = 1 - (1 - targetOut) * intensity
	end)
end

PilgrammedVfxAssets.PreloadAll()

return PilgrammedVfxAssets
