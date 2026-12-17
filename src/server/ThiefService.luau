--!strict
-- Server Thief NPC Spawner & 10 Hz State Machine AI (Pilgrammed-style R6 bandit).
-- Follows Enemy Animation State Protocol (writes Anim/Speed/Loop then AnimT last)
-- and data-driven cone hitboxes queried at exact strike times.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local MeleeWeaponModels = require(Shared:WaitForChild("MeleeWeaponModels"))
local Net = require(Shared:WaitForChild("Net"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PrairieTerrainBuilder = require(script.Parent:WaitForChild("PrairieTerrainBuilder"))
local RagdollService = require(script.Parent:WaitForChild("RagdollService"))
local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

export type ThiefKillHandler = (
	contributors: { Player },
	enemyId: string,
	weaponSpec: WeaponCatalog.WeaponSpec?,
	deathPos: Vector3
) -> ()

-- Standard R6 joint rest rotations (identical to Roblox Block Rig R6)
local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
local FALLBACK_MYSTERIOUS_MESH = "rbxassetid://86193904044645"
local FALLBACK_MYSTERIOUS_TEX = "rbxassetid://72023926629761"

local ThiefService = {}

type EnemyState = "Idle" | "Burrowed" | "AmbushWarn" | "Emerging" | "Burrowing" | "Alert" | "Chase" | "Attack" | "Backstep" | "Recover" | "ParryRecoil" | "Hitstun" | "Staggered" | "Return" | "Dead"

local MOSSBUD_AMBUSH_RANGE = 16.5
local MOSSBUD_EMERGE_DURATION = 0.50
local MOSSBUD_BURROW_DURATION = 0.42
local LIVING_ROCK_AMBUSH_RANGE = 17.5
local LIVING_ROCK_WARN_DURATION = 0.54
local LIVING_ROCK_EMERGE_DURATION = 0.54
local LIVING_ROCK_DROP_TIME = 0.28
local LIVING_ROCK_RETURN_DURATION = 0.56

local BACKSTEP_TELEGRAPH = 0.13
local BACKSTEP_DURATION = 0.36 -- matches player MovementConfig.DashDuration (0.36s)
local BACKSTEP_TOTAL = BACKSTEP_TELEGRAPH + BACKSTEP_DURATION
local BACKSTEP_SPEED_THIEF = 48 -- ~16.0 studs travel, matching player's 46*0.36 = 16.56 stud roll!
local BACKSTEP_SPEED_BRUTE = 38 -- ~12.6 studs travel (heavier but decisive)
local APPROACH_SPEED_THIEF = 48
local APPROACH_SPEED_BRUTE = 38
local DASH_COOLDOWN_THIEF_MIN = 2.6
local DASH_COOLDOWN_THIEF_MAX = 3.8
local DASH_COOLDOWN_BRUTE_MIN = 4.5
local DASH_COOLDOWN_BRUTE_MAX = 6.0
local APPROACH_DIST_MIN = 10.0
local APPROACH_DIST_MAX = 24.0

type ThiefAgent = {
	def: EnemyConfig.EnemyDef,
	weaponSpec: WeaponCatalog.WeaponSpec?,
	animPrefix: string,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	homePos: Vector3,
	homeYaw: number,
	caveSpawn: EnemyConfig.CaveSpawnSpec?,
	cavePoolKind: EnemyConfig.CavePoolKind?,
	ambushMode: ("Floor" | "Ceiling")?,
	ceilingPos: Vector3?,
	ambushSlammed: boolean,
	isBushAmbush: boolean?,
	onBushEnded: ((killed: boolean) -> ())?,
	wanderRadius: number,
	state: EnemyState,
	stateEnteredAt: number,
	target: Player?,
	minionTarget: Model?,
	hasToken: boolean,
	attackById: { [string]: EnemyConfig.AttackDef },
	attackQueue: { EnemyConfig.AttackId },
	comboStep: number,
	heavyCooldownUntil: number,
	comboCooldownUntil: number,
	lastPatternId: string?,
	activeAttack: EnemyConfig.AttackDef?,
	attackStartedAt: number,
	attackDir: Vector3,
	lungeApplied: boolean,
	rollLaunched: boolean,
	rollStopped: boolean,
	rollHitPlayers: { [Player]: boolean },
	rollHitModels: { [Model]: boolean },
	hitIndex: number,
	recoverUntil: number,
	backstepCooldownUntil: number,
	backstepStartedAt: number,
	backstepDir: Vector3,
	backstepSpeed: number,
	backstepMode: "Backstep" | "Approach",
	backstepLaunched: boolean,
	hitstunUntil: number,
	hitstunChainCount: number,
	lastHitstunAt: number,
	hitstunImmuneUntil: number,
	parryRecoilUntil: number,
	staggerUntil: number,
	poise: number,
	poiseMax: number,
	lastPoiseDamageAt: number,
	poiseImmuneUntil: number,
	nextMoveCmdAt: number,
	lastChasePos: Vector3,
	chaseStallTime: number,
	nextWanderAt: number,
	thinkPhase: number,
	contributors: { [Player]: number },
}

local agents: { ThiefAgent } = {}
local agentByModel: { [Model]: ThiefAgent } = {}
local killHandlers: { ThiefKillHandler } = {}
local targetTokens: { [Player]: number } = {}
local rng = Random.new()
local thiefTemplates: { [string]: Model } = {}
local templateBuildInFlight: { [string]: boolean } = {}

function ThiefService.RegisterKillHandler(fn: ThiefKillHandler)
	table.insert(killHandlers, fn)
end

local function getEnemiesFolder(): Folder
	local existing = workspace:FindFirstChild(EnemyConfig.FolderName)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = EnemyConfig.FolderName
	f.Parent = workspace
	return f
end

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material, canCollide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function weldParts(p0: BasePart, p1: BasePart, c0: CFrame)
	p1.CFrame = p0.CFrame * c0
	local w = Instance.new("WeldConstraint")
	w.Part0 = p0
	w.Part1 = p1
	w.Parent = p1
end

local function createMotor(name: string, p0: BasePart, p1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = p0
	m.Part1 = p1
	m.C0 = c0
	m.C1 = c1
	m.Parent = p0
	return m
end

local function getTemplatesFolder(): Folder
	local existing = ServerStorage:FindFirstChild("_ThiefRigTemplates")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_ThiefRigTemplates"
	f.Parent = ServerStorage
	return f
end

local function pickRegularThiefVariant(): EnemyConfig.ThiefHeadVariant
	local pool = EnemyConfig.ThiefAppearance.RegularHeadVariants
	local total = 0
	for _, entry in pool do
		total += entry.weight
	end
	local roll = rng:NextNumber() * math.max(1, total)
	for _, entry in pool do
		roll -= entry.weight
		if roll <= 0 then
			return entry
		end
	end
	return pool[1]
end

-- Snap every Hat Accessory cleanly onto Head via matching Attachment offsets & build non-blocking AccessoryWeld
local function sanitizeThiefRig(model: Model, recolorDurag: boolean)
	local appearance = EnemyConfig.ThiefAppearance
	local skinCol = appearance.SkinColor

	-- Remove client Animate script so KeyframePlayer owns 100% of R6 enemy animation channels
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end

	-- Remove Roblox default smiley face Decal when Mysterious Head SpecialMesh texture is present
	local headInst = model:FindFirstChild("Head")
	local head = if headInst and headInst:IsA("BasePart") then headInst else nil
	if head then
		local hasCustomHeadMesh = false
		local sm = head:FindFirstChildOfClass("SpecialMesh")
		if sm and sm.TextureId ~= "" then
			hasCustomHeadMesh = true
		end
		if hasCustomHeadMesh then
			local defaultFace = head:FindFirstChild("face")
			if defaultFace and defaultFace:IsA("Decal") then
				defaultFace:Destroy()
			end
		end
	end

	-- Enforce basic blocky R6 body colors & clean non-colliding limbs
	local bc = model:FindFirstChildOfClass("BodyColors")
	if bc then
		bc.HeadColor3 = skinCol
		bc.TorsoColor3 = skinCol
		bc.LeftArmColor3 = skinCol
		bc.RightArmColor3 = skinCol
		bc.LeftLegColor3 = skinCol
		bc.RightLegColor3 = skinCol
	end
	for _, partName in { "HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		local p = model:FindFirstChild(partName)
		if p and p:IsA("BasePart") then
			p.Anchored = false
			if partName == "HumanoidRootPart" then
				p.Transparency = 1
				p.CanCollide = false
			elseif partName == "Torso" or partName == "Head" then
				p.Color = skinCol
				p.CanCollide = true
			else
				p.Color = skinCol
				p.CanCollide = false
			end
		end
	end

	-- Configure Hat Accessories: zero collision/raycast interference, recolor Durag crimson red, & flush-weld to Head
	for _, ch in model:GetChildren() do
		if not ch:IsA("Accessory") then
			continue
		end
		local handleInst = ch:FindFirstChild("Handle")
		if not (handleInst and handleInst:IsA("BasePart")) then
			continue
		end
		handleInst.Anchored = false
		handleInst.CanCollide = false
		handleInst.CanQuery = false
		handleInst.CanTouch = false
		handleInst.Massless = true

		if recolorDurag then
			handleInst.Color = appearance.DuragColor
			handleInst.Material = Enum.Material.Fabric
			local sm = handleInst:FindFirstChildOfClass("SpecialMesh")
			if sm then
				sm.TextureId = ""
				sm.VertexColor = Vector3.new(1, 1, 1)
			end
			if handleInst:IsA("MeshPart") then
				handleInst.TextureID = ""
			end
		end

		if head then
			for _, w in handleInst:GetChildren() do
				if w:IsA("Weld") or w:IsA("WeldConstraint") then
					w:Destroy()
				end
			end
			local hatAtt = handleInst:FindFirstChildOfClass("Attachment")
			local headAtt = if hatAtt then head:FindFirstChild(hatAtt.Name) else nil
			local weld = Instance.new("Weld")
			weld.Name = "AccessoryWeld"
			weld.Part0 = head
			weld.Part1 = handleInst
			if hatAtt and headAtt and headAtt:IsA("Attachment") then
				weld.C0 = headAtt.CFrame
				weld.C1 = hatAtt.CFrame
				handleInst.CFrame = head.CFrame * headAtt.CFrame * hatAtt.CFrame:Inverse()
			else
				weld.C0 = CFrame.new(0, 0.5, 0)
				weld.C1 = CFrame.identity
				handleInst.CFrame = head.CFrame * CFrame.new(0, 0.5, 0)
			end
			weld.Parent = handleInst
		end
	end
end

-- Offline fallback ONLY if Roblox catalog service is temporarily unreachable
local function buildFallbackBasicR6ThiefRig(): Model
	local app = EnemyConfig.ThiefAppearance
	local skinCol = app.SkinColor
	local model = Instance.new("Model")

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), skinCol, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1), skinCol, Enum.Material.SmoothPlastic, true)
	torso.Parent = model

	local head = makePart("Head", Vector3.new(2, 1, 1), skinCol, Enum.Material.SmoothPlastic, true)
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.FileMesh
	headMesh.MeshId = FALLBACK_MYSTERIOUS_MESH
	headMesh.TextureId = FALLBACK_MYSTERIOUS_TEX
	headMesh.Parent = head
	head.Parent = model

	local rightArm = makePart("Right Arm", Vector3.new(1, 2, 1), skinCol, Enum.Material.SmoothPlastic, false)
	rightArm.Parent = model
	local leftArm = makePart("Left Arm", Vector3.new(1, 2, 1), skinCol, Enum.Material.SmoothPlastic, false)
	leftArm.Parent = model
	local rightLeg = makePart("Right Leg", Vector3.new(1, 2, 1), skinCol, Enum.Material.SmoothPlastic, false)
	rightLeg.Parent = model
	local leftLeg = makePart("Left Leg", Vector3.new(1, 2, 1), skinCol, Enum.Material.SmoothPlastic, false)
	leftLeg.Parent = model

	hrp.CFrame = CFrame.identity
	torso.CFrame = CFrame.identity
	head.CFrame = CFrame.new(0, 1.5, 0)
	rightArm.CFrame = CFrame.new(1.5, 0, 0)
	leftArm.CFrame = CFrame.new(-1.5, 0, 0)
	rightLeg.CFrame = CFrame.new(0.5, -2, 0)
	leftLeg.CFrame = CFrame.new(-0.5, -2, 0)

	createMotor("RootJoint", hrp, torso, R6_ROOT, R6_ROOT)
	createMotor("Neck", torso, head, CFrame.new(0, 1, 0) * R6_ROOT, CFrame.new(0, -0.5, 0) * R6_ROOT)
	createMotor("Right Shoulder", torso, rightArm, CFrame.new(1, 0.5, 0) * R6_R, CFrame.new(-0.5, 0.5, 0) * R6_R)
	createMotor("Left Shoulder", torso, leftArm, CFrame.new(-1, 0.5, 0) * R6_L, CFrame.new(0.5, 0.5, 0) * R6_L)
	createMotor("Right Hip", torso, rightLeg, CFrame.new(1, -1, 0) * R6_R, CFrame.new(0.5, 1, 0) * R6_R)
	createMotor("Left Hip", torso, leftLeg, CFrame.new(-1, -1, 0) * R6_L, CFrame.new(-0.5, 1, 0) * R6_L)

	local shirt = Instance.new("Shirt")
	shirt.ShirtTemplate = "rbxassetid://" .. tostring(app.ShirtId)
	shirt.Parent = model
	local pants = Instance.new("Pants")
	pants.PantsTemplate = "rbxassetid://" .. tostring(app.PantsId)
	pants.Parent = model

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.Parent = model

	model.PrimaryPart = hrp
	return model
end

local function getOrCreateThiefTemplate(variantId: string, hatId: number?, recolorRed: boolean): Model
	local cached = thiefTemplates[variantId]
	if cached and cached.Parent then
		return cached:Clone()
	end

	-- Avoid duplicate parallel fetches for the same variant
	while templateBuildInFlight[variantId] do
		task.wait(0.05)
		local ready = thiefTemplates[variantId]
		if ready and ready.Parent then
			return ready:Clone()
		end
	end
	templateBuildInFlight[variantId] = true

	local app = EnemyConfig.ThiefAppearance
	local skinCol = app.SkinColor
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = skinCol
	desc.TorsoColor = skinCol
	desc.LeftArmColor = skinCol
	desc.RightArmColor = skinCol
	desc.LeftLegColor = skinCol
	desc.RightLegColor = skinCol
	-- Basic R6 blocky limbs & torso (0 = default Roblox R6 classic block parts, no custom meshes)
	desc.Torso = 0
	desc.LeftArm = 0
	desc.RightArm = 0
	desc.LeftLeg = 0
	desc.RightLeg = 0
	desc.Head = app.FaceHeadAssetId -- Mysterious DynamicHead asset inside bundle 10772390057471
	desc.Shirt = app.ShirtId
	desc.Pants = app.PantsId
	desc.HairAccessory = "" -- Bald by default
	if hatId then
		desc.HatAccessory = tostring(hatId)
	end

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
	end)
	desc:Destroy()

	local template: Model
	if ok and created and created:IsA("Model") then
		template = created
	else
		template = buildFallbackBasicR6ThiefRig()
	end

	template.Name = "Template_" .. variantId
	sanitizeThiefRig(template, recolorRed)
	local tmplHrp = template:FindFirstChild("HumanoidRootPart")
	if tmplHrp and tmplHrp:IsA("BasePart") then
		template.PrimaryPart = tmplHrp
	end
	template.Parent = getTemplatesFolder()
	thiefTemplates[variantId] = template
	templateBuildInFlight[variantId] = nil

	return template:Clone()
end

-- Build a classic Roblox R6 Pilgrammed Thief rig from HumanoidDescription (regular head variants or Armored helm)
local function buildThiefModel(
	def: EnemyConfig.EnemyDef,
	weaponSpec: WeaponCatalog.WeaponSpec,
	spawnPos: Vector3,
	yawDeg: number
): (Model, Humanoid, BasePart)
	local app = EnemyConfig.ThiefAppearance
	local variantId: string
	local hatId: number?
	local recolorRed = false
	if def.archetype == "ArmoredThief" then
		variantId = "ArmoredHelm"
		hatId = app.ArmoredHelmHatId
	else
		local picked = pickRegularThiefVariant()
		variantId = picked.id
		hatId = picked.hatId
		recolorRed = (picked.recolorRed == true)
	end

	local model = getOrCreateThiefTemplate(variantId, hatId, recolorRed)
	model.Name = def.displayName

	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local rightArmInst = model:FindFirstChild("Right Arm")
	local humInst = model:FindFirstChildOfClass("Humanoid")
	if not (
		hrpInst and hrpInst:IsA("BasePart")
		and rightArmInst and rightArmInst:IsA("BasePart")
		and humInst
	) then
		model:Destroy()
		model = buildFallbackBasicR6ThiefRig()
		sanitizeThiefRig(model, false)
		hrpInst = model:FindFirstChild("HumanoidRootPart")
		rightArmInst = model:FindFirstChild("Right Arm")
		humInst = model:FindFirstChildOfClass("Humanoid")
	end

	local hrp = hrpInst :: BasePart
	local rightArm = rightArmInst :: BasePart
	local hum = humInst :: Humanoid

	model.PrimaryPart = hrp
	local baseCF = CFrame.new(spawnPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	model:PivotTo(baseCF)
	-- Re-snap Hat Accessory Handles cleanly to pivoted Head position
	sanitizeThiefRig(model, recolorRed)

	-- Pilgrammed Bandit weapon on animated Handle Motor6D
	local built = MeleeWeaponModels.BuildInto(weaponSpec.id, model, rightArm.CFrame * CFrame.new(0, -1, 0))
	createMotor("Handle", rightArm, built.handle, CFrame.new(0, -1, 0), CFrame.identity)

	hum.RigType = Enum.HumanoidRigType.R6
	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = if def.archetype == "ArmoredThief" then def.walkSpeed else weaponSpec.thiefWalkSpeed
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("EnemyArchetype", def.archetype)
	model:SetAttribute("EnemySizeClass", def.sizeClass)
	model:SetAttribute("EnemyComboStep", 1)
	model:SetAttribute("ThiefHeadVariant", variantId)
	model:SetAttribute("EnemyDefense", def.defense)
	model:SetAttribute("EnemyStaggerDuration", def.staggerDuration)
	model:SetAttribute("EnemyPoise", def.poiseMax)
	model:SetAttribute("EnemyPoiseMax", def.poiseMax)
	model:SetAttribute("WeaponId", weaponSpec.id)
	model:SetAttribute("WeaponName", weaponSpec.displayName)
	model:SetAttribute("EnemyDisplayName", def.displayName)
	model:SetAttribute("EnemyState", "Idle")
	model:SetAttribute("EnemyAnim", "Thief_Idle")
	model:SetAttribute("EnemyAnimSpeed", 1)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphT", 0)

	model.Parent = getEnemiesFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	return model, hum, hrp
end

-- Stop Humanoid locomotion immediately without issuing MoveTo(oldRootPos) (which causes backward walking on momentum overshoot!)
local function stopHumanoidMove(hum: Humanoid, root: BasePart)
	hum:Move(Vector3.zero, false)
	local vel = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(vel.X * 0.25, vel.Y, vel.Z * 0.25)
end

-- Configure clean R15 hover physics for compact custom rigs (Mossbud & Pebble) so HRP sits 1.0 stud
-- clear above Smooth Terrain / cave floors while Body + Legs touch exact groundY (zero box snagging!)
local function configureSmallCrawlerPhysics(hrp: BasePart, hum: Humanoid)
	hrp.Size = Vector3.new(2.2, 2.0, 2.2)
	hrp.Transparency = 1
	hrp.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.0, 0.0, 1.0, 1.0)
	hum.RigType = Enum.HumanoidRigType.R15
	hum.HipHeight = 1.0 -- HRP half-height (1.0) + HipHeight (1.0) = 2.00 studs exact match to leg bottoms!
	hum.MaxSlopeAngle = 68
	hum.JumpPower = 42
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.PlatformStanding, false)
end

