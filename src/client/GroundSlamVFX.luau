--!strict
-- Pure-procedural, client-only Pilgrammed/R6 "Ground Slam / High Fall Impact" VFX.
-- Zero external asset IDs: uses native Parts, ParticleEmitter, PointLight & trig only.
-- Single centralized RunService.Heartbeat scheduler that auto-disconnects when idle,
-- with >20 stud fall detection, floor raycast color sampling, distance culling (>150 studs),
-- GuiService.ReducedMotionEnabled support, and guaranteed Debris + pcall cleanup.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VfxAssets = require(script.Parent:WaitForChild("PilgrammedVfxAssets"))
local TEX = VfxAssets.Textures

-- ================================================================ Types
export type ImpactOptions = {
	fallHeight: number?,
	scale: number?,
	important: boolean?,
	exclude: { Instance }?,
	enableFlash: boolean?,
	enableShake: boolean?,
	shakeHumanoid: Humanoid?,
}

type FloorSample = {
	position: Vector3,
	normal: Vector3,
	floorColor: Color3,
	dustColor: Color3,
	shockColor: Color3,
	crackColor: Color3,
	hitFloor: boolean,
}

type EffectTask = {
	elapsed: number,
	duration: number,
	model: Model?,
	step: (dt: number, t: number) -> boolean?,
	cleanup: () -> (),
}

type DebrisItem = {
	part: Part,
	pos: Vector3,
	vel: Vector3,
	rot: CFrame,
	rotVel: Vector3,
	startSize: number,
	endSize: number,
	drag: number,
	gravityY: number,
	startTrans: number,
	isChunk: boolean,
}

type CrackItem = {
	part: Part,
	originLocal: Vector3,
	dirAngle: number,
	maxLen: number,
	width: number,
	baseTrans: number,
}

-- ================================================================ Config & Constants
local CONFIG = table.freeze({
	MinFallHeight = 20, -- Heavy ground slam triggers strictly above 20 studs
	LodDistance = 150, -- Reduce part/particle count beyond 150 studs from camera
	CullDistance = 220, -- Hard-cull non-important effects beyond 220 studs
	MaxConcurrentSlams = 6,
	RingSegments = 12,
	RingSegmentsLow = 8,
	ShockwaveDuration = 0.36,
	DebrisDuration = 0.56,
	CrackDuration = 0.52,
	FlashDuration = 0.15,
	ShakeDuration = 0.22,
})

local TWO_PI = math.pi * 2
local BRIGHT_DUST = Color3.fromRGB(226, 224, 216)
local CRISP_WHITE = Color3.fromRGB(248, 250, 255)
local DARK_INK = Color3.fromRGB(22, 24, 30)
local FALLBACK_FLOOR = Color3.fromRGB(162, 160, 152)

local RESET_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
}

local LAND_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
}

-- ================================================================ Module State
local GroundSlamVFX = {
	Config = CONFIG,
}

local activeTasks: { EffectTask } = {}
local heartbeatConn: RBXScriptConnection? = nil
local activeSlamCount = 0
local started = false
local lastImpactByChar: { [Model]: number } = {}
local CHAR_IMPACT_DEBOUNCE = 0.25

