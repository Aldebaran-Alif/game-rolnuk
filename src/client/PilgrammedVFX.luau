--!strict
-- Pilgrammed-inspired stylized R6 movement & combat VFX (client-only, texture-driven & pooled):
-- Uses 10 custom hand-painted transparent RGBA PNG sprites uploaded to Roblox Asset Server
-- (via PilgrammedVfxAssets): SlashCrescent, WindSwirlRing, WindStreak, CloudPuff, SparkFleck,
-- ParryStarburst, GlintStar, ShockwaveRing, BlockShield, GroundCrack.
-- Zero blocky Neon cubes, spheres, or 20-brick rings; pooled ParticleEmitters/Decal planes/Billboards,
-- single Heartbeat loop that disconnects when idle, Catch-Up Hit-Stop, and Nyquist Trauma^2 Camera Shake.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VfxAssets = require(script.Parent:WaitForChild("PilgrammedVfxAssets"))
local TEX = VfxAssets.Textures

local PilgrammedVFX = {}

local NEAR_CULL_DIST = 115
local FAR_CULL_DIST = 220
local TWO_PI = 2 * math.pi

local WHITE = Color3.fromRGB(248, 251, 255)
local WIND_TINT = Color3.fromRGB(218, 238, 255)
local DEFAULT_DUST = Color3.fromRGB(214, 212, 206)
local CREAM_SPARK = Color3.fromRGB(255, 246, 224)
local PEACH_GOLD = Color3.fromRGB(255, 212, 134)
local BLOCK_ORANGE = Color3.fromRGB(255, 184, 72)
local GUARD_CRIMSON = Color3.fromRGB(255, 84, 52)

-- Dedicated VFX container in Workspace (shared with pooled assets)
local function getContainer(): Folder
	return VfxAssets.GetContainer()
end

-- Distance & device quality factor (1 = full, 0.5 = mid/touch/reduced motion, 0 = culled)
local function getQualityAt(pos: Vector3, important: boolean): number
	local cam = workspace.CurrentCamera
	local scalar = VfxAssets.GetDeviceBudgetScalar()
	if not important and cam then
		local dist = (pos - cam.CFrame.Position).Magnitude
		if dist > FAR_CULL_DIST then
			return 0
		elseif dist > NEAR_CULL_DIST then
			scalar *= 0.52
		end
	end
	return math.clamp(scalar, 0, 1.0)
end

local function makeVfxPart(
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

local function sampleFloorColor(character: Model, root: BasePart): (Color3, Vector3)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, getContainer() }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -5.5, 0), params)
	if hit and hit.Instance and hit.Instance:IsA("BasePart") then
		local c = hit.Instance.Color:Lerp(DEFAULT_DUST, 0.56)
		return c, hit.Position
	end
	return DEFAULT_DUST, root.Position - Vector3.new(0, 3.0, 0)
end

-- ================================================================ Active Effect Runner (Single Heartbeat)
type EffectTask = {
	elapsed: number,
	duration: number,
	model: Model?,
	step: (dt: number, t: number, elapsed: number) -> boolean?,
	cleanup: () -> (),
}

local activeTasks: { EffectTask } = {}
local hbConn: RBXScriptConnection? = nil

local function stopLoopIfIdle()
	if #activeTasks == 0 and hbConn then
		hbConn:Disconnect()
		hbConn = nil
	end
end

local function ensureLoop()
	if hbConn then
		return
	end
	hbConn = RunService.Heartbeat:Connect(function(dt: number)
		local i = 1
		while i <= #activeTasks do
			local taskItem = activeTasks[i]
			taskItem.elapsed += dt
			local t = if taskItem.duration > 0 then math.clamp(taskItem.elapsed / taskItem.duration, 0, 1) else 0
			local ok, earlyDone = pcall(taskItem.step, dt, t, taskItem.elapsed)
			if (not ok) or earlyDone or (taskItem.duration > 0 and taskItem.elapsed >= taskItem.duration) then
				pcall(taskItem.cleanup)
				table.remove(activeTasks, i)
			else
				i += 1
			end
		end
		stopLoopIfIdle()
	end)
end

local function addTask(duration: number, model: Model?, step: (number, number, number) -> boolean?, onCleanup: (() -> ())?): () -> ()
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
	ensureLoop()

	return function()
		local idx = table.find(activeTasks, item)
		if idx then
			table.remove(activeTasks, idx)
		end
		cleanup()
		stopLoopIfIdle()
	end
end

-- ================================================================ Pooled Texture-Driven Primitives (Zero Neon Cubes!)
-- 1. Pooled Textured Particle Burst (SparkFleck, CloudPuff, WindStreak, GlintStar, etc.)
type BurstOpts = {
	texture: string,
	pos: Vector3,
	dir: Vector3?,
	count: number,
	color: ColorSequence,
	speed: NumberRange,
	size: NumberSequence,
	transparency: NumberSequence?,
	lifetime: NumberRange,
	spreadDeg: number,
	drag: number?,
	accel: Vector3?,
	lightEmission: number?,
	lightInfluence: number?,
	rotation: NumberRange?,
	rotSpeed: NumberRange?,
	orientation: Enum.ParticleOrientation?,
	squash: NumberSequence?,
	zOffset: number?,
}

local function emitPooledBurst(opts: BurstOpts)
	if opts.count <= 0 then
		return
	end
	local item = VfxAssets.AcquireAnchor()
	local dir = opts.dir or Vector3.yAxis
	local unitDir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.yAxis
	item.part.CFrame = CFrame.lookAt(opts.pos, opts.pos + unitDir)

	local pe = item.emitter
	pe.Texture = opts.texture
	pe.Color = opts.color
	pe.Speed = opts.speed
	pe.Size = opts.size
	pe.Transparency = opts.transparency or NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.65, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = opts.lifetime
	pe.SpreadAngle = Vector2.new(opts.spreadDeg, opts.spreadDeg)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Drag = opts.drag or 5.5
	pe.Acceleration = opts.accel or Vector3.zero
	pe.LightEmission = opts.lightEmission or 0.35
	pe.LightInfluence = opts.lightInfluence or 0.15
	pe.Orientation = opts.orientation or Enum.ParticleOrientation.FacingCamera
	pe.Rotation = opts.rotation or NumberRange.new(0, 360)
	pe.RotSpeed = opts.rotSpeed or NumberRange.new(-140, 140)
	pe.Squash = opts.squash or NumberSequence.new(0)
	pe.ZOffset = opts.zOffset or 0.2

	pe:Emit(opts.count)
	task.delay(opts.lifetime.Max + 0.15, function()
		VfxAssets.ReleaseAnchor(item)
	end)
end

-- Legacy helper wrapper (kept for Magic Orb / Consume callers below) upgraded to crisp SparkFleck PNG!
local function emitSparkBurst(
	pos: Vector3,
	dir: Vector3,
	count: number,
	color: Color3,
	speedRange: NumberRange,
	sizeStart: number,
	lifetime: NumberRange,
	spreadDeg: number,
	lightInfluence: number
)
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = pos,
		dir = dir,
		count = count,
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.35, color),
			ColorSequenceKeypoint.new(1, color),
		}),
		speed = speedRange,
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, sizeStart * 1.1),
			NumberSequenceKeypoint.new(0.5, sizeStart * 0.75),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = lifetime,
		spreadDeg = spreadDeg,
		drag = 6.2,
		lightEmission = if lightInfluence == 0 then 0.65 else 0.18,
		lightInfluence = lightInfluence,
	})
end

-- 2. Pooled Textured Plane (replaces old 20-part Neon octagon ring & rigid slash arcs!)
-- Texture lies flat on local XZ plane (Normal = local +Y). Smooth spin + cubic ease-out expand + clean fade.
local function spawnTexturedPlane(
	texture: string,
	cf: CFrame,
	startSize: number,
	endSize: number,
	duration: number,
	color: Color3,
	startTrans: number,
	spinSpeedRad: number?,
	driftPerSec: Vector3?,
	followRoot: BasePart?,
	followOffset: CFrame?
)
	local item = VfxAssets.AcquirePlane()
	local part = item.part
	local topImg = item.topImg
	local botImg = item.botImg
	topImg.Image = texture
	botImg.Image = texture
	topImg.ImageColor3 = color
	botImg.ImageColor3 = color
	topImg.ImageTransparency = startTrans
	botImg.ImageTransparency = startTrans
	part.Size = Vector3.new(startSize, 0.05, startSize)
	part.CFrame = cf

	local spin = spinSpeedRad or 0
	local drift = driftPerSec or Vector3.zero
	local relOff = followOffset or CFrame.identity

	addTask(duration, nil, function(_dt: number, t: number, elapsed: number)
		local ease = 1 - (1 - t) ^ 3
		local sz = math.max(0.1, startSize + (endSize - startSize) * ease)
		local trans = startTrans + (1 - startTrans) * (t ^ 1.35)
		local baseCF: CFrame
		if followRoot and followRoot.Parent then
			baseCF = CFrame.new(followRoot.Position) * relOff
		else
			baseCF = cf + drift * elapsed
		end
		part.Size = Vector3.new(sz, 0.05, sz)
		part.CFrame = baseCF * CFrame.Angles(0, spin * elapsed, 0)
		topImg.ImageTransparency = trans
		botImg.ImageTransparency = trans
		return false
	end, function()
		VfxAssets.ReleasePlane(item)
	end)
end

-- Legacy signature wrapper (kept for Magic Orb callers below) routed cleanly to textured ShockwaveRing/WindSwirlRing plane!
local function spawnHollowRing(
	cf: CFrame,
	startRadius: number,
	endRadius: number,
	_startThick: number,
	_endThick: number,
	duration: number,
	color: Color3,
	_material: Enum.Material,
	startTrans: number,
	driftPerSec: Vector3?
)
	spawnTexturedPlane(
		TEX.ShockwaveRing,
		cf,
		startRadius * 2.0,
		endRadius * 2.0,
		duration,
		color,
		math.clamp(startTrans, 0, 0.9),
		1.8,
		driftPerSec
	)
end

-- 3. Pooled Camera-Facing Textured Billboard Sprite (ParryStarburst, GlintStar, Contact Flash!)
local function spawnBillboardFlash(
	texture: string,
	posOrPart: Vector3 | BasePart,
	localOffset: Vector3?,
	startSize: number,
	peakSize: number,
	duration: number,
	color: Color3,
	rotSpeedDeg: number?,
	alwaysOnTop: boolean?
)
	local item = VfxAssets.AcquireBillboard()
	local part = item.part
	local bb = item.gui
	local img = item.img
	img.Image = texture
	img.ImageColor3 = color
	img.ImageTransparency = 0
	img.Rotation = math.random(-25, 25)
	bb.AlwaysOnTop = alwaysOnTop == true
	bb.Brightness = 2.6
	bb.Size = UDim2.fromScale(startSize, startSize)

	local initPos = if typeof(posOrPart) == "Vector3"
		then posOrPart
		elseif localOffset then (posOrPart :: BasePart).CFrame:PointToWorldSpace(localOffset)
		else (posOrPart :: BasePart).Position
	part.CFrame = CFrame.new(initPos)

	local rSpd = rotSpeedDeg or 48
	local startRot = img.Rotation

	addTask(duration, nil, function(_dt: number, t: number)
		if typeof(posOrPart) ~= "Vector3" then
			local bp = posOrPart :: BasePart
			if not bp.Parent then
				return true
			end
			local p = if localOffset then bp.CFrame:PointToWorldSpace(localOffset) else bp.Position
			part.CFrame = CFrame.new(p)
		end
		local pulse = math.sin(math.pi * math.min(1, t * 1.15))
		local sz = startSize + (peakSize - startSize) * pulse
		bb.Size = UDim2.fromScale(sz, sz)
		img.Rotation = startRot + rSpd * t
		img.ImageTransparency = math.clamp(t ^ 1.45, 0, 1)
		return false
	end, function()
		VfxAssets.ReleaseBillboard(item)
	end)
end

-- 4. Velocity-Aligned Tapered Wind Streaks (matches Video 2 00:05 silky white speed lines!)
local function emitWindStreaks(
	pos: Vector3,
	flowDir: Vector3,
	count: number,
	color: Color3,
	speedRange: NumberRange,
	sizeVal: number,
	lifetime: NumberRange,
	spreadDeg: number
)
	emitPooledBurst({
		texture = TEX.WindStreak,
		pos = pos,
		dir = flowDir,
		count = count,
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.55, color),
			ColorSequenceKeypoint.new(1, WIND_TINT),
		}),
		speed = speedRange,
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, sizeVal),
			NumberSequenceKeypoint.new(0.65, sizeVal * 0.72),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(0.55, 0.42),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = lifetime,
		spreadDeg = spreadDeg,
		drag = 3.2,
		lightEmission = 0.65,
		lightInfluence = 0,
		orientation = Enum.ParticleOrientation.VelocityParallel,
		rotation = NumberRange.new(0, 0),
		rotSpeed = NumberRange.new(0, 0),
		squash = NumberSequence.new(0.55),
	})
end

-- Legacy PuffData type kept for Magic Orb / Consume code below
type PuffData = {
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
}

local function spawnPuffCluster(puffs: { PuffData }, duration: number)
	if #puffs == 0 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "PuffCluster"
	for _, d in puffs do
		d.part.CFrame = CFrame.new(d.pos) * d.rot
		d.part.Parent = model
	end
	model.Parent = getContainer()

	addTask(duration, model, function(dt: number, t: number)
		local ease = 1 - (1 - t) ^ 2
		local transAlpha = t ^ 1.5
		for _, d in puffs do
			d.vel *= math.exp(-d.drag * dt)
			d.vel += Vector3.new(0, d.gravityY * dt, 0)
			d.pos += d.vel * dt
			d.rot *= CFrame.Angles(d.rotVel.X * dt, d.rotVel.Y * dt, d.rotVel.Z * dt)
			local s = d.startSize + (d.endSize - d.startSize) * ease
			d.part.Size = Vector3.new(s, s, s)
			d.part.Transparency = d.startTrans + (1 - d.startTrans) * transAlpha
			d.part.CFrame = CFrame.new(d.pos) * d.rot
		end
		return false
	end)
end

