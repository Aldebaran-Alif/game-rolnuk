--!strict
-- Pure data-driven Starter World Zones for the Vast Expanded Multi-Elevation Pilgrammed-Style Map:
--   - Dead Man's Grotto (6-Room Starter Cave carved inside the Western Mountain Cliff, Y = 20..29 -> exits onto Cold Trail Y = 29)
--   - Cold Trail (Snowy Alpine Cliff Pass fused to Dead Man's Grotto Y = 19..118, looking straight down at Havenbrook & The Prairie)
--   - Havenbrook Village (2-Tier Vermeil-Inspired Walled Safe Town: Lower Square Y = 4, Upper Inn Terrace Y = 8,
--     Mossy-Roof Cottages, True 2-Story Inn, Animated Forging Blacksmith, Hero Statue, Fenced Crop Garden)
--   - The Prairie (Vast Wide + Deep Rolling Stepped Grasslands X = +54..+290, Z = -265..+255, Y = 4..24)
-- Follows pilgrammed-world: zero Part.Touched, unique priorities + hysteresis margin.

export type ZoneDef = {
	id: string,
	displayName: string,
	subtitle: string,
	cf: CFrame,
	halfSize: Vector3,
	priority: number,
	margin: number,
	safeZone: boolean,
	allowMirror: boolean,
	ambientColor: Color3,
	outdoorAmbient: Color3,
	colorShiftTop: Color3,
	colorShiftBottom: Color3,
	brightness: number,
	exposure: number,
	envDiffuse: number,
	envSpecular: number,
	fogEnd: number,
	clockTime: number,
	atmoDensity: number,
	atmoOffset: number,
	atmoHaze: number,
	atmoGlare: number,
	atmoColor: Color3,
	atmoDecay: Color3,
	ccBrightness: number,
	ccSaturation: number,
	ccContrast: number,
	ccTintColor: Color3,
	bloomIntensity: number,
	bloomSize: number,
	bloomThreshold: number,
	sunRaysIntensity: number,
	sunRaysSpread: number,
	accentColor: Color3,
}

export type BedDef = {
	id: string,
	displayName: string,
	interactPos: Vector3,
	spawnCFrame: CFrame,
}

export type MirrorDef = {
	id: string,
	displayName: string,
	zoneName: string,
	unlockedByDefault: boolean,
	interactPos: Vector3,
	warpCFrame: CFrame,
}

local WorldZones = {}

WorldZones.Zones = {
	{
		-- Matched to Pilgrammed Dead Man's Grotto: deep cozy dark sandstone cavern carved by warm orange torch & campfire pools
		id = "starter_cave",
		displayName = "Dead Man's Grotto",
		subtitle = "You gotta start somewhere.",
		cf = CFrame.new(-276, 28, 2),
		halfSize = Vector3.new(82, 24, 56),
		priority = 35,
		margin = 4,
		safeZone = true,
		allowMirror = false,
		ambientColor = Color3.fromRGB(10, 7, 6),
		outdoorAmbient = Color3.fromRGB(5, 4, 4),
		colorShiftTop = Color3.fromRGB(12, 8, 5),
		colorShiftBottom = Color3.fromRGB(6, 4, 4),
		brightness = 0.05,
		exposure = -0.34,
		envDiffuse = 0.08,
		envSpecular = 0.06,
		fogEnd = 280,
		clockTime = 22.0,
		atmoDensity = 0.44,
		atmoOffset = 0.00,
		atmoHaze = 2.10,
		atmoGlare = 0.00,
		atmoColor = Color3.fromRGB(18, 12, 9),
		atmoDecay = Color3.fromRGB(6, 4, 3),
		ccBrightness = -0.02,
		ccSaturation = -0.06,
		ccContrast = 0.12,
		ccTintColor = Color3.fromRGB(246, 224, 204),
		bloomIntensity = 0.30,
		bloomSize = 20,
		bloomThreshold = 1.22,
		sunRaysIntensity = 0.00,
		sunRaysSpread = 0.40,
		accentColor = Color3.fromRGB(255, 206, 134),
	},
	{
		-- Matched to Pilgrammed Cold Trail: serene misty cyan-slate alpine mountain cliff pass fused to Dead Man's Grotto
		id = "cold_trail",
		displayName = "Cold Trail",
		subtitle = "A brisk snowy cliffside overlooking the valley below.",
		cf = CFrame.new(-280, 74, 0),
		halfSize = Vector3.new(128, 60, 180),
		priority = 28,
		margin = 4,
		safeZone = true,
		allowMirror = false,
		ambientColor = Color3.fromRGB(78, 108, 122),
		outdoorAmbient = Color3.fromRGB(108, 140, 154),
		colorShiftTop = Color3.fromRGB(214, 236, 246),
		colorShiftBottom = Color3.fromRGB(52, 76, 92),
		brightness = 1.42,
		exposure = -0.15,
		envDiffuse = 0.34,
		envSpecular = 0.16,
		fogEnd = 1350,
		clockTime = 14.4,
		atmoDensity = 0.56,
		atmoOffset = 0.06,
		atmoHaze = 2.55,
		atmoGlare = 0.16,
		atmoColor = Color3.fromRGB(158, 196, 208),
		atmoDecay = Color3.fromRGB(94, 132, 148),
		ccBrightness = -0.01,
		ccSaturation = -0.20,
		ccContrast = 0.07,
		ccTintColor = Color3.fromRGB(224, 242, 248),
		bloomIntensity = 0.24,
		bloomSize = 20,
		bloomThreshold = 1.34,
		sunRaysIntensity = 0.05,
		sunRaysSpread = 0.52,
		accentColor = Color3.fromRGB(236, 248, 255),
	},
	{
		-- Matched to Pilgrammed Vermeil Village: serene eye-comfortable misty seafoam-teal valley with gentle sun glow
		id = "havenbrook_village",
		displayName = "Havenbrook Village",
		subtitle = "A quiet mossy-roofed village beneath the western cliffs.",
		cf = CFrame.new(-30, 26, 0),
		halfSize = Vector3.new(65, 56, 70),
		priority = 30,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(56, 78, 84),
		outdoorAmbient = Color3.fromRGB(84, 110, 116),
		colorShiftTop = Color3.fromRGB(244, 234, 206),
		colorShiftBottom = Color3.fromRGB(40, 64, 74),
		brightness = 1.58,
		exposure = -0.14,
		envDiffuse = 0.34,
		envSpecular = 0.16,
		fogEnd = 2200,
		clockTime = 15.6,
		atmoDensity = 0.38,
		atmoOffset = 0.10,
		atmoHaze = 1.90,
		atmoGlare = 0.26,
		atmoColor = Color3.fromRGB(160, 206, 208),
		atmoDecay = Color3.fromRGB(86, 132, 144),
		ccBrightness = -0.01,
		ccSaturation = -0.15,
		ccContrast = 0.09,
		ccTintColor = Color3.fromRGB(236, 247, 244),
		bloomIntensity = 0.26,
		bloomSize = 20,
		bloomThreshold = 1.30,
		sunRaysIntensity = 0.07,
		sunRaysSpread = 0.58,
		accentColor = Color3.fromRGB(248, 242, 224),
	},
	{
		-- Matched to Pilgrammed Desert.png: hazy golden sandstorm mist, warm umber canyon shadows, dry sunlit parchment grade
		id = "desert_approach",
		displayName = "Desert of Foreboding Terror",
		subtitle = "Scorching golden dunes stretching toward the horizon.",
		cf = CFrame.new(1242, 42, 0),
		halfSize = Vector3.new(128, 88, 224),
		priority = 26,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(98, 84, 62),
		outdoorAmbient = Color3.fromRGB(124, 110, 82),
		colorShiftTop = Color3.fromRGB(255, 240, 200),
		colorShiftBottom = Color3.fromRGB(82, 64, 42),
		brightness = 2.05,
		exposure = -0.14,
		envDiffuse = 0.38,
		envSpecular = 0.22,
		fogEnd = 2400,
		clockTime = 13.8,
		atmoDensity = 0.38,
		atmoOffset = 0.10,
		atmoHaze = 1.95,
		atmoGlare = 0.35,
		atmoColor = Color3.fromRGB(216, 198, 162),
		atmoDecay = Color3.fromRGB(146, 126, 94),
		ccBrightness = -0.02,
		ccSaturation = -0.14,
		ccContrast = 0.12,
		ccTintColor = Color3.fromRGB(252, 244, 224),
		bloomIntensity = 0.44,
		bloomSize = 24,
		bloomThreshold = 1.12,
		sunRaysIntensity = 0.12,
		sunRaysSpread = 0.65,
		accentColor = Color3.fromRGB(255, 204, 104),
	},
	{
		-- Matched to Pilgrammed BjornCave.png: deep underwater-like moody blue-teal fog slime cavern
		id = "bjorn_cave",
		displayName = "Bjorn Cave",
		subtitle = "A damp, blue-lit cavern teeming with slimes.",
		cf = CFrame.new(470, 30, -425),
		halfSize = Vector3.new(44, 16, 44),
		priority = 33,
		margin = 4,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(26, 70, 96),
		outdoorAmbient = Color3.fromRGB(36, 86, 114),
		colorShiftTop = Color3.fromRGB(16, 48, 72),
		colorShiftBottom = Color3.fromRGB(8, 22, 36),
		brightness = 0.60,
		exposure = -0.18,
		envDiffuse = 0.20,
		envSpecular = 0.14,
		fogEnd = 340,
		clockTime = 21.0,
		atmoDensity = 0.58,
		atmoOffset = 0.00,
		atmoHaze = 2.80,
		atmoGlare = 0.00,
		atmoColor = Color3.fromRGB(24, 92, 128),
		atmoDecay = Color3.fromRGB(8, 36, 58),
		ccBrightness = -0.04,
		ccSaturation = -0.14,
		ccContrast = 0.14,
		ccTintColor = Color3.fromRGB(172, 226, 250),
		bloomIntensity = 0.48,
		bloomSize = 24,
		bloomThreshold = 1.06,
		sunRaysIntensity = 0.00,
		sunRaysSpread = 0.40,
		accentColor = Color3.fromRGB(118, 212, 255),
	},
	{
		-- Matched to Pilgrammed Forest.png: massive 10x misty emerald-teal woodland with heavy distant cliff fog!
		id = "the_forest",
		displayName = "The Forest",
		subtitle = "The vast misty heartland linking Prairie, Big Bay, Desert, and beyond.",
		cf = CFrame.new(724, 56, 10),
		halfSize = Vector3.new(400, 140, 445),
		priority = 25,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(44, 74, 76),
		outdoorAmbient = Color3.fromRGB(68, 102, 104),
		colorShiftTop = Color3.fromRGB(220, 244, 232),
		colorShiftBottom = Color3.fromRGB(28, 56, 64),
		brightness = 1.65,
		exposure = -0.15,
		envDiffuse = 0.34,
		envSpecular = 0.16,
		fogEnd = 1600,
		clockTime = 14.6,
		atmoDensity = 0.51,
		atmoOffset = 0.04,
		atmoHaze = 2.65,
		atmoGlare = 0.25,
		atmoColor = Color3.fromRGB(130, 186, 182),
		atmoDecay = Color3.fromRGB(56, 102, 104),
		ccBrightness = -0.03,
		ccSaturation = -0.20,
		ccContrast = 0.14,
		ccTintColor = Color3.fromRGB(220, 248, 240),
		bloomIntensity = 0.44,
		bloomSize = 24,
		bloomThreshold = 1.10,
		sunRaysIntensity = 0.14,
		sunRaysSpread = 0.68,
		accentColor = Color3.fromRGB(118, 226, 124),
	},
	{
		-- Matched to Pilgrammed Dojo's Approach.png: moody enclosed slate chamber with cool teal-cyan bounce light
		id = "dojo_approach",
		displayName = "Dojo's Approach",
		subtitle = "An ancient hall of the Kai Legion carved into the sea cliffs.",
		cf = CFrame.new(521, 44, -650),
		halfSize = Vector3.new(40, 15, 27),
		priority = 32,
		margin = 3,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(40, 62, 68),
		outdoorAmbient = Color3.fromRGB(54, 80, 88),
		colorShiftTop = Color3.fromRGB(16, 36, 42),
		colorShiftBottom = Color3.fromRGB(10, 20, 24),
		brightness = 0.70,
		exposure = -0.18,
		envDiffuse = 0.22,
		envSpecular = 0.14,
		fogEnd = 420,
		clockTime = 20.6,
		atmoDensity = 0.48,
		atmoOffset = 0.00,
		atmoHaze = 2.10,
		atmoGlare = 0.00,
		atmoColor = Color3.fromRGB(36, 62, 68),
		atmoDecay = Color3.fromRGB(14, 24, 28),
		ccBrightness = -0.04,
		ccSaturation = -0.24,
		ccContrast = 0.16,
		ccTintColor = Color3.fromRGB(198, 238, 242),
		bloomIntensity = 0.36,
		bloomSize = 22,
		bloomThreshold = 1.12,
		sunRaysIntensity = 0.00,
		sunRaysSpread = 0.40,
		accentColor = Color3.fromRGB(142, 232, 242),
	},
	{
		-- Matched to Pilgrammed BigBay.png & Bay1-5.png: crisp cyan-aqua sky, diagonal sunbeams & cool slate shadows
		id = "big_bay",
		displayName = "Big Bay",
		subtitle = "A sprawling pirate-raided beach along the western sea.",
		cf = CFrame.new(755, 36, -625),
		halfSize = Vector3.new(240, 90, 182),
		priority = 24,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(64, 88, 98),
		outdoorAmbient = Color3.fromRGB(96, 126, 138),
		colorShiftTop = Color3.fromRGB(236, 250, 248),
		colorShiftBottom = Color3.fromRGB(40, 74, 96),
		brightness = 2.00,
		exposure = -0.10,
		envDiffuse = 0.42,
		envSpecular = 0.24,
		fogEnd = 2800,
		clockTime = 13.8,
		atmoDensity = 0.32,
		atmoOffset = 0.12,
		atmoHaze = 1.55,
		atmoGlare = 0.45,
		atmoColor = Color3.fromRGB(168, 224, 236),
		atmoDecay = Color3.fromRGB(84, 148, 178),
		ccBrightness = -0.02,
		ccSaturation = -0.10,
		ccContrast = 0.10,
		ccTintColor = Color3.fromRGB(234, 249, 252),
		bloomIntensity = 0.44,
		bloomSize = 24,
		bloomThreshold = 1.12,
		sunRaysIntensity = 0.14,
		sunRaysSpread = 0.68,
		accentColor = Color3.fromRGB(118, 232, 255),
	},
	{
		-- Transition foothills descending from Cold Trail snowline down into Havenbrook Village & The Prairie
		id = "sunlit_approach",
		displayName = "Western Foothills",
		subtitle = "Grassy slopes beneath Cold Trail's snowy cliffs.",
		cf = CFrame.new(-136, 12, 0),
		halfSize = Vector3.new(44, 22, 136),
		priority = 22,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(54, 78, 86),
		outdoorAmbient = Color3.fromRGB(82, 110, 118),
		colorShiftTop = Color3.fromRGB(236, 242, 228),
		colorShiftBottom = Color3.fromRGB(38, 64, 76),
		brightness = 1.54,
		exposure = -0.14,
		envDiffuse = 0.33,
		envSpecular = 0.16,
		fogEnd = 2200,
		clockTime = 15.2,
		atmoDensity = 0.40,
		atmoOffset = 0.09,
		atmoHaze = 2.00,
		atmoGlare = 0.22,
		atmoColor = Color3.fromRGB(154, 204, 210),
		atmoDecay = Color3.fromRGB(80, 128, 142),
		ccBrightness = -0.01,
		ccSaturation = -0.17,
		ccContrast = 0.09,
		ccTintColor = Color3.fromRGB(232, 246, 246),
		bloomIntensity = 0.25,
		bloomSize = 20,
		bloomThreshold = 1.32,
		sunRaysIntensity = 0.07,
		sunRaysSpread = 0.56,
		accentColor = Color3.fromRGB(236, 246, 232),
	},
	{
		-- Matched to Pilgrammed The Prairie: calm, eye-comfortable misty seafoam-teal daylight over earthy olive plains
		id = "bandit_meadows",
		displayName = "The Prairie",
		subtitle = "This flat grassland is full of grass.",
		cf = CFrame.new(186, 36, 0),
		halfSize = Vector3.new(134, 80, 290),
		priority = 15,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(52, 76, 84),
		outdoorAmbient = Color3.fromRGB(80, 110, 118),
		colorShiftTop = Color3.fromRGB(234, 244, 238),
		colorShiftBottom = Color3.fromRGB(38, 64, 76),
		brightness = 1.52,
		exposure = -0.15,
		envDiffuse = 0.33,
		envSpecular = 0.16,
		fogEnd = 2400,
		clockTime = 14.8,
		atmoDensity = 0.40,
		atmoOffset = 0.08,
		atmoHaze = 2.05,
		atmoGlare = 0.22,
		atmoColor = Color3.fromRGB(154, 204, 208),
		atmoDecay = Color3.fromRGB(82, 130, 142),
		ccBrightness = -0.01,
		ccSaturation = -0.17,
		ccContrast = 0.10,
		ccTintColor = Color3.fromRGB(230, 246, 244),
		bloomIntensity = 0.25,
		bloomSize = 20,
		bloomThreshold = 1.32,
		sunRaysIntensity = 0.07,
		sunRaysSpread = 0.56,
		accentColor = Color3.fromRGB(246, 248, 240),
	},
} :: { ZoneDef }

WorldZones.DefaultZone = {
	id = "havenbrook_coast",
	displayName = "The Prairie",
	subtitle = "This flat grassland is full of grass.",
	cf = CFrame.identity,
	halfSize = Vector3.new(3000, 3000, 3000),
	priority = 0,
	margin = 0,
	safeZone = false,
	allowMirror = true,
	ambientColor = Color3.fromRGB(52, 76, 84),
	outdoorAmbient = Color3.fromRGB(80, 110, 118),
	colorShiftTop = Color3.fromRGB(234, 244, 238),
	colorShiftBottom = Color3.fromRGB(38, 64, 76),
	brightness = 1.52,
	exposure = -0.15,
	envDiffuse = 0.33,
	envSpecular = 0.16,
	fogEnd = 2400,
	clockTime = 14.8,
	atmoDensity = 0.40,
	atmoOffset = 0.08,
	atmoHaze = 2.05,
	atmoGlare = 0.22,
	atmoColor = Color3.fromRGB(154, 204, 208),
	atmoDecay = Color3.fromRGB(82, 130, 142),
	ccBrightness = -0.01,
	ccSaturation = -0.17,
	ccContrast = 0.10,
	ccTintColor = Color3.fromRGB(230, 246, 244),
	bloomIntensity = 0.25,
	bloomSize = 20,
	bloomThreshold = 1.32,
	sunRaysIntensity = 0.07,
	sunRaysSpread = 0.56,
	accentColor = Color3.fromRGB(246, 248, 240),
} :: ZoneDef

-- First-time spawn inside Room 1 (Awakening Alcove, floor Y = 20.0) of Echoing Grotto facing doorway (+X)
WorldZones.CaveSpawnCFrame = CFrame.new(-336, 23.6, -32) * CFrame.Angles(0, math.rad(-90), 0)
-- Standard Village respawn once tutorial is finished/skipped (Village Lower Square floor Y = 4.0)
WorldZones.DefaultSpawnCFrame = CFrame.new(-6, 7.6, 2) * CFrame.Angles(0, math.rad(-90), 0)
-- Waypoint at Havenbrook Village West Gate (floor Y = 4.0)
WorldZones.VillageGateWaypoint = Vector3.new(-88, 9.0, 0)
-- Cave exit barrier X inside Campfire Chamber (floor Y = 29.0)
WorldZones.CaveBarrierX = -224
WorldZones.CaveRoom5FloorY = 29.0

-- Interactive Respawn Beds (Havenbrook Inn 2F + Big Bay Jared's House + Dojo Cliff Broken House)
WorldZones.Beds = {
	havenbrook_inn_bed = {
		id = "havenbrook_inn_bed",
		displayName = "Havenbrook Inn Bed (2F)",
		interactPos = Vector3.new(-40, 21.6, -49),
		spawnCFrame = CFrame.new(-40, 23.8, -41) * CFrame.Angles(0, math.rad(180), 0),
	},
	bed_big_bay_inn = {
		id = "bed_big_bay_inn",
		displayName = "Jared's House Bed",
		interactPos = Vector3.new(630, 3.4, -577.4),
		spawnCFrame = CFrame.new(634.5, 5.2, -574.0) * CFrame.Angles(0, math.rad(-90), 0),
	},
	bed_big_bay_dojo = {
		id = "bed_big_bay_dojo",
		displayName = "Dojo Cliff Ruin Bed",
		interactPos = Vector3.new(602, 22.0, -590),
		spawnCFrame = CFrame.new(594, 23.6, -590) * CFrame.Angles(0, math.rad(180), 0),
	},
} :: { [string]: BedDef }

WorldZones.Mirrors = {
	havenbrook_plaza_mirror = {
		id = "havenbrook_plaza_mirror",
		displayName = "Havenbrook Plaza",
		zoneName = "Havenbrook Village",
		unlockedByDefault = true,
		interactPos = Vector3.new(12, 12.0, -40),
		warpCFrame = CFrame.new(6, 11.6, -35) * CFrame.Angles(0, math.rad(135), 0),
	},
	bandit_overlook_mirror = {
		id = "bandit_overlook_mirror",
		displayName = "Prairie Overlook",
		zoneName = "The Prairie",
		unlockedByDefault = false,
		interactPos = Vector3.new(188, 16.0, -36),
		warpCFrame = CFrame.new(181, 15.6, -31) * CFrame.Angles(0, math.rad(145), 0),
	},
	big_bay_mirror = {
		id = "big_bay_mirror",
		displayName = "Big Bay (Jared's House)",
		zoneName = "Big Bay",
		unlockedByDefault = false,
		interactPos = Vector3.new(627.5, 5.2, -572),
		warpCFrame = CFrame.new(635.0, 5.2, -572) * CFrame.Angles(0, math.rad(-90), 0),
	},
	forest_trail_mirror = {
		id = "forest_trail_mirror",
		displayName = "Forest Trailhead",
		zoneName = "The Forest",
		unlockedByDefault = false,
		interactPos = Vector3.new(386, 20.0, 20),
		warpCFrame = CFrame.new(386, 19.6, 12) * CFrame.Angles(0, math.rad(180), 0),
	},
	desert_gate_mirror = {
		id = "desert_gate_mirror",
		displayName = "Desert Outpost Gate",
		zoneName = "Desert of Foreboding Terror",
		unlockedByDefault = false,
		interactPos = Vector3.new(1186, 16.0, -26),
		warpCFrame = CFrame.new(1186, 15.6, -18) * CFrame.Angles(0, math.rad(180), 0),
	},
} :: { [string]: MirrorDef }

-- Interactive Village Stations:
--   - Cabinet moved INSIDE Floor 1 of the 2-Story Inn (Floor 1 top Y = 9.0)
--   - Animated Blacksmith forging at anvil replaces Milo (still sells all gear + buys Wood/Apples!)
--   - Teller Bank in Lower Village Square
WorldZones.Stations = {
	Cabinet = { id = "havenbrook_cabinet", displayName = "Cabinet", position = Vector3.new(-28.5, 12.0, -41) },
	Shop = { id = "blacksmith_shop", displayName = "Blacksmith (Forge & Shop)", position = Vector3.new(-66, 7.0, 22), yawDeg = -135 },
	Bank = { id = "teller_bank", displayName = "Teller (Bank)", position = Vector3.new(-38, 7.0, 46), yawDeg = 0 },
}

-- Elder-ton seated cross-legged beside the blazing Campfire in Room 5 (Campfire Chamber, floor Y = 29.0)
WorldZones.TutorNpc = {
	id = "elder_ton",
	displayName = "Elder-ton",
	roleTitle = "Skeletal Mentor",
	position = Vector3.new(-242, 31.3, -2.5),
	campfirePos = Vector3.new(-242, 29.3, 3.2),
	yawDeg = 180,
}

-- Captain Bram (Quest Giver) stationed INSIDE Floor 1 of the 2-Story Havenbrook Inn (floor Y = 9.0)
WorldZones.QuestNpc = {
	id = "captain_bram",
	displayName = "Captain Bram",
	roleTitle = "Inn Quest Giver",
	position = Vector3.new(-42, 12.0, -47),
	yawDeg = 180,
	banditWaypoint = Vector3.new(112, 7.6, 4),
}

-- 3 Straw Test Dummies inside the fenced lower-square yard (Y = 4.0)
WorldZones.TrainingDummies = {
	Vector3.new(-2, 7.0, 38),
	Vector3.new(4, 7.0, 38),
	Vector3.new(10, 7.0, 38),
}

-- Expanded Vast Prairie Bandit spawn bounds (strictly east of Havenbrook Bridge & inside The Prairie!)
WorldZones.BanditSpawnBounds = {
	minX = 72,
	maxX = 295,
	minZ = -255,
	maxZ = 255,
	groundY = 7.6,
	maxActiveThieves = 20,
	minSpacing = 24,
}

local function insideBox(pos: Vector3, cf: CFrame, half: Vector3, expand: number): boolean
	local lp = cf:PointToObjectSpace(pos)
	return math.abs(lp.X) <= (half.X + expand)
		and math.abs(lp.Y) <= (half.Y + expand)
		and math.abs(lp.Z) <= (half.Z + expand)
end

function WorldZones.ResolveZone(pos: Vector3, currentId: string?): ZoneDef
	local best: ZoneDef = WorldZones.DefaultZone
	for _, z in WorldZones.Zones do
		local expand = if z.id == currentId then z.margin else 0
		if insideBox(pos, z.cf, z.halfSize, expand) then
			if z.priority > best.priority then
				best = z
			end
		end
	end
	return best
end

function WorldZones.IsSafePosition(pos: Vector3): boolean
	local z = WorldZones.ResolveZone(pos, nil)
	return z.safeZone
end

-- Load-time self-check: ensure every lighting preset stays within valid Roblox Atmosphere/Bloom/Clock bounds
do
	local allZones: { ZoneDef } = table.clone(WorldZones.Zones)
	table.insert(allZones, WorldZones.DefaultZone)
	for _, z in allZones do
		assert(z.atmoDensity >= 0 and z.atmoDensity <= 1, "Invalid atmoDensity in " .. z.id)
		assert(z.bloomThreshold >= 0.95 and z.bloomThreshold <= 2.5, "Bloom threshold out of safe range in " .. z.id)
		assert(z.sunRaysSpread >= 0 and z.sunRaysSpread <= 1, "SunRays Spread must stay 0..1 in " .. z.id)
		assert(z.clockTime >= 0 and z.clockTime <= 24, "Invalid clockTime in " .. z.id)
	end
end

return WorldZones
