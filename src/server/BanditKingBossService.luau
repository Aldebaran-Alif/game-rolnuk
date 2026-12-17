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
local Net = require(Shared:WaitForChild("Net"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local QuestDialogueService = require(script.Parent:WaitForChild("QuestDialogueService"))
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
local BOSS_BASIC_PARRY_POISE = 36
local BOSS_STAGGER_DURATION = 2.8
local BOSS_PARRY_RECOIL_DURATION = 1.15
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
--   1. 3-Hit Greatsword Combo (Right -> Left -> Right), each swing with forward dash lunge (Parryable)
--   2. Iron-Grip Overhead Cleave (4-pt Yellow Flash -> Parry = Full Stagger!)
--   3. Sans-Style Earthspike / Iron Pillar / Rock Barrage (Floor / Wall / Ceiling flickering red warning -> Unparryable YET Blockable!)
--   4. Close-Range Iron Ground Slam (Red Eye Flare Unparryable, NOT blockable, ZERO ground ring!)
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
		lungeSpeed = 22,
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
		lungeSpeed = 24,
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
		lungeSpeed = 26,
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
		windup = 0.74, -- 4-pt Yellow Flash + Yellow Highlight (Parry -> Full Stagger!)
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
		cooldown = 6.2,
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

-- Build Proportional 1.35x Rugged Old Greatsword mounted strictly AFTER Iron Right Arm (116825315775313)!
-- Uses canonical R6 "Handle" Motor6D (Part0 = Right Arm, Part1 = Handle, -Z forward) so KeyframePlayer
-- & R6BossClips animate every swing cleanly with glowing SwordTrail ribbon!
local function attachOldGreatsword(model: Model, rightArm: BasePart, s: number): BasePart
	local swordFolder = Instance.new("Folder")
	swordFolder.Name = "OldGreatsword"
	swordFolder.Parent = model

	-- Leather-wrapped long two-handed grip (named "Handle" so KeyframePlayer automatically drives wrist pose!)
	-- CRITICAL: Position Handle at exact Right Arm grip world CFrame BEFORE creating any WeldConstraints
	-- so Roblox NEVER locks child blade/guard welds 700+ studs away at world origin!
	local gripC0 = CFrame.new(0, -1.0 * s, -0.08 * s)
	local handle = makePart("Handle", Vector3.new(0.28 * s, 0.28 * s, 1.56 * s), SWORD_LEATHER, Enum.Material.Leather, false)
	handle.CFrame = rightArm.CFrame * gripC0
	handle.Massless = true
	handle.CanQuery = false
	handle.Parent = swordFolder

	local wrap = makePart("SwordWrap", Vector3.new(0.32 * s, 0.32 * s, 0.60 * s), Color3.fromRGB(118, 82, 54), Enum.Material.Fabric, false)
	wrap.Parent = swordFolder
	weldPart(handle, wrap, CFrame.new(0, 0, -0.08 * s))

	-- Heavy forged octagonal iron pommel
	local pommel = makePart("SwordPommel", Vector3.new(0.52 * s, 0.50 * s, 0.44 * s), SWORD_IRON, Enum.Material.Metal, false)
	pommel.Parent = swordFolder
	weldPart(handle, pommel, CFrame.new(0, 0, 0.88 * s) * CFrame.Angles(0, 0, math.rad(45)))

	-- Chunky weathered dark-iron crossguard (oriented vertically in Y-plane matching R6 sword grip!)
	local guard = makePart("SwordGuard", Vector3.new(0.42 * s, 2.02 * s, 0.42 * s), SWORD_IRON, Enum.Material.Metal, false)
	guard.Parent = swordFolder
	weldPart(handle, guard, CFrame.new(0, 0, -0.84 * s))

	local guardBolt = makePart("GuardBolt", Vector3.new(0.48 * s, 0.58 * s, 0.48 * s), SWORD_RUST, Enum.Material.CorrodedMetal, false)
	guardBolt.Parent = swordFolder
	weldPart(guard, guardBolt, CFrame.identity)

	-- Massive broad corroded steel greatsword main blade (wide in Y, thin in X, extending forward along -Z!)
	-- Matches exact orientation of MeleeWeaponModels.OldGreatsword scaled 1.35x (~6.2 studs blade past guard!)
	local blade = makePart("SwordBlade", Vector3.new(0.20 * s, 0.90 * s, 4.55 * s), SWORD_STEEL, Enum.Material.CorrodedMetal, false)
	blade.Reflectance = 0.14
	blade.Parent = model -- directly under model so PlayBladeGlint / SwordTrail lookup finds "SwordBlade" cleanly!
	weldPart(handle, blade, CFrame.new(0, 0, -3.26 * s))

	-- Gleaming steel outer cutting edge so blade silhouette pops crisply inside dark caverns!
	local edge = makePart("BladeEdge", Vector3.new(0.13 * s, 0.98 * s, 4.38 * s), SWORD_EDGE, Enum.Material.Metal, false)
	edge.Reflectance = 0.18
	edge.Parent = swordFolder
	weldPart(blade, edge, CFrame.new(0, 0, -0.02 * s))

	-- Dark recessed central fuller spine & oxidized rust accent band
	local fuller = makePart("BladeFuller", Vector3.new(0.24 * s, 0.28 * s, 3.85 * s), SWORD_IRON, Enum.Material.Metal, false)
	fuller.Parent = swordFolder
	weldPart(blade, fuller, CFrame.new(0, 0, 0.22 * s))

	local rustPatch = makePart("BladeRustPatch", Vector3.new(0.22 * s, 0.84 * s, 1.15 * s), SWORD_RUST, Enum.Material.CorrodedMetal, false)
	rustPatch.Parent = swordFolder
	weldPart(blade, rustPatch, CFrame.new(0, 0.02 * s, 1.00 * s))

	-- Sharp tapered greatsword tip extending forward along -Z
	local tipA = makePart("BladeTipA", Vector3.new(0.17 * s, 0.58 * s, 0.78 * s), SWORD_STEEL, Enum.Material.CorrodedMetal, false)
	tipA.Parent = swordFolder
	weldPart(blade, tipA, CFrame.new(0, 0, -2.58 * s))

	local tipB = makePart("BladeTipB", Vector3.new(0.13 * s, 0.30 * s, 0.48 * s), SWORD_EDGE, Enum.Material.Metal, false)
	tipB.Parent = swordFolder
	weldPart(blade, tipB, CFrame.new(0, 0, -3.08 * s))

	-- Glowing steel-amber SwordTrail driven by KeyframePlayer TrailOn / TrailOff markers!
	local baseAtt = Instance.new("Attachment")
	baseAtt.Name = "BladeBase"
	baseAtt.Position = Vector3.new(0, 0, 2.05 * s)
	baseAtt.Parent = blade

	local tipAtt = Instance.new("Attachment")
	tipAtt.Name = "BladeTip"
	tipAtt.Position = Vector3.new(0, 0, -3.25 * s)
	tipAtt.Parent = blade

	local trail = Instance.new("Trail")
	trail.Name = "SwordTrail"
	trail.Attachment0 = baseAtt
	trail.Attachment1 = tipAtt
	trail.Enabled = false
	trail.FaceCamera = false
	trail.Lifetime = 0.22
	trail.MinLength = 0.04
	trail.MaxLength = 0
	trail.LightEmission = 0.45
	trail.LightInfluence = 0.20
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 226, 174)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(192, 126, 70)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.55, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.96),
		NumberSequenceKeypoint.new(0.7, 0.80),
		NumberSequenceKeypoint.new(1, 0.14),
	})
	trail.Parent = blade

	-- Canonical R6 Handle Motor6D at bottom of Iron Right Fist (identical to MeleeWeaponModels!)
	makeMotor(
		"Handle",
		rightArm,
		handle,
		gripC0,
		CFrame.identity
	)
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
type CombatSubState = "Chase" | "Attack" | "Dash" | "ParryRecoil" | "Staggered" | "Recover"
type BossDashKind = "SideDashL" | "SideDashR" | "FrontRoll" | "BackRoll"
local combatState: CombatSubState = "Chase"
local subStateUntil = 0
local activeAtk: BossAttackSpec? = nil
local pendingBarrage: PendingBarrage? = nil
local nextBarrageId = 0
local lastBarrageSurfaceIdx = 0
local attackQueue: { string } = {}
local atkStartedAt = 0
local atkHitDone = false
local atkLungeDone = false
local atkStepBlocked = false
local atkDir = Vector3.new(0, 0, 1)
local heavyCdUntil = 0
local unparryCdUntil = 0
local dashCdUntil = 0
local dashDir = Vector3.new(0, 0, 1)
local dashFaceDir = Vector3.new(0, 0, 1)
local dashSpeed = 42
local activeDashKind: BossDashKind = "FrontRoll"
local activeDashLV: LinearVelocity? = nil
local activeDashAtt: Attachment? = nil
local activeTarget: Player? = nil
local participants: { [Player]: boolean } = {}
local rng = Random.new()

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

