--!strict
-- Pure-procedural, client-only R6 "Air Stomp / Fast Fall" controller.
-- Press 'C' while airborne (Freefall) to plunge downward (AssemblyLinearVelocity.Y = -140)
-- in a procedural Motor6D.C0 Air Punch Pose; on touchdown, snap into a Ground Punch Landing Pose,
-- lock controls briefly (~0.65s), trigger procedural GroundSlamVFX scaled by fallDistance,
-- and send validated Start/Impact intents to AirStomp.server.luau.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local GroundSlamVFX = require(script.Parent:WaitForChild("GroundSlamVFX"))

local airStompEvent = Net.WaitForAirStompEvent()

-- Guard against duplicate LocalScript instances synced into StarterPlayerScripts
if airStompEvent:GetAttribute("_AirStompClientBound") == true then
	return
end
airStompEvent:SetAttribute("_AirStompClientBound", true)

-- ================================================================ Types & Config
type StompPhase = "Idle" | "AirHang" | "AirPlunge" | "LandingHold" | "Recovery"

type JointEntry = {
	motor: Motor6D,
	origC0: CFrame,
	airC0: CFrame,
	landC0: CFrame,
}

local CONFIG = table.freeze({
	TriggerKey = Enum.KeyCode.C,
	AirHangDuration = 0.38, -- Mid-air freeze/wind-up pause before slamming down
	PlungeVelocityY = -140,
	Cooldown = 1.5,
	MaxAirDuration = 8.0, -- Safety abort if falling into void
	LandHoldDuration = 0.55, -- Ground punch hold phase
	LandTotalDuration = 1.15, -- Total lock & recovery duration
	AirPoseLerp = 0.28, -- Smooth aerial punch wind-up (60Hz ref)
	LandPoseLerp = 0.42, -- Snappy ground punch impact (60Hz ref)
	RecoveryLerp = 0.09, -- Slow, weighty stand-up to default C0 (60Hz ref)
	LockWalkSpeed = 2,
	LockJumpPower = 0,
	LockJumpHeight = 0,
})

local ABORT_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
}

local LAND_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
}

-- ================================================================ Math Helpers
local function frameLerpAlpha(baseAlpha: number, dt: number): number
	return 1 - (1 - math.clamp(baseAlpha, 0, 0.999)) ^ (math.min(dt, 0.05) * 60)
end

-- Applies a Part0-space (HRP/Torso) translation + rotation around the joint's own C0 pivot
local function applyParentDelta(origC0: CFrame, translate: Vector3, rotInParent: CFrame): CFrame
	return CFrame.new(origC0.Position + translate) * rotInParent * origC0.Rotation
end

-- ================================================================ R6 Motor6D Cache & Poses
local function findMotor(parent: Instance, name: string, timeout: number): Motor6D?
	local inst = parent:FindFirstChild(name) or parent:WaitForChild(name, timeout)
	return if inst and inst:IsA("Motor6D") then inst else nil
end