-- Textured painterly SparkFleck motes (replaces old 3D Neon cube spawner!)
local function spawnSquareMotes(
	origin: Vector3,
	count: number,
	minSize: number,
	maxSize: number,
	speedMin: number,
	speedMax: number,
	dur: number,
	hotCol: Color3,
	mainCol: Color3,
	accentCol: Color3,
	biasVel: Vector3?,
	_flatHorizontal: boolean?,
	gravityY: number?
)
	if count <= 0 then
		return
	end
	local avgSz = (minSize + maxSize) * 0.72
	local bias = biasVel or Vector3.zero
	local dir = if bias.Magnitude > 1e-3 then bias.Unit else Vector3.yAxis
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = origin,
		dir = dir,
		count = count,
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hotCol),
			ColorSequenceKeypoint.new(0.45, mainCol),
			ColorSequenceKeypoint.new(1, accentCol),
		}),
		speed = NumberRange.new(speedMin, speedMax),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, avgSz),
			NumberSequenceKeypoint.new(0.6, avgSz * 0.72),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(dur * 0.65, dur),
		spreadDeg = if bias.Magnitude > 1e-3 then 72 else 180,
		drag = 5.2,
		accel = Vector3.new(0, gravityY or -6, 0),
		lightEmission = 0.45,
		lightInfluence = 0.25,
	})
end

-- ================================================================ 1. Roll / Side Dash VFX (Clean subtle low foot wind wisps & faint heel dust — ZERO rings!)
function PilgrammedVFX.PlayRollDash(character: Model, root: BasePart, moveDir: Vector3, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local dir = Vector3.new(moveDir.X, 0, moveDir.Z)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local back = -dir
	local floorColor, floorPos = sampleFloorColor(character, root)
	local footPos = floorPos + Vector3.new(0, 0.24, 0)

	-- 1. Subtle small wind wisps hugging the feet at takeoff
	emitPooledBurst({
		texture = TEX.WindStreak,
		pos = footPos + Vector3.new(0, 0.12, 0),
		dir = (back + Vector3.new(0, 0.12, 0)).Unit,
		count = math.max(3, math.floor(5 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.6, WIND_TINT),
			ColorSequenceKeypoint.new(1, WIND_TINT),
		}),
		speed = NumberRange.new(9, 16),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(0.55, 0.20),
			NumberSequenceKeypoint.new(1, 0),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(0.65, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.14, 0.22),
		spreadDeg = 28,
		drag = 5.5,
		accel = Vector3.new(0, 0.6, 0),
		orientation = Enum.ParticleOrientation.VelocityParallel,
		lightEmission = 0.25,
		lightInfluence = 0.25,
	})

	-- 2. Light, low-to-ground heel dust puffs (delicate, clean, never blocks the silhouette)
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = footPos,
		dir = (back + Vector3.new(0, 0.20, 0)).Unit,
		count = math.max(2, math.floor(4 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, floorColor:Lerp(WHITE, 0.60)),
			ColorSequenceKeypoint.new(1, floorColor:Lerp(WHITE, 0.35)),
		}),
		speed = NumberRange.new(3.5, 8.0),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(0.5, 0.56),
			NumberSequenceKeypoint.new(1, 0.14),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42),
			NumberSequenceKeypoint.new(0.65, 0.76),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.18, 0.30),
		spreadDeg = 34,
		drag = 5.2,
		accel = Vector3.new(0, 1.0, 0),
		lightEmission = 0.04,
		lightInfluence = 0.55,
	})

	-- 3. Delicate trailing foot wind wisps & tiny dust flecks hugging the ground during the roll
	local wispAcc = 0
	local dustAcc = 0
	addTask(0.24, nil, function(dt: number)
		if not (character.Parent and root.Parent) then
			return true
		end
		wispAcc += dt
		if wispAcc >= 0.075 then
			wispAcc = 0
			local _, fPos = sampleFloorColor(character, root)
			emitPooledBurst({
				texture = TEX.WindStreak,
				pos = fPos + Vector3.new(0, 0.26, 0),
				dir = (back + Vector3.new(0, 0.08, 0)).Unit,
				count = math.max(1, math.floor(2 * q)),
				color = ColorSequence.new(WHITE, WIND_TINT),
				speed = NumberRange.new(8, 14),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.26),
					NumberSequenceKeypoint.new(1, 0),
				}),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.40),
					NumberSequenceKeypoint.new(1, 1),
				}),
				lifetime = NumberRange.new(0.12, 0.18),
				spreadDeg = 22,
				drag = 5.4,
				orientation = Enum.ParticleOrientation.VelocityParallel,
				lightEmission = 0.20,
				lightInfluence = 0.25,
			})
		end
		dustAcc += dt
		if dustAcc >= 0.11 and q >= 0.65 then
			dustAcc = 0
			local fCol, fPos = sampleFloorColor(character, root)
			emitPooledBurst({
				texture = TEX.CloudPuff,
				pos = fPos + Vector3.new(0, 0.20, 0),
				dir = (back + Vector3.new(0, 0.18, 0)).Unit,
				count = 1,
				color = ColorSequence.new(fCol:Lerp(WHITE, 0.55), fCol),
				speed = NumberRange.new(2.5, 5.5),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.24),
					NumberSequenceKeypoint.new(0.5, 0.44),
					NumberSequenceKeypoint.new(1, 0.10),
				}),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.48),
					NumberSequenceKeypoint.new(1, 1),
				}),
				lifetime = NumberRange.new(0.16, 0.26),
				spreadDeg = 30,
				drag = 5.0,
				lightEmission = 0.03,
				lightInfluence = 0.55,
			})
		end
		return false
	end)
end

-- ================================================================ 2. Continuous Air Dive VFX (Video 2 00:05!)
local activeDiveStops: { [Model]: () -> () } = {}

function PilgrammedVFX.StopDive(character: Model, playLandingBurst: boolean, root: BasePart?, important: boolean?)
	local stopFn = activeDiveStops[character]
	if stopFn then
		activeDiveStops[character] = nil
		stopFn()
	end
	if playLandingBurst and root and character.Parent then
		PilgrammedVFX.PlayDiveLand(character, root, important == true)
	end
end

function PilgrammedVFX.StartDive(character: Model, root: BasePart, moveDir: Vector3, important: boolean)
	PilgrammedVFX.StopDive(character, false)

	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local dir = Vector3.new(moveDir.X, 0, moveDir.Z)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local back = -dir

	-- 1. Staggered painterly WindSwirlRing launch rings + crisp cartoon CloudPuff kickoff burst (Video 2 00:05!)
	local ringCF = CFrame.lookAt(root.Position, root.Position + dir) * CFrame.Angles(math.rad(90), 0, 0)
	spawnTexturedPlane(TEX.WindSwirlRing, ringCF, 2.2, 8.2, 0.28, WHITE, 0.12, 5.2, back * 6)
	task.delay(0.055, function()
		if root.Parent then
			local ringCF2 = CFrame.lookAt(root.Position, root.Position + dir) * CFrame.Angles(math.rad(90), 0, 0)
			spawnTexturedPlane(TEX.WindSwirlRing, ringCF2, 1.6, 6.2, 0.24, WIND_TINT, 0.22, -4.8, back * 4)
		end
	end)

	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = root.Position + back * 0.6,
		dir = back,
		count = math.max(5, math.floor(9 * q)),
		color = ColorSequence.new(WHITE, WIND_TINT),
		speed = NumberRange.new(8, 18),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.85),
			NumberSequenceKeypoint.new(0.45, 1.85),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.10),
			NumberSequenceKeypoint.new(0.60, 0.48),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.28, 0.46),
		spreadDeg = 35,
		drag = 4.2,
		lightEmission = 0.14,
		lightInfluence = 0.30,
	})
	emitWindStreaks(root.Position, back, math.max(4, math.floor(7 * q)), WHITE, NumberRange.new(20, 34), 0.95, NumberRange.new(0.18, 0.28), 26)

	-- 2. Dual sleek textured WindStreak Trails + continuous billowing cartoon CloudPuff stream behind feet!
	local cleanupObjs: { Instance } = {}
	local function attachRibbon(offsetX: number)
		local a0 = Instance.new("Attachment")
		a0.Name = "DiveTrailA0"
		a0.Position = Vector3.new(offsetX, 0.26, 0.2)
		a0.Parent = root

		local a1 = Instance.new("Attachment")
		a1.Name = "DiveTrailA1"
		a1.Position = Vector3.new(offsetX, -0.26, 0.2)
		a1.Parent = root

		local trail = Instance.new("Trail")
		trail.Name = "DiveWindTrail"
		trail.Texture = TEX.WindStreak
		trail.TextureMode = Enum.TextureMode.Stretch
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.28
		trail.MinLength = 0.05
		trail.FaceCamera = true
		trail.LightInfluence = 0
		trail.LightEmission = 0.50
		trail.Color = ColorSequence.new(WHITE, WIND_TINT)
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.20),
			NumberSequenceKeypoint.new(0.6, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = root

		table.insert(cleanupObjs, trail)
		table.insert(cleanupObjs, a0)
		table.insert(cleanupObjs, a1)
	end
	attachRibbon(1.15)
	attachRibbon(-1.15)

	-- Continuous billowing CloudPuff & silky WindStreak emitters attached to HRP while diving!
	local cloudAtt = Instance.new("Attachment")
	cloudAtt.Name = "DiveCloudAtt"
	cloudAtt.Position = Vector3.new(0, -0.35, 1.35)
	cloudAtt.Parent = root
	local cloudEmitter = Instance.new("ParticleEmitter")
	cloudEmitter.Name = "DiveCloudStream"
	cloudEmitter.Texture = TEX.CloudPuff
	cloudEmitter.Rate = math.max(10, math.floor(18 * q))
	cloudEmitter.Lifetime = NumberRange.new(0.24, 0.42)
	cloudEmitter.Speed = NumberRange.new(3, 8)
	cloudEmitter.SpreadAngle = Vector2.new(28, 28)
	cloudEmitter.EmissionDirection = Enum.NormalId.Back
	cloudEmitter.Drag = 4.5
	cloudEmitter.LightEmission = 0.14
	cloudEmitter.LightInfluence = 0.30
	cloudEmitter.Color = ColorSequence.new(WHITE, WIND_TINT)
	cloudEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.35, 1.45),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	cloudEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.6, 0.52),
		NumberSequenceKeypoint.new(1, 1),
	})
	cloudEmitter.Rotation = NumberRange.new(0, 360)
	cloudEmitter.RotSpeed = NumberRange.new(-90, 90)
	cloudEmitter.Parent = cloudAtt
	table.insert(cleanupObjs, cloudEmitter)
	table.insert(cleanupObjs, cloudAtt)

	local streakAcc = 0
	local stopTask = addTask(0, nil, function(dt: number)
		if not (character.Parent and root.Parent) then
			return true
		end
		streakAcc += dt
		local interval = if q >= 0.75 then 0.065 else 0.11
		if streakAcc >= interval then
			streakAcc = 0
			local vel = root.AssemblyLinearVelocity
			local flowBack = if vel.Magnitude > 4 then -vel.Unit else back
			emitWindStreaks(
				root.Position + Vector3.new((math.random() - 0.5) * 2.2, (math.random() - 0.5) * 1.4, (math.random() - 0.5) * 1.2),
				flowBack,
				2,
				WHITE,
				NumberRange.new(18, 30),
				0.82,
				NumberRange.new(0.14, 0.22),
				12
			)
		end
		return false
	end, function()
		for _, obj in cleanupObjs do
			if obj:IsA("Trail") or obj:IsA("ParticleEmitter") then
				obj.Enabled = false
			end
			Debris:AddItem(obj, 0.45)
		end
	end)

	activeDiveStops[character] = stopTask
end

function PilgrammedVFX.PlayDiveLand(character: Model, root: BasePart, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local floorColor, floorPos = sampleFloorColor(character, root)
	local groundCF = CFrame.new(floorPos + Vector3.new(0, 0.14, 0))

	-- Crisp textured ShockwaveRing + billowing floor CloudPuff ring + SparkFleck chips
	spawnTexturedPlane(TEX.ShockwaveRing, groundCF, 2.2, 9.6, 0.30, floorColor:Lerp(WHITE, 0.62), 0.16, 2.0)
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = floorPos + Vector3.new(0, 0.35, 0),
		dir = Vector3.yAxis,
		count = math.max(6, math.floor(12 * q)),
		color = ColorSequence.new(WHITE, floorColor),
		speed = NumberRange.new(10, 22),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.4, 1.75),
			NumberSequenceKeypoint.new(1, 0.3),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(0.65, 0.52),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.28, 0.46),
		spreadDeg = 78,
		drag = 5.4,
		accel = Vector3.new(0, -5, 0),
		lightEmission = 0.08,
		lightInfluence = 0.45,
	})
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = floorPos + Vector3.new(0, 0.35, 0),
		dir = Vector3.yAxis,
		count = math.max(5, math.floor(10 * q)),
		color = ColorSequence.new(WHITE, floorColor),
		speed = NumberRange.new(11, 22),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.36),
			NumberSequenceKeypoint.new(0.6, 0.24),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.26, 0.42),
		spreadDeg = 75,
		drag = 4.2,
		accel = Vector3.new(0, -24, 0),
		lightEmission = 0.15,
		lightInfluence = 0.45,
	})
	if important then
		VfxAssets.TriggerCameraShake(0.22, floorPos, 80)
	end
end

-- ================================================================ 3. Double Jump / Wall Jump VFX
function PilgrammedVFX.PlayDoubleJump(character: Model, root: BasePart, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local feetPos = root.Position - Vector3.new(0, 2.4, 0)

	-- Signature Pilgrammed Jumpmaster twin painterly WindSwirlRings under feet + crisp CloudPuff & upward WindStreaks!
	spawnTexturedPlane(TEX.WindSwirlRing, CFrame.new(feetPos), 1.8, 7.6, 0.28, WHITE, 0.12, 4.8, Vector3.new(0, -1.2, 0))
	task.delay(0.05, function()
		if character.Parent and root.Parent then
			spawnTexturedPlane(TEX.WindSwirlRing, CFrame.new(feetPos + Vector3.new(0, 0.35, 0)), 1.3, 5.4, 0.24, WIND_TINT, 0.22, -4.2, Vector3.new(0, -0.5, 0))
		end
	end)

	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = feetPos + Vector3.new(0, 0.2, 0),
		dir = -Vector3.yAxis,
		count = math.max(5, math.floor(8 * q)),
		color = ColorSequence.new(WHITE, WIND_TINT),
		speed = NumberRange.new(7, 15),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.65),
			NumberSequenceKeypoint.new(0.4, 1.55),
			NumberSequenceKeypoint.new(1, 0.3),
		}),
		lifetime = NumberRange.new(0.24, 0.40),
		spreadDeg = 76,
		drag = 5.2,
		lightEmission = 0.16,
		lightInfluence = 0.25,
	})
	emitWindStreaks(root.Position - Vector3.new(0, 0.8, 0), Vector3.yAxis, math.max(3, math.floor(5 * q)), WHITE, NumberRange.new(16, 26), 0.78, NumberRange.new(0.16, 0.24), 24)
