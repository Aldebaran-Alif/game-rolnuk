--!strict
-- Single-writer DataStore Persistence & 5-Slot Save System (pilgrammed-data-save):
--   - ONLY module touching DataStoreService (UpdateAsync only, zero SetAsync)
--   - 90s Session Lease + Fencing Token + Studio takeover guard
--   - Schema v1 validation & fresh per-player templates
--   - Staggered dirty-gated autosave, immediate PlayerRemoving release, parallel BindToClose (<= 25s)
--   - Graceful Studio local fallback when Studio API Services are disabled.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppearanceCatalog = require(Shared:WaitForChild("AppearanceCatalog"))
local Net = require(Shared:WaitForChild("Net"))

local saveSlotAction = Net.GetOrCreateSaveSlotActionEvent()
local profileSync = Net.GetOrCreateProfileSyncEvent()
local settingsAction = Net.GetOrCreateSettingsActionEvent()

local STORE_NAME = "HavenbrookRPG_v1"
local CURRENT_SCHEMA = 1
local LEASE_SEC = 90
local AUTOSAVE_INTERVAL = 45
local CLAIM_WAITS = { 0.5, 1.0, 1.5, 2.0, 2.5 }
local VALID_SLOTS: { [string]: boolean } = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true }
local SLOT_ORDER = { "1", "2", "3", "4", "5" }

export type SaveSlotData = {
	createdAt: number,
	lastPlayed: number,
	playSeconds: number,
	level: number,
	exp: number,
	gold: number,
	bankGold: number,
	potions: number,
	kills: number,
	bestiary: { [string]: number },
	materials: {
		wood: number,
		apple: number,
		slime_gel: number,
		stone: number,
		copper_ore: number,
		iron_ore: number,
		red_berry: number,
		blue_berry: number,
	},
	ownedWeapons: { string },
	ownedGear: { [string]: boolean },
	equipped: {
		helmet: string?,
		armor: string?,
		accessories: { [string]: string },
	},
	skills: { [string]: number },
	souls: {
		unlocked: { [string]: boolean },
		equipped: { string },
	},
	tutorialState: "Pending" | "Active" | "Done",
	tutorialStep: number,
	quests: {
		active: { [string]: { state: "Active" | "ReadyToTurnIn", progress: number } },
		completed: { [string]: number },
		cooldowns: { [string]: number },
	},
	spawnBedId: string?,
	unlockedMirrors: { [string]: boolean },
	appearance: AppearanceCatalog.AppearanceData,
}

export type PlayerSettings = {
	reducedMotion: boolean,
	damageNumbers: boolean,
	guideBeam: boolean,
	showDps: boolean,
	hudScale: number,
	musicVolume: number,
	ambienceVolume: number,
	sfxVolume: number,
	uiVolume: number,
	musicMuted: boolean,
	ambienceMuted: boolean,
	sfxMuted: boolean,
	uiMuted: boolean,
}

export type PlayerDoc = {
	Schema: number,
	Session: { Token: string, JobId: string, ExpiresAt: number, Studio: boolean }?,
	ActiveSlotId: string,
	Settings: PlayerSettings,
	Slots: { [string]: SaveSlotData },
}

type LoadedSession = {
	player: Player,
	key: string,
	token: string,
	doc: PlayerDoc,
	activeSlotId: string?,
	dirty: boolean,
	lost: boolean,
	localFallback: boolean,
	saving: boolean,
	nextAutosaveAt: number,
	lastTickAt: number,
	lastReqAt: number,
}

type SlotActivatedHandler = (player: Player, slot: SaveSlotData, slotId: string) -> ()

local PlayerDataService = {}
local sessions: { [Player]: LoadedSession } = {}
local slotActivatedHandlers: { SlotActivatedHandler } = {}
local inFlightSaves = 0
local dataStore: DataStore? = nil

local function getStore(): DataStore?
	if dataStore then
		return dataStore
	end
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and ds then
		dataStore = ds
		return ds
	end
	return nil
end

