--!strict
-- Server-Authoritative Player Minion Summon Service (Iron Arm Relic Ability):
--   - Raycasts straight down beneath player's feet (Terrain AND BasePart) to read floor Material & Color
--   - Summons plain faceless R6 bare-fist minions shaped by the ground material:
--       * Rock/Slate/Cobblestone/etc.  -> "Ston"  (higher HP & DEF tank brawler)
--       * Grass/LeafyGrass/Ground/Mud  -> "Turf"  (faster movement & rapid punches)
--       * Snow/Ice/Glacier             -> "Frost" (chilling punches slow hit enemies)
--       * Sand/Wood/Metal/Other        -> matches exact floor material & color naturally!
--   - Max 2 active minions per player, 25s lifetime, automatically chases & punches nearest enemies.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local Net = require(Shared:WaitForChild("Net"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

local PlayerMinionService = {}

PlayerMinionService.ManaCost = 22
PlayerMinionService.Cooldown = 5.5
PlayerMinionService.MaxPerPlayer = 2
PlayerMinionService.LifetimeSec = 25.0
PlayerMinionService.FolderName = "PlayerMinions"

type MinionVariantSpec = {
	name: string,
	maxHp: number,
	defense: number,
	walkSpeed: number,
	punchDamage: number,
	punchInterval: number,
	torsoMat: Enum.Material,
	limbMat: Enum.Material,
	torsoColor: Color3,
	limbColor: Color3,
	particleColor: Color3,
	appliesFrostSlow: boolean,
}

type ActiveMinion = {
	owner: Player,
	model: Model,
	hum: Humanoid,
	root: BasePart,
	spec: MinionVariantSpec,
	spawnedAt: number,
	expiresAt: number,
	state: "Chase" | "Attack" | "Dead",
	nextPunchAt: number,
	atkStartedAt: number,
	atkHitDone: boolean,
	atkDir: Vector3,
	punchToggle: boolean,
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

local function sampleFloorMaterial(character: Model, root: BasePart): (Enum.Material, Color3, number)
	local exclude: { Instance } = { character }
	local enemies = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemies then
		table.insert(exclude, enemies)
	end
	local minions = workspace:FindFirstChild(PlayerMinionService.FolderName)
	if minions then
		table.insert(exclude, minions)
	end
	for _, p in Players:GetPlayers() do
		if p.Character and p.Character ~= character then
			table.insert(exclude, p.Character)
		end
	end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = exclude
	rp.IgnoreWater = true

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
			maxHp = 140,
			defense = 5,
			walkSpeed = 14.0,
			punchDamage = 13,
			punchInterval = 0.92,
			torsoMat = Enum.Material.Rock,
			limbMat = Enum.Material.Slate,
			torsoColor = Color3.fromRGB(108, 104, 100),
			limbColor = Color3.fromRGB(90, 86, 82),
			particleColor = Color3.fromRGB(162, 154, 144),
			appliesFrostSlow = false,
		}
	elseif GRASS_MATS[mat] then
		-- Rumput / Tanah -> Turf (gerak & pukulan lebih cepat / lincah!)
		return {
			name = "Turf",
			maxHp = 85,
			defense = 1,
			walkSpeed = 20.5,
			punchDamage = 11,
			punchInterval = 0.58,
			torsoMat = Enum.Material.Grass,
			limbMat = Enum.Material.Ground,
			torsoColor = Color3.fromRGB(86, 138, 66),
			limbColor = Color3.fromRGB(104, 78, 54),
			particleColor = Color3.fromRGB(132, 206, 94),
			appliesFrostSlow = false,
		}
	elseif FROST_MATS[mat] then
		-- Salju / Es -> Frost (pukulan sedikit memperlambat musuh!)
		return {
			name = "Frost",
			maxHp = 95,
			defense = 2,
			walkSpeed = 16.0,
			punchDamage = 12,
			punchInterval = 0.78,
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
			walkSpeed = 17.5,
			punchDamage = 12,
			punchInterval = 0.74,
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
			walkSpeed = 16.5,
			punchDamage = 12,
			punchInterval = 0.78,
			torsoMat = mat,
			limbMat = Enum.Material.Wood,
			torsoColor = floorCol,
			limbColor = darken(floorCol, 0.82),
			particleColor = floorCol,
			appliesFrostSlow = false,
		}
	else
		-- Pasir / Kayu / Metal / Lainnya -> otomatis mengikuti warna & material lantai secara alami!
		local displayName = if mat == Enum.Material.Metal or mat == Enum.Material.DiamondPlate or mat == Enum.Material.CorrodedMetal
			then "Alloy"
			else "Golem"
		return {
			name = displayName,
			maxHp = 100,
			defense = 2,
			walkSpeed = 16.5,
			punchDamage = 12,
			punchInterval = 0.78,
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

local function buildPlayerMinionModel(owner: Player, spec: MinionVariantSpec, spawnPos: Vector3, faceDir: Vector3): (Model, Humanoid, BasePart)
	local s = 0.90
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

	-- Faceless plain R6 Head (ZERO face decal, ZERO hair, ZERO accessories!)
	local head = makePart("Head", Vector3.new(2, 1, 1) * s, spec.torsoColor, spec.torsoMat, false)
	head.CFrame = spawnCF * CFrame.new(0, 1.5 * s, 0)
	head.Parent = model
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = head

	local leftArm = makePart("Left Arm", Vector3.new(1, 2, 1) * s, spec.limbColor, spec.limbMat, false)
	leftArm.CFrame = spawnCF * CFrame.new(-1.5 * s, 0, 0)
	leftArm.Parent = model

	local rightArm = makePart("Right Arm", Vector3.new(1, 2, 1) * s, spec.limbColor, spec.limbMat, false)
	rightArm.CFrame = spawnCF * CFrame.new(1.5 * s, 0, 0)
	rightArm.Parent = model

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
	makeMotor("Left Shoulder", torso, leftArm, CFrame.new(-1 * s, 0.5 * s, 0) * R6_L, CFrame.new(0.5 * s, 0.5 * s, 0) * R6_L)
	makeMotor("Right Shoulder", torso, rightArm, CFrame.new(1 * s, 0.5 * s, 0) * R6_R, CFrame.new(-0.5 * s, 0.5 * s, 0) * R6_R)
	makeMotor("Left Hip", torso, leftLeg, CFrame.new(-1 * s, -1 * s, 0) * R6_L, CFrame.new(-0.5 * s, 1 * s, 0) * R6_L)
	makeMotor("Right Hip", torso, rightLeg, CFrame.new(1 * s, -1 * s, 0) * R6_R, CFrame.new(0.5 * s, 1 * s, 0) * R6_R)

	-- Subtle elemental aura wisps matching the floor material (gentle, clean, non-cluttering!)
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
	hum.MaxHealth = spec.maxHp
	hum.Health = spec.maxHp
	hum.WalkSpeed = spec.walkSpeed
	hum.JumpPower = 0
	hum.AutoRotate = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	model.PrimaryPart = hrp
	model:SetAttribute("IsPlayerMinion", true)
	model:SetAttribute("MinionOwnerUserId", owner.UserId)
	model:SetAttribute("MinionVariant", spec.name)
	model:SetAttribute("EnemyArchetype", "Ston") -- reuses clean bare-handed R6 locomotion & fist punch clips in EnemyClient!
	model:SetAttribute("EnemyDisplayName", spec.name)
	model:SetAttribute("EnemyDefense", spec.defense)
	model:SetAttribute("EnemyState", "Chase")
	model:SetAttribute("EnemyAnim", "Ston_Idle")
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

function PlayerMinionService.SummonForPlayer(player: Player, character: Model, root: BasePart): (boolean, string?)
	local mat, floorCol, floorY = sampleFloorMaterial(character, root)
	local spec = resolveMinionVariant(mat, floorCol)

	-- Enforce max 2 active minions per player (cleanly replace oldest if at cap!)
	local owned: { ActiveMinion } = {}
	for _, m in activeMinions do
		if m.owner == player and m.state ~= "Dead" and m.model.Parent then
			table.insert(owned, m)
		end
	end
	while #owned >= PlayerMinionService.MaxPerPlayer do
		local oldest = table.remove(owned, 1)
		if oldest then
			oldest.state = "Dead"
			if oldest.model.Parent then
				oldest.model:Destroy()
			end
		end
	end

	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local fDir = if look.Magnitude > 1e-4 then look.Unit else Vector3.new(0, 0, 1)
	local sideOff = if (#owned % 2 == 0) then root.CFrame.RightVector * 3.0 else -root.CFrame.RightVector * 3.0
	local spawnPos = Vector3.new(root.Position.X + fDir.X * 5.2 + sideOff.X, floorY + 3.0, root.Position.Z + fDir.Z * 5.2 + sideOff.Z)

	local model, hum, hrp = buildPlayerMinionModel(player, spec, spawnPos, fDir)
	model.Parent = getOrCreateMinionsFolder()
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	local now = os.clock()
	table.insert(activeMinions, {
		owner = player,
		model = model,
		hum = hum,
		root = hrp,
		spec = spec,
		spawnedAt = now,
		expiresAt = now + PlayerMinionService.LifetimeSec,
		state = "Chase",
		nextPunchAt = 0,
		atkStartedAt = 0,
		atkHitDone = false,
		atkDir = fDir,
		punchToggle = false,
		deadAt = 0,
	})

	-- Play crisp earth-slam eruption feedback at summon point!
	combatFeedback:FireAllClients("GolemSlam", character, Vector3.new(spawnPos.X, floorY, spawnPos.Z), 65)
	return true, spec.name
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

local function findNearestEnemyTarget(originPos: Vector3, ownerPos: Vector3): (Model?, BasePart?)
	local folder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if not folder then
		return nil, nil
	end
	local bestModel: Model? = nil
	local bestRoot: BasePart? = nil
	local bestDist = 54.0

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
		if dOwner > 64.0 then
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

	RunService.Heartbeat:Connect(function()
		local now = os.clock()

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
					m.model:Destroy()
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
				elseif now - m.deadAt >= 0.35 then
					m.model:Destroy()
					table.remove(activeMinions, i)
					continue
				end
				i += 1
				continue
			end

			local targetModel, targetRoot = findNearestEnemyTarget(m.root.Position, ownerRoot.Position)

			if m.state == "Attack" then
				local elapsed = now - m.atkStartedAt
				local hitDelay = math.min(0.32, m.spec.punchInterval * 0.42)
				local totalDur = math.min(0.68, m.spec.punchInterval * 0.85)
				faceFlat(m.root, m.atkDir)

				if not m.atkHitDone and elapsed >= hitDelay then
					m.atkHitDone = true
					if targetModel and targetRoot and targetModel.Parent then
						local dist = (targetRoot.Position - m.root.Position).Magnitude
						if dist <= 7.8 then
							local outcome = DamageService.ApplyDamage(
								targetModel,
								m.spec.punchDamage,
								ownerChar, -- credits owner player for kills, Boss participation, & quests!
								m.atkDir,
								12,
								false,
								nil,
								false
							)
							if outcome == "Hit" and m.spec.appliesFrostSlow then
								applyFrostChill(targetModel, now)
							end
						end
					end
				end

				if elapsed >= totalDur then
					m.state = "Chase"
					m.nextPunchAt = now + math.max(0.18, m.spec.punchInterval - totalDur)
					m.model:SetAttribute("EnemyState", "Chase")
					setMinionAnim(m, "Ston_Idle", 1.0, true)
				end
				i += 1
				continue
			end

			-- Chase nearest enemy & punch with bare fists, or follow cleanly beside owner!
			if targetModel and targetRoot then
				local flat = Vector3.new(targetRoot.Position.X - m.root.Position.X, 0, targetRoot.Position.Z - m.root.Position.Z)
				local dist = flat.Magnitude
				local dir = if dist > 1e-4 then flat.Unit else m.root.CFrame.LookVector
				faceFlat(m.root, dir)
				if dist <= 6.2 and now >= m.nextPunchAt then
					m.state = "Attack"
					m.atkStartedAt = now
					m.atkHitDone = false
					m.atkDir = dir
					m.punchToggle = not m.punchToggle
					m.hum:MoveTo(m.root.Position)
					m.model:SetAttribute("EnemyState", "Attack")
					local spd = if m.spec.name == "Turf" then 1.45 else 1.15
					setMinionAnim(m, if m.punchToggle then "Ston_Punch1" else "Ston_Punch2", spd, false)
				else
					m.hum:MoveTo(targetRoot.Position)
					if m.model:GetAttribute("EnemyAnim") ~= "Ston_Run" then
						setMinionAnim(m, "Ston_Run", if m.spec.name == "Turf" then 1.25 else 1.05, true)
					end
				end
			else
				-- Follow casually around owner when out of combat
				local toOwner = Vector3.new(ownerRoot.Position.X - m.root.Position.X, 0, ownerRoot.Position.Z - m.root.Position.Z)
				local dOwner = toOwner.Magnitude
				if dOwner > 36 then
					m.root.CFrame = CFrame.new(ownerRoot.Position + Vector3.new(3, 1, 3))
				elseif dOwner > 7.5 then
					faceFlat(m.root, toOwner)
					m.hum:MoveTo(ownerRoot.Position)
					if m.model:GetAttribute("EnemyAnim") ~= "Ston_Run" then
						setMinionAnim(m, "Ston_Run", 1.0, true)
					end
				else
					m.hum:MoveTo(m.root.Position)
					if m.model:GetAttribute("EnemyAnim") ~= "Ston_Idle" then
						setMinionAnim(m, "Ston_Idle", 1.0, true)
					end
				end
			end
			i += 1
		end
	end)
end

return PlayerMinionService
