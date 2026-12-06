--!strict
-- Server-authoritative Air Stomp / Fast Fall combat service.
-- Validates client Start/Impact intents (rate limit, cooldown, NaN/type, position tolerance,
-- server-tracked peak height, ground proximity), computes dynamic height-scaled damage & AoE
-- radius, applies damage via workspace:GetPartBoundsInRadius + DamageService, and broadcasts
-- VFX to nearby onlookers (<= 250 studs, skipping caster).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))

local airStompEvent = Net.GetOrCreateAirStompEvent()
local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

-- Guard against duplicate Script instances synced into ServerScriptService
if airStompEvent:GetAttribute("_AirStompServerBound") == true then
	return
end
airStompEvent:SetAttribute("_AirStompServerBound", true)

-- ================================================================ Types & Config
type PlayerStompState = {
	timestamps: { number },
	lastImpactAt: number,
	stompStartedAt: number?,
	stompPeakY: number,
	wasAirborne: boolean,
	airPeakY: number,
}

local CONFIG = table.freeze({
	BaseDamage = 20,
	MinDamage = 25,
	MaxDamage = 100,
	BaseRadius = 10,
	RadiusPerStud = 0.1,
	MaxBonusRadius = 10,
	Cooldown = 1.35, -- Slight latency margin vs client 1.5s cooldown
	RateLimitWindow = 4.0,
	RateLimitMax = 8,
	MaxPosTolerance = 18, -- Studs lag tolerance between clientPos and server HRP
	MaxStompAirTime = 10.0,
	PingFallSlack = 12, -- Accounts for 60-100ms RTT at -140 studs/s
	VfxBroadcastRadius = 250,
	AllowPvP = false, -- Matches PvE CombatService; flip true if PvP is enabled
})

local playerStates: { [Player]: PlayerStompState } = {}

-- ================================================================ Pure Formula Helpers
local function computeDamage(fallDistance: number): number
	return math.clamp(CONFIG.BaseDamage + fallDistance, CONFIG.MinDamage, CONFIG.MaxDamage)
end

local function computeRadius(fallDistance: number): number
	return CONFIG.BaseRadius + math.clamp(fallDistance * CONFIG.RadiusPerStud, 0, CONFIG.MaxBonusRadius)
end

local function isFiniteNumber(n: any): boolean
	return typeof(n) == "number" and n == n and math.abs(n) < 1e6
end

local function isFiniteVector3(v: any): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	return isFiniteNumber(v.X) and isFiniteNumber(v.Y) and isFiniteNumber(v.Z)
end

-- ================================================================ State & Rate Limiting
local function getState(player: Player): PlayerStompState
	local s = playerStates[player]
	if s then
		return s
	end
	local ns: PlayerStompState = {
		timestamps = {},
		lastImpactAt = -math.huge,
		stompStartedAt = nil,
		stompPeakY = -math.huge,
		wasAirborne = false,
		airPeakY = -math.huge,
	}
	playerStates[player] = ns
	return ns
end

local function isRateLimited(state: PlayerStompState, now: number): boolean
	local list = state.timestamps
	local cutoff = now - CONFIG.RateLimitWindow
	local i = 1
	while i <= #list do
		if list[i] < cutoff then
			table.remove(list, i)
		else
			i += 1
		end
	end
	if #list >= CONFIG.RateLimitMax then
		return true
	end
	table.insert(list, now)
	return false
end