-- Procedural fallback Mossbud/Pebble model if template is missing in ReplicatedStorage
local function buildFallbackMossbudModel(): Model
	local model = Instance.new("Model")
	local mossCol = Color3.fromRGB(108, 134, 86)
	local rockCol = Color3.fromRGB(134, 134, 128)
	local flowerCol = Color3.fromRGB(190, 104, 98)

	local hrp = makePart("HumanoidRootPart", Vector3.new(2.2, 2.0, 2.2), rockCol, Enum.Material.SmoothPlastic, true)
	hrp.Transparency = 1
	hrp.Parent = model

	local body = makePart("Body", Vector3.new(3, 3, 3), rockCol, Enum.Material.Slate, false)
	body.Massless = true
	body.Parent = model

	local leftLeg = makePart("LeftLeg", Vector3.new(1, 1, 1), mossCol, Enum.Material.Grass, false)
	leftLeg.Massless = true
	leftLeg.Parent = model
	local rightLeg = makePart("RightLeg", Vector3.new(1, 1, 1), mossCol, Enum.Material.Grass, false)
	rightLeg.Massless = true
	rightLeg.Parent = model

	local flower = makePart("Flower", Vector3.new(2.7, 0.42, 2.8), flowerCol, Enum.Material.Grass, false)
	flower.Massless = true
	flower.Parent = model

	hrp.CFrame = CFrame.identity
	body.CFrame = CFrame.new(0, 0.5, 0)
	leftLeg.CFrame = CFrame.new(1, -1.5, 0)
	rightLeg.CFrame = CFrame.new(-1, -1.5, 0)
	createMotor("Body", hrp, body, CFrame.new(0, 0.5, 0), CFrame.identity)
	createMotor("LeftLeg", body, leftLeg, CFrame.new(1, -1.5, 0), CFrame.new(0, 0.5, 0))
	createMotor("RightLeg", body, rightLeg, CFrame.new(-1, -1.5, 0), CFrame.new(0, 0.5, 0))
	weldParts(body, flower, CFrame.new(0, 1.9, 0))

	local hum = Instance.new("Humanoid")
	configureSmallCrawlerPhysics(hrp, hum)
	hum.Parent = model
	model.PrimaryPart = hrp
	return model
end