-- ================================================================ Math & Container Helpers
local function expOut(t: number, k: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return (1 - math.exp(-k * t)) / (1 - math.exp(-k))
end

local function shouldTriggerFall(fallHeight: number): boolean
	return fallHeight > CONFIG.MinFallHeight
end

-- Orthonormal surface basis with UpVector == normal (zero gimbal lock on flat or sloped floors)
local function surfaceCFrame(pos: Vector3, normal: Vector3): CFrame
	local up = if normal.Magnitude > 1e-4 then normal.Unit else Vector3.yAxis
	local ref = if math.abs(up.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	local right = ref:Cross(up).Unit
	local back = right:Cross(up).Unit
	return CFrame.fromMatrix(pos, right, up, back)
end

local function getContainer(): Folder
	local existing = workspace:FindFirstChild("_GroundSlamVFX")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "_GroundSlamVFX"
	folder.Parent = workspace
	return folder
end

local function makePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	if shape then
		p.Shape = shape
	end
	return p
end

-- Returns (qualityScalar 0..1, reducedMotion)
local function evaluateDetail(pos: Vector3, important: boolean): (number, boolean)
	local reduced = GuiService.ReducedMotionEnabled
	local cam = workspace.CurrentCamera
	local dist = if cam then (pos - cam.CFrame.Position).Magnitude else 0

	if not important and (dist > CONFIG.CullDistance or activeSlamCount >= CONFIG.MaxConcurrentSlams) then
		return 0, reduced
	end

	local q = 1.0
	if dist > CONFIG.LodDistance then
		q *= 0.45
	end
	if reduced then
		q *= 0.55
	end
	return q, reduced
end

local function sampleFloor(origin: Vector3, exclude: { Instance }?): FloorSample
	local filter: { Instance } = { getContainer() }
	if exclude then
		for _, inst in exclude do
			table.insert(filter, inst)
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	params.RespectCanCollide = true

	local hit = workspace:Raycast(origin + Vector3.new(0, 1.5, 0), Vector3.new(0, -10.5, 0), params)
	local floorColor = FALLBACK_FLOOR
	local pos = origin
	local normal = Vector3.yAxis
	local hitFloor = false

	if hit and hit.Instance then
		hitFloor = true
		pos = hit.Position
		normal = hit.Normal
		if hit.Instance:IsA("Terrain") then
			local ok, matCol = pcall(workspace.Terrain.GetMaterialColor, workspace.Terrain, hit.Material)
			floorColor = if ok and typeof(matCol) == "Color3" then matCol else hit.Instance.Color
		else
			floorColor = hit.Instance.Color
		end
	end

	-- 3-tone value palette: bright shock rim, floor-adapted dusty body, dark floor-tinted crater
	local dustColor = floorColor:Lerp(BRIGHT_DUST, 0.38)
	local shockColor = dustColor:Lerp(CRISP_WHITE, 0.58)
	local crackColor = floorColor:Lerp(DARK_INK, 0.72)

	return {
		position = pos,
		normal = normal,
		floorColor = floorColor,
		dustColor = dustColor,
		shockColor = shockColor,
		crackColor = crackColor,
		hitFloor = hitFloor,
	}
end

-- ================================================================ Single Heartbeat Scheduler
local function disconnectIfIdle()
	if #activeTasks == 0 and heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
end

local function ensureHeartbeat()
	if heartbeatConn then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local stepDt = math.min(dt, 0.05)
		local i = 1
		while i <= #activeTasks do
			local item = activeTasks[i]
			item.elapsed += dt
			local t = if item.duration > 0 then math.clamp(item.elapsed / item.duration, 0, 1) else 0
			local ok: boolean, earlyDone: any = pcall(item.step, stepDt, t)
			if (not ok) or earlyDone == true or (item.duration > 0 and item.elapsed >= item.duration) then
				pcall(item.cleanup)
				table.remove(activeTasks, i)
			else
				i += 1
			end
		end
		disconnectIfIdle()
	end)
end

local function scheduleTask(
	duration: number,
	model: Model?,
	step: (dt: number, t: number) -> boolean?,
	onCleanup: (() -> ())?
): () -> ()
	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		if onCleanup then
			pcall(onCleanup)
		end
		if model and model.Parent then
			model:Destroy()
		end
	end

	if model and duration > 0 then
		Debris:AddItem(model, duration + 1.0)
	end

	local item: EffectTask = {
		elapsed = 0,
		duration = duration,
		model = model,
		step = step,
		cleanup = cleanup,
	}
	table.insert(activeTasks, item)
	ensureHeartbeat()

	return function()
		local idx = table.find(activeTasks, item)
		if idx then
			table.remove(activeTasks, idx)
		end
		cleanup()
		disconnectIfIdle()
	end
end

-- ================================================================ Pooled Texture-Driven Visual Layers (Zero Neon Cubes!)
local function spawnTexturedShockPlane(
	texture: string,
	groundCF: CFrame,
	startSize: number,
	endSize: number,
	duration: number,
	color: Color3,
	startTrans: number,
	spinSpeed: number,
	liftY: number
): () -> ()
	local item = VfxAssets.AcquirePlane()
	local part = item.part
	item.topImg.Image = texture
	item.botImg.Image = texture
	item.topImg.ImageColor3 = color
	item.botImg.ImageColor3 = color
	item.topImg.ImageTransparency = startTrans
	item.botImg.ImageTransparency = startTrans
	part.Size = Vector3.new(startSize, 0.05, startSize)
	part.CFrame = groundCF * CFrame.new(0, liftY, 0)

	return scheduleTask(duration, nil, function(_dt: number, t: number)
		local ease = expOut(t, 6.8)
		local sz = startSize + (endSize - startSize) * ease
		local trans = startTrans + (1 - startTrans) * (t ^ 1.35)
		part.Size = Vector3.new(sz, 0.05, sz)
		part.CFrame = groundCF * CFrame.new(0, liftY * (0.4 + 0.6 * ease), 0) * CFrame.Angles(0, spinSpeed * t, 0)
		item.topImg.ImageTransparency = trans
		item.botImg.ImageTransparency = trans
		return false
	end, function()
		VfxAssets.ReleasePlane(item)
	end)
end

local function spawnRadialDebris(
	groundCF: CFrame,
	sample: FloorSample,
	scale: number,
	quality: number,
	onDone: () -> ()
): () -> ()
	-- 1. Billowing stylized Pilgrammed CloudPuff radial dust wave
	local cloudItem = VfxAssets.AcquireAnchor()
	cloudItem.part.CFrame = groundCF * CFrame.new(0, 0.4, 0)
	local cpe = cloudItem.emitter
	cpe.Texture = TEX.CloudPuff
	cpe.EmissionDirection = Enum.NormalId.Top
	cpe.SpreadAngle = Vector2.new(82, 82)
	cpe.Speed = NumberRange.new(14 * scale, 28 * scale)
	cpe.Drag = 4.6
	cpe.Acceleration = Vector3.new(0, -10, 0)
	cpe.Lifetime = NumberRange.new(0.32, 0.56)
	cpe.LightInfluence = 0.42
	cpe.LightEmission = 0.08
	cpe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, sample.shockColor),
		ColorSequenceKeypoint.new(0.45, sample.dustColor),
		ColorSequenceKeypoint.new(1, sample.floorColor),
	})
	cpe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9 * scale),
		NumberSequenceKeypoint.new(0.35, 2.35 * scale),
		NumberSequenceKeypoint.new(1, 0.45 * scale),
	})
	cpe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.62, 0.48),
		NumberSequenceKeypoint.new(1, 1),
	})
	cpe.Rotation = NumberRange.new(0, 360)
	cpe.RotSpeed = NumberRange.new(-110, 110)
	cpe:Emit(math.max(8, math.floor(18 * quality)))

	-- 2. Crisp painterly SparkFleck debris chips flying up & arcing downward
	local chipItem = VfxAssets.AcquireAnchor()
	chipItem.part.CFrame = groundCF * CFrame.new(0, 0.35, 0)
	local kpe = chipItem.emitter
	kpe.Texture = TEX.SparkFleck
	kpe.EmissionDirection = Enum.NormalId.Top
	kpe.SpreadAngle = Vector2.new(68, 68)
	kpe.Speed = NumberRange.new(16 * scale, 34 * scale)
	kpe.Drag = 2.8
	kpe.Acceleration = Vector3.new(0, -48, 0)
	kpe.Lifetime = NumberRange.new(0.30, 0.54)
	kpe.LightInfluence = 0.35
	kpe.LightEmission = 0.25
	kpe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, sample.shockColor),
		ColorSequenceKeypoint.new(0.4, sample.dustColor),
		ColorSequenceKeypoint.new(1, sample.floorColor),
	})
	kpe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.52 * scale),
		NumberSequenceKeypoint.new(0.65, 0.34 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	kpe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	kpe.Rotation = NumberRange.new(0, 360)
	kpe.RotSpeed = NumberRange.new(-220, 220)
	kpe:Emit(math.max(6, math.floor(16 * quality)))

	return scheduleTask(CONFIG.DebrisDuration, nil, function()
		return false
	end, function()
		VfxAssets.ReleaseAnchor(cloudItem)
		VfxAssets.ReleaseAnchor(chipItem)
		onDone()
	end)
end

local function spawnCrackCrater(groundCF: CFrame, crackColor: Color3, scale: number, _quality: number): () -> ()
	-- Hand-drawn jagged ink radial crater texture hugging floor normal cleanly!
	local item = VfxAssets.AcquirePlane()
	local part = item.part
	item.topGui.LightInfluence = 0.65
	item.topGui.Brightness = 1.0
	item.botGui.Enabled = false
	item.topImg.Image = TEX.GroundCrack
	item.topImg.ImageColor3 = crackColor:Lerp(Color3.fromRGB(255, 255, 255), 0.35)
	item.topImg.ImageTransparency = 0.06
	local maxSize = 11.8 * scale
	local yaw = math.random() * TWO_PI
	part.Size = Vector3.new(2.0 * scale, 0.05, 2.0 * scale)
	part.CFrame = groundCF * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, yaw, 0)

	return scheduleTask(CONFIG.CrackDuration + 0.35, nil, function(_dt: number, t: number)
		local growT = math.clamp(t / 0.14, 0, 1)
		local growEase = 1 - (1 - growT) ^ 3
		local fadeT = if t > 0.48 then (t - 0.48) / 0.52 else 0
		local sz = maxSize * (0.22 + 0.78 * growEase)
		part.Size = Vector3.new(sz, 0.05, sz)
		part.CFrame = groundCF * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, yaw, 0)
		item.topImg.ImageTransparency = 0.06 + 0.94 * (fadeT ^ 1.35)
		return false
	end, function()
		VfxAssets.ReleasePlane(item)
	end)