end

-- ================================================================ 4. Combat Dodge / Dash Telegraph VFX (Clean subtle foot wind wisps — ZERO rings!)
function PilgrammedVFX.PlayDodgeFlash(character: Model, root: BasePart, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end
	local floorColor, floorPos = sampleFloorColor(character, root)
	local footPos = floorPos + Vector3.new(0, 0.25, 0)
	local windTint = Color3.fromRGB(228, 244, 255)
	emitPooledBurst({
		texture = TEX.WindStreak,
		pos = footPos,
		dir = Vector3.new(0, 0.2, 0),
		count = math.max(3, math.floor(5 * q)),
		color = ColorSequence.new(WHITE, windTint),
		speed = NumberRange.new(6, 12),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.30),
			NumberSequenceKeypoint.new(0.6, 0.16),
			NumberSequenceKeypoint.new(1, 0),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.14, 0.22),
		spreadDeg = 85,
		drag = 5.5,
		orientation = Enum.ParticleOrientation.VelocityParallel,
		lightEmission = 0.28,
		lightInfluence = 0.25,
	})
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = footPos,
		dir = Vector3.new(0, 0.35, 0),
		count = math.max(2, math.floor(3 * q)),
		color = ColorSequence.new(WHITE, floorColor:Lerp(WHITE, 0.5)),
		speed = NumberRange.new(3, 7),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24),
			NumberSequenceKeypoint.new(0.5, 0.46),
			NumberSequenceKeypoint.new(1, 0.12),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.44),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.16, 0.24),
		spreadDeg = 75,
		drag = 5.2,
		lightEmission = 0.05,
		lightInfluence = 0.50,
	})
end

function PilgrammedVFX.PlayHitSparks(pos: Vector3, important: boolean)
	local q = getQualityAt(pos, important)
	if q <= 0 then
		return
	end
	-- Authentic Pilgrammed Video 1 (00:00): crisp painterly white/cream/peach SparkFleck burst + tight GlintStar flash + subtle ShockwaveRing!
	spawnBillboardFlash(TEX.GlintStar, pos, nil, 0.9, if important then 3.2 else 2.4, 0.16, CREAM_SPARK, 65, false)
	spawnTexturedPlane(
		TEX.ShockwaveRing,
		CFrame.new(pos) * CFrame.Angles(math.random() * 2, math.random() * 2, math.random() * 2),
		1.0,
		if important then 5.2 else 3.8,
		0.18,
		PEACH_GOLD,
		0.18,
		2.5
	)
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = pos,
		count = math.max(7, math.floor((if important then 14 else 9) * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.45, CREAM_SPARK),
			ColorSequenceKeypoint.new(1, PEACH_GOLD),
		}),
		speed = NumberRange.new(14, 30),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.44),
			NumberSequenceKeypoint.new(0.55, 0.30),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.18, 0.34),
		spreadDeg = 180,
		drag = 5.8,
		accel = Vector3.new(0, -8, 0),
		lightEmission = 0.72,
		lightInfluence = 0,
	})
	emitWindStreaks(pos, Vector3.yAxis, math.max(3, math.floor(6 * q)), PEACH_GOLD, NumberRange.new(16, 28), 0.56, NumberRange.new(0.12, 0.20), 180)

	if important then
		VfxAssets.TriggerCameraShake(0.28, pos, 90)
		VfxAssets.TriggerHitStop(0.45, Players.LocalPlayer.Character)
	end
end

local HEAVY_GOLD = Color3.fromRGB(255, 224, 68)
local HEAVY_GOLD_RIM = Color3.fromRGB(255, 246, 168)
local UNPARRYABLE_RED = Color3.fromRGB(255, 48, 42)
local UNPARRYABLE_RED_RIM = Color3.fromRGB(255, 168, 152)
local PURE_WHITE = Color3.fromRGB(255, 255, 255)
local INK_SERIF_FONT = Font.new(Font.fromEnum(Enum.Font.Bodoni).Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

-- Crisp upright 4-point sharp star flare (preserves the exact needle-sharp vertical/horizontal star arms & white hot core!)
local function spawnCrispStarFlare(
	texture: string,
	posOrPart: Vector3 | BasePart,
	localOffset: Vector3?,
	startSize: number,
	peakSize: number,
	duration: number,
	alwaysOnTop: boolean
)
	local item = VfxAssets.AcquireBillboard()
	local part = item.part
	local bb = item.gui
	local img = item.img
	img.Image = texture
	img.ImageColor3 = PURE_WHITE
	img.ImageTransparency = 0
	img.Rotation = 0
	bb.AlwaysOnTop = alwaysOnTop
	bb.Brightness = 3.2
	bb.Size = UDim2.fromScale(startSize, startSize)

	local initPos = if typeof(posOrPart) == "Vector3"
		then posOrPart
		elseif localOffset then (posOrPart :: BasePart).CFrame:PointToWorldSpace(localOffset)
		else (posOrPart :: BasePart).Position
	part.CFrame = CFrame.new(initPos)

	addTask(duration, nil, function(_dt: number, t: number)
		if typeof(posOrPart) ~= "Vector3" then
			local bp = posOrPart :: BasePart
			if not bp.Parent then
				return true
			end
			local p = if localOffset then bp.CFrame:PointToWorldSpace(localOffset) else bp.Position
			part.CFrame = CFrame.new(p)
		end
		-- Fast snappy flare-in (0..0.24), bright crisp hold (0.24..0.58), clean sharp fade-out (0.58..1.0)
		local sz: number
		local alpha: number
		if t < 0.24 then
			local u = t / 0.24
			local ease = 1 - (1 - u) ^ 3
			sz = startSize + (peakSize - startSize) * ease
			alpha = 0
		elseif t < 0.58 then
			local u = (t - 0.24) / 0.34
			sz = peakSize * (1.0 - 0.08 * u)
			alpha = 0.04 * u
		else
			local u = (t - 0.58) / 0.42
			sz = peakSize * (0.92 - 0.52 * u)
			alpha = 0.04 + 0.96 * (u ^ 1.35)
		end
		bb.Size = UDim2.fromScale(math.max(0.1, sz), math.max(0.1, sz))
		-- Stay crisp & upright with tiny organic glint shimmer (+/- 3 deg) so 4 sharp cardinal tips read clearly
		img.Rotation = math.sin(t * math.pi * 2) * 3.0
		img.ImageTransparency = math.clamp(alpha, 0, 1)
		return false
	end, function()
		VfxAssets.ReleaseBillboard(item)
	end)
end

local function resolveEyeFlareAnchor(character: Model): (BasePart?, Vector3)
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head, Vector3.new(0, head.Size.Y * 0.08, -(head.Size.Z * 0.56 + 0.22))
	end
	local body = character:FindFirstChild("Body")
	if body and body:IsA("BasePart") then
		return body, Vector3.new(0, body.Size.Y * 0.22, -(body.Size.Z * 0.56 + 0.20))
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root, Vector3.new(0, root.Size.Y * 0.34, -(root.Size.Z * 0.56 + 0.25))
	end
	return nil, Vector3.zero
end

function PilgrammedVFX.PlayHeavyBodyHighlight(character: Model, duration: number?, unparryable: boolean?)
	if not character.Parent then
		return
	end
	local fillCol = if unparryable then UNPARRYABLE_RED else HEAVY_GOLD
	local outCol = if unparryable then UNPARRYABLE_RED_RIM else HEAVY_GOLD_RIM
	local fillTrans = if unparryable then 0.64 else 0.72
	local outTrans = if unparryable then 0.08 else 0.14
	VfxAssets.FlashModelHighlight(character, duration or 0.58, fillCol, outCol, fillTrans, outTrans)
end

-- Reusable Unparryable Telegraph for ANY Enemy / Boss:
--   Crisp 4-pointed Red Eye Flare (white hot core) at the enemy's eye/head area + brief Red Body Highlight!
function PilgrammedVFX.PlayUnparryableEyeFlare(character: Model, duration: number?)
	if not character.Parent then
		return
	end
	local anchor, localOff = resolveEyeFlareAnchor(character)
	if not anchor then
		return
	end
	local q = getQualityAt(anchor.Position, true)
	if q <= 0 then
		return
	end

	local dur = math.clamp(duration or 0.68, 0.42, 1.15)
	local isBig = character:GetAttribute("EnemySizeClass") == "Big"
	local peakSz = if isBig then 6.8 else 5.2

	-- 1. Vivid brief Red Highlight over the enemy's body (matches Heavy Highlight style in red!)
	PilgrammedVFX.PlayHeavyBodyHighlight(character, dur, true)

	-- 2. Razor-sharp 4-point Red Eye Flare with glowing white core right over the eyes/head!
	spawnCrispStarFlare(TEX.UnparryableStar4PtRed, anchor, localOff, 1.1, peakSz, math.min(0.62, dur * 0.88), true)

	-- 3. Tight crimson glint sparks radiating off the red eye flare
	local worldPos = anchor.CFrame:PointToWorldSpace(localOff)
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = worldPos,
		count = math.max(5, math.floor(10 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, PURE_WHITE),
			ColorSequenceKeypoint.new(0.35, UNPARRYABLE_RED),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 18, 22)),
		}),
		speed = NumberRange.new(7, 16),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.36),
			NumberSequenceKeypoint.new(0.55, 0.20),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.18, 0.34),
		spreadDeg = 180,
		drag = 5.4,
		lightEmission = 0.85,
		lightInfluence = 0,
	})
end

function PilgrammedVFX.PlayBladeGlint(part: BasePart, heavy: boolean, unparryable: boolean?)
	if not part.Parent then
		return
	end
	local q = getQualityAt(part.Position, heavy or unparryable == true)
	if q <= 0 then
		return
	end
	local tipAtt = part:FindFirstChild("BladeTip")
	local localOff: Vector3? = if tipAtt and tipAtt:IsA("Attachment") then tipAtt.Position else nil

	if unparryable then
		spawnCrispStarFlare(TEX.UnparryableStar4PtRed, part, localOff, 1.1, 6.2, 0.48, true)
	elseif heavy then
		-- Signature crisp 4-pointed glowing Yellow Heavy Attack Star (with pure white core!)
		spawnCrispStarFlare(TEX.HeavyStar4PtYellow, part, localOff, 1.2, 6.4, 0.46, true)
	else
		spawnBillboardFlash(TEX.GlintStar, part, localOff, 0.8, 3.2, 0.26, Color3.fromRGB(255, 238, 162), 72, false)
	end
end

-- Signature Pilgrammed Heavy Attack Wind-Up: Crisp 4-Point Yellow-Gold Star + Subtle Yellow Body Highlight + Swirling Air-Ring!
function PilgrammedVFX.PlayHeavyChargeRing(root: BasePart, important: boolean, unparryable: boolean?)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end
	local centerPos = root.Position + Vector3.new(0, 0.45, 0)
	local starCol = if unparryable then UNPARRYABLE_RED else HEAVY_GOLD
	local rimCol = if unparryable then UNPARRYABLE_RED_RIM else HEAVY_GOLD_RIM
	local starTex = if unparryable then TEX.UnparryableStar4PtRed else TEX.HeavyStar4PtYellow

	-- 1. Subtle yellow-gold (or red if unparryable) Highlight around the character/enemy body during Heavy charge!
	local charModel = root.Parent
	if charModel and charModel:IsA("Model") then
		PilgrammedVFX.PlayHeavyBodyHighlight(charModel, 0.62, unparryable)
	end

	-- 2. Crisp 4-pointed Heavy wind-up Star Flash right at torso/weapon height so players read Heavy instantly!
	spawnCrispStarFlare(starTex, root, Vector3.new(0, 0.65, -0.75), 1.2, 6.2, 0.46, true)

	-- 3. Twin counter-rotating painterly WindSwirlRing planes tinted warm pale-gold/white wrapping tightly around torso!
	spawnTexturedPlane(TEX.WindSwirlRing, CFrame.new(centerPos) * CFrame.Angles(math.rad(16), 0, math.rad(12)), 1.6, 8.2, 0.30, rimCol, 0.12, 7.5, nil, root, CFrame.new(0, 0.35, 0) * CFrame.Angles(math.rad(16), 0, math.rad(12)))
	spawnTexturedPlane(TEX.WindSwirlRing, CFrame.new(centerPos) * CFrame.Angles(math.rad(-20), math.rad(35), math.rad(-14)), 1.2, 6.4, 0.26, starCol, 0.24, -6.8, nil, root, CFrame.new(0, 0.25, 0) * CFrame.Angles(math.rad(-20), math.rad(35), math.rad(-14)))
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = centerPos,
		count = math.max(5, math.floor(10 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.45, starCol),
			ColorSequenceKeypoint.new(1, rimCol),
		}),
		speed = NumberRange.new(8, 17),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34),
			NumberSequenceKeypoint.new(0.6, 0.20),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.20, 0.34),
		spreadDeg = 180,
		drag = 5.0,
		lightEmission = 0.75,
		lightInfluence = 0,
	})
end

