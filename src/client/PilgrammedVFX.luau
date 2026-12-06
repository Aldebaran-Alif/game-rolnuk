--!strict
-- Pilgrammed-inspired stylized R6 movement VFX (client-only):
-- Roll / Side Dash dust puffs + launch ring + speed lines,
-- Continuous Dive wind ribbons + air streaks + landing shockwave burst,
-- Double Jump hollow air rings + radial foot clouds + lift streaks.
-- Uses one Heartbeat loop that disconnects when idle, zero external asset IDs,
-- distance culling, ReducedMotion awareness, and guaranteed cleanup.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local PilgrammedVFX = {}

local NEAR_CULL_DIST = 110
local FAR_CULL_DIST = 210
local RING_SEGMENTS = 10
local TWO_PI = 2 * math.pi

local WHITE = Color3.fromRGB(246, 250, 255)
local WIND_TINT = Color3.fromRGB(214, 236, 255)
local DEFAULT_DUST = Color3.fromRGB(196, 198, 204)

-- Dedicated VFX container in Workspace
local function getContainer(): Folder
	local existing = workspace:FindFirstChild("_PilgrammedVFX")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_PilgrammedVFX"
	f.Parent = workspace
	return f
end

-- Distance & quality factor (1 = full, 0.5 = mid/reduced motion, 0 = culled)
local function getQualityAt(pos: Vector3, important: boolean): number
	local cam = workspace.CurrentCamera
	if not important and cam then
		local dist = (pos - cam.CFrame.Position).Magnitude
		if dist > FAR_CULL_DIST then
			return 0
		elseif dist > NEAR_CULL_DIST then
			return 0.5
		end
	end
	if GuiService.ReducedMotionEnabled then
		return 0.55
	end
	return 1.0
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
		-- Blend floor color slightly toward bright dusty white so puffs stay readable on dark floors
		local c = hit.Instance.Color:Lerp(DEFAULT_DUST, 0.52)
		return c, hit.Position
	end
	return DEFAULT_DUST, root.Position - Vector3.new(0, 3.0, 0)
end

-- ================================================================ Active Effect Runner (Single Heartbeat)
type EffectTask = {
	elapsed: number,
	duration: number,
	model: Model?,
	step: (dt: number, t: number, elapsed: number) -> boolean?, -- return true to finish early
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

-- ================================================================ Primitive Builders
-- One-shot ParticleEmitter burst on a tiny anchored anchor part (guaranteed cleanup)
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
	if count <= 0 then
		return
	end
	local holder = makeVfxPart("BurstAnchor", Vector3.new(0.2, 0.2, 0.2), color, Enum.Material.SmoothPlastic, 1)
	local flat = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.yAxis
	holder.CFrame = CFrame.lookAt(pos, pos + flat)
	holder.Parent = getContainer()

	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.Color = ColorSequence.new(color)
	pe.LightInfluence = lightInfluence
	pe.LightEmission = if lightInfluence == 0 then 0.35 else 0.1
	pe.Speed = speedRange
	pe.Drag = 6
	pe.Lifetime = lifetime
	pe.SpreadAngle = Vector2.new(spreadDeg, spreadDeg)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeStart),
		NumberSequenceKeypoint.new(0.5, sizeStart * 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.65, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-120, 120)
	pe.Parent = holder

	pe:Emit(count)
	Debris:AddItem(holder, lifetime.Max + 0.35)
end

-- Crisp hollow segmented air ring (expands cleanly with cubic ease-out, never covers character center)
local function spawnHollowRing(
	cf: CFrame, -- ring lies in the local XZ plane of cf (local Y is the ring normal)
	startRadius: number,
	endRadius: number,
	startThick: number,
	endThick: number,
	duration: number,
	color: Color3,
	material: Enum.Material,
	startTrans: number,
	driftPerSec: Vector3?
)
	local model = Instance.new("Model")
	model.Name = "AirRing"
	local segs: { Part } = table.create(RING_SEGMENTS)
	local angles: { number } = table.create(RING_SEGMENTS)
	local chordRatio = 2 * math.tan(math.pi / RING_SEGMENTS) * 1.06

	for i = 1, RING_SEGMENTS do
		local a = (i - 1) / RING_SEGMENTS * TWO_PI
		angles[i] = a
		local p = makeVfxPart("Seg", Vector3.new(startRadius * chordRatio, startThick, startThick), color, material, startTrans)
		p.Parent = model
		segs[i] = p
	end
	model.Parent = getContainer()

	local drift = driftPerSec or Vector3.zero
	addTask(duration, model, function(_dt: number, t: number, elapsed: number)
		local ease = 1 - (1 - t) ^ 3
		local r = startRadius + (endRadius - startRadius) * ease
		local thick = startThick + (endThick - startThick) * ease
		local segLen = r * chordRatio
		local trans = startTrans + (1 - startTrans) * (t ^ 1.4)
		local baseCF = cf + drift * elapsed

		for i = 1, RING_SEGMENTS do
			local a = angles[i]
			local localCF = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r)
			local seg = segs[i]
			seg.Size = Vector3.new(segLen, thick, thick)
			seg.Transparency = trans
			seg.CFrame = baseCF * localCF
		end
		return false
	end)
end

-- Stylized blocky/rounded Pilgrammed dust/cloud puff cluster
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

