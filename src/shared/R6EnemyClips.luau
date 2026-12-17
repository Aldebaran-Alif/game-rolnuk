--!strict
-- Smooth 60 FPS craft-eased R6 Enemy animations (Thief with Wooden Sword, method by fwjelaa):
-- Matches player's fluid Pilgrammed sword choreography: forward-up diagonal idle hold,
-- chest-level flowing M1 1-2-3 arcs, level-plane horizontal Whirlwind SpinSlash, and TrailOn/TrailOff markers!
--   Thief_Idle, Thief_Run, Thief_Combo1 (f23), Thief_Combo2 (f16), Thief_Combo3 (f22),
--   Thief_SpinSlash (f37/f48/f59), Thief_Stagger, Thief_HitFlinch.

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

-- ================================================================ 1. Thief_Idle (84f looped, relaxed bandit sword stance)
-- Matches player Sword_Idle: blade extends FORWARD & slightly UP (+14 deg above flat), angled diagonally inward!
local function createThiefIdle(): KeyframeSequence
	local PERIOD = 84
	return buildBaked("Thief_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wArm = math.sin(TWO_PI * ((f - 5) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 9) / PERIOD))
		local pitch = -7.5 - 1.8 * wBody
		local yaw = -14 + 2.4 * wBody
		return {
			Torso = { pitch, yaw, 1.2 * wBody, 0, -0.11 - 0.035 * wBody, 0 },
			Head = { 7.5 + 1.5 * wBody, -yaw * 0.85, -0.8 * wBody },
			["Right Arm"] = { 10 + 3.0 * wArm, 6 + 1.5 * wArm, 16 + 2.0 * wArm },
			["Left Arm"] = { 26 - 2.6 * wArm, 6, -18 - 1.8 * wArm },
			["Right Leg"] = { -9 - pitch * 0.8, -yaw * 0.78, 7 },
			["Left Leg"] = { 12 - pitch * 0.8, -yaw * 0.78, -7 },
			Handle = { 6 + 3.0 * wWrist, 36 + 2.2 * wWrist, -6 },
		}
	end)
end

-- ================================================================ 2. Thief_Run (28f looped, steady agile chase carrying blade level)
local function createThiefRun(): KeyframeSequence
	local PERIOD = 28
	local LEAN = -11
	return buildBaked("Thief_Run", true, Enum.AnimationPriority.Movement, PERIOD, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local thetaWrist = TWO_PI * ((f - 3) / PERIOD)
		local s = math.sin(theta)
		local sw = math.sin(thetaWrist)
		local bob = -0.09 + 0.08 * math.cos(2 * theta)
		return {
			Torso = { LEAN, 0, 0, 0, bob, -0.05 },
			Head = { 9.5, 0, 0 },
			["Right Arm"] = { -14 - LEAN + 10 * s, 8, 20 + 3 * s },
			["Left Arm"] = { 48 * s - LEAN, 0, -10 },
			["Right Leg"] = { 48 * s - LEAN, 0, 2.5 },
			["Left Leg"] = { -48 * s - LEAN, 0, -2.5 },
			-- Level forward-trailing blade angle while running (clear of floor)
			Handle = { -12 + 7 * sw, 18 + 5 * sw, -4 },
		}
	end)
end