-- Pilgrammed Heavy Spin Swirling Wind Cyclone (Video 1 00:02 — painterly swirling arcs + crescent + wind gusts!)
function PilgrammedVFX.PlaySpinWindGust(root: BasePart, duration: number, important: boolean)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local dur = math.max(0.35, duration)
	local windWhite = Color3.fromRGB(246, 250, 255)
	local windMist = Color3.fromRGB(214, 230, 246)

	-- 1. Triple layered counter-spinning WindSwirlRing + sweeping SlashCrescent blades around torso!
	spawnTexturedPlane(TEX.WindSwirlRing, CFrame.new(root.Position), 3.6, 11.2, dur, windWhite, 0.16, 11.5, nil, root, CFrame.new(0, 0.2, 0) * CFrame.Angles(math.rad(10), 0, 0))
	spawnTexturedPlane(TEX.SlashCrescent, CFrame.new(root.Position), 5.2, 10.4, dur * 0.92, WHITE, 0.14, 15.0, nil, root, CFrame.new(0, 0.35, 0) * CFrame.Angles(math.rad(-8), 0, math.rad(8)))
	if q >= 0.65 then
		spawnTexturedPlane(TEX.WindSwirlRing, CFrame.new(root.Position), 2.8, 9.2, dur * 0.85, windMist, 0.28, -9.5, nil, root, CFrame.new(0, -0.5, 0) * CFrame.Angles(math.rad(-14), 0, math.rad(-10)))
	end

	-- 2. Ground ShockwaveRing pulses at start and mid-spin
	spawnTexturedPlane(TEX.ShockwaveRing, CFrame.new(root.Position - Vector3.new(0, 2.2, 0)), 3.2, 13.5, 0.36, windWhite, 0.24, 3.0)
	task.delay(dur * 0.44, function()
		if root.Parent then
			spawnTexturedPlane(TEX.ShockwaveRing, CFrame.new(root.Position - Vector3.new(0, 2.2, 0)), 3.6, 14.5, 0.34, windMist, 0.32, -2.5)
		end
	end)

	-- 3. Crisp fluttering SparkFleck & CloudPuff outward wind swirl
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = root.Position,
		count = math.max(8, math.floor(14 * q)),
		color = ColorSequence.new(WHITE, windMist),
		speed = NumberRange.new(12, 24),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34),
			NumberSequenceKeypoint.new(0.6, 0.24),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(dur * 0.6, dur + 0.14),
		spreadDeg = 85,
		drag = 4.6,
		lightEmission = 0.55,
		lightInfluence = 0.1,
	})
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = root.Position - Vector3.new(0, 1.8, 0),
		count = math.max(5, math.floor(9 * q)),
		color = ColorSequence.new(windWhite, windMist),
		speed = NumberRange.new(10, 18),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.45, 1.75),
			NumberSequenceKeypoint.new(1, 0.3),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.24),
			NumberSequenceKeypoint.new(0.65, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.28, 0.46),
		spreadDeg = 80,
		drag = 5.0,
		lightEmission = 0.12,
		lightInfluence = 0.35,
	})

	if important then
		VfxAssets.TriggerCameraShake(0.36, root.Position, 100)
	end
end

function PilgrammedVFX.PlaySpinSlashArc(root: BasePart)
	PilgrammedVFX.PlaySpinWindGust(root, 0.62, false)
end

-- ================================================================ 5. Player Old Sword Combat VFX (Video 1 00:00!)
-- Clean painterly SlashCrescent arc sweeping along the blade plane — zero Neon bricks or cluttered balls!
function PilgrammedVFX.PlaySwordSlashArc(root: BasePart, dir: Vector3, stepIndex: number)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, true)
	if q <= 0 then
		return
	end

	local flatDir = Vector3.new(dir.X, 0, dir.Z)
	flatDir = if flatDir.Magnitude > 1e-4 then flatDir.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local slashPos = root.Position + flatDir * 2.5 + Vector3.new(0, 0.25, 0)
	local isFinisher = (stepIndex == 3)

	-- Rotate SlashCrescent (+X outer arc tip) so it faces forward along flatDir & sweeps dynamically per combo step!
	local yawAlign = CFrame.lookAt(slashPos, slashPos + flatDir) * CFrame.Angles(0, math.rad(-90), 0)
	if isFinisher then
		local finCF = yawAlign * CFrame.Angles(math.rad(14), math.rad(-25), math.rad(-10))
		spawnTexturedPlane(TEX.SlashCrescent, finCF, 5.2, 8.8, 0.22, CREAM_SPARK, 0.08, 7.5, flatDir * 6.5)
		local ringCF = CFrame.lookAt(slashPos + flatDir * 0.8, slashPos + flatDir * 2.0) * CFrame.Angles(math.rad(90), 0, 0)
		spawnTexturedPlane(TEX.WindSwirlRing, ringCF, 1.8, 6.8, 0.22, WHITE, 0.22, 4.5, flatDir * 8)
		emitWindStreaks(slashPos, flatDir, math.max(3, math.floor(5 * q)), WHITE, NumberRange.new(20, 32), 0.72, NumberRange.new(0.14, 0.22), 20)
		emitPooledBurst({
			texture = TEX.SparkFleck,
			pos = slashPos,
			dir = flatDir,
			count = math.max(5, math.floor(8 * q)),
			color = ColorSequence.new(WHITE, PEACH_GOLD),
			speed = NumberRange.new(10, 20),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.34),
				NumberSequenceKeypoint.new(0.6, 0.22),
				NumberSequenceKeypoint.new(1, 0),
			}),
			lifetime = NumberRange.new(0.18, 0.30),
			spreadDeg = 42,
			drag = 5.5,
			lightEmission = 0.65,
			lightInfluence = 0,
		})
		VfxAssets.TriggerCameraShake(0.22, slashPos, 85)
	else
		-- Crisp subtle painterly crescent for M1 1/2 (zero bloat, high readability!)
		local rollTilt = if stepIndex == 2 then math.rad(-18) else math.rad(18)
		local sweepSpin = if stepIndex == 2 then -6.2 else 6.2
		local m1CF = yawAlign * CFrame.Angles(rollTilt, math.rad(if stepIndex == 2 then 22 else -22), 0)
		spawnTexturedPlane(TEX.SlashCrescent, m1CF, 4.2, 6.4, 0.16, WHITE, 0.20, sweepSpin, flatDir * 4.0)
		emitPooledBurst({
			texture = TEX.SparkFleck,
			pos = slashPos,
			dir = flatDir,
			count = math.max(3, math.floor(5 * q)),
			color = ColorSequence.new(WHITE, WIND_TINT),
			speed = NumberRange.new(8, 16),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.26),
				NumberSequenceKeypoint.new(0.6, 0.16),
				NumberSequenceKeypoint.new(1, 0),
			}),
			lifetime = NumberRange.new(0.14, 0.24),
			spreadDeg = 36,
			drag = 5.5,
			lightEmission = 0.55,
			lightInfluence = 0,
		})
	end
end

-- Crisp twin plunging diagonal SlashCrescent arcs + WindStreak needles (replaces rigid Neon sticks!)
function PilgrammedVFX.PlayAerialSlash(root: BasePart, dir: Vector3)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, true)
	if q <= 0 then
		return
	end

	local flatDir = Vector3.new(dir.X, 0, dir.Z)
	flatDir = if flatDir.Magnitude > 1e-4 then flatDir.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local origin = root.Position + flatDir * 3.0 + Vector3.new(0, 0.8, 0)
	local slashCol = Color3.fromRGB(255, 244, 224)

	local baseCF = CFrame.lookAt(origin, origin + flatDir) * CFrame.Angles(0, math.rad(-90), 0)
	spawnTexturedPlane(TEX.SlashCrescent, baseCF * CFrame.Angles(math.rad(68), math.rad(-18), math.rad(28)), 4.6, 8.2, 0.22, slashCol, 0.10, 6.5, flatDir * 5 - Vector3.new(0, 6, 0))
	spawnTexturedPlane(TEX.SlashCrescent, baseCF * CFrame.Angles(math.rad(-68), math.rad(18), math.rad(-28)), 4.2, 7.6, 0.22, WHITE, 0.16, -6.5, flatDir * 5 - Vector3.new(0, 6, 0))
	emitWindStreaks(origin, (flatDir * 0.5 - Vector3.yAxis * 0.86).Unit, math.max(4, math.floor(6 * q)), slashCol, NumberRange.new(20, 34), 0.82, NumberRange.new(0.16, 0.24), 22)
	VfxAssets.TriggerCameraShake(0.24, origin, 90)
end

function PilgrammedVFX.PlayPlayerSpinSlash(root: BasePart)
	PilgrammedVFX.PlaySpinWindGust(root, 0.58, true)
end

function PilgrammedVFX.PlayParryReadyGlint(part: BasePart, localOffset: Vector3?)
	if not part.Parent then
		return
	end
	local q = getQualityAt(part.Position, true)
	if q <= 0 then
		return
	end
	local gold = Color3.fromRGB(255, 240, 156)
	spawnBillboardFlash(TEX.GlintStar, part, localOffset, 0.7, 3.0, 0.24, gold, 60, false)
end

-- Authentic Pilgrammed Parry Flash: razor 8-point ParryStarburst + BlockShield & Shockwave rings + Hit-Stop + Camera Shake!
function PilgrammedVFX.PlayParryFlash(root: BasePart, important: boolean)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local pos = root.Position + Vector3.new(0, 0.55, 0) + root.CFrame.LookVector * 1.4

	-- 1. Iconic Pilgrammed sharp 8-point white-peach ParryStarburst Billboard (zero Neon ball + sticks!)
	spawnBillboardFlash(TEX.ParryStarburst, pos, nil, 1.8, 7.4, 0.26, PEACH_GOLD, 38, false)
	spawnBillboardFlash(TEX.GlintStar, pos, nil, 1.2, 4.8, 0.20, WHITE, -42, false)

	-- 2. Crisp concentric BlockShield + ShockwaveRing shockwave planes
	local faceCF = CFrame.lookAt(pos, pos + root.CFrame.LookVector) * CFrame.Angles(math.rad(90), 0, 0)
	spawnTexturedPlane(TEX.BlockShield, faceCF, 2.2, 8.8, 0.26, PEACH_GOLD, 0.06, 3.5)
	spawnTexturedPlane(TEX.ShockwaveRing, CFrame.new(pos), 1.8, 9.6, 0.28, CREAM_SPARK, 0.12, -2.5)

	-- 3. Crisp radial SparkFleck & WindStreak clash sparks
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = pos,
		count = math.max(8, math.floor(16 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.45, PEACH_GOLD),
			ColorSequenceKeypoint.new(1, CREAM_SPARK),
		}),
		speed = NumberRange.new(16, 34),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.46),
			NumberSequenceKeypoint.new(0.55, 0.30),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.20, 0.38),
		spreadDeg = 180,
		drag = 5.4,
		accel = Vector3.new(0, -6, 0),
		lightEmission = 0.85,
		lightInfluence = 0,
	})
	emitWindStreaks(pos, Vector3.yAxis, math.max(4, math.floor(8 * q)), PEACH_GOLD, NumberRange.new(18, 34), 0.72, NumberRange.new(0.14, 0.24), 180)

	if important then
		VfxAssets.TriggerCameraShake(0.55, pos, 110)
		VfxAssets.TriggerHitStop(0.85, Players.LocalPlayer.Character)
	end
end

-- Authentic Pilgrammed Block Impact & Crimson Guard Break Shatter (Charge1ThiefKing2 f5!)
function PilgrammedVFX.PlayBlockSparks(pos: Vector3, guardBreak: boolean)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end
	if guardBreak then
		spawnBillboardFlash(TEX.ParryStarburst, pos, nil, 1.5, 6.2, 0.26, GUARD_CRIMSON, -55, false)
		spawnTexturedPlane(TEX.BlockShield, CFrame.new(pos) * CFrame.Angles(math.rad(78), 0, 0), 2.4, 9.2, 0.30, GUARD_CRIMSON, 0.08, 4.2)
		spawnTexturedPlane(TEX.ShockwaveRing, CFrame.new(pos), 2.0, 9.8, 0.28, BLOCK_ORANGE, 0.14, -3.5)
		emitPooledBurst({
			texture = TEX.SparkFleck,
			pos = pos,
			count = math.max(10, math.floor(18 * q)),
			color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, CREAM_SPARK),
				ColorSequenceKeypoint.new(0.4, GUARD_CRIMSON),
				ColorSequenceKeypoint.new(1, BLOCK_ORANGE),
			}),
			speed = NumberRange.new(15, 32),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.50),
				NumberSequenceKeypoint.new(0.6, 0.32),
				NumberSequenceKeypoint.new(1, 0),
			}),
			lifetime = NumberRange.new(0.22, 0.42),
			spreadDeg = 180,
			drag = 4.8,
			accel = Vector3.new(0, -14, 0),
			lightEmission = 0.85,
			lightInfluence = 0,
		})
		emitWindStreaks(pos, Vector3.yAxis, math.max(5, math.floor(8 * q)), GUARD_CRIMSON, NumberRange.new(18, 32), 0.72, NumberRange.new(0.16, 0.26), 180)
		VfxAssets.TriggerCameraShake(0.68, pos, 120)
		VfxAssets.TriggerHitStop(0.88, Players.LocalPlayer.Character)
	else
		spawnTexturedPlane(TEX.BlockShield, CFrame.new(pos) * CFrame.Angles(math.rad(78), 0, 0), 1.8, 6.0, 0.22, BLOCK_ORANGE, 0.10, 2.2)
		spawnBillboardFlash(TEX.GlintStar, pos, nil, 0.8, 2.8, 0.16, CREAM_SPARK, 45, false)
		emitPooledBurst({
			texture = TEX.SparkFleck,
			pos = pos,
			count = math.max(6, math.floor(11 * q)),
			color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, CREAM_SPARK),
				ColorSequenceKeypoint.new(0.5, BLOCK_ORANGE),
				ColorSequenceKeypoint.new(1, PEACH_GOLD),
			}),
			speed = NumberRange.new(12, 24),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.36),
				NumberSequenceKeypoint.new(0.6, 0.24),
				NumberSequenceKeypoint.new(1, 0),
			}),
			lifetime = NumberRange.new(0.16, 0.30),
			spreadDeg = 180,
			drag = 5.4,
			accel = Vector3.new(0, -6, 0),
			lightEmission = 0.75,
			lightInfluence = 0,
		})
		VfxAssets.TriggerCameraShake(0.24, pos, 90)
	end
end

