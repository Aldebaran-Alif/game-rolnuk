--!strict
-- Smooth 60 FPS spline-baked R6 movement KeyframeSequences (Pilgrammed feel, method by fwjelaa):
--   R6_Idle, R6_Walk, R6_Run (Sprint), R6_Jump, R6_Fall,
--   R6_Roll, R6_DashLeft, R6_DashRight, R6_Dive, R6_DoubleJump, R6_WallClimb, R6_HeavyHit.
-- Evenly spaced Linear keys trigger KeyframePlayer's exact Quaternion NLERP with C1/C2 continuous motion.

local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

local C0_ROT: { [string]: CFrame } = {
	Torso = R6_ROOT,
	Head = R6_ROOT,
	["Right Arm"] = R6_R,
	["Left Arm"] = R6_L,
	["Right Leg"] = R6_R,
	["Left Leg"] = R6_L,
	Handle = CFrame.identity,
}

local CHILD_JOINTS = { "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
local FPS = 60
local TWO_PI = 2 * math.pi

type JointPose = { number } -- {rx, ry, rz} or {rx, ry, rz, px, py, pz}
type FramePose = { [string]: JointPose }

-- ================================================================ Spline & Math Helpers
local function smoothstep5(t: number): number
	local u = math.clamp(t, 0, 1)
	return u * u * u * (u * (u * 6 - 15) + 10)
end

-- Fritsch-Carlson Monotone Cubic Hermite spline (C1 continuous, never overshoots, rests at endpoints)
local function evalMonotoneScalar(xs: { number }, ys: { number }, f: number): number
	local n = #xs
	if n == 1 or f <= xs[1] then
		return ys[1]
	end
	if f >= xs[n] then
		return ys[n]
	end

	local d = table.create(n - 1, 0)
	for i = 1, n - 1 do
		d[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i])
	end

	local m = table.create(n, 0)
	for i = 2, n - 1 do
		if d[i - 1] * d[i] > 0 then
			local h0 = xs[i] - xs[i - 1]
			local h1 = xs[i + 1] - xs[i]
			m[i] = 3 * (h0 + h1) / ((2 * h1 + h0) / d[i - 1] + (h1 + 2 * h0) / d[i])
		end
	end

	local seg = 1
	for i = 1, n - 1 do
		if f >= xs[i] and f <= xs[i + 1] then
			seg = i
			break
		end
	end

	local h = xs[seg + 1] - xs[seg]
	local t = (f - xs[seg]) / h
	local t2 = t * t
	local t3 = t2 * t
	return (2 * t3 - 3 * t2 + 1) * ys[seg]
		+ (t3 - 2 * t2 + t) * h * m[seg]
		+ (-2 * t3 + 3 * t2) * ys[seg + 1]
		+ (t3 - t2) * h * m[seg + 1]
end

-- Periodic cubic Hermite spline (C1 continuous across loop wrap period -> 0)
local function evalPeriodicScalar(xs: { number }, ys: { number }, period: number, f: number): number
	local n = #xs
	local tWrap = f % period
	local seg = n
	for i = 1, n - 1 do
		if tWrap >= xs[i] and tWrap < xs[i + 1] then
			seg = i
			break
		end
	end

	local function getPt(idx: number): (number, number)
		local shift = 0
		while idx < 1 do
			idx += n
			shift -= period
		end
		while idx > n do
			idx -= n
			shift += period
		end
		return xs[idx] + shift, ys[idx]
	end

	local xPrev, yPrev = getPt(seg - 1)
	local x0, y0 = getPt(seg)
	local x1, y1 = getPt(seg + 1)
	local xNext, yNext = getPt(seg + 2)

	-- Monotone-clamped periodic tangents prevent overshoot while preserving C1 loop flow
	local dPrev = (y0 - yPrev) / (x0 - xPrev)
	local dCur = (y1 - y0) / (x1 - x0)
	local dNext = (yNext - y1) / (xNext - x1)

	local m0 = if dPrev * dCur > 0 then 2 * dPrev * dCur / (dPrev + dCur) else 0
	local m1 = if dCur * dNext > 0 then 2 * dCur * dNext / (dCur + dNext) else 0

	local h = x1 - x0
	local u = (tWrap - x0) / h
	local u2 = u * u
	local u3 = u2 * u
	return (2 * u3 - 3 * u2 + 1) * y0
		+ (u3 - 2 * u2 + u) * h * m0
		+ (-2 * u3 + 3 * u2) * y1
		+ (u3 - u2) * h * m1
end

local function poseTransform(jointName: string, vals: JointPose): CFrame
	local c0 = C0_ROT[jointName]
	local rx = math.rad(vals[1] or 0)
	local ry = math.rad(vals[2] or 0)
	local rz = math.rad(vals[3] or 0)
	local px = vals[4] or 0
	local py = vals[5] or 0
	local pz = vals[6] or 0
	return c0:Inverse() * CFrame.new(px, py, pz) * CFrame.Angles(rx, ry, rz) * c0
