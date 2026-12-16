--!strict
-- Canonical 4-Slot Boss Soul Registry (pilgrammed-progression / pilgrammed-ui):
--   - Players can unlock Boss Souls by defeating major Bosses (displayed as Heart icons in Book -> Soul).
--   - Up to 4 Boss Souls can be actively equipped at once (equip/unequip allowed ONLY out of combat!).
--   - First playable Boss Soul: Heavyweight (dropped by The Bandit King).

export type SoulId =
	"Heavyweight"
	| "IronVanguard"
	| "ShadowStep"
	| "BloodReaver"
	| "Frostbound"
	| "TitanHeart"

export type SoulDef = {
	id: SoulId,
	displayName: string,
	sourceBoss: string,
	heartColor: Color3,
	accentColor: Color3,
	implemented: boolean,
	buffSummary: string,
	tradeoffSummary: string,
	lore: string,
	-- Stat modifiers (0 / 1 = neutral)
	flatDefBonus: number,
	drBonus: number,
	knockbackResist: number, -- 0..0.90 reduction on incoming knockback
	swingSpeedDelta: number, -- additive attack speed modifier (e.g. -0.14)
	combatWalkSpeedMult: number, -- WalkSpeed multiplier ONLY when armed or in-combat
	combatRollSpeedMult: number, -- Roll speed/distance multiplier ONLY when armed or in-combat
}

local SoulCatalog = {}

SoulCatalog.MaxActiveSlots = 4

SoulCatalog.OrderedIds = {
	"Heavyweight",
	"IronVanguard",
	"ShadowStep",
	"BloodReaver",
	"Frostbound",
	"TitanHeart",
} :: { SoulId }

SoulCatalog.Defs = {
	Heavyweight = {
		id = "Heavyweight",
		displayName = "Heavyweight",
		sourceBoss = "The Bandit King",
		heartColor = Color3.fromRGB(214, 158, 72),
		accentColor = Color3.fromRGB(255, 226, 148),
		implemented = true,
		buffSummary = "+14 Flat DEF, +12% Damage Reduction, & 75% Knockback Resistance",
		tradeoffSummary = "-14% Attack Speed & heavier movement/roll while armed or in combat",
		lore = "Forged from the Bandit King's stolen iron arm. Unyielding weight anchors every stance against crushing blows.",
		flatDefBonus = 14,
		drBonus = 0.12,
		knockbackResist = 0.75,
		swingSpeedDelta = -0.14,
		combatWalkSpeedMult = 0.84,
		combatRollSpeedMult = 0.78,
	},
	IronVanguard = {
		id = "IronVanguard",
		displayName = "Iron Vanguard",
		sourceBoss = "Mountain Sentinel (Coming Soon)",
		heartColor = Color3.fromRGB(132, 178, 214),
		accentColor = Color3.fromRGB(204, 232, 255),
		implemented = false,
		buffSummary = "???",
		tradeoffSummary = "???",
		lore = "A dormant soul waiting within the frozen mountain peaks.",
		flatDefBonus = 0,
		drBonus = 0,
		knockbackResist = 0,
		swingSpeedDelta = 0,
		combatWalkSpeedMult = 1.0,
		combatRollSpeedMult = 1.0,
	},
	ShadowStep = {
		id = "ShadowStep",
		displayName = "Shadow Step",
		sourceBoss = "Phantom Stalker (Coming Soon)",
		heartColor = Color3.fromRGB(148, 108, 218),
		accentColor = Color3.fromRGB(214, 186, 255),
		implemented = false,
		buffSummary = "???",
		tradeoffSummary = "???",
		lore = "A swift echoing soul hidden deep in uncharted woods.",
		flatDefBonus = 0,
		drBonus = 0,
		knockbackResist = 0,
		swingSpeedDelta = 0,
		combatWalkSpeedMult = 1.0,
		combatRollSpeedMult = 1.0,
	},
	BloodReaver = {
		id = "BloodReaver",
		displayName = "Blood Reaver",
		sourceBoss = "Crimson Captain (Coming Soon)",
		heartColor = Color3.fromRGB(214, 62, 68),
		accentColor = Color3.fromRGB(255, 162, 166),
		implemented = false,
		buffSummary = "???",
		tradeoffSummary = "???",
		lore = "A relentless soul pulsing across the stormy bay.",
		flatDefBonus = 0,
		drBonus = 0,
		knockbackResist = 0,
		swingSpeedDelta = 0,
		combatWalkSpeedMult = 1.0,
		combatRollSpeedMult = 1.0,
	},
	Frostbound = {
		id = "Frostbound",
		displayName = "Frostbound",
		sourceBoss = "Glacier Lord (Coming Soon)",
		heartColor = Color3.fromRGB(98, 212, 236),
		accentColor = Color3.fromRGB(204, 246, 255),
		implemented = false,
		buffSummary = "???",
		tradeoffSummary = "???",
		lore = "A crystalline soul entombed beneath ancient snow.",
		flatDefBonus = 0,
		drBonus = 0,
		knockbackResist = 0,
		swingSpeedDelta = 0,
		combatWalkSpeedMult = 1.0,
		combatRollSpeedMult = 1.0,
	},
	TitanHeart = {
		id = "TitanHeart",
		displayName = "Titan Heart",
		sourceBoss = "Ancient Colossus (Coming Soon)",
		heartColor = Color3.fromRGB(112, 206, 134),
		accentColor = Color3.fromRGB(196, 248, 208),
		implemented = false,
		buffSummary = "???",
		tradeoffSummary = "???",
		lore = "A colossal heart humming in the deepest desert vault.",
		flatDefBonus = 0,
		drBonus = 0,
		knockbackResist = 0,
		swingSpeedDelta = 0,
		combatWalkSpeedMult = 1.0,
		combatRollSpeedMult = 1.0,
	},
} :: { [string]: SoulDef }

