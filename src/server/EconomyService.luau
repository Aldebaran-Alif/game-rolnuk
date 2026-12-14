--!strict
-- Server-authoritative Early-Game Shop (Milo), Bank Teller (Deposit/Withdraw),
-- and 50% Carried-Gold Death Penalty (BankGold stays 100% safe per pilgrammed-economy-crafting).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Net = require(Shared:WaitForChild("Net"))
local ShopCatalog = require(Shared:WaitForChild("ShopCatalog"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))

local shopAction = Net.GetOrCreateShopActionEvent()
local bankAction = Net.GetOrCreateBankActionEvent()
local menuOpen = Net.GetOrCreateMenuOpenEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

local MAX_GOLD = 9_000_000_000_000
local MATERIAL_SELL_PRICES: { [string]: number } = {
	wood = 5,
	apple = 4,
	slime_gel = 8,
	stone = 4,
	copper_ore = 10,
	iron_ore = 18,
}
local APPLE_HEAL_AMOUNT = 20
local APPLE_COOLDOWN_SEC = 2.5

local EconomyService = {}
local lastReqAt: { [Player]: number } = {}
local lastAppleAt: { [Player]: number } = {}
local lastEnemyHitAt: { [Player]: number } = {}

function EconomyService.MarkEnemyCombatHit(player: Player)
	lastEnemyHitAt[player] = os.clock()
end

local function isNearPos(player: Player, targetPos: Vector3, maxDist: number): boolean
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if hum then hum.RootPart else nil
	if not (hum and hrp) or hum.Health <= 0 then
		return false
	end
	return (hrp.Position - targetPos).Magnitude <= maxDist
end

function EconomyService.BindShopPrompt(prompt: ProximityPrompt)
	prompt.Triggered:Connect(function(player: Player)
		if not PlayerDataService.CanMutate(player) then
			return
		end
		if not isNearPos(player, WorldZones.Stations.Shop.position, 18) then
			return
		end
		PlayerDataService.PushProfileState(player)
		menuOpen:FireClient(player, "Shop")
	end)
end

function EconomyService.BindBankPrompt(prompt: ProximityPrompt)
	prompt.Triggered:Connect(function(player: Player)
		if not PlayerDataService.CanMutate(player) then
			return
		end
		if not isNearPos(player, WorldZones.Stations.Bank.position, 18) then
			return
		end
		PlayerDataService.PushProfileState(player)
		menuOpen:FireClient(player, "Bank")
	end)
end

local started = false