-- Build a Passive/Neutral Cave Pebble cloned from ReplicatedStorage["ModelEnemies/NPC"].Pebble:
-- removes head Flower completely & blends stone body colors/materials with Bandit Mine walls!
local function buildPebbleModel(
	def: EnemyConfig.EnemyDef,
	spawnPos: Vector3,
	yawDeg: number
): (Model, Humanoid, BasePart)
	local modelFolder = ReplicatedStorage:FindFirstChild("ModelEnemies/NPC")
	local template = if modelFolder then modelFolder:FindFirstChild("Pebble") else nil
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
	else
		model = buildFallbackMossbudModel()
	end
	model.Name = def.displayName

	for _, desc in model:GetDescendants() do
		if desc:IsA("BaseScript") then
			desc:Destroy()
		end
	end

	-- Remove the red Flower so Cave Pebble looks purely like a smooth cave rock creature!
	local flowerInst = model:FindFirstChild("Flower", true)
	if flowerInst then
		flowerInst:Destroy()
	end

	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local bodyInst = model:FindFirstChild("Body")
	local humInst = model:FindFirstChildOfClass("Humanoid")
	if not (hrpInst and hrpInst:IsA("BasePart") and bodyInst and bodyInst:IsA("BasePart") and humInst) then
		model:Destroy()
		model = buildFallbackMossbudModel()
		local f2 = model:FindFirstChild("Flower", true)
		if f2 then
			f2:Destroy()
		end
		model.Name = def.displayName
		hrpInst = model:FindFirstChild("HumanoidRootPart")
		bodyInst = model:FindFirstChild("Body")
		humInst = model:FindFirstChildOfClass("Humanoid")
	end

	local hrp = hrpInst :: BasePart
	local body = bodyInst :: BasePart
	local hum = humInst :: Humanoid

	-- Blend rock body & legs naturally with Bandit Mine stone walls (warm grey-brown cave rock & slate!)
	local caveRockCol = Color3.fromRGB(84, 78, 72)
	local caveSlateCol = Color3.fromRGB(64, 59, 54)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			if desc == hrp then
				desc.Transparency = 1
				desc.CanCollide = true
			else
				desc.CanCollide = false
				desc.CanTouch = false
				desc.Massless = true
				local nm = desc.Name
				if nm == "Body" then
					desc.Color = caveRockCol
					desc.Material = Enum.Material.Rock
				elseif nm == "Rock1" or nm == "Rock2" then
					desc.Color = caveSlateCol
					desc.Material = Enum.Material.Slate
				elseif nm == "LeftLeg" or nm == "RightLeg" then
					desc.Color = caveSlateCol
					desc.Material = Enum.Material.Slate
				end
			end
		end
	end

	configureSmallCrawlerPhysics(hrp, hum)
	model.PrimaryPart = hrp
	local baseCF = CFrame.new(spawnPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	model:PivotTo(baseCF)

	-- Invisible massless Head welded above Body for overhead nameplate & stagger stars
	local headInst = model:FindFirstChild("Head")
	if not (headInst and headInst:IsA("BasePart")) then
		local head = makePart("Head", Vector3.new(1.2, 0.8, 1.2), caveRockCol, Enum.Material.SmoothPlastic, false)
		head.Transparency = 1
		head.CanQuery = false
		head.CanTouch = false
		head.Massless = true
		head.Parent = model
		weldParts(body, head, CFrame.new(0, 1.85, 0))
	end

	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = def.walkSpeed
	hum.AutoRotate = true
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("EnemyArchetype", def.archetype)
	model:SetAttribute("EnemySizeClass", def.sizeClass)
	model:SetAttribute("EnemyComboStep", 1)
	model:SetAttribute("EnemyDefense", def.defense)
	model:SetAttribute("EnemyStaggerDuration", def.staggerDuration)
	model:SetAttribute("EnemyPoise", def.poiseMax)
	model:SetAttribute("EnemyPoiseMax", def.poiseMax)
	model:SetAttribute("EnemyDisplayName", def.displayName)
	model:SetAttribute("EnemyNeutral", true)
	model:SetAttribute("EnemyState", "Idle")
	model:SetAttribute("EnemyAnim", "Pebble_Idle")
	model:SetAttribute("EnemyAnimSpeed", 1)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphT", 0)

	model.Parent = getEnemiesFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	return model, hum, hrp
end

-- Build a Faceless Ambush Stone Golem (Living Rock): larger than R6 player (~7.6 studs tall),
-- matching Bandit Mine cave rock/slate tones with protruding metallic Copper or Iron Ore crystals!
local function buildLivingRockModel(
	def: EnemyConfig.EnemyDef,
	spawnPos: Vector3,
	yawDeg: number,
	ambushMode: "Floor" | "Ceiling",
	ceilingY: number?,
	oreKind: "Copper" | "Iron"
): (Model, Humanoid, BasePart, Vector3?)
	local model = Instance.new("Model")
	model.Name = def.displayName

	local stoneMain = Color3.fromRGB(72, 66, 60)
	local stoneDark = Color3.fromRGB(56, 51, 47)
	local stoneRim = Color3.fromRGB(88, 80, 72)
	local oreCol = if oreKind == "Iron" then Color3.fromRGB(204, 214, 226) else Color3.fromRGB(218, 128, 66)
	local oreRefl = if oreKind == "Iron" then 0.28 else 0.18

	local function makeStonePart(name: string, size: Vector3, col: Color3, mat: Enum.Material, refl: number?): Part
		local p = makePart(name, size, col, mat, false)
		p.Massless = true
		p.Reflectance = refl or 0
		p.Parent = model
		return p
	end

	-- Root collider sized for hulking golem (4.2 x 5.4 x 3.4, HipHeight 1.1 -> center = groundY + 3.8!)
	local hrp = makePart("HumanoidRootPart", Vector3.new(4.2, 5.4, 3.4), stoneMain, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.Parent = model

	local torso = makeStonePart("Torso", Vector3.new(4.4, 3.6, 2.8), stoneMain, Enum.Material.Rock)
	-- Faceless monolithic head stone (zero eyes or mouth — pure weathered cavern crag!)
	local head = makeStonePart("Head", Vector3.new(2.2, 1.75, 2.0), stoneDark, Enum.Material.Slate)
	local leftArm = makeStonePart("LeftArm", Vector3.new(1.7, 4.3, 1.7), stoneMain, Enum.Material.Rock)
	local rightArm = makeStonePart("RightArm", Vector3.new(1.7, 4.3, 1.7), stoneMain, Enum.Material.Rock)
	local leftLeg = makeStonePart("LeftLeg", Vector3.new(1.75, 2.8, 1.85), stoneDark, Enum.Material.Slate)
	local rightLeg = makeStonePart("RightLeg", Vector3.new(1.75, 2.8, 1.85), stoneDark, Enum.Material.Slate)

	local ceilPos: Vector3? = nil
	local startPos = spawnPos
	if ambushMode == "Ceiling" and ceilingY then
		ceilPos = Vector3.new(spawnPos.X, ceilingY - 2.6, spawnPos.Z)
		startPos = ceilPos
	end
	local baseCF = CFrame.new(startPos) * CFrame.Angles(0, math.rad(yawDeg), 0)

	hrp.CFrame = baseCF
	torso.CFrame = baseCF * CFrame.new(0, 0.7, 0)
	head.CFrame = torso.CFrame * CFrame.new(0, 2.25, -0.15)
	leftArm.CFrame = torso.CFrame * CFrame.new(-3.05, -0.4, 0)
	rightArm.CFrame = torso.CFrame * CFrame.new(3.05, -0.4, 0)
	leftLeg.CFrame = torso.CFrame * CFrame.new(-1.25, -3.15, 0)
	rightLeg.CFrame = torso.CFrame * CFrame.new(1.25, -3.15, 0)

	-- Articulated Motor6D joints for smooth procedural 60 FPS Golem animations
	createMotor("BodyMotor", hrp, torso, CFrame.new(0, 0.7, 0), CFrame.identity)
	createMotor("HeadMotor", torso, head, CFrame.new(0, 2.25, -0.15), CFrame.identity)
	createMotor("LeftArmMotor", torso, leftArm, CFrame.new(-3.05, 1.15, 0), CFrame.new(0, 1.55, 0))
	createMotor("RightArmMotor", torso, rightArm, CFrame.new(3.05, 1.15, 0), CFrame.new(0, 1.55, 0))
	createMotor("LeftLegMotor", torso, leftLeg, CFrame.new(-1.25, -1.75, 0), CFrame.new(0, 1.4, 0))
	createMotor("RightLegMotor", torso, rightLeg, CFrame.new(1.25, -1.75, 0), CFrame.new(0, 1.4, 0))

	-- Layered rugged boulder armor plates & protruding metallic Copper/Iron ore crystals!
	local chestRidge = makeStonePart("ChestRidge", Vector3.new(3.6, 2.0, 1.2), stoneRim, Enum.Material.Rock)
	weldParts(torso, chestRidge, CFrame.new(0, 0.4, -1.25) * CFrame.Angles(0.08, 0, 0))
	local backHump = makeStonePart("BackHump", Vector3.new(3.9, 2.8, 1.6), stoneDark, Enum.Material.Slate)
	weldParts(torso, backHump, CFrame.new(0, 0.7, 1.35) * CFrame.Angles(-0.14, 0, 0))
	local shoulderL = makeStonePart("ShoulderCapL", Vector3.new(2.2, 1.7, 2.3), stoneRim, Enum.Material.Rock)
	weldParts(leftArm, shoulderL, CFrame.new(-0.15, 1.5, 0) * CFrame.Angles(0, 0, 0.16))
	local shoulderR = makeStonePart("ShoulderCapR", Vector3.new(2.2, 1.7, 2.3), stoneRim, Enum.Material.Rock)
	weldParts(rightArm, shoulderR, CFrame.new(0.15, 1.5, 0) * CFrame.Angles(0, 0, -0.16))
	local fistL = makeStonePart("FistL", Vector3.new(2.15, 1.9, 2.1), stoneDark, Enum.Material.Rock)
	weldParts(leftArm, fistL, CFrame.new(0, -1.7, -0.1))
	local fistR = makeStonePart("FistR", Vector3.new(2.15, 1.9, 2.1), stoneDark, Enum.Material.Rock)
	weldParts(rightArm, fistR, CFrame.new(0, -1.7, -0.1))
	local browRidge = makeStonePart("HeadCrown", Vector3.new(1.8, 0.85, 1.65), stoneRim, Enum.Material.Rock)
	weldParts(head, browRidge, CFrame.new(0.1, 0.85, 0.1) * CFrame.Angles(0.12, 0.25, -0.08))

	-- Protruding metallic Ore Chunks (Copper or Iron!) embedded in shoulders, back, chest & fists
	local oreSpecs = {
		{ parent = leftArm, sz = Vector3.new(1.15, 1.35, 1.1), cf = CFrame.new(-0.95, 1.9, -0.2) * CFrame.Angles(0.25, 0.4, 0.48) },
		{ parent = rightArm, sz = Vector3.new(1.25, 1.45, 1.15), cf = CFrame.new(0.98, 1.85, 0.25) * CFrame.Angles(-0.22, -0.3, -0.52) },
		{ parent = torso, sz = Vector3.new(1.4, 1.2, 1.25), cf = CFrame.new(1.1, 0.8, -1.55) * CFrame.Angles(0.32, -0.45, 0.20) },
		{ parent = torso, sz = Vector3.new(1.65, 1.55, 1.4), cf = CFrame.new(-0.6, 1.55, 1.85) * CFrame.Angles(-0.35, 0.5, -0.25) },
		{ parent = torso, sz = Vector3.new(1.3, 1.4, 1.25), cf = CFrame.new(1.25, 0.35, 1.75) * CFrame.Angles(0.28, -0.35, 0.42) },
		{ parent = rightArm, sz = Vector3.new(0.95, 1.05, 0.95), cf = CFrame.new(0.85, -1.4, -0.45) * CFrame.Angles(0.2, 0.5, -0.3) },
		{ parent = head, sz = Vector3.new(0.8, 0.95, 0.8), cf = CFrame.new(-0.7, 0.9, 0.25) * CFrame.Angles(-0.2, 0.4, 0.38) },
	}
	for idx, ospec in oreSpecs do
		local oreChunk = makeStonePart("OreCrystal_" .. tostring(idx), ospec.sz, oreCol, Enum.Material.Metal, oreRefl)
		weldParts(ospec.parent, oreChunk, ospec.cf)
	end

	-- Start disguised (anchored on floor or ceiling!)
	hrp.Anchored = true
	hrp.CanCollide = false

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.HipHeight = 1.1
	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = 0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model

	model.PrimaryPart = hrp
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("EnemyArchetype", def.archetype)
	model:SetAttribute("EnemySizeClass", def.sizeClass)
	model:SetAttribute("EnemyComboStep", 1)
	model:SetAttribute("EnemyDefense", def.defense)
	model:SetAttribute("EnemyStaggerDuration", def.staggerDuration)
	model:SetAttribute("EnemyPoise", def.poiseMax)
	model:SetAttribute("EnemyPoiseMax", def.poiseMax)
	model:SetAttribute("EnemyHeavyImmovable", true)
	model:SetAttribute("AmbushMode", ambushMode)
	model:SetAttribute("OreKind", oreKind)
	model:SetAttribute("EnemyDisplayName", def.displayName)
	model:SetAttribute("EnemyState", "Burrowed")
	model:SetAttribute("EnemyAnim", if ambushMode == "Ceiling" then "LivingRock_DisguisedCeiling" else "LivingRock_DisguisedFloor")
	model:SetAttribute("EnemyAnimSpeed", 1)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphT", 0)

	model.Parent = getEnemiesFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	return model, hum, hrp, ceilPos
end

-- Build a Prairie Mossbud from the user's Pebble model in ReplicatedStorage["ModelEnemies/NPC"].Pebble
-- (with defensive FlowerWeld + invisible Head attachment for nameplate/stagger stars + procedural fallback).
local function buildMossbudModel(
	def: EnemyConfig.EnemyDef,
	spawnPos: Vector3,
	yawDeg: number
): (Model, Humanoid, BasePart)
	local modelFolder = ReplicatedStorage:FindFirstChild("ModelEnemies/NPC")
	local template = if modelFolder then modelFolder:FindFirstChild("Pebble") else nil
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
	else
		model = buildFallbackMossbudModel()
	end
	model.Name = def.displayName

	-- Strip any stray scripts inside the cloned model
	for _, desc in model:GetDescendants() do
		if desc:IsA("BaseScript") then
			desc:Destroy()
		end
	end

	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local bodyInst = model:FindFirstChild("Body")
	local humInst = model:FindFirstChildOfClass("Humanoid")
	if not (hrpInst and hrpInst:IsA("BasePart") and bodyInst and bodyInst:IsA("BasePart") and humInst) then
		model:Destroy()
		model = buildFallbackMossbudModel()
		model.Name = def.displayName
		hrpInst = model:FindFirstChild("HumanoidRootPart")
		bodyInst = model:FindFirstChild("Body")
		humInst = model:FindFirstChildOfClass("Humanoid")
	end

	local hrp = hrpInst :: BasePart
	local body = bodyInst :: BasePart
	local hum = humInst :: Humanoid

	-- Ensure Flower is directly under Model and cleanly welded to Body even if source model wasn't re-saved yet
	local flowerInst = model:FindFirstChild("Flower", true)
	if flowerInst and flowerInst:IsA("BasePart") then
		if flowerInst.Parent ~= model then
			flowerInst.Parent = model
		end
		local hasValidWeld = false
		for _, ch in flowerInst:GetChildren() do
			if ch:IsA("WeldConstraint") and ((ch.Part0 == body and ch.Part1 == flowerInst) or (ch.Part0 == flowerInst and ch.Part1 == body)) then
				hasValidWeld = true
				break
			end
		end
		if not hasValidWeld then
			local w = Instance.new("WeldConstraint")
			w.Name = "FlowerWeld"
			w.Part0 = body
			w.Part1 = flowerInst
			w.Parent = flowerInst
		end
	end

	-- Ensure every part is unanchored; non-HRP parts are massless & non-colliding so Humanoid moves smoothly
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			if desc == hrp then
				desc.Transparency = 1
				desc.CanCollide = false -- burrowed initially; enabled on emerge
			else
				desc.CanCollide = false
				desc.CanTouch = false
				desc.Massless = true
			end
		end
	end

	configureSmallCrawlerPhysics(hrp, hum)
	model.PrimaryPart = hrp
	local baseCF = CFrame.new(spawnPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	model:PivotTo(baseCF)

	-- Invisible massless Head welded above Body so overhead nameplate & stagger stars track Mossbud cleanly
	local headInst = model:FindFirstChild("Head")
	if not (headInst and headInst:IsA("BasePart")) then
		local head = makePart("Head", Vector3.new(1.2, 0.8, 1.2), Color3.fromRGB(190, 104, 98), Enum.Material.SmoothPlastic, false)
		head.Transparency = 1
		head.CanQuery = false
		head.CanTouch = false
		head.Massless = true
		head.Parent = model
		weldParts(body, head, CFrame.new(0, 2.05, 0))
	end

	-- Start burrowed underground in camouflage among Prairie red flowers
	hrp.Anchored = true
	hrp.CanCollide = false

	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = 0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("EnemyArchetype", def.archetype)
	model:SetAttribute("EnemySizeClass", def.sizeClass)
	model:SetAttribute("EnemyComboStep", 1)
	model:SetAttribute("EnemyDefense", def.defense)
	model:SetAttribute("EnemyStaggerDuration", def.staggerDuration)
	model:SetAttribute("EnemyPoise", def.poiseMax)
	model:SetAttribute("EnemyPoiseMax", def.poiseMax)
	model:SetAttribute("EnemyDisplayName", def.displayName)
	model:SetAttribute("EnemyState", "Burrowed")
	model:SetAttribute("EnemyAnim", "Mossbud_Burrowed")
	model:SetAttribute("EnemyAnimSpeed", 1)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphT", 0)

	model.Parent = getEnemiesFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	return model, hum, hrp
end

-- Build a Passive/Neutral Cave Pebble cloned from ReplicatedStorage["ModelEnemies/NPC"].Pebble:
-- removes head Flower completely & blends stone body colors/materials with Bandit Mine walls!
local function buildPebbleModel(
	def: EnemyConfig.EnemyDef,
	spawnPos: Vector3,
	yawDeg: number
): (Model, Humanoid, BasePart)
	local modelFolder = ReplicatedStorage:FindFirstChild("ModelEnemies/NPC")
	local template = if modelFolder then modelFolder:FindFirstChild("Pebble") else nil
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
	else
		model = buildFallbackMossbudModel()
	end
	model.Name = def.displayName

	for _, desc in model:GetDescendants() do
		if desc:IsA("BaseScript") then
			desc:Destroy()
		end
	end

	-- Remove the red Flower so Cave Pebble looks purely like a smooth cave rock creature!
	local flowerInst = model:FindFirstChild("Flower", true)
	if flowerInst then
		flowerInst:Destroy()
	end

	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local bodyInst = model:FindFirstChild("Body")
	local humInst = model:FindFirstChildOfClass("Humanoid")
	if not (hrpInst and hrpInst:IsA("BasePart") and bodyInst and bodyInst:IsA("BasePart") and humInst) then
		model:Destroy()
		model = buildFallbackMossbudModel()
		local f2 = model:FindFirstChild("Flower", true)
		if f2 then
			f2:Destroy()
		end
		model.Name = def.displayName
		hrpInst = model:FindFirstChild("HumanoidRootPart")
		bodyInst = model:FindFirstChild("Body")
		humInst = model:FindFirstChildOfClass("Humanoid")
	end

	local hrp = hrpInst :: BasePart
	local body = bodyInst :: BasePart
	local hum = humInst :: Humanoid

	-- Blend rock body & legs naturally with Bandit Mine stone walls (warm grey-brown cave rock & slate!)
	local caveRockCol = Color3.fromRGB(84, 78, 72)
	local caveSlateCol = Color3.fromRGB(64, 59, 54)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			if desc == hrp then
				desc.Transparency = 1
				desc.CanCollide = true
			else
				desc.CanCollide = false
				desc.CanTouch = false
				desc.Massless = true
				local nm = desc.Name
				if nm == "Body" then
					desc.Color = caveRockCol
					desc.Material = Enum.Material.Rock
				elseif nm == "Rock1" or nm == "Rock2" then
					desc.Color = caveSlateCol
					desc.Material = Enum.Material.Slate
				elseif nm == "LeftLeg" or nm == "RightLeg" then
					desc.Color = caveSlateCol
					desc.Material = Enum.Material.Slate
				end
			end
		end
	end

	configureSmallCrawlerPhysics(hrp, hum)
	model.PrimaryPart = hrp
	local baseCF = CFrame.new(spawnPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	model:PivotTo(baseCF)

	-- Invisible massless Head welded above Body for overhead nameplate & stagger stars
	local headInst = model:FindFirstChild("Head")
	if not (headInst and headInst:IsA("BasePart")) then
		local head = makePart("Head", Vector3.new(1.2, 0.8, 1.2), caveRockCol, Enum.Material.SmoothPlastic, false)
		head.Transparency = 1
		head.CanQuery = false
		head.CanTouch = false
		head.Massless = true
		head.Parent = model
		weldParts(body, head, CFrame.new(0, 1.85, 0))
	end

	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = def.walkSpeed
	hum.AutoRotate = true
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("EnemyArchetype", def.archetype)
	model:SetAttribute("EnemySizeClass", def.sizeClass)
	model:SetAttribute("EnemyComboStep", 1)
	model:SetAttribute("EnemyDefense", def.defense)
	model:SetAttribute("EnemyStaggerDuration", def.staggerDuration)
	model:SetAttribute("EnemyPoise", def.poiseMax)
	model:SetAttribute("EnemyPoiseMax", def.poiseMax)
	model:SetAttribute("EnemyDisplayName", def.displayName)
	model:SetAttribute("EnemyNeutral", true)
	model:SetAttribute("EnemyState", "Idle")
	model:SetAttribute("EnemyAnim", "Pebble_Idle")
	model:SetAttribute("EnemyAnimSpeed", 1)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphT", 0)

	model.Parent = getEnemiesFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	return model, hum, hrp
end

-- Build a Faceless Ambush Stone Golem (Living Rock): larger than R6 player (~7.6 studs tall),
-- matching Bandit Mine cave rock/slate tones with protruding metallic Copper or Iron Ore crystals!
local function buildLivingRockModel(
	def: EnemyConfig.EnemyDef,
	spawnPos: Vector3,
	yawDeg: number,
	ambushMode: "Floor" | "Ceiling",
	ceilingY: number?,
	oreKind: "Copper" | "Iron"
): (Model, Humanoid, BasePart, Vector3?)
	local model = Instance.new("Model")
	model.Name = def.displayName

	local stoneMain = Color3.fromRGB(72, 66, 60)
	local stoneDark = Color3.fromRGB(56, 51, 47)
	local stoneRim = Color3.fromRGB(88, 80, 72)
	local oreCol = if oreKind == "Iron" then Color3.fromRGB(204, 214, 226) else Color3.fromRGB(218, 128, 66)
	local oreRefl = if oreKind == "Iron" then 0.28 else 0.18

	local function makeStonePart(name: string, size: Vector3, col: Color3, mat: Enum.Material, refl: number?): Part
		local p = makePart(name, size, col, mat, false)
		p.Massless = true
		p.Reflectance = refl or 0
		p.Parent = model
		return p
	end

	-- Root collider sized for hulking golem (4.2 x 5.4 x 3.4, HipHeight 1.1 -> center = groundY + 3.8!)
	local hrp = makePart("HumanoidRootPart", Vector3.new(4.2, 5.4, 3.4), stoneMain, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.Parent = model

	local torso = makeStonePart("Torso", Vector3.new(4.4, 3.6, 2.8), stoneMain, Enum.Material.Rock)
	-- Faceless monolithic head stone (zero eyes or mouth — pure weathered cavern crag!)
	local head = makeStonePart("Head", Vector3.new(2.2, 1.75, 2.0), stoneDark, Enum.Material.Slate)
	local leftArm = makeStonePart("LeftArm", Vector3.new(1.7, 4.3, 1.7), stoneMain, Enum.Material.Rock)
	local rightArm = makeStonePart("RightArm", Vector3.new(1.7, 4.3, 1.7), stoneMain, Enum.Material.Rock)
	local leftLeg = makeStonePart("LeftLeg", Vector3.new(1.75, 2.8, 1.85), stoneDark, Enum.Material.Slate)
	local rightLeg = makeStonePart("RightLeg", Vector3.new(1.75, 2.8, 1.85), stoneDark, Enum.Material.Slate)

	local ceilPos: Vector3? = nil
	local startPos = spawnPos
	if ambushMode == "Ceiling" and ceilingY then
		ceilPos = Vector3.new(spawnPos.X, ceilingY - 2.6, spawnPos.Z)
		startPos = ceilPos
	end
	local baseCF = CFrame.new(startPos) * CFrame.Angles(0, math.rad(yawDeg), 0)

	hrp.CFrame = baseCF
	torso.CFrame = baseCF * CFrame.new(0, 0.7, 0)
	head.CFrame = torso.CFrame * CFrame.new(0, 2.25, -0.15)
	leftArm.CFrame = torso.CFrame * CFrame.new(-3.05, -0.4, 0)
	rightArm.CFrame = torso.CFrame * CFrame.new(3.05, -0.4, 0)
	leftLeg.CFrame = torso.CFrame * CFrame.new(-1.25, -3.15, 0)
	rightLeg.CFrame = torso.CFrame * CFrame.new(1.25, -3.15, 0)

	-- Articulated Motor6D joints for smooth procedural 60 FPS Golem animations
	createMotor("BodyMotor", hrp, torso, CFrame.new(0, 0.7, 0), CFrame.identity)
	createMotor("HeadMotor", torso, head, CFrame.new(0, 2.25, -0.15), CFrame.identity)
	createMotor("LeftArmMotor", torso, leftArm, CFrame.new(-3.05, 1.15, 0), CFrame.new(0, 1.55, 0))
	createMotor("RightArmMotor", torso, rightArm, CFrame.new(3.05, 1.15, 0), CFrame.new(0, 1.55, 0))
	createMotor("LeftLegMotor", torso, leftLeg, CFrame.new(-1.25, -1.75, 0), CFrame.new(0, 1.4, 0))
	createMotor("RightLegMotor", torso, rightLeg, CFrame.new(1.25, -1.75, 0), CFrame.new(0, 1.4, 0))

	-- Layered rugged boulder armor plates & protruding metallic Copper/Iron ore crystals!
	local chestRidge = makeStonePart("ChestRidge", Vector3.new(3.6, 2.0, 1.2), stoneRim, Enum.Material.Rock)
	weldParts(torso, chestRidge, CFrame.new(0, 0.4, -1.25) * CFrame.Angles(0.08, 0, 0))
	local backHump = makeStonePart("BackHump", Vector3.new(3.9, 2.8, 1.6), stoneDark, Enum.Material.Slate)
	weldParts(torso, backHump, CFrame.new(0, 0.7, 1.35) * CFrame.Angles(-0.14, 0, 0))
	local shoulderL = makeStonePart("ShoulderCapL", Vector3.new(2.2, 1.7, 2.3), stoneRim, Enum.Material.Rock)
	weldParts(leftArm, shoulderL, CFrame.new(-0.15, 1.5, 0) * CFrame.Angles(0, 0, 0.16))
	local shoulderR = makeStonePart("ShoulderCapR", Vector3.new(2.2, 1.7, 2.3), stoneRim, Enum.Material.Rock)
	weldParts(rightArm, shoulderR, CFrame.new(0.15, 1.5, 0) * CFrame.Angles(0, 0, -0.16))
	local fistL = makeStonePart("FistL", Vector3.new(2.15, 1.9, 2.1), stoneDark, Enum.Material.Rock)
	weldParts(leftArm, fistL, CFrame.new(0, -1.7, -0.1))
	local fistR = makeStonePart("FistR", Vector3.new(2.15, 1.9, 2.1), stoneDark, Enum.Material.Rock)
	weldParts(rightArm, fistR, CFrame.new(0, -1.7, -0.1))
	local browRidge = makeStonePart("HeadCrown", Vector3.new(1.8, 0.85, 1.65), stoneRim, Enum.Material.Rock)
	weldParts(head, browRidge, CFrame.new(0.1, 0.85, 0.1) * CFrame.Angles(0.12, 0.25, -0.08))

	-- Protruding metallic Ore Chunks (Copper or Iron!) embedded in shoulders, back, chest & fists
	local oreSpecs = {
		{ parent = leftArm, sz = Vector3.new(1.15, 1.35, 1.1), cf = CFrame.new(-0.95, 1.9, -0.2) * CFrame.Angles(0.25, 0.4, 0.48) },
		{ parent = rightArm, sz = Vector3.new(1.25, 1.45, 1.15), cf = CFrame.new(0.98, 1.85, 0.25) * CFrame.Angles(-0.22, -0.3, -0.52) },
		{ parent = torso, sz = Vector3.new(1.4, 1.2, 1.25), cf = CFrame.new(1.1, 0.8, -1.55) * CFrame.Angles(0.32, -0.45, 0.20) },
		{ parent = torso, sz = Vector3.new(1.65, 1.55, 1.4), cf = CFrame.new(-0.6, 1.55, 1.85) * CFrame.Angles(-0.35, 0.5, -0.25) },
		{ parent = torso, sz = Vector3.new(1.3, 1.4, 1.25), cf = CFrame.new(1.25, 0.35, 1.75) * CFrame.Angles(0.28, -0.35, 0.42) },
		{ parent = rightArm, sz = Vector3.new(0.95, 1.05, 0.95), cf = CFrame.new(0.85, -1.4, -0.45) * CFrame.Angles(0.2, 0.5, -0.3) },
		{ parent = head, sz = Vector3.new(0.8, 0.95, 0.8), cf = CFrame.new(-0.7, 0.9, 0.25) * CFrame.Angles(-0.2, 0.4, 0.38) },
	}
	for idx, ospec in oreSpecs do
		local oreChunk = makeStonePart("OreCrystal_" .. tostring(idx), ospec.sz, oreCol, Enum.Material.Metal, oreRefl)
		weldParts(ospec.parent, oreChunk, ospec.cf)
	end

	-- Start disguised (anchored on floor or ceiling!)
	hrp.Anchored = true
	hrp.CanCollide = false

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.HipHeight = 1.1
	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = 0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model

	model.PrimaryPart = hrp
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("EnemyArchetype", def.archetype)
	model:SetAttribute("EnemySizeClass", def.sizeClass)
	model:SetAttribute("EnemyComboStep", 1)
	model:SetAttribute("EnemyDefense", def.defense)
	model:SetAttribute("EnemyStaggerDuration", def.staggerDuration)
	model:SetAttribute("EnemyPoise", def.poiseMax)
	model:SetAttribute("EnemyPoiseMax", def.poiseMax)
	model:SetAttribute("EnemyHeavyImmovable", true)
	model:SetAttribute("AmbushMode", ambushMode)
	model:SetAttribute("OreKind", oreKind)
	model:SetAttribute("EnemyDisplayName", def.displayName)
	model:SetAttribute("EnemyState", "Burrowed")
	model:SetAttribute("EnemyAnim", if ambushMode == "Ceiling" then "LivingRock_DisguisedCeiling" else "LivingRock_DisguisedFloor")
	model:SetAttribute("EnemyAnimSpeed", 1)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	model:SetAttribute("EnemyTelegraph", "")
	model:SetAttribute("EnemyTelegraphT", 0)

	model.Parent = getEnemiesFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	return model, hum, hrp, ceilPos
end

-- Write order per Enemy Animation State Protocol: Anim, Speed, Loop first, AnimT LAST!
local function setEnemyAnim(model: Model, animName: string, speed: number, loop: boolean)
	model:SetAttribute("EnemyAnim", animName)
	model:SetAttribute("EnemyAnimSpeed", speed)
	model:SetAttribute("EnemyAnimLoop", loop)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
end

local function setEnemyState(agent: ThiefAgent, newState: EnemyState)
	if agent.state == newState then
		return
	end
	agent.state = newState
	agent.stateEnteredAt = os.clock()
	agent.model:SetAttribute("EnemyState", newState)
	agent.model:SetAttribute("EnemyStateT", workspace:GetServerTimeNow())
end

local function releaseToken(agent: ThiefAgent)
	if agent.hasToken and agent.target then
		local cur = targetTokens[agent.target] or 0
		targetTokens[agent.target] = math.max(0, cur - 1)
	end
	agent.hasToken = false
end

local function tryAcquireToken(agent: ThiefAgent, player: Player): boolean
	if agent.hasToken and agent.target == player then
		return true
	end
	releaseToken(agent)
	local cur = targetTokens[player] or 0
	if cur >= EnemyConfig.MaxAttackersPerTarget then
		return false
	end
	targetTokens[player] = cur + 1
	agent.hasToken = true
	return true
end

-- Data-driven horizontal cone hitbox check (Hitboxes and Hit Detection.md)
local function isTargetInCone(
	originCF: CFrame,
	targetPos: Vector3,
	reach: number,
	halfAngleDeg: number,
	heightTol: number,
	bodyRadius: number
): boolean
	local offset = targetPos - originCF.Position
	if math.abs(offset.Y) > heightTol then
		return false
	end
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local dist = flat.Magnitude
	if dist > reach + bodyRadius then
		return false
	end
	if dist < bodyRadius or halfAngleDeg >= 180 then
		return true
	end
	local look = Vector3.new(originCF.LookVector.X, 0, originCF.LookVector.Z)
	if look.Magnitude < 1e-4 then
		return true
	end
	local cosA = look.Unit:Dot(flat / dist)
	local extra = math.deg(math.asin(math.clamp(bodyRadius / dist, 0, 1)))
	return cosA >= math.cos(math.rad(halfAngleDeg + extra))
end

local function findNearestTarget(agent: ThiefAgent): (Player?, number)
	local bestPlayer: Player? = nil
	local bestDist = math.huge
	local refPos = if agent.def.archetype == "LivingRock" and agent.state == "Burrowed" then agent.homePos else agent.root.Position
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hum and hum.Health > 0 and hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
			if agent.def.archetype == "LivingRock" and agent.state == "Burrowed" and agent.ambushMode == "Ceiling" and agent.ceilingPos then
				-- Ceiling Living Rock ambushes when a player passes underneath its cavern ceiling perch!
				local flatD = Vector3.new(hrp.Position.X - agent.homePos.X, 0, hrp.Position.Z - agent.homePos.Z).Magnitude
				local validY = hrp.Position.Y >= (agent.homePos.Y - 6.0) and hrp.Position.Y <= (agent.ceilingPos.Y + 3.0)
				if validY and flatD <= agent.def.aggroRange and flatD < bestDist then
					bestDist = flatD
					bestPlayer = p
				end
			else
				local d = (hrp.Position - refPos).Magnitude
				local fromHome = (hrp.Position - agent.homePos).Magnitude
				if d <= agent.def.aggroRange and fromHome <= agent.def.leashRange and d < bestDist then
					bestDist = d
					bestPlayer = p
				end
			end
		end
	end
	return bestPlayer, bestDist
end

local function pickPattern(agent: ThiefAgent, dist: number, now: number): EnemyConfig.AttackPattern?
	if now < agent.comboCooldownUntil then
		return nil
	end
	local total = 0
	local valid: { { pat: EnemyConfig.AttackPattern, w: number } } = {}
	for _, pat in agent.def.patterns do
		local heavyReady = (not pat.usesHeavy) or (now >= agent.heavyCooldownUntil)
		if dist <= pat.maxRange and heavyReady then
			-- Slightly reduce chance of repeating the exact same pattern twice so mix-ups feel unpredictable
			local w = if pat.id == agent.lastPatternId then pat.weight * 0.5 else pat.weight
			table.insert(valid, { pat = pat, w = w })
			total += w
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for _, entry in valid do
		roll -= entry.w
		if roll <= 0 then
			return entry.pat
		end
	end
	return valid[#valid].pat
end

local function faceFlat(root: BasePart, dir: Vector3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude > 1e-4 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
end

local function collectAlivePlayerMinions(): { Model }
	local out: { Model } = {}
	local folder = workspace:FindFirstChild("PlayerMinions")
	if not folder then
		return out
	end
	for _, ch in folder:GetChildren() do
		if ch:IsA("Model") then
			local hum = ch:FindFirstChildOfClass("Humanoid")
			local hrp = ch:FindFirstChild("HumanoidRootPart")
			if hum and hum.Health > 0 and hrp and hrp:IsA("BasePart") then
				table.insert(out, ch)
			end
		end
	end
	return out
end

local function findNearestPlayerMinion(agent: ThiefAgent): (Model?, number)
	local bestMinion: Model? = nil
	local bestDist = math.huge
	local refPos = if agent.def.archetype == "LivingRock" and agent.state == "Burrowed" then agent.homePos else agent.root.Position
	for _, m in collectAlivePlayerMinions() do
		local hrp = m:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
			local d = (hrp.Position - refPos).Magnitude
			local fromHome = (hrp.Position - agent.homePos).Magnitude
			if d <= agent.def.aggroRange and fromHome <= agent.def.leashRange and d < bestDist then
				bestDist = d
				bestMinion = m
			end
		end
	end
	return bestMinion, bestDist
end

local function buildEnvRaycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local exclude: { Instance } = {}
	local enemiesFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemiesFolder then
		table.insert(exclude, enemiesFolder)
	end
	local minionsFolder = workspace:FindFirstChild("PlayerMinions")
	if minionsFolder then
		table.insert(exclude, minionsFolder)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	return params
end

-- Verifies a candidate dash direction has no blocking wall, solid ground (no cliff drop), and stays inside safe leash bounds
local function findSafeDashDir(agent: ThiefAgent, baseVec: Vector3, dist: number, anglesDeg: { number }): Vector3?
	local flat = Vector3.new(baseVec.X, 0, baseVec.Z)
	if flat.Magnitude < 1e-4 then
		return nil
	end
	local baseDir = flat.Unit
	local origin = agent.root.Position
	local rayParams = buildEnvRaycastParams()

	for _, deg in anglesDeg do
		local rad = math.rad(deg)
		local c = math.cos(rad)
		local s = math.sin(rad)
		local dir = Vector3.new(baseDir.X * c - baseDir.Z * s, 0, baseDir.X * s + baseDir.Z * c).Unit

		-- 1. Wall check at torso height so Thief/Brute never clips into rocks/fences/buildings
		local wallHit = workspace:Raycast(origin + Vector3.new(0, 0.5, 0), dir * (dist + 2.4), rayParams)
		if wallHit then
			continue
		end

		-- 2. Ground / cliff-edge check at 33%, 66%, and 100% of full player-length dash distance
		local p1 = origin + dir * (dist * 0.33)
		local p2 = origin + dir * (dist * 0.66)
		local endPos = origin + dir * dist
		local f1 = workspace:Raycast(p1 + Vector3.new(0, 3.0, 0), Vector3.new(0, -9.5, 0), rayParams)
		local f2 = workspace:Raycast(p2 + Vector3.new(0, 3.0, 0), Vector3.new(0, -9.5, 0), rayParams)
		local endFloor = workspace:Raycast(endPos + Vector3.new(0, 3.0, 0), Vector3.new(0, -9.5, 0), rayParams)
		if not (f1 and f2 and endFloor) then
			continue
		end
		local baseFloorY = origin.Y - 3.0
		if math.abs(f1.Position.Y - baseFloorY) > 3.6
			or math.abs(f2.Position.Y - baseFloorY) > 3.8
			or math.abs(endFloor.Position.Y - baseFloorY) > 4.2
		then
			continue
		end

		-- 3. Keep inside Prairie fighting zone & within leash range
		if endPos.X < 58 or WorldZones.IsSafePosition(endPos) then
			continue
		end
		if (endPos - agent.homePos).Magnitude > math.max(12, agent.def.leashRange - 4) then
			continue
		end

		return dir
	end
	return nil
end

local function tryStartDash(agent: ThiefAgent, mode: "Backstep" | "Approach", refPos: Vector3, now: number): boolean
	if agent.def.archetype == "Mossbud" or agent.def.archetype == "Pebble" or agent.def.archetype == "LivingRock" then
		return false
	end
	if agent.state == "Dead" or agent.state == "Staggered" or agent.state == "Hitstun" or agent.state == "ParryRecoil" or agent.state == "Backstep" then
		return false
	end
	if now < agent.backstepCooldownUntil then
		return false
	end

	local isBrute = (agent.def.archetype == "ArmoredThief")
	local baseVec: Vector3
	local spd: number
	local angles: { number }
	if mode == "Approach" then
		baseVec = Vector3.new(refPos.X - agent.root.Position.X, 0, refPos.Z - agent.root.Position.Z)
		spd = if isBrute then APPROACH_SPEED_BRUTE else APPROACH_SPEED_THIEF
		-- Prefer slight diagonal flanking approach left/right before straight forward
		if rng:NextNumber() < 0.5 then
			angles = { -22, 22, 0 }
		else
			angles = { 22, -22, 0 }
		end
	else
		baseVec = Vector3.new(agent.root.Position.X - refPos.X, 0, agent.root.Position.Z - refPos.Z)
		spd = if isBrute then BACKSTEP_SPEED_BRUTE else BACKSTEP_SPEED_THIEF
		angles = { 0, -28, 28 }
	end
	if baseVec.Magnitude < 1e-4 then
		baseVec = if mode == "Approach" then agent.root.CFrame.LookVector else -agent.root.CFrame.LookVector
	end

	local expectedDist = spd * BACKSTEP_DURATION * 0.925
	if mode == "Approach" then
		expectedDist = math.min(expectedDist, math.max(5.5, baseVec.Magnitude - 3.6))
	end
	local safeDir = findSafeDashDir(agent, baseVec, expectedDist, angles)
	if not safeDir and expectedDist > 10.5 then
		-- Fallback slightly shorter roll if terrain/wall sits behind full 16-stud distance
		spd *= 0.72
		safeDir = findSafeDashDir(agent, baseVec, expectedDist * 0.72, angles)
	end
	if not safeDir then
		return false
	end

	local cdMin = if isBrute then DASH_COOLDOWN_BRUTE_MIN else DASH_COOLDOWN_THIEF_MIN
	local cdMax = if isBrute then DASH_COOLDOWN_BRUTE_MAX else DASH_COOLDOWN_THIEF_MAX
	agent.backstepCooldownUntil = now + rng:NextNumber(cdMin, cdMax)
	agent.backstepStartedAt = now
	agent.backstepDir = safeDir
	agent.backstepSpeed = spd
	agent.backstepMode = mode
	agent.backstepLaunched = false
	agent.activeAttack = nil
	table.clear(agent.attackQueue)
	releaseToken(agent)

	stopHumanoidMove(agent.humanoid, agent.root)
	agent.humanoid.AutoRotate = false
	faceFlat(agent.root, refPos - agent.root.Position)

	setEnemyState(agent, "Backstep")
	agent.model:SetAttribute("EnemyBackstepDir", safeDir)
	agent.model:SetAttribute("EnemyTelegraphUnparryable", false)
	agent.model:SetAttribute("EnemyTelegraphHeavy", false)
	agent.model:SetAttribute("EnemyTelegraph", if mode == "Approach" then "ApproachDash" else "Backstep")
	agent.model:SetAttribute("EnemyTelegraphT", workspace:GetServerTimeNow())
	setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1.25, true)
	return true
end

local function startAttackStep(agent: ThiefAgent, stepId: EnemyConfig.AttackId, targetRoot: BasePart?, now: number): boolean
	local atk = agent.attackById[stepId]
	if not atk then
		return false
	end
	stopHumanoidMove(agent.humanoid, agent.root)
	agent.humanoid.AutoRotate = false
	agent.activeAttack = atk
	agent.attackStartedAt = now
	agent.lungeApplied = false
	agent.rollLaunched = false
	agent.rollStopped = false
	table.clear(agent.rollHitPlayers)
	table.clear(agent.rollHitModels)
	agent.hitIndex = 0
	if atk.heavy then
		agent.heavyCooldownUntil = now + atk.duration + agent.def.heavyCooldown
	end

	if targetRoot then
		local flatDir = Vector3.new(targetRoot.Position.X - agent.root.Position.X, 0, targetRoot.Position.Z - agent.root.Position.Z)
		if flatDir.Magnitude > 1e-4 then
			agent.attackDir = flatDir.Unit
		end
	else
		agent.attackDir = agent.root.CFrame.LookVector
	end
	faceFlat(agent.root, agent.attackDir)

	local wSpd = if agent.weaponSpec then agent.weaponSpec.speedMult else 1.0
	local spd = math.max(0.5, wSpd * agent.def.attackSpeedMult)
	setEnemyState(agent, "Attack")
	agent.model:SetAttribute("EnemyTelegraph", atk.id)
	agent.model:SetAttribute("EnemyTelegraphUnparryable", atk.unparryable == true)
	agent.model:SetAttribute("EnemyTelegraphHeavy", atk.heavy == true)
	agent.model:SetAttribute("EnemyTelegraphWindup", atk.windup)
	agent.model:SetAttribute("EnemyTelegraphT", workspace:GetServerTimeNow())
	setEnemyAnim(agent.model, agent.animPrefix .. atk.id, spd, false)
	return true
end

local function scaleAttackByDef(
	atk: EnemyConfig.AttackDef,
	def: EnemyConfig.EnemyDef,
	spec: WeaponCatalog.WeaponSpec?
): EnemyConfig.AttackDef
	local wSpd = if spec then spec.speedMult else 1.0
	local spd = math.max(0.5, wSpd * def.attackSpeedMult)
	local dmgMult = if spec then spec.damageMult else 1.0
	local reachMult = if spec then spec.reachMult else 1.0
	local kbMult = if spec then spec.knockbackMult else 1.0
	local scaledTimes: { number }? = nil
	if atk.hitTimes then
		local t: { number } = table.create(#atk.hitTimes)
		for idx, val in atk.hitTimes do
			t[idx] = val / spd
		end
		scaledTimes = t
	end
	local scaledDmgs: { number }? = nil
	if atk.hitDamages then
		local d: { number } = table.create(#atk.hitDamages)
		for idx, val in atk.hitDamages do
			d[idx] = math.max(1, math.floor(val * dmgMult + 0.5))
		end
		scaledDmgs = d
	end
	return {
		id = atk.id,
		range = atk.range * math.max(0.85, reachMult),
		reach = atk.reach * reachMult,
		halfAngleDeg = atk.halfAngleDeg,
		heightTol = atk.heightTol,
		windup = atk.windup / spd,
		hitTime = atk.hitTime / spd,
		hitTimes = scaledTimes,
		hitDamages = scaledDmgs,
		duration = atk.duration / spd,
		damage = math.max(1, math.floor(atk.damage * dmgMult + 0.5)),
		knockback = atk.knockback * kbMult,
		lungeSpeed = atk.lungeSpeed,
		rollSpeed = atk.rollSpeed,
		rollEndTime = if atk.rollEndTime then atk.rollEndTime / spd else nil,
		cooldown = atk.cooldown,
		heavy = atk.heavy,
		unparryable = atk.unparryable,
		jumpHeight = atk.jumpHeight,
		telegraphRadius = atk.telegraphRadius,
	}
end

local function isClearOfObstacles(pos: Vector3): boolean
	local world = workspace:FindFirstChild("HavenbrookWorld")
	local terrainFolder = if world then world:FindFirstChild("01_Terrain") else nil
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { workspace.Terrain }
	if terrainFolder then
		table.insert(exclude, terrainFolder)
	end
	local enemiesFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemiesFolder then
		table.insert(exclude, enemiesFolder)
	end
	params.FilterDescendantsInstances = exclude
	local hits = workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(3.6, 4.4, 3.6), params)
	for _, part in hits do
		if part.CanCollide then
			return false
		end
	end
	return true
end

local function pickWeaponForEnemy(def: EnemyConfig.EnemyDef): WeaponCatalog.WeaponSpec?
	if def.archetype == "Mossbud" or def.archetype == "Pebble" or def.archetype == "LivingRock" then
		return nil
	end
	if def.weaponPool and #def.weaponPool > 0 then
		local total = 0
		for _, wid in def.weaponPool do
			local spec = WeaponCatalog.Get(wid)
			if spec then
				total += math.max(1, spec.dropWeight)
			end
		end
		local roll = rng:NextNumber() * math.max(1, total)
		for _, wid in def.weaponPool do
			local spec = WeaponCatalog.Get(wid)
			if spec then
				roll -= math.max(1, spec.dropWeight)
				if roll <= 0 then
					return spec
				end
			end
		end
	end
	return WeaponCatalog.PickRandomThiefWeapon(rng)
end

local function pickRandomMeadowPosition(minXOverride: number?): (Vector3, number)
	local b = WorldZones.BanditSpawnBounds
	local minX = if minXOverride then math.max(b.minX, minXOverride) else b.minX
	local mirrorPos = WorldZones.Mirrors.bandit_overlook_mirror.interactPos
	local watchtowerPos = Vector3.new(142, 10, -148)
	local southCampPos = Vector3.new(236, 10, 248)
	for _ = 1, 54 do
		local x = rng:NextNumber(minX, b.maxX)
		local z = rng:NextNumber(b.minZ, b.maxZ)
		local gy = PrairieTerrainBuilder.SampleWalkableGround(x, z)
		if gy and gy >= 3.2 and gy <= 16.5 then
			local candidate = Vector3.new(x, gy + 3.0, z)
			local flatMirror = Vector3.new(candidate.X - mirrorPos.X, 0, candidate.Z - mirrorPos.Z).Magnitude
			local flatTower = Vector3.new(candidate.X - watchtowerPos.X, 0, candidate.Z - watchtowerPos.Z).Magnitude
			local flatSouth = Vector3.new(candidate.X - southCampPos.X, 0, candidate.Z - southCampPos.Z).Magnitude
			if not WorldZones.IsSafePosition(candidate) and flatMirror >= 18 and flatTower >= 14 and flatSouth >= 14 and isClearOfObstacles(candidate) then
				local spaced = true
				for _, ag in agents do
					if ag.state ~= "Dead" and (ag.homePos - candidate).Magnitude < b.minSpacing then
						spaced = false
						break
					end
				end
				if spaced then
					return candidate, rng:NextNumber(0, 360)
				end
			end
		end
	end
	local fallbackX = math.max(112, minX + 10)
	local fallbackY = PrairieTerrainBuilder.SampleWalkableGround(fallbackX, 4) or 4.0
	return Vector3.new(fallbackX + rng:NextNumber(-8, 8), fallbackY + 3.0, 4 + rng:NextNumber(-8, 8)), rng:NextNumber(0, 360)
end

local function buildTrainingDummy(pos: Vector3, index: number)
	local folder = workspace:FindFirstChild("TrainingDummies")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "TrainingDummies"
		folder.Parent = workspace
	end

	local m = Instance.new("Model")
	m.Name = "TestDummy_" .. tostring(index)
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local woodCol = Color3.fromRGB(112, 76, 46)
	local strawCol = Color3.fromRGB(192, 168, 92)
	local baseCF = CFrame.new(pos) * CFrame.Angles(0, math.rad(180), 0)

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), strawCol, Enum.Material.SmoothPlastic, false)
	hrp.Anchored = true
	hrp.Transparency = 1
	hrp.CFrame = baseCF
	hrp.Parent = m

	local post = makePart("WoodPost", Vector3.new(0.6, 5.2, 0.6), woodCol, Enum.Material.Wood, true)
	post.Anchored = true
	post.CFrame = baseCF * CFrame.new(0, -0.4, 0)
	post.Parent = m

	local torso = makePart("Torso", Vector3.new(1.9, 2.2, 1.1), strawCol, Enum.Material.Grass, true)
	torso.Anchored = true
	torso.CFrame = baseCF * CFrame.new(0, 0.2, 0)
	torso.Parent = m

	local crossBar = makePart("ArmsBar", Vector3.new(3.6, 0.5, 0.5), woodCol, Enum.Material.Wood, false)
	crossBar.Anchored = true
	crossBar.CFrame = baseCF * CFrame.new(0, 0.65, 0)
	crossBar.Parent = m

	local head = makePart("Head", Vector3.new(1.2, 1.2, 1.2), strawCol, Enum.Material.Grass, true)
	head.Anchored = true
	head.CFrame = baseCF * CFrame.new(0, 1.9, 0)
	head.Parent = m

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 1000
	hum.Health = 1000
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m

	m.PrimaryPart = hrp
	m:SetAttribute("IsTestDummy", true)
	m:SetAttribute("EnemyDisplayName", "Test Dummy")
	m.Parent = folder

	local lastHitT = 0
	hum.HealthChanged:Connect(function(hp: number)
		lastHitT = os.clock()
		if hp <= 5 then
			hum.Health = hum.MaxHealth
		end
	end)
	task.spawn(function()
		while m.Parent do
			task.wait(0.5)
			if hum.Health < hum.MaxHealth and (os.clock() - lastHitT) >= 3.5 then
				hum.Health = math.min(hum.MaxHealth, hum.Health + 120)
			end
		end
	end)
end

local function startMossbudEmerge(agent: ThiefAgent, attacker: Player?, now: number)
	if agent.state ~= "Burrowed" and agent.state ~= "Burrowing" then
		return
	end
	agent.target = attacker
	agent.root.Anchored = false
	agent.root.CanCollide = true
	agent.root.AssemblyLinearVelocity = Vector3.zero
	agent.humanoid.PlatformStand = false
	agent.humanoid.WalkSpeed = agent.def.walkSpeed
	agent.humanoid.AutoRotate = true
	agent.lastChasePos = agent.root.Position
	agent.chaseStallTime = 0
	if attacker and attacker.Character then
		local pHrp = attacker.Character:FindFirstChild("HumanoidRootPart")
		if pHrp and pHrp:IsA("BasePart") then
			faceFlat(agent.root, pHrp.Position - agent.root.Position)
		end
	end
	setEnemyState(agent, "Emerging")
	setEnemyAnim(agent.model, "Mossbud_Emerge", 1, false)
	combatFeedback:FireAllClients("MossPopOut", agent.model, nil, 0)
	if attacker and attacker.Character then
		combatFeedback:FireAllClients("AmbushAlert", attacker.Character, agent.model, 0)
	end
	agent.comboCooldownUntil = math.max(agent.comboCooldownUntil, now + MOSSBUD_EMERGE_DURATION + 0.15)
end

local function startLivingRockAmbush(agent: ThiefAgent, target: Player?, now: number)
	if agent.state ~= "Burrowed" and agent.state ~= "Burrowing" then
		return
	end
	agent.target = target
	agent.ambushSlammed = false
	local isCeiling = (agent.ambushMode == "Ceiling")
	setEnemyState(agent, "AmbushWarn")
	setEnemyAnim(agent.model, if isCeiling then "LivingRock_WarnCeiling" else "LivingRock_WarnFloor", 1, false)
	local warnPos = if isCeiling and agent.ceilingPos then agent.ceilingPos else agent.homePos
	combatFeedback:FireAllClients("RockAmbushWarn", agent.model, warnPos, if isCeiling then 1 else 0)
	if target and target.Character then
		combatFeedback:FireAllClients("AmbushAlert", target.Character, agent.model, 0)
	end
	agent.comboCooldownUntil = math.max(agent.comboCooldownUntil, now + LIVING_ROCK_WARN_DURATION + LIVING_ROCK_EMERGE_DURATION + 0.25)
end

local function wakeBurrowedEnemy(agent: ThiefAgent, attacker: Player?, now: number)
	if agent.def.archetype == "LivingRock" then
		startLivingRockAmbush(agent, attacker, now)
	else
		startMossbudEmerge(agent, attacker, now)
	end
end

-- Validate that a cave candidate spot has a solid flat floor, clear spawn volume,
-- and (for Ceiling Living Rocks) a solid overhead cavern ceiling + unobstructed drop column!
local function validateCaveCandidate(spec: EnemyConfig.CaveSpawnSpec): (Vector3?, number?)
	local rayParams = buildEnvRaycastParams()
	local floorHit = workspace:Raycast(spec.position + Vector3.new(0, 4.5, 0), Vector3.new(0, -10.5, 0), rayParams)
	if not floorHit or floorHit.Normal.Y < 0.72 then
		return nil, nil
	end
	if math.abs(floorHit.Position.Y - spec.position.Y) > 2.6 then
		return nil, nil
	end
	local floorPos = Vector3.new(spec.position.X, floorHit.Position.Y, spec.position.Z)

	-- Check body clearance above floor so enemies never spawn embedded inside crates, carts, or pillars
	local ovParams = OverlapParams.new()
	ovParams.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = {}
	local enemiesFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemiesFolder then
		table.insert(ex, enemiesFolder)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ex, p.Character)
		end
	end
	ovParams.FilterDescendantsInstances = ex
	local isGolem = (spec.enemyId == "LivingRock")
	local boxCenter = floorPos + Vector3.new(0, if isGolem then 3.6 else 2.2, 0)
	local boxSize = if isGolem then Vector3.new(3.6, 4.2, 3.6) else Vector3.new(2.4, 2.4, 2.4)
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(boxCenter), boxSize, ovParams) do
		if part.CanCollide and (part.Position.Y + part.Size.Y * 0.5) > (floorPos.Y + 0.55) then
			return nil, nil
		end
	end

	if spec.ambushMode == "Ceiling" then
		-- Verify solid overhead cavern ceiling and unobstructed drop shaft down to the floor!
		local ceilHit = workspace:Raycast(floorPos + Vector3.new(0, 2.2, 0), Vector3.new(0, 24.0, 0), rayParams)
		if not ceilHit or ceilHit.Normal.Y > -0.5 then
			return nil, nil
		end
		local ceilY = ceilHit.Position.Y
		if ceilY < floorPos.Y + 9.5 then
			return nil, nil
		end
		local dropSpan = (ceilY - 3.2) - (floorPos.Y + 1.5)
		if dropSpan > 1.0 then
			local blockHit = workspace:Raycast(
				Vector3.new(floorPos.X, ceilY - 3.2, floorPos.Z),
				Vector3.new(0, -dropSpan, 0),
				rayParams
			)
			if blockHit then
				return nil, nil
			end
		end
		return floorPos, ceilY
	end

	return floorPos, nil
end

-- Pick a random unoccupied, raycast-validated cave spawn candidate (never monotonous, never overlapping!)
local function pickRandomCaveSpawn(
	poolKind: EnemyConfig.CavePoolKind,
	avoidPos: Vector3?
): EnemyConfig.CaveSpawnSpec?
	local pool = EnemyConfig.CaveSpawnPools[poolKind]
	if not pool or #pool == 0 then
		return nil
	end

	local indices: { number } = table.create(#pool)
	for i = 1, #pool do
		indices[i] = i
	end
	for i = #indices, 2, -1 do
		local j = rng:NextInteger(1, i)
		indices[i], indices[j] = indices[j], indices[i]
	end

	local strictMinDist = EnemyConfig.CavePopulation.MinSpacing
	local passes = {
		{ minSpace = strictMinDist, avoidDist = 10.0, playerDist = 16.0 },
		{ minSpace = 12.0, avoidDist = 8.0, playerDist = 0.0 },
		{ minSpace = 0.0, avoidDist = 0.0, playerDist = 0.0 },
	}

	for _, pass in passes do
		for _, idx in indices do
			local cand = pool[idx]
			-- Avoid repeating the exact same death location on respawn
			if avoidPos and pass.avoidDist > 0 then
				local dPrev = (cand.position - avoidPos).Magnitude
				if dPrev < pass.avoidDist then
					continue
				end
			end

			-- Enforce minimum spacing from all currently active cave enemies (homePos & live root)
			if pass.minSpace > 0 then
				local crowded = false
				for _, ag in agents do
					if ag.state ~= "Dead" and ag.def.isCaveEnemy then
						if (ag.homePos - cand.position).Magnitude < pass.minSpace
							or (ag.root.Position - cand.position).Magnitude < pass.minSpace
						then
							crowded = true
							break
						end
					end
				end
				if crowded then
					continue
				end
			end

			-- On respawn, avoid popping a cave enemy directly in a player's face
			if avoidPos and pass.playerDist > 0 then
				local nearPlayer = false
				for _, p in Players:GetPlayers() do
					local char = p.Character
					local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if pHrp and pHrp:IsA("BasePart") and (pHrp.Position - cand.position).Magnitude < pass.playerDist then
						nearPlayer = true
						break
					end
				end
				if nearPlayer then
					continue
				end
			end

			local validFloor, validCeilY = validateCaveCandidate(cand)
			if validFloor then
				return {
					enemyId = cand.enemyId,
					position = validFloor,
					yawDeg = cand.yawDeg + rng:NextNumber(-24, 24),
					wanderRadius = cand.wanderRadius,
					ambushMode = cand.ambushMode,
					ceilingY = validCeilY or cand.ceilingY,
					oreKind = cand.oreKind,
				}
			end
		end
	end

	-- Absolute fallback if raycasts fail unexpectedly
	return pool[indices[1]]
end

local function spawnEnemy(
	def: EnemyConfig.EnemyDef,
	homePos: Vector3,
	homeYaw: number,
	caveSpawn: EnemyConfig.CaveSpawnSpec?,
	cavePoolKind: EnemyConfig.CavePoolKind?,
	bushAmbushCb: ((killed: boolean) -> ())?
): ThiefAgent?
	local weaponSpec = pickWeaponForEnemy(def)
	local model: Model, hum: Humanoid, root: BasePart
	local resolvedHome = homePos
	local ambushMode: ("Floor" | "Ceiling")? = nil
	local ceilingPos: Vector3? = nil
	if def.archetype == "Mossbud" then
		local gy = PrairieTerrainBuilder.SampleWalkableGround(homePos.X, homePos.Z)
		resolvedHome = Vector3.new(homePos.X, if gy then (gy + 2.0) else (homePos.Y - 1.0), homePos.Z)
		model, hum, root = buildMossbudModel(def, resolvedHome, homeYaw)
	elseif def.archetype == "Pebble" then
		resolvedHome = Vector3.new(homePos.X, homePos.Y + 2.0, homePos.Z)
		model, hum, root = buildPebbleModel(def, resolvedHome, homeYaw)
	elseif def.archetype == "LivingRock" then
		resolvedHome = Vector3.new(homePos.X, homePos.Y + 3.8, homePos.Z)
		ambushMode = if caveSpawn and caveSpawn.ambushMode then caveSpawn.ambushMode else "Floor"
		local oreKind: "Copper" | "Iron" = if caveSpawn and caveSpawn.oreKind then caveSpawn.oreKind else "Copper"
		model, hum, root, ceilingPos = buildLivingRockModel(
			def,
			resolvedHome,
			homeYaw,
			ambushMode :: "Floor" | "Ceiling",
			if caveSpawn then caveSpawn.ceilingY else nil,
			oreKind
		)
	else
		model, hum, root = buildThiefModel(def, weaponSpec :: WeaponCatalog.WeaponSpec, homePos, homeYaw)
	end

	RagdollService.PrepareHumanoid(hum)

	local byId: { [string]: EnemyConfig.AttackDef } = {}
	for _, atk in def.attacks do
		byId[atk.id] = scaleAttackByDef(atk, def, weaponSpec)
	end

	local animPrefix = if def.archetype == "Mossbud"
		then "Mossbud_"
		elseif def.archetype == "Pebble" then "Pebble_"
		elseif def.archetype == "LivingRock" then "LivingRock_"
		else "Thief_"
	local initState: EnemyState = if def.archetype == "Mossbud" or def.archetype == "LivingRock" then "Burrowed" else "Idle"
	local agent: ThiefAgent = {
		def = def,
		weaponSpec = weaponSpec,
		animPrefix = animPrefix,
		model = model,
		humanoid = hum,
		root = root,
		homePos = resolvedHome,
		homeYaw = homeYaw,
		caveSpawn = caveSpawn,
		cavePoolKind = cavePoolKind,
		ambushMode = ambushMode,
		ceilingPos = ceilingPos,
		ambushSlammed = false,
		isBushAmbush = bushAmbushCb ~= nil,
		onBushEnded = bushAmbushCb,
		wanderRadius = if caveSpawn and caveSpawn.wanderRadius > 0 then caveSpawn.wanderRadius else 10,
		state = initState,
		stateEnteredAt = os.clock(),
		target = nil,
		minionTarget = nil,
		hasToken = false,
		attackById = byId,
		attackQueue = {},
		comboStep = 1,
		heavyCooldownUntil = 0,
		comboCooldownUntil = 0,
		lastPatternId = nil,
		activeAttack = nil,
		attackStartedAt = 0,
		attackDir = Vector3.new(0, 0, -1),
		lungeApplied = false,
		rollLaunched = false,
		rollStopped = false,
		rollHitPlayers = {},
		rollHitModels = {},
		hitIndex = 0,
		recoverUntil = 0,
		backstepCooldownUntil = os.clock() + rng:NextNumber(1.4, 2.8),
		backstepStartedAt = 0,
		backstepDir = Vector3.new(0, 0, 1),
		backstepSpeed = BACKSTEP_SPEED_THIEF,
		backstepMode = "Backstep",
		backstepLaunched = false,
		hitstunUntil = 0,
		hitstunChainCount = 0,
		lastHitstunAt = -math.huge,
		hitstunImmuneUntil = 0,
		parryRecoilUntil = 0,
		staggerUntil = 0,
		poise = def.poiseMax,
		poiseMax = def.poiseMax,
		lastPoiseDamageAt = -math.huge,
		poiseImmuneUntil = 0,
		nextMoveCmdAt = 0,
		lastChasePos = resolvedHome,
		chaseStallTime = 0,
		nextWanderAt = os.clock() + rng:NextNumber(2.0, 5.5),
		thinkPhase = rng:NextNumber(0, 0.1),
		contributors = {},
	}
	agentByModel[model] = agent

	hum.Died:Connect(function()
		releaseToken(agent)
		agent.target = nil
		agent.minionTarget = nil
		agent.activeAttack = nil
		table.clear(agent.attackQueue)
		setEnemyState(agent, "Dead")
		model:SetAttribute("EnemyTelegraph", "")
		agentByModel[model] = nil
		local idx = table.find(agents, agent)
		if idx then
			table.remove(agents, idx)
		end

		local winners: { Player } = {}
		for p, dmg in agent.contributors do
			if p.Parent and dmg > 0 then
				table.insert(winners, p)
			end
		end
		if #winners > 0 then
			local deathPos = root.Position
			for _, fn in killHandlers do
				task.spawn(fn, winners, def.id, agent.weaponSpec, deathPos)
			end
		end

		if agent.isBushAmbush then
			RagdollService.ApplyRagdoll(model, {
				destroyModel = true,
				onFinished = function()
					if agent.onBushEnded then
						agent.onBushEnded(true)
					end
				end,
			})
			return
		end

		RagdollService.ApplyRagdoll(model, {
			destroyModel = true,
		})

		task.delay(def.respawnDelay, function()
			if model.Parent then
				model:Destroy()
			end
			if cavePoolKind then
				local nextSpec = pickRandomCaveSpawn(cavePoolKind, resolvedHome)
				if nextSpec then
					spawnEnemy(def, nextSpec.position, nextSpec.yawDeg, nextSpec, cavePoolKind)
				elseif caveSpawn then
					spawnEnemy(def, caveSpawn.position, caveSpawn.yawDeg, caveSpawn, cavePoolKind)
				end
			elseif caveSpawn then
				spawnEnemy(def, caveSpawn.position, caveSpawn.yawDeg, caveSpawn, nil)
			else
				local minX = if def.archetype == "ArmoredThief" then 118 elseif def.archetype == "Mossbud" then 96 else nil
				local newPos, newYaw = pickRandomMeadowPosition(minX)
				spawnEnemy(def, newPos, newYaw, nil, nil)
			end
		end)
	end)

	table.insert(agents, agent)
	return agent
end

local function stepAgent(agent: ThiefAgent, now: number, dt: number)
	if agent.state == "Dead" or agent.humanoid.Health <= 0 or not agent.model.Parent then
		return
	end

	local root = agent.root
	local hum = agent.humanoid

	-- Validate current target (supports both Players AND player-summoned Filth minions as real decoys/tanks!)
	local playerRoot: BasePart? = nil
	if agent.target then
		local tChar = agent.target.Character
		local tHum = if tChar then tChar:FindFirstChildOfClass("Humanoid") else nil
		local tHrp = if tChar then tChar:FindFirstChild("HumanoidRootPart") else nil
		if tHum and tHum.Health > 0 and tHrp and tHrp:IsA("BasePart") and agent.target.Parent then
			playerRoot = tHrp
		else
			releaseToken(agent)
			agent.target = nil
		end
	end
	local minionRoot: BasePart? = nil
	if agent.minionTarget then
		local mHum = if agent.minionTarget.Parent then agent.minionTarget:FindFirstChildOfClass("Humanoid") else nil
		local mHrp = if agent.minionTarget.Parent then agent.minionTarget:FindFirstChild("HumanoidRootPart") else nil
		if mHum and mHum.Health > 0 and mHrp and mHrp:IsA("BasePart") then
			minionRoot = mHrp
		else
			agent.minionTarget = nil
		end
	end
	local targetRoot: BasePart? = minionRoot or playerRoot

	-- Passive Poise regeneration when enemy has not taken Poise damage for poiseDecayDelay seconds
	if agent.state ~= "Staggered" and agent.poise < agent.poiseMax and (now - agent.lastPoiseDamageAt) >= agent.def.poiseDecayDelay then
		local prevInt = math.floor(agent.poise + 0.5)
		agent.poise = math.min(agent.poiseMax, agent.poise + agent.def.poiseDecayRate * dt)
		local nextInt = math.floor(agent.poise + 0.5)
		if nextInt ~= prevInt then
			agent.model:SetAttribute("EnemyPoise", nextInt)
		end
	end

	-- Staggered state (triggered on Heavy Attack Parry OR full Poise Break!): crisp punish window
	if agent.state == "Staggered" then
		if now >= agent.staggerUntil then
			hum.AutoRotate = true
			agent.poise = agent.poiseMax
			agent.poiseImmuneUntil = now + 2.0 -- post-stagger Poise immunity prevents instant chain-stagger
			agent.model:SetAttribute("EnemyPoise", agent.poiseMax)
			agent.recoverUntil = now + 0.16
			agent.comboCooldownUntil = now + 0.30
			setEnemyState(agent, "Recover")
			setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
		end
		return
	end

	-- ParryRecoil state (1.2-1.35s rewarding counter-window when player Parries a Basic Attack without breaking Poise)
	if agent.state == "ParryRecoil" then
		if now >= agent.parryRecoilUntil then
			hum.AutoRotate = true
			agent.nextMoveCmdAt = 0
			agent.lastChasePos = root.Position
			agent.chaseStallTime = 0
			if (agent.target or agent.minionTarget) and targetRoot and not WorldZones.IsSafePosition(targetRoot.Position) then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			else
				setEnemyState(agent, "Idle")
				setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
			end
		end
		return
	end

	-- Hitstun state (brief micro-stun on Last Hit / Heavy Attack ONLY!)
	if agent.state == "Hitstun" then
		if now >= agent.hitstunUntil then
			hum.AutoRotate = true
			agent.nextMoveCmdAt = 0
			agent.lastChasePos = root.Position
			agent.chaseStallTime = 0
			if (agent.target or agent.minionTarget) and targetRoot and not WorldZones.IsSafePosition(targetRoot.Position) then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			else
				setEnemyState(agent, "Idle")
				setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
			end
		end
		return
	end

	-- Evasive Backstep & Approach Dash roll state (brief telegraph -> server-authoritative wall/cliff-safe roll -> crisp recovery)
	if agent.state == "Backstep" then
		local elapsed = now - agent.backstepStartedAt
		if elapsed < BACKSTEP_TELEGRAPH then
			if targetRoot then
				faceFlat(root, targetRoot.Position - root.Position)
			end
			return
		end

		if not agent.backstepLaunched then
			agent.backstepLaunched = true
			agent.model:SetAttribute("EnemyTelegraph", "")
			faceFlat(root, agent.backstepDir)
			setEnemyAnim(agent.model, agent.animPrefix .. "Backstep", 1.0, false)
		end

		local approachArrived = false
		if agent.backstepMode == "Approach" and targetRoot then
			local remFlat = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z).Magnitude
			if remFlat <= 3.8 then
				approachArrived = true
			end
		end

		if elapsed < BACKSTEP_TOTAL and not approachArrived then
			local rayParams = buildEnvRaycastParams()
			local wallSoon = workspace:Raycast(root.Position + Vector3.new(0, 0.5, 0), agent.backstepDir * 2.8, rayParams)
			local floorAhead = workspace:Raycast(root.Position + agent.backstepDir * 2.4 + Vector3.new(0, 2.5, 0), Vector3.new(0, -8.5, 0), rayParams)
			if wallSoon or not floorAhead then
				root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			else
				local u = math.clamp((elapsed - BACKSTEP_TELEGRAPH) / BACKSTEP_DURATION, 0, 1)
				local easeSpd = agent.backstepSpeed * (1 - 0.15 * u)
				root.AssemblyLinearVelocity = Vector3.new(
					agent.backstepDir.X * easeSpd,
					math.min(root.AssemblyLinearVelocity.Y, 0),
					agent.backstepDir.Z * easeSpd
				)
			end
			return
		end

		-- Dash finished: settle velocity, face player, crisp recovery before next action
		root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		hum.AutoRotate = true
		if targetRoot then
			faceFlat(root, targetRoot.Position - root.Position)
		end
		if agent.backstepMode == "Approach" then
			agent.recoverUntil = now + 0.10
		else
			agent.recoverUntil = now + 0.22
			agent.comboCooldownUntil = math.max(agent.comboCooldownUntil, now + 0.34)
		end
		setEnemyState(agent, "Recover")
		setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
		return
	end

	-- 60 FPS Smooth Living Rock Ambush Warn, Ceiling Drop Slam, and Return-to-Ceiling transitions!
	if agent.def.archetype == "LivingRock" then
		if agent.state == "AmbushWarn" then
			if (now - agent.stateEnteredAt) >= LIVING_ROCK_WARN_DURATION then
				agent.ambushSlammed = false
				local isCeiling = (agent.ambushMode == "Ceiling")
				setEnemyState(agent, "Emerging")
				setEnemyAnim(agent.model, if isCeiling then "LivingRock_DropCeiling" else "LivingRock_EmergeFloor", 1, false)
				if not isCeiling then
					root.Anchored = false
					root.CanCollide = true
					root.AssemblyLinearVelocity = Vector3.zero
					hum.WalkSpeed = agent.def.walkSpeed
					hum.AutoRotate = true
					if targetRoot then
						faceFlat(root, targetRoot.Position - root.Position)
					end
					agent.ambushSlammed = true
					combatFeedback:FireAllClients("RockAmbushSlam", agent.model, agent.homePos, 0)
				end
			end
			return
		elseif agent.state == "Emerging" then
			local elapsed = now - agent.stateEnteredAt
			local isCeiling = (agent.ambushMode == "Ceiling")
			if isCeiling and agent.ceilingPos and not agent.ambushSlammed then
				local u = math.clamp(elapsed / LIVING_ROCK_DROP_TIME, 0, 1)
				local curPos = agent.ceilingPos:Lerp(agent.homePos, u * u)
				local yawRad = math.rad(agent.homeYaw)
				if targetRoot then
					local flat = Vector3.new(targetRoot.Position.X - agent.homePos.X, 0, targetRoot.Position.Z - agent.homePos.Z)
					if flat.Magnitude > 1e-4 then
						root.CFrame = CFrame.lookAt(curPos, curPos + flat.Unit)
					else
						root.CFrame = CFrame.new(curPos) * CFrame.Angles(0, yawRad, 0)
					end
				else
					root.CFrame = CFrame.new(curPos) * CFrame.Angles(0, yawRad, 0)
				end
				if u >= 1 then
					agent.ambushSlammed = true
					root.Anchored = false
					root.CanCollide = true
					root.AssemblyLinearVelocity = Vector3.zero
					hum.WalkSpeed = agent.def.walkSpeed
					hum.AutoRotate = true
					combatFeedback:FireAllClients("RockAmbushSlam", agent.model, agent.homePos, 1)
					-- Fair dodgeable/parryable ceiling crash AoE if player OR player minion stayed directly beneath!
					for _, p in Players:GetPlayers() do
						local char = p.Character
						local pHum = if char then char:FindFirstChildOfClass("Humanoid") else nil
						local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
						if char and pHum and pHum.Health > 0 and pHrp and pHrp:IsA("BasePart") then
							local off = pHrp.Position - agent.homePos
							local flatD = Vector3.new(off.X, 0, off.Z).Magnitude
							if math.abs(off.Y) <= 6.5 and flatD <= 9.2 then
								local kb = if flatD > 1e-4 then Vector3.new(off.X, 0, off.Z).Unit else Vector3.new(0, 0, 1)
								DamageService.ApplyDamage(char, 18, agent.model, kb, 20, true)
							end
						end
					end
					for _, pm in collectAlivePlayerMinions() do
						local mHrp = pm:FindFirstChild("HumanoidRootPart")
						if mHrp and mHrp:IsA("BasePart") then
							local off = mHrp.Position - agent.homePos
							local flatD = Vector3.new(off.X, 0, off.Z).Magnitude
							if math.abs(off.Y) <= 6.5 and flatD <= 9.2 then
								local kb = if flatD > 1e-4 then Vector3.new(off.X, 0, off.Z).Unit else Vector3.new(0, 0, 1)
								DamageService.ApplyDamage(pm, 18, agent.model, kb, 20, true)
							end
						end
					end
				end
			end
			if elapsed >= LIVING_ROCK_EMERGE_DURATION then
				if agent.target and targetRoot and not WorldZones.IsSafePosition(targetRoot.Position) then
					setEnemyState(agent, "Chase")
					setEnemyAnim(agent.model, "LivingRock_Run", 1, true)
				else
					setEnemyState(agent, "Return")
					setEnemyAnim(agent.model, "LivingRock_Run", 0.85, true)
				end
			end
			return
		elseif agent.state == "Burrowing" then
			local elapsed = now - agent.stateEnteredAt
			local isCeiling = (agent.ambushMode == "Ceiling")
			if isCeiling and agent.ceilingPos then
				root.Anchored = true
				root.CanCollide = false
				local u = math.clamp(elapsed / LIVING_ROCK_RETURN_DURATION, 0, 1)
				local curPos = agent.homePos:Lerp(agent.ceilingPos, 1 - (1 - u) ^ 2)
				root.CFrame = CFrame.new(curPos) * CFrame.Angles(0, math.rad(agent.homeYaw), 0)
			end
			if elapsed >= LIVING_ROCK_RETURN_DURATION then
				root.AssemblyLinearVelocity = Vector3.zero
				root.Anchored = true
				root.CanCollide = false
				hum.WalkSpeed = 0
				hum.AutoRotate = false
				local restPos = if isCeiling and agent.ceilingPos then agent.ceilingPos else agent.homePos
				root.CFrame = CFrame.new(restPos) * CFrame.Angles(0, math.rad(agent.homeYaw), 0)
				setEnemyState(agent, "Burrowed")
				setEnemyAnim(agent.model, if isCeiling then "LivingRock_DisguisedCeiling" else "LivingRock_DisguisedFloor", 1, true)
			end
			return
		end
	end

	-- Attack state runs smoothly on every Heartbeat tick for crisp hit timing
	if agent.state == "Attack" and agent.activeAttack then
		local atk = agent.activeAttack
		local elapsed = now - agent.attackStartedAt

		-- Spinning Forward Roll attack (Mossbud MossSpinRoll: brief tremble telegraph -> long continuous forward spin roll -> recovery!)
		if atk.rollSpeed and atk.rollSpeed > 0 then
			local rollEnd = atk.rollEndTime or atk.duration
			if elapsed < atk.windup then
				-- Track target during first 65% of windup, then lock roll trajectory so dodging/parrying is fair & crisp
				if elapsed < atk.windup * 0.65 and targetRoot then
					local diff = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
					if diff.Magnitude > 1e-4 then
						agent.attackDir = diff.Unit
					end
				end
				faceFlat(root, agent.attackDir)
				root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
				return
			elseif elapsed <= rollEnd then
				if not agent.rollLaunched then
					agent.rollLaunched = true
					agent.model:SetAttribute("EnemyTelegraph", "")
					table.clear(agent.rollHitPlayers)
					table.clear(agent.rollHitModels)
					local rollDur = math.max(0.2, rollEnd - atk.windup)
					combatFeedback:FireAllClients("MossRollStart", agent.model, nil, math.floor(rollDur * 10 + 0.5))
				end
				faceFlat(root, agent.attackDir)

				if not agent.rollStopped then
					local rollSpan = math.max(0.1, rollEnd - atk.windup)
					local u = math.clamp((elapsed - atk.windup) / rollSpan, 0, 1)
					local spdScale = if u > 0.85 then 1 - ((u - 0.85) / 0.15) * 0.65 else 1.0
					local curSpd = atk.rollSpeed * spdScale
					local stepDist = curSpd * math.clamp(dt, 0, 0.05)

					local rayParams = buildEnvRaycastParams()
					local wallSoon = workspace:Raycast(root.Position + Vector3.new(0, 0.4, 0), agent.attackDir * (stepDist + 2.4), rayParams)
					local nextFlatPos = root.Position + agent.attackDir * stepDist
					local floorAhead = workspace:Raycast(nextFlatPos + Vector3.new(0, 4.0, 0), Vector3.new(0, -10.5, 0), rayParams)
					local cliffDrop = if floorAhead then math.abs(floorAhead.Position.Y - (root.Position.Y - 2.0)) > 4.2 else true
					local outOfBounds = ((not agent.def.isCaveEnemy) and nextFlatPos.X < 58)
						or WorldZones.IsSafePosition(nextFlatPos)
						or (nextFlatPos - agent.homePos).Magnitude > agent.def.leashRange + 6

					if wallSoon or cliffDrop or outOfBounds then
						agent.rollStopped = true
						root.AssemblyLinearVelocity = Vector3.zero
					else
						local groundY = if floorAhead then (floorAhead.Position.Y + 2.0) else root.Position.Y
						local nextPos = Vector3.new(nextFlatPos.X, groundY, nextFlatPos.Z)
						root.AssemblyLinearVelocity = Vector3.zero
						root.CFrame = CFrame.lookAt(nextPos, nextPos + agent.attackDir)

						-- Active rolling boulder hitbox: hits each player at most once per roll (dodgeable [Q], parryable [F] -> Stagger!)
						for _, p in Players:GetPlayers() do
							if agent.rollHitPlayers[p] then
								continue
							end
							local char = p.Character
							local pHum = if char then char:FindFirstChildOfClass("Humanoid") else nil
							local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
							if char and pHum and pHum.Health > 0 and pHrp and pHrp:IsA("BasePart") then
								local offset = pHrp.Position - root.Position
								local flatDist = Vector3.new(offset.X, 0, offset.Z).Magnitude
								if math.abs(offset.Y) <= atk.heightTol and flatDist <= atk.reach + 1.4 then
									agent.rollHitPlayers[p] = true
									local kbDir = agent.attackDir
									local radial = Vector3.new(offset.X, 0, offset.Z)
									if radial.Magnitude > 1e-4 then
										kbDir = (agent.attackDir * 0.65 + radial.Unit * 0.35).Unit
									end
									DamageService.ApplyDamage(char, atk.damage, agent.model, kbDir, atk.knockback, atk.heavy, nil, nil, atk.unparryable)
									if agent.state ~= "Attack" then
										root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
										return
									end
								end
							end
						end
						for _, pm in collectAlivePlayerMinions() do
							if agent.rollHitModels[pm] then
								continue
							end
							local mHrp = pm:FindFirstChild("HumanoidRootPart")
							if mHrp and mHrp:IsA("BasePart") then
								local offset = mHrp.Position - root.Position
								local flatDist = Vector3.new(offset.X, 0, offset.Z).Magnitude
								if math.abs(offset.Y) <= atk.heightTol and flatDist <= atk.reach + 1.4 then
									agent.rollHitModels[pm] = true
									DamageService.ApplyDamage(pm, atk.damage, agent.model, agent.attackDir, atk.knockback, atk.heavy)
								end
							end
						end
					end
				else
					root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
				end
				return
			elseif elapsed < atk.duration then
				-- Crisp post-roll settle & punish recovery window
				root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
				return
			end
			-- Fall through to attack-end transition once elapsed >= atk.duration
		else
			-- Track target during first 55% of windup, then lock aim so dodging works fairly
			if elapsed < atk.windup * 0.55 and targetRoot then
				local diff = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
				if diff.Magnitude > 1e-4 then
					agent.attackDir = diff.Unit
				end
			end
			faceFlat(root, agent.attackDir)

			if not agent.lungeApplied and elapsed >= math.max(0, atk.windup - 0.04) then
				agent.lungeApplied = true
				if atk.lungeSpeed > 0 then
					root.AssemblyLinearVelocity = agent.attackDir * atk.lungeSpeed + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
				end
			end

			-- Authoritative server hitbox query (single strike or multi-hit spin ticks)
			local hitTimes = atk.hitTimes
			local hitDamages = atk.hitDamages
			local totalHits = if hitTimes then #hitTimes else 1
			while agent.hitIndex < totalHits do
				local nextIdx = agent.hitIndex + 1
				local triggerAt = if hitTimes then hitTimes[nextIdx] else atk.hitTime
				if elapsed < triggerAt then
					break
				end
				agent.hitIndex = nextIdx
				if nextIdx == 1 then
					agent.model:SetAttribute("EnemyTelegraph", "")
					if atk.id == "GolemOverheadSmash" then
						combatFeedback:FireAllClients("GolemSlam", agent.model, root.Position, math.floor(atk.reach * 10 + 0.5))
					elseif atk.id == "GolemRightSwipe" or atk.id == "GolemLeftSwipe" then
						local sideSign = if atk.id == "GolemLeftSwipe" then -1 else 1
						combatFeedback:FireAllClients("GolemSwipe", agent.model, root.Position + agent.attackDir * 4.5, sideSign)
					end
				end
				local isFinalTick = (nextIdx == totalHits)
				local tickDmg = if hitDamages and hitDamages[nextIdx] then hitDamages[nextIdx] else atk.damage
				local tickKb = if isFinalTick then atk.knockback else 6
				-- Any tick of a Heavy Attack (e.g. SpinSlash) counts as Heavy so Parrying tick 1/2/3 triggers Full Stagger!
				local tickHeavy = atk.heavy

				local originCF = CFrame.lookAt(root.Position, root.Position + agent.attackDir)
				for _, p in Players:GetPlayers() do
					local char = p.Character
					local pHum = if char then char:FindFirstChildOfClass("Humanoid") else nil
					local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if char and pHum and pHum.Health > 0 and pHrp and pHrp:IsA("BasePart") then
						if isTargetInCone(originCF, pHrp.Position, atk.reach, atk.halfAngleDeg, atk.heightTol, 1.6) then
							local kbDir = agent.attackDir
							if atk.halfAngleDeg >= 180 then
								local radial = Vector3.new(pHrp.Position.X - root.Position.X, 0, pHrp.Position.Z - root.Position.Z)
								if radial.Magnitude > 1e-4 then
									kbDir = radial.Unit
								end
							end
							DamageService.ApplyDamage(char, tickDmg, agent.model, kbDir, tickKb, tickHeavy, nil, nil, atk.unparryable)
							if agent.state ~= "Attack" then
								break
							end
						end
					end
				end
				if agent.state == "Attack" then
					for _, pm in collectAlivePlayerMinions() do
						local mHrp = pm:FindFirstChild("HumanoidRootPart")
						if mHrp and mHrp:IsA("BasePart") then
							if isTargetInCone(originCF, mHrp.Position, atk.reach, atk.halfAngleDeg, atk.heightTol, 1.6) then
								local kbDir = agent.attackDir
								if atk.halfAngleDeg >= 180 then
									local radial = Vector3.new(mHrp.Position.X - root.Position.X, 0, mHrp.Position.Z - root.Position.Z)
									if radial.Magnitude > 1e-4 then
										kbDir = radial.Unit
									end
								end
								DamageService.ApplyDamage(pm, tickDmg, agent.model, kbDir, tickKb, tickHeavy)
							end
						end
					end
				end
				if agent.state ~= "Attack" then
					return
				end
			end
		end

		if elapsed >= atk.duration then
			-- Chain seamlessly into the next step of the combo/heavy queue if target is still in fighting range
			local nextStep: EnemyConfig.AttackId? = if #agent.attackQueue > 0 then table.remove(agent.attackQueue, 1) else nil
			local targetClose = false
			if nextStep and targetRoot then
				local toT = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
				targetClose = toT.Magnitude <= agent.def.comboBreakRange
			end

			if nextStep and targetClose then
				agent.comboStep += 1
				agent.model:SetAttribute("EnemyComboStep", agent.comboStep)
				if startAttackStep(agent, nextStep, targetRoot, now) then
					return
				end
			end

			table.clear(agent.attackQueue)
			agent.activeAttack = nil
			agent.comboStep = 1
			agent.model:SetAttribute("EnemyComboStep", 1)
			hum.AutoRotate = true
			releaseToken(agent)

			-- Occasionally backstep cleanly after finishing a combo if player is still in close quarters
			if targetRoot then
				local postDist = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z).Magnitude
				local postChance = if agent.def.archetype == "ArmoredThief" then 0.24 else 0.44
				if postDist <= 9.5 and rng:NextNumber() < postChance and tryStartDash(agent, "Backstep", targetRoot.Position, now) then
					return
				end
			end

			local postRecover = if atk.heavy then 0.30 else 0.20
			agent.recoverUntil = now + postRecover
			agent.comboCooldownUntil = now + postRecover + rng:NextNumber(0.22, 0.48)
			setEnemyState(agent, "Recover")
			setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
		end
		return
	end

	-- Staggered 10 Hz brain for non-attack states
	if now < agent.thinkPhase then
		return
	end
	agent.thinkPhase = now + 0.1

	if agent.state == "Recover" then
		if now >= agent.recoverUntil then
			if agent.target or agent.minionTarget then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			else
				setEnemyState(agent, "Return")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 0.9, true)
			end
		end
		return
	end

	if agent.state == "Alert" then
		if targetRoot then
			faceFlat(root, targetRoot.Position - root.Position)
		end
		if now - agent.stateEnteredAt >= 0.24 then
			if agent.target or agent.minionTarget then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			else
				setEnemyState(agent, "Idle")
				setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
			end
		end
		return
	end

	if agent.state == "Burrowed" then
		local nearP, nearD = findNearestTarget(agent)
		local trigRange = if agent.def.archetype == "LivingRock" then LIVING_ROCK_AMBUSH_RANGE else MOSSBUD_AMBUSH_RANGE
		if nearP and nearD <= trigRange then
			wakeBurrowedEnemy(agent, nearP, now)
		end
		return
	end

	if agent.state == "Emerging" then
		if targetRoot then
			faceFlat(root, targetRoot.Position - root.Position)
		end
		if (now - agent.stateEnteredAt) >= MOSSBUD_EMERGE_DURATION then
			if agent.target and targetRoot and not WorldZones.IsSafePosition(targetRoot.Position) then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			else
				setEnemyState(agent, "Return")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 0.9, true)
			end
		end
		return
	end

	if agent.state == "Burrowing" then
		if (now - agent.stateEnteredAt) >= MOSSBUD_BURROW_DURATION then
			if agent.isBushAmbush then
				-- Bush-hiding Mossbud hopped safely back into its bush -> clean despawn & notify bush to re-arm!
				releaseToken(agent)
				agentByModel[agent.model] = nil
				local idx = table.find(agents, agent)
				if idx then
					table.remove(agents, idx)
				end
				if agent.model.Parent then
					agent.model:Destroy()
				end
				if agent.onBushEnded then
					agent.onBushEnded(false)
				end
				return
			end
			root.AssemblyLinearVelocity = Vector3.zero
			root.Anchored = true
			root.CanCollide = false
			hum.WalkSpeed = 0
			hum.AutoRotate = false
			root.CFrame = CFrame.new(agent.homePos) * CFrame.Angles(0, math.rad(agent.homeYaw), 0)
			setEnemyState(agent, "Burrowed")
			setEnemyAnim(agent.model, "Mossbud_Burrowed", 1, true)
		end
		return
	end

	if agent.state == "Return" then
		local flatHome = Vector3.new(root.Position.X - agent.homePos.X, 0, root.Position.Z - agent.homePos.Z).Magnitude
		local arriveRad = if agent.def.archetype == "LivingRock" then 4.8 else 3.5
		if flatHome <= arriveRad then
			stopHumanoidMove(hum, root)
			hum.Health = hum.MaxHealth
			agent.poise = agent.poiseMax
			agent.model:SetAttribute("EnemyPoise", agent.poiseMax)
			table.clear(agent.contributors)
			faceFlat(root, CFrame.Angles(0, math.rad(agent.homeYaw), 0).LookVector)
			if agent.def.archetype == "Mossbud" then
				hum.WalkSpeed = 0
				hum.AutoRotate = false
				setEnemyState(agent, "Burrowing")
				setEnemyAnim(agent.model, "Mossbud_Burrow", 1, false)
				combatFeedback:FireAllClients("MossBurrow", agent.model, nil, 0)
			elseif agent.def.archetype == "LivingRock" then
				hum.WalkSpeed = 0
				hum.AutoRotate = false
				local isCeiling = (agent.ambushMode == "Ceiling")
				setEnemyState(agent, "Burrowing")
				setEnemyAnim(agent.model, if isCeiling then "LivingRock_ReturnCeiling" else "LivingRock_ReturnFloor", 1, false)
				combatFeedback:FireAllClients("RockAmbushWarn", agent.model, agent.homePos, 0)
			else
				setEnemyState(agent, "Idle")
				setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1, true)
			end
			return
		end
		if agent.def.archetype == "Mossbud" or agent.def.archetype == "Pebble" then
			hum.PlatformStand = false
			hum.AutoRotate = true
			if hum.WalkSpeed < agent.def.walkSpeed * 0.9 then
				hum.WalkSpeed = agent.def.walkSpeed
			end
		end
		if now >= agent.nextMoveCmdAt then
			agent.nextMoveCmdAt = now + 0.25
			local retGoal = Vector3.new(
				agent.homePos.X,
				root.Position.Y + math.clamp(agent.homePos.Y - root.Position.Y, -3.0, 3.0),
				agent.homePos.Z
			)
			hum:MoveTo(retGoal)
		end
		-- Re-aggro if a player OR player minion steps close while returning (Neutral mobs stay peaceful once disengaged!)
		if not agent.def.isNeutral then
			local nearP, nearD = findNearestTarget(agent)
			local nearM, nearMD = findNearestPlayerMinion(agent)
			if nearM and nearMD <= agent.def.aggroRange * 0.75 and nearMD <= nearD then
				agent.minionTarget = nearM
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			elseif nearP and nearD <= agent.def.aggroRange * 0.75 then
				agent.target = nearP
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
			end
		end
		return
	end

	if agent.state == "Idle" then
		if agent.def.archetype == "Mossbud" or agent.def.archetype == "LivingRock" then
			setEnemyState(agent, "Return")
			setEnemyAnim(agent.model, agent.animPrefix .. "Run", 0.9, true)
			return
		end
		if not agent.def.isNeutral then
			local nearP, nearPD = findNearestTarget(agent)
			local nearM, nearMD = findNearestPlayerMinion(agent)
			if nearM and nearMD <= nearPD then
				agent.minionTarget = nearM
				setEnemyState(agent, "Alert")
				setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1.15, true)
				return
			elseif nearP then
				agent.target = nearP
				setEnemyState(agent, "Alert")
				setEnemyAnim(agent.model, agent.animPrefix .. "Idle", 1.15, true)
				return
			end
		end
		-- Cave-safe wandering for Neutral Pebble vs Prairie hill wandering for Thieves
		if agent.def.isCaveEnemy then
			local flatSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
			local wantAnim = if flatSpeed > 1.2 then (agent.animPrefix .. "Run") else (agent.animPrefix .. "Idle")
			if agent.model:GetAttribute("EnemyAnim") ~= wantAnim then
				setEnemyAnim(agent.model, wantAnim, if flatSpeed > 1.2 then 0.72 else 1.0, true)
			end
			if now >= agent.nextWanderAt then
				agent.nextWanderAt = now + rng:NextNumber(3.0, 6.0)
				local rayParams = buildEnvRaycastParams()
				for _ = 1, 6 do
					local ang = rng:NextNumber(0, math.pi * 2)
					local dist = rng:NextNumber(3.5, agent.wanderRadius)
					local candXZ = Vector3.new(agent.homePos.X + math.cos(ang) * dist, root.Position.Y, agent.homePos.Z + math.sin(ang) * dist)
					local toCand = candXZ - root.Position
					local flatMove = Vector3.new(toCand.X, 0, toCand.Z)
					if flatMove.Magnitude > 1.0 then
						local wallHit = workspace:Raycast(root.Position + Vector3.new(0, 0.5, 0), flatMove.Unit * (flatMove.Magnitude + 1.8), rayParams)
						local floorHit = workspace:Raycast(candXZ + Vector3.new(0, 3.0, 0), Vector3.new(0, -8.0, 0), rayParams)
						if not wallHit and floorHit and math.abs(floorHit.Position.Y - (root.Position.Y - 2.0)) <= 2.4 then
							hum:MoveTo(Vector3.new(candXZ.X, floorHit.Position.Y + 2.0, candXZ.Z))
							break
						end
					end
				end
			end
			return
		end
		-- Gentle random patrol across Great Prairie hills (elevation-aware, never walks into Safe Zone or water!)
		if now >= agent.nextWanderAt then
			agent.nextWanderAt = now + rng:NextNumber(3.5, 7.0)
			local ang = rng:NextNumber(0, math.pi * 2)
			local dist = rng:NextNumber(5, 13)
			local cx = agent.homePos.X + math.cos(ang) * dist
			local cz = agent.homePos.Z + math.sin(ang) * dist
			local gy = PrairieTerrainBuilder.SampleWalkableGround(cx, cz)
			if gy and gy >= 3.5 and gy <= 14.5 and math.abs(gy - (root.Position.Y - 3.0)) <= 5.0 then
				local cand = Vector3.new(cx, gy + 3.0, cz)
				if cand.X >= WorldZones.BanditSpawnBounds.minX - 6 and not WorldZones.IsSafePosition(cand) then
					hum:MoveTo(cand)
				end
			end
		end
		return
	end

	-- Chase state
	if agent.state == "Chase" then
		-- Allow nearby player-summoned Filth minions to draw decoy/tank aggro when closer than the player!
		if not agent.minionTarget then
			local nearM, nearMD = findNearestPlayerMinion(agent)
			if nearM then
				local pDist = if playerRoot then (playerRoot.Position - root.Position).Magnitude else math.huge
				if nearMD <= 24.0 and nearMD + 2.5 < pDist then
					agent.minionTarget = nearM
					local mHrp = nearM:FindFirstChild("HumanoidRootPart")
					if mHrp and mHrp:IsA("BasePart") then
						targetRoot = mHrp
					end
				end
			end
		end

		local distFromHome = (root.Position - agent.homePos).Magnitude
		local targetFromHome = if targetRoot then (targetRoot.Position - agent.homePos).Magnitude else math.huge
		local prairieOut = (not agent.def.isCaveEnemy) and root.Position.X < 56
		if
			not targetRoot
			or distFromHome > agent.def.leashRange
			or targetFromHome > agent.def.leashRange + 14
			or WorldZones.IsSafePosition(targetRoot.Position)
			or prairieOut
		then
			releaseToken(agent)
			agent.target = nil
			agent.minionTarget = nil
			setEnemyState(agent, "Return")
			setEnemyAnim(agent.model, agent.animPrefix .. "Run", 0.9, true)
			return
		end

		local toTarget = targetRoot.Position - root.Position
		local flatDist = Vector3.new(toTarget.X, 0, toTarget.Z).Magnitude

		local chosenPat = pickPattern(agent, flatDist, now)
		local canAttackTarget = (agent.minionTarget ~= nil) or (agent.target ~= nil and tryAcquireToken(agent, agent.target))
		if chosenPat and canAttackTarget then
			agent.lastPatternId = chosenPat.id
			agent.comboStep = 1
			agent.model:SetAttribute("EnemyComboStep", 1)
			table.clear(agent.attackQueue)
			for i = 2, #chosenPat.steps do
				table.insert(agent.attackQueue, chosenPat.steps[i])
			end
			if startAttackStep(agent, chosenPat.steps[1], targetRoot, now) then
				return
			end
		end

		-- Mid-range gap closer: Approach Dash (forward/diagonal roll) at ~10-22 studs for dynamic duels
		if flatDist >= APPROACH_DIST_MIN and flatDist <= APPROACH_DIST_MAX then
			local approachChance = if agent.def.archetype == "ArmoredThief" then 0.10 else 0.20
			if rng:NextNumber() < approachChance and tryStartDash(agent, "Approach", targetRoot.Position, now) then
				return
			end
		end

		local isCrawler = (agent.def.archetype == "Mossbud" or agent.def.archetype == "Pebble")
		local stopDist = if isCrawler then 3.2 else 4.2
		if isCrawler then
			hum.PlatformStand = false
			hum.AutoRotate = true
			if hum.WalkSpeed < agent.def.walkSpeed * 0.9 then
				hum.WalkSpeed = agent.def.walkSpeed
			end
		end

		-- Move toward player (stop cleanly without MoveTo(oldRootPos) which causes backward stepping!)
		if flatDist > stopDist then
			if now >= agent.nextMoveCmdAt then
				agent.nextMoveCmdAt = now + 0.15
				local moveGoal = Vector3.new(
					targetRoot.Position.X,
					root.Position.Y + math.clamp(targetRoot.Position.Y - root.Position.Y, -3.0, 3.0),
					targetRoot.Position.Z
				)
				hum:MoveTo(moveGoal)
			end

			-- Anti-stall safeguard for Mossbud & Pebble over Smooth Terrain ridges & cave floors
			if isCrawler then
				local movedFlat = Vector3.new(root.Position.X - agent.lastChasePos.X, 0, root.Position.Z - agent.lastChasePos.Z).Magnitude
				if movedFlat >= 0.35 then
					agent.lastChasePos = root.Position
					agent.chaseStallTime = 0
				else
					agent.chaseStallTime += 0.1
					if agent.chaseStallTime >= 0.40 then
						agent.chaseStallTime = 0
						agent.lastChasePos = root.Position
						local flatDir = Vector3.new(toTarget.X, 0, toTarget.Z)
						if flatDir.Magnitude > 1e-4 then
							local unitDir = flatDir.Unit
							local sideDir = Vector3.new(-unitDir.Z, 0, unitDir.X) * (if rng:NextNumber() < 0.5 then 1 else -1)
							local rayParams = buildEnvRaycastParams()
							local lowBlock = workspace:Raycast(root.Position - Vector3.new(0, 0.35, 0), unitDir * 3.0, rayParams)
							local headBlock = workspace:Raycast(root.Position + Vector3.new(0, 1.8, 0), unitDir * 3.0, rayParams)
							if lowBlock and not headBlock then
								hum.Jump = true
							end
							local steerDir = if lowBlock then (unitDir * 0.55 + sideDir * 0.85).Unit else unitDir
							hum:MoveTo(root.Position + steerDir * math.min(flatDist, 10.0))
							local curVel = root.AssemblyLinearVelocity
							root.AssemblyLinearVelocity = Vector3.new(
								steerDir.X * (agent.def.walkSpeed * 0.85),
								curVel.Y,
								steerDir.Z * (agent.def.walkSpeed * 0.85)
							)
						end
					end
				end
			end
		else
			agent.chaseStallTime = 0
			agent.lastChasePos = root.Position
			-- If player crowds point-blank while combo is cooling down, Thief/Brute may backstep to create space
			local closeChance = if agent.def.archetype == "ArmoredThief" then 0.20 else 0.38
			if now < agent.comboCooldownUntil and rng:NextNumber() < closeChance and tryStartDash(agent, "Backstep", targetRoot.Position, now) then
				return
			end
			stopHumanoidMove(hum, root)
			faceFlat(root, toTarget)
		end
	end
