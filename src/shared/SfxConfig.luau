--!strict
-- Centralized Licensed Combat & UI SFX Definitions (pilgrammed-animation-vfx-sfx / fwjelaa-sfx).
--
-- CARA GANTI AUDIO SFX:
--   Semua ID audio ada di tabel `SfxConfig.Defs` di bawah — cukup ubah daftar `ids` pada kategori yang diinginkan.
--   Seluruh audio bawaan berasal dari katalog resmi Roblox Creator Store (ProSoundEffects & APMOfficial, 100% gratis & berlisensi)
--   dan sudah terverifikasi load 100% di Roblox Studio.

export type RolloffPreset = "footstep" | "melee" | "ability" | "explosion"
export type AudioBusName = "SFX" | "UI"

export type LayerSpec = {
	ids: { string },
	volume: number,
	pitchMin: number?,
	pitchMax: number?,
	volumeJitter: number?,
	delay: number?,
	timePosition: number?,
	source: string,
}

export type SfxDef = {
	bus: AudioBusName,
	rolloff: RolloffPreset?,
	cooldown: number,
	maxInstances: number,
	choke: boolean?,
	priority: number, -- 1 (lowest) .. 5 (never stolen: parry, crit, player hurt, quest)
	layers: { LayerSpec },
}

local SfxConfig = {}

SfxConfig.DefaultSfxVolume = 0.85
SfxConfig.DefaultUiVolume = 0.80
SfxConfig.VoicePoolSizePC = 24
SfxConfig.VoicePoolSizeTouch = 16
SfxConfig.OnlookerVolumeScale = 0.68
SfxConfig.PredictedHitEchoWindow = 0.35

SfxConfig.Rolloffs = table.freeze({
	footstep = { min = 5, max = 50 },
	melee = { min = 8, max = 95 },
	ability = { min = 12, max = 165 },
	explosion = { min = 24, max = 260 },
})