local function getAliveRoot(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char or not char.Parent then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local rootInst = char:FindFirstChild("HumanoidRootPart")
	if not (hum and hum.Health > 0 and rootInst and rootInst:IsA("BasePart")) then
		return nil, nil, nil
	end
	return char, hum, rootInst
end

local function sampleGround(character: Model, origin: Vector3, maxDepth: number): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	return workspace:Raycast(origin + Vector3.new(0, 3.0, 0), Vector3.new(0, -(maxDepth + 3.0), 0), params)
end

-- Track server-side airborne peak Y so client cannot spoof fallDistance from flat ground
local trackAcc = 0
RunService.Heartbeat:Connect(function(dt: number)
	trackAcc += dt
	if trackAcc < 0.08 then
		return
	end
	trackAcc = 0

	for _, player in Players:GetPlayers() do
		local state = playerStates[player]
		if not state then
			continue
		end
		local _, hum, root = getAliveRoot(player)
		if not (hum and root) then
			state.wasAirborne = false
			state.airPeakY = -math.huge
			state.stompStartedAt = nil
			continue
		end

		local y = root.Position.Y
		if hum.FloorMaterial == Enum.Material.Air then
			if not state.wasAirborne then
				state.wasAirborne = true
				state.airPeakY = y
			elseif y > state.airPeakY then
				state.airPeakY = y
			end
			if state.stompStartedAt and y > state.stompPeakY then
				state.stompPeakY = y
			end
		elseif not state.stompStartedAt then
			-- Keep brief airborne memory until landing packet arrives or player stays grounded
			state.wasAirborne = false
			state.airPeakY = y
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	playerStates[player] = nil
end)

-- ================================================================ Remote Handler
airStompEvent.OnServerEvent:Connect(function(player: Player, action: any, arg1: any, arg2: any)
	local now = os.clock()
	local state = getState(player)
	if isRateLimited(state, now) then
		return
	end

	local char, hum, root = getAliveRoot(player)
	if not (char and hum and root) then
		return
	end

	if action == "Start" then
		if (now - state.lastImpactAt) < CONFIG.Cooldown then
			return
		end
		-- Record authoritative high-water Y from live position and recent airborne peak
		state.stompStartedAt = now
		state.stompPeakY = math.max(root.Position.Y, state.airPeakY)
		return
	end

	if action ~= "Impact" then
		return
	end

	-- Validate cooldown, active start intent, types, NaN/Inf, and position proximity
	if (now - state.lastImpactAt) < CONFIG.Cooldown then
		return
	end
	if not state.stompStartedAt or (now - state.stompStartedAt) > CONFIG.MaxStompAirTime then
		state.stompStartedAt = nil
		return
	end
	if not isFiniteVector3(arg1) or not isFiniteNumber(arg2) then
		return
	end

	local clientPos: Vector3 = arg1
	local clientFall: number = arg2
	if clientFall < 0 then
		return
	end

	-- Validate XZ tightly while tolerating vertical physics-replication lag at -140 studs/s
	local horizDist = Vector3.new(clientPos.X - root.Position.X, 0, clientPos.Z - root.Position.Z).Magnitude
	local vertLag = root.Position.Y - clientPos.Y
	if horizDist > CONFIG.MaxPosTolerance or vertLag > 85 or vertLag < -16 then
		return
	end

	-- Raycast straight down from server-authoritative XZ to find solid ground beneath the plunge
	local probeOrigin = Vector3.new(root.Position.X, math.max(root.Position.Y, clientPos.Y), root.Position.Z)
	local probeDepth = math.clamp(math.max(18, vertLag + 18), 18, 120)
	local floorHit = sampleGround(char, probeOrigin, probeDepth)
	if not floorHit or math.abs(floorHit.Position.Y - clientPos.Y) > 12 then
		state.stompStartedAt = nil
		return
	end

	-- Compute true drop height from server peak Y down to the verified floor (immune to Y replication lag)
	local serverDrop = math.max(0, state.stompPeakY - floorHit.Position.Y)
	if serverDrop < 2.0 and not state.wasAirborne and clientFall < 1.5 then
		state.stompStartedAt = nil
		return
	end
	local verifiedFall = math.clamp(clientFall, 0, serverDrop + CONFIG.PingFallSlack)

	state.stompStartedAt = nil
	state.wasAirborne = false
	state.airPeakY = root.Position.Y
	state.lastImpactAt = now

	local impactPos = floorHit.Position
	local damage = computeDamage(verifiedFall)
	local radius = computeRadius(verifiedFall)
	local knockbackPower = 24 + math.clamp(verifiedFall * 0.35, 0, 28)

	-- AoE enemy detection via workspace:GetPartBoundsInRadius (deduplicated per Model)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { char }
	local parts = workspace:GetPartBoundsInRadius(impactPos, radius, overlap)

	local hitModels: { [Model]: boolean } = {}
	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if not model or model == char or hitModels[model] then
			continue
		end
		local targetHum = model:FindFirstChildOfClass("Humanoid")
		local targetRoot = model:FindFirstChild("HumanoidRootPart")
		if not (targetHum and targetHum.Health > 0 and targetRoot and targetRoot:IsA("BasePart")) then
			continue
		end
		if not CONFIG.AllowPvP and Players:GetPlayerFromCharacter(model) ~= nil then
			continue
		end

		hitModels[model] = true
		local diff = targetRoot.Position - impactPos
		local flatDir = Vector3.new(diff.X, 0, diff.Z)
		local kbDir = if flatDir.Magnitude > 1e-3 then flatDir.Unit else Vector3.new(0, 0, -1)
		local hpBefore = targetHum.Health
		local outcome = DamageService.ApplyDamage(model, damage, char, kbDir, knockbackPower, true)
		local tookDamage = (outcome == "Hit" or outcome == "GuardBroken" or outcome == "Blocked")
			and (targetHum.Health < hpBefore)
		if tookDamage then
			local liftY = 58 + math.clamp(verifiedFall * 0.45, 0, 26)
			local launchVel = kbDir * (knockbackPower * 0.45) + Vector3.new(0, liftY, 0)
			-- Jumping disengages the Humanoid ground spring so grounded NPCs reliably launch upward
			targetHum:ChangeState(Enum.HumanoidStateType.Jumping)
			targetRoot.AssemblyLinearVelocity = launchVel
			task.defer(function()
				if targetRoot.Parent then
					targetRoot.AssemblyLinearVelocity = launchVel
				end
			end)
			if targetHum.Health > 0 then
				local airborneDur = math.clamp(1.0 + verifiedFall * 0.008, 1.0, 1.6)
				combatFeedback:FireAllClients("Airborne", model, char, math.floor(airborneDur * 10 + 0.5), kbDir, liftY, true)
			end
		end
	end

	-- Replicate VFX payload only to nearby onlookers (skip caster who predicted locally)
	for _, other in Players:GetPlayers() do
		if other == player then
			continue
		end
		local _, _, otherRoot = getAliveRoot(other)
		if otherRoot and (otherRoot.Position - impactPos).Magnitude <= CONFIG.VfxBroadcastRadius then
			airStompEvent:FireClient(other, "VFX", char, impactPos, verifiedFall)
		end
	end
end)

-- ================================================================ Load-Time Self-Check
assert(computeDamage(0) == 25 and computeDamage(5) == 25, "Min damage clamp failed")
assert(computeDamage(40) == 60 and computeDamage(150) == 100, "Damage scaling/cap failed")
assert(computeRadius(0) == 10 and computeRadius(50) == 15 and computeRadius(200) == 20, "Radius formula failed")
