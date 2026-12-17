--!strict
-- Server-Authoritative Player Minion Summon Service (Iron Arm Accessory [C] Ability):
--   - Raycasts straight down beneath player's feet (Terrain AND BasePart) to read floor Material & Color
--   - Summons 2 armless ULTRAKILL Filth-style hunched minions shaped by the ground material:
--       * Rock/Slate/Cobblestone/etc.  -> "Ston"   (higher HP & DEF tank)
--       * Grass/LeafyGrass/Ground/Mud  -> "Turf"   (faster sprint & pounce cadence)
--       * Snow/Ice/Glacier             -> "Frost"  (chilling bites slow hit enemies)
--       * Sand/Wood/Metal/Other        -> matches exact floor material & color naturally!
--   - Face Decal ID 630598 on Head, completely armless (no Left/Right Arm), hunched Idle/Run,
--     and Pounce Bite attack (fast chase -> crouch telegraph -> forward diving bite -> ground recovery on miss).
--   - Minions have real HP & DEF and can be targeted, attacked, and destroyed by nearby enemies & Boss!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local Net = require(Shared:WaitForChild("Net"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local RagdollService = require(script.Parent:WaitForChild("RagdollService"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

local PlayerMinionService = {}

PlayerMinionService.ManaCost = 22
PlayerMinionService.Cooldown = 6.5
PlayerMinionService.MaxPerPlayer = 2
PlayerMinionService.SummonCount = 2
PlayerMinionService.LifetimeSec = 25.0
PlayerMinionService.FolderName = "PlayerMinions"
-- Bundle 630598 ("Classic Zombie Drakobloxxer" Dynamic Head -> Face Texture 97200250919023 with full alpha transparency!)
PlayerMinionService.FilthFaceTexture = "rbxassetid://97200250919023"

-- Builds R6 Filth Head using Bundle 630598 face decal (97200250919023) with full alpha so Rock/Grass/Snow/Sand shows through cleanly!
function PlayerMinionService.CreateFilthHead(s: number, col: Color3, mat: Enum.Material, headCF: CFrame): BasePart
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2, 1, 1) * s
	head.Color = col
	head.Material = mat
	head.Anchored = false
	head.CanCollide = false
	head.CanQuery = false
	head.CanTouch = false
	head.TopSurface = Enum.SurfaceType.Smooth
	head.BottomSurface = Enum.SurfaceType.Smooth
	head.CFrame = headCF

	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head

	local face = Instance.new("Decal")
	face.Name = "face"
	face.Face = Enum.NormalId.Front
	face.Texture = PlayerMinionService.FilthFaceTexture
	face.Parent = head

	-- Low-opacity translucent white Head Trail (activated ONLY during PounceLeap in EnemyClient!)
	local attTop = Instance.new("Attachment")
	attTop.Name = "FilthTrailTop"
	attTop.Position = Vector3.new(0, 0.48 * s, 0)
	attTop.Parent = head

	local attBot = Instance.new("Attachment")
	attBot.Name = "FilthTrailBot"
	attBot.Position = Vector3.new(0, -0.48 * s, 0)
	attBot.Parent = head

	local trail = Instance.new("Trail")
	trail.Name = "FilthHeadTrail"
	trail.Attachment0 = attTop
	trail.Attachment1 = attBot
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.56),
		NumberSequenceKeypoint.new(0.45, 0.78),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(0.60, 0.52),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	trail.Lifetime = 0.24
	trail.MinLength = 0.1
	trail.FaceCamera = true
	trail.LightEmission = 0.32
	trail.Enabled = false
	trail.Parent = head

	return head
end

function PlayerMinionService.GetFilthFaceTexture(): string
	return PlayerMinionService.FilthFaceTexture
end

type MinionVariantSpec = {
	name: string,
	maxHp: number,
	defense: number,
	walkSpeed: number,
	biteDamage: number,
	pounceSpeed: number,
	pounceCooldown: number,
	torsoMat: Enum.Material,
	limbMat: Enum.Material,
	torsoColor: Color3,
	limbColor: Color3,
	particleColor: Color3,
	appliesFrostSlow: boolean,
}

type MinionState = "Chase" | "PounceWindup" | "PounceLeap" | "PounceRecover" | "Dead"

type ActiveMinion = {
	owner: Player,
	model: Model,
	hum: Humanoid,
	root: BasePart,
	spec: MinionVariantSpec,
	spawnedAt: number,
	expiresAt: number,
	state: MinionState,
	stateStartedAt: number,
	stateDuration: number,
	nextPounceAt: number,
	pounceDir: Vector3,
	pounceHitDone: boolean,
	lastHealth: number,
	deadAt: number,
}

type FrostedEnemy = {
	hum: Humanoid,
	origWalkSpeed: number,
	untilAt: number,
	highlight: Highlight?,
}

local activeMinions: { ActiveMinion } = {}
local frostedEnemies: { [Model]: FrostedEnemy } = {}

local POUNCE_TRIGGER_RANGE = 18.5
local POUNCE_WINDUP_DUR = 0.26
local POUNCE_LEAP_DUR = 0.36
local POUNCE_MISS_RECOVER_DUR = 0.68
local POUNCE_HIT_SETTLE_DUR = 0.36
local POUNCE_BITE_RADIUS = 4.8

local ROCK_MATS: { [Enum.Material]: boolean } = {
	[Enum.Material.Rock] = true,
	[Enum.Material.Slate] = true,
	[Enum.Material.Cobblestone] = true,
	[Enum.Material.Basalt] = true,
	[Enum.Material.Concrete] = true,
	[Enum.Material.Pebble] = true,
	[Enum.Material.Granite] = true,
	[Enum.Material.Limestone] = true,
	[Enum.Material.Sandstone] = true,
	[Enum.Material.Brick] = true,
	[Enum.Material.Asphalt] = true,
	[Enum.Material.Pavement] = true,
	[Enum.Material.CrackedLava] = true,
}

local GRASS_MATS: { [Enum.Material]: boolean } = {
	[Enum.Material.Grass] = true,
	[Enum.Material.LeafyGrass] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Mud] = true,
}

local FROST_MATS: { [Enum.Material]: boolean } = {
	[Enum.Material.Snow] = true,
	[Enum.Material.Ice] = true,
	[Enum.Material.Glacier] = true,
}

local function getOrCreateMinionsFolder(): Folder
	local existing = workspace:FindFirstChild(PlayerMinionService.FolderName)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = PlayerMinionService.FolderName
	f.Parent = workspace
	return f
end

local function makePart(name: string, size: Vector3, col: Color3, mat: Enum.Material, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = col
	p.Material = mat
	p.Anchored = false
	p.CanCollide = collide
	p.CanQuery = false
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

local function faceFlat(root: BasePart, dir: Vector3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude > 1e-4 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
end

local function darken(c: Color3, mult: number): Color3
	return Color3.new(math.clamp(c.R * mult, 0, 1), math.clamp(c.G * mult, 0, 1), math.clamp(c.B * mult, 0, 1))
end

local function buildEnvRaycastParams(excludeExtra: Instance?): RaycastParams
	local exclude: { Instance } = {}
	if excludeExtra then
		table.insert(exclude, excludeExtra)
	end
	local enemies = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemies then
		table.insert(exclude, enemies)
	end
	local minions = workspace:FindFirstChild(PlayerMinionService.FolderName)
	if minions then
		table.insert(exclude, minions)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = exclude
	rp.IgnoreWater = true
	return rp
end

local function sampleFloorMaterial(character: Model, root: BasePart): (Enum.Material, Color3, number)
	local rp = buildEnvRaycastParams(character)
	local hit = workspace:Raycast(root.Position + Vector3.new(0, 0.5, 0), Vector3.new(0, -11, 0), rp)
	if hit then
		local mat = hit.Material
		local col = Color3.fromRGB(112, 108, 104)
		if hit.Instance == workspace.Terrain then
			local ok, tCol = pcall(function()
				return workspace.Terrain:GetMaterialColor(mat)
			end)
			if ok and typeof(tCol) == "Color3" then
				col = tCol
			end
		elseif hit.Instance and hit.Instance:IsA("BasePart") then
			col = hit.Instance.Color
		end
		return mat, col, hit.Position.Y
	end
	return Enum.Material.Rock, Color3.fromRGB(108, 104, 100), root.Position.Y - 3.0
end

local function resolveMinionVariant(mat: Enum.Material, floorCol: Color3): MinionVariantSpec
	if ROCK_MATS[mat] then
		-- Batu -> Ston (HP & DEF lebih tebal!)
		return {
			name = "Ston",
			maxHp = 135,
			defense = 5,
			walkSpeed = 16.0,
			biteDamage = 14,
			pounceSpeed = 62.0,
			pounceCooldown = 1.05,
			torsoMat = Enum.Material.Rock,
			limbMat = Enum.Material.Slate,
			torsoColor = Color3.fromRGB(108, 104, 100),
			limbColor = Color3.fromRGB(90, 86, 82),
			particleColor = Color3.fromRGB(162, 154, 144),
			appliesFrostSlow = false,
		}
	elseif GRASS_MATS[mat] then
		-- Rumput / Tanah -> Turf (sprint & pounce paling cepat & agresif!)
		return {
			name = "Turf",
			maxHp = 85,
			defense = 1,
			walkSpeed = 22.0,
			biteDamage = 12,
			pounceSpeed = 72.0,
			pounceCooldown = 0.72,
			torsoMat = Enum.Material.Grass,
			limbMat = Enum.Material.Ground,
			torsoColor = Color3.fromRGB(86, 138, 66),
			limbColor = Color3.fromRGB(104, 78, 54),
			particleColor = Color3.fromRGB(132, 206, 94),
			appliesFrostSlow = false,
		}
	elseif FROST_MATS[mat] then
		-- Salju / Es -> Frost (gigitan memperlambat musuh!)
		return {
			name = "Frost",
			maxHp = 95,
			defense = 2,
			walkSpeed = 18.0,
			biteDamage = 13,
			pounceSpeed = 65.0,
			pounceCooldown = 0.90,
			torsoMat = Enum.Material.Ice,
			limbMat = Enum.Material.Snow,
			torsoColor = Color3.fromRGB(168, 224, 246),
			limbColor = Color3.fromRGB(224, 242, 252),
			particleColor = Color3.fromRGB(176, 238, 255),
			appliesFrostSlow = true,
		}
	elseif mat == Enum.Material.Sand then
		return {
			name = "Sand",
			maxHp = 95,
			defense = 2,
			walkSpeed = 19.5,
			biteDamage = 13,
			pounceSpeed = 68.0,
			pounceCooldown = 0.85,
			torsoMat = Enum.Material.Sand,
			limbMat = Enum.Material.Sandstone,
			torsoColor = floorCol,
			limbColor = darken(floorCol, 0.85),
			particleColor = floorCol,
			appliesFrostSlow = false,
		}
	elseif mat == Enum.Material.Wood or mat == Enum.Material.WoodPlanks then
		return {
			name = "Timber",
			maxHp = 105,
			defense = 2,
			walkSpeed = 18.5,
			biteDamage = 13,
			pounceSpeed = 65.0,
			pounceCooldown = 0.90,
			torsoMat = mat,
			limbMat = Enum.Material.Wood,
			torsoColor = floorCol,
			limbColor = darken(floorCol, 0.82),
			particleColor = floorCol,
			appliesFrostSlow = false,
		}
	else
		local displayName = if mat == Enum.Material.Metal or mat == Enum.Material.DiamondPlate or mat == Enum.Material.CorrodedMetal
			then "Alloy"
			else "Golem"
		return {
			name = displayName,
			maxHp = 100,
			defense = 2,
			walkSpeed = 18.5,
			biteDamage = 13,
			pounceSpeed = 65.0,
			pounceCooldown = 0.90,
			torsoMat = mat,
			limbMat = mat,
			torsoColor = floorCol,
			limbColor = darken(floorCol, 0.85),
			particleColor = floorCol,
			appliesFrostSlow = false,
		}
	end
end

local function setMinionAnim(m: ActiveMinion, animName: string, speed: number, loop: boolean)
	if m.model and m.model.Parent then
		m.model:SetAttribute("EnemyAnim", animName)
		m.model:SetAttribute("EnemyAnimSpeed", speed)
		m.model:SetAttribute("EnemyAnimLoop", loop)
		m.model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())
	end
end

local function applyFrostChill(targetModel: Model, now: number)
	local hum = targetModel:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local existing = frostedEnemies[targetModel]
	if existing then
		existing.untilAt = now + 2.6
		return
	end
	local origSpd = hum.WalkSpeed
	if origSpd <= 2 then
		return
	end
	hum.WalkSpeed = math.max(5, origSpd * 0.68)

	local hl = Instance.new("Highlight")
	hl.Name = "FrostChillTint"
	hl.FillColor = Color3.fromRGB(142, 224, 255)
	hl.FillTransparency = 0.72
	hl.OutlineColor = Color3.fromRGB(196, 244, 255)
	hl.OutlineTransparency = 0.35
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = targetModel

	frostedEnemies[targetModel] = {
		hum = hum,
		origWalkSpeed = origSpd,
		untilAt = now + 2.6,
		highlight = hl,
	}
end

-- Build armless ULTRAKILL Filth-style R6 minion (ZERO arms, hunched posture, Face ID 630598, floor material & color!)
local function buildPlayerMinionModel(owner: Player, spec: MinionVariantSpec, spawnPos: Vector3, faceDir: Vector3): (Model, Humanoid, BasePart)
	local s = 0.92
	local spawnCF = CFrame.lookAt(spawnPos, spawnPos + faceDir)

	local model = Instance.new("Model")
	model.Name = spec.name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1) * s, spec.torsoColor, spec.torsoMat, false)
	hrp.Transparency = 1
	hrp.CFrame = spawnCF
	hrp.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1) * s, spec.torsoColor, spec.torsoMat, true)
	torso.CFrame = spawnCF
	torso.Parent = model

	-- Head using Bundle 630598 (Classic Zombie Drakobloxxer) tinted to match summoned floor material & color!
	local head = PlayerMinionService.CreateFilthHead(s, spec.torsoColor, spec.torsoMat, spawnCF * CFrame.new(0, 1.5 * s, 0))
	head.Parent = model

	-- COMPLETELY ARMLESS (no Left Arm, no Right Arm, no Shoulders!)
	local leftLeg = makePart("Left Leg", Vector3.new(1, 2, 1) * s, spec.limbColor, spec.limbMat, false)
	leftLeg.CFrame = spawnCF * CFrame.new(-0.5 * s, -2.0 * s, 0)
	leftLeg.Parent = model

	local rightLeg = makePart("Right Leg", Vector3.new(1, 2, 1) * s, spec.limbColor, spec.limbMat, false)
	rightLeg.CFrame = spawnCF * CFrame.new(0.5 * s, -2.0 * s, 0)
	rightLeg.Parent = model

	local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	makeMotor("RootJoint", hrp, torso, R6_ROOT, R6_ROOT)
	makeMotor("Neck", torso, head, CFrame.new(0, 1 * s, 0) * R6_ROOT, CFrame.new(0, -0.5 * s, 0) * R6_ROOT)
	makeMotor("Left Hip", torso, leftLeg, CFrame.new(-1 * s, -1 * s, 0) * R6_L, CFrame.new(-0.5 * s, 1 * s, 0) * R6_L)
	makeMotor("Right Hip", torso, rightLeg, CFrame.new(1 * s, -1 * s, 0) * R6_R, CFrame.new(0.5 * s, 1 * s, 0) * R6_R)

	-- Subtle floor-material elemental aura wisps
	local pfx = Instance.new("ParticleEmitter")
	pfx.Name = "MinionElementAura"
	pfx.Color = ColorSequence.new(spec.particleColor)
	pfx.LightEmission = if spec.appliesFrostSlow then 0.55 else 0.15
	pfx.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.16),
		NumberSequenceKeypoint.new(1, 0),
	})
	pfx.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	pfx.Lifetime = NumberRange.new(0.45, 0.85)
	pfx.Rate = 6
	pfx.Speed = NumberRange.new(0.8, 1.8)
	pfx.SpreadAngle = Vector2.new(40, 40)
	pfx.Parent = torso

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	RagdollService.PrepareHumanoid(hum)
	hum.MaxHealth = spec.maxHp
	hum.Health = spec.maxHp
	hum.WalkSpeed = spec.walkSpeed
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
	model:SetAttribute("IsPlayerMinion", true)
	model:SetAttribute("MinionOwnerUserId", owner.UserId)
	model:SetAttribute("MinionVariant", spec.name)
	model:SetAttribute("EnemyArchetype", "Ston") -- loads Filth_* hunched armless animations in EnemyClient!
	model:SetAttribute("EnemyDisplayName", spec.name)
	model:SetAttribute("EnemySizeClass", "Small")
	model:SetAttribute("EnemyDefense", spec.defense)
	model:SetAttribute("EnemyState", "Chase")
	model:SetAttribute("EnemyAnim", "Filth_Idle")
	model:SetAttribute("EnemyAnimSpeed", 1.0)
	model:SetAttribute("EnemyAnimLoop", true)
	model:SetAttribute("EnemyAnimT", workspace:GetServerTimeNow())

	return model, hum, hrp