local function resetArenaToDormant(broadcastReset: boolean)
	clearBossDashMover()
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
	local checkDist = if isRoll then 14.5 else 12.0
	if not canBossDashDirection(root, moveVec, checkDist) then
		return false
	end
	clearBossDashMover()
	local uMove = Vector3.new(moveVec.X, 0, moveVec.Z).Unit
	local uFace = Vector3.new(faceVec.X, 0, faceVec.Z)
	dashDir = uMove
	dashFaceDir = if uFace.Magnitude > 1e-4 then uFace.Unit else uMove
	dashSpeed = if isRoll then 44 else 46
	activeDashKind = kind
	dashCdUntil = now + rng:NextNumber(3.0, 4.4)
	combatState = "Dash"
	subStateUntil = now + (if isRoll then 0.38 else 0.32)
	hum:MoveTo(root.Position)
	faceFlat(root, dashFaceDir)

	-- Plane-mode LinearVelocity mover (identical to player Roll/SideDash — zero Humanoid friction drag!)
	local att = Instance.new("Attachment")
	att.Name = "BossDashAttachment"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "BossDashVelocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(uMove.X, uMove.Z) * dashSpeed
	lv.ForceLimitsEnabled = true
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = math.max(8000, root.AssemblyMass * 2600)
	lv.Parent = root
	activeDashAtt = att
	activeDashLV = lv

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

