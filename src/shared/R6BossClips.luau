--!strict
-- Smooth 60 FPS craft-eased R6 Boss animations for The Bandit King (BOSS_SCALE = 1.35):
-- Uses the EXACT proven R6_ROOT / R6_R / R6_L joint-basis conjugation (`c0:Inverse() * ... * c0`)
-- from R6EnemyClips & R6Clips, driven by KeyframePlayer on RunService.PreSimulation so there is
-- ZERO Animator conflict, ZERO twisted limbs, ZERO jelly sway, and crisp TrailOn/TrailOff markers!

local BOSS_SCALE = 1.35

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

type JointPose = { number }
type FramePose = { [string]: JointPose }
type EaseName = "linear" | "quad_in" | "quad_out" | "cubic_in" | "cubic_out" | "sine_inout"
type MarkerDef = { frame: number, name: string, value: string? }

local function applyEase(kind: EaseName, u: number): number
	if kind == "linear" then
		return u
	elseif kind == "quad_in" then
		return u * u
	elseif kind == "quad_out" then
		return 1 - (1 - u) * (1 - u)
	elseif kind == "cubic_in" then
		return u * u * u
	elseif kind == "cubic_out" then
		local inv = 1 - u
		return 1 - inv * inv * inv
	end
	return 0.5 - 0.5 * math.cos(math.pi * u)
end

local function smoothstep5(u: number): number
	local t = math.clamp(u, 0, 1)
	return t * t * t * (t * (t * 6 - 15) + 10)
end

local function evalEased(xs: { number }, ys: { number }, eases: { EaseName }, f: number): number
	local n = #xs
	if n == 1 or f <= xs[1] then
		return ys[1]
	end
	if f >= xs[n] then
		return ys[n]
	end
	for i = 1, n - 1 do
		if f >= xs[i] and f <= xs[i + 1] then
			local span = xs[i + 1] - xs[i]
			if span <= 1e-6 then
				return ys[i + 1]
			end
			local u = (f - xs[i]) / span
			local a = applyEase(eases[i] or "sine_inout", u)
			return ys[i] + (ys[i + 1] - ys[i]) * a
		end
	end
	return ys[n]
end

-- Exact R6 basis-conjugated transform with Torso translations scaled cleanly to BOSS_SCALE (1.35x)!
local function poseTransform(jointName: string, vals: JointPose): CFrame
	local c0 = C0_ROT[jointName]
	local rx = math.rad(vals[1] or 0)
	local ry = math.rad(vals[2] or 0)
	local rz = math.rad(vals[3] or 0)
	local posScale = if jointName == "Torso" then BOSS_SCALE else 1.0
	local px = (vals[4] or 0) * posScale
	local py = (vals[5] or 0) * posScale
	local pz = (vals[6] or 0) * posScale
	return c0:Inverse() * CFrame.new(px, py, pz) * CFrame.Angles(rx, ry, rz) * c0
end

local function buildBaked(
	name: string,
	loop: boolean,
	priority: Enum.AnimationPriority,
	totalFrames: number,
	sampleFrame: (f: number) -> FramePose,
	markers: { MarkerDef }?
): KeyframeSequence
	local ks = Instance.new("KeyframeSequence")
	ks.Name = name
	ks.Loop = loop
	ks.Priority = priority

	local markersByFrame: { [number]: { MarkerDef } }? = nil
	if markers then
		local map: { [number]: { MarkerDef } } = {}
		for _, mk in markers do
			local bucket = map[mk.frame]
			if not bucket then
				bucket = {}
				map[mk.frame] = bucket
			end
			table.insert(bucket, mk)
		end
		markersByFrame = map
	end

	for f = 0, totalFrames do
		local pose = sampleFrame(f)
		local kf = Instance.new("Keyframe")
		kf.Time = f / FPS
		kf.Parent = ks

		if markersByFrame and markersByFrame[f] then
			for _, mk in markersByFrame[f] do
				local km = Instance.new("KeyframeMarker")
				km.Name = mk.name
				km.Value = mk.value or ""
				km.Parent = kf
			end
		end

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

		local hp = Instance.new("Pose")
		hp.Name = "Handle"
		hp.Weight = 1
		hp.CFrame = poseTransform("Handle", pose.Handle or { 0, 0, 0 })
		hp.EasingStyle = Enum.PoseEasingStyle.Linear
		hp.EasingDirection = Enum.PoseEasingDirection.InOut
		if rightArmPose then
			hp.Parent = rightArmPose
		end
	end
	return ks
