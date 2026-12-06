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

	-- Debris safety net guarantees zero leaked instances even on unexpected termination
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

-- ================================================================ Procedural Visual Layers
-- 1. Dynamic Ground Shockwave (hollow segmented ring with sharp exponential expansion)
local function spawnShockwaveRing(
	groundCF: CFrame,
	startR: number,
	endR: number,
	startThick: number,
	endThick: number,
	duration: number,
	color: Color3,
	material: Enum.Material,
	startTrans: number,
	segCount: number,
	liftY: number
): () -> ()
	local model = Instance.new("Model")
	model.Name = "ShockwaveRing"
	local segs: { Part } = table.create(segCount)
	local angles: { number } = table.create(segCount)
	local chordRatio = 2 * math.tan(math.pi / segCount) * 1.06

	for i = 1, segCount do
		local a = ((i - 1) / segCount) * TWO_PI
		angles[i] = a
		local p = makePart("RingSeg", Vector3.new(startR * chordRatio, startThick, startThick), color, material, startTrans)
		p.Parent = model
		segs[i] = p
	end
	model.Parent = getContainer()

	return scheduleTask(duration, model, function(_dt: number, t: number)
		local ease = expOut(t, 7.2)
		local r = startR + (endR - startR) * ease
		local thick = math.max(0.03, startThick + (endThick - startThick) * ease)
		local segLen = r * chordRatio
		local trans = startTrans + (1 - startTrans) * (t ^ 1.35)
		local ringBase = groundCF * CFrame.new(0, liftY * (0.35 + 0.65 * ease), 0)

		for i = 1, segCount do
			local seg = segs[i]
			seg.Size = Vector3.new(segLen, thick, thick)
			seg.Transparency = trans
			seg.CFrame = ringBase * CFrame.Angles(0, angles[i], 0) * CFrame.new(0, 0, r)
		end
		return false
	end)
end

-- 2. Radial Debris & Blocky Dust Puffs (360-deg outward throw with gravity, drag & floor bounce)
local function spawnRadialDebris(
	groundCF: CFrame,
	sample: FloorSample,
	scale: number,
	quality: number,
	onDone: () -> ()
): () -> ()
	local puffCount = math.max(4, math.floor(11 * quality))
	local chunkCount = math.max(2, math.floor(7 * quality))
	local total = puffCount + chunkCount

	local model = Instance.new("Model")
	model.Name = "ImpactDebris"
	local items: { DebrisItem } = table.create(total)

	for i = 1, puffCount do
		local a = (i / puffCount) * TWO_PI + (math.random() - 0.5) * 0.35
		local radDir = groundCF:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		local sz = (0.72 + math.random() * 0.52) * scale
		local col = if i % 3 == 0 then sample.shockColor else sample.dustColor
		local p = makePart("DustPuff", Vector3.new(sz, sz, sz), col, Enum.Material.SmoothPlastic, 0.14, Enum.PartType.Block)
		p.Parent = model

		items[i] = {
			part = p,
			pos = sample.position + radDir * (1.35 * scale) + sample.normal * (0.45 + math.random() * 0.4),
			vel = radDir * ((17 + math.random() * 11) * scale) + sample.normal * ((5.5 + math.random() * 6.5) * scale),
			rot = CFrame.Angles(math.random() * TWO_PI, math.random() * TWO_PI, math.random() * TWO_PI),
			rotVel = Vector3.new((math.random() - 0.5) * 8, (math.random() - 0.5) * 8, (math.random() - 0.5) * 8),
			startSize = sz,
			endSize = sz * 1.9,
			drag = 5.0,
			gravityY = -14,
			startTrans = 0.14,
			isChunk = false,
		}
	end

	local chunkCol = sample.floorColor:Lerp(sample.crackColor, 0.32)
	for j = 1, chunkCount do
		local a = (j / chunkCount) * TWO_PI + (math.random() - 0.5) * 0.45
		local radDir = groundCF:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		local sz = (0.36 + math.random() * 0.32) * scale
		local p = makePart("FloorChunk", Vector3.new(sz, sz * 0.8, sz), chunkCol, Enum.Material.SmoothPlastic, 0.04, Enum.PartType.Block)
		p.Parent = model

		items[puffCount + j] = {
			part = p,
			pos = sample.position + radDir * (1.15 * scale) + sample.normal * 0.35,
			vel = radDir * ((14 + math.random() * 12) * scale) + sample.normal * ((14 + math.random() * 10) * scale),
			rot = CFrame.Angles(math.random() * TWO_PI, math.random() * TWO_PI, math.random() * TWO_PI),
			rotVel = Vector3.new((math.random() - 0.5) * 16, (math.random() - 0.5) * 16, (math.random() - 0.5) * 16),
			startSize = sz,
			endSize = sz * 0.45,
			drag = 1.8,
			gravityY = -58,
			startTrans = 0.04,
			isChunk = true,
		}
	end

	model.Parent = getContainer()

	return scheduleTask(CONFIG.DebrisDuration, model, function(dt: number, t: number)
		local sizeEase = 1 - (1 - t) ^ 2
		local transAlpha = t ^ 1.45

		for _, item in items do
			item.vel *= math.exp(-item.drag * dt)
			item.vel += Vector3.new(0, item.gravityY * dt, 0)
			item.pos += item.vel * dt

			local s = item.startSize + (item.endSize - item.startSize) * sizeEase
			if item.isChunk then
				local heightAbove = (item.pos - sample.position):Dot(sample.normal)
				if heightAbove < s * 0.4 then
					item.pos += sample.normal * (s * 0.4 - heightAbove)
					local vn = item.vel:Dot(sample.normal)
					if vn < 0 then
						item.vel = (item.vel - sample.normal * vn) * 0.65 - sample.normal * (vn * 0.30)
					end
				end
			end

			item.rot *= CFrame.Angles(item.rotVel.X * dt, item.rotVel.Y * dt, item.rotVel.Z * dt)
			item.part.Size = if item.isChunk then Vector3.new(s, s * 0.78, s) else Vector3.new(s, s, s)
			item.part.Transparency = item.startTrans + (1 - item.startTrans) * transAlpha
			item.part.CFrame = CFrame.new(item.pos) * item.rot
		end
		return false
	end, onDone)