end

function PlayerMinionService.GetActiveCount(player: Player): number
	local count = 0
	for _, m in activeMinions do
		if m.owner == player and m.state ~= "Dead" and m.model.Parent then
			count += 1
		end
	end
	return count
end

local function clearOwnerMinions(player: Player)
	local i = 1
	while i <= #activeMinions do
		local m = activeMinions[i]
		if m.owner == player then
			if m.model.Parent then
				m.model:Destroy()
			end
			table.remove(activeMinions, i)
		else
			i += 1
		end
	end
end

-- Summons 2 Filth-style floor-material minions side-by-side ahead of player (Iron Arm Accessory [C] ability!)
function PlayerMinionService.SummonPairForPlayer(player: Player, character: Model, root: BasePart): (boolean, string?, number)
	local mat, floorCol, floorY = sampleFloorMaterial(character, root)
	local spec = resolveMinionVariant(mat, floorCol)

	-- Cleanly replace previous active minions of this player so max active stays 2
	clearOwnerMinions(player)

	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local fDir = if look.Magnitude > 1e-4 then look.Unit else Vector3.new(0, 0, 1)
	local rDir = Vector3.new(-fDir.Z, 0, fDir.X)
	local folder = getOrCreateMinionsFolder()
	local rp = buildEnvRaycastParams(character)
	local now = os.clock()

	local sideOffsets = { -3.6, 3.6 }
	local spawnedCount = 0
	for idx, sideDist in sideOffsets do
		local candXZ = Vector3.new(
			root.Position.X + fDir.X * 5.2 + rDir.X * sideDist,
			root.Position.Y + 2.0,
			root.Position.Z + fDir.Z * 5.2 + rDir.Z * sideDist
		)
		local spawnY = floorY + 2.9
		-- Clamp if a wall blocks one side offset
		local wallHit = workspace:Raycast(root.Position + Vector3.new(0, 0.6, 0), Vector3.new(candXZ.X - root.Position.X, 0, candXZ.Z - root.Position.Z), rp)
		if wallHit then
			candXZ = Vector3.new(
				root.Position.X + fDir.X * 2.5 + rDir.X * (sideDist * 0.35),
				root.Position.Y + 2.0,
				root.Position.Z + fDir.Z * 2.5 + rDir.Z * (sideDist * 0.35)
			)
		end
		local groundHit = workspace:Raycast(candXZ + Vector3.new(0, 2.5, 0), Vector3.new(0, -12.0, 0), rp)
		if groundHit then
			spawnY = groundHit.Position.Y + 2.9
		end
		local spawnPos = Vector3.new(candXZ.X, spawnY, candXZ.Z)

		local model, hum, hrp = buildPlayerMinionModel(player, spec, spawnPos, fDir)
		model.Parent = folder
		pcall(function()
			hrp:SetNetworkOwner(nil)
		end)

		table.insert(activeMinions, {
			owner = player,
			model = model,
			hum = hum,
			root = hrp,
			spec = spec,
			spawnedAt = now,
			expiresAt = now + PlayerMinionService.LifetimeSec,
			state = "Chase",
			stateStartedAt = now,
			stateDuration = 0,
			nextPounceAt = now + 0.25 + (idx - 1) * 0.22,
			pounceDir = fDir,
			pounceHitDone = false,
			lastHealth = spec.maxHp,
			deadAt = 0,
		})
		spawnedCount += 1
	end

	-- Crisp earth-slam eruption feedback at player's slam point!
	local slamPos = Vector3.new(root.Position.X + fDir.X * 4.5, floorY, root.Position.Z + fDir.Z * 4.5)
	combatFeedback:FireAllClients("GolemSlam", character, slamPos, 72)
	return true, spec.name, spawnedCount