end

-- ================================================================ 1. Boss_Idle (90f looped, imposing Greatsword stance)
-- Upright chest, zero jelly wobble, Old Greatsword held forward-diagonal at ready in bolted Iron Right Arm!
local function createIdle(): KeyframeSequence
	local PERIOD = 90
	return buildBaked("Boss_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wArm = math.sin(TWO_PI * ((f - 6) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 10) / PERIOD))
		local pitch = -5.5 - 1.5 * wBody
		local yaw = -12 + 1.8 * wBody
		return {
			Torso = { pitch, yaw, 0, 0, -0.08 - 0.028 * wBody, 0 },
			Head = { 5.5 + 1.2 * wBody, -yaw * 0.85, 0 },
			-- Right arm forward-down carrying heavy Old Greatsword cleanly off the floor!
			["Right Arm"] = { 16 + 2.5 * wArm, 6 + 1.2 * wArm, 18 + 1.8 * wArm },
			["Left Arm"] = { 18 - 2.2 * wArm, 4, -14 - 1.5 * wArm },
			["Right Leg"] = { -8 - pitch * 0.75, -yaw * 0.72, 6 },
			["Left Leg"] = { 10 - pitch * 0.75, -yaw * 0.72, -6 },
			Handle = { 14 + 2.5 * wWrist, 26 + 1.8 * wWrist, -6 },
		}
	end)
end

-- ================================================================ 2. Boss_Run (30f looped, solid heavy upright stride)
-- Zero torso side-roll/jelly sway; crisp forward lean, purposeful strides, Greatsword trailing clear of ground!
local function createRun(): KeyframeSequence
	local PERIOD = 30
	local LEAN = -11
	return buildBaked("Boss_Run", true, Enum.AnimationPriority.Movement, PERIOD, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local thetaW = TWO_PI * ((f - 4) / PERIOD)
		local s = math.sin(theta)
		local sw = math.sin(thetaW)
		local bob = -0.08 + 0.07 * math.cos(2 * theta)
		return {
			Torso = { LEAN, 0, 0, 0, bob, -0.05 },
			Head = { 9.5, 0, 0 },
			-- Heavy Greatsword carried smoothly back-side at right hip, blade level & clearly visible!
			["Right Arm"] = { -16 - LEAN + 10 * s, 8, 22 + 3 * s },
			["Left Arm"] = { 46 * s - LEAN, 0, -10 },
			["Right Leg"] = { 46 * s - LEAN, 0, 2.5 },
			["Left Leg"] = { -46 * s - LEAN, 0, -2.5 },
			Handle = { -4 + 6 * sw, 14 + 4 * sw, -4 },
		}
	end)
end

-- ================================================================ 3. Boss_GreatswordCombo1 (55f = 0.917s, strike ~f32 = 0.53s)
-- Heavy Forehand Lunge Cleave (Right -> Left) with weighty coil, horizontal arc & blade trail!
local function createCombo1(): KeyframeSequence
	local TOTAL = 55
	local bX = { 0, 12, 25, 29, 33, 40, 55 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout" }

	local tPitch = { -5.5, 0, 5, -6, -22, -18, -10 }
	local tYaw = { -12, -46, -62, -22, 42, 54, 38 }
	local tRoll = { 0, 5, 8, 1, -8, -10, -6 }
	local tPy = { -0.08, -0.04, -0.02, -0.10, -0.24, -0.20, -0.12 }
	local tPz = { 0, 0.14, 0.24, 0.0, -0.36, -0.30, -0.12 }

	local rArmX = { 16, 86, 98, 92, 86, 90, 82 }
	local rArmY = { 6, -14, -22, -4, 24, 30, 22 }
	local rArmZ = { 18, 52, 68, 28, -42, -58, -46 }

	local lX = { 0, 13, 26, 30, 34, 41, 55 }
	local lArmX = { 18, 44, 56, 30, -28, -34, -18 }
	local lArmZ = { -14, -8, -4, -14, -34, -34, -24 }

	local rLegX = { -8, -14, -18, -6, 28, 24, 14 }
	local lLegX = { 10, 16, 20, 10, -18, -16, -8 }

	local hX = { 0, 6, 16, 25, 29, 33, 40, 55 }
	local hE: { EaseName } = { "linear", "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout" }
	local hRx = { 14, -14, -64, -76, -86, -88, -76, -64 }
	local hRy = { 26, 12, -32, -40, -18, 28, 52, 42 }
	local hRz = { -6, 2, 10, 14, 2, -20, -26, -18 }

	local markers: { MarkerDef } = {
		{ frame = 26, name = "TrailOn" },
		{ frame = 33, name = "Hit", value = "1" },
		{ frame = 42, name = "TrailOff" },
	}

	return buildBaked("Boss_GreatswordCombo1", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 6 - pitch * 0.42, -yaw * 0.80, -roll * 0.4 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), evalEased(bX, rArmY, bE, f), evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.72, -yaw * 0.72, 6 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.72, -yaw * 0.72, -6 },
			Handle = { evalEased(hX, hRx, hE, f), evalEased(hX, hRy, hE, f), evalEased(hX, hRz, hE, f) },
		}
	end, markers)