end

local function buildBakedSequence(
	name: string,
	loop: boolean,
	priority: Enum.AnimationPriority,
	totalFrames: number,
	step: number,
	sampleFrame: (f: number) -> FramePose
): KeyframeSequence
	local ks = Instance.new("KeyframeSequence")
	ks.Name = name
	ks.Loop = loop
	ks.Priority = priority

	for f = 0, totalFrames, step do
		local pose = sampleFrame(f)
		local kf = Instance.new("Keyframe")
		kf.Time = f / FPS
		kf.Parent = ks

		local rootPose = Instance.new("Pose")
		rootPose.Name = "HumanoidRootPart"
		rootPose.Weight = 0
		rootPose.Parent = kf

		local torsoPose = Instance.new("Pose")
		torsoPose.Name = "Torso"
		torsoPose.Weight = 1
		torsoPose.CFrame = poseTransform("Torso", pose.Torso or { 0, 0, 0, 0, 0, 0 })
		torsoPose.EasingStyle = Enum.PoseEasingStyle.Linear
		torsoPose.EasingDirection = Enum.PoseEasingDirection.InOut
		torsoPose.Parent = rootPose

		local rightArmPose: Pose? = nil
		for _, childJoint in CHILD_JOINTS do
			local vals = pose[childJoint] or { 0, 0, 0 }
			local p = Instance.new("Pose")
			p.Name = childJoint
			p.Weight = 1
			p.CFrame = poseTransform(childJoint, vals)
			p.EasingStyle = Enum.PoseEasingStyle.Linear
			p.EasingDirection = Enum.PoseEasingDirection.InOut
			p.Parent = torsoPose
			if childJoint == "Right Arm" then
				rightArmPose = p
			end
		end

		if pose.Handle and rightArmPose then
			local hp = Instance.new("Pose")
			hp.Name = "Handle"
			hp.Weight = 1
			hp.CFrame = poseTransform("Handle", pose.Handle)
			hp.EasingStyle = Enum.PoseEasingStyle.Linear
			hp.EasingDirection = Enum.PoseEasingDirection.InOut
			hp.Parent = rightArmPose
		end
	end

	return ks
end

-- ================================================================ 1. R6_Idle (96 frames = 1.60s looped, Core)
-- Alive Pilgrammed RPG idle: relaxed athletic weight shift, clear natural arm separation (no stiff statue),
-- gentle chest breath with overlapping arm & head sway. Automatically yields to Weapon Idle & Movement.
local function createIdleClip(): KeyframeSequence
	local PERIOD = 96
	return buildBakedSequence("R6_Idle", true, Enum.AnimationPriority.Core, PERIOD, 1, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local wBody = math.sin(theta)
		local wSway = math.sin(theta * 0.5 + 0.4) -- gentle half-cycle weight shift
		local wArm = math.sin(TWO_PI * ((f - 6) / PERIOD))
		local wHead = math.sin(TWO_PI * ((f - 10) / PERIOD))

		local pitch = -2.4 - 1.3 * wBody
		local yaw = -4.5 + 2.2 * wSway
		local roll = 1.1 * wSway
		local py = -0.05 - 0.028 * wBody

		return {
			Torso = { pitch, yaw, roll, 0, py, 0 },
			Head = { 2.4 + 1.1 * wHead, -yaw * 0.80 + 1.4 * wHead, -roll * 0.65 },
			["Right Arm"] = { 5 + 3.0 * wArm, 3, 11.0 + 1.8 * wArm },
			["Left Arm"] = { 8 - 2.6 * wArm, -3, -11.0 - 1.8 * wArm },
			["Right Leg"] = { -3.5 - pitch * 0.65, -yaw * 0.72, 3.2 - roll * 0.4 },
			["Left Leg"] = { 4.5 - pitch * 0.65, -yaw * 0.72, -3.2 - roll * 0.4 },
		}
	end)
end

-- ================================================================ 2. R6_Walk (36 frames = 0.600s looped, Movement)
-- Classic Pilgrammed crisp walk: rock-steady upright torso (zero left-right jelly sway or roll),
-- subtle clean vertical stride bounce, and balanced opposite arm/leg swing.
local function createWalkClip(): KeyframeSequence
	local PERIOD = 36
	local xs = { 0, 4.5, 9, 13.5, 18, 22.5, 27, 31.5 }

	local torsoY = { -0.05, -0.07, 0.02, 0.04, -0.05, -0.07, 0.02, 0.04 }

	local rLegX = { 34, 26, -4, -28, -33, -25, 7, 29 }
	local lLegX = { -33, -25, 7, 29, 34, 26, -4, -28 }

	local rArmWorldX = { -30, -23, 4, 27, 31, 24, -4, -26 }
	local lArmWorldX = { 31, 24, -4, -26, -30, -23, 4, 27 }

	return buildBakedSequence("R6_Walk", true, Enum.AnimationPriority.Movement, PERIOD, 1, function(f: number): FramePose
		local py = evalPeriodicScalar(xs, torsoY, PERIOD, f)

		local rlx = evalPeriodicScalar(xs, rLegX, PERIOD, f)
		local llx = evalPeriodicScalar(xs, lLegX, PERIOD, f)

		-- Arms trail legs subtly by 1.0 frame for crisp organic rhythm with zero lateral torso wobble
		local armF = (f - 1.0) % PERIOD
		local rax = evalPeriodicScalar(xs, rArmWorldX, PERIOD, armF)
		local lax = evalPeriodicScalar(xs, lArmWorldX, PERIOD, armF)

		return {
			Torso = { 0, 0, 0, 0, py, 0 },
			Head = { 0, 0, 0 },
			["Right Arm"] = { rax, 0, 7.5 },
			["Left Arm"] = { lax, 0, -7.5 },
			["Right Leg"] = { rlx, 0, 1.5 },
			["Left Leg"] = { llx, 0, -1.5 },
		}
	end)
