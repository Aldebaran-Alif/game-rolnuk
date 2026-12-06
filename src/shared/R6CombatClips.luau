--!strict
-- Smooth 60 FPS craft-eased R6 Player Combat animations (Pilgrammed video-matched, method by fwjelaa):
--   Wooden Sword (full 6-joint + Handle wrist Motor6D articulation + TrailOn/TrailOff markers):
--     Sword_Idle, Sword_Carry, Sword_Combo1/2/3, Sword_Aerial, Sword_HeavySpin (video-matched windup + 360+ whirlwind),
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
	-- sine_inout
	return 0.5 - 0.5 * math.cos(math.pi * u)
end

-- Per-segment eased scalar evaluation (eases[i] shapes the curve FROM xs[i] TO xs[i+1], matching fwjelaa kit)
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

		-- Weapon wrist joint (Handle Motor6D under Right Arm — gives R6 natural blade whip & lag!)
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

-- ================================================================ 0a. Sword_Idle (96f looped, fluid Pilgrammed sword stance)
-- Relaxed diagonal sword poise matching reference video: gentle breath bob, +4f arm lag, +8f wrist/blade lag!
local function createSwordIdle(): KeyframeSequence
	local PERIOD = 96
	return buildBaked("Sword_Idle", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wBody = math.sin(TWO_PI * (f / PERIOD))
		local wArm = math.sin(TWO_PI * ((f - 5) / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 10) / PERIOD))
		local pitch = -4.5 - 1.5 * wBody
		local yaw = -14 + 2.4 * wBody
		return {
			Torso = { pitch, yaw, 1.2 * wBody, 0, -0.09 - 0.035 * wBody, 0 },
			Head = { 4.5 + 1.3 * wBody, -yaw * 0.85, -0.8 * wBody },
			["Right Arm"] = { 10 + 3.2 * wArm, 18 + 2.0 * wArm, 22 + 2.4 * wArm },
			["Left Arm"] = { 28 - 2.8 * wArm, 10, -20 - 2.2 * wArm },
			["Right Leg"] = { -8 - pitch * 0.7, -yaw * 0.75, 6 },
			["Left Leg"] = { 10 - pitch * 0.7, -yaw * 0.75, -6 },
			-- Wrist relaxes blade diagonally downward-inward across front (clear of ground, matches video stance!)
			Handle = { -34 + 3.5 * wWrist, 44 + 2.2 * wWrist, -10 },
		}
	end)
end

-- ================================================================ 0b. Sword_Carry (48f looped, Right Arm + Handle wrist sway)
-- Fluid carry while running/jumping: blade relaxes back-outward with overlapping wrist sway!
local function createSwordCarry(): KeyframeSequence
	local PERIOD = 48
	local mask: { [string]: boolean } = { ["Right Arm"] = true, Handle = true }
	return buildBaked("Sword_Carry", true, Enum.AnimationPriority.Idle, PERIOD, function(f: number): FramePose
		local wArm = math.sin(TWO_PI * (f / PERIOD))
		local wWrist = math.sin(TWO_PI * ((f - 6) / PERIOD))
		return {
			["Right Arm"] = { -10 + 7 * wArm, 16, 22 + 3.5 * wArm },
			Handle = { -60 + 5 * wWrist, 16 + 3 * wWrist, -8 },
		}
	end, mask)
end