end

function PlayerMinionService.SummonForPlayer(player: Player, character: Model, root: BasePart): (boolean, string?)
	local ok, name = PlayerMinionService.SummonPairForPlayer(player, character, root)
	return ok, name
end

local function findNearestEnemyTarget(originPos: Vector3, ownerPos: Vector3): (Model?, BasePart?)
	local folder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if not folder then
		return nil, nil
	end
	local bestModel: Model? = nil
	local bestRoot: BasePart? = nil
	local bestDist = 56.0

	for _, ch in folder:GetChildren() do
		if not ch:IsA("Model") then
			continue
		end
		local st = ch:GetAttribute("EnemyState")
		if st == "Dead" or st == "Burrowed" or st == "Cutscene" or st == "Escaping" then
			continue
		end
		local hum = ch:FindFirstChildOfClass("Humanoid")
		local hrp = ch:FindFirstChild("HumanoidRootPart")
		if not (hum and hum.Health > 0 and hrp and hrp:IsA("BasePart")) then
			continue
		end
		local dOwner = (hrp.Position - ownerPos).Magnitude
		if dOwner > 68.0 then
			continue
		end
		local d = (hrp.Position - originPos).Magnitude
		if d < bestDist then
			bestDist = d
			bestModel = ch
			bestRoot = hrp
		end
	end
	return bestModel, bestRoot
