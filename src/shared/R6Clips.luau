--!strict
-- Smooth 60 FPS spline-baked R6 movement KeyframeSequences (Pilgrammed feel):
-- R6_Run, R6_Roll, R6_DashLeft, R6_DashRight, R6_Dive, R6_WallClimb, R6_DoubleJump.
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
	-- Find segment wrapping cleanly around period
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

		for _, childJoint in CHILD_JOINTS do
			local vals = pose[childJoint] or { 0, 0, 0 }
			local p = Instance.new("Pose")
			p.Name = childJoint
			p.Weight = 1
			p.CFrame = poseTransform(childJoint, vals)
			p.EasingStyle = Enum.PoseEasingStyle.Linear
			p.EasingDirection = Enum.PoseEasingDirection.InOut
			p.Parent = torsoPose
		end
	end

	return ks
end

-- ================================================================ 1. R6_Run (30 frames, 60 FPS periodic spline)
-- Pilgrammed-style athletic run: asymmetric absorb & brief flight, generous chest counter-yaw,
-- world-compensated straight-arm pump with natural phase overlap, stabilized head.
local function createRunClip(): KeyframeSequence
	local PERIOD = 30
	local LEAN = -17
	-- Asymmetric timing within each 15-frame stride: Contact (0) -> Down (3) -> Passing (7) -> Flight/Up (11)
	local xs = { 0, 3, 7, 11, 15, 18, 22, 26 }

	local torsoY = { -0.22, -0.28, 0.04, 0.16, -0.22, -0.28, 0.04, 0.16 }
	local torsoPitch = { -18, -20, -16, -15, -18, -20, -16, -15 }
	local torsoYaw = { -14, -10, 0, 10, 14, 10, 0, -10 }

	local rLegX = { 52, 42, -6, -42, -48, -40, 12, 44 }
	local lLegX = { -48, -40, 12, 44, 52, 42, -6, -42 }

	-- World-space arm swings (compensated by -torsoPitch so arms swing evenly around vertical)
	local rArmWorldX = { -54, -44, 6, 48, 58, 48, -6, -44 }
	local lArmWorldX = { 58, 48, -6, -44, -54, -44, 6, 48 }

	local headPitch = { 13, 16, 12, 10, 13, 16, 12, 10 }

	return buildBakedSequence("R6_Run", true, Enum.AnimationPriority.Movement, PERIOD, 1, function(f: number): FramePose
		local py = evalPeriodicScalar(xs, torsoY, PERIOD, f)
		local pitch = evalPeriodicScalar(xs, torsoPitch, PERIOD, f)
		local yaw = evalPeriodicScalar(xs, torsoYaw, PERIOD, f)
		-- Compensate shoulder roll for pitched chest yaw (Locomotion Readability lesson)
		local roll = math.sin(math.rad(pitch)) * yaw * 0.85

		local rlx = evalPeriodicScalar(xs, rLegX, PERIOD, f)
		local llx = evalPeriodicScalar(xs, lLegX, PERIOD, f)

		-- Arms trail torso by 1.2 frames for natural overlapping action
		local armF = (f - 1.2) % PERIOD
		local rax = evalPeriodicScalar(xs, rArmWorldX, PERIOD, armF) - pitch
		local lax = evalPeriodicScalar(xs, lArmWorldX, PERIOD, armF) - pitch

		-- Head trails slightly and counter-stabilizes yaw so eyes stay locked forward
		local headF = (f - 1.5) % PERIOD
		local hx = evalPeriodicScalar(xs, headPitch, PERIOD, headF) - (pitch - LEAN) * 0.4
		local hy = -yaw * 0.68

		return {
			Torso = { pitch, yaw, roll, 0, py, -0.06 },
			Head = { hx, hy, -roll * 0.5 },
			["Right Arm"] = { rax, 0, 9 },
			["Left Arm"] = { lax, 0, -9 },
			["Right Leg"] = { rlx - pitch, -yaw * 0.45, 2.5 - roll * 0.5 },
			["Left Leg"] = { llx - pitch, -yaw * 0.45, -2.5 - roll * 0.5 },
		}
	end)