local function newDefaultSettings(): PlayerSettings
	return {
		reducedMotion = false,
		damageNumbers = true,
		guideBeam = true,
		showDps = true,
		hudScale = 1.0,
		musicVolume = 0.70,
		ambienceVolume = 0.75,
		sfxVolume = 0.85,
		uiVolume = 0.80,
		musicMuted = false,
		ambienceMuted = false,
		sfxMuted = false,
		uiMuted = false,
	}
end

local function newEmptySlot(nowUnix: number): SaveSlotData
	return {
		createdAt = nowUnix,
		lastPlayed = nowUnix,
		playSeconds = 0,
		level = 1,
		exp = 0,
		gold = 25,
		bankGold = 0,
		potions = 2,
		kills = 0,
		bestiary = {},
		materials = {
			wood = 0,
			apple = 0,
			slime_gel = 0,
			stone = 0,
			copper_ore = 0,
			iron_ore = 0,
			red_berry = 0,
			blue_berry = 0,
		},
		ownedWeapons = { "OldSword", "HealthPotion", "OldPickaxe" },
		ownedGear = {},
		equipped = {
			helmet = nil,
			armor = nil,
			accessories = {},
		},
		skills = {},
		souls = {
			unlocked = {},
			equipped = {},
		},
		tutorialState = "Pending",
		tutorialStep = 0,
		quests = {
			active = {},
			completed = {},
			cooldowns = {},
		},
		spawnBedId = nil,
		unlockedMirrors = {
			havenbrook_plaza_mirror = true,
		},
		appearance = AppearanceCatalog.NewDefault(),
	}
end

local function newDocument(): PlayerDoc
	return {
		Schema = CURRENT_SCHEMA,
		Session = nil,
		ActiveSlotId = "1",
		Settings = newDefaultSettings(),
		Slots = {},
	}
end

