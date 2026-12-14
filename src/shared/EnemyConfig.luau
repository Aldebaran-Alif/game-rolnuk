--!strict
-- Data-driven enemy configuration (Pilgrammed-inspired R6 enemies & Prairie Slime).
-- Attack hit times are shared between server hitboxes and client animations.

export type EnemyArchetype = "Thief" | "ArmoredThief" | "Mossbud" | "Pebble" | "LivingRock"
export type AttackId =
	"Combo1"
	| "Combo2"
	| "Combo3"
	| "SpinSlash"
	| "MossHeadbutt"
	| "MossSpinRoll"
	| "GolemSwing"
	| "GolemOverheadSmash"

export type AttackDef = {
	id: AttackId,
	range: number, -- distance to initiate this attack
	reach: number, -- cone/AoE hitbox reach at strike moment
	halfAngleDeg: number, -- cone half-angle in degrees (180 = full 360-deg AoE)
	heightTol: number, -- vertical tolerance (studs)
	windup: number, -- telegraph duration before strike / launch
	hitTime: number, -- first/single strike time from attack start
	hitTimes: { number }?, -- optional multi-hit strike times (e.g. cyclone spin)
	hitDamages: { number }?, -- optional per-tick damages matching hitTimes
	duration: number, -- total clip duration
	damage: number,
	knockback: number, -- horizontal knockback speed (studs/s)
	lungeSpeed: number, -- forward step burst during strike
	cooldown: number,
	heavy: boolean, -- true = yellow heavy warning glint + HeavyHit recoil anim on player
	jumpHeight: number?, -- optional parabolic jump apex height
	rollSpeed: number?, -- optional continuous spinning forward roll speed (MossSpinRoll)
	rollEndTime: number?, -- optional time when spinning roll finishes and recovery begins
	telegraphRadius: number?, -- optional ground AoE telegraph circle radius
}

export type AttackPattern = {
	id: string,
	steps: { AttackId },
	maxRange: number,
	weight: number,
	usesHeavy: boolean,
}

export type ThiefHeadVariant = {
	id: string,
	hatId: number?,
	recolorRed: boolean?,
	weight: number,
}

export type CaveSpawnSpec = {
	enemyId: "Pebble" | "LivingRock",
	position: Vector3,
	yawDeg: number,
	wanderRadius: number,
	ambushMode: ("Floor" | "Ceiling")?,
	ceilingY: number?,
	oreKind: ("Copper" | "Iron")?,
}

export type EnemyDef = {
	id: string,
	archetype: EnemyArchetype,
	displayName: string,
	maxHealth: number,
	defense: number, -- flat DEF (reduced by 80% while Staggered per pilgrammed-combat)
	walkSpeed: number,
	attackSpeedMult: number, -- scales attack anim + hitbox timings 1:1
	aggroRange: number,
	leashRange: number,
	respawnDelay: number,
	heavyCooldown: number,
	comboBreakRange: number,
	staggerDuration: number, -- parry stagger duration (s)
	hitstunDuration: number, -- brief micro-stun on Last Hit (s)
	heavyHitstunDuration: number, -- slightly longer micro-stun on Heavy Attack (s)
	hitstunChainMax: number,
	hitstunChainWindow: number,
	hitstunImmuneDuration: number,
	isNeutral: boolean?, -- passive/neutral mob: wanders peacefully, only fights back if attacked!
	staggerImmune: boolean?, -- Big/Heavy mob: immune to Parry Stagger & Hitstun!
	isCaveEnemy: boolean?, -- subterranean mob: uses cave floor raycasts & stays inside mine bounds
	weaponPool: { string }?,
	attacks: { AttackDef },
	patterns: { AttackPattern },
}