end

-- ================================================================ 3. R6_Run (26 frames = 0.433s looped, Movement)
-- Classic Pilgrammed sprint (video-matched): rock-steady slight forward lean (-10.5 deg),
-- ZERO left-right yaw/roll wobble, crisp rhythmic bounce, and wide driving arm/leg pump!
local function createRunClip(): KeyframeSequence
	local PERIOD = 26
	local LEAN = -10.5
	local xs = { 0, 3.5, 7, 10, 13, 16.5, 20, 23 }

	local torsoY = { -0.09, -0.11, 0.03, 0.06, -0.09, -0.11, 0.03, 0.06 }

	local rLegX = { 52, 42, -5, -42, -50, -39, 10, 45 }
	local lLegX = { -50, -39, 10, 45, 52, 42, -5, -42 }

	local rArmWorldX = { -50, -40, 6, 42, 52, 42, -6, -42 }
	local lArmWorldX = { 52, 42, -6, -42, -50, -40, 6, 42 }

	return buildBakedSequence("R6_Run", true, Enum.AnimationPriority.Movement, PERIOD, 1, function(f: number): FramePose
		local py = evalPeriodicScalar(xs, torsoY, PERIOD, f)

		local rlx = evalPeriodicScalar(xs, rLegX, PERIOD, f)
		local llx = evalPeriodicScalar(xs, lLegX, PERIOD, f)

		local armF = (f - 1.0) % PERIOD
		local rax = evalPeriodicScalar(xs, rArmWorldX, PERIOD, armF) - LEAN
		local lax = evalPeriodicScalar(xs, lArmWorldX, PERIOD, armF) - LEAN

		return {
			Torso = { LEAN, 0, 0, 0, py, -0.05 },
			Head = { 9.0, 0, 0 },
			["Right Arm"] = { rax, 0, 9.0 },
			["Left Arm"] = { lax, 0, -9.0 },
			["Right Leg"] = { rlx - LEAN, 0, 2.0 },
			["Left Leg"] = { llx - LEAN, 0, -2.0 },
		}
	end)
end

-- ================================================================ 4. R6_Jump (40 frames = 0.667s, Movement)
-- Snappy Pilgrammed jump: explosive spring launch -> athletic split-leg rising pose with flared balance arms
-- that holds cleanly through apex until crossfading into R6_Fall!
local function createJumpClip(): KeyframeSequence
	local TOTAL = 40
	local xs = { 0, 3, 8, 16, 28, 40 }

	local torsoPitch = { -10, 6, 4, -2, -6, -8 }
	local torsoYaw = { 0, -6, -5, -3, -2, 0 }
	local torsoPy = { -0.14, 0.22, 0.26, 0.18, 0.10, 0.06 }

	local rArmX = { -14, 82, 86, 74, 68, 66 }
	local lArmX = { -8, 68, 72, 62, 60, 62 }
	local rArmZ = { 10, 26, 30, 28, 30, 32 }
	local lArmZ = { -10, -26, -30, -28, -30, -32 }

	local rLegX = { -8, 46, 50, 38, 30, 26 }
	local lLegX = { 10, -30, -34, -26, -20, -18 }

	return buildBakedSequence("R6_Jump", false, Enum.AnimationPriority.Movement, TOTAL, 1, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, torsoPitch, f)
		local yaw = evalMonotoneScalar(xs, torsoYaw, f)
		local py = evalMonotoneScalar(xs, torsoPy, f)
		local af = math.clamp(f + 0.8, 0, TOTAL)

		return {
			Torso = { pitch, yaw, -yaw * 0.35, 0, py, -0.04 },
			Head = { 6 - pitch * 0.55, -yaw * 0.72, 0 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, af), 4, evalMonotoneScalar(xs, rArmZ, af) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, af), -4, evalMonotoneScalar(xs, lArmZ, af) },
			["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f), -yaw * 0.4, 5.5 },
			["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f), -yaw * 0.4, -5.5 },
		}
	end)
end