end

-- 3. Impact Crack Crater (procedural thin flat radial lines + angled forks, ~0.5s smooth fade)
local function spawnCrackCrater(groundCF: CFrame, crackColor: Color3, scale: number, quality: number): () -> ()
	local rayCount = math.max(5, math.floor(9 * quality))
	local includeForks = quality >= 0.72
	local model = Instance.new("Model")
	model.Name = "ImpactCrater"
	local cracks: { CrackItem } = {}

	for i = 1, rayCount do
		local a = (i / rayCount) * TWO_PI + (math.random() - 0.5) * 0.34
		local maxLen = (3.4 + math.random() * 2.8) * scale
		local width = (0.20 + math.random() * 0.12) * scale
		local startDist = 0.75 * scale
		local originLocal = Vector3.new(math.sin(a) * startDist, 0.035, math.cos(a) * startDist)

		local p = makePart("CrackRay", Vector3.new(width, 0.05, 0.4), crackColor, Enum.Material.SmoothPlastic, 0.16)
		p.Parent = model
		table.insert(cracks, {
			part = p,
			originLocal = originLocal,
			dirAngle = a,
			maxLen = maxLen,
			width = width,
			baseTrans = 0.16,
		})

		if includeForks and i % 2 == 0 then
			local forkDist = startDist + maxLen * (0.45 + math.random() * 0.2)
			local forkAngle = a + (if math.random() > 0.5 then 1 else -1) * (0.48 + math.random() * 0.3)
			local forkLen = maxLen * (0.42 + math.random() * 0.18)
			local forkWidth = width * 0.72
			local fp = makePart("CrackFork", Vector3.new(forkWidth, 0.05, 0.3), crackColor, Enum.Material.SmoothPlastic, 0.22)
			fp.Parent = model
			table.insert(cracks, {
				part = fp,
				originLocal = Vector3.new(math.sin(a) * forkDist, 0.032, math.cos(a) * forkDist),
				dirAngle = forkAngle,
				maxLen = forkLen,
				width = forkWidth,
				baseTrans = 0.22,
			})
		end
	end

	model.Parent = getContainer()

	return scheduleTask(CONFIG.CrackDuration, model, function(_dt: number, t: number)
		local growT = math.clamp(t / 0.14, 0, 1)
		local growEase = 1 - (1 - growT) ^ 3
		local fadeT = if t > 0.36 then (t - 0.36) / 0.64 else 0
		local fadeAlpha = fadeT ^ 1.35

		for _, c in cracks do
			local len = math.max(0.2, c.maxLen * (0.15 + 0.85 * growEase))
			local w = math.max(0.03, c.width * (1 - 0.35 * fadeAlpha))
			local dirLocal = Vector3.new(math.sin(c.dirAngle), 0, math.cos(c.dirAngle))
			local midLocal = c.originLocal + dirLocal * (len * 0.5)
			c.part.Size = Vector3.new(w, 0.05, len)
			c.part.Transparency = c.baseTrans + (1 - c.baseTrans) * fadeAlpha
			c.part.CFrame = groundCF * CFrame.new(midLocal) * CFrame.Angles(0, c.dirAngle, 0)
		end
		return false
	end)
end

