--!strict
-- Server-Authoritative Admin & Tester Command Registry (fwjelaa-secure-remotes):
--   - Permission resolved strictly on the Server by UserId (game.CreatorId, explicit allowlist, or Studio).
--   - Per-command minimum role ("Tester" | "Admin"), per-player rate limit, strict argument validation,
--     and audit logging on every call. Never trusts client flags or usernames.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local Stormbreaker = require(script.Parent:WaitForChild("Stormbreaker"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))
local WorldTravelService = require(script.Parent:WaitForChild("WorldTravelService"))

export type AdminRole = "Tester" | "Admin"

local ROLE_RANK: { [AdminRole]: number } = {
	Tester = 1,
	Admin = 2,
}

-- Add extra live-server Admin / Tester Roblox UserIds here (game.CreatorId & Studio are granted automatically).
local ADMIN_USER_IDS: { [number]: boolean } = {}
local TESTER_USER_IDS: { [number]: boolean } = {}

local RATE_WINDOW = 2.0
local RATE_MAX = 14

type TeleportPreset = {
	id: string,
	label: string,
	cf: CFrame,
}

local TELEPORT_PRESETS: { TeleportPreset } = {
	{ id = "grotto", label = "Dead Man's Grotto", cf = CFrame.new(-336, 22, -46) },
	{ id = "cold_trail", label = "Cold Trail Cliff", cf = CFrame.new(-178, 32, 4) },
	{ id = "havenbrook", label = "Havenbrook Village", cf = CFrame.new(8, 11.5, -36) },
	{ id = "inn", label = "Havenbrook Inn (2F)", cf = CFrame.new(-34, 24.5, -42) },
	{ id = "prairie", label = "The Prairie", cf = CFrame.new(196, 15.5, 0) },
	{ id = "windmill", label = "Windmill Highlands", cf = CFrame.new(-16, 19.5, -104) },
	{ id = "bandit_mine", label = "Bandit Mine", cf = CFrame.new(196, 14, -222) },
	{ id = "kings_den", label = "Bandit King's Den", cf = CFrame.new(286, 16, -166) },
	{ id = "forest_hub", label = "The Forest (Hub)", cf = CFrame.new(716, 25.5, 16) },
	{ id = "forest_mirror", label = "Forest Trailhead", cf = CFrame.new(386, 20, 12) },
	{ id = "bjorn_cave", label = "Bjorn Cave", cf = CFrame.new(470, 20, -396) },
	{ id = "theodore", label = "Theodore's Cabin", cf = CFrame.new(515, 33.5, 290) },
	{ id = "forest_dock", label = "Forest Coast Dock", cf = CFrame.new(1204, 5, 270) },
	{ id = "big_bay", label = "Big Bay Beach", cf = CFrame.new(742, 6.5, -520) },
	{ id = "jared_house", label = "Jared's House", cf = CFrame.new(638, 6.0, -572) },
	{ id = "dojo", label = "Dojo's Approach", cf = CFrame.new(535, 33.5, -650) },
	{ id = "desert", label = "Desert Outpost", cf = CFrame.new(1186, 16.0, -14) },
	{ id = "outpost", label = "Mountain Outpost", cf = CFrame.new(-576, 179.5, -242) },
	{ id = "ice_gauntlet", label = "Ice Gauntlet", cf = CFrame.new(-565, 146, -110) },
}

local TELEPORT_BY_ID: { [string]: TeleportPreset } = {}
for _, tp in TELEPORT_PRESETS do
	TELEPORT_BY_ID[tp.id] = tp
end

local TIME_PRESETS: { [string]: number } = {
	Dawn = 6.5,
	Noon = 13.5,
	Sunset = 17.75,
	Night = 22.0,
}

local AdminService = {}
local started = false
local rateBuckets: { [Player]: { number } } = {}
local adminRemote: RemoteEvent

local function resolveRole(player: Player): AdminRole?
	if RunService:IsStudio() then
		return "Admin"
	end
	if game.CreatorType == Enum.CreatorType.User and game.CreatorId > 0 and player.UserId == game.CreatorId then
		return "Admin"
	end
	if ADMIN_USER_IDS[player.UserId] then
		return "Admin"
	end
	if TESTER_USER_IDS[player.UserId] then
		return "Tester"
	end
	return nil
end

local function hasRole(player: Player, minRole: AdminRole): boolean
	local role = resolveRole(player)
	if not role then
		return false
	end
	return ROLE_RANK[role] >= ROLE_RANK[minRole]
end

