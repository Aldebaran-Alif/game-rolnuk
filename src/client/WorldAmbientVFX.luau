--!strict
-- Client-Only World Ambient Animation & Gathering VFX Controller (pilgrammed-animation-vfx-sfx):
--   - Animates every Blacksmith NPC tagged "AnimatedBlacksmith" rhythmically hammering his anvil
--     with glowing Pilgrammed chunky anvil spark cubes on every strike!
--   - Renders chunky wood-chip & falling-leaf VFX + compact floating Tree HP bars on TreeHit / TreeFell!
--   - Binds [G] quick-eat Apple hotkey anywhere in the world (+20 HP)!

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

local LocalPlayer = Players.LocalPlayer
local SERIF_FONT = InkTheme.FONT_BOLD

type BlacksmithRig = {
	model: Model,
	root: BasePart,
	rootJoint: Motor6D?,
	rightShoulder: Motor6D?,
	leftShoulder: Motor6D?,
	anvilPos: Vector3,
	lastCycleIndex: number,
}

type ActiveParticle = {
	part: Part,
	vel: Vector3,
	grav: number,
	born: number,
	life: number,
	spin: Vector3,
}

local WorldAmbientVFX = {}

local smiths: { [Model]: BlacksmithRig } = {}
local smokeEmitters: { [BasePart]: ParticleEmitter } = {}
local snowEmitters: { [BasePart]: ParticleEmitter } = {}
local warmFlames: { [PointLight]: { baseBrightness: number, phase: number } } = {}
local particles: { ActiveParticle } = {}
local treeBars: { [Model]: { gui: BillboardGui, fill: Frame, lbl: TextLabel, hideAt: number } } = {}
local rng = Random.new()

type BlizzardFlake = {
	part: Part,
	offset: Vector3,
	speedY: number,
	driftX: number,
	driftZ: number,
	phase: number,
	rotSpeed: Vector3,
	rot: Vector3,
	baseSize: number,
}
local blizzardFolder: Folder? = nil
local blizzardFlakes: { BlizzardFlake } = {}
local blizzardMistPart: Part? = nil
local blizzardMistEmitter: ParticleEmitter? = nil
local blizzardBlend = 0.0
local indoorCheckAcc = 0.0
local isUnderRoof = false
local IS_TOUCH_DEVICE = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local BLIZZARD_FLAKE_COUNT = if IS_TOUCH_DEVICE then 54 else 145
local BLIZZARD_HALF_X = 20
local BLIZZARD_HALF_Y = 12
local BLIZZARD_HALF_Z = 20

local MAX_PARTICLES = 60
local SMITH_CYCLE = 1.15 -- seconds per anvil hammer strike

local function spawnChunkyBurst(origin: Vector3, count: number, cols: { Color3 }, sizeRange: { number }, speed: number, grav: number, life: number, neon: boolean)
	if GuiService.ReducedMotionEnabled or LocalPlayer:GetAttribute("SettingReducedMotion") == true then
		return
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - origin).Magnitude > 165 then
		return
	end
	local now = os.clock()
	for _ = 1, count do
		if #particles >= MAX_PARTICLES then
			break
		end
		local sz = rng:NextNumber(sizeRange[1], sizeRange[2])
		local p = Instance.new("Part")
		p.Name = "WorldVfxChunk"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(sz, sz, sz)
		p.Color = cols[rng:NextInteger(1, #cols)]
		p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.CFrame = CFrame.new(origin) * CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		p.Parent = workspace

		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.35, 1.25), rng:NextNumber(-1, 1))
		local vel = (if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(0, 1, 0)) * rng:NextNumber(speed * 0.55, speed * 1.15)
		table.insert(particles, {
			part = p,
			vel = vel,
			grav = grav,
			born = now,
			life = rng:NextNumber(life * 0.75, life * 1.15),
			spin = Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-8, 8)),
		})
	end
end

local function spawnTreeDmgNumber(pos: Vector3, amount: number)
	if LocalPlayer:GetAttribute("SettingDamageNumbers") == false then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "TreeDmgAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = pos + Vector3.new(rng:NextNumber(-0.8, 0.8), 0.6, rng:NextNumber(-0.8, 0.8))
	anchor.Parent = workspace

	local bb = Instance.new("BillboardGui")
	bb.Adornee = anchor
	bb.Size = UDim2.fromOffset(72, 28)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 90
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = SERIF_FONT
	lbl.TextSize = 18
	lbl.TextColor3 = Color3.fromRGB(246, 212, 138)
	lbl.Text = "-" .. tostring(amount)
	lbl.Parent = bb
	local st = Instance.new("UIStroke")
	st.Color = Color3.new(0, 0, 0)
	st.Thickness = 2
	st.Parent = lbl

	TweenService:Create(anchor, TweenInfo.new(0.62, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = anchor.Position + Vector3.new(0, 2.6, 0),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(0.62, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
	}):Play()
	Debris:AddItem(anchor, 0.68)
end

local function showOrUpdateTreeBar(treeModel: Model)
	local stump = treeModel.PrimaryPart or treeModel:FindFirstChild("StumpTrunk")
	if not (stump and stump:IsA("BasePart")) then
		return
	end
	local hp = (treeModel:GetAttribute("TreeHp") :: number?) or 0
	local maxHp = math.max(1, (treeModel:GetAttribute("TreeMaxHp") :: number?) or 50)
	local label = tostring(treeModel:GetAttribute("TreeLabel") or "Tree")

	local entry = treeBars[treeModel]
	if not entry or not entry.gui.Parent then
		local bb = Instance.new("BillboardGui")
		bb.Name = "TreeHpBar"
		bb.Adornee = stump
		bb.Size = UDim2.fromOffset(144, 34)
		bb.StudsOffset = Vector3.new(0, 5.4, 0)
		bb.MaxDistance = 75
		bb.AlwaysOnTop = false
		bb.Parent = stump

		local bg = Instance.new("Frame")
		bg.Position = UDim2.fromOffset(4, 18)
		bg.Size = UDim2.new(1, -8, 0, 10)
		bg.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
		bg.BorderSizePixel = 0
		bg.Parent = bb
		local rim = Instance.new("UIStroke")
		rim.Color = Color3.fromRGB(232, 232, 238)
		rim.Thickness = 1.4
		rim.Parent = bg

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.fromRGB(108, 198, 84)
		fill.BorderSizePixel = 0
		fill.Parent = bg

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 0, 16)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = SERIF_FONT
		lbl.TextSize = 12
		lbl.TextColor3 = Color3.fromRGB(246, 240, 220)
		lbl.Text = label
		lbl.Parent = bb
		local st = Instance.new("UIStroke")
		st.Color = Color3.new(0, 0, 0)
		st.Thickness = 1.6
		st.Parent = lbl

		entry = { gui = bb, fill = fill, lbl = lbl, hideAt = os.clock() + 4.0 }
		treeBars[treeModel] = entry
	end

	local frac = math.clamp(hp / maxHp, 0, 1)
	entry.fill.Size = UDim2.fromScale(frac, 1)
	entry.lbl.Text = string.format("%s (%d/%d)", label, math.floor(hp + 0.5), math.floor(maxHp + 0.5))
	entry.gui.Enabled = hp > 0
	entry.hideAt = os.clock() + 4.0
end

local function showOrUpdateOreBar(oreModel: Model)
	local base = oreModel.PrimaryPart or oreModel:FindFirstChild("RubbleBase")
	if not (base and base:IsA("BasePart")) then
		return
	end
	local hp = (oreModel:GetAttribute("OreHp") :: number?) or 0
	local maxHp = math.max(1, (oreModel:GetAttribute("OreMaxHp") :: number?) or 45)
	local label = (oreModel:GetAttribute("OreDisplayName") :: string?) or "Ore Deposit"
	local tier = (oreModel:GetAttribute("OreTier") :: string?) or "Stone"
	local fillCol = if tier == "Iron"
		then Color3.fromRGB(194, 210, 228)
		elseif tier == "Copper" then Color3.fromRGB(228, 142, 74)
		else Color3.fromRGB(164, 162, 154)

	local entry = treeBars[oreModel]
	if not entry or not entry.gui.Parent then
		local bb = Instance.new("BillboardGui")
		bb.Name = "OreHpBar"
		bb.Adornee = base
		bb.Size = UDim2.fromOffset(146, 32)
		bb.StudsOffset = Vector3.new(0, 4.2, 0)
		bb.MaxDistance = 68
		bb.AlwaysOnTop = false
		bb.Parent = base

		local bg = Instance.new("Frame")
		bg.Position = UDim2.fromOffset(4, 18)
		bg.Size = UDim2.new(1, -8, 0, 10)
		bg.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
		bg.BorderSizePixel = 0
		bg.Parent = bb
		local rim = Instance.new("UIStroke")
		rim.Color = Color3.fromRGB(232, 232, 238)
		rim.Thickness = 1.4
		rim.Parent = bg

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = fillCol
		fill.BorderSizePixel = 0
		fill.Parent = bg

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 0, 16)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = SERIF_FONT
		lbl.TextSize = 12
		lbl.TextColor3 = Color3.fromRGB(246, 240, 220)
		lbl.Text = label
		lbl.Parent = bb
		local st = Instance.new("UIStroke")
		st.Color = Color3.new(0, 0, 0)
		st.Thickness = 1.6
		st.Parent = lbl

		entry = { gui = bb, fill = fill, lbl = lbl, hideAt = os.clock() + 4.0 }
		treeBars[oreModel] = entry
	end

	local frac = math.clamp(hp / maxHp, 0, 1)
	entry.fill.BackgroundColor3 = fillCol
	entry.fill.Size = UDim2.fromScale(frac, 1)
	entry.lbl.Text = string.format("%s (%d/%d)", label, math.floor(hp + 0.5), math.floor(maxHp + 0.5))
	entry.gui.Enabled = hp > 0
	entry.hideAt = os.clock() + 4.0
end

local function registerBlacksmith(inst: Instance)
	if not inst:IsA("Model") or smiths[inst] then
		return
	end
	local hrp = inst:WaitForChild("HumanoidRootPart", 5)
	local torso = inst:WaitForChild("Torso", 5)
	if not (hrp and hrp:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return
	end
	local rootJoint = hrp:FindFirstChild("RootJoint")
	local rightShoulder = torso:FindFirstChild("Right Shoulder")
	local leftShoulder = torso:FindFirstChild("Left Shoulder")
	local anvilPos = inst:GetAttribute("AnvilPos")
	smiths[inst] = {
		model = inst,
		root = hrp,
		rootJoint = if rootJoint and rootJoint:IsA("Motor6D") then rootJoint else nil,
		rightShoulder = if rightShoulder and rightShoulder:IsA("Motor6D") then rightShoulder else nil,
		leftShoulder = if leftShoulder and leftShoulder:IsA("Motor6D") then leftShoulder else nil,
		anvilPos = if typeof(anvilPos) == "Vector3" then anvilPos else (hrp.Position + hrp.CFrame.LookVector * 2.2),
		lastCycleIndex = -1,
	}
end

local started = false

function WorldAmbientVFX.Start()
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged("AnimatedBlacksmith") do
		task.spawn(registerBlacksmith, inst)
	end
	CollectionService:GetInstanceAddedSignal("AnimatedBlacksmith"):Connect(function(inst: Instance)
		task.spawn(registerBlacksmith, inst)
	end)
	CollectionService:GetInstanceRemovedSignal("AnimatedBlacksmith"):Connect(function(inst: Instance)
		if inst:IsA("Model") then
			smiths[inst] = nil
		end
	end)

	-- Streaming-safe Big Bay smoldering cannonball smoke emitters (soft hazy plumes matching BigBay.png)
	local function registerSmoke(inst: Instance)
		if not inst:IsA("BasePart") or smokeEmitters[inst] then
			return
		end
		local existing = inst:FindFirstChild("PilgrammedCannonSmoke")
		if existing and existing:IsA("ParticleEmitter") then
			smokeEmitters[inst] = existing
			return
		end
		local em = Instance.new("ParticleEmitter")
		em.Name = "PilgrammedCannonSmoke"
		em.Color = ColorSequence.new(Color3.fromRGB(92, 94, 88), Color3.fromRGB(132, 136, 132))
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.1),
			NumberSequenceKeypoint.new(0.5, 2.2),
			NumberSequenceKeypoint.new(1, 3.4),
		})
		em.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.56),
			NumberSequenceKeypoint.new(0.45, 0.72),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		em.Lifetime = NumberRange.new(2.4, 3.6)
		em.Rate = 5
		em.Speed = NumberRange.new(2.4, 3.8)
		em.SpreadAngle = Vector2.new(8, 8)
		em.Drag = 0.35
		em.RotSpeed = NumberRange.new(-18, 18)
		em.LightEmission = 0
		em.LightInfluence = 0.7
		em.EmissionDirection = Enum.NormalId.Top
		em.Parent = inst
		smokeEmitters[inst] = em
	end
	for _, inst in CollectionService:GetTagged("BayCannonSmoke") do
		registerSmoke(inst)
	end
	CollectionService:GetInstanceAddedSignal("BayCannonSmoke"):Connect(registerSmoke)
	CollectionService:GetInstanceRemovedSignal("BayCannonSmoke"):Connect(function(inst: Instance)
		if inst:IsA("BasePart") then
			local em = smokeEmitters[inst]
			if em then
				em:Destroy()
				smokeEmitters[inst] = nil
			end
		end
	end)

	-- Streaming-safe Cold Trail gentle falling snowflakes (client-only ParticleEmitter!)
	local function registerSnowZone(inst: Instance)
		if not inst:IsA("BasePart") or snowEmitters[inst] then
			return
		end
		local existing = inst:FindFirstChild("ColdTrailSnowflakes")
		if existing and existing:IsA("ParticleEmitter") then
			snowEmitters[inst] = existing
			return
		end
		local em = Instance.new("ParticleEmitter")
		em.Name = "ColdTrailSnowflakes"
		em.Color = ColorSequence.new(Color3.fromRGB(238, 248, 255))
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.26),
			NumberSequenceKeypoint.new(0.8, 0.34),
			NumberSequenceKeypoint.new(1, 0.16),
		})
		em.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.80),
			NumberSequenceKeypoint.new(0.10, 0.08),
			NumberSequenceKeypoint.new(0.85, 0.14),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		em.Lifetime = NumberRange.new(4.8, 7.2)
		em.Rate = 48
		em.Speed = NumberRange.new(2.8, 5.0)
		em.Acceleration = Vector3.new(1.4, -3.6, 0.7)
		em.SpreadAngle = Vector2.new(18, 18)
		em.Drag = 0.60
		em.Rotation = NumberRange.new(0, 360)
		em.RotSpeed = NumberRange.new(-42, 42)
		em.LightEmission = 0.32
		em.LightInfluence = 0.55
		em.EmissionDirection = Enum.NormalId.Bottom
		em.Parent = inst
		em:Emit(35)
		snowEmitters[inst] = em
	end
	for _, inst in CollectionService:GetTagged("ColdTrailSnowZone") do
		registerSnowZone(inst)
	end
	CollectionService:GetInstanceAddedSignal("ColdTrailSnowZone"):Connect(registerSnowZone)
	CollectionService:GetInstanceRemovedSignal("ColdTrailSnowZone"):Connect(function(inst: Instance)
		if inst:IsA("BasePart") then
			local em = snowEmitters[inst]
			if em then
				em:Destroy()
				snowEmitters[inst] = nil
			end
		end
	end)

	-- Soft organic torch & campfire breathing flicker inside Dead Man's Grotto & Cold Trail
	local function registerWarmFlame(inst: Instance)
		if not inst:IsA("PointLight") or warmFlames[inst] then
			return
		end
		warmFlames[inst] = {
			baseBrightness = inst.Brightness,
			phase = rng:NextNumber(0, math.pi * 2),
		}
	end
	for _, inst in CollectionService:GetTagged("PilgrammedWarmFlame") do
		registerWarmFlame(inst)
	end
	CollectionService:GetInstanceAddedSignal("PilgrammedWarmFlame"):Connect(registerWarmFlame)
	CollectionService:GetInstanceRemovedSignal("PilgrammedWarmFlame"):Connect(function(inst: Instance)
		if inst:IsA("PointLight") then
			warmFlames[inst] = nil
		end
	end)

	-- Tree chopping VFX & damage feedback
	local combatFeedback = Net.WaitForCombatFeedbackEvent()
	combatFeedback.OnClientEvent:Connect(function(kind: unknown, model: unknown, pos: unknown, aux: unknown)
		if kind == "TreeHit" and typeof(model) == "Instance" and model:IsA("Model") and typeof(pos) == "Vector3" then
			showOrUpdateTreeBar(model)
			if typeof(aux) == "number" then
				spawnTreeDmgNumber(pos, math.floor(aux + 0.5))
			end
			spawnChunkyBurst(
				pos,
				6,
				{ Color3.fromRGB(168, 128, 78), Color3.fromRGB(112, 74, 42), Color3.fromRGB(84, 152, 62) },
				{ 0.24, 0.44 },
				12,
				36,
				0.55,
				false
			)
		elseif kind == "OreHit" and typeof(model) == "Instance" and model:IsA("Model") and typeof(pos) == "Vector3" then
			showOrUpdateOreBar(model)
			if typeof(aux) == "number" then
				spawnTreeDmgNumber(pos, math.floor(aux + 0.5))
			end
			local tier = (model:GetAttribute("OreTier") :: string?) or "Stone"
			local shardCols = if tier == "Copper"
				then { Color3.fromRGB(228, 138, 68), Color3.fromRGB(118, 110, 102), Color3.fromRGB(255, 206, 118) }
				elseif tier == "Iron" then { Color3.fromRGB(206, 216, 230), Color3.fromRGB(96, 98, 104), Color3.fromRGB(255, 232, 168) }
				else { Color3.fromRGB(142, 138, 130), Color3.fromRGB(96, 94, 90), Color3.fromRGB(224, 218, 202) }
			spawnChunkyBurst(pos, 7, shardCols, { 0.20, 0.40 }, 15, 42, 0.48, false)
			spawnChunkyBurst(pos, 3, { Color3.fromRGB(255, 226, 128), Color3.fromRGB(255, 178, 72) }, { 0.14, 0.24 }, 18, 28, 0.28, true)
			SfxController.Play("OreMineHit", model.PrimaryPart, {
				pitchMult = if tier == "Iron" then 0.94 elseif tier == "Copper" then 1.04 else 1.12,
			})
		elseif kind == "OreBreak" and typeof(model) == "Instance" and model:IsA("Model") and typeof(pos) == "Vector3" then
			local bar = treeBars[model]
			if bar then
				bar.gui.Enabled = false
			end
			local tier = (model:GetAttribute("OreTier") :: string?) or "Stone"
			local shardCols = if tier == "Copper"
				then { Color3.fromRGB(228, 138, 68), Color3.fromRGB(88, 82, 76), Color3.fromRGB(255, 198, 104) }
				elseif tier == "Iron" then { Color3.fromRGB(208, 218, 232), Color3.fromRGB(72, 76, 82), Color3.fromRGB(238, 244, 255) }
				else { Color3.fromRGB(132, 128, 122), Color3.fromRGB(82, 80, 76), Color3.fromRGB(178, 174, 166) }
			spawnChunkyBurst(pos, 16, shardCols, { 0.30, 0.62 }, 20, 44, 0.72, false)
			SfxController.Play("OreMineBreak", model.PrimaryPart)
		elseif kind == "OreWrongTool" and typeof(model) == "Instance" and model:IsA("Model") and typeof(pos) == "Vector3" then
			spawnChunkyBurst(pos, 3, { Color3.fromRGB(172, 172, 168), Color3.fromRGB(255, 224, 152) }, { 0.14, 0.22 }, 10, 32, 0.30, true)
			SfxController.Play("BlockClank", model.PrimaryPart, { pitchMult = 1.25, volumeMult = 0.65 })
		elseif kind == "TreeFell" and typeof(model) == "Instance" and model:IsA("Model") and typeof(pos) == "Vector3" then
			local bar = treeBars[model]
			if bar then
				bar.gui.Enabled = false
			end
			local scale = if typeof(aux) == "number" then aux else 1.0
			spawnChunkyBurst(
				pos,
				math.clamp(math.floor(14 * scale), 10, 22),
				{ Color3.fromRGB(68, 146, 56), Color3.fromRGB(92, 168, 72), Color3.fromRGB(142, 96, 54) },
				{ 0.38, 0.72 },
				16 * math.sqrt(scale),
				32,
				0.85,
				false
			)
		elseif kind == "SaplingShake" and typeof(pos) == "Vector3" then
			local isRegrow = (aux == 1)
			spawnChunkyBurst(
				pos,
				if isRegrow then 10 else 4,
				{ Color3.fromRGB(84, 152, 62), Color3.fromRGB(122, 178, 72), Color3.fromRGB(64, 122, 48) },
				{ 0.22, 0.42 },
				if isRegrow then 14 else 7,
				18,
				0.58,
				false
			)
		elseif kind == "BushHarvest" and typeof(pos) == "Vector3" then
			local isBlue = (aux == 2)
			local berryCol = if isBlue then Color3.fromRGB(58, 128, 240) else Color3.fromRGB(224, 42, 54)
			spawnChunkyBurst(
				pos,
				8,
				{ Color3.fromRGB(84, 146, 58), Color3.fromRGB(118, 168, 68), berryCol },
				{ 0.22, 0.38 },
				11,
				24,
				0.52,
				false
			)
			SfxController.Play("UiClick", if typeof(model) == "Instance" and model:IsA("Model") then model.PrimaryPart else nil, {
				pitchMult = if isBlue then 1.18 else 1.06,
				volumeMult = 0.75,
			})
		elseif kind == "BushAmbush" and typeof(pos) == "Vector3" then
			-- Dramatic flying foliage explosion + rustle when a hiding Mossbud leaps out of a bush!
			spawnChunkyBurst(
				pos,
				18,
				{ Color3.fromRGB(76, 138, 54), Color3.fromRGB(118, 170, 68), Color3.fromRGB(54, 102, 46), Color3.fromRGB(204, 84, 82) },
				{ 0.34, 0.62 },
				20,
				30,
				0.82,
				false
			)
			SfxController.Play("HitNormal", if typeof(model) == "Instance" and model:IsA("Model") then model.PrimaryPart else nil, {
				pitchMult = 0.85,
				volumeMult = 0.80,
			})
		end
	end)

	-- Client-only Pilgrammed Blizzard Square-Snowflake Pool + Swirling Snow-Mist Curtain (Photos 2, 4, 5!)
	local oldBlizz = workspace:FindFirstChild("ClientBlizzardVFX")
	if oldBlizz then
		oldBlizz:Destroy()
	end
	local bFolder = Instance.new("Folder")
	bFolder.Name = "ClientBlizzardVFX"
	bFolder.Parent = workspace
	blizzardFolder = bFolder

	for i = 1, BLIZZARD_FLAKE_COUNT do
		local sz = rng:NextNumber(0.14, 0.36)
		local p = Instance.new("Part")
		p.Name = "SnowSquare_" .. tostring(i)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(244, 250, 255)
		p.Size = Vector3.new(sz, sz, 0.04)
		p.Transparency = 1
		p.CFrame = CFrame.new(0, -500, 0)
		p.Parent = bFolder
		table.insert(blizzardFlakes, {
			part = p,
			offset = Vector3.new(
				rng:NextNumber(-BLIZZARD_HALF_X, BLIZZARD_HALF_X),
				rng:NextNumber(-BLIZZARD_HALF_Y, BLIZZARD_HALF_Y),
				rng:NextNumber(-BLIZZARD_HALF_Z, BLIZZARD_HALF_Z)
			),
			speedY = rng:NextNumber(4.4, 8.2),
			driftX = rng:NextNumber(3.4, 6.8),
			driftZ = rng:NextNumber(1.4, 3.6),
			phase = rng:NextNumber(0, math.pi * 2),
			rotSpeed = Vector3.new(rng:NextNumber(-2.5, 2.5), rng:NextNumber(-2.8, 2.8), rng:NextNumber(-3.2, 3.2)),
			rot = Vector3.new(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28)),
			baseSize = sz,
		})
	end

	local mistPart = Instance.new("Part")
	mistPart.Name = "BlizzardMistAnchor"
	mistPart.Anchored = true
	mistPart.CanCollide = false
	mistPart.CanQuery = false
	mistPart.CanTouch = false
	mistPart.CastShadow = false
	mistPart.Transparency = 1
	mistPart.Size = Vector3.new(44, 14, 44)
	mistPart.CFrame = CFrame.new(0, -500, 0)
	mistPart.Parent = bFolder
	blizzardMistPart = mistPart

	local mistEm = Instance.new("ParticleEmitter")
	mistEm.Name = "BlizzardWindMist"
	mistEm.Color = ColorSequence.new(Color3.fromRGB(218, 236, 246), Color3.fromRGB(238, 248, 255))
	mistEm.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 7.5),
		NumberSequenceKeypoint.new(0.5, 14.0),
		NumberSequenceKeypoint.new(1, 18.0),
	})
	mistEm.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(0.25, 0.87),
		NumberSequenceKeypoint.new(0.75, 0.90),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	mistEm.Lifetime = NumberRange.new(2.2, 3.4)
	mistEm.Rate = if IS_TOUCH_DEVICE then 4 else 10
	mistEm.Speed = NumberRange.new(6.0, 11.5)
	mistEm.Acceleration = Vector3.new(5.5, -0.6, 2.2)
	mistEm.SpreadAngle = Vector2.new(24, 14)
	mistEm.Rotation = NumberRange.new(0, 360)
	mistEm.RotSpeed = NumberRange.new(-14, 14)
	mistEm.LightEmission = 0.15
	mistEm.LightInfluence = 0.75
	mistEm.EmissionDirection = Enum.NormalId.Right
	mistEm.Enabled = false
	mistEm.Parent = mistPart
	blizzardMistEmitter = mistEm

	-- Quick-Eat Apple Hotkey [G] anywhere in the world!
	local shopAction = Net.WaitForShopActionEvent()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or UserInputService:GetFocusedTextBox() then
			return
		end
		if LocalPlayer:GetAttribute("ActiveSaveSlot") == nil or LocalPlayer:GetAttribute("MenuModalOpen") == true then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			shopAction:FireServer("EatApple", "apple")
		end
	end)

	-- Single shared Heartbeat: animate Blacksmith hammering + step chunky VFX particles + hide stale Tree HP bars!
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		local cam = workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else Vector3.zero

		-- 1. Rhythmic Blacksmith Anvil Hammering Animation + Sparks on every strike!
		local phase = (now % SMITH_CYCLE) / SMITH_CYCLE
		local cycleIdx = math.floor(now / SMITH_CYCLE)
		-- Raise hammer smoothly (0..0.52), snap strike downward onto hot ingot (0.52..0.68), rebound settle (0.68..1.0)
		local armAngleDeg: number
		local torsoLeanDeg: number
		if phase < 0.52 then
			local u = phase / 0.52
			local ease = 0.5 - 0.5 * math.cos(math.pi * u)
			armAngleDeg = 46 + 86 * ease -- lift from 46° up to 132° overhead!
			torsoLeanDeg = 6 - 14 * ease
		elseif phase < 0.68 then
			local u = (phase - 0.52) / 0.16
			local ease = u * u
			armAngleDeg = 132 - 104 * ease -- fast forceful hammer strike down to 28°!
			torsoLeanDeg = -8 + 20 * ease
		else
			local u = (phase - 0.68) / 0.32
			local ease = 1 - (1 - u) * (1 - u)
			armAngleDeg = 28 + 18 * ease -- quick recoil back to ready 46°!
			torsoLeanDeg = 12 - 6 * ease
		end

		for model, rig in smiths do
			if not model.Parent then
				smiths[model] = nil
				continue
			end
			if (rig.root.Position - camPos).Magnitude > 175 then
				continue
			end
			if rig.rightShoulder then
				-- Right Shoulder C0 has local Z forward-up rotation
				rig.rightShoulder.Transform = CFrame.Angles(0, 0, math.rad(armAngleDeg))
			end
			if rig.leftShoulder then
				-- Left arm steadying tongs gently in front of anvil
				rig.leftShoulder.Transform = CFrame.Angles(0, 0, math.rad(-42 - torsoLeanDeg * 0.35))
			end
			if rig.rootJoint then
				rig.rootJoint.Transform = CFrame.Angles(math.rad(-torsoLeanDeg), 0, 0)
			end
			-- Emit bright forging sparks right at hammer impact (phase ~ 0.67)!
			if phase >= 0.67 and rig.lastCycleIndex ~= cycleIdx then
				rig.lastCycleIndex = cycleIdx
				spawnChunkyBurst(
					rig.anvilPos + Vector3.new(0, 0.25, 0),
					5,
					{ Color3.fromRGB(255, 224, 92), Color3.fromRGB(255, 146, 38), Color3.fromRGB(255, 248, 196) },
					{ 0.14, 0.24 },
					11,
					34,
					0.42,
					true
				)
			end
		end

		-- 1b. Distance-cull & ReducedMotion-gate Big Bay smoke + Cold Trail snowfall + cozy torch flicker
		local reducedMotion = GuiService.ReducedMotionEnabled or LocalPlayer:GetAttribute("SettingReducedMotion") == true
		for ball, em in smokeEmitters do
			if not ball.Parent or not em.Parent then
				smokeEmitters[ball] = nil
			else
				em.Enabled = (not reducedMotion) and ((ball.Position - camPos).Magnitude < 230)
			end
		end
		for box, em in snowEmitters do
			if not box.Parent or not em.Parent then
				snowEmitters[box] = nil
			else
				em.Enabled = (not reducedMotion) and ((box.Position - camPos).Magnitude < 360)
			end
		end
		if not reducedMotion then
			for pl, info in warmFlames do
				if not pl.Parent then
					warmFlames[pl] = nil
				else
					local p = pl.Parent
					if p:IsA("BasePart") and (p.Position - camPos).Magnitude < 130 then
						local wave = math.sin(now * 5.2 + info.phase) * 0.06 + math.sin(now * 11.7 + info.phase * 1.7) * 0.035
						pl.Brightness = info.baseBrightness * (1 + wave)
					end
				end
			end

			-- Subtle periodic rustle + drifting leaves tell on armed Mossbud Ambush Bushes!
			for _, bush in CollectionService:GetTagged("AmbushBush") do
				if bush:IsA("Model") and bush:GetAttribute("AmbushArmed") == true then
					local prim = bush.PrimaryPart
					if prim and (prim.Position - camPos).Magnitude < 88 then
						local nextRustle = (bush:GetAttribute("_NextRustleT") :: number?) or 0
						if now >= nextRustle then
							bush:SetAttribute("_NextRustleT", now + rng:NextNumber(2.6, 4.4))
							spawnChunkyBurst(
								prim.Position + Vector3.new(0, 1.4, 0),
								2,
								{ Color3.fromRGB(86, 144, 58), Color3.fromRGB(122, 174, 70), Color3.fromRGB(204, 84, 82) },
								{ 0.22, 0.34 },
								4.2,
								10,
								0.75,
								false
							)
						end
					end
				end
			end
		end

		-- 1c. Camera-volume Pilgrammed Blizzard Atmosphere (crisp white rotated squares + swirling wind mist + roof occlusion!)
		local rawSnowAttr = LocalPlayer:GetAttribute("ZoneSnowIntensity")
		local targetSnow = if typeof(rawSnowAttr) == "number" then rawSnowAttr else 0
		if reducedMotion then
			targetSnow = 0
		end
		indoorCheckAcc += dt
		if indoorCheckAcc >= 0.25 then
			indoorCheckAcc = 0
			if targetSnow > 0.05 and cam then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				local excl: { Instance } = {}
				if blizzardFolder then
					table.insert(excl, blizzardFolder)
				end
				if LocalPlayer.Character then
					table.insert(excl, LocalPlayer.Character)
				end
				rp.FilterDescendantsInstances = excl
				local hit = workspace:Raycast(camPos, Vector3.new(0, 16, 0), rp)
				if hit and hit.Instance then
					local nm = hit.Instance.Name
					isUnderRoof = (string.find(nm, "Roof") ~= nil)
						or (string.find(nm, "Floor2") ~= nil)
						or (string.find(nm, "Ceiling") ~= nil)
				else
					isUnderRoof = false
				end
			else
				isUnderRoof = false
			end
		end

		local effectiveSnow = if isUnderRoof then 0 else targetSnow
		local blendStep = math.min(1, dt * 2.4)
		blizzardBlend += (effectiveSnow - blizzardBlend) * blendStep

		local activeCount = math.floor(BLIZZARD_FLAKE_COUNT * math.clamp(blizzardBlend, 0, 1) + 0.5)
		local camLook = if cam then cam.CFrame.LookVector else Vector3.new(0, 0, -1)
		local volumeCenter = camPos + camLook * 10
		local gustX = math.sin(now * 0.7) * 2.2
		local gustZ = math.cos(now * 0.55) * 1.4

		for idx, fl in blizzardFlakes do
			if idx <= activeCount and blizzardBlend > 0.04 then
				local ox = fl.offset.X + (fl.driftX + gustX) * dt
				local oy = fl.offset.Y - fl.speedY * dt
				local oz = fl.offset.Z + (fl.driftZ + gustZ) * dt
				if ox > BLIZZARD_HALF_X then ox -= BLIZZARD_HALF_X * 2 end
				if ox < -BLIZZARD_HALF_X then ox += BLIZZARD_HALF_X * 2 end
				if oy < -BLIZZARD_HALF_Y then oy += BLIZZARD_HALF_Y * 2 end
				if oz > BLIZZARD_HALF_Z then oz -= BLIZZARD_HALF_Z * 2 end
				if oz < -BLIZZARD_HALF_Z then oz += BLIZZARD_HALF_Z * 2 end
				fl.offset = Vector3.new(ox, oy, oz)
				fl.rot += fl.rotSpeed * dt

				-- Smooth edge fade near top/bottom of volume so flakes never pop abruptly
				local edgeFade = 1 - math.clamp(math.abs(oy) / BLIZZARD_HALF_Y, 0, 1) ^ 3
				local alpha = math.clamp(blizzardBlend * edgeFade, 0, 1)
				fl.part.Transparency = 1 - alpha * 0.88
				fl.part.CFrame = CFrame.new(volumeCenter + fl.offset) * CFrame.Angles(fl.rot.X, fl.rot.Y, fl.rot.Z)
			elseif fl.part.Transparency < 1 then
				fl.part.Transparency = 1
			end
		end
		if blizzardMistPart and blizzardMistEmitter then
			if blizzardBlend > 0.18 then
				blizzardMistPart.CFrame = CFrame.new(camPos + camLook * 14 + Vector3.new(0, -1, 0))
				blizzardMistEmitter.Enabled = true
			else
				blizzardMistEmitter.Enabled = false
			end
		end

		-- 2. Step chunky world VFX particles
		local i = 1
		while i <= #particles do
			local pt = particles[i]
			local age = now - pt.born
			if age >= pt.life or not pt.part.Parent then
				if pt.part.Parent then
					pt.part:Destroy()
				end
				table.remove(particles, i)
			else
				pt.vel += Vector3.new(0, -pt.grav * dt, 0)
				local cf = pt.part.CFrame + pt.vel * dt
				pt.part.CFrame = cf * CFrame.Angles(pt.spin.X * dt, pt.spin.Y * dt, pt.spin.Z * dt)
				local fade = age / pt.life
				pt.part.Transparency = fade * fade
				i += 1
			end
		end

		-- 3. Auto-hide stale Tree HP bars
		for model, bar in treeBars do
			if not model.Parent or not bar.gui.Parent then
				treeBars[model] = nil
			elseif bar.gui.Enabled and now >= bar.hideAt then
				bar.gui.Enabled = false
			end
		end
	end)
end

return WorldAmbientVFX