end

local started = false

function PlayerMinionService.Start()
	if started then
		return
	end
	started = true

	Players.PlayerRemoving:Connect(clearOwnerMinions)

	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		local stepDt = math.min(dt, 0.05)

		-- Expire Frost chill slows cleanly & restore exact original WalkSpeed!
		for enemyModel, fx in frostedEnemies do
			if not enemyModel.Parent or not fx.hum.Parent or fx.hum.Health <= 0 or now >= fx.untilAt then
				if fx.hum.Parent and fx.hum.Health > 0 then
					fx.hum.WalkSpeed = fx.origWalkSpeed
				end
				if fx.highlight and fx.highlight.Parent then
					fx.highlight:Destroy()
				end
				frostedEnemies[enemyModel] = nil
			end
		end

		local i = 1
		while i <= #activeMinions do
			local m = activeMinions[i]
			local ownerChar = m.owner.Character
			local ownerHum = if ownerChar then ownerChar:FindFirstChildOfClass("Humanoid") else nil
			local ownerRoot = if ownerChar then ownerChar:FindFirstChild("HumanoidRootPart") else nil

			if not (m.owner.Parent and ownerChar and ownerHum and ownerHum.Health > 0 and ownerRoot and ownerRoot:IsA("BasePart")) then
				if m.model.Parent then
					if m.owner.Parent then
						m.model:SetAttribute("EnemyState", "Dead")
						m.hum.Health = 0
						RagdollService.ApplyRagdoll(m.model, {
							ragdollDuration = 0.25,
							destroyModel = true,
						})
					else
						m.model:Destroy()
					end
				end
				table.remove(activeMinions, i)
				continue
			end

			if not (m.model.Parent and m.root.Parent and m.hum.Parent) then
				table.remove(activeMinions, i)
				continue
			end

			if m.hum.Health <= 0 or now >= m.expiresAt then
				if m.state ~= "Dead" then
					m.state = "Dead"
					m.deadAt = now
					m.model:SetAttribute("EnemyState", "Dead")
					m.hum:MoveTo(m.root.Position)
					local wasKilled = (m.hum.Health <= 0)
					if not wasKilled then
						m.hum.Health = 0
					end
					RagdollService.ApplyRagdoll(m.model, {
						ragdollDuration = if wasKilled then RagdollService.DefaultRagdollDuration else 0.15,
						destroyModel = true,
					})
				end
				table.remove(activeMinions, i)
				continue
			end

			-- Play crisp hit-flinch reaction if minion took damage while idle/chasing
			if m.hum.Health < m.lastHealth - 0.5 then
				m.lastHealth = m.hum.Health
				if m.state == "Chase" then
					setMinionAnim(m, "Filth_HitFlinch", 1.15, false)
				end
			else
				m.lastHealth = m.hum.Health
			end

			local targetModel, targetRoot = findNearestEnemyTarget(m.root.Position, ownerRoot.Position)

			-- 1. Pounce Windup (brief feral crouch telegraph before diving bite!)
			if m.state == "PounceWindup" then
				local elapsed = now - m.stateStartedAt
				m.hum:MoveTo(m.root.Position)
				if elapsed < POUNCE_WINDUP_DUR * 0.62 and targetRoot then
					local flat = Vector3.new(targetRoot.Position.X - m.root.Position.X, 0, targetRoot.Position.Z - m.root.Position.Z)
					if flat.Magnitude > 1e-4 then
						m.pounceDir = flat.Unit
					end
				end
				faceFlat(m.root, m.pounceDir)
				m.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, m.root.AssemblyLinearVelocity.Y), 0)

				if elapsed >= POUNCE_WINDUP_DUR then
					m.state = "PounceLeap"
					m.stateStartedAt = now
					m.stateDuration = POUNCE_LEAP_DUR
					m.pounceHitDone = false
					m.model:SetAttribute("EnemyState", "Attack")
					setMinionAnim(m, "Filth_PounceLeap", 1.12, false)
				end
				i += 1
				continue
			end

			-- 2. Pounce Leap (fast diving lunge forward biting enemy on contact!)
			if m.state == "PounceLeap" then
				local elapsed = now - m.stateStartedAt
				local u = math.clamp(elapsed / POUNCE_LEAP_DUR, 0, 1)
				local easeSpd = m.spec.pounceSpeed * (1.10 - 0.35 * u)
				local stepDist = easeSpd * stepDt
				faceFlat(m.root, m.pounceDir)

				local rp = buildEnvRaycastParams(m.model)
				local wallHit = workspace:Raycast(m.root.Position + Vector3.new(0, 0.4, 0), m.pounceDir * (stepDist + 2.0), rp)
				local nextFlat = m.root.Position + m.pounceDir * stepDist
				local floorAhead = workspace:Raycast(nextFlat + Vector3.new(0, 3.5, 0), Vector3.new(0, -10.5, 0), rp)
				local cliffDrop = if floorAhead then math.abs(floorAhead.Position.Y - (m.root.Position.Y - 2.6)) > 5.5 else true

				if not wallHit and not cliffDrop then
					local groundY = if floorAhead then (floorAhead.Position.Y + 2.85) else m.root.Position.Y
					local nextPos = Vector3.new(nextFlat.X, groundY, nextFlat.Z)
					m.root.CFrame = CFrame.lookAt(nextPos, nextPos + m.pounceDir)
				end
				m.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, m.root.AssemblyLinearVelocity.Y), 0)
				m.root.AssemblyAngularVelocity = Vector3.zero

				-- Active bite hitbox throughout the pounce lunge!
				if not m.pounceHitDone then
					local biteCenter = m.root.Position + m.pounceDir * 1.4
					local folder = workspace:FindFirstChild(EnemyConfig.FolderName)
					if folder then
						for _, ch in folder:GetChildren() do
							if not ch:IsA("Model") then
								continue
							end
							local st = ch:GetAttribute("EnemyState")
							if st == "Dead" or st == "Burrowed" or st == "Cutscene" or st == "Escaping" then
								continue
							end
							local eHum = ch:FindFirstChildOfClass("Humanoid")
							local eHrp = ch:FindFirstChild("HumanoidRootPart")
							if eHum and eHum.Health > 0 and eHrp and eHrp:IsA("BasePart") then
								local off = eHrp.Position - biteCenter
								local flatD = Vector3.new(off.X, 0, off.Z).Magnitude
								if math.abs(off.Y) <= 5.5 and flatD <= POUNCE_BITE_RADIUS then
									m.pounceHitDone = true
									local outcome = DamageService.ApplyDamage(
										ch,
										m.spec.biteDamage,
										ownerChar, -- credits owner player for kills, Boss participation, & quests!
										m.pounceDir,
										14,
										false,
										nil,
										false
									)
									if outcome == "Hit" then
										combatFeedback:FireAllClients("FilthBite", ch, eHrp.Position, 1)
										if m.spec.appliesFrostSlow then
											applyFrostChill(ch, now)
										end
									end
									-- Crisp post-bite settle instead of sliding past target!
									m.state = "PounceRecover"
									m.stateStartedAt = now
									m.stateDuration = POUNCE_HIT_SETTLE_DUR
									m.nextPounceAt = now + m.spec.pounceCooldown
									m.model:SetAttribute("EnemyState", "Recover")
									setMinionAnim(m, "Filth_Idle", 1.0, true)
									break
								end
							end
						end
					end
				end

				if m.state == "PounceLeap" and elapsed >= POUNCE_LEAP_DUR then
					-- Missed pounce -> grounded recovery pause (ULTRAKILL Filth miss punish!)
					m.state = "PounceRecover"
					m.stateStartedAt = now
					m.stateDuration = POUNCE_MISS_RECOVER_DUR
					m.nextPounceAt = now + m.spec.pounceCooldown + 0.25
					m.model:SetAttribute("EnemyState", "Recover")
					setMinionAnim(m, "Filth_PounceRecover", 1.0, false)
				end
				i += 1
				continue
			end

			-- 3. Pounce Recover (grounded pause after missed leap or brief settle after bite)
			if m.state == "PounceRecover" then
				m.hum:MoveTo(m.root.Position)
				m.root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, m.root.AssemblyLinearVelocity.Y), 0)
				if (now - m.stateStartedAt) >= m.stateDuration then
					m.state = "Chase"
					m.model:SetAttribute("EnemyState", "Chase")
					setMinionAnim(m, "Filth_Idle", 1.0, true)
				end
				i += 1
				continue
			end

			-- 4. Chase nearest enemy & Pounce Bite, or follow hunched beside owner!
			if targetModel and targetRoot then
				local flat = Vector3.new(targetRoot.Position.X - m.root.Position.X, 0, targetRoot.Position.Z - m.root.Position.Z)
				local dist = flat.Magnitude
				local dir = if dist > 1e-4 then flat.Unit else m.root.CFrame.LookVector
				faceFlat(m.root, dir)
				if dist <= POUNCE_TRIGGER_RANGE and now >= m.nextPounceAt then
					m.state = "PounceWindup"
					m.stateStartedAt = now
					m.stateDuration = POUNCE_WINDUP_DUR
					m.pounceDir = dir
					m.pounceHitDone = false
					m.hum:MoveTo(m.root.Position)
					m.model:SetAttribute("EnemyState", "Attack")
					setMinionAnim(m, "Filth_PounceWindup", 1.08, false)
				else
					m.hum:MoveTo(targetRoot.Position)
					if m.model:GetAttribute("EnemyAnim") ~= "Filth_Run" then
						setMinionAnim(m, "Filth_Run", if m.spec.name == "Turf" then 1.30 else 1.12, true)
					end
				end
			else
				local toOwner = Vector3.new(ownerRoot.Position.X - m.root.Position.X, 0, ownerRoot.Position.Z - m.root.Position.Z)
				local dOwner = toOwner.Magnitude
				if dOwner > 36 then
					m.root.CFrame = CFrame.new(ownerRoot.Position + Vector3.new(3, 1, 3))
				elseif dOwner > 7.5 then
					faceFlat(m.root, toOwner)
					m.hum:MoveTo(ownerRoot.Position)
					if m.model:GetAttribute("EnemyAnim") ~= "Filth_Run" then
						setMinionAnim(m, "Filth_Run", 1.0, true)
					end
				else
					m.hum:MoveTo(m.root.Position)
					if m.model:GetAttribute("EnemyAnim") ~= "Filth_Idle" then
						setMinionAnim(m, "Filth_Idle", 1.0, true)
					end
				end
			end
			i += 1
		end
	end)
end

return PlayerMinionService
