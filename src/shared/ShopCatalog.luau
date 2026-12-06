--!strict
-- Early-game Havenbrook Shop catalog (server is sole price authority per pilgrammed-economy-crafting).

export type ShopOfferKind = "Consumable" | "Weapon" | "Equipment"

export type ShopOffer = {
	id: string,
	name: string,
	kind: ShopOfferKind,
	itemId: string,
	price: number,
	rarityTier: number,
	description: string,
}

local ShopCatalog = {}

ShopCatalog.Offers = {
	{
		id = "offer_health_potion",
		name = "Health Potion",
		kind = "Consumable",
		itemId = "health_potion",
		price = 20,
		rarityTier = 1,
		description = "Restores +45 HP instantly when drunk from your Hotbar.",
	},
	{
		id = "offer_wooden_dagger",
		name = "Wooden Dagger",
		kind = "Weapon",
		itemId = "WoodenDagger",
		price = 45,
		rarityTier = 1,
		description = "Fast carved dagger (+32% swing speed, shorter reach).",
	},
	{
		id = "offer_copper_sword",
		name = "Copper Sword",
		kind = "Weapon",
		itemId = "CopperSword",
		price = 135,
		rarityTier = 2,
		description = "Forged broadblade (+35% damage, strong knockback).",
	},
	{
		id = "offer_leather_hood",
		name = "Leather Hood",
		kind = "Equipment",
		itemId = "leather_hood",
		price = 55,
		rarityTier = 1,
		description = "Helmet: +2 Defense, +6 Agility.",
	},
	{
		id = "offer_wanderer_tunic",
		name = "Wanderer Tunic",
		kind = "Equipment",
		itemId = "wanderer_tunic",
		price = 75,
		rarityTier = 1,
		description = "Armor: +3 Defense, +15 Max HP, +5 Agility.",
	},
	{
		id = "offer_apprentice_robe",
		name = "Apprentice Robe",
		kind = "Equipment",
		itemId = "apprentice_robe",
		price = 110,
		rarityTier = 2,
		description = "Armor: +2 Defense, +20 Intellect, +10 Max Mana.",
	},
	{
		id = "offer_iron_helm",
		name = "Iron Helm",
		kind = "Equipment",
		itemId = "iron_helm",
		price = 120,
		rarityTier = 2,
		description = "Helmet: +6 Defense, +20 Max HP.",
	},
	{
		id = "offer_knight_plate",
		name = "Squire Plate",
		kind = "Equipment",
		itemId = "knight_plate",
		price = 210,
		rarityTier = 3,
		description = "Armor: +9 Defense, +40 Max HP, +10 Strength.",
	},
	{
		id = "offer_copper_ring",
		name = "Copper Ring",
		kind = "Equipment",
		itemId = "copper_ring",
		price = 65,
		rarityTier = 1,
		description = "Accessory: +12 Strength (+6% Melee DMG).",
	},
	{
		id = "offer_mana_charm",
		name = "Azure Charm",
		kind = "Equipment",
		itemId = "mana_charm",
		price = 95,
		rarityTier = 2,
		description = "Accessory: +16 Intellect, +15 Max Mana.",
	},
	{
		id = "offer_runner_boots",
		name = "Runner Boots",
		kind = "Equipment",
		itemId = "runner_boots",
		price = 90,
		rarityTier = 2,
		description = "Accessory: +14 Agility (+2.4 WalkSpeed).",
	},
	{
		id = "offer_parry_manual",
		name = "Parry Manual",
		kind = "Equipment",
		itemId = "parry_manual",
		price = 125,
		rarityTier = 2,
		description = "Accessory: +10% Crit Chance, +0.06s Parry Window.",
	},
} :: { ShopOffer }

ShopCatalog.ById = {} :: { [string]: ShopOffer }
for _, offer in ShopCatalog.Offers do
	ShopCatalog.ById[offer.id] = offer
end

function ShopCatalog.Get(offerId: string?): ShopOffer?
	if typeof(offerId) ~= "string" then
		return nil
	end
	return ShopCatalog.ById[offerId]
end

return ShopCatalog