-- Sleek directional wind streak (shoots backward opposite motion and shrinks cleanly)
local function spawnWindStreak(
	startPos: Vector3,
	dir: Vector3,
	length: number,
	thickness: number,
	speed: number,
	duration: number,
	color: Color3
)
	local d = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(0, 0, -1)
	local model = Instance.new("Model")
	model.Name = "WindStreak"
	local p = makeVfxPart("Streak", Vector3.new(thickness, thickness, length), color, Enum.Material.Neon, 0.2)
	p.CFrame = CFrame.lookAt(startPos, startPos + d)
	p.Parent = model
	model.Parent = getContainer()

	local pos = startPos
	addTask(duration, model, function(dt: number, t: number)
		pos += d * (speed * (1 - t * 0.5) * dt)
		local curLen = length * (1 - t * 0.65)
		local curThick = thickness * (1 - t)
		p.Size = Vector3.new(math.max(0.02, curThick), math.max(0.02, curThick), math.max(0.05, curLen))
		p.Transparency = 0.2 + 0.8 * (t ^ 1.3)
		p.CFrame = CFrame.lookAt(pos, pos + d)
		return false
	end)
end

-- ================================================================ 1. Roll / Side Dash VFX
function PilgrammedVFX.PlayRollDash(character: Model, root: BasePart, moveDir: Vector3, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local dir = Vector3.new(moveDir.X, 0, moveDir.Z)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local back = -dir
	local right = Vector3.yAxis:Cross(dir)
	if right.Magnitude < 1e-4 then
		right = Vector3.xAxis
	else
		right = right.Unit
	end

	local floorColor, floorPos = sampleFloorColor(character, root)
	local launchPos = root.Position - Vector3.new(0, 0.5, 0)

	-- 1. Crisp vertical wind ring perpendicular to dash direction
	local ringCF = CFrame.lookAt(launchPos, launchPos + dir) * CFrame.Angles(math.rad(90), 0, 0)
	spawnHollowRing(ringCF, 1.1, 4.1, 0.22, 0.03, 0.24, WHITE, Enum.Material.Neon, 0.22, back * 4)

	-- 2. Floor-aware blocky/rounded dust puffs kicked backward
	local puffCount = math.max(3, math.floor(7 * q))
	local puffs: { PuffData } = table.create(puffCount)
	for i = 1, puffCount do
		local spread = (math.random() - 0.5) * 2.2
		local startSize = 0.55 + math.random() * 0.4
		local puffCol = if i % 3 == 0 then WHITE else floorColor
		local shape = if i % 2 == 0 then Enum.PartType.Block else Enum.PartType.Ball
		local p = makeVfxPart("DustPuff", Vector3.new(startSize, startSize, startSize), puffCol, Enum.Material.SmoothPlastic, 0.15, shape)
		puffs[i] = {
			part = p,
			pos = floorPos + Vector3.new(0, 0.45 + math.random() * 0.4, 0) + right * (spread * 0.65) + back * (math.random() * 0.6),
			vel = back * (10 + math.random() * 10) + right * (spread * 5) + Vector3.new(0, 3 + math.random() * 4.5, 0),
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 8, (math.random() - 0.5) * 8, (math.random() - 0.5) * 8),
			startSize = startSize,
			endSize = startSize * (1.7 + math.random() * 0.5),
			drag = 5.5,
			gravityY = -3,
			startTrans = 0.15,
		}
	end
	spawnPuffCluster(puffs, 0.42)

	-- 3. Crisp backward dust/air motes
	emitSparkBurst(
		floorPos + Vector3.new(0, 0.8, 0),
		back + Vector3.new(0, 0.25, 0),
		math.floor(10 * q),
		floorColor,
		NumberRange.new(10, 22),
		0.45,
		NumberRange.new(0.22, 0.38),
		45,
		0.25
	)

	-- 4. Staggered trailing speed lines + small rolling trail puffs while moving (~0.32s)
	local trailAcc = 0
	local streakAcc = 0
	addTask(0.32, nil, function(dt: number)
		if not (character.Parent and root.Parent) then
			return true
		end
		streakAcc += dt
		if streakAcc >= 0.075 then
			streakAcc = 0
			local sideOff = (if math.random() > 0.5 then 1 else -1) * (1.1 + math.random() * 0.8)
			local yOff = -0.6 + math.random() * 2.0
			spawnWindStreak(
				root.Position + right * sideOff + Vector3.new(0, yOff, 0),
				back,
				2.6 + math.random() * 1.4,
				0.10,
				24,
				0.18,
				if math.random() > 0.4 then WHITE else WIND_TINT
			)
		end
		trailAcc += dt
		if trailAcc >= 0.10 and q >= 0.7 then
			trailAcc = 0
			local fCol, fPos = sampleFloorColor(character, root)
			local s = 0.45 + math.random() * 0.25
			local p = makeVfxPart("TrailDust", Vector3.new(s, s, s), fCol, Enum.Material.SmoothPlastic, 0.22, Enum.PartType.Block)
			spawnPuffCluster({
				{
					part = p,
					pos = fPos + Vector3.new(0, 0.35, 0) + right * ((math.random() - 0.5) * 1.0),
					vel = back * (6 + math.random() * 5) + Vector3.new(0, 2.5 + math.random() * 2.5, 0),
					rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
					rotVel = Vector3.new(5, -4, 6),
					startSize = s,
					endSize = s * 1.8,
					drag = 6.0,
					gravityY = -2,
					startTrans = 0.22,
				},
			}, 0.30)
		end
		return false
	end)