end

-- ================================================================ 2. R6_Roll (26 frames, 60 FPS quintic 360-deg somersault)
-- Smooth S-curve acceleration into tuck -> crisp continuous 360-deg spin -> grounded spring settle.
local function createRollClip(): KeyframeSequence
	local TOTAL = 26
	local SPIN_FRAMES = 22

	return buildBakedSequence("R6_Roll", false, Enum.AnimationPriority.Action2, TOTAL, 1, function(f: number): FramePose
		if f <= SPIN_FRAMES then
			local u = f / SPIN_FRAMES
			local spinEase = smoothstep5(u)
			local pitch = -360 * spinEase
			local bell = math.sin(math.pi * u)
			local tuck = bell ^ 1.15
			local py = -0.94 * (bell ^ 1.25)
			local pz = -0.18 * math.sin(TWO_PI * u)
			local subtleRoll = 5 * math.sin(math.pi * u)
			local subtleYaw = -6 * math.sin(math.pi * u)

			return {
				Torso = { pitch, subtleYaw, subtleRoll, 0, py, pz },
				Head = { -28 * tuck, -subtleYaw * 0.4, 0 },
				["Right Arm"] = { 104 * tuck, 0, 4 + 10 * tuck },
				["Left Arm"] = { 100 * tuck, 0, -4 - 10 * tuck },
				["Right Leg"] = { 84 * tuck, 0, 1 + 4 * tuck },
				["Left Leg"] = { 80 * tuck, 0, -1 - 4 * tuck },
			}
		else
			-- Athletic 4-frame landing recover (subtle crouch absorb -> upright)
			local r = (f - SPIN_FRAMES) / (TOTAL - SPIN_FRAMES)
			local absorb = math.sin(math.pi * r)
			local settle = 1 - smoothstep5(r)
			return {
				Torso = { -10 * absorb, 0, 0, 0, -0.18 * absorb, -0.04 * settle },
				Head = { 8 * absorb, 0, 0 },
				["Right Arm"] = { 18 * absorb, 0, 6 },
				["Left Arm"] = { 14 * absorb, 0, -6 },
				["Right Leg"] = { 14 * absorb, 0, 2 },
				["Left Leg"] = { -10 * absorb, 0, -2 },
			}
		end
	end)
end