local function reconcileSlot(raw: any): SaveSlotData
	local nowUnix = os.time()
	local s = if type(raw) == "table" then raw else newEmptySlot(nowUnix)
	s.createdAt = if type(s.createdAt) == "number" then s.createdAt else nowUnix
	s.lastPlayed = if type(s.lastPlayed) == "number" then s.lastPlayed else nowUnix
	s.playSeconds = if type(s.playSeconds) == "number" then math.max(0, s.playSeconds) else 0
	s.level = if type(s.level) == "number" then math.max(1, math.floor(s.level)) else 1
	s.exp = if type(s.exp) == "number" then math.max(0, math.floor(s.exp)) else 0
	s.gold = if type(s.gold) == "number" then math.max(0, math.floor(s.gold)) else 0
	s.bankGold = if type(s.bankGold) == "number" then math.max(0, math.floor(s.bankGold)) else 0
	s.potions = if type(s.potions) == "number" then math.max(0, math.floor(s.potions)) else 0
	s.kills = if type(s.kills) == "number" then math.max(0, math.floor(s.kills)) else 0
	if type(s.bestiary) ~= "table" then
		s.bestiary = {}
	else
		local cleanBestiary: { [string]: number } = {}
		for k, v in s.bestiary do
			if type(k) == "string" and type(v) == "number" and v >= 0 then
				cleanBestiary[k] = math.floor(v)
			end
		end
		s.bestiary = cleanBestiary
	end
	if type(s.materials) ~= "table" then
		s.materials = {
			wood = 0,
			apple = 0,
			slime_gel = 0,
			stone = 0,
			copper_ore = 0,
			iron_ore = 0,
			red_berry = 0,
			blue_berry = 0,
		}
	else
		s.materials.wood = if type(s.materials.wood) == "number" then math.max(0, math.floor(s.materials.wood)) else 0
		s.materials.apple = if type(s.materials.apple) == "number" then math.max(0, math.floor(s.materials.apple)) else 0
		s.materials.slime_gel = if type(s.materials.slime_gel) == "number" then math.max(0, math.floor(s.materials.slime_gel)) else 0
		s.materials.stone = if type(s.materials.stone) == "number" then math.max(0, math.floor(s.materials.stone)) else 0
		s.materials.copper_ore = if type(s.materials.copper_ore) == "number" then math.max(0, math.floor(s.materials.copper_ore)) else 0
		s.materials.iron_ore = if type(s.materials.iron_ore) == "number" then math.max(0, math.floor(s.materials.iron_ore)) else 0
		s.materials.red_berry = if type(s.materials.red_berry) == "number" then math.max(0, math.floor(s.materials.red_berry)) else 0
		s.materials.blue_berry = if type(s.materials.blue_berry) == "number" then math.max(0, math.floor(s.materials.blue_berry)) else 0
	end
	if type(s.ownedWeapons) ~= "table" or #s.ownedWeapons == 0 then
		s.ownedWeapons = { "OldSword", "HealthPotion", "OldPickaxe" }
	end
	if type(s.ownedGear) ~= "table" then
		s.ownedGear = {}
	end
	if type(s.equipped) ~= "table" then
		s.equipped = { helmet = nil, armor = nil, accessories = {} }
	end
	if type(s.equipped.accessories) ~= "table" then
		s.equipped.accessories = {}
	end
	if type(s.skills) ~= "table" then
		s.skills = {}
	end
	if type(s.souls) ~= "table" then
		s.souls = { unlocked = {}, equipped = {} }
	end
	if type(s.souls.unlocked) ~= "table" then
		s.souls.unlocked = {}
	end
	if type(s.souls.equipped) ~= "table" then
		s.souls.equipped = {}
	else
		local cleanEq: { string } = {}
		local seenSoul: { [string]: boolean } = {}
		for _, sid in s.souls.equipped do
			if type(sid) == "string" and s.souls.unlocked[sid] == true and not seenSoul[sid] and #cleanEq < 4 then
				seenSoul[sid] = true
				table.insert(cleanEq, sid)
			end
		end
		s.souls.equipped = cleanEq
	end
	if s.tutorialState ~= "Pending" and s.tutorialState ~= "Active" and s.tutorialState ~= "Done" then
		s.tutorialState = "Pending"
	end
	s.tutorialStep = if type(s.tutorialStep) == "number" then math.max(0, math.floor(s.tutorialStep)) else 0
	if type(s.quests) ~= "table" then
		s.quests = { active = {}, completed = {}, cooldowns = {} }
	end
	if type(s.quests.active) ~= "table" then
		s.quests.active = {}
	end
	if type(s.quests.completed) ~= "table" then
		s.quests.completed = {}
	end
	if type(s.quests.cooldowns) ~= "table" then
		s.quests.cooldowns = {}
	end
	-- Migrate pre-update starter slots: swap starter MagicBranch -> OldPickaxe if Bandit Trouble hasn't been completed yet
	do
		local weapons = s.ownedWeapons :: { string }
		local hasPick = table.find(weapons, "OldPickaxe") ~= nil
		local completedBandit = (s.quests.completed.bandit_trouble or 0) > 0
		if not hasPick then
			local branchIdx = table.find(weapons, "MagicBranch")
			if branchIdx and not completedBandit then
				weapons[branchIdx] = "OldPickaxe"
			elseif #weapons < 9 then
				table.insert(weapons, "OldPickaxe")
			end
		end
		-- Migrate legacy hotbar "IronArmRelic" weapon -> permanent "iron_arm" Accessory!
		local ironIdx = table.find(weapons, "IronArmRelic")
		if ironIdx then
			table.remove(weapons, ironIdx)
			s.ownedGear["iron_arm"] = true
			local alreadyEq = false
			for _, accId in s.equipped.accessories do
				if accId == "iron_arm" then
					alreadyEq = true
					break
				end
			end
			if not alreadyEq then
				local openKey: string? = nil
				for i = 1, 3 do
					local ks = tostring(i)
					if not s.equipped.accessories[ks] then
						openKey = ks
						break
					end
				end
				if openKey then
					s.equipped.accessories[openKey] = "iron_arm"
				end
			end
		end
	end
	if type(s.unlockedMirrors) ~= "table" then
		s.unlockedMirrors = { havenbrook_plaza_mirror = true }
	end
	s.unlockedMirrors.havenbrook_plaza_mirror = true
	s.appearance = AppearanceCatalog.Sanitize(s.appearance)
	return s :: SaveSlotData
end

