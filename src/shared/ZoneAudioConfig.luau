--!strict
-- Centralized Zone Music & Ambience Configuration (pilgrammed-animation-vfx-sfx / pilgrammed-world).
--
-- CARA GANTI LAGU / AMBIENCE:
--   Cukup ganti nilai `soundId = "rbxassetid://..."` pada zona yang diinginkan di tabel `ZoneAudioConfig.Zones` di bawah!
--   Semua ID bawaan di sini berasal dari Roblox Creator Store resmi (APMOfficial & ProSoundEffects, 100% gratis & berlisensi).
--
-- Struktur:
--   - `music`    : layer musik latar (BGM) yang terhubung ke bus `Music` di Settings.
--   - `ambience` : layer suara lingkungan (angin/gua/alam) yang terhubung ke bus `Ambience` di Settings.
--   - Jika dua zona bersebelahan memakai `soundId` yang sama (mis. cold_trail -> the_mountain),
--     audio TIDAK akan restart dari awal — hanya volume & speed-nya saja yang di-tween mulus!

export type TrackSpec = {
	soundId: string,
	volume: number,
	playbackSpeed: number?,
	credit: string?,
}

export type ZoneAudioSpec = {
	music: TrackSpec,
	ambience: TrackSpec,
}

local ZoneAudioConfig = {}

-- Crossfade & default volume settings
ZoneAudioConfig.CrossfadeSeconds = 1.75 -- Mulus 1.5 - 2.0 detik saat pindah zona
ZoneAudioConfig.InitialFadeInSeconds = 1.60 -- Fade-in pelan saat pertama masuk game
ZoneAudioConfig.DefaultMusicVolume = 0.70 -- Default slider Settings: 70%
ZoneAudioConfig.DefaultAmbienceVolume = 0.75 -- Default slider Settings: 75%

-- Shared licensed Roblox Creator Store track presets (ganti di sini atau langsung di per-zona di bawah)
local TRACKS = {
	-- Music (APMOfficial — Roblox-licensed free Creator Store library)
	CaveMusic = "rbxassetid://9038403681", -- "Mysterious Cave - Remastered" (APMOfficial, 54.5s)
	MountainMusic = "rbxassetid://9043586313", -- "The Missing (b)" (APMOfficial, 184.6s, slow epic orchestral strings & solo cello)
	VillageMusic = "rbxassetid://9039609965", -- "The Old Patchwork Quilt (60)" (APMOfficial, 60.4s, warm peaceful harp & acoustic guitar)
	PrairieMusic = "rbxassetid://9048460919", -- "Wildflower Meadows" (APMOfficial, 190.6s, light breezy fantasy adventure)
	ForestMusic = "rbxassetid://1840524498", -- "As Through A Mist" (APMOfficial, 112.6s, misty woodland mood)
	BayMusic = "rbxassetid://1842008726", -- "Into the Blue Sky (b 60)" (APMOfficial, 61.4s, airy coastal adventure)
	DojoMusic = "rbxassetid://1837116223", -- "Guzheng" (APMOfficial, 88.2s, serene plucked East Asian strings)
	DesertMusic = "rbxassetid://1840356918", -- "Ethnic Journeys #8" (APMOfficial, 85.3s, wandering desert flute)

	-- Ambience (ProSoundEffects / User Custom)
	CaveDripsAmbience = "rbxassetid://95772411739290", -- User Custom Cave Ambience (135.9s)
	ColdWindAmbience = "rbxassetid://9114057128", -- "Whistley Wind Gusts 2 (SFX)" (ProSoundEffects, 92.0s, cold howling mountain/desert wind)
	VillageCalmAmbience = "rbxassetid://9112777807", -- "Farmland Presence 1 (SFX)" (ProSoundEffects, 36.0s, gentle breeze & calm village air)
	PrairieNatureAmbience = "rbxassetid://9112832297", -- "Mountain Birds 2 (SFX)" (ProSoundEffects, 40.2s, open meadow wind & distant birds)
	ForestNatureAmbience = "rbxassetid://9112806209", -- "Jungle Dawn 2 (SFX)" (ProSoundEffects, 46.0s, rustling leaves, wind & forest birds)
	BayOceanAmbience = "rbxassetid://9112828759", -- "Marina Ambience 1 (SFX)" (ProSoundEffects, 46.0s, calm ocean water lap & sea breeze)
	QuietAirAmbience = "rbxassetid://9112761578", -- "Convict Lake 2 (SFX)" (ProSoundEffects, 44.8s, crisp quiet highland air)
}