end

-- ================================================================ 4. Boss_GreatswordCombo2 (54f = 0.90s, strike ~f30 = 0.50s)
-- Heavy Backhand Counter-Cleave (Left -> Wide Right)!
local function createCombo2(): KeyframeSequence
	local TOTAL = 54
	local bX = { 0, 12, 23, 27, 30, 38, 54 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout" }

	local tPitch = { -10, -16, -20, -16, -14, -12, -8 }
	local tYaw = { 38, 54, 64, 18, -46, -58, -40 }
	local tRoll = { -6, -9, -11, -3, 9, 11, 7 }
	local tPy = { -0.12, -0.18, -0.22, -0.18, -0.16, -0.14, -0.10 }
	local tPz = { -0.12, -0.02, 0.10, -0.06, -0.36, -0.28, -0.10 }

	local rArmX = { 82, 96, 106, 94, 86, 82, 74 }
	local rArmY = { 22, 32, 38, 10, -24, -30, -14 }
	local rArmZ = { -46, -60, -68, -22, 50, 72, 50 }

	local lX = { 0, 13, 24, 28, 31, 39, 54 }
	local lArmX = { -18, -10, -4, 16, 52, 58, 40 }
	local lArmZ = { -24, -30, -34, -28, -20, -24, -18 }

	local rLegX = { 14, 10, 6, -4, -22, -24, -14 }
	local lLegX = { -8, 10, 18, 22, 32, 28, 18 }

	local hX = { 0, 5, 14, 23, 27, 30, 38, 54 }
	local hE: { EaseName } = { "linear", "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout" }
	local hRx = { -64, -66, -74, -84, -86, -88, -80, -66 }
	local hRy = { 42, 48, 54, 60, 32, -34, -52, -20 }
	local hRz = { -18, -20, -24, -26, -8, 24, 30, 14 }

	local markers: { MarkerDef } = {
		{ frame = 23, name = "TrailOn" },
		{ frame = 30, name = "Hit", value = "2" },
		{ frame = 40, name = "TrailOff" },
	}

	return buildBaked("Boss_GreatswordCombo2", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 7 - pitch * 0.42, -yaw * 0.80, -roll * 0.4 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), evalEased(bX, rArmY, bE, f), evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.72, -yaw * 0.72, 6 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.72, -yaw * 0.72, -6 },
			Handle = { evalEased(hX, hRx, hE, f), evalEased(hX, hRy, hE, f), evalEased(hX, hRz, hE, f) },
		}
	end, markers)
end