end

local started = false

-- Reset active combo string back to step 1 so enemy randomly picks a fresh pattern from the start after recoil/stagger
local function resetComboState(agent: ThiefAgent)
	agent.activeAttack = nil
	table.clear(agent.attackQueue)
	agent.comboStep = 1
	agent.lastPatternId = nil
	agent.model:SetAttribute("EnemyComboStep", 1)
	agent.model:SetAttribute("EnemyTelegraph", "")
	agent.model:SetAttribute("EnemyTelegraphUnparryable", false)
	agent.model:SetAttribute("EnemyTelegraphHeavy", false)
end

local function enterFullStagger(agent: ThiefAgent, duration: number, fromPos: Vector3?, now: number)
	if agent.def.sizeClass == "Big" then
		return
	end
	resetComboState(agent)
	releaseToken(agent)
	stopHumanoidMove(agent.humanoid, agent.root)
	agent.humanoid.AutoRotate = false
	agent.poise = 0
	agent.lastPoiseDamageAt = now
	agent.model:SetAttribute("EnemyPoise", 0)

	-- Knock the staggered Small/Medium enemy back off balance
	if fromPos then
		local push = Vector3.new(agent.root.Position.X - fromPos.X, 0, agent.root.Position.Z - fromPos.Z)
		if push.Magnitude > 1e-4 then
			agent.root.AssemblyLinearVelocity = push.Unit * 16 + Vector3.new(0, 6, 0)
		end
	end

	local finalDur = math.max(0.5, duration)
	agent.staggerUntil = now + finalDur
	setEnemyState(agent, "Staggered")
	setEnemyAnim(agent.model, agent.animPrefix .. "Stagger", 0.55, true)
	combatFeedback:FireAllClients("Stagger", agent.model, nil, math.floor(finalDur * 10 + 0.5))