local function reconcileDoc(raw: any): PlayerDoc
	assert(type(raw) == "table", "Profile is not a table")
	local ver = tonumber(raw.Schema) or 1
	if ver > CURRENT_SCHEMA then
		error("Profile schema " .. tostring(ver) .. " is newer than server schema " .. tostring(CURRENT_SCHEMA))
	end
	raw.Schema = CURRENT_SCHEMA
	if type(raw.Settings) ~= "table" then
		raw.Settings = newDefaultSettings()
	else
		local st = raw.Settings
		if type(st.reducedMotion) ~= "boolean" then st.reducedMotion = false end
		if type(st.damageNumbers) ~= "boolean" then st.damageNumbers = true end
		if type(st.guideBeam) ~= "boolean" then st.guideBeam = true end
		if type(st.showDps) ~= "boolean" then st.showDps = true end
		if type(st.hudScale) ~= "number" or st.hudScale ~= st.hudScale or math.abs(st.hudScale) == math.huge then
			st.hudScale = 1.0
		else
			st.hudScale = math.clamp(math.floor(st.hudScale * 20 + 0.5) / 20, 0.75, 1.40)
		end
		if type(st.musicVolume) ~= "number" or st.musicVolume ~= st.musicVolume or math.abs(st.musicVolume) == math.huge then
			st.musicVolume = 0.70
		else
			st.musicVolume = math.clamp(math.floor(st.musicVolume * 20 + 0.5) / 20, 0, 1)
		end
		if type(st.ambienceVolume) ~= "number" or st.ambienceVolume ~= st.ambienceVolume or math.abs(st.ambienceVolume) == math.huge then
			st.ambienceVolume = 0.75
		else
			st.ambienceVolume = math.clamp(math.floor(st.ambienceVolume * 20 + 0.5) / 20, 0, 1)
		end
		if type(st.sfxVolume) ~= "number" or st.sfxVolume ~= st.sfxVolume or math.abs(st.sfxVolume) == math.huge then
			st.sfxVolume = 0.85
		else
			st.sfxVolume = math.clamp(math.floor(st.sfxVolume * 20 + 0.5) / 20, 0, 1)
		end
		if type(st.uiVolume) ~= "number" or st.uiVolume ~= st.uiVolume or math.abs(st.uiVolume) == math.huge then
			st.uiVolume = 0.80
		else
			st.uiVolume = math.clamp(math.floor(st.uiVolume * 20 + 0.5) / 20, 0, 1)
		end
		if type(st.musicMuted) ~= "boolean" then st.musicMuted = false end
		if type(st.ambienceMuted) ~= "boolean" then st.ambienceMuted = false end
		if type(st.sfxMuted) ~= "boolean" then st.sfxMuted = false end
		if type(st.uiMuted) ~= "boolean" then st.uiMuted = false end
	end
	if type(raw.Slots) ~= "table" then
		raw.Slots = {}
	end
	for slotId, slotVal in raw.Slots do
		if VALID_SLOTS[slotId] then
			raw.Slots[slotId] = reconcileSlot(slotVal)
		else
			raw.Slots[slotId] = nil
		end
	end
	if type(raw.ActiveSlotId) ~= "string" or not VALID_SLOTS[raw.ActiveSlotId] then
		raw.ActiveSlotId = "1"
	end
	return raw :: PlayerDoc
end

local function isPermanentError(errStr: string): boolean
	local code = tonumber(string.match(errStr, "^(%d%d%d)"))
	if not code then
		return false
	end
	return (code >= 101 and code <= 105) or code == 403 or (code >= 511 and code <= 513)
end

local function buildProfileKey(userId: number): string
	if RunService:IsStudio() then
		local testTag = ServerStorage:GetAttribute("TestProfileKey")
		if typeof(testTag) == "string" and testTag ~= "" then
			return "TEST_" .. testTag .. "_" .. tostring(userId)
		end
		return "STUDIO_" .. tostring(userId)
	end
	return "Player_" .. tostring(userId)
end