-- 4. Upward Air / Dust Burst (zero-texture default ParticleEmitter burst along +Y)
local function emitUpwardDustBurst(sample: FloorSample, scale: number, quality: number)
	local count = math.max(6, math.floor(20 * quality))
	local holder = makePart("UpwardBurstAnchor", Vector3.new(0.2, 0.2, 0.2), sample.dustColor, Enum.Material.SmoothPlastic, 1)
	holder.CFrame = CFrame.new(sample.position + Vector3.new(0, 0.35, 0))
	holder.Parent = getContainer()

	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(20, 20)
	pe.Speed = NumberRange.new(24 * scale, 44 * scale)
	pe.Drag = 4.2
	pe.Acceleration = Vector3.new(0, -18, 0)
	pe.Lifetime = NumberRange.new(0.35, 0.65)
	pe.LightInfluence = 0.25
	pe.LightEmission = 0.18
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, sample.shockColor),
		ColorSequenceKeypoint.new(0.45, sample.dustColor),
		ColorSequenceKeypoint.new(1, sample.floorColor),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55 * scale),
		NumberSequenceKeypoint.new(0.35, 1.15 * scale),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.6, 0.48),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-110, 110)
	pe.Parent = holder

	pe:Emit(count)
	-- Destroy strictly after longest particle lifetime to avoid mid-air pop-out
	Debris:AddItem(holder, 0.65 + 0.35)
end

-- 5. Impact Micro-Flash (PointLight off torso, Shadows = false) + Optional Subtle Camera Thump (zero roll)
local function spawnImpactFlash(sample: FloorSample, scale: number, reducedMotion: boolean): () -> ()
	local model = Instance.new("Model")
	model.Name = "ImpactFlash"
	local anchor = makePart("FlashAnchor", Vector3.new(0.2, 0.2, 0.2), sample.shockColor, Enum.Material.SmoothPlastic, 1)
	anchor.CFrame = CFrame.new(sample.position + sample.normal * 1.8)
	anchor.Parent = model

	local startBrightness = if reducedMotion then 0.9 else 3.2 * scale
	local baseRange = 14 * scale
	local light = Instance.new("PointLight")
	light.Color = sample.shockColor
	light.Brightness = startBrightness
	light.Range = baseRange
	light.Shadows = false
	light.Parent = anchor

	model.Parent = getContainer()

	return scheduleTask(CONFIG.FlashDuration, model, function(_dt: number, t: number)
		local decay = (1 - t) ^ 2.2
		light.Brightness = startBrightness * decay
		light.Range = baseRange * (0.75 + 0.35 * (1 - t))
		return false
	end)
end

local function spawnMicroShake(humanoid: Humanoid, scale: number): () -> ()
	local prevOffset = Vector3.zero
	local amp = 0.55 * scale
	local phase = math.random() * TWO_PI

	return scheduleTask(CONFIG.ShakeDuration, nil, function(_dt: number, t: number)
		if not humanoid.Parent then
			return true
		end
		local trauma = (1 - t) ^ 2
		-- Subtle downward landing punch + small lateral tremor, zero camera roll
		local nextOffset = Vector3.new(
			math.sin(t * 42 + phase) * amp * 0.45 * trauma,
			-math.sin(t * math.pi) * amp * trauma,
			0
		)
		humanoid.CameraOffset = humanoid.CameraOffset - prevOffset + nextOffset
		prevOffset = nextOffset
		return false
	end, function()
		if humanoid.Parent then
			humanoid.CameraOffset -= prevOffset
		end
		prevOffset = Vector3.zero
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

	-- 1. Dynamic Ground Shockwave (primary crisp ring + secondary dust collar at full detail)
	table.insert(stops, spawnShockwaveRing(
		groundCF,
		1.5 * scale,
		11.5 * scale,
		0.44 * scale,
		0.04,
		CONFIG.ShockwaveDuration,
		sample.shockColor,
		ringMat,
		0.12,
		segCount,
		0.28
	))
	if quality >= 0.7 then
		table.insert(stops, spawnShockwaveRing(
			groundCF,
			1.1 * scale,
			8.0 * scale,
			0.56 * scale,
			0.06,
			CONFIG.ShockwaveDuration + 0.06,
			sample.dustColor,
			Enum.Material.SmoothPlastic,
			0.20,
			segCount,
			0.16
		))
	end

	-- 2. Radial Debris & Blocky Dust Puffs (longest layer; also releases concurrency slot)
	table.insert(stops, spawnRadialDebris(groundCF, sample, scale, quality, releaseSlot))

	-- 3. Impact Crack Crater (~0.5s fade)
	table.insert(stops, spawnCrackCrater(groundCF, sample.crackColor, scale, quality))

	-- 4. Upward Air / Dust Burst (+Y)
	emitUpwardDustBurst(sample, scale, quality)

	-- 5. Impact Micro-Flash & optional micro camera thump
	if opts.enableFlash ~= false and quality >= 0.45 then
		table.insert(stops, spawnImpactFlash(sample, scale, reducedMotion))
	end
	if opts.shakeHumanoid and opts.enableShake ~= false and not reducedMotion then
		table.insert(stops, spawnMicroShake(opts.shakeHumanoid, scale))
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

	-- Confirm solid floor right beneath the landing character so mid-air state glitches never spawn floating craters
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

-- Dedicated Air Stomp trigger: works at any fallDistance (scales 0.85x..1.70x) and prevents passive high-fall double-fire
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
-- shortcut: tracks peak Y via Humanoid.StateChanged without polling, so a mid-air velocity impulse that keeps Freefall keeps the original peak Y; upgrade to a light airborne tracker only if double-jump must reset fall height.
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

-- Convenience client auto-binder for LocalPlayer and all remote players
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