-- ================================================================ 3. Thief_Combo1 (35f = 0.583s, strike at f23 = 0.383s)
-- Fluid Forehand Slash (Right -> Left) with readable coil, horizontal chest arc & wrist whip!
local function createCombo1(): KeyframeSequence
	local TOTAL = 35
	local bX = { 0, 8, 17, 20, 23, 27, 35 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "quad_in", "linear", "cubic_out", "sine_inout" }

	local tPitch = { -7.5, -2, 2, -6, -20, -18, -14 }
	local tYaw = { -14, -42, -56, -24, 36, 48, 38 }
	local tRoll = { 0, 6, 10, 2, -10, -12, -8 }
	local tPy = { -0.11, -0.07, -0.05, -0.12, -0.24, -0.22, -0.16 }
	local tPz = { 0, 0.12, 0.22, 0.02, -0.34, -0.30, -0.14 }

	local rArmX = { 10, 82, 92, 90, 86, 90, 84 }
	local rArmY = { 6, -12, -18, -4, 24, 30, 26 }
	local rArmZ = { 16, 48, 64, 30, -38, -58, -48 }

	local lX = { 0, 9, 18, 21, 24, 28, 35 }
	local lArmX = { 26, 48, 58, 34, -24, -30, -20 }
	local lArmZ = { -18, -8, -4, -14, -34, -34, -28 }

	local rLegX = { -9, -14, -18, -6, 28, 24, 18 }
	local lLegX = { 12, 16, 20, 12, -18, -16, -10 }

	local hX = { 0, 3, 10, 18, 20, 23, 27, 35 }
	local hE: { EaseName } = { "linear", "quad_out", "sine_inout", "quad_in", "linear", "cubic_out", "sine_inout" }
	local hRx = { 6, -18, -68, -78, -86, -88, -76, -66 }
	local hRy = { 36, 20, -32, -38, -22, 26, 52, 46 }
	local hRz = { -6, 2, 10, 14, 4, -22, -28, -22 }

	local markers: { MarkerDef } = {
		{ frame = 18, name = "TrailOn" },
		{ frame = 23, name = "Hit", value = "1" },
		{ frame = 28, name = "TrailOff" },
	}

	return buildBaked("Thief_Combo1", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 7.5 - pitch * 0.42, -yaw * 0.80, -roll * 0.4 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.72, -yaw * 0.72, 7 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.72, -yaw * 0.72, -7 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, markers)
end

-- ================================================================ 4. Thief_Combo2 (31f = 0.517s, strike at f16 = 0.267s)
-- Fluid Backhand Return Slash Left -> Wide Right!
local function createCombo2(): KeyframeSequence
	local TOTAL = 31
	local bX = { 0, 7, 12, 14, 16, 21, 31 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "quad_in", "linear", "cubic_out", "sine_inout" }

	local tPitch = { -14, -18, -22, -18, -16, -14, -10 }
	local tYaw = { 38, 52, 60, 18, -42, -56, -42 }
	local tRoll = { -8, -10, -12, -4, 10, 12, 8 }
	local tPy = { -0.16, -0.20, -0.24, -0.20, -0.18, -0.16, -0.12 }
	local tPz = { -0.14, -0.02, 0.08, -0.06, -0.36, -0.30, -0.12 }

	local rArmX = { 84, 96, 104, 94, 86, 82, 74 }
	local rArmY = { 26, 32, 36, 10, -22, -28, -14 }
	local rArmZ = { -48, -60, -66, -22, 48, 70, 52 }

	local lX = { 0, 8, 13, 15, 17, 22, 31 }
	local lArmX = { -20, -12, -6, 16, 50, 56, 42 }
	local lArmZ = { -28, -32, -36, -28, -22, -26, -20 }

	local rLegX = { 18, 12, 8, -4, -22, -24, -16 }
	local lLegX = { -10, 10, 18, 22, 32, 28, 20 }

	local hX = { 0, 2, 8, 13, 14, 16, 21, 31 }
	local hE: { EaseName } = { "linear", "quad_out", "sine_inout", "quad_in", "linear", "cubic_out", "sine_inout" }
	local hRx = { -66, -66, -74, -84, -86, -88, -82, -68 }
	local hRy = { 46, 50, 54, 58, 34, -32, -52, -22 }
	local hRz = { -22, -22, -24, -26, -10, 24, 32, 16 }

	local markers: { MarkerDef } = {
		{ frame = 12, name = "TrailOn" },
		{ frame = 16, name = "Hit", value = "2" },
		{ frame = 22, name = "TrailOff" },
	}

	return buildBaked("Thief_Combo2", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 8.5 - pitch * 0.42, -yaw * 0.80, -roll * 0.4 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.72, -yaw * 0.72, 7 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.72, -yaw * 0.72, -7 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, markers)
end

