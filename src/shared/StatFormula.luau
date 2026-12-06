--!strict
-- Pure Pilgrammed Stat Calculation Formula (shared between Server Combat/Stats and Client Cabinet UI).
-- Follows pilgrammed-progression:
--   BaseHealth, BaseMana, STR (+0.5% melee), INT (+0.5% magic, +1 Mana), DEX (+0.5% swing speed),
--   DEF (-0.5 flat + 0.2% DR with diminishing returns), AGI (+WalkSpeed), Crit (10% base, 1.25x, >100% Super Crit 1.625x).

export type FinalStats = {
	level: number,
	maxHealth: number,
	maxMana: number,
	strength: number,
	intellect: number,
	dexterity: number,
	defense: number,
	agility: number,
	critChance: number,
	critDamage: number,
	meleeDamageMult: number,
	magicDamageMult: number,
	swingSpeedBonus: number,
	bonusWalkSpeed: number,
	damageReduction: number,
	flatDefense: number,
	parryWindowBonus: number,
	healOnKill: number,
}

local StatFormula = {}

function StatFormula.ExpRequiredForLevel(level: number): number
	return 60 + math.max(0, level - 1) * 45
end

-- Pilgrammed verified SP progression: 3 * level - 1 (Lv 1 = 2 SP, Lv 2 = 5 SP, Lv 5 = 14 SP, cap Lv 17 = 50 SP)
function StatFormula.MaxSkillPoints(level: number): number
	local clamped = math.clamp(math.floor(level), 1, 20)
	return 3 * clamped - 1
end

function StatFormula.ComputeDiminishingDR(sources: { number }): number
	local sorted = table.clone(sources)
	table.sort(sorted, function(a, b)
		return a > b
	end)
	local totalDR = 0
	local decayProd = 1
	for _, dr in sorted do
		if dr == dr and math.abs(dr) ~= math.huge and dr > 0 then
			local c = math.min(dr, 0.99)
			local a = (1 - totalDR) * decayProd
			totalDR += a * c
			decayProd *= (1 - 0.4 * c)
		end
	end
	return math.clamp(totalDR, 0, 0.85)
end

function StatFormula.Compute(
	level: number,
	equipDelta: { [string]: number },
	skillDelta: { [string]: number }
): FinalStats
	local lv = math.max(1, math.floor(level))
	local function sum(k: string): number
		return (equipDelta[k] or 0) + (skillDelta[k] or 0)
	end

	local str = sum("strength")
	local intel = sum("intellect")
	local dex = sum("dexterity")
	local def = sum("defense")
	local agi = sum("agility")

	-- Base HP starts 100 (+15 per level), Base Mana starts 40 (+10 per level + INT) so Magic Branch feels fun early!
	local maxHp = math.max(10, math.floor(100 + (lv - 1) * 15 + sum("max_health")))
	local maxMana = math.max(20, math.floor(60 + (lv - 1) * 10 + intel + sum("max_mana")))

	local drSources: { number } = {}
	if def > 0 then
		table.insert(drSources, def * 0.004)
	end
	local dr = StatFormula.ComputeDiminishingDR(drSources)

	return {
		level = lv,
		maxHealth = maxHp,
		maxMana = maxMana,
		strength = str,
		intellect = intel,
		dexterity = dex,
		defense = def,
		agility = agi,
		critChance = 0.10 + sum("crit_chance"),
		critDamage = 1.25 + sum("crit_damage"),
		meleeDamageMult = math.max(0.25, 1 + str * 0.005),
		magicDamageMult = math.max(0.25, 1 + intel * 0.005),
		swingSpeedBonus = math.clamp(sum("swing_speed") + dex * 0.005, -0.30, 0.55),
		bonusWalkSpeed = math.clamp(agi * 0.17, -4, 9),
		damageReduction = dr,
		flatDefense = math.max(0, def * 0.5),
		parryWindowBonus = math.clamp(sum("parry_window"), 0, 0.14),
		healOnKill = math.max(0, sum("heal_on_kill")),
	}
end

return StatFormula