function EconomyService.Start()
	if started then
		return
	end
	started = true

	-- Pilgrammed 50% carried Gold penalty on enemy death (BankGold is ALWAYS safe!)
	local function bindDeathPenalty(player: Player, char: Model)
		local hum = char:WaitForChild("Humanoid", 8)
		if not (hum and hum:IsA("Humanoid")) then
			return
		end
		hum.Died:Connect(function()
			local lastHit = lastEnemyHitAt[player] or -math.huge
			if (os.clock() - lastHit) > 12 then
				return
			end
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot or slot.gold <= 0 then
				return
			end
			local lost = math.floor(slot.gold * 0.5)
			if lost > 0 then
				slot.gold -= lost
				player:SetAttribute("Gold", slot.gold)
				PlayerDataService.MarkDirty(player)
				PlayerDataService.PushProfileState(player)
				rewardNotify:FireClient(player, "Quest", {
					text = "You died and dropped " .. tostring(lost) .. " Gold! Store Gold safely at the Bank.",
				})
			end
		end)
	end

	Players.PlayerAdded:Connect(function(p: Player)
		p.CharacterAdded:Connect(function(c: Model)
			task.spawn(bindDeathPenalty, p, c)
		end)
		if p.Character then
			task.spawn(bindDeathPenalty, p, p.Character)
		end
	end)
	for _, p in Players:GetPlayers() do
		p.CharacterAdded:Connect(function(c: Model)
			task.spawn(bindDeathPenalty, p, c)
		end)
		if p.Character then
			task.spawn(bindDeathPenalty, p, p.Character)
		end
	end
	Players.PlayerRemoving:Connect(function(p: Player)
		lastReqAt[p] = nil
		lastAppleAt[p] = nil
		lastEnemyHitAt[p] = nil
	end)

	-- Blacksmith Forge Shop atomic purchases + Wood/Apple selling + Eat Apple anywhere
	shopAction.OnServerEvent:Connect(function(player: Player, action: unknown, offerId: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" or typeof(offerId) ~= "string" then
			return
		end
		local now = os.clock()
		if now - (lastReqAt[player] or -math.huge) < 0.25 then
			return
		end
		lastReqAt[player] = now

		if not PlayerDataService.CanMutate(player) then
			return
		end
		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			return
		end

		-- Eat Apple works anywhere in the world (+20 HP, server-validated cooldown & stack!)
		if action == "EatApple" then
			if now - (lastAppleAt[player] or -math.huge) < APPLE_COOLDOWN_SEC then
				return
			end
			if slot.materials.apple <= 0 then
				rewardNotify:FireClient(player, "Quest", { text = "No Apples left! Chop trees in The Prairie to gather Apples." })
				return
			end
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if not hum or hum.Health <= 0 then
				return
			end
			if hum.Health >= hum.MaxHealth then
				rewardNotify:FireClient(player, "Quest", { text = "Health is already full!" })
				return
			end
			lastAppleAt[player] = now
			slot.materials.apple -= 1
			hum.Health = math.min(hum.MaxHealth, hum.Health + APPLE_HEAL_AMOUNT)
			player:SetAttribute("Mat_Apple", slot.materials.apple)
			char:SetAttribute(CombatConfig.AttrCombatClip, "Consume_Eat")
			char:SetAttribute(CombatConfig.AttrCombatSeq, ((char:GetAttribute(CombatConfig.AttrCombatSeq) :: number?) or 0) + 1)
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			rewardNotify:FireClient(player, "Quest", { text = "Ate crisp Apple (+" .. tostring(APPLE_HEAL_AMOUNT) .. " HP)!" })
			return
		end

		-- Sell gathered Wood or Apples at the Blacksmith's Forge (synchronous zero-yield commit!)
		if action == "SellMaterial" then
			if not isNearPos(player, WorldZones.Stations.Shop.position, 20) then
				return
			end
			local unitPrice = MATERIAL_SELL_PRICES[offerId]
			if not unitPrice then
				return
			end
			local qty = if offerId == "wood"
				then slot.materials.wood
				elseif offerId == "apple" then slot.materials.apple
				elseif offerId == "slime_gel" then slot.materials.slime_gel
				elseif offerId == "stone" then slot.materials.stone
				elseif offerId == "copper_ore" then slot.materials.copper_ore
				else slot.materials.iron_ore
			if qty <= 0 then
				rewardNotify:FireClient(player, "Quest", { text = "No " .. offerId .. " to sell!" })
				return
			end
			local payout = qty * unitPrice
			if (slot.gold + payout) > MAX_GOLD then
				return
			end
			if offerId == "wood" then
				slot.materials.wood = 0
				player:SetAttribute("Mat_Wood", 0)
			elseif offerId == "apple" then
				slot.materials.apple = 0
				player:SetAttribute("Mat_Apple", 0)
			elseif offerId == "slime_gel" then
				slot.materials.slime_gel = 0
				player:SetAttribute("Mat_SlimeGel", 0)
			elseif offerId == "stone" then
				slot.materials.stone = 0
				player:SetAttribute("Mat_Stone", 0)
			elseif offerId == "copper_ore" then
				slot.materials.copper_ore = 0
				player:SetAttribute("Mat_CopperOre", 0)
			else
				slot.materials.iron_ore = 0
				player:SetAttribute("Mat_IronOre", 0)
			end
			slot.gold += payout
			player:SetAttribute("Gold", slot.gold)
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			local label = if offerId == "wood"
				then "Wood"
				elseif offerId == "apple" then "Apples"
				elseif offerId == "slime_gel" then "Moss Petals"
				elseif offerId == "stone" then "Stone"
				elseif offerId == "copper_ore" then "Copper Ore"
				else "Iron Ore"
			rewardNotify:FireClient(player, "Quest", { text = string.format("Sold %d %s for +%d G!", qty, label, payout) })
			return
		end

		if action ~= "Buy" then
			return
		end
		if not isNearPos(player, WorldZones.Stations.Shop.position, 20) then
			return
		end
		local offer = ShopCatalog.Get(offerId)
		if not offer then
			return
		end
		if slot.gold < offer.price then
			rewardNotify:FireClient(player, "Quest", { text = "Not enough Gold! (" .. tostring(offer.price) .. "G needed)" })
			return
		end

		-- Pre-check ownership before deducting Gold (synchronous, zero yield)
		if offer.kind == "Weapon" then
			if CombatService.HasWeapon(player, offer.itemId) then
				rewardNotify:FireClient(player, "Quest", { text = "You already own " .. offer.name .. "!" })
				return
			end
			slot.gold -= offer.price
			CombatService.GrantWeapon(player, offer.itemId)
		elseif offer.kind == "Equipment" then
			if slot.ownedGear[offer.itemId] then
				rewardNotify:FireClient(player, "Quest", { text = "You already own " .. offer.name .. "!" })
				return
			end
			slot.gold -= offer.price
			StatEquipmentService.GrantGear(player, offer.itemId)
		elseif offer.kind == "Consumable" then
			if slot.potions >= 20 then
				rewardNotify:FireClient(player, "Quest", { text = "Potion pouch full (max 20)!" })
				return
			end
			slot.gold -= offer.price
			slot.potions += 1
			player:SetAttribute("Potions", slot.potions)
		else
			return
		end

		player:SetAttribute("Gold", slot.gold)
		PlayerDataService.MarkDirty(player)
		PlayerDataService.PushProfileState(player)
		rewardNotify:FireClient(player, "Quest", { text = "Purchased " .. offer.name .. "!" })
	end)

	-- Bank Teller Deposit / Withdraw (strict integer finite validation, synchronous zero yield)
	bankAction.OnServerEvent:Connect(function(player: Player, action: unknown, amountRaw: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		local now = os.clock()
		if now - (lastReqAt[player] or -math.huge) < 0.25 then
			return
		end
		lastReqAt[player] = now

		if not PlayerDataService.CanMutate(player) then
			return
		end
		if not isNearPos(player, WorldZones.Stations.Bank.position, 20) then
			return
		end
		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			return
		end

		local amount = 0
		if typeof(amountRaw) == "number" then
			if amountRaw ~= amountRaw or math.abs(amountRaw) == math.huge or amountRaw ~= math.floor(amountRaw) or amountRaw <= 0 then
				return
			end
			amount = amountRaw
		elseif amountRaw == "half" then
			amount = math.floor((if action == "deposit" then slot.gold else slot.bankGold) * 0.5)
		elseif amountRaw == "all" then
			amount = if action == "deposit" then slot.gold else slot.bankGold
		else
			return
		end

		if amount <= 0 then
			return
		end

		if action == "deposit" then
			local move = math.min(amount, slot.gold)
			if move <= 0 or (slot.bankGold + move) > MAX_GOLD then
				return
			end
			slot.gold -= move
			slot.bankGold += move
			rewardNotify:FireClient(player, "Quest", { text = "Deposited " .. tostring(move) .. " Gold into Bank!" })
		elseif action == "withdraw" then
			local move = math.min(amount, slot.bankGold)
			if move <= 0 or (slot.gold + move) > MAX_GOLD then
				return
			end
			slot.bankGold -= move
			slot.gold += move
			rewardNotify:FireClient(player, "Quest", { text = "Withdrew " .. tostring(move) .. " Gold from Bank!" })
		else
			return
		end

		player:SetAttribute("Gold", slot.gold)
		player:SetAttribute("BankGold", slot.bankGold)
		PlayerDataService.MarkDirty(player)
		PlayerDataService.PushProfileState(player)
	end)
end

return EconomyService
