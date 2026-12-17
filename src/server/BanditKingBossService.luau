--!strict
-- First Boss Encounter & AI Service: The Bandit King (BANDIT KING'S DEN)
--   - R6 Rig scaled 1.35x: MUSCLES Shirt (2466010610), Thief Pants (5109838395),
--     Classic Executioner Hood (129339509856993), Bolted Iron Right Arm (116825315775313),
--     Articulated Back-Only Executioner Cloak (open in front, 3 Motor6D drape segments),
--     and Rugged Old Greatsword in his right hand.
--   - V2 ULTRAKILL-style Entrance Cutscene: empty arena -> player steps to center ->
--     camera tilts up -> Boss smashes through cavern ceiling (breach hole + falling debris +
--     slow-mo plunge) -> snaps to 100% speed on crater impact -> "Looking for this?" ->
--     Iron-Arm slams Stone/Iron Gate shut -> Boss HP/Poise HUD & Boss Music activate!
--   - Server-authoritative combat: Greatsword combos, Yellow 4-pt Heavy Cleave,
--     Unparryable Red Eye Flare Iron-Arm Earthshatter (pierces Parry -> must Roll),
--     Poise/Stagger, multiplayer HP scaling (Pilgrammed 1.284^(P-1)), and clean reset/gate reopen.

local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local MeleeWeaponModels = require(Shared:WaitForChild("MeleeWeaponModels"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local PlayerMinionService = require(script.Parent:WaitForChild("PlayerMinionService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local QuestDialogueService = require(script.Parent:WaitForChild("QuestDialogueService"))
local RagdollService = require(script.Parent:WaitForChild("RagdollService"))
local SoulService = require(script.Parent:WaitForChild("SoulService"))
local BanditMineBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("BanditMineBuilder"))

local bossEvent = Net.GetOrCreateBossEvent()
local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

local BanditKingBossService = {}

-- ============================================================================
-- BOSS CONSTANTS & ASSETS
-- ============================================================================
local BOSS_ID = "BanditKing"
local BOSS_NAME = "The Bandit King"
local BOSS_SUBTITLE = "Sovereign of Iron"
local BOSS_SCALE = 1.35
local BOSS_BASE_HP = 520
local BOSS_DEFENSE = 6
local BOSS_POISE_MAX = 180
local BOSS_POISE_DECAY_DELAY = 5.5
local BOSS_BASIC_PARRY_POISE = 36 -- 20% Poise per basic Greatsword Combo parry
local BOSS_SPIN_PARRY_POISE = 36 -- 20% Poise per AdvancingSpinLunge parry (4 parries = 80% Poise!)
local BOSS_OVERHEAD_PARRY_POISE = 72 -- 40% Poise on IronGripOverhead yellow parry (NO auto-stagger unless Poise hits 0!)
local BOSS_STAGGER_DURATION = 2.8
local BOSS_PARRY_RECOIL_DURATION = 0.68
local BOSS_WALK_SPEED = 16.5
local BOSS_GOLD_REWARD = 200
local BOSS_EXP_REWARD = 180
local BOSS_WEAPON_DROP = "OldGreatsword"
local BOSS_SOUL_DROP = "Heavyweight"
local BOSS_RESPAWN_COOLDOWN = 45.0

-- User-specified Roblox Asset IDs
local SHIRT_ASSET_ID = 2466010610 -- MUSCLES Classic Shirt
local SHIRT_TEMPLATE_FALLBACK = "http://www.roblox.com/asset/?id=2466010584"
local PANTS_ASSET_ID = 5109838395 -- Thief Classic Pants
local IRON_ARM_ACCESSORY_ID = 116825315775313 -- A Rogue's Prosthetic Arm (mounted on Right Arm!)
-- Exact Thief Mysterious Head & Face assets (matching ThiefService.luau & EnemyConfig.ThiefAppearance!)
local THIEF_FACE_MESH = "rbxassetid://86193904044645"
local THIEF_FACE_TEX = "rbxassetid://72023926629761"

-- Colors matching Thief King dark weathered layered mantle/cloak reference & Old Greatsword
local SKIN_COLOR = EnemyConfig.ThiefAppearance.SkinColor -- exact Thief skin tone (214, 214, 218)
local CLOAK_TOP = Color3.fromRGB(62, 43, 38) -- weathered dark umber collar / upper mantle highlight
local CLOAK_MAIN = Color3.fromRGB(44, 30, 27) -- rich dark chocolate-charcoal layered scarf & upper cape
local CLOAK_DARK = Color3.fromRGB(30, 20, 19) -- deep dark espresso lower jagged fringe & mid cape
local CLOAK_DEEP = Color3.fromRGB(22, 15, 15) -- darkest ragged tips & inner cape folds
local SWORD_STEEL = Color3.fromRGB(132, 136, 144)
local SWORD_EDGE = Color3.fromRGB(196, 200, 210)
local SWORD_RUST = Color3.fromRGB(118, 72, 46)
local SWORD_IRON = Color3.fromRGB(52, 54, 62)
local SWORD_LEATHER = Color3.fromRGB(68, 44, 30)

type BossAttackSpec = {
	id: string,
	range: number,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	windup: number,
	hitTime: number,
	hitTimes: { number }?,
	duration: number,
	damage: number,
	knockback: number,
	lungeSpeed: number,
	heavy: boolean,
	unparryable: boolean,
	blockable: boolean,
	cooldown: number,
}

-- Early Boss Moveset (NO Phase 2):
--   1. 3-Hit Greatsword Combo (Right -> Left -> Right), each swing with forward step-in (Parry drains Poise, continues combo)
--   2. Iron-Grip Overhead Cleave (4-pt Yellow Flash -> Parry drains 40% Poise; Full Stagger ONLY when Poise hits 0!)
--   3. Advancing Spin Lunge (Mid-Long Range 10-28 studs, 4-pt Yellow Flash -> 4 rhythmic advancing spin slashes, Multi-Parryable!)
--   4. Sans-Style Earthspike / Iron Pillar / Rock Barrage (Floor / Wall / Ceiling flickering red warning -> Unparryable YET Blockable!)
--   5. Close-Range Iron Ground Slam (Red Eye Flare Unparryable, NOT blockable, ZERO ground ring!)
local BOSS_ATTACKS: { [string]: BossAttackSpec } = {
	GreatswordCombo1 = {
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
		lungeSpeed = 42,
		heavy = false,
		unparryable = false,
		blockable = true,
		cooldown = 0,
	},
	GreatswordCombo2 = {
		id = "GreatswordCombo2",
		range = 14.5,
		reach = 12.8,
		halfAngleDeg = 98,
		heightTol = 7.5,
		windup = 0.38,
		hitTime = 0.50,
		duration = 0.90,
		damage = 21,
		knockback = 24,
		lungeSpeed = 46,
		heavy = false,
		unparryable = false,
		blockable = true,
		cooldown = 0,
	},
	GreatswordCombo3 = {
		id = "GreatswordCombo3",
		range = 15.0,
		reach = 13.4,
		halfAngleDeg = 104,
		heightTol = 7.8,
		windup = 0.44,
		hitTime = 0.57,
		duration = 1.06,
		damage = 25,
		knockback = 28,
		lungeSpeed = 50,
		heavy = false,
		unparryable = false,
		blockable = true,
		cooldown = 0,
	},
	IronGripOverhead = {
		id = "IronGripOverhead",
		range = 15.0,
		reach = 13.8,
		halfAngleDeg = 82,
		heightTol = 8.2,
		windup = 0.74, -- 4-pt Yellow Flash + Yellow Highlight (Parry drains 40% Poise; Full Stagger only when Poise = 0!)
		hitTime = 0.88,
		duration = 1.48,
		damage = 32,
		knockback = 34,
		lungeSpeed = 20,
		heavy = true,
		unparryable = false,
		blockable = true,
		cooldown = 4.6,
	},
	AdvancingSpinLunge = {
		id = "AdvancingSpinLunge",
		range = 28.5,
		reach = 13.2,
		halfAngleDeg = 180, -- 360-deg whirling greatsword advance!
		heightTol = 7.8,
		windup = 0.56, -- 4-pt Yellow Flash telegraph -> fast advancing 4-spin flurry (Multi-Parryable!)
		hitTime = 0.62,
		hitTimes = { 0.62, 1.00, 1.38, 1.76 }, -- 4 rhythmic 0.38s spins so players can chain F -> F -> F -> F!
		duration = 2.04,
		damage = 16,
		knockback = 14,
		lungeSpeed = 30, -- smooth ~32-36 stud advancing lunge across the spin flurry
		heavy = true,
		unparryable = false,
		blockable = true,
		cooldown = 6.2,
	},
	SansBarrage = {
		id = "SansBarrage",
		range = 48.0,
		reach = 30.0,
		halfAngleDeg = 180,
		heightTol = 26.0,
		windup = 0.74, -- Red Eye Flare + SFX 115950712237348 + Flickering Red Warning on Floor / Wall / Ceiling!
		hitTime = 0.86,
		duration = 1.52,
		damage = 28,
		knockback = 24,
		lungeSpeed = 0,
		heavy = true,
		unparryable = true,
		blockable = true, -- Unparryable YET Blockable (hold F to guard damage cleanly, or Roll out!)
		cooldown = 4.6,
	},
	IronGroundSlam = {
		id = "IronGroundSlam",
		range = 14.0,
		reach = 14.5, -- Close-range 360-deg seismic iron-arm slam (ZERO ground ring!)
		halfAngleDeg = 180,
		heightTol = 8.5,
		windup = 0.78, -- UNPARRYABLE Red Eye Flare + Red Highlight + SFX 115950712237348 (must Roll!)
		hitTime = 0.94,
		duration = 1.56,
		damage = 36,
		knockback = 38,
		lungeSpeed = 10,
		heavy = true,
		unparryable = true,
		blockable = false,
		cooldown = 7.0,
	},
}

type BossPattern = {
	id: string,
	steps: { string },
	maxDist: number,
	minDist: number,
	weight: number,
	usesHeavy: boolean,
	usesUnparryable: boolean,
}

local BOSS_PATTERNS: { BossPattern } = {
	{ id = "GreatswordTriCombo", steps = { "GreatswordCombo1", "GreatswordCombo2", "GreatswordCombo3" }, minDist = 0, maxDist = 15.5, weight = 36, usesHeavy = false, usesUnparryable = false },
	{ id = "SlashIntoOverhead", steps = { "GreatswordCombo1", "IronGripOverhead" }, minDist = 0, maxDist = 15.5, weight = 24, usesHeavy = true, usesUnparryable = false },
	{ id = "OverheadCleave", steps = { "IronGripOverhead" }, minDist = 0, maxDist = 15.5, weight = 16, usesHeavy = true, usesUnparryable = false },
	{ id = "AdvancingSpin", steps = { "AdvancingSpinLunge" }, minDist = 9.5, maxDist = 28.5, weight = 38, usesHeavy = true, usesUnparryable = false },
	{ id = "CloseIronSlam", steps = { "IronGroundSlam" }, minDist = 0, maxDist = 14.0, weight = 20, usesHeavy = true, usesUnparryable = true },
	{ id = "SansIronBarrage", steps = { "SansBarrage" }, minDist = 4.0, maxDist = 48.0, weight = 32, usesHeavy = true, usesUnparryable = true },
}

-- Cached Roblox catalog templates loaded once cleanly via InsertService
local cachedShirtTemplate: string? = nil
local cachedPantsTemplate: string? = nil
local cachedIronArmAcc: Accessory? = nil
local assetsLoaded = false
local onBossAssetsLoaded: (() -> ())? = nil

local function preloadBossCatalogAssets()
	if assetsLoaded then
		return
	end
	assetsLoaded = true
	task.spawn(function()
		local okS, sModel = pcall(InsertService.LoadAsset, InsertService, SHIRT_ASSET_ID)
		if okS and sModel then
			local sh = sModel:FindFirstChildOfClass("Shirt")
			if sh and sh.ShirtTemplate ~= "" then
				cachedShirtTemplate = sh.ShirtTemplate
			end
			sModel:Destroy()
		end
		local okP, pModel = pcall(InsertService.LoadAsset, InsertService, PANTS_ASSET_ID)
		if okP and pModel then
			local pa = pModel:FindFirstChildOfClass("Pants")
			if pa and pa.PantsTemplate ~= "" then
				cachedPantsTemplate = pa.PantsTemplate
			end
			pModel:Destroy()
		end
		local okA, aModel = pcall(InsertService.LoadAsset, InsertService, IRON_ARM_ACCESSORY_ID)
		if okA and aModel then
			local acc = aModel:FindFirstChildOfClass("Accessory")
			if acc then
				acc.Parent = nil
				cachedIronArmAcc = acc
			end
			aModel:Destroy()
		end

		if onBossAssetsLoaded then
			onBossAssetsLoaded()
		end
	end)
end

-- ============================================================================
-- HELPER CONSTRUCTORS
-- ============================================================================
local function makePart(name: string, size: Vector3, col: Color3, mat: Enum.Material, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = col
	p.Material = mat
	p.Anchored = false
	p.CanCollide = if collide ~= nil then collide else false
	p.CanQuery = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function makeMotor(name: string, p0: BasePart, p1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = p0
	m.Part1 = p1
	m.C0 = c0
	m.C1 = c1
	m.Parent = p0
	return m
end

local function weldPart(p0: BasePart, p1: BasePart, relCF: CFrame)
	p1.CFrame = p0.CFrame * relCF
	p1.Anchored = false
	p1.CanCollide = false
	p1.CanQuery = false
	p1.CanTouch = false
	p1.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = p0
	w.Part1 = p1
	w.Parent = p1
end

local function cloneImportedMeshAsset(assetName: string): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("BossAssets")
	if not folder then
		return nil
	end
	local found = folder:FindFirstChild(assetName)
	if not found then
		return nil
	end
	local cl = found:Clone()
	if cl:IsA("BasePart") then
		return cl
	end
	if cl:IsA("Model") then
		local bp = cl.PrimaryPart or cl:FindFirstChildWhichIsA("BasePart", true)
		if bp then
			bp.Parent = nil
			cl:Destroy()
			return bp
		end
	end
	cl:Destroy()
	return nil
end

-- Build King Thief Layered Jagged Mantle/Scarf + Articulated Flowing Cape (matches reference!):
--   1. Thick weathered tattered collar wrapping around neck, shoulders, and upper front chest
--      in 3 cascading jagged V-shaped scale/leather rows (sits cleanly outside Torso front plane
--      Z = -0.50*s with ZERO Z-fighting and ZERO Torso/Arm clipping!).
--   2. Seamlessly merges over shoulders into the 3-segment flowing dark cape behind the back
--      (`CloakJoint1..3` driven by BanditKingBossClient.luau).
local function attachExecutionerCloak(model: Model, torso: BasePart, s: number)
	local cloakFolder = Instance.new("Folder")
	cloakFolder.Name = "BossCloak"
	cloakFolder.Parent = model

	local function makeJaggedTab(
		name: string,
		parent: BasePart,
		width: number,
		height: number,
		depth: number,
		col: Color3,
		mat: Enum.Material,
		relCF: CFrame
	)
		local w = Instance.new("WedgePart")
		w.Name = name
		-- WedgePart rotated (0, 90, 180) maps Size.X -> thickness (Z), Size.Y -> downward tip height, Size.Z -> width (X)
		w.Size = Vector3.new(depth, height, width)
		w.Color = col
		w.Material = mat
		w.TopSurface = Enum.SurfaceType.Smooth
		w.BottomSurface = Enum.SurfaceType.Smooth
		w.Parent = cloakFolder
		weldPart(parent, w, relCF * CFrame.Angles(0, math.rad(90), math.rad(180)))
	end

	-- 1. Full 360-deg Layered Shoulder Yoke & Raised Tattered Neck Collar (front + sides + back)
	local yokeCore = makePart("CloakShoulderYoke", Vector3.new(2.38 * s, 0.28 * s, 1.24 * s), CLOAK_TOP, Enum.Material.Slate, false)
	yokeCore.Parent = cloakFolder
	weldPart(torso, yokeCore, CFrame.new(0, 0.90 * s, 0.02 * s))

	-- Thick raised collar wrapping around the neck (front chin dip, sides, and high rear collar)
	local collarFront = makePart("CloakCollarFront", Vector3.new(1.56 * s, 0.24 * s, 0.28 * s), CLOAK_TOP, Enum.Material.Slate, false)
	collarFront.Parent = cloakFolder
	weldPart(torso, collarFront, CFrame.new(0, 0.94 * s, -0.52 * s) * CFrame.Angles(math.rad(14), 0, 0))

	local collarBack = makePart("CloakCollarBack", Vector3.new(2.04 * s, 0.40 * s, 0.32 * s), CLOAK_TOP, Enum.Material.Slate, false)
	collarBack.Parent = cloakFolder
	weldPart(torso, collarBack, CFrame.new(0, 1.04 * s, 0.52 * s) * CFrame.Angles(math.rad(-14), 0, 0))

	for _, side in { -1, 1 } do
		local sideTag = if side < 0 then "L" else "R"
		-- Raised collar ridge hugging each side of the neck & outer shoulder top
		local collarSide = makePart("CloakCollarSide" .. sideTag, Vector3.new(0.46 * s, 0.34 * s, 1.18 * s), CLOAK_TOP, Enum.Material.Slate, false)
		collarSide.Parent = cloakFolder
		weldPart(
			torso,
			collarSide,
			CFrame.new(side * 0.98 * s, 1.00 * s, 0.04 * s) * CFrame.Angles(math.rad(-4), 0, math.rad(side * -14))
		)

		-- Upward tattered collar tuft along shoulder top (signature rugged King Thief silhouette!)
		local tuft = Instance.new("WedgePart")
		tuft.Name = "CloakCollarTuft" .. sideTag
		tuft.Size = Vector3.new(0.28 * s, 0.26 * s, 0.52 * s)
		tuft.Color = CLOAK_MAIN
		tuft.Material = Enum.Material.Fabric
		tuft.TopSurface = Enum.SurfaceType.Smooth
		tuft.BottomSurface = Enum.SurfaceType.Smooth
		tuft.Parent = cloakFolder
		weldPart(
			torso,
			tuft,
			CFrame.new(side * 1.12 * s, 1.06 * s, 0.14 * s) * CFrame.Angles(0, math.rad(side * 90), math.rad(side * -16))
		)

		-- Side-rib wrap seamlessly connecting front scarf to back cape (clears arm pivot cleanly!)
		local ribWrap = makePart("CloakRibWrap" .. sideTag, Vector3.new(0.18 * s, 0.58 * s, 1.14 * s), CLOAK_MAIN, Enum.Material.Fabric, false)
		ribWrap.Parent = cloakFolder
		weldPart(torso, ribWrap, CFrame.new(side * 1.04 * s, 0.62 * s, 0.04 * s))
	end

	-- 2. Front Layered Jagged Chest Mantle / Scarf (3 overlapping weathered V-tapered tiers!)
	--    Sits strictly OUTSIDE Torso front face (Z = -0.50*s) at Z = -0.55*s..-0.65*s -> ZERO clipping!
	--    Row 1 (Top weathered umber-brown band across upper chest + 5 overlapping jagged points)
	local row1Band = makePart("CloakFrontRow1", Vector3.new(2.22 * s, 0.30 * s, 0.16 * s), CLOAK_TOP, Enum.Material.Slate, false)
	row1Band.Parent = cloakFolder
	weldPart(torso, row1Band, CFrame.new(0, 0.76 * s, -0.58 * s) * CFrame.Angles(math.rad(6), 0, 0))

	for i, fx in { -0.84, -0.42, 0, 0.42, 0.84 } do
		local isCenter = (i == 3)
		local tipH = (if isCenter then 0.34 else (if i == 2 or i == 4 then 0.30 else 0.25)) * s
		makeJaggedTab(
			"CloakFrontRow1Tab_" .. tostring(i),
			torso,
			0.48 * s,
			tipH,
			0.14 * s,
			if i % 2 == 1 then CLOAK_TOP else CLOAK_MAIN,
			Enum.Material.Slate,
			CFrame.new(fx * s, 0.55 * s - (if isCenter then 0.04 * s else 0), -0.63 * s)
				* CFrame.Angles(math.rad(8), math.rad(-fx * 10), math.rad(fx * 6))
		)
	end

	--    Row 2 (Mid chest rich dark chocolate-brown layered tier + 4 serrated downward points)
	local row2Band = makePart("CloakFrontRow2", Vector3.new(1.88 * s, 0.32 * s, 0.14 * s), CLOAK_MAIN, Enum.Material.Fabric, false)
	row2Band.Parent = cloakFolder
	weldPart(torso, row2Band, CFrame.new(0, 0.48 * s, -0.57 * s) * CFrame.Angles(math.rad(4), 0, 0))

	for i, fx in { -0.66, -0.22, 0.22, 0.66 } do
		local inner = (i == 2 or i == 3)
		local tipH = (if inner then 0.38 else 0.30) * s
		makeJaggedTab(
			"CloakFrontRow2Tab_" .. tostring(i),
			torso,
			0.50 * s,
			tipH,
			0.13 * s,
			if inner then CLOAK_MAIN else CLOAK_DARK,
			Enum.Material.Fabric,
			CFrame.new(fx * s, 0.24 * s - (if inner then 0.04 * s else 0), -0.60 * s)
				* CFrame.Angles(math.rad(6), math.rad(-fx * 8), math.rad(fx * 5))
		)
	end

	--    Row 3 (Lower ragged V-taper fringe ending in signature sharp central point + flanking teeth!)
	local row3Band = makePart("CloakFrontRow3", Vector3.new(1.34 * s, 0.28 * s, 0.12 * s), CLOAK_DARK, Enum.Material.Fabric, false)
	row3Band.Parent = cloakFolder
	weldPart(torso, row3Band, CFrame.new(0, 0.22 * s, -0.55 * s) * CFrame.Angles(math.rad(3), 0, 0))

	--    Central long jagged V-tip + 2 flanking jagged tips (leaves lower abs & belt clearly visible!)
	makeJaggedTab(
		"CloakFrontCenterTip",
		torso,
		0.56 * s,
		0.48 * s,
		0.12 * s,
		CLOAK_DEEP,
		Enum.Material.Fabric,
		CFrame.new(0, -0.06 * s, -0.57 * s) * CFrame.Angles(math.rad(4), 0, 0)
	)
	for _, side in { -1, 1 } do
		makeJaggedTab(
			"CloakFrontSideTip_" .. (if side < 0 then "L" else "R"),
			torso,
			0.44 * s,
			0.36 * s,
			0.12 * s,
			CLOAK_DARK,
			Enum.Material.Fabric,
			CFrame.new(side * 0.44 * s, 0.02 * s, -0.56 * s) * CFrame.Angles(math.rad(4), math.rad(-side * 8), math.rad(side * 10))
		)
	end

	-- 3. Three Articulated Back-Drape Cape Tiers connected edge-to-edge by Motor6Ds (`CloakJoint1..3`):
	--    Negative X rest pitch tilts bottom (-Y) cleanly BACKWARD (+Z) away from torso & legs!
	local tierSpecs = {
		{ name = "CloakSeg1", w = 2.48 * s, h = 1.44 * s, d = 0.14 * s, col = CLOAK_MAIN, restDeg = -7 },
		{ name = "CloakSeg2", w = 2.84 * s, h = 1.50 * s, d = 0.13 * s, col = CLOAK_DARK, restDeg = -4 },
		{ name = "CloakSeg3", w = 3.18 * s, h = 1.28 * s, d = 0.12 * s, col = CLOAK_DEEP, restDeg = -3 },
	}

	local prevPart: BasePart = torso
	for idx, spec in tierSpecs do
		-- Compute exact edge-to-edge Motor6D C0/C1 & world CFrame BEFORE welding folds/teeth onto segPart!
		local c0: CFrame
		local c1: CFrame
		if idx == 1 then
			c0 = CFrame.new(0, 0.86 * s, 0.54 * s) * CFrame.Angles(math.rad(spec.restDeg), 0, 0)
			c1 = CFrame.new(0, spec.h * 0.50, -spec.d * 0.50)
		else
			local prevH = tierSpecs[idx - 1].h
			c0 = CFrame.new(0, -prevH * 0.49, 0) * CFrame.Angles(math.rad(spec.restDeg), 0, 0)
			c1 = CFrame.new(0, spec.h * 0.49, 0)
		end

		local segPart = makePart(spec.name, Vector3.new(spec.w, spec.h, spec.d), spec.col, Enum.Material.Fabric, false)
		segPart.CFrame = prevPart.CFrame * c0 * c1:Inverse()
		segPart.Massless = true
		segPart.CanQuery = false
		segPart.Parent = cloakFolder

		-- Subtle vertical fabric fold ribs on the outer (+Z) face of the cloak
		for fIdx, fx in { -0.34, 0, 0.34 } do
			local fold = makePart(
				spec.name .. "_Fold" .. tostring(fIdx),
				Vector3.new(spec.w * 0.15, spec.h * 0.94, spec.d * 0.70),
				if fIdx == 2 then CLOAK_MAIN else CLOAK_DEEP,
				Enum.Material.Fabric,
				false
			)
			fold.Parent = cloakFolder
			weldPart(segPart, fold, CFrame.new(fx * spec.w, 0, spec.d * 0.42))
		end

		-- Signature tattered / jagged hem on the bottom cape tier
		if idx == 3 then
			local teethCount = 5
			local stepW = spec.w / teethCount
			for tIdx = 1, teethCount do
				local tx = -spec.w * 0.5 + stepW * (tIdx - 0.5)
				local tipH = (if tIdx == 1 or tIdx == teethCount then 0.76 else 0.60) * s
				local tooth = Instance.new("WedgePart")
				tooth.Name = "CloakTooth_" .. tostring(tIdx)
				tooth.Size = Vector3.new(spec.d, tipH, stepW * 0.92)
				tooth.Color = if tIdx % 2 == 0 then CLOAK_DARK else CLOAK_DEEP
				tooth.Material = Enum.Material.Fabric
				tooth.TopSurface = Enum.SurfaceType.Smooth
				tooth.BottomSurface = Enum.SurfaceType.Smooth
				tooth.Parent = cloakFolder
				weldPart(
					segPart,
					tooth,
					CFrame.new(tx, -spec.h * 0.5 - tipH * 0.46, 0) * CFrame.Angles(0, math.rad(90), math.rad(180))
				)
			end
		end

		makeMotor("CloakJoint" .. tostring(idx), prevPart, segPart, c0, c1)
		prevPart = segPart
	end
end

-- Build Proportional 1.35x Remodeled Faceted Old Greatsword mounted strictly AFTER Iron Right Arm (116825315775313)!
-- Reuses the exact unified Pilgrammed low-poly faceted OldGreatsword from MeleeWeaponModels scaled 1.35x
-- with canonical R6 "Handle" Motor6D (-Z forward) and full guard-root -> tip SwordTrail!
local function attachOldGreatsword(model: Model, rightArm: BasePart, s: number): BasePart
	local swordFolder = Instance.new("Folder")
	swordFolder.Name = "OldGreatsword"
	swordFolder.Parent = model

	local gripC0 = CFrame.new(0, -1.0 * s, -0.08 * s)
	local built = MeleeWeaponModels.BuildInto("OldGreatsword", swordFolder, rightArm.CFrame * gripC0, s)
	local handle = built.handle
	local blade = built.blade
	-- Parent SwordBlade directly under Boss model so PlayBladeGlint / SwordTrail lookup finds "SwordBlade" cleanly!
	blade.Parent = model

	-- Canonical R6 Handle Motor6D at bottom of Iron Right Fist (identical to Player & Thief!)
	makeMotor("Handle", rightArm, handle, gripC0, CFrame.identity)
	assert((blade.Position - handle.Position).Magnitude < 10 * s, "BanditKing OldGreatsword blade detached from Handle!")
	return blade
end

-- Build the Complete 1.35x R6 Boss Model (Scavenger + Iron Right Arm + Executioner Hood & Cloak + Old Greatsword!)
local function buildBanditKingModel(spawnCF: CFrame, maxHp: number): (Model, Humanoid, BasePart)
	local s = BOSS_SCALE
	local model = Instance.new("Model")
	model.Name = BOSS_NAME
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1) * s, SKIN_COLOR, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.CFrame = spawnCF
	hrp.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1) * s, SKIN_COLOR, Enum.Material.SmoothPlastic, true)
	torso.CFrame = spawnCF
	torso.Parent = model

	local head = makePart("Head", Vector3.new(2, 1, 1) * s, SKIN_COLOR, Enum.Material.SmoothPlastic, false)
	head.CFrame = spawnCF * CFrame.new(0, 1.5 * s, 0)
	head.Parent = model
	-- Exact Thief Mysterious Head & Face mesh scaled cleanly to 1.35x (no hood accessory!)
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.FileMesh
	headMesh.MeshId = THIEF_FACE_MESH
	headMesh.TextureId = THIEF_FACE_TEX
	headMesh.Scale = Vector3.new(s, s, s)
	headMesh.Parent = head

	local leftArm = makePart("Left Arm", Vector3.new(1, 2, 1) * s, SKIN_COLOR, Enum.Material.SmoothPlastic, false)
	leftArm.CFrame = spawnCF * CFrame.new(-1.5 * s, 0, 0)
	leftArm.Parent = model

	local rightArm = makePart("Right Arm", Vector3.new(1, 2, 1) * s, Color3.fromRGB(60, 62, 68), Enum.Material.Metal, false)
	rightArm.CFrame = spawnCF * CFrame.new(1.5 * s, 0, 0)
	rightArm.Parent = model

	local leftLeg = makePart("Left Leg", Vector3.new(1, 2, 1) * s, SKIN_COLOR, Enum.Material.SmoothPlastic, false)
	leftLeg.CFrame = spawnCF * CFrame.new(-0.5 * s, -2.0 * s, 0)
	leftLeg.Parent = model

	local rightLeg = makePart("Right Leg", Vector3.new(1, 2, 1) * s, SKIN_COLOR, Enum.Material.SmoothPlastic, false)
	rightLeg.CFrame = spawnCF * CFrame.new(0.5 * s, -2.0 * s, 0)
	rightLeg.Parent = model

	-- Canonical Roblox R6 joint rotations (EXACT match to R6EnemyClips / R6Clips / ThiefService so
	-- KeyframePlayer never inverts Torso/Head pitch, roll, or Y/Z translations on the 1.35x rig!)
	local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

	-- Scaled 1.35x Standard R6 Motor6D Joints
	local rootJoint = makeMotor("RootJoint", hrp, torso, R6_ROOT, R6_ROOT)
	makeMotor("Neck", torso, head, CFrame.new(0, 1 * s, 0) * R6_ROOT, CFrame.new(0, -0.5 * s, 0) * R6_ROOT)
	makeMotor("Left Shoulder", torso, leftArm, CFrame.new(-1 * s, 0.5 * s, 0) * R6_L, CFrame.new(0.5 * s, 0.5 * s, 0) * R6_L)
	makeMotor("Right Shoulder", torso, rightArm, CFrame.new(1 * s, 0.5 * s, 0) * R6_R, CFrame.new(-0.5 * s, 0.5 * s, 0) * R6_R)
	makeMotor("Left Hip", torso, leftLeg, CFrame.new(-1 * s, -1 * s, 0) * R6_L, CFrame.new(-0.5 * s, 1 * s, 0) * R6_L)
	makeMotor("Right Hip", torso, rightLeg, CFrame.new(1 * s, -1 * s, 0) * R6_R, CFrame.new(0.5 * s, 1 * s, 0) * R6_R)
	assert(rootJoint.C0.UpVector:Dot(Vector3.new(0, 0, 1)) > 0.99, "BanditKing RootJoint must match canonical R6_ROOT!")

	local bc = Instance.new("BodyColors")
	bc.HeadColor3 = SKIN_COLOR -- clear scavenger skin so fierce classic Face Decal is 100% readable!
	bc.TorsoColor3 = SKIN_COLOR
	bc.LeftArmColor3 = SKIN_COLOR
	bc.RightArmColor3 = Color3.fromRGB(60, 62, 68)
	bc.LeftLegColor3 = SKIN_COLOR
	bc.RightLegColor3 = SKIN_COLOR
	bc.Parent = model

	-- Classic Clothing: Shirt 2466010610 (MUSCLES) + Thief Pants (5109838395)
	local shirt = Instance.new("Shirt")
	shirt.ShirtTemplate = cachedShirtTemplate or SHIRT_TEMPLATE_FALLBACK
	shirt.Parent = model

	local pants = Instance.new("Pants")
	pants.PantsTemplate = cachedPantsTemplate or ("rbxassetid://" .. tostring(PANTS_ASSET_ID))
	pants.Parent = model

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.MaxHealth = maxHp
	hum.Health = maxHp
	hum.WalkSpeed = BOSS_WALK_SPEED
	hum.JumpPower = 0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.BreakJointsOnDeath = false
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum.Parent = model

	-- Clean head decals so Thief Mysterious Head mesh texture renders directly without overlay (no hood for now!)
	for _, oldDecal in head:GetChildren() do
		if oldDecal:IsA("Decal") then
			oldDecal:Destroy()
		end
	end

	-- Attach Bolted Iron Right Arm (116825315775313 — A Rogue's Prosthetic Arm) onto Right Arm!
	if cachedIronArmAcc then
		local armAcc = cachedIronArmAcc:Clone()
		local h = armAcc:FindFirstChild("Handle")
		if h and h:IsA("BasePart") then
			for _, sc in h:GetDescendants() do
				if sc:IsA("BaseScript") then sc:Destroy() end
			end
			h.Size = h.Size * s
			h.Parent = model
			h.Name = "IronRightArmMesh"
			-- Mount centered on Right Arm & rotate 180 deg around Y so outer rivets face outward on Right side!
			weldPart(rightArm, h, CFrame.Angles(0, math.pi, 0))
			rightArm.Transparency = 1
		end
		armAcc:Destroy()
	end

	-- Attach Articulated Back-Only Cloak & Old Greatsword STRICTLY LAST (after Hood & Iron Arm!)
	attachExecutionerCloak(model, torso, s)
	attachOldGreatsword(model, rightArm, s)

	model.PrimaryPart = hrp
	model:SetAttribute("IsBoss", true)
	model:SetAttribute("BossId", BOSS_ID)
	model:SetAttribute("EnemyArchetype", BOSS_ID)
	model:SetAttribute("EnemyDisplayName", BOSS_NAME)
	model:SetAttribute("EnemySizeClass", "Medium")
	model:SetAttribute("EnemyHeavyImmovable", true) -- Heavy Boss stance: parryable & staggerable, NEVER launched skyward by knockback!
	model:SetAttribute("EnemyDefense", BOSS_DEFENSE)
	model:SetAttribute("EnemyMaxPoise", BOSS_POISE_MAX)
	model:SetAttribute("EnemyPoise", BOSS_POISE_MAX)
	model:SetAttribute("EnemyStaggerDuration", BOSS_STAGGER_DURATION)
	model:SetAttribute("EnemyState", "Cutscene")
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphUnparryable", false)
	model:SetAttribute("EnemyTelegraphHeavy", false)
	model:SetAttribute("EnemyTelegraphWindup", 0)
	model:SetAttribute("EnemyTelegraphT", 0)
	model:SetAttribute("BossAnim", "CeilingPlunge")
	model:SetAttribute("BossAnimT", workspace:GetServerTimeNow())

	return model, hum, hrp
end

-- ============================================================================
-- ENCOUNTER & COMBAT STATE MACHINE
-- ============================================================================
type EncounterPhase =
	"Dormant"
	| "CutsceneLookup"
	| "CutscenePlunge"
	| "CutsceneLand"
	| "CutsceneGateSeal"
	| "Combat"
	| "Escaping"
	| "Defeated"

type BarrageSurface = "Floor" | "Wall" | "Ceiling"
type PendingBarrage = {
	id: number,
	surface: BarrageSurface,
	zoneCF: CFrame,
	zoneSize: Vector3,
	kbDir: Vector3,
}

local phase: EncounterPhase = "Dormant"
local phaseStartedAt = 0
local defeatedAt = 0
local escapeLeaped = false
local escapeStartPos = Vector3.zero
local bossModel: Model? = nil
local bossHum: Humanoid? = nil
local bossRoot: BasePart? = nil
local bossMaxHp = BOSS_BASE_HP
local bossPoise = BOSS_POISE_MAX
local lastPoiseHitAt = 0

-- Combat sub-state
type CombatSubState = "Chase" | "Attack" | "Dash" | "ParryRecoil" | "Staggered" | "Recover" | "SummonSton"
type BossDashKind = "SideDashL" | "SideDashR" | "FrontRoll" | "BackRoll"
local combatState: CombatSubState = "Chase"
local subStateUntil = 0
local bossEnraged = false
local enragedSummoned = false
local summonSpawnedMinions = false
local summonStartedAt = 0

-- Summoned "Ston" ULTRAKILL Filth-style armless stone minions (<50% HP, 3 minions once per fight, dies in 2-3 hits!)
type StonMinion = {
	model: Model,
	hum: Humanoid,
	root: BasePart,
	state: "Chase" | "PounceWindup" | "PounceLeap" | "PounceRecover" | "Staggered" | "Dead",
	stateStartedAt: number,
	stateDuration: number,
	stateUntil: number,
	pounceHitDone: boolean,
	atkDir: Vector3,
	deadAt: number,
}
local stonMinions: { StonMinion } = {}

-- Dropped Iron Right Arm Quest Relic (116825315775313) detached when Boss escapes at 0% HP!
local droppedIronArmModel: Model? = nil
local droppedArmPickedBy: { [Player]: boolean } = {}
local slowMoPlayers: { [Player]: boolean } = {}
local activeAtk: BossAttackSpec? = nil
local pendingBarrage: PendingBarrage? = nil
local nextBarrageId = 0
local lastBarrageSurfaceIdx = 0
local attackQueue: { string } = {}
local atkStartedAt = 0
local atkHitDone = false
local atkHitIndex = 0
local atkLungeDone = false
local atkStepBlocked = false
local atkDir = Vector3.new(0, 0, 1)
local heavyCdUntil = 0
local spinLungeCdUntil = 0
local unparryCdUntil = 0
local dashCdUntil = 0
local dashDir = Vector3.new(0, 0, 1)
local dashFaceDir = Vector3.new(0, 0, 1)
local dashSpeed = 42
local activeDashKind: BossDashKind = "FrontRoll"
local activeDashLV: LinearVelocity? = nil
local activeDashAtt: Attachment? = nil
local nextBossMoveCmdAt = 0
local lastBossChasePos = Vector3.zero
local bossChaseStallTime = 0
local activeTarget: Player? = nil
local participants: { [Player]: boolean } = {}
local rng = Random.new()

local function smoothstep01(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function clearBossDashMover()
	if activeDashLV then
		if activeDashLV.Parent then
			activeDashLV:Destroy()
		end
		activeDashLV = nil
	end
	if activeDashAtt then
		if activeDashAtt.Parent then
			activeDashAtt:Destroy()
		end
		activeDashAtt = nil
	end
	-- Safety sweep: destroy any leftover LinearVelocity/BodyVelocity movers on bossRoot so Boss NEVER freezes!
	if bossRoot and bossRoot.Parent then
		for _, ch in bossRoot:GetChildren() do
			if ch:IsA("LinearVelocity") or ch:IsA("BodyVelocity") then
				ch:Destroy()
			end
		end
	end
end

-- Plant Boss firmly on the ground with ZERO horizontal dash/lunge/knockback velocity (never launched/mental on Parry!)
local function stopBossHorizontalMomentum(root: BasePart, hum: Humanoid?)
	clearBossDashMover()
	if hum and hum.Parent then
		hum:MoveTo(root.Position)
	end
	-- Keep downward gravity only (clamp Y <= 0 so collision impulse can never pop Boss into the air!)
	local curY = root.AssemblyLinearVelocity.Y
	root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, curY), 0)
	root.AssemblyAngularVelocity = Vector3.zero
end

local function getArena()
	return BanditMineBuilder.GetArenaSpec()
end

local function isPosInsideArena(pos: Vector3, pad: number?): boolean
	local arena = getArena()
	if pos.Y > arena.ceilingY + 4 or pos.Y < arena.center.Y - 12 then
		return false
	end
	local dx = pos.X - arena.center.X
	local dz = pos.Z - arena.center.Z
	local r = arena.radius + (pad or 0)
	return (dx * dx + dz * dz) <= (r * r) and pos.Z <= (arena.gateZ + 2.0)
end

local function isPosInTriggerZone(pos: Vector3): boolean
	local arena = getArena()
	if pos.Y > arena.ceilingY + 2 or pos.Y < arena.center.Y - 8 then
		return false
	end
	local dx = pos.X - arena.center.X
	local dz = pos.Z - arena.center.Z
	return (dx * dx + dz * dz) <= (arena.triggerRadius * arena.triggerRadius)
end

local function collectAlivePlayersInArena(): { Player }
	local list: { Player } = {}
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if char and hum and hum.Health > 0 and hrp and hrp:IsA("BasePart") then
			if isPosInsideArena(hrp.Position, 2.0) then
				table.insert(list, p)
			end
		end
	end
	return list
end

local function setBossAnim(animName: string, speed: number?)
	if bossModel and bossModel.Parent then
		bossModel:SetAttribute("BossAnim", animName)
		bossModel:SetAttribute("BossAnimSpeed", speed or 1.0)
		bossModel:SetAttribute("BossAnimT", workspace:GetServerTimeNow())
	end
end

local function setBossEnemyState(stName: string)
	if bossModel and bossModel.Parent then
		bossModel:SetAttribute("EnemyState", stName)
	end
end

local function clearBossTelegraph()
	if bossModel and bossModel.Parent then
		bossModel:SetAttribute("EnemyTelegraph", "")
		bossModel:SetAttribute("EnemyTelegraphUnparryable", false)
		bossModel:SetAttribute("EnemyTelegraphHeavy", false)
	end
end

-- Centralized clean transition into Chase: clears all dash movers, restores WalkSpeed & AutoRotate, resets MoveTo timer!
local function enterBossChase(now: number)
	clearBossDashMover()
	activeAtk = nil
	pendingBarrage = nil
	clearBossTelegraph()
	combatState = "Chase"
	nextBossMoveCmdAt = 0
	bossChaseStallTime = 0
	if bossRoot and bossRoot.Parent then
		bossRoot.Anchored = false
		bossRoot.AssemblyLinearVelocity = Vector3.new(0, math.min(0, bossRoot.AssemblyLinearVelocity.Y), 0)
		bossRoot.AssemblyAngularVelocity = Vector3.zero
		lastBossChasePos = bossRoot.Position
	end
	if bossHum and bossHum.Parent then
		bossHum.PlatformStand = false
		bossHum.Sit = false
		bossHum.AutoRotate = true
		bossHum.WalkSpeed = if bossEnraged then (BOSS_WALK_SPEED * 1.12) else BOSS_WALK_SPEED
	end
	setBossEnemyState("Chase")
end

local function faceFlat(root: BasePart, dir: Vector3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude > 1e-4 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
end

local function isTargetInCone(originCF: CFrame, targetPos: Vector3, reach: number, halfAngleDeg: number, heightTol: number): boolean
	local offset = targetPos - originCF.Position
	if math.abs(offset.Y) > heightTol then
		return false
	end
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local dist = flat.Magnitude
	if dist > reach + 1.8 then
		return false
	end
	if halfAngleDeg >= 180 or dist < 1.5 then
		return true
	end
	local look = Vector3.new(originCF.LookVector.X, 0, originCF.LookVector.Z)
	if look.Magnitude < 1e-4 then
		return true
	end
	local cosAng = math.clamp(look.Unit:Dot(flat.Unit), -1, 1)
	return math.deg(math.acos(cosAng)) <= halfAngleDeg
end

local function getOrCreateEnemiesFolder(): Folder
	local existing = workspace:FindFirstChild(EnemyConfig.FolderName)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = EnemyConfig.FolderName
	f.Parent = workspace
	return f
end

local function setArenaPlayersSlowMo(scale: number?)
	if scale and scale < 0.99 then
		for _, p in collectAlivePlayersInArena() do
			slowMoPlayers[p] = true
			p:SetAttribute("BossSlowMoScale", scale)
			local char = p.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if char then
				char:SetAttribute("BossSlowMoScale", scale)
				if hum then
					PlayerSpeed.Apply(p, char, hum)
				end
			end
		end
	else
		for p in slowMoPlayers do
			if p.Parent then
				p:SetAttribute("BossSlowMoScale", nil)
				local char = p.Character
				local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
				if char then
					char:SetAttribute("BossSlowMoScale", nil)
					if hum then
						PlayerSpeed.Apply(p, char, hum)
					end
				end
			end
		end
		table.clear(slowMoPlayers)
	end
end

local function clearAllStonMinions()
	for _, st in stonMinions do
		if st.model and st.model.Parent then
			st.model:Destroy()
		end
	end
	table.clear(stonMinions)
end

local function clearDroppedIronArm()
	if droppedIronArmModel and droppedIronArmModel.Parent then
		droppedIronArmModel:Destroy()
	end
	droppedIronArmModel = nil
	table.clear(droppedArmPickedBy)
end

-- Build armless ULTRAKILL Filth-style stone R6 minion "Ston" (Rock/Slate skin, Face ID 630598, ZERO arms, thin HP = 2-3 hits!)
local function buildStonMinionModel(spawnPos: Vector3, faceDir: Vector3): (Model, Humanoid, BasePart)
	local s = 0.92
	local rockCol = Color3.fromRGB(108, 104, 100)
	local slateCol = Color3.fromRGB(92, 88, 84)
	local spawnCF = CFrame.lookAt(spawnPos, spawnPos + faceDir)

	local model = Instance.new("Model")
	model.Name = "Ston"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1) * s, rockCol, Enum.Material.Rock, false)
	hrp.Transparency = 1
	hrp.CFrame = spawnCF
	hrp.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1) * s, rockCol, Enum.Material.Rock, true)
	torso.CFrame = spawnCF
	torso.Parent = model

	-- Stone Head using Bundle 630598 (Classic Zombie Drakobloxxer) tinted to match cave rock!
	local head = PlayerMinionService.CreateFilthHead(s, rockCol, Enum.Material.Rock, spawnCF * CFrame.new(0, 1.5 * s, 0))
	head.Parent = model

	-- COMPLETELY ARMLESS (no Left Arm, no Right Arm, no Shoulders!)
	local leftLeg = makePart("Left Leg", Vector3.new(1, 2, 1) * s, slateCol, Enum.Material.Slate, false)
	leftLeg.CFrame = spawnCF * CFrame.new(-0.5 * s, -2.0 * s, 0)
	leftLeg.Parent = model

	local rightLeg = makePart("Right Leg", Vector3.new(1, 2, 1) * s, slateCol, Enum.Material.Slate, false)
	rightLeg.CFrame = spawnCF * CFrame.new(0.5 * s, -2.0 * s, 0)
	rightLeg.Parent = model

	local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	makeMotor("RootJoint", hrp, torso, R6_ROOT, R6_ROOT)
	makeMotor("Neck", torso, head, CFrame.new(0, 1 * s, 0) * R6_ROOT, CFrame.new(0, -0.5 * s, 0) * R6_ROOT)
	makeMotor("Left Hip", torso, leftLeg, CFrame.new(-1 * s, -1 * s, 0) * R6_L, CFrame.new(-0.5 * s, 1 * s, 0) * R6_L)
	makeMotor("Right Hip", torso, rightLeg, CFrame.new(1 * s, -1 * s, 0) * R6_R, CFrame.new(0.5 * s, 1 * s, 0) * R6_R)

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	RagdollService.PrepareHumanoid(hum)
	hum.MaxHealth = 45 -- Thin fair minion HP: dies cleanly in 2-3 hits!
	hum.Health = 45
	hum.WalkSpeed = 17.5 -- Fast hunched Filth chase speed!
	hum.JumpPower = 0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	hum.Died:Connect(function()
		model:SetAttribute("EnemyState", "Dead")
		RagdollService.ApplyRagdoll(model, {
			destroyModel = true,
		})
	end)

	model.PrimaryPart = hrp
	model:SetAttribute("EnemyArchetype", "Ston")
	model:SetAttribute("EnemyDisplayName", "Ston")
	model:SetAttribute("EnemySizeClass", "Small")
	model:SetAttribute("EnemyDefense", 0)
	model:SetAttribute("EnemyState", "Chase")
	model:SetAttribute("EnemyAnim", "Filth_Idle")
	model:SetAttribute("EnemyAnimSpeed", 1.0)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	return model, hum, hrp