-- ================================================================ 5. R6_Fall (44 frames = 0.733s looped, Movement)
-- Expressive Pilgrammed airborne fall: readable wide-balanced arms, asymmetric trailing legs,
-- and organic rushing-air oscillation so drops feel alive instead of frozen.
local function createFallClip(): KeyframeSequence
	local PERIOD = 44
	return buildBakedSequence("R6_Fall", true, Enum.AnimationPriority.Movement, PERIOD, 1, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local w1 = math.sin(theta)
		local w2 = math.cos(theta)
		local wArm = math.sin(TWO_PI * ((f - 4) / PERIOD))

		local pitch = -9.5 + 2.4 * w1
		local yaw = 3.0 * w2
		local roll = 2.6 * w2

		return {
			Torso = { pitch, yaw, roll, 0, 0.04 + 0.03 * w1, -0.06 },
			Head = { 10 - 1.8 * w1, -yaw * 0.7, -roll * 0.5 },
			["Right Arm"] = { 72 + 6.5 * wArm, 6, 34 + 4.5 * w2 },
			["Left Arm"] = { 66 - 6.5 * wArm, -6, -34 + 4.5 * w2 },
			["Right Leg"] = { 28 + 6.0 * w1, -yaw * 0.35, 6.5 + 1.5 * w2 },
			["Left Leg"] = { -19 - 5.5 * w1, -yaw * 0.35, -6.5 + 1.5 * w2 },
		}
	end)
end

-- ================================================================ 6. R6_Roll (23 frames = 0.383s, Action3)
-- Snappy 3-beat Pilgrammed 360-deg forward tuck somersault (video-matched):
--   Beat 1 (f0-f3): rapid crouch dive-in anticipation
--   Beat 2 (f3-f16): blazing compact tucked 360-deg tumble
--   Beat 3 (f16-f23): springy low crouch landing recovery straight into Run/Walk/Idle!
local function createRollClip(): KeyframeSequence
	local TOTAL = 23
	local ANTIC_END = 3
	local SPIN_END = 16

	return buildBakedSequence("R6_Roll", false, Enum.AnimationPriority.Action3, TOTAL, 1, function(f: number): FramePose
		if f <= ANTIC_END then
			local u = f / ANTIC_END
			local e = u * u -- snappy acceleration into dive-tuck
			return {
				Torso = { -58 * e, 0, 4 * e, 0, -0.58 * e, -0.14 * e },
				Head = { -30 * e, 0, 0 },
				["Right Arm"] = { 88 * e, 0, 12 + 6 * e },
				["Left Arm"] = { 84 * e, 0, -12 - 6 * e },
				["Right Leg"] = { 46 * e, 0, 4 + 3 * e },
				["Left Leg"] = { 40 * e, 0, -4 - 3 * e },
			}
		elseif f <= SPIN_END then
			local u = (f - ANTIC_END) / (SPIN_END - ANTIC_END)
			-- Fast middle burst, smooth deceleration into feet plant
			local spinE = 0.55 * u + 0.45 * smoothstep5(u)
			local pitch = -58 - 284 * spinE -- -58 -> -342 deg
			local arch = math.sin(math.pi * u)
			local tuck = 0.72 + 0.28 * arch
			local py = -0.58 - 0.34 * arch
			local pz = -0.16 * math.cos(math.pi * u)
			local rollBias = 7 * math.sin(math.pi * u)

			return {
				Torso = { pitch, 0, rollBias, 0, py, pz },
				Head = { -32 * tuck, 0, 0 },
				["Right Arm"] = { 108 * tuck, 0, 10 + 10 * tuck },
				["Left Arm"] = { 104 * tuck, 0, -10 - 10 * tuck },
				["Right Leg"] = { 88 * tuck, 0, 4 + 4 * tuck },
				["Left Leg"] = { 82 * tuck, 0, -4 - 4 * tuck },
			}
		else
			local r = (f - SPIN_END) / (TOTAL - SPIN_END)
			local unfurl = smoothstep5(r)
			local absorb = math.sin(math.pi * r)
			local pitch = -342 - 18 * unfurl -- completes clean -360 (= 0 deg)
			local py = -0.54 * (1 - unfurl) - 0.16 * absorb
			return {
				Torso = { pitch - 10 * absorb, 0, 0, 0, py, -0.06 * (1 - unfurl) },
				Head = { 10 * absorb, 0, 0 },
				["Right Arm"] = { 56 * (1 - unfurl) + 18 * absorb, 0, 12 + 12 * absorb },
				["Left Arm"] = { 50 * (1 - unfurl) + 14 * absorb, 0, -12 - 12 * absorb },
				["Right Leg"] = { 44 * (1 - unfurl) + 16 * absorb, 0, 5 },
				["Left Leg"] = { 34 * (1 - unfurl) - 12 * absorb, 0, -5 },
			}
		end
	end)
end