end

-- Called by DamageService when a player lands a Perfect Parry on this enemy!
--   Big (Living Rock): Unstoppable -> NEVER interrupted, NEVER resets combo, NEVER staggered!
--   Small / Medium:
--     Basic Attack Parry -> brief Parry Recoil (~0.48-0.54s) + combo string reset to step 1 + Poise drain (full Stagger if Poise hits 0!)
--     Heavy Attack Parry -> immediate Full Staggered + combo string reset!
function ThiefService.ApplyStagger(targetModel: Model, duration: number, fromPos: Vector3?, isHeavyAttack: boolean?)
	local agent = agentByModel[targetModel]
	if not agent then
		return
	end
	if agent.def.sizeClass == "Big" then
		return
	end
	if agent.state == "Dead"
		or agent.state == "Burrowed"
		or agent.state == "AmbushWarn"
		or agent.humanoid.Health <= 0
		or not agent.model.Parent
	then
		return
	end

	local now = os.clock()
	if isHeavyAttack == true then
		enterFullStagger(agent, duration, fromPos, now)
		return
	end

	-- Basic Attack Parried on Small/Medium enemy: drain Poise; trigger Full Stagger ONLY if Poise breaks!
	if now >= agent.poiseImmuneUntil then
		agent.poise = math.max(0, agent.poise - agent.def.basicParryPoiseDamage)
		agent.lastPoiseDamageAt = now
		agent.model:SetAttribute("EnemyPoise", math.floor(agent.poise + 0.5))
		if agent.poise <= 0 then
			enterFullStagger(agent, agent.def.staggerDuration, fromPos, now)
			return
		end
	end

	-- Brief Parry Recoil interrupt: stops swing & resets combo string back to step 1 (picks fresh random pattern after recoil!)
	resetComboState(agent)
	releaseToken(agent)
	stopHumanoidMove(agent.humanoid, agent.root)
	agent.humanoid.AutoRotate = false

	if fromPos then
		local push = Vector3.new(agent.root.Position.X - fromPos.X, 0, agent.root.Position.Z - fromPos.Z)
		if push.Magnitude > 1e-4 then
			agent.root.AssemblyLinearVelocity = push.Unit * 10 + Vector3.new(0, agent.root.AssemblyLinearVelocity.Y, 0)
		end
	end

	local recoilDur = math.clamp(agent.def.parryRecoilDuration, 0.80, 1.80)
	agent.parryRecoilUntil = now + recoilDur
	agent.comboCooldownUntil = math.max(agent.comboCooldownUntil, now + recoilDur + 0.16)
	setEnemyState(agent, "ParryRecoil")
	-- Crisp standing recoil/flinch ONLY (never plays full Stagger anim — Stagger anim is reserved for Heavy Parry / Poise Break!)
	setEnemyAnim(agent.model, agent.animPrefix .. "HitFlinch", 0.75, false)
	combatFeedback:FireAllClients("ParryRecoil", agent.model, nil, math.floor(agent.poise + 0.5), nil, agent.poiseMax)