end

local function setStonAnim(st: StonMinion, animName: string, speed: number, loop: boolean)
	if st.model and st.model.Parent then
		st.model:SetAttribute("EnemyAnim", animName)
		st.model:SetAttribute("EnemyAnimSpeed", speed)
		st.model:SetAttribute("EnemyAnimLoop", loop)
		st.model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	end
end

local function collectAlivePlayerMinionsInArena(): { Model }
	local out: { Model } = {}
	local folder = workspace:FindFirstChild(PlayerMinionService.FolderName)
	if not folder then
		return out
	end
	local arena = getArena()
	for _, ch in folder:GetChildren() do
		if ch:IsA("Model") then
			local hum = ch:FindFirstChildOfClass("Humanoid")
			local hrp = ch:FindFirstChild("HumanoidRootPart")
			if hum and hum.Health > 0 and hrp and hrp:IsA("BasePart") then
				local flatD = Vector3.new(hrp.Position.X - arena.center.X, 0, hrp.Position.Z - arena.center.Z).Magnitude
				if flatD <= arena.radius + 3.0 and math.abs(hrp.Position.Y - arena.center.Y) <= 22.0 then
					table.insert(out, ch)
				end
			end
		end
	end
	return out
end

local function spawnThreeStonMinions(originPos: Vector3)
	clearAllStonMinions()
	local arena = getArena()
	local folder = getOrCreateEnemiesFolder()
	local eruptPositions: { Vector3 } = {}
	local now = os.clock()

	for i = 1, 3 do
		local ang = ((i - 1) / 3) * math.pi * 2 + 0.55
		local rad = 9.5
		local px = originPos.X + math.cos(ang) * rad
		local pz = originPos.Z + math.sin(ang) * rad
		-- Clamp safely inside arena floor
		local rel = Vector3.new(px - arena.center.X, 0, pz - arena.center.Z)
		if rel.Magnitude > arena.radius - 7.5 then
			local cl = arena.center + rel.Unit * (arena.radius - 7.5)
			px, pz = cl.X, cl.Z
		end
		local pos = Vector3.new(px, arena.center.Y + 3.0, pz)
		local fDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local m, hum, hrp = buildStonMinionModel(pos, fDir)
		m.Parent = folder
		pcall(function()
			hrp:SetNetworkOwner(nil)
		end)
		table.insert(eruptPositions, Vector3.new(px, arena.center.Y, pz))
		table.insert(stonMinions, {
			model = m,
			hum = hum,
			root = hrp,
			state = "Chase",
			stateStartedAt = now,
			stateDuration = 0,
			stateUntil = now + 0.35 + (i - 1) * 0.2,
			pounceHitDone = false,
			atkDir = fDir,
			deadAt = 0,
		})
	end

	bossEvent:FireAllClients("StonErupt", { positions = eruptPositions })