-- Pooled orbiting golden GlintStar sprites circling a staggered enemy or Elder-ton's skull (zero Neon cubes!)
function PilgrammedVFX.PlayStaggerStars(head: BasePart, duration: number)
	if not head.Parent then
		return
	end
	local q = getQualityAt(head.Position, false)
	if q <= 0 then
		return
	end

	local starCol = Color3.fromRGB(255, 228, 92)
	local stars: { VfxAssets.PooledBillboard } = table.create(3)
	for i = 1, 3 do
		local bb = VfxAssets.AcquireBillboard()
		bb.img.Image = TEX.GlintStar
		bb.img.ImageColor3 = starCol
		bb.img.ImageTransparency = 0.05
		bb.gui.AlwaysOnTop = false
		bb.gui.Brightness = 2.4
		bb.gui.Size = UDim2.fromScale(1.15, 1.15)
		stars[i] = bb
	end

	local parentModel = head.Parent
	local isElderDemo = (parentModel ~= nil and parentModel.Name == "ElderTon")
	addTask(math.max(0.4, duration), nil, function(_dt: number, t: number)
		if not head.Parent then
			return true
		end
		if not isElderDemo and parentModel and parentModel:IsA("Model") and parentModel:GetAttribute("EnemyState") ~= "Staggered" then
			return true
		end
		local basePos = head.Position + Vector3.new(0, 1.55, 0)
		local spin = t * math.pi * 6.5
		local fade = if t > 0.80 then (t - 0.80) / 0.20 else 0
		for i = 1, 3 do
			local ang = spin + (i - 1) * (math.pi * 2 / 3)
			local pos = basePos + Vector3.new(math.cos(ang) * 1.18, math.sin(ang * 2) * 0.16, math.sin(ang) * 1.18)
			local s = stars[i]
			s.part.CFrame = CFrame.new(pos)
			s.img.Rotation = math.deg(ang) * 1.6
			s.img.ImageTransparency = 0.05 + 0.95 * fade
		end
		return false
	end, function()
		for _, s in stars do
			VfxAssets.ReleaseBillboard(s)
		end
	end)
end

-- ================================================================ 6. Magic Branch Projectile VFX (Pilgrammed Glowing Blue Orbs)
local MANA_CORE = Color3.fromRGB(224, 250, 255)
local MANA_CYAN = Color3.fromRGB(64, 204, 255)
local MANA_DEEP = Color3.fromRGB(36, 126, 248)

type ActiveVisualOrb = {
	kind: "SmallOrb" | "HeavyOrb",
	model: Model,
	core: Part,
	shell: Part,
	orbitCubes: { Part },
	pos: Vector3,
	dir: Vector3,
	speed: number,
	maxRange: number,
	traveled: number,
	elapsed: number,
	duration: number,
	cubeAcc: number,
	alive: boolean,
	pushingSlow: boolean,
}

local activeVisualOrbs: { [number]: ActiveVisualOrb } = {}

local function spawnManaCubes(pos: Vector3, count: number, minSize: number, maxSize: number, speedMin: number, speedMax: number, dur: number, forwardBias: Vector3?)
	local puffs: { PuffData } = table.create(count)
	for i = 1, count do
		local sz = minSize + math.random() * (maxSize - minSize)
		local col = if i % 3 == 0 then MANA_CORE elseif i % 2 == 0 then MANA_CYAN else MANA_DEEP
		local p = makeVfxPart("ManaCube", Vector3.new(sz, sz, sz), col, Enum.Material.Neon, 0.06, Enum.PartType.Block)
		local randDir = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
		randDir = if randDir.Magnitude > 1e-3 then randDir.Unit else Vector3.yAxis
		local spd = speedMin + math.random() * (speedMax - speedMin)
		local vel = randDir * spd
		if forwardBias then
			vel += forwardBias
		end
		puffs[i] = {
			part = p,
			pos = pos + randDir * (minSize * 0.8),
			vel = vel,
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 14, (math.random() - 0.5) * 14, (math.random() - 0.5) * 14),
			startSize = sz,
			endSize = sz * 0.12,
			drag = 4.2,
			gravityY = -4,
			startTrans = 0.06,
		}
	end
	spawnPuffCluster(puffs, dur)
end

local function destroyVisualOrb(projId: number)
	local orb = activeVisualOrbs[projId]
	if not orb then
		return
	end
	orb.alive = false
	activeVisualOrbs[projId] = nil
	if orb.model.Parent then
		orb.model:Destroy()
	end
end