end

-- ================================================================ 2. Continuous Dive VFX (Launch + Stream + Landing)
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

	-- 1. Double staggered Pilgrammed launch air rings (punchy airborne kickoff!)
	local ringCF = CFrame.lookAt(root.Position, root.Position + dir) * CFrame.Angles(math.rad(90), 0, 0)
	spawnHollowRing(ringCF, 1.3, 5.4, 0.26, 0.03, 0.28, WHITE, Enum.Material.Neon, 0.14, back * 5)
	task.delay(0.05, function()
		if root.Parent then
			local ringCF2 = CFrame.lookAt(root.Position, root.Position + dir) * CFrame.Angles(math.rad(90), 0, 0)
			spawnHollowRing(ringCF2, 0.9, 4.0, 0.18, 0.02, 0.24, WIND_TINT, Enum.Material.Neon, 0.24, back * 4)
		end
	end)

	-- 2. Directional white air-mote kickoff burst
	emitSparkBurst(
		root.Position,
		back,
		math.floor(12 * q),
		WHITE,
		NumberRange.new(12, 26),
		0.4,
		NumberRange.new(0.22, 0.36),
		40,
		0
	)

	-- 3. Dual sleek tapered white wind Trails on left & right wingtips while diving
	local cleanupObjs: { Instance } = {}
	local function attachRibbon(offsetX: number)
		local a0 = Instance.new("Attachment")
		a0.Name = "DiveTrailA0"
		a0.Position = Vector3.new(offsetX, 0.22, 0.2)
		a0.Parent = root

		local a1 = Instance.new("Attachment")
		a1.Name = "DiveTrailA1"
		a1.Position = Vector3.new(offsetX, -0.22, 0.2)
		a1.Parent = root

		local trail = Instance.new("Trail")
		trail.Name = "DiveWindTrail"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.26
		trail.MinLength = 0.05
		trail.FaceCamera = true
		trail.LightInfluence = 0
		trail.LightEmission = 0.35
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(1, WIND_TINT),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.6, 0.65),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = root

		table.insert(cleanupObjs, trail)
		table.insert(cleanupObjs, a0)
		table.insert(cleanupObjs, a1)
	end

	attachRibbon(1.25)
	attachRibbon(-1.25)

	-- 4. Continuous wind speed-lines streaming around diving character until StopDive() is called
	local streakAcc = 0
	local stopTask = addTask(0, nil, function(dt: number)
		if not (character.Parent and root.Parent) then
			return true
		end
		streakAcc += dt
		local interval = if q >= 0.8 then 0.06 else 0.11
		if streakAcc >= interval then
			streakAcc = 0
			local vel = root.AssemblyLinearVelocity
			local flowBack = if vel.Magnitude > 4 then -vel.Unit else back
			local right = Vector3.yAxis:Cross(flowBack)
			if right.Magnitude < 1e-4 then
				right = Vector3.xAxis
			else
				right = right.Unit
			end
			local sideOff = (if math.random() > 0.5 then 1 else -1) * (1.0 + math.random() * 1.1)
			local yOff = (math.random() - 0.5) * 1.6
			spawnWindStreak(
				root.Position + right * sideOff + Vector3.new(0, yOff, 0),
				flowBack,
				3.2 + math.random() * 1.6,
				0.09,
				26,
				0.20,
				if math.random() > 0.35 then WHITE else WIND_TINT
			)
		end
		return false
	end, function()
		-- Fade ribbons gracefully instead of popping them abruptly
		for _, obj in cleanupObjs do
			if obj:IsA("Trail") then
				obj.Enabled = false
				Debris:AddItem(obj, 0.35)
			else
				Debris:AddItem(obj, 0.35)
			end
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
	local groundCF = CFrame.new(floorPos + Vector3.new(0, 0.18, 0))

	-- Expanding flat ground shockwave ring
	spawnHollowRing(groundCF, 1.4, 6.0, 0.24, 0.03, 0.30, floorColor:Lerp(WHITE, 0.45), Enum.Material.SmoothPlastic, 0.18)

	-- 360-deg radial dust burst around landing impact
	local count = math.max(5, math.floor(10 * q))
	local puffs: { PuffData } = table.create(count)
	for i = 1, count do
		local a = (i / count) * TWO_PI + (math.random() - 0.5) * 0.3
		local radDir = Vector3.new(math.cos(a), 0, math.sin(a))
		local startSize = 0.65 + math.random() * 0.45
		local shape = if i % 2 == 0 then Enum.PartType.Block else Enum.PartType.Ball
		local p = makeVfxPart("LandDust", Vector3.new(startSize, startSize, startSize), floorColor, Enum.Material.SmoothPlastic, 0.12, shape)
		puffs[i] = {
			part = p,
			pos = floorPos + radDir * 1.1 + Vector3.new(0, 0.4, 0),
			vel = radDir * (14 + math.random() * 8) + Vector3.new(0, 4 + math.random() * 4, 0),
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 9, (math.random() - 0.5) * 9, (math.random() - 0.5) * 9),
			startSize = startSize,
			endSize = startSize * 2.1,
			drag = 5.0,
			gravityY = -6,
			startTrans = 0.12,
		}
	end
	spawnPuffCluster(puffs, 0.48)

	emitSparkBurst(
		floorPos + Vector3.new(0, 0.5, 0),
		Vector3.yAxis,
		math.floor(14 * q),
		floorColor,
		NumberRange.new(8, 18),
		0.5,
		NumberRange.new(0.25, 0.45),
		80,
		0.3
	)
end

-- ================================================================ 3. Double Jump / Wall Jump VFX
function PilgrammedVFX.PlayDoubleJump(character: Model, root: BasePart, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local feetPos = root.Position - Vector3.new(0, 2.5, 0)

	-- 1. Signature Pilgrammed Jumpmaster crisp white horizontal air ring under feet
	spawnHollowRing(CFrame.new(feetPos), 1.0, 5.2, 0.24, 0.03, 0.30, WHITE, Enum.Material.Neon, 0.12, Vector3.new(0, -1.2, 0))

	-- 2. Staggered tighter inner air ring for crisp layered read
	task.delay(0.045, function()
		if character.Parent and root.Parent then
			spawnHollowRing(CFrame.new(feetPos + Vector3.new(0, 0.35, 0)), 0.75, 3.5, 0.16, 0.02, 0.24, WIND_TINT, Enum.Material.Neon, 0.20, Vector3.new(0, -0.5, 0))
		end
	end)

	-- 3. Radial blocky white air-cloud puffs kicking outward beneath soles
	local puffCount = math.max(4, math.floor(7 * q))
	local puffs: { PuffData } = table.create(puffCount)
	for i = 1, puffCount do
		local a = (i / puffCount) * TWO_PI + (math.random() - 0.5) * 0.25
		local radDir = Vector3.new(math.cos(a), 0, math.sin(a))
		local startSize = 0.52 + math.random() * 0.32
		local col = if i % 2 == 0 then WHITE else WIND_TINT
		local p = makeVfxPart("AirCloud", Vector3.new(startSize, startSize, startSize), col, Enum.Material.SmoothPlastic, 0.18, Enum.PartType.Block)
		puffs[i] = {
			part = p,
			pos = feetPos + radDir * 0.8,
			vel = radDir * (11 + math.random() * 6) + Vector3.new(0, -2.5 - math.random() * 2.5, 0),
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 7, (math.random() - 0.5) * 7, (math.random() - 0.5) * 7),
			startSize = startSize,
			endSize = startSize * 1.9,
			drag = 5.5,
			gravityY = -1.5,
			startTrans = 0.18,
		}
	end
	spawnPuffCluster(puffs, 0.36)

	-- 4. Vertical upward lift streaks flanking the body
	local streakCount = if q >= 0.8 then 3 else 2
	for i = 1, streakCount do
		local a = (i / streakCount) * TWO_PI + math.random()
		local off = Vector3.new(math.cos(a) * 1.35, -1.2, math.sin(a) * 1.35)
		spawnWindStreak(root.Position + off, Vector3.yAxis, 2.4, 0.08, 22, 0.20, WHITE)
	end

	-- 5. Crisp radial white air sparkle burst
	emitSparkBurst(
		feetPos,
		-Vector3.yAxis,
		math.floor(12 * q),
		WHITE,
		NumberRange.new(8, 16),
		0.38,
		NumberRange.new(0.20, 0.34),
		75,
		0
	)
end

-- ================================================================ 4. Combat Dodge / Hit / Telegraph Micro-VFX
function PilgrammedVFX.PlayDodgeFlash(character: Model, root: BasePart, important: boolean)
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end
	local cyan = Color3.fromRGB(162, 240, 255)
	spawnHollowRing(CFrame.new(root.Position), 1.4, 5.0, 0.24, 0.03, 0.26, cyan, Enum.Material.Neon, 0.08)
	emitSparkBurst(root.Position, Vector3.yAxis, math.floor(14 * q), cyan, NumberRange.new(10, 22), 0.36, NumberRange.new(0.20, 0.36), 180, 0)
end

function PilgrammedVFX.PlayHitSparks(pos: Vector3, important: boolean)
	local q = getQualityAt(pos, important)
	if q <= 0 then
		return
	end
	local hitCol = Color3.fromRGB(255, 88, 76)
	spawnHollowRing(CFrame.new(pos), 0.8, 3.8, 0.20, 0.03, 0.20, hitCol, Enum.Material.Neon, 0.14)
	emitSparkBurst(pos, Vector3.yAxis, math.floor(12 * q), hitCol, NumberRange.new(10, 24), 0.40, NumberRange.new(0.18, 0.34), 180, 0)
end

function PilgrammedVFX.PlayBladeGlint(part: BasePart, heavy: boolean)
	if not part.Parent then
		return
	end
	local q = getQualityAt(part.Position, false)
	if q <= 0 then
		return
	end
	local tipAtt = part:FindFirstChild("BladeTip")
	local col = if heavy then Color3.fromRGB(255, 76, 52) else Color3.fromRGB(255, 232, 148)
	local startPos = if tipAtt and tipAtt:IsA("Attachment") then tipAtt.WorldPosition else part.Position

	-- Crisp shrinking/expanding telegraph glint + star ring right on the blade tip
	local model = Instance.new("Model")
	model.Name = "TelegraphGlint"
	local core = makeVfxPart("GlintCore", Vector3.new(0.35, 0.35, 0.35), WHITE, Enum.Material.Neon, 0.05, Enum.PartType.Ball)
	local barH = makeVfxPart("GlintH", Vector3.new(2.2, 0.14, 0.14), col, Enum.Material.Neon, 0.08)
	local barV = makeVfxPart("GlintV", Vector3.new(0.14, 2.2, 0.14), col, Enum.Material.Neon, 0.08)
	core.Parent = model
	barH.Parent = model
	barV.Parent = model
	model.Parent = getContainer()

	local dur = if heavy then 0.42 else 0.28
	local maxLen = if heavy then 3.4 else 2.3
	addTask(dur, model, function(_dt: number, t: number)
		if not part.Parent then
			return true
		end
		local pos = if tipAtt and tipAtt:IsA("Attachment") then tipAtt.WorldPosition else part.Position
		local cam = workspace.CurrentCamera
		local cf = if cam then CFrame.lookAt(pos, cam.CFrame.Position) else CFrame.new(pos)
		local pulse = math.sin(math.pi * t)
		local s = 0.25 + 0.55 * pulse
		local len = 0.4 + maxLen * pulse
		local trans = 0.05 + 0.95 * (t ^ 1.6)
		core.Size = Vector3.new(s, s, s)
		core.Transparency = trans
		core.CFrame = cf
		barH.Size = Vector3.new(len, 0.14 * (1 - t * 0.5), 0.14 * (1 - t * 0.5))
		barH.Transparency = trans
		barH.CFrame = cf
		barV.Size = Vector3.new(0.14 * (1 - t * 0.5), len, 0.14 * (1 - t * 0.5))
		barV.Transparency = trans
		barV.CFrame = cf
		return false
	end)

	if heavy then
		spawnHollowRing(CFrame.new(startPos), 0.6, 3.6, 0.18, 0.02, 0.34, col, Enum.Material.Neon, 0.16)
	end
end

-- Crisp Pilgrammed white wind-charge spiral ring at start of Heavy Spin windup (matches reference video 0.67s / 4.94s / 8.80s)
function PilgrammedVFX.PlayHeavyChargeRing(root: BasePart, important: boolean)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end
	local windWhite = Color3.fromRGB(244, 248, 255)
	local centerCF = CFrame.new(root.Position + Vector3.new(0, 0.25, 0))
	spawnHollowRing(centerCF * CFrame.Angles(math.rad(24), 0, math.rad(18)), 1.0, 4.4, 0.16, 0.03, 0.26, windWhite, Enum.Material.Neon, 0.28)
	spawnHollowRing(centerCF * CFrame.Angles(math.rad(-22), math.rad(35), math.rad(-20)), 0.8, 3.8, 0.14, 0.03, 0.24, windWhite, Enum.Material.SmoothPlastic, 0.34)
end

-- Pilgrammed swirling translucent white wind-gust cyclone (used by both Player R Heavy Spin & Thief SpinSlash)
function PilgrammedVFX.PlaySpinWindGust(root: BasePart, duration: number, important: boolean)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local dur = math.max(0.35, duration)
	local windWhite = Color3.fromRGB(242, 246, 252)
	local windMist = Color3.fromRGB(214, 222, 232)

	-- 1. Soft translucent swirling wind ribbons wrapping tightly around the character (matches Video 1 00:02)
	local ribbonCount = math.max(4, math.floor(6 * q))
	local segsPerRibbon = 4
	local model = Instance.new("Model")
	model.Name = "PilgrammedSpinWind"

	type RibbonData = {
		parts: { Part },
		baseAngle: number,
		baseRadius: number,
		yOff: number,
		tilt: number,
		speedMult: number,
		width: number,
	}
	local ribbons: { RibbonData } = table.create(ribbonCount)
	for r = 1, ribbonCount do
		local parts: { Part } = table.create(segsPerRibbon)
		local col = if r % 2 == 0 then windWhite else windMist
		local mat = if r % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		for s = 1, segsPerRibbon do
			local p = makeVfxPart("WindRibbon", Vector3.new(0.18, 0.34, 1.4), col, mat, 0.45)
			p.Parent = model
			parts[s] = p
		end
		ribbons[r] = {
			parts = parts,
			baseAngle = ((r - 1) / ribbonCount) * math.pi * 2,
			baseRadius = 2.4 + (r % 3) * 1.15,
			yOff = -0.8 + ((r - 1) % 3) * 0.85,
			tilt = math.rad(((r % 2 == 0) and 1 or -1) * (8 + (r % 3) * 5)),
			speedMult = 1.0 + (r % 2) * 0.25,
			width = 0.36 + (r % 2) * 0.16,
		}
	end
	model.Parent = getContainer()

	-- 2. Soft pale-white expanding ground air-gust rings at start and mid-cyclone
	spawnHollowRing(CFrame.new(root.Position - Vector3.new(0, 2.2, 0)), 2.2, 8.8, 0.26, 0.04, 0.38, windWhite, Enum.Material.SmoothPlastic, 0.50)
	task.delay(dur * 0.42, function()
		if root.Parent then
			spawnHollowRing(CFrame.new(root.Position - Vector3.new(0, 2.2, 0)), 2.4, 9.2, 0.24, 0.04, 0.36, windMist, Enum.Material.SmoothPlastic, 0.54)
		end
	end)

	-- 3. Crisp fluttering white square wind flakes spinning outward (matches Video 1 00:00)
	local flakeCount = math.max(8, math.floor(14 * q))
	local flakes: { PuffData } = table.create(flakeCount)
	for i = 1, flakeCount do
		local ang = (i / flakeCount) * math.pi * 2 + math.random() * 0.4
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local tang = Vector3.new(-math.sin(ang), 0, math.cos(ang))
		local sz = 0.22 + math.random() * 0.18
		local p = makeVfxPart("WindFlake", Vector3.new(sz, sz, 0.06), windWhite, Enum.Material.SmoothPlastic, 0.12, Enum.PartType.Block)
		flakes[i] = {
			part = p,
			pos = root.Position + dir * (2.2 + math.random() * 2.2) + Vector3.new(0, -1.2 + math.random() * 2.6, 0),
			vel = dir * (9 + math.random() * 9) + tang * (8 + math.random() * 8) + Vector3.new(0, 1.5 + math.random() * 3.5, 0),
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 14, (math.random() - 0.5) * 14, (math.random() - 0.5) * 14),
			startSize = sz,
			endSize = sz * 0.35,
			drag = 4.2,
			gravityY = -2.5,
			startTrans = 0.12,
		}
	end
	spawnPuffCluster(flakes, dur + 0.18)

	addTask(dur, model, function(_dt: number, t: number)
		if not root.Parent then
			return true
		end
		local center = root.Position
		-- Smooth fade-in then airy dissipation
		local envelope = math.sin(math.pi * math.clamp(t, 0, 1))
		local baseTrans = 1 - 0.56 * (envelope ^ 0.7)
		local spinAngle = t * math.pi * 5.2 -- matches fast double-cyclone spin
		local expand = 1 + 0.58 * (t ^ 0.75)

		for _, rb in ribbons do
			local head = rb.baseAngle + spinAngle * rb.speedMult
			local rad = rb.baseRadius * expand
			local pitchCF = CFrame.new(center + Vector3.new(0, rb.yOff, 0)) * CFrame.Angles(rb.tilt, 0, 0)
			for s = 1, segsPerRibbon do
				local a0 = head - (s - 1) * 0.34
				local a1 = a0 + 0.36
				local p0 = (pitchCF * CFrame.new(math.cos(a0) * rad, 0, math.sin(a0) * rad)).Position
				local p1 = (pitchCF * CFrame.new(math.cos(a1) * rad, 0, math.sin(a1) * rad)).Position
				local mid = (p0 + p1) * 0.5
				local segLen = math.max(0.2, (p1 - p0).Magnitude * 1.15)
				local taper = 1 - ((s - 1) / segsPerRibbon) * 0.65
				local segPart = rb.parts[s]
				segPart.Size = Vector3.new(0.08 * taper, rb.width * taper * (0.65 + 0.35 * envelope), segLen)
				segPart.Transparency = math.clamp(baseTrans + (s - 1) * 0.11, 0.35, 1)
				segPart.CFrame = CFrame.lookAt(mid, p1)
			end
		end
		return false
	end)
end

function PilgrammedVFX.PlaySpinSlashArc(root: BasePart)
	PilgrammedVFX.PlaySpinWindGust(root, 0.62, false)
end

-- ================================================================ 5. Player Wooden Sword Combat VFX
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
	local baseCF = CFrame.lookAt(root.Position + Vector3.new(0, 0.25, 0), root.Position + Vector3.new(0, 0.25, 0) + flatDir)

	local isFinisher = (stepIndex == 3)
	-- Clean airy white/silver Pilgrammed wind-slash (no harsh yellow!)
	local col = if isFinisher then Color3.fromRGB(246, 250, 255) else Color3.fromRGB(232, 238, 248)
	local sweepSign = if stepIndex == 2 then -1 else 1
	local tiltAngle = if stepIndex == 1 then math.rad(-22) elseif stepIndex == 2 then math.rad(10) else math.rad(-62)
	local arcRadius = if isFinisher then 4.5 else 3.9
	local segCount = 6

	local model = Instance.new("Model")
	model.Name = "PlayerSwordSlash"
	local segs: { Part } = table.create(segCount)
	for i = 1, segCount do
		local p = makeVfxPart("SlashSeg", Vector3.new(0.20, 0.12, 1.4), col, Enum.Material.Neon, 0.22)
		p.Parent = model
		segs[i] = p
	end
	model.Parent = getContainer()

	local dur = if isFinisher then 0.22 else 0.17
	addTask(dur, model, function(_dt: number, t: number)
		if not root.Parent then
			return true
		end
		local pivot = CFrame.lookAt(root.Position + Vector3.new(0, 0.25, 0), root.Position + Vector3.new(0, 0.25, 0) + flatDir)
			* CFrame.Angles(0, 0, tiltAngle)
		local headAngle = sweepSign * (-1.15 + 2.35 * (t ^ 0.72))
		local radius = arcRadius * (0.9 + 0.28 * t)
		local trans = 0.18 + 0.82 * (t ^ 1.35)
		local thick = math.max(0.03, (if isFinisher then 0.26 else 0.19) * (1 - t * 0.75))

		for i = 1, segCount do
			local trailOffset = (i - 1) * 0.22
			local a = headAngle - sweepSign * trailOffset
			local nextA = a + sweepSign * 0.22
			local p0 = (pivot * CFrame.new(math.sin(a) * radius, 0, -math.cos(a) * radius)).Position
			local p1 = (pivot * CFrame.new(math.sin(nextA) * radius, 0, -math.cos(nextA) * radius)).Position
			local mid = (p0 + p1) * 0.5
			local segLen = math.max(0.1, (p1 - p0).Magnitude * 1.15)
			local segT = math.clamp(trans + (i - 1) * 0.11, 0, 1)
			local s = segs[i]
			s.Size = Vector3.new(thick, thick * 0.55, segLen)
			s.Transparency = segT
			s.CFrame = CFrame.lookAt(mid, p1)
		end
		return false
	end)

	if isFinisher then
		local ringCF = baseCF * CFrame.Angles(math.rad(90), 0, 0)
		spawnHollowRing(ringCF, 1.0, 4.4, 0.18, 0.02, 0.20, col, Enum.Material.SmoothPlastic, 0.42, flatDir * 6)
	end
