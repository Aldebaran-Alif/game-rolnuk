--!strict
-- Server-Authoritative 4-Slot Boss Soul Service (pilgrammed-progression / pilgrammed-combat):
--   - Manages unlocking Boss Souls, equipping/unequipping up to 4 active slots (OUT OF COMBAT ONLY!),
--     8-second combat-tag tracking (Player/Character `InCombat` attribute), and live modifier replication
--     into StatEquipmentService + PlayerSpeed + DamageService!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))
local SoulCatalog = require(Shared:WaitForChild("SoulCatalog"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))

local soulAction = Net.GetOrCreateSoulActionEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

local COMBAT_TAG_SECONDS = 8.0
local REQ_COOLDOWN = 0.20

local SoulService = {}

local combatUntil: { [Player]: number } = {}
local lastReqAt: { [Player]: number } = {}
local started = false

function SoulService.IsInCombat(player: Player): boolean
	return os.clock() < (combatUntil[player] or 0)
end

function SoulService.MarkInCombat(player: Player, durationSec: number?)
	local dur = durationSec or COMBAT_TAG_SECONDS
	local target = os.clock() + dur
	if target > (combatUntil[player] or 0) then
		combatUntil[player] = target
	end
	if player:GetAttribute("InCombat") ~= true then
		player:SetAttribute("InCombat", true)
		local char = player.Character
		if char then
			char:SetAttribute("InCombat", true)
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				PlayerSpeed.Apply(player, char, hum)
			end
		end
	end
end

function SoulService.ApplySoulAttributes(player: Player)
	local slot = PlayerDataService.GetActiveSlot(player)
	local eqList = if slot and slot.souls then slot.souls.equipped else nil
	local mods = SoulCatalog.Accumulate(eqList)

	player:SetAttribute("SoulFlatDef", mods.flatDefBonus)
	player:SetAttribute("SoulDR", mods.drBonus)
	player:SetAttribute("SoulKnockbackResist", mods.knockbackResist)
	player:SetAttribute("SoulSwingSpeedDelta", mods.swingSpeedDelta)
	player:SetAttribute("SoulHeavyWalkMult", mods.combatWalkSpeedMult)
	player:SetAttribute("SoulHeavyRollMult", mods.combatRollSpeedMult)
	player:SetAttribute("SoulHeavyweightActive", mods.hasHeavyweight)

	local char = player.Character
	if char then
		char:SetAttribute("SoulFlatDef", mods.flatDefBonus)
		char:SetAttribute("SoulDR", mods.drBonus)
		char:SetAttribute("SoulKnockbackResist", mods.knockbackResist)
		char:SetAttribute("SoulSwingSpeedDelta", mods.swingSpeedDelta)
		char:SetAttribute("SoulHeavyWalkMult", mods.combatWalkSpeedMult)
		char:SetAttribute("SoulHeavyRollMult", mods.combatRollSpeedMult)
		char:SetAttribute("SoulHeavyweightActive", mods.hasHeavyweight)
	end

	StatEquipmentService.Recalculate(player, false)
	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			PlayerSpeed.Apply(player, char, hum)
		end
	end
end

function SoulService.UnlockSoul(player: Player, soulId: string): boolean
	local def = SoulCatalog.Get(soulId)
	local slot = PlayerDataService.GetActiveSlot(player)
	if not (def and slot) then
		return false
	end
	if slot.souls.unlocked[soulId] then
		return false
	end
	slot.souls.unlocked[soulId] = true
	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
	rewardNotify:FireClient(player, "Quest", { text = "Boss Soul Unlocked: " .. def.displayName .. " (Book -> Soul)" })
	return true
end

function SoulService.Start()
	if started then
		return
	end
	started = true

	-- Automatically mark players in combat when taking or dealing combat damage
	DamageService.RegisterPlayerHitHandler(function(player: Player)
		SoulService.MarkInCombat(player, COMBAT_TAG_SECONDS)
	end)
	DamageService.RegisterDamageDealtHandler(function(_target: Model, sourceModel: Model?)
		if sourceModel then
			local attacker = Players:GetPlayerFromCharacter(sourceModel)
			if attacker then
				SoulService.MarkInCombat(attacker, COMBAT_TAG_SECONDS)
			end
		end
	end)

	PlayerDataService.RegisterSlotActivated(function(player: Player)
		SoulService.ApplySoulAttributes(player)
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(function()
				SoulService.ApplySoulAttributes(player)
			end)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		combatUntil[player] = nil
		lastReqAt[player] = nil
	end)

	-- Clear expired InCombat tags cleanly (~4 Hz lightweight tick)
	local lastTick = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastTick < 0.25 then
			return
		end
		lastTick = now
		for player, untilT in combatUntil do
			if not player.Parent then
				combatUntil[player] = nil
			elseif now >= untilT then
				combatUntil[player] = nil
				player:SetAttribute("InCombat", false)
				local char = player.Character
				if char then
					char:SetAttribute("InCombat", false)
					local hum = char:FindFirstChildOfClass("Humanoid")
					if hum then
						PlayerSpeed.Apply(player, char, hum)
					end
				end
			end
		end
	end)

	-- Server-authoritative Equip / Unequip Boss Soul (OUT OF COMBAT ONLY, max 4 slots!)
	soulAction.OnServerEvent:Connect(function(player: Player, action: unknown, soulId: unknown)
		local now = os.clock()
		if now - (lastReqAt[player] or 0) < REQ_COOLDOWN then
			return
		end
		lastReqAt[player] = now

		if typeof(action) ~= "string" or typeof(soulId) ~= "string" then
			return
		end
		if not PlayerDataService.CanMutate(player) then
			return
		end
		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			return
		end
		local def = SoulCatalog.Get(soulId)
		if not (def and def.implemented) then
			return
		end

		if SoulService.IsInCombat(player) then
			rewardNotify:FireClient(player, "Quest", { text = "Cannot change Boss Souls while in combat!" })
			return
		end

		if action == "Equip" then
			if slot.souls.unlocked[soulId] ~= true then
				return
			end
			if table.find(slot.souls.equipped, soulId) then
				return
			end
			if #slot.souls.equipped >= SoulCatalog.MaxActiveSlots then
				rewardNotify:FireClient(player, "Quest", { text = "All 4 Soul slots are full! Unequip one first." })
				return
			end
			table.insert(slot.souls.equipped, soulId)
			PlayerDataService.MarkDirty(player)
			SoulService.ApplySoulAttributes(player)
			PlayerDataService.PushProfileState(player)
		elseif action == "Unequip" then
			local idx = table.find(slot.souls.equipped, soulId)
			if not idx then
				return
			end
			table.remove(slot.souls.equipped, idx)
			PlayerDataService.MarkDirty(player)
			SoulService.ApplySoulAttributes(player)
			PlayerDataService.PushProfileState(player)
		end
	end)
end

return SoulService