end

local function emitUpwardDustBurst(sample: FloorSample, scale: number, quality: number)
	local count = math.max(5, math.floor(14 * quality))
	local item = VfxAssets.AcquireAnchor()
	item.part.CFrame = CFrame.new(sample.position + Vector3.new(0, 0.4, 0))
	local pe = item.emitter
	pe.Texture = TEX.WindStreak
	pe.Orientation = Enum.ParticleOrientation.VelocityParallel
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(24, 24)
	pe.Speed = NumberRange.new(24 * scale, 46 * scale)
	pe.Drag = 4.2
	pe.Acceleration = Vector3.new(0, -14, 0)
	pe.Lifetime = NumberRange.new(0.24, 0.42)
	pe.LightInfluence = 0.10
	pe.LightEmission = 0.65
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, CRISP_WHITE),
		ColorSequenceKeypoint.new(0.5, sample.shockColor),
		ColorSequenceKeypoint.new(1, sample.dustColor),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85 * scale),
		NumberSequenceKeypoint.new(0.5, 0.55 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.6, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Squash = NumberSequence.new(0.55)
	pe.Rotation = NumberRange.new(0, 0)
	pe.RotSpeed = NumberRange.new(0, 0)
	pe:Emit(count)
	task.delay(0.55, function()
		VfxAssets.ReleaseAnchor(item)
	end)
end

local function spawnImpactFlash(sample: FloorSample, scale: number, reducedMotion: boolean): () -> ()
	-- Crisp painterly ParryStarburst impact contact flash + warm PointLight
	local bb = VfxAssets.AcquireBillboard()
	bb.part.CFrame = CFrame.new(sample.position + sample.normal * 1.2)
	bb.img.Image = TEX.ParryStarburst
	bb.img.ImageColor3 = sample.shockColor
	bb.img.ImageTransparency = 0.05
	bb.img.Rotation = math.random(-35, 35)
	bb.gui.Brightness = 2.4
	bb.gui.Size = UDim2.fromScale(2.5 * scale, 2.5 * scale)

	local light = Instance.new("PointLight")
	light.Color = sample.shockColor
	local startBrightness = if reducedMotion then 0.8 else 2.6 * scale
	local baseRange = 14 * scale
	light.Brightness = startBrightness
	light.Range = baseRange
	light.Shadows = false
	light.Parent = bb.part

	return scheduleTask(CONFIG.FlashDuration + 0.08, nil, function(_dt: number, t: number)
		local pulse = math.sin(math.pi * math.min(1, t * 1.25))
		local sz = (2.2 + 5.6 * pulse) * scale
		bb.gui.Size = UDim2.fromScale(sz, sz)
		bb.img.ImageTransparency = math.clamp(t ^ 1.35, 0, 1)
		local decay = (1 - t) ^ 2.2
		light.Brightness = startBrightness * decay
		light.Range = baseRange * (0.75 + 0.35 * (1 - t))
		return false
	end, function()
		light:Destroy()
		VfxAssets.ReleaseBillboard(bb)
	end)
end

-- ================================================================ Internal Orchestrator
local function playWithSample(sample: FloorSample, opts: ImpactOptions): () -> ()
	local important = opts.important == true
	local quality, reducedMotion = evaluateDetail(sample.position, important)
	if quality <= 0 then
		return function() end
	end

	local fallHeight = opts.fallHeight or (CONFIG.MinFallHeight + 10)
	local intensity = math.clamp((fallHeight - CONFIG.MinFallHeight) / 70, 0, 1)
	local scale = if opts.scale then math.clamp(opts.scale, 0.5, 2.2) else (1.0 + intensity * 0.45)

	local groundCF = surfaceCFrame(sample.position, sample.normal)
	local segCount = if quality >= 0.7 then CONFIG.RingSegments else CONFIG.RingSegmentsLow
	local ringMat = if reducedMotion then Enum.Material.SmoothPlastic else Enum.Material.Neon

	activeSlamCount += 1
	local released = false
	local stops: { () -> () } = {}

	local function releaseSlot()
		if not released then
			released = true
			activeSlamCount = math.max(0, activeSlamCount - 1)
		end
	end

	table.insert(stops, spawnTexturedShockPlane(
		TEX.ShockwaveRing,
		groundCF,
		3.0 * scale,
		21.5 * scale,
		CONFIG.ShockwaveDuration,
		sample.shockColor,
		0.10,
		2.4,
		0.22
	))
	if quality >= 0.65 then
		table.insert(stops, spawnTexturedShockPlane(
			TEX.WindSwirlRing,
			groundCF,
			2.4 * scale,
			16.0 * scale,
			CONFIG.ShockwaveDuration + 0.08,
			sample.dustColor,
			0.18,
			-3.8,
			0.35
		))
	end

	table.insert(stops, spawnRadialDebris(groundCF, sample, scale, quality, releaseSlot))
	table.insert(stops, spawnCrackCrater(groundCF, sample.crackColor, scale, quality))
	emitUpwardDustBurst(sample, scale, quality)

	if opts.enableFlash ~= false and quality >= 0.45 then
		table.insert(stops, spawnImpactFlash(sample, scale, reducedMotion))
	end
	if opts.enableShake ~= false and not reducedMotion then
		VfxAssets.TriggerCameraShake(math.clamp(0.48 * scale, 0.28, 0.78), sample.position, 130)
		if important then
			VfxAssets.TriggerHitStop(0.78, Players.LocalPlayer.Character)
		end
	end

	return function()
		for _, stopFn in stops do
			stopFn()
		end
		releaseSlot()
	end
end

-- ================================================================ Public API
function GroundSlamVFX.Play(position: Vector3, options: ImpactOptions?): () -> ()
	local opts: ImpactOptions = options or {}
	local sample = sampleFloor(position, opts.exclude)
	return playWithSample(sample, opts)
end

function GroundSlamVFX.PlayFromCharacter(character: Model, fallHeight: number, isLocal: boolean?): (() -> ())?
	if not shouldTriggerFall(fallHeight) then
		return nil
	end
	local now = os.clock()
	local prev = lastImpactByChar[character]
	if prev and (now - prev) < CHAR_IMPACT_DEBOUNCE then
		return nil
	end
	local rootInst = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not (rootInst and rootInst:IsA("BasePart") and hum and hum.Health > 0) then
		return nil
	end

	local sample = sampleFloor(rootInst.Position, { character })
	if not sample.hitFloor then
		return nil
	end

	lastImpactByChar[character] = now
	if not prev then
		character.Destroying:Once(function()
			lastImpactByChar[character] = nil
		end)
	end

	return playWithSample(sample, {
		fallHeight = fallHeight,
		important = isLocal == true,
		exclude = { character },
		enableFlash = true,
		enableShake = isLocal == true,
		shakeHumanoid = if isLocal == true then hum else nil,
	})
end

function GroundSlamVFX.PlayAirStomp(character: Model?, position: Vector3, fallDistance: number, isLocal: boolean?): () -> ()
	local exclude: { Instance }? = nil
	local hum: Humanoid? = nil
	if character then
		local now = os.clock()
		if not lastImpactByChar[character] then
			character.Destroying:Once(function()
				lastImpactByChar[character] = nil
			end)
		end
		lastImpactByChar[character] = now
		exclude = { character }
		hum = character:FindFirstChildOfClass("Humanoid")
	end

	local clampedDist = math.max(0, fallDistance)
	local stompScale = 0.85 + math.clamp(clampedDist / 90, 0, 1) * 0.85
	local sample = sampleFloor(position, exclude)
	return playWithSample(sample, {
		fallHeight = clampedDist,
		scale = stompScale,
		important = isLocal == true,
		exclude = exclude,
		enableFlash = true,
		enableShake = isLocal == true,
		shakeHumanoid = if isLocal == true then hum else nil,
	})
end

-- Event-driven fall-height detector (>20 stud threshold, zero per-frame polling when idle)
-- shortcut: tracks peak Y via Humanoid.StateChanged without polling, so a mid-air velocity impulse that keeps Freefall keeps the original peak Y.
function GroundSlamVFX.BindCharacter(character: Model, isLocal: boolean?): () -> ()
	local hum = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 8)
	local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 8)
	if not (hum and hum:IsA("Humanoid") and root and root:IsA("BasePart")) then
		return function() end
	end

	local fallStartY: number? = nil
	local initState = hum:GetState()
	if initState == Enum.HumanoidStateType.Freefall or initState == Enum.HumanoidStateType.Jumping then
		fallStartY = root.Position.Y
	end

	local disconnected = false
	local conns: { RBXScriptConnection } = {}

	local function unbind()
		if disconnected then
			return
		end
		disconnected = true
		fallStartY = nil
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)
	end

	table.insert(conns, hum.StateChanged:Connect(function(_oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
		if not (character.Parent and root.Parent) or hum.Health <= 0 then
			fallStartY = nil
			return
		end

		if newState == Enum.HumanoidStateType.Freefall or newState == Enum.HumanoidStateType.Jumping then
			local y = root.Position.Y
			if fallStartY == nil or y > fallStartY then
				fallStartY = y
			end
		elseif RESET_STATES[newState] then
			fallStartY = nil
		elseif LAND_STATES[newState] and fallStartY ~= nil then
			local drop = fallStartY - root.Position.Y
			fallStartY = nil
			if shouldTriggerFall(drop) then
				GroundSlamVFX.PlayFromCharacter(character, drop, isLocal)
			end
		end
	end))

	table.insert(conns, character.Destroying:Connect(unbind))
	table.insert(conns, character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			unbind()
		end
	end))

	return unbind
