--!strict
-- Pilgrammed-inspired stylized R6 movement & combat VFX (client-only):
-- Roll / Side Dash wind trails + floor square dust + launch ring,
-- Continuous Dive wind ribbons + air streaks + low-poly wedge landing burst,
-- Double Jump Jumpmaster twin air rings + fluttering square air chips + lift needles,
-- Heavy Charge white wind-up ring + Spin Wind Cyclone + Old Sword finisher air burst,
-- Block orange-gold shield ring, Parry white-peach starburst, & radial square hit sparks.
-- Uses one Heartbeat loop that disconnects when idle, zero external asset IDs,
-- distance culling, ReducedMotion awareness, and guaranteed cleanup.

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local PilgrammedVFX = {}

local NEAR_CULL_DIST = 110
local FAR_CULL_DIST = 210
local RING_SEGMENTS = 20
local TWO_PI = 2 * math.pi

local WHITE = Color3.fromRGB(246, 250, 255)
local WIND_TINT = Color3.fromRGB(214, 236, 255)
local DEFAULT_DUST = Color3.fromRGB(196, 198, 204)
local CREAM_SPARK = Color3.fromRGB(255, 244, 220)
local PEACH_GOLD = Color3.fromRGB(255, 206, 122)
local BLOCK_ORANGE = Color3.fromRGB(255, 182, 71)
local GUARD_CRIMSON = Color3.fromRGB(255, 84, 44)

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
	local chordRatio = 2 * math.tan(math.pi / RING_SEGMENTS) * 1.05

	for i = 1, RING_SEGMENTS do
		local a = (i - 1) / RING_SEGMENTS * TWO_PI
		angles[i] = a
		local p = makeVfxPart("Seg", Vector3.new(startRadius * chordRatio, startThick * 0.55, startThick), color, material, startTrans)
		p.Parent = model
		segs[i] = p
	end
	model.Parent = getContainer()

	local drift = driftPerSec or Vector3.zero
	addTask(duration, model, function(_dt: number, t: number, elapsed: number)
		local ease = 1 - (1 - t) ^ 3
		local r = startRadius + (endRadius - startRadius) * ease
		local thick = math.max(0.015, startThick + (endThick - startThick) * ease)
		local segLen = r * chordRatio
		local trans = startTrans + (1 - startTrans) * (t ^ 1.35)
		local baseCF = cf + drift * elapsed

		for i = 1, RING_SEGMENTS do
			local a = angles[i]
			local localCF = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r)
			local seg = segs[i]
			seg.Size = Vector3.new(segLen, thick * 0.55, thick)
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

-- Pilgrammed 3-tone square/block chip scatter (used for impacts, jumps, dashes, & wind flakes)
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
	flatHorizontal: boolean?,
	gravityY: number?
)
	if count <= 0 then
		return
	end
	local puffs: { PuffData } = table.create(count)
	local grav = gravityY or -4
	local bias = biasVel or Vector3.zero
	for i = 1, count do
		local sz = minSize + math.random() * (maxSize - minSize)
		local col = if i % 4 == 0 then hotCol elseif i % 3 == 0 then accentCol else mainCol
		local mat = if i % 4 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local p = makeVfxPart("SquareMote", Vector3.new(sz, sz, sz), col, mat, 0.08, Enum.PartType.Block)
		local dir = if flatHorizontal
			then Vector3.new(math.random() - 0.5, (math.random() - 0.35) * 0.35, math.random() - 0.5)
			else Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
		dir = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.yAxis
		local spd = speedMin + math.random() * (speedMax - speedMin)
		puffs[i] = {
			part = p,
			pos = origin + dir * (minSize * 0.6),
			vel = dir * spd + bias,
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 14, (math.random() - 0.5) * 14, (math.random() - 0.5) * 14),
			startSize = sz,
			endSize = sz * 0.14,
			drag = 4.6,
			gravityY = grav,
			startTrans = 0.08,
		}
	end
	spawnPuffCluster(puffs, dur)
end