-- ================================================================ 5. Boss_GreatswordCombo3 (64f = 1.067s, strike ~f34 = 0.57s)
-- Heavy Diagonal Lunging Finisher Cleave (Right -> Left) recovering cleanly to Idle!
local function createCombo3(): KeyframeSequence
	local TOTAL = 64
	local bX = { 0, 13, 26, 30, 34, 42, 52, 64 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -8, 6, 14, 0, -28, -24, -14, -5.5 }
	local tYaw = { -40, -54, -62, -16, 46, 56, 24, -12 }
	local tRoll = { 7, 10, 12, 2, -12, -12, -5, 0 }
	local tPy = { -0.10, 0.0, 0.06, -0.10, -0.32, -0.28, -0.16, -0.08 }
	local tPz = { -0.10, 0.14, 0.26, -0.04, -0.48, -0.40, -0.16, 0 }

	local rArmX = { 74, 142, 160, 122, 32, 22, 20, 16 }
	local rArmY = { -14, -22, -26, -6, 30, 34, 16, 6 }
	local rArmZ = { 50, 38, 30, 14, -44, -52, -12, 18 }

	local lX = { 0, 14, 27, 31, 35, 43, 53, 64 }
	local lArmX = { 40, 74, 88, 42, -32, -36, 0, 18 }
	local lArmZ = { -18, -10, -4, -16, -34, -32, -22, -14 }

	local rLegX = { -14, -20, -24, -6, 36, 30, 10, -8 }
	local lLegX = { 18, 24, 28, 12, -26, -20, 0, 10 }

	local hX = { 0, 6, 16, 26, 30, 34, 42, 53, 64 }
	local hE: { EaseName } = { "linear", "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -66, -42, -18, -10, -34, -74, -68, -24, 14 }
	local hRy = { -20, -24, -28, -32, -14, 24, 46, 36, 26 }
	local hRz = { 14, 14, 12, 14, 2, -20, -24, -12, -6 }

	local markers: { MarkerDef } = {
		{ frame = 26, name = "TrailOn" },
		{ frame = 34, name = "Hit", value = "3" },
		{ frame = 44, name = "TrailOff" },
	}

	return buildBaked("Boss_GreatswordCombo3", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 6 - pitch * 0.42, -yaw * 0.80, -roll * 0.4 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), evalEased(bX, rArmY, bE, f), evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.72, -yaw * 0.72, 6 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.72, -yaw * 0.72, -6 },
			Handle = { evalEased(hX, hRx, hE, f), evalEased(hX, hRy, hE, f), evalEased(hX, hRz, hE, f) },
		}
	end, markers)
end

-- ================================================================ 6. Boss_IronGripOverhead (89f = 1.483s, strike ~f53 = 0.88s)
-- Towering Heavy Overhead Cleave (4-pt Yellow Flash windup -> Parryable for Full Stagger!)
local function createOverhead(): KeyframeSequence
	local TOTAL = 89
	local bX = { 0, 18, 44, 49, 53, 64, 78, 89 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -5.5, 16, 24, 4, -34, -30, -14, -5.5 }
	local tYaw = { -12, -18, -20, -4, 14, 14, 2, -12 }
	local tPy = { -0.08, 0.04, 0.08, -0.08, -0.36, -0.32, -0.16, -0.08 }
	local tPz = { 0, 0.16, 0.24, -0.04, -0.46, -0.38, -0.14, 0 }

	-- Raises Old Greatsword high overhead -> slams straight vertically downward!
	local rArmX = { 16, 150, 174, 118, 22, 16, 18, 16 }
	local rArmY = { 6, -12, -16, -4, 12, 12, 8, 6 }
	local rArmZ = { 18, 14, 10, 6, -8, -8, 6, 18 }

	local lArmX = { 18, 122, 148, 86, -12, -14, 6, 18 }
	local lArmZ = { -14, -18, -22, -14, -26, -24, -18, -14 }

	local rLegX = { -8, -14, -18, -4, 34, 28, 10, -8 }
	local lLegX = { 10, 16, 20, 10, -24, -20, -4, 10 }

	local hRx = { 14, 42, 54, 10, -56, -52, -16, 14 }
	local hRy = { 26, 8, 0, 4, 12, 14, 20, 26 }

	local markers: { MarkerDef } = {
		{ frame = 44, name = "TrailOn" },
		{ frame = 53, name = "Hit", value = "Heavy" },
		{ frame = 64, name = "TrailOff" },
	}

	return buildBaked("Boss_IronGripOverhead", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		return {
			Torso = { pitch, yaw, 0, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 6 - pitch * 0.45, -yaw * 0.80, 0 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), evalEased(bX, rArmY, bE, f), evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), 8, evalEased(bX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.72, -yaw * 0.72, 6 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.72, -yaw * 0.72, -6 },
			Handle = { evalEased(bX, hRx, bE, f), evalEased(bX, hRy, bE, f), -4 },
		}
	end, markers)
end