end

function GroundSlamVFX.Start(): () -> ()
	if started then
		return function() end
	end
	started = true

	local localPlayer = Players.LocalPlayer
	local connsByPlayer: { [Player]: { RBXScriptConnection } } = {}
	local charUnbinds: { [Model]: () -> () } = {}

	local function unbindChar(char: Model)
		local fn = charUnbinds[char]
		if fn then
			charUnbinds[char] = nil
			fn()
		end
	end

	local function bindChar(player: Player, char: Model)
		unbindChar(char)
		charUnbinds[char] = GroundSlamVFX.BindCharacter(char, player == localPlayer)
	end

	local function unwatchPlayer(player: Player)
		local list = connsByPlayer[player]
		if list then
			connsByPlayer[player] = nil
			for _, c in list do
				c:Disconnect()
			end
		end
		if player.Character then
			unbindChar(player.Character)
		end
	end

	local function watchPlayer(player: Player)
		unwatchPlayer(player)
		local list: { RBXScriptConnection } = {}
		table.insert(list, player.CharacterAdded:Connect(function(char: Model)
			task.spawn(bindChar, player, char)
		end))
		table.insert(list, player.CharacterRemoving:Connect(unbindChar))
		connsByPlayer[player] = list
		if player.Character then
			task.spawn(bindChar, player, player.Character)
		end
	end

	local addedConn = Players.PlayerAdded:Connect(watchPlayer)
	local removingConn = Players.PlayerRemoving:Connect(unwatchPlayer)
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end

	return function()
		started = false
		addedConn:Disconnect()
		removingConn:Disconnect()
		for p in connsByPlayer do
			unwatchPlayer(p)
		end
		for char in charUnbinds do
			unbindChar(char)
		end
		GroundSlamVFX.Clear()
	end
end

function GroundSlamVFX.Clear()
	for i = #activeTasks, 1, -1 do
		local item = activeTasks[i]
		table.remove(activeTasks, i)
		pcall(item.cleanup)
	end
	activeSlamCount = 0
	disconnectIfIdle()
end

-- ================================================================ Load-Time Self-Check
assert(CONFIG.MinFallHeight == 20, "MinFallHeight must be 20 studs")
assert(CONFIG.CullDistance > CONFIG.LodDistance and CONFIG.LodDistance == 150, "Invalid culling distances")
assert(not shouldTriggerFall(19.9) and not shouldTriggerFall(20) and shouldTriggerFall(20.1), "Fall threshold invariant failed")
assert(expOut(0, 7.2) == 0 and expOut(1, 7.2) == 1 and expOut(0.2, 7.2) > 0.7, "Exponential ease curve invariant failed")
assert(surfaceCFrame(Vector3.zero, Vector3.yAxis).UpVector:Dot(Vector3.yAxis) > 0.999, "Surface CFrame basis invariant failed")

return GroundSlamVFX
