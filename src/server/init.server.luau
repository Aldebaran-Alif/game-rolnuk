--!strict
-- Main server script: Pilgrammed-inspired R6 Movement authority.
-- Handles rate-limited MovementAction intents, server i-frames for Roll/Dash,
-- server wall-probe validation for Wall Climb, lag-tolerant speed audit, and R6 avatar appearance.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))
local AdminService = require(script:WaitForChild("AdminService"))
local BanditKingBossService = require(script:WaitForChild("BanditKingBossService"))
local BushGatheringService = require(script:WaitForChild("BushGatheringService"))
local CharacterAppearanceService = require(script:WaitForChild("CharacterAppearanceService"))
local CombatService = require(script:WaitForChild("CombatService"))
local DamageService = require(script:WaitForChild("DamageService"))
local EconomyService = require(script:WaitForChild("EconomyService"))
local OreMiningService = require(script:WaitForChild("OreMiningService"))
local PlayerDataService = require(script:WaitForChild("PlayerDataService"))
local PlayerMinionService = require(script:WaitForChild("PlayerMinionService"))
local ProgressionService = require(script:WaitForChild("ProgressionService"))
local QuestDialogueService = require(script:WaitForChild("QuestDialogueService"))
local RagdollService = require(script:WaitForChild("RagdollService"))
local StarterWorldBuilder = require(script:WaitForChild("StarterWorldBuilder"))
local SoulService = require(script:WaitForChild("SoulService"))
local StatEquipmentService = require(script:WaitForChild("StatEquipmentService"))
local ThiefService = require(script:WaitForChild("ThiefService"))
local TreeGatheringService = require(script:WaitForChild("TreeGatheringService"))
local WorldTravelService = require(script:WaitForChild("WorldTravelService"))

Net.InitAllServerRemotes()
local movementEvent = Net.GetOrCreateMovementEvent()
Players.RespawnTime = RagdollService.PlayerRespawnTime

StarterWorldBuilder.BuildAndBind()
WorldTravelService.Start()
CharacterAppearanceService.Start()
StatEquipmentService.Start()
SoulService.Start()
EconomyService.Start()
ThiefService.Start()
BanditKingBossService.Start()
PlayerMinionService.Start()
CombatService.Start()
TreeGatheringService.Start()
BushGatheringService.Start()
OreMiningService.Start()
ProgressionService.Start()
QuestDialogueService.Start()
PlayerDataService.Start()
AdminService.Start()

-- Track enemy-sourced hits on players so 50% carried-Gold death penalty only triggers on combat deaths
DamageService.RegisterPlayerHitHandler(function(player: Player, sourceModel: Model?)
	if sourceModel and Players:GetPlayerFromCharacter(sourceModel) == nil then
		EconomyService.MarkEnemyCombatHit(player)
	end
end)

type PlayerMoveState = {
	timestamps: { number },
	lastDash: number,
	lastDive: number,
	diveStartedAt: number?,
	airJumpsUsed: number,
	wallChains: number,
	climbStartedAt: number?,
	lastClimbEndedAt: number,
	budgetUntil: number,
	budgetBonus: number,
	actionSeq: number,
	lastPos: Vector3?,
	lastPosT: number,
	strikes: number,
}

local playerStates: { [Player]: PlayerMoveState } = {}

local ALLOWED_ACTIONS: { [string]: boolean } = {
	Sprint = true,
	RollDash = true,
	Dive = true,
	DiveEnd = true,
	DoubleJump = true,
	WallClimbStart = true,
	WallClimbEnd = true,
	WallJump = true,
	LongIdle = true,
}

local ALLOWED_ROLL_CLIPS: { [string]: boolean } = {
	Roll = true,
	DashLeft = true,
	DashRight = true,
}

local SAMPLE_INTERVAL = 0.5
local SPEED_SLACK = 1.5
local FLAT_ALLOW = 8

local WALL_PROBE_DIRS = {
	Vector3.new(1, 0, 0),
	Vector3.new(-1, 0, 0),
	Vector3.new(0, 0, 1),
	Vector3.new(0, 0, -1),
	Vector3.new(0.7071, 0, 0.7071),
	Vector3.new(-0.7071, 0, 0.7071),
	Vector3.new(0.7071, 0, -0.7071),
	Vector3.new(-0.7071, 0, -0.7071),
}