-- ================================================================ 7. Boss_SansBarrage (91f = 1.52s, erupt ~f52 = 0.86s)
-- Raises bolted Iron Right Arm skyward channeling earth/iron -> snaps fist sharply forward/down on eruption!
local function createSansBarrage(): KeyframeSequence
	local TOTAL = 91
	local bX = { 0, 16, 46, 52, 64, 78, 91 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -5.5, 14, 18, -24, -20, -10, -5.5 }
	local tYaw = { -12, -24, -28, 22, 18, 4, -12 }
	local tPy = { -0.08, 0.02, 0.05, -0.24, -0.20, -0.12, -0.08 }

	local rArmX = { 16, 152, 168, 48, 42, 26, 16 }
	local rArmZ = { 18, 22, 26, 8, 8, 14, 18 }
	local lArmX = { 18, -14, -22, 34, 28, 20, 18 }
	local lArmZ = { -14, -24, -28, -22, -20, -16, -14 }

	return buildBaked("Boss_SansBarrage", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		return {
			Torso = { pitch, yaw, 0, 0, evalEased(bX, tPy, bE, f), 0 },
			Head = { 6 - pitch * 0.45, -yaw * 0.80, 0 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), 0, evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), 4, evalEased(bX, lArmZ, bE, f) },
			["Right Leg"] = { -8 - pitch * 0.65, -yaw * 0.65, 7 },
			["Left Leg"] = { 12 - pitch * 0.65, -yaw * 0.65, -7 },
			Handle = { 16, 18, -4 },
		}
	end)
end

-- ================================================================ 8. Boss_IronGroundSlam (94f = 1.56s, slam ~f56 = 0.94s)
-- Close-range Unparryable seismic Iron Right Arm ground smash!
local function createGroundSlam(): KeyframeSequence
	local TOTAL = 94
	local bX = { 0, 18, 48, 56, 68, 82, 94 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -5.5, 22, 28, -44, -38, -16, -5.5 }
	local tYaw = { -12, -26, -32, 24, 20, 4, -12 }
	local tPy = { -0.08, 0.14, 0.20, -0.92, -0.78, -0.26, -0.08 }

	local rArmX = { 16, 158, 174, 62, 56, 30, 16 }
	local rArmZ = { 18, 22, 24, -6, -6, 10, 18 }
	local lArmX = { 18, 30, 38, -32, -28, 4, 18 }
	local rLegX = { -8, -18, -22, 54, 46, 12, -8 }
	local lLegX = { 10, 20, 26, -38, -32, -4, 10 }

	return buildBaked("Boss_IronGroundSlam", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		return {
			Torso = { pitch, yaw, 0, 0, evalEased(bX, tPy, bE, f), -0.18 * math.max(0, -pitch / 44) },
			Head = { 10 - pitch * 0.55, -yaw * 0.80, 0 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), 0, evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), 4, -22 },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.50, -yaw * 0.60, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.50, -yaw * 0.60, -8 },
			Handle = { -10, 20, -6 },
		}
	end)
end

-- ================================================================ 9. Boss_FrontRoll & Boss_BackRoll (24f = 0.40s)
-- Athletic 360-deg combat rolls matching R6Clips.Roll scaled 1.35x!
local function createRollClip(name: string, backward: boolean): KeyframeSequence
	local TOTAL = 24
	local ANTIC_END = 4
	local SPIN_END = 18
	local dirSign = if backward then 1 else -1
	return buildBaked(name, false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		if f <= ANTIC_END then
			local e = smoothstep5(f / ANTIC_END)
			return {
				Torso = { dirSign * 56 * e, 0, 0, 0, -0.52 * e, -0.14 * dirSign * e },
				Head = { dirSign * 26 * e, 0, 0 },
				["Right Arm"] = { 62 * e, 0, 18 },
				["Left Arm"] = { 56 * e, 0, -18 },
				["Right Leg"] = { 44 * e, 0, 5 },
				["Left Leg"] = { 38 * e, 0, -5 },
				Handle = { 10, 20, -4 },
			}
		elseif f <= SPIN_END then
			local u = (f - ANTIC_END) / (SPIN_END - ANTIC_END)
			local spinE = 0.55 * u + 0.45 * smoothstep5(u)
			local pitch = dirSign * (56 + 286 * spinE)
			local arch = math.sin(math.pi * u)
			local tuck = 0.72 + 0.28 * arch
			return {
				Torso = { pitch, 0, 0, 0, -0.56 - 0.30 * arch, 0 },
				Head = { dirSign * 28 * tuck, 0, 0 },
				["Right Arm"] = { 100 * tuck, 0, 18 },
				["Left Arm"] = { 96 * tuck, 0, -18 },
				["Right Leg"] = { 84 * tuck, 0, 6 },
				["Left Leg"] = { 78 * tuck, 0, -6 },
				Handle = { 8, 16, -4 },
			}
		else
			local r = (f - SPIN_END) / (TOTAL - SPIN_END)
			local unfurl = smoothstep5(r)
			local absorb = math.sin(math.pi * r)
			local pitch = dirSign * (342 + 18 * unfurl)
			return {
				Torso = { pitch - 8 * absorb, 0, 0, 0, -0.50 * (1 - unfurl) - 0.14 * absorb, 0 },
				Head = { 8 * absorb, 0, 0 },
				["Right Arm"] = { 50 * (1 - unfurl) + 16, 0, 18 },
				["Left Arm"] = { 46 * (1 - unfurl) + 14, 0, -14 },
				["Right Leg"] = { 40 * (1 - unfurl) + 14 * absorb, 0, 6 },
				["Left Leg"] = { 32 * (1 - unfurl) - 10 * absorb, 0, -6 },
				Handle = { 14, 24, -6 },
			}
		end
	end)