-- ================================================================
-- TABEL AUDIO PER ZONA (Key cocok dengan `WorldZones.Zones[i].id`)
-- ================================================================
ZoneAudioConfig.Zones = {
	-- 1. Dead Man's Grotto (Gua Awal — murni Cave Ambience pilihan user tanpa musik lama yang menimpa)
	starter_cave = {
		music = {
			soundId = "",
			volume = 0,
			playbackSpeed = 1.0,
			credit = "Silent — Dead Man's Grotto uses pure Cave Ambience",
		},
		ambience = {
			soundId = TRACKS.CaveDripsAmbience,
			volume = 0.72,
			playbackSpeed = 1.0,
			credit = "User Custom - Cave Ambience (95772411739290)",
		},
	},

	-- 2. Cold Trail / The Mountain / Mountain Outpost (Pegunungan Salju)
	cold_trail = {
		music = {
			soundId = TRACKS.MountainMusic,
			volume = 0.30,
			playbackSpeed = 0.97,
			credit = "APMOfficial - The Missing (b)",
		},
		ambience = {
			soundId = TRACKS.ColdWindAmbience,
			volume = 0.32,
			playbackSpeed = 0.92,
			credit = "ProSoundEffects - Whistley Wind Gusts 2",
		},
	},
	the_mountain = {
		music = {
			soundId = TRACKS.MountainMusic,
			volume = 0.36,
			playbackSpeed = 0.96,
			credit = "APMOfficial - The Missing (b)",
		},
		ambience = {
			soundId = TRACKS.ColdWindAmbience,
			volume = 0.46,
			playbackSpeed = 0.88,
			credit = "ProSoundEffects - Whistley Wind Gusts 2",
		},
	},
	mountain_outpost = {
		music = {
			soundId = TRACKS.MountainMusic,
			volume = 0.28,
			playbackSpeed = 0.98,
			credit = "APMOfficial - The Missing (b)",
		},
		ambience = {
			soundId = TRACKS.ColdWindAmbience,
			volume = 0.24,
			playbackSpeed = 0.90,
			credit = "ProSoundEffects - Whistley Wind Gusts 2",
		},
	},

	-- 3. Havenbrook Village (Desa Awal Hangat & Damai)
	havenbrook_village = {
		music = {
			soundId = TRACKS.VillageMusic,
			volume = 0.32,
			playbackSpeed = 1.0,
			credit = "APMOfficial - The Old Patchwork Quilt (60)",
		},
		ambience = {
			soundId = TRACKS.VillageCalmAmbience,
			volume = 0.24,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Farmland Presence 1",
		},
	},

	-- 4. The Prairie & Outdoor Plains (Padang Rumput & Foothills)
	bandit_meadows = {
		music = {
			soundId = TRACKS.PrairieMusic,
			volume = 0.32,
			playbackSpeed = 1.0,
			credit = "APMOfficial - Wildflower Meadows",
		},
		ambience = {
			soundId = TRACKS.PrairieNatureAmbience,
			volume = 0.28,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Mountain Birds 2",
		},
	},
	sunlit_approach = {
		music = {
			soundId = TRACKS.PrairieMusic,
			volume = 0.28,
			playbackSpeed = 1.0,
			credit = "APMOfficial - Wildflower Meadows",
		},
		ambience = {
			soundId = TRACKS.PrairieNatureAmbience,
			volume = 0.26,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Mountain Birds 2",
		},
	},
	havenbrook_coast = {
		music = {
			soundId = TRACKS.PrairieMusic,
			volume = 0.30,
			playbackSpeed = 1.0,
			credit = "APMOfficial - Wildflower Meadows",
		},
		ambience = {
			soundId = TRACKS.PrairieNatureAmbience,
			volume = 0.28,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Mountain Birds 2",
		},
	},

	-- 5. Zona Eksplorasi Lainnya (Forest, Big Bay, Dojo, Bjorn Cave, Desert)
	the_forest = {
		music = {
			soundId = TRACKS.ForestMusic,
			volume = 0.32,
			playbackSpeed = 1.0,
			credit = "APMOfficial - As Through A Mist",
		},
		ambience = {
			soundId = TRACKS.ForestNatureAmbience,
			volume = 0.30,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Jungle Dawn 2",
		},
	},
	big_bay = {
		music = {
			soundId = TRACKS.BayMusic,
			volume = 0.32,
			playbackSpeed = 1.0,
			credit = "APMOfficial - Into the Blue Sky (b 60)",
		},
		ambience = {
			soundId = TRACKS.BayOceanAmbience,
			volume = 0.36,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Marina Ambience 1",
		},
	},
	dojo_approach = {
		music = {
			soundId = TRACKS.DojoMusic,
			volume = 0.34,
			playbackSpeed = 1.0,
			credit = "APMOfficial - Guzheng",
		},
		ambience = {
			soundId = TRACKS.QuietAirAmbience,
			volume = 0.20,
			playbackSpeed = 1.0,
			credit = "ProSoundEffects - Convict Lake 2",
		},
	},
	bandit_mine = {
		music = {
			soundId = TRACKS.CaveMusic,
			volume = 0.24,
			playbackSpeed = 0.96,
			credit = "APMOfficial - Mysterious Cave (Remastered)",
		},
		ambience = {
			soundId = TRACKS.CaveDripsAmbience,
			volume = 0.56,
			playbackSpeed = 0.96,
			credit = "User Custom - Cave Ambience (95772411739290)",
		},
	},
	bandit_mine_depths = {
		music = {
			soundId = TRACKS.CaveMusic,
			volume = 0.28,
			playbackSpeed = 0.93,
			credit = "APMOfficial - Mysterious Cave (Remastered)",
		},
		ambience = {
			soundId = TRACKS.CaveDripsAmbience,
			volume = 0.52,
			playbackSpeed = 0.93,
			credit = "User Custom - Cave Ambience (95772411739290)",
		},
	},
	bandit_kings_den = {
		music = {
			soundId = TRACKS.CaveMusic,
			volume = 0.34,
			playbackSpeed = 0.90,
			credit = "APMOfficial - Mysterious Cave (Remastered)",
		},
		ambience = {
			soundId = TRACKS.CaveDripsAmbience,
			volume = 0.44,
			playbackSpeed = 0.90,
			credit = "User Custom - Cave Ambience (95772411739290)",
		},
	},
	bjorn_cave = {
		music = {
			soundId = TRACKS.CaveMusic,
			volume = 0.30,
			playbackSpeed = 0.90,
			credit = "APMOfficial - Mysterious Cave (Remastered)",
		},
		ambience = {
			soundId = TRACKS.CaveDripsAmbience,
			volume = 0.34,
			playbackSpeed = 0.80,
			credit = "ProSoundEffects - Water Drip Single Drops",
		},
	},
	desert_approach = {
		music = {
			soundId = TRACKS.DesertMusic,
			volume = 0.32,
			playbackSpeed = 0.94,
			credit = "APMOfficial - Ethnic Journeys #8",
		},
		ambience = {
			soundId = TRACKS.ColdWindAmbience,
			volume = 0.34,
			playbackSpeed = 1.06,
			credit = "ProSoundEffects - Whistley Wind Gusts 2",
		},
	},
} :: { [string]: ZoneAudioSpec }