local function getState(player: Player): PlayerMoveState
	local s = playerStates[player]
	if s then
		return s
	end
	local ns: PlayerMoveState = {
		timestamps = {},
		lastDash = -math.huge,
		lastDive = -math.huge,
		diveStartedAt = nil,
		airJumpsUsed = 0,
		wallChains = 0,
		climbStartedAt = nil,
		lastClimbEndedAt = -math.huge,
		budgetUntil = 0,
		budgetBonus = 0,
		actionSeq = 0,
		lastPos = nil,
		lastPosT = os.clock(),
		strikes = 0,
	}
	playerStates[player] = ns
	return ns
end

local function isRateLimited(state: PlayerMoveState, now: number): boolean
	local list = state.timestamps
	local cutoff = now - MovementConfig.RateLimitWindow
	local i = 1
	while i <= #list do
		if list[i] < cutoff then
			table.remove(list, i)
		else
			i += 1
		end
	end
	if #list >= MovementConfig.RateLimitMax then
		return true
	end
	table.insert(list, now)
	return false
end

local function grantSpeedBudget(state: PlayerMoveState, now: number, bonus: number, duration: number)
	state.budgetBonus = math.max(if now < state.budgetUntil then state.budgetBonus else 0, bonus)
	state.budgetUntil = math.max(state.budgetUntil, now + duration)
end

local function broadcastClip(character: Model, state: PlayerMoveState, clipName: string)
	state.actionSeq += 1
	character:SetAttribute(MovementConfig.AttrActionClip, clipName)
	character:SetAttribute(MovementConfig.AttrActionSeq, state.actionSeq)
end