-- ================================================================ 7/8. R6_DashLeft & R6_DashRight (20 frames, Action3)
-- Explosive sideways evade with crisp initial 32-deg bank, whip-trailing arms, and snappy counter-lean brake.
local function createSideDashClip(dir: "left" | "right"): KeyframeSequence
	local TOTAL = 20
	local s = if dir == "left" then 1 else -1
	local xs = { 0, 3, 8, 13, 16, 20 }

	local torsoLean = { 0, -16, -21, -15, -5, 0 }
	local torsoYaw = { 0, -10, -14, -8, 5, 0 }
	local torsoTilt = { 0, 26, 33, 24, -10, 0 }
	local torsoPx = { 0, -0.22, -0.30, -0.18, 0.09, 0 }
	local torsoPy = { 0, -0.26, -0.32, -0.22, -0.12, 0 }

	local rLegX = { 0, -20, -26, -18, -8, 0 }
	local rLegZ = { 2, 48, 54, 42, 14, 2 }
	local lLegX = { 0, 24, 30, 22, 12, 0 }
	local lLegZ = { -2, -26, -32, -22, -10, -2 }

	local rArmX = { 0, 62, 56, 52, 22, 0 }
	local rArmZ = { 8, -28, -38, -30, 16, 8 }
	local lArmX = { 0, 48, 38, 42, 30, 0 }
	local lArmZ = { -8, -50, -64, -52, -16, -8 }

	local function mirrorIfRight(pose: FramePose): FramePose
		if s == 1 then
			return pose
		end
		local out: FramePose = {}
		local swap: { [string]: string } = {
			["Right Arm"] = "Left Arm",
			["Left Arm"] = "Right Arm",
			["Right Leg"] = "Left Leg",
			["Left Leg"] = "Right Leg",
		}
		for k, v in pose do
			local tk = swap[k] or k
			if #v >= 6 then
				out[tk] = { v[1], -v[2], -v[3], -v[4], v[5], v[6] }
			else
				out[tk] = { v[1], -v[2], -v[3] }
			end
		end
		return out
	end

	return buildBakedSequence(
		if dir == "left" then "R6_DashLeft" else "R6_DashRight",
		false,
		Enum.AnimationPriority.Action3,
		TOTAL,
		1,
		function(f: number): FramePose
			local lean = evalMonotoneScalar(xs, torsoLean, f)
			local yaw = evalMonotoneScalar(xs, torsoYaw, f)
			local tilt = evalMonotoneScalar(xs, torsoTilt, f)
			local px = evalMonotoneScalar(xs, torsoPx, f)
			local py = evalMonotoneScalar(xs, torsoPy, f)

			local af = math.clamp(f - 1.1, 0, TOTAL)
			local leftPose: FramePose = {
				Torso = { lean, yaw, tilt, px, py, -0.09 * math.sin(math.pi * f / TOTAL) },
				Head = { -lean * 0.58, -yaw * 0.85, -tilt * 0.65 },
				["Right Arm"] = { evalMonotoneScalar(xs, rArmX, af), 0, evalMonotoneScalar(xs, rArmZ, af) },
				["Left Arm"] = { evalMonotoneScalar(xs, lArmX, af), 0, evalMonotoneScalar(xs, lArmZ, af) },
				["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f), 0, evalMonotoneScalar(xs, rLegZ, f) },
				["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f), 0, evalMonotoneScalar(xs, lLegZ, f) },
			}
			return mirrorIfRight(leftPose)
		end
	)
end

-- ================================================================ 9. R6_Dive (36 frames = 0.60s looped, Action3)
-- Iconic Pilgrammed horizontal belly-dive plunge (video-matched): deep -75 deg pitch, lifted head looking ahead,
-- arms reaching aerodynamically forward-wide in a V-glide, and trailing legs fluttering in rushing wind!
local function createDiveClip(): KeyframeSequence
	local PERIOD = 36
	return buildBakedSequence("R6_Dive", true, Enum.AnimationPriority.Action3, PERIOD, 1, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local wave1 = math.sin(theta)
		local wave2 = math.cos(theta)
		local waveArm = math.sin(TWO_PI * ((f - 3) / PERIOD))

		local pitch = -75.0 + 2.8 * wave1
		local roll = 2.8 * wave2

		return {
			Torso = { pitch, 0, roll, 0, -0.30 + 0.035 * wave1, -0.26 },
			Head = { 56.0 - 2.2 * wave1, 0, -roll * 0.55 },
			["Right Arm"] = { 130 + 5.5 * waveArm, 6, 24 + 3.2 * wave2 },
			["Left Arm"] = { 130 - 5.5 * waveArm, -6, -24 + 3.2 * wave2 },
			["Right Leg"] = { -14 + 7.0 * wave1, 0, 7 + 1.8 * wave2 },
			["Left Leg"] = { -14 - 7.0 * wave1, 0, -7 + 1.8 * wave2 },
		}
	end)
end

-- ================================================================ 10. R6_WallClimb (34 frames looped, Action)
-- Crisp hand-over-hand Pilgrammed scramble: reach -> grab -> powerful upward pull with alternating knee push.
local function createWallClimbClip(): KeyframeSequence
	local PERIOD = 34
	local xs = { 0, 4.5, 8.5, 13, 17, 21.5, 25.5, 30 }

	local torsoY = { 0.12, 0.05, -0.06, 0.04, 0.12, 0.05, -0.06, 0.04 }
	local torsoPitch = { -7, -10, -12, -8, -7, -10, -12, -8 }
	local torsoYaw = { 11, 6, 0, -6, -11, -6, 0, 6 }
	local torsoRoll = { -6, -3, 0, 3, 6, 3, 0, -3 }

	local rArmX = { 160, 136, 104, 70, 64, 96, 130, 154 }
	local lArmX = { 64, 96, 130, 154, 160, 136, 104, 70 }
	local rLegX = { -16, 4, 28, 44, 50, 32, 10, -10 }
	local lLegX = { 50, 32, 10, -10, -16, 4, 28, 44 }

	return buildBakedSequence("R6_WallClimb", true, Enum.AnimationPriority.Action, PERIOD, 1, function(f: number): FramePose
		local py = evalPeriodicScalar(xs, torsoY, PERIOD, f)
		local pitch = evalPeriodicScalar(xs, torsoPitch, PERIOD, f)
		local yaw = evalPeriodicScalar(xs, torsoYaw, PERIOD, f)
		local roll = evalPeriodicScalar(xs, torsoRoll, PERIOD, f)

		return {
			Torso = { pitch, yaw, roll, 0, py, -0.05 },
			Head = { 19 - (pitch + 9) * 0.5, -yaw * 0.65, -roll * 0.5 },
			["Right Arm"] = { evalPeriodicScalar(xs, rArmX, PERIOD, f), 0, 9 - roll * 0.3 },
			["Left Arm"] = { evalPeriodicScalar(xs, lArmX, PERIOD, f), 0, -9 - roll * 0.3 },
			["Right Leg"] = { evalPeriodicScalar(xs, rLegX, PERIOD, f), 0, 5.5 },
			["Left Leg"] = { evalPeriodicScalar(xs, lLegX, PERIOD, f), 0, -5.5 },
		}
	end)
end

-- ================================================================ 11. R6_DoubleJump (22 frames = 0.367s, Action3)
-- Snappy mid-air spring burst: brief 2-frame coil anticipation -> explosive upward kick & flared balance arms
-- -> smooth airy settle blending right into R6_Fall!
local function createDoubleJumpClip(): KeyframeSequence
	local TOTAL = 22
	local xs = { 0, 2, 6, 11, 16, 22 }

	local torsoPitch = { -12, -16, 10, 8, 2, -6 }
	local torsoYaw = { 0, 6, -10, -7, -3, 0 }
	local torsoPy = { -0.12, -0.18, 0.30, 0.36, 0.22, 0.08 }

	local rArmX = { -10, -24, 110, 118, 86, 68 }
	local lArmX = { -6, -18, 96, 104, 76, 64 }
	local rArmZ = { 12, 18, 28, 32, 30, 32 }
	local lArmZ = { -12, -18, -28, -32, -30, -32 }

	local rLegX = { 10, 22, 66, 68, 44, 28 }
	local lLegX = { -12, 16, -38, -40, -26, -18 }

	return buildBakedSequence("R6_DoubleJump", false, Enum.AnimationPriority.Action3, TOTAL, 1, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, torsoPitch, f)
		local yaw = evalMonotoneScalar(xs, torsoYaw, f)
		local py = evalMonotoneScalar(xs, torsoPy, f)

		local af = math.clamp(f + 0.8, 0, TOTAL)
		return {
			Torso = { pitch, yaw, -yaw * 0.45, 0, py, -0.04 },
			Head = { 10 - pitch * 0.55, -yaw * 0.70, 0 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, af), 4, evalMonotoneScalar(xs, rArmZ, af) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, af), -4, evalMonotoneScalar(xs, lArmZ, af) },
			["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f), -yaw * 0.35, 6 },
			["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f), -yaw * 0.35, -6 },
		}
	end)
end

-- ================================================================ 12. R6_HeavyHit (34 frames = 0.567s, Action4)
-- Crisp backward impact snap -> staggered footing catch -> smooth recovery back to neutral stance.
local function createHeavyHitClip(): KeyframeSequence
	local TOTAL = 34
	local xs = { 0, 4, 9, 17, 25, 34 }

	local tPitch = { 0, 28, 22, -8, -4, 0 }
	local tYaw = { 0, -22, -16, 6, 2, 0 }
	local tRoll = { 0, 12, 8, -4, -1, 0 }
	local tPy = { 0, -0.18, -0.28, -0.22, -0.08, 0 }
	local tPz = { 0, 0.36, 0.30, 0.10, 0.03, 0 }

	local headX = { 0, -24, -18, 12, 4, 0 }
	local headY = { 0, 18, 12, -4, 0, 0 }

	local rArmX = { 0, 76, 60, 26, 10, 0 }
	local rArmZ = { 0, 44, 34, 16, 6, 0 }
	local lArmX = { 0, 64, 50, 22, 8, 0 }
	local lArmZ = { 0, -44, -36, -16, -6, 0 }

	local rLegX = { 0, -30, -24, 14, 5, 0 }
	local lLegX = { 0, 28, 22, -10, -4, 0 }

	return buildBakedSequence("R6_HeavyHit", false, Enum.AnimationPriority.Action4, TOTAL, 1, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, tPitch, f)
		local yaw = evalMonotoneScalar(xs, tYaw, f)
		local roll = evalMonotoneScalar(xs, tRoll, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalMonotoneScalar(xs, tPy, f), evalMonotoneScalar(xs, tPz, f) },
			Head = { evalMonotoneScalar(xs, headX, f), evalMonotoneScalar(xs, headY, f), -roll * 0.5 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, f), 0, evalMonotoneScalar(xs, rArmZ, f) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, f), 0, evalMonotoneScalar(xs, lArmZ, f) },
			["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f) - pitch * 0.4, -yaw * 0.5, 8 },
			["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f) - pitch * 0.4, -yaw * 0.5, -8 },
		}
	end)
