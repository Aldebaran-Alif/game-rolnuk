--!strict
-- Smooth 60 FPS craft-eased R6 Player Combat animations (Pilgrammed video-matched, method by fwjelaa):
--   Wooden Sword (full 6-joint + Handle wrist Motor6D articulation + TrailOn/TrailOff markers):
--     Sword_Idle (neutral legs with a quiet close sword hold), Sword_Carry (compact stride sway),
--     Sword_Draw (reach over the shoulder and pull to ready),
--     Sword_Combo1/2/3 (smooth flowing arcs + wrist whip), Sword_Aerial,
--     Sword_HeavySpin (straight-back coil + level horizontal 360+ whirlwind + cross-chest finish),
--     Sword_Block, Sword_ParrySuccess
--   Unarmed: Unarmed_Block (Pilgrammed X-guard), Unarmed_ParrySuccess
--   Magic Branch: Branch_Idle, Branch_Carry, Branch_Cast1/2, Branch_HeavyCast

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
	partialJoints: { [string]: boolean }?,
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
		if partialJoints and not partialJoints.Torso then
			torsoPose.Weight = 0
		else
			torsoPose.Weight = 1
			torsoPose.CFrame = poseTransform("Torso", pose.Torso or { 0, 0, 0, 0, 0, 0 })
			torsoPose.EasingStyle = Enum.PoseEasingStyle.Linear
			torsoPose.EasingDirection = Enum.PoseEasingDirection.InOut
		end
		torsoPose.Parent = rootPose

		local rightArmPose: Pose? = nil
		for _, childJoint in CHILD_JOINTS do
			if partialJoints and not partialJoints[childJoint] then
				if childJoint == "Right Arm" and pose.Handle then
					local stub = Instance.new("Pose")
					stub.Name = "Right Arm"
					stub.Weight = 0
					stub.Parent = torsoPose
					rightArmPose = stub
				end
				continue
			end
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

		if pose.Handle and (not partialJoints or partialJoints.Handle) then
			local parentArm = rightArmPose
			if not parentArm then
				local stub = Instance.new("Pose")
				stub.Name = "Right Arm"
				stub.Weight = 0
				stub.Parent = torsoPose
				parentArm = stub
			end
			local hp = Instance.new("Pose")
			hp.Name = "Handle"
			hp.Weight = 1
			hp.CFrame = poseTransform("Handle", pose.Handle)
			hp.EasingStyle = Enum.PoseEasingStyle.Linear
			hp.EasingDirection = Enum.PoseEasingDirection.InOut
			hp.Parent = parentArm
		end
	end
	return ks
end

-- ================================================================ 0a. Sword_Idle (120f looped, restrained ordinary-sword stance)
-- Keep the legs straight and close; only the arms and blade have a very small idle breath.
local function createSwordIdle(): KeyframeSequence
	local PERIOD = 120
	local mask: { [string]: boolean } = {
		["Right Arm"] = true,
		["Left Arm"] = true,
		Handle = true,
	}
	return buildBaked("Sword_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wArm = math.sin(TWO_PI * ((f - 5) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 10) / PERIOD))
		return {
			["Right Arm"] = { 8 + 0.8 * wArm, -2, -5 + 0.4 * wArm },
			-- Sweep the left arm inward across the chest instead of lifting it toward the camera.
			["Left Arm"] = { 12 - 0.8 * wArm, 0, 48 + 0.8 * wArm },
			-- A relaxed, slightly angled low carry instead of a straight-down blade.
			Handle = { -10 + 1.0 * wWrist, 24 + 0.8 * wWrist, -3 },
		}
	end, mask)
end

local function createGreatswordIdle(): KeyframeSequence
	local PERIOD = 96
	return buildBaked("Greatsword_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wArm = math.sin(TWO_PI * ((f - 5) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 10) / PERIOD))
		local pitch = -4.2 - 1.5 * wBody
		local yaw = -14 + 2.4 * wBody
		return {
			Torso = { pitch, yaw, 1.2 * wBody, 0, -0.09 - 0.032 * wBody, 0 },
			Head = { 4.2 + 1.3 * wBody, -yaw * 0.85, -0.8 * wBody },
			["Right Arm"] = { 71 + 1.1 * wArm, 0, 0, 0, 0.06, 0 },
			["Left Arm"] = { 28 - 2.6 * wArm, 8, -22 - 2.0 * wArm },
			["Right Leg"] = { -8 - pitch * 0.7, -yaw * 0.75, 5.5 },
			["Left Leg"] = { 10 - pitch * 0.7, -yaw * 0.75, -5.5 },
			-- Shoulder carry, blade angled back.
			Handle = { 86 + 0.65 * wWrist, 0, 0, 0, -0.14, -0.45 },
		}
	end)
end

-- ================================================================ 0b. Sword_Carry (50f looped, Action priority arms + Handle)
-- Match the stride with a guarded left arm and a steadier sword arm held low at the right side.
local function createSwordCarry(): KeyframeSequence
	local PERIOD = 50
	local mask: { [string]: boolean } = { ["Right Arm"] = true, ["Left Arm"] = true, Handle = true }
	return buildBaked("Sword_Carry", true, Enum.AnimationPriority.Action, PERIOD, function(f: number): FramePose
		local wArm = math.sin(TWO_PI * (f / PERIOD))
		local wLeft = math.sin(TWO_PI * ((f - PERIOD * 0.5) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 6) / PERIOD))
		return {
			["Right Arm"] = { 5 + 1.2 * wArm, 1, 1 + 0.5 * wArm },
			["Left Arm"] = { 48 + 2.5 * wLeft, -10, -17 - 1.0 * wLeft },
			Handle = { -18 + 1.5 * wWrist, 18 + 1.8 * wWrist, -2 },
		}
	end, mask)