-- Build Undertale Sans-style flickering red warning lane (Floor / Side Wall / Ceiling) targeting player!
local function buildSansBarrageZone(bossPos: Vector3, targetPos: Vector3): PendingBarrage
	local arena = getArena()
	nextBarrageId += 1
	local surfaces: { BarrageSurface } = { "Floor", "Wall", "Ceiling" }
	lastBarrageSurfaceIdx = (lastBarrageSurfaceIdx % #surfaces) + 1
	local surface = surfaces[lastBarrageSurfaceIdx]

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
		-- Nearest side perimeter wall relative to target -> horizontal iron-rock pillars shoot straight across!
		local radial = Vector3.new(clampedPos.X - arena.center.X, 0, clampedPos.Z - arena.center.Z)
		local wallOut = if radial.Magnitude > 2.0 then radial.Unit else Vector3.new(1, 0, 0)
		-- Avoid shooting from the South Gate entrance archway; angle toward East or West walls!
		if wallOut.Z > 0.65 then
			wallOut = Vector3.new(if wallOut.X >= 0 then 0.92 else -0.92, 0, 0.35).Unit
		end
		local shootDir = -wallOut
		local wallEdge = Vector3.new(arena.center.X + wallOut.X * (arena.radius - 2.0), arena.center.Y + 4.8, arena.center.Z + wallOut.Z * (arena.radius - 2.0))
		local length = 36.0
		local mid = wallEdge + shootDir * (length * 0.5)
		local zoneCF = CFrame.lookAt(mid, mid + shootDir)
		return {
			id = nextBarrageId,
			surface = "Wall",
			zoneCF = zoneCF,
			zoneSize = Vector3.new(12.0, 10.0, length),
			kbDir = shootDir,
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

local function startBossAttackStep(stepId: string, targetRoot: BasePart?, now: number): boolean
	local spec = BOSS_ATTACKS[stepId]
	local root = bossRoot
	local hum = bossHum
	if not (spec and root and hum and bossModel) then
		return false
	end

	activeAtk = spec
	atkStartedAt = now
	atkHitDone = false
	atkLungeDone = false
	atkStepBlocked = false
	clearBossDashMover()
	combatState = "Attack"
	setBossEnemyState("Attack")
	hum:MoveTo(root.Position)

	if spec.heavy then
		heavyCdUntil = now + spec.duration + spec.cooldown
	end
	if spec.unparryable then
		unparryCdUntil = now + spec.duration + spec.cooldown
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
		local bar = buildSansBarrageZone(root.Position, tPos)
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
	if targetModel ~= bossModel or phase ~= "Combat" or not (bossModel and bossRoot and bossHum) then
		return
	end
	if combatState == "Staggered" then
		return
	end
	-- Immediately kill active dash/step-in velocity on ANY parry so Boss NEVER flies/mentals!
	stopBossHorizontalMomentum(bossRoot, bossHum)

	local now = os.clock()
	lastPoiseHitAt = now
	if isHeavyAttack then
		enterBossStagger(BOSS_STAGGER_DURATION, fromPos, now)
		return
	end

	-- Basic Attack Parry: drain Poise (Full Stagger if Poise reaches 0!)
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
	clearBossDashMover()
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

	-- Reactive BackRoll evade when crowded closely during Chase or Recover (never during Stagger/Attack!)
	if (combatState == "Chase" or combatState == "Recover") and now >= dashCdUntil and bossRoot and sourceModel then
		local srcRoot = sourceModel:FindFirstChild("HumanoidRootPart")
		if srcRoot and srcRoot:IsA("BasePart") then
			local away = Vector3.new(bossRoot.Position.X - srcRoot.Position.X, 0, bossRoot.Position.Z - srcRoot.Position.Z)
			if away.Magnitude <= 9.5 and away.Magnitude > 0.4 and rng:NextNumber() < 0.30 then
				tryStartBossMobility("BackRoll", away.Unit, -away.Unit, now)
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
		if pat.usesHeavy and not pat.usesUnparryable and now < heavyCdUntil then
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

	-- Pick closest alive player inside arena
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
	activeTarget = bestPlayer

	-- Poise regeneration after decay delay (Pilgrammed rule)
	if combatState ~= "Staggered" and bossPoise < BOSS_POISE_MAX and (now - lastPoiseHitAt) >= BOSS_POISE_DECAY_DELAY then
		bossPoise = BOSS_POISE_MAX
		model:SetAttribute("EnemyPoise", bossPoise)
	end

	-- 1. Staggered / ParryRecoil / Recover timers (with active post-recovery Boss Dash/Roll decision!)
	if combatState == "Staggered" or combatState == "ParryRecoil" or combatState == "Recover" then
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
			combatState = "Chase"
			setBossEnemyState("Chase")

			-- Active tactical Boss Mobility (SideDashL / SideDashR / FrontRoll / BackRoll) right after recovery!
			if wasRecover and bestRoot and now >= dashCdUntil then
				local toT = Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z)
				local d = toT.Magnitude
				local dirTo = if d > 1e-4 then toT.Unit else Vector3.new(0, 0, 1)
				local rightV = Vector3.new(-dirTo.Z, 0, dirTo.X)
				if d <= 9.5 and rng:NextNumber() < 0.44 then
					if tryStartBossMobility("BackRoll", -dirTo, dirTo, now) then
						return
					end
				elseif d > 7.5 and d <= 18.5 and rng:NextNumber() < 0.50 then
					local goR = rng:NextNumber() < 0.5
					local sideKind: BossDashKind = if goR then "SideDashR" else "SideDashL"
					local sideDir = if goR then rightV else -rightV
					if tryStartBossMobility(sideKind, sideDir, dirTo, now) then
						return
					end
				elseif d >= 15.5 and d <= 42.0 then
					if tryStartBossMobility("FrontRoll", dirTo, dirTo, now) then
						return
					end
				end
			end

			setBossAnim("Idle", 1.0)
		end
		return
	end

	-- 2. Boss Mobility: SideDashL, SideDashR, FrontRoll, BackRoll (server LinearVelocity + arena wall safety!)
	if combatState == "Dash" then
		if now >= subStateUntil or not canBossDashDirection(root, dashDir, 3.0) then
			clearBossDashMover()
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			combatState = "Chase"
			setBossEnemyState("Chase")
			if activeDashKind == "FrontRoll" and bestRoot and bestDist <= 16.0 then
				table.clear(attackQueue)
				table.insert(attackQueue, "GreatswordCombo2")
				table.insert(attackQueue, "GreatswordCombo3")
				startBossAttackStep("GreatswordCombo1", bestRoot, now)
			elseif (activeDashKind == "SideDashL" or activeDashKind == "SideDashR") and bestRoot and bestDist <= 16.5 then
				local pat = pickBossPattern(now, bestDist)
				table.clear(attackQueue)
				for i = 2, #pat.steps do
					table.insert(attackQueue, pat.steps[i])
				end
				startBossAttackStep(pat.steps[1], bestRoot, now)
			else
				setBossAnim("Idle", 1.0)
			end
		else
			faceFlat(root, dashFaceDir)
			if activeDashLV and activeDashLV.Parent then
				local rem = math.max(0, subStateUntil - now)
				local easeOut = if rem < 0.10 then math.clamp(rem / 0.10, 0.35, 1.0) else 1.0
				activeDashLV.PlaneVelocity = Vector2.new(dashDir.X, dashDir.Z) * (dashSpeed * easeOut)
			end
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

		-- Smooth short forward step-in on each Greatsword Combo 1 -> 2 -> 3 slash (and controlled lunge on other moves)
		if isGreatswordComboStep(spec) then
			local stepStart = math.max(0.10, spec.windup - 0.14)
			local stepEnd = spec.hitTime + 0.04
			local distToBest = if bestRoot
				then Vector3.new(bestRoot.Position.X - root.Position.X, 0, bestRoot.Position.Z - root.Position.Z).Magnitude
				else 12.0
			if not atkStepBlocked and elapsed >= stepStart and elapsed <= stepEnd and distToBest > 5.4 and canBossDashDirection(root, atkDir, 4.5) then
				local u = math.clamp((elapsed - stepStart) / math.max(0.05, stepEnd - stepStart), 0, 1)
				-- Smooth half-sine bell curve: crisp forward step (~4-5 studs) that eases softly to zero right at strike!
				local stepVel = spec.lungeSpeed * math.sin(math.pi * u)
				if not activeDashLV or not activeDashLV.Parent then
					local att = Instance.new("Attachment")
					att.Name = "BossStepAttachment"
					att.Parent = root
					local lv = Instance.new("LinearVelocity")
					lv.Name = "BossStepVelocity"
					lv.Attachment0 = att
					lv.RelativeTo = Enum.ActuatorRelativeTo.World
					lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
					lv.PrimaryTangentAxis = Vector3.xAxis
					lv.SecondaryTangentAxis = Vector3.zAxis
					lv.PlaneVelocity = Vector2.new(atkDir.X, atkDir.Z) * stepVel
					lv.ForceLimitsEnabled = true
					lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
					lv.MaxForce = math.max(6000, root.AssemblyMass * 1800)
					lv.Parent = root
					activeDashAtt = att
					activeDashLV = lv
				else
					activeDashLV.PlaneVelocity = Vector2.new(atkDir.X, atkDir.Z) * stepVel
				end
			elseif activeDashLV then
				clearBossDashMover()
				root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
			end
		elseif not atkLungeDone and elapsed >= math.max(0, spec.windup - 0.04) then
			atkLungeDone = true
			if spec.lungeSpeed > 0 and canBossDashDirection(root, atkDir, 6.0) then
				root.AssemblyLinearVelocity = atkDir * spec.lungeSpeed + Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
			end
		end

		if not atkHitDone and elapsed >= spec.hitTime then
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
							-- UNPARRYABLE (pierces Parry) YET BLOCKABLE (holding F reduces damage cleanly!)
							DamageService.ApplyDamage(
								char,
								spec.damage,
								model,
								bar.kbDir,
								spec.knockback,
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
			end
		end

		if elapsed >= spec.duration then
			clearBossDashMover()
			local nextStep = if #attackQueue > 0 then table.remove(attackQueue, 1) else nil
			if nextStep and bestRoot and bestDist <= 18.5 then
				startBossAttackStep(nextStep, bestRoot, now)
				return
			end
			table.clear(attackQueue)
			activeAtk = nil
			pendingBarrage = nil
			-- Generous Early-Boss recovery window (1.15 - 1.40s) so players can win cleanly via dodge & spacing!
			combatState = "Recover"
			subStateUntil = now + rng:NextNumber(1.15, 1.40)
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

		if flatDist <= 15.0 then
			-- Occasional tactical SideDash flank right before opening melee combo!
			if flatDist >= 8.5 and now >= dashCdUntil and rng:NextNumber() < 0.28 then
				local rightVec = Vector3.new(-dirTo.Z, 0, dirTo.X)
				local goRight = rng:NextNumber() < 0.5
				local kind: BossDashKind = if goRight then "SideDashR" else "SideDashL"
				local moveV = if goRight then rightVec else -rightVec
				if tryStartBossMobility(kind, moveV, dirTo, now) then
					return
				end
			end
			local pat = pickBossPattern(now, flatDist)
			table.clear(attackQueue)
			for i = 2, #pat.steps do
				table.insert(attackQueue, pat.steps[i])
			end
			startBossAttackStep(pat.steps[1], bestRoot, now)
			return
		elseif flatDist > 15.0 and flatDist <= 46.0 and now >= unparryCdUntil and rng:NextNumber() < 0.045 then
			-- Long/mid-range Sans-style Iron/Rock Barrage to pressure distant players!
			table.clear(attackQueue)
			startBossAttackStep("SansBarrage", bestRoot, now)
			return
		elseif flatDist >= 16.0 and flatDist <= 42.0 and now >= dashCdUntil then
			-- Forward Roll gap-closer!
			if tryStartBossMobility("FrontRoll", dirTo, dirTo, now) then
				return
			end
		end

		faceFlat(root, toTarget)
		hum.WalkSpeed = BOSS_WALK_SPEED
		hum:MoveTo(bestRoot.Position)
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
			if now - phaseStartedAt >= 0.68 then
				-- V2 ULTRAKILL CEILING BREACH + BRIEF SLOW-MO AERIAL PLUNGE!
				phase = "CutscenePlunge"
				phaseStartedAt = now
				BanditMineBuilder.SetCeilingBreached(true)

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
					slowMoDur = 0.78,
				})
			end
		elseif phase == "CutscenePlunge" then
			local u = math.clamp((now - phaseStartedAt) / 0.78, 0, 1)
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
				-- INSTANT 100% SPEED IMPACT -> V2 Crouch -> Slow Stand -> Iron Arm Gesture + "Looking for this?"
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
			if now - phaseStartedAt >= 1.65 then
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
			if now - phaseStartedAt >= 0.78 then
				-- Fight Begins! Unanchor Boss, take Server network ownership, enable Boss HUD & Music!
				phase = "Combat"
				phaseStartedAt = now
				combatState = "Chase"
				if bossRoot and bossRoot.Parent then
					bossRoot.Anchored = false
					pcall(function()
						bossRoot:SetNetworkOwner(nil)
					end)
				end
				setBossEnemyState("Chase")
				setBossAnim("Idle", 1.0)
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
	end)
end

return BanditKingBossService