-- ================================================================ 5. Thief_Combo3 (50f = 0.833s, strike at f22 = 0.367s)
-- Lunging Diagonal Finisher Cleave with smooth curved recovery back to forward-up Thief_Idle!
local function createCombo3(): KeyframeSequence
	local TOTAL = 50
	local bX = { 0, 9, 17, 20, 22, 27, 37, 50 }
	local bE: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -10, 4, 12, 0, -28, -26, -15, -7.5 }
	local tYaw = { -42, -50, -54, -16, 42, 52, 24, -14 }
	local tRoll = { 8, 10, 12, 2, -14, -14, -6, 0 }
	local tPy = { -0.12, 0.00, 0.08, -0.10, -0.34, -0.30, -0.18, -0.11 }
	local tPz = { -0.12, 0.12, 0.24, -0.04, -0.50, -0.44, -0.18, 0 }

	local rArmX = { 74, 138, 156, 122, 30, 20, 22, 10 }
	local rArmY = { -14, -20, -24, -6, 30, 34, 16, 6 }
	local rArmZ = { 52, 38, 32, 16, -42, -52, -14, 16 }

	local lX = { 0, 10, 18, 21, 23, 28, 38, 50 }
	local lArmX = { 42, 74, 88, 44, -32, -38, -2, 26 }
	local lArmZ = { -20, -10, -4, -16, -34, -32, -24, -18 }

	local rLegX = { -16, -20, -24, -6, 38, 32, 10, -9 }
	local lLegX = { 20, 24, 28, 12, -28, -22, 0, 12 }

	local hX = { 0, 3, 11, 18, 20, 22, 27, 38, 50 }
	local hE: { EaseName } = {
		"linear",
		"quad_out",
		"sine_inout",
		"cubic_in",
		"linear",
		"cubic_out",
		"sine_inout",
		"sine_inout",
	}
	local hRx = { -68, -56, -24, -14, -62, -92, -80, -32, 6 }
	local hRy = { -22, -26, -30, -32, -12, 36, 52, 42, 36 }
	local hRz = { 16, 14, 14, 14, 0, -26, -30, -14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 18, name = "TrailOn" },
		{ frame = 22, name = "Hit", value = "3" },
		{ frame = 28, name = "TrailOff" },
	}

	return buildBaked("Thief_Combo3", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 8.5 - pitch * 0.45, -yaw * 0.78, -roll * 0.45 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.70, -yaw * 0.70, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.70, -yaw * 0.70, -8 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, markers)
end