end

-- ================================================================ 12. R6_SitPlantEnter (96 frames = 1.60s one-shot, Action)
-- 60-second idle transition: flips weapon point-down -> drives blade firmly into the ground (frame 34)
-- -> smoothly sits down onto the earth while keeping right hand resting on the planted hilt!
local function createSitPlantEnterClip(): KeyframeSequence
	local TOTAL = 96
	local xs = { 0, 18, 34, 46, 76, 96 }
	local tPitch = { -2.4, 4.0, -14.0, -12.0, -7.0, -6.0 }
	local tYaw = { -4.5, -14.0, 8.0, 6.0, 2.0, 0.0 }
	local tRoll = { 0.0, 4.0, -5.0, -4.0, -1.5, -1.0 }
	local tPy = { -0.05, 0.02, -0.32, -0.52, -1.52, -1.52 }

	local hPitch = { 2.4, -4.0, -14.0, -12.0, -5.0, -4.0 }
	local hYaw = { 3.5, 8.0, -8.0, -6.0, -2.0, 0.0 }

	local rArmX = { 10.0, 88.0, 56.0, 62.0, 74.0, 74.0 }
	local rArmY = { 6.0, 8.0, 4.0, 4.0, 4.0, 4.0 }
	local rArmZ = { 16.0, 18.0, 12.0, 11.0, 10.0, 10.0 }

	local lArmX = { 8.0, 14.0, -10.0, 8.0, 34.0, 34.0 }
	local lArmY = { -3.0, -6.0, -8.0, 4.0, 12.0, 12.0 }
	local lArmZ = { -11.0, -16.0, -20.0, -18.0, -16.0, -16.0 }

	local rLegX = { -3.5, -2.0, 12.0, 32.0, 78.0, 78.0 }
	local rLegY = { 3.0, 2.0, -4.0, -12.0, -22.0, -22.0 }
	local rLegZ = { 3.2, 4.0, 8.0, 14.0, 20.0, 20.0 }

	local lLegX = { 4.5, 4.0, 14.0, 38.0, 84.0, 84.0 }
	local lLegY = { 3.0, 2.0, 4.0, 10.0, 16.0, 16.0 }
	local lLegZ = { -3.2, -4.0, -10.0, -16.0, -24.0, -24.0 }

	-- Handle blade (-Z) flips from idle (+6) to straight-down planted (-84 world pitch) by frame 34
	local hBlendX = { 0, 18, 34, 96 }
	local hTargetWorldPitch = { 16, -54, -84, -84 }
	local hYawKeys = { 32, 10, 0, 0 }
	local hRollKeys = { -6, -3, 0, 0 }

	return buildBakedSequence("R6_SitPlantEnter", false, Enum.AnimationPriority.Action, TOTAL, 1, function(f: number): FramePose
		local tp = evalMonotoneScalar(xs, tPitch, f)
		local ty = evalMonotoneScalar(xs, tYaw, f)
		local tr = evalMonotoneScalar(xs, tRoll, f)
		local py = evalMonotoneScalar(xs, tPy, f)

		local rax = evalMonotoneScalar(xs, rArmX, f)
		local ray = evalMonotoneScalar(xs, rArmY, f)
		local raz = evalMonotoneScalar(xs, rArmZ, f)

		local desiredBladePitch = evalMonotoneScalar(hBlendX, hTargetWorldPitch, f)
		local handlePitch = desiredBladePitch - (tp + rax)
		local handleYaw = evalMonotoneScalar(hBlendX, hYawKeys, f)
		local handleRoll = evalMonotoneScalar(hBlendX, hRollKeys, f)

		return {
			Torso = { tp, ty, tr, 0, py, 0 },
			Head = { evalMonotoneScalar(xs, hPitch, f), evalMonotoneScalar(xs, hYaw, f), -tr * 0.5 },
			["Right Arm"] = { rax, ray, raz },
			["Left Arm"] = {
				evalMonotoneScalar(xs, lArmX, f),
				evalMonotoneScalar(xs, lArmY, f),
				evalMonotoneScalar(xs, lArmZ, f),
			},
			["Right Leg"] = {
				evalMonotoneScalar(xs, rLegX, f),
				evalMonotoneScalar(xs, rLegY, f),
				evalMonotoneScalar(xs, rLegZ, f),
			},
			["Left Leg"] = {
				evalMonotoneScalar(xs, lLegX, f),
				evalMonotoneScalar(xs, lLegY, f),
				evalMonotoneScalar(xs, lLegZ, f),
			},
			Handle = { handlePitch, handleYaw, handleRoll },
		}
	end)
