--!strict
-- Pure data-driven Starter World Zones for the Vast Multi-Elevation Pilgrammed-Style Map:
--   - Echoing Grotto (6-Room Starter Cave inside Western Cliff Massif, Y = 20..29 -> exits at Y = 14)
--   - Sunlit Prairie (Rolling Western Hillside Overlook Y = 14 -> 9 -> 4, plus Northern Windmill & Southern Coast)
--   - Havenbrook Village (2-Tier Vermeil-Inspired Walled Safe Town: Lower Square Y = 4, Upper Inn Terrace Y = 8)
--   - The Great Prairie / Bandit Wilds (Vast Stepped Hills Y = 4..18, River Gorge, Ruined Watchtower, King's Den Gate)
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
		halfSize = Vector3.new(82, 30, 56),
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
		cf = CFrame.new(-30, 22, 0),
		halfSize = Vector3.new(65, 48, 70),
		priority = 30,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(118, 120, 114),
		outdoorAmbient = Color3.fromRGB(148, 148, 140),
		brightness = 2.45,
		fogEnd = 1800,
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
		id = "sunlit_approach",
		displayName = "Western Prairie",
		subtitle = "Sunlit hillsides overlooking Havenbrook.",
		cf = CFrame.new(-146, 22, 0),
		halfSize = Vector3.new(54, 48, 92),
		priority = 22,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(114, 124, 116),
		outdoorAmbient = Color3.fromRGB(144, 152, 142),
		brightness = 2.5,
		fogEnd = 1800,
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
		subtitle = "Rolling grasslands & bandit hills (Lv. 1–5)",
		cf = CFrame.new(158, 24, 0),
		halfSize = Vector3.new(112, 56, 148),
		priority = 15,
		margin = 6,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(108, 122, 112),
		outdoorAmbient = Color3.fromRGB(138, 150, 136),
		brightness = 2.55,
		fogEnd = 1900,
		clockTime = 11.4,
		atmoDensity = 0.22,
		atmoHaze = 0.42,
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
	subtitle = "Windswept hills & coastal cliffs.",
	cf = CFrame.identity,
	halfSize = Vector3.new(2000, 2000, 2000),
	priority = 0,
	margin = 0,
	safeZone = false,
	allowMirror = true,
	ambientColor = Color3.fromRGB(112, 122, 124),
	outdoorAmbient = Color3.fromRGB(142, 148, 148),
	brightness = 2.45,
	fogEnd = 1800,
	clockTime = 11.2,
	atmoDensity = 0.22,
	atmoHaze = 0.42,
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

WorldZones.Beds = {
	havenbrook_inn_bed = {
		id = "havenbrook_inn_bed",
		displayName = "Havenbrook Inn Bed",
		interactPos = Vector3.new(-46, 10.2, -43),
		spawnCFrame = CFrame.new(-38, 11.8, -36) * CFrame.Angles(0, math.rad(-145), 0),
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
} :: { [string]: MirrorDef }

WorldZones.Stations = {
	Cabinet = { id = "havenbrook_cabinet", displayName = "Cabinet", position = Vector3.new(-14, 11.2, -34) },
	Shop = { id = "milo_shop", displayName = "Milo (Gear Shop)", position = Vector3.new(-68, 7.0, 24), yawDeg = -130 },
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

-- Captain Bram by the East Village Gate watchpost (Lower Square Y = 4.0)
WorldZones.QuestNpc = {
	id = "captain_bram",
	displayName = "Captain Bram",
	roleTitle = "Village Watch",
	position = Vector3.new(18, 7.0, 10),
	yawDeg = -115,
	banditWaypoint = Vector3.new(112, 7.6, 4),
}

-- 3 Straw Test Dummies inside the fenced lower-square yard (Y = 4.0)
WorldZones.TrainingDummies = {
	Vector3.new(-2, 7.0, 38),
	Vector3.new(4, 7.0, 38),
	Vector3.new(10, 7.0, 38),
}

-- Randomized Prairie Bandit spawn bounds (strictly east of Havenbrook Bridge & outside Safe Zone!)
WorldZones.BanditSpawnBounds = {
	minX = 68,
	maxX = 210,
	minZ = -92,
	maxZ = 78,
	groundY = 7.6,
	maxActiveThieves = 8,
	minSpacing = 18,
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