end

-- ================================================================ 10. Boss_SideDashL & Boss_SideDashR (20f = 0.33s)
-- Crisp 28-deg banked lateral combat dash matching R6Clips.DashLeft / DashRight!
local function createSideDashClip(dir: "left" | "right"): KeyframeSequence
	local TOTAL = 20
	local s = if dir == "left" then 1 else -1
	local xs = { 0, 3, 8, 13, 16, 20 }
	local es: { EaseName } = { "quad_out", "sine_inout", "sine_inout", "quad_out", "sine_inout" }
	local leanArr = { 0, -16, -20, -14, -5, 0 }
	local yawArr = { 0, -10, -14, -8, 4, 0 }
	local tiltArr = { 0, 24, 30, 22, -8, 0 }
	local pxArr = { 0, -0.20, -0.28, -0.16, 0.08, 0 }
	local pyArr = { 0, -0.24, -0.30, -0.20, -0.10, 0 }

	return buildBaked(
		if dir == "left" then "Boss_SideDashL" else "Boss_SideDashR",
		false,
		Enum.AnimationPriority.Action3,
		TOTAL,
		function(f: number): FramePose
			local lean = evalEased(xs, leanArr, es, f)
			local yaw = evalEased(xs, yawArr, es, f) * s
			local tilt = evalEased(xs, tiltArr, es, f) * s
			local px = evalEased(xs, pxArr, es, f) * s
			local py = evalEased(xs, pyArr, es, f)
			return {
				Torso = { lean, yaw, tilt, px, py, -0.08 * math.sin(math.pi * f / TOTAL) },
				Head = { -lean * 0.55, -yaw * 0.85, -tilt * 0.65 },
				["Right Arm"] = { 28, 6, 20 - 18 * s * math.sin(math.pi * f / TOTAL) },
				["Left Arm"] = { 44 * math.sin(math.pi * f / TOTAL), 0, -16 - 24 * s * math.sin(math.pi * f / TOTAL) },
				["Right Leg"] = { -16 * s * math.sin(math.pi * f / TOTAL), 0, 26 * s * math.sin(math.pi * f / TOTAL) + 4 },
				["Left Leg"] = { 16 * s * math.sin(math.pi * f / TOTAL), 0, 26 * s * math.sin(math.pi * f / TOTAL) - 4 },
				Handle = { 10, 20, -4 },
			}
		end
	)
end

-- ================================================================ 11. Boss_ParryRecoil & Boss_Staggered
local function createParryRecoil(): KeyframeSequence
	local TOTAL = 56
	local xs = { 0, 9, 24, 42, 56 }
	local es: { EaseName } = { "cubic_out", "sine_inout", "sine_inout", "sine_inout" }
	local tPitch = { -5.5, 22, 18, 4, -5.5 }
	local tYaw = { -12, -32, -26, -16, -12 }
	local rArmX = { 16, 64, 54, 28, 16 }
	local rArmZ = { 18, 48, 42, 24, 18 }
	return buildBaked("Boss_ParryRecoil", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		local yaw = evalEased(xs, tYaw, es, f)
		return {
			Torso = { pitch, yaw, 0, 0, -0.10, 0.12 * math.sin(math.pi * f / TOTAL) },
			Head = { -pitch * 0.5, -yaw * 0.7, 0 },
			["Right Arm"] = { evalEased(xs, rArmX, es, f), -10, evalEased(xs, rArmZ, es, f) },
			["Left Arm"] = { 26, 0, -24 },
			["Right Leg"] = { -12 - pitch * 0.6, -yaw * 0.6, 8 },
			["Left Leg"] = { 14 - pitch * 0.6, -yaw * 0.6, -8 },
			Handle = { 18, 22, -6 },
		}
	end)