end

-- ================================================================ 13. R6_SitPlantLoop (180 frames = 3.00s looped, Action)
-- Calm seated resting loop: deep relaxed breathing, subtle head look-around, right hand resting on
-- the planted sword hilt while Handle pitch dynamically compensates so the blade stays locked in the dirt!
local function createSitPlantLoopClip(): KeyframeSequence
	local PERIOD = 180
	return buildBakedSequence("R6_SitPlantLoop", true, Enum.AnimationPriority.Action, PERIOD, 1, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local wBreath = math.sin(theta)
		local wHead = math.sin(TWO_PI * ((f - 18) / PERIOD))
		local wLook = math.sin(theta * 0.5)

		local tp = -6.0 - 1.6 * wBreath
		local ty = 0.8 * wLook
		local tr = -1.0 + 0.6 * wBreath
		local py = -1.52 - 0.025 * wBreath

		-- Right Arm subtly counter-pitches against chest breath so hand & hilt stay anchored in earth
		local rax = 74.0 + 1.4 * wBreath
		local handlePitch = -84.0 - (tp + rax)

		return {
			Torso = { tp, ty, tr, 0, py, 0 },
			Head = { -4.0 + 2.2 * wHead, 6.5 * wLook, -tr * 0.45 },
			["Right Arm"] = { rax, 4.0, 10.0 },
			["Left Arm"] = { 34.0 - 1.5 * wBreath, 12.0, -16.0 - 0.8 * wBreath },
			["Right Leg"] = { 78.0 - tp * 0.15, -22.0, 20.0 },
			["Left Leg"] = { 84.0 - tp * 0.15, 16.0, -24.0 },
			Handle = { handlePitch, 0, 0 },
		}
	end)