local function claimProfile(key: string, userId: number): ("ready" | "locked" | "failed" | "studio_fallback", PlayerDoc?, string)
	local token = HttpService:GenerateGUID(false)
	local isStudio = RunService:IsStudio()
	if isStudio and ServerStorage:GetAttribute("SimulateLoadFailure") == true then
		return "failed", nil, token
	end

	local store = getStore()
	if not store then
		if isStudio then
			return "studio_fallback", newDocument(), token
		end
		return "failed", nil, token
	end

	for attempt = 1, #CLAIM_WAITS + 1 do
		local status: "ready" | "locked" = "locked"
		local loaded: any = nil
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old: any, keyInfo: DataStoreKeyInfo?)
				status = "locked"
				loaded = nil
				local now = os.time()
				if type(old) == "table" and type(old.Session) == "table" then
					local s = old.Session
					local alive = (tonumber(s.ExpiresAt) or 0) > now and s.Token ~= token
					local studioTakeover = isStudio and s.Studio == true
					if alive and not studioTakeover then
						return nil
					end
				end
				local doc = if old == nil then newDocument() else old
				doc.Session = {
					Token = token,
					JobId = game.JobId,
					ExpiresAt = now + LEASE_SEC,
					Studio = isStudio,
				}
				status = "ready"
				loaded = doc
				local userIds = if keyInfo then keyInfo:GetUserIds() else { userId }
				local meta = if keyInfo then keyInfo:GetMetadata() else nil
				return doc, userIds, meta
			end)
		end)

		if ok and status == "ready" then
			local mOk, migrated = pcall(reconcileDoc, loaded)
			if not mOk then
				return "failed", nil, token
			end
			return "ready", migrated, token
		end
		if not ok then
			local errMsg = tostring(err)
			if isStudio and (string.find(errMsg, "API Services", 1, true) or string.find(errMsg, "403", 1, true) or string.find(errMsg, "502", 1, true)) then
				return "studio_fallback", newDocument(), token
			end
			if isPermanentError(errMsg) then
				return "failed", nil, token
			end
		end
		if attempt <= #CLAIM_WAITS then
			task.wait(CLAIM_WAITS[attempt] + math.random() * 0.25)
		end
	end

	return "locked", nil, token
end

local function writeSession(sess: LoadedSession, releaseLease: boolean): boolean
	if sess.lost then
		return false
	end
	if sess.localFallback then
		sess.dirty = false
		return true
	end
	local store = getStore()
	if not store then
		return false
	end

	-- Update play time on active slot before writing
	local nowClock = os.clock()
	local dt = math.max(0, nowClock - sess.lastTickAt)
	sess.lastTickAt = nowClock
	if sess.activeSlotId then
		local active = sess.doc.Slots[sess.activeSlotId]
		if active then
			active.playSeconds += dt
			active.lastPlayed = os.time()
		end
	end

	-- Size check before committing
	local encOk, encoded = pcall(HttpService.JSONEncode, HttpService, sess.doc)
	if not encOk or #encoded > 3_500_000 then
		warn("[PlayerDataService] Skipping save; profile size guard triggered")
		return false
	end

	sess.saving = true
	inFlightSaves += 1
	local fencedOut = false
	local ok, _err = pcall(function()
		store:UpdateAsync(sess.key, function(old: any, keyInfo: DataStoreKeyInfo?)
			fencedOut = false
			if type(old) == "table" and type(old.Session) == "table" then
				local s = old.Session
				if s.Token ~= nil and s.Token ~= sess.token then
					fencedOut = true
					return nil
				end
			end
			local copy = sess.doc
			if releaseLease then
				copy.Session = nil
			else
				copy.Session = {
					Token = sess.token,
					JobId = game.JobId,
					ExpiresAt = os.time() + LEASE_SEC,
					Studio = RunService:IsStudio(),
				}
			end
			local userIds = if keyInfo then keyInfo:GetUserIds() else { sess.player.UserId }
			local meta = if keyInfo then keyInfo:GetMetadata() else nil
			return copy, userIds, meta
		end)
	end)
	inFlightSaves = math.max(0, inFlightSaves - 1)
	sess.saving = false

	if fencedOut then
		sess.lost = true
		if sess.player.Parent then
			sess.player:Kick("Your save session was opened on another server. Rejoin to continue safely.")
		end
		return false
	end

	if ok then
		sess.dirty = false
		if not releaseLease and sess.player.Parent then
			profileSync:FireClient(sess.player, "SavedNotice", {
				at = os.time(),
				localFallback = sess.localFallback,
			})
		end
		return true
	end
	return false
