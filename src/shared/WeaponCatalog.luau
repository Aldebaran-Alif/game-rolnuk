--!strict
-- Unified Weapon Registry for Player & Thief AI (Pilgrammed-inspired stats):
-- Supports Wooden Dagger (fast, lower damage, short reach), Old Sword (balanced),
-- Copper Sword (heavier, high damage & knockback), and Magic Branch (Mana orbs).

export type WeaponId =
	"OldSword"
	| "OldGreatsword"
	| "IronArmRelic"
	| "OldPickaxe"
	| "IronSword"
	| "Handwraps"
	| "WoodenDagger"
	| "CopperSword"
	| "MagicBranch"
	| "HealthPotion"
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

WeaponCatalog.OrderedIds = {
	"OldSword",
	"HealthPotion",
	"OldPickaxe",
	"MagicBranch",
	"IronSword",
	"Handwraps",
	"WoodenDagger",
	"CopperSword",
	"OldGreatsword",
	"IronArmRelic",
} :: { WeaponId }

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
	OldGreatsword = {
		id = "OldGreatsword",
		displayName = "Old Greatsword",
		shortLabel = "Old GS",
		kind = "Melee",
		classLabel = "Heavy Greatsword",
		scaling = "Strength",
		element = "Metal",
		elementColor = Color3.fromRGB(162, 152, 140),
		rarity = "Boss Drop",
		rarityTier = 3,
		rarityColor = Color3.fromRGB(238, 178, 86),
		lore = "Wrenched loose when the Bandit King fled his den. Massive iron slabs bolted into a brutal heavy greatsword.",
		description = "Colossal rusted greatsword (Heavy class). +85% damage, extended reach, crushing knockback, slower deliberate swings.",
		damageMult = 1.85,
		speedMult = 0.74,
		reachMult = 1.32,
		knockbackMult = 1.65,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 12.5,
		hitstunOnLight = false,
	},
	IronArmRelic = {
		id = "IronArmRelic",
		displayName = "Iron Arm Relic",
		shortLabel = "Iron Arm",
		kind = "Melee",
		classLabel = "Relic Gauntlet",
		scaling = "Strength",
		element = "Earth",
		elementColor = Color3.fromRGB(238, 186, 102),
		rarity = "Boss Relic",
		rarityTier = 3,
		rarityColor = Color3.fromRGB(246, 198, 96),
		lore = "\"You can keep it.\" — Captain Bram. Forged from the Bandit King's fallen prosthetic right arm.",
		description = "Slam the ground ([R] or click) to summon a minion shaped by the floor material beneath you (22 Mana, max 2 active, 25s). Rock→Ston, Grass→Turf, Snow/Ice→Frost!",
		damageMult = 1.15,
		speedMult = 1.08,
		reachMult = 0.86,
		knockbackMult = 1.25,
		dropWeight = 0,
		dropChance = 0,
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
	OldPickaxe = {
		id = "OldPickaxe",
		displayName = "Old Pickaxe",
		shortLabel = "Old Pickaxe",
		kind = "Melee",
		classLabel = "Mining Pickaxe",
		scaling = "Strength",
		element = "Stone",
		elementColor = Color3.fromRGB(184, 176, 162),
		rarity = "Starter",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(208, 202, 190),
		lore = "A trusty weathered pickaxe ready to crack prairie stone and ore.",
		description = "Mining pickaxe for breaking rock & ore nodes. Can also be swung in a pinch.",
		damageMult = 0.78,
		speedMult = 0.92,
		reachMult = 0.92,
		knockbackMult = 0.85,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 14.0,
		hitstunOnLight = false,
	},
	IronSword = {
		id = "IronSword",
		displayName = "Iron Sword",
		shortLabel = "Iron Sword",
		kind = "Melee",
		classLabel = "Medium Sword",
		scaling = "Strength",
		element = "Metal",
		elementColor = Color3.fromRGB(184, 210, 236),
		rarity = "Uncommon",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(186, 216, 246),
		lore = "A clean-forged village watch blade with keen balance and bite.",
		description = "Forged iron blade. +45% damage and crisp reach — dependable frontline steel.",
		damageMult = 1.45,
		speedMult = 1.02,
		reachMult = 1.08,
		knockbackMult = 1.15,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 14.5,
		hitstunOnLight = false,
	},
	Handwraps = {
		id = "Handwraps",
		displayName = "Handwraps",
		shortLabel = "Handwraps",
		kind = "Melee",
		classLabel = "Fist / Brawler",
		scaling = "Agility",
		element = "Physical",
		elementColor = Color3.fromRGB(242, 224, 178),
		rarity = "Uncommon",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(246, 224, 172),
		lore = "Sturdy linen knuckle wraps favored by agile street brawlers.",
		description = "Swift close-range handwraps. +42% faster combos with snappy mobility.",
		damageMult = 0.92,
		speedMult = 1.42,
		reachMult = 0.76,
		knockbackMult = 0.85,
		dropWeight = 0,
		dropChance = 0,
		thiefWalkSpeed = 16.0,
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
		rarity = "Uncommon",
		rarityTier = 2,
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