end

local STON_POUNCE_RANGE = 18.5
local STON_POUNCE_WINDUP = 0.28
local STON_POUNCE_LEAP = 0.36
local STON_POUNCE_SPEED = 64.0
local STON_POUNCE_MISS_RECOVER = 0.70
local STON_POUNCE_HIT_SETTLE = 0.40

local function stepStonMinions(now: number, dt: number, alivePlayers: { Player }, arenaMinions: { Model })
	local arena = getArena()
	local stepDt = math.min(dt, 0.05)
	local i = 1
	while i <= #stonMinions do
		local st = stonMinions[i]
		if not (st.model and st.model.Parent and st.root and st.root.Parent and st.hum) then
			table.remove(stonMinions, i)
			continue
		end
		if st.hum.Health <= 0 then
			if st.state ~= "Dead" then
				st.state = "Dead"
				st.deadAt = now
				st.model:SetAttribute("EnemyState", "Dead")
				st.hum:MoveTo(st.root.Position)
				RagdollService.ApplyRagdoll(st.model, {
					destroyModel = true,
				})
			end
			table.remove(stonMinions, i)
			continue
		end

		if st.state == "Staggered" then
			st.hum:MoveTo(st.root.Position)
			st.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, st.root.AssemblyLinearVelocity.Y), 0)
			if now >= st.stateUntil then
				st.state = "Chase"
				st.model:SetAttribute("EnemyState", "Chase")
				setStonAnim(st, "Filth_Idle", 1.0, true)
			end
			i += 1
			continue
		end

		-- Find nearest alive player OR player-summoned minion inside arena
		local bestRoot: BasePart? = nil
		local bestDist = math.huge
		for _, p in alivePlayers do
			local char = p.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if hrp and hrp:IsA("BasePart") then
				local d = (hrp.Position - st.root.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestRoot = hrp
				end
			end
		end
		for _, pm in arenaMinions do
			local hrp = pm:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local d = (hrp.Position - st.root.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestRoot = hrp
				end
			end
		end

		-- 1. Pounce Windup (brief feral crouch telegraph before leaping forward!)
		if st.state == "PounceWindup" then
			local elapsed = now - st.stateStartedAt
			st.hum:MoveTo(st.root.Position)
			if elapsed < STON_POUNCE_WINDUP * 0.62 and bestRoot then
				local flat = Vector3.new(bestRoot.Position.X - st.root.Position.X, 0, bestRoot.Position.Z - st.root.Position.Z)
				if flat.Magnitude > 1e-4 then
					st.atkDir = flat.Unit
				end
			end
			faceFlat(st.root, st.atkDir)
			st.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, st.root.AssemblyLinearVelocity.Y), 0)
			if elapsed >= STON_POUNCE_WINDUP then
				st.state = "PounceLeap"
				st.stateStartedAt = now
				st.stateDuration = STON_POUNCE_LEAP
				st.pounceHitDone = false
				st.model:SetAttribute("EnemyState", "Attack")
				setStonAnim(st, "Filth_PounceLeap", 1.12, false)
			end
			i += 1
			continue
		end

		-- 2. Pounce Leap (fast diving bite lunge; parryable by players, grounded miss recovery!)
		if st.state == "PounceLeap" then
			local elapsed = now - st.stateStartedAt
			local u = math.clamp(elapsed / STON_POUNCE_LEAP, 0, 1)
			local stepDist = STON_POUNCE_SPEED * (1.10 - 0.35 * u) * stepDt
			faceFlat(st.root, st.atkDir)

			local cand = st.root.Position + st.atkDir * stepDist
			local rel = Vector3.new(cand.X - arena.center.X, 0, cand.Z - arena.center.Z)
			if rel.Magnitude <= arena.radius - 4.2 then
				local nextPos = Vector3.new(cand.X, arena.center.Y + 2.9, cand.Z)
				st.root.CFrame = CFrame.lookAt(nextPos, nextPos + st.atkDir)
			end
			st.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, st.root.AssemblyLinearVelocity.Y), 0)
			st.root.AssemblyAngularVelocity = Vector3.zero

			if not st.pounceHitDone then
				local biteCenter = st.root.Position + st.atkDir * 1.4
				-- Check players
				for _, p in alivePlayers do
					local char = p.Character
					local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if char and pHrp and pHrp:IsA("BasePart") then
						local off = pHrp.Position - biteCenter
						if math.abs(off.Y) <= 5.2 and Vector3.new(off.X, 0, off.Z).Magnitude <= 4.6 then
							st.pounceHitDone = true
							local outcome = DamageService.ApplyDamage(char, 10, st.model, st.atkDir, 14, false)
							if outcome == "Hit" then
								combatFeedback:FireAllClients("FilthBite", char, pHrp.Position, 1)
							end
							if st.state == "PounceLeap" then
								st.state = "PounceRecover"
								st.stateStartedAt = now
								st.stateDuration = STON_POUNCE_HIT_SETTLE
								st.stateUntil = now + 0.95
								st.model:SetAttribute("EnemyState", "Recover")
								setStonAnim(st, "Filth_Idle", 1.0, true)
							end
							break
						end
					end
				end
				-- Check player-summoned minions
				if not st.pounceHitDone and st.state == "PounceLeap" then
					for _, pm in arenaMinions do
						local mHrp = pm:FindFirstChild("HumanoidRootPart")
						if mHrp and mHrp:IsA("BasePart") then
							local off = mHrp.Position - biteCenter
							if math.abs(off.Y) <= 5.2 and Vector3.new(off.X, 0, off.Z).Magnitude <= 4.6 then
								st.pounceHitDone = true
								local outcome = DamageService.ApplyDamage(pm, 10, st.model, st.atkDir, 14, false)
								if outcome == "Hit" then
									combatFeedback:FireAllClients("FilthBite", pm, mHrp.Position, 1)
								end
								st.state = "PounceRecover"
								st.stateStartedAt = now
								st.stateDuration = STON_POUNCE_HIT_SETTLE
								st.stateUntil = now + 0.95
								st.model:SetAttribute("EnemyState", "Recover")
								setStonAnim(st, "Filth_Idle", 1.0, true)
								break
							end
						end
					end
				end
			end

			if st.state == "PounceLeap" and elapsed >= STON_POUNCE_LEAP then
				st.state = "PounceRecover"
				st.stateStartedAt = now
				st.stateDuration = STON_POUNCE_MISS_RECOVER
				st.stateUntil = now + 1.15
				st.model:SetAttribute("EnemyState", "Recover")
				setStonAnim(st, "Filth_PounceRecover", 1.0, false)
			end
			i += 1
			continue
		end

		-- 3. Pounce Recover (grounded pause on miss / settle on hit)
		if st.state == "PounceRecover" then
			st.hum:MoveTo(st.root.Position)
			st.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, st.root.AssemblyLinearVelocity.Y), 0)
			if (now - st.stateStartedAt) >= st.stateDuration then
				st.state = "Chase"
				st.model:SetAttribute("EnemyState", "Chase")
				setStonAnim(st, "Filth_Idle", 1.0, true)
			end
			i += 1
			continue
		end

		-- 4. Hunched Chase & Pounce Bite!
		if bestRoot then
			local flat = Vector3.new(bestRoot.Position.X - st.root.Position.X, 0, bestRoot.Position.Z - st.root.Position.Z)
			local dist = flat.Magnitude
			local dir = if dist > 1e-4 then flat.Unit else Vector3.new(0, 0, 1)
			faceFlat(st.root, dir)
			if dist <= STON_POUNCE_RANGE and now >= st.stateUntil then
				st.state = "PounceWindup"
				st.stateStartedAt = now
				st.stateDuration = STON_POUNCE_WINDUP
				st.pounceHitDone = false
				st.atkDir = dir
				st.hum:MoveTo(st.root.Position)
				st.model:SetAttribute("EnemyState", "Attack")
				setStonAnim(st, "Filth_PounceWindup", 1.08, false)
			else
				st.hum:MoveTo(bestRoot.Position)
				if st.model:GetAttribute("EnemyAnim") ~= "Filth_Run" then
					setStonAnim(st, "Filth_Run", 1.15, true)
				end
			end
		end
		i += 1
	end