local function makeBanditAttacks(dmgScale: number): { AttackDef }
	local function s(v: number): number
		return math.max(1, math.floor(v * dmgScale + 0.5))
	end
	return {
		{
			id = "Combo1",
			range = 7.8,
			reach = 8.4,
			halfAngleDeg = 66,
			heightTol = 5.5,
			windup = 0.34,
			hitTime = 0.38,
			duration = 0.58,
			damage = s(10),
			knockback = 4,
			lungeSpeed = 11,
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
			damage = s(11),
			knockback = 4,
			lungeSpeed = 14,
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
			damage = s(14),
			knockback = 20,
			lungeSpeed = 18,
			cooldown = 0,
			heavy = false,
		},
		{
			id = "SpinSlash",
			range = 9.8,
			reach = 9.2,
			halfAngleDeg = 180, -- full 360-degree cyclone heavy spin
			heightTol = 5.5,
			windup = 0.55,
			hitTime = 0.62,
			hitTimes = { 0.62, 0.80, 0.98 },
			hitDamages = { s(7), s(7), s(10) },
			duration = 1.56,
			damage = s(10),
			knockback = 22,
			lungeSpeed = 20,
			cooldown = 2.1,
			heavy = true,
		},
	}
end

local BANDIT_PATTERNS: { AttackPattern } = {
	{ id = "SuddenHeavy", steps = { "SpinSlash" }, maxRange = 9.8, weight = 30, usesHeavy = true },
	{ id = "Combo123", steps = { "Combo1", "Combo2", "Combo3" }, maxRange = 7.8, weight = 38, usesHeavy = false },
	{ id = "Combo123Heavy", steps = { "Combo1", "Combo2", "Combo3", "SpinSlash" }, maxRange = 7.8, weight = 20, usesHeavy = true },
	{ id = "Combo12Heavy", steps = { "Combo1", "Combo2", "SpinSlash" }, maxRange = 7.8, weight = 14, usesHeavy = true },
}