end

local function buildSlotMetaList(doc: PlayerDoc): { [string]: any }
	local summary: { [string]: any } = {}
	for _, slotId in SLOT_ORDER do
		local s = doc.Slots[slotId]
		if s then
			summary[slotId] = {
				exists = true,
				level = s.level,
				gold = s.gold,
				bankGold = s.bankGold,
				playSeconds = math.floor(s.playSeconds),
				createdAt = s.createdAt,
				lastPlayed = s.lastPlayed,
				tutorialState = s.tutorialState,
			}
		else
			summary[slotId] = { exists = false }
		end
	end
	return summary
end

function PlayerDataService.RegisterSlotActivated(fn: SlotActivatedHandler)
	table.insert(slotActivatedHandlers, fn)
end

function PlayerDataService.CanMutate(player: Player): boolean
	local sess = sessions[player]
	return sess ~= nil and not sess.lost and sess.activeSlotId ~= nil
end

function PlayerDataService.GetActiveSlot(player: Player): (SaveSlotData?, string?)
	local sess = sessions[player]
	if not (sess and not sess.lost and sess.activeSlotId) then
		return nil, nil
	end
	return sess.doc.Slots[sess.activeSlotId], sess.activeSlotId
end

function PlayerDataService.GetSettings(player: Player): PlayerSettings?
	local sess = sessions[player]
	return if sess and not sess.lost then sess.doc.Settings else nil
end

function PlayerDataService.MarkDirty(player: Player)
	local sess = sessions[player]
	if sess and not sess.lost then
		sess.dirty = true
	end
end

function PlayerDataService.SaveNow(player: Player): boolean
	local sess = sessions[player]
	if not sess or sess.lost then
		return false
	end
	return writeSession(sess, false)
end

function PlayerDataService.PushProfileState(player: Player)
	local sess = sessions[player]
	if not (sess and not sess.lost and player.Parent) then
		return
	end
	local activeSlot = if sess.activeSlotId then sess.doc.Slots[sess.activeSlotId] else nil
	profileSync:FireClient(player, "Snapshot", {
		activeSlotId = sess.activeSlotId,
		slot = activeSlot,
		settings = sess.doc.Settings,
		localFallback = sess.localFallback,
	})
end

local function activateSlot(player: Player, sess: LoadedSession, slotId: string)
	if not VALID_SLOTS[slotId] then
		return
	end
	local nowUnix = os.time()
	if not sess.doc.Slots[slotId] then
		sess.doc.Slots[slotId] = newEmptySlot(nowUnix)
	end
	local slot = reconcileSlot(sess.doc.Slots[slotId])
	slot.lastPlayed = nowUnix
	sess.doc.Slots[slotId] = slot
	sess.doc.ActiveSlotId = slotId
	sess.activeSlotId = slotId
	sess.lastTickAt = os.clock()
	sess.dirty = true

	player:SetAttribute("ActiveSaveSlot", slotId)
	player:SetAttribute("TutorialState", slot.tutorialState)
	player:SetAttribute("Mat_Wood", slot.materials.wood)
	player:SetAttribute("Mat_Apple", slot.materials.apple)
	player:SetAttribute("Mat_SlimeGel", slot.materials.slime_gel)
	player:SetAttribute("Mat_Stone", slot.materials.stone)
	player:SetAttribute("Mat_CopperOre", slot.materials.copper_ore)
	player:SetAttribute("Mat_IronOre", slot.materials.iron_ore)
	player:SetAttribute("Mat_RedBerry", slot.materials.red_berry)
	player:SetAttribute("Mat_BlueBerry", slot.materials.blue_berry)
	for _, bId in { "Thief", "ArmoredThief", "Mossbud", "Pebble", "LivingRock" } do
		player:SetAttribute("Bestiary_" .. bId, slot.bestiary[bId] or 0)
	end
	player:SetAttribute("SettingDamageNumbers", sess.doc.Settings.damageNumbers)
	player:SetAttribute("SettingGuideBeam", sess.doc.Settings.guideBeam)
	player:SetAttribute("SettingShowDps", sess.doc.Settings.showDps)
	player:SetAttribute("SettingReducedMotion", sess.doc.Settings.reducedMotion)
	player:SetAttribute("SettingHudScale", sess.doc.Settings.hudScale)
	player:SetAttribute("SettingMusicVolume", sess.doc.Settings.musicVolume)
	player:SetAttribute("SettingAmbienceVolume", sess.doc.Settings.ambienceVolume)
	player:SetAttribute("SettingSfxVolume", sess.doc.Settings.sfxVolume)
	player:SetAttribute("SettingUiVolume", sess.doc.Settings.uiVolume)
	player:SetAttribute("SettingMusicMuted", sess.doc.Settings.musicMuted)
	player:SetAttribute("SettingAmbienceMuted", sess.doc.Settings.ambienceMuted)
	player:SetAttribute("SettingSfxMuted", sess.doc.Settings.sfxMuted)
	player:SetAttribute("SettingUiMuted", sess.doc.Settings.uiMuted)

	for _, fn in slotActivatedHandlers do
		fn(player, slot, slotId)
	end

	PlayerDataService.PushProfileState(player)
	profileSync:FireClient(player, "SlotReady", {
		slotId = slotId,
		slot = slot,
		settings = sess.doc.Settings,
		localFallback = sess.localFallback,
	})
