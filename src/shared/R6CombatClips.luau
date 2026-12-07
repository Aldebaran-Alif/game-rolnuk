--!strict
-- Smooth 60 FPS craft-eased R6 Player Combat animations (Pilgrammed video-matched, method by fwjelaa):
--   Wooden Sword (full 6-joint + Handle wrist Motor6D articulation + TrailOn/TrailOff markers):
--     Sword_Idle (video-matched forward-up diagonal hold), Sword_Carry (fluid stride sway),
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

-- ================================================================ 0a. Sword_Idle (96f looped, Pilgrammed video-matched!)
-- Matches user video (0.20s top, 4.40s/6.20s side, 8.30s back):
--   Right arm hangs relaxed at side (rx=+8, rz=+16); sword extends FORWARD & slightly UP (+14 deg above horizontal)
--   angled diagonally inward (~36 deg across front), overlapping +5f arm & +10f wrist breath!
local function createSwordIdle(): KeyframeSequence
	local PERIOD = 96
	return buildBaked("Sword_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wArm = math.sin(TWO_PI * ((f - 5) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 10) / PERIOD))
		local pitch = -3.5 - 1.4 * wBody
		local yaw = -12 + 2.2 * wBody
		return {
			Torso = { pitch, yaw, 1.0 * wBody, 0, -0.07 - 0.03 * wBody, 0 },
			Head = { 3.5 + 1.2 * wBody, -yaw * 0.85, -0.7 * wBody },
			["Right Arm"] = { 8 + 2.6 * wArm, 6 + 1.5 * wArm, 16 + 2.0 * wArm },
			["Left Arm"] = { 24 - 2.4 * wArm, 6, -18 - 1.8 * wArm },
			["Right Leg"] = { -7 - pitch * 0.7, -yaw * 0.75, 5 },
			["Left Leg"] = { 9 - pitch * 0.7, -yaw * 0.75, -5 },
			-- +rx pitches -Z (blade) UPWARD above horizontal (+6 + arm +8 = ~+14 deg above flat!)
			Handle = { 6 + 2.8 * wWrist, 36 + 2.0 * wWrist, -6 },
		}
	end)
end

-- ================================================================ 0b. Sword_Carry (48f looped, Right Arm + Handle stride sway)
-- Fluid carry while walking/running: blade stays forward/level (never stabbing ground) with soft wrist sway!
local function createSwordCarry(): KeyframeSequence
	local PERIOD = 48
	local mask: { [string]: boolean } = { ["Right Arm"] = true, Handle = true }
	return buildBaked("Sword_Carry", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wArm = math.sin(TWO_PI * (f / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 6) / PERIOD))
		return {
			["Right Arm"] = { -6 + 8 * wArm, 8, 18 + 3 * wArm },
			Handle = { 8 + 5 * wWrist, 26 + 4 * wWrist, -4 },
		}
	end, mask)
end

