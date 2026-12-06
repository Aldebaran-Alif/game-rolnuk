--!strict
-- Server Thief NPC Spawner & 10 Hz State Machine AI (Pilgrammed-style R6 bandit).
-- Follows Enemy Animation State Protocol (writes Anim/Speed/Loop then AnimT last)
-- and data-driven cone hitboxes queried at exact strike times.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local Net = require(Shared:WaitForChild("Net"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

-- Standard R6 joint rest rotations (identical to Roblox Block Rig R6)
local R6_ROOT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R6_R = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R6_L = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

local ThiefService = {}

type EnemyState = "Idle" | "Alert" | "Chase" | "Attack" | "Recover" | "Staggered" | "Return" | "Dead"

type ThiefAgent = {
	def: EnemyConfig.EnemyDef,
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
	staggerUntil: number,
	nextMoveCmdAt: number,
	thinkPhase: number,
}

local agents: { ThiefAgent } = {}
local targetTokens: { [Player]: number } = {}
local rng = Random.new()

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

-- Build a clean, stylized blocky R6 Pilgrammed Thief rig with hood, bandana, and dagger
local function buildThiefModel(def: EnemyConfig.EnemyDef, spawnPos: Vector3, yawDeg: number): (Model, Humanoid, BasePart)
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

	-- Stylized Pilgrammed Wooden Sword on animated Handle Motor6D + real blade Trail (matches player Wooden Sword)
	local oakDark = Color3.fromRGB(112, 74, 40)
	local oakMid = Color3.fromRGB(146, 100, 56)
	local oakLight = Color3.fromRGB(184, 138, 86)
	local gripCol = Color3.fromRGB(76, 50, 32)

	local handle = makePart("Handle", Vector3.new(0.22, 0.22, 0.86), gripCol, Enum.Material.Leather, false)
	handle.Massless = true
	handle.CanQuery = false
	handle.CanTouch = false
	handle.CFrame = rightArm.CFrame * CFrame.new(0, -1, 0)
	handle.Parent = model
	createMotor("Handle", rightArm, handle, CFrame.new(0, -1, 0), CFrame.identity)

	local pommel = makePart("SwordPommel", Vector3.new(0.28, 0.28, 0.22), oakDark, Enum.Material.Wood, false)
	pommel.Massless = true
	pommel.CanQuery = false
	pommel.CanTouch = false
	pommel.Parent = model
	weldParts(handle, pommel, CFrame.new(0, 0, 0.46))

	local guard = makePart("SwordGuard", Vector3.new(0.96, 0.28, 0.24), oakMid, Enum.Material.Wood, false)
	guard.Massless = true
	guard.CanQuery = false
	guard.CanTouch = false
	guard.Parent = model
	weldParts(handle, guard, CFrame.new(0, 0, -0.52))

	local blade = makePart("SwordBlade", Vector3.new(0.16, 0.42, 2.70), oakLight, Enum.Material.WoodPlanks, false)
	blade.Massless = true
	blade.CanQuery = false
	blade.CanTouch = false
	blade.Parent = model
	weldParts(handle, blade, CFrame.new(0, 0, -1.96))

	local ridge = makePart("SwordRidge", Vector3.new(0.20, 0.14, 2.50), oakMid, Enum.Material.Wood, false)
	ridge.Massless = true
	ridge.CanQuery = false
	ridge.CanTouch = false
	ridge.Parent = model
	weldParts(blade, ridge, CFrame.new(0, 0, 0.04))

	local tip = makePart("SwordTip", Vector3.new(0.14, 0.28, 0.42), oakLight, Enum.Material.WoodPlanks, false)
	tip.Massless = true
	tip.CanQuery = false
	tip.CanTouch = false
	tip.Parent = model
	weldParts(blade, tip, CFrame.new(0, 0, -1.52))

	local baseAtt = Instance.new("Attachment")
	baseAtt.Name = "BladeBase"
	baseAtt.Position = Vector3.new(0, 0, 1.24)
	baseAtt.Parent = blade

	local tipAtt = Instance.new("Attachment")
	tipAtt.Name = "BladeTip"
	tipAtt.Position = Vector3.new(0, 0, -1.72)
	tipAtt.Parent = blade

	local trail = Instance.new("Trail")
	trail.Name = "SwordTrail"
	trail.Attachment0 = baseAtt
	trail.Attachment1 = tipAtt
	trail.Enabled = false
	trail.FaceCamera = false
	trail.Lifetime = 0.18
	trail.MinLength = 0.04
	trail.MaxLength = 0
	trail.LightEmission = 0.35
	trail.LightInfluence = 0.25
	trail.Color = ColorSequence.new(Color3.fromRGB(246, 250, 255), Color3.fromRGB(218, 228, 240))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.55, 0.42),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(0.75, 0.85),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	trail.Parent = blade

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.MaxHealth = def.maxHealth
	hum.Health = def.maxHealth
	hum.WalkSpeed = def.walkSpeed
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	model.PrimaryPart = hrp
	model:SetAttribute("EnemyId", def.id)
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
		if hum and hum.Health > 0 and hrp and hrp:IsA("BasePart") then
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

	setEnemyState(agent, "Attack")
	agent.model:SetAttribute("EnemyTelegraph", atk.id)
	agent.model:SetAttribute("EnemyTelegraphT", workspace:GetServerTimeNow())
	setEnemyAnim(agent.model, "Thief_" .. atk.id, 1, false)
	return true
end

local function spawnThief(def: EnemyConfig.EnemyDef, homePos: Vector3, homeYaw: number)
	local model, hum, root = buildThiefModel(def, homePos, homeYaw)

	local byId: { [string]: EnemyConfig.AttackDef } = {}
	for _, atk in def.attacks do
		byId[atk.id] = atk
	end

	local agent: ThiefAgent = {
		def = def,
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
		staggerUntil = 0,
		nextMoveCmdAt = 0,
		thinkPhase = rng:NextNumber(0, 0.1),
	}

	hum.Died:Connect(function()
		releaseToken(agent)
		agent.target = nil
		agent.activeAttack = nil
		table.clear(agent.attackQueue)
		setEnemyState(agent, "Dead")
		model:SetAttribute("EnemyTelegraph", "")
		local idx = table.find(agents, agent)
		if idx then
			table.remove(agents, idx)
		end
		task.delay(def.respawnDelay, function()
			if model.Parent then
				model:Destroy()
			end
			spawnThief(def, homePos, homeYaw)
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
		end
		return
	end

	-- Chase state
	if agent.state == "Chase" then
		local distFromHome = (root.Position - agent.homePos).Magnitude
		if not targetRoot or distFromHome > agent.def.leashRange then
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

function ThiefService.Start()
	if started then
		return
	end
	started = true

	DamageService.RegisterStaggerHandler(ThiefService.ApplyStagger)

	Players.PlayerRemoving:Connect(function(p: Player)
		targetTokens[p] = nil
		for _, agent in agents do
			if agent.target == p then
				agent.hasToken = false
				agent.target = nil
			end
		end
	end)

	for _, sp in EnemyConfig.Spawns do
		local def = (EnemyConfig.Defs :: any)[sp.enemyId] :: EnemyConfig.EnemyDef?
		if def then
			spawnThief(def, sp.position, sp.yawDeg)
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