function SoulCatalog.Get(id: string?): SoulDef?
	if not id then
		return nil
	end
	return SoulCatalog.Defs[id]
end

export type AccumulatedSoulMods = {
	flatDefBonus: number,
	drBonus: number,
	knockbackResist: number,
	swingSpeedDelta: number,
	combatWalkSpeedMult: number,
	combatRollSpeedMult: number,
	hasHeavyweight: boolean,
}

function SoulCatalog.Accumulate(equippedIds: { string }?): AccumulatedSoulMods
	local acc: AccumulatedSoulMods = {
		flatDefBonus = 0,
		drBonus = 0,
		knockbackResist = 0,
		swingSpeedDelta = 0,
		combatWalkSpeedMult = 1.0,
		combatRollSpeedMult = 1.0,
		hasHeavyweight = false,
	}
	if not equippedIds then
		return acc
	end
	local seen: { [string]: boolean } = {}
	for _, sid in equippedIds do
		if seen[sid] then
			continue
		end
		seen[sid] = true
		local def = SoulCatalog.Defs[sid]
		if def and def.implemented then
			acc.flatDefBonus += def.flatDefBonus
			acc.drBonus = math.clamp(acc.drBonus + def.drBonus, 0, 0.55)
			acc.knockbackResist = math.clamp(acc.knockbackResist + def.knockbackResist, 0, 0.90)
			acc.swingSpeedDelta += def.swingSpeedDelta
			acc.combatWalkSpeedMult *= def.combatWalkSpeedMult
			acc.combatRollSpeedMult *= def.combatRollSpeedMult
			if sid == "Heavyweight" then
				acc.hasHeavyweight = true
			end
		end
	end
	acc.combatWalkSpeedMult = math.clamp(acc.combatWalkSpeedMult, 0.65, 1.35)
	acc.combatRollSpeedMult = math.clamp(acc.combatRollSpeedMult, 0.65, 1.35)
	return acc
end

return SoulCatalog