local function hasClimbableWallNearby(character: Model, root: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local origin = root.Position + Vector3.new(0, 0.5, 0)
	local reach = MovementConfig.WallServerProbeTolerance

	for _, dir in WALL_PROBE_DIRS do
		local hit = workspace:Raycast(origin, dir * reach, params)
		if hit and hit.Instance and hit.Instance.CanCollide then
			if hit.Instance:GetAttribute("NoParkour") ~= true and math.abs(hit.Normal.Y) < 0.35 then
				return true
			end
		end
	end
	return false
end

movementEvent.OnServerEvent:Connect(function(player: Player, action: unknown, payload: unknown, ...: unknown)
	local now = os.clock()
	local state = getState(player)

	-- 1. Rate limit first
	if isRateLimited(state, now) then
		return
	end

	-- 2. Shape, type & allowlist checks (reject extra args)
	if select("#", ...) > 0 or typeof(action) ~= "string" then
		return
	end
	if #action > 24 or not ALLOWED_ACTIONS[action] then
		return
	end

	-- 3. Context checks
	local character = player.Character
	local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if hum then hum.RootPart else nil
	if not (character and hum and root) or hum.Health <= 0 then
		return
	end
	if hum.RigType ~= Enum.HumanoidRigType.R6 then
		return
	end
	if player:GetAttribute(MovementConfig.AttrLocked) == true or character:GetAttribute(MovementConfig.AttrLocked) == true then
		return
	end

	-- 4. Action handlers
	if action == "LongIdle" then
		if typeof(payload) ~= "boolean" then
			return
		end
		character:SetAttribute(MovementConfig.AttrLongIdleSitting, payload)
	elseif action == "Sprint" then
		if typeof(payload) ~= "boolean" then
			return
		end
		character:SetAttribute(MovementConfig.AttrLongIdleSitting, false)
		player:SetAttribute(MovementConfig.AttrSprinting, payload)
		character:SetAttribute(MovementConfig.AttrSprinting, payload)
		PlayerSpeed.Apply(player, character, hum)
	elseif action == "RollDash" then
		local clipName = "Roll"
		if payload ~= nil then
			if typeof(payload) ~= "string" or #payload > 16 or not ALLOWED_ROLL_CLIPS[payload] then
				return
			end
			clipName = payload
		end
		if now - state.lastDash < MovementConfig.DashServerCooldown then
			return
		end
		state.lastDash = now
		player:SetAttribute(CombatConfig.AttrBlocking, false)
		player:SetAttribute(CombatConfig.AttrParryUntil, 0)
		character:SetAttribute(CombatConfig.AttrBlocking, false)
		character:SetAttribute(CombatConfig.AttrParryUntil, 0)
		PlayerSpeed.Apply(player, character, hum)
		local invulnUntil = workspace:GetServerTimeNow() + MovementConfig.DashIFrameDuration
		player:SetAttribute(MovementConfig.AttrInvulnerableUntil, invulnUntil)
		character:SetAttribute(MovementConfig.AttrInvulnerableUntil, invulnUntil)
		grantSpeedBudget(state, now, MovementConfig.DashAntiCheatBudget, MovementConfig.DashBudgetWindow)
		broadcastClip(character, state, clipName)
	elseif action == "Dive" then
		if payload ~= nil then
			return
		end
		if now - state.lastDive < MovementConfig.DiveServerCooldown or now - state.lastDash < MovementConfig.DashServerCooldown then
			return
		end
		state.lastDash = now
		state.lastDive = now
		state.diveStartedAt = now
		player:SetAttribute(CombatConfig.AttrBlocking, false)
		player:SetAttribute(CombatConfig.AttrParryUntil, 0)
		character:SetAttribute(CombatConfig.AttrBlocking, false)
		character:SetAttribute(CombatConfig.AttrParryUntil, 0)
		PlayerSpeed.Apply(player, character, hum)
		local invulnUntil = workspace:GetServerTimeNow() + MovementConfig.DiveIFrameDuration
		player:SetAttribute(MovementConfig.AttrInvulnerableUntil, invulnUntil)
		character:SetAttribute(MovementConfig.AttrInvulnerableUntil, invulnUntil)
		character:SetAttribute(MovementConfig.AttrDiving, true)
		grantSpeedBudget(state, now, MovementConfig.DiveAntiCheatBudget, MovementConfig.DiveBudgetWindow)
		broadcastClip(character, state, "Dive")
	elseif action == "DiveEnd" then
		if payload ~= nil then
			return
		end
		if state.diveStartedAt ~= nil then
			state.diveStartedAt = nil
			character:SetAttribute(MovementConfig.AttrDiving, false)
			grantSpeedBudget(state, now, MovementConfig.DiveAntiCheatBudget * 0.5, 0.35)
		end
	elseif action == "DoubleJump" then
		if payload ~= nil then
			return
		end
		if state.airJumpsUsed >= MovementConfig.MaxAirJumps then
			return
		end
		state.airJumpsUsed += 1
		grantSpeedBudget(state, now, MovementConfig.DoubleJumpForwardBoost + 6, 0.45)
		broadcastClip(character, state, "DoubleJump")
	elseif action == "WallClimbStart" then
		if payload ~= nil then
			return
		end
		if state.wallChains >= MovementConfig.WallMaxChainsPerGround then
			return
		end
		if not hasClimbableWallNearby(character, root) then
			return
		end
		state.wallChains += 1
		state.climbStartedAt = now
		character:SetAttribute(MovementConfig.AttrWallClimbing, true)
		grantSpeedBudget(state, now, MovementConfig.WallStrafeSpeed + 8, MovementConfig.WallClimbMaxDuration + 0.5)
	elseif action == "WallClimbEnd" then
		if payload ~= nil then
			return
		end
		if state.climbStartedAt ~= nil then
			state.climbStartedAt = nil
			state.lastClimbEndedAt = now
			character:SetAttribute(MovementConfig.AttrWallClimbing, false)
			grantSpeedBudget(state, now, MovementConfig.MantleForwardBoost + 10, 0.55)
		end
	elseif action == "WallJump" then
		if payload ~= nil then
			return
		end
		local recentlyClimbing = state.climbStartedAt ~= nil or (now - state.lastClimbEndedAt <= 0.35)
		if not recentlyClimbing then
			return
		end
		state.climbStartedAt = nil
		state.lastClimbEndedAt = now
		character:SetAttribute(MovementConfig.AttrWallClimbing, false)
		grantSpeedBudget(state, now, MovementConfig.WallJumpOutSpeed + 8, 0.6)
		broadcastClip(character, state, "DoubleJump")
	end
end)

local function resetCharacterAttrs(player: Player, character: Model, state: PlayerMoveState)
	player:SetAttribute(MovementConfig.AttrSprinting, false)
	player:SetAttribute(MovementConfig.AttrInvulnerableUntil, 0)
	if player:GetAttribute("MaxMana") == nil then
		player:SetAttribute("MaxMana", 90)
	end
	player:SetAttribute("Mana", (player:GetAttribute("MaxMana") :: number?) or 90)
	character:SetAttribute(MovementConfig.AttrSprinting, false)
	character:SetAttribute(MovementConfig.AttrWallClimbing, false)
	character:SetAttribute(MovementConfig.AttrDiving, false)
	character:SetAttribute(MovementConfig.AttrLongIdleSitting, false)
	character:SetAttribute(MovementConfig.AttrInvulnerableUntil, 0)
	character:SetAttribute("MaxMana", (player:GetAttribute("MaxMana") :: number?) or 90)
	character:SetAttribute("Mana", (player:GetAttribute("Mana") :: number?) or 90)
	state.airJumpsUsed = 0
	state.wallChains = 0
	state.climbStartedAt = nil
	state.diveStartedAt = nil
	state.lastPos = nil
	state.strikes = 0
end

local function onCharacterAdded(player: Player, character: Model)
	local state = getState(player)
	resetCharacterAttrs(player, character, state)

	local hum = character:WaitForChild("Humanoid") :: Humanoid
	RagdollService.PrepareHumanoid(hum)
	PlayerSpeed.Apply(player, character, hum)

	hum.Died:Connect(function()
		resetCharacterAttrs(player, character, state)
		RagdollService.ApplyRagdoll(character, {
			destroyModel = false,
		})
	end)

	-- Restore player's own classic avatar outfit/colors onto the R6 StarterCharacter
	if player.UserId > 0 then
		task.spawn(function()
			local ok, desc = pcall(function()
				return Players:GetHumanoidDescriptionFromUserIdAsync(player.UserId)
			end)
			if ok and desc and character.Parent and hum.Health > 0 then
				pcall(function()
					hum:ApplyDescriptionAsync(desc)
				end)
			end
		end)
	end
end

local function setupPlayer(player: Player)
	getState(player)
	player:SetAttribute(MovementConfig.AttrSprinting, false)
	player:SetAttribute("MaxMana", 90)
	player:SetAttribute("Mana", 90)
	player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	playerStates[player] = nil
end)