end

local function createStaggered(): KeyframeSequence
	local PERIOD = 48
	return buildBaked("Boss_Staggered", true, Enum.AnimationPriority.Action4, PERIOD, function(f: number): FramePose
		local wob = math.sin(TWO_PI * (f / PERIOD))
		return {
			Torso = { -28, wob * 8, wob * 5, 0, -0.42, 0.14 },
			Head = { -18, -wob * 8, -wob * 4 },
			["Right Arm"] = { 24, 4, 24 + wob * 4 },
			["Left Arm"] = { 24, -4, -24 + wob * 4 },
			["Right Leg"] = { 32, 0, 8 },
			["Left Leg"] = { -16, 0, -8 },
			Handle = { -16, 18, -6 },
		}
	end)
end

-- ================================================================ 12. V2 Cutscene & Escape Clips
-- CeilingPlunge (looped mid-air V2 drop pose)
local function createCeilingPlunge(): KeyframeSequence
	local PERIOD = 24
	return buildBaked("Boss_CeilingPlunge", true, Enum.AnimationPriority.Action4, PERIOD, function(f: number): FramePose
		local flutter = math.sin(TWO_PI * (f / PERIOD))
		return {
			Torso = { -26, 12, 0, 0, 0.10, 0 },
			Head = { 22, -10, 0 },
			["Right Arm"] = { 132 + flutter * 3, -14, 28 },
			["Left Arm"] = { -36, 12, -30 },
			["Right Leg"] = { 54, 0, 8 },
			["Left Leg"] = { -24, 0, -8 },
			Handle = { 18, 12, -4 },
		}
	end)
end

-- HeroLand (99f = 1.65s: 0..24f deep 3-pt V2 crouch -> 24..60f smooth menacing rise -> 60..99f Iron Right Arm gesture "Looking for this?")
local function createHeroLand(): KeyframeSequence
	local TOTAL = 99
	local xs = { 0, 22, 60, 78, 99 }
	local es: { EaseName } = { "linear", "sine_inout", "cubic_out", "sine_inout" }

	local tPitch = { -38, -36, -5.5, 4, 2 }
	local tYaw = { -18, -16, -12, -18, -16 }
	local tPy = { -1.18, -1.14, -0.08, -0.04, -0.06 }

	local rArmX = { 18, 20, 16, 94, 88 }
	local rArmY = { -10, -10, 6, 8, 6 }
	local rArmZ = { 22, 22, 18, 14, 14 }

	local lArmX = { 66, 64, 18, 10, 12 }
	local lArmZ = { -20, -20, -14, -16, -16 }

	local rLegX = { 74, 72, -8, -6, -8 }
	local lLegX = { -42, -40, 10, 10, 10 }

	return buildBaked("Boss_HeroLand", false, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		local yaw = evalEased(xs, tYaw, es, f)
		return {
			Torso = { pitch, yaw, 0, 0, evalEased(xs, tPy, es, f), 0 },
			Head = { -pitch * 0.72, -yaw * 0.85, 0 },
			["Right Arm"] = { evalEased(xs, rArmX, es, f), evalEased(xs, rArmY, es, f), evalEased(xs, rArmZ, es, f) },
			["Left Arm"] = { evalEased(xs, lArmX, es, f), 6, evalEased(xs, lArmZ, es, f) },
			["Right Leg"] = { evalEased(xs, rLegX, es, f), -yaw * 0.65, 8 },
			["Left Leg"] = { evalEased(xs, lLegX, es, f), -yaw * 0.65, -8 },
			Handle = { 14, 24, -6 },
		}
	end)
end

-- GateSealSlam (47f = 0.78s: raises Iron Right Arm -> slams Arena Gate shut!)
local function createGateSealSlam(): KeyframeSequence
	local TOTAL = 47
	local xs = { 0, 18, 28, 38, 47 }
	local es: { EaseName } = { "quad_out", "cubic_in", "cubic_out", "sine_inout" }
	local tPitch = { 0, 14, -30, -22, -5.5 }
	local tYaw = { -14, -24, 26, 18, -12 }
	local rArmX = { 24, 158, 42, 34, 16 }
	local rArmZ = { 16, 20, 8, 12, 18 }
	return buildBaked("Boss_GateSealSlam", false, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		local yaw = evalEased(xs, tYaw, es, f)
		return {
			Torso = { pitch, yaw, 0, 0, -0.10 - 0.25 * math.max(0, -pitch / 30), 0 },
			Head = { -pitch * 0.5, -yaw * 0.8, 0 },
			["Right Arm"] = { evalEased(xs, rArmX, es, f), 0, evalEased(xs, rArmZ, es, f) },
			["Left Arm"] = { -16, 0, -22 },
			["Right Leg"] = { -10 - pitch * 0.6, -yaw * 0.6, 7 },
			["Left Leg"] = { 12 - pitch * 0.6, -yaw * 0.6, -7 },
			Handle = { 12, 20, -4 },
		}
	end)
