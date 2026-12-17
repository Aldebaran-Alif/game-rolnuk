--!strict
-- Single source of truth for Pilgrammed-inspired Player Sword Combat:
-- Starter Wooden Sword, Hold/Tap M1 1-2-3 combo with brief post-combo cooldown,
-- Aerial Attack (Jump + M1), Double-Cyclone Heavy Spinning Attack (R, 720-deg multi-hit),
-- and timed Parry / Block (F) that staggers enemies.
-- NOTE: Mana is intentionally NOT consumed here (reserved for future Mage weapons).

export type ComboStepDef = {
	step: number,
	clipName: "Sword_Combo1" | "Sword_Combo2" | "Sword_Combo3",
	hitTime: number,
	duration: number,
	minGap: number,
	damage: number,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	knockback: number,
	lungeSpeed: number,
}

export type AerialDef = {
	clipName: "Sword_Aerial",
	hitTime: number,
	duration: number,
	cooldown: number,
	damage: number,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	knockback: number,
	airHopY: number,
	forwardBoost: number,
}

export type HeavySpinDef = {
	clipName: "Sword_HeavySpin",
	windup: number,
	hitTimes: { number },
	hitDamages: { number },
	duration: number,
	spinDuration: number,
	cooldown: number,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	tickKnockback: number,
	finalKnockback: number,
	lungeSpeed: number,
}

export type MagicBranchM1Def = {
	clipNames: { "Branch_Cast1" | "Branch_Cast2" },
	cooldown: number,
	manaCost: number,
	damage: number,
	speed: number,
	maxRange: number,
	hitRadius: number,
	knockback: number,
	castDelay: number,
}

export type MagicBranchHeavyDef = {
	clipName: "Branch_HeavyCast",
	cooldown: number,
	manaCost: number,
	speed: number,
	duration: number,
	maxRange: number,
	hitRadius: number,
	tickInterval: number,
	maxPushHits: number,
	pushDamage: number,
	pushKnockback: number,
	explosionDamage: number,
	explosionRadius: number,
	explosionKnockback: number,
	castDelay: number,
}