local function cacheR6Joints(character: Model): { JointEntry }?
	local root = character:WaitForChild("HumanoidRootPart", 8)
	local torso = character:WaitForChild("Torso", 8)
	if not (root and root:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return nil
	end

	local rootJoint = findMotor(root, "RootJoint", 5)
	local neck = findMotor(torso, "Neck", 5)
	local rShoulder = findMotor(torso, "Right Shoulder", 5)
	local lShoulder = findMotor(torso, "Left Shoulder", 5)
	local rHip = findMotor(torso, "Right Hip", 5)
	local lHip = findMotor(torso, "Left Hip", 5)
	if not (rootJoint and neck and rShoulder and lShoulder and rHip and lHip) then
		return nil
	end

	local function entry(
		motor: Motor6D,
		airT: Vector3,
		airR: CFrame,
		landT: Vector3,
		landR: CFrame
	): JointEntry
		local orig = motor.C0
		return {
			motor = motor,
			origC0 = orig,
			airC0 = applyParentDelta(orig, airT, airR),
			landC0 = applyParentDelta(orig, landT, landR),
		}
	end

	-- Part0 space: +X Right, +Y Up, -Z Forward.
	-- Air Pose (Inverted Superman Meteor Dive):
	--   Torso pitches -165 deg forward (head pointing straight down, body & legs stretched upward);
	--   Right Arm extends +172 deg past head so the right fist leads straight down below;
	--   Head tilts +50 deg in Torso space to look straight down along the fist;
	--   Left Arm and both Legs trail sleekly upward toward the sky.
	-- Landing Pose: Sharp torso drop (-1.45 Y, -0.45 Z) + +20 deg follow-through twist,
	--   Right Fist planted into floor, Left Arm swept back, both Hips folded in grounded crouch.
	return {
		entry(
			rootJoint,
			Vector3.new(0, 0.30, 0),
			CFrame.Angles(math.rad(-165), 0, 0),
			Vector3.new(0, -1.45, -0.45),
			CFrame.Angles(math.rad(-44), math.rad(20), 0)
		),
		entry(
			neck,
			Vector3.new(0, 0.04, 0),
			CFrame.Angles(math.rad(50), 0, 0),
			Vector3.new(0, -0.05, -0.08),
			CFrame.Angles(math.rad(-12), math.rad(-16), 0)
		),
		entry(
			rShoulder,
			Vector3.new(-0.08, 0.20, 0),
			CFrame.Angles(math.rad(172), 0, math.rad(-6)),
			Vector3.new(-0.14, -0.32, -0.14),
			CFrame.Angles(math.rad(72), 0, math.rad(-14))
		),
		entry(
			lShoulder,
			Vector3.new(-0.04, -0.05, 0.04),
			CFrame.Angles(math.rad(-12), 0, math.rad(-18)),
			Vector3.new(-0.08, 0.06, 0.14),
			CFrame.Angles(math.rad(-42), math.rad(-14), math.rad(-44))
		),
		entry(
			lHip,
			Vector3.new(0, 0.08, -0.06),
			CFrame.Angles(math.rad(14), 0, math.rad(-6)),
			Vector3.new(-0.08, 0.58, -0.14),
			CFrame.Angles(math.rad(92), math.rad(10), math.rad(-12))
		),
		entry(
			rHip,
			Vector3.zero,
			CFrame.Angles(math.rad(-6), 0, math.rad(4)),
			Vector3.new(0.10, 0.64, 0.06),
			CFrame.Angles(math.rad(84), math.rad(-12), math.rad(16))
		),
	}
end

-- ================================================================ Remote VFX Receiver (Onlookers)
airStompEvent.OnClientEvent:Connect(function(kind: any, casterChar: any, impactPos: any, fallDistance: any)
	if kind ~= "VFX" then
		return
	end
	if typeof(impactPos) ~= "Vector3" or typeof(fallDistance) ~= "number" then
		return
	end
	local charModel = if typeof(casterChar) == "Instance" and casterChar:IsA("Model") then casterChar else nil
	GroundSlamVFX.PlayAirStomp(charModel, impactPos, fallDistance, false)
end)

-- ================================================================ Per-Character Controller
local activeCleanup: (() -> ())? = nil
local cooldownUntil = 0

local function bindLocalCharacter(character: Model)
	if activeCleanup then
		activeCleanup()
		activeCleanup = nil
	end

	local humInst = character:WaitForChild("Humanoid", 8)
	local rootInst = character:WaitForChild("HumanoidRootPart", 8)
	if not (humInst and humInst:IsA("Humanoid") and rootInst and rootInst:IsA("BasePart")) then
		return
	end
	if humInst.RigType ~= Enum.HumanoidRigType.R6 then
		return
	end

	local joints = cacheR6Joints(character)
	if not joints then
		return
	end

	local humanoid: Humanoid = humInst
	local root: BasePart = rootInst
	local conns: { RBXScriptConnection } = {}
	local poseConn: RBXScriptConnection? = nil
	local cleaned = false

	local phase: StompPhase = "Idle"
	local startFallY = 0
	local hangElapsed = 0
	local airElapsed = 0
	local landElapsed = 0
	local hoverAtt: Attachment? = nil
	local hoverLV: LinearVelocity? = nil

	local lockActive = false
	local savedWalkSpeed = humanoid.WalkSpeed
	local savedJumpPower = humanoid.JumpPower
	local savedJumpHeight = humanoid.JumpHeight

	local function destroyHover()
		if hoverLV then
			if hoverLV.Parent then
				hoverLV:Destroy()
			end
			hoverLV = nil
		end
		if hoverAtt then
			if hoverAtt.Parent then
				hoverAtt:Destroy()
			end
			hoverAtt = nil
		end
	end

	local function startHover()
		destroyHover()
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero

		local att = Instance.new("Attachment")
		att.Name = "AirStompHoverAtt"
		att.Parent = root

		local lv = Instance.new("LinearVelocity")
		lv.Name = "AirStompHoverVel"
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.VectorVelocity = Vector3.zero
		lv.ForceLimitsEnabled = true
		lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
		lv.MaxForce = root.AssemblyMass * 4000
		lv.Parent = root

		Debris:AddItem(lv, CONFIG.AirHangDuration + 0.5)
		Debris:AddItem(att, CONFIG.AirHangDuration + 0.5)
		hoverAtt = att
		hoverLV = lv
	end

	local function restoreControls()
		if not lockActive then
			return
		end
		lockActive = false
		if humanoid.Parent then
			humanoid.WalkSpeed = savedWalkSpeed
			humanoid.JumpPower = savedJumpPower
			humanoid.JumpHeight = savedJumpHeight
		end
	end

	local function applyControlLock()
		if not lockActive then
			savedWalkSpeed = humanoid.WalkSpeed
			savedJumpPower = humanoid.JumpPower
			savedJumpHeight = humanoid.JumpHeight
			lockActive = true
		end
		humanoid.WalkSpeed = CONFIG.LockWalkSpeed
		humanoid.JumpPower = CONFIG.LockJumpPower
		humanoid.JumpHeight = CONFIG.LockJumpHeight
	end

	local function resetJoints()
		for _, j in joints do
			if j.motor.Parent then
				j.motor.C0 = j.origC0
			end
		end
	end

	local function stopStomp(restoreImmediately: boolean)
		phase = "Idle"
		hangElapsed = 0
		airElapsed = 0
		landElapsed = 0
		destroyHover()
		if poseConn then
			poseConn:Disconnect()
			poseConn = nil
		end
		if character.Parent then
			character:SetAttribute("_AirStompActive", nil)
		end
		if restoreImmediately then
			resetJoints()
		end
		restoreControls()
	end

	local function triggerTouchdown()
		if phase ~= "AirPlunge" then
			return
		end

		destroyHover()
		local fallDistance = math.max(0, startFallY - root.Position.Y)
		phase = "LandingHold"
		landElapsed = 0
		cooldownUntil = os.clock() + CONFIG.Cooldown

		applyControlLock()
		-- Kill residual bounce/slide velocity so the ground punch feels anchored
		root.AssemblyLinearVelocity = Vector3.zero

		-- Local procedural VFX immediately + authoritative damage request to server
		GroundSlamVFX.PlayAirStomp(character, root.Position, fallDistance, true)
		airStompEvent:FireServer("Impact", root.Position, fallDistance)
	end

	local function ensurePoseLoop()
		if poseConn then
			return
		end
		poseConn = RunService.RenderStepped:Connect(function(dt: number)
			if cleaned or not (character.Parent and root.Parent) or humanoid.Health <= 0 then
				stopStomp(true)
				return
			end

			if phase == "AirHang" then
				hangElapsed += dt
				-- Hold suspended in mid-air while blending into coiled Air Punch Pose
				local alpha = frameLerpAlpha(CONFIG.AirPoseLerp, dt)
				for _, j in joints do
					if j.motor.Parent then
						j.motor.C0 = j.motor.C0:Lerp(j.airC0, alpha)
					end
				end
				if hangElapsed >= CONFIG.AirHangDuration then
					destroyHover()
					phase = "AirPlunge"
					airElapsed = 0
					startFallY = math.max(startFallY, root.Position.Y)
					root.AssemblyLinearVelocity = Vector3.new(0, CONFIG.PlungeVelocityY, 0)
				end
			elseif phase == "AirPlunge" then
				airElapsed += dt
				if airElapsed >= CONFIG.MaxAirDuration then
					stopStomp(true)
					return
				end
				if airElapsed >= 0.04 and humanoid.FloorMaterial ~= Enum.Material.Air then
					triggerTouchdown()
					return
				end
				-- Maintain aerial punch wind-up pose while plunging
				local alpha = frameLerpAlpha(CONFIG.AirPoseLerp, dt)
				for _, j in joints do
					if j.motor.Parent then
						j.motor.C0 = j.motor.C0:Lerp(j.airC0, alpha)
					end
				end
			elseif phase == "LandingHold" or phase == "Recovery" then
				landElapsed += dt
				if landElapsed >= CONFIG.LandTotalDuration then
					stopStomp(true)
					return
				end

				-- Keep controls locked throughout the landing punch recovery
				humanoid.WalkSpeed = CONFIG.LockWalkSpeed
				humanoid.JumpPower = CONFIG.LockJumpPower
				humanoid.JumpHeight = CONFIG.LockJumpHeight

				if landElapsed <= CONFIG.LandHoldDuration then
					phase = "LandingHold"
					local alpha = frameLerpAlpha(CONFIG.LandPoseLerp, dt)
					for _, j in joints do
						if j.motor.Parent then
							j.motor.C0 = j.motor.C0:Lerp(j.landC0, alpha)
						end
					end
				else
					phase = "Recovery"
					local alpha = frameLerpAlpha(CONFIG.RecoveryLerp, dt)
					for _, j in joints do
						if j.motor.Parent then
							j.motor.C0 = j.motor.C0:Lerp(j.origC0, alpha)
						end
					end
				end
			else
				stopStomp(true)
			end
		end)
	end

	local function tryStartAirStomp()
		if cleaned or phase ~= "Idle" then
			return
		end
		if os.clock() < cooldownUntil then
			return
		end
		if not (character.Parent and root.Parent) or humanoid.Health <= 0 then
			return
		end
		local state = humanoid:GetState()
		local airborne = (state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping)
			and humanoid.FloorMaterial == Enum.Material.Air
		if not airborne then
			return
		end

		phase = "AirHang"
		startFallY = root.Position.Y
		hangElapsed = 0
		airElapsed = 0
		character:SetAttribute("_AirStompActive", true)

		-- Pause suspended in mid-air first so the wind-up pose reads clearly before plunging
		startHover()
		airStompEvent:FireServer("Start")
		ensurePoseLoop()
	end

	table.insert(conns, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == CONFIG.TriggerKey then
			tryStartAirStomp()
		end
	end))

	table.insert(conns, humanoid.StateChanged:Connect(function(_oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
		if phase == "AirPlunge" and LAND_STATES[newState] then
			triggerTouchdown()
		elseif (phase == "AirHang" or phase == "AirPlunge") and ABORT_STATES[newState] then
			stopStomp(true)
		end
	end))

	table.insert(conns, humanoid.Died:Connect(function()
		stopStomp(true)
	end))

	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		stopStomp(true)
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)
	end

	table.insert(conns, character.Destroying:Connect(cleanup))
	table.insert(conns, character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			cleanup()
		end
	end))

	activeCleanup = cleanup
end

-- ================================================================ Load-Time Self-Check
assert(CONFIG.PlungeVelocityY == -140, "PlungeVelocityY must be -140")
assert(CONFIG.LandTotalDuration > CONFIG.LandHoldDuration, "Invalid landing durations")
assert(math.abs(frameLerpAlpha(0.14, 1 / 60) - 0.14) < 1e-6, "60Hz lerp normalization failed")

-- ================================================================ LocalPlayer Lifecycle
local localPlayer = Players.LocalPlayer
localPlayer.CharacterAdded:Connect(function(character: Model)
	task.spawn(bindLocalCharacter, character)
end)
localPlayer.CharacterRemoving:Connect(function()
	if activeCleanup then
		activeCleanup()
		activeCleanup = nil
	end
end)

if localPlayer.Character then
	task.spawn(bindLocalCharacter, localPlayer.Character)
end