-- ================================================================ 1. Sword_Combo1 (28f = 0.467s, strike at f12 = 0.20s)
-- Fluid Forehand Right -> Left slash: quick shoulder coil -> horizontal-diagonal arc at chest height -> soft left settle!
local function createCombo1(): KeyframeSequence
	local TOTAL = 28
	local bX = { 0, 5, 8, 12, 16, 21, 28 }
	local bE: { EaseName } = { "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -3.5, 2, -6, -18, -16, -11, -3.5 }
	local tYaw = { -12, -52, -26, 36, 48, 34, -12 }
	local tRoll = { 0, 8, 2, -10, -11, -6, 0 }
	local tPy = { -0.07, -0.04, -0.10, -0.22, -0.20, -0.14, -0.07 }
	local tPz = { 0, 0.16, 0.02, -0.34, -0.28, -0.14, 0 }

	-- Keep arm raised horizontally (rx ~ 82-92) across the swing plane so blade cuts smoothly!
	local rArmX = { 8, 86, 92, 86, 90, 68, 8 }
	local rArmY = { 6, -14, -4, 24, 30, 22, 6 }
	local rArmZ = { 16, 62, 32, -38, -58, -42, 16 }

	local lX = { 0, 6, 9, 13, 17, 22, 28 }
	local lArmX = { 24, 52, 34, -24, -30, -10, 24 }
	local lArmZ = { -18, -6, -14, -34, -34, -26, -18 }

	local rLegX = { -7, -14, -8, 26, 24, 12, -7 }
	local lLegX = { 9, 16, 12, -20, -18, -8, 9 }

	-- Handle trails behind into windup (-86 / -44), whips flat past arm at f12 (-86 / +28), relaxes smoothly!
	local hX = { 0, 2, 6, 9, 12, 16, 22, 28 }
	local hE: { EaseName } = { "linear", "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { 6, -18, -76, -86, -88, -76, -38, 6 }
	local hRy = { 36, 20, -34, -24, 26, 52, 44, 36 }
	local hRz = { -6, 2, 10, 4, -22, -28, -16, -6 }

	local markers: { MarkerDef } = {
		{ frame = 6, name = "TrailOn" },
		{ frame = 12, name = "Hit", value = "1" },
		{ frame = 17, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo1", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 3.5 - pitch * 0.45, -yaw * 0.82, -roll * 0.4 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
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

-- ================================================================ 2. Sword_Combo2 (28f = 0.467s, strike at f12 = 0.20s)
-- Fluid Backhand Return Slash Left -> Wide Right: chains straight off Combo1's left follow-through without snapping!
local function createCombo2(): KeyframeSequence
	local TOTAL = 28
	local bX = { 0, 5, 8, 12, 16, 21, 28 }
	local bE: { EaseName } = { "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -14, -18, -16, -14, -12, -8, -3.5 }
	local tYaw = { 38, 54, 18, -42, -56, -42, -12 }
	local tRoll = { -8, -12, -4, 10, 12, 6, 0 }
	local tPy = { -0.16, -0.20, -0.18, -0.20, -0.18, -0.12, -0.07 }
	local tPz = { -0.12, 0.04, -0.04, -0.36, -0.30, -0.16, 0 }

	local rArmX = { 84, 100, 92, 86, 82, 54, 8 }
	local rArmY = { 26, 34, 10, -22, -28, -10, 6 }
	local rArmZ = { -48, -64, -22, 48, 70, 52, 16 }

	local lX = { 0, 6, 9, 13, 17, 22, 28 }
	local lArmX = { -20, -10, 14, 50, 56, 40, 24 }
	local lArmZ = { -30, -34, -28, -22, -26, -22, -18 }

	local rLegX = { 18, 12, 0, -22, -24, -14, -7 }
	local lLegX = { -12, 10, 16, 30, 28, 16, 9 }

	local hX = { 0, 2, 6, 9, 12, 16, 22, 28 }
	local hE: { EaseName } = { "linear", "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -66, -68, -76, -86, -88, -82, -38, 6 }
	local hRy = { 46, 50, 56, 34, -32, -52, -10, 36 }
	local hRz = { -22, -24, -26, -12, 24, 32, 14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 6, name = "TrailOn" },
		{ frame = 12, name = "Hit", value = "2" },
		{ frame = 17, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo2", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 3.5 - pitch * 0.45, -yaw * 0.82, -roll * 0.4 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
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

-- ================================================================ 3. Sword_Combo3 (36f = 0.60s, strike at f14 = 0.233s)
-- Lunging Diagonal Finisher Cleave: smooth overhead load -> crisp whip-slash -> gentle unhurried return to forward idle!
local function createCombo3(): KeyframeSequence
	local TOTAL = 36
	local bX = { 0, 7, 10, 14, 18, 25, 36 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -10, 10, 0, -26, -24, -14, -3.5 }
	local tYaw = { -42, -54, -16, 42, 52, 26, -12 }
	local tRoll = { 8, 12, 2, -14, -13, -6, 0 }
	local tPy = { -0.14, 0.04, -0.08, -0.32, -0.28, -0.16, -0.07 }
	local tPz = { -0.10, 0.22, -0.04, -0.48, -0.42, -0.18, 0 }

	local rArmX = { 74, 152, 122, 34, 24, 24, 8 }
	local rArmY = { -14, -22, -6, 30, 34, 18, 6 }
	local rArmZ = { 52, 34, 16, -42, -52, -16, 16 }

	local lX = { 0, 8, 11, 15, 19, 26, 36 }
	local lArmX = { 42, 82, 46, -32, -38, -4, 24 }
	local lArmZ = { -20, -6, -16, -34, -32, -24, -18 }

	local rLegX = { -16, -22, -6, 36, 32, 12, -7 }
	local lLegX = { 20, 26, 12, -26, -22, -4, 9 }

	local hX = { 0, 2, 8, 11, 14, 18, 26, 36 }
	local hE: { EaseName } = { "linear", "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -68, -56, -14, -62, -92, -80, -34, 6 }
	local hRy = { -22, -26, -32, -12, 36, 52, 42, 36 }
	local hRz = { 16, 14, 14, 0, -26, -30, -16, -6 }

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
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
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
	local bX = { 0, 5, 8, 11, 15, 22, 30 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { 0, 14, 6, -24, -22, -10, -3.5 }
	local tYaw = { -10, -44, -22, 38, 46, 14, -12 }
	local tRoll = { 0, -10, -4, 12, 10, 4, 0 }
	local tPy = { 0, 0.14, 0.10, -0.06, -0.10, -0.04, -0.04 }
	local tPz = { 0, 0.16, 0.04, -0.34, -0.26, -0.08, 0 }

	local rArmX = { 28, 152, 118, 0, -10, 10, 8 }
	local rArmY = { 10, -20, -4, 28, 32, 16, 6 }
	local rArmZ = { 20, 44, 26, -38, -44, 4, 16 }

	local lX = { 0, 6, 9, 12, 16, 23, 30 }
	local lArmX = { 28, 76, 42, -30, -34, 12, 24 }
	local lArmZ = { -18, -36, -28, -32, -26, -20, -18 }

	local rLegX = { 16, 44, 28, -24, -18, 10, -7 }
	local lLegX = { -12, -28, -10, 36, 28, -8, 9 }

	local hX = { 0, 6, 9, 11, 15, 23, 30 }
	local hE: { EaseName } = { "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { 6, -12, -56, -92, -82, -28, 6 }
	local hRy = { 34, -24, -10, 32, 42, 38, 36 }
	local hRz = { -6, 12, 4, -26, -28, -14, -6 }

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
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 6, evalEased(lX, lArmZ, bE, f) },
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
-- Exact level-plane horizontal spin math (no downward floor dipping!):
--   When Right Arm rx = ~86 deg, Z_arm aligns with world vertical (-Y)!
--   So sweeping rArmZ = +142 (straight back-right coil) -> +90 (out right) -> +12 (forward) -> -56 (left chest)
--   keeps the arm & sword in a 100% PURE HORIZONTAL CIRCLE at shoulder height (matching 0.90s..1.32s & 9.00s..9.39s)!
local function createHeavySpin(): KeyframeSequence
	local TOTAL = 58
	local bX = { 0, 5, 13, 19, 25, 31, 37, 42, 49, 58 }
	local bE: { EaseName } = {
		"quad_out",   -- 0 -> 5: snappy coil into straight-back extension
		"sine_inout", -- 5 -> 13: alive taut windup coil
		"quad_in",    -- 13 -> 19: explosive launch into spin
		"linear",     -- 19 -> 25: peak whirlwind sweep
		"linear",     -- 25 -> 31: continuous horizontal spin
		"linear",     -- 31 -> 37: front finisher cross-slash!
		"cubic_out",  -- 37 -> 42: follow-through across left shoulder
		"sine_inout", -- 42 -> 49: gentle breathing drift (never frozen!)
		"sine_inout", -- 49 -> 58: smooth curved glide back down into forward idle
	}

	local tPitch = { -3.5, -10, -13, -10, -8, -11, -18, -15, -10, -3.5 }
	local tYaw = { -12, -74, -88, 32, 162, 286, 378, 386, 372, 348 }
	local tRoll = { 0, 8, 10, -10, -12, -12, -10, -6, -3, 0 }
	local tPy = { -0.07, -0.16, -0.20, -0.14, -0.12, -0.14, -0.22, -0.20, -0.14, -0.07 }
	local tPz = { 0, 0.14, 0.20, -0.16, -0.10, -0.14, -0.34, -0.28, -0.12, 0 }

	-- rx stays ~86 deg from coil -> spin -> finisher so the blade sweeps in a level shoulder-height plane!
	local rArmX = { 8, 78, 86, 86, 86, 88, 96, 108, 66, 8 }
	local rArmY = { 6, 0, 0, 4, 6, 12, 22, 28, 18, 6 }
	local rArmZ = { 16, 126, 144, 108, 92, 56, -42, -62, -24, 16 }

	-- Left arm: extended horizontally on opposite side during spin for iconic T-spin silhouette (matches 9.10s!)
	local lX = { 0, 6, 13, 19, 25, 31, 38, 43, 50, 58 }
	local lArmX = { 24, 34, 42, 82, 84, 82, -18, -24, 4, 24 }
	local lArmZ = { -18, -50, -58, -84, -86, -80, -46, -42, -28, -18 }

	local rLegX = { -7, -14, -18, 18, -12, 20, 26, 20, 6, -7 }
	local lLegX = { 9, 18, 22, -16, 16, -16, -20, -14, 0, 9 }

	local headYaw = { 10, 56, 66, 8, 0, -4, -16, -22, -12, 10 }
	local legYaw = { 8, 42, 52, 6, 0, -2, -14, -18, -8, 8 }

	-- Handle wrist: -88 extends straight along arm at coil & spin; whips +58 across front at finisher (flat on left shoulder), then glides back to +6 Idle!
	local hX = { 0, 5, 13, 18, 25, 31, 36, 42, 50, 58 }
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
	local hRy = { 36, 4, 0, -8, -4, 6, 38, 60, 48, 36 }
	local hRz = { -6, 0, 0, 4, 2, -6, -18, -24, -14, -6 }

	local markers: { MarkerDef } = {
		{ frame = 13, name = "TrailOn" },
		{ frame = 16, name = "Hit", value = "spin1" },
		{ frame = 26, name = "Hit", value = "spin2" },
		{ frame = 37, name = "Hit", value = "spin3" },
		{ frame = 42, name = "TrailOff" },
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

-- ================================================================ 6. Sword_Block (48f looped, alive guard with blade lag)
local function createBlock(): KeyframeSequence
	local PERIOD = 48
	return buildBaked("Sword_Block", true, Enum.AnimationPriority.Action, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wBlade = math.sin(TWO_PI * ((f - 6) / PERIOD))
		local pitch = -12 - 1.6 * wBody
		local yaw = 18
		return {
			Torso = { pitch, yaw, 3, 0, -0.20 - 0.025 * wBody, 0.06 },
			Head = { 10, -yaw * 0.85, -2.5 },
			["Right Arm"] = { 106 + 2.2 * wBody, 12, -36 },
			["Left Arm"] = { 82 - 2.0 * wBody, -10, 26 },
			["Right Leg"] = { -12 - pitch * 0.6, -yaw * 0.7, 9 },
			["Left Leg"] = { 18 - pitch * 0.6, -yaw * 0.7, -9 },
			Handle = { -22 + 2.4 * wBlade, 58 + 1.8 * wBlade, -16 },
		}
	end)
end

-- ================================================================ 7. Sword_ParrySuccess (22f = 0.367s, crisp blade deflect)
local function createParrySuccess(): KeyframeSequence
	local TOTAL = 22
	local bX = { 0, 3, 8, 14, 22 }
	local bE: { EaseName } = { "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -12, 8, -2, -6, -3.5 }
	local tYaw = { 18, -42, -46, -24, -12 }
	local tPy = { -0.20, -0.05, -0.10, -0.08, -0.07 }
	local tPz = { 0.06, -0.24, -0.20, -0.08, 0 }

	local rArmX = { 106, 124, 110, 48, 8 }
	local rArmY = { 12, -20, -14, 2, 6 }
	local rArmZ = { -36, 56, 66, 32, 16 }
	local lArmX = { 82, -20, -24, 8, 24 }
	local lArmZ = { 26, -34, -30, -22, -18 }

	local rLegX = { -12, 24, 20, 4, -7 }
	local lLegX = { 18, -18, -14, 0, 9 }

	local hX = { 0, 3, 8, 15, 22 }
	local hRx = { -22, -54, -46, -18, 6 }
	local hRy = { 58, -36, -42, 18, 36 }
	local hRz = { -16, 22, 18, -4, -6 }

	return buildBaked("Sword_ParrySuccess", false, Enum.AnimationPriority.Action4, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		return {
			Torso = { pitch, yaw, -yaw * 0.2, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 8 - pitch * 0.4, -yaw * 0.85, 0 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), 4, evalEased(bX, lArmZ, bE, f) },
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

-- ================================================================ 9. Branch_Carry (48 frames looped, right-arm only while walking)
local function createBranchCarry(): KeyframeSequence
	local PERIOD = 48
	local mask: { [string]: boolean } = { ["Right Arm"] = true }
	return buildBaked("Branch_Carry", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local w = math.sin(TWO_PI * (f / PERIOD))
		return {
			["Right Arm"] = { 34 + 6 * w, 14, 20 + 3 * w },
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
	| "Sword_Carry"
	| "Sword_Combo1"
	| "Sword_Combo2"
	| "Sword_Combo3"
	| "Sword_Aerial"
	| "Sword_HeavySpin"
	| "Sword_Block"
	| "Sword_ParrySuccess"
	| "Unarmed_Block"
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
	elseif name == "Sword_Carry" then
		ks = createSwordCarry()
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
	elseif name == "Sword_ParrySuccess" then
		ks = createParrySuccess()
	elseif name == "Unarmed_Block" then
		ks = createUnarmedBlock()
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
	R6CombatClips.Get("Sword_ParrySuccess")
	R6CombatClips.Get("Unarmed_Block")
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
