--!strict
-- Server Thief NPC Spawner & 10 Hz State Machine AI (Pilgrammed-style R6 bandit).
-- Follows Enemy Animation State Protocol (writes Anim/Speed/Loop then AnimT last)
-- and data-driven cone hitboxes queried at exact strike times.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local MeleeWeaponModels = require(Shared:WaitForChild("MeleeWeaponModels"))
local Net = require(Shared:WaitForChild("Net"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PrairieTerrainBuilder = require(script.Parent:WaitForChild("PrairieTerrainBuilder"))
local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

export type ThiefKillHandler = (
	contributors: { Player },
	enemyId: string,
	weaponSpec: WeaponCatalog.WeaponSpec,
	deathPos: Vector3
) -> ()

-- Standard R6 joint rest rotations (identical to Roblox Block Rig R6)
local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

local ThiefService = {}

type EnemyState = "Idle" | "Alert" | "Chase" | "Attack" | "Recover" | "Hitstun" | "Staggered" | "Return" | "Dead"

type ThiefAgent = {
	def: EnemyConfig.EnemyDef,
	weaponSpec: WeaponCatalog.WeaponSpec,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	homePos: Vector3,
	homeYaw: number,
	state: EnemyState,
	stateEnteredAt: number,
	target: Player?,
	hasToken: boolean,
	attackById: { [string]: EnemyConfig.AttackDef },
	attackQueue: { EnemyConfig.AttackId },
	heavyCooldownUntil: number,
	comboCooldownUntil: number,
	lastPatternId: string?,
	activeAttack: EnemyConfig.AttackDef?,
	attackStartedAt: number,
	attackDir: Vector3,
	lungeApplied: boolean,
	hitIndex: number,
	recoverUntil: number,
	hitstunUntil: number,
	hitstunChainCount: number,
	lastHitstunAt: number,
	hitstunImmuneUntil: number,
	staggerUntil: number,
	nextMoveCmdAt: number,
	nextWanderAt: number,
	thinkPhase: number,
	contributors: { [Player]: number },
}

local agents: { ThiefAgent } = {}
local agentByModel: { [Model]: ThiefAgent } = {}
local killHandlers: { ThiefKillHandler } = {}
local targetTokens: { [Player]: number } = {}
local rng = Random.new()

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

-- Build a clean, stylized blocky R6 Pilgrammed Thief rig wielding Wooden Dagger, Old Sword, or Copper Sword
local function buildThiefModel(
	def: EnemyConfig.EnemyDef,
	weaponSpec: WeaponCatalog.WeaponSpec,
	spawnPos: Vector3,
	yawDeg: number
): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	model.Name = def.displayName

	local skinCol = Color3.fromRGB(218, 184, 146)
	local cloakCol = Color3.fromRGB(36, 38, 46)
	local cloakAccent = Color3.fromRGB(58, 42, 38)
	local pantsCol = Color3.fromRGB(28, 30, 36)
	local maskCol = Color3.fromRGB(92, 28, 34)

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), cloakCol, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1), cloakCol, Enum.Material.Fabric, true)
	torso.Parent = model

	local head = makePart("Head", Vector3.new(2, 1, 1), skinCol, Enum.Material.SmoothPlastic, true)
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head
	head.Parent = model

	local rightArm = makePart("Right Arm", Vector3.new(1, 2, 1), cloakCol, Enum.Material.Fabric, false)
	rightArm.Parent = model
	local leftArm = makePart("Left Arm", Vector3.new(1, 2, 1), cloakCol, Enum.Material.Fabric, false)
	leftArm.Parent = model
	local rightLeg = makePart("Right Leg", Vector3.new(1, 2, 1), pantsCol, Enum.Material.Fabric, false)
	rightLeg.Parent = model
	local leftLeg = makePart("Left Leg", Vector3.new(1, 2, 1), pantsCol, Enum.Material.Fabric, false)
	leftLeg.Parent = model

	-- Assemble exact R6 joints
	local baseCF = CFrame.new(spawnPos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	hrp.CFrame = baseCF
	torso.CFrame = baseCF
	head.CFrame = baseCF * CFrame.new(0, 1.5, 0)
	rightArm.CFrame = baseCF * CFrame.new(1.5, 0, 0)
	leftArm.CFrame = baseCF * CFrame.new(-1.5, 0, 0)
	rightLeg.CFrame = baseCF * CFrame.new(0.5, -2, 0)
	leftLeg.CFrame = baseCF * CFrame.new(-0.5, -2, 0)

	createMotor("RootJoint", hrp, torso, R6_ROOT, R6_ROOT)
	createMotor("Neck", torso, head, CFrame.new(0, 1, 0) * R6_ROOT, CFrame.new(0, -0.5, 0) * R6_ROOT)
	createMotor("Right Shoulder", torso, rightArm, CFrame.new(1, 0.5, 0) * R6_R, CFrame.new(-0.5, 0.5, 0) * R6_R)
	createMotor("Left Shoulder", torso, leftArm, CFrame.new(-1, 0.5, 0) * R6_L, CFrame.new(0.5, 0.5, 0) * R6_L)
	createMotor("Right Hip", torso, rightLeg, CFrame.new(1, -1, 0) * R6_R, CFrame.new(0.5, 1, 0) * R6_R)
	createMotor("Left Hip", torso, leftLeg, CFrame.new(-1, -1, 0) * R6_L, CFrame.new(-0.5, 1, 0) * R6_L)

	-- Pilgrammed Bandit visual details: dark hood + cowl, red bandana mask, eyes, leather belt, and silver dagger
	local hood = makePart("BanditHood", Vector3.new(1.44, 0.56, 1.48), cloakCol, Enum.Material.Fabric, false)
	hood.Massless = true
	hood.Parent = model
	weldParts(head, hood, CFrame.new(0, 0.44, 0.06))

	local cowl = makePart("BanditCowl", Vector3.new(1.44, 0.88, 0.72), cloakCol, Enum.Material.Fabric, false)
	cowl.Massless = true
	cowl.Parent = model
	weldParts(head, cowl, CFrame.new(0, -0.02, 0.40))

	local mask = makePart("BanditMask", Vector3.new(1.36, 0.50, 1.36), maskCol, Enum.Material.Fabric, false)
	mask.Massless = true
	mask.Parent = model
	weldParts(head, mask, CFrame.new(0, -0.26, -0.02))

	-- Crisp expressive eyes sitting cleanly on the face strip between hood brow and red bandana
	for _, ex in { -0.21, 0.21 } do
		local eye = makePart("Eye", Vector3.new(0.15, 0.13, 0.06), Color3.fromRGB(22, 22, 26), Enum.Material.SmoothPlastic, false)
		eye.Massless = true
		eye.Parent = model
		weldParts(head, eye, CFrame.new(ex, 0.06, -0.63))
	end

	local belt = makePart("LeatherBelt", Vector3.new(2.08, 0.32, 1.08), cloakAccent, Enum.Material.Leather, false)
	belt.Massless = true
	belt.Parent = model
	weldParts(torso, belt, CFrame.new(0, -0.78, 0))

	-- Random Pilgrammed Thief weapon (Wooden Dagger, Old Sword, or Copper Sword) on animated Handle Motor6D
	local built = MeleeWeaponModels.BuildInto(weaponSpec.id, model, rightArm.CFrame * CFrame.new(0, -1, 0))
	createMotor("Handle", rightArm, built.handle, CFrame.new(0, -1, 0), CFrame.identity)

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = weaponSpec.thiefWalkSpeed
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	model.PrimaryPart = hrp
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("EnemyId", def.id)
	model:SetAttribute("WeaponId", weaponSpec.id)
	model:SetAttribute("WeaponName", weaponSpec.displayName)
	model:SetAttribute("EnemyDisplayName", def.displayName .. " (" .. weaponSpec.shortLabel .. ")")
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
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hum and hum.Health > 0 and hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
			local d = (hrp.Position - agent.root.Position).Magnitude
			local fromHome = (hrp.Position - agent.homePos).Magnitude
			if d <= agent.def.aggroRange and fromHome <= agent.def.leashRange and d < bestDist then
				bestDist = d
				bestPlayer = p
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

local function startAttackStep(agent: ThiefAgent, stepId: EnemyConfig.AttackId, targetRoot: BasePart?, now: number): boolean
	local atk = agent.attackById[stepId]
	if not atk then
		return false
	end
	agent.humanoid:MoveTo(agent.root.Position)
	agent.humanoid.AutoRotate = false
	agent.activeAttack = atk
	agent.attackStartedAt = now
	agent.lungeApplied = false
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

	local spd = math.max(0.5, agent.weaponSpec.speedMult)
	setEnemyState(agent, "Attack")
	agent.model:SetAttribute("EnemyTelegraph", atk.id)
	agent.model:SetAttribute("EnemyTelegraphT", workspace:GetServerTimeNow())
	setEnemyAnim(agent.model, "Thief_" .. atk.id, spd, false)
	return true
end

local function scaleAttackByWeapon(atk: EnemyConfig.AttackDef, spec: WeaponCatalog.WeaponSpec): EnemyConfig.AttackDef
	local spd = spec.speedMult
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
			d[idx] = math.max(1, math.floor(val * spec.damageMult + 0.5))
		end
		scaledDmgs = d
	end
	return {
		id = atk.id,
		range = atk.range * math.max(0.85, spec.reachMult),
		reach = atk.reach * spec.reachMult,
		halfAngleDeg = atk.halfAngleDeg,
		heightTol = atk.heightTol,
		windup = atk.windup / spd,
		hitTime = atk.hitTime / spd,
		hitTimes = scaledTimes,
		hitDamages = scaledDmgs,
		duration = atk.duration / spd,
		damage = math.max(1, math.floor(atk.damage * spec.damageMult + 0.5)),
		knockback = atk.knockback * spec.knockbackMult,
		lungeSpeed = atk.lungeSpeed,
		cooldown = atk.cooldown,
		heavy = atk.heavy,
	}
end

local function isClearOfObstacles(pos: Vector3): boolean
	local world = workspace:FindFirstChild("HavenbrookWorld")
	local terrainFolder = if world then world:FindFirstChild("01_Terrain") else nil
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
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

local function pickRandomMeadowPosition(): (Vector3, number)
	local b = WorldZones.BanditSpawnBounds
	local mirrorPos = WorldZones.Mirrors.bandit_overlook_mirror.interactPos
	local watchtowerPos = Vector3.new(152, 12, -86)
	local southCampPos = Vector3.new(198, 12, 166)
	for _ = 1, 48 do
		local x = rng:NextNumber(b.minX, b.maxX)
		local z = rng:NextNumber(b.minZ, b.maxZ)
		local gy = PrairieTerrainBuilder.SampleWalkableGround(x, z)
		if gy and gy >= 3.5 and gy <= 16.5 then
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
	local fallbackY = PrairieTerrainBuilder.SampleWalkableGround(112, 4) or 4.0
	return Vector3.new(112 + rng:NextNumber(-8, 8), fallbackY + 3.0, 4 + rng:NextNumber(-8, 8)), rng:NextNumber(0, 360)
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

local function spawnThief(def: EnemyConfig.EnemyDef, homePos: Vector3, homeYaw: number)
	local weaponSpec = WeaponCatalog.PickRandomThiefWeapon(rng)
	local model, hum, root = buildThiefModel(def, weaponSpec, homePos, homeYaw)

	local byId: { [string]: EnemyConfig.AttackDef } = {}
	for _, atk in def.attacks do
		byId[atk.id] = scaleAttackByWeapon(atk, weaponSpec)
	end

	local agent: ThiefAgent = {
		def = def,
		weaponSpec = weaponSpec,
		model = model,
		humanoid = hum,
		root = root,
		homePos = homePos,
		homeYaw = homeYaw,
		state = "Idle",
		stateEnteredAt = os.clock(),
		target = nil,
		hasToken = false,
		attackById = byId,
		attackQueue = {},
		heavyCooldownUntil = 0,
		comboCooldownUntil = 0,
		lastPatternId = nil,
		activeAttack = nil,
		attackStartedAt = 0,
		attackDir = Vector3.new(0, 0, -1),
		lungeApplied = false,
		hitIndex = 0,
		recoverUntil = 0,
		hitstunUntil = 0,
		hitstunChainCount = 0,
		lastHitstunAt = -math.huge,
		hitstunImmuneUntil = 0,
		staggerUntil = 0,
		nextMoveCmdAt = 0,
		nextWanderAt = os.clock() + rng:NextNumber(2.0, 5.5),
		thinkPhase = rng:NextNumber(0, 0.1),
		contributors = {},
	}
	agentByModel[model] = agent

	hum.Died:Connect(function()
		releaseToken(agent)
		agent.target = nil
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

		task.delay(def.respawnDelay, function()
			if model.Parent then
				model:Destroy()
			end
			local newPos, newYaw = pickRandomMeadowPosition()
			spawnThief(def, newPos, newYaw)
		end)
	end)

	table.insert(agents, agent)
end

local function stepAgent(agent: ThiefAgent, now: number)
	if agent.state == "Dead" or agent.humanoid.Health <= 0 or not agent.model.Parent then
		return
	end

	local root = agent.root
	local hum = agent.humanoid

	-- Validate current target
	local targetRoot: BasePart? = nil
	if agent.target then
		local tChar = agent.target.Character
		local tHum = if tChar then tChar:FindFirstChildOfClass("Humanoid") else nil
		local tHrp = if tChar then tChar:FindFirstChild("HumanoidRootPart") else nil
		if tHum and tHum.Health > 0 and tHrp and tHrp:IsA("BasePart") and agent.target.Parent then
			targetRoot = tHrp
		else
			releaseToken(agent)
			agent.target = nil
		end
	end

	-- Staggered state (triggered when player lands a timed Parry!): interrupts attacks & locks AI for punish window
	if agent.state == "Staggered" then
		if now >= agent.staggerUntil then
			hum.AutoRotate = true
			agent.recoverUntil = now + 0.25
			agent.comboCooldownUntil = now + 0.55
			setEnemyState(agent, "Recover")
			setEnemyAnim(agent.model, "Thief_Idle", 1, true)
		end
		return
	end

	-- Hitstun state (brief micro-stun on incoming hits: locks movement & cancels current attack for ~280-420ms, NOT full stagger!)
	if agent.state == "Hitstun" then
		if now >= agent.hitstunUntil then
			hum.AutoRotate = true
			agent.nextMoveCmdAt = 0
			if agent.target and targetRoot and not WorldZones.IsSafePosition(targetRoot.Position) then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, "Thief_Run", 1, true)
			else
				setEnemyState(agent, "Idle")
				setEnemyAnim(agent.model, "Thief_Idle", 1, true)
			end
		end
		return
	end

	-- Attack state runs smoothly on every Heartbeat tick for crisp hit timing
	if agent.state == "Attack" and agent.activeAttack then
		local atk = agent.activeAttack
		local elapsed = now - agent.attackStartedAt

		-- Track target during first 60% of windup, then lock aim so sideways/roll dodging works fairly!
		if elapsed < atk.windup * 0.6 and targetRoot then
			local diff = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
			if diff.Magnitude > 1e-4 then
				agent.attackDir = diff.Unit
			end
		end
		faceFlat(root, agent.attackDir)

		-- Brief lunge forward right as the strike begins
		if not agent.lungeApplied and elapsed >= math.max(0, atk.windup - 0.04) then
			agent.lungeApplied = true
			if atk.lungeSpeed > 0 then
				root.AssemblyLinearVelocity = agent.attackDir * atk.lungeSpeed + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			end
		end

		-- Authoritative server hitbox query (supports single strike or multi-hit cyclone spin ticks)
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
			end
			local isFinalTick = (nextIdx == totalHits)
			local tickDmg = if hitDamages and hitDamages[nextIdx] then hitDamages[nextIdx] else atk.damage
			local tickKb = if isFinalTick then atk.knockback else 6
			local tickHeavy = atk.heavy and isFinalTick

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
						DamageService.ApplyDamage(char, tickDmg, agent.model, kbDir, tickKb, tickHeavy)
						if agent.state ~= "Attack" then
							break
						end
					end
				end
			end
			if agent.state ~= "Attack" then
				return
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

			if nextStep and targetClose and startAttackStep(agent, nextStep, targetRoot, now) then
				return
			end

			table.clear(agent.attackQueue)
			agent.activeAttack = nil
			hum.AutoRotate = true
			releaseToken(agent)
			local postRecover = if atk.heavy then 0.42 else 0.30
			agent.recoverUntil = now + postRecover
			agent.comboCooldownUntil = now + postRecover + rng:NextNumber(0.35, 0.75)
			setEnemyState(agent, "Recover")
			setEnemyAnim(agent.model, "Thief_Idle", 1, true)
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
			if agent.target then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, "Thief_Run", 1, true)
			else
				setEnemyState(agent, "Return")
				setEnemyAnim(agent.model, "Thief_Run", 0.9, true)
			end
		end
		return
	end

	if agent.state == "Alert" then
		if targetRoot then
			faceFlat(root, targetRoot.Position - root.Position)
		end
		if now - agent.stateEnteredAt >= 0.35 then
			if agent.target then
				setEnemyState(agent, "Chase")
				setEnemyAnim(agent.model, "Thief_Run", 1, true)
			else
				setEnemyState(agent, "Idle")
				setEnemyAnim(agent.model, "Thief_Idle", 1, true)
			end
		end
		return
	end

	if agent.state == "Return" then
		local distHome = (root.Position - agent.homePos).Magnitude
		if distHome <= 3.5 then
			hum:MoveTo(root.Position)
			hum.Health = hum.MaxHealth
			table.clear(agent.contributors)
			faceFlat(root, CFrame.Angles(0, math.rad(agent.homeYaw), 0).LookVector)
			setEnemyState(agent, "Idle")
			setEnemyAnim(agent.model, "Thief_Idle", 1, true)
			return
		end
		if now >= agent.nextMoveCmdAt then
			agent.nextMoveCmdAt = now + 0.3
			hum:MoveTo(agent.homePos)
		end
		-- Re-aggro if a player steps close while returning
		local nearP, nearD = findNearestTarget(agent)
		if nearP and nearD <= agent.def.aggroRange * 0.75 then
			agent.target = nearP
			setEnemyState(agent, "Chase")
			setEnemyAnim(agent.model, "Thief_Run", 1, true)
		end
		return
	end

	if agent.state == "Idle" then
		local nearP = findNearestTarget(agent)
		if nearP then
			agent.target = nearP
			setEnemyState(agent, "Alert")
			setEnemyAnim(agent.model, "Thief_Idle", 1.15, true)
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
		local distFromHome = (root.Position - agent.homePos).Magnitude
		if not targetRoot or distFromHome > agent.def.leashRange or WorldZones.IsSafePosition(targetRoot.Position) or root.Position.X < 56 then
			releaseToken(agent)
			agent.target = nil
			setEnemyState(agent, "Return")
			setEnemyAnim(agent.model, "Thief_Run", 0.9, true)
			return
		end

		local toTarget = targetRoot.Position - root.Position
		local flatDist = Vector3.new(toTarget.X, 0, toTarget.Z).Magnitude

		local chosenPat = pickPattern(agent, flatDist, now)
		if chosenPat and agent.target and tryAcquireToken(agent, agent.target) then
			agent.lastPatternId = chosenPat.id
			table.clear(agent.attackQueue)
			for i = 2, #chosenPat.steps do
				table.insert(agent.attackQueue, chosenPat.steps[i])
			end
			if startAttackStep(agent, chosenPat.steps[1], targetRoot, now) then
				return
			end
		end

		-- Move toward player (stop just outside personal space so NPCs don't push the player)
		if flatDist > 4.2 then
			if now >= agent.nextMoveCmdAt then
				agent.nextMoveCmdAt = now + 0.15
				hum:MoveTo(targetRoot.Position)
			end
		else
			hum:MoveTo(root.Position)
			faceFlat(root, toTarget)
		end
	end
end

local started = false

-- Called by DamageService when a player lands a Perfect Parry on this enemy!
function ThiefService.ApplyStagger(targetModel: Model, duration: number, fromPos: Vector3?)
	for _, agent in agents do
		if agent.model == targetModel then
			if agent.state == "Dead" or agent.humanoid.Health <= 0 or not agent.model.Parent then
				return
			end
			local now = os.clock()
			agent.activeAttack = nil
			table.clear(agent.attackQueue)
			releaseToken(agent)
			agent.model:SetAttribute("EnemyTelegraph", "")
			agent.humanoid:MoveTo(agent.root.Position)
			agent.humanoid.AutoRotate = false

			-- Knock the parried Thief back off balance
			if fromPos then
				local push = Vector3.new(agent.root.Position.X - fromPos.X, 0, agent.root.Position.Z - fromPos.Z)
				if push.Magnitude > 1e-4 then
					agent.root.AssemblyLinearVelocity = push.Unit * 16 + Vector3.new(0, 6, 0)
				end
			end

			agent.staggerUntil = now + math.max(0.5, duration)
			setEnemyState(agent, "Staggered")
			-- Played at 0.5x speed per Hit Reactions Stagger and Hit-Stop.md (reads as heavy dazed stagger)
			setEnemyAnim(agent.model, "Thief_Stagger", 0.5, true)
			combatFeedback:FireAllClients("Stagger", agent.model, nil, math.floor(duration * 10 + 0.5))
			return
		end
	end
end

-- Brief micro-stun when a Thief takes a hit (cancels current swing & halts AI for ~280-420ms, without full Stagger/Poise Break)
local function applyHitstun(agent: ThiefAgent, attacker: Player?, isHeavy: boolean)
	if agent.state == "Dead" or agent.state == "Staggered" or agent.humanoid.Health <= 0 or not agent.model.Parent then
		return
	end
	local now = os.clock()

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
	agent.activeAttack = nil
	table.clear(agent.attackQueue)
	releaseToken(agent)
	agent.model:SetAttribute("EnemyTelegraph", "")
	agent.humanoid:MoveTo(agent.root.Position)
	agent.humanoid.AutoRotate = false
	-- Push next attack back slightly so Thief cannot insta-swing the millisecond hitstun ends
	agent.comboCooldownUntil = math.max(agent.comboCooldownUntil, now + dur + 0.14)
	agent.hitstunUntil = math.max(agent.hitstunUntil, now + dur)

	setEnemyState(agent, "Hitstun")
	setEnemyAnim(agent.model, "Thief_HitFlinch", 0.95, false)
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
		if allowHitstun == false then
			-- Fast light hits (e.g. Wooden Dagger M1 step 1/2) wake & aggro idle/returning Thief without interrupting attacks
			if attacker and not agent.target then
				local char = attacker.Character
				local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") and not WorldZones.IsSafePosition(hrp.Position) then
					agent.target = attacker
					if agent.state == "Idle" or agent.state == "Return" then
						setEnemyState(agent, "Chase")
						setEnemyAnim(agent.model, "Thief_Run", 1, true)
					end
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

	local thiefDef = EnemyConfig.Defs.Thief
	if thiefDef then
		for _ = 1, WorldZones.BanditSpawnBounds.maxActiveThieves do
			local pos, yaw = pickRandomMeadowPosition()
			spawnThief(thiefDef, pos, yaw)
		end
	end

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, agent in agents do
			stepAgent(agent, now)
		end
	end)
end

return ThiefService
