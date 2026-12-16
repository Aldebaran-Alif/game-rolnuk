--!strict
-- Data-driven enemy configuration (Pilgrammed-inspired R6 enemies & Prairie Slime).
-- Attack hit times are shared between server hitboxes and client animations.

export type EnemyArchetype = "Thief" | "ArmoredThief" | "Mossbud" | "Pebble" | "LivingRock"
export type EnemySizeClass = "Small" | "Medium" | "Big"

export type EnemyDropInfo = {
	name: string,
	chancePct: number,
}

export type EnemyBestiaryInfo = {
	location: string,
	goldText: string,
	baseDamage: number,
	description: string,
	drops: { EnemyDropInfo },
}
export type AttackId =
	"Combo1"
	| "Combo2"
	| "Combo3"
	| "SpinSlash"
	| "MossHeadbutt"
	| "MossSpinRoll"
	| "GolemRightSwipe"
	| "GolemLeftSwipe"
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
	heavy: boolean, -- true = yellow heavy warning star + HeavyHit recoil anim on player
	unparryable: boolean?, -- true = Red Eye Flare 4-pt star + Red Highlight + Unparryable SFX; pierces Parry (must Roll/Dodge!)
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

export type CavePoolKind = "Pebble" | "LivingRockFloor" | "LivingRockCeiling"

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
	sizeClass: EnemySizeClass, -- Small/Medium: Basic Parry -> recoil + combo reset + Poise drain, Heavy/Poise0 -> Stagger; Big: Unstoppable!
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
	staggerDuration: number, -- full stagger duration on Heavy Parry or Poise Break (s)
	parryRecoilDuration: number, -- brief interrupt recoil when Basic Attack is parried (s)
	poiseMax: number, -- Poise pool depleted by Basic Parries & heavy hits -> triggers full Stagger at 0
	basicParryPoiseDamage: number, -- Poise lost when player parries a Basic Attack
	poiseDecayDelay: number, -- seconds without Poise damage before Poise regenerates
	poiseDecayRate: number, -- Poise regenerated per second after delay
	hitstunDuration: number, -- brief micro-stun on Last Hit (s)
	heavyHitstunDuration: number, -- slightly longer micro-stun on Heavy Attack (s)
	hitstunChainMax: number,
	hitstunChainWindow: number,
	hitstunImmuneDuration: number,
	isNeutral: boolean?, -- passive/neutral mob: wanders peacefully, only fights back if attacked!
	hitstunImmune: boolean?, -- Big/Heavy mob: immune to regular hitstun & knockback (still recoils on Basic Parry & staggers on Heavy Parry / Poise Break!)
	isCaveEnemy: boolean?, -- subterranean mob: uses cave floor raycasts & stays inside mine bounds
	weaponPool: { string }?,
	bestiary: EnemyBestiaryInfo,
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
	BestiaryOrder = { "Thief", "ArmoredThief", "Mossbud", "Pebble", "LivingRock", "BanditKing" },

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

	-- Active population caps & minimum spacing inside Bandit Mine & Depths (strictly outside Arena Boss!)
	CavePopulation = {
		Pebble = 6,
		LivingRockFloor = 3,
		LivingRockCeiling = 2,
		MinSpacing = 18,
	},

	-- Wide randomized candidate spawn pools across every corridor, mining branch, shaft & ceiling (strictly outside Boss Arena Z > -558!)
	-- On initial spawn and every respawn, ThiefService shuffles & picks an unoccupied, raycast-validated site.
	CaveSpawnPools = {
		Pebble = {
			-- Upper Main Mine Gallery (0..3)
			{ enemyId = "Pebble", position = Vector3.new(328, 18.0, -176), yawDeg = 180, wanderRadius = 8 },
			{ enemyId = "Pebble", position = Vector3.new(338, 18.0, -189), yawDeg = -130, wanderRadius = 8 },
			{ enemyId = "Pebble", position = Vector3.new(330, 23.0, -222), yawDeg = 90, wanderRadius = 9 },
			{ enemyId = "Pebble", position = Vector3.new(332, 26.0, -255), yawDeg = 0, wanderRadius = 8 },
			{ enemyId = "Pebble", position = Vector3.new(330, 29.0, -284), yawDeg = 45, wanderRadius = 8 },
			-- Upper Branch 1 (Eastern Copper Pocket)
			{ enemyId = "Pebble", position = Vector3.new(356, 23.0, -219), yawDeg = -90, wanderRadius = 7 },
			{ enemyId = "Pebble", position = Vector3.new(379, 26.0, -217), yawDeg = -60, wanderRadius = 7 },
			-- Upper Branch 2 (Upper Iron Alcove)
			{ enemyId = "Pebble", position = Vector3.new(360, 29.0, -278), yawDeg = 60, wanderRadius = 8 },
			{ enemyId = "Pebble", position = Vector3.new(383, 31.0, -282), yawDeg = 140, wanderRadius = 7 },
			-- First Chasm Ravine Floor & North Bridge Landing
			{ enemyId = "Pebble", position = Vector3.new(360, 17.5, -310), yawDeg = -35, wanderRadius = 9 },
			{ enemyId = "Pebble", position = Vector3.new(362, 24.0, -340), yawDeg = 120, wanderRadius = 8 },
			-- Deep Mine Shaft Elbow & Crossroads Hub
			{ enemyId = "Pebble", position = Vector3.new(329, -4.0, -444), yawDeg = 90, wanderRadius = 7 },
			{ enemyId = "Pebble", position = Vector3.new(414, -30.0, -446), yawDeg = -45, wanderRadius = 9 },
			-- Branch A: Deep Mining Cavern (West / East / North)
			{ enemyId = "Pebble", position = Vector3.new(475, -34.0, -438), yawDeg = 110, wanderRadius = 10 },
			{ enemyId = "Pebble", position = Vector3.new(502, -34.0, -444), yawDeg = -100, wanderRadius = 11 },
			{ enemyId = "Pebble", position = Vector3.new(496, -34.0, -422), yawDeg = 175, wanderRadius = 10 },
			-- Branch B: Bandit Outpost Open Floor & King's Gauntlet Elbow
			{ enemyId = "Pebble", position = Vector3.new(370, -28.0, -378), yawDeg = -20, wanderRadius = 8 },
			{ enemyId = "Pebble", position = Vector3.new(417, -34.0, -502), yawDeg = 180, wanderRadius = 8 },
		} :: { CaveSpawnSpec },

		LivingRockFloor = {
			-- Upper Galleries & Mining Branches
			{ enemyId = "LivingRock", position = Vector3.new(326, 23.0, -226), yawDeg = 45, wanderRadius = 0, ambushMode = "Floor", oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(332, 26.0, -254), yawDeg = 0, wanderRadius = 0, ambushMode = "Floor", oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(326, 29.0, -283), yawDeg = 35, wanderRadius = 0, ambushMode = "Floor", oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(377, 26.0, -219), yawDeg = -90, wanderRadius = 0, ambushMode = "Floor", oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(379, 31.0, -278), yawDeg = -110, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
			-- First Chasm Ravine Iron Floor (strictly clear of water pool, spur wall & escape ramp!)
			{ enemyId = "LivingRock", position = Vector3.new(350, 17.5, -313), yawDeg = -45, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
			-- Deep Crossroads Hub & Deep Mining Cavern
			{ enemyId = "LivingRock", position = Vector3.new(424, -30.0, -434), yawDeg = -135, wanderRadius = 0, ambushMode = "Floor", oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(496, -34.0, -440), yawDeg = -90, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
			{ enemyId = "LivingRock", position = Vector3.new(498, -34.0, -460), yawDeg = 180, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
			-- King's Gauntlet Turn (outside Boss Gate!)
			{ enemyId = "LivingRock", position = Vector3.new(362, -38.0, -503), yawDeg = 90, wanderRadius = 0, ambushMode = "Floor", oreKind = "Iron" },
		} :: { CaveSpawnSpec },

		LivingRockCeiling = {
			-- Upper Galleries & Upper Iron Branch Ceilings (verified 12-15 studs clear!)
			{ enemyId = "LivingRock", position = Vector3.new(332, 18.0, -172), yawDeg = 180, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = 33.0, oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(332, 23.0, -229), yawDeg = 0, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = 37.0, oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(332, 29.0, -280), yawDeg = 0, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = 41.5, oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(362, 29.0, -278), yawDeg = -90, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = 41.0, oreKind = "Iron" },
			-- Deep Crossroads, Deep Mining Cavern, Outpost Corridor & King's Gauntlet Ceilings (13.5-17.5 studs clear!)
			{ enemyId = "LivingRock", position = Vector3.new(411, -30.0, -440), yawDeg = 90, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = -16.5, oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(496, -34.0, -424), yawDeg = -45, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = -16.5, oreKind = "Iron" },
			{ enemyId = "LivingRock", position = Vector3.new(496, -34.0, -456), yawDeg = -135, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = -16.5, oreKind = "Iron" },
			{ enemyId = "LivingRock", position = Vector3.new(417, -30.0, -392), yawDeg = 0, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = -16.5, oreKind = "Copper" },
			{ enemyId = "LivingRock", position = Vector3.new(417, -34.0, -496), yawDeg = 180, wanderRadius = 0, ambushMode = "Ceiling", ceilingY = -16.5, oreKind = "Iron" },
		} :: { CaveSpawnSpec },
	},

	Defs = {
		Thief = {
			id = "Thief",
			archetype = "Thief",
			sizeClass = "Medium",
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
			staggerDuration = 2.25, -- full stagger on Heavy Parry or Poise Break
			parryRecoilDuration = 1.30, -- rewarding brief parry stun on Basic Parry (1-2 counter swings!)
			poiseMax = 100,
			basicParryPoiseDamage = 38, -- 3 Basic Parries = Poise Break!
			poiseDecayDelay = 4.5,
			poiseDecayRate = 25,
			hitstunDuration = 0.24, -- brief micro-stun on Last Hit only
			heavyHitstunDuration = 0.36, -- brief micro-stun on Heavy Attack (R)
			hitstunChainMax = 4,
			hitstunChainWindow = 2.0,
			hitstunImmuneDuration = 0.90,
			weaponPool = { "WoodenDagger", "OldSword", "CopperSword" },
			bestiary = {
				location = "The Prairie",
				goldText = "14–28 Gold",
				baseDamage = 10,
				description = "Common crooks found all over The Prairie. Agile swings and evasive rolls — parry their Spin Slash or break Poise to stagger.",
				drops = {
					{ name = "Bandit Bandana", chancePct = 14.0 },
					{ name = "Wooden Dagger", chancePct = 12.9 },
					{ name = "Old Sword", chancePct = 10.1 },
					{ name = "Copper Sword", chancePct = 6.8 },
				},
			},
			attacks = makeBanditAttacks(1.0),
			patterns = BANDIT_PATTERNS,
		} :: EnemyDef,

		ArmoredThief = {
			id = "ArmoredThief",
			archetype = "ArmoredThief",
			sizeClass = "Medium",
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
			staggerDuration = 2.10,
			parryRecoilDuration = 1.20,
			poiseMax = 120,
			basicParryPoiseDamage = 34, -- 4 Basic Parries = Poise Break!
			poiseDecayDelay = 4.5,
			poiseDecayRate = 25,
			hitstunDuration = 0.20,
			heavyHitstunDuration = 0.32,
			hitstunChainMax = 3,
			hitstunChainWindow = 2.0,
			hitstunImmuneDuration = 1.10,
			weaponPool = { "OldSword", "CopperSword" },
			bestiary = {
				location = "The Prairie",
				goldText = "26–44 Gold",
				baseDamage = 13,
				description = "Helmeted heavy bandit patrolling the outer Prairie meadows. High defense and fierce strikes — break his Poise to cut through armor.",
				drops = {
					{ name = "Old Sword", chancePct = 16.3 },
					{ name = "Iron Helm", chancePct = 16.0 },
					{ name = "Copper Sword", chancePct = 10.9 },
					{ name = "Squire Plate", chancePct = 10.0 },
				},
			},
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
			sizeClass = "Small",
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
			staggerDuration = 2.40,
			parryRecoilDuration = 1.35,
			poiseMax = 100,
			basicParryPoiseDamage = 38, -- 3 Basic Parries = Poise Break!
			poiseDecayDelay = 4.5,
			poiseDecayRate = 25,
			hitstunDuration = 0.24,
			heavyHitstunDuration = 0.36,
			hitstunChainMax = 3,
			hitstunChainWindow = 2.2,
			hitstunImmuneDuration = 1.00,
			bestiary = {
				location = "The Prairie",
				goldText = "18–28 Gold",
				baseDamage = 11,
				description = "Mischievous mossy rock sprite disguised among red Prairie flowers and bushes. Ambushes passersby with a fast spinning roll.",
				drops = {
					{ name = "Moss Petal (1–2x)", chancePct = 85.0 },
				},
			},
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
			sizeClass = "Small",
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
			staggerDuration = 2.30,
			parryRecoilDuration = 1.30,
			poiseMax = 90,
			basicParryPoiseDamage = 36, -- 3 Basic Parries = Poise Break!
			poiseDecayDelay = 4.5,
			poiseDecayRate = 24,
			hitstunDuration = 0.24,
			heavyHitstunDuration = 0.34,
			hitstunChainMax = 3,
			hitstunChainWindow = 2.0,
			hitstunImmuneDuration = 1.0,
			isNeutral = true, -- wanders peacefully in Bandit Mine; only fights back if attacked!
			isCaveEnemy = true,
			bestiary = {
				location = "Bandit Mine",
				goldText = "14–22 Gold",
				baseDamage = 9,
				description = "Docile cavern rock creature wandering the Bandit Mine tunnels. Peaceful unless provoked — rolls hard when cornered.",
				drops = {
					{ name = "Stone (2–3x)", chancePct = 100.0 },
					{ name = "Copper Ore (1–2x)", chancePct = 48.0 },
				},
			},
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
			sizeClass = "Big", -- Unstoppable colossus: player Parry grants 0 dmg + VFX/SFX, but never stops attack, never resets combo, never staggers!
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
			staggerDuration = 1.45,
			parryRecoilDuration = 0.46,
			poiseMax = 160,
			basicParryPoiseDamage = 35, -- 5 Basic Parries or 1 Heavy Overhead Smash Parry = Full Stagger!
			poiseDecayDelay = 5.0,
			poiseDecayRate = 28,
			hitstunDuration = 0.0,
			heavyHitstunDuration = 0.0,
			hitstunChainMax = 1,
			hitstunChainWindow = 1.0,
			hitstunImmuneDuration = 1.0,
			hitstunImmune = true, -- Big/Heavy Stone Golem: resists normal hitstun & knockback, but recoils on Basic Parry & staggers on Heavy Parry / Poise Break!
			isCaveEnemy = true,
			bestiary = {
				location = "Bandit Mine",
				goldText = "44–64 Gold",
				baseDamage = 21,
				description = "Faceless ore-crusted stone colossus disguised in mine floors and ceilings. Unstoppable — Parrying negates damage, never halts its swings.",
				drops = {
					{ name = "Stone (3–5x)", chancePct = 100.0 },
					{ name = "Copper Ore (2–3x)", chancePct = 100.0 },
					{ name = "Iron Ore (1–3x)", chancePct = 100.0 },
				},
			},
			attacks = {
				{
					id = "GolemRightSwipe",
					range = 10.4,
					reach = 10.2,
					halfAngleDeg = 92,
					heightTol = 7.0,
					windup = 0.50, -- clear weighty Right Arm pullback for Parry [F] / Roll [Q]
					hitTime = 0.66,
					duration = 1.14,
					damage = 21,
					knockback = 24,
					lungeSpeed = 13,
					cooldown = 0,
					heavy = false, -- Basic Swipe: Parry -> brief recoil + Poise drain!
				},
				{
					id = "GolemLeftSwipe",
					range = 10.4,
					reach = 10.2,
					halfAngleDeg = 92,
					heightTol = 7.0,
					windup = 0.50, -- clear weighty Left Arm pullback for Parry [F] / Roll [Q]
					hitTime = 0.66,
					duration = 1.14,
					damage = 21,
					knockback = 24,
					lungeSpeed = 13,
					cooldown = 0,
					heavy = false, -- Basic Swipe: Parry -> brief recoil + Poise drain!
				},
				{
					id = "GolemOverheadSmash",
					range = 11.4,
					reach = 11.0, -- 360-deg crushing twin-arm boulder slam shockwave!
					halfAngleDeg = 180,
					heightTol = 7.5,
					windup = 0.72, -- unmistakable Unparryable Red Eye Flare + Red Highlight + twin-arm overhead lift
					hitTime = 0.88,
					duration = 1.54,
					damage = 32,
					knockback = 32,
					lungeSpeed = 10,
					cooldown = 3.2,
					heavy = true,
					unparryable = true,
				},
			},
			patterns = {
				{ id = "RightSwipeSingle", steps = { "GolemRightSwipe" }, maxRange = 10.4, weight = 24, usesHeavy = false },
				{ id = "LeftSwipeSingle", steps = { "GolemLeftSwipe" }, maxRange = 10.4, weight = 24, usesHeavy = false },
				{ id = "RightLeftCombo", steps = { "GolemRightSwipe", "GolemLeftSwipe" }, maxRange = 10.4, weight = 30, usesHeavy = false },
				{ id = "LeftRightCombo", steps = { "GolemLeftSwipe", "GolemRightSwipe" }, maxRange = 10.4, weight = 18, usesHeavy = false },
				{ id = "OverheadCrusher", steps = { "GolemOverheadSmash" }, maxRange = 11.4, weight = 26, usesHeavy = true },
				{ id = "RightLeftOverhead", steps = { "GolemRightSwipe", "GolemLeftSwipe", "GolemOverheadSmash" }, maxRange = 10.4, weight = 16, usesHeavy = true },
			},
		} :: EnemyDef,
		BanditKing = {
			id = "BanditKing",
			displayName = "The Bandit King",
			sizeClass = "Medium",
			maxHealth = 520,
			walkSpeed = 16.5,
			defense = 6,
			aggroRange = 64,
			leashRange = 64,
			attackSpeedMult = 1.0,
			staggerDuration = 2.8,
			poiseMax = 180,
			basicParryPoiseDamage = 36,
			parryRecoilDuration = 1.15,
			respawnSeconds = 45,
			heavyCooldown = 4.6,
			bestiary = {
				location = "Bandit King's Den",
				baseDamage = 25,
				goldText = "200 Gold",
				description = "Ruler of the deep mine bandits who bolted Havenbrook's stolen Iron Relic straight onto his right arm. Wields a heavy Old Greatsword and earth-iron barrages.",
				drops = {
					{ name = "Old Greatsword", chancePct = 100.0 },
					{ name = "Heavyweight (Boss Soul)", chancePct = 100.0 },
				},
			},
			attacks = {
				{
					id = "GreatswordCombo1",
					range = 14.5,
					reach = 12.6,
					halfAngleDeg = 94,
					heightTol = 7.5,
					windup = 0.42,
					hitTime = 0.54,
					duration = 0.92,
					damage = 19,
					knockback = 22,
					lungeSpeed = 24,
					cooldown = 0,
					heavy = false,
				},
			},
			patterns = {
				{ id = "BossSlash", steps = { "GreatswordCombo1" }, maxRange = 14.5, weight = 100, usesHeavy = false },
			},
		} :: EnemyDef,
	},
}

-- Startup consistency assertions
for id, def in EnemyConfig.Defs do
	assert(def.sizeClass == "Small" or def.sizeClass == "Medium" or def.sizeClass == "Big", "Invalid sizeClass for enemy " .. id)
	assert(def.maxHealth > 0 and def.walkSpeed > 0 and def.attackSpeedMult > 0, "Invalid stats for enemy " .. id)
	assert(def.defense >= 0 and def.staggerDuration > 0, "Invalid def/stagger for enemy " .. id)
	assert(def.poiseMax > 0 and def.basicParryPoiseDamage > 0 and def.parryRecoilDuration > 0, "Invalid poise/recoil for enemy " .. id)
	assert(def.bestiary ~= nil and #def.bestiary.drops > 0, "Missing bestiary metadata for enemy " .. id)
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