end

-- Brief micro-stun when a Small/Medium enemy takes a Finisher/Heavy hit (cancels current swing & resets combo briefly, without full Stagger)
local function applyHitstun(agent: ThiefAgent, attacker: Player?, isHeavy: boolean)
	if agent.state == "Dead" or agent.state == "Staggered" or agent.state == "ParryRecoil" or agent.humanoid.Health <= 0 or not agent.model.Parent then
		return
	end
	local now = os.clock()
	if agent.state == "Burrowed" or agent.state == "Burrowing" then
		wakeBurrowedEnemy(agent, attacker, now)
		return
	end
	if agent.state == "AmbushWarn" or agent.state == "Emerging" then
		if attacker and not agent.target then
			agent.target = attacker
		end
		return
	end
	-- Big enemies (Living Rock) are completely unstoppable & immune to hitstun!
	if agent.def.sizeClass == "Big" or agent.def.hitstunImmune then
		if attacker and not agent.target then
			local char = attacker.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
				agent.target = attacker
				if agent.state == "Idle" or agent.state == "Return" then
					setEnemyState(agent, "Chase")
					setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
				end
			end
		end
		return
	end

	-- Aggro the attacker immediately if Thief was idle/returning
	if attacker and not agent.target then
		local char = attacker.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
			agent.target = attacker
		end
	end

	-- Brief anti-infinite-stunlock poise grace after taking hitstunChainMax consecutive hitstuns
	if now < agent.hitstunImmuneUntil then
		return
	end
	if (now - agent.lastHitstunAt) > agent.def.hitstunChainWindow then
		agent.hitstunChainCount = 0
	end
	agent.hitstunChainCount += 1
	agent.lastHitstunAt = now
	if agent.hitstunChainCount >= agent.def.hitstunChainMax then
		agent.hitstunChainCount = 0
		agent.hitstunImmuneUntil = now + agent.def.hitstunImmuneDuration
	end

	local dur = if isHeavy then agent.def.heavyHitstunDuration else agent.def.hitstunDuration
	resetComboState(agent)
	releaseToken(agent)
	stopHumanoidMove(agent.humanoid, agent.root)
	agent.humanoid.AutoRotate = false
	-- Push next attack back slightly so Thief cannot insta-swing the millisecond hitstun ends
	agent.comboCooldownUntil = math.max(agent.comboCooldownUntil, now + dur + 0.14)
	agent.hitstunUntil = math.max(agent.hitstunUntil, now + dur)

	setEnemyState(agent, "Hitstun")
	setEnemyAnim(agent.model, agent.animPrefix .. "HitFlinch", 1.0, false)