function PilgrammedVFX.SpawnMagicOrb(
	projId: number,
	kind: "SmallOrb" | "HeavyOrb",
	origin: Vector3,
	dir: Vector3,
	speed: number,
	maxRange: number,
	duration: number
)
	destroyVisualOrb(projId)

	local q = getQualityAt(origin, true)
	if q <= 0 then
		return
	end

	local isHeavy = (kind == "HeavyOrb")
	local unitDir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(0, 0, -1)

	-- Crisp muzzle cast flash ahead of the Y-branch fork (0.6x impact size per Projectile VFX note)
	spawnManaCubes(origin, if isHeavy then 8 else 5, if isHeavy then 0.45 else 0.28, if isHeavy then 0.72 else 0.46, 6, 16, 0.24, unitDir * 8)

	local model = Instance.new("Model")
	model.Name = if isHeavy then "MagicHeavyOrb" else "MagicSmallOrb"

	local coreSize = if isHeavy then 2.25 else 0.58
	local shellSize = if isHeavy then 3.55 else 1.18

	local core = makeVfxPart("OrbCore", Vector3.new(coreSize, coreSize, coreSize), MANA_CORE, Enum.Material.Neon, 0.02, Enum.PartType.Ball)
	core.CFrame = CFrame.new(origin)
	core.Parent = model

	local shell = makeVfxPart("OrbShell", Vector3.new(shellSize, shellSize, shellSize), MANA_CYAN, Enum.Material.Neon, if isHeavy then 0.30 else 0.24, Enum.PartType.Ball)
	shell.CFrame = CFrame.new(origin)
	shell.Parent = model

	local light = Instance.new("PointLight")
	light.Color = MANA_CYAN
	light.Brightness = if isHeavy then 2.6 else 1.5
	light.Range = if isHeavy then 18 else 10
	light.Shadows = false
	light.Parent = core

	-- Tapered Pilgrammed blue mana trail (length = speed * lifetime ~ 18 studs for SmallOrb)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, shellSize * 0.40, 0)
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -shellSize * 0.40, 0)
	a1.Parent = core
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = if isHeavy then 0.34 else 0.22
	trail.MinLength = 0.05
	trail.FaceCamera = true
	trail.LightEmission = 0.9
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, MANA_CORE),
		ColorSequenceKeypoint.new(0.4, MANA_CYAN),
		ColorSequenceKeypoint.new(1, MANA_DEEP),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.55, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Parent = core

	-- Orbiting Pilgrammed glowing cyan cubes circling the orb (matches video frames 00:01 & 00:06!)
	local orbitCount = if isHeavy then 5 else 2
	local orbitCubes: { Part } = table.create(orbitCount)
	local cubeSz = if isHeavy then 0.82 else 0.38
	for i = 1, orbitCount do
		local c = makeVfxPart("OrbitCube", Vector3.new(cubeSz, cubeSz, cubeSz), if i % 2 == 0 then MANA_CYAN else MANA_CORE, Enum.Material.Neon, 0.10, Enum.PartType.Block)
		c.CFrame = CFrame.new(origin)
		c.Parent = model
		orbitCubes[i] = c
	end

	model.Parent = getContainer()

	local orb: ActiveVisualOrb = {
		kind = kind,
		model = model,
		core = core,
		shell = shell,
		orbitCubes = orbitCubes,
		pos = origin,
		dir = unitDir,
		speed = speed,
		maxRange = maxRange,
		traveled = 0,
		elapsed = 0,
		duration = math.max(0.2, duration),
		cubeAcc = 0,
		alive = true,
		pushingSlow = false,
	}
	activeVisualOrbs[projId] = orb

	addTask(orb.duration + 0.6, model, function(dt: number, _t: number)
		if not orb.alive or not model.Parent then
			activeVisualOrbs[projId] = nil
			return true
		end
		local spd = if orb.pushingSlow then orb.speed * 0.25 else orb.speed
		local stepDist = spd * dt
		orb.pos += orb.dir * stepDist
		orb.traveled += stepDist
		orb.elapsed += dt

		-- Gentle pulse / pre-explosion swell on HeavyOrb
		local pulse = 1 + 0.08 * math.sin(orb.elapsed * (if isHeavy then 18 else 26))
		if isHeavy and orb.pushingSlow then
			pulse *= 1.18
		end
		orb.core.Size = Vector3.new(coreSize, coreSize, coreSize) * pulse
		orb.shell.Size = Vector3.new(shellSize, shellSize, shellSize) * pulse
		orb.core.CFrame = CFrame.new(orb.pos)
		orb.shell.CFrame = CFrame.new(orb.pos)

		-- Spin orbiting cyan cubes around the orb
		local orbitRad = if isHeavy then 2.35 else 0.72
		local spinRate = if isHeavy then 7.5 else 12.0
		for i, c in orb.orbitCubes do
			local ang = orb.elapsed * spinRate + (i - 1) * (math.pi * 2 / #orb.orbitCubes)
			local tilt = (i % 2 == 0) and 0.65 or -0.65
			local off = Vector3.new(math.cos(ang) * orbitRad, math.sin(ang * 1.4) * orbitRad * tilt, math.sin(ang) * orbitRad)
			c.CFrame = CFrame.new(orb.pos + off) * CFrame.Angles(ang, ang * 1.3, ang * 0.7)
		end

		-- Wake of tumbling glowing blue mana cubes trailing behind (signature Pilgrammed look!)
		orb.cubeAcc += dt
		local cubeInterval = if isHeavy then 0.055 else 0.045
		if orb.cubeAcc >= cubeInterval then
			orb.cubeAcc = 0
			spawnManaCubes(
				orb.pos - orb.dir * (shellSize * 0.4),
				if isHeavy then 2 else 1,
				if isHeavy then 0.55 else 0.34,
				if isHeavy then 0.90 else 0.56,
				3,
				8,
				if isHeavy then 0.38 else 0.26,
				-orb.dir * 3
			)
		end

		if orb.traveled >= orb.maxRange + 4 or orb.elapsed >= orb.duration + 0.45 then
			orb.alive = false
			activeVisualOrbs[projId] = nil
			return true
		end
		return false
	end)
end

function PilgrammedVFX.EndMagicOrb(projId: number, pos: Vector3, reason: string)
	destroyVisualOrb(projId)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end

	if reason == "Expire" then
		-- Out of range vanish: clean airy puff of shrinking blue mana cubes
		spawnManaCubes(pos, math.max(4, math.floor(6 * q)), 0.30, 0.52, 5, 13, 0.28)
	else
		-- Crisp M1 blue impact ring + bursting blue cubes
		spawnHollowRing(CFrame.new(pos), 0.7, 4.2, 0.22, 0.03, 0.24, MANA_CYAN, Enum.Material.Neon, 0.08)
		spawnManaCubes(pos, math.max(6, math.floor(10 * q)), 0.34, 0.62, 10, 24, 0.36)
	end
end

function PilgrammedVFX.PulseMagicOrbPush(projId: number, hitPos: Vector3)
	local orb = activeVisualOrbs[projId]
	if orb then
		orb.pushingSlow = true
		task.delay(0.16, function()
			if orb.alive then
				orb.pushingSlow = false
			end
		end)
	end
	local q = getQualityAt(hitPos, true)
	if q <= 0 then
		return
	end
	spawnHollowRing(CFrame.new(hitPos), 1.0, 5.4, 0.24, 0.03, 0.24, MANA_CYAN, Enum.Material.Neon, 0.08)
	spawnManaCubes(hitPos, math.max(5, math.floor(8 * q)), 0.45, 0.78, 12, 26, 0.36)
end

function PilgrammedVFX.ExplodeMagicOrb(projId: number, pos: Vector3, radius: number)
	destroyVisualOrb(projId)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end

	local blastR = math.max(8, radius)

	-- Massive Pilgrammed expanding blue mana detonation spheres + light pulse
	local model = Instance.new("Model")
	model.Name = "MagicOrbExplosion"
	local innerBall = makeVfxPart("BlastInner", Vector3.new(2, 2, 2), MANA_CORE, Enum.Material.Neon, 0.04, Enum.PartType.Ball)
	innerBall.CFrame = CFrame.new(pos)
	innerBall.Parent = model
	local outerBall = makeVfxPart("BlastOuter", Vector3.new(3.5, 3.5, 3.5), MANA_CYAN, Enum.Material.Neon, 0.22, Enum.PartType.Ball)
	outerBall.CFrame = CFrame.new(pos)
	outerBall.Parent = model

	local light = Instance.new("PointLight")
	light.Color = MANA_CYAN
	light.Brightness = 4.2
	light.Range = blastR * 2.1
	light.Shadows = false
	light.Parent = innerBall
	model.Parent = getContainer()

	addTask(0.42, model, function(_dt: number, t: number)
		local ease = 1 - (1 - t) ^ 3
		local sIn = 2.0 + blastR * 0.92 * ease
		local sOut = 3.5 + blastR * 1.45 * ease
		innerBall.Size = Vector3.new(sIn, sIn, sIn)
		innerBall.Transparency = 0.04 + 0.96 * (t ^ 1.2)
		outerBall.Size = Vector3.new(sOut, sOut, sOut)
		outerBall.Transparency = 0.22 + 0.78 * (t ^ 1.1)
		light.Brightness = 4.2 * (1 - t)
		return false
	end)

	-- Double staggered shockwave rings + 20 tumbling blue mana cubes blasting outward!
	spawnHollowRing(CFrame.new(pos), 2.0, blastR * 1.15, 0.42, 0.04, 0.36, MANA_CORE, Enum.Material.Neon, 0.06)
	spawnHollowRing(CFrame.new(pos) * CFrame.Angles(math.rad(65), math.rad(35), 0), 1.8, blastR * 1.05, 0.36, 0.04, 0.38, MANA_CYAN, Enum.Material.Neon, 0.10)
	spawnManaCubes(pos, math.max(12, math.floor(22 * q)), 0.55, 1.15, 18, 42, 0.58)
	emitSparkBurst(pos, Vector3.yAxis, math.max(10, math.floor(18 * q)), MANA_CYAN, NumberRange.new(18, 38), 0.50, NumberRange.new(0.24, 0.46), 180, 0)
end

-- ================================================================ Consumable VFX (Drink Potion & Eat Apple)
local POTION_RED = Color3.fromRGB(246, 72, 92)
local POTION_HOT = Color3.fromRGB(255, 198, 210)
local APPLE_RED = Color3.fromRGB(218, 38, 42)
local APPLE_FLESH = Color3.fromRGB(255, 240, 198)
local APPLE_LEAF = Color3.fromRGB(74, 168, 56)
local HEAL_GREEN = Color3.fromRGB(110, 246, 146)
local HEAL_HOT = Color3.fromRGB(224, 255, 232)

export type EatingAppleHandle = {
	SetBiteStage: (stage: number) -> (),
	Destroy: () -> (),
}

-- Spawns chunky Pilgrammed falling cubes (potion droplets or apple crumbs) on the single shared Heartbeat loop
local function spawnChunkyDebrisBurst(
	origin: Vector3,
	forward: Vector3,
	count: number,
	colA: Color3,
	colB: Color3,
	sizeMin: number,
	sizeMax: number,
	speedMin: number,
	speedMax: number,
	gravity: number,
	duration: number
)
	if count <= 0 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "ConsumeCrumbs"
	model.Parent = getContainer()

	type Crumb = { part: Part, pos: Vector3, vel: Vector3, rot: Vector3, baseSz: number }
	local items: { Crumb } = table.create(count)
	for i = 1, count do
		local sz = sizeMin + math.random() * (sizeMax - sizeMin)
		local col = if (i % 2 == 0) then colA else colB
		local p = makeVfxPart("Crumb" .. tostring(i), Vector3.new(sz, sz, sz), col, Enum.Material.SmoothPlastic, 0.05)
		local spread = Vector3.new((math.random() - 0.5) * 1.4, 0.35 + math.random() * 0.75, (math.random() - 0.5) * 1.4)
		local dir = (forward * 0.9 + spread)
		local unitDir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.yAxis
		local spd = speedMin + math.random() * (speedMax - speedMin)
		p.CFrame = CFrame.new(origin) * CFrame.Angles(math.random() * TWO_PI, math.random() * TWO_PI, 0)
		p.Parent = model
		items[i] = {
			part = p,
			pos = origin,
			vel = unitDir * spd,
			rot = Vector3.new((math.random() - 0.5) * 12, (math.random() - 0.5) * 12, (math.random() - 0.5) * 12),
			baseSz = sz,
		}
	end

	addTask(duration, model, function(dt: number, t: number)
		local scale = math.max(0.15, 1 - t * 0.72)
		local transp = 0.05 + 0.95 * (t ^ 1.4)
		for _, c in items do
			c.vel += Vector3.new(0, -gravity * dt, 0)
			c.pos += c.vel * dt
			c.part.Size = Vector3.new(c.baseSz * scale, c.baseSz * scale, c.baseSz * scale)
			c.part.Transparency = transp
			c.part.CFrame = CFrame.new(c.pos) * CFrame.Angles(c.rot.X * t, c.rot.Y * t, c.rot.Z * t)
		end
		return false
	end)
end

-- Crimson potion gulp splash right around the drinker's mouth
function PilgrammedVFX.PlayDrinkGulp(character: Model, important: boolean?)
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local origin = head.Position + head.CFrame.LookVector * 0.55 - Vector3.new(0, 0.15, 0)
	local q = getQualityAt(origin, important == true)
	if q <= 0 then
		return
	end
	spawnChunkyDebrisBurst(
		origin,
		head.CFrame.LookVector,
		math.max(4, math.floor(7 * q)),
		POTION_RED,
		POTION_HOT,
		0.14,
		0.24,
		4.5,
		9.5,
		22,
		0.36
	)
end

-- Crisp blocky red + cream apple crumbs bursting out on each crunch frame
function PilgrammedVFX.PlayAppleCrunch(character: Model, important: boolean?)
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local origin = head.Position + head.CFrame.LookVector * 0.65 - Vector3.new(0, 0.16, 0)
	local q = getQualityAt(origin, important == true)
	if q <= 0 then
		return
	end
	spawnChunkyDebrisBurst(
		origin,
		head.CFrame.LookVector,
		math.max(5, math.floor(8 * q)),
		APPLE_RED,
		APPLE_FLESH,
		0.14,
		0.24,
		5.5,
		11.5,
		26,
		0.40
	)
end

-- Pilgrammed green healing pulse ring + rising chunky square heal sparkles
function PilgrammedVFX.PlayConsumeHealBurst(character: Model, isPotion: boolean, important: boolean?)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local pos = root.Position
	local q = getQualityAt(pos, important == true)
	if q <= 0 then
		return
	end

	local ringEnd = if isPotion then 5.2 else 3.8
	spawnHollowRing(
		CFrame.new(pos - Vector3.new(0, 1.8, 0)),
		1.2,
		ringEnd,
		0.18,
		0.03,
		0.36,
		HEAL_GREEN,
		Enum.Material.Neon,
		0.14
	)

	-- Rising emerald & bright-mint Pilgrammed healing squares swirling around the torso
	local count = math.max(5, math.floor((if isPotion then 11 else 7) * q))
	local model = Instance.new("Model")
	model.Name = "ConsumeHealSparkles"
	model.Parent = getContainer()

	type Spark = { part: Part, angle: number, rad: number, yOff: number, rise: number, baseSz: number }
	local sparks: { Spark } = table.create(count)
	for i = 1, count do
		local sz = (if isPotion then 0.24 else 0.20) + math.random() * 0.14
		local col = if (i % 3 == 0) then HEAL_HOT else HEAL_GREEN
		local p = makeVfxPart("HealSq" .. tostring(i), Vector3.new(sz, sz, sz), col, Enum.Material.Neon, 0.06)
		p.Parent = model
		sparks[i] = {
			part = p,
			angle = (i / count) * TWO_PI + math.random() * 0.5,
			rad = 1.1 + math.random() * (if isPotion then 1.3 else 0.9),
			yOff = -1.6 + math.random() * 2.2,
			rise = 2.6 + math.random() * 2.0,
			baseSz = sz,
		}
	end

	addTask(0.62, model, function(_dt: number, t: number)
		if not root.Parent then
			return true
		end
		local center = root.Position
		local scale = math.max(0.1, 1 - t * 0.78)
		local transp = 0.08 + 0.92 * (t ^ 1.35)
		for _, sp in sparks do
			local ang = sp.angle + t * 2.6
			local r = sp.rad * (1 + t * 0.25)
			local y = sp.yOff + sp.rise * (1 - (1 - t) ^ 2)
			local s = sp.baseSz * scale
			sp.part.Size = Vector3.new(s, s, s)
			sp.part.Transparency = transp
			sp.part.CFrame = CFrame.new(center + Vector3.new(math.cos(ang) * r, y, math.sin(ang) * r))
				* CFrame.Angles(t * 4, ang, t * 3)
		end
		return false
	end)
end

-- Client-only visual Apple prop held in hand during Consume_Eat, shrinks cleanly per bite and auto-cleans
function PilgrammedVFX.AttachEatingApple(character: Model, useLeftHand: boolean, maxLifetime: number): EatingAppleHandle?
	local armName = if useLeftHand then "Left Arm" else "Right Arm"
	local arm = character:FindFirstChild(armName)
	if not (arm and arm:IsA("BasePart")) then
		return nil
	end

	-- Clear any previous temporary apple prop on this rig
	local old = character:FindFirstChild("_EatingAppleProp")
	if old then
		old:Destroy()
	end

	local prop = Instance.new("Model")
	prop.Name = "_EatingAppleProp"

	local body = Instance.new("Part")
	body.Name = "AppleBody"
	body.Size = Vector3.new(0.76, 0.74, 0.76)
	body.Color = APPLE_RED
	body.Material = Enum.Material.SmoothPlastic
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Massless = true
	body.CastShadow = false
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.CFrame = arm.CFrame * CFrame.new(0, -1.06, -0.18)
	body.Parent = prop

	local wBody = Instance.new("WeldConstraint")
	wBody.Part0 = arm
	wBody.Part1 = body
	wBody.Parent = body

	local stem = Instance.new("Part")
	stem.Name = "AppleStem"
	stem.Size = Vector3.new(0.12, 0.24, 0.12)
	stem.Color = Color3.fromRGB(98, 62, 34)
	stem.Material = Enum.Material.Wood
	stem.CanCollide = false
	stem.CanQuery = false
	stem.CanTouch = false
	stem.Massless = true
	stem.CastShadow = false
	stem.CFrame = body.CFrame * CFrame.new(0, 0.44, 0)
	stem.Parent = prop

	local wStem = Instance.new("WeldConstraint")
	wStem.Part0 = body
	wStem.Part1 = stem
	wStem.Parent = stem

	local leaf = Instance.new("Part")
	leaf.Name = "AppleLeaf"
	leaf.Size = Vector3.new(0.32, 0.14, 0.22)
	leaf.Color = APPLE_LEAF
	leaf.Material = Enum.Material.Grass
	leaf.CanCollide = false
	leaf.CanQuery = false
	leaf.CanTouch = false
	leaf.Massless = true
	leaf.CastShadow = false
	leaf.CFrame = body.CFrame * CFrame.new(0.14, 0.46, 0) * CFrame.Angles(0, 0, math.rad(-25))
	leaf.Parent = prop

	local wLeaf = Instance.new("WeldConstraint")
	wLeaf.Part0 = body
	wLeaf.Part1 = leaf
	wLeaf.Parent = leaf

	prop.Parent = character
	Debris:AddItem(prop, math.max(0.5, maxLifetime))

	local alive = true
	return {
		SetBiteStage = function(stage: number)
			if not alive or not prop.Parent then
				return
			end
			if stage == 1 then
				-- Noticeable bite taken: slightly smaller + lighter flesh peek
				body.Size = Vector3.new(0.60, 0.58, 0.56)
				body.Color = APPLE_RED:Lerp(APPLE_FLESH, 0.14)
			elseif stage >= 2 then
				-- Finishing crunch: apple eaten!
				alive = false
				prop:Destroy()
			end
		end,
		Destroy = function()
			if alive then
				alive = false
				if prop.Parent then
					prop:Destroy()
				end
			end
		end,
	}
end

-- ================================================================ Enemy Ground Telegraph Ring (Dodge Q / Parry F Cue)
function PilgrammedVFX.PlayGroundTelegraphRing(
	pos: Vector3,
	radius: number,
	duration: number,
	accentColor: Color3?
): () -> ()
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return function() end
	end

	-- Snap cleanly onto terrain/floor surface
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = { getContainer() }
	local enemiesF = workspace:FindFirstChild("Enemies")
	if enemiesF then
		table.insert(filter, enemiesF)
	end
	rp.FilterDescendantsInstances = filter
	local hit = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -28, 0), rp)
	local groundPos = if hit then (hit.Position + Vector3.new(0, 0.08, 0)) else (pos + Vector3.new(0, 0.08, 0))

	local col = accentColor or Color3.fromRGB(255, 218, 64)
	local diam = math.max(3, radius * 2)
	local dur = math.max(0.25, duration)

	local folder = Instance.new("Model")
	folder.Name = "GroundTelegraph"
	folder.Parent = getContainer()

	local outer = makeVfxPart("OuterRing", Vector3.new(diam, 0.06, diam), col, Enum.Material.SmoothPlastic, 1)
	outer.CFrame = CFrame.new(groundPos)
	outer.Parent = folder
	local outerDecal = Instance.new("Decal")
	outerDecal.Face = Enum.NormalId.Top
	outerDecal.Texture = TEX.ShockwaveRing
	outerDecal.Color3 = col
	outerDecal.Transparency = 0.20
	outerDecal.Parent = outer

	local inner = makeVfxPart("InnerFill", Vector3.new(diam * 0.2, 0.06, diam * 0.2), col, Enum.Material.SmoothPlastic, 1)
	inner.CFrame = CFrame.new(groundPos + Vector3.new(0, 0.03, 0))
	inner.Parent = folder
	local innerDecal = Instance.new("Decal")
	innerDecal.Face = Enum.NormalId.Top
	innerDecal.Texture = TEX.ShockwaveRing
	innerDecal.Color3 = Color3.fromRGB(255, 244, 162)
	innerDecal.Transparency = 0.35
	innerDecal.Parent = inner

	return addTask(dur, folder, function(_dt: number, t: number)
		local grow = 0.16 + 0.84 * t
		local dNow = diam * grow
		inner.Size = Vector3.new(dNow, 0.06, dNow)
		inner.CFrame = CFrame.new(groundPos + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, t * 1.4, 0)
		outer.CFrame = CFrame.new(groundPos) * CFrame.Angles(0, -t * 0.8, 0)
		if t > 0.80 then
			local pulse = (t - 0.80) / 0.20
			outerDecal.Color3 = col:Lerp(Color3.fromRGB(255, 255, 232), pulse * 0.8)
			outerDecal.Transparency = 0.08
			innerDecal.Transparency = 0.12
		else
			outerDecal.Transparency = 0.22 - 0.10 * t
			innerDecal.Transparency = 0.42 - 0.22 * t
		end
		return nil
	end)
end

