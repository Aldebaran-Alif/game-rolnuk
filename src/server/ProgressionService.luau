--!strict
-- Server-authoritative Player Progression (Gold, EXP, Level Up, Skill Points) & Thief Loot Drops.
-- Persists directly to PlayerDataService active save slot and triggers StatEquipmentService recalculation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local StatFormula = require(Shared:WaitForChild("StatFormula"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local StatEquipmentService = require(script.Parent:WaitForChild("StatEquipmentService"))
local ThiefService = require(script.Parent:WaitForChild("ThiefService"))

local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

export type EnemyKilledObserver = (player: Player, enemyId: string) -> ()

local ProgressionService = {}
local killObservers: { EnemyKilledObserver } = {}
local rng = Random.new()

function ProgressionService.RegisterEnemyKillObserver(fn: EnemyKilledObserver)
	table.insert(killObservers, fn)
end

function ProgressionService.GrantReward(player: Player, gold: number, exp: number, reason: string?)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not (slot and player.Parent) then
		return
	end
	local addGold = math.max(0, math.floor(gold + 0.5))
	local addExp = math.max(0, math.floor(exp + 0.5))
	slot.gold += addGold
	slot.exp += addExp

	local leveledUpTo: number? = nil
	while slot.exp >= StatFormula.ExpRequiredForLevel(slot.level) do
		slot.exp -= StatFormula.ExpRequiredForLevel(slot.level)
		slot.level += 1
		leveledUpTo = slot.level
	end

	PlayerDataService.MarkDirty(player)
	StatEquipmentService.Recalculate(player, leveledUpTo ~= nil)
	PlayerDataService.PushProfileState(player)

	if addGold > 0 or addExp > 0 then
		rewardNotify:FireClient(player, "Currency", {
			gold = addGold,
			exp = addExp,
			reason = reason or "",
		})
	end
	if leveledUpTo then
		local stats = StatEquipmentService.GetStats(player)
		rewardNotify:FireClient(player, "LevelUp", {
			level = leveledUpTo,
			maxHp = stats.maxHealth,
			maxMana = stats.maxMana,
			sp = StatFormula.MaxSkillPoints(leveledUpTo),
		})
	end
end

local started = false

function ProgressionService.Start()
	if started then
		return
	end
	started = true

	-- Hook Prairie enemy deaths -> Gold + EXP + Bloodthirst heal + Material/Weapon/Gear Drops + Quest observers
	ThiefService.RegisterKillHandler(function(contributors: { Player }, enemyId: string, weaponSpec: WeaponCatalog.WeaponSpec?, _pos: Vector3)
		local tierGold = if weaponSpec and weaponSpec.id == "CopperSword" then 6 elseif weaponSpec and weaponSpec.id == "OldSword" then 2 else 0
		local tierExp = if weaponSpec and weaponSpec.id == "CopperSword" then 7 elseif weaponSpec and weaponSpec.id == "OldSword" then 2 else 0

		for _, plr in contributors do
			if not (plr.Parent and PlayerDataService.CanMutate(plr)) then
				continue
			end
			local slot = PlayerDataService.GetActiveSlot(plr)
			if not slot then
				continue
			end
			slot.kills += 1
			if type(slot.bestiary) ~= "table" then
				slot.bestiary = {}
			end
			local trackedId = if enemyId == "PrairieSlime" then "Mossbud" else enemyId
			slot.bestiary[trackedId] = (slot.bestiary[trackedId] or 0) + 1
			plr:SetAttribute("Bestiary_" .. trackedId, slot.bestiary[trackedId])

			-- Bloodthirst skill heal-on-kill
			local stats = StatEquipmentService.GetStats(plr)
			if stats.healOnKill > 0 and plr.Character then
				local hum = plr.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					hum.Health = math.min(hum.MaxHealth, hum.Health + stats.healOnKill)
				end
			end

			local gold = rng:NextInteger(14, 22) + tierGold
			local exp = rng:NextInteger(20, 28) + tierExp
			local droppedName: string? = nil
			local salvageBonus = 0

			if enemyId == "Mossbud" or enemyId == "PrairieSlime" then
				gold = rng:NextInteger(18, 28)
				exp = rng:NextInteger(28, 38)
				-- High chance to drop 1-2x Moss Petal material (stored in slime_gel slot for save compatibility!)
				if rng:NextNumber() <= 0.85 then
					local gelQty = rng:NextInteger(1, 2)
					slot.materials.slime_gel = (slot.materials.slime_gel or 0) + gelQty
					plr:SetAttribute("Mat_SlimeGel", slot.materials.slime_gel)
					droppedName = string.format("%dx Moss Petal", gelQty)
					rewardNotify:FireClient(plr, "Quest", {
						text = string.format("+%d Moss Petal (Material) collected!", gelQty),
					})
				end
			elseif enemyId == "Pebble" then
				gold = rng:NextInteger(14, 22)
				exp = rng:NextInteger(22, 32)
				local stoneQty = rng:NextInteger(2, 3)
				slot.materials.stone = (slot.materials.stone or 0) + stoneQty
				plr:SetAttribute("Mat_Stone", slot.materials.stone)
				local dropSummary = { string.format("+%d Stone", stoneQty) }
				if rng:NextNumber() <= 0.48 then
					local copQty = rng:NextInteger(1, 2)
					slot.materials.copper_ore = (slot.materials.copper_ore or 0) + copQty
					plr:SetAttribute("Mat_CopperOre", slot.materials.copper_ore)
					table.insert(dropSummary, string.format("+%d Copper Ore", copQty))
				end
				droppedName = table.concat(dropSummary, ", ")
				rewardNotify:FireClient(plr, "Quest", { text = droppedName .. " (Cave Drop)" })
			elseif enemyId == "LivingRock" then
				gold = rng:NextInteger(44, 64)
				exp = rng:NextInteger(68, 88)
				local stoneQty = rng:NextInteger(3, 5)
				local copQty = rng:NextInteger(2, 3)
				local ironQty = rng:NextInteger(1, 3)
				slot.materials.stone = (slot.materials.stone or 0) + stoneQty
				slot.materials.copper_ore = (slot.materials.copper_ore or 0) + copQty
				slot.materials.iron_ore = (slot.materials.iron_ore or 0) + ironQty
				plr:SetAttribute("Mat_Stone", slot.materials.stone)
				plr:SetAttribute("Mat_CopperOre", slot.materials.copper_ore)
				plr:SetAttribute("Mat_IronOre", slot.materials.iron_ore)
				droppedName = string.format("%dx Stone, %dx Copper, %dx Iron", stoneQty, copQty, ironQty)
				rewardNotify:FireClient(plr, "Quest", {
					text = string.format("+%d Stone, +%d Copper Ore, +%d Iron Ore!", stoneQty, copQty, ironQty),
				})
			elseif enemyId == "ArmoredThief" then
				gold = rng:NextInteger(26, 38) + tierGold
				exp = rng:NextInteger(38, 50) + tierExp
				if weaponSpec and rng:NextNumber() <= weaponSpec.dropChance then
					local granted, slotIdx = CombatService.GrantWeapon(plr, weaponSpec.id)
					if granted then
						droppedName = weaponSpec.displayName
						rewardNotify:FireClient(plr, "WeaponDrop", {
							weaponId = weaponSpec.id,
							weaponName = weaponSpec.displayName,
							rarity = weaponSpec.rarity,
							slotIndex = slotIdx,
						})
					else
						salvageBonus = 18
					end
				end
				-- Rare armor drops from Armored Thief (Iron Helm 16%, Squire Plate 10%)
				local gearRoll = rng:NextNumber()
				if gearRoll <= 0.16 then
					if StatEquipmentService.GrantGear(plr, "iron_helm") then
						rewardNotify:FireClient(plr, "Quest", {
							text = "RARE ARMOR DROP: Iron Helm! Equip at the Cabinet!",
						})
					end
				elseif gearRoll <= 0.26 then
					if StatEquipmentService.GrantGear(plr, "knight_plate") then
						rewardNotify:FireClient(plr, "Quest", {
							text = "RARE ARMOR DROP: Squire Plate! Equip at the Cabinet!",
						})
					end
				end
			else
				-- Regular Thief loot
				if weaponSpec and rng:NextNumber() <= weaponSpec.dropChance then
					local granted, slotIdx = CombatService.GrantWeapon(plr, weaponSpec.id)
					if granted then
						droppedName = weaponSpec.displayName
						rewardNotify:FireClient(plr, "WeaponDrop", {
							weaponId = weaponSpec.id,
							weaponName = weaponSpec.displayName,
							rarity = weaponSpec.rarity,
							slotIndex = slotIdx,
						})
					else
						salvageBonus = 14
					end
				end
				if rng:NextNumber() <= 0.14 then
					if StatEquipmentService.GrantGear(plr, "bandit_bandana") then
						rewardNotify:FireClient(plr, "Quest", {
							text = "RARE GEAR DROP: Bandit Bandana! Equip at the Cabinet!",
						})
					end
				end
			end

			ProgressionService.GrantReward(
				plr,
				gold + salvageBonus,
				exp,
				if droppedName then ("Looted " .. droppedName) elseif salvageBonus > 0 then "Duplicate Salvage" else enemyId
			)

			for _, obs in killObservers do
				task.spawn(obs, plr, enemyId)
			end
		end
	end)
end

return ProgressionService
