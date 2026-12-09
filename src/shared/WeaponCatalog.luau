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
	classLabel: string,
	scaling: string,
	element: string,
	elementColor: Color3,
	rarity: string,
	rarityTier: number,
	rarityColor: Color3,
	lore: string,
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
		classLabel = "Light Sword",
		scaling = "Strength",
		element = "Metal",
		elementColor = Color3.fromRGB(154, 166, 184),
		rarity = "Starter",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(238, 240, 244),
		lore = "From your dear old creature...",
		description = "Weathered corroded blade. Balanced swing speed, reach, and power.",
		damageMult = 1.0,
		speedMult = 1.0,
		reachMult = 1.0,
		knockbackMult = 1.0,
		dropWeight = 36,
		dropChance = 0.28,
		thiefWalkSpeed = 14.5,
		hitstunOnLight = false,
	},
	WoodenDagger = {
		id = "WoodenDagger",
		displayName = "Wooden Dagger",
		shortLabel = "W. Dagger",
		kind = "Melee",
		classLabel = "Light Dagger",
		scaling = "Dexterity",
		element = "Wood",
		elementColor = Color3.fromRGB(196, 156, 108),
		rarity = "Common",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(214, 186, 134),
		lore = "Swift carved oak blade. Heavy or combo finisher stuns.",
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
		classLabel = "Medium Sword",
		scaling = "Strength",
		element = "Metal",
		elementColor = Color3.fromRGB(224, 154, 96),
		rarity = "Uncommon",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(246, 152, 76),
		lore = "Forged copper broadblade with heavy, decisive swings.",
		description = "Forged copper broadblade. +35% damage, longer reach, weighty swing.",
		damageMult = 1.35,
		speedMult = 0.88,
		reachMult = 1.12,
		knockbackMult = 1.25,
		dropWeight = 26,
		dropChance = 0.26,
		thiefWalkSpeed = 13.5,
		hitstunOnLight = false,
	},
	MagicBranch = {
		id = "MagicBranch",
		displayName = "Magic Branch",
		shortLabel = "Magic Branch",
		kind = "Mage",
		classLabel = "Mage Wand",
		scaling = "Intellect",
		element = "Arcane",
		elementColor = Color3.fromRGB(110, 224, 255),
		rarity = "Starter",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(110, 224, 255),
		lore = "A living twig humming with azure arcane energy.",
		description = "Channels Mana into cyan magic bolts and pushing blast orbs.",
		damageMult = 1.0,
		speedMult = 1.0,
		reachMult = 1.0,
		knockbackMult = 1.0,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 14.0,
		hitstunOnLight = false,
	},
	HealthPotion = {
		id = "HealthPotion",
		displayName = "Health Potion",
		shortLabel = "Health Potion",
		kind = "Consumable",
		classLabel = "Consumable",
		scaling = "None",
		element = "Vitality",
		elementColor = Color3.fromRGB(255, 118, 128),
		rarity = "Common",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(255, 118, 128),
		lore = "A crimson herbal brew that mends wounds in battle.",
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