-- ================================================================ Prairie Slime Jump-Slam Impact Splash VFX
function PilgrammedVFX.PlaySlimeSlamImpact(pos: Vector3, radius: number)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = { getContainer() }
	local enemiesF = workspace:FindFirstChild("Enemies")
	if enemiesF then
		table.insert(filter, enemiesF)
	end
	rp.FilterDescendantsInstances = filter
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -24, 0), rp)
	local groundPos = if hit then (hit.Position + Vector3.new(0, 0.08, 0)) else (pos + Vector3.new(0, 0.08, 0))

	local slimeBright = Color3.fromRGB(118, 238, 102)
	local slimeDeep = Color3.fromRGB(56, 168, 62)
	local diam = math.max(4, radius * 2)

	local folder = Instance.new("Model")
	folder.Name = "SlimeSlamImpact"
	folder.Parent = getContainer()

	-- Expanding shockwave ring
	local ring = makeVfxPart("SlimeRing", Vector3.new(diam * 0.35, 0.06, diam * 0.35), slimeBright, Enum.Material.SmoothPlastic, 1)
	ring.CFrame = CFrame.new(groundPos)
	ring.Parent = folder
	local ringDecal = Instance.new("Decal")
	ringDecal.Face = Enum.NormalId.Top
	ringDecal.Texture = TEX.ShockwaveRing
	ringDecal.Color3 = slimeBright
	ringDecal.Transparency = 0.08
	ringDecal.Parent = ring

	-- Ground impact crack/splat mark
	local splat = makeVfxPart("SlimeSplat", Vector3.new(diam * 0.72, 0.05, diam * 0.72), slimeDeep, Enum.Material.SmoothPlastic, 1)
	splat.CFrame = CFrame.new(groundPos + Vector3.new(0, 0.02, 0)) * CFrame.Angles(0, math.random() * TWO_PI, 0)
	splat.Parent = folder
	local splatDecal = Instance.new("Decal")
	splatDecal.Face = Enum.NormalId.Top
	splatDecal.Texture = TEX.GroundCrack
	splatDecal.Color3 = slimeDeep
	splatDecal.Transparency = 0.22
	splatDecal.Parent = splat

	-- Splash droplet emitters
	local emitterPart = makeVfxPart("SlimeEmitter", Vector3.new(1, 0.4, 1), slimeBright, Enum.Material.SmoothPlastic, 1)
	emitterPart.CFrame = CFrame.new(groundPos + Vector3.new(0, 0.5, 0))
	emitterPart.Parent = folder

	local puffs = Instance.new("ParticleEmitter")
	puffs.Texture = TEX.CloudPuff
	puffs.Color = ColorSequence.new(slimeBright, slimeDeep)
	puffs.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.3),
		NumberSequenceKeypoint.new(0.45, 2.6),
		NumberSequenceKeypoint.new(1, 0.5),
	})
	puffs.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.7, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	puffs.Lifetime = NumberRange.new(0.32, 0.58)
	puffs.Speed = NumberRange.new(14, 28)
	puffs.SpreadAngle = Vector2.new(82, 82)
	puffs.Acceleration = Vector3.new(0, -42, 0)
	puffs.Drag = 2.4
	puffs.Rate = 0
	puffs.Parent = emitterPart
	puffs:Emit(math.max(8, math.floor(18 * q)))

	local flecks = Instance.new("ParticleEmitter")
	flecks.Texture = TEX.SparkFleck
	flecks.Color = ColorSequence.new(Color3.fromRGB(190, 255, 148), slimeBright)
	flecks.LightEmission = 0.55
	flecks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	flecks.Transparency = NumberSequence.new(0.05, 1)
	flecks.Lifetime = NumberRange.new(0.25, 0.52)
	flecks.Speed = NumberRange.new(18, 34)
	flecks.SpreadAngle = Vector2.new(75, 75)
	flecks.Acceleration = Vector3.new(0, -48, 0)
	flecks.Rate = 0
	flecks.Parent = emitterPart
	flecks:Emit(math.max(6, math.floor(14 * q)))

	addTask(0.75, folder, function(_dt: number, t: number)
		local eased = 1 - (1 - t) ^ 3
		local curD = diam * (0.35 + 0.85 * eased)
		ring.Size = Vector3.new(curD, 0.06, curD)
		ringDecal.Transparency = 0.08 + 0.92 * (t ^ 1.3)
		splatDecal.Transparency = 0.22 + 0.78 * (t ^ 1.8)
		return nil
	end)
end

-- ================================================================ Mossbud Burrow / Pop-Out Dirt & Leaf Burst VFX
function PilgrammedVFX.PlayMossBurrowBurst(pos: Vector3, isEmerge: boolean)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end

	local dirtLight = Color3.fromRGB(134, 102, 70)
	local dirtDark = Color3.fromRGB(78, 58, 40)
	local leafBright = Color3.fromRGB(118, 178, 82)
	local leafDeep = Color3.fromRGB(68, 118, 48)
	local petalRed = Color3.fromRGB(204, 108, 102)
	local groundPos = pos - Vector3.new(0, 1.5, 0)

	-- Earthy soil puffs bursting from grass
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = groundPos,
		dir = Vector3.yAxis,
		count = math.max(5, math.floor((if isEmerge then 12 else 8) * q)),
		color = ColorSequence.new(dirtLight, dirtDark),
		speed = if isEmerge then NumberRange.new(10, 22) else NumberRange.new(5, 13),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.65),
			NumberSequenceKeypoint.new(0.45, if isEmerge then 1.45 else 1.05),
			NumberSequenceKeypoint.new(1, 0.25),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16),
			NumberSequenceKeypoint.new(0.65, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.28, 0.48),
		spreadDeg = if isEmerge then 68 else 80,
		drag = 4.6,
		accel = Vector3.new(0, -22, 0),
		lightEmission = 0.02,
		lightInfluence = 0.72,
	})

	-- Moss & grass leaf flecks tossed upward
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = groundPos + Vector3.new(0, 0.2, 0),
		dir = Vector3.yAxis,
		count = math.max(5, math.floor((if isEmerge then 11 else 6) * q)),
		color = ColorSequence.new(leafBright, leafDeep),
		speed = if isEmerge then NumberRange.new(12, 24) else NumberRange.new(6, 14),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42),
			NumberSequenceKeypoint.new(0.6, 0.28),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.32, 0.54),
		spreadDeg = 64,
		drag = 3.2,
		accel = Vector3.new(0, -32, 0),
		lightEmission = 0.08,
		lightInfluence = 0.65,
	})

	if isEmerge then
		-- Subtle crimson petal flecks shaking loose from Mossbud's head flower
		emitPooledBurst({
			texture = TEX.SparkFleck,
			pos = groundPos + Vector3.new(0, 0.8, 0),
			dir = Vector3.yAxis,
			count = math.max(3, math.floor(5 * q)),
			color = ColorSequence.new(petalRed, Color3.fromRGB(162, 74, 72)),
			speed = NumberRange.new(7, 15),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.36),
				NumberSequenceKeypoint.new(0.7, 0.22),
				NumberSequenceKeypoint.new(1, 0),
			}),
			lifetime = NumberRange.new(0.38, 0.62),
			spreadDeg = 75,
			drag = 4.5,
			accel = Vector3.new(0, -14, 0),
			lightEmission = 0.06,
			lightInfluence = 0.70,
		})
	end
end

-- ================================================================ Mossbud Spinning Roll Telegraph & Ground Dust Trail (ZERO rings!)
function PilgrammedVFX.PlayMossRollDust(character: Model, root: BasePart, duration: number, isTelegraph: boolean): () -> ()
	if not (character.Parent and root.Parent) then
		return function() end
	end
	local q = getQualityAt(root.Position, true)
	if q <= 0 then
		return function() end
	end

	local dur = math.max(0.18, duration)
	local dirtCol = Color3.fromRGB(132, 106, 74)
	local grassCol = Color3.fromRGB(112, 166, 78)

	if isTelegraph then
		PilgrammedVFX.PlayHeavyBodyHighlight(character, dur, false)
	end

	local emitAcc = 0
	local interval = if isTelegraph then 0.11 else 0.055
	return addTask(dur, nil, function(dt: number)
		if not (character.Parent and root.Parent) then
			return true
		end
		if character:GetAttribute("EnemyState") ~= "Attack" then
			return true
		end
		emitAcc += dt
		if emitAcc >= interval then
			emitAcc = 0
			local back = -root.CFrame.LookVector
			local footPos = root.Position - Vector3.new(0, 1.55, 0) + back * (if isTelegraph then 0.3 else 1.2)
			emitPooledBurst({
				texture = TEX.CloudPuff,
				pos = footPos,
				dir = if isTelegraph then Vector3.new(0, 0.5, 0) else (back + Vector3.new(0, 0.38, 0)).Unit,
				count = if isTelegraph then math.max(2, math.floor(4 * q)) else math.max(3, math.floor(5 * q)),
				color = ColorSequence.new(dirtCol, Color3.fromRGB(186, 172, 144)),
				speed = if isTelegraph then NumberRange.new(4, 9) else NumberRange.new(7, 15),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.36),
					NumberSequenceKeypoint.new(0.45, if isTelegraph then 0.68 else 0.92),
					NumberSequenceKeypoint.new(1, 0.14),
				}),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.28),
					NumberSequenceKeypoint.new(0.7, 0.64),
					NumberSequenceKeypoint.new(1, 1),
				}),
				lifetime = NumberRange.new(0.20, 0.36),
				spreadDeg = if isTelegraph then 85 else 48,
				drag = 5.0,
				accel = Vector3.new(0, -8, 0),
				lightEmission = 0.03,
				lightInfluence = 0.65,
			})
			if not isTelegraph then
				emitPooledBurst({
					texture = TEX.SparkFleck,
					pos = footPos,
					dir = (back + Vector3.new(0, 0.55, 0)).Unit,
					count = math.max(2, math.floor(3 * q)),
					color = ColorSequence.new(grassCol, dirtCol),
					speed = NumberRange.new(9, 18),
					size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.30),
						NumberSequenceKeypoint.new(1, 0),
					}),
					lifetime = NumberRange.new(0.20, 0.34),
					spreadDeg = 42,
					drag = 3.6,
					accel = Vector3.new(0, -28, 0),
					lightEmission = 0.06,
					lightInfluence = 0.65,
				})
			end
		end
		return false
	end)
end

-- ================================================================ Living Rock Ambush Telegraph (Falling Ceiling Stones / Floor Crack Dust)
function PilgrammedVFX.PlayRockAmbushWarn(pos: Vector3, isCeiling: boolean)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end

	local rockLight = Color3.fromRGB(122, 114, 104)
	local rockDark = Color3.fromRGB(64, 58, 52)
	local dustTint = Color3.fromRGB(152, 142, 128)
	local oreGlint = Color3.fromRGB(218, 138, 72)

	local emitAcc = 0.08
	addTask(0.50, nil, function(dt: number)
		emitAcc += dt
		if emitAcc < 0.09 then
			return false
		end
		emitAcc = 0

		local jitter = Vector3.new((math.random() - 0.5) * 3.6, 0, (math.random() - 0.5) * 3.6)
		if isCeiling then
			-- Falling pebbles, stone flakes & cascading cavern dust from ceiling perch!
			local dropOrigin = pos + jitter + Vector3.new(0, -0.6, 0)
			emitPooledBurst({
				texture = TEX.SparkFleck,
				pos = dropOrigin,
				dir = Vector3.new(0, -1, 0),
				count = math.max(3, math.floor(6 * q)),
				color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rockLight),
					ColorSequenceKeypoint.new(0.65, rockDark),
					ColorSequenceKeypoint.new(1, oreGlint),
				}),
				speed = NumberRange.new(3, 9),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.55),
					NumberSequenceKeypoint.new(0.7, 0.42),
					NumberSequenceKeypoint.new(1, 0.08),
				}),
				lifetime = NumberRange.new(0.45, 0.72),
				spreadDeg = 32,
				drag = 0.6,
				accel = Vector3.new(0, -52, 0),
				lightEmission = 0.06,
				lightInfluence = 0.75,
			})
			emitPooledBurst({
				texture = TEX.CloudPuff,
				pos = dropOrigin,
				dir = Vector3.new(0, -1, 0),
				count = math.max(2, math.floor(4 * q)),
				color = ColorSequence.new(dustTint, rockDark),
				speed = NumberRange.new(2, 6),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.7),
					NumberSequenceKeypoint.new(0.5, 1.5),
					NumberSequenceKeypoint.new(1, 0.3),
				}),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.34),
					NumberSequenceKeypoint.new(0.7, 0.72),
					NumberSequenceKeypoint.new(1, 1),
				}),
				lifetime = NumberRange.new(0.42, 0.68),
				spreadDeg = 55,
				drag = 2.8,
				accel = Vector3.new(0, -12, 0),
				lightEmission = 0.02,
				lightInfluence = 0.75,
			})
		else
			-- Floor stone rumble: cracking dust clouds & rock chips erupting around base!
			local basePos = pos + jitter - Vector3.new(0, 3.2, 0)
			emitPooledBurst({
				texture = TEX.CloudPuff,
				pos = basePos,
				dir = Vector3.yAxis,
				count = math.max(3, math.floor(5 * q)),
				color = ColorSequence.new(dustTint, rockDark),
				speed = NumberRange.new(5, 11),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.7),
					NumberSequenceKeypoint.new(0.5, 1.45),
					NumberSequenceKeypoint.new(1, 0.3),
				}),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.28),
					NumberSequenceKeypoint.new(0.7, 0.68),
					NumberSequenceKeypoint.new(1, 1),
				}),
				lifetime = NumberRange.new(0.32, 0.52),
				spreadDeg = 72,
				drag = 4.2,
				accel = Vector3.new(0, -12, 0),
				lightEmission = 0.02,
				lightInfluence = 0.75,
			})
			emitPooledBurst({
				texture = TEX.SparkFleck,
				pos = basePos,
				dir = Vector3.yAxis,
				count = math.max(2, math.floor(5 * q)),
				color = ColorSequence.new(rockLight, rockDark),
				speed = NumberRange.new(9, 18),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.48),
					NumberSequenceKeypoint.new(0.7, 0.32),
					NumberSequenceKeypoint.new(1, 0),
				}),
				lifetime = NumberRange.new(0.30, 0.50),
				spreadDeg = 64,
				drag = 2.2,
				accel = Vector3.new(0, -40, 0),
				lightEmission = 0.04,
				lightInfluence = 0.78,
			})
		end
		return false
	end)
end