end

-- ================================================================ 0c. Sword_Draw (96f one-shot, matched to the supplied R6 reference)
-- Reach behind, bring the blade upright by the shoulder, sweep across, then settle into carry.
local function createSwordDraw(): KeyframeSequence
	local TOTAL = 96
	local mask: { [string]: boolean } = { ["Right Arm"] = true, ["Left Arm"] = true, Handle = true }
	local xs = { 0, 20, 36, 48, 60, 72, 84, 96 }
	local eases: { EaseName } = { "sine_inout", "quad_out", "sine_inout", "quad_out", "sine_inout", "quad_out", "sine_inout" }
	local rX = { 3, 14, 70, 46, 67, 38, 10, 7 }
	local rY = { 1, -5, -10, -2, -8, 0, 4, 3 }
	local rZ = { 8, 18, 34, 24, 32, 22, 12, 10 }
	local lX = { 16, 18, 12, 25, 21, 24, 16, 16 }
	local lZ = { -12, -14, -9, -18, -15, -18, -12, -12 }
	local hX = { -18, -8, 78, 8, 55, -2, -18, -18 }
	local hY = { 18, 14, -20, -4, -10, 8, 18, 18 }
	local hZ = { -2, 0, 4, 10, 2, 2, -2, -2 }
	local hPX = { 0, 0, -0.12, -0.10, -0.06, -0.02, 0, 0 }
	local hPY = { 0, 0, -0.10, -0.08, -0.04, -0.02, 0, 0 }
	local hPZ = { 0, 0, 0.16, 0.12, 0.08, 0.04, 0, 0 }
	return buildBaked("Sword_Draw", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		return {
			["Right Arm"] = {
				evalEased(xs, rX, eases, f),
				evalEased(xs, rY, eases, f),
				evalEased(xs, rZ, eases, f),
			},
			["Left Arm"] = {
				evalEased(xs, lX, eases, f),
				1,
				evalEased(xs, lZ, eases, f),
			},
			Handle = {
				evalEased(xs, hX, eases, f),
				evalEased(xs, hY, eases, f),
				evalEased(xs, hZ, eases, f),
				evalEased(xs, hPX, eases, f),
				evalEased(xs, hPY, eases, f),
				evalEased(xs, hPZ, eases, f),
			},
		}
	end, mask, { { frame = 36, name = "RevealSword" } })
end