ZoneAudioConfig.Default = ZoneAudioConfig.Zones.bandit_meadows

-- Boss Battle Music Tracks (override zone music cleanly during active Boss fights!)
ZoneAudioConfig.BossTracks = {
	bandit_king = {
		soundId = "rbxassetid://1846458016", -- "No More" (APMOfficial, 160.4s — intense dramatic boss battle theme!)
		volume = 0.44,
		playbackSpeed = 1.0,
		credit = "APMOfficial - No More (Bandit King Boss Battle)",
	},
} :: { [string]: TrackSpec }

function ZoneAudioConfig.GetForZone(zoneId: string): ZoneAudioSpec
	return ZoneAudioConfig.Zones[zoneId] or ZoneAudioConfig.Default
end

-- Load-time self-check: ensure every zone entry has valid rbxassetid:// URLs (or "" for intentional silence) & safe volume bounds
do
	for zoneId, spec in ZoneAudioConfig.Zones do
		assert(spec.music.soundId == "" or string.sub(spec.music.soundId, 1, 13) == "rbxassetid://", "Invalid music soundId in " .. zoneId)
		assert(spec.ambience.soundId == "" or string.sub(spec.ambience.soundId, 1, 13) == "rbxassetid://", "Invalid ambience soundId in " .. zoneId)
		assert(spec.music.volume >= 0 and spec.music.volume <= 1, "Invalid music volume in " .. zoneId)
		assert(spec.ambience.volume >= 0 and spec.ambience.volume <= 1, "Invalid ambience volume in " .. zoneId)
	end
end

return ZoneAudioConfig
