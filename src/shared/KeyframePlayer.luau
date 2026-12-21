--!strict
-- KeyframePlayer: plays KeyframeSequences in Lua by writing Motor6D/AnimationConstraint/Bone Transforms
-- on RunService.PreSimulation, so Studio and live servers use the exact same animation path.

local RunService = game:GetService("RunService")

local KeyframePlayer = {}

local TWO_PI = 2 * math.pi
local END_FADE = 0.16
local NEAR, MID, FAR = 60, 150, 300

type Handler = (...any) -> ()
local Signal = {}
Signal.__index = Signal

local function newSignal()
	return setmetatable({ _h = {} :: { Handler } }, Signal)
end

function Signal.Connect(self: any, fn: Handler)
	table.insert(self._h, fn)
	local conn = { Connected = true }
	function conn.Disconnect(c: any)
		c.Connected = false
		local i = table.find(self._h, fn)
		if i then
			table.remove(self._h, i)
		end
	end
	return conn
end

function Signal.Once(self: any, fn: Handler)
	local conn: any
	conn = Signal.Connect(self, function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal.Fire(self: any, ...: any)
	for _, fn in table.clone(self._h) do
		task.spawn(fn, ...)
	end
end

local PS, PD = Enum.PoseEasingStyle, Enum.PoseEasingDirection

local function bounceOut(u: number): number
	if u < 1 / 2.75 then
		return 7.5625 * u * u
	elseif u < 2 / 2.75 then
		u -= 1.5 / 2.75
		return 7.5625 * u * u + 0.75
	elseif u < 2.5 / 2.75 then
		u -= 2.25 / 2.75
		return 7.5625 * u * u + 0.9375
	end
	u -= 2.625 / 2.75
	return 7.5625 * u * u + 0.984375
end

local function elasticIn(u: number): number
	if u <= 0 then
		return 0
	elseif u >= 1 then
		return 1
	end
	return -(2 ^ (10 * (u - 1))) * math.sin((u - 1 - 0.075) * TWO_PI / 0.3)
end

local function cubic(dir: Enum.PoseEasingDirection, u: number): number
	if dir == PD.In then
		return u * u * u
	end
	if dir == PD.Out then
		return 1 - (1 - u) ^ 3
	end
	if u < 0.5 then
		return 4 * u * u * u
	end
	return 1 - (-2 * u + 2) ^ 3 / 2
end

local REVERSE: { [Enum.PoseEasingDirection]: Enum.PoseEasingDirection } = {
	[PD.In] = PD.Out,
	[PD.Out] = PD.In,
	[PD.InOut] = PD.InOut,
}

local function ease(style: Enum.PoseEasingStyle, dir: Enum.PoseEasingDirection, u: number): number
	if style == PS.Linear then
		return u
	end
	if style == PS.Constant then
		if dir == PD.In then
			return if u > 0 then 1 else 0
		end
		if dir == PD.Out then
			return 0
		end
		return if u >= 0.5 then 1 else 0
	end
	if style == PS.CubicV2 then
		return cubic(dir, u)
	end
	if style == PS.Cubic then
		return cubic(REVERSE[dir], u)
	end
	if style == PS.Elastic then
		if dir == PD.In then
			return elasticIn(u)
		end
		if dir == PD.Out then
			return 1 - elasticIn(1 - u)
		end
		if u <= 0 then
			return 0
		elseif u >= 1 then
			return 1
		end
		local v = 2 * u - 1
		if v < 0 then
			return -0.5 * 2 ^ (10 * v) * math.sin((v - 0.1125) * TWO_PI / 0.45)
		end
		return 0.5 * 2 ^ (-10 * v) * math.sin((v - 0.1125) * TWO_PI / 0.45) + 1
	end
	if style == PS.Bounce then
		if dir == PD.In then
			return 1 - bounceOut(1 - u)
		end
		if dir == PD.Out then
			return bounceOut(u)
		end
		if u < 0.5 then
			return (1 - bounceOut(1 - 2 * u)) / 2
		end
		return 1 - bounceOut(2 - 2 * u) / 2
	end
	return u
end

local function logR(cf: CFrame): Vector3
	local axis, angle = cf:ToAxisAngle()
	if angle ~= angle then
		return Vector3.zero
	end
	if angle > math.pi then
		angle = TWO_PI - angle
		axis = -axis
	end
	return axis * angle
end

local function flipR(v: Vector3): Vector3
	local a = v.Magnitude
	if a < 1e-12 then
		return v
	end
	return -(v / a) * (TWO_PI - a)
end

local function pairOf(a: Vector3, b: Vector3): (Vector3, Vector3)
	local TIE = 1e-5
	local fa, fb = flipR(a), flipR(b)
	local best, pa, pb = (a - b).Magnitude, a, b
	local d = (fa - b).Magnitude
	if d < best - TIE then
		best, pa, pb = d, fa, b
	end
	d = (a - fb).Magnitude
	if d < best - TIE then
		best, pa, pb = d, a, fb
	end
	d = (fa - fb).Magnitude
	if d < best - TIE then
		pa, pb = fa, fb
	end
	return pa, pb
end

local function quatOf(v: Vector3): (number, number, number, number)
	local a = v.Magnitude
	if a < 1e-12 then
		return 0, 0, 0, 1
	end
	local s = math.sin(a / 2) / a
	return v.X * s, v.Y * s, v.Z * s, math.cos(a / 2)
end

local function qlog(x: number, y: number, z: number, w: number): Vector3
	local s = math.sqrt(x * x + y * y + z * z)
	if s < 1e-12 then
		return Vector3.zero
	end
	return Vector3.new(x, y, z) * (2 * math.atan2(s, w) / s)
end

local function cfOfRV(rv: Vector3, p: Vector3): CFrame
	local a = rv.Magnitude
	if a < 1e-12 then
		return CFrame.new(p)
	end
	return CFrame.fromAxisAngle(rv / a, a) + p
end

local F32 = buffer.create(4)
local function f32(x: number): number
	buffer.writef32(F32, 0, x)
	return buffer.readf32(F32, 0)
end

type JointKeys = {
	n: number,
	h: number,
	t: { number },
	rv: { Vector3 },
	p: { Vector3 },
	style: { Enum.PoseEasingStyle },
	dir: { Enum.PoseEasingDirection },
	va: { Vector3 },
	vb: { Vector3 },
}
type Event = { t: number, name: string, value: string, marker: boolean }
export type Clip = {
	name: string,
	length: number,
	loop: boolean,
	priority: Enum.AnimationPriority,
	nlerp: boolean,
	joints: { [string]: JointKeys },
	events: { Event },
}

local clipCache: { [KeyframeSequence]: Clip } = setmetatable({}, { __mode = "k" }) :: any

local function parse(ks: KeyframeSequence): Clip
	local cached = clipCache[ks]
	if cached then
		return cached
	end
	local kfs = ks:GetKeyframes() :: { Keyframe }
	table.sort(kfs, function(a, b)
		return a.Time < b.Time
	end)
	local joints: { [string]: JointKeys } = {}
	local events: { Event } = {}
	local length, allLinear = 0, true

	local function walk(parent: Instance, t: number)
		for _, c in parent:GetChildren() do
			if not c:IsA("Pose") then
				continue
			end
			local pose = c :: Pose
			if pose.Weight > 0 then
				local j = joints[pose.Name]
				if not j then
					j = { n = 0, h = 1, t = {}, rv = {}, p = {}, style = {}, dir = {}, va = {}, vb = {} }
					joints[pose.Name] = j
				end
				local jk = j :: JointKeys
				jk.n += 1
				jk.t[jk.n], jk.rv[jk.n], jk.p[jk.n] = t, logR(pose.CFrame), pose.CFrame.Position
				jk.style[jk.n], jk.dir[jk.n] = pose.EasingStyle, pose.EasingDirection
			end
			walk(pose, t)
		end
	end

	for _, kf in kfs do
		length = math.max(length, kf.Time)
		if kf.Name ~= "Keyframe" then
			table.insert(events, { t = kf.Time, name = kf.Name, value = "", marker = false })
		end
		for _, m in kf:GetMarkers() do
			local km = m :: KeyframeMarker
			table.insert(events, { t = kf.Time, name = km.Name, value = km.Value, marker = true })
		end
		for _, top in kf:GetChildren() do
			if top:IsA("Pose") then
				walk(top, kf.Time)
			end
		end
	end

	for _, j in joints do
		for i = 1, j.n - 1 do
			if j.style[i] ~= PS.Linear then
				allLinear = false
			end
			j.va[i], j.vb[i] = pairOf(j.rv[i], j.rv[i + 1])
		end
	end

	local even = true
	if #kfs > 2 then
		local step = kfs[2].Time - kfs[1].Time
		for i = 3, #kfs do
			if math.abs((kfs[i].Time - kfs[i - 1].Time) - step) > 1e-4 then
				even = false
				break
			end
		end
	end

	table.sort(events, function(a, b)
		return a.t < b.t
	end)
	local clip: Clip = {
		name = ks.Name,
		length = length,
		loop = ks.Loop,
		priority = ks.Priority,
		nlerp = even and allLinear,
		joints = joints,
		events = events,
	}
	clipCache[ks] = clip
	return clip
end

local function sample(clip: Clip, j: JointKeys, t: number, scale: number): (Vector3, Vector3)
	local n = j.n
	local rv: Vector3, p: Vector3
	if n == 1 then
		rv, p = j.rv[1], j.p[1]
	elseif t <= j.t[1] then
		rv, p = if clip.nlerp then j.rv[1] else j.va[1], j.p[1]
	elseif t >= j.t[n] then
		rv, p = if clip.nlerp then j.rv[n] else j.vb[n - 1], j.p[n]
	else
		local lo = j.h
		if not (lo < n and j.t[lo] <= t and j.t[lo + 1] > t) then
			local a, b = 1, n
			while b - a > 1 do
				local mid = (a + b) // 2
				if j.t[mid] <= t then
					a = mid
				else
					b = mid
				end
			end
			lo = a
			j.h = lo
		end
		local hi = lo + 1
		local u = (t - j.t[lo]) / (j.t[hi] - j.t[lo])
		local a = ease(j.style[lo], j.dir[lo], u)
		if clip.nlerp then
			local ax, ay, az, aw = quatOf(j.rv[lo])
			local bx, by, bz, bw = quatOf(j.rv[hi])
			if ax * bx + ay * by + az * bz + aw * bw < 0 then
				bx, by, bz, bw = -bx, -by, -bz, -bw
			end
			local x, y, z, w = ax + (bx - ax) * a, ay + (by - ay) * a, az + (bz - az) * a, aw + (bw - aw) * a
			local len = math.sqrt(x * x + y * y + z * z + w * w)
			rv = qlog(x / len, y / len, z / len, w / len)
		else
			rv = j.va[lo]:Lerp(j.vb[lo], a)
		end
		p = j.p[lo]:Lerp(j.p[hi], a)
	end
	if scale ~= 1 then
		p *= scale
	end
	return rv, p
end

type Rig = {
	model: Model,
	joints: { [string]: Instance },
	dirty: boolean,
	tracks: { any },
	written: { [Instance]: CFrame },
	conns: { RBXScriptConnection },
	jointConns: { [Instance]: RBXScriptConnection },
	rate: number,
	phase: number,
	important: boolean,
}

local rigs: { [Model]: Rig } = {}
local seqCounter = 0
local pending: { { any } } = {}
local globalTimeScale = 1.0

local function watchMotor(r: Rig, d: Instance)
	if not d:IsA("Motor6D") or r.jointConns[d] then
		return
	end
	r.jointConns[d] = d:GetPropertyChangedSignal("Part1"):Connect(function()
		r.dirty = true
	end)
end

local function scan(r: Rig)
	table.clear(r.joints)
	for _, d in r.model:GetDescendants() do
		if d:IsA("Motor6D") then
			watchMotor(r, d)
			local p1 = d.Part1
			if p1 then
				r.joints[p1.Name] = d
			end
		elseif d:IsA("AnimationConstraint") then
			local a1 = d.Attachment1
			local p1 = a1 and a1.Parent
			if p1 then
				r.joints[p1.Name] = d
			end
		elseif d:IsA("Bone") then
			r.joints[d.Name] = d
		end
	end
	r.dirty = false
end

local function rigOf(model: Model): Rig
	local r = rigs[model]
	if r then
		return r
	end
	local nr: Rig = {
		model = model,
		joints = {},
		dirty = true,
		tracks = {},
		written = {},
		conns = {},
		jointConns = {},
		rate = 1,
		phase = math.random(0, 14),
		important = false,
	}
	local function markAdded(d: Instance)
		if d:IsA("Motor6D") then
			watchMotor(nr, d)
			nr.dirty = true
		elseif d:IsA("AnimationConstraint") or d:IsA("Bone") or d:IsA("Tool") then
			nr.dirty = true
		end
	end
	local function markRemoving(d: Instance)
		local jc = nr.jointConns[d]
		if jc then
			jc:Disconnect()
			nr.jointConns[d] = nil
		end
		if d:IsA("Motor6D") or d:IsA("AnimationConstraint") or d:IsA("Bone") or d:IsA("Tool") then
			nr.dirty = true
		end
	end
	table.insert(nr.conns, model.DescendantAdded:Connect(markAdded))
	table.insert(nr.conns, model.DescendantRemoving:Connect(markRemoving))
	table.insert(nr.conns, model.Destroying:Connect(function()
		for _, c in nr.conns do
			c:Disconnect()
		end
		for _, jc in nr.jointConns do
			jc:Disconnect()
		end
		table.clear(nr.jointConns)
		rigs[model] = nil
	end))
	rigs[model] = nr
	return nr
end

local function rank(p: Enum.AnimationPriority): number
	return if p == Enum.AnimationPriority.Core then -1 else p.Value
end

local Track = {}
Track.__index = Track

function Track.Play(self: any, fade: number?, weight: number?, speed: number?)
	local f = fade or 0.1
	if not self._active then
		self.WeightCurrent = 0
		self._active = true
		table.insert(self._rig.tracks, self)
	end
	seqCounter += 1
	self._seq = seqCounter
	self.TimePosition = 0
	self._fresh = true
	self.IsPlaying = true
	self._stoppedEarly = false
	self.Speed = speed or 1
	self.WeightTarget = weight or 1
	self._fadeRate = if f > 0 then math.abs(self.WeightTarget - self.WeightCurrent) / f else math.huge
end

function Track.Stop(self: any, fade: number?)
	if not self._active then
		return
	end
	local f = fade or 0.1
	if self.IsPlaying then
		self.IsPlaying = false
		self._stoppedEarly = true
		table.insert(pending, { self.Stopped })
	end
	self.WeightTarget = 0
	self._fadeRate = if f > 0 then self.WeightCurrent / f else math.huge
end

function Track.AdjustSpeed(self: any, speed: number?)
	self.Speed = speed or 1
end

function Track.AdjustWeight(self: any, weight: number?, fade: number?)
	local f = fade or 0.1
	self.WeightTarget = weight or 1
	self._fadeRate = if f > 0 then math.abs(self.WeightTarget - self.WeightCurrent) / f else math.huge
end

function Track.GetMarkerReachedSignal(self: any, name: string)
	local s = self._markers[name]
	if not s then
		s = newSignal()
		self._markers[name] = s
	end
	return s
end

function Track.GetTimeOfKeyframe(self: any, name: string): number
	for _, e in self._clip.events do
		if not e.marker and e.name == name then
			return e.t
		end
	end
	error("no keyframe named " .. name)
end

function KeyframePlayer.Load(model: Model, ks: KeyframeSequence): any
	local clip = parse(ks)
	return setmetatable({
		Name = clip.name,
		Length = clip.length,
		Looped = clip.loop,
		Priority = clip.priority,
		TimePosition = 0,
		Speed = 1,
		IsPlaying = false,
		WeightCurrent = 0,
		WeightTarget = 0,
		Stopped = newSignal(),
		Ended = newSignal(),
		DidLoop = newSignal(),
		KeyframeReached = newSignal(),
		_clip = clip,
		_rig = rigOf(model),
		_markers = {},
		_active = false,
		_fresh = false,
		_stoppedEarly = false,
		_fadeRate = 0,
		_seq = 0,
	}, Track)
end

local function fireEvents(tr: any, a: number, b: number)
	for _, e in tr._clip.events do
		if e.t > a and e.t <= b then
			if e.marker then
				local s = tr._markers[e.name]
				if s then
					table.insert(pending, { s, e.value })
				end
			else
				table.insert(pending, { tr.KeyframeReached, e.name })
			end
		elseif e.t > b then
			break
		end
	end
end

local function advance(tr: any, dt: number)
	if tr.WeightCurrent ~= tr.WeightTarget then
		local step = tr._fadeRate * dt
		local d = tr.WeightTarget - tr.WeightCurrent
		if step >= math.abs(d) then
			tr.WeightCurrent = tr.WeightTarget
		elseif d > 0 then
			tr.WeightCurrent += step
		else
			tr.WeightCurrent -= step
		end
	end
	local len = tr.Length
	if tr.IsPlaying then
		local t0 = if tr._fresh then -1 else tr.TimePosition
		tr._fresh = false
		local t1 = f32(math.max(tr.TimePosition, 0) + f32(dt * tr.Speed))
		if tr.Looped and len > 0 then
			if t1 >= len then
				fireEvents(tr, t0, len)
				t1 %= len
				table.insert(pending, { tr.DidLoop })
				fireEvents(tr, -1, t1)
			else
				fireEvents(tr, t0, t1)
			end
			tr.TimePosition = t1
		elseif t1 >= len then
			fireEvents(tr, t0, len)
			tr.TimePosition = len
			tr.IsPlaying = false
			tr.WeightTarget = 0
			tr._fadeRate = tr.WeightCurrent / END_FADE
			table.insert(pending, { tr.Stopped })
		else
			fireEvents(tr, t0, t1)
			tr.TimePosition = t1
		end
	elseif tr.WeightCurrent <= 0 and tr.WeightTarget <= 0 then
		tr._active = false
		table.insert(pending, { tr.Ended })
	elseif tr._stoppedEarly then
		local t1 = f32(math.max(tr.TimePosition, 0) + f32(dt * tr.Speed))
		tr.TimePosition = if tr.Looped and len > 0 then t1 % len else math.min(t1, len)
	end
end

type Acc = {
	rem: number,
	remP: number,
	E: number,
	EP: number,
	n: number,
	rv1: Vector3,
	qx: number,
	qy: number,
	qz: number,
	qw: number,
	hasQ: boolean,
	p: Vector3,
}
local acc: { [string]: Acc } = {}
local groupS: { [string]: number } = {}
local groupSP: { [string]: number } = {}

-- Keep locomotion on the torso and legs, including Action3 rolls.
-- Weapon actions keep their normal priority over the shoulder pose.
local shoulderLocomotion: {[string]: boolean} = {
	R6_Walk = true, R6_Run = true, R6_Jump = true, R6_Fall = true,
	R6_DoubleJump = true, R6_WallClimb = true, R6_Dive = true,
	R6_Roll = true, R6_DashLeft = true, R6_DashRight = true,
}

local function stepRig(r: Rig, dt: number, write: boolean)
	if r.dirty then
		scan(r)
	end
	local tracks = r.tracks
	local i = 1
	while i <= #tracks do
		advance(tracks[i], dt)
		if tracks[i]._active then
			i += 1
		else
			table.remove(tracks, i)
		end
	end
	if r.model:GetAttribute("IsRagdolled") == true then
		for joint in r.written do
			if joint.Parent and joint:IsA("Motor6D") then
				(joint :: any).Transform = CFrame.identity
			end
			r.written[joint] = nil
		end
		return
	end
	if not write then
		return
	end

	table.sort(tracks, function(a, b)
		local ra, rb = rank(a.Priority), rank(b.Priority)
		if ra ~= rb then
			return ra > rb
		end
		return a._seq > b._seq
	end)
	local scale = r.model:GetScale()
	table.clear(acc)
	local shoulder = false
	for _, track in tracks do
		if track._clip.name == "Greatsword_Idle" and track.IsPlaying then
			shoulder = true
			break
		end
	end

	local g = 1
	while g <= #tracks do
		local h = g
		local rk = rank(tracks[g].Priority)
		while h + 1 <= #tracks and rank(tracks[h + 1].Priority) == rk do
			h += 1
		end
		table.clear(groupS)
		table.clear(groupSP)
		for k = g, h do
			local w = tracks[k].WeightCurrent
			if w > 0 then
				for name in tracks[k]._clip.joints do
					if shoulder and (name == "Right Arm" or name == "Handle") and shoulderLocomotion[tracks[k]._clip.name] then
						continue
					end
					if r.joints[name] then
						groupS[name] = (groupS[name] or 0) + w
						groupSP[name] = (groupSP[name] or 0) + math.min(w, 1)
					end
				end
			end
		end
		for k = g, h do
			local tr = tracks[k]
			local w = tr.WeightCurrent
			if w <= 0 then
				continue
			end
			for name, keys in tr._clip.joints do
				if shoulder and (name == "Right Arm" or name == "Handle") and shoulderLocomotion[tr._clip.name] then
					continue
				end
				if not r.joints[name] then
					continue
				end
				local a = acc[name]
				if not a then
					a = {
						rem = 1,
						remP = 1,
						E = 0,
						EP = 0,
						n = 0,
						rv1 = Vector3.zero,
						qx = 0,
						qy = 0,
						qz = 0,
						qw = 0,
						hasQ = false,
						p = Vector3.zero,
					}
					acc[name] = a
				end
				local ac = a :: Acc
				if ac.rem <= 0 then
					continue
				end
				local S, SP = groupS[name], groupSP[name]
				local e = if S <= ac.rem then w else w * ac.rem / math.min(S, 1)
				local wp = math.min(w, 1)
				local ep = if SP <= ac.remP then wp else wp * ac.remP / math.min(SP, 1)
				local rv, p = sample(tr._clip, keys, tr.TimePosition, scale)
				if ac.n == 0 then
					ac.rv1 = rv
				else
					if not ac.hasQ then
						local x, y, z, ww = quatOf(ac.rv1)
						ac.qx, ac.qy, ac.qz, ac.qw, ac.hasQ = x * ac.E, y * ac.E, z * ac.E, ww * ac.E, true
					end
					local x, y, z, ww = quatOf(rv)
					local sg = if ac.qx * x + ac.qy * y + ac.qz * z + ac.qw * ww < 0 then -e else e
					ac.qx += x * sg
					ac.qy += y * sg
					ac.qz += z * sg
					ac.qw += ww * sg
				end
				ac.p += p * ep
				ac.E += e
				ac.EP += ep
				ac.n += 1
			end
		end
		for name, S in groupS do
			local a = acc[name]
			if a then
				a.rem = if S <= a.rem then a.rem - S else 0
				local SP = groupSP[name]
				a.remP = if SP <= a.remP then a.remP - SP else 0
			end
		end
		g = h + 1
	end

	local touched: { [Instance]: boolean } = {}
	local hasAnimator = r.model:FindFirstChildOfClass("Humanoid") ~= nil
	for name, a in acc do
		local joint = r.joints[name]
		if not joint or a.E <= 0 then
			continue
		end
		local p = if a.EP > 1 then a.p / a.EP else a.p
		local rv: Vector3
		if a.hasQ then
			local len = math.sqrt(a.qx ^ 2 + a.qy ^ 2 + a.qz ^ 2 + a.qw ^ 2)
			rv = if len < 1e-12 then Vector3.zero else qlog(a.qx / len, a.qy / len, a.qz / len, a.qw / len)
		else
			rv = a.rv1
		end
		local targetCF = cfOfRV(rv, p)
		local j: any = joint
		local finalCF: CFrame
		if a.E < 1 then
			-- Smoothstep blend factor eliminates sharp linear fade kinks
			local w = a.E * a.E * (3 - 2 * a.E)
			-- Blend smoothly over the Animator's current frame Transform (idle/walk/fall) instead of T-pose
			local baseCF = if hasAnimator then (j.Transform :: CFrame) else CFrame.identity
			finalCF = baseCF:Lerp(targetCF, w)
		else
			finalCF = targetCF
		end
		j.Transform = finalCF
		r.written[joint] = finalCF
		touched[joint] = true
	end
	for joint, cf in r.written do
		if not touched[joint] then
			if not hasAnimator then
				local j: any = joint
				local cur = j.Transform :: CFrame
				if joint.Parent and cur:FuzzyEq(cf, 1e-4) then
					j.Transform = CFrame.identity
				end
			end
			r.written[joint] = nil
		end
	end
end

local frame = 0
local function lodRate(r: Rig, camPos: Vector3): number
	if r.important then
		return 1
	end
	local pp = r.model.PrimaryPart
	if not pp then
		return 1
	end
	local d = (pp.Position - camPos).Magnitude
	if d <= NEAR then
		return 1
	elseif d <= MID then
		return 2
	elseif d <= FAR then
		return 4
	end
	return 0
end

if RunService:IsClient() then
	RunService.PreSimulation:Connect(function(dt: number)
		frame += 1
		local cam = workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else Vector3.zero
		for _, r in rigs do
			if #r.tracks == 0 and next(r.written) == nil then
				continue
			end
			if (frame + r.phase) % 15 == 0 then
				r.rate = lodRate(r, camPos)
			end
			local write = (r.rate ~= 0 and (frame + r.phase) % r.rate == 0) or #r.tracks == 0
			stepRig(r, dt * globalTimeScale, write)
		end
		local list = pending
		pending = {}
		for _, ev in list do
			local sig = ev[1]
			Signal.Fire(sig, table.unpack(ev, 2))
		end
	end)
end

function KeyframePlayer.Step(model: Model, dt: number)
	local r = rigs[model]
	if r then
		stepRig(r, dt, true)
	end
end

function KeyframePlayer.SetImportant(model: Model, on: boolean)
	local r = rigOf(model)
	r.important = on
	if on then
		r.rate = 1
	end
end

function KeyframePlayer.MarkDirty(model: Model)
	local r = rigs[model]
	if r then
		r.dirty = true
	end
end

function KeyframePlayer.SetGlobalTimeScale(scale: number)
	globalTimeScale = math.clamp(scale, 0.05, 2.0)
end

function KeyframePlayer.GetGlobalTimeScale(): number
	return globalTimeScale
end

return KeyframePlayer