-- ================================================================ 1. Sword_Combo1 (27f = 0.450s, strike at f12 = 0.20s)
-- Snappy Forehand Right -> Left slash: coiled right wind-up (f0-f7) -> blazing 5-frame whip (f7-f12)
-- -> wide overshoot follow-through (f12-f17) -> clean recovery (f17-f27)!
local function createCombo1(): KeyframeSequence
	local TOTAL = 27
	local bX = { 0, 5, 7, 12, 16, 21, 27 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -4.2, 4, -4, -20, -18, -11, -4.2 }
	local tYaw = { -14, -62, -46, 44, 56, 36, -14 }
	local tRoll = { 0, 10, 4, -12, -13, -6, 0 }
	local tPy = { -0.09, -0.03, -0.09, -0.25, -0.23, -0.15, -0.09 }
	local tPz = { 0, 0.20, 0.06, -0.40, -0.34, -0.16, 0 }

	-- Arm coils wide-right then whips flat across chest at shoulder height
	local rArmX = { 10, 94, 96, 88, 92, 66, 10 }
	local rArmY = { 6, -18, -8, 28, 34, 20, 6 }
	local rArmZ = { 18, 74, 52, -48, -66, -40, 18 }

	local lX = { 0, 6, 8, 13, 17, 22, 27 }
	local lArmX = { 28, 58, 42, -28, -36, -8, 28 }
	local lArmZ = { -22, -4, -12, -38, -40, -28, -22 }

	local rLegX = { -8, -18, -10, 30, 28, 14, -8 }
	local lLegX = { 10, 20, 14, -24, -22, -8, 10 }

	-- Handle lags behind in anticipation (-44), whips flat past arm on strike (+36), overshoots (+60)
	local hX = { 0, 2, 6, 8, 12, 16, 21, 27 }
	local hE: { EaseName } = { "linear", "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { 6, -24, -80, -88, -90, -78, -36, 6 }
	local hRy = { 36, 14, -44, -34, 36, 60, 46, 36 }
	local hRz = { -6, 4, 14, 6, -26, -32, -16, -6 }

	local markers: { MarkerDef } = {
		{ frame = 7, name = "TrailOn" },
		{ frame = 12, name = "Hit", value = "1" },
		{ frame = 17, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo1", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 4.2 - pitch * 0.45, -yaw * 0.82, -roll * 0.4 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 8, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.65, -yaw * 0.65, 6 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.65, -yaw * 0.65, -6 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 2. Sword_Combo2 (27f = 0.450s, strike at f12 = 0.20s)
-- Explosive Backhand Return Slash Left -> Wide Right: carries seamlessly from Combo1's left follow-through!
local function createCombo2(): KeyframeSequence
	local TOTAL = 27
	local bX = { 0, 5, 7, 12, 16, 21, 27 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -16, -20, -18, -14, -12, -8, -4.2 }
	local tYaw = { 46, 64, 40, -48, -62, -42, -14 }
	local tRoll = { -10, -14, -6, 12, 14, 6, 0 }
	local tPy = { -0.18, -0.22, -0.20, -0.24, -0.21, -0.14, -0.09 }
	local tPz = { -0.16, 0.06, -0.02, -0.42, -0.35, -0.18, 0 }

	local rArmX = { 86, 104, 98, 84, 80, 52, 10 }
	local rArmY = { 28, 38, 18, -26, -32, -10, 6 }
	local rArmZ = { -54, -70, -44, 58, 78, 50, 18 }

	local lX = { 0, 6, 8, 13, 17, 22, 27 }
	local lArmX = { -24, -12, 12, 56, 62, 42, 28 }
	local lArmZ = { -34, -38, -32, -24, -28, -24, -22 }

	local rLegX = { 22, 14, 2, -26, -28, -16, -8 }
	local lLegX = { -16, 10, 18, 34, 32, 18, 10 }

	local hX = { 0, 2, 6, 8, 12, 16, 21, 27 }
	local hE: { EaseName } = { "linear", "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -70, -72, -80, -88, -90, -84, -36, 6 }
	local hRy = { 54, 58, 64, 44, -42, -58, -8, 36 }
	local hRz = { -24, -26, -28, -14, 28, 36, 14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 7, name = "TrailOn" },
		{ frame = 12, name = "Hit", value = "2" },
		{ frame = 17, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo2", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 4.2 - pitch * 0.45, -yaw * 0.82, -roll * 0.4 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 8, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.65, -yaw * 0.65, 6 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.65, -yaw * 0.65, -6 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 3. Sword_Combo3 (35f = 0.583s, strike at f14 = 0.233s)
-- Heavy Lunging Diagonal Finisher Cleave: dramatic overhead coil -> crushing 5-frame plunging slam
-- -> weighty impact recoil hold -> heroic recovery!
local function createCombo3(): KeyframeSequence
	local TOTAL = 35
	local bX = { 0, 7, 9, 14, 19, 25, 35 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -10, 14, 4, -30, -26, -14, -4.2 }
	local tYaw = { -48, -60, -24, 48, 58, 28, -14 }
	local tRoll = { 10, 14, 4, -16, -15, -6, 0 }
	local tPy = { -0.16, 0.08, -0.06, -0.36, -0.32, -0.18, -0.09 }
	local tPz = { -0.12, 0.26, 0.02, -0.54, -0.46, -0.20, 0 }

	local rArmX = { 76, 162, 134, 24, 16, 22, 10 }
	local rArmY = { -16, -24, -8, 34, 38, 18, 6 }
	local rArmZ = { 56, 40, 22, -50, -60, -16, 18 }

	local lX = { 0, 8, 10, 15, 20, 26, 35 }
	local lArmX = { 46, 92, 54, -38, -44, -2, 28 }
	local lArmZ = { -22, -4, -14, -38, -36, -26, -22 }

	local rLegX = { -18, -26, -8, 40, 36, 14, -8 }
	local lLegX = { 22, 30, 14, -30, -26, -4, 10 }

	local hX = { 0, 2, 8, 10, 14, 19, 26, 35 }
	local hE: { EaseName } = { "linear", "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -70, -56, -8, -58, -94, -84, -34, 6 }
	local hRy = { -26, -30, -36, -14, 42, 58, 44, 36 }
	local hRz = { 18, 16, 16, 0, -28, -34, -16, -6 }

	local markers: { MarkerDef } = {
		{ frame = 9, name = "TrailOn" },
		{ frame = 14, name = "Hit", value = "3" },
		{ frame = 19, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo3", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 4.5 - pitch * 0.45, -yaw * 0.80, -roll * 0.45 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 8, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.65, -yaw * 0.65, 7 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.65, -yaw * 0.65, -7 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 4. Sword_Aerial (30f = 0.50s, strike at f11 = 0.183s)
local function createAerial(): KeyframeSequence
	local TOTAL = 30
	local bX = { 0, 5, 7, 11, 16, 22, 30 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { 0, 16, 8, -28, -24, -10, -4.2 }
	local tYaw = { -12, -50, -28, 46, 54, 16, -14 }
	local tRoll = { 0, -12, -5, 14, 12, 4, 0 }
	local tPy = { 0, 0.18, 0.12, -0.08, -0.12, -0.04, -0.06 }
	local tPz = { 0, 0.20, 0.06, -0.38, -0.30, -0.10, 0 }

	local rArmX = { 30, 160, 126, -8, -16, 10, 10 }
	local rArmY = { 10, -22, -6, 32, 36, 16, 6 }
	local rArmZ = { 22, 48, 28, -46, -52, 4, 18 }

	local lX = { 0, 6, 8, 12, 17, 23, 30 }
	local lArmX = { 30, 84, 48, -36, -40, 12, 28 }
	local lArmZ = { -20, -40, -30, -36, -30, -24, -22 }

	local rLegX = { 18, 52, 32, -28, -20, 10, -8 }
	local lLegX = { -14, -32, -12, 42, 32, -8, 10 }

	local hX = { 0, 5, 8, 11, 16, 23, 30 }
	local hE: { EaseName } = { "quad_out", "cubic_in", "quad_out", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { 6, -10, -56, -94, -84, -28, 6 }
	local hRy = { 34, -28, -12, 38, 48, 38, 36 }
	local hRz = { -6, 14, 4, -28, -30, -14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 6, name = "TrailOn" },
		{ frame = 11, name = "Hit", value = "aerial" },
		{ frame = 16, name = "TrailOff" },
	}

	return buildBaked("Sword_Aerial", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 5 - pitch * 0.45, -yaw * 0.78, -roll * 0.5 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 8, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.4, -yaw * 0.4, 7 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.4, -yaw * 0.4, -7 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 5. Sword_HeavySpin (58f = 0.967s, Pilgrammed Video-Matched!)
-- Taut coiled windup aligned to yellow Heavy Star Glint (f0-f12 = 0.20s) -> blazing level horizontal whirlwind
-- -> dramatic cross-chest brake & smooth heroic recovery!
local function createHeavySpin(): KeyframeSequence
	local TOTAL = 58
	local bX = { 0, 5, 12, 18, 25, 31, 37, 43, 50, 58 }
	local bE: { EaseName } = {
		"quad_out",   -- 0 -> 5: snappy coil into deep straight-back tension
		"sine_inout", -- 5 -> 12: taut anticipation hold synced with yellow Heavy glint!
		"quad_in",    -- 12 -> 18: explosive launch into spin
		"linear",     -- 18 -> 25: peak whirlwind sweep
		"linear",     -- 25 -> 31: continuous horizontal spin
		"linear",     -- 31 -> 37: front finisher cross-slash!
		"cubic_out",  -- 37 -> 43: punchy follow-through brake across left shoulder
		"sine_inout", -- 43 -> 50: alive breathing settle
		"sine_inout", -- 50 -> 58: smooth glide back down into Sword_Idle
	}

	local tPitch = { -4.2, -12, -15, -11, -9, -12, -22, -17, -10, -4.2 }
	local tYaw = { -14, -84, -96, 36, 168, 294, 386, 394, 374, 346 }
	local tRoll = { 0, 10, 12, -12, -14, -14, -12, -7, -3, 0 }
	local tPy = { -0.09, -0.20, -0.24, -0.16, -0.13, -0.16, -0.26, -0.22, -0.15, -0.09 }
	local tPz = { 0, 0.18, 0.24, -0.18, -0.12, -0.16, -0.38, -0.30, -0.14, 0 }

	-- rx stays ~86 deg from coil -> spin -> finisher so blade sweeps in a level shoulder-height plane!
	local rArmX = { 10, 80, 86, 86, 86, 88, 98, 110, 64, 10 }
	local rArmY = { 6, 0, 0, 4, 6, 14, 24, 30, 18, 6 }
	local rArmZ = { 18, 134, 148, 110, 94, 52, -48, -68, -24, 18 }

	local lX = { 0, 6, 12, 18, 25, 31, 38, 44, 50, 58 }
	local lArmX = { 28, 38, 46, 84, 86, 84, -22, -28, 6, 28 }
	local lArmZ = { -22, -54, -64, -88, -90, -84, -48, -44, -30, -22 }

	local rLegX = { -8, -16, -22, 20, -14, 22, 30, 22, 6, -8 }
	local lLegX = { 10, 20, 26, -18, 18, -18, -24, -16, 0, 10 }

	local headYaw = { 12, 62, 72, 10, 0, -4, -18, -24, -12, 12 }
	local legYaw = { 10, 46, 56, 8, 0, -2, -16, -20, -8, 10 }

	local hX = { 0, 5, 12, 18, 25, 31, 36, 43, 50, 58 }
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
	local hRx = { 6, -84, -88, -98, -90, -86, -68, -28, -10, 6 }
	local hRy = { 36, 4, 0, -10, -6, 8, 42, 64, 48, 36 }
	local hRz = { -6, 0, 0, 6, 2, -6, -20, -26, -14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 12, name = "TrailOn" },
		{ frame = 16, name = "Hit", value = "spin1" },
		{ frame = 26, name = "Hit", value = "spin2" },
		{ frame = 37, name = "Hit", value = "spin3" },
		{ frame = 43, name = "TrailOff" },
	}

	return buildBaked("Sword_HeavySpin", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		local hYaw = evalEased(bX, headYaw, bE, f)
		local lYaw = evalEased(bX, legYaw, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 5 - pitch * 0.42, hYaw, -roll * 0.45 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 4, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.55, lYaw, 7 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.55, lYaw, -7 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 6. Sword_Block (48f looped, firm defensive guard)
local function createBlock(): KeyframeSequence
	local PERIOD = 48
	return buildBaked("Sword_Block", true, Enum.AnimationPriority.Action, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wBlade = math.sin(TWO_PI * ((f - 6) / PERIOD))
		local pitch = -13 - 1.5 * wBody
		local yaw = 20
		return {
			Torso = { pitch, yaw, 3.5, 0, -0.22 - 0.025 * wBody, 0.06 },
			Head = { 11, -yaw * 0.85, -3.0 },
			["Right Arm"] = { 108 + 2.2 * wBody, 14, -38 },
			["Left Arm"] = { 86 - 2.0 * wBody, -12, 28 },
			["Right Leg"] = { -14 - pitch * 0.6, -yaw * 0.7, 9.5 },
			["Left Leg"] = { 20 - pitch * 0.6, -yaw * 0.7, -9.5 },
			Handle = { -24 + 2.2 * wBlade, 60 + 1.8 * wBlade, -16 },
		}
	end)
end

-- ================================================================ 6b. Sword_ParryStart (16f = 0.267s, Action2)
-- Snappy parry intercept flourish when pressing F during active Parry Window:
--   f0-f2: quick coil dip -> f2-f6: crisp upward-forward blade intercept snap -> f6-f16: settles right into Sword_Block!
local function createParryStart(): KeyframeSequence
	local TOTAL = 16
	local bX = { 0, 2, 6, 11, 16 }
	local bE: { EaseName } = { "quad_in", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -6, -10, -18, -15, -13 }
	local tYaw = { -6, 6, 30, 24, 20 }
	local tPy = { -0.10, -0.18, -0.26, -0.24, -0.22 }
	local tPz = { 0, 0.04, -0.14, 0.02, 0.06 }

	local rArmX = { 48, 72, 126, 114, 108 }
	local rArmY = { 8, 12, 22, 16, 14 }
	local rArmZ = { 10, -16, -50, -42, -38 }
	local lArmX = { 36, 56, 102, 92, 86 }
	local lArmZ = { -18, 6, 36, 30, 28 }

	local rLegX = { -8, -12, -20, -16, -14 }
	local lLegX = { 10, 14, 26, 22, 20 }

	local hX = { 0, 2, 6, 11, 16 }
	local hRx = { 0, -12, -40, -28, -24 }
	local hRy = { 38, 48, 72, 64, 60 }
	local hRz = { -6, -12, -24, -18, -16 }

	return buildBaked("Sword_ParryStart", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		return {
			Torso = { pitch, yaw, 4.5, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 11 - (pitch + 13) * 0.4, -yaw * 0.85, -3.5 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), -12, evalEased(bX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.6, -yaw * 0.7, 9.5 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.6, -yaw * 0.7, -9.5 },
			Handle = {
				evalEased(hX, hRx, bE, f),
				evalEased(hX, hRy, bE, f),
				evalEased(hX, hRz, bE, f),
			},
		}
	end)
end

-- ================================================================ 7. Sword_ParrySuccess (22f = 0.367s, Action4)
-- Explosive outward deflect counter-whip on Perfect Parry:
--   Contact snap (f0-f3) -> violent outward sword deflection & proud chest counter-step (f3-f9) -> crisp idle settle!
local function createParrySuccess(): KeyframeSequence
	local TOTAL = 22
	local bX = { 0, 3, 8, 14, 22 }
	local bE: { EaseName } = { "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -16, 12, 2, -6, -4.2 }
	local tYaw = { 26, -50, -56, -28, -14 }
	local tPy = { -0.24, -0.02, -0.10, -0.09, -0.09 }
	local tPz = { -0.06, -0.32, -0.24, -0.10, 0 }

	local rArmX = { 120, 132, 114, 48, 10 }
	local rArmY = { 18, -26, -18, 2, 6 }
	local rArmZ = { -46, 68, 76, 36, 18 }
	local lArmX = { 96, -28, -32, 10, 28 }
	local lArmZ = { 34, -40, -34, -24, -22 }

	local rLegX = { -18, 28, 22, 4, -8 }
	local lLegX = { 24, -22, -16, 0, 10 }

	local hX = { 0, 3, 8, 15, 22 }
	local hRx = { -36, -64, -52, -18, 6 }
	local hRy = { 68, -44, -50, 16, 36 }
	local hRz = { -22, 28, 22, -4, -6 }

	return buildBaked("Sword_ParrySuccess", false, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		return {
			Torso = { pitch, yaw, -yaw * 0.22, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 8 - pitch * 0.4, -yaw * 0.85, 0 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), 6, evalEased(bX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.6, -yaw * 0.7, 7 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.6, -yaw * 0.7, -7 },
			Handle = {
				evalEased(hX, hRx, bE, f),
				evalEased(hX, hRy, bE, f),
				evalEased(hX, hRz, bE, f),
			},
		}
	end)
end

-- ================================================================ 8. Branch_Idle (96 frames looped, relaxed Pilgrammed mage stance)
local function createBranchIdle(): KeyframeSequence
	local PERIOD = 96
	return buildBaked("Branch_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local w = math.sin(TWO_PI * (f / PERIOD))
		local pitch = -3 - 1.2 * w
		local yaw = -12 + 2.0 * w
		return {
			Torso = { pitch, yaw, 0, 0, -0.06 - 0.03 * w, 0 },
			Head = { 3 + 1.0 * w, -yaw * 0.85, 0 },
			["Right Arm"] = { 38 + 3.5 * w, 18, 22 + 2.0 * w },
			["Left Arm"] = { 24 - 2.5 * w, 10, -18 - 1.5 * w },
			["Right Leg"] = { -6 - pitch * 0.7, -yaw * 0.7, 5 },
			["Left Leg"] = { 8 - pitch * 0.7, -yaw * 0.7, -5 },
		}
	end)
end

-- ================================================================ 9. Branch_Carry (40 frames looped, Action priority right-arm while moving)
local function createBranchCarry(): KeyframeSequence
	local PERIOD = 40
	local mask: { [string]: boolean } = { ["Right Arm"] = true }
	return buildBaked("Branch_Carry", true, Enum.AnimationPriority.Action, PERIOD, function(f: number): FramePose
		local w = math.sin(TWO_PI * (f / PERIOD))
		return {
			["Right Arm"] = { 34 + 7 * w, 14, 22 + 3 * w },
		}
	end, mask)
end

-- ================================================================ 10. Branch_Cast1/2 (24 frames = 0.40s, snappy spell flick)
local function createBranchCast(mirror: boolean): KeyframeSequence
	local TOTAL = 24
	local xs = { 0, 4, 8, 13, 24 }
	local s = if mirror then -1 else 1

	local tPitch = { -3, 4, -14, -10, -3 }
	local tYaw = { -12, -32 * s, 28 * s, 16 * s, -12 }
	local tPy = { -0.06, -0.04, -0.14, -0.10, -0.06 }
	local tPz = { 0, 0.10, -0.22, -0.12, 0 }

	local rArmX = { 38, 118, 86, 62, 38 }
	local rArmZ = { 22, 36 * s, -24 * s, -6 * s, 22 }
	local lArmX = { 24, 42, -14, 8, 24 }
	local lArmZ = { -18, -10, -24, -20, -18 }

	local name = if mirror then "Branch_Cast2" else "Branch_Cast1"
	return buildBaked(name, false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, tPitch, f)
		local yaw = evalMonotoneScalar(xs, tYaw, f)
		return {
			Torso = { pitch, yaw, -yaw * 0.15, 0, evalMonotoneScalar(xs, tPy, f), evalMonotoneScalar(xs, tPz, f) },
			Head = { 4 - pitch * 0.4, -yaw * 0.82, 0 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, f), 12, evalMonotoneScalar(xs, rArmZ, f) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, f), 0, evalMonotoneScalar(xs, lArmZ, f) },
			["Right Leg"] = { -6 - pitch * 0.6, -yaw * 0.65, 5 },
			["Left Leg"] = { 8 - pitch * 0.6, -yaw * 0.65, -5 },
		}
	end)
end

-- ================================================================ 11. Branch_HeavyCast (36 frames = 0.60s, heavy orb summon thrust)
local function createBranchHeavyCast(): KeyframeSequence
	local TOTAL = 36
	local xs = { 0, 6, 11, 16, 24, 36 }

	local tPitch = { -3, 10, -18, -14, -8, -3 }
	local tYaw = { -12, -36, 26, 22, 6, -12 }
	local tPy = { -0.06, -0.02, -0.20, -0.16, -0.10, -0.06 }
	local tPz = { 0, 0.22, -0.34, -0.24, -0.08, 0 }

	local rArmX = { 38, 152, 98, 92, 64, 38 }
	local rArmZ = { 22, 24, -8, -4, 14, 22 }
	local lArmX = { 24, 110, 82, 68, 42, 24 }
	local lArmZ = { -18, 18, -22, -20, -18, -18 }

	return buildBaked("Branch_HeavyCast", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, tPitch, f)
		local yaw = evalMonotoneScalar(xs, tYaw, f)
		return {
			Torso = { pitch, yaw, -yaw * 0.16, 0, evalMonotoneScalar(xs, tPy, f), evalMonotoneScalar(xs, tPz, f) },
			Head = { 4 - pitch * 0.45, -yaw * 0.80, 0 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, f), 10, evalMonotoneScalar(xs, rArmZ, f) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, f), 0, evalMonotoneScalar(xs, lArmZ, f) },
			["Right Leg"] = { -10 - pitch * 0.6, -yaw * 0.65, 7 },
			["Left Leg"] = { 16 - pitch * 0.6, -yaw * 0.65, -7 },
		}
	end)
end

-- ================================================================ 12. Unarmed_Block (24 frames looped, Pilgrammed X-guard)
local function createUnarmedBlock(): KeyframeSequence
	local PERIOD = 24
	return buildBaked("Unarmed_Block", true, Enum.AnimationPriority.Action, PERIOD, function(f: number): FramePose
		local w = math.sin(TWO_PI * (f / PERIOD))
		local pitch = -10 - 1.4 * w
		return {
			Torso = { pitch, 0, 0, 0, -0.18 - 0.02 * w, 0.04 },
			Head = { 4 + 1.0 * w, 0, 0 },
			["Right Arm"] = { 108 + 2.0 * w, 24, -48 },
			["Left Arm"] = { 102 - 2.0 * w, -24, 48 },
			["Right Leg"] = { -12 - pitch * 0.6, 0, 8 },
			["Left Leg"] = { 16 - pitch * 0.6, 0, -8 },
		}
	end)
end

-- ================================================================ 12b. Unarmed_ParryStart (16f = 0.267s, Action2)
-- Snappy crossed-forearm intercept snap settling smoothly right into Unarmed_Block!
local function createUnarmedParryStart(): KeyframeSequence
	local TOTAL = 16
	local bX = { 0, 2, 6, 11, 16 }
	local bE: { EaseName } = { "quad_in", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -4, -8, -16, -12, -10 }
	local tPy = { -0.08, -0.14, -0.24, -0.20, -0.18 }
	local tPz = { 0, 0.04, -0.14, 0, 0.04 }

	local rArmX = { 44, 68, 126, 114, 108 }
	local rArmZ = { -12, -26, -58, -52, -48 }
	local lArmX = { 40, 64, 120, 108, 102 }
	local lArmZ = { 12, 26, 58, 52, 48 }

	local rLegX = { -8, -10, -18, -14, -12 }
	local lLegX = { 10, 12, 22, 18, 16 }

	return buildBaked("Unarmed_ParryStart", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		return {
			Torso = { pitch, 0, 0, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 4 - (pitch + 10) * 0.4, 0, 0 },
			["Right Arm"] = { evalEased(bX, rArmX, bE, f), 26, evalEased(bX, rArmZ, bE, f) },
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), -26, evalEased(bX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.6, 0, 8.5 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.6, 0, -8.5 },
		}
	end)
end

-- ================================================================ 13. Unarmed_ParrySuccess (22 frames = 0.367s, double-arm deflect)
local function createUnarmedParrySuccess(): KeyframeSequence
	local TOTAL = 22
	local xs = { 0, 4, 9, 15, 22 }

	local tPitch = { -10, 8, 2, -4, 0 }
	local tYaw = { 0, -14, -10, -4, 0 }
	local tPy = { -0.18, -0.04, -0.08, -0.06, 0 }
	local tPz = { 0.04, -0.24, -0.18, -0.06, 0 }

	local rArmX = { 108, 96, 82, 42, 0 }
	local rArmZ = { -48, 66, 72, 28, 0 }
	local lArmX = { 102, 92, 78, 38, 0 }
	local lArmZ = { 48, -66, -72, -28, 0 }

	local rLegX = { -12, 22, 16, 6, 0 }
	local lLegX = { 16, -18, -12, -4, 0 }

	return buildBaked("Unarmed_ParrySuccess", false, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local pitch = evalMonotoneScalar(xs, tPitch, f)
		local yaw = evalMonotoneScalar(xs, tYaw, f)
		return {
			Torso = { pitch, yaw, -yaw * 0.15, 0, evalMonotoneScalar(xs, tPy, f), evalMonotoneScalar(xs, tPz, f) },
			Head = { 4 - pitch * 0.4, -yaw * 0.75, 0 },
			["Right Arm"] = { evalMonotoneScalar(xs, rArmX, f), 0, evalMonotoneScalar(xs, rArmZ, f) },
			["Left Arm"] = { evalMonotoneScalar(xs, lArmX, f), 0, evalMonotoneScalar(xs, lArmZ, f) },
			["Right Leg"] = { evalMonotoneScalar(xs, rLegX, f) - pitch * 0.5, -yaw * 0.6, 8 },
			["Left Leg"] = { evalMonotoneScalar(xs, lLegX, f) - pitch * 0.5, -yaw * 0.6, -8 },
		}
	end)
end

-- ================================================================ 12. Consume_Drink (58f upper-body R6 Potion Drink — Blender verified, method by fwjelaa)
local UPPER_CONSUME_JOINTS: { [string]: boolean } = {
	Torso = true,
	Head = true,
	["Right Arm"] = true,
	["Left Arm"] = true,
}

local function createConsumeDrink(): KeyframeSequence
	local TOTAL = 58
	local xs = { 0, 11, 21, 27, 33, 40, 46, TOTAL }
	local eases: { EaseName } = { "cubic_out", "sine_inout", "sine_inout", "sine_inout", "cubic_out", "sine_inout", "sine_inout" }

	-- Gentle torso lean/twist so walk/run blends cleanly underneath while head & arm sell the double-gulp
	local tPitch = { 0, -3, 8, 6, 10, 2, -3, 0 }
	local tYaw = { 0, 14, 18, 15, 20, 10, 6, 0 }
	local hPitch = { 0, -6, 24, 17, 28, 4, -6, 0 }
	local hRoll = { 0, 0, 4, 2, 5, 0, -2, 0 }
	local rArmX = { 26, 102, 134, 124, 140, 88, 46, 26 }
	local rArmZ = { 10, -8, -10, -8, -9, 14, 10, 10 }
	local lArmX = { 6, 76, -12, -8, -16, 2, 12, 6 }
	local lArmZ = { -10, 24, -24, -20, -26, -18, -14, -10 }

	local ks = buildBaked("Consume_Drink", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		local yaw = evalEased(xs, tYaw, eases, f)
		return {
			Torso = { evalEased(xs, tPitch, eases, f), yaw, 0, 0, 0, 0 },
			Head = { evalEased(xs, hPitch, eases, f), -yaw * 0.5, evalEased(xs, hRoll, eases, f) },
			["Right Arm"] = { evalEased(xs, rArmX, eases, f), 0, evalEased(xs, rArmZ, eases, f) },
			["Left Arm"] = { evalEased(xs, lArmX, eases, f), 0, evalEased(xs, lArmZ, eases, f) },
		}
	end, UPPER_CONSUME_JOINTS, {
		{ frame = 10, name = "Sfx", value = "Drink_Uncork" },
		{ frame = 20, name = "Vfx", value = "Drink_Gulp" },
		{ frame = 20, name = "Sfx", value = "Drink_Gulp" },
		{ frame = 32, name = "Vfx", value = "Drink_HealBurst" },
	})
	ks:SetAttribute("KitUpper", true)
	return ks
end

-- ================================================================ 13. Consume_Eat / Consume_EatLeft (60f upper-body R6 Apple/Food Eat — Blender verified)
local function createConsumeEat(useLeftHand: boolean): KeyframeSequence
	local TOTAL = 60
	local xs = { 0, 9, 15, 23, 28, 34, 43, 51, TOTAL }
	local eases: { EaseName } = {
		"cubic_out",
		"cubic_in",
		"cubic_out",
		"sine_inout",
		"cubic_in",
		"cubic_out",
		"sine_inout",
		"cubic_out",
	}

	-- Bite 1 (f15) -> chew pull-away (f23) -> big Bite 2 (f34) -> happy swallow (f43); mirrored for Left Arm when holding a weapon
	local s = if useLeftHand then -1 else 1
	local tPitch = { 0, -3, -7, -2, -4, -8, 3, -2, 0 }
	local tYaw = { 0, 15, 18, 10, 15, 20, 6, 2, 0 }
	local hPitch = { 0, 4, -20, 10, -6, -22, 12, -3, 0 }
	local hRoll = { 0, 0, 7, -5, 3, -8, 2, 0, 0 }
	local eatArmX = { 14, 108, 122, 68, 98, 126, 46, 24, 14 }
	local eatArmZ = { 12, -14, -14, 4, -10, -14, 18, 14, 12 }
	local offArmX = { 6, 12, 16, 6, 10, 18, 4, 6, 6 }
	local offArmZ = { -10, -20, -22, -14, -18, -24, -14, -12, -10 }

	local clipName = if useLeftHand then "Consume_EatLeft" else "Consume_Eat"
	-- When eating with Left Arm while holding a weapon in Right Arm, leave Right Arm unkeyed so weapon idle stays intact!
	local joints: { [string]: boolean } = if useLeftHand
		then { Torso = true, Head = true, ["Left Arm"] = true }
		else UPPER_CONSUME_JOINTS

	local ks = buildBaked(clipName, false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		local yaw = evalEased(xs, tYaw, eases, f) * s
		local eaX = evalEased(xs, eatArmX, eases, f)
		local eaZ = evalEased(xs, eatArmZ, eases, f) * s
		local oaX = evalEased(xs, offArmX, eases, f)
		local oaZ = evalEased(xs, offArmZ, eases, f) * s

		local pose: FramePose = {
			Torso = { evalEased(xs, tPitch, eases, f), yaw, 0, 0, 0, 0 },
			Head = { evalEased(xs, hPitch, eases, f), -yaw * 0.5, evalEased(xs, hRoll, eases, f) * s },
		}
		if useLeftHand then
			pose["Left Arm"] = { eaX, 0, eaZ }
		else
			pose["Right Arm"] = { eaX, 0, eaZ }
			pose["Left Arm"] = { oaX, 0, oaZ }
		end
		return pose
	end, joints, {
		{ frame = 15, name = "Vfx", value = "Eat_Crunch1" },
		{ frame = 15, name = "Sfx", value = "Eat_Crunch" },
		{ frame = 34, name = "Vfx", value = "Eat_Crunch2" },
		{ frame = 34, name = "Sfx", value = "Eat_Crunch" },
		{ frame = 34, name = "Vfx", value = "Eat_HealBurst" },
	})
	ks:SetAttribute("KitUpper", true)
	return ks
end

export type CombatClipName =
	"Sword_Idle"
	| "Greatsword_Idle"
	| "Sword_Carry"
	| "Sword_Draw"
	| "Sword_Combo1"
	| "Sword_Combo2"
	| "Sword_Combo3"
	| "Sword_Aerial"
	| "Sword_HeavySpin"
	| "Sword_Block"
	| "Sword_ParryStart"
	| "Sword_ParrySuccess"
	| "Unarmed_Block"
	| "Unarmed_ParryStart"
	| "Unarmed_ParrySuccess"
	| "Branch_Idle"
	| "Branch_Carry"
	| "Branch_Cast1"
	| "Branch_Cast2"
	| "Branch_HeavyCast"
	| "Consume_Drink"
	| "Consume_Eat"
	| "Consume_EatLeft"

local R6CombatClips = {}
local cache: { [CombatClipName]: KeyframeSequence } = {}

local function getFolder(): Folder
	local folder = script.Parent:FindFirstChild("CombatAnimations")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "CombatAnimations"
	newFolder.Parent = script.Parent
	return newFolder
end

function R6CombatClips.Get(name: CombatClipName): KeyframeSequence
	local existing = cache[name]
	if existing then
		return existing
	end
	local ks: KeyframeSequence
	if name == "Sword_Idle" then
		ks = createSwordIdle()
	elseif name == "Greatsword_Idle" then
		ks = createGreatswordIdle()
	elseif name == "Sword_Carry" then
		ks = createSwordCarry()
	elseif name == "Sword_Draw" then
		ks = createSwordDraw()
	elseif name == "Sword_Combo1" then
		ks = createCombo1()
	elseif name == "Sword_Combo2" then
		ks = createCombo2()
	elseif name == "Sword_Combo3" then
		ks = createCombo3()
	elseif name == "Sword_Aerial" then
		ks = createAerial()
	elseif name == "Sword_HeavySpin" then
		ks = createHeavySpin()
	elseif name == "Sword_Block" then
		ks = createBlock()
	elseif name == "Sword_ParryStart" then
		ks = createParryStart()
	elseif name == "Sword_ParrySuccess" then
		ks = createParrySuccess()
	elseif name == "Unarmed_Block" then
		ks = createUnarmedBlock()
	elseif name == "Unarmed_ParryStart" then
		ks = createUnarmedParryStart()
	elseif name == "Unarmed_ParrySuccess" then
		ks = createUnarmedParrySuccess()
	elseif name == "Branch_Idle" then
		ks = createBranchIdle()
	elseif name == "Branch_Carry" then
		ks = createBranchCarry()
	elseif name == "Branch_Cast1" then
		ks = createBranchCast(false)
	elseif name == "Branch_Cast2" then
		ks = createBranchCast(true)
	elseif name == "Consume_Drink" then
		ks = createConsumeDrink()
	elseif name == "Consume_Eat" then
		ks = createConsumeEat(false)
	elseif name == "Consume_EatLeft" then
		ks = createConsumeEat(true)
	else
		ks = createBranchHeavyCast()
	end
	ks.Parent = getFolder()
	cache[name] = ks
	return ks
end

function R6CombatClips.PreloadAll()
	R6CombatClips.Get("Sword_Idle")
	R6CombatClips.Get("Sword_Carry")
	R6CombatClips.Get("Sword_Combo1")
	R6CombatClips.Get("Sword_Combo2")
	R6CombatClips.Get("Sword_Combo3")
	R6CombatClips.Get("Sword_Aerial")
	R6CombatClips.Get("Sword_HeavySpin")
	R6CombatClips.Get("Sword_Block")
	R6CombatClips.Get("Sword_ParryStart")
	R6CombatClips.Get("Sword_ParrySuccess")
	R6CombatClips.Get("Unarmed_Block")
	R6CombatClips.Get("Unarmed_ParryStart")
	R6CombatClips.Get("Unarmed_ParrySuccess")
	R6CombatClips.Get("Branch_Idle")
	R6CombatClips.Get("Branch_Carry")
	R6CombatClips.Get("Branch_Cast1")
	R6CombatClips.Get("Branch_Cast2")
	R6CombatClips.Get("Branch_HeavyCast")
	R6CombatClips.Get("Consume_Drink")
	R6CombatClips.Get("Consume_Eat")
	R6CombatClips.Get("Consume_EatLeft")
end

-- Load-time self-check: confirm upper-body consumable clips carry KitUpper & expected markers
do
	local dKs = createConsumeDrink()
	local eKs = createConsumeEat(false)
	assert(dKs:GetAttribute("KitUpper") == true and eKs:GetAttribute("KitUpper") == true, "Consume clips must carry KitUpper=true")
	assert(#dKs:GetKeyframes() == 59 and #eKs:GetKeyframes() == 61, "Unexpected consume clip frame counts")
	dKs:Destroy()
	eKs:Destroy()
end

return R6CombatClips