-- Server Heartbeat: ground charge refill, climb timeout cap, and lag-tolerant horizontal speed audit
local acc = 0
RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local state = playerStates[player]
		local char = player.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if not (state and char and hum) or hum.Health <= 0 then
			continue
		end

		if hum.FloorMaterial ~= Enum.Material.Air and state.climbStartedAt == nil then
			state.airJumpsUsed = 0
			state.wallChains = 0
			if state.diveStartedAt and (now - state.diveStartedAt) > 0.25 then
				state.diveStartedAt = nil
				char:SetAttribute(MovementConfig.AttrDiving, false)
			end
		end

		if state.diveStartedAt then
			if (now - state.diveStartedAt) > MovementConfig.DiveMaxServerDuration then
				state.diveStartedAt = nil
				char:SetAttribute(MovementConfig.AttrDiving, false)
			else
				grantSpeedBudget(state, now, MovementConfig.DiveAntiCheatBudget, 0.6)
			end
		end

		if state.climbStartedAt and (now - state.climbStartedAt) > (MovementConfig.WallClimbMaxDuration + 0.5) then
			state.climbStartedAt = nil
			state.lastClimbEndedAt = now
			char:SetAttribute(MovementConfig.AttrWallClimbing, false)
		end
	end

	acc += dt
	if acc < SAMPLE_INTERVAL then
		return
	end
	acc = 0

	for _, player in Players:GetPlayers() do
		local state = playerStates[player]
		local char = player.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local root = if hum then hum.RootPart else nil
		if not (state and hum and root) or hum.Health <= 0 then
			if state then
				state.lastPos = nil
			end
			continue
		end

		local flat = root.Position * Vector3.new(1, 0, 1)
		if state.lastPos and not player:GetAttribute("ServerTeleported") then
			local dist = (flat - state.lastPos).Magnitude
			local elapsed = math.max(now - state.lastPosT, 0.05)
			local bonus = if now < state.budgetUntil then state.budgetBonus else 0
			local externalDash = (player:GetAttribute("DashBudget") :: number?) or 0
			local maxSpeed = hum.WalkSpeed + bonus + externalDash
			local budget = maxSpeed * elapsed * SPEED_SLACK + FLAT_ALLOW
			if dist > budget then
				state.strikes += 1
				if state.strikes >= 3 then
					root.CFrame = CFrame.new(state.lastPos + Vector3.new(0, root.Position.Y, 0))
					state.strikes = 0
				end
			else
				state.strikes = math.max(0, state.strikes - 1)
			end
		end
		player:SetAttribute("ServerTeleported", nil)
		state.lastPos = flat
		state.lastPosT = now
	end
end)