end

-- Spawn the Bandit King's detached Iron Right Arm (116825315775313) on the arena floor as a collectible Quest Relic!
local function spawnDroppedIronArm(dropOrigin: Vector3)
	clearDroppedIronArm()
	local arena = getArena()
	local floorY = arena.center.Y + 0.95
	local startPos = Vector3.new(dropOrigin.X, math.max(floorY + 2.4, dropOrigin.Y), dropOrigin.Z)
	local landCF = CFrame.new(dropOrigin.X, floorY, dropOrigin.Z) * CFrame.Angles(math.rad(86), math.rad(35), math.rad(14))

	local pickupModel = Instance.new("Model")
	pickupModel.Name = "DroppedIronRightArm"

	local armPart: BasePart
	if cachedIronArmAcc then
		local cl = cachedIronArmAcc:Clone()
		local h = cl:FindFirstChild("Handle")
		if h and h:IsA("BasePart") then
			for _, sc in h:GetDescendants() do
				if sc:IsA("BaseScript") or sc:IsA("Weld") or sc:IsA("WeldConstraint") then
					sc:Destroy()
				end
			end
			h.Name = "IronArmRelic"
			h.Size = h.Size * 1.18
			h.Anchored = true
			h.CanCollide = false
			h.CanQuery = true
			h.CanTouch = false
			h.CFrame = CFrame.new(startPos) * CFrame.Angles(math.rad(25), 0, math.rad(15))
			h.Parent = pickupModel
			armPart = h
		else
			armPart = makePart("IronArmRelic", Vector3.new(1.1, 2.3, 1.1), Color3.fromRGB(72, 76, 84), Enum.Material.Metal, false)
			armPart.Anchored = true
			armPart.CFrame = CFrame.new(startPos)
			armPart.Parent = pickupModel
		end
		cl:Destroy()
	else
		armPart = makePart("IronArmRelic", Vector3.new(1.1, 2.3, 1.1), Color3.fromRGB(72, 76, 84), Enum.Material.Metal, false)
		armPart.Anchored = true
		armPart.CFrame = CFrame.new(startPos)
		armPart.Parent = pickupModel
	end

	pickupModel.PrimaryPart = armPart
	pickupModel.Parent = workspace
	droppedIronArmModel = pickupModel

	-- Gentle shimmer glow + soft warm rising sparkles + gold outline Highlight so it gleams cleanly on the stone floor!
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 212, 128)
	light.Brightness = 1.6
	light.Range = 12
	light.Parent = armPart

	local hl = Instance.new("Highlight")
	hl.Name = "RelicGleam"
	hl.FillColor = Color3.fromRGB(255, 218, 120)
	hl.FillTransparency = 0.84
	hl.OutlineColor = Color3.fromRGB(255, 226, 146)
	hl.OutlineTransparency = 0.25
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = pickupModel

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "RelicShimmer"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 186)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(246, 174, 72)),
	})
	sparkles.LightEmission = 0.75
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.16),
		NumberSequenceKeypoint.new(0.5, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Lifetime = NumberRange.new(0.7, 1.2)
	sparkles.Rate = 10
	sparkles.Speed = NumberRange.new(1.2, 2.6)
	sparkles.SpreadAngle = Vector2.new(35, 35)
	sparkles.Parent = armPart

	-- Smooth metallic fall from Boss's leap spot down onto the cavern floor (~0.32s)
	task.spawn(function()
		local t0 = os.clock()
		local dur = 0.32
		while armPart.Parent do
			local u = math.clamp((os.clock() - t0) / dur, 0, 1)
			local fallU = u * u
			local pos = startPos:Lerp(landCF.Position, fallU)
			local rot = CFrame.Angles(math.rad(25 + 61 * u), math.rad(35 * u), math.rad(15 - u))
			armPart.CFrame = CFrame.new(pos) * rot
			if u >= 1 then
				armPart.CFrame = landCF
				bossEvent:FireAllClients("IronArmDropped", { pos = landCF.Position })
				break
			end
			task.wait()
		end
	end)

	-- ProximityPrompt for players to pick up the fallen Iron Right Arm as the Quest Relic!
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickUpIronArmPrompt"
	prompt.ActionText = "Pick Up"
	prompt.ObjectText = "Bandit King's Iron Arm (Quest Relic)"
	prompt.HoldDuration = 0.65
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = armPart

	prompt.Triggered:Connect(function(player: Player)
		if droppedArmPickedBy[player] or not armPart.Parent then
			return
		end
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if not (char and hrp and hrp:IsA("BasePart") and hum and hum.Health > 0) then
			return
		end
		if (hrp.Position - armPart.Position).Magnitude > 16 then
			return
		end
		droppedArmPickedBy[player] = true
		QuestDialogueService.OnIronArmPickedUp(player)
		rewardNotify:FireClient(player, "QuestItem", {
			itemId = "iron_arm_relic",
			itemName = "Bandit King's Iron Arm",
			rarity = "Quest Relic",
		})
		-- If every participant has picked it up (typical solo fight -> immediately!), remove the dropped arm cleanly!
		local anyLeft = false
		for p in participants do
			if p.Parent and not droppedArmPickedBy[p] then
				anyLeft = true
				break
			end
		end
		if not anyLeft then
			clearDroppedIronArm()
		end
	end)
end

local function resetArenaToDormant(broadcastReset: boolean)
	setArenaPlayersSlowMo(nil)
	clearBossDashMover()
	clearAllStonMinions()
	clearDroppedIronArm()
	if bossModel and bossModel.Parent then
		bossModel:Destroy()
	end
	bossModel = nil
	bossHum = nil
	bossRoot = nil
	activeAtk = nil
	pendingBarrage = nil
	activeTarget = nil
	escapeLeaped = false
	bossEnraged = false
	enragedSummoned = false
	summonSpawnedMinions = false
	atkHitIndex = 0
	spinLungeCdUntil = 0
	table.clear(attackQueue)
	table.clear(participants)
	phase = "Dormant"
	combatState = "Chase"
	BanditMineBuilder.SetArenaGateSealed(false)
	BanditMineBuilder.SetCeilingRepairPromptEnabled(false)
	BanditMineBuilder.SetCeilingPatched(false)
	BanditMineBuilder.SetCeilingBreached(false)
	if broadcastReset then
		bossEvent:FireAllClients("FightReset", { bossId = BOSS_ID })
	end
end

-- Wall-safe mobility validation so SideDash / FrontRoll / BackRoll NEVER clip walls or leave arena!
local function canBossDashDirection(root: BasePart, dir: Vector3, dist: number): boolean
	local arena = getArena()
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 1e-4 then
		return false
	end
	local u = flat.Unit
	local endPos = root.Position + u * dist
	local dx = endPos.X - arena.center.X
	local dz = endPos.Z - arena.center.Z
	if (dx * dx + dz * dz) > ((arena.radius - 6.0) ^ 2) then
		return false
	end
	if endPos.Z > (arena.gateZ - 5.5) then
		return false
	end
	-- Keep clear of the raised Throne dais on the far North rim
	if endPos.Z < (arena.center.Z - 38.0) and math.abs(endPos.X - arena.center.X) < 18.0 then
		return false
	end
	local exclude: { Instance } = {}
	if bossModel then
		table.insert(exclude, bossModel)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(root.Position + Vector3.new(0, 1.0, 0), u * dist, rp)
	return hit == nil
end

local function tryStartBossMobility(kind: BossDashKind, moveVec: Vector3, faceVec: Vector3, now: number): boolean
	local root = bossRoot
	local hum = bossHum
	if not (root and hum and bossModel) then
		return false
	end
	local isRoll = (kind == "FrontRoll" or kind == "BackRoll")
	-- Validate arena wall clearance (full player-equivalent travel ~17-19 studs, fallback ~11 studs near perimeter!)
	local fullCheck = if isRoll then 16.0 else 15.0
	local hasFullClear = canBossDashDirection(root, moveVec, fullCheck)
	if not hasFullClear and not canBossDashDirection(root, moveVec, 10.5) then
		return false
	end
	clearBossDashMover()
	local uMove = Vector3.new(moveVec.X, 0, moveVec.Z).Unit
	local uFace = Vector3.new(faceVec.X, 0, faceVec.Z)
	dashDir = uMove
	dashFaceDir = if uFace.Magnitude > 1e-4 then uFace.Unit else uMove
	-- Full-length Boss Roll/SideDash matching player Roll/Dash distance (~16.5-18.0 studs)!
	dashSpeed = if isRoll then 48 else 50
	local dashDur = if hasFullClear then (if isRoll then 0.38 else 0.36) else 0.26
	activeDashKind = kind
	-- Frequent agile Boss mobility cooldown (even snappier when Enraged <50% HP!)
	dashCdUntil = now + (if bossEnraged then rng:NextNumber(1.2, 1.9) else rng:NextNumber(1.6, 2.5))
	combatState = "Dash"
	subStateUntil = now + dashDur
	hum:MoveTo(root.Position)
	root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
	root.AssemblyAngularVelocity = Vector3.zero
	faceFlat(root, dashFaceDir)

	bossModel:SetAttribute("BossDashDir", uMove)
	setBossEnemyState("Dash")
	setBossAnim(kind, 1.0)
	bossEvent:FireAllClients("BossDash", {
		bossModel = bossModel,
		pos = root.Position,
		dir = uMove,
		kind = kind,
	})
	return true
end

-- Helper: try SideDash in preferred direction, falling back to opposite side if near an arena wall!
local function tryStartBossSideDash(dirTo: Vector3, now: number): boolean
	local rightV = Vector3.new(-dirTo.Z, 0, dirTo.X)
	local goR = rng:NextNumber() < 0.5
	local firstKind: BossDashKind = if goR then "SideDashR" else "SideDashL"
	local secondKind: BossDashKind = if goR then "SideDashL" else "SideDashR"
	local firstDir = if goR then rightV else -rightV
	local secondDir = -firstDir
	if tryStartBossMobility(firstKind, firstDir, dirTo, now) then
		return true
	end
	return tryStartBossMobility(secondKind, secondDir, dirTo, now)
end

-- Build Undertale Sans-style flickering red warning lane (Floor / Side Wall / Ceiling) targeting player!
-- When surface == "Wall" (always forced for anti-kiting!), pillars erupt from the arena wall behind/beside
-- the player and blast directly THROUGH the player TOWARD the Boss to shove kiting players back into duel range!
local function buildSansBarrageZone(bossPos: Vector3, targetPos: Vector3, forcedSurface: BarrageSurface?): PendingBarrage
	local arena = getArena()
	nextBarrageId += 1
	local surface: BarrageSurface
	if forcedSurface then
		surface = forcedSurface
	else
		local surfaces: { BarrageSurface } = { "Floor", "Wall", "Ceiling" }
		lastBarrageSurfaceIdx = (lastBarrageSurfaceIdx % #surfaces) + 1
		surface = surfaces[lastBarrageSurfaceIdx]
	end

	-- Clamp target XZ inside safe arena floor
	local toTarget = Vector3.new(targetPos.X - arena.center.X, 0, targetPos.Z - arena.center.Z)
	local clampedPos = targetPos
	if toTarget.Magnitude > arena.radius - 10 then
		local c = arena.center + toTarget.Unit * (arena.radius - 10)
		clampedPos = Vector3.new(c.X, arena.center.Y, c.Z)
	end

	if surface == "Floor" then
		local aim = Vector3.new(clampedPos.X - bossPos.X, 0, clampedPos.Z - bossPos.Z)
		local dir = if aim.Magnitude > 0.5 then aim.Unit else Vector3.new(0, 0, 1)
		-- Place rectangular earthspike lane right across target's standing path!
		local mid = Vector3.new(clampedPos.X, arena.center.Y + 5.0, clampedPos.Z)
		local zoneCF = CFrame.lookAt(mid, mid + dir)
		return {
			id = nextBarrageId,
			surface = "Floor",
			zoneCF = zoneCF,
			zoneSize = Vector3.new(11.5, 10.5, 26.0),
			kbDir = Vector3.new(dir.X, 0.55, dir.Z).Unit,
		}
	elseif surface == "Wall" then
		-- Anti-Kiting Wall Spike: pick the wall behind/beside the player so pillars shoot DIRECTLY toward Boss!
		local awayFromBoss = Vector3.new(clampedPos.X - bossPos.X, 0, clampedPos.Z - bossPos.Z)
		local backRay = if awayFromBoss.Magnitude > 1.0 then awayFromBoss.Unit else Vector3.new(1, 0, 0)
		-- Compute ray intersection from clampedPos along backRay to the circular arena wall (radius - 2.0)
		local relX = clampedPos.X - arena.center.X
		local relZ = clampedPos.Z - arena.center.Z
		local wallR = arena.radius - 2.0
		local bDot = relX * backRay.X + relZ * backRay.Z
		local cVal = (relX * relX + relZ * relZ) - (wallR * wallR)
		local disc = math.max(0, bDot * bDot - cVal)
		local tWall = math.max(4.0, -bDot + math.sqrt(disc))
		local wallEdge = Vector3.new(clampedPos.X + backRay.X * tWall, arena.center.Y + 4.8, clampedPos.Z + backRay.Z * tWall)
		-- If wallEdge lands on the South Gate archway, shift cleanly to the nearest East/West side wall!
		local wallOut = Vector3.new(wallEdge.X - arena.center.X, 0, wallEdge.Z - arena.center.Z)
		if wallOut.Magnitude > 1e-4 and wallOut.Unit.Z > 0.78 then
			local sideOut = Vector3.new(if wallOut.X >= 0 then 0.86 else -0.86, 0, 0.51).Unit
			wallEdge = Vector3.new(arena.center.X + sideOut.X * wallR, arena.center.Y + 4.8, arena.center.Z + sideOut.Z * wallR)
		end

		local toPlayerFromWall = Vector3.new(clampedPos.X - wallEdge.X, 0, clampedPos.Z - wallEdge.Z)
		local shootDir = if toPlayerFromWall.Magnitude > 1.0 then toPlayerFromWall.Unit else -backRay
		local distWallToPlayer = toPlayerFromWall.Magnitude
		local length = math.clamp(distWallToPlayer + 18.0, 28.0, 46.0)
		local mid = wallEdge + shootDir * (length * 0.5)
		local zoneCF = CFrame.lookAt(mid, mid + shootDir)
		local towardBoss = Vector3.new(bossPos.X - clampedPos.X, 0, bossPos.Z - clampedPos.Z)
		local pushDir = if towardBoss.Magnitude > 1e-4 then towardBoss.Unit else shootDir
		return {
			id = nextBarrageId,
			surface = "Wall",
			zoneCF = zoneCF,
			zoneSize = Vector3.new(13.0, 10.5, length),
			kbDir = pushDir,
		}
	else
		-- Ceiling drop barrage: iron-rock stalactite pillars plunge straight down onto target's zone!
		local colHeight = math.max(18.0, arena.ceilingY - arena.center.Y)
		local mid = Vector3.new(clampedPos.X, arena.center.Y + colHeight * 0.5, clampedPos.Z)
		return {
			id = nextBarrageId,
			surface = "Ceiling",
			zoneCF = CFrame.new(mid),
			zoneSize = Vector3.new(14.0, colHeight, 14.0),
			kbDir = Vector3.new(0, -1, 0),
		}
	end
end

local function isPointInZone(zoneCF: CFrame, zoneSize: Vector3, worldPos: Vector3): boolean
	local loc = zoneCF:PointToObjectSpace(worldPos)
	return math.abs(loc.X) <= (zoneSize.X * 0.5 + 1.4)
		and math.abs(loc.Y) <= (zoneSize.Y * 0.5 + 1.8)
		and math.abs(loc.Z) <= (zoneSize.Z * 0.5 + 1.4)
end

local function beginBossCutscene(initialPlayers: { Player }, now: number)
	local arena = getArena()
	phase = "CutsceneLookup"
	phaseStartedAt = now
	table.clear(participants)
	for _, p in initialPlayers do
		participants[p] = true
	end
	activeTarget = initialPlayers[1]

	-- Pilgrammed multiplayer boss scaling: M * 1.284^(P - 1)
	local pCount = math.max(1, #initialPlayers)
	bossMaxHp = math.floor(BOSS_BASE_HP * (1.284 ^ (pCount - 1)) + 0.5)
	bossPoise = BOSS_POISE_MAX
	lastPoiseHitAt = now

	bossEvent:FireAllClients("CutsceneStart", {
		bossId = BOSS_ID,
		bossName = BOSS_NAME,
		subtitle = BOSS_SUBTITLE,
		center = arena.center,
		ceilingY = arena.ceilingY,
		gateZ = arena.gateZ,
	})
end

local function startBossAttackStep(stepId: string, targetRoot: BasePart?, now: number, forcedBarrageSurface: BarrageSurface?): boolean
	local spec = BOSS_ATTACKS[stepId]
	local root = bossRoot
	local hum = bossHum
	if not (spec and root and hum and bossModel) then
		return false
	end

	activeAtk = spec
	atkStartedAt = now
	atkHitDone = false
	atkHitIndex = 0
	atkLungeDone = false
	atkStepBlocked = false
	clearBossDashMover()
	combatState = "Attack"
	setBossEnemyState("Attack")
	hum.AutoRotate = false
	hum:MoveTo(root.Position)

	local cdMult = if bossEnraged then 0.82 else 1.0
	if spec.id == "AdvancingSpinLunge" then
		spinLungeCdUntil = now + spec.duration + spec.cooldown * cdMult
	elseif spec.heavy then
		heavyCdUntil = now + spec.duration + spec.cooldown * cdMult
	end
	if spec.unparryable then
		unparryCdUntil = now + spec.duration + spec.cooldown * cdMult
	end

	if targetRoot then
		local flat = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
		if flat.Magnitude > 1e-4 then
			atkDir = flat.Unit
		end
	else
		atkDir = root.CFrame.LookVector
	end
	faceFlat(root, atkDir)

	bossModel:SetAttribute("EnemyTelegraph", spec.id)
	bossModel:SetAttribute("EnemyTelegraphUnparryable", spec.unparryable)
	bossModel:SetAttribute("EnemyTelegraphHeavy", spec.heavy)
	bossModel:SetAttribute("EnemyTelegraphWindup", spec.windup)
	bossModel:SetAttribute("EnemyTelegraphT", workspace:GetServerTimeNow())
	setBossAnim(spec.id, 1.0)

	if spec.id == "SansBarrage" then
		local tPos = if targetRoot then targetRoot.Position else (root.Position + atkDir * 12)
		local bar = buildSansBarrageZone(root.Position, tPos, forcedBarrageSurface)
		pendingBarrage = bar
		bossEvent:FireAllClients("BarrageTelegraph", {
			id = bar.id,
			surface = bar.surface,
			zoneCF = bar.zoneCF,
			zoneSize = bar.zoneSize,
			telegraphDur = spec.hitTime,
		})
	else
		pendingBarrage = nil
	end
	return true
end

local function enterBossStagger(duration: number, _fromPos: Vector3?, now: number)
	if phase ~= "Combat" or not (bossModel and bossRoot and bossHum) then
		return
	end
	stopBossHorizontalMomentum(bossRoot, bossHum)
	activeAtk = nil
	table.clear(attackQueue)
	clearBossTelegraph()
	combatState = "Staggered"
	subStateUntil = now + duration
	bossPoise = 0
	lastPoiseHitAt = now
	bossModel:SetAttribute("EnemyPoise", 0)
	setBossEnemyState("Staggered")
	setBossAnim("Staggered", 1.0)
	combatFeedback:FireAllClients("Stagger", bossModel, nil, math.floor(duration * 10 + 0.5))
end

local function isGreatswordComboStep(atk: BossAttackSpec?): boolean
	if not atk then
		return false
	end
	return atk.id == "GreatswordCombo1" or atk.id == "GreatswordCombo2" or atk.id == "GreatswordCombo3"
end

local function onBossParried(targetModel: Model, _duration: number, fromPos: Vector3?, isHeavyAttack: boolean?)
	-- Also support parrying summoned "Ston" Filth minions (brief stagger on Parry!)
	for _, st in stonMinions do
		if st.model == targetModel and st.state ~= "Dead" then
			st.state = "Staggered"
			st.stateUntil = os.clock() + 1.15
			st.model:SetAttribute("EnemyState", "Staggered")
			setStonAnim(st, "Filth_Stagger", 1.0, true)
			return
		end
	end
	if targetModel ~= bossModel or phase ~= "Combat" or not (bossModel and bossRoot and bossHum) then
		return
	end
	if combatState == "Staggered" then
		return
	end

	local now = os.clock()
	lastPoiseHitAt = now
	local curAtkId = if activeAtk then activeAtk.id else ""

	-- 1. Advancing Spin Lunge (Multi-Parry):
	--    NEVER stops or auto-staggers mid-spin! Player can chain F -> F -> F -> F across all 4 spins;
	--    each parry deals 0 dmg + drains 20% Poise, and Full Stagger triggers ONLY when Poise Bar hits 0!
	if curAtkId == "AdvancingSpinLunge" then
		bossPoise = math.max(0, bossPoise - BOSS_SPIN_PARRY_POISE)
		bossModel:SetAttribute("EnemyPoise", bossPoise)
		if bossPoise <= 0 then
			enterBossStagger(BOSS_STAGGER_DURATION, fromPos, now)
		end
		return
	end

	-- Immediately kill active dash/step-in velocity on non-spin parry so Boss NEVER flies/mentals!
	stopBossHorizontalMomentum(bossRoot, bossHum)

	-- 2. IronGripOverhead (Yellow Heavy):
	--    Rebalanced: NO automatic Full Stagger! Drains a large 40% chunk of Boss Poise (72 / 180);
	--    Full Stagger triggers ONLY when Poise Bar actually reaches 0!
	if curAtkId == "IronGripOverhead" or isHeavyAttack then
		bossPoise = math.max(0, bossPoise - BOSS_OVERHEAD_PARRY_POISE)
		bossModel:SetAttribute("EnemyPoise", bossPoise)
		if bossPoise <= 0 then
			enterBossStagger(BOSS_STAGGER_DURATION, fromPos, now)
			return
		end
		activeAtk = nil
		table.clear(attackQueue)
		clearBossTelegraph()
		combatState = "ParryRecoil"
		subStateUntil = now + BOSS_PARRY_RECOIL_DURATION
		setBossEnemyState("ParryRecoil")
		setBossAnim("ParryRecoil", 1.0)
		combatFeedback:FireAllClients("ParryRecoil", bossModel, nil, math.floor(BOSS_PARRY_RECOIL_DURATION * 10 + 0.5))
		return
	end

	-- 3. Basic Attack Parry (GreatswordCombo1..3): drain Poise (Full Stagger ONLY when Poise reaches 0!)
	bossPoise = math.max(0, bossPoise - BOSS_BASIC_PARRY_POISE)
	bossModel:SetAttribute("EnemyPoise", bossPoise)
	if bossPoise <= 0 then
		enterBossStagger(BOSS_STAGGER_DURATION, fromPos, now)
		return
	end

	-- Greatsword Combo 1-2-3 Hyperarmor: player gets 0 dmg + Parry VFX/SFX + Poise drain,
	-- while Boss does NOT suffer brief stun and keeps flowing cleanly through Combo 1 -> 2 -> 3!
	if isGreatswordComboStep(activeAtk) then
		atkStepBlocked = true
		return
	end

	activeAtk = nil
	table.clear(attackQueue)
	clearBossTelegraph()
	combatState = "ParryRecoil"
	subStateUntil = now + BOSS_PARRY_RECOIL_DURATION
	setBossEnemyState("ParryRecoil")
	setBossAnim("ParryRecoil", 1.0)
	combatFeedback:FireAllClients("ParryRecoil", bossModel, nil, math.floor(BOSS_PARRY_RECOIL_DURATION * 10 + 0.5))
end

local function finishBossEscapeAndReward()
	if phase ~= "Escaping" then
		return
	end
	local arena = getArena()
	if bossModel and bossModel.Parent then
		bossModel:Destroy()
	end
	bossModel = nil
	bossHum = nil
	bossRoot = nil
	activeAtk = nil
	pendingBarrage = nil
	table.clear(attackQueue)
	phase = "Defeated"
	defeatedAt = os.clock()

	-- Shatter / open the Stone-Iron Arena Gate & activate the Ceiling Repair Station!
	BanditMineBuilder.SetArenaGateSealed(false)
	BanditMineBuilder.SetCeilingRepairPromptEnabled(true)

	-- Collect every participant + anyone alive inside the arena
	for _, p in collectAlivePlayersInArena() do
		participants[p] = true
	end

	-- Immediately grant Gold, EXP, Old Greatsword, Heavyweight Boss Soul, Bestiary & Quest progress!
	for p in participants do
		if p.Parent then
			ProgressionService.GrantReward(p, BOSS_GOLD_REWARD, BOSS_EXP_REWARD, "The Bandit King Driven Off")

			local gotWeapon = CombatService.GrantWeapon(p, BOSS_WEAPON_DROP)
			if gotWeapon then
				rewardNotify:FireClient(p, "WeaponDrop", {
					weaponId = BOSS_WEAPON_DROP,
					weaponName = "Old Greatsword",
					rarity = "Boss Drop",
				})
			end

			SoulService.UnlockSoul(p, BOSS_SOUL_DROP)

			local slot = PlayerDataService.GetActiveSlot(p)
			if slot then
				slot.kills += 1
				if type(slot.bestiary) ~= "table" then
					slot.bestiary = {}
				end
				slot.bestiary[BOSS_ID] = (slot.bestiary[BOSS_ID] or 0) + 1
				p:SetAttribute("Bestiary_" .. BOSS_ID, slot.bestiary[BOSS_ID])
				PlayerDataService.MarkDirty(p)
				PlayerDataService.PushProfileState(p)
			end

			QuestDialogueService.OnBossDefeated(p, BOSS_ID)
		end
	end

	bossEvent:FireAllClients("BossDefeated", {
		bossId = BOSS_ID,
		bossName = BOSS_NAME,
		goldReward = BOSS_GOLD_REWARD,
		expReward = BOSS_EXP_REWARD,
		weaponName = "Old Greatsword",
		soulName = "Heavyweight",
		gatePos = Vector3.new(arena.center.X, arena.center.Y, arena.gateZ),
	})
end

local function beginBossEscape()
	if phase ~= "Combat" then
		return
	end
	setArenaPlayersSlowMo(nil)
	clearBossDashMover()
	clearAllStonMinions()
	local arena = getArena()
	phase = "Escaping"
	phaseStartedAt = os.clock()
	escapeLeaped = false
	activeAtk = nil
	pendingBarrage = nil
	table.clear(attackQueue)
	clearBossTelegraph()

	if bossModel and bossModel.Parent then
		bossModel:SetAttribute("BossDefeatedHpZero", true)
	end
	if bossRoot and bossRoot.Parent then
		bossRoot.Anchored = true
		bossRoot.AssemblyLinearVelocity = Vector3.zero
		escapeStartPos = bossRoot.Position
		if activeTarget and activeTarget.Character then
			local pHrp = activeTarget.Character:FindFirstChild("HumanoidRootPart")
			if pHrp and pHrp:IsA("BasePart") then
				faceFlat(bossRoot, pHrp.Position - bossRoot.Position)
			end
		end
	end
	setBossEnemyState("Escaping")
	setBossAnim("EscapeKneel", 1.0)

	bossEvent:FireAllClients("BossEscaping", {
		bossId = BOSS_ID,
		bossName = BOSS_NAME,
		bossModel = bossModel,
		dialogue = "Heh... keep the scrap. We're not done yet.",
		landPos = escapeStartPos,
		breachPos = Vector3.new(arena.center.X, arena.ceilingY, arena.center.Z),
	})
end

local function onBossDamaged(targetModel: Model, sourceModel: Model?, _amount: number, isHeavy: boolean?)
	if targetModel ~= bossModel or phase ~= "Combat" or not (bossModel and bossHum) then
		return
	end
	local now = os.clock()
	if sourceModel then
		local attacker = Players:GetPlayerFromCharacter(sourceModel)
		if attacker then
			participants[attacker] = true
		end
	end

	if bossHum.Health <= 0.5 then
		beginBossEscape()
		return
	end

	if combatState ~= "Staggered" then
		local poiseDmg = if isHeavy then 20 else 7
		bossPoise = math.max(0, bossPoise - poiseDmg)
		lastPoiseHitAt = now
		bossModel:SetAttribute("EnemyPoise", bossPoise)
		if bossPoise <= 0 then
			enterBossStagger(BOSS_STAGGER_DURATION, nil, now)
			return
		end
	end

	-- Reactive BackRoll or SideDash evade when crowded closely during Chase or Recover (never during Stagger/Attack!)
	if (combatState == "Chase" or combatState == "Recover") and now >= dashCdUntil and bossRoot and sourceModel then
		local srcRoot = sourceModel:FindFirstChild("HumanoidRootPart")
		if srcRoot and srcRoot:IsA("BasePart") then
			local away = Vector3.new(bossRoot.Position.X - srcRoot.Position.X, 0, bossRoot.Position.Z - srcRoot.Position.Z)
			if away.Magnitude <= 10.5 and away.Magnitude > 0.4 and rng:NextNumber() < 0.48 then
				local dirToPlayer = -away.Unit
				if rng:NextNumber() < 0.55 then
					if not tryStartBossMobility("BackRoll", away.Unit, dirToPlayer, now) then
						tryStartBossSideDash(dirToPlayer, now)
					end
				else
					if not tryStartBossSideDash(dirToPlayer, now) then
						tryStartBossMobility("BackRoll", away.Unit, dirToPlayer, now)
					end
				end
			end
		end
	end
end

local function pickBossPattern(now: number, flatDist: number): BossPattern
	local pool: { BossPattern } = {}
	local totalW = 0
	for _, pat in BOSS_PATTERNS do
		if flatDist < pat.minDist or flatDist > pat.maxDist then
			continue
		end
		if pat.usesUnparryable and now < unparryCdUntil then
			continue
		end
		if pat.id == "AdvancingSpin" then
			if now < spinLungeCdUntil then
				continue
			end
		elseif pat.usesHeavy and not pat.usesUnparryable and now < heavyCdUntil then
			continue
		end
		table.insert(pool, pat)
		totalW += pat.weight
	end
	if #pool == 0 then
		return BOSS_PATTERNS[1]
	end
	local roll = rng:NextNumber(0, totalW)
	local acc = 0
	for _, pat in pool do
		acc += pat.weight
		if roll <= acc then
			return pat
		end
	end
	return pool[#pool]
end

local function stepBossCombat(dt: number, now: number)
	local model = bossModel
	local hum = bossHum
	local root = bossRoot
	if not (model and model.Parent and hum and root and root.Parent) then
		resetArenaToDormant(true)
		return
	end
	if hum.Health <= 0.5 then
		beginBossEscape()
		return
	end

	-- Keep Boss strictly inside the expanded circular arena bounds!
	local arena = getArena()
	local fromCenter = Vector3.new(root.Position.X - arena.center.X, 0, root.Position.Z - arena.center.Z)
	if fromCenter.Magnitude > arena.radius - 4.5 then
		local clamped = arena.center + fromCenter.Unit * (arena.radius - 4.5)
		root.CFrame = CFrame.new(clamped.X, root.Position.Y, clamped.Z) * (root.CFrame - root.CFrame.Position)
	end

	-- Check if any alive players remain inside the arena (if everyone died/left -> reset & reopen gate!)
	local alivePlayers = collectAlivePlayersInArena()
	if #alivePlayers == 0 then
		resetArenaToDormant(true)
		return
	end
	for _, p in alivePlayers do
		participants[p] = true
	end

	-- Pick closest alive player OR player-summoned minion inside arena (minions act as real decoys/tanks!)
	local arenaMinions = collectAlivePlayerMinionsInArena()
	local bestPlayer: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = math.huge
	for _, p in alivePlayers do
		local char = p.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			local d = (hrp.Position - root.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestPlayer = p
				bestRoot = hrp
			end
		end
	end
	for _, pm in arenaMinions do
		local hrp = pm:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local d = (hrp.Position - root.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestRoot = hrp
			end
		end
	end
	activeTarget = bestPlayer

	-- Poise regeneration after decay delay (Pilgrammed rule)
	if combatState ~= "Staggered" and bossPoise < BOSS_POISE_MAX and (now - lastPoiseHitAt) >= BOSS_POISE_DECAY_DELAY then
		bossPoise = BOSS_POISE_MAX
		model:SetAttribute("EnemyPoise", bossPoise)
	end

	-- Step any active summoned "Ston" Filth minions alongside Boss!
	if #stonMinions > 0 then
		stepStonMinions(now, dt, alivePlayers, arenaMinions)
	end

	-- 0. HP < 50% One-Time Enrage + Iron-Arm Slam Summoning 3 "Ston" Minions!
	if not enragedSummoned and hum.Health <= hum.MaxHealth * 0.50 and combatState ~= "Staggered" and combatState ~= "SummonSton" then
		enragedSummoned = true
		bossEnraged = true
		summonSpawnedMinions = false
		summonStartedAt = now
		stopBossHorizontalMomentum(root, hum)
		activeAtk = nil
		pendingBarrage = nil
		table.clear(attackQueue)
		clearBossTelegraph()
		combatState = "SummonSton"
		subStateUntil = now + 1.05
		setBossEnemyState("Attack")
		setBossAnim("IronGroundSlam", 1.35)
		bossEvent:FireAllClients("BossEnrageSummon", {
			bossModel = model,
			pos = root.Position,
			dialogue = "Rise, Stons!",
		})
		return
	end

	if combatState == "SummonSton" then
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
		root.AssemblyAngularVelocity = Vector3.zero
		if not summonSpawnedMinions and (now - summonStartedAt) >= 0.52 then
			summonSpawnedMinions = true
			spawnThreeStonMinions(root.Position)
		end
		if now >= subStateUntil then
			enterBossChase(now)
			setBossAnim("Run", 1.0)
		end
		return
	end

	-- 1. Staggered / ParryRecoil / Recover timers (with active post-recovery Boss Dash/Roll decision!)
	if combatState == "Staggered" or combatState == "ParryRecoil" or combatState == "Recover" then
		hum.AutoRotate = false
		if combatState == "Staggered" or combatState == "ParryRecoil" then
			-- Hold Boss grounded & steady in place throughout ParryRecoil / Staggered (zero sliding or flying!)
			local curY = root.AssemblyLinearVelocity.Y
			root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, curY), 0)
			root.AssemblyAngularVelocity = Vector3.zero
		elseif combatState == "Recover" and bestRoot then
			faceFlat(root, bestRoot.Position - root.Position)
		end
		if now >= subStateUntil then
			local wasRecover = (combatState == "Recover")
			if combatState == "Staggered" then
				bossPoise = BOSS_POISE_MAX
				model:SetAttribute("EnemyPoise", bossPoise)
			end
			enterBossChase(now)

			-- Active agile Boss Mobility & Anti-Kiting right after recovery punish window finishes!
			if wasRecover and bestRoot then
				local toT = Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z)
				local d = toT.Magnitude
				local dirTo = if d > 1e-4 then toT.Unit else Vector3.new(0, 0, 1)
				-- Anti-Kiting & Mid-Long Range pressure right after recovery punish window!
				if d >= 10.0 and d <= 28.5 and now >= spinLungeCdUntil and rng:NextNumber() < 0.52 then
					table.clear(attackQueue)
					startBossAttackStep("AdvancingSpinLunge", bestRoot, now)
					return
				end
				if d >= 21.0 and now >= unparryCdUntil then
					table.clear(attackQueue)
					startBossAttackStep("SansBarrage", bestRoot, now, "Wall")
					return
				end
				if now >= dashCdUntil then
					if d <= 10.0 then
						local r = rng:NextNumber()
						if r < 0.50 then
							if tryStartBossMobility("BackRoll", -dirTo, dirTo, now) then
								return
							end
						elseif r < 0.85 then
							if tryStartBossSideDash(dirTo, now) then
								return
							end
						end
					elseif d <= 20.0 then
						local r = rng:NextNumber()
						if r < 0.65 then
							if tryStartBossSideDash(dirTo, now) then
								return
							end
						elseif r < 0.90 then
							if tryStartBossMobility("FrontRoll", dirTo, dirTo, now) then
								return
							end
						end
					elseif d <= 44.0 then
						if tryStartBossMobility("FrontRoll", dirTo, dirTo, now) then
							return
						end
					end
				end
			end

			if bestRoot then
				hum:MoveTo(bestRoot.Position)
				nextBossMoveCmdAt = now + 0.18
				setBossAnim("Run", 1.0)
			else
				setBossAnim("Idle", 1.0)
			end
		end
		return
	end

	-- 2. Boss Mobility: SideDashL, SideDashR, FrontRoll, BackRoll (exact player-equivalent travel ~16.5-18 studs + arena wall safety!)
	if combatState == "Dash" then
		hum.AutoRotate = false
		local rem = math.max(0, subStateUntil - now)
		local easeOut = if rem < 0.06 then math.clamp(rem / 0.06, 0.55, 1.0) else 1.0
		local stepDist = dashSpeed * easeOut * math.min(dt, 0.05)
		if now >= subStateUntil or not canBossDashDirection(root, dashDir, stepDist + 2.6) then
			enterBossChase(now)
			if activeDashKind == "FrontRoll" and bestRoot and bestDist <= 16.5 then
				table.clear(attackQueue)
				table.insert(attackQueue, "GreatswordCombo2")
				table.insert(attackQueue, "GreatswordCombo3")
				startBossAttackStep("GreatswordCombo1", bestRoot, now)
			elseif (activeDashKind == "SideDashL" or activeDashKind == "SideDashR") and bestRoot and bestDist <= 17.5 then
				local pat = pickBossPattern(now, bestDist)
				table.clear(attackQueue)
				for i = 2, #pat.steps do
					table.insert(attackQueue, pat.steps[i])
				end
				startBossAttackStep(pat.steps[1], bestRoot, now)
			elseif bestRoot then
				hum:MoveTo(bestRoot.Position)
				nextBossMoveCmdAt = now + 0.18
				setBossAnim("Run", 1.0)
			else
				setBossAnim("Idle", 1.0)
			end
		else
			local nextPos = root.Position + dashDir * stepDist
			root.CFrame = CFrame.lookAt(nextPos, nextPos + dashFaceDir)
			root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
			root.AssemblyAngularVelocity = Vector3.zero
		end
		return
	end

	-- 3. Active Attack execution
	if combatState == "Attack" and activeAtk then
		local spec = activeAtk
		local elapsed = now - atkStartedAt
		if elapsed < spec.windup * 0.62 and bestRoot then
			local flat = Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z)
			if flat.Magnitude > 1e-4 then
				atkDir = flat.Unit
			end
		end
		faceFlat(root, atkDir)

		-- 3A. Advancing Spin Lunge: gradual Ease-In -> Fast Peak -> Ease-Out forward advance with gentle homing & wall safety!
		if spec.id == "AdvancingSpinLunge" then
			local spinStart = 0.46
			local spinEnd = spec.duration - 0.10
			if elapsed >= spinStart and elapsed <= spinEnd then
				if bestRoot then
					local toT = Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z)
					local flatD = toT.Magnitude
					if flatD > 1.2 then
						local desired = toT.Unit
						local steered = atkDir:Lerp(desired, math.clamp(dt * 4.2, 0, 0.30))
						if steered.Magnitude > 1e-4 then
							atkDir = steered.Unit
						end
					end
					if flatD > 3.8 then
						local u = math.clamp((elapsed - spinStart) / math.max(0.1, spinEnd - spinStart), 0, 1)
						-- Smooth Ease-In (0..0.24) -> Fast Cruising Peak (0.24..0.72) -> Ease-Out (0.72..1.0)!
						local velEnv: number
						if u < 0.24 then
							velEnv = smoothstep01(u / 0.24)
						elseif u <= 0.72 then
							velEnv = 1.0
						else
							velEnv = 1.0 - smoothstep01((u - 0.72) / 0.28)
						end
						local stepVel = (spec.lungeSpeed * 1.18) * velEnv
						local stepDist = math.min(stepVel * math.min(dt, 0.05), math.max(0, flatD - 3.6))
						if stepDist > 1e-3 and canBossDashDirection(root, atkDir, stepDist + 2.6) then
							local nextPos = root.Position + atkDir * stepDist
							root.CFrame = CFrame.lookAt(nextPos, nextPos + atkDir)
							root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
							root.AssemblyAngularVelocity = Vector3.zero
						end
					else
						root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
						root.AssemblyAngularVelocity = Vector3.zero
					end
				end
			else
				root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
				root.AssemblyAngularVelocity = Vector3.zero
			end
		-- 3B. Aggressive extended forward step-in on EVERY Greatsword Combo 1 -> 2 -> 3 slash!
		-- Kinematic server step (~9-11.5 studs open floor) — zero Humanoid braking loss, safe wall/body braking, zero parry launch!
		elseif isGreatswordComboStep(spec) then
			local stepStart = math.max(0.08, spec.windup - 0.22)
			local stepEnd = spec.hitTime + 0.06
			local distToBest = if bestRoot
				then Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z).Magnitude
				else 14.0
			if not atkStepBlocked and elapsed >= stepStart and elapsed <= stepEnd and distToBest > 4.2 then
				local u = math.clamp((elapsed - stepStart) / math.max(0.05, stepEnd - stepStart), 0, 1)
				local stepVel = spec.lungeSpeed * (math.sin(math.pi * u) ^ 0.70)
				local stepDist = math.min(stepVel * math.min(dt, 0.05), math.max(0, distToBest - 4.0))
				if stepDist > 1e-3 and canBossDashDirection(root, atkDir, stepDist + 2.6) then
					local nextPos = root.Position + atkDir * stepDist
					root.CFrame = CFrame.lookAt(nextPos, nextPos + atkDir)
					root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
					root.AssemblyAngularVelocity = Vector3.zero
				end
			end
		elseif not atkLungeDone and elapsed >= math.max(0, spec.windup - 0.04) then
			atkLungeDone = true
			if spec.lungeSpeed > 0 and canBossDashDirection(root, atkDir, 6.0) then
				root.AssemblyLinearVelocity = atkDir * spec.lungeSpeed + Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
			end
		end

		if spec.hitTimes and #spec.hitTimes > 0 then
			-- Multi-hit rhythmic execution (AdvancingSpinLunge: 4 consecutive multi-parryable spin slashes!)
			local totalHits = #spec.hitTimes
			while atkHitIndex < totalHits do
				local nextIdx = atkHitIndex + 1
				if elapsed < spec.hitTimes[nextIdx] then
					break
				end
				atkHitIndex = nextIdx
				if nextIdx == 1 then
					clearBossTelegraph()
				end
				bossEvent:FireAllClients("BossSpinPulse", {
					bossModel = model,
					pos = root.Position,
					dir = atkDir,
					spinIndex = nextIdx,
				})
				local originCF = CFrame.lookAt(root.Position, root.Position + atkDir)
				for _, p in alivePlayers do
					local char = p.Character
					local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if char and pHrp and pHrp:IsA("BasePart") then
						if isTargetInCone(originCF, pHrp.Position, spec.reach, spec.halfAngleDeg, spec.heightTol) then
							local rad = Vector3.new(pHrp.Position.X - root.Position.X, 0, pHrp.Position.Z - root.Position.Z)
							local kb = if rad.Magnitude > 1e-4 then rad.Unit else atkDir
							DamageService.ApplyDamage(
								char,
								spec.damage,
								model,
								kb,
								spec.knockback,
								spec.heavy,
								nil,
								nil,
								spec.unparryable,
								spec.blockable
							)
							if combatState ~= "Attack" or phase ~= "Combat" then
								return
							end
						end
					end
				end
				for _, pm in arenaMinions do
					local mHrp = pm:FindFirstChild("HumanoidRootPart")
					if mHrp and mHrp:IsA("BasePart") and isTargetInCone(originCF, mHrp.Position, spec.reach, spec.halfAngleDeg, spec.heightTol) then
						local rad = Vector3.new(mHrp.Position.X - root.Position.X, 0, mHrp.Position.Z - root.Position.Z)
						local kb = if rad.Magnitude > 1e-4 then rad.Unit else atkDir
						DamageService.ApplyDamage(pm, spec.damage, model, kb, spec.knockback, spec.heavy)
					end
				end
			end
		elseif not atkHitDone and elapsed >= spec.hitTime then
			atkHitDone = true
			clearBossTelegraph()

			if spec.id == "SansBarrage" and pendingBarrage then
				local bar = pendingBarrage
				pendingBarrage = nil
				bossEvent:FireAllClients("BarrageStrike", {
					id = bar.id,
					surface = bar.surface,
					zoneCF = bar.zoneCF,
					zoneSize = bar.zoneSize,
				})
				for _, p in alivePlayers do
					local char = p.Character
					local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if char and pHrp and pHrp:IsA("BasePart") then
						if isPointInZone(bar.zoneCF, bar.zoneSize, pHrp.Position) then
							-- Anti-Kiting Wall Spike: shove hit player DIRECTLY toward the Boss to pull them back into duel range!
							local hitKbDir = bar.kbDir
							local hitKbPower = spec.knockback
							if bar.surface == "Wall" then
								local towardBoss = Vector3.new(root.Position.X - pHrp.Position.X, 0, root.Position.Z - pHrp.Position.Z)
								if towardBoss.Magnitude > 1e-4 then
									hitKbDir = towardBoss.Unit
								end
								hitKbPower = 54
							end
							-- UNPARRYABLE (pierces Parry) YET BLOCKABLE (holding F reduces damage cleanly!)
							DamageService.ApplyDamage(
								char,
								spec.damage,
								model,
								hitKbDir,
								hitKbPower,
								true,
								nil,
								nil,
								true,
								true
							)
							if combatState ~= "Attack" or phase ~= "Combat" then
								return
							end
						end
					end
				end
				for _, pm in arenaMinions do
					local mHrp = pm:FindFirstChild("HumanoidRootPart")
					if mHrp and mHrp:IsA("BasePart") and isPointInZone(bar.zoneCF, bar.zoneSize, mHrp.Position) then
						DamageService.ApplyDamage(pm, spec.damage, model, bar.kbDir, spec.knockback, true)
					end
				end
			else
				if spec.id == "IronGroundSlam" then
					combatFeedback:FireAllClients("GolemSlam", model, root.Position, math.floor(spec.reach * 10 + 0.5))
				elseif spec.id == "IronGripOverhead" then
					combatFeedback:FireAllClients("GolemSwipe", model, root.Position + atkDir * 6.0, 1)
				end
				local originCF = CFrame.lookAt(root.Position, root.Position + atkDir)
				for _, p in alivePlayers do
					local char = p.Character
					local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if char and pHrp and pHrp:IsA("BasePart") then
						if isTargetInCone(originCF, pHrp.Position, spec.reach, spec.halfAngleDeg, spec.heightTol) then
							local kb = atkDir
							if spec.halfAngleDeg >= 180 then
								local rad = Vector3.new(pHrp.Position.X - root.Position.X, 0, pHrp.Position.Z - root.Position.Z)
								if rad.Magnitude > 1e-4 then
									kb = rad.Unit
								end
							end
							DamageService.ApplyDamage(
								char,
								spec.damage,
								model,
								kb,
								spec.knockback,
								spec.heavy,
								nil,
								nil,
								spec.unparryable,
								spec.blockable
							)
							if combatState ~= "Attack" or phase ~= "Combat" then
								return
							end
						end
					end
				end
				for _, pm in arenaMinions do
					local mHrp = pm:FindFirstChild("HumanoidRootPart")
					if mHrp and mHrp:IsA("BasePart") and isTargetInCone(originCF, mHrp.Position, spec.reach, spec.halfAngleDeg, spec.heightTol) then
						local kb = atkDir
						if spec.halfAngleDeg >= 180 then
							local rad = Vector3.new(mHrp.Position.X - root.Position.X, 0, mHrp.Position.Z - root.Position.Z)
							if rad.Magnitude > 1e-4 then
								kb = rad.Unit
							end
						end
						DamageService.ApplyDamage(pm, spec.damage, model, kb, spec.knockback, spec.heavy)
					end
				end
			end
		end

		if elapsed >= spec.duration then
			clearBossDashMover()
			local nextStep = if #attackQueue > 0 then table.remove(attackQueue, 1) else nil
			if nextStep and bestRoot and bestDist <= 22.0 then
				startBossAttackStep(nextStep, bestRoot, now)
				return
			end
			local wasSpinLunge = (spec.id == "AdvancingSpinLunge")
			table.clear(attackQueue)
			activeAtk = nil
			pendingBarrage = nil
			-- Recovery punish window: always ~1.22-1.40s after AdvancingSpinLunge (slightly tighter on normal moves when Enraged)
			combatState = "Recover"
			subStateUntil = now
				+ (if wasSpinLunge
					then rng:NextNumber(1.22, 1.40)
					elseif bossEnraged then rng:NextNumber(0.88, 1.10)
					else rng:NextNumber(1.15, 1.40))
			setBossEnemyState("Recover")
			setBossAnim("Idle", 1.0)
		end
		return
	end

	-- 4. Chase, Mobility & Pattern Selection
	if bestRoot then
		local toTarget = Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z)
		local flatDist = toTarget.Magnitude
		local dirTo = if flatDist > 1e-4 then toTarget.Unit else Vector3.new(0, 0, 1)

		if flatDist >= 10.0 and flatDist <= 28.5 and now >= spinLungeCdUntil and rng:NextNumber() < 0.62 then
			-- Mid-long range Advancing Spin Lunge (anti-outrun 4-spin Multi-Parry skill!)
			table.clear(attackQueue)
			startBossAttackStep("AdvancingSpinLunge", bestRoot, now)
			return
		elseif flatDist <= 15.5 then
			-- Frequent agile SideDash flank or close BackRoll reposition before opening melee combo!
			if now >= dashCdUntil then
				if flatDist >= 6.5 and rng:NextNumber() < 0.48 then
					if tryStartBossSideDash(dirTo, now) then
						return
					end
				elseif flatDist < 6.5 and rng:NextNumber() < 0.22 then
					if tryStartBossMobility("BackRoll", -dirTo, dirTo, now) then
						return
					end
				end
			end
			local pat = pickBossPattern(now, flatDist)
			table.clear(attackQueue)
			for i = 2, #pat.steps do
				table.insert(attackQueue, pat.steps[i])
			end
			startBossAttackStep(pat.steps[1], bestRoot, now)
			return
		elseif flatDist >= 21.0 and now >= unparryCdUntil then
			-- ANTI-KITING WALL SPIKE PRIORITY: player too far (> 21 studs) -> shoot Wall Spike from behind/beside player pushing them straight toward Boss!
			table.clear(attackQueue)
			startBossAttackStep("SansBarrage", bestRoot, now, "Wall")
			return
		elseif flatDist > 15.5 and flatDist <= 46.0 and now >= dashCdUntil then
			-- Full-length FrontRoll gap-closer (or occasional SideDash cut-in at mid-range!)
			if flatDist < 22.0 and rng:NextNumber() < 0.30 then
				if tryStartBossSideDash(dirTo, now) then
					return
				end
			end
			if tryStartBossMobility("FrontRoll", dirTo, dirTo, now) then
				return
			end
		elseif flatDist > 15.5 and flatDist < 21.0 and now >= unparryCdUntil and rng:NextNumber() < 0.06 then
			table.clear(attackQueue)
			startBossAttackStep("SansBarrage", bestRoot, now)
			return
		end

		-- 4. Active Chase (NEVER AFK!): ensure movers cleared, WalkSpeed & AutoRotate active, and periodic MoveTo!
		if activeDashLV ~= nil then
			clearBossDashMover()
		end
		if root.Anchored then
			root.Anchored = false
		end
		if hum.PlatformStand then
			hum.PlatformStand = false
		end
		if not hum.AutoRotate then
			hum.AutoRotate = true
		end
		local chaseSpd = if bossEnraged then (BOSS_WALK_SPEED * 1.12) else BOSS_WALK_SPEED
		if math.abs(hum.WalkSpeed - chaseSpd) > 0.2 then
			hum.WalkSpeed = chaseSpd
		end

		if now >= nextBossMoveCmdAt then
			nextBossMoveCmdAt = now + 0.20
			hum:MoveTo(bestRoot.Position)
		end

		-- Anti-stall safeguard: if Boss hasn't displaced >0.4 studs while chasing (>6.5 studs away), kick MoveTo + forward velocity cleanly!
		if flatDist > 6.5 then
			local moved = Vector3.new(root.Position.X - lastBossChasePos.X, 0, root.Position.Z - lastBossChasePos.Z).Magnitude
			if moved >= 0.45 then
				lastBossChasePos = root.Position
				bossChaseStallTime = 0
			else
				bossChaseStallTime += math.min(dt, 0.05)
				if bossChaseStallTime >= 0.45 then
					bossChaseStallTime = 0
					lastBossChasePos = root.Position
					clearBossDashMover()
					hum:MoveTo(bestRoot.Position)
					nextBossMoveCmdAt = now + 0.18
					local curY = root.AssemblyLinearVelocity.Y
					root.AssemblyLinearVelocity = Vector3.new(dirTo.X * chaseSpd * 0.85, math.min(0, curY), dirTo.Z * chaseSpd * 0.85)
				end
			end
		else
			bossChaseStallTime = 0
			lastBossChasePos = root.Position
		end

		if model:GetAttribute("BossAnim") ~= "Run" then
			setBossAnim("Run", 1.0)
		end
	end