local function isRateLimited(player: Player, now: number): boolean
	local bucket = rateBuckets[player]
	if not bucket then
		bucket = {}
		rateBuckets[player] = bucket
	end
	local cutoff = now - RATE_WINDOW
	local write = 1
	for i = 1, #bucket do
		if bucket[i] >= cutoff then
			bucket[write] = bucket[i]
			write += 1
		end
	end
	for i = write, #bucket do
		bucket[i] = nil
	end
	if #bucket >= RATE_MAX then
		return true
	end
	table.insert(bucket, now)
	return false
end

local function sendResult(player: Player, ok: boolean, message: string)
	adminRemote:FireClient(player, "Result", ok, message)
end

local function audit(player: Player, cmd: string, detail: string)
	print(string.format("[AdminAudit] %s (%d) -> %s %s", player.Name, player.UserId, cmd, detail))
end

local function isFiniteNumber(v: unknown): boolean
	return typeof(v) == "number" and v == v and math.abs(v) < math.huge
end

type CommandDef = {
	minRole: AdminRole,
	run: (player: Player, arg: unknown) -> (boolean, string),
}

local COMMANDS: { [string]: CommandDef } = {
	HealFull = {
		minRole = "Tester",
		run = function(player: Player)
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if not (char and hum) or hum.Health <= 0 then
				return false, "Character not alive."
			end
			hum.Health = hum.MaxHealth
			local maxM = (char:GetAttribute("MaxMana") :: number?) or (player:GetAttribute("MaxMana") :: number?) or 60
			player:SetAttribute("Mana", maxM)
			char:SetAttribute("Mana", maxM)
			player:SetAttribute(CombatConfig.AttrGuardBrokenUntil, 0)
			player:SetAttribute(CombatConfig.AttrHitstunUntil, 0)
			char:SetAttribute(CombatConfig.AttrGuardBrokenUntil, 0)
			char:SetAttribute(CombatConfig.AttrHitstunUntil, 0)
			PlayerSpeed.Apply(player, char, hum)
			return true, "Full HP, Mana & cleared status."
		end,
	},

	ToggleGodMode = {
		minRole = "Tester",
		run = function(player: Player)
			local nextVal = not (player:GetAttribute("AdminGodMode") == true)
			player:SetAttribute("AdminGodMode", nextVal)
			if player.Character then
				player.Character:SetAttribute("AdminGodMode", nextVal)
			end
			return true, if nextVal then "God Mode: ON" else "God Mode: OFF"
		end,
	},

	SetSpeedMult = {
		minRole = "Tester",
		run = function(player: Player, arg: unknown)
			if not isFiniteNumber(arg) then
				return false, "Invalid speed multiplier."
			end
			local mult = math.clamp(arg :: number, 1.0, 4.0)
			player:SetAttribute("AdminSpeedMult", mult)
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if char and hum then
				PlayerSpeed.Apply(player, char, hum)
			end
			return true, string.format("Walk Speed: %.1fx", mult)
		end,
	},

	ToggleJumpBoost = {
		minRole = "Tester",
		run = function(player: Player)
			local nextVal = not (player:GetAttribute("AdminJumpBoost") == true)
			player:SetAttribute("AdminJumpBoost", nextVal)
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if hum then
				hum.UseJumpPower = true
				hum.JumpPower = if nextVal then 95 else 50
			end
			return true, if nextVal then "Jump Boost: ON (95)" else "Jump Boost: OFF (50)"
		end,
	},

	KillSelf = {
		minRole = "Tester",
		run = function(player: Player)
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if not hum or hum.Health <= 0 then
				return false, "Already dead."
			end
			hum.Health = 0
			return true, "Killed self (testing death fade)."
		end,
	},

	ClearCooldowns = {
		minRole = "Tester",
		run = function(player: Player)
			local attrs = {
				CombatConfig.AttrHeavyCooldownUntil,
				CombatConfig.AttrBranchHeavyCooldownUntil,
				CombatConfig.AttrComboCooldownUntil,
				CombatConfig.AttrGuardBrokenUntil,
				CombatConfig.AttrHitstunUntil,
			}
			for _, a in attrs do
				player:SetAttribute(a, 0)
				if player.Character then
					player.Character:SetAttribute(a, 0)
				end
			end
			return true, "All combat cooldowns cleared."
		end,
	},

	Teleport = {
		minRole = "Tester",
		run = function(player: Player, arg: unknown)
			if typeof(arg) ~= "string" or #arg > 32 then
				return false, "Invalid teleport target."
			end
			local preset = TELEPORT_BY_ID[arg]
			if not preset then
				return false, "Unknown teleport location."
			end
			local char = player.Character
			if not (char and char:FindFirstChild("HumanoidRootPart")) then
				return false, "Character unavailable for warp."
			end
			WorldTravelService.SafeWarpCharacter(player, preset.cf, true)
			return true, "Warped to " .. preset.label
		end,
	},

	UnlockAllMirrors = {
		minRole = "Tester",
		run = function(player: Player)
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot then
				return false, "No active save slot."
			end
			for mirrorId in pairs(WorldZones.Mirrors) do
				slot.unlockedMirrors[mirrorId] = true
				player:SetAttribute("MirrorUnlocked_" .. mirrorId, true)
			end
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			return true, "Unlocked all Fast-Travel Mirrors!"
		end,
	},

	GiveGold = {
		minRole = "Admin",
		run = function(player: Player, arg: unknown)
			if not isFiniteNumber(arg) then
				return false, "Invalid Gold amount."
			end
			local amt = math.floor(math.clamp(arg :: number, 1, 100000))
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot then
				return false, "No active save slot."
			end
			slot.gold = math.clamp(slot.gold + amt, 0, 9_999_999)
			player:SetAttribute("Gold", slot.gold)
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			return true, string.format("Added +%dG (Total %dG)", amt, slot.gold)
		end,
	},

	GiveBankGold = {
		minRole = "Admin",
		run = function(player: Player, arg: unknown)
			if not isFiniteNumber(arg) then
				return false, "Invalid Bank Gold amount."
			end
			local amt = math.floor(math.clamp(arg :: number, 1, 100000))
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot then
				return false, "No active save slot."
			end
			slot.bankGold = math.clamp(slot.bankGold + amt, 0, 9_999_999)
			player:SetAttribute("BankGold", slot.bankGold)
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			return true, string.format("Added +%d Bank Gold", amt)
		end,
	},

	AddLevels = {
		minRole = "Admin",
		run = function(player: Player, arg: unknown)
			if not isFiniteNumber(arg) then
				return false, "Invalid level count."
			end
			local count = math.floor(math.clamp(arg :: number, 1, 20))
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot then
				return false, "No active save slot."
			end
			-- Grant enough EXP per level via ProgressionService so Level + SP + Stats update cleanly
			for _ = 1, count do
				local nextExp = (player:GetAttribute("NextExp") :: number?) or 60
				ProgressionService.GrantReward(player, 0, nextExp, "AdminLevel")
			end
			return true, string.format("Leveled up +%d (Lv.%d)", count, slot.level)
		end,
	},

	GivePotions = {
		minRole = "Admin",
		run = function(player: Player, arg: unknown)
			if not isFiniteNumber(arg) then
				return false, "Invalid potion count."
			end
			local amt = math.floor(math.clamp(arg :: number, 1, 50))
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot then
				return false, "No active save slot."
			end
			slot.potions = math.clamp(slot.potions + amt, 0, 99)
			player:SetAttribute("Potions", slot.potions)
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			return true, string.format("Added +%d Potions (Total %d)", amt, slot.potions)
		end,
	},

	GiveMaterialsPack = {
		minRole = "Admin",
		run = function(player: Player)
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot then
				return false, "No active save slot."
			end
			local m = slot.materials
			m.wood = math.clamp((m.wood or 0) + 25, 0, 9999)
			m.apple = math.clamp((m.apple or 0) + 25, 0, 9999)
			m.slime_gel = math.clamp((m.slime_gel or 0) + 25, 0, 9999)
			m.stone = math.clamp((m.stone or 0) + 25, 0, 9999)
			m.copper_ore = math.clamp((m.copper_ore or 0) + 25, 0, 9999)
			m.iron_ore = math.clamp((m.iron_ore or 0) + 25, 0, 9999)
			player:SetAttribute("Mat_Wood", m.wood)
			player:SetAttribute("Mat_Apple", m.apple)
			player:SetAttribute("Mat_SlimeGel", m.slime_gel)
			player:SetAttribute("Mat_Stone", m.stone)
			player:SetAttribute("Mat_CopperOre", m.copper_ore)
			player:SetAttribute("Mat_IronOre", m.iron_ore)
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			return true, "+25 All Materials (Wood, Apple, Gel, Stone, Ores)"
		end,
	},

	GiveWeapon = {
		minRole = "Admin",
		run = function(player: Player, arg: unknown)
			if typeof(arg) ~= "string" or #arg > 32 then
				return false, "Invalid weapon id."
			end
			if arg == "ALL" then
				local granted = 0
				for _, wid in WeaponCatalog.OrderedIds do
					if wid ~= "HealthPotion" then
						local ok = CombatService.GrantWeapon(player, wid)
						if ok then
							granted += 1
						end
					end
				end
				return true, string.format("Granted %d new weapons (all owned)!", granted)
			end
			if not (WeaponCatalog.Defs :: any)[arg] then
				return false, "Unknown weapon: " .. arg
			end
			local ok = CombatService.GrantWeapon(player, arg)
			return true, if ok then ("Granted " .. arg) else ("Already owned: " .. arg)
		end,
	},

	EquipStormbreaker = {
		minRole = "Admin",
		run = function(player: Player)
			return Stormbreaker.Toggle(player)
		end,
	},

	GiveAllGear = {
		minRole = "Admin",
		run = function(player: Player)
			local granted = 0
			for _, gearId in EquipmentCatalog.OrderedIds do
				if StatEquipmentService.GrantGear(player, gearId) then
					granted += 1
				end
			end
			StatEquipmentService.Recalculate(player, true)
			return true, string.format("Granted %d new gear items (all owned)!", granted)
		end,
	},

	SaveProfileNow = {
		minRole = "Tester",
		run = function(player: Player)
			local ok = PlayerDataService.SaveNow(player)
			return ok, if ok then "Profile saved!" else "Save skipped or unavailable."
		end,
	},

	ReopenCustomizer = {
		minRole = "Tester",
		run = function(player: Player)
			player:SetAttribute("NeedsCustomize", true)
			return true, "Re-opened Character Customizer."
		end,
	},

	SetTimeOfDay = {
		minRole = "Tester",
		run = function(_player: Player, arg: unknown)
			if typeof(arg) ~= "string" or not TIME_PRESETS[arg] then
				return false, "Invalid time preset."
			end
			Lighting.ClockTime = TIME_PRESETS[arg]
			return true, "Time set to " .. arg
		end,
	},

	ClearNearbyEnemies = {
		minRole = "Admin",
		run = function(player: Player)
			local char = player.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if not (hrp and hrp:IsA("BasePart")) then
				return false, "Character unavailable."
			end
			local enemiesFolder = workspace:FindFirstChild("Enemies")
			if not enemiesFolder then
				return true, "No enemies folder active."
			end
			local killed = 0
			for _, m in enemiesFolder:GetChildren() do
				if m:IsA("Model") then
					local eHrp = m:FindFirstChild("HumanoidRootPart")
					local eHum = m:FindFirstChildOfClass("Humanoid")
					if eHrp and eHrp:IsA("BasePart") and eHum and eHum.Health > 0 then
						if (eHrp.Position - hrp.Position).Magnitude <= 140 then
							eHum.Health = 0
							killed += 1
						end
					end
				end
			end
			return true, string.format("Cleared %d nearby enemies (140 studs).", killed)
		end,
	},
}