-- Low-poly WedgePart radial ground debris chips (Pilgrammed slam / dive land feel)
local function spawnGroundWedges(floorPos: Vector3, count: number, color: Color3)
	if count <= 0 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "GroundWedges"
	type WedgeItem = { part: WedgePart, angle: number, basePos: Vector3, speed: number, lift: number, pitch: number }
	local items: { WedgeItem } = table.create(count)
	for i = 1, count do
		local w = Instance.new("WedgePart")
		w.Name = "ChipWedge"
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.CastShadow = false
		w.Material = Enum.Material.SmoothPlastic
		w.Color = color
		w.Size = Vector3.new(0.45 + math.random() * 0.25, 0.55 + math.random() * 0.35, 0.85 + math.random() * 0.35)
		w.Transparency = 0.05
		w.Parent = model
		local a = ((i - 1) / count) * TWO_PI + (math.random() - 0.5) * 0.35
		items[i] = {
			part = w,
			angle = a,
			basePos = floorPos + Vector3.new(math.cos(a) * 1.0, 0.12, math.sin(a) * 1.0),
			speed = 7.5 + math.random() * 4.5,
			lift = 5.5 + math.random() * 3.0,
			pitch = math.rad(28 + math.random() * 24),
		}
	end
	model.Parent = getContainer()

	addTask(0.44, model, function(_dt: number, t: number)
		local rise = math.sin(math.pi * math.min(1, t * 1.08))
		local travel = t * 0.44
		local trans = if t > 0.55 then (t - 0.55) / 0.45 else 0.05
		for _, it in items do
			local radial = Vector3.new(math.cos(it.angle), 0, math.sin(it.angle))
			local pos = it.basePos + radial * (it.speed * travel * (1 - t * 0.32)) + Vector3.new(0, it.lift * 0.24 * rise - (t ^ 2) * 0.45, 0)
			local lookCF = CFrame.lookAt(pos, pos + radial)
			it.part.CFrame = lookCF * CFrame.Angles(it.pitch * (1 - t * 0.5), 0, 0)
			it.part.Transparency = trans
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
	local launchPos = root.Position - Vector3.new(0, 0.35, 0)

	-- 1. Crisp 20-segment vertical white launch air ring perpendicular to dash vector
	local ringCF = CFrame.lookAt(launchPos, launchPos + dir) * CFrame.Angles(math.rad(90), 0, 0)
	spawnHollowRing(ringCF, 0.9, 3.8, 0.14, 0.02, 0.22, WHITE, Enum.Material.Neon, 0.18, back * 4)

	-- 2. Brief Pilgrammed white shoulder/hip wind Trails that fade smoothly
	local trailObjs: { Instance } = {}
	local function addDashRibbon(offsetX: number, offsetY: number)
		local a0 = Instance.new("Attachment")
		a0.Name = "DashTrailA0"
		a0.Position = Vector3.new(offsetX, offsetY + 0.16, 0.1)
		a0.Parent = root

		local a1 = Instance.new("Attachment")
		a1.Name = "DashTrailA1"
		a1.Position = Vector3.new(offsetX, offsetY - 0.16, 0.1)
		a1.Parent = root

		local trail = Instance.new("Trail")
		trail.Name = "DashWindTrail"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.20
		trail.MinLength = 0.05
		trail.FaceCamera = true
		trail.LightInfluence = 0
		trail.LightEmission = 0.25
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(1, WIND_TINT),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(0.65, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = root

		table.insert(trailObjs, trail)
		table.insert(trailObjs, a0)
		table.insert(trailObjs, a1)
	end
	addDashRibbon(1.05, 0.25)
	addDashRibbon(-1.05, 0.25)

	-- 3. Crisp blocky square floor dust chips kicked backward (Pilgrammed aesthetic)
	spawnSquareMotes(
		floorPos + Vector3.new(0, 0.35, 0),
		math.max(4, math.floor(8 * q)),
		0.24,
		0.46,
		8,
		18,
		0.34,
		WHITE,
		floorColor,
		WIND_TINT,
		back * 9 + Vector3.new(0, 3.2, 0),
		true,
		-8
	)

	-- 4. Trailing speed lines + trailing floor square chips during dash (~0.26s)
	local trailAcc = 0
	local streakAcc = 0
	addTask(0.26, nil, function(dt: number)
		if not (character.Parent and root.Parent) then
			return true
		end
		streakAcc += dt
		if streakAcc >= 0.065 then
			streakAcc = 0
			local sideOff = (if math.random() > 0.5 then 1 else -1) * (0.95 + math.random() * 0.85)
			local yOff = -0.5 + math.random() * 1.9
			spawnWindStreak(
				root.Position + right * sideOff + Vector3.new(0, yOff, 0),
				back,
				2.4 + math.random() * 1.3,
				0.075,
				26,
				0.16,
				if math.random() > 0.35 then WHITE else WIND_TINT
			)
		end
		trailAcc += dt
		if trailAcc >= 0.09 and q >= 0.7 then
			trailAcc = 0
			local fCol, fPos = sampleFloorColor(character, root)
			spawnSquareMotes(
				fPos + Vector3.new(0, 0.25, 0) + right * ((math.random() - 0.5) * 0.9),
				2,
				0.20,
				0.34,
				5,
				11,
				0.26,
				WHITE,
				fCol,
				WIND_TINT,
				back * 6 + Vector3.new(0, 2.2, 0),
				true,
				-7
			)
		end
		return false
	end, function()
		for _, obj in trailObjs do
			if obj:IsA("Trail") then
				obj.Enabled = false
			end
			Debris:AddItem(obj, 0.26)
		end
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

	-- Expanding smooth 20-segment flat ground shockwave ring + low-poly ground wedge burst
	spawnHollowRing(groundCF, 1.2, 5.8, 0.18, 0.02, 0.28, floorColor:Lerp(WHITE, 0.55), Enum.Material.SmoothPlastic, 0.14)
	spawnGroundWedges(floorPos, math.max(4, math.floor(6 * q)), floorColor)

	-- Crisp radial square dust burst
	spawnSquareMotes(
		floorPos + Vector3.new(0, 0.35, 0),
		math.max(6, math.floor(10 * q)),
		0.26,
		0.52,
		11,
		22,
		0.40,
		WHITE,
		floorColor,
		WIND_TINT,
		Vector3.new(0, 4.2, 0),
		true,
		-10
	)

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

	-- 1. Signature Pilgrammed Jumpmaster twin thin horizontal air rings under feet
	spawnHollowRing(CFrame.new(feetPos), 0.9, 4.9, 0.15, 0.02, 0.28, WHITE, Enum.Material.Neon, 0.12, Vector3.new(0, -1.0, 0))
	task.delay(0.045, function()
		if character.Parent and root.Parent then
			spawnHollowRing(CFrame.new(feetPos + Vector3.new(0, 0.30, 0)), 0.65, 3.3, 0.11, 0.02, 0.22, WIND_TINT, Enum.Material.Neon, 0.22, Vector3.new(0, -0.4, 0))
		end
	end)

	-- 2. Radial outward fluttering square white/ice-cyan air chips
	spawnSquareMotes(
		feetPos + Vector3.new(0, 0.15, 0),
		math.max(5, math.floor(8 * q)),
		0.20,
		0.38,
		10,
		18,
		0.32,
		WHITE,
		WIND_TINT,
		WHITE,
		Vector3.new(0, -2.5, 0),
		true,
		-3
	)

	-- 3. Vertical upward lift streaks flanking the body
	local streakCount = if q >= 0.8 then 3 else 2
	for i = 1, streakCount do
		local a = (i / streakCount) * TWO_PI + math.random()
		local off = Vector3.new(math.cos(a) * 1.25, -1.1, math.sin(a) * 1.25)
		spawnWindStreak(root.Position + off, Vector3.yAxis, 2.3, 0.065, 23, 0.18, WHITE)
	end

	-- 4. Crisp radial white air sparkle burst
	emitSparkBurst(
		feetPos,
		-Vector3.yAxis,
		math.floor(10 * q),
		WHITE,
		NumberRange.new(8, 16),
		0.34,
		NumberRange.new(0.18, 0.30),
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
	spawnHollowRing(CFrame.new(root.Position), 1.1, 4.6, 0.16, 0.02, 0.24, cyan, Enum.Material.Neon, 0.08)
	spawnSquareMotes(root.Position, math.max(4, math.floor(7 * q)), 0.18, 0.32, 9, 18, 0.30, WHITE, cyan, WIND_TINT, Vector3.zero, false, 0)
	emitSparkBurst(root.Position, Vector3.yAxis, math.floor(10 * q), cyan, NumberRange.new(10, 20), 0.32, NumberRange.new(0.18, 0.32), 180, 0)
end

function PilgrammedVFX.PlayHitSparks(pos: Vector3, important: boolean)
	local q = getQualityAt(pos, important)
	if q <= 0 then
		return
	end
	-- Authentic Pilgrammed radial cream-white / warm-peach square contact sparks + tight impact ring
	spawnHollowRing(CFrame.new(pos), 0.55, 2.85, 0.13, 0.02, 0.16, CREAM_SPARK, Enum.Material.Neon, 0.14)
	spawnSquareMotes(
		pos,
		math.max(6, math.floor((if important then 10 else 7) * q)),
		0.20,
		0.38,
		12,
		26,
		0.26,
		WHITE,
		CREAM_SPARK,
		PEACH_GOLD,
		Vector3.zero,
		true,
		-3
	)
	emitSparkBurst(pos, Vector3.yAxis, math.floor(10 * q), PEACH_GOLD, NumberRange.new(10, 24), 0.34, NumberRange.new(0.16, 0.30), 180, 0)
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

-- Crisp Pilgrammed white wind-up air-ring at start of Heavy Spin (matches Kai Fist / Mithril Spear / Buster Sword GIFs)
function PilgrammedVFX.PlayHeavyChargeRing(root: BasePart, important: boolean)
	if not root.Parent then
		return
	end
	local q = getQualityAt(root.Position, important)
	if q <= 0 then
		return
	end
	local windWhite = Color3.fromRGB(246, 250, 255)
	local centerPos = root.Position + Vector3.new(0, 0.35, 0)
	local centerCF = CFrame.new(centerPos)
	-- Smooth 20-segment signature thin white heavy wind-up ring + secondary tilted inner air ring
	spawnHollowRing(centerCF * CFrame.Angles(math.rad(16), 0, math.rad(12)), 0.75, 4.4, 0.14, 0.02, 0.25, windWhite, Enum.Material.Neon, 0.16)
	spawnHollowRing(centerCF * CFrame.Angles(math.rad(-20), math.rad(32), math.rad(-16)), 0.55, 3.4, 0.10, 0.02, 0.22, WIND_TINT, Enum.Material.SmoothPlastic, 0.28)
	spawnSquareMotes(centerPos, math.max(4, math.floor(6 * q)), 0.16, 0.28, 7, 14, 0.26, WHITE, windWhite, WIND_TINT, Vector3.zero, false, 0)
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
	local windWhite = Color3.fromRGB(244, 248, 255)
	local windMist = Color3.fromRGB(214, 224, 236)

	-- 1. Smooth translucent swirling wind ribbons wrapping tightly around the character
	local ribbonCount = math.max(4, math.floor(6 * q))
	local segsPerRibbon = 5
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
			local p = makeVfxPart("WindRibbon", Vector3.new(0.14, 0.30, 1.2), col, mat, 0.42)
			p.Parent = model
			parts[s] = p
		end
		ribbons[r] = {
			parts = parts,
			baseAngle = ((r - 1) / ribbonCount) * TWO_PI,
			baseRadius = 2.3 + (r % 3) * 1.1,
			yOff = -0.8 + ((r - 1) % 3) * 0.85,
			tilt = math.rad(((r % 2 == 0) and 1 or -1) * (8 + (r % 3) * 5)),
			speedMult = 1.0 + (r % 2) * 0.25,
			width = 0.34 + (r % 2) * 0.14,
		}
	end
	model.Parent = getContainer()

	-- 2. Smooth 20-segment pale-white expanding ground air-gust rings at start and mid-cyclone
	spawnHollowRing(CFrame.new(root.Position - Vector3.new(0, 2.2, 0)), 2.0, 8.6, 0.18, 0.02, 0.36, windWhite, Enum.Material.SmoothPlastic, 0.44)
	task.delay(dur * 0.42, function()
		if root.Parent then
			spawnHollowRing(CFrame.new(root.Position - Vector3.new(0, 2.2, 0)), 2.2, 9.0, 0.16, 0.02, 0.34, windMist, Enum.Material.SmoothPlastic, 0.50)
		end
	end)

	-- 3. Crisp fluttering white square wind flakes spinning outward
	local flakeCount = math.max(8, math.floor(14 * q))
	local flakes: { PuffData } = table.create(flakeCount)
	for i = 1, flakeCount do
		local ang = (i / flakeCount) * TWO_PI + math.random() * 0.4
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local tang = Vector3.new(-math.sin(ang), 0, math.cos(ang))
		local sz = 0.20 + math.random() * 0.18
		local p = makeVfxPart("WindFlake", Vector3.new(sz, sz, 0.06), windWhite, Enum.Material.SmoothPlastic, 0.12, Enum.PartType.Block)
		flakes[i] = {
			part = p,
			pos = root.Position + dir * (2.2 + math.random() * 2.0) + Vector3.new(0, -1.2 + math.random() * 2.4, 0),
			vel = dir * (9 + math.random() * 9) + tang * (8 + math.random() * 8) + Vector3.new(0, 1.5 + math.random() * 3.0, 0),
			rot = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			rotVel = Vector3.new((math.random() - 0.5) * 14, (math.random() - 0.5) * 14, (math.random() - 0.5) * 14),
			startSize = sz,
			endSize = sz * 0.28,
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
		local envelope = math.sin(math.pi * math.clamp(t, 0, 1))
		local baseTrans = 1 - 0.56 * (envelope ^ 0.7)
		local spinAngle = t * math.pi * 5.2
		local expand = 1 + 0.58 * (t ^ 0.75)

		for _, rb in ribbons do
			local head = rb.baseAngle + spinAngle * rb.speedMult
			local rad = rb.baseRadius * expand
			local pitchCF = CFrame.new(center + Vector3.new(0, rb.yOff, 0)) * CFrame.Angles(rb.tilt, 0, 0)
			for s = 1, segsPerRibbon do
				local a0 = head - (s - 1) * 0.28
				local a1 = a0 + 0.30
				local p0 = (pitchCF * CFrame.new(math.cos(a0) * rad, 0, math.sin(a0) * rad)).Position
				local p1 = (pitchCF * CFrame.new(math.cos(a1) * rad, 0, math.sin(a1) * rad)).Position
				local mid = (p0 + p1) * 0.5
				local segLen = math.max(0.2, (p1 - p0).Magnitude * 1.12)
				local taper = 1 - ((s - 1) / segsPerRibbon) * 0.68
				local segPart = rb.parts[s]
				segPart.Size = Vector3.new(0.07 * taper, rb.width * taper * (0.65 + 0.35 * envelope), segLen)
				segPart.Transparency = math.clamp(baseTrans + (s - 1) * 0.10, 0.32, 1)
				segPart.CFrame = CFrame.lookAt(mid, p1)
			end
		end
		return false
	end)
end

function PilgrammedVFX.PlaySpinSlashArc(root: BasePart)
	PilgrammedVFX.PlaySpinWindGust(root, 0.62, false)
end

-- ================================================================ 5. Player Old Sword Combat VFX
-- Pilgrammed authentic M1 philosophy: blade SwordTrail + square sparks carry light M1 cleanly;
-- Finisher (step 3) releases a crisp forward air-gust ring + sharp wind needles & fluttering squares (no bulky brick arcs).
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
	local right = Vector3.yAxis:Cross(flatDir)
	right = if right.Magnitude > 1e-4 then right.Unit else Vector3.xAxis

	local slashPos = root.Position + flatDir * 3.1 + Vector3.new(0, 0.2, 0)
	local isFinisher = (stepIndex == 3)

	if isFinisher then
		local baseCF = CFrame.lookAt(slashPos, slashPos + flatDir) * CFrame.Angles(math.rad(90), 0, 0)
		spawnHollowRing(baseCF, 0.9, 4.2, 0.14, 0.02, 0.22, WHITE, Enum.Material.SmoothPlastic, 0.26, flatDir * 7)
		for i = -1, 1 do
			local origin = slashPos + right * (i * 0.85) + Vector3.new(0, (math.abs(i) == 1) and 0.35 or -0.25, 0)
			spawnWindStreak(origin, flatDir, 2.8 + (if i == 0 then 0.8 else 0), 0.065, 28, 0.17, WHITE)
		end
		spawnSquareMotes(slashPos, math.max(5, math.floor(7 * q)), 0.16, 0.30, 8, 17, 0.28, WHITE, WIND_TINT, CREAM_SPARK, flatDir * 8, true, -2)
	else
		-- Subtle airy gust for M1 1/2 without visual clutter
		local offSide = if stepIndex == 2 then -0.8 else 0.8
		spawnWindStreak(slashPos + right * offSide, flatDir, 2.1, 0.055, 22, 0.14, WIND_TINT)
		spawnSquareMotes(slashPos, math.max(2, math.floor(4 * q)), 0.14, 0.24, 6, 12, 0.22, WHITE, WIND_TINT, WHITE, flatDir * 5, true, -2)
	end
end

-- Crisp twin downward diagonal air-slash needles matching Pilgrammed Aerial Attack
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
	local streakL = makeVfxPart("AerialStreakL", Vector3.new(0.09, 0.09, 5.2), slashCol, Enum.Material.Neon, 0.04)
	local streakR = makeVfxPart("AerialStreakR", Vector3.new(0.09, 0.09, 4.6), WHITE, Enum.Material.Neon, 0.08)
	streakL.Parent = model
	streakR.Parent = model
	model.Parent = getContainer()

	local origin = root.Position + flatDir * 3.4 + Vector3.new(0, 1.4, 0)
	local sliceDir1 = (flatDir * 0.45 - Vector3.yAxis * 0.85 - right * 0.25).Unit
	local sliceDir2 = (flatDir * 0.45 - Vector3.yAxis * 0.85 + right * 0.25).Unit

	addTask(0.24, model, function(_dt: number, t: number)
		local travel = t * 2.9
		local len1 = 5.4 * (0.45 + 0.65 * math.sin(math.pi * math.min(1, t * 1.2)))
		local len2 = 4.6 * (0.45 + 0.65 * math.sin(math.pi * math.min(1, t * 1.2)))
		local thick = math.max(0.02, 0.11 * (1 - t * 0.85))
		local trans = 0.04 + 0.96 * (t ^ 1.4)

		local p1 = origin + right * 0.75 + sliceDir1 * travel
		local p2 = origin - right * 0.75 + sliceDir2 * travel
		streakL.Size = Vector3.new(thick, thick, len1)
		streakL.Transparency = trans
		streakL.CFrame = CFrame.lookAt(p1, p1 + sliceDir1)
		streakR.Size = Vector3.new(thick, thick, len2)
		streakR.Transparency = trans
		streakR.CFrame = CFrame.lookAt(p2, p2 + sliceDir2)
		return false
	end)

	spawnHollowRing(CFrame.lookAt(origin, origin + flatDir) * CFrame.Angles(math.rad(65), 0, 0), 0.7, 3.3, 0.11, 0.02, 0.20, WHITE, Enum.Material.SmoothPlastic, 0.30, flatDir * 4)
	spawnSquareMotes(origin - Vector3.new(0, 0.9, 0), math.max(4, math.floor(6 * q)), 0.18, 0.32, 8, 16, 0.32, WHITE, slashCol, WIND_TINT, flatDir * 6, false, -6)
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

	local pos = root.Position + Vector3.new(0, 0.5, 0) + root.CFrame.LookVector * 1.4

	-- Authentic Pilgrammed double golden-white clash rings + 8-point white-peach starburst
	spawnHollowRing(CFrame.new(pos), 0.9, 6.2, 0.20, 0.02, 0.26, PEACH_GOLD, Enum.Material.Neon, 0.04)
	spawnHollowRing(CFrame.new(pos) * CFrame.Angles(math.rad(90), 0, 0), 0.8, 5.0, 0.15, 0.02, 0.22, CREAM_SPARK, Enum.Material.Neon, 0.08)

	local star = Instance.new("Model")
	star.Name = "ParryClashStar"
	local core = makeVfxPart("Core", Vector3.new(0.85, 0.85, 0.85), WHITE, Enum.Material.Neon, 0.02, Enum.PartType.Ball)
	local h = makeVfxPart("H", Vector3.new(6.0, 0.18, 0.18), PEACH_GOLD, Enum.Material.Neon, 0.03)
	local v = makeVfxPart("V", Vector3.new(0.18, 6.0, 0.18), PEACH_GOLD, Enum.Material.Neon, 0.03)
	local d1 = makeVfxPart("D1", Vector3.new(4.2, 0.11, 0.11), CREAM_SPARK, Enum.Material.Neon, 0.06)
	local d2 = makeVfxPart("D2", Vector3.new(4.2, 0.11, 0.11), CREAM_SPARK, Enum.Material.Neon, 0.06)
	core.Parent = star
	h.Parent = star
	v.Parent = star
	d1.Parent = star
	d2.Parent = star
	star.Parent = getContainer()

	addTask(0.26, star, function(_dt: number, t: number)
		local cam = workspace.CurrentCamera
		local cf = if cam then CFrame.lookAt(pos, cam.CFrame.Position) * CFrame.Angles(0, 0, t * 0.75) else CFrame.new(pos)
		local pulse = math.sin(math.pi * math.min(1, t * 1.3))
		local len = 1.4 + 6.0 * pulse
		local diagLen = 0.9 + 4.3 * pulse
		local s = math.max(0.08, 0.95 * (1 - t))
		local trans = 0.02 + 0.98 * (t ^ 1.35)
		local thickMain = math.max(0.03, 0.20 * (1 - t * 0.75))
		local thickDiag = math.max(0.02, 0.12 * (1 - t * 0.75))
		core.Size = Vector3.new(s, s, s)
		core.Transparency = trans
		core.CFrame = cf
		h.Size = Vector3.new(len, thickMain, thickMain)
		h.Transparency = trans
		h.CFrame = cf
		v.Size = Vector3.new(thickMain, len, thickMain)
		v.Transparency = trans
		v.CFrame = cf
		d1.Size = Vector3.new(diagLen, thickDiag, thickDiag)
		d1.Transparency = trans
		d1.CFrame = cf * CFrame.Angles(0, 0, math.rad(45))
		d2.Size = Vector3.new(diagLen, thickDiag, thickDiag)
		d2.Transparency = trans
		d2.CFrame = cf * CFrame.Angles(0, 0, math.rad(-45))
		return false
	end)

	spawnSquareMotes(pos, math.max(6, math.floor(10 * q)), 0.18, 0.36, 14, 28, 0.32, WHITE, PEACH_GOLD, CREAM_SPARK, Vector3.zero, false, -2)
	emitSparkBurst(pos, Vector3.yAxis, math.floor(14 * q), PEACH_GOLD, NumberRange.new(14, 30), 0.38, NumberRange.new(0.20, 0.36), 180, 0)
end

function PilgrammedVFX.PlayBlockSparks(pos: Vector3, guardBreak: boolean)
	local q = getQualityAt(pos, true)
	if q <= 0 then
		return
	end
	if guardBreak then
		-- Guard break shatter: crimson-orange double ring + tumbling shard squares
		spawnHollowRing(CFrame.new(pos), 0.9, 5.4, 0.22, 0.02, 0.28, GUARD_CRIMSON, Enum.Material.Neon, 0.06)
		spawnHollowRing(CFrame.new(pos) * CFrame.Angles(math.rad(68), math.rad(25), 0), 0.7, 4.4, 0.16, 0.02, 0.24, PEACH_GOLD, Enum.Material.Neon, 0.12)
		spawnSquareMotes(pos, math.max(8, math.floor(14 * q)), 0.22, 0.44, 14, 28, 0.38, CREAM_SPARK, GUARD_CRIMSON, BLOCK_ORANGE, Vector3.zero, false, -5)
		emitSparkBurst(pos, Vector3.yAxis, math.floor(14 * q), GUARD_CRIMSON, NumberRange.new(12, 26), 0.40, NumberRange.new(0.18, 0.34), 180, 0)
	else
		-- Pilgrammed iconic warm orange-gold Block shield ring + crisp square sparks
		spawnHollowRing(CFrame.new(pos) * CFrame.Angles(math.rad(78), 0, 0), 0.7, 3.6, 0.15, 0.02, 0.20, BLOCK_ORANGE, Enum.Material.Neon, 0.08)
		spawnSquareMotes(pos, math.max(5, math.floor(8 * q)), 0.16, 0.30, 10, 22, 0.28, CREAM_SPARK, BLOCK_ORANGE, PEACH_GOLD, Vector3.zero, false, -2)
		emitSparkBurst(pos, Vector3.yAxis, math.floor(9 * q), BLOCK_ORANGE, NumberRange.new(10, 22), 0.32, NumberRange.new(0.16, 0.30), 180, 0)
	end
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

return PilgrammedVFX