end

-- EscapeKneel (78f = 1.30s: kneels on one knee glaring at player before launching skyward!)
local function createEscapeKneel(): KeyframeSequence
	local TOTAL = 78
	local xs = { 0, 16, 62, 78 }
	local es: { EaseName } = { "cubic_out", "sine_inout", "quad_in" }
	local tPitch = { -5.5, -30, -28, -42 }
	local tPy = { -0.08, -1.02, -0.98, -1.24 }
	return buildBaked("Boss_EscapeKneel", false, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		return {
			Torso = { pitch, -14, 0, 0, evalEased(xs, tPy, es, f), 0 },
			Head = { -pitch * 0.78, 14, 0 },
			["Right Arm"] = { 24, -12, 22 },
			["Left Arm"] = { 54, 12, -20 },
			["Right Leg"] = { 66, 0, 10 },
			["Left Leg"] = { -38, 0, -10 },
			Handle = { 12, 22, -6 },
		}
	end)
end

-- EscapeJump (looped explosive upward leap straight back up through ceiling breach hole!)
local function createEscapeJump(): KeyframeSequence
	local PERIOD = 20
	return buildBaked("Boss_EscapeJump", true, Enum.AnimationPriority.Action4, PERIOD, function(_f: number): FramePose
		return {
			Torso = { 14, 6, 0, 0, 0.16, 0 },
			Head = { -22, 0, 0 },
			["Right Arm"] = { 146, -8, 18 },
			["Left Arm"] = { 134, 8, -18 },
			["Right Leg"] = { -26, 0, 6 },
			["Left Leg"] = { 42, 0, -6 },
			Handle = { 18, 14, -4 },
		}
	end)
end

local BUILDERS: { [string]: () -> KeyframeSequence } = {
	Idle = createIdle,
	Run = createRun,
	GreatswordCombo1 = createCombo1,
	GreatswordCombo2 = createCombo2,
	GreatswordCombo3 = createCombo3,
	IronGripOverhead = createOverhead,
	SansBarrage = createSansBarrage,
	IronGroundSlam = createGroundSlam,
	FrontRoll = function() return createRollClip("Boss_FrontRoll", false) end,
	BackRoll = function() return createRollClip("Boss_BackRoll", true) end,
	SideDashL = function() return createSideDashClip("left") end,
	SideDashR = function() return createSideDashClip("right") end,
	ParryRecoil = createParryRecoil,
	Staggered = createStaggered,
	CeilingPlunge = createCeilingPlunge,
	HeroLand = createHeroLand,
	GateSealSlam = createGateSealSlam,
	EscapeKneel = createEscapeKneel,
	EscapeJump = createEscapeJump,
}

local cache: { [string]: KeyframeSequence } = {}

local R6BossClips = {}

R6BossClips.Names = {
	"Idle",
	"Run",
	"GreatswordCombo1",
	"GreatswordCombo2",
	"GreatswordCombo3",
	"IronGripOverhead",
	"SansBarrage",
	"IronGroundSlam",
	"FrontRoll",
	"BackRoll",
	"SideDashL",
	"SideDashR",
	"ParryRecoil",
	"Staggered",
	"CeilingPlunge",
	"HeroLand",
	"GateSealSlam",
	"EscapeKneel",
	"EscapeJump",
}

R6BossClips.Looped = {
	Idle = true,
	Run = true,
	Staggered = true,
	CeilingPlunge = true,
	EscapeJump = true,
} :: { [string]: boolean }

function R6BossClips.Get(name: string): KeyframeSequence
	local existing = cache[name]
	if existing then
		return existing
	end
	local fn = BUILDERS[name] or BUILDERS.Idle
	local built = fn()
	cache[name] = built
	return built
end

return R6BossClips