-- ================================================================ 3/4. R6_DashLeft & R6_DashRight (22 frames, 60 FPS monotone spline)
-- Fluid sideways evade with smooth tilt arc, trailing arm overlap, and cushioned counter-tilt brake.
local function createSideDashClip(dir: "left" | "right"): KeyframeSequence
	local TOTAL = 22
	local s = if dir == "left" then 1 else -1
	local xs = { 0, 4, 9, 14, 18, 22 }

	local torsoLean = { 0, -14, -18, -13, -4, 0 }
	local torsoYaw = { 0, -8, -11, -7, 4, 0 }
	local torsoTilt = { 0, 21, 27, 20, -8, 0 }
	local torsoPx = { 0, -0.18, -0.25, -0.16, 0.08, 0 }
	local torsoPy = { 0, -0.22, -0.28, -0.20, -0.10, 0 }

	local rLegX = { 0, -16, -22, -16, -8, 0 }
	local rLegZ = { 1, 42, 48, 38, 12, 1 }
	local lLegX = { 0, 22, 26, 20, 12, 0 }
	local lLegZ = { -1, -22, -28, -20, -10, -1 }

	local rArmX = { 0, 56, 52, 50, 22, 0 }
	local rArmZ = { 4, -26, -34, -28, 12, 4 }
	local lArmX = { 0, 44, 36, 40, 32, 0 }
	local lArmZ = { -4, -44, -56, -46, -14, -4 }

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
		Enum.AnimationPriority.Action2,
		TOTAL,
		1,
		function(f: number): FramePose
			local lean = evalMonotoneScalar(xs, torsoLean, f)
			local yaw = evalMonotoneScalar(xs, torsoYaw, f)
			local tilt = evalMonotoneScalar(xs, torsoTilt, f)
			local px = evalMonotoneScalar(xs, torsoPx, f)
			local py = evalMonotoneScalar(xs, torsoPy, f)

			-- Arms trail body by 1.2 frames for fluid whip & settle
			local af = math.clamp(f - 1.2, 0, TOTAL)
			local leftPose: FramePose = {
				Torso = { lean, yaw, tilt, px, py, -0.08 * math.sin(math.pi * f / TOTAL) },
				Head = { -lean * 0.55, -yaw * 0.85, -tilt * 0.62 },
				["Right Arm"] = { evalMonotoneScalar(xs, rArmX, af), 0, evalMonotoneScalar(xs, rArmZ, af) },
				["Left Arm"] = { evalMonotoneScalar(xs, lArmX, af), 0, evalMonotoneScalar(xs, lArmZ, af) },
				["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f), 0, evalMonotoneScalar(xs, rLegZ, f) },
				["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f), 0, evalMonotoneScalar(xs, lLegZ, f) },
			}
			return mirrorIfRight(leftPose)
		end
	)
end

-- ================================================================ 5. R6_Dive (40 frames, 60 FPS continuous aerodynamic glide)
-- Sleek horizontal Pilgrammed Superman dive held continuously in air with organic wind-stream sway.
local function createDiveClip(): KeyframeSequence
	local PERIOD = 40

	return buildBakedSequence("R6_Dive", true, Enum.AnimationPriority.Action2, PERIOD, 1, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local wave1 = math.sin(theta)
		local wave2 = math.cos(theta)
		local pitch = -70 + 2.5 * wave1
		local roll = 2.5 * wave2

		return {
			Torso = { pitch, 0, roll, 0, -0.34 + 0.03 * wave1, -0.28 },
			Head = { 50 - 2.0 * wave1, 0, -roll * 0.6 },
			["Right Arm"] = { 150 + 4.5 * wave1, 0, 14 + 2.0 * wave2 },
			["Left Arm"] = { 150 - 4.5 * wave1, 0, -14 + 2.0 * wave2 },
			["Right Leg"] = { -20 + 6.0 * wave1, 0, 6 + 1.5 * wave2 },
			["Left Leg"] = { -20 - 6.0 * wave1, 0, -6 + 1.5 * wave2 },
		}
	end)
end

-- ================================================================ 6. R6_WallClimb (36 frames, 60 FPS periodic spline scramble)
-- Fluid hand-over-hand Pilgrammed climb: crisp reach -> grab -> powerful pull with alternating knee push.
local function createWallClimbClip(): KeyframeSequence
	local PERIOD = 36
	-- 18 frames per hand: Reach high (0), Grab/Pull start (5), Mid-pull (9), Low push-off (14)
	local xs = { 0, 5, 9, 14, 18, 23, 27, 32 }

	local torsoY = { 0.11, 0.05, -0.05, 0.04, 0.11, 0.05, -0.05, 0.04 }
	local torsoPitch = { -7, -9, -11, -8, -7, -9, -11, -8 }
	local torsoYaw = { 9, 5, 0, -5, -9, -5, 0, 5 }
	local torsoRoll = { -5, -3, 0, 3, 5, 3, 0, -3 }

	local rArmX = { 158, 134, 106, 74, 68, 96, 128, 152 }
	local lArmX = { 68, 96, 128, 152, 158, 134, 106, 74 }
	local rLegX = { -14, 4, 24, 40, 46, 30, 10, -8 }
	local lLegX = { 46, 30, 10, -8, -14, 4, 24, 40 }

	return buildBakedSequence("R6_WallClimb", true, Enum.AnimationPriority.Action, PERIOD, 1, function(f: number): FramePose
		local py = evalPeriodicScalar(xs, torsoY, PERIOD, f)
		local pitch = evalPeriodicScalar(xs, torsoPitch, PERIOD, f)
		local yaw = evalPeriodicScalar(xs, torsoYaw, PERIOD, f)
		local roll = evalPeriodicScalar(xs, torsoRoll, PERIOD, f)

		return {
			Torso = { pitch, yaw, roll, 0, py, -0.05 },
			Head = { 18 - (pitch + 9) * 0.5, -yaw * 0.65, -roll * 0.5 },
			["Right Arm"] = { evalPeriodicScalar(xs, rArmX, PERIOD, f), 0, 8 - roll * 0.3 },
			["Left Arm"] = { evalPeriodicScalar(xs, lArmX, PERIOD, f), 0, -8 - roll * 0.3 },
			["Right Leg"] = { evalPeriodicScalar(xs, rLegX, PERIOD, f), 0, 5 },
			["Left Leg"] = { evalPeriodicScalar(xs, lLegX, PERIOD, f), 0, -5 },
		}
	end)
end

-- ================================================================ 7. R6_DoubleJump (24 frames, 60 FPS monotone spline)
-- Crafted per Locomotion Clip Lessons: arms lead push-off to chest/shoulder height (no wide overhead cheer),
-- crisp tuck lift + subtle asymmetry -> airy float blending seamlessly into Roblox Freefall.
local function createDoubleJumpClip(): KeyframeSequence
	local TOTAL = 24
	local xs = { 0, 4, 9, 15, 24 }

	local torsoPitch = { -8, 6, 8, 5, 2 }
	local torsoYaw = { 0, -4, -3, -2, 0 }
	local torsoPy = { -0.06, 0.24, 0.32, 0.26, 0.16 }

	-- Arms lead launch forward-up to chest/shoulder height (~118 deg), then settle forward-down outside knees
	local rArmX = { -16, 102, 118, 76, 52 }
	local lArmX = { -10, 92, 108, 68, 46 }
	local rArmZ = { 6, 12, 14, 12, 10 }
	local lArmZ = { -6, -12, -14, -12, -10 }

	local rLegX = { 12, 54, 62, 38, 22 }
	local lLegX = { -14, -26, -32, -22, -14 }

	return buildBakedSequence("R6_DoubleJump", false, Enum.AnimationPriority.Action, TOTAL, 1, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, torsoPitch, f)
		local yaw = evalMonotoneScalar(xs, torsoYaw, f)
		local py = evalMonotoneScalar(xs, torsoPy, f)

		-- Arms lead the legs by 1 frame on push-off
		local af = math.clamp(f + 1.0, 0, TOTAL)
		return {
			Torso = { pitch, yaw, -yaw * 0.4, 0, py, 0 },
			Head = { 8 - pitch * 0.6, -yaw * 0.6, 0 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, af), 0, evalMonotoneScalar(xs, rArmZ, af) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, af), 0, evalMonotoneScalar(xs, lArmZ, af) },
			["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f), 0, 5 },
			["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f), 0, -5 },
		}
	end)
end

-- ================================================================ 8. R6_HeavyHit (34 frames = 0.567s, heavy knockback stagger)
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

export type ClipName = "Run" | "Roll" | "DashLeft" | "DashRight" | "Dive" | "DoubleJump" | "WallClimb" | "HeavyHit"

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
	if name == "Run" then
		ks = createRunClip()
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
	else
		ks = createWallClimbClip()
	end

	ks.Parent = getFolder()
	cache[name] = ks
	return ks
end

function R6Clips.PreloadAll()
	R6Clips.Get("Run")
	R6Clips.Get("Roll")
	R6Clips.Get("DashLeft")
	R6Clips.Get("DashRight")
	R6Clips.Get("Dive")
	R6Clips.Get("DoubleJump")
	R6Clips.Get("WallClimb")
	R6Clips.Get("HeavyHit")
end

return R6Clips
