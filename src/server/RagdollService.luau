--!strict
-- Centralized Server-Authoritative R6 Ragdoll on Death + Smoke Poof Helper (pilgrammed-combat / pilgrammed-animation-vfx-sfx):
--   - Applies uniformly to Players, all Enemies (Thief, Brute, Mossbud, Pebble, Living Rock, Boss Ston),
--     and Player-summoned Filth Minions (NEVER to Bosses with custom escape endings, e.g. IsBoss == true).
--   - Sets Humanoid.BreakJointsOnDeath = false so characters never explode into Lego bricks on death.
--   - Replaces limb Motor6Ds with angle-limited BallSocketConstraints + pairwise NoCollisionConstraints,
--     keeps HRP massless & non-colliding attached to Torso/Body so camera & smoke poof track the body,
--     and applies a gentle directional tumble impulse along the last hit direction.
--   - After ~2.5s resting ragdoll, plays a fast 0.42s fade-out + client Smoke Poof VFX & light SFX,
--     then cleans up the model (Players continue normal Roblox respawn cleanly).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

export type RagdollOptions = {
	hitDir: Vector3?,
	isHeavy: boolean?,
	ragdollDuration: number?,
	fadeDuration: number?,
	destroyModel: boolean?,
	sizeScale: number?,
	onFinished: (() -> ())?,
}

type JointLimitSpec = {
	upperAngle: number,
	twistLower: number,
	twistUpper: number,
}

local RagdollService = {}

RagdollService.DefaultRagdollDuration = 2.5
RagdollService.DefaultFadeDuration = 0.42
RagdollService.PlayerRespawnTime = 3.35

local JOINT_LIMITS: { [string]: JointLimitSpec } = {
	Neck = { upperAngle = 42, twistLower = -38, twistUpper = 38 },
	["Left Shoulder"] = { upperAngle = 82, twistLower = -50, twistUpper = 70 },
	["Right Shoulder"] = { upperAngle = 82, twistLower = -70, twistUpper = 50 },
	["Left Hip"] = { upperAngle = 62, twistLower = -32, twistUpper = 32 },
	["Right Hip"] = { upperAngle = 62, twistLower = -32, twistUpper = 32 },
	LeftLeg = { upperAngle = 55, twistLower = -28, twistUpper = 28 },
	RightLeg = { upperAngle = 55, twistLower = -28, twistUpper = 28 },
}

local DEFAULT_LIMIT: JointLimitSpec = {
	upperAngle = 58,
	twistLower = -35,
	twistUpper = 35,
}

-- Core body part names that become solid tumbling ragdoll limbs (accessories & weapons stay CanCollide=false!)
local COLLIDABLE_LIMBS: { [string]: boolean } = {
	Torso = true,
	Body = true,
	Head = true,
	["Left Arm"] = true,
	["Right Arm"] = true,
	["Left Leg"] = true,
	["Right Leg"] = true,
	LeftLeg = true,
	RightLeg = true,
}

-- Root joints that keep HumanoidRootPart rigidly attached to the core torso/body so HRP never floats off alone
local KEEP_ROOT_JOINTS: { [string]: boolean } = {
	RootJoint = true,
	Body = true,
}

local rng = Random.new()

function RagdollService.PrepareHumanoid(hum: Humanoid)
	hum.BreakJointsOnDeath = false
end

local function resolveCorePart(model: Model): BasePart?
	local torso = model:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	local body = model:FindFirstChild("Body")
	if body and body:IsA("BasePart") then
		return body
	end
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return model.PrimaryPart
end

local function resolveSizeScale(model: Model, overrideScale: number?): number
	if overrideScale and overrideScale > 0 then
		return overrideScale
	end
	local sizeClass = model:GetAttribute("EnemySizeClass")
	if sizeClass == "Big" then
		return 1.65
	elseif sizeClass == "Small" then
		return 0.78
	end
	return 1.0
end

local function computeImpulseDir(model: Model, core: BasePart, explicitDir: Vector3?): Vector3
	local raw = explicitDir
	if not (raw and raw.Magnitude > 1e-4) then
		local attr = model:GetAttribute("LastHitDir")
		if typeof(attr) == "Vector3" and attr.Magnitude > 1e-4 then
			raw = attr
		end
	end
	if raw and raw.Magnitude > 1e-4 then
		local flat = Vector3.new(raw.X, 0, raw.Z)
		if flat.Magnitude > 1e-4 then
			return flat.Unit
		end
	end
	-- Fallback: fall gently backward away from facing direction
	local back = Vector3.new(-core.CFrame.LookVector.X, 0, -core.CFrame.LookVector.Z)
	if back.Magnitude > 1e-4 then
		return back.Unit
	end
	return Vector3.new(0, 0, 1)