end

-- Crisp twin downward diagonal air-slash streaks matching Video 2 (00:11) Aerial Attack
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
	local right = Vector3.yAxis:Cross(flatDir)
	right = if right.Magnitude > 1e-4 then right.Unit else Vector3.xAxis

	local slashCol = Color3.fromRGB(252, 240, 224)
	local model = Instance.new("Model")
	model.Name = "AerialCrossSlash"

	-- Twin sharp diagonal plunging lines cutting steeply downward across the front
	local streakL = makeVfxPart("AerialStreakL", Vector3.new(0.12, 0.12, 5.2), slashCol, Enum.Material.Neon, 0.06)
	local streakR = makeVfxPart("AerialStreakR", Vector3.new(0.12, 0.12, 4.6), WHITE, Enum.Material.Neon, 0.10)
	streakL.Parent = model
	streakR.Parent = model
	model.Parent = getContainer()

	local origin = root.Position + flatDir * 3.4 + Vector3.new(0, 1.4, 0)
	local sliceDir1 = (flatDir * 0.45 - Vector3.yAxis * 0.85 - right * 0.25).Unit
	local sliceDir2 = (flatDir * 0.45 - Vector3.yAxis * 0.85 + right * 0.25).Unit

	addTask(0.24, model, function(_dt: number, t: number)
		local travel = t * 2.8
		local len1 = 5.4 * (0.45 + 0.65 * math.sin(math.pi * math.min(1, t * 1.2)))
		local len2 = 4.6 * (0.45 + 0.65 * math.sin(math.pi * math.min(1, t * 1.2)))
		local thick = math.max(0.02, 0.14 * (1 - t * 0.85))
		local trans = 0.06 + 0.94 * (t ^ 1.4)

		local p1 = origin + right * 0.8 + sliceDir1 * travel
		local p2 = origin - right * 0.8 + sliceDir2 * travel
		streakL.Size = Vector3.new(thick, thick, len1)
		streakL.Transparency = trans
		streakL.CFrame = CFrame.lookAt(p1, p1 + sliceDir1)
		streakR.Size = Vector3.new(thick, thick, len2)
		streakR.Transparency = trans
		streakR.CFrame = CFrame.lookAt(p2, p2 + sliceDir2)
		return false
	end)

	-- Small fluttering white wind chips on aerial cut
	local puffCount = math.max(4, math.floor(6 * q))
	local chips: { PuffData } = table.create(puffCount)
	for i = 1, puffCount do
		local sz = 0.20 + math.random() * 0.14
		local p = makeVfxPart("AirChip", Vector3.new(sz, sz, 0.05), WHITE, Enum.Material.SmoothPlastic, 0.15, Enum.PartType.Block)
		chips[i] = {
			part = p,
			pos = origin - Vector3.new(0, 1.0, 0) + right * ((math.random() - 0.5) * 2.4),
			vel = flatDir * (6 + math.random() * 6) + right * ((math.random() - 0.5) * 10) + Vector3.new(0, -4 + math.random() * 6, 0),
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new(10, -12, 8),
			startSize = sz,
			endSize = sz * 0.3,
			drag = 4.5,
			gravityY = -6,
			startTrans = 0.15,
		}
	end
	spawnPuffCluster(chips, 0.34)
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
	local gold = Color3.fromRGB(255, 238, 152)
	local model = Instance.new("Model")
	model.Name = "ParryWindowGlint"
	local core = makeVfxPart("ParryCore", Vector3.new(0.28, 0.28, 0.28), WHITE, Enum.Material.Neon, 0.08, Enum.PartType.Ball)
	local barH = makeVfxPart("ParryH", Vector3.new(2.0, 0.12, 0.12), gold, Enum.Material.Neon, 0.10)
	local barV = makeVfxPart("ParryV", Vector3.new(0.12, 2.0, 0.12), gold, Enum.Material.Neon, 0.10)
	core.Parent = model
	barH.Parent = model
	barV.Parent = model
	model.Parent = getContainer()

	addTask(0.26, model, function(_dt: number, t: number)
		if not part.Parent then
			return true
		end
		local pos = if localOffset then part.CFrame:PointToWorldSpace(localOffset) else part.Position
		local cam = workspace.CurrentCamera
		local cf = if cam then CFrame.lookAt(pos, cam.CFrame.Position) else CFrame.new(pos)
		local pulse = math.sin(math.pi * t)
		local s = 0.2 + 0.42 * pulse
		local len = 0.4 + 2.2 * pulse
		local trans = 0.08 + 0.92 * (t ^ 1.5)
		core.Size = Vector3.new(s, s, s)
		core.Transparency = trans
		core.CFrame = cf
		barH.Size = Vector3.new(len, 0.11, 0.11)
		barH.Transparency = trans
		barH.CFrame = cf
		barV.Size = Vector3.new(0.11, len, 0.11)
		barV.Transparency = trans
		barV.CFrame = cf
		return false
	end)
