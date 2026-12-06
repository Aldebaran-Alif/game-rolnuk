--!strict
-- Pure-procedural, client-only R6 "Hero Landing" (Three-Point Touchdown) animation.
-- Zero AnimationTrack / external IDs: drives cached R6 Motor6D.C0 via CFrame:Lerp().
-- Triggers strictly when falling >20 studs, locks movement briefly during recovery (~0.7s),
-- invokes GroundSlamVFX on touchdown, and cleans up safely across respawns (CharacterAdded).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Guard against duplicate LocalScript instances synced into StarterPlayerScripts
if Players.LocalPlayer:GetAttribute("_HeroLandingBound") == true then
	return
end
Players.LocalPlayer:SetAttribute("_HeroLandingBound", true)

-- ================================================================ Types
type JointEntry = {
	motor: Motor6D,
	origC0: CFrame,
	crouchC0: CFrame,
}

type GroundSlamVFXApi = {
	PlayFromCharacter: (character: Model, fallHeight: number, isLocal: boolean?) -> (() -> ())?,
}

-- ================================================================ Config
local CONFIG = table.freeze({
	MinFallHeight = 20, -- Only trigger Hero Landing strictly above 20 studs
	ImpactDuration = 0.62, -- Phase 1: Impact / Crouch hold (0s - 0.62s)
	TotalDuration = 1.22, -- Phase 2: Recovery / Stand Up (0.62s - 1.22s)
	ImpactLerp = 0.36, -- Snappy crouch entry (60Hz reference)
	RecoveryLerp = 0.09, -- Slow, weighty stand-up blend (60Hz reference)
	LockWalkSpeed = 2,
	LockJumpPower = 0,
	LockJumpHeight = 0,
})

