--!strict
-- Pure data-driven Starter World Zones, Multi-Room Echoing Grotto Spawn, Sunlit Approach Prairie,
-- Walled Havenbrook Village, Bandit Meadows, Beds, Mirrors, Stations, & Random Enemy Bounds.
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
	fogEnd: number,
	clockTime: number,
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
		cf = CFrame.new(-282, 16, 0),
		halfSize = Vector3.new(76, 28, 52),
		priority = 35,
		margin = 4,
		safeZone = true,
		allowMirror = false,
		ambientColor = Color3.fromRGB(76, 68, 62),
		outdoorAmbient = Color3.fromRGB(64, 60, 58),
		fogEnd = 360,
		clockTime = 9.4,
		accentColor = Color3.fromRGB(255, 198, 114),
	},
	{
		id = "sunlit_approach",
		displayName = "Sunlit Prairie",
		subtitle = "Rolling grasslands leading to Havenbrook.",
		cf = CFrame.new(-150, 18, 0),
		halfSize = Vector3.new(58, 40, 62),
		priority = 22,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(116, 122, 114),
		outdoorAmbient = Color3.fromRGB(136, 144, 134),
		fogEnd = 1600,
		clockTime = 10.6,
		accentColor = Color3.fromRGB(168, 240, 152),
	},
	{
		id = "havenbrook_village",
		displayName = "Havenbrook Village",
		subtitle = "A walled haven in the sunlit plains.",
		cf = CFrame.new(-33, 18, 0),
		halfSize = Vector3.new(61, 40, 60),
		priority = 30,
		margin = 5,
		safeZone = true,
		allowMirror = true,
		ambientColor = Color3.fromRGB(122, 118, 112),
		outdoorAmbient = Color3.fromRGB(140, 138, 130),
		fogEnd = 1600,
		clockTime = 10.6,
		accentColor = Color3.fromRGB(255, 224, 132),
	},
	{
		id = "bandit_meadows",
		displayName = "Bandit Meadows",
		subtitle = "Wilds (Lv. 1–5)",
		cf = CFrame.new(116, 18, 0),
		halfSize = Vector3.new(68, 40, 74),
		priority = 15,
		margin = 5,
		safeZone = false,
		allowMirror = true,
		ambientColor = Color3.fromRGB(102, 114, 106),
		outdoorAmbient = Color3.fromRGB(122, 134, 122),
		fogEnd = 1400,
		clockTime = 13.6,
		accentColor = Color3.fromRGB(255, 136, 98),
	},
} :: { ZoneDef }

WorldZones.DefaultZone = {
	id = "havenbrook_coast",
	displayName = "Havenbrook Coast",
	subtitle = "Borderlands",
	cf = CFrame.identity,
	halfSize = Vector3.new(2000, 2000, 2000),
	priority = 0,
	margin = 0,
	safeZone = false,
	allowMirror = true,
	ambientColor = Color3.fromRGB(108, 114, 122),
	outdoorAmbient = Color3.fromRGB(124, 130, 136),
	fogEnd = 1500,
	clockTime = 12.2,
	accentColor = Color3.fromRGB(186, 222, 255),
} :: ZoneDef

-- First-time spawn inside Room 1 (Awakening Alcove) of Echoing Grotto facing the corridor doorway (+X)
WorldZones.CaveSpawnCFrame = CFrame.new(-336, 13.6, -32) * CFrame.Angles(0, math.rad(-90), 0)
-- Standard Village respawn once tutorial is finished/skipped (if no Bed set)
WorldZones.DefaultSpawnCFrame = CFrame.new(-4, 4.2, 2) * CFrame.Angles(0, math.rad(-90), 0)
-- Waypoint right at Havenbrook Village West Gate (for the floating "XXX Studs" marker after leaving the cave!)
WorldZones.VillageGateWaypoint = Vector3.new(-88, 6.0, 0)
-- Cave exit barrier position inside Campfire Chamber
WorldZones.CaveBarrierX = -224

WorldZones.Beds = {
	havenbrook_inn_bed = {
		id = "havenbrook_inn_bed",
		displayName = "Havenbrook Inn Bed",
		interactPos = Vector3.new(-46, 4.2, -37),
		spawnCFrame = CFrame.new(-38, 4.2, -31) * CFrame.Angles(0, math.rad(-145), 0),
	},
} :: { [string]: BedDef }

WorldZones.Mirrors = {
	havenbrook_plaza_mirror = {
		id = "havenbrook_plaza_mirror",
		displayName = "Havenbrook Plaza",
		zoneName = "Havenbrook Village",
		unlockedByDefault = true,
		interactPos = Vector3.new(12, 4.6, -24),
		warpCFrame = CFrame.new(6, 4.2, -20) * CFrame.Angles(0, math.rad(135), 0),
	},
	bandit_overlook_mirror = {
		id = "bandit_overlook_mirror",
		displayName = "Bandit Overlook",
		zoneName = "Bandit Meadows",
		unlockedByDefault = false,
		interactPos = Vector3.new(150, 5.0, -34),
		warpCFrame = CFrame.new(144, 4.4, -29) * CFrame.Angles(0, math.rad(145), 0),
	},
} :: { [string]: MirrorDef }

WorldZones.Stations = {
	Cabinet = { id = "havenbrook_cabinet", displayName = "Cabinet", position = Vector3.new(-24, 3.6, -25) },
	Shop = { id = "milo_shop", displayName = "Milo (Gear Shop)", position = Vector3.new(-60, 3.6, 20), yawDeg = -130 },
	Bank = { id = "teller_bank", displayName = "Teller (Bank)", position = Vector3.new(-34, 3.6, 40), yawDeg = 0 },
}

-- Elder-ton seated cross-legged beside the blazing Campfire in Room 5 (Campfire Chamber, floor Y = 19.0)
WorldZones.TutorNpc = {
	id = "elder_ton",
	displayName = "Elder-ton",
	roleTitle = "Skeletal Mentor",
	position = Vector3.new(-242, 21.3, -2.5),
	campfirePos = Vector3.new(-242, 19.3, 3.2),
	yawDeg = 180,
}

WorldZones.QuestNpc = {
	id = "captain_bram",
	displayName = "Captain Bram",
	roleTitle = "Village Watch",
	position = Vector3.new(8, 3.6, 10),
	yawDeg = -115,
	banditWaypoint = Vector3.new(92, 3.5, 4),
}

WorldZones.TrainingDummies = {
	Vector3.new(-4, 3.6, 36),
	Vector3.new(2, 3.6, 36),
	Vector3.new(8, 3.6, 36),
}

-- Randomized Bandit Meadows spawn bounds (strictly outside Safe Zone + bridge)
WorldZones.BanditSpawnBounds = {
	minX = 66,
	maxX = 164,
	minZ = -54,
	maxZ = 54,
	groundY = 3.6,
	maxActiveThieves = 6,
	minSpacing = 15,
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