-- ================================================================ Living Rock Crash / Overhead Smash Impact (Cave Dust + Stone Shards + Ground Crack)
function PilgrammedVFX.PlayRockSlamImpact(pos: Vector3, radius: number)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.RespectCanCollide = true
	local filter: { Instance } = { getContainer() }
	local enemiesF = workspace:FindFirstChild("Enemies")
	if enemiesF then
		table.insert(filter, enemiesF)
	end
	rp.FilterDescendantsInstances = filter
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -24, 0), rp)
	local groundPos = if hit then (hit.Position + Vector3.new(0, 0.08, 0)) else (pos - Vector3.new(0, 3.6, 0))

	local rockLight = Color3.fromRGB(134, 124, 112)
	local rockDark = Color3.fromRGB(58, 52, 48)
	local dustLight = Color3.fromRGB(168, 158, 144)
	local oreFlash = Color3.fromRGB(236, 174, 96)
	local diam = math.max(5.5, radius * 1.48)

	-- Authentic cracked cavern stone floor mark (ZERO neon rings!)
	local crackPart = makeVfxPart("RockSlamCrack", Vector3.new(diam, 0.05, diam), rockDark, Enum.Material.SmoothPlastic, 1)
	crackPart.CFrame = CFrame.new(groundPos) * CFrame.Angles(0, math.random() * TWO_PI, 0)
	crackPart.Parent = getContainer()
	local crackDecal = Instance.new("Decal")
	crackDecal.Face = Enum.NormalId.Top
	crackDecal.Texture = TEX.GroundCrack
	crackDecal.Color3 = Color3.fromRGB(34, 30, 28)
	crackDecal.Transparency = 0.12
	crackDecal.Parent = crackPart

	addTask(1.45, crackPart, function(_dt: number, t: number)
		if t > 0.45 then
			local fade = (t - 0.45) / 0.55
			crackDecal.Transparency = 0.12 + 0.88 * (fade ^ 1.5)
		end
		return nil
	end)

	-- Dense radial cavern dust billow hugging the floor
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = groundPos + Vector3.new(0, 0.45, 0),
		dir = Vector3.yAxis,
		count = math.max(10, math.floor(22 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, dustLight),
			ColorSequenceKeypoint.new(0.55, rockLight),
			ColorSequenceKeypoint.new(1, rockDark),
		}),
		speed = NumberRange.new(14, 30),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.35),
			NumberSequenceKeypoint.new(0.4, 2.85),
			NumberSequenceKeypoint.new(1, 0.85),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(0.6, 0.48),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.42, 0.78),
		spreadDeg = 82,
		drag = 3.8,
		accel = Vector3.new(0, -10, 0),
		lightEmission = 0.03,
		lightInfluence = 0.74,
	})

	-- Flying shattered rock & ore shards
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = groundPos + Vector3.new(0, 0.75, 0),
		dir = Vector3.yAxis,
		count = math.max(8, math.floor(16 * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, oreFlash),
			ColorSequenceKeypoint.new(0.35, rockLight),
			ColorSequenceKeypoint.new(1, rockDark),
		}),
		speed = NumberRange.new(18, 36),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.65, 0.48),
			NumberSequenceKeypoint.new(1, 0),
		}),
		lifetime = NumberRange.new(0.35, 0.64),
		spreadDeg = 68,
		drag = 2.0,
		accel = Vector3.new(0, -54, 0),
		lightEmission = 0.14,
		lightInfluence = 0.65,
	})
end

-- ================================================================ Ambush Exclamation (!) BillboardGui (Ink/Serif Pop above Player Head!)
function PilgrammedVFX.PlayAmbushExclamation(character: Model, duration: number?)
	if not character.Parent then
		return
	end
	local headInst = character:FindFirstChild("Head")
	local hrpInst = character:FindFirstChild("HumanoidRootPart")
	local adornee: BasePart? = if headInst and headInst:IsA("BasePart")
		then headInst
		elseif hrpInst and hrpInst:IsA("BasePart") then hrpInst
		else nil
	if not adornee then
		return
	end

	-- Replace any active ambush exclamation on this character cleanly so rapid triggers never overlap
	local prev = adornee:FindFirstChild("PilgrammedAmbushExcl")
	if prev then
		prev:Destroy()
	end

	local dur = math.clamp(duration or 0.90, 0.55, 1.35)
	local reduced = VfxAssets.IsReducedMotion()
	local baseY = if adornee == headInst then 2.35 else 4.10

	local bb = Instance.new("BillboardGui")
	bb.Name = "PilgrammedAmbushExcl"
	bb.Adornee = adornee
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(78, 92)
	bb.StudsOffset = Vector3.new(0, baseY, 0)
	bb.MaxDistance = 90
	bb.Parent = adornee

	local holder = Instance.new("Frame")
	holder.Name = "PopHolder"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Parent = bb

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = if reduced then 1.0 else 0.22
	uiScale.Parent = holder

	-- Subtle ink drop-shadow offset behind the serif '!'
	local shadow = Instance.new("TextLabel")
	shadow.Name = "InkShadow"
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Position = UDim2.fromOffset(3, 4)
	shadow.BackgroundTransparency = 1
	shadow.FontFace = INK_SERIF_FONT
	shadow.Text = "!"
	shadow.TextScaled = true
	shadow.TextColor3 = Color3.fromRGB(12, 10, 14)
	shadow.TextTransparency = 0.25
	shadow.ZIndex = 1
	shadow.Parent = holder

	-- Crisp Pilgrammed hand-inked serif exclamation mark ('!') in bright warning crimson-gold with bold black ink outline!
	local lbl = Instance.new("TextLabel")
	lbl.Name = "ExclMark"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Position = UDim2.fromScale(0, 0)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = INK_SERIF_FONT
	lbl.Text = "!"
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(255, 76, 62)
	lbl.TextTransparency = 0
	lbl.ZIndex = 2
	lbl.Parent = holder

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(16, 13, 18)
	stroke.Thickness = 4.2
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Transparency = 0
	stroke.Parent = lbl

	Debris:AddItem(bb, dur + 0.25)

	addTask(dur, nil, function(_dt: number, t: number)
		if not bb.Parent or not adornee.Parent then
			return true
		end
		if not reduced then
			if t < 0.16 then
				-- Elastic pop-in overshoot (0.22 -> 1.28)
				local u = t / 0.16
				local ease = 1 - (1 - u) ^ 3
				uiScale.Scale = 0.22 + 1.06 * ease
				bb.StudsOffset = Vector3.new(0, baseY - 0.35 + 0.72 * ease, 0)
				holder.Rotation = math.sin(u * math.pi) * -7.0
			elseif t < 0.30 then
				-- Settle bounce (1.28 -> 1.0)
				local u = (t - 0.16) / 0.14
				uiScale.Scale = 1.28 - 0.28 * u
				bb.StudsOffset = Vector3.new(0, baseY + 0.37 - 0.12 * u, 0)
				holder.Rotation = (1 - u) * 3.5
			else
				uiScale.Scale = 1.0
				holder.Rotation = 0
				bb.StudsOffset = Vector3.new(0, baseY + 0.25 + (t - 0.30) * 0.28, 0)
			end
		end

		if t > 0.72 then
			local fade = (t - 0.72) / 0.28
			local a = math.clamp(fade ^ 1.35, 0, 1)
			lbl.TextTransparency = a
			stroke.Transparency = a
			shadow.TextTransparency = math.clamp(0.25 + 0.75 * a, 0, 1)
		end
		return false
	end, function()
		if bb.Parent then
			bb:Destroy()
		end
	end)
end

-- ================================================================ FNAF World-Style 2D Ink Chomp / Bite VFX
-- Localized 2D BillboardGui white-and-black ink jaws that snap shut rapidly on the bitten target (~0.35s)
-- without ever obstructing the whole screen!
function PilgrammedVFX.PlayFilthBite2D(targetModel: Model?, worldPos: Vector3?)
	local pos = worldPos
	local adornee: BasePart? = nil
	if targetModel and targetModel.Parent then
		local hrp = targetModel:FindFirstChild("HumanoidRootPart")
		local torso = targetModel:FindFirstChild("Torso")
		if hrp and hrp:IsA("BasePart") then
			adornee = hrp
			pos = pos or hrp.Position
		elseif torso and torso:IsA("BasePart") then
			adornee = torso
			pos = pos or torso.Position
		end
	end
	if not pos then
		return
	end
	if getQualityAt(pos, true) <= 0 then
		return
	end

	local tempAnchor: Part? = nil
	if not adornee then
		local a = makeVfxPart("FilthBiteAnchor", Vector3.new(0.2, 0.2, 0.2), WHITE, Enum.Material.SmoothPlastic, 1)
		a.CFrame = CFrame.new(pos)
		a.Parent = getContainer()
		adornee = a
		tempAnchor = a
	end
	local host = adornee :: BasePart

	local reduced = VfxAssets.IsReducedMotion()
	local dur = 0.36

	local bb = Instance.new("BillboardGui")
	bb.Name = "FilthBite2D"
	bb.Adornee = host
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromScale(4.6, 4.2) -- localized right over target torso, never blocks screen!
	bb.StudsOffset = Vector3.new(0, 0.25, 0)
	bb.MaxDistance = 120
	bb.Parent = host

	local holder = Instance.new("Frame")
	holder.Name = "BiteHolder"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ClipsDescendants = false
	holder.Rotation = if reduced then 0 else (math.random() * 12 - 6)
	holder.Parent = bb

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = if reduced then 1.0 else 0.92
	uiScale.Parent = holder

	local upper = Instance.new("ImageLabel")
	upper.Name = "UpperJaw"
	upper.AnchorPoint = Vector2.new(0.5, 0)
	upper.Position = UDim2.fromScale(0.5, if reduced then 0.04 else -0.20)
	upper.Size = UDim2.fromScale(1.0, 0.56)
	upper.BackgroundTransparency = 1
	upper.Image = TEX.BiteJawUpper
	upper.ScaleType = Enum.ScaleType.Stretch
	upper.ImageTransparency = 0
	upper.ZIndex = 2
	upper.Parent = holder

	local lower = Instance.new("ImageLabel")
	lower.Name = "LowerJaw"
	lower.AnchorPoint = Vector2.new(0.5, 1)
	lower.Position = UDim2.fromScale(0.5, if reduced then 0.96 else 1.20)
	lower.Size = UDim2.fromScale(1.0, 0.56)
	lower.BackgroundTransparency = 1
	lower.Image = TEX.BiteJawLower
	lower.ScaleType = Enum.ScaleType.Stretch
	lower.ImageTransparency = 0
	lower.ZIndex = 2
	lower.Parent = holder

	Debris:AddItem(bb, dur + 0.18)
	if tempAnchor then
		Debris:AddItem(tempAnchor, dur + 0.22)
	end

	addTask(dur, nil, function(_dt: number, t: number)
		if not bb.Parent or not host.Parent then
			return true
		end
		if not reduced then
			if t < 0.28 then
				-- Fast violent chomp snap shut (upper plunges down, lower slams up so fangs interlock!)
				local u = t / 0.28
				local slam = u * u * u
				upper.Position = UDim2.fromScale(0.5, -0.18 + 0.24 * slam)
				lower.Position = UDim2.fromScale(0.5, 1.18 - 0.24 * slam)
				uiScale.Scale = 0.92 + 0.16 * slam
			elseif t < 0.46 then
				-- Impact clamp hold + brief elastic recoil pop (1.14 -> 1.0)
				local u = (t - 0.28) / 0.18
				local pop = math.sin(u * math.pi)
				upper.Position = UDim2.fromScale(0.5, 0.06 + 0.015 * pop)
				lower.Position = UDim2.fromScale(0.5, 0.94 - 0.015 * pop)
				uiScale.Scale = 1.0 + 0.14 * pop
			else
				-- Crisp fade out while slightly relaxing jaw grip
				local fade = (t - 0.46) / 0.54
				local a = math.clamp(fade ^ 1.35, 0, 1)
				upper.Position = UDim2.fromScale(0.5, 0.06 - 0.04 * fade)
				lower.Position = UDim2.fromScale(0.5, 0.94 + 0.04 * fade)
				uiScale.Scale = 1.0 - 0.05 * fade
				upper.ImageTransparency = a
				lower.ImageTransparency = a
			end
		else
			if t > 0.42 then
				local a = math.clamp((t - 0.42) / 0.58, 0, 1)
				upper.ImageTransparency = a
				lower.ImageTransparency = a
			end
		end
		return false
	end, function()
		if bb.Parent then
			bb:Destroy()
		end
		if tempAnchor and tempAnchor.Parent then
			tempAnchor:Destroy()
		end
	end)
end

-- ================================================================ Death Smoke Poof VFX (Pilgrammed Ragdoll Despawn)
-- Billowing hand-painted CloudPuff smoke clouds + gentle rising dust flecks (100% client-only, pooled, zero Neon blocks!)
function PilgrammedVFX.PlayDeathSmokePoof(pos: Vector3, sizeScale: number?)
	local sc = math.clamp(sizeScale or 1.0, 0.55, 2.2)
	local q = getQualityAt(pos, false)
	if q <= 0 then
		return
	end

	local smokeBright = Color3.fromRGB(238, 236, 232)
	local smokeMid = Color3.fromRGB(192, 190, 186)
	local smokeShadow = Color3.fromRGB(142, 140, 138)
	local centerPos = pos + Vector3.new(0, 0.45 * sc, 0)

	-- 1. Main billowing smoke clouds bursting gently outward & drifting upward
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = centerPos,
		dir = Vector3.yAxis,
		count = math.max(6, math.floor(13 * sc * q)),
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, smokeBright),
			ColorSequenceKeypoint.new(0.55, smokeMid),
			ColorSequenceKeypoint.new(1, smokeShadow),
		}),
		speed = NumberRange.new(4.2 * sc, 10.5 * sc),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.95 * sc),
			NumberSequenceKeypoint.new(0.32, 2.35 * sc),
			NumberSequenceKeypoint.new(0.78, 2.85 * sc),
			NumberSequenceKeypoint.new(1, 1.40 * sc),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(0.45, 0.42),
			NumberSequenceKeypoint.new(0.82, 0.78),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.46, 0.78),
		spreadDeg = 180,
		drag = 4.2,
		accel = Vector3.new(0, 6.5, 0),
		lightEmission = 0.05,
		lightInfluence = 0.72,
	})

	-- 2. Crisp bright center poof pop right over the vanishing torso
	emitPooledBurst({
		texture = TEX.CloudPuff,
		pos = centerPos,
		dir = Vector3.yAxis,
		count = math.max(3, math.floor(5 * q)),
		color = ColorSequence.new(Color3.fromRGB(250, 248, 244), smokeMid),
		speed = NumberRange.new(1.4 * sc, 3.8 * sc),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.25 * sc),
			NumberSequenceKeypoint.new(0.35, 3.10 * sc),
			NumberSequenceKeypoint.new(1, 2.20 * sc),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(0.55, 0.56),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.34, 0.54),
		spreadDeg = 140,
		drag = 5.0,
		accel = Vector3.new(0, 4.0, 0),
		lightEmission = 0.08,
		lightInfluence = 0.68,
	})

	-- 3. Subtle rising pale dust wisps lingering as the smoke clears
	emitPooledBurst({
		texture = TEX.SparkFleck,
		pos = centerPos,
		dir = Vector3.yAxis,
		count = math.max(4, math.floor(7 * sc * q)),
		color = ColorSequence.new(smokeBright, smokeMid),
		speed = NumberRange.new(3.5 * sc, 8.2 * sc),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34 * sc),
			NumberSequenceKeypoint.new(0.6, 0.22 * sc),
			NumberSequenceKeypoint.new(1, 0),
		}),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		}),
		lifetime = NumberRange.new(0.42, 0.72),
		spreadDeg = 160,
		drag = 3.2,
		accel = Vector3.new(0, 8.5, 0),
		lightEmission = 0.08,
		lightInfluence = 0.70,
	})
end

return PilgrammedVFX
