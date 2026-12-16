--!strict
-- Shared remote helper. Server creates all remotes in one folder; clients wait for them.
-- Zero RemoteFunction:InvokeClient anywhere in the project.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementConfig = require(script.Parent.MovementConfig)

local NAMES = {
	Movement = MovementConfig.MovementRemoteName,
	CombatAction = "CombatAction",
	CombatFeedback = "CombatFeedback",
	ProjectileFX = "ProjectileFX",
	WorldTravel = "WorldTravel",
	DialogueAction = "DialogueAction",
	QuestSync = "QuestSync",
	RewardNotify = "RewardNotify",
	InventorySync = "InventorySync",
	SaveSlotAction = "SaveSlotAction",
	ProfileSync = "ProfileSync",
	CabinetAction = "CabinetAction",
	ShopAction = "ShopAction",
	BankAction = "BankAction",
	SettingsAction = "SettingsAction",
	MenuOpen = "MenuOpen",
	AirStomp = "AirStomp",
	AppearanceAction = "AppearanceAction",
	AdminAction = "AdminAction",
	BossEvent = "BossEvent",
	SoulAction = "SoulAction",
}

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

function Net.InitAllServerRemotes()
	for _, name in NAMES do
		getOrCreateEvent(name)
	end
end

function Net.GetOrCreateMovementEvent(): RemoteEvent return getOrCreateEvent(NAMES.Movement) end
function Net.WaitForMovementEvent(): RemoteEvent return waitForEvent(NAMES.Movement) end

function Net.GetOrCreateCombatActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.CombatAction) end
function Net.WaitForCombatActionEvent(): RemoteEvent return waitForEvent(NAMES.CombatAction) end

function Net.GetOrCreateCombatFeedbackEvent(): RemoteEvent return getOrCreateEvent(NAMES.CombatFeedback) end
function Net.WaitForCombatFeedbackEvent(): RemoteEvent return waitForEvent(NAMES.CombatFeedback) end

function Net.GetOrCreateProjectileFXEvent(): RemoteEvent return getOrCreateEvent(NAMES.ProjectileFX) end
function Net.WaitForProjectileFXEvent(): RemoteEvent return waitForEvent(NAMES.ProjectileFX) end

function Net.GetOrCreateWorldTravelEvent(): RemoteEvent return getOrCreateEvent(NAMES.WorldTravel) end
function Net.WaitForWorldTravelEvent(): RemoteEvent return waitForEvent(NAMES.WorldTravel) end

function Net.GetOrCreateDialogueActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.DialogueAction) end
function Net.WaitForDialogueActionEvent(): RemoteEvent return waitForEvent(NAMES.DialogueAction) end

function Net.GetOrCreateQuestSyncEvent(): RemoteEvent return getOrCreateEvent(NAMES.QuestSync) end
function Net.WaitForQuestSyncEvent(): RemoteEvent return waitForEvent(NAMES.QuestSync) end

function Net.GetOrCreateRewardNotifyEvent(): RemoteEvent return getOrCreateEvent(NAMES.RewardNotify) end
function Net.WaitForRewardNotifyEvent(): RemoteEvent return waitForEvent(NAMES.RewardNotify) end

function Net.GetOrCreateInventorySyncEvent(): RemoteEvent return getOrCreateEvent(NAMES.InventorySync) end
function Net.WaitForInventorySyncEvent(): RemoteEvent return waitForEvent(NAMES.InventorySync) end

function Net.GetOrCreateSaveSlotActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.SaveSlotAction) end
function Net.WaitForSaveSlotActionEvent(): RemoteEvent return waitForEvent(NAMES.SaveSlotAction) end

function Net.GetOrCreateProfileSyncEvent(): RemoteEvent return getOrCreateEvent(NAMES.ProfileSync) end
function Net.WaitForProfileSyncEvent(): RemoteEvent return waitForEvent(NAMES.ProfileSync) end

function Net.GetOrCreateCabinetActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.CabinetAction) end
function Net.WaitForCabinetActionEvent(): RemoteEvent return waitForEvent(NAMES.CabinetAction) end

function Net.GetOrCreateShopActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.ShopAction) end
function Net.WaitForShopActionEvent(): RemoteEvent return waitForEvent(NAMES.ShopAction) end

function Net.GetOrCreateBankActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.BankAction) end
function Net.WaitForBankActionEvent(): RemoteEvent return waitForEvent(NAMES.BankAction) end

function Net.GetOrCreateSettingsActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.SettingsAction) end
function Net.WaitForSettingsActionEvent(): RemoteEvent return waitForEvent(NAMES.SettingsAction) end

function Net.GetOrCreateMenuOpenEvent(): RemoteEvent return getOrCreateEvent(NAMES.MenuOpen) end
function Net.WaitForMenuOpenEvent(): RemoteEvent return waitForEvent(NAMES.MenuOpen) end

function Net.GetOrCreateAirStompEvent(): RemoteEvent return getOrCreateEvent(NAMES.AirStomp) end
function Net.WaitForAirStompEvent(): RemoteEvent return waitForEvent(NAMES.AirStomp) end

function Net.GetOrCreateAppearanceActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.AppearanceAction) end
function Net.WaitForAppearanceActionEvent(): RemoteEvent return waitForEvent(NAMES.AppearanceAction) end

function Net.GetOrCreateAdminActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.AdminAction) end
function Net.WaitForAdminActionEvent(): RemoteEvent return waitForEvent(NAMES.AdminAction) end

function Net.GetOrCreateBossEvent(): RemoteEvent return getOrCreateEvent(NAMES.BossEvent) end
function Net.WaitForBossEvent(): RemoteEvent return waitForEvent(NAMES.BossEvent) end

function Net.GetOrCreateSoulActionEvent(): RemoteEvent return getOrCreateEvent(NAMES.SoulAction) end
function Net.WaitForSoulActionEvent(): RemoteEvent return waitForEvent(NAMES.SoulAction) end

return Net