end

export type ClipName =
	"Idle"
	| "Walk"
	| "Run"
	| "Jump"
	| "Fall"
	| "Roll"
	| "DashLeft"
	| "DashRight"
	| "Dive"
	| "DoubleJump"
	| "WallClimb"
	| "HeavyHit"
	| "SitPlantEnter"
	| "SitPlantLoop"

local R6Clips = {}
local cache: { [ClipName]: KeyframeSequence } = {}

local function getFolder(): Folder
	local folder = script.Parent:FindFirstChild("Animations")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Animations"
	newFolder.Parent = script.Parent
	return newFolder
end

function R6Clips.Get(name: ClipName): KeyframeSequence
	local existing = cache[name]
	if existing then
		return existing
	end

	local ks: KeyframeSequence
	if name == "Idle" then
		ks = createIdleClip()
	elseif name == "Walk" then
		ks = createWalkClip()
	elseif name == "Run" then
		ks = createRunClip()
	elseif name == "Jump" then
		ks = createJumpClip()
	elseif name == "Fall" then
		ks = createFallClip()
	elseif name == "Roll" then
		ks = createRollClip()
	elseif name == "DashLeft" then
		ks = createSideDashClip("left")
	elseif name == "DashRight" then
		ks = createSideDashClip("right")
	elseif name == "Dive" then
		ks = createDiveClip()
	elseif name == "DoubleJump" then
		ks = createDoubleJumpClip()
	elseif name == "HeavyHit" then
		ks = createHeavyHitClip()
	elseif name == "SitPlantEnter" then
		ks = createSitPlantEnterClip()
	elseif name == "SitPlantLoop" then
		ks = createSitPlantLoopClip()
	else
		ks = createWallClimbClip()
	end

	ks.Parent = getFolder()
	cache[name] = ks
	return ks
end

function R6Clips.PreloadAll()
	R6Clips.Get("Idle")
	R6Clips.Get("Walk")
	R6Clips.Get("Run")
	R6Clips.Get("Jump")
	R6Clips.Get("Fall")
	R6Clips.Get("Roll")
	R6Clips.Get("DashLeft")
	R6Clips.Get("DashRight")
	R6Clips.Get("Dive")
	R6Clips.Get("DoubleJump")
	R6Clips.Get("WallClimb")
	R6Clips.Get("HeavyHit")
	R6Clips.Get("SitPlantEnter")
	R6Clips.Get("SitPlantLoop")
end

return R6Clips