local EnemyConfig = {
	FolderName = "Enemies",
	IFrameGraceSeconds = 0.06,
	MaxAttackersPerTarget = 2,

	-- Classic Pilgrammed R6 HumanoidDescription specs for all The Prairie Thieves
	ThiefAppearance = {
		SkinColor = Color3.fromRGB(214, 214, 218), -- whitish-grey Pilgrammed Thief skin
		FaceBundleId = 10772390057471, -- Roblox Dynamic Head Bundle "Mysterious"
		FaceHeadAssetId = 82341909053958, -- Resolved Head asset inside Mysterious bundle (10772390057471)
		ShirtId = 5109860974, -- Classic Pilgrammed Thief Shirt
		PantsId = 5109838395, -- Classic Pilgrammed Thief Pants
		ArmoredHelmHatId = 15103686774, -- Viking Helm ONLY for High-DEF Armored Thief variant
		DuragColor = Color3.fromRGB(168, 28, 34), -- Crimson red durag tint for Hat 127290326482794
		RegularHeadVariants = {
			{ id = "Bald", hatId = nil, recolorRed = false, weight = 30 },
			{ id = "Durag", hatId = 127290326482794, recolorRed = true, weight = 34 },
			{ id = "Pot", hatId = 6837506, recolorRed = false, weight = 18 },
			{ id = "WeldingMask", hatId = 10832141, recolorRed = false, weight = 18 },
		} :: { ThiefHeadVariant },
	},

	-- Prairie enemy population caps (total 23 active mobs spread across The Prairie)
	PrairiePopulation = {
		Thief = 12,
		ArmoredThief = 5,
		Mossbud = 6,
	},

	-- Legacy fallback spawn points in Bandit Meadows east of Havenbrook Bridge
	Spawns = {
		{ enemyId = "Thief", position = Vector3.new(76, 3.6, 16), yawDeg = 95 },
		{ enemyId = "Thief", position = Vector3.new(86, 3.6, -14), yawDeg = 80 },
		{ enemyId = "Thief", position = Vector3.new(106, 3.6, 10), yawDeg = 120 },
		{ enemyId = "ArmoredThief", position = Vector3.new(138, 3.6, -24), yawDeg = 70 },
		{ enemyId = "Mossbud", position = Vector3.new(118, 3.6, 32), yawDeg = 135 },
	},

	-- Curated subterranean Bandit Mine & Depths enemy placements (Pebble neutral roamers + Living Rock floor/ceiling ambushers!)
	CaveSpawns = {
		-- Passive / Neutral Pebbles wandering across galleries & branches
		{ enemyId = "Pebble", position = Vector3.new(332, 18.0, -176), yawDeg = 180, wanderRadius = 9 },
		{ enemyId = "Pebble", position = Vector3.new(332, 23.0, -222), yawDeg = 90, wanderRadius = 10 },
		{ enemyId = "Pebble", position = Vector3.new(378, 26.0, -219), yawDeg = -90, wanderRadius = 8 },
		{ enemyId = "Pebble", position = Vector3.new(384, 31.0, -278), yawDeg = 45, wanderRadius = 8 },
		{ enemyId = "Pebble", position = Vector3.new(418, -30.0, -440), yawDeg = -45, wanderRadius = 10 },
		{ enemyId = "Pebble", position = Vector3.new(478, -34.0, -438), yawDeg = 135, wanderRadius = 12 },

		-- Ambush Living Rock Stone Golems (Floor & Ceiling camouflage variants!)
		{ enemyId = "LivingRock", position = Vector3.new(332, 26.0, -254), yawDeg = 0, wanderRadius = 0, ambushMode = "Floor", oreKind = "Copper" },
		{ enemyId = "LivingRock", position = Vector3.new(332, 29.0, -280), yawDeg = 0, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = 41.5, oreKind = "Copper" },
		{ enemyId = "LivingRock", position = Vector3.new(496, -34.0, -440), yawDeg = -90, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
		{ enemyId = "LivingRock", position = Vector3.new(496, -34.0, -456), yawDeg = -135, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = -16.5, oreKind = "Iron" },
		{ enemyId = "LivingRock", position = Vector3.new(362, -38.0, -503), yawDeg = 90, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
	} :: { CaveSpawnSpec },

	Defs = {
		Thief = {
			id = "Thief",
			archetype = "Thief",
			displayName = "Thief",
			maxHealth = 60,
			defense = 0,
			walkSpeed = 14.5,
			attackSpeedMult = 1.24, -- faster, snappier bandit swings balanced against player
			aggroRange = 32,
			leashRange = 68,
			respawnDelay = 6.0,
			heavyCooldown = 2.1,
			comboBreakRange = 13.5,
			staggerDuration = 1.25, -- crisp punish window (shortened from 2.2s!)
			hitstunDuration = 0.24, -- brief micro-stun on Last Hit only
			heavyHitstunDuration = 0.36, -- brief micro-stun on Heavy Attack (R)
			hitstunChainMax = 4,
			hitstunChainWindow = 2.0,
			hitstunImmuneDuration = 0.90,
			weaponPool = { "WoodenDagger", "OldSword", "CopperSword" },
			attacks = makeBanditAttacks(1.0),
			patterns = BANDIT_PATTERNS,
		} :: EnemyDef,

		ArmoredThief = {
			id = "ArmoredThief",
			archetype = "ArmoredThief",
			displayName = "Brute",
			maxHealth = 115,
			defense = 5, -- flat 5 DEF (drops to 1 DEF while Parried/Staggered!)
			walkSpeed = 13.5,
			attackSpeedMult = 1.15,
			aggroRange = 34,
			leashRange = 72,
			respawnDelay = 9.0,
			heavyCooldown = 2.0,
			comboBreakRange = 14.0,
			staggerDuration = 1.15,
			hitstunDuration = 0.20,
			heavyHitstunDuration = 0.32,
			hitstunChainMax = 3,
			hitstunChainWindow = 2.0,
			hitstunImmuneDuration = 1.10,
			weaponPool = { "OldSword", "CopperSword" },
			attacks = makeBanditAttacks(1.25),
			patterns = {
				{ id = "SuddenHeavy", steps = { "SpinSlash" }, maxRange = 9.8, weight = 36, usesHeavy = true },
				{ id = "Combo123", steps = { "Combo1", "Combo2", "Combo3" }, maxRange = 7.8, weight = 32, usesHeavy = false },
				{ id = "Combo123Heavy", steps = { "Combo1", "Combo2", "Combo3", "SpinSlash" }, maxRange = 7.8, weight = 22, usesHeavy = true },
				{ id = "Combo12Heavy", steps = { "Combo1", "Combo2", "SpinSlash" }, maxRange = 7.8, weight = 18, usesHeavy = true },
			},
		} :: EnemyDef,

		Mossbud = {
			id = "Mossbud",
			archetype = "Mossbud",
			displayName = "Mossbud",
			maxHealth = 95,
			defense = 3,
			walkSpeed = 12.0,
			attackSpeedMult = 1.0,
			aggroRange = 30,
			leashRange = 72,
			respawnDelay = 7.5,
			heavyCooldown = 2.5,
			comboBreakRange = 24.0,
			staggerDuration = 1.45,
			hitstunDuration = 0.24,
			heavyHitstunDuration = 0.36,
			hitstunChainMax = 3,
			hitstunChainWindow = 2.2,
			hitstunImmuneDuration = 1.00,
			attacks = {
				{
					id = "MossHeadbutt",
					range = 7.6,
					reach = 7.2,
					halfAngleDeg = 76,
					heightTol = 5.5,
					windup = 0.30,
					hitTime = 0.42,
					duration = 0.74,
					damage = 11,
					knockback = 14,
					lungeSpeed = 24,
					cooldown = 0,
					heavy = false,
				},
				{
					id = "MossSpinRoll",
					range = 24.0,
					reach = 4.9, -- active rolling boulder hitbox while spinning forward!
					halfAngleDeg = 180,
					heightTol = 5.5,
					windup = 0.48, -- brief tremble + dust telegraph before launching
					hitTime = 0.48, -- roll starts immediately at end of windup
					rollEndTime = 1.40, -- 0.92s continuous forward spin (~36 studs!)
					duration = 1.88, -- 0.48s crisp recovery after stopping
					damage = 18,
					knockback = 24,
					lungeSpeed = 0,
					rollSpeed = 42,
					cooldown = 2.5,
					heavy = true, -- dodgeable with [Q] and parryable with [F] to stagger!
				},
			},
			patterns = {
				{ id = "SpinRollCharge", steps = { "MossSpinRoll" }, maxRange = 24.0, weight = 54, usesHeavy = true },
				{ id = "HeadbuttStrike", steps = { "MossHeadbutt" }, maxRange = 7.6, weight = 30, usesHeavy = false },
				{ id = "HeadbuttIntoRoll", steps = { "MossHeadbutt", "MossSpinRoll" }, maxRange = 7.6, weight = 24, usesHeavy = true },
			},
		} :: EnemyDef,

		Pebble = {
			id = "Pebble",
			archetype = "Pebble",
			displayName = "Pebble",
			maxHealth = 75,
			defense = 4,
			walkSpeed = 11.0,
			attackSpeedMult = 1.0,
			aggroRange = 22,
			leashRange = 36,
			respawnDelay = 12.0,
			heavyCooldown = 3.0,
			comboBreakRange = 18.0,
			staggerDuration = 1.35,
			hitstunDuration = 0.24,
			heavyHitstunDuration = 0.34,
			hitstunChainMax = 3,
			hitstunChainWindow = 2.0,
			hitstunImmuneDuration = 1.0,
			isNeutral = true, -- wanders peacefully in Bandit Mine; only fights back if attacked!
			isCaveEnemy = true,
			attacks = {
				{
					id = "MossHeadbutt",
					range = 7.2,
					reach = 6.8,
					halfAngleDeg = 76,
					heightTol = 5.0,
					windup = 0.30,
					hitTime = 0.42,
					duration = 0.74,
					damage = 9,
					knockback = 12,
					lungeSpeed = 18,
					cooldown = 0,
					heavy = false,
				},
				{
					id = "MossSpinRoll",
					range = 18.0,
					reach = 4.6,
					halfAngleDeg = 180,
					heightTol = 5.0,
					windup = 0.44,
					hitTime = 0.44,
					rollEndTime = 1.12, -- tighter cavern-safe roll (~22 studs)
					duration = 1.56,
					damage = 14,
					knockback = 18,
					lungeSpeed = 0,
					rollSpeed = 34,
					cooldown = 3.0,
					heavy = true,
				},
			},
			patterns = {
				{ id = "PebbleHeadbutt", steps = { "MossHeadbutt" }, maxRange = 7.2, weight = 52, usesHeavy = false },
				{ id = "PebbleRoll", steps = { "MossSpinRoll" }, maxRange = 18.0, weight = 36, usesHeavy = true },
				{ id = "HeadbuttRoll", steps = { "MossHeadbutt", "MossSpinRoll" }, maxRange = 7.2, weight = 18, usesHeavy = true },
			},
		} :: EnemyDef,

		LivingRock = {
			id = "LivingRock",
			archetype = "LivingRock",
			displayName = "Living Rock",
			maxHealth = 240,
			defense = 7, -- heavy stone armor!
			walkSpeed = 9.5, -- slow, unstoppable stone colossus
			attackSpeedMult = 1.0,
			aggroRange = 30,
			leashRange = 46,
			respawnDelay = 18.0,
			heavyCooldown = 2.8,
			comboBreakRange = 14.0,
			staggerDuration = 1.0,
			hitstunDuration = 0.0,
			heavyHitstunDuration = 0.0,
			hitstunChainMax = 1,
			hitstunChainWindow = 1.0,
			hitstunImmuneDuration = 1.0,
			staggerImmune = true, -- Big/Heavy Stone Golem: cannot be staggered or hitstunned!
			isCaveEnemy = true,
			attacks = {
				{
					id = "GolemSwing",
					range = 10.2,
					reach = 10.0,
					halfAngleDeg = 88,
					heightTol = 7.0,
					windup = 0.52, -- clear weighty windup for Parry [F] / Roll [Q]
					hitTime = 0.68,
					duration = 1.20,
					damage = 22,
					knockback = 24,
					lungeSpeed = 12,
					cooldown = 0,
					heavy = true,
				},
				{
					id = "GolemOverheadSmash",
					range = 11.4,
					reach = 11.0, -- 360-deg crushing boulder slam shockwave!
					halfAngleDeg = 180,
					heightTol = 7.5,
					windup = 0.72, -- unmistakable golden Heavy star + twin-arm overhead lift
					hitTime = 0.88,
					duration = 1.54,
					damage = 32,
					knockback = 32,
					lungeSpeed = 10,
					cooldown = 3.2,
					heavy = true,
					telegraphRadius = 11.0,
				},
			},
			patterns = {
				{ id = "BoulderSweep", steps = { "GolemSwing" }, maxRange = 10.2, weight = 46, usesHeavy = false },
				{ id = "OverheadCrusher", steps = { "GolemOverheadSmash" }, maxRange = 11.4, weight = 36, usesHeavy = true },
				{ id = "SweepIntoSmash", steps = { "GolemSwing", "GolemOverheadSmash" }, maxRange = 10.2, weight = 22, usesHeavy = true },
			},
		} :: EnemyDef,
	},
}

-- Startup consistency assertions
for id, def in EnemyConfig.Defs do
	assert(def.maxHealth > 0 and def.walkSpeed > 0 and def.attackSpeedMult > 0, "Invalid stats for enemy " .. id)
	assert(def.defense >= 0 and def.staggerDuration > 0, "Invalid def/stagger for enemy " .. id)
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