local function bindPlayer(player: Player)
	local role = resolveRole(player)
	player:SetAttribute("AdminRole", role)
	player:SetAttribute("AdminGodMode", false)
	player:SetAttribute("AdminSpeedMult", 1)
	player:SetAttribute("AdminJumpBoost", false)

	player.CharacterAdded:Connect(function(char: Model)
		if player:GetAttribute("AdminGodMode") == true then
			char:SetAttribute("AdminGodMode", true)
		end
		if player:GetAttribute("AdminJumpBoost") == true then
			local hum = char:WaitForChild("Humanoid", 5)
			if hum and hum:IsA("Humanoid") then
				hum.UseJumpPower = true
				hum.JumpPower = 95
			end
		end
	end)
end

function AdminService.Start()
	if started then
		return
	end
	started = true

	adminRemote = Net.GetOrCreateAdminActionEvent()

	for _, p in Players:GetPlayers() do
		bindPlayer(p)
	end
	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(function(p: Player)
		rateBuckets[p] = nil
	end)

	adminRemote.OnServerEvent:Connect(function(player: Player, cmdName: unknown, arg: unknown, ...: unknown)
		-- 1. Reject extra args & unauthorized callers immediately (fail closed)
		if select("#", ...) > 0 or typeof(cmdName) ~= "string" or #cmdName > 32 then
			return
		end
		local def = COMMANDS[cmdName]
		if not def then
			return
		end
		if not hasRole(player, def.minRole) then
			return
		end

		-- 2. Rate limit per admin
		local now = os.clock()
		if isRateLimited(player, now) then
			sendResult(player, false, "Rate limited — wait a moment.")
			return
		end

		-- 3. Execute & audit log
		local ok, msg = def.run(player, arg)
		audit(player, cmdName, tostring(arg or ""))
		sendResult(player, ok, msg)
	end)
end

return AdminService