local CombatConfig = {
	-- Starter items in Hotbar Slots 1..3 (Old Sword, Health Potion, Old Pickaxe)
	StarterWeaponId = "OldSword",
	StarterWeaponName = "Old Sword",
	OldPickaxeId = "OldPickaxe",
	OldPickaxeName = "Old Pickaxe",
	MagicBranchId = "MagicBranch",
	MagicBranchName = "Magic Branch",
	HealthPotionId = "HealthPotion",
	HealthPotionName = "Health Potion",
	HealthPotionHeal = 45,
	HealthPotionCooldown = 4.0,
	HotbarSlotCount = 9,

	-- Mana regeneration (ONLY consumed by Mage weapons like Magic Branch; NEVER by movement/sword)
	DefaultMaxMana = 90,
	ManaRegenPerSecond = 12,
	ManaRegenDelay = 1.25,

	-- Controls (Pilgrammed standard)
	HeavyKey = Enum.KeyCode.R,
	BlockParryKey = Enum.KeyCode.F,
	IronArmKey = Enum.KeyCode.C,

	-- M1 1-2-3 Combo pacing & brief cooldown after 3rd hit (works for both tap and hold LMB)
	ComboWindow = 1.05,
	PostComboCooldown = 0.65,
	InputBufferWindow = 0.16,
	ServerPacingTolerance = 0.05,

	ComboSteps = {
		{
			step = 1,
			clipName = "Sword_Combo1",
			hitTime = 0.20,
			duration = 0.45,
			minGap = 0.36,
			damage = 12,
			reach = 8.4,
			halfAngleDeg = 68,
			heightTol = 5.5,
			knockback = 10,
			lungeSpeed = 10,
		},
		{
			step = 2,
			clipName = "Sword_Combo2",
			hitTime = 0.20,
			duration = 0.45,
			minGap = 0.36,
			damage = 13,
			reach = 8.6,
			halfAngleDeg = 70,
			heightTol = 5.5,
			knockback = 10,
			lungeSpeed = 12,
		},
		{
			step = 3,
			clipName = "Sword_Combo3",
			hitTime = 0.24,
			duration = 0.58,
			minGap = 0.38,
			damage = 18,
			reach = 9.2,
			halfAngleDeg = 74,
			heightTol = 5.5,
			knockback = 24,
			lungeSpeed = 16,
		},
	} :: { ComboStepDef },

	-- Aerial Attack (Jump + Basic Attack M1, 1 per jump, resets on landing)
	Aerial = {
		clipName = "Sword_Aerial",
		hitTime = 0.18,
		duration = 0.50,
		cooldown = 0.48,
		damage = 15,
		reach = 9.0,
		halfAngleDeg = 78,
		heightTol = 7.8, -- generous downward vertical tolerance while airborne
		knockback = 15,
		airHopY = 12,
		forwardBoost = 12,
	} :: AerialDef,

	-- Pilgrammed 720-deg Double-Cyclone Heavy Spinning Attack (Keybind: R, 3 rapid multi-hits)
	HeavySpin = {
		clipName = "Sword_HeavySpin",
		windup = 0.20,
		hitTimes = { 0.26, 0.44, 0.62 },
		hitDamages = { 9, 9, 12 }, -- 30 total multi-hit whirlwind damage
		duration = 0.96,
		spinDuration = 0.58,
		cooldown = 3.2,
		reach = 9.4,
		halfAngleDeg = 180, -- full 360-degree cyclone AoE
		heightTol = 5.5,
		tickKnockback = 6,
		finalKnockback = 24,
		lungeSpeed = 18,
	} :: HeavySpinDef,

	-- Magic Branch (Slot 2 Mage Weapon — consumes Mana!)
	MagicBranchM1 = {
		clipNames = { "Branch_Cast1", "Branch_Cast2" },
		cooldown = 0.44,
		manaCost = 8,
		damage = 14,
		speed = 82,
		maxRange = 52, -- vanishes cleanly when out of range
		hitRadius = 2.6,
		knockback = 10,
		castDelay = 0.12,
	} :: MagicBranchM1Def,

	MagicBranchHeavy = {
		clipName = "Branch_HeavyCast",
		cooldown = 4.2,
		manaCost = 24,
		speed = 22, -- slow moving glowing blue orb like Pilgrammed video
		duration = 2.1, -- detonates after ~2.1s or shortly after 3 push hits / wall hit
		maxRange = 46,
		hitRadius = 5.2,
		tickInterval = 0.28,
		maxPushHits = 3,
		pushDamage = 16,
		pushKnockback = 26, -- pushes hit enemies along the orb's travel direction
		explosionDamage = 24,
		explosionRadius = 12.5,
		explosionKnockback = 30,
		castDelay = 0.18,
	} :: MagicBranchHeavyDef,

	-- Parry & Block (Keybind: F)
	ParryWindow = 0.28,
	ParryGraceSeconds = 0.06,
	ParryCooldown = 0.65,
	ParryPostIFrames = 0.28,
	ParryStaggerDuration = 1.30,
	StaggerDamageMult = 1.25,
	BlockDamageMult = 0.25,
	GuardBreakDamageMult = 0.50,
	GuardBreakLockDuration = 0.85,
	BlockWalkSpeed = 10,
	SwingWalkSpeedMult = 0.70, -- ~11.2 studs/s at base 16 during M1/Heavy weapon swings
	StunWalkSpeed = 9,

	-- Player Brief Hitstun on unblocked enemy hits (with anti-stunlock poise grace)
	PlayerHitstunDuration = 0.22,
	PlayerHeavyHitstunDuration = 0.34,
	PlayerHitstunChainMax = 3,
	PlayerHitstunChainWindow = 2.0,
	PlayerHitstunImmuneDuration = 0.85,

	-- Remote rate limit
	RateLimitMax = 28,
	RateLimitWindow = 2.0,

	-- Replicated attribute names
	AttrEquippedWeapon = "EquippedWeapon",
	AttrBlocking = "Blocking",
	AttrParryUntil = "ParryUntil",
	AttrGuardBrokenUntil = "GuardBrokenUntil",
	AttrHitstunUntil = "HitstunUntil",
	AttrSwingSlowUntil = "SwingSlowUntil",
	AttrComboCooldownUntil = "ComboCooldownUntil",
	AttrHeavyCooldownUntil = "HeavyCooldownUntil",
	AttrBranchHeavyCooldownUntil = "BranchHeavyCooldownUntil",
	AttrIronArmCooldownUntil = "IronArmCooldownUntil",
	AttrCombatClip = "CombatActionClip",
	AttrCombatSeq = "CombatActionSeq",
}

assert(#CombatConfig.ComboSteps == 3, "Expected 3 combo steps")
for idx, st in CombatConfig.ComboSteps do
	assert(st.step == idx and st.damage > 0 and st.hitTime < st.duration, "Invalid combo step " .. tostring(idx))
end
assert(#CombatConfig.HeavySpin.hitTimes == #CombatConfig.HeavySpin.hitDamages and #CombatConfig.HeavySpin.hitTimes > 0, "Invalid HeavySpin ticks")
assert(CombatConfig.Aerial.hitTime < CombatConfig.Aerial.duration and CombatConfig.Aerial.damage > 0, "Invalid Aerial config")

return table.freeze(CombatConfig)
