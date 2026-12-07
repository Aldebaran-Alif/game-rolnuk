--!strict
-- Shared Pilgrammed-style Character Appearance & Starter Race Registry:
--   - Starter Outfit: Blotnik's classic White Tunic Shirt (3146718688) & White Tunic Pants (3146722506)
--   - Starter Races: Human, Undead, Elves (visual identity only for now; race stats later)
--   - Classic Roblox Faces (22 live-verified Catalog Face IDs)
--   - Classic Roblox Hairs (18 live-verified official Roblox Hair Accessory IDs, dual-slot Hair1 + Hair2)
--   - Skin Tone Palette (30 curated swatches for Human, Elves, and Undead)
--   - Shared strict sanitizer used by both Server validation and PlayerDataService migration.

export type RaceId = "Human" | "Undead" | "Elves"

export type RGBTriplet = { number } -- { r (0..255), g (0..255), b (0..255) }

export type AppearanceData = {
	customized: boolean,
	race: RaceId,
	skinColor: RGBTriplet,
	faceId: number,
	hair1Id: number, -- 0 = hidden
	hair2Id: number, -- 0 = hidden
	hair1Color: RGBTriplet,
	hair2Color: RGBTriplet,
}

export type RaceDef = {
	id: RaceId,
	displayName: string,
	tagline: string,
	defaultSkin: RGBTriplet,
	hasPointedEars: boolean,
	isUndead: boolean,
}

export type AssetOption = {
	id: number,
	name: string,
}

local AppearanceCatalog = {}

-- Exact starter outfit by Blotnik (verified live via Roblox Catalog API + Thumbnails API)
AppearanceCatalog.StarterShirtId = 3146718688 -- Blotnik: White Tunic Shirt
AppearanceCatalog.StarterPantsId = 3146722506 -- Blotnik: White Tunic Pants

-- Starter Races (replaces Tribes)
AppearanceCatalog.RaceOrder = { "Human", "Undead", "Elves" } :: { RaceId }

AppearanceCatalog.Races = {
	Human = {
		id = "Human",
		displayName = "Human",
		tagline = "Versatile wanderers of Havenbrook.",
		defaultSkin = { 214, 168, 128 },
		hasPointedEars = false,
		isUndead = false,
	},
	Undead = {
		id = "Undead",
		displayName = "Undead",
		tagline = "Pale, restless souls risen from ancient graves.",
		defaultSkin = { 166, 176, 168 },
		hasPointedEars = false,
		isUndead = true,
	},
	Elves = {
		id = "Elves",
		displayName = "Elves",
		tagline = "Keen-eared kin of ancient woodlands.",
		defaultSkin = { 242, 214, 184 },
		hasPointedEars = true,
		isUndead = false,
	},
} :: { [string]: RaceDef }

-- 30 Skin Tone Swatches (3 columns x 10 rows, matching Pilgrammed Face tab layout)
AppearanceCatalog.SkinPalette = {
	-- Row 1: Classic Roblox Yellow + Warm Golden
	{ 245, 205, 48 },  { 226, 186, 120 }, { 196, 150, 96 },
	-- Row 2: Pale & Fair
	{ 252, 232, 206 }, { 242, 214, 184 }, { 228, 190, 154 },
	-- Row 3: Peach & Warm Neutral
	{ 234, 184, 146 }, { 214, 168, 128 }, { 194, 142, 102 },
	-- Row 4: Tan & Bronze
	{ 184, 128, 86 },  { 164, 106, 68 },  { 142, 86, 52 },
	-- Row 5: Terracotta & Rich Brown
	{ 132, 74, 44 },   { 108, 60, 36 },   { 82, 46, 28 },
	-- Row 6: Deep Espresso & Ebony
	{ 68, 42, 30 },    { 54, 34, 26 },    { 40, 28, 24 },
	-- Row 7: Undead Pale Bone & Mist
	{ 218, 224, 216 }, { 188, 198, 190 }, { 166, 176, 168 },
	-- Row 8: Undead Moss & Slate
	{ 144, 158, 146 }, { 126, 138, 148 }, { 104, 114, 124 },
	-- Row 9: Elven Pale Rose & Moonlight
	{ 244, 216, 218 }, { 226, 218, 238 }, { 206, 226, 236 },
	-- Row 10: High-Fantasy / Classic Brick
	{ 238, 236, 224 }, { 190, 194, 204 }, { 148, 116, 136 },
} :: { RGBTriplet }

-- 22 Verified Classic Roblox Faces (all verified Completed/Face on Roblox Thumbnails API)
AppearanceCatalog.Faces = {
	{ id = 144075659, name = "Smile" },
	{ id = 7074764, name = "Chill" },
	{ id = 7074786, name = "Check It" },
	{ id = 616380929, name = "Winning Smile" },
	{ id = 209994929, name = "Suspicious" },
	{ id = 86487700, name = "Man Face" },
	{ id = 86487766, name = "Woman Face" },
	{ id = 7699174, name = "Silly Fun" },
	{ id = 26424808, name = "Know-It-All Grin" },
	{ id = 7074729, name = "Classic Happy" },
	{ id = 7074893, name = "Friendly" },
	{ id = 7074991, name = "Determined" },
	{ id = 209995366, name = "Joyful" },
	{ id = 209995252, name = "Skeptical" },
	{ id = 209994875, name = "Cheeky" },
	{ id = 23932048, name = "Big Grin" },
	{ id = 255827175, name = "Stern" },
	{ id = 7075502, name = "Wink" },
	{ id = 7074864, name = "Surprised" },
	{ id = 7074836, name = "Brooding" },
	{ id = 21311601, name = "Smirk" },
	{ id = 31117267, name = "Brave" },
} :: { AssetOption }

