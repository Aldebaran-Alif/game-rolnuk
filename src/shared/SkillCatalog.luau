--!strict
-- Pilgrammed-inspired Cabinet Skill Tree (Base & Aced tiers) spent using Skill Points
-- earned from Level Ups / Soul progression (pilgrammed-progression).

export type SkillCategory = "Offense" | "Defense" | "Utility"

export type SkillDef = {
	id: string,
	name: string,
	category: SkillCategory,
	baseCost: number,
	acedCost: number, -- additional SP cost to upgrade Base -> Aced (total = baseCost + acedCost)
	baseDesc: string,
	acedDesc: string,
	baseDelta: { [string]: number },
	acedDelta: { [string]: number }, -- total bonus when Aced (replaces baseDelta)
}

local SkillCatalog = {}

SkillCatalog.OrderedIds = {
	"tank",
	"iron_skin",
	"rally",
	"keen_edge",
	"swift_hands",
	"arcane_mind",
	"athlete",
	"vampire_fang",
}

SkillCatalog.Defs = {
	tank = {
		id = "tank",
		name = "Tank",
		category = "Defense",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+25 Max Health.",
		acedDesc = "+75 Max Health.",
		baseDelta = { max_health = 25 },
		acedDelta = { max_health = 75 },
	},
	iron_skin = {
		id = "iron_skin",
		name = "Iron Skin",
		category = "Defense",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+4 Defense (flat & DR mitigation).",
		acedDesc = "+10 Defense (flat & DR mitigation).",
		baseDelta = { defense = 4 },
		acedDelta = { defense = 10 },
	},
	rally = {
		id = "rally",
		name = "Brawler",
		category = "Offense",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+18 Strength (+9% Melee DMG).",
		acedDesc = "+42 Strength (+21% Melee DMG).",
		baseDelta = { strength = 18 },
		acedDelta = { strength = 42 },
	},
	keen_edge = {
		id = "keen_edge",
		name = "Keen Edge",
		category = "Offense",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+10% Critical Hit Chance.",
		acedDesc = "+22% Critical Hit Chance & +0.15x Crit DMG.",
		baseDelta = { crit_chance = 0.10 },
		acedDelta = { crit_chance = 0.22, crit_damage = 0.15 },
	},
	swift_hands = {
		id = "swift_hands",
		name = "Swift Hands",
		category = "Offense",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+10% Melee Swing Speed & +8 Dexterity.",
		acedDesc = "+20% Melee Swing Speed & +18 Dexterity.",
		baseDelta = { swing_speed = 0.10, dexterity = 8 },
		acedDelta = { swing_speed = 0.20, dexterity = 18 },
	},
	arcane_mind = {
		id = "arcane_mind",
		name = "Arcane Mind",
		category = "Utility",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+15 Intellect (+15 Mana, +7.5% Magic DMG).",
		acedDesc = "+35 Intellect (+35 Mana, +17.5% Magic DMG).",
		baseDelta = { intellect = 15 },
		acedDelta = { intellect = 35 },
	},
	athlete = {
		id = "athlete",
		name = "Athlete",
		category = "Utility",
		baseCost = 1,
		acedCost = 2,
		baseDesc = "+10 Agility (+1.8 WalkSpeed).",
		acedDesc = "+24 Agility (+3.8 WalkSpeed).",
		baseDelta = { agility = 10 },
		acedDelta = { agility = 24 },
	},
	vampire_fang = {
		id = "vampire_fang",
		name = "Bloodthirst",
		category = "Defense",
		baseCost = 2,
		acedCost = 3,
		baseDesc = "Heal +8 HP whenever you defeat an enemy.",
		acedDesc = "Heal +20 HP whenever you defeat an enemy.",
		baseDelta = { heal_on_kill = 8 },
		acedDelta = { heal_on_kill = 20 },
	},
} :: { [string]: SkillDef }

function SkillCatalog.Get(id: string?): SkillDef?
	if typeof(id) ~= "string" then
		return nil
	end
	return SkillCatalog.Defs[id]
end

function SkillCatalog.GetTierCost(def: SkillDef, tier: number): number
	if tier <= 0 then
		return 0
	elseif tier == 1 then
		return def.baseCost
	end
	return def.baseCost + def.acedCost
end

function SkillCatalog.ComputeUsedPoints(skills: { [string]: number }): number
	local total = 0
	for id, tier in skills do
		local def = SkillCatalog.Defs[id]
		if def and typeof(tier) == "number" and tier > 0 then
			total += SkillCatalog.GetTierCost(def, math.clamp(math.floor(tier), 0, 2))
		end
	end
	return total
end

function SkillCatalog.AccumulateStats(skills: { [string]: number }): { [string]: number }
	local out: { [string]: number } = {}
	for id, tier in skills do
		local def = SkillCatalog.Defs[id]
		if def and typeof(tier) == "number" then
			local delta = if tier >= 2 then def.acedDelta elseif tier == 1 then def.baseDelta else nil
			if delta then
				for k, v in delta do
					out[k] = (out[k] or 0) + v
				end
			end
		end
	end
	return out
end

return SkillCatalog