end

local function fadeOutModel(model: Model, fadeDur: number)
	local tweenInfo = TweenInfo.new(fadeDur, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			if desc.Transparency < 1 then
				TweenService:Create(desc, tweenInfo, { Transparency = 1 }):Play()
			end
		elseif desc:IsA("Decal") or desc:IsA("Texture") then
			if desc.Transparency < 1 then
				TweenService:Create(desc, tweenInfo, { Transparency = 1 }):Play()
			end
		elseif desc:IsA("ParticleEmitter") or desc:IsA("Trail") or desc:IsA("Beam") or desc:IsA("Highlight") then
			desc.Enabled = false
		elseif desc:IsA("BillboardGui") or desc:IsA("SurfaceGui") then
			desc.Enabled = false
		end
	end
end

function RagdollService.ApplyRagdoll(model: Model, opts: RagdollOptions?)
	if not (model and model.Parent) then
		return
	end
	-- Never ragdoll bosses that have custom defeat/escape sequences (e.g. Bandit King)
	if model:GetAttribute("IsBoss") == true then
		return
	end
	if model:GetAttribute("IsRagdolled") == true then
		return
	end
	model:SetAttribute("IsRagdolled", true)

	local o: RagdollOptions = opts or {}
	local targetPlayer = Players:GetPlayerFromCharacter(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local hrp = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
	local core = resolveCorePart(model)

	-- 1. Neutralize Humanoid upright / locomotion forces & stop server-side Animator tracks
	if hum then
		hum.BreakJointsOnDeath = false
		hum.RequiresNeck = false
		hum.PlatformStand = true
		hum.AutoRotate = false
		hum.WalkSpeed = 0
		hum.JumpPower = 0
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, tr in animator:GetPlayingAnimationTracks() do
				pcall(function()
					tr:Stop(0)
				end)
			end
		end
	end

	-- 2. Clear any residual dash/knockback movers, trails, nameplates, or active highlights
	for _, desc in model:GetDescendants() do
		if
			desc:IsA("LinearVelocity")
			or desc:IsA("BodyVelocity")
			or desc:IsA("BodyGyro")
			or desc:IsA("AlignOrientation")
			or desc:IsA("AngularVelocity")
		then
			desc:Destroy()
		elseif desc:IsA("Trail") then
			desc.Enabled = false
		elseif desc:IsA("BillboardGui") then
			desc.Enabled = false
		elseif desc:IsA("Highlight") then
			desc:Destroy()
		end
	end

	-- 3. Configure HRP massless & non-colliding so Torso/Body tumbles freely without snagging
	if hrp then
		hrp.Anchored = false
		hrp.CanCollide = false
		hrp.CanQuery = false
		hrp.CanTouch = false
		hrp.Massless = true
	end

	-- 4. Unanchor & set clean collision flags on limbs vs accessories/weapons
	local limbParts: { BasePart } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			if desc == hrp then
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
			elseif COLLIDABLE_LIMBS[desc.Name] and desc.Parent == model and desc.Transparency < 0.95 then
				desc.CanCollide = true
				desc.CanQuery = false
				desc.CanTouch = false
				desc.Massless = false
				table.insert(limbParts, desc)
			else
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
				desc.Massless = true
			end
		end
	end

	-- 5. Convert limb Motor6Ds into angle-limited BallSocketConstraints + NoCollisionConstraints
	local motorsToConvert: { Motor6D } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("Motor6D") then
			local p0 = desc.Part0
			local p1 = desc.Part1
			if p0 and p1 then
				if KEEP_ROOT_JOINTS[desc.Name] and (p0 == hrp or p1 == hrp) then
					-- Keep RootJoint/Body rigid (reset Transform to neutral) so HRP stays centered inside Torso/Body
					desc.Transform = CFrame.identity
				elseif p0.Parent == model and p1.Parent == model then
					table.insert(motorsToConvert, desc)
				end
			end
		end
	end

	local nocollidePairs: { [string]: boolean } = {}
	local function addNoCollision(a: BasePart, b: BasePart)
		if a == b then
			return
		end
		local k1 = a.Name .. "|" .. b.Name
		local k2 = b.Name .. "|" .. a.Name
		if nocollidePairs[k1] or nocollidePairs[k2] then
			return
		end
		nocollidePairs[k1] = true
		local ncc = Instance.new("NoCollisionConstraint")
		ncc.Name = "RagdollNoCollide"
		ncc.Part0 = a
		ncc.Part1 = b
		ncc.Parent = a
	end

	for _, motor in motorsToConvert do
		local p0 = motor.Part0
		local p1 = motor.Part1
		if p0 and p1 then
			local lim = JOINT_LIMITS[motor.Name] or DEFAULT_LIMIT

			local att0 = Instance.new("Attachment")
			att0.Name = "RagdollAtt0_" .. motor.Name
			att0.CFrame = motor.C0
			att0.Parent = p0

			local att1 = Instance.new("Attachment")
			att1.Name = "RagdollAtt1_" .. motor.Name
			att1.CFrame = motor.C1
			att1.Parent = p1

			local socket = Instance.new("BallSocketConstraint")
			socket.Name = "RagdollSocket_" .. motor.Name
			socket.Attachment0 = att0
			socket.Attachment1 = att1
			socket.LimitsEnabled = true
			socket.UpperAngle = lim.upperAngle
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = lim.twistLower
			socket.TwistUpperAngle = lim.twistUpper
			socket.MaxFrictionTorque = 8
			socket.Restitution = 0.05
			socket.Parent = p0

			addNoCollision(p0, p1)
			motor.Enabled = false
			motor:Destroy()
		end
	end

	-- Pairwise NoCollision across all main body limbs so arms/legs/head/torso never jitter against each other
	for i = 1, #limbParts do
		for j = i + 1, #limbParts do
			addNoCollision(limbParts[i], limbParts[j])
		end
	end

	-- 6. Apply gentle natural impulse in the direction of the last blow
	local sizeScale = resolveSizeScale(model, o.sizeScale)
	local isHeavy = if o.isHeavy ~= nil then o.isHeavy else (model:GetAttribute("LastHitHeavy") == true)
	if core then
		local pushDir = computeImpulseDir(model, core, o.hitDir)
		local basePush = if isHeavy then 21.0 else 13.5
		if sizeScale > 1.3 then
			basePush *= 0.62 -- Big golems collapse with weighty momentum
		elseif sizeScale < 0.85 then
			basePush *= 1.08 -- Small critters tumble crisply
		end
		local upLift = if isHeavy then 6.5 else 4.2
		local linearVel = pushDir * basePush + Vector3.new(0, upLift, 0)
		local angVel = Vector3.new(
			rng:NextNumber(-2.6, 2.6),
			rng:NextNumber(-1.4, 1.4),
			rng:NextNumber(-2.6, 2.6)
		)

		if targetPlayer then
			-- Notify owning client to enter Physics state & apply the gentle tumble with 0ms latency!
			combatFeedback:FireClient(targetPlayer, "PlayerRagdoll", model, pushDir, math.floor(basePush * 10), isHeavy)
			pcall(function()
				core.AssemblyLinearVelocity = linearVel
				core.AssemblyAngularVelocity = angVel
			end)
		else
			if hrp then
				pcall(function()
					hrp:SetNetworkOwner(nil)
				end)
			end
			pcall(function()
				core.AssemblyLinearVelocity = linearVel
				core.AssemblyAngularVelocity = angVel
			end)
		end
	end

	-- 7. Wait ~2.5s resting ragdoll -> fast fade-out + client Smoke Poof VFX & light SFX -> clean removal!
	local ragdollDur = o.ragdollDuration or RagdollService.DefaultRagdollDuration
	local fadeDur = o.fadeDuration or RagdollService.DefaultFadeDuration
	local shouldDestroy = if o.destroyModel ~= nil then o.destroyModel else (targetPlayer == nil)

	task.delay(ragdollDur, function()
		if not model.Parent then
			if o.onFinished then
				o.onFinished()
			end
			return
		end

		local liveCore = resolveCorePart(model)
		local poofPos = if liveCore then liveCore.Position else (if hrp then hrp.Position else Vector3.zero)
		if poofPos ~= Vector3.zero then
			combatFeedback:FireAllClients("DeathPoof", model, poofPos, math.floor(sizeScale * 100))
		end

		fadeOutModel(model, fadeDur)

		task.delay(fadeDur + 0.06, function()
			if shouldDestroy and model.Parent then
				model:Destroy()
			end
			if o.onFinished then
				o.onFinished()
			end
		end)
	end)
end

return RagdollService