-- ================================================================ 6. Thief_SpinSlash (94f = 1.567s, Pilgrammed Video-Matched!)
-- Exact level-plane horizontal spin matching player Sword_HeavySpin, with clear 0.53s parry telegraph coil!
local function createSpinSlash(): KeyframeSequence
	local TOTAL = 94
	local bX = { 0, 12, 32, 39, 46, 53, 60, 68, 80, 94 }
	local bE: { EaseName } = {
		"quad_out",   -- 0 -> 12: crisp coil back
		"sine_inout", -- 12 -> 32: alive taut parryable telegraph
		"quad_in",    -- 32 -> 39: explosive launch
		"linear",     -- 39 -> 46: 180 deg horizontal whirlwind
		"linear",     -- 46 -> 53: 270 deg horizontal whirlwind
		"linear",     -- 53 -> 60: 360 deg + cross finisher
		"cubic_out",  -- 60 -> 68: follow-through onto left shoulder
		"sine_inout", -- 68 -> 80: alive breathing drift
		"sine_inout", -- 80 -> 94: smooth curved glide into forward-up idle
	}

	local tPitch = { -7.5, -13, -16, -12, -10, -13, -18, -16, -12, -7.5 }
	local tYaw = { -14, -74, -88, 32, 162, 286, 378, 386, 372, 346 }
	local tRoll = { 0, 8, 10, -10, -12, -12, -10, -6, -3, 0 }
	local tPy = { -0.11, -0.20, -0.24, -0.16, -0.14, -0.16, -0.24, -0.22, -0.15, -0.11 }
	local tPz = { 0, 0.14, 0.22, -0.16, -0.12, -0.16, -0.36, -0.28, -0.12, 0 }

	-- Keeps rx ~86 deg across coil + spin + finisher -> zero vertical dipping into ground!
	local rArmX = { 10, 78, 86, 86, 86, 88, 96, 108, 64, 10 }
	local rArmY = { 6, 0, 0, 4, 6, 12, 22, 28, 16, 6 }
	local rArmZ = { 16, 126, 144, 108, 92, 56, -42, -62, -22, 16 }

	local lX = { 0, 13, 32, 39, 46, 53, 61, 69, 81, 94 }
	local lArmX = { 26, 36, 42, 82, 84, 82, -18, -24, 6, 26 }
	local lArmZ = { -18, -50, -58, -84, -86, -80, -46, -42, -28, -18 }

	local rLegX = { -9, -15, -18, 20, -12, 22, 26, 20, 6, -9 }
	local lLegX = { 12, 18, 22, -18, 18, -18, -20, -14, 0, 12 }

	local headYaw = { 12, 58, 68, 8, 0, -4, -16, -22, -12, 12 }
	local legYaw = { 10, 44, 54, 6, 0, -2, -14, -18, -8, 10 }

	local hX = { 0, 12, 32, 38, 46, 53, 59, 68, 81, 94 }
	local hE: { EaseName } = {
		"quad_out",
		"sine_inout",
		"quad_in",
		"linear",
		"linear",
		"linear",
		"cubic_out",
		"sine_inout",
		"sine_inout",
	}
	local hRx = { 6, -84, -88, -98, -90, -86, -68, -28, -8, 6 }
	local hRy = { 36, 4, 0, -8, -4, 6, 38, 60, 46, 36 }
	local hRz = { -6, 0, 0, 4, 2, -6, -18, -24, -14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 32, name = "TrailOn" },
		{ frame = 37, name = "Hit", value = "spin1" },
		{ frame = 48, name = "Hit", value = "spin2" },
		{ frame = 59, name = "Hit", value = "spin3" },
		{ frame = 66, name = "TrailOff" },
	}

	return buildBaked("Thief_SpinSlash", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		local hYaw = evalEased(bX, headYaw, bE, f)
		local lYaw = evalEased(bX, legYaw, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 9 - pitch * 0.4, hYaw, -roll * 0.45 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 4, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.65, lYaw, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.65, lYaw, -8 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, markers)
end

-- ================================================================ 7. Thief_Stagger (60f looped, played at 0.5x on Parry!)
local function createThiefStagger(): KeyframeSequence
	local PERIOD = 60
	return buildBaked("Thief_Stagger", true, Enum.AnimationPriority.Action3, PERIOD, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local sway = math.sin(theta)
		local swayLag = math.sin(TWO_PI * ((f - 6) / PERIOD))
		local bob = math.cos(2 * theta)
		local pitch = 20 + 4 * bob
		local yaw = -24 + 14 * sway
		local roll = 10 * sway
		return {
			Torso = { pitch, yaw, roll, 0, -0.30 + 0.04 * bob, 0.22 },
			Head = { -22 - 4 * bob, -yaw * 0.4 + 12 * sway, -12 * sway },
			["Right Arm"] = { 12 + 8 * sway, -10, 62 + 8 * bob },
			["Left Arm"] = { 24 - 8 * sway, 0, -54 - 6 * bob },
			["Right Leg"] = { -16 - pitch * 0.5, -yaw * 0.6, 12 },
			["Left Leg"] = { 22 - pitch * 0.5, -yaw * 0.6, -12 },
			Handle = { -78 + 8 * swayLag, -24 + 10 * swayLag, 12 },
		}
	end)
end

-- ================================================================ 8. Thief_HitFlinch (16f = 0.267s, crisp hit recoil)
local function createThiefHitFlinch(): KeyframeSequence
	local TOTAL = 16
	local xs = { 0, 2, 6, 11, 16 }
	local es: { EaseName } = { "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -7.5, 14, 8, -2, -7.5 }
	local tYaw = { -14, -34, -28, -18, -14 }
	local tPz = { 0, 0.22, 0.14, 0.04, 0 }
	local headX = { 7.5, -16, -10, 4, 7.5 }
	local rArmX = { 10, 42, 32, 18, 10 }
	local rArmZ = { 16, 44, 34, 22, 16 }
	local lArmX = { 26, 48, 38, 30, 26 }
	local lArmZ = { -18, -38, -30, -22, -18 }
	local hRx = { 6, -34, -24, -4, 6 }
	local hRy = { 36, 12, 18, 28, 36 }

	return buildBaked("Thief_HitFlinch", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		local yaw = evalEased(xs, tYaw, es, f)
		return {
			Torso = { pitch, yaw, 0, 0, -0.15, evalEased(xs, tPz, es, f) },
			Head = { evalEased(xs, headX, es, f), -yaw * 0.7, 0 },
			["Right Arm"] = { evalEased(xs, rArmX, es, f), 6, evalEased(xs, rArmZ, es, f) },
			["Left Arm"] = { evalEased(xs, lArmX, es, f), 6, evalEased(xs, lArmZ, es, f) },
			["Right Leg"] = { -9 - pitch * 0.5, -yaw * 0.7, 7 },
			["Left Leg"] = { 12 - pitch * 0.5, -yaw * 0.7, -7 },
			Handle = { evalEased(xs, hRx, es, f), evalEased(xs, hRy, es, f), -6 },
		}
	end)
end

-- ================================================================ 9. Slime Animations (60 FPS bouncy Pilgrammed Prairie Slime)
local function createSlimeIdle(): KeyframeSequence
	local PERIOD = 72
	return buildBaked("Slime_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local w = math.sin(TWO_PI * (f / PERIOD))
		local w2 = math.sin(TWO_PI * ((f - 6) / PERIOD))
		return {
			Torso = { -2.5 * w, 0, 2.0 * w2, 0, -0.14 * w, 0 },
			Head = { 2.0 * w, 0, 0, 0, -0.08 * w, 0 },
		}
	end)
end

local function createSlimeRun(): KeyframeSequence
	local PERIOD = 28
	return buildBaked("Slime_Run", true, Enum.AnimationPriority.Movement, PERIOD, function(f: number): FramePose
		local u = f / PERIOD
		local hop = math.max(0, math.sin(math.pi * u))
		local squash = if u < 0.18 then -0.35 * math.sin(math.pi * (u / 0.18)) else 0
		local py = 1.05 * (hop ^ 0.85) + squash
		local pitch = -14 * math.sin(TWO_PI * u)
		return {
			Torso = { pitch, 0, 0, 0, py, -0.12 * hop },
			Head = { -pitch * 0.4, 0, 0, 0, py * 0.12, 0 },
		}
	end)
end

-- Slime_SlimeHop (47f = 0.783s, windup 0.34s = f20, hit 0.44s = f26)
local function createSlimeHop(): KeyframeSequence
	local TOTAL = 47
	local xs = { 0, 12, 20, 26, 33, 47 }
	local es: { EaseName } = { "quad_out", "sine_inout", "cubic_in", "cubic_out", "sine_inout" }
	local tPitch = { 0, 14, 18, -22, -8, 0 }
	local tPy = { 0, -0.52, -0.62, 0.95, -0.30, 0 }
	local tPz = { 0, 0.35, 0.42, -0.75, -0.20, 0 }
	return buildBaked("Slime_SlimeHop", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		return {
			Torso = { pitch, 0, 0, 0, evalEased(xs, tPy, es, f), evalEased(xs, tPz, es, f) },
			Head = { -pitch * 0.35, 0, 0 },
		}
	end)
end

-- Slime_SlimeJumpSlam (97f = 1.617s, windup 0.65s = f39, hit/slam 1.08s = f65)
-- Deep crouching coil -> soaring apex tilt -> devastating flat slam impact -> elastic jelly rebound!
local function createSlimeJumpSlam(): KeyframeSequence
	local TOTAL = 97
	local xs = { 0, 14, 39, 52, 62, 65, 72, 82, 97 }
	local es: { EaseName } = {
		"quad_out",
		"sine_inout", -- taut crouch windup synced with yellow ground telegraph!
		"quad_out",   -- launch up
		"sine_inout", -- apex lean forward
		"cubic_in",   -- plummet!
		"quad_out",   -- flat splat impact!
		"cubic_out",  -- bouncy elastic rebound
		"sine_inout", -- settle
	}
	local tPitch = { 0, 12, 20, -24, -36, 10, -8, 4, 0 }
	local tPy = { 0, -0.68, -0.82, 0.55, 0.20, -0.92, 0.24, -0.18, 0 }
	local tPz = { 0, 0.22, 0.30, -0.25, -0.35, -0.10, 0.05, 0, 0 }
	return buildBaked("Slime_SlimeJumpSlam", false, Enum.AnimationPriority.Action, TOTAL, function(f: number): FramePose
		local pitch = evalEased(xs, tPitch, es, f)
		return {
			Torso = { pitch, 0, 0, 0, evalEased(xs, tPy, es, f), evalEased(xs, tPz, es, f) },
			Head = { -pitch * 0.3, 0, 0 },
		}
	end)
end

local function createSlimeStagger(): KeyframeSequence
	local PERIOD = 48
	return buildBaked("Slime_Stagger", true, Enum.AnimationPriority.Action3, PERIOD, function(f: number): FramePose
		local theta = TWO_PI * (f / PERIOD)
		local wobble = math.sin(theta)
		return {
			Torso = { 16 + 5 * math.cos(2 * theta), 14 * wobble, 18 * wobble, 0, -0.62 + 0.06 * math.cos(2 * theta), 0.18 },
			Head = { -14, -12 * wobble, -12 * wobble },
		}
	end)
end

local function createSlimeHitFlinch(): KeyframeSequence
	local TOTAL = 16
	local xs = { 0, 3, 8, 16 }
	local es: { EaseName } = { "quad_out", "cubic_out", "sine_inout" }
	local tPitch = { 0, 22, 10, 0 }
	local tPy = { 0, -0.42, -0.16, 0 }
	local tPz = { 0, 0.32, 0.12, 0 }
	return buildBaked("Slime_HitFlinch", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		return {
			Torso = { evalEased(xs, tPitch, es, f), 0, 0, 0, evalEased(xs, tPy, es, f), evalEased(xs, tPz, es, f) },
			Head = { -evalEased(xs, tPitch, es, f) * 0.5, 0, 0 },
		}
	end)
end

-- ==================== ULTRAKILL FILTH-STYLE ARMLESS MINION CLIPS ====================
-- Hunched forward armless posture (Torso, Head, Left Leg, Right Leg; missing arms safely skipped by KeyframePlayer).
local function createFilthIdle(): KeyframeSequence
	local TOTAL = 60
	return buildBaked("Filth_Idle", true, Enum.AnimationPriority.Idle, TOTAL, function(f: number): FramePose
		local t = f / TOTAL
		local breath = math.sin(t * TWO_PI)
		local twitch = math.sin(t * TWO_PI * 2 + 0.6) * 2.5
		return {
			Torso = { -24 + breath * 2.5, twitch * 0.4, 0, 0, -0.22 + breath * 0.04, -0.10 },
			Head = { 22 - breath * 2.0, -twitch * 1.4, twitch * 0.5 },
			["Left Leg"] = { 12 - breath * 1.5, 4, -4 },
			["Right Leg"] = { -14 + breath * 1.5, -4, 4 },
		}
	end)
end

local function createFilthRun(): KeyframeSequence
	local TOTAL = 26
	return buildBaked("Filth_Run", true, Enum.AnimationPriority.Movement, TOTAL, function(f: number): FramePose
		local t = f / TOTAL
		local s = math.sin(t * TWO_PI)
		local bounce = math.abs(math.sin(t * TWO_PI))
		return {
			Torso = { -35 + bounce * 4.5, s * 6, 0, 0, -0.26 + bounce * 0.16, -0.18 },
			Head = { 30 - bounce * 3.5, -s * 5, 0 },
			["Right Leg"] = { s * 46, 0, 0 },
			["Left Leg"] = { -s * 46, 0, 0 },
		}
	end)
end

local function createFilthPounceWindup(): KeyframeSequence
	local TOTAL = 18
	local xs = { 0, 6, 14, 18 }
	local es: { EaseName } = { "quad_out", "sine_inout", "quad_in" }
	local tPitch = { -26, -46, -50, -44 }
	local tPy = { -0.22, -0.64, -0.74, -0.58 }
	local tPz = { -0.10, 0.22, 0.34, 0.20 }
	local hPitch = { 22, 34, 40, 36 }
	local lLeg = { 12, 34, 42, 32 }
	local rLeg = { -12, 26, 36, 26 }
	return buildBaked("Filth_PounceWindup", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		return {
			Torso = {
				evalEased(xs, tPitch, es, f),
				0,
				0,
				0,
				evalEased(xs, tPy, es, f),
				evalEased(xs, tPz, es, f),
			},
			Head = { evalEased(xs, hPitch, es, f), 0, 0 },
			["Left Leg"] = { evalEased(xs, lLeg, es, f), 0, -5 },
			["Right Leg"] = { evalEased(xs, rLeg, es, f), 0, 5 },
		}
	end)
end

local function createFilthPounceLeap(): KeyframeSequence
	local TOTAL = 22
	local xs = { 0, 4, 12, 18, 22 }
	local es: { EaseName } = { "cubic_out", "sine_inout", "quad_in", "quad_out" }
	local tPitch = { -44, -64, -66, -54, -40 }
	local tPy = { -0.40, 0.56, 0.62, 0.14, -0.26 }
	local tPz = { 0.16, -0.34, -0.44, -0.28, -0.12 }
	local hPitch = { 34, 52, 56, 40, 26 }
	local lLeg = { 26, -44, -48, -24, 6 }
	local rLeg = { 20, -34, -40, -16, -6 }
	return buildBaked("Filth_PounceLeap", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		return {
			Torso = {
				evalEased(xs, tPitch, es, f),
				0,
				0,
				0,
				evalEased(xs, tPy, es, f),
				evalEased(xs, tPz, es, f),
			},
			Head = { evalEased(xs, hPitch, es, f), 0, 0 },
			["Left Leg"] = { evalEased(xs, lLeg, es, f), 0, -4 },
			["Right Leg"] = { evalEased(xs, rLeg, es, f), 0, 4 },
		}
	end)
end

local function createFilthPounceRecover(): KeyframeSequence
	local TOTAL = 40
	local xs = { 0, 7, 22, 32, 40 }
	local es: { EaseName } = { "quad_out", "sine_inout", "quad_out", "sine_inout" }
	local tPitch = { -46, -58, -52, -34, -24 }
	local tPy = { -0.26, -0.62, -0.54, -0.32, -0.22 }
	local tPz = { -0.18, -0.30, -0.18, -0.10, -0.10 }
	local hPitch = { 28, 12, 16, 20, 22 }
	local hYaw = { 0, -14, 14, -6, 0 }
	local lLeg = { -16, 26, 22, 14, 12 }
	local rLeg = { 12, -24, -18, -14, -14 }
	return buildBaked("Filth_PounceRecover", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		return {
			Torso = {
				evalEased(xs, tPitch, es, f),
				0,
				0,
				0,
				evalEased(xs, tPy, es, f),
				evalEased(xs, tPz, es, f),
			},
			Head = { evalEased(xs, hPitch, es, f), evalEased(xs, hYaw, es, f), 0 },
			["Left Leg"] = { evalEased(xs, lLeg, es, f), 0, -5 },
			["Right Leg"] = { evalEased(xs, rLeg, es, f), 0, 5 },
		}
	end)
end

local function createFilthStagger(): KeyframeSequence
	local TOTAL = 48
	return buildBaked("Filth_Stagger", true, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local t = f / TOTAL
		local sway = math.sin(t * TWO_PI)
		return {
			Torso = { 10 + math.sin(t * TWO_PI * 2) * 4, sway * 10, sway * 8, 0, -0.30, 0.14 },
			Head = { -16, -sway * 16, -sway * 10 },
			["Left Leg"] = { 16, 0, -8 },
			["Right Leg"] = { -12, 0, 8 },
		}
	end)
end

local function createFilthHitFlinch(): KeyframeSequence
	local TOTAL = 16
	local xs = { 0, 3, 9, 16 }
	local es: { EaseName } = { "quad_out", "cubic_out", "sine_inout" }
	local tPitch = { -24, 16, -6, -24 }
	local tPy = { -0.22, -0.34, -0.26, -0.22 }
	local tPz = { -0.10, 0.28, 0.08, -0.10 }
	return buildBaked("Filth_HitFlinch", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		return {
			Torso = { evalEased(xs, tPitch, es, f), 0, 0, 0, evalEased(xs, tPy, es, f), evalEased(xs, tPz, es, f) },
			Head = { -evalEased(xs, tPitch, es, f) * 0.6, 0, 0 },
			["Left Leg"] = { 12, 0, -4 },
			["Right Leg"] = { -12, 0, 4 },
		}
	end)
end

export type EnemyClipName =
	"Thief_Idle"
	| "Thief_Run"
	| "Thief_Combo1"
	| "Thief_Combo2"
	| "Thief_Combo3"
	| "Thief_SpinSlash"
	| "Thief_Stagger"
	| "Thief_HitFlinch"
	| "Slime_Idle"
	| "Slime_Run"
	| "Slime_SlimeHop"
	| "Slime_SlimeJumpSlam"
	| "Slime_Stagger"
	| "Slime_HitFlinch"
	| "Filth_Idle"
	| "Filth_Run"
	| "Filth_PounceWindup"
	| "Filth_PounceLeap"
	| "Filth_PounceRecover"
	| "Filth_Stagger"
	| "Filth_HitFlinch"

local R6EnemyClips = {}
local cache: { [EnemyClipName]: KeyframeSequence } = {}

local function getFolder(): Folder
	local folder = script.Parent:FindFirstChild("EnemyAnimations")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "EnemyAnimations"
	newFolder.Parent = script.Parent
	return newFolder
end

function R6EnemyClips.Get(name: EnemyClipName): KeyframeSequence
	local existing = cache[name]
	if existing then
		return existing
	end
	local ks: KeyframeSequence
	if name == "Thief_Idle" then
		ks = createThiefIdle()
	elseif name == "Thief_Run" then
		ks = createThiefRun()
	elseif name == "Thief_Combo1" then
		ks = createCombo1()
	elseif name == "Thief_Combo2" then
		ks = createCombo2()
	elseif name == "Thief_Combo3" then
		ks = createCombo3()
	elseif name == "Thief_SpinSlash" then
		ks = createSpinSlash()
	elseif name == "Thief_Stagger" then
		ks = createThiefStagger()
	elseif name == "Thief_HitFlinch" then
		ks = createThiefHitFlinch()
	elseif name == "Slime_Idle" then
		ks = createSlimeIdle()
	elseif name == "Slime_Run" then
		ks = createSlimeRun()
	elseif name == "Slime_SlimeHop" then
		ks = createSlimeHop()
	elseif name == "Slime_SlimeJumpSlam" then
		ks = createSlimeJumpSlam()
	elseif name == "Slime_Stagger" then
		ks = createSlimeStagger()
	elseif name == "Filth_Idle" then
		ks = createFilthIdle()
	elseif name == "Filth_Run" then
		ks = createFilthRun()
	elseif name == "Filth_PounceWindup" then
		ks = createFilthPounceWindup()
	elseif name == "Filth_PounceLeap" then
		ks = createFilthPounceLeap()
	elseif name == "Filth_PounceRecover" then
		ks = createFilthPounceRecover()
	elseif name == "Filth_Stagger" then
		ks = createFilthStagger()
	elseif name == "Filth_HitFlinch" then
		ks = createFilthHitFlinch()
	else
		ks = createSlimeHitFlinch()
	end
	ks.Parent = getFolder()
	cache[name] = ks
	return ks
end

function R6EnemyClips.PreloadAll()
	R6EnemyClips.Get("Thief_Idle")
	R6EnemyClips.Get("Thief_Run")
	R6EnemyClips.Get("Thief_Combo1")
	R6EnemyClips.Get("Thief_Combo2")
	R6EnemyClips.Get("Thief_Combo3")
	R6EnemyClips.Get("Thief_SpinSlash")
	R6EnemyClips.Get("Thief_Stagger")
	R6EnemyClips.Get("Thief_HitFlinch")
	R6EnemyClips.Get("Slime_Idle")
	R6EnemyClips.Get("Slime_Run")
	R6EnemyClips.Get("Slime_SlimeHop")
	R6EnemyClips.Get("Slime_SlimeJumpSlam")
	R6EnemyClips.Get("Slime_Stagger")
	R6EnemyClips.Get("Slime_HitFlinch")
	R6EnemyClips.Get("Filth_Idle")
	R6EnemyClips.Get("Filth_Run")
	R6EnemyClips.Get("Filth_PounceWindup")
	R6EnemyClips.Get("Filth_PounceLeap")
	R6EnemyClips.Get("Filth_PounceRecover")
	R6EnemyClips.Get("Filth_Stagger")
	R6EnemyClips.Get("Filth_HitFlinch")
end

return R6EnemyClips
