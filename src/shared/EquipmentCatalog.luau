--!strict
-- Early-game Pilgrammed-inspired Equipment Registry (Armor, Helmets, Accessories)
-- with real stat deltas, rarity tiers, mutual-exclusive groups, and R6 3D visual descriptors.

export type EquipSlotKind = "Helmet" | "Armor" | "Accessory"

export type EquipItemDef = {
	id: string,
	name: string,
	slot: EquipSlotKind,
	rarityTier: number,
	rarityColor: Color3,
	description: string,
	stats: { [string]: number },
	exclusiveGroup: string?, -- e.g. "boots" so two boots cannot stack
	primaryColor: Color3,
	accentColor: Color3,
	visualStyle: string,
}

local EquipmentCatalog = {}

EquipmentCatalog.AccessorySlots = 3 -- 3 clean accessory slots for starter milestone (expandable to 5)

EquipmentCatalog.OrderedIds = {
	"leather_hood",
	"bandit_bandana",
	"iron_helm",
	"wanderer_tunic",
	"apprentice_robe",
	"knight_plate",
	"copper_ring",
	"mana_charm",
	"runner_boots",
	"parry_manual",
	"iron_arm",
}

EquipmentCatalog.Defs = {
	-- Helmets
	leather_hood = {
		id = "leather_hood",
		name = "Leather Hood",
		slot = "Helmet",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(214, 186, 134),
		description = "+2 Defense, +6 Agility. Light cowl worn by scouts.",
		stats = { defense = 2, agility = 6 },
		primaryColor = Color3.fromRGB(98, 68, 44),
		accentColor = Color3.fromRGB(62, 42, 28),
		visualStyle = "Hood",
	},
	bandit_bandana = {
		id = "bandit_bandana",
		name = "Bandit Bandana",
		slot = "Helmet",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(244, 126, 98),
		description = "+8 Dexterity, +8% Crit Chance. Rare Thief drop.",
		stats = { dexterity = 8, crit_chance = 0.08, defense = 1 },
		primaryColor = Color3.fromRGB(132, 34, 40),
		accentColor = Color3.fromRGB(44, 42, 48),
		visualStyle = "Bandana",
	},
	iron_helm = {
		id = "iron_helm",
		name = "Iron Helm",
		slot = "Helmet",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(198, 210, 224),
		description = "+6 Defense, +20 Max Health. Solid village guard steel.",
		stats = { defense = 6, max_health = 20 },
		primaryColor = Color3.fromRGB(142, 150, 162),
		accentColor = Color3.fromRGB(224, 186, 84),
		visualStyle = "Helm",
	},

	-- Armors
	wanderer_tunic = {
		id = "wanderer_tunic",
		name = "Wanderer Tunic",
		slot = "Armor",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(196, 212, 168),
		description = "+3 Defense, +15 Max Health, +5 Agility.",
		stats = { defense = 3, max_health = 15, agility = 5 },
		primaryColor = Color3.fromRGB(72, 108, 76),
		accentColor = Color3.fromRGB(108, 74, 44),
		visualStyle = "Tunic",
	},
	apprentice_robe = {
		id = "apprentice_robe",
		name = "Apprentice Robe",
		slot = "Armor",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(122, 206, 255),
		description = "+2 Defense, +20 Intellect (+20 Mana & +10% Magic DMG).",
		stats = { defense = 2, intellect = 20, max_mana = 10 },
		primaryColor = Color3.fromRGB(46, 68, 128),
		accentColor = Color3.fromRGB(116, 218, 255),
		visualStyle = "Robe",
	},
	knight_plate = {
		id = "knight_plate",
		name = "Squire Plate",
		slot = "Armor",
		rarityTier = 3,
		rarityColor = Color3.fromRGB(246, 206, 112),
		description = "+9 Defense, +40 Max Health, +10 Strength.",
		stats = { defense = 9, max_health = 40, strength = 10 },
		primaryColor = Color3.fromRGB(156, 164, 176),
		accentColor = Color3.fromRGB(218, 172, 68),
		visualStyle = "Plate",
	},

	-- Accessories
	copper_ring = {
		id = "copper_ring",
		name = "Copper Ring",
		slot = "Accessory",
		rarityTier = 1,
		rarityColor = Color3.fromRGB(238, 148, 84),
		description = "+12 Strength (+6% Melee Damage).",
		stats = { strength = 12 },
		exclusiveGroup = "ring",
		primaryColor = Color3.fromRGB(218, 124, 62),
		accentColor = Color3.fromRGB(92, 164, 138),
		visualStyle = "Ring",
	},
	mana_charm = {
		id = "mana_charm",
		name = "Azure Charm",
		slot = "Accessory",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(114, 224, 255),
		description = "+16 Intellect, +15 Max Mana.",
		stats = { intellect = 16, max_mana = 15 },
		exclusiveGroup = "charm",
		primaryColor = Color3.fromRGB(68, 198, 255),
		accentColor = Color3.fromRGB(224, 248, 255),
		visualStyle = "Charm",
	},
	runner_boots = {
		id = "runner_boots",
		name = "Runner Boots",
		slot = "Accessory",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(132, 232, 148),
		description = "+14 Agility (+2.4 WalkSpeed).",
		stats = { agility = 14 },
		exclusiveGroup = "boots",
		primaryColor = Color3.fromRGB(84, 58, 38),
		accentColor = Color3.fromRGB(116, 228, 134),
		visualStyle = "Boots",
	},
	parry_manual = {
		id = "parry_manual",
		name = "Parry Manual",
		slot = "Accessory",
		rarityTier = 2,
		rarityColor = Color3.fromRGB(255, 226, 118),
		description = "+10% Crit Chance, +0.06s Parry Window.",
		stats = { crit_chance = 0.10, parry_window = 0.06 },
		exclusiveGroup = "manual",
		primaryColor = Color3.fromRGB(178, 134, 62),
		accentColor = Color3.fromRGB(255, 234, 152),
		visualStyle = "Manual",
	},
	iron_arm = {
		id = "iron_arm",
		name = "Iron Arm",
		slot = "Accessory",
		rarityTier = 3,
		rarityColor = Color3.fromRGB(246, 198, 96),
		description = "Boss Relic Accessory. Press [C] to slam the ground & summon 2 Filth minions shaped by the floor material (22 Mana). +10 STR, +3 DEF.",
		stats = { strength = 10, defense = 3 },
		exclusiveGroup = "iron_arm",
		primaryColor = Color3.fromRGB(78, 82, 92),
		accentColor = Color3.fromRGB(238, 186, 102),
		visualStyle = "IronArm",
	},
} :: { [string]: EquipItemDef }

function EquipmentCatalog.Get(id: string?): EquipItemDef?
	if typeof(id) ~= "string" then
		return nil
	end
	return EquipmentCatalog.Defs[id]
end

function EquipmentCatalog.AccumulateStats(equipped: { helmet: string?, armor: string?, accessories: { [string]: string } }): { [string]: number }
	local out: { [string]: number } = {}
	local function addItem(id: string?)
		local def = EquipmentCatalog.Get(id)
		if not def then
			return
		end
		for k, v in def.stats do
			out[k] = (out[k] or 0) + v
		end
	end
	addItem(equipped.helmet)
	addItem(equipped.armor)
	if equipped.accessories then
		for _, id in equipped.accessories do
			addItem(id)
		end
	end
	return out
end

return EquipmentCatalog