end

local started = false

function BanditKingBossService.Start()
	if started then
		return
	end
	started = true
	onBossAssetsLoaded = function()
		task.defer(function()
			local previews = ReplicatedStorage:FindFirstChild("BestiaryPreviews")
			if not previews then
				local f = Instance.new("Folder")
				f.Name = "BestiaryPreviews"
				f.Parent = ReplicatedStorage
				previews = f
			end
			if previews and not previews:FindFirstChild(BOSS_ID) then
				local previewModel, _, _ = buildBanditKingModel(CFrame.identity, BOSS_BASE_HP)
				previewModel.Name = BOSS_ID
				previewModel.Parent = previews
			end
		end)
	end
	preloadBossCatalogAssets()

	DamageService.RegisterStaggerHandler(onBossParried)
	DamageService.RegisterDamageDealtHandler(onBossDamaged)

	-- Ensure arena starts completely empty, gate open, ceiling intact
	BanditMineBuilder.SetArenaGateSealed(false)
	BanditMineBuilder.SetCeilingBreached(false)

	local lastScanAt = 0

	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		local arena = getArena()

		if phase == "Dormant" then
			if now - lastScanAt < 0.20 then
				return
			end
			lastScanAt = now
			local inArena = collectAlivePlayersInArena()
			if #inArena == 0 then
				return
			end
			for _, p in inArena do
				local char = p.Character
				local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") and isPosInTriggerZone(hrp.Position) then
					beginBossCutscene(inArena, now)
					return
				end
			end
		elseif phase == "CutsceneLookup" then
			if now - phaseStartedAt >= 0.42 then
				-- V2 ULTRAKILL CEILING BREACH + BRIEF SLOW-MO (~0.62s) FOR BOTH BOSS AND PLAYER (NO CAMERA TAKEOVER!)
				phase = "CutscenePlunge"
				phaseStartedAt = now
				BanditMineBuilder.SetCeilingBreached(true)
				setArenaPlayersSlowMo(0.28)

				local breachPos = Vector3.new(arena.center.X, arena.ceilingY + 5.5, arena.center.Z)
				local faceDir = Vector3.new(0, 0, 1) -- face South toward entering player!
				local m, hum, hrp = buildBanditKingModel(CFrame.lookAt(breachPos, breachPos + faceDir), bossMaxHp)
				hrp.Anchored = true
				m.Parent = getOrCreateEnemiesFolder()
				bossModel = m
				bossHum = hum
				bossRoot = hrp
				hum:GetPropertyChangedSignal("Health"):Connect(function()
					if phase == "Combat" and hum.Health <= 0.5 then
						beginBossEscape()
					end
				end)

				bossEvent:FireAllClients("CeilingBreach", {
					bossId = BOSS_ID,
					bossModel = m,
					breachPos = Vector3.new(arena.center.X, arena.ceilingY, arena.center.Z),
					landPos = arena.center,
					slowMoDur = 0.62,
				})
			end
		elseif phase == "CutscenePlunge" then
			local u = math.clamp((now - phaseStartedAt) / 0.62, 0, 1)
			-- V2 ULTRAKILL plunge timing: explosive smash through ceiling -> crisp slow-mo mid-air hang -> sudden 100% impact snap!
			local slowCurve: number
			if u < 0.22 then
				slowCurve = (u / 0.22) * 0.36
			elseif u < 0.78 then
				slowCurve = 0.36 + ((u - 0.22) / 0.56) * 0.24
			else
				local snap = (u - 0.78) / 0.22
				slowCurve = 0.60 + (snap * snap) * 0.40
			end
			if bossRoot and bossRoot.Parent then
				local startY = arena.ceilingY + 5.5
				local landY = arena.center.Y + 4.05
				local y = startY + (landY - startY) * slowCurve
				local faceZ = 1
				if activeTarget and activeTarget.Character then
					local pHrp = activeTarget.Character:FindFirstChild("HumanoidRootPart")
					if pHrp and pHrp:IsA("BasePart") then
						local look = Vector3.new(pHrp.Position.X - arena.center.X, 0, pHrp.Position.Z - arena.center.Z)
						if look.Magnitude > 0.5 then
							bossRoot.CFrame = CFrame.lookAt(Vector3.new(arena.center.X, y, arena.center.Z), Vector3.new(arena.center.X, y, arena.center.Z) + look.Unit)
							faceZ = 0
						end
					end
				end
				if faceZ == 1 then
					bossRoot.CFrame = CFrame.lookAt(Vector3.new(arena.center.X, y, arena.center.Z), Vector3.new(arena.center.X, y, arena.center.Z + 1))
				end
			end

			if u >= 1 then
				-- INSTANT SNAP BACK TO 100% SPEED FOR BOTH BOSS & PLAYER ON IMPACT!
				setArenaPlayersSlowMo(nil)
				phase = "CutsceneLand"
				phaseStartedAt = now
				setBossAnim("HeroLand", 1.0)
				bossEvent:FireAllClients("BossLand", {
					bossId = BOSS_ID,
					bossModel = bossModel,
					landPos = arena.center,
					dialogue = "Looking for this?",
				})
			end
		elseif phase == "CutsceneLand" then
			if now - phaseStartedAt >= 1.25 then
				-- Boss uses his Iron Right Arm to slam the Stone & Iron Arena Gate shut!
				phase = "CutsceneGateSeal"
				phaseStartedAt = now
				setBossAnim("GateSealSlam", 1.0)
				BanditMineBuilder.SetArenaGateSealed(true)
				bossEvent:FireAllClients("GateSeal", {
					bossId = BOSS_ID,
					bossModel = bossModel,
					gatePos = Vector3.new(arena.center.X, arena.center.Y, arena.gateZ),
				})
			end
		elseif phase == "CutsceneGateSeal" then
			if now - phaseStartedAt >= 0.68 then
				-- Fight Begins! Unanchor Boss, take Server network ownership, enter Chase cleanly, enable Boss HUD & Music!
				phase = "Combat"
				phaseStartedAt = now
				if bossRoot and bossRoot.Parent then
					bossRoot.Anchored = false
					pcall(function()
						bossRoot:SetNetworkOwner(nil)
					end)
				end
				enterBossChase(now)
				setBossAnim("Run", 1.0)
				bossEvent:FireAllClients("FightStart", {
					bossId = BOSS_ID,
					bossModel = bossModel,
					bossName = BOSS_NAME,
					subtitle = BOSS_SUBTITLE,
					maxHp = bossMaxHp,
					hp = if bossHum then bossHum.Health else bossMaxHp,
					maxPoise = BOSS_POISE_MAX,
					poise = bossPoise,
				})
			end
		elseif phase == "Combat" then
			stepBossCombat(dt, now)
		elseif phase == "Escaping" then
			local elapsed = now - phaseStartedAt
			if elapsed >= 1.30 and not escapeLeaped then
				escapeLeaped = true
				setBossAnim("EscapeJump", 1.0)
				if bossRoot and bossRoot.Parent then
					escapeStartPos = bossRoot.Position
				end
				-- Detach Iron Right Arm (116825315775313) from Boss & drop it to the arena floor as a collectible Quest Relic!
				if bossModel and bossModel.Parent then
					local ironMesh = bossModel:FindFirstChild("IronRightArmMesh")
					if ironMesh then
						ironMesh:Destroy()
					end
					local rArm = bossModel:FindFirstChild("Right Arm")
					if rArm and rArm:IsA("BasePart") then
						rArm.Transparency = 0
					end
				end
				spawnDroppedIronArm(escapeStartPos)
				bossEvent:FireAllClients("BossEscapeLeap", {
					bossModel = bossModel,
					fromPos = escapeStartPos,
					breachPos = Vector3.new(arena.center.X, arena.ceilingY, arena.center.Z),
				})
			end
			if escapeLeaped and bossRoot and bossRoot.Parent then
				local u = math.clamp((elapsed - 1.30) / 0.62, 0, 1)
				local easeUp = u * u * (2.2 - 1.2 * u)
				local goalPos = Vector3.new(arena.center.X, arena.ceilingY + 18.0, arena.center.Z)
				local p = escapeStartPos:Lerp(goalPos, easeUp)
				bossRoot.CFrame = CFrame.new(p) * (bossRoot.CFrame - bossRoot.CFrame.Position)
			end
			if elapsed >= 1.94 then
				finishBossEscapeAndReward()
			end
		elseif phase == "Defeated" then
			local elapsed = now - defeatedAt
			-- Only reset arena once all players leave (so players have peaceful time to patch the ceiling hole!)
			if elapsed >= BOSS_RESPAWN_COOLDOWN and #collectAlivePlayersInArena() == 0 then
				resetArenaToDormant(false)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		participants[player] = nil
		slowMoPlayers[player] = nil
		droppedArmPickedBy[player] = nil
	end)
end

return BanditKingBossService
