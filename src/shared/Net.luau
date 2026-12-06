--!strict
-- Shared remote helper. Server creates all remotes in one folder; clients wait for them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementConfig = require(script.Parent.MovementConfig)

local COMBAT_ACTION_NAME = "CombatAction"
local COMBAT_FEEDBACK_NAME = "CombatFeedback"
local PROJECTILE_FX_NAME = "ProjectileFX"
local AIR_STOMP_NAME = "AirStomp"

local Net = {}

local function getOrCreateFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(MovementConfig.RemoteFolderName)
	if folder and folder:IsA("Folder") then
		return folder
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = MovementConfig.RemoteFolderName
	newFolder.Parent = ReplicatedStorage
	return newFolder
end

local function getOrCreateEvent(name: string): RemoteEvent
	local folder = getOrCreateFolder()
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = folder
	return ev
end

local function waitForEvent(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(MovementConfig.RemoteFolderName)
	local ev = folder:WaitForChild(name)
	assert(ev:IsA("RemoteEvent"), name .. " must be a RemoteEvent")
	return ev
end

function Net.GetOrCreateMovementEvent(): RemoteEvent
	return getOrCreateEvent(MovementConfig.MovementRemoteName)
end

function Net.WaitForMovementEvent(): RemoteEvent
	return waitForEvent(MovementConfig.MovementRemoteName)
end

function Net.GetOrCreateCombatActionEvent(): RemoteEvent
	return getOrCreateEvent(COMBAT_ACTION_NAME)
end

function Net.WaitForCombatActionEvent(): RemoteEvent
	return waitForEvent(COMBAT_ACTION_NAME)
end

function Net.GetOrCreateCombatFeedbackEvent(): RemoteEvent
	return getOrCreateEvent(COMBAT_FEEDBACK_NAME)
end

function Net.WaitForCombatFeedbackEvent(): RemoteEvent
	return waitForEvent(COMBAT_FEEDBACK_NAME)
end

function Net.GetOrCreateProjectileFXEvent(): RemoteEvent
	return getOrCreateEvent(PROJECTILE_FX_NAME)
end

function Net.WaitForProjectileFXEvent(): RemoteEvent
	return waitForEvent(PROJECTILE_FX_NAME)
end

function Net.GetOrCreateAirStompEvent(): RemoteEvent
	return getOrCreateEvent(AIR_STOMP_NAME)
end

function Net.WaitForAirStompEvent(): RemoteEvent
	return waitForEvent(AIR_STOMP_NAME)
end

return Net