end

function ThiefService.Start()
	if started then
		return
	end
	started = true

	DamageService.RegisterStaggerHandler(ThiefService.ApplyStagger)
	DamageService.RegisterDamageDealtHandler(function(targetModel: Model, sourceModel: Model?, amount: number, isHeavy: boolean?, allowHitstun: boolean?)
		local agent = agentByModel[targetModel]
		if not agent or not sourceModel then
			return
		end
		local attacker = Players:GetPlayerFromCharacter(sourceModel)
		if attacker then
			agent.contributors[attacker] = (agent.contributors[attacker] or 0) + amount
		end

		-- Light Poise chip from player Heavy Attacks (R) & M1 Finishers (Small & Medium only; Big enemies are Unstoppable!)
		local now = os.clock()
		if agent.def.sizeClass ~= "Big"
			and agent.state ~= "Dead"
			and agent.state ~= "Staggered"
			and agent.state ~= "Burrowed"
			and agent.state ~= "AmbushWarn"
			and agent.humanoid.Health > 0
			and now >= agent.poiseImmuneUntil
		then
			local poiseChip = if isHeavy == true then 16 elseif allowHitstun ~= false then 6 else 0
			if poiseChip > 0 then
				agent.poise = math.max(0, agent.poise - poiseChip)
				agent.lastPoiseDamageAt = now
				agent.model:SetAttribute("EnemyPoise", math.floor(agent.poise + 0.5))
				if agent.poise <= 0 then
					local srcHrp = sourceModel:FindFirstChild("HumanoidRootPart")
					local fromPos = if srcHrp and srcHrp:IsA("BasePart") then srcHrp.Position else nil
					enterFullStagger(agent, agent.def.staggerDuration, fromPos, now)
					return
				end
			end
		end

		if allowHitstun == false then
			-- Normal M1 step 1/2 hits wake & aggro idle/returning/burrowed enemy without interrupting active attacks!
			local attackerHrp: BasePart? = nil
			if attacker then
				local char = attacker.Character
				local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
					attackerHrp = hrp
					if agent.state == "Burrowed" or agent.state == "Burrowing" then
						wakeBurrowedEnemy(agent, attacker, os.clock())
						return
					end
					if not agent.target then
						agent.target = attacker
						if agent.state == "Idle" or agent.state == "Return" then
							setEnemyState(agent, "Chase")
							setEnemyAnim(agent.model, agent.animPrefix .. "Run", 1, true)
						end
					end
				end
			end
			-- Occasionally react to non-stagger hits with a backstep (only when free in Chase/Recover, never during Stagger/Attack)
			if attackerHrp and (agent.state == "Chase" or agent.state == "Recover") then
				local reactChance = if agent.def.archetype == "ArmoredThief" then 0.16 else 0.30
				if rng:NextNumber() < reactChance then
					tryStartDash(agent, "Backstep", attackerHrp.Position, os.clock())
				end
			end
			return
		end
		applyHitstun(agent, attacker, isHeavy == true)
	end)

	Players.PlayerRemoving:Connect(function(p: Player)
		targetTokens[p] = nil
		for _, agent in agents do
			agent.contributors[p] = nil
			if agent.target == p then
				agent.hasToken = false
				agent.target = nil
			end
		end
	end)

	local oldDummies = workspace:FindFirstChild("TrainingDummies")
	if oldDummies then
		oldDummies:Destroy()
	end
	for idx, pos in WorldZones.TrainingDummies do
		buildTrainingDummy(pos, idx)
	end

	-- Pre-warm the 5 HumanoidDescription templates concurrently off the Start() thread,
	-- then spawn all Regular & Armored Thieves with instant Clone() (zero boot yield!)
	task.spawn(function()
		local app = EnemyConfig.ThiefAppearance
		local remaining = #app.RegularHeadVariants + 1
		local doneSignal = Instance.new("BindableEvent")

		local function warmOne(vId: string, hId: number?, recolor: boolean)
			task.spawn(function()
				local temp = getOrCreateThiefTemplate(vId, hId, recolor)
				temp:Destroy()
				remaining -= 1
				if remaining <= 0 then
					doneSignal:Fire()
				end
			end)
		end

		for _, v in app.RegularHeadVariants do
			warmOne(v.id, v.hatId, v.recolorRed == true)
		end
		warmOne("ArmoredHelm", app.ArmoredHelmHatId, false)

		if remaining > 0 then
			doneSignal.Event:Wait()
		end
		doneSignal:Destroy()

		-- Publish clean display clones (real HumanoidDescription Shirt/Pants/Face/Helm + weapon)
		-- into ReplicatedStorage.BestiaryPreviews as a streaming-safe backup if Prairie is streamed out!
		local previewFolder = ReplicatedStorage:FindFirstChild("BestiaryPreviews")
		if previewFolder then
			previewFolder:Destroy()
		end
		local pf = Instance.new("Folder")
		pf.Name = "BestiaryPreviews"
		pf.Parent = ReplicatedStorage

		local function publishPreview(enemyKey: string, variantId: string, hatId: number?, recolorRed: boolean, weaponId: string)
			local clone = getOrCreateThiefTemplate(variantId, hatId, recolorRed)
			clone.Name = enemyKey
			local hrp = clone:FindFirstChild("HumanoidRootPart")
			local rightArm = clone:FindFirstChild("Right Arm")
			local hum = clone:FindFirstChildOfClass("Humanoid")
			if hrp and hrp:IsA("BasePart") then
				clone.PrimaryPart = hrp
				clone:PivotTo(CFrame.identity)
				sanitizeThiefRig(clone, recolorRed)
				if rightArm and rightArm:IsA("BasePart") then
					local built = MeleeWeaponModels.BuildInto(weaponId, clone, rightArm.CFrame * CFrame.new(0, -1, 0))
					createMotor("Handle", rightArm, built.handle, CFrame.new(0, -1, 0), CFrame.identity)
				end
				hrp.Anchored = true
			end
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
				hum.PlatformStand = true
			end
			for _, desc in clone:GetDescendants() do
				if desc:IsA("BaseScript") or desc:IsA("BillboardGui") or desc:IsA("Trail") then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.CanCollide = false
				end
			end
			clone.Parent = pf
		end

		publishPreview("Thief", "Durag", 127290326482794, true, "OldSword")
		publishPreview("ArmoredThief", "ArmoredHelm", app.ArmoredHelmHatId, false, "CopperSword")

		local pop = EnemyConfig.PrairiePopulation
		local thiefDef = EnemyConfig.Defs.Thief
		if thiefDef then
			for _ = 1, pop.Thief do
				local pos, yaw = pickRandomMeadowPosition(nil)
				spawnEnemy(thiefDef, pos, yaw, nil, nil)
			end
		end
		local armoredDef = EnemyConfig.Defs.ArmoredThief
		if armoredDef then
			for _ = 1, pop.ArmoredThief do
				local pos, yaw = pickRandomMeadowPosition(118)
				spawnEnemy(armoredDef, pos, yaw, nil, nil)
			end
		end
	end)

	local pop = EnemyConfig.PrairiePopulation
	local mossbudDef = EnemyConfig.Defs.Mossbud
	if mossbudDef then
		for _ = 1, pop.Mossbud do
			local pos, yaw = pickRandomMeadowPosition(96)
			spawnEnemy(mossbudDef, pos, yaw, nil, nil)
		end
	end

	-- Spawn Subterranean Bandit Mine Enemies randomly from wide validated candidate pools (strictly outside Arena Boss!)
	local cavePop = EnemyConfig.CavePopulation
	local pebbleDef = EnemyConfig.Defs.Pebble
	if pebbleDef then
		for _ = 1, cavePop.Pebble do
			local spec = pickRandomCaveSpawn("Pebble", nil)
			if spec then
				spawnEnemy(pebbleDef, spec.position, spec.yawDeg, spec, "Pebble")
			end
		end
	end
	local golemDef = EnemyConfig.Defs.LivingRock
	if golemDef then
		for _ = 1, cavePop.LivingRockFloor do
			local spec = pickRandomCaveSpawn("LivingRockFloor", nil)
			if spec then
				spawnEnemy(golemDef, spec.position, spec.yawDeg, spec, "LivingRockFloor")
			end
		end
		for _ = 1, cavePop.LivingRockCeiling do
			local spec = pickRandomCaveSpawn("LivingRockCeiling", nil)
			if spec then
				spawnEnemy(golemDef, spec.position, spec.yawDeg, spec, "LivingRockCeiling")
			end
		end
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		for _, agent in agents do
			stepAgent(agent, now, dt)
		end
	end)