-- 18 Verified Official Classic Roblox Hairs (all CreatorName=Roblox, AssetType=41 HairAccessory)
AppearanceCatalog.Hairs = {
	{ id = 417457139, name = "Shaggy 2.0" },
	{ id = 63690008, name = "Pal Hair" },
	{ id = 376548738, name = "Charmer Hair" },
	{ id = 30332157, name = "Pointy Hair" },
	{ id = 13655562, name = "Brooding Hair" },
	{ id = 13745548, name = "Cinnamon Hair" },
	{ id = 21635620, name = "Samurai Hair" },
	{ id = 323476364, name = "Scene Hair" },
	{ id = 259423003, name = "Bed Head Hair" },
	{ id = 398672568, name = "Manga Hero Hair" },
	{ id = 376527350, name = "Classic Ponytail" },
	{ id = 1708329071, name = "Action Ponytail" },
	{ id = 78635407, name = "Double Ponytail" },
	{ id = 2222561889, name = "Braided Ponytail" },
	{ id = 1743930444, name = "Slicked Back" },
	{ id = 2463679233, name = "Wolfish Hair" },
	{ id = 745772647, name = "Awesome Spiky" },
	{ id = 9244150641, name = "Braided Hair" },
} :: { AssetOption }

local VALID_FACES: { [number]: boolean } = {}
for _, f in AppearanceCatalog.Faces do
	VALID_FACES[f.id] = true
end

local VALID_HAIRS: { [number]: boolean } = { [0] = true }
for _, h in AppearanceCatalog.Hairs do
	VALID_HAIRS[h.id] = true
end

function AppearanceCatalog.IsValidRace(race: unknown): boolean
	return typeof(race) == "string" and AppearanceCatalog.Races[race] ~= nil
end

function AppearanceCatalog.IsValidFaceId(id: unknown): boolean
	return typeof(id) == "number" and VALID_FACES[id] == true
end

function AppearanceCatalog.IsValidHairId(id: unknown): boolean
	return typeof(id) == "number" and VALID_HAIRS[id] == true
end

function AppearanceCatalog.ToColor3(rgb: RGBTriplet): Color3
	return Color3.fromRGB(
		math.clamp(math.floor((rgb[1] or 200) + 0.5), 0, 255),
		math.clamp(math.floor((rgb[2] or 160) + 0.5), 0, 255),
		math.clamp(math.floor((rgb[3] or 120) + 0.5), 0, 255)
	)
end

function AppearanceCatalog.FromColor3(c: Color3): RGBTriplet
	return {
		math.clamp(math.floor(c.R * 255 + 0.5), 0, 255),
		math.clamp(math.floor(c.G * 255 + 0.5), 0, 255),
		math.clamp(math.floor(c.B * 255 + 0.5), 0, 255),
	}
end

local function sanitizeRgb(raw: unknown, fallback: RGBTriplet): RGBTriplet
	if typeof(raw) ~= "table" then
		return { fallback[1], fallback[2], fallback[3] }
	end
	local t = raw :: { unknown }
	local out: RGBTriplet = { fallback[1], fallback[2], fallback[3] }
	for i = 1, 3 do
		local v = t[i]
		if typeof(v) == "number" and v == v and math.abs(v) ~= math.huge then
			out[i] = math.clamp(math.floor(v + 0.5), 0, 255)
		end
	end
	return out
end

function AppearanceCatalog.NewDefault(): AppearanceData
	return {
		customized = false,
		race = "Human",
		skinColor = { 214, 168, 128 },
		faceId = 144075659, -- Classic Smile
		hair1Id = 30332157, -- Classic Pointy Hair
		hair2Id = 0,
		hair1Color = { 164, 72, 38 },
		hair2Color = { 164, 72, 38 },
	}
end

function AppearanceCatalog.Sanitize(raw: unknown): AppearanceData
	local def = AppearanceCatalog.NewDefault()
	if typeof(raw) ~= "table" then
		return def
	end
	local t = raw :: { [string]: unknown }
	local race: RaceId = if AppearanceCatalog.IsValidRace(t.race) then (t.race :: RaceId) else def.race
	local faceId: number = if AppearanceCatalog.IsValidFaceId(t.faceId) then (t.faceId :: number) else def.faceId
	local hair1Id: number = if AppearanceCatalog.IsValidHairId(t.hair1Id) then (t.hair1Id :: number) else def.hair1Id
	local hair2Id: number = if AppearanceCatalog.IsValidHairId(t.hair2Id) then (t.hair2Id :: number) else def.hair2Id
	local raceDef = AppearanceCatalog.Races[race]
	local fallbackSkin = if raceDef then raceDef.defaultSkin else def.skinColor

	return {
		customized = (t.customized == true),
		race = race,
		skinColor = sanitizeRgb(t.skinColor, fallbackSkin),
		faceId = faceId,
		hair1Id = hair1Id,
		hair2Id = hair2Id,
		hair1Color = sanitizeRgb(t.hair1Color, def.hair1Color),
		hair2Color = sanitizeRgb(t.hair2Color, def.hair2Color),
	}
end

function AppearanceCatalog.GetThumbnailUrl(assetId: number): string
	return "rbxthumb://type=Asset&id=" .. tostring(assetId) .. "&w=150&h=150"
end

return AppearanceCatalog
