--!strict
-- Unified Weapon Registry for Player & Thief AI (Pilgrammed-inspired stats):
-- Supports Wooden Dagger (fast, lower damage, short reach), Old Sword (balanced),
-- Copper Sword (heavier, high damage & knockback), and Magic Branch (Mana orbs).

export type WeaponId = "OldSword" | "WoodenDagger" | "CopperSword" | "MagicBranch" | "HealthPotion"
export type WeaponKind = "Melee" | "Mage" | "Consumable"

export type WeaponSpec = {
	id: WeaponId,
	displayName: string,
	shortLabel: string,
	kind: WeaponKind,
	rarity: string,
	rarityColor: Color3,
	description: string,
	damageMult: number,
	speedMult: number,
	reachMult: number,
	knockbackMult: number,
	dropWeight: number,
	dropChance: number,
	thiefWalkSpeed: number,
	hitstunOnLight: boolean,
}

local WeaponCatalog = {}

WeaponCatalog.OrderedIds = { "OldSword", "HealthPotion", "MagicBranch", "WoodenDagger", "CopperSword" } :: { WeaponId }

WeaponCatalog.Defs = {
	OldSword = {
		id = "OldSword",
		displayName = "Old Sword",
		shortLabel = "Old Sword",
		kind = "Melee",
		rarity = "Starter",
		rarityColor = Color3.fromRGB(205, 210, 218),
		description = "Weathered corroded blade. Balanced swing speed, reach, and power.",
		damageMult = 1.0,
		speedMult = 1.0,
		reachMult = 1.0,
		knockbackMult = 1.0,
		dropWeight = 36,
		dropChance = 0.28,
		thiefWalkSpeed = 14.0,
		hitstunOnLight = true,
	},
	WoodenDagger = {
		id = "WoodenDagger",
		displayName = "Wooden Dagger",
		shortLabel = "W. Dagger",
		kind = "Melee",
		rarity = "Common",
		rarityColor = Color3.fromRGB(214, 186, 134),
		description = "Carved oak dagger. +32% faster swings, lighter knockback; brief hitstun on Heavy or Combo finisher.",
		damageMult = 0.72,
		speedMult = 1.32,
		reachMult = 0.78,
		knockbackMult = 0.55,
		dropWeight = 38,
		dropChance = 0.34,
		thiefWalkSpeed = 16.0,
		hitstunOnLight = false,
	},
	CopperSword = {
		id = "CopperSword",
		displayName = "Copper Sword",
		shortLabel = "Copper",
		kind = "Melee",
		rarity = "Uncommon",
		rarityColor = Color3.fromRGB(246, 152, 76),
		description = "Forged copper broadblade. +35% damage, longer reach, weighty swing.",
		damageMult = 1.35,
		speedMult = 0.88,
		reachMult = 1.12,
		knockbackMult = 1.25,
		dropWeight = 26,
		dropChance = 0.26,
		thiefWalkSpeed = 13.0,
		hitstunOnLight = true,
	},
	MagicBranch = {
		id = "MagicBranch",
		displayName = "Magic Branch",
		shortLabel = "Magic Branch",
		kind = "Mage",
		rarity = "Starter",
		rarityColor = Color3.fromRGB(110, 224, 255),
		description = "Channels Mana into cyan magic bolts and pushing blast orbs.",
		damageMult = 1.0,
		speedMult = 1.0,
		reachMult = 1.0,
		knockbackMult = 1.0,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 14.0,
		hitstunOnLight = true,
	},
	HealthPotion = {
		id = "HealthPotion",
		displayName = "Health Potion",
		shortLabel = "Health Potion",
		kind = "Consumable",
		rarity = "Common",
		rarityColor = Color3.fromRGB(255, 118, 128),
		description = "Drink to restore +45 Health immediately.",
		damageMult = 1.0,
		speedMult = 1.0,
		reachMult = 1.0,
		knockbackMult = 1.0,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 14.0,
		hitstunOnLight = false,
	},
} :: { [string]: WeaponSpec }

WeaponCatalog.ThiefWeaponPool = { "WoodenDagger", "OldSword", "CopperSword" } :: { WeaponId }

function WeaponCatalog.Get(id: string?): WeaponSpec?
	if typeof(id) ~= "string" then
		return nil
	end
	return WeaponCatalog.Defs[id]
end

function WeaponCatalog.IsMelee(id: string?): boolean
	local spec = WeaponCatalog.Get(id)
	return spec ~= nil and spec.kind == "Melee"
end

function WeaponCatalog.PickRandomThiefWeapon(rng: Random): WeaponSpec
	local total = 0
	for _, id in WeaponCatalog.ThiefWeaponPool do
		local spec = WeaponCatalog.Defs[id]
		if spec then
			total += spec.dropWeight
		end
	end
	local roll = rng:NextNumber() * math.max(1, total)
	for _, id in WeaponCatalog.ThiefWeaponPool do
		local spec = WeaponCatalog.Defs[id]
		if spec then
			roll -= spec.dropWeight
			if roll <= 0 then
				return spec
			end
		end
	end
	return WeaponCatalog.Defs.OldSword
end

return WeaponCatalog