end

-- Trigger a server-authoritative Mossbud ambush leaping out of a Prairie Bush!
function ThiefService.TriggerBushMossbudAmbush(
	bushPos: Vector3,
	target: Player?,
	onEnded: ((killed: boolean) -> ())?
): boolean
	local mossbudDef = EnemyConfig.Defs.Mossbud
	if not mossbudDef or not started then
		return false
	end

	local spawnPos = bushPos + Vector3.new(0, 2.2, 0)
	local yawDeg = rng:NextNumber(0, 360)
	local leapDir = Vector3.new(math.cos(math.rad(yawDeg)), 0, math.sin(math.rad(yawDeg)))
	if target and target.Character then
		local pHrp = target.Character:FindFirstChild("HumanoidRootPart")
		if pHrp and pHrp:IsA("BasePart") then
			local flat = Vector3.new(pHrp.Position.X - bushPos.X, 0, pHrp.Position.Z - bushPos.Z)
			if flat.Magnitude > 0.25 then
				leapDir = flat.Unit
				yawDeg = math.deg(math.atan2(-leapDir.X, -leapDir.Z))
			end
		end
	end

	local agent = spawnEnemy(mossbudDef, spawnPos, yawDeg, nil, nil, onEnded)
	if not agent then
		return false
	end
	startMossbudEmerge(agent, target, os.clock())
	-- Energetic spring leap up & out of the leaves toward the surprised player!
	agent.root.AssemblyLinearVelocity = Vector3.new(leapDir.X * 14, 24, leapDir.Z * 14)
	return true
end

return ThiefService