-- ================================================================ 1. Sword_Combo1 (27f = 0.45s, strike at f12 = 0.20s)
-- Fluid Pilgrammed Forehand Slash (Right -> Left): fast coil, explosive torso+wrist whip, wide follow-through over left!
local function createCombo1(): KeyframeSequence
	local TOTAL = 27
	-- Body timeline: stance(0) -> coil(6) -> mid(9) -> contact(12) -> follow(15) -> drift(19) -> stance(27)
	local bX = { 0, 6, 9, 12, 15, 19, 27 }
	local bE: { EaseName } = { "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -4.5, 2, -6, -18, -16, -12, -4.5 }
	local tYaw = { -14, -52, -32, 34, 48, 42, -14 }
	local tRoll = { 0, 8, 2, -10, -12, -8, 0 }
	local tPy = { -0.09, -0.05, -0.10, -0.22, -0.20, -0.16, -0.09 }
	local tPz = { 0, 0.16, 0.04, -0.34, -0.30, -0.20, 0 }

	local rArmX = { 10, 108, 102, 78, 86, 78, 10 }
	local rArmY = { 18, -18, -6, 26, 32, 26, 18 }
	local rArmZ = { 22, 54, 34, -36, -58, -52, 22 }

	-- Left arm lags +1f as fluid counterweight
	local lX = { 0, 7, 10, 13, 16, 20, 27 }
	local lArmX = { 28, 56, 36, -24, -32, -24, 28 }
	local lArmZ = { -20, -4, -14, -34, -36, -30, -20 }

	local rLegX = { -8, -16, -10, 26, 24, 16, -8 }
	local lLegX = { 10, 18, 14, -20, -18, -12, 10 }

	-- Handle wrist lags +2f on windup, drags behind mid-swing, WHIPS past arm at f12, overshoots into follow-through!
	local hX = { 0, 2, 7, 10, 12, 15, 20, 27 }
	local hE: { EaseName } = { "linear", "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -34, -36, -34, -68, -86, -72, -62, -34 }
	local hRy = { 44, 38, -42, -32, 28, 54, 46, 44 }
	local hRz = { -10, -8, 16, 8, -24, -32, -24, -10 }

	local markers: { MarkerDef } = {
		{ frame = 7, name = "TrailOn" },
		{ frame = 12, name = "Hit", value = "1" },
		{ frame = 16, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo1", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 4 - pitch * 0.48, -yaw * 0.82, -roll * 0.4 },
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

-- ================================================================ 2. Sword_Combo2 (27f = 0.45s, strike at f12 = 0.20s)
-- Fluid Pilgrammed Backhand Return Slash (Left Shoulder -> Wide Right Out), chains seamlessly from Combo1!
local function createCombo2(): KeyframeSequence
	local TOTAL = 27
	local bX = { 0, 6, 9, 12, 15, 19, 27 }
	local bE: { EaseName } = { "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -14, -18, -16, -14, -12, -10, -4.5 }
	local tYaw = { 40, 56, 20, -42, -56, -48, -14 }
	local tRoll = { -8, -12, -4, 10, 12, 8, 0 }
	local tPy = { -0.16, -0.20, -0.18, -0.20, -0.18, -0.14, -0.09 }
	local tPz = { -0.12, 0.06, -0.04, -0.36, -0.30, -0.18, 0 }

	local rArmX = { 82, 106, 98, 86, 80, 66, 10 }
	local rArmY = { 28, 36, 10, -24, -30, -18, 18 }
	local rArmZ = { -50, -64, -26, 48, 68, 56, 22 }

	local lX = { 0, 7, 10, 13, 16, 20, 27 }
	local lArmX = { -22, -12, 14, 50, 56, 46, 28 }
	local lArmZ = { -30, -34, -28, -22, -26, -24, -20 }

	local rLegX = { 18, 12, 0, -22, -24, -16, -8 }
	local lLegX = { -12, 10, 16, 30, 28, 18, 10 }

	-- Wrist coils over left shoulder, lags through mid-backhand, whips outward-right at contact & overshoots!
	local hX = { 0, 2, 7, 10, 12, 15, 20, 27 }
	local hE: { EaseName } = { "linear", "quad_out", "quad_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -66, -54, -34, -68, -88, -82, -64, -34 }
	local hRy = { 46, 50, 56, 36, -32, -52, -36, 44 }
	local hRz = { -24, -22, -26, -12, 26, 34, 22, -10 }

	local markers: { MarkerDef } = {
		{ frame = 7, name = "TrailOn" },
		{ frame = 12, name = "Hit", value = "2" },
		{ frame = 16, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo2", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 4 - pitch * 0.48, -yaw * 0.82, -roll * 0.4 },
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

-- ================================================================ 3. Sword_Combo3 (35f = 0.583s, strike at f14 = 0.233s)
-- Heavy Lunging Diagonal-Horizontal Finisher Cleave: high dramatic coil -> explosive body+wrist whip -> smooth settle!
local function createCombo3(): KeyframeSequence
	local TOTAL = 35
	local bX = { 0, 7, 10, 14, 18, 24, 35 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -10, 10, 0, -28, -26, -16, -4.5 }
	local tYaw = { -44, -56, -18, 44, 54, 32, -14 }
	local tRoll = { 8, 12, 2, -14, -14, -6, 0 }
	local tPy = { -0.14, 0.04, -0.08, -0.34, -0.30, -0.18, -0.09 }
	local tPz = { -0.10, 0.22, -0.04, -0.52, -0.46, -0.22, 0 }

	local rArmX = { 74, 154, 122, 26, 16, 32, 10 }
	local rArmY = { -16, -24, -6, 32, 36, 24, 18 }
	local rArmZ = { 52, 34, 16, -42, -52, -18, 22 }

	local lX = { 0, 8, 11, 15, 19, 25, 35 }
	local lArmX = { 44, 86, 46, -34, -40, -10, 28 }
	local lArmZ = { -20, -6, -16, -36, -34, -26, -20 }

	local rLegX = { -16, -22, -6, 38, 34, 14, -8 }
	local lLegX = { 20, 26, 12, -28, -24, -4, 10 }

	-- Wrist cocks far back overhead, then snaps >100 deg through the lunging cleave with crisp overshoot!
	local hX = { 0, 2, 8, 11, 14, 18, 25, 35 }
	local hE: { EaseName } = { "linear", "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -68, -56, -12, -58, -94, -82, -60, -34 }
	local hRy = { -26, -30, -34, -12, 38, 56, 42, 44 }
	local hRz = { 18, 16, 14, 0, -28, -32, -18, -10 }

	local markers: { MarkerDef } = {
		{ frame = 10, name = "TrailOn" },
		{ frame = 14, name = "Hit", value = "3" },
		{ frame = 19, name = "TrailOff" },
	}

	return buildBaked("Sword_Combo3", false, Enum.AnimationPriority.Action2, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 5 - pitch * 0.46, -yaw * 0.80, -roll * 0.45 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 8, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.68, -yaw * 0.65, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.68, -yaw * 0.65, -8 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 4. Sword_Aerial (30f = 0.50s, strike at f11 = 0.183s)
-- Athletic airborne plunge-slash with fluid overhead wrist cock -> snapping downward diagonal cut + Trail!
local function createAerial(): KeyframeSequence
	local TOTAL = 30
	local bX = { 0, 5, 8, 11, 15, 22, 30 }
	local bE: { EaseName } = { "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { 0, 14, 6, -26, -24, -10, -4.5 }
	local tYaw = { -10, -44, -22, 38, 46, 14, -14 }
	local tRoll = { 0, -10, -4, 12, 10, 4, 0 }
	local tPy = { 0, 0.14, 0.10, -0.06, -0.10, -0.04, 0 }
	local tPz = { 0, 0.16, 0.04, -0.34, -0.26, -0.08, 0 }

	local rArmX = { 34, 154, 118, -12, -22, 12, 10 }
	local rArmY = { 16, -20, -4, 28, 32, 20, 18 }
	local rArmZ = { 24, 44, 26, -38, -44, 8, 22 }

	local lX = { 0, 6, 9, 12, 16, 23, 30 }
	local lArmX = { 34, 78, 42, -30, -34, 14, 28 }
	local lArmZ = { -18, -36, -28, -32, -26, -20, -20 }

	local rLegX = { 16, 44, 28, -24, -18, 10, -8 }
	local lLegX = { -12, -28, -10, 36, 28, -8, 10 }

	local hX = { 0, 6, 9, 11, 15, 23, 30 }
	local hE: { EaseName } = { "quad_out", "cubic_in", "linear", "cubic_out", "sine_inout", "sine_inout" }
	local hRx = { -34, -10, -56, -94, -84, -58, -34 }
	local hRy = { 44, -24, -10, 32, 42, 40, 44 }
	local hRz = { -10, 12, 4, -26, -28, -16, -10 }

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
			Head = { 6 - pitch * 0.45, -yaw * 0.78, -roll * 0.5 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 8, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.4, -yaw * 0.4, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.4, -yaw * 0.4, -8 },
			Handle = {
				evalEased(hX, hRx, hE, f),
				evalEased(hX, hRy, hE, f),
				evalEased(hX, hRz, hE, f),
			},
		}
	end, nil, markers)
end

-- ================================================================ 5. Sword_HeavySpin (58f = 0.967s, Pilgrammed Video-Matched!)
-- Exact match to user's Pilgrammed Old Sword reference video (top-down, side & back views):
--   f0..f13  (0.00-0.22s): Sharp -86 deg right coil, right arm & blade extended straight back in one sleek line!
--   f13..f35 (0.22-0.58s): Fluid wide-arm 360+ deg counter-clockwise whirlwind spin (both arms flung wide horizontally!)
--   f35..f41 (0.58-0.68s): Explosive cross-chest finisher slash whipping blade across onto the left shoulder!
--   f41..f48 (0.68-0.80s): Alive moving-hold drift over left shoulder (never frozen stiff!)
--   f48..f58 (0.80-0.97s): Graceful curved glide back down into Sword_Idle (346 deg == -14 deg, zero pop!)
local function createHeavySpin(): KeyframeSequence
	local TOTAL = 58
	-- Keyframes spaced <= 90-115 deg apart during the spin so shortest-path rotation never reverses!
	local bX = { 0, 5, 13, 19, 25, 31, 37, 41, 47, 58 }
	local bE: { EaseName } = {
		"quad_out",   -- 0 -> 5: snappy snap into back-draw coil
		"sine_inout", -- 5 -> 13: alive taut coiled wind-up hold (keeps loading!)
		"quad_in",    -- 13 -> 19: explosive spin launch!
		"linear",     -- 19 -> 25: peak whirlwind sweep through 180 deg (face sweeps past camera!)
		"linear",     -- 25 -> 31: high-speed spin through 270 deg
		"linear",     -- 31 -> 37: explosive whip through 360 deg + front finisher slash!
		"cubic_out",  -- 37 -> 41: high-momentum follow-through onto left shoulder
		"sine_inout", -- 41 -> 47: subtle breathing moving-hold drift
		"sine_inout", -- 47 -> 58: smooth curved glide back into idle stance
	}

	local tPitch = { -4.5, -10, -13, -10, -8, -11, -18, -15, -11, -4.5 }
	local tYaw = { -14, -76, -88, 32, 162, 286, 378, 386, 374, 346 }
	local tRoll = { 0, 8, 10, -10, -12, -12, -10, -6, -3, 0 }
	local tPy = { -0.09, -0.18, -0.22, -0.14, -0.12, -0.14, -0.24, -0.22, -0.16, -0.09 }
	local tPz = { 0, 0.14, 0.20, -0.16, -0.10, -0.14, -0.34, -0.28, -0.14, 0 }

	-- Right arm: draws straight out-back at coil (rz=+86), sweeps WIDE HORIZONTALLY through spin, whips across to left shoulder!
	local rArmX = { 10, -10, -12, 8, 12, 14, 96, 114, 106, 10 }
	local rArmY = { 18, -6, -8, 4, 8, 12, 24, 32, 26, 18 }
	local rArmZ = { 22, 82, 86, 86, 86, 84, -44, -60, -52, 22 }

	-- Left arm: forward counterweight at coil -> flung wide horizontally during spin -> pulls back-left on cross-slash!
	local lX = { 0, 6, 13, 19, 25, 31, 38, 42, 48, 58 }
	local lArmX = { 28, 34, 38, 10, 8, 12, -22, -28, -18, 28 }
	local lArmZ = { -20, -52, -58, -76, -78, -74, -46, -42, -32, -20 }

	-- Athletic stepping legs through the turn (no stiff locked knees!)
	local rLegX = { -8, -14, -18, 18, -12, 20, 26, 22, 10, -8 }
	local lLegX = { 10, 18, 22, -16, 16, -16, -20, -16, -4, 10 }

	-- Head counter-holds target during wind-up & follow-through, flows cohesively with torso mid-spin!
	local headYaw = { 12, 58, 66, 8, 0, -4, -16, -22, -14, 12 }
	local legYaw = { 10, 44, 52, 6, 0, -2, -14, -18, -10, 10 }

	-- Handle wrist: extends blade STRAIGHT ALONG ARM during back-draw & spin (-88), trails slightly on launch (-102),
	-- whips forward through finisher slash (-68 -> -24, ry +62) laying flat horizontally over the left shoulder!
	local hX = { 0, 5, 13, 18, 25, 31, 36, 41, 48, 58 }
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
	local hRx = { -34, -84, -88, -102, -92, -86, -68, -24, -34, -34 }
	local hRy = { 44, 4, 0, -8, -4, 6, 36, 62, 54, 44 }
	local hRz = { -10, 0, 0, 4, 2, -6, -18, -26, -20, -10 }

	local markers: { MarkerDef } = {
		{ frame = 13, name = "TrailOn" },
		{ frame = 16, name = "Hit", value = "spin1" },
		{ frame = 26, name = "Hit", value = "spin2" },
		{ frame = 37, name = "Hit", value = "spin3" },
		{ frame = 41, name = "TrailOff" },
	}

	return buildBaked("Sword_HeavySpin", false, Enum.AnimationPriority.Action3, TOTAL, function(f: number): FramePose
		local pitch = evalEased(bX, tPitch, bE, f)
		local yaw = evalEased(bX, tYaw, bE, f)
		local roll = evalEased(bX, tRoll, bE, f)
		local hYaw = evalEased(bX, headYaw, bE, f)
		local lYaw = evalEased(bX, legYaw, bE, f)
		return {
			Torso = { pitch, yaw, roll, 0, evalEased(bX, tPy, bE, f), evalEased(bX, tPz, bE, f) },
			Head = { 6 - pitch * 0.42, hYaw, -roll * 0.45 },
			["Right Arm"] = {
				evalEased(bX, rArmX, bE, f),
				evalEased(bX, rArmY, bE, f),
				evalEased(bX, rArmZ, bE, f),
			},
			["Left Arm"] = { evalEased(lX, lArmX, bE, f), 4, evalEased(lX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.55, lYaw, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.55, lYaw, -8 },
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
			-- Blade held cleanly diagonal-flat across chest with subtle breathing lag
			Handle = { -22 + 2.4 * wBlade, 58 + 1.8 * wBlade, -16 },
		}
	end)
end

-- ================================================================ 7. Sword_ParrySuccess (22f = 0.367s, crisp blade deflect)
local function createParrySuccess(): KeyframeSequence
	local TOTAL = 22
	local bX = { 0, 3, 8, 14, 22 }
	local bE: { EaseName } = { "quad_out", "cubic_out", "sine_inout", "sine_inout" }

	local tPitch = { -12, 8, -2, -6, -4.5 }
	local tYaw = { 18, -42, -46, -24, -14 }
	local tPy = { -0.20, -0.05, -0.10, -0.09, -0.09 }
	local tPz = { 0.06, -0.24, -0.20, -0.08, 0 }

	local rArmX = { 106, 124, 110, 52, 10 }
	local rArmY = { 12, -20, -14, 6, 18 }
	local rArmZ = { -36, 56, 66, 36, 22 }
	local lArmX = { 82, -20, -24, 10, 28 }
	local lArmZ = { 26, -34, -30, -22, -20 }

	local rLegX = { -12, 24, 20, 4, -8 }
	local lLegX = { 18, -18, -14, 0, 10 }

	local hX = { 0, 3, 8, 15, 22 }
	local hRx = { -22, -54, -46, -42, -34 }
	local hRy = { 58, -36, -42, 16, 44 }
	local hRz = { -16, 22, 18, -4, -10 }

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
			["Left Arm"] = { evalEased(bX, lArmX, bE, f), 0, evalEased(bX, lArmZ, bE, f) },
			["Right Leg"] = { evalEased(bX, rLegX, bE, f) - pitch * 0.6, -yaw * 0.7, 8 },
			["Left Leg"] = { evalEased(bX, lLegX, bE, f) - pitch * 0.6, -yaw * 0.7, -8 },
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
end

return R6CombatClips