local RESET_STATES: { [Enum.HumanoidStateType]: boolean } = {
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

-- ================================================================ Optional GroundSlamVFX Module Lookup
local function loadGroundSlamVFX(): GroundSlamVFXApi?
	local parent = script.Parent
	if not parent then
		return nil
	end
	local mod = parent:FindFirstChild("GroundSlamVFX") or parent:WaitForChild("GroundSlamVFX", 3)
	if mod and mod:IsA("ModuleScript") then
		local ok, api = pcall(require, mod)
		if ok and type(api) == "table" and type((api :: any).PlayFromCharacter) == "function" then
			return api :: GroundSlamVFXApi
		end
	end
	return nil
end

local GroundSlamVFX: GroundSlamVFXApi? = nil
task.spawn(function()
	GroundSlamVFX = loadGroundSlamVFX()
end)

-- ================================================================ Math Helpers
-- Frame-rate independent lerp alpha matching baseAlpha at 60 FPS
local function frameLerpAlpha(baseAlpha: number, dt: number): number
	return 1 - (1 - math.clamp(baseAlpha, 0, 0.999)) ^ (math.min(dt, 0.05) * 60)
end

-- Applies a Part0-space (HRP/Torso) translation + rotation around the joint's own C0 pivot,
-- avoiding R6 Motor6D axis-swap quirks (where RootJoint/Shoulder local axes are rotated 90 deg).
local function applyParentDelta(origC0: CFrame, translate: Vector3, rotInParent: CFrame): CFrame
	return CFrame.new(origC0.Position + translate) * rotInParent * origC0.Rotation
end

local function shouldTriggerLanding(fallHeight: number): boolean
	return fallHeight > CONFIG.MinFallHeight
end

-- ================================================================ R6 Joint Cache & Three-Point Pose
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

	local function entry(motor: Motor6D, translate: Vector3, rot: CFrame): JointEntry
		local orig = motor.C0
		return {
			motor = motor,
			origC0 = orig,
			crouchC0 = applyParentDelta(orig, translate, rot),
		}
	end

	-- Three-Point Touchdown pose in Part0 space (+X Right, +Y Up, -Z Forward):
	-- Torso drops (-1.4 Y, -0.4 Z) and leans 40 deg forward with slight right-shoulder yaw twist;
	-- Right Arm drives straight down-forward to plant fist on floor; Left Arm flares back-outward;
	-- Head looks forward-down at impact; both Hips fold up cleanly to clear the floor plane.
	return {
		entry(rootJoint, Vector3.new(0, -1.4, -0.4), CFrame.Angles(math.rad(-40), math.rad(14), 0)),
		entry(neck, Vector3.new(0, -0.05, -0.08), CFrame.Angles(math.rad(-14), math.rad(-10), 0)),
		entry(rShoulder, Vector3.new(-0.12, -0.26, -0.10), CFrame.Angles(math.rad(66), 0, math.rad(-12))),
		entry(lShoulder, Vector3.new(-0.08, 0.05, 0.12), CFrame.Angles(math.rad(-38), math.rad(-12), math.rad(-42))),
		entry(lHip, Vector3.new(-0.08, 0.55, -0.14), CFrame.Angles(math.rad(88), math.rad(10), math.rad(-12))),
		entry(rHip, Vector3.new(0.10, 0.62, 0.06), CFrame.Angles(math.rad(80), math.rad(-12), math.rad(16))),
	}
end

-- ================================================================ Per-Character Controller
local activeCleanup: (() -> ())? = nil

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
	local animConn: RBXScriptConnection? = nil
	local cleaned = false

	local fallStartY: number? = nil
	local initState = humanoid:GetState()
	if initState == Enum.HumanoidStateType.Freefall or initState == Enum.HumanoidStateType.Jumping then
		fallStartY = root.Position.Y
	end

	-- Control lock state (captured once so overlapping triggers never overwrite normal stats)
	local lockActive = false
	local savedWalkSpeed = humanoid.WalkSpeed
	local savedJumpPower = humanoid.JumpPower
	local savedJumpHeight = humanoid.JumpHeight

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

	local function resetJointsToDefault()
		for _, j in joints do
			if j.motor.Parent then
				j.motor.C0 = j.origC0
			end
		end
	end

	local function stopLandingAnimation()
		if animConn then
			animConn:Disconnect()
			animConn = nil
		end
		resetJointsToDefault()
		restoreControls()
	end

	local function playHeroLanding(fallHeight: number)
		if animConn then
			animConn:Disconnect()
			animConn = nil
		end

		-- Trigger procedural Ground Slam VFX on touchdown
		if GroundSlamVFX then
			pcall(GroundSlamVFX.PlayFromCharacter, character, fallHeight, true)
		end

		applyControlLock()

		local elapsed = 0
		animConn = RunService.RenderStepped:Connect(function(dt: number)
			if cleaned or not (character.Parent and root.Parent) or humanoid.Health <= 0 then
				stopLandingAnimation()
				return
			end

			elapsed += dt
			if elapsed >= CONFIG.TotalDuration then
				stopLandingAnimation()
				return
			end

			-- Keep control lock enforced during landing recovery (e.g., against sprint toggles)
			humanoid.WalkSpeed = CONFIG.LockWalkSpeed
			humanoid.JumpPower = CONFIG.LockJumpPower
			humanoid.JumpHeight = CONFIG.LockJumpHeight

			if elapsed <= CONFIG.ImpactDuration then
				-- Phase 1: Impact / Crouch hold
				local alpha = frameLerpAlpha(CONFIG.ImpactLerp, dt)
				for _, j in joints do
					if j.motor.Parent then
						j.motor.C0 = j.motor.C0:Lerp(j.crouchC0, alpha)
					end
				end
			else
				-- Phase 2: Recovery / Stand Up
				local alpha = frameLerpAlpha(CONFIG.RecoveryLerp, dt)
				for _, j in joints do
					if j.motor.Parent then
						j.motor.C0 = j.motor.C0:Lerp(j.origC0, alpha)
					end
				end
			end
		end)
	end

	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		fallStartY = nil
		stopLandingAnimation()
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)
	end

	-- shortcut: tracks peak Y via StateChanged without polling; a mid-air impulse keeping Freefall keeps the initial peak Y.
	table.insert(conns, humanoid.StateChanged:Connect(function(_oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
		if cleaned or not (character.Parent and root.Parent) or humanoid.Health <= 0 then
			fallStartY = nil
			return
		end
		if character:GetAttribute("_AirStompActive") == true then
			fallStartY = nil
			return
		end

		if newState == Enum.HumanoidStateType.Freefall or newState == Enum.HumanoidStateType.Jumping then
			local y = root.Position.Y
			if fallStartY == nil or y > fallStartY then
				fallStartY = y
			end
		elseif RESET_STATES[newState] then
			fallStartY = nil
		elseif LAND_STATES[newState] and fallStartY ~= nil then
			local drop = fallStartY - root.Position.Y
			fallStartY = nil
			if shouldTriggerLanding(drop) then
				playHeroLanding(drop)
			end
		end
	end))

	table.insert(conns, humanoid.Died:Connect(stopLandingAnimation))
	table.insert(conns, character.Destroying:Connect(cleanup))
	table.insert(conns, character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			cleanup()
		end
	end))

	activeCleanup = cleanup
end

-- ================================================================ Load-Time Self-Check
assert(CONFIG.MinFallHeight == 20, "MinFallHeight must be 20 studs")
assert(CONFIG.TotalDuration > CONFIG.ImpactDuration, "TotalDuration must exceed ImpactDuration")
assert(not shouldTriggerLanding(19.9) and not shouldTriggerLanding(20) and shouldTriggerLanding(20.1), "Fall threshold check failed")
assert(math.abs(frameLerpAlpha(0.12, 1 / 60) - 0.12) < 1e-6, "60Hz lerp normalization failed")
do
	local sampleC0 = CFrame.new(1, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0)
	local idC0 = applyParentDelta(sampleC0, Vector3.zero, CFrame.identity)
	assert((idC0.Position - sampleC0.Position).Magnitude < 1e-6, "applyParentDelta identity translation failed")
end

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
