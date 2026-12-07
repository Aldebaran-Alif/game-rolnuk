--!strict
-- Pure data-driven Starter World Zones for the Vast Expanded Multi-Elevation Pilgrammed-Style Map:
--   - Echoing Grotto (6-Room Starter Cave carved inside the Towering Western Mountain Range, Y = 20..29 -> exits at Y = 14)
--   - Western Prairie & Mountain Foothills (Rolling Hillside Overlook Y = 14 -> 9 -> 4, plus wide North/South highland wings)
--   - Havenbrook Village (2-Tier Vermeil-Inspired Walled Safe Town: Lower Square Y = 4, Upper Inn Terrace Y = 8,
--     True 2-Story Inn [Floor 1: Captain Bram + Cabinet, Floor 2: Beds], Animated Forging Blacksmith, Fenced Farm Plot)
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
	brightness: number,
	fogEnd: number,
	clockTime: number,
	atmoDensity: number,
	atmoHaze: number,
	atmoColor: Color3,
	atmoDecay: Color3,
	ccSaturation: number,
	ccContrast: number,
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
		id = "starter_cave",
		displayName = "Echoing Grotto",
		subtitle = "You gotta start somewhere.",
		cf = CFrame.new(-276, 28, 2),
		halfSize = Vector3.new(82, 24, 56),
		priority = 35,
		margin = 4,
		safeZone = true,
		allowMirror = false,
		ambientColor = Color3.fromRGB(78, 68, 60),
		outdoorAmbient = Color3.fromRGB(72, 66, 62),
		brightness = 1.6,
		fogEnd = 360,
		clockTime = 9.6,
		atmoDensity = 0.28,
		atmoHaze = 0.65,
		atmoColor = Color3.fromRGB(168, 146, 124),
		atmoDecay = Color3.fromRGB(92, 78, 68),
		ccSaturation = 0.04,
		ccContrast = 0.06,
		accentColor = Color3.fromRGB(255, 198, 114),
	},
	{
		id = "havenbrook_village",
		displayName = "Havenbrook Village",
		subtitle = "A dry walled village in the sunlit plains.",
		cf = CFrame.new(-30, 26, 0),
		halfSize = Vector3.new(65, 56, 70),
		priority = 30,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(118, 120, 114),
		outdoorAmbient = Color3.fromRGB(148, 148, 140),
		brightness = 2.45,
		fogEnd = 2200,
		clockTime = 10.8,
		atmoDensity = 0.20,
		atmoHaze = 0.35,
		atmoColor = Color3.fromRGB(196, 224, 248),
		atmoDecay = Color3.fromRGB(112, 152, 196),
		ccSaturation = 0.12,
		ccContrast = 0.07,
		accentColor = Color3.fromRGB(255, 228, 134),
	},
	{
		id = "desert_approach",
		displayName = "Desert of Foreboding Terror",
		subtitle = "Scorching golden dunes stretching toward the horizon.",
		cf = CFrame.new(562, 42, 0),
		halfSize = Vector3.new(124, 88, 224),
		priority = 26,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(142, 120, 92),
		outdoorAmbient = Color3.fromRGB(178, 150, 108),
		brightness = 2.85,
		fogEnd = 2400,
		clockTime = 12.6,
		atmoDensity = 0.24,
		atmoHaze = 0.56,
		atmoColor = Color3.fromRGB(246, 212, 156),
		atmoDecay = Color3.fromRGB(174, 126, 76),
		ccSaturation = 0.16,
		ccContrast = 0.10,
		accentColor = Color3.fromRGB(255, 204, 104),
	},
	{
		id = "the_forest",
		displayName = "The Forest",
		subtitle = "Tall canopies cast cool shadows over ancient trails.",
		cf = CFrame.new(206, 36, 412),
		halfSize = Vector3.new(176, 80, 108),
		priority = 25,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(82, 106, 84),
		outdoorAmbient = Color3.fromRGB(108, 134, 106),
		brightness = 2.15,
		fogEnd = 1900,
		clockTime = 10.2,
		atmoDensity = 0.26,
		atmoHaze = 0.48,
		atmoColor = Color3.fromRGB(154, 198, 166),
		atmoDecay = Color3.fromRGB(78, 118, 92),
		ccSaturation = 0.18,
		ccContrast = 0.09,
		accentColor = Color3.fromRGB(118, 226, 124),
	},
	{
		id = "big_bay",
		displayName = "Big Bay",
		subtitle = "A breezy sandy harbor along the northern coast.",
		cf = CFrame.new(206, 34, -412),
		halfSize = Vector3.new(176, 80, 108),
		priority = 24,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(114, 132, 138),
		outdoorAmbient = Color3.fromRGB(148, 168, 174),
		brightness = 2.65,
		fogEnd = 2600,
		clockTime = 11.6,
		atmoDensity = 0.18,
		atmoHaze = 0.30,
		atmoColor = Color3.fromRGB(178, 230, 255),
		atmoDecay = Color3.fromRGB(92, 158, 212),
		ccSaturation = 0.16,
		ccContrast = 0.06,
		accentColor = Color3.fromRGB(118, 232, 255),
	},
	{
		id = "sunlit_approach",
		displayName = "Western Prairie",
		subtitle = "Sunlit hillsides beneath the Western Mountains.",
		cf = CFrame.new(-146, 26, 0),
		halfSize = Vector3.new(54, 56, 136),
		priority = 22,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(114, 124, 116),
		outdoorAmbient = Color3.fromRGB(144, 152, 142),
		brightness = 2.5,
		fogEnd = 2200,
		clockTime = 11.0,
		atmoDensity = 0.21,
		atmoHaze = 0.38,
		atmoColor = Color3.fromRGB(192, 226, 250),
		atmoDecay = Color3.fromRGB(106, 152, 198),
		ccSaturation = 0.14,
		ccContrast = 0.08,
		accentColor = Color3.fromRGB(168, 240, 152),
	},
	{
		id = "bandit_meadows",
		displayName = "The Prairie",
		subtitle = "This flat grassland is full of grass.",
		cf = CFrame.new(246, 36, 0),
		halfSize = Vector3.new(194, 80, 310),
		priority = 15,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(108, 122, 112),
		outdoorAmbient = Color3.fromRGB(138, 150, 136),
		brightness = 2.55,
		fogEnd = 2400,
		clockTime = 11.4,
		atmoDensity = 0.21,
		atmoHaze = 0.40,
		atmoColor = Color3.fromRGB(188, 222, 248),
		atmoDecay = Color3.fromRGB(102, 146, 194),
		ccSaturation = 0.14,
		ccContrast = 0.08,
		accentColor = Color3.fromRGB(154, 236, 142),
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
	ambientColor = Color3.fromRGB(112, 122, 124),
	outdoorAmbient = Color3.fromRGB(142, 148, 148),
	brightness = 2.45,
	fogEnd = 2400,
	clockTime = 11.2,
	atmoDensity = 0.21,
	atmoHaze = 0.40,
	atmoColor = Color3.fromRGB(190, 224, 248),
	atmoDecay = Color3.fromRGB(108, 150, 196),
	ccSaturation = 0.12,
	ccContrast = 0.07,
	accentColor = Color3.fromRGB(186, 226, 255),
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

-- Upstairs Floor 2 Bed inside the 2-Story Havenbrook Inn (Floor 2 deck top Y = 20.4)
WorldZones.Beds = {
	havenbrook_inn_bed = {
		id = "havenbrook_inn_bed",
		displayName = "Havenbrook Inn Bed (2F)",
		interactPos = Vector3.new(-40, 21.6, -49),
		spawnCFrame = CFrame.new(-40, 23.8, -41) * CFrame.Angles(0, math.rad(180), 0),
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
		displayName = "Big Bay Harbor",
		zoneName = "Big Bay",
		unlockedByDefault = false,
		interactPos = Vector3.new(196, 8.0, -362),
		warpCFrame = CFrame.new(196, 7.6, -354) * CFrame.Angles(0, math.rad(180), 0),
	},
	forest_trail_mirror = {
		id = "forest_trail_mirror",
		displayName = "Forest Trailhead",
		zoneName = "The Forest",
		unlockedByDefault = false,
		interactPos = Vector3.new(196, 20.0, 368),
		warpCFrame = CFrame.new(196, 19.6, 360),
	},
	desert_gate_mirror = {
		id = "desert_gate_mirror",
		displayName = "Desert Outpost Gate",
		zoneName = "Desert of Foreboding Terror",
		unlockedByDefault = false,
		interactPos = Vector3.new(506, 16.0, -26),
		warpCFrame = CFrame.new(506, 15.6, -18) * CFrame.Angles(0, math.rad(180), 0),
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
	maxX = 415,
	minZ = -275,
	maxZ = 275,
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

return WorldZones