SfxConfig.Defs = {
	-- ================================================================ COMBAT SFX
	SwordSwing = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.055,
		maxInstances = 3,
		choke = true,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://105208035281093" }, -- User Custom Slash / M1 Sword SFX (0.30s)
				volume = 0.68,
				pitchMin = 0.96,
				pitchMax = 1.04,
				volumeJitter = 0.04,
				source = "User Custom - Sword M1 Slash SFX (105208035281093)",
			},
		},
	},

	HeavyCharge = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.12,
		maxInstances = 2,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://93659563963083" }, -- User Custom Heavy Attack SFX (0.53s)
				volume = 0.72,
				pitchMin = 0.98,
				pitchMax = 1.03,
				source = "User Custom - Heavy Attack SFX (93659563963083)",
			},
		},
	},

	UnparryableTelegraph = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.12,
		maxInstances = 3,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://115950712237348" }, -- User Custom Unparryable Red Eye Flare SFX (0.83s)
				volume = 0.84,
				pitchMin = 0.99,
				pitchMax = 1.01,
				source = "User Custom - Unparryable Red Eye Flare Telegraph SFX (115950712237348)",
			},
		},
	},

	AmbushAlert = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.15,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://80709596198024" }, -- User Custom Ambush Exclamation (!) Alert SFX (0.71s)
				volume = 0.80,
				pitchMin = 0.99,
				pitchMax = 1.01,
				source = "User Custom - Ambush Alert Exclamation SFX (80709596198024)",
			},
		},
	},

	BossCeilingCrash = {
		bus = "SFX",
		rolloff = "explosion",
		cooldown = 0.20,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9125672562" }, -- Massive low sledge/boulder crater impact
				volume = 0.86,
				pitchMin = 0.54,
				pitchMax = 0.60,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact Sledge Hammer 9 (Low Boom)",
			},
			{
				ids = { "rbxassetid://9114590269" }, -- Cavern ceiling shatter crack
				volume = 0.68,
				pitchMin = 0.64,
				pitchMax = 0.72,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Break 1 (Low Shatter)",
			},
		},
	},

	BossGateSeal = {
		bus = "SFX",
		rolloff = "explosion",
		cooldown = 0.20,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9125672562" }, -- Heavy iron/stone barrier slam
				volume = 0.78,
				pitchMin = 0.68,
				pitchMax = 0.76,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact Sledge Hammer 9",
			},
			{
				ids = { "rbxassetid://9116669793" }, -- Metallic bolted iron ring
				volume = 0.62,
				pitchMin = 0.72,
				pitchMax = 0.80,
				delay = 0.04,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact 2",
			},
		},
	},

	HeavySpin = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.10,
		maxInstances = 2,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9126014013" }, -- Clean sharp blade cleave (no airy wind-suction tail)
				volume = 0.42,
				pitchMin = 0.86,
				pitchMax = 0.92,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Swish Med High End Sharp Swords 18",
			},
		},
	},

	MagicCast = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.07,
		maxInstances = 3,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://9114156306", "rbxassetid://9119122925" },
				volume = 0.34,
				pitchMin = 1.18,
				pitchMax = 1.32,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Doppler Whoosh / Shrapnel Whiz",
			},
			{
				ids = { "rbxassetid://9114619050" },
				volume = 0.22,
				pitchMin = 1.25,
				pitchMax = 1.38,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Tinks 2",
			},
		},
	},

	HitNormal = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.04,
		maxInstances = 4,
		priority = 4,
		layers = {
			{
				ids = {
					"rbxassetid://9113565389", -- Boxing Hits 4 (0.7s)
					"rbxassetid://9113565281", -- Boxing Hits 1 (0.8s)
					"rbxassetid://9113565849", -- Boxing Hits 13 (0.9s)
					"rbxassetid://9113565773", -- Boxing Hits 11 (1.0s)
				},
				volume = 0.52,
				pitchMin = 0.94,
				pitchMax = 1.08,
				volumeJitter = 0.07,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits (1/4/11/13)",
			},
		},
	},

	FilthBite = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.07,
		maxInstances = 3,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9114590269" }, -- Sharp high-pitched jaw/fang snap
				volume = 0.48,
				pitchMin = 1.56,
				pitchMax = 1.72,
				volumeJitter = 0.05,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Break 1 (High Jaw Snap)",
			},
			{
				ids = { "rbxassetid://9113565389", "rbxassetid://9113565281" }, -- Short visceral bite crunch
				volume = 0.44,
				pitchMin = 1.30,
				pitchMax = 1.44,
				delay = 0.02,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits (Short Crunch)",
			},
		},
	},

	HitCrit = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.05,
		maxInstances = 3,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9113572566" }, -- Heavy punch body
				volume = 0.58,
				pitchMin = 0.96,
				pitchMax = 1.02,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits 4 Hard",
			},
			{
				ids = { "rbxassetid://9118602142" }, -- Fixed-pitch bright tonal Crit sting
				volume = 0.44,
				pitchMin = 1.52,
				pitchMax = 1.52,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Rock Hit Metal 4 (Crit Sting)",
			},
		},
	},

	PlayerHurt = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.08,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9113572566", "rbxassetid://9113565389" },
				volume = 0.56,
				pitchMin = 0.80,
				pitchMax = 0.88,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits (Low Hurt)",
			},
		},
	},

	BlockRaise = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.09,
		maxInstances = 2,
		priority = 2,
		layers = {
			{
				ids = { "rbxassetid://9119742466" },
				volume = 0.24,
				pitchMin = 1.15,
				pitchMax = 1.24,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Sword Draw Clang 1",
			},
		},
	},

	BlockClank = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.045,
		maxInstances = 3,
		priority = 4,
		layers = {
			{
				ids = {
					"rbxassetid://9116669793", -- Metal Impact 2
					"rbxassetid://9116670099", -- Metal Impact 7
					"rbxassetid://9116668848", -- Metal Impact 1
				},
				volume = 0.54,
				pitchMin = 0.96,
				pitchMax = 1.08,
				volumeJitter = 0.06,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact (1/2/7)",
			},
		},
	},

	GuardBreak = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.12,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9114590269" }, -- Crisp guard shatter
				volume = 0.58,
				pitchMin = 0.95,
				pitchMax = 1.02,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Break 1",
			},
			{
				ids = { "rbxassetid://9125672562" }, -- Heavy metallic crunch
				volume = 0.50,
				pitchMin = 0.84,
				pitchMax = 0.90,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact Sledge Hammer 9",
			},
		},
	},

	ParryClang = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.07,
		maxInstances = 3,
		priority = 5,
		layers = {
			{
				-- Punchy metallic sword-on-sword transient clash
				ids = {
					"rbxassetid://9116689868", -- Metal Hits Metal High Pitch Ring 1
					"rbxassetid://9116689192", -- Metal Hits Metal High Pitch Ring 9
				},
				volume = 0.70,
				pitchMin = 1.12,
				pitchMax = 1.18,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impacts High Pitch Ring (1/9)",
			},
			{
				-- Iconic singing steel ring-off sweetener (fixed bright resonant pitch!)
				ids = { "rbxassetid://9125672731" },
				volume = 0.54,
				pitchMin = 1.28,
				pitchMax = 1.28,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact I-Beam Ring Off 14",
			},
		},
	},

	DashWhoosh = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.08,
		maxInstances = 3,
		choke = true,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://138601385667428" }, -- User Custom Roll / Dash SFX (1.02s)
				volume = 0.68,
				pitchMin = 0.97,
				pitchMax = 1.04,
				volumeJitter = 0.04,
				source = "User Custom - Roll SFX (138601385667428)",
			},
		},
	},

	DiveWhoosh = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.08,
		maxInstances = 3,
		choke = true,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://133802385082553" },
				volume = 0.78,
				pitchMin = 0.98,
				pitchMax = 1.04,
				volumeJitter = 0.03,
				source = "User Custom - Dive SFX (133802385082553)",
			},
		},
	},

	DoubleJump = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.08,
		maxInstances = 3,
		choke = true,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://120666632097409" },
				volume = 0.78,
				pitchMin = 0.98,
				pitchMax = 1.04,
				volumeJitter = 0.03,
				source = "User Custom - Double Jump SFX (120666632097409)",
			},
		},
	},

	LivingRockCrack = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.14,
		maxInstances = 3,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9114593452" }, -- Cracking stone fissure warning
				volume = 0.50,
				pitchMin = 0.62,
				pitchMax = 0.72,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Breaks 20 (Low Stone Crack)",
			},
			{
				ids = { "rbxassetid://9120914426" }, -- Deep rocky rumble groan
				volume = 0.46,
				pitchMin = 0.56,
				pitchMax = 0.66,
				delay = 0.08,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Boulder Groan)",
			},
		},
	},

	LivingRockSlam = {
		bus = "SFX",
		rolloff = "explosion",
		cooldown = 0.14,
		maxInstances = 3,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9125672562" }, -- Heavy stone colossus crash
				volume = 0.68,
				pitchMin = 0.62,
				pitchMax = 0.72,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact Sledge Hammer 9 (Boulder Crash)",
			},
			{
				ids = { "rbxassetid://9113572566" }, -- Deep sub-bass ground shockwave thump
				volume = 0.60,
				pitchMin = 0.58,
				pitchMax = 0.68,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits 4 Hard (Earth Thud)",
			},
		},
	},

	LivingRockStep = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.25,
		maxInstances = 3,
		priority = 2,
		layers = {
			{
				ids = { "rbxassetid://9120914426" },
				volume = 0.32,
				pitchMin = 0.54,
				pitchMax = 0.64,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Golem Stomp)",
			},
		},
	},

	OreMineHit = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.06,
		maxInstances = 4,
		priority = 4,
		layers = {
			{
				ids = {
					"rbxassetid://9118602142", -- Crisp pickaxe-on-rock metallic clink
					"rbxassetid://9116669793", -- Metal impact ring
				},
				volume = 0.56,
				pitchMin = 1.04,
				pitchMax = 1.20,
				volumeJitter = 0.05,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Rock Hit Metal 4 / Metal Impact 2",
			},
			{
				ids = { "rbxassetid://9120914426" }, -- Solid stone chip thud
				volume = 0.30,
				pitchMin = 1.18,
				pitchMax = 1.32,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Stone Chip)",
			},
		},
	},

	OreMineBreak = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.10,
		maxInstances = 3,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9114593452" }, -- Crisp rock/ore shatter crack
				volume = 0.54,
				pitchMin = 0.78,
				pitchMax = 0.90,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Breaks 20 (Ore Shatter)",
			},
			{
				ids = { "rbxassetid://9125672562" }, -- Heavy boulder crumble thump
				volume = 0.48,
				pitchMin = 0.82,
				pitchMax = 0.94,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impact Sledge Hammer 9 (Rock Crumble)",
			},
		},
	},

	MossPopOut = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.12,
		maxInstances = 3,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9120914426" }, -- Earthy soil pop thud
				volume = 0.46,
				pitchMin = 1.18,
				pitchMax = 1.32,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Soil Pop)",
			},
			{
				ids = { "rbxassetid://9118835637" }, -- Crisp leafy/grass rustle burst
				volume = 0.40,
				pitchMin = 1.15,
				pitchMax = 1.28,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Scrapbook Open 5 (Leaf Rustle)",
			},
		},
	},

	MossBurrow = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.14,
		maxInstances = 3,
		priority = 2,
		layers = {
			{
				ids = { "rbxassetid://9118835414" }, -- Soil digging rustle
				volume = 0.34,
				pitchMin = 0.78,
				pitchMax = 0.88,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Scrapbook Open 2 (Soil Dig)",
			},
			{
				ids = { "rbxassetid://9120914426" }, -- Soft earthy settle
				volume = 0.28,
				pitchMin = 0.72,
				pitchMax = 0.82,
				delay = 0.10,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Burrow Settle)",
			},
		},
	},

	MossSpinRoll = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.14,
		maxInstances = 3,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9113572566" }, -- Heavy boulder launch thump
				volume = 0.50,
				pitchMin = 0.78,
				pitchMax = 0.88,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits 4 Hard (Roll Launch)",
			},
			{
				ids = { "rbxassetid://9120914426" }, -- Rocky rumble impact
				volume = 0.42,
				pitchMin = 0.90,
				pitchMax = 1.04,
				delay = 0.08,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Boulder Rumble)",
			},
		},
	},

	SlimeSlam = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.12,
		maxInstances = 2,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9113572566" },
				volume = 0.58,
				pitchMin = 0.68,
				pitchMax = 0.78,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Boxing Hits 4 Hard (Low Slam)",
			},
			{
				ids = { "rbxassetid://9120914426" },
				volume = 0.42,
				pitchMin = 0.74,
				pitchMax = 0.84,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19 (Ground Thud)",
			},
		},
	},

	EnemyStagger = {
		bus = "SFX",
		rolloff = "ability",
		cooldown = 0.12,
		maxInstances = 2,
		priority = 4,
		layers = {
			{
				ids = { "rbxassetid://9114593452" }, -- Poise crack shatter
				volume = 0.48,
				pitchMin = 1.04,
				pitchMax = 1.12,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Breaks 20",
			},
			{
				ids = { "rbxassetid://9116688837" }, -- Dull armor poise break clunk
				volume = 0.42,
				pitchMin = 0.78,
				pitchMax = 0.86,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Metal Impacts 6",
			},
		},
	},

	EnemyDeath = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.09,
		maxInstances = 3,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://9120914426" }, -- Heavy collapse thud
				volume = 0.44,
				pitchMin = 0.74,
				pitchMax = 0.86,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Wood Impacts 19",
			},
			{
				ids = { "rbxassetid://9114592252" }, -- Subtle defeat scatter
				volume = 0.22,
				pitchMin = 0.82,
				pitchMax = 0.92,
				delay = 0.04,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Breaks 4",
			},
		},
	},

	DeathPoof = {
		bus = "SFX",
		rolloff = "melee",
		cooldown = 0.06,
		maxInstances = 4,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://9118835637", "rbxassetid://9118835414" }, -- Light airy smoke poof puff
				volume = 0.36,
				pitchMin = 1.06,
				pitchMax = 1.22,
				volumeJitter = 0.04,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Scrapbook Open (Soft Smoke Puff)",
			},
			{
				ids = { "rbxassetid://9114156306" }, -- Gentle brief whoosh tail
				volume = 0.20,
				pitchMin = 1.32,
				pitchMax = 1.48,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Doppler Whoosh (Light Poof Tail)",
			},
		},
	},

	-- ================================================================ UI SFX FAMILY
	UIHover = {
		bus = "UI",
		cooldown = 0.055,
		maxInstances = 2,
		choke = true,
		priority = 1,
		layers = {
			{
				ids = { "rbxassetid://9113885752" }, -- Crisp 0.2s soft tick
				volume = 0.18,
				pitchMin = 1.18,
				pitchMax = 1.28,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Computer Track Ball 56",
			},
		},
	},

	UIClick = {
		bus = "UI",
		cooldown = 0.04,
		maxInstances = 3,
		priority = 2,
		layers = {
			{
				ids = {
					"rbxassetid://9114125979", -- Crisp tactile domino/tile click
					"rbxassetid://9114560356", -- Soft wood tap
				},
				volume = 0.28,
				pitchMin = 1.22,
				pitchMax = 1.34,
				volumeJitter = 0.04,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Dominoes Smack 7 / Gavel Wood Tap 2",
			},
		},
	},

	MenuOpen = {
		bus = "UI",
		cooldown = 0.10,
		maxInstances = 2,
		choke = true,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://9118835637" }, -- Leather journal / bag opening
				volume = 0.34,
				pitchMin = 1.02,
				pitchMax = 1.08,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Scrapbook Open And Turn Pages 5",
			},
		},
	},

	MenuClose = {
		bus = "UI",
		cooldown = 0.10,
		maxInstances = 2,
		choke = true,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://9118835414" }, -- Journal / bag closing (slightly deeper pitch)
				volume = 0.30,
				pitchMin = 0.88,
				pitchMax = 0.94,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Scrapbook Open And Turn Pages 2",
			},
		},
	},

	WeaponEquip = {
		bus = "UI",
		cooldown = 0.08,
		maxInstances = 2,
		choke = true,
		priority = 3,
		layers = {
			{
				ids = { "rbxassetid://9119742466" }, -- Sword unsheathe clang
				volume = 0.38,
				pitchMin = 0.98,
				pitchMax = 1.06,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Sword Draw Clang Unsheathing 1",
			},
		},
	},

	WeaponUnequip = {
		bus = "UI",
		cooldown = 0.08,
		maxInstances = 2,
		choke = true,
		priority = 2,
		layers = {
			{
				ids = { "rbxassetid://9119748925" }, -- Sword slide into scabbard
				volume = 0.28,
				pitchMin = 1.04,
				pitchMax = 1.12,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Sword Slide Into Scabbard 2",
			},
		},
	},

	QuestStarted = {
		bus = "UI",
		cooldown = 0.20,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9114619050" }, -- Clean tonal chime (fixed pitch)
				volume = 0.40,
				pitchMin = 1.05,
				pitchMax = 1.05,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Tinks 2",
			},
			{
				ids = { "rbxassetid://9118835637" }, -- Subtle parchment scroll unfurl
				volume = 0.24,
				pitchMin = 1.06,
				pitchMax = 1.06,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Scrapbook Open 5",
			},
		},
	},

	QuestUpdated = {
		bus = "UI",
		cooldown = 0.18,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9114619050" }, -- Bright higher step-up chime
				volume = 0.36,
				pitchMin = 1.24,
				pitchMax = 1.24,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Tinks 2",
			},
		},
	},

	QuestCompleted = {
		bus = "UI",
		cooldown = 0.25,
		maxInstances = 2,
		priority = 5,
		layers = {
			{
				ids = { "rbxassetid://9114619050" }, -- Simple bright ascending two-note RPG bell chime (note 1)
				volume = 0.36,
				pitchMin = 1.18,
				pitchMax = 1.18,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Tinks 2",
			},
			{
				ids = { "rbxassetid://9114619050" }, -- Ascending crisp chime finish (note 2)
				volume = 0.42,
				pitchMin = 1.50,
				pitchMax = 1.50,
				delay = 0.11,
				source = "Creator Store, Roblox-licensed, ProSoundEffects - Glass Tinks 2",
			},
		},
	},
} :: { [string]: SfxDef }

-- Load-time self-check: enforce non-empty licensed IDs and source attribution on every layer
do
	for defName, def in SfxConfig.Defs do
		assert(#def.layers > 0, "SfxConfig def has no layers: " .. defName)
		for idx, layer in def.layers do
			assert(#layer.ids > 0, "SfxConfig layer has no ids: " .. defName .. "#" .. tostring(idx))
			assert(layer.source ~= "", "Missing license source in SfxConfig: " .. defName)
			for _, id in layer.ids do
				assert(string.sub(id, 1, 13) == "rbxassetid://", "Invalid soundId in SfxConfig: " .. defName)
			end
		end
	end
end

return SfxConfig