end

function PilgrammedVFX.PlayParryFlash(root: BasePart, important: boolean)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end

	local gold = Color3.fromRGB(255, 224, 96)
	local pos = root.Position + Vector3.new(0, 0.5, 0) + root.CFrame.LookVector * 1.4

	-- Double golden-white clash rings + iconic 4-point parry clash star
	spawnHollowRing(CFrame.new(pos), 1.0, 6.4, 0.30, 0.03, 0.28, gold, Enum.Material.Neon, 0.04)
	spawnHollowRing(CFrame.new(pos) * CFrame.Angles(math.rad(90), 0, 0), 0.9, 5.2, 0.24, 0.02, 0.24, WHITE, Enum.Material.Neon, 0.08)

	local star = Instance.new("Model")
	star.Name = "ParryClashStar"
	local core = makeVfxPart("Core", Vector3.new(0.8, 0.8, 0.8), WHITE, Enum.Material.Neon, 0.02, Enum.PartType.Ball)
	local h = makeVfxPart("H", Vector3.new(5.5, 0.24, 0.24), gold, Enum.Material.Neon, 0.04)
	local v = makeVfxPart("V", Vector3.new(0.24, 5.5, 0.24), gold, Enum.Material.Neon, 0.04)
	core.Parent = star
	h.Parent = star
	v.Parent = star
	star.Parent = getContainer()

	addTask(0.26, star, function(_dt: number, t: number)
		local cam = workspace.CurrentCamera
		local cf = if cam then CFrame.lookAt(pos, cam.CFrame.Position) * CFrame.Angles(0, 0, t * 0.9) else CFrame.new(pos)
		local len = 1.2 + 5.6 * math.sin(math.pi * math.min(1, t * 1.3))
		local s = math.max(0.08, 0.9 * (1 - t))
		local trans = 0.02 + 0.98 * (t ^ 1.4)
		core.Size = Vector3.new(s, s, s)
		core.Transparency = trans
		core.CFrame = cf
		h.Size = Vector3.new(len, 0.22 * (1 - t * 0.7), 0.22 * (1 - t * 0.7))
		h.Transparency = trans
		h.CFrame = cf
		v.Size = Vector3.new(0.22 * (1 - t * 0.7), len, 0.22 * (1 - t * 0.7))
		v.Transparency = trans
		v.CFrame = cf
		return false
	end)

	emitSparkBurst(pos, Vector3.yAxis, math.floor(18 * q), gold, NumberRange.new(14, 30), 0.42, NumberRange.new(0.22, 0.40), 180, 0)
end

function PilgrammedVFX.PlayBlockSparks(pos: Vector3, guardBreak: boolean)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end
	local col = if guardBreak then Color3.fromRGB(255, 132, 48) else Color3.fromRGB(168, 212, 255)
	spawnHollowRing(CFrame.new(pos), 0.8, if guardBreak then 5.2 else 3.4, if guardBreak then 0.28 else 0.18, 0.03, if guardBreak then 0.28 else 0.20, col, Enum.Material.Neon, 0.10)
	emitSparkBurst(pos, Vector3.yAxis, math.floor((if guardBreak then 16 else 10) * q), col, NumberRange.new(10, 24), 0.36, NumberRange.new(0.18, 0.32), 180, 0)
end

function PilgrammedVFX.PlayStaggerStars(head: BasePart, duration: number)
	if not head.Parent then
		return
	end
	local q = getQualityAt(head.Position, false)
	if q <= 0 then
		return
	end

	local starCol = Color3.fromRGB(255, 224, 72)
	local model = Instance.new("Model")
	model.Name = "StaggerStars"
	local stars: { Part } = table.create(3)
	for i = 1, 3 do
		local p = makeVfxPart("StunStar", Vector3.new(0.32, 0.32, 0.32), starCol, Enum.Material.Neon, 0.06)
		p.Parent = model
		stars[i] = p
	end
	model.Parent = getContainer()

	local parentModel = head.Parent
	addTask(math.max(0.4, duration), model, function(_dt: number, t: number)
		if not head.Parent then
			return true
		end
		if parentModel and parentModel:IsA("Model") and parentModel:GetAttribute("EnemyState") ~= "Staggered" then
			return true
		end
		local basePos = head.Position + Vector3.new(0, 1.45, 0)
		local spin = t * math.pi * 6.5
		local fade = if t > 0.82 then (t - 0.82) / 0.18 else 0
		for i = 1, 3 do
			local ang = spin + (i - 1) * (math.pi * 2 / 3)
			local pos = basePos + Vector3.new(math.cos(ang) * 1.15, math.sin(ang * 2) * 0.14, math.sin(ang) * 1.15)
			local s = stars[i]
			s.Transparency = 0.06 + 0.94 * fade
			s.CFrame = CFrame.new(pos) * CFrame.Angles(ang, ang * 1.4, math.rad(45))
		end
		return false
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

return PilgrammedVFX
