--!strict
-- Data-driven enemy configuration (Pilgrammed-inspired R6 enemies).
-- Attack hit times are shared between server hitboxes and client R6 animations.

export type AttackId = "Combo1" | "Combo2" | "Combo3" | "SpinSlash"

export type AttackDef = {
	id: AttackId,
	range: number, -- distance to initiate this attack
	reach: number, -- cone hitbox reach at strike moment
	halfAngleDeg: number, -- cone half-angle in degrees (180 = full 360-deg AoE)
	heightTol: number, -- vertical tolerance (studs)
	windup: number, -- telegraph duration before strike
	hitTime: number, -- first/single strike time from attack start
	hitTimes: { number }?, -- optional multi-hit strike times (e.g. cyclone spin)
	hitDamages: { number }?, -- optional per-tick damages matching hitTimes
	duration: number, -- total clip duration
	damage: number,
	knockback: number, -- horizontal knockback speed (studs/s)
	lungeSpeed: number, -- forward step burst during strike
	cooldown: number,
	heavy: boolean, -- true = crimson warning glint + HeavyHit recoil anim on player
}

export type AttackPattern = {
	id: string,
	steps: { AttackId },
	maxRange: number,
	weight: number,
	usesHeavy: boolean,
}

export type EnemyDef = {
	id: string,
	displayName: string,
	maxHealth: number,
	walkSpeed: number,
	aggroRange: number,
	leashRange: number,
	respawnDelay: number,
	heavyCooldown: number,
	comboBreakRange: number,
	hitstunDuration: number, -- brief micro-stun on normal hit (seconds, NOT full stagger)
	heavyHitstunDuration: number, -- slightly longer micro-stun on heavy hit (seconds)
	hitstunChainMax: number, -- max consecutive hitstuns before brief anti-stunlock poise grace
	hitstunChainWindow: number, -- window (s) to count consecutive hitstuns
	hitstunImmuneDuration: number, -- brief poise grace (s) after hitting chain cap
	attacks: { AttackDef },
	patterns: { AttackPattern },
}

local EnemyConfig = {
	FolderName = "Enemies",
	IFrameGraceSeconds = 0.06, -- slight network generosity so visual dodges always feel fair
	MaxAttackersPerTarget = 2, -- attack token cap

	-- Spawn locations in Bandit Meadows east of Havenbrook Bridge (5 Thieves for the starter quest)
	Spawns = {
		{ enemyId = "Thief", position = Vector3.new(76, 3.6, 16), yawDeg = 95 },
		{ enemyId = "Thief", position = Vector3.new(86, 3.6, -14), yawDeg = 80 },
		{ enemyId = "Thief", position = Vector3.new(106, 3.6, 10), yawDeg = 120 },
		{ enemyId = "Thief", position = Vector3.new(122, 3.6, -18), yawDeg = 70 },
		{ enemyId = "Thief", position = Vector3.new(136, 3.6, 14), yawDeg = 135 },
	},

	Defs = {
		Thief = {
			id = "Thief",
			displayName = "Thief",
			maxHealth = 60,
			walkSpeed = 14,
			aggroRange = 32,
			leashRange = 68,
			respawnDelay = 6.0,
			heavyCooldown = 2.6,
			comboBreakRange = 13.5,
			hitstunDuration = 0.28, -- 280 ms brief stun on normal hit
			heavyHitstunDuration = 0.42, -- 420 ms brief stun on heavy hit
			hitstunChainMax = 4, -- allows full 3-hit M1 combo + 1 follow-up before brief hyper-armor break
			hitstunChainWindow = 2.2,
			hitstunImmuneDuration = 0.95,
			attacks = {
				{
					id = "Combo1",
					range = 7.6,
					reach = 8.4,
					halfAngleDeg = 66,
					heightTol = 5.5,
					windup = 0.34,
					hitTime = 0.38,
					duration = 0.58,
					damage = 10,
					knockback = 4,
					lungeSpeed = 10,
					cooldown = 0,
					heavy = false,
				},
				{
					id = "Combo2",
					range = 8.4,
					reach = 8.6,
					halfAngleDeg = 68,
					heightTol = 5.5,
					windup = 0.22,
					hitTime = 0.26,
					duration = 0.52,
					damage = 11,
					knockback = 4,
					lungeSpeed = 13,
					cooldown = 0,
					heavy = false,
				},
				{
					id = "Combo3",
					range = 8.8,
					reach = 9.0,
					halfAngleDeg = 72,
					heightTol = 5.5,
					windup = 0.32,
					hitTime = 0.37,
					duration = 0.84,
					damage = 14,
					knockback = 20, -- slight knockback on 3rd hit of 1-2-3 combo
					lungeSpeed = 18,
					cooldown = 0,
					heavy = false,
				},
				{
					id = "SpinSlash",
					range = 9.8,
					reach = 9.2,
					halfAngleDeg = 180, -- full 360-degree 720-deg double-cyclone heavy spin
					heightTol = 5.5,
					windup = 0.55,
					hitTime = 0.62,
					hitTimes = { 0.62, 0.80, 0.98 },
					hitDamages = { 7, 7, 10 }, -- 24 total multi-hit cyclone damage
					duration = 1.56,
					damage = 10,
					knockback = 22, -- slight knockback + HeavyHit stagger anim on final tick
					lungeSpeed = 20,
					cooldown = 2.6,
					heavy = true,
				},
			},
			-- Randomized unpredictable attack patterns: sudden heavy, 1-2-3 combo, 1-2-3 into heavy, or 1-2 feint into heavy
			patterns = {
				{ id = "SuddenHeavy", steps = { "SpinSlash" }, maxRange = 9.8, weight = 32, usesHeavy = true },
				{ id = "Combo123", steps = { "Combo1", "Combo2", "Combo3" }, maxRange = 7.8, weight = 36, usesHeavy = false },
				{ id = "Combo123Heavy", steps = { "Combo1", "Combo2", "Combo3", "SpinSlash" }, maxRange = 7.8, weight = 22, usesHeavy = true },
				{ id = "Combo12Heavy", steps = { "Combo1", "Combo2", "SpinSlash" }, maxRange = 7.8, weight = 14, usesHeavy = true },
			},
		} :: EnemyDef,
	},
}

-- Startup consistency assertions
for id, def in EnemyConfig.Defs do
	assert(def.maxHealth > 0 and def.walkSpeed > 0, "Invalid stats for enemy " .. id)
	assert(#def.attacks > 0 and #def.patterns > 0, "Enemy must define attacks and patterns: " .. id)
	local known: { [string]: boolean } = {}
	for _, atk in def.attacks do
		assert(atk.hitTime >= atk.windup and atk.duration > atk.hitTime, "Invalid attack timings on " .. atk.id)
		assert(atk.damage > 0 and atk.reach > 0, "Invalid attack damage/reach on " .. atk.id)
		known[atk.id] = true
	end
	for _, pat in def.patterns do
		assert(#pat.steps > 0, "Empty attack pattern: " .. pat.id)
		for _, stepId in pat.steps do
			assert(known[stepId], "Unknown attack step in pattern: " .. stepId)
		end
	end
end

return table.freeze(EnemyConfig)
