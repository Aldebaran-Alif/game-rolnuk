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
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local WorldTravelService = require(script.Parent:WaitForChild("WorldTravelService"))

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

-- Build Elder-ton: Classic Roblox Skeleton (exposed ribcage, spine, pelvis, skull grin)
-- crowned with vibrant Orange Spiky Hair ("rambut oren jigrak"), rigged with live R6 Motor6D joints
-- + hidden Demo Sword for live O'Myers fireside combat demonstrations!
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

local function buildElderTonModel(): (Model, BasePart, ProximityPrompt)
	local npcFolder = getNpcFolder()
	local old = npcFolder:FindFirstChild("ElderTon")
	if old then
		old:Destroy()
	end

	local spec = WorldZones.TutorNpc
	local baseCF = CFrame.new(spec.position) * CFrame.Angles(0, math.rad(spec.yawDeg), 0)

	local model = Instance.new("Model")
	model.Name = "ElderTon"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local boneIvory = Color3.fromRGB(228, 222, 208)
	local boneMid = Color3.fromRGB(196, 188, 174)
	local boneDark = Color3.fromRGB(154, 146, 134)
	local socketCol = Color3.fromRGB(18, 16, 22)
	local hairOrange = Color3.fromRGB(238, 114, 28)
	local hairBright = Color3.fromRGB(255, 152, 52)
	local hairDeep = Color3.fromRGB(198, 78, 18)

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), boneMid, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.CFrame = baseCF
	hrp.Parent = model

	-- Invisible structural R6 limb hubs connected via real Motor6Ds so the client drives smooth 60fps poses!
	local function makeBoneHub(name: string, size: Vector3, cf: CFrame): Part
		local p = makePart(name, size, boneIvory, Enum.Material.SmoothPlastic, false)
		p.Anchored = false
		p.Massless = true
		p.Transparency = 1
		p.CFrame = cf
		p.Parent = model
		return p
	end

	local torso = makeBoneHub("Torso", Vector3.new(2.0, 2.0, 1.0), baseCF)
	local head = makeBoneHub("Head", Vector3.new(1.24, 1.24, 1.24), baseCF * CFrame.new(0, 1.62, 0))
	local rArm = makeBoneHub("Right Arm", Vector3.new(0.75, 1.85, 0.75), baseCF * CFrame.new(1.32, 0, 0))
	local lArm = makeBoneHub("Left Arm", Vector3.new(0.75, 1.85, 0.75), baseCF * CFrame.new(-1.32, 0, 0))
	local rLeg = makeBoneHub("Right Leg", Vector3.new(0.72, 1.85, 0.72), baseCF * CFrame.new(0.54, -1.9, 0))
	local lLeg = makeBoneHub("Left Leg", Vector3.new(0.72, 1.85, 0.72), baseCF * CFrame.new(-0.54, -1.9, 0))

	-- Real R6 Motor6D rig (standard pivot positions so poses match R6 movement/combat!)
	makeMotor("RootJoint", hrp, torso, CFrame.new(0, 0, 0), CFrame.new(0, 0, 0))
	makeMotor("Neck", torso, head, CFrame.new(0, 1.0, 0), CFrame.new(0, -0.62, 0))
	makeMotor("Right Shoulder", torso, rArm, CFrame.new(1.18, 0.72, 0), CFrame.new(0, 0.72, 0))
	makeMotor("Left Shoulder", torso, lArm, CFrame.new(-1.18, 0.72, 0), CFrame.new(0, 0.72, 0))
	makeMotor("Right Hip", torso, rLeg, CFrame.new(0.54, -0.94, 0), CFrame.new(0, 0.88, 0))
	makeMotor("Left Hip", torso, lLeg, CFrame.new(-0.54, -0.94, 0), CFrame.new(0, 0.88, 0))

	-- CLASSIC ROBLOX SKELETON TORSO (Exposed hollow ribcage, spine, clavicle & pelvis — NO cloak!)
	weldTo(torso, makePart("SpineShaft", Vector3.new(0.38, 1.86, 0.36), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0, 0.14))
	for _, vy in { -0.58, -0.26, 0.06, 0.38, 0.68 } do
		weldTo(torso, makePart("Vertebra", Vector3.new(0.48, 0.16, 0.44), boneDark, Enum.Material.SmoothPlastic, false), CFrame.new(0, vy, 0.16))
	end
	-- Collarbone & Sternum
	weldTo(torso, makePart("Clavicle", Vector3.new(1.78, 0.24, 0.34), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.80, -0.02))
	weldTo(torso, makePart("Sternum", Vector3.new(0.34, 1.02, 0.20), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.24, -0.44))
	-- 4 pairs of classic hollow curved ribs (front, sides & back bars with crisp visible gaps between ribs!)
	local ribYs = { 0.56, 0.30, 0.04, -0.22 }
	local ribWidths = { 1.62, 1.56, 1.44, 1.24 }
	for idx, ry in ribYs do
		local rw = ribWidths[idx]
		local halfW = rw * 0.5
		-- Front rib bar (split left/right slightly around sternum for authentic skeleton silhouette)
		weldTo(torso, makePart("RibFrontL" .. tostring(idx), Vector3.new(halfW - 0.12, 0.15, 0.18), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(-(halfW * 0.5 + 0.06), ry, -0.42))
		weldTo(torso, makePart("RibFrontR" .. tostring(idx), Vector3.new(halfW - 0.12, 0.15, 0.18), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(halfW * 0.5 + 0.06, ry, -0.42))
		-- Side wrap-around ribs
		weldTo(torso, makePart("RibSideL" .. tostring(idx), Vector3.new(0.18, 0.15, 0.72), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(-halfW, ry, -0.08))
		weldTo(torso, makePart("RibSideR" .. tostring(idx), Vector3.new(0.18, 0.15, 0.72), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(halfW, ry, -0.08))
		-- Back ribs connecting into spine
		weldTo(torso, makePart("RibBack" .. tostring(idx), Vector3.new(rw, 0.14, 0.18), boneDark, Enum.Material.SmoothPlastic, false), CFrame.new(0, ry, 0.28))
	end
	-- Skeletal Pelvis / Hip Bowl
	weldTo(torso, makePart("PelvisMain", Vector3.new(1.54, 0.36, 0.62), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.82, -0.02))
	weldTo(torso, makePart("PelvisCenter", Vector3.new(0.58, 0.44, 0.66), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.92, -0.02))
	weldTo(torso, makePart("PelvisNotchL", Vector3.new(0.32, 0.20, 0.68), socketCol, Enum.Material.SmoothPlastic, false), CFrame.new(-0.46, -0.86, -0.02))
	weldTo(torso, makePart("PelvisNotchR", Vector3.new(0.32, 0.20, 0.68), socketCol, Enum.Material.SmoothPlastic, false), CFrame.new(0.46, -0.86, -0.02))

	-- CLASSIC ROBLOX SKULL HEAD + VIBRANT ORANGE SPIKY HAIR ("rambut oren jigrak")
	weldTo(head, makePart("SkullCranium", Vector3.new(1.22, 0.94, 1.20), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.12, 0))
	weldTo(head, makePart("SkullJaw", Vector3.new(0.92, 0.40, 0.96), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.44, -0.08))
	weldTo(head, makePart("SkullCheekL", Vector3.new(0.22, 0.24, 0.30), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(-0.56, -0.18, -0.34))
	weldTo(head, makePart("SkullCheekR", Vector3.new(0.22, 0.24, 0.30), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0.56, -0.18, -0.34))
	-- Classic hollow black eye sockets + subtle warm amber pinpoint glint
	for _, ex in { -0.26, 0.26 } do
		weldTo(head, makePart("EyeSocket", Vector3.new(0.32, 0.30, 0.12), socketCol, Enum.Material.SmoothPlastic, false), CFrame.new(ex, 0.10, -0.57))
		weldTo(head, makePart("EyeGlint", Vector3.new(0.09, 0.09, 0.06), Color3.fromRGB(255, 224, 168), Enum.Material.Neon, false), CFrame.new(ex, 0.12, -0.62))
	end
	-- Classic skeleton nose cavity & vertical-slotted bony teeth grin
	weldTo(head, makePart("NoseCavity", Vector3.new(0.16, 0.20, 0.10), socketCol, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.14, -0.58))
	weldTo(head, makePart("JawGrinBack", Vector3.new(0.74, 0.18, 0.08), socketCol, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.44, -0.54))
	for _, tx in { -0.24, -0.08, 0.08, 0.24 } do
		weldTo(head, makePart("Tooth", Vector3.new(0.08, 0.20, 0.10), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(tx, -0.44, -0.55))
	end

	-- Bold Orange Spiky Hair ("rambut oren jigrak") welded straight to Head so spikes bounce on nods & swings!
	weldTo(head, makePart("HairCrownBase", Vector3.new(1.38, 0.34, 1.34), hairDeep, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.56, 0.04))
	local spikes: { { size: Vector3, cf: CFrame, col: Color3 } } = {
		-- Tall center & front-upturned jigrak spikes
		{ size = Vector3.new(0.36, 1.18, 0.46), cf = CFrame.new(0, 1.04, -0.10) * CFrame.Angles(math.rad(-18), 0, 0), col = hairBright },
		{ size = Vector3.new(0.30, 1.04, 0.42), cf = CFrame.new(-0.34, 0.98, -0.26) * CFrame.Angles(math.rad(-26), math.rad(16), math.rad(20)), col = hairOrange },
		{ size = Vector3.new(0.30, 1.04, 0.42), cf = CFrame.new(0.34, 0.98, -0.26) * CFrame.Angles(math.rad(-26), math.rad(-16), math.rad(-20)), col = hairOrange },
		-- Side spiky flare
		{ size = Vector3.new(0.32, 1.02, 0.42), cf = CFrame.new(-0.56, 0.88, 0.02) * CFrame.Angles(math.rad(-6), math.rad(24), math.rad(36)), col = hairBright },
		{ size = Vector3.new(0.32, 1.02, 0.42), cf = CFrame.new(0.56, 0.88, 0.02) * CFrame.Angles(math.rad(-6), math.rad(-24), math.rad(-36)), col = hairBright },
		{ size = Vector3.new(0.30, 0.94, 0.40), cf = CFrame.new(-0.68, 0.64, 0.28) * CFrame.Angles(math.rad(18), math.rad(38), math.rad(52)), col = hairOrange },
		{ size = Vector3.new(0.30, 0.94, 0.40), cf = CFrame.new(0.68, 0.64, 0.28) * CFrame.Angles(math.rad(18), math.rad(-38), math.rad(-52)), col = hairOrange },
		-- Back wild spiky silhouette
		{ size = Vector3.new(0.36, 1.06, 0.46), cf = CFrame.new(0, 0.92, 0.44) * CFrame.Angles(math.rad(38), 0, 0), col = hairOrange },
		{ size = Vector3.new(0.28, 0.88, 0.38), cf = CFrame.new(-0.38, 0.78, 0.54) * CFrame.Angles(math.rad(46), math.rad(24), math.rad(22)), col = hairBright },
		{ size = Vector3.new(0.28, 0.88, 0.38), cf = CFrame.new(0.38, 0.78, 0.54) * CFrame.Angles(math.rad(46), math.rad(-24), math.rad(-22)), col = hairBright },
		-- Front temple bangs framing the skull
		{ size = Vector3.new(0.24, 0.66, 0.28), cf = CFrame.new(-0.58, 0.30, -0.42) * CFrame.Angles(math.rad(-22), math.rad(18), math.rad(16)), col = hairDeep },
		{ size = Vector3.new(0.24, 0.66, 0.28), cf = CFrame.new(0.58, 0.30, -0.42) * CFrame.Angles(math.rad(-22), math.rad(-18), math.rad(-16)), col = hairDeep },
	}
	for i, sp in spikes do
		local w = makeWedge("HairSpike" .. tostring(i), sp.size, sp.col, Enum.Material.SmoothPlastic)
		weldTo(head, w, sp.cf)
	end

	-- CLASSIC SKELETAL ARMS (Slender bone shafts + knuckle joints!)
	local function buildBoneArm(hub: BasePart, prefix: string)
		weldTo(hub, makePart(prefix .. "ShoulderBall", Vector3.new(0.46, 0.44, 0.46), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.68, 0))
		weldTo(hub, makePart(prefix .. "Humerus", Vector3.new(0.28, 0.74, 0.28), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.30, 0))
		weldTo(hub, makePart(prefix .. "Elbow", Vector3.new(0.38, 0.32, 0.38), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.06, 0))
		weldTo(hub, makePart(prefix .. "Forearm", Vector3.new(0.26, 0.72, 0.32), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.42, 0))
		weldTo(hub, makePart(prefix .. "Hand", Vector3.new(0.44, 0.32, 0.44), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.84, 0))
	end
	buildBoneArm(rArm, "R_")
	buildBoneArm(lArm, "L_")

	-- CLASSIC SKELETAL LEGS (Femur, kneecap, tibia & bony foot!)
	local function buildBoneLeg(hub: BasePart, prefix: string)
		weldTo(hub, makePart(prefix .. "HipBall", Vector3.new(0.46, 0.42, 0.46), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.68, 0))
		weldTo(hub, makePart(prefix .. "Femur", Vector3.new(0.32, 0.78, 0.32), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, 0.28, 0))
		weldTo(hub, makePart(prefix .. "Knee", Vector3.new(0.42, 0.34, 0.42), boneDark, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.10, -0.03))
		weldTo(hub, makePart(prefix .. "Tibia", Vector3.new(0.28, 0.76, 0.28), boneIvory, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.48, 0))
		weldTo(hub, makePart(prefix .. "Foot", Vector3.new(0.46, 0.24, 0.68), boneMid, Enum.Material.SmoothPlastic, false), CFrame.new(0, -0.86, -0.14))
	end
	buildBoneLeg(rLeg, "R_")
	buildBoneLeg(lLeg, "L_")

	-- Toggleable Demo Sword welded to Right Hand (invisible until M1 / Heavy Attack demo!)
	local swordParts: { { name: string, size: Vector3, col: Color3, mat: Enum.Material, cf: CFrame } } = {
		{ name = "DemoSword_Grip", size = Vector3.new(0.22, 0.22, 0.95), col = Color3.fromRGB(72, 46, 28), mat = Enum.Material.Leather, cf = CFrame.new(0, -0.88, -0.15) },
		{ name = "DemoSword_Pommel", size = Vector3.new(0.32, 0.32, 0.26), col = Color3.fromRGB(204, 166, 72), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.88, 0.38) },
		{ name = "DemoSword_Guard", size = Vector3.new(1.18, 0.24, 0.26), col = Color3.fromRGB(142, 134, 126), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.88, -0.66) },
		{ name = "DemoSword_Blade", size = Vector3.new(0.38, 0.12, 3.75), col = Color3.fromRGB(234, 240, 248), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.88, -2.62) },
		{ name = "DemoSword_Tip", size = Vector3.new(0.24, 0.10, 0.62), col = Color3.fromRGB(246, 250, 255), mat = Enum.Material.Metal, cf = CFrame.new(0, -0.88, -4.74) },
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
			return {
				sessionToken = token,
				speaker = spk,
				text = string.format(
					"Well fought! Those %d Thieves won't trouble Havenbrook anytime soon. Here is your reward!",
					def.requiredAmount
				),
				choices = {
					{ id = "turnin:" .. qid, label = string.format("Claim Reward (+%dG, +%d EXP)", def.goldReward, def.expReward) },
					{ id = "close", label = "Later" },
				},
			}
		end
	end

	for _, qid in QuestDefs.OrderedIds do
		local entry = slot.quests.active[qid]
		local def = QuestDefs.Get(qid)
		if entry and def and entry.state == "Active" then
			return {
				sessionToken = token,
				speaker = spk,
				text = string.format(
					"Cross the east bridge into Bandit Meadows and defeat %d Thieves (%d/%d done). Tip: store extra Gold with Teller at the Bank!",
					def.requiredAmount,
					entry.progress,
					def.requiredAmount
				),
				choices = {
					{ id = "close", label = "On my way!" },
				},
			}
		end
	end

	local avail = chooseAvailableQuest(slot, nowUnix)
	if avail then
		local promptText = if avail.id == "bandit_trouble"
			then "Traveler! Bandits have camped east across Havenbrook Bridge. Help me clear out 5 Thieves — they drop Gold, EXP, and even their own weapons!"
			else "More Thieves wandered back into Bandit Meadows. Ready for another 5-Thief bounty?"
		return {
			sessionToken = token,
			speaker = spk,
			text = promptText,
			choices = {
				{ id = "accept:" .. avail.id, label = string.format("Accept: %s (%d Thieves -> %dG)", avail.title, avail.requiredAmount, avail.goldReward) },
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
	questSync:FireClient(player, "DialogueScreen", screen)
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
			rewardNotify:FireClient(plr, "Quest", { text = "Nice hit! Now talk to Captain Bram in Havenbrook!" })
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
			if def and def.targetEnemyId == enemyId then
				entry.progress = math.min(def.requiredAmount, entry.progress + 1)
				changed = true
				if entry.progress >= def.requiredAmount then
					entry.state = "ReadyToTurnIn"
					rewardNotify:FireClient(player, "Quest", {
						text = "Quest Ready! Return to " .. WorldZones.QuestNpc.displayName .. "!",
					})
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
			questSync:FireClient(player, "DialogueScreen", screen)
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
			questSync:FireClient(player, "DialogueScreen", screen)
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
				bannerHeader = "Quest Start",
				bannerTitle = "First Impressions",
				bannerSub = "Exit Dead Man's Grotto & practice in Havenbrook Village!",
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
				bannerHeader = "Quest Start",
				bannerTitle = "First Impressions",
				bannerSub = "Cave Exit Unlocked — Head to Havenbrook Village!",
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
			rewardNotify:FireClient(player, "Quest", {
				text = "Quest Started: " .. def.title .. " (" .. tostring(def.requiredAmount) .. " Thieves)",
			})
			closeSession(player)
			return
		end

		local prefixTurnIn = "turnin:"
		if string.sub(choiceId, 1, #prefixTurnIn) == prefixTurnIn then
			local qid = string.sub(choiceId, #prefixTurnIn + 1)
			local def = QuestDefs.Get(qid)
			local entry = slot.quests.active[qid]
			if not (def and entry and entry.state == "ReadyToTurnIn") then
				closeSession(player)
				return
			end
			-- Atomic turn-in before granting rewards (zero yield, anti-dupe!)
			slot.quests.active[qid] = nil
			slot.quests.completed[qid] = (slot.quests.completed[qid] or 0) + 1
			if def.repeatable and def.cooldownSec > 0 then
				slot.quests.cooldowns[qid] = os.time() + def.cooldownSec
			end
			PlayerDataService.MarkDirty(player)
			closeSession(player)
			pushQuestSnapshot(player, slot)
			ProgressionService.GrantReward(player, def.goldReward, def.expReward, "Quest: " .. def.title)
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