end

local started = false

function PlayerDataService.Start()
	if started then
		return
	end
	started = true

	local function handlePlayerJoin(player: Player)
		local key = buildProfileKey(player.UserId)
		local status, doc, token = claimProfile(key, player.UserId)
		if not player.Parent then
			return
		end
		if status == "locked" then
			player:Kick("Your save profile is still closing on another server. Please wait a few seconds and rejoin.")
			return
		elseif status == "failed" or not doc then
			player:Kick("Could not load your save data safely. Please rejoin shortly.")
			return
		end

		local sess: LoadedSession = {
			player = player,
			key = key,
			token = token,
			doc = doc,
			activeSlotId = nil,
			dirty = false,
			lost = false,
			localFallback = (status == "studio_fallback"),
			saving = false,
			nextAutosaveAt = os.clock() + AUTOSAVE_INTERVAL + math.random() * 14,
			lastTickAt = os.clock(),
			lastReqAt = -math.huge,
		}
		sessions[player] = sess

		-- Send 5-Slot Save Select metadata immediately to the Title Screen!
		profileSync:FireClient(player, "SaveMenu", {
			slots = buildSlotMetaList(doc),
			defaultSlot = doc.ActiveSlotId,
			localFallback = sess.localFallback,
		})
	end

	Players.PlayerAdded:Connect(function(p: Player)
		task.spawn(handlePlayerJoin, p)
	end)
	for _, p in Players:GetPlayers() do
		task.spawn(handlePlayerJoin, p)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local sess = sessions[player]
		sessions[player] = nil
		if sess and not sess.lost then
			writeSession(sess, true)
		end
	end)

	-- Save Select & Manual Save actions from Title Screen / Settings
	saveSlotAction.OnServerEvent:Connect(function(player: Player, action: unknown, slotId: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		local sess = sessions[player]
		if not sess or sess.lost then
			return
		end
		local now = os.clock()
		if (now - sess.lastReqAt) < 0.35 then
			return
		end
		sess.lastReqAt = now

		if action == "RequestMenu" then
			profileSync:FireClient(player, "SaveMenu", {
				slots = buildSlotMetaList(sess.doc),
				defaultSlot = sess.doc.ActiveSlotId,
				localFallback = sess.localFallback,
			})
		elseif action == "PlaySlot" and typeof(slotId) == "string" and VALID_SLOTS[slotId] then
			activateSlot(player, sess, slotId)
		elseif action == "ResetSlot" and typeof(slotId) == "string" and VALID_SLOTS[slotId] then
			if sess.activeSlotId == nil then
				sess.doc.Slots[slotId] = nil
				sess.dirty = true
				task.spawn(writeSession, sess, false)
				profileSync:FireClient(player, "SaveMenu", {
					slots = buildSlotMetaList(sess.doc),
					defaultSlot = sess.doc.ActiveSlotId,
					localFallback = sess.localFallback,
				})
			end
		elseif action == "SaveNow" and sess.activeSlotId ~= nil then
			if not sess.saving then
				task.spawn(writeSession, sess, false)
			end
		end
	end)

	settingsAction.OnServerEvent:Connect(function(player: Player, key: unknown, value: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(key) ~= "string" then
			return
		end
		local sess = sessions[player]
		if not sess or sess.lost then
			return
		end
		if key == "hudScale" then
			if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
				return
			end
			local snapped = math.clamp(math.floor(value * 20 + 0.5) / 20, 0.75, 1.40)
			sess.doc.Settings.hudScale = snapped
			player:SetAttribute("SettingHudScale", snapped)
			sess.dirty = true
			PlayerDataService.PushProfileState(player)
			return
		elseif key == "musicVolume" or key == "ambienceVolume" or key == "sfxVolume" or key == "uiVolume" then
			if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
				return
			end
			local snapped = math.clamp(math.floor(value * 20 + 0.5) / 20, 0, 1)
			if key == "musicVolume" then
				sess.doc.Settings.musicVolume = snapped
				player:SetAttribute("SettingMusicVolume", snapped)
			elseif key == "ambienceVolume" then
				sess.doc.Settings.ambienceVolume = snapped
				player:SetAttribute("SettingAmbienceVolume", snapped)
			elseif key == "sfxVolume" then
				sess.doc.Settings.sfxVolume = snapped
				player:SetAttribute("SettingSfxVolume", snapped)
			else
				sess.doc.Settings.uiVolume = snapped
				player:SetAttribute("SettingUiVolume", snapped)
			end
			sess.dirty = true
			PlayerDataService.PushProfileState(player)
			return
		end
		if typeof(value) ~= "boolean" then
			return
		end
		if key == "reducedMotion" then
			sess.doc.Settings.reducedMotion = value
			player:SetAttribute("SettingReducedMotion", value)
		elseif key == "damageNumbers" then
			sess.doc.Settings.damageNumbers = value
			player:SetAttribute("SettingDamageNumbers", value)
		elseif key == "guideBeam" then
			sess.doc.Settings.guideBeam = value
			player:SetAttribute("SettingGuideBeam", value)
		elseif key == "showDps" then
			sess.doc.Settings.showDps = value
			player:SetAttribute("SettingShowDps", value)
		elseif key == "musicMuted" then
			sess.doc.Settings.musicMuted = value
			player:SetAttribute("SettingMusicMuted", value)
		elseif key == "ambienceMuted" then
			sess.doc.Settings.ambienceMuted = value
			player:SetAttribute("SettingAmbienceMuted", value)
		elseif key == "sfxMuted" then
			sess.doc.Settings.sfxMuted = value
			player:SetAttribute("SettingSfxMuted", value)
		elseif key == "uiMuted" then
			sess.doc.Settings.uiMuted = value
			player:SetAttribute("SettingUiMuted", value)
		else
			return
		end
		sess.dirty = true
		PlayerDataService.PushProfileState(player)
	end)

	-- Staggered dirty-gated autosave & lease renewal loop
	task.spawn(function()
		while true do
			task.wait(5)
			local now = os.clock()
			for _, sess in sessions do
				if not sess.lost and not sess.saving and now >= sess.nextAutosaveAt then
					sess.nextAutosaveAt = now + AUTOSAVE_INTERVAL + math.random() * 8
					if sess.dirty or not sess.localFallback then
						task.spawn(writeSession, sess, false)
					end
				end
			end
		end
	end)

	-- Parallel BindToClose (deadline 25s; skipped in Studio so Stop button stays instant)
	game:BindToClose(function()
		if RunService:IsStudio() then
			return
		end
		local deadline = os.clock() + 25
		local pending = 0
		for plr, sess in sessions do
			if not sess.lost then
				pending += 1
				sessions[plr] = nil
				task.spawn(function()
					writeSession(sess, true)
					pending -= 1
				end)
			end
		end
		while (pending > 0 or inFlightSaves > 0) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerDataService
