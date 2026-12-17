--!strict
-- Server-authoritative NPC Dialogue & Quest State Machine (pilgrammed-npc-quests + fwjelaa-tutorial):
--   - Elder-ton (R6 Skeleton with cool Pain-style spiky hair inside Starter Cave):
--     Lets new players choose "Play Tutorial" (interactive Combat/Controls steps) or "Skip Tutorial" (straight to Village + starter bonus).
--   - Captain Bram (Village Watch in Havenbrook Village):
--     Gives starter quest "Bandit Trouble" (5 Thieves -> +150G, +90 EXP) & repeatable "Meadow Bounty".
-- All progress persists inside PlayerDataService active save slot.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MountainOutpostDialogues = require(Shared:WaitForChild("MountainOutpostDialogues"))
local Net = require(Shared:WaitForChild("Net"))
local QuestDefs = require(Shared:WaitForChild("QuestDefs"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local WorldTravelService = require(script.Parent:WaitForChild("WorldTravelService"))
local BanditMineBuilder = require(script.Parent:WaitForChild("World"):WaitForChild("BanditMineBuilder"))

local dialogueAction = Net.GetOrCreateDialogueActionEvent()
local questSync = Net.GetOrCreateQuestSyncEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

type SessionInfo = {
	npcId: string,
	token: number,
	lastReqAt: number,
}

local QuestDialogueService = {}
local activeSessions: { [Player]: SessionInfo } = {}
local npcRoots: { [string]: BasePart } = {}

local function makePart(name: string, size: Vector3, col: Color3, mat: Enum.Material, canCollide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Color = col
	p.Material = mat
	p.CanCollide = canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function makeWedge(name: string, size: Vector3, col: Color3, mat: Enum.Material): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size
	w.Color = col
	w.Material = mat
	w.CanCollide = false
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	return w
end

local function getNpcFolder(): Folder
	local f = workspace:FindFirstChild("WorldNPCs")
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = "WorldNPCs"
	nf.Parent = workspace
	return nf
end

-- Build Elder-ton: Authentic Roblox Classic Skeleton Package (Official Bundle 295 + Official Skull 36883367)
-- via HumanoidDescription / official R6 CharacterMesh IDs, crowned with vibrant Orange Spiky Hair
-- ("rambut oren jigrak") + hidden Demo Sword for live O'Myers fireside combat demonstrations!
local SKELETON_DESC_IDS = {
	Torso = 36781360,
	RightArm = 36781407,
	LeftArm = 36781447,
	LeftLeg = 36781481,
	RightLeg = 36781518,
	SkullHat = "36883367",
}

local SKELETON_R6_CHARACTER_MESHES: { { bodyPart: Enum.BodyPart, meshId: number, overlayTexId: number } } = {
	{ bodyPart = Enum.BodyPart.Torso, meshId = 36780113, overlayTexId = 36780292 },
	{ bodyPart = Enum.BodyPart.RightArm, meshId = 36780156, overlayTexId = 36780292 },
	{ bodyPart = Enum.BodyPart.LeftArm, meshId = 36780032, overlayTexId = 36780292 },
	{ bodyPart = Enum.BodyPart.LeftLeg, meshId = 36780079, overlayTexId = 36780292 },
	{ bodyPart = Enum.BodyPart.RightLeg, meshId = 36780195, overlayTexId = 36780292 },
}

local SKULL_MESH_ID = "rbxassetid://36869983"
local SKULL_TEX_ID = "rbxassetid://36869975"

local function weldTo(parentLimb: BasePart, child: BasePart, relCF: CFrame)
	child.Anchored = false
	child.Massless = true
	child.CanCollide = false
	child.CFrame = parentLimb.CFrame * relCF
	child.Parent = parentLimb.Parent
	local wc = Instance.new("WeldConstraint")
	wc.Part0 = parentLimb
	wc.Part1 = child
	wc.Parent = child
end

local function makeMotor(
	name: string,
	part0: BasePart,
	part1: BasePart,
	c0: CFrame,
	c1: CFrame
): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	return m
end

-- Offline/fallback builder using the exact official R6 Skeleton CharacterMesh + Skull SpecialMesh IDs
local function buildFallbackOfficialR6Skeleton(baseCF: CFrame, boneTone: Color3): Model
	local model = Instance.new("Model")
	model.Name = "ElderTon"

	local function makeLimb(name: string, size: Vector3, cf: CFrame): Part
		local p = makePart(name, size, boneTone, Enum.Material.Plastic, false)
		p.Anchored = false
		p.Massless = true
		p.CFrame = cf
		p.Parent = model
		return p
	end

	local hrp = makeLimb("HumanoidRootPart", Vector3.new(2, 2, 1), baseCF)
	hrp.Transparency = 1
	local torso = makeLimb("Torso", Vector3.new(2, 2, 1), baseCF)
	local head = makeLimb("Head", Vector3.new(2, 1, 1), baseCF * CFrame.new(0, 1.5, 0))
	local rArm = makeLimb("Right Arm", Vector3.new(1, 2, 1), baseCF * CFrame.new(1.5, 0, 0))
	local lArm = makeLimb("Left Arm", Vector3.new(1, 2, 1), baseCF * CFrame.new(-1.5, 0, 0))
	local rLeg = makeLimb("Right Leg", Vector3.new(1, 2, 1), baseCF * CFrame.new(0.5, -2, 0))
	local lLeg = makeLimb("Left Leg", Vector3.new(1, 2, 1), baseCF * CFrame.new(-0.5, -2, 0))

	local skullMesh = Instance.new("SpecialMesh")
	skullMesh.MeshType = Enum.MeshType.FileMesh
	skullMesh.MeshId = SKULL_MESH_ID
	skullMesh.TextureId = SKULL_TEX_ID
	skullMesh.Scale = Vector3.new(0.95, 0.90, 0.95)
	skullMesh.Parent = head

	local r6RootRot = CFrame.Angles(-math.pi * 0.5, 0, math.pi)
	local r6RightRot = CFrame.Angles(0, math.pi * 0.5, 0)
	local r6LeftRot = CFrame.Angles(0, -math.pi * 0.5, 0)
	makeMotor("RootJoint", hrp, torso, r6RootRot, r6RootRot)
	makeMotor("Neck", torso, head, CFrame.new(0, 1, 0) * r6RootRot, CFrame.new(0, -0.5, 0) * r6RootRot)
	makeMotor("Right Shoulder", torso, rArm, CFrame.new(1, 0.5, 0) * r6RightRot, CFrame.new(-0.5, 0.5, 0) * r6RightRot)
	makeMotor("Left Shoulder", torso, lArm, CFrame.new(-1, 0.5, 0) * r6LeftRot, CFrame.new(0.5, 0.5, 0) * r6LeftRot)
	makeMotor("Right Hip", torso, rLeg, CFrame.new(1, -1, 0) * r6RightRot, CFrame.new(0.5, 1, 0) * r6RightRot)
	makeMotor("Left Hip", torso, lLeg, CFrame.new(-1, -1, 0) * r6LeftRot, CFrame.new(-0.5, 1, 0) * r6LeftRot)

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R6
	hum.Parent = model

	for _, cmDef in SKELETON_R6_CHARACTER_MESHES do
		local cm = Instance.new("CharacterMesh")
		cm.BodyPart = cmDef.bodyPart
		cm.MeshId = cmDef.meshId
		cm.OverlayTextureId = cmDef.overlayTexId
		cm.Parent = model
	end

	model.PrimaryPart = hrp
	return model
end

local function buildElderTonModel(): (Model, BasePart, ProximityPrompt)
	local npcFolder = getNpcFolder()
	local old = npcFolder:FindFirstChild("ElderTon")
	if old then
		old:Destroy()
	end

	local spec = WorldZones.TutorNpc
	local baseCF = CFrame.new(spec.position) * CFrame.Angles(0, math.rad(spec.yawDeg), 0)
	local boneTone = Color3.fromRGB(234, 228, 216)

	-- Primary path: Official Roblox HumanoidDescription for Classic Skeleton (Bundle 295 + Skull 36883367) on R6!
	local desc = Instance.new("HumanoidDescription")
	desc.Torso = SKELETON_DESC_IDS.Torso
	desc.RightArm = SKELETON_DESC_IDS.RightArm
	desc.LeftArm = SKELETON_DESC_IDS.LeftArm
	desc.LeftLeg = SKELETON_DESC_IDS.LeftLeg
	desc.RightLeg = SKELETON_DESC_IDS.RightLeg
	desc.HatAccessory = SKELETON_DESC_IDS.SkullHat
	desc.HeadColor = boneTone
	desc.TorsoColor = boneTone
	desc.LeftArmColor = boneTone
	desc.RightArmColor = boneTone
	desc.LeftLegColor = boneTone
	desc.RightLegColor = boneTone

	local okCreate, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
	end)
	desc:Destroy()

	local model: Model
	local usedOfficialDesc = false
	if okCreate and created and created:IsA("Model") then
		model = created
		usedOfficialDesc = true
	else
		model = buildFallbackOfficialR6Skeleton(baseCF, boneTone)
	end

	model.Name = "ElderTon"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local torsoInst = model:FindFirstChild("Torso")
	local headInst = model:FindFirstChild("Head")
	local rArmInst = model:FindFirstChild("Right Arm")
	if not (
		hrpInst and hrpInst:IsA("BasePart")
		and torsoInst and torsoInst:IsA("BasePart")
		and headInst and headInst:IsA("BasePart")
		and rArmInst and rArmInst:IsA("BasePart")
	) then
		model:Destroy()
		model = buildFallbackOfficialR6Skeleton(baseCF, boneTone)
		usedOfficialDesc = false
		hrpInst = model:FindFirstChild("HumanoidRootPart")
		torsoInst = model:FindFirstChild("Torso")
		headInst = model:FindFirstChild("Head")
		rArmInst = model:FindFirstChild("Right Arm")
	end
	local hrp = hrpInst :: BasePart
	local _torso = torsoInst :: BasePart
	local head = headInst :: BasePart
	local rArm = rArmInst :: BasePart
	local hum = model:FindFirstChildOfClass("Humanoid")
	-- Set PrimaryPart BEFORE PivotTo so HumanoidRootPart lands at exact baseCF (not bounding-box center!)
	model.PrimaryPart = hrp

	-- Guarantee all 5 official R6 Skeleton CharacterMeshes are present even if streaming/catalog deferred any piece
	local existingParts: { [Enum.BodyPart]: boolean } = {}
	for _, ch in model:GetChildren() do
		if ch:IsA("CharacterMesh") then
			existingParts[ch.BodyPart] = true
		end
	end
	for _, cmDef in SKELETON_R6_CHARACTER_MESHES do
		if not existingParts[cmDef.bodyPart] then
			local cm = Instance.new("CharacterMesh")
			cm.BodyPart = cmDef.bodyPart
			cm.MeshId = cmDef.meshId
			cm.OverlayTextureId = cmDef.overlayTexId
			cm.Parent = model
		end
	end

	-- Clean up default R6 smiley Head underneath the official 3D Skull Hat so hollow sockets look 100% authentic!
	if usedOfficialDesc then
		local defaultFace = head:FindFirstChild("face")
		if defaultFace then
			defaultFace:Destroy()
		end
		local hasSkullAcc = false
		for _, ch in model:GetChildren() do
			if ch:IsA("Accessory") then
				hasSkullAcc = true
				local handle = ch:FindFirstChild("Handle")
				if handle and handle:IsA("BasePart") then
					handle.CanCollide = false
					handle.Massless = true
				end
			end
		end
		if hasSkullAcc then
			head.Transparency = 1
		else
			-- Ensure official Skull mesh renders directly on Head if HatAccessory didn't populate
			local oldMesh = head:FindFirstChildOfClass("SpecialMesh")
			if oldMesh then
				oldMesh:Destroy()
			end
			local skullMesh = Instance.new("SpecialMesh")
			skullMesh.MeshType = Enum.MeshType.FileMesh
			skullMesh.MeshId = SKULL_MESH_ID
			skullMesh.TextureId = SKULL_TEX_ID
			skullMesh.Scale = Vector3.new(0.95, 0.90, 0.95)
			skullMesh.Parent = head
		end
	end

	-- Anchor HRP at campfire spot; disable Humanoid physics/state-machine overhead so client Motor6D demos run smoothly!
	model:PivotTo(baseCF)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.Anchored = (p == hrp)
			p.Massless = (p ~= hrp)
		end
	end
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.EvaluateStateMachine = false
		hum.PlatformStand = true
		hum.AutoRotate = false
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	end

	-- Remove any default Animate script if present
	local animateScript = model:FindFirstChild("Animate")
	if animateScript then
		animateScript:Destroy()
	end

	-- Vibrant Orange Spiky Hair ("rambut oren jigrak") crowning the official Roblox Classic Skull!
	local hairOrange = Color3.fromRGB(238, 114, 28)
	local hairBright = Color3.fromRGB(255, 152, 52)
	local hairDeep = Color3.fromRGB(198, 78, 18)

	weldTo(head, makePart("HairCrownBase", Vector3.new(1.18, 0.24, 1.14), hairDeep, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.64, 0.06))
	local spikes: { { size: Vector3, cf: CFrame, col: Color3 } } = {
		{ size = Vector3.new(0.34, 1.12, 0.44), cf = CFrame.new(0, 1.08, -0.06) * CFrame.Angles(math.rad(-18), 0, 0), col = hairBright },
		{ size = Vector3.new(0.28, 0.98, 0.40), cf = CFrame.new(-0.30, 1.02, -0.18) * CFrame.Angles(math.rad(-22), math.rad(16), math.rad(20)), col = hairOrange },
		{ size = Vector3.new(0.28, 0.98, 0.40), cf = CFrame.new(0.30, 1.02, -0.18) * CFrame.Angles(math.rad(-22), math.rad(-16), math.rad(-20)), col = hairOrange },
		{ size = Vector3.new(0.30, 0.96, 0.40), cf = CFrame.new(-0.52, 0.90, 0.06) * CFrame.Angles(math.rad(-6), math.rad(24), math.rad(36)), col = hairBright },
		{ size = Vector3.new(0.30, 0.96, 0.40), cf = CFrame.new(0.52, 0.90, 0.06) * CFrame.Angles(math.rad(-6), math.rad(-24), math.rad(-36)), col = hairBright },
		{ size = Vector3.new(0.28, 0.88, 0.38), cf = CFrame.new(-0.60, 0.70, 0.28) * CFrame.Angles(math.rad(18), math.rad(38), math.rad(52)), col = hairOrange },
		{ size = Vector3.new(0.28, 0.88, 0.38), cf = CFrame.new(0.60, 0.70, 0.28) * CFrame.Angles(math.rad(18), math.rad(-38), math.rad(-52)), col = hairOrange },
		{ size = Vector3.new(0.34, 1.00, 0.44), cf = CFrame.new(0, 0.94, 0.42) * CFrame.Angles(math.rad(38), 0, 0), col = hairOrange },
		{ size = Vector3.new(0.26, 0.84, 0.36), cf = CFrame.new(-0.34, 0.80, 0.48) * CFrame.Angles(math.rad(46), math.rad(24), math.rad(22)), col = hairBright },
		{ size = Vector3.new(0.26, 0.84, 0.36), cf = CFrame.new(0.34, 0.80, 0.48) * CFrame.Angles(math.rad(46), math.rad(-24), math.rad(-22)), col = hairBright },
		{ size = Vector3.new(0.22, 0.56, 0.26), cf = CFrame.new(-0.52, 0.38, -0.32) * CFrame.Angles(math.rad(-18), math.rad(18), math.rad(16)), col = hairDeep },
		{ size = Vector3.new(0.22, 0.56, 0.26), cf = CFrame.new(0.52, 0.38, -0.32) * CFrame.Angles(math.rad(-18), math.rad(-18), math.rad(-16)), col = hairDeep },
	}
	for i, sp in spikes do
		local w = makeWedge("HairSpike" .. tostring(i), sp.size, sp.col, Enum.Material.SmoothPlastic)
		weldTo(head, w, sp.cf)
	end

	-- Toggleable Demo Sword welded cleanly to Right Arm's skeletal grip (invisible until M1 / Heavy Attack demo!)
	local swordParts: { { name: string, size: Vector3, col: Color3, mat: Enum.Material, cf: CFrame } } = {
		{ name = "DemoSword_Grip", size = Vector3.new(0.22, 0.22, 0.95), col = Color3.fromRGB(72, 46, 28), mat = Enum.Material.Leather, cf = CFrame.new(0, -0.95, -0.15) },
		{ name = "DemoSword_Pommel", size = Vector3.new(0.32, 0.32, 0.26), col = Color3.fromRGB(204, 166, 72), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.95, 0.38) },
		{ name = "DemoSword_Guard", size = Vector3.new(1.18, 0.24, 0.26), col = Color3.fromRGB(142, 134, 126), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.95, -0.66) },
		{ name = "DemoSword_Blade", size = Vector3.new(0.38, 0.12, 3.75), col = Color3.fromRGB(234, 240, 248), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.95, -2.62) },
		{ name = "DemoSword_Tip", size = Vector3.new(0.24, 0.10, 0.62), col = Color3.fromRGB(246, 250, 255), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.95, -4.74) },
	}
	for _, sp in swordParts do
		local p = makePart(sp.name, sp.size, sp.col, sp.mat, false)
		p.Transparency = 1
		p:SetAttribute("IsElderTonSword", true)
		weldTo(rArm, p, sp.cf)
	end

	-- Overhead Nameplate (floating neatly above orange spiky hair!)
	local bb = Instance.new("BillboardGui")
	bb.Name = "TutorNpcPlate"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(180, 56)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.MaxDistance = 85
	bb.Parent = head

	local marker = Instance.new("TextLabel")
	marker.Size = UDim2.fromOffset(180, 28)
	marker.BackgroundTransparency = 1
	marker.Font = Enum.Font.Bodoni
	marker.TextSize = 24
	marker.TextColor3 = Color3.fromRGB(132, 232, 255)
	marker.Text = "!"
	marker.Parent = bb
	local mStroke = Instance.new("UIStroke")
	mStroke.Color = Color3.new(0, 0, 0)
	mStroke.Thickness = 2
	mStroke.Parent = marker

	local nLbl = Instance.new("TextLabel")
	nLbl.Position = UDim2.fromOffset(0, 26)
	nLbl.Size = UDim2.fromOffset(180, 24)
	nLbl.BackgroundTransparency = 1
	nLbl.Font = Enum.Font.Bodoni
	nLbl.TextSize = 15
	nLbl.TextColor3 = Color3.fromRGB(255, 226, 178)
	nLbl.Text = spec.displayName .. " (Tutor)"
	nLbl.Parent = bb
	local nStroke = Instance.new("UIStroke")
	nStroke.Color = Color3.new(0, 0, 0)
	nStroke.Thickness = 1.6
	nStroke.Parent = nLbl

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = "Talk"
	prompt.ObjectText = spec.displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = hrp

	model.PrimaryPart = hrp
	model.Parent = npcFolder
	CollectionService:AddTag(model, "AnimatedElderTon")
	return model, hrp, prompt
end

local function buildCaptainBramModel(): (Model, BasePart, ProximityPrompt)
	local npcFolder = getNpcFolder()
	local old = npcFolder:FindFirstChild("CaptainBram")
	if old then
		old:Destroy()
	end

	local spec = WorldZones.QuestNpc
	local baseCF = CFrame.new(spec.position) * CFrame.Angles(0, math.rad(spec.yawDeg), 0)

	local model = Instance.new("Model")
	model.Name = "CaptainBram"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local skinCol = Color3.fromRGB(234, 198, 158)
	local coatCol = Color3.fromRGB(42, 74, 126)
	local trimCol = Color3.fromRGB(228, 184, 78)
	local pantsCol = Color3.fromRGB(48, 42, 38)

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), coatCol, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.CFrame = baseCF
	hrp.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1), coatCol, Enum.Material.Fabric, true)
	torso.CFrame = baseCF
	torso.Parent = model

	local head = makePart("Head", Vector3.new(1.2, 1.2, 1.2), skinCol, Enum.Material.SmoothPlastic, true)
	head.CFrame = baseCF * CFrame.new(0, 1.6, 0)
	head.Parent = model

	for _, ex in { -0.22, 0.22 } do
		local eye = makePart("Eye", Vector3.new(0.14, 0.14, 0.06), Color3.fromRGB(22, 22, 28), Enum.Material.SmoothPlastic, false)
		eye.CFrame = head.CFrame * CFrame.new(ex, 0.08, -0.59)
		eye.Parent = model
	end
	local beard = makePart("Beard", Vector3.new(0.96, 0.44, 0.22), Color3.fromRGB(142, 114, 88), Enum.Material.SmoothPlastic, false)
	beard.CFrame = head.CFrame * CFrame.new(0, -0.34, -0.52)
	beard.Parent = model

	local cap = makePart("CaptainCap", Vector3.new(1.36, 0.34, 1.36), coatCol, Enum.Material.Metal, false)
	cap.CFrame = head.CFrame * CFrame.new(0, 0.56, 0)
	cap.Parent = model
	local crest = makePart("BrassCrest", Vector3.new(0.28, 0.34, 0.94), trimCol, Enum.Material.Metal, false)
	crest.CFrame = cap.CFrame * CFrame.new(0, 0.24, 0.08)
	crest.Parent = model

	local rArm = makePart("Right Arm", Vector3.new(1, 2, 1), coatCol, Enum.Material.Fabric, false)
	rArm.CFrame = baseCF * CFrame.new(1.5, 0.08, 0) * CFrame.Angles(math.rad(-10), 0, math.rad(-6))
	rArm.Parent = model
	local lArm = makePart("Left Arm", Vector3.new(1, 2, 1), coatCol, Enum.Material.Fabric, false)
	lArm.CFrame = baseCF * CFrame.new(-1.5, 0.08, 0) * CFrame.Angles(math.rad(-10), 0, math.rad(6))
	lArm.Parent = model

	for _, ax in { -1.55, 1.55 } do
		local pauldron = makePart("Pauldron", Vector3.new(1.16, 0.36, 1.16), trimCol, Enum.Material.Metal, false)
		pauldron.CFrame = baseCF * CFrame.new(ax, 0.92, 0)
		pauldron.Parent = model
	end

	local rLeg = makePart("Right Leg", Vector3.new(1, 2, 1), pantsCol, Enum.Material.Fabric, true)
	rLeg.CFrame = baseCF * CFrame.new(0.5, -2, 0)
	rLeg.Parent = model
	local lLeg = makePart("Left Leg", Vector3.new(1, 2, 1), pantsCol, Enum.Material.Fabric, true)
	lLeg.CFrame = baseCF * CFrame.new(-0.5, -2, 0)
	lLeg.Parent = model

	local belt = makePart("Belt", Vector3.new(2.08, 0.32, 1.08), Color3.fromRGB(92, 56, 32), Enum.Material.Leather, false)
	belt.CFrame = baseCF * CFrame.new(0, -0.78, 0)
	belt.Parent = model

	local bb = Instance.new("BillboardGui")
	bb.Name = "QuestNpcPlate"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(170, 56)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.MaxDistance = 85
	bb.Parent = head

	local marker = Instance.new("TextLabel")
	marker.Size = UDim2.fromOffset(170, 28)
	marker.BackgroundTransparency = 1
	marker.Font = Enum.Font.Bodoni
	marker.TextSize = 24
	marker.TextColor3 = Color3.fromRGB(255, 220, 74)
	marker.Text = "!"
	marker.Parent = bb
	local mStroke = Instance.new("UIStroke")
	mStroke.Color = Color3.new(0, 0, 0)
	mStroke.Thickness = 2
	mStroke.Parent = marker

	local nLbl = Instance.new("TextLabel")
	nLbl.Position = UDim2.fromOffset(0, 26)
	nLbl.Size = UDim2.fromOffset(170, 24)
	nLbl.BackgroundTransparency = 1
	nLbl.Font = Enum.Font.Bodoni
	nLbl.TextSize = 15
	nLbl.TextColor3 = Color3.fromRGB(238, 244, 255)
	nLbl.Text = spec.displayName .. " (Quest)"
	nLbl.Parent = bb
	local nStroke = Instance.new("UIStroke")
	nStroke.Color = Color3.new(0, 0, 0)
	nStroke.Thickness = 1.6
	nStroke.Parent = nLbl

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = "Talk"
	prompt.ObjectText = spec.displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = torso

	model.PrimaryPart = hrp
	model.Parent = npcFolder
	return model, hrp, prompt
end

local function chooseAvailableQuest(slot: PlayerDataService.SaveSlotData, nowUnix: number): QuestDefs.QuestDef?
	for _, qid in QuestDefs.OrderedIds do
		local def = QuestDefs.Get(qid)
		if def and not slot.quests.active[qid] then
			local prereqOk = (def.prereqQuestId == nil) or ((slot.quests.completed[def.prereqQuestId :: string] or 0) > 0)
			if prereqOk then
				if def.repeatable then
					local readyAt = slot.quests.cooldowns[qid] or 0
					if nowUnix >= readyAt then
						return def
					end
				elseif (slot.quests.completed[qid] or 0) == 0 then
					return def
				end
			end
		end
	end
	return nil
end

local function buildTrackerSnapshot(slot: PlayerDataService.SaveSlotData)
	-- Prioritize Cave Tutorial until completed or skipped!
	if slot.tutorialState == "Pending" then
		return {
			mode = "Tutorial",
			questId = "tutorial_talk",
			title = "Awakening Cave",
			objective = "Talk to Elder-ton ahead",
			progress = 0,
			required = 1,
			guideTarget = "ElderTon",
		}
	elseif slot.tutorialState == "Active" then
		if slot.tutorialStep <= 1 then
			return {
				mode = "Tutorial",
				questId = "tutorial_dummy",
				title = "Elder-ton's Lesson",
				objective = "Exit cave & hit a Training Dummy (Click / R)",
				progress = 0,
				required = 1,
				guideTarget = "TrainingDummy",
			}
		else
			return {
				mode = "Tutorial",
				questId = "tutorial_bram",
				title = "Elder-ton's Lesson",
				objective = "Report to Captain Bram in Havenbrook!",
				progress = 1,
				required = 1,
				guideTarget = "CaptainBram",
			}
		end
	end

	local nowUnix = os.time()
	for _, qid in QuestDefs.OrderedIds do
		local entry = slot.quests.active[qid]
		local def = QuestDefs.Get(qid)
		if entry and def then
			return {
				mode = entry.state,
				questId = qid,
				title = def.title,
				objective = if entry.state == "ReadyToTurnIn"
					then ("Return to " .. WorldZones.QuestNpc.displayName)
					else def.shortObjective,
				progress = entry.progress,
				required = def.requiredAmount,
				guideTarget = if entry.state == "ReadyToTurnIn" then "CaptainBram" else "BanditMeadows",
			}
		end
	end

	local avail = chooseAvailableQuest(slot, nowUnix)
	if avail then
		return {
			mode = "Available",
			questId = avail.id,
			title = avail.title,
			objective = "Talk to " .. WorldZones.QuestNpc.displayName,
			progress = 0,
			required = avail.requiredAmount,
			guideTarget = "CaptainBram",
		}
	end

	return {
		mode = "Cooldown",
		questId = "",
		title = "Havenbrook Safe",
		objective = "Explore Bandit Meadows or upgrade at Cabinet",
		progress = 0,
		required = 0,
		guideTarget = "None",
	}
end

local function pushQuestSnapshot(player: Player, slot: PlayerDataService.SaveSlotData)
	questSync:FireClient(player, "Tracker", buildTrackerSnapshot(slot))
end

export type QuestBannerKind = "Started" | "Updated" | "Completed"

-- Standard Pilgrammed Quest Banner dispatcher: automatically used on every new quest, step progress & completion!
function QuestDialogueService.NotifyQuestBanner(
	player: Player,
	kind: QuestBannerKind,
	title: string,
	subtitle: string?,
	ready: boolean?
)
	local header = if kind == "Started"
		then "Quest Started"
		elseif kind == "Completed" then "Quest Completed"
		else "Quest Updated"
	questSync:FireClient(player, "QuestBanner", {
		kind = kind,
		header = header,
		title = title,
		subtitle = subtitle or "",
		ready = ready == true,
	})
end

local function buildElderTonLessonScreen(stepKey: string, token: number, isFirstTime: boolean): { [string]: any }
	local spk = WorldZones.TutorNpc.displayName
	if stepKey == "intro" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "intro",
			demoAnim = "Idle",
			text = "Ah, adventurer, you've arrived! Come, sit down by the fire, let us begin.",
			choices = {
				{ id = "tutor:step:story", label = "..." },
				{ id = "tutor:skip", label = "I would like to skip the tutorial." },
			},
		}
	elseif stepKey == "story" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "sit_fade",
			demoAnim = "Idle",
			text = "...And that's the story of how I became swordsman of the year. But enough about me. It's about time I taught you how to defend yourself out in the wild.",
			choices = {
				{ id = "tutor:step:block", label = "..." },
				{ id = "tutor:skip", label = "Skip Tutorial" },
			},
		}
	elseif stepKey == "block" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "active",
			demoAnim = "Block",
			practiceKey = "F",
			practiceHint = "Try holding [F] to practice Block!",
			text = "Hold <font color='#FFE066'>[F]</font> to <font color='#FFE066'>Block</font>. Blocking drastically reduces incoming damage from most attacks!",
			choices = {
				{ id = "tutor:step:blockbreak", label = "..." },
				{ id = "tutor:skip", label = "Skip Tutorial" },
			},
		}
	elseif stepKey == "blockbreak" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "active",
			demoAnim = "BlockBreak",
			text = "Careful though! Blocking too many heavy blows will <font color='#FF5E5E'>Block Break</font> your guard — leaving you dizzy and wide open!",
			choices = {
				{ id = "tutor:step:parry", label = "..." },
			},
		}
	elseif stepKey == "parry" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "active",
			demoAnim = "Parry",
			practiceKey = "F",
			practiceHint = "Tap [F] to practice Parry timing!",
			text = "Tap <font color='#FFE066'>[F]</font> right before an attack lands to <font color='#FFE066'>Parry</font>! A clean parry negates ALL damage and staggers your foe!",
			choices = {
				{ id = "tutor:step:roll", label = "..." },
			},
		}
	elseif stepKey == "roll" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "active",
			demoAnim = "Roll",
			practiceKey = "Q",
			practiceHint = "Press [Q] to practice Roll / Dive!",
			text = "Press <font color='#FFE066'>[Q]</font> to <font color='#FFE066'>Roll</font> past unparryable red attacks — or press <font color='#FFE066'>[Q]</font> in mid-air to <font color='#FFE066'>Dive</font> across gaps!",
			choices = {
				{ id = "tutor:step:combat", label = "..." },
			},
		}
	elseif stepKey == "combat" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "active",
			demoAnim = "HeavyCombo",
			practiceKey = "R",
			practiceHint = "Try pressing [Click] or [R] for Heavy!",
			text = "Equip your weapon and <font color='#FFE066'>[Click]</font> for fast M1 combos, or press <font color='#FFE066'>[R]</font> to unleash a guard-crushing <font color='#FFE066'>Heavy Attack</font>!",
			choices = {
				{ id = "tutor:step:town", label = "..." },
			},
		}
	elseif stepKey == "town" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			cutsceneMode = "active",
			demoAnim = "Idle",
			text = "Outside lies <font color='#FFE066'>Cold Trail</font> and <font color='#FFE066'>Havenbrook Village</font>. Use <font color='#FFE066'>Cabinets</font> for gear & skills, <font color='#FFE066'>Mirrors</font> to warp, <font color='#FFE066'>Beds</font> to set spawn, and <font color='#FFE066'>Bankers</font> to guard your Gold!",
			choices = {
				{ id = "tutor:step:confirm", label = "..." },
			},
		}
	end

	-- Final confirmation check (exact O'Myers "Did you understand everything I said?" loop!)
	return {
		sessionToken = token,
		speaker = spk,
		richText = true,
		cutsceneMode = "active",
		demoAnim = "Idle",
		text = "Did you understand everything I said?",
		choices = {
			{ id = "tutor:step:block", label = "No." },
			{ id = if isFirstTime then "tutor:complete_lesson" else "tutor:replay_done", label = "Yes." },
		},
	}
end

local ELDER_VALID_STEPS: { [string]: boolean } = {
	intro = true,
	story = true,
	block = true,
	blockbreak = true,
	parry = true,
	roll = true,
	combat = true,
	town = true,
	confirm = true,
}

local function buildElderTonDialogue(slot: PlayerDataService.SaveSlotData, token: number)
	local spk = WorldZones.TutorNpc.displayName
	if slot.tutorialState == "Pending" then
		return buildElderTonLessonScreen("intro", token, true)
	elseif slot.tutorialState == "Active" then
		return {
			sessionToken = token,
			speaker = spk,
			richText = true,
			demoAnim = "Idle",
			text = "The red barrier is open! Head east down the cave mouth onto <font color='#FFE066'>Cold Trail</font>, glide down to <font color='#FFE066'>Havenbrook Village</font>, and test your swings on a Training Dummy!",
			choices = {
				{ id = "tutor:step:story", label = "Replay Combat Lesson" },
				{ id = "tutor:warp", label = "Fast-Warp to Havenbrook Village" },
				{ id = "close", label = "I'll run through the tunnel!" },
			},
		}
	end
	return {
		sessionToken = token,
		speaker = spk,
		richText = true,
		demoAnim = "Idle",
		text = "Well then, off you go! Head east out of <font color='#FFE066'>Dead Man's Grotto</font> to reach <font color='#FFE066'>Havenbrook Village</font> — spend Skill Points at the Cabinet and store Gold with Teller!",
		choices = {
			{ id = "tutor:step:story", label = "Replay Combat Lesson" },
			{ id = "tutor:warp", label = "Fast-Warp to Havenbrook Village" },
			{ id = "close", label = "I'll head out now!" },
		},
	}
end

local function buildCaptainBramDialogue(slot: PlayerDataService.SaveSlotData, token: number)
	local spk = WorldZones.QuestNpc.displayName .. " — " .. WorldZones.QuestNpc.roleTitle
	local nowUnix = os.time()

	-- Auto-finish active tutorial smoothly when player reports to Captain Bram!
	if slot.tutorialState == "Active" and slot.tutorialStep >= 2 then
		return {
			sessionToken = token,
			speaker = spk,
			text = "Elder-ton sent you, eh? Nice swings on those dummies! Welcome to Havenbrook Village — take this starter pouch and check out the Bandit quest when ready.",
			choices = {
				{ id = "tutor:finish", label = "Claim Tutorial Reward (+40G, +35 EXP)" },
			},
		}
	end

	for _, qid in QuestDefs.OrderedIds do
		local entry = slot.quests.active[qid]
		local def = QuestDefs.Get(qid)
		if entry and def and entry.state == "ReadyToTurnIn" then
			if def.rewardWeaponChoices and #def.rewardWeaponChoices > 0 then
				local choices: { { id: string, label: string } } = {}
				for _, wid in def.rewardWeaponChoices do
					local wSpec = WeaponCatalog.Get(wid)
					local wLabel = if wSpec then wSpec.displayName else wid
					table.insert(choices, {
						id = "turnin:" .. qid .. ":" .. wid,
						label = wLabel,
					})
				end
				table.insert(choices, { id = "close", label = "Later" })
				return {
					sessionToken = token,
					speaker = spk,
					text = string.format(
						"Well fought! Those %d Thieves won't trouble Havenbrook anytime soon. Choose one weapon as your reward (+%dG, +%d EXP) — scouts spotted strange signs in a dark cave nearby, and you'll need proper gear when we investigate it!",
						def.requiredAmount,
						def.goldReward,
						def.expReward
					),
					choices = choices,
				}
			end
			local turnInText = if qid == "patch_den_ceiling"
				then "He bolted our stolen Iron Relic straight onto his own arm AND smashed his way out through the roof?! At least you patched the ceiling before the whole shaft caved in. Take this bounty — and keep that Old Greatsword & Boss Soul sharp!"
				elseif qid == "stolen_iron_relic" then "You actually tore the stolen Iron Relic right off the Bandit King's arm and brought it back? Look how it hums with power in your grip... You can keep it."
				else string.format(
					"Well fought! Those %d Thieves won't trouble Havenbrook anytime soon. Here is your reward!",
					def.requiredAmount
				)
			local claimLabel = if qid == "stolen_iron_relic"
				then string.format("Keep Iron Arm Relic (+%dG, +%d EXP)", def.goldReward, def.expReward)
				else string.format("Claim Reward (+%dG, +%d EXP)", def.goldReward, def.expReward)
			return {
				sessionToken = token,
				speaker = spk,
				text = turnInText,
				choices = {
					{ id = "turnin:" .. qid, label = claimLabel },
					{ id = "close", label = "Later" },
				},
			}
		end
	end

	for _, qid in QuestDefs.OrderedIds do
		local entry = slot.quests.active[qid]
		local def = QuestDefs.Get(qid)
		if entry and def and entry.state == "Active" then
			local activeText = if qid == "stolen_iron_relic"
				then "Head northeast across The Prairie into the Bandit Mine and follow the torchlight down to Bandit King's Den. Bring back our stolen Iron Relic — watch out for whoever's leading them!"
				elseif qid == "patch_den_ceiling" then "That Bandit King left a gaping breach in the den's roof! Interact with the repair timber bundle right beneath the ceiling hole inside Bandit King's Den to patch it up, then report back to me."
				else string.format(
					"Cross the east bridge into Bandit Meadows and defeat %d Thieves (%d/%d done). Tip: store extra Gold with Teller at the Bank!",
					def.requiredAmount,
					entry.progress,
					def.requiredAmount
				)
			return {
				sessionToken = token,
				speaker = spk,
				text = activeText,
				choices = {
					{ id = "close", label = "On my way!" },
				},
			}
		end
	end

	local avail = chooseAvailableQuest(slot, nowUnix)
	if avail then
		local promptText: string
		local acceptLabel: string
		if avail.id == "bandit_trouble" then
			promptText = "Traveler! Bandits have camped east across Havenbrook Bridge. Defeat 5 Thieves and I'll let you pick your first real weapon — Magic Branch, Iron Sword, or Handwraps!"
			acceptLabel = string.format("Accept: %s (%d Thieves -> %dG)", avail.title, avail.requiredAmount, avail.goldReward)
		elseif avail.id == "stolen_iron_relic" then
			promptText = "One more urgent job, traveler. Bandits raided the village vault and dragged an ancient Iron Relic deep into the mines northeast of The Prairie. Head into Bandit King's Den and recover it!"
			acceptLabel = string.format("Accept: %s (+%dG, +%d EXP)", avail.title, avail.goldReward, avail.expReward)
		elseif avail.id == "patch_den_ceiling" then
			promptText = "The Bandit King smashed a massive hole through the cavern ceiling when he fled! Head back into Bandit King's Den, patch the ceiling breach so the mine doesn't collapse, and report back to me."
			acceptLabel = string.format("Accept: %s (+%dG, +%d EXP)", avail.title, avail.goldReward, avail.expReward)
		else
			promptText = "More Thieves wandered back into Bandit Meadows. Ready for another 5-Thief bounty while we track where the Bandit King ran off to?"
			acceptLabel = string.format("Accept: %s (%d Thieves -> %dG)", avail.title, avail.requiredAmount, avail.goldReward)
		end
		return {
			sessionToken = token,
			speaker = spk,
			text = promptText,
			choices = {
				{ id = "accept:" .. avail.id, label = acceptLabel },
				{ id = "close", label = "Not right now" },
			},
		}
	end

	return {
		sessionToken = token,
		speaker = spk,
		text = "Great job keeping Bandit Meadows safe! Upgrade your Skills at the Cabinet or grab new gear from Milo's Shop.",
		choices = {
			{ id = "close", label = "See you soon" },
		},
	}
end

local function closeSession(player: Player)
	local sess = activeSessions[player]
	if not sess then
		return
	end
	activeSessions[player] = nil
	questSync:FireClient(player, "DialogueClose")
end

local function isNearNpc(player: Player, npcId: string, maxDist: number): boolean
	local root = npcRoots[npcId]
	if not (root and root.Parent) then
		return false
	end
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if hum then hum.RootPart else nil
	if not (hum and hrp) or hum.Health <= 0 then
		return false
	end
	return (hrp.Position - root.Position).Magnitude <= maxDist
end

local function buildOutpostNpcDialogue(npcId: string, nodeKey: string, token: number)
	local def = MountainOutpostDialogues[npcId]
	if not def then
		return {
			sessionToken = token,
			speaker = npcId,
			text = "...",
			choices = { { id = "close", label = "Goodbye" } },
		}
	end
	local node = def.nodes[nodeKey] or def.nodes.start
	local choices: { { id: string, label: string } } = {}
	if node then
		for _, ch in node.choices do
			if ch.nextNode and def.nodes[ch.nextNode] then
				table.insert(choices, { id = "npcnode:" .. ch.nextNode, label = ch.label })
			else
				table.insert(choices, { id = "close", label = ch.label })
			end
		end
	end
	if #choices == 0 then
		table.insert(choices, { id = "close", label = "Goodbye" })
	end
	return {
		sessionToken = token,
		speaker = def.displayName .. " — " .. def.roleTitle,
		text = if node then node.text else "...",
		choices = choices,
	}
end

local function sendDialogueScreen(player: Player, npcId: string, screen: { [string]: any })
	screen.npcId = npcId
	local root = npcRoots[npcId]
	if root and root.Parent then
		screen.npcRoot = root
	end
	questSync:FireClient(player, "DialogueScreen", screen)
end

local function openDialogue(player: Player, npcId: string)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end
	local prev = activeSessions[player]
	local nextTok = (if prev then prev.token else 0) + 1
	activeSessions[player] = {
		npcId = npcId,
		token = nextTok,
		lastReqAt = -math.huge,
	}
	local screen = if npcId == WorldZones.TutorNpc.id
		then buildElderTonDialogue(slot, nextTok)
		elseif npcId == WorldZones.QuestNpc.id then buildCaptainBramDialogue(slot, nextTok)
		else buildOutpostNpcDialogue(npcId, "start", nextTok)
	sendDialogueScreen(player, npcId, screen)
end

-- Allow world builders (e.g. MountainBuilder) to bind editable NPCs into the central Dialogue UI & watchdog!
function QuestDialogueService.RegisterDialogueNpc(npcId: string, rootPart: BasePart, prompt: ProximityPrompt)
	npcRoots[npcId] = rootPart
	prompt.Triggered:Connect(function(player: Player)
		if isNearNpc(player, npcId, 18) then
			openDialogue(player, npcId)
		end
	end)
end

-- Called server-side by BanditKingBossService when Boss hits 0% HP and escapes up through the ceiling hole!
function QuestDialogueService.OnBossDefeated(player: Player, bossId: string)
	if bossId ~= "BanditKing" then
		return
	end
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end

	-- 1. If "The Stolen Iron Relic" is active, prompt player to pick up the Boss's fallen Iron Right Arm!
	local relicEntry = slot.quests.active["stolen_iron_relic"]
	if relicEntry then
		relicEntry.progress = 1
		QuestDialogueService.NotifyQuestBanner(
			player,
			"Updated",
			"The Stolen Iron Relic",
			"Pick up the fallen Iron Arm on the arena floor!",
			true
		)
	end

	-- 2. Immediately unlock follow-up quest "Patch the Den Ceiling" (queued cleanly via NotifyQuestBanner!)
	local patchDone = (slot.quests.completed["patch_den_ceiling"] or 0) > 0
	if not patchDone and not slot.quests.active["patch_den_ceiling"] then
		slot.quests.active["patch_den_ceiling"] = {
			state = "Active",
			progress = 0,
		}
		QuestDialogueService.NotifyQuestBanner(
			player,
			"Started",
			"Patch the Den Ceiling",
			"Patch the smashed ceiling hole & report to Captain Bram"
		)
	end

	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
	pushQuestSnapshot(player, slot)
end

-- Called server-side by BanditKingBossService when a player picks up the Bandit King's fallen Iron Right Arm!
function QuestDialogueService.OnIronArmPickedUp(player: Player)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end

	if type(slot.materials) ~= "table" then
		slot.materials = {} :: any
	end
	local mats = slot.materials :: { [string]: number }
	mats["iron_arm_relic"] = (mats["iron_arm_relic"] or 0) + 1
	player:SetAttribute("Mat_IronArmRelic", mats["iron_arm_relic"])

	-- Mark "The Stolen Iron Relic" ReadyToTurnIn so player brings the fallen Iron Arm back to Captain Bram ("You can keep it.")!
	local alreadyDone = (slot.quests.completed["stolen_iron_relic"] or 0) > 0
	if not alreadyDone then
		slot.quests.active["stolen_iron_relic"] = {
			state = "ReadyToTurnIn",
			progress = 1,
		}
		QuestDialogueService.NotifyQuestBanner(
			player,
			"Updated",
			"The Stolen Iron Relic",
			"Return the Iron Arm to Captain Bram!",
			true
		)
	else
		-- If quest was already completed before, grant IronArmRelic directly if player doesn't own it yet
		if not table.find(slot.ownedWeapons, "IronArmRelic") then
			CombatService.GrantWeapon(player, "IronArmRelic")
		end
		QuestDialogueService.NotifyQuestBanner(
			player,
			"Updated",
			"Bandit King's Iron Arm",
			"Iron Arm Relic secured!",
			true
		)
	end

	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
	pushQuestSnapshot(player, slot)
end

local started = false

function QuestDialogueService.Start()
	if started then
		return
	end
	started = true

	local _, elderRoot, elderPrompt = buildElderTonModel()
	npcRoots[WorldZones.TutorNpc.id] = elderRoot
	elderPrompt.Triggered:Connect(function(player: Player)
		if isNearNpc(player, WorldZones.TutorNpc.id, 18) then
			openDialogue(player, WorldZones.TutorNpc.id)
		end
	end)

	local _, bramRoot, bramPrompt = buildCaptainBramModel()
	npcRoots[WorldZones.QuestNpc.id] = bramRoot
	bramPrompt.Triggered:Connect(function(player: Player)
		if isNearNpc(player, WorldZones.QuestNpc.id, 18) then
			openDialogue(player, WorldZones.QuestNpc.id)
		end
	end)

	-- Bind server-authoritative Ceiling Patch Station in Bandit King's Den (follow-up quest `patch_den_ceiling`)!
	local ceilingPrompt = BanditMineBuilder.GetCeilingRepairPrompt()
	if ceilingPrompt then
		ceilingPrompt.Triggered:Connect(function(player: Player)
			local anchor = BanditMineBuilder.GetCeilingRepairAnchor()
			local char = player.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if not (anchor and hrp and hrp:IsA("BasePart")) then
				return
			end
			if (hrp.Position - anchor.Position).Magnitude > 24 then
				return
			end

			BanditMineBuilder.SetCeilingPatched(true)

			-- Advance `patch_den_ceiling` for triggering player & any nearby party member inside the arena!
			for _, p in Players:GetPlayers() do
				local pChar = p.Character
				local pHrp = if pChar then pChar:FindFirstChild("HumanoidRootPart") else nil
				if pHrp and pHrp:IsA("BasePart") and (pHrp.Position - anchor.Position).Magnitude <= 46 then
					if PlayerDataService.CanMutate(p) then
						local pSlot = PlayerDataService.GetActiveSlot(p)
						local qEntry = if pSlot then pSlot.quests.active["patch_den_ceiling"] else nil
						if pSlot and qEntry and qEntry.state == "Active" then
							qEntry.progress = 1
							qEntry.state = "ReadyToTurnIn"
							PlayerDataService.MarkDirty(p)
							PlayerDataService.PushProfileState(p)
							pushQuestSnapshot(p, pSlot)
							QuestDialogueService.NotifyQuestBanner(
								p,
								"Updated",
								"Patch the Den Ceiling",
								"Ceiling patched! Report back to Captain Bram",
								true
							)
						end
					end
				end
			end
		end)
	end

	PlayerDataService.RegisterSlotActivated(function(player: Player, slot: PlayerDataService.SaveSlotData)
		pushQuestSnapshot(player, slot)
	end)

	Players.PlayerRemoving:Connect(function(p: Player)
		activeSessions[p] = nil
	end)

	-- Hitting a Training Dummy advances Elder-ton's active tutorial cleanly!
	DamageService.RegisterDamageDealtHandler(function(targetModel: Model, sourceModel: Model?, _amount: number)
		if targetModel:GetAttribute("IsTestDummy") ~= true or not sourceModel then
			return
		end
		local plr = Players:GetPlayerFromCharacter(sourceModel)
		if not plr then
			return
		end
		local slot = PlayerDataService.GetActiveSlot(plr)
		if slot and slot.tutorialState == "Active" and slot.tutorialStep < 2 then
			slot.tutorialStep = 2
			PlayerDataService.MarkDirty(plr)
			pushQuestSnapshot(plr, slot)
		end
	end)

	-- Track Thief kills toward active Quest objectives (server-only)
	ProgressionService.RegisterEnemyKillObserver(function(player: Player, enemyId: string)
		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			return
		end
		local changed = false
		for qid, entry in slot.quests.active do
			if entry.state ~= "Active" then
				continue
			end
			local def = QuestDefs.Get(qid)
			local matchesEnemy = def ~= nil
				and (def.targetEnemyId == enemyId or (def.targetEnemyId == "Thief" and enemyId == "ArmoredThief"))
			if def and matchesEnemy then
				entry.progress = math.min(def.requiredAmount, entry.progress + 1)
				changed = true
				if entry.progress >= def.requiredAmount then
					entry.state = "ReadyToTurnIn"
				end
			end
		end
		if changed then
			PlayerDataService.MarkDirty(player)
			pushQuestSnapshot(player, slot)
		end
	end)

	dialogueAction.OnServerEvent:Connect(function(player: Player, action: unknown, token: unknown, choiceId: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		if action == "Close" then
			closeSession(player)
			return
		end
		local sess = activeSessions[player]
		if not sess then
			return
		end
		local now = os.clock()
		if (now - sess.lastReqAt) < 0.2 then
			return
		end
		sess.lastReqAt = now

		if action ~= "Select" or typeof(token) ~= "number" or typeof(choiceId) ~= "string" then
			return
		end
		if token ~= sess.token or not isNearNpc(player, sess.npcId, 20) then
			closeSession(player)
			return
		end
		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			closeSession(player)
			return
		end

		if choiceId == "close" then
			closeSession(player)
			return
		end

		-- Multi-node dialogue transitions for editable Mountain Outpost NPCs (MountainOutpostDialogues.luau)
		local prefixNode = "npcnode:"
		if string.sub(choiceId, 1, #prefixNode) == prefixNode then
			local targetNode = string.sub(choiceId, #prefixNode + 1)
			local nextTok = sess.token + 1
			sess.token = nextTok
			local screen = buildOutpostNpcDialogue(sess.npcId, targetNode, nextTok)
			sendDialogueScreen(player, sess.npcId, screen)
			return
		end

		-- Interactive O'Myers Fireside Tutorial lesson steps (server-validated whitelist!)
		local prefixStep = "tutor:step:"
		if string.sub(choiceId, 1, #prefixStep) == prefixStep and sess.npcId == WorldZones.TutorNpc.id then
			local stepKey = string.sub(choiceId, #prefixStep + 1)
			if not ELDER_VALID_STEPS[stepKey] then
				closeSession(player)
				return
			end
			local nextTok = sess.token + 1
			sess.token = nextTok
			local isFirst = slot.tutorialState == "Pending"
			local screen = buildElderTonLessonScreen(stepKey, nextTok, isFirst)
			sendDialogueScreen(player, sess.npcId, screen)
			return
		end

		if (choiceId == "tutor:complete_lesson" or choiceId == "tutor:start") and slot.tutorialState == "Pending" then
			slot.tutorialState = "Active"
			slot.tutorialStep = 1
			player:SetAttribute("TutorialState", "Active")
			PlayerDataService.MarkDirty(player)
			pushQuestSnapshot(player, slot)
			questSync:FireClient(player, "CutsceneFinish", {
				demoAnim = "Wave",
				bannerKind = "Started",
				bannerHeader = "Quest Started",
				bannerTitle = "First Impressions",
				bannerSub = "Exit Dead Man's Grotto & hit a Training Dummy!",
			})
			closeSession(player)
			return
		elseif choiceId == "tutor:replay_done" and sess.npcId == WorldZones.TutorNpc.id then
			questSync:FireClient(player, "CutsceneFinish", {
				demoAnim = "Wave",
			})
			closeSession(player)
			return
		elseif choiceId == "tutor:skip" and slot.tutorialState ~= "Done" then
			slot.tutorialState = "Done"
			slot.tutorialStep = 3
			player:SetAttribute("TutorialState", "Done")
			PlayerDataService.MarkDirty(player)
			questSync:FireClient(player, "CutsceneFinish", {
				demoAnim = "Wave",
				bannerKind = "Completed",
				bannerHeader = "Quest Completed",
				bannerTitle = "First Impressions",
				bannerSub = "Cave Exit Unlocked  •  +40G, +35 EXP",
			})
			closeSession(player)
			pushQuestSnapshot(player, slot)
			ProgressionService.GrantReward(player, 40, 35, "Skipped Tutorial Bonus")
			return
		elseif choiceId == "tutor:warp" and slot.tutorialState ~= "Pending" then
			closeSession(player)
			WorldTravelService.SafeWarpCharacter(player, WorldZones.DefaultSpawnCFrame, true)
			return
		elseif choiceId == "tutor:finish" and slot.tutorialState == "Active" then
			slot.tutorialState = "Done"
			slot.tutorialStep = 3
			player:SetAttribute("TutorialState", "Done")
			PlayerDataService.MarkDirty(player)
			closeSession(player)
			pushQuestSnapshot(player, slot)
			QuestDialogueService.NotifyQuestBanner(player, "Completed", "First Impressions", "+40G  •  +35 EXP")
			ProgressionService.GrantReward(player, 40, 35, "Tutorial Complete")
			return
		end

		local prefixAccept = "accept:"
		if string.sub(choiceId, 1, #prefixAccept) == prefixAccept then
			local qid = string.sub(choiceId, #prefixAccept + 1)
			local def = QuestDefs.Get(qid)
			if not def or slot.quests.active[qid] then
				closeSession(player)
				return
			end
			local avail = chooseAvailableQuest(slot, os.time())
			if not avail or avail.id ~= qid then
				closeSession(player)
				return
			end
			slot.quests.active[qid] = {
				state = "Active",
				progress = 0,
			}
			PlayerDataService.MarkDirty(player)
			pushQuestSnapshot(player, slot)
			QuestDialogueService.NotifyQuestBanner(player, "Started", def.title, def.shortObjective)
			closeSession(player)
			return
		end

		local prefixTurnIn = "turnin:"
		if string.sub(choiceId, 1, #prefixTurnIn) == prefixTurnIn then
			local rest = string.sub(choiceId, #prefixTurnIn + 1)
			local sepIdx = string.find(rest, ":", 1, true)
			local qid = if sepIdx then string.sub(rest, 1, sepIdx - 1) else rest
			local chosenWeaponId: string? = if sepIdx then string.sub(rest, sepIdx + 1) else nil

			local def = QuestDefs.Get(qid)
			local entry = slot.quests.active[qid]
			if not (def and entry and entry.state == "ReadyToTurnIn") then
				closeSession(player)
				return
			end

			-- Strict server whitelist check when quest offers a reward weapon choice
			local chosenWeaponName: string? = nil
			if def.rewardWeaponChoices and #def.rewardWeaponChoices > 0 then
				if not chosenWeaponId or table.find(def.rewardWeaponChoices, chosenWeaponId) == nil then
					closeSession(player)
					return
				end
				local wSpec = WeaponCatalog.Get(chosenWeaponId)
				if not wSpec then
					closeSession(player)
					return
				end
				chosenWeaponName = wSpec.displayName
			end

			-- Atomic turn-in before granting rewards (zero yield, anti-dupe!)
			slot.quests.active[qid] = nil
			slot.quests.completed[qid] = (slot.quests.completed[qid] or 0) + 1
			if def.repeatable and def.cooldownSec > 0 then
				slot.quests.cooldowns[qid] = os.time() + def.cooldownSec
			end

			if chosenWeaponId then
				local granted = CombatService.GrantWeapon(player, chosenWeaponId)
				if not granted and not table.find(slot.ownedWeapons, chosenWeaponId) then
					table.insert(slot.ownedWeapons, chosenWeaponId)
				end
			end

			-- Turning in "The Stolen Iron Relic": Captain Bram lets the player permanently keep the Iron Arm Relic!
			local grantedIronArm = false
			if qid == "stolen_iron_relic" then
				grantedIronArm = true
				local granted = CombatService.GrantWeapon(player, "IronArmRelic")
				if not granted and not table.find(slot.ownedWeapons, "IronArmRelic") then
					table.insert(slot.ownedWeapons, "IronArmRelic")
				end
				local patchDone = (slot.quests.completed["patch_den_ceiling"] or 0) > 0
				if not patchDone and not slot.quests.active["patch_den_ceiling"] then
					slot.quests.active["patch_den_ceiling"] = {
						state = "Active",
						progress = 0,
					}
				end
			end

			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			pushQuestSnapshot(player, slot)

			local rewardSub = if grantedIronArm
				then string.format("\"You can keep it.\"  •  Iron Arm Relic  •  +%dG", def.goldReward)
				elseif chosenWeaponName then string.format("+%dG  •  +%d EXP  •  %s", def.goldReward, def.expReward, chosenWeaponName)
				else string.format("+%dG  •  +%d EXP", def.goldReward, def.expReward)
			QuestDialogueService.NotifyQuestBanner(player, "Completed", def.title, rewardSub)
			ProgressionService.GrantReward(player, def.goldReward, def.expReward, "Quest: " .. def.title)
			if grantedIronArm then
				rewardNotify:FireClient(player, "WeaponDrop", {
					weaponId = "IronArmRelic",
					weaponName = "Iron Arm Relic",
					rarity = "Boss Relic",
				})
			end

			if chosenWeaponName then
				-- Brief story beat hinting at the upcoming dark cave & boss quest
				local nextTok = sess.token + 1
				sess.token = nextTok
				sendDialogueScreen(player, sess.npcId, {
					sessionToken = nextTok,
					speaker = WorldZones.QuestNpc.displayName .. " — " .. WorldZones.QuestNpc.roleTitle,
					text = string.format(
						"Fine choice! Take good care of that %s. Speak with me again right away — bandits stole our village's ancient Iron Relic and dragged it deep into Bandit King's Den!",
						chosenWeaponName
					),
					choices = {
						{ id = "close", label = "I'll be ready!" },
					},
				})
			else
				closeSession(player)
			end
		end
	end)

	-- Watchdog (0.5s): close dialogue if player walks away + prevent Pending players from bypassing Cave Barrier
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < 0.5 then
			return
		end
		acc = 0
		for player, sess in activeSessions do
			if not isNearNpc(player, sess.npcId, 20) then
				closeSession(player)
			end
		end
		for _, plr in Players:GetPlayers() do
			if plr:GetAttribute("TutorialState") == "Pending" then
				local ch = plr.Character
				local hrp = if ch then ch:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") and hrp.Position.X > (WorldZones.CaveBarrierX + 2.5) and hrp.Position.X < -185 then
					plr:SetAttribute("ServerTeleported", true)
					hrp.CFrame = CFrame.new(-230, WorldZones.CaveRoom5FloorY + 2.5, 3) * CFrame.Angles(0, math.rad(90), 0)
					rewardNotify:FireClient(plr, "Quest", { text = "Speak with Elder-ton by the campfire first!" })
				end
			end
		end
	end)
end

return QuestDialogueService
