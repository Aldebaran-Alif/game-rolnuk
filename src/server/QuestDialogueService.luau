--!strict
-- Server-authoritative NPC Dialogue & Quest State Machine (pilgrammed-npc-quests + fwjelaa-tutorial):
--   - Elder-ton (R6 Skeleton with cool Pain-style spiky hair inside Starter Cave):
--     Lets new players choose "Play Tutorial" (interactive Combat/Controls steps) or "Skip Tutorial" (straight to Village + starter bonus).
--   - Captain Bram (Village Watch in Havenbrook Village):
--     Gives starter quest "Bandit Trouble" (5 Thieves -> +150G, +90 EXP) & repeatable "Meadow Bounty".
-- All progress persists inside PlayerDataService active save slot.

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

-- Build Elder-ton: stylized R6 Skeleton Mentor with cool Pain-from-Naruto spiky orange hair & dark cloak!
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

	local boneCol = Color3.fromRGB(194, 188, 176)
	local boneDark = Color3.fromRGB(146, 138, 126)
	local cloakCol = Color3.fromRGB(26, 24, 34)
	local cloakTrim = Color3.fromRGB(168, 42, 48) -- Akatsuki-inspired dark crimson accent
	local hairOrange = Color3.fromRGB(232, 118, 42)
	local hairBright = Color3.fromRGB(246, 146, 66)

	local hrp = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), cloakCol, Enum.Material.SmoothPlastic, false)
	hrp.Transparency = 1
	hrp.CFrame = baseCF
	hrp.Parent = model

	-- Skeletal torso inside high-collar dark cloak
	local torso = makePart("Torso", Vector3.new(1.9, 2.0, 1.0), cloakCol, Enum.Material.Fabric, true)
	torso.CFrame = baseCF
	torso.Parent = model

	-- Visible skeletal ribcage chest bars
	for ry = -0.35, 0.45, 0.36 do
		local rib = makePart("Rib", Vector3.new(1.35, 0.16, 1.06), boneCol, Enum.Material.SmoothPlastic, false)
		rib.CFrame = baseCF * CFrame.new(0, ry, -0.02)
		rib.Parent = model
	end
	local collar = makePart("HighCollar", Vector3.new(2.15, 0.72, 1.24), cloakCol, Enum.Material.Fabric, false)
	collar.CFrame = baseCF * CFrame.new(0, 0.85, 0.08)
	collar.Parent = model
	local collarTrim = makePart("CollarTrim", Vector3.new(2.20, 0.14, 1.28), cloakTrim, Enum.Material.SmoothPlastic, false)
	collarTrim.CFrame = baseCF * CFrame.new(0, 1.18, 0.08)
	collarTrim.Parent = model

	-- Skull head with hollow dark eye sockets + bright piercing purple-white eyes + grin
	local head = makePart("Head", Vector3.new(1.22, 1.22, 1.22), boneCol, Enum.Material.SmoothPlastic, true)
	head.CFrame = baseCF * CFrame.new(0, 1.62, 0)
	head.Parent = model

	for _, ex in { -0.24, 0.24 } do
		local socket = makePart("EyeSocket", Vector3.new(0.28, 0.26, 0.08), Color3.fromRGB(16, 14, 22), Enum.Material.SmoothPlastic, false)
		socket.CFrame = head.CFrame * CFrame.new(ex, 0.08, -0.60)
		socket.Parent = model
		local pupil = makePart("EyeGlow", Vector3.new(0.11, 0.11, 0.06), Color3.fromRGB(198, 174, 255), Enum.Material.Neon, false)
		pupil.CFrame = head.CFrame * CFrame.new(ex, 0.08, -0.63)
		pupil.Parent = model
	end
	local nose = makePart("NoseCavity", Vector3.new(0.12, 0.16, 0.06), Color3.fromRGB(32, 28, 36), Enum.Material.SmoothPlastic, false)
	nose.CFrame = head.CFrame * CFrame.new(0, -0.14, -0.60)
	nose.Parent = model
	local jaw = makePart("JawGrin", Vector3.new(0.68, 0.14, 0.08), Color3.fromRGB(36, 32, 40), Enum.Material.SmoothPlastic, false)
	jaw.CFrame = head.CFrame * CFrame.new(0, -0.38, -0.59)
	jaw.Parent = model

	-- Cool spiky Pain-from-Naruto-style spiky hair crown (layered angled spikes radiating cleanly!)
	local hairBase = makePart("HairCrown", Vector3.new(1.36, 0.36, 1.34), hairOrange, Enum.Material.SmoothPlastic, false)
	hairBase.CFrame = head.CFrame * CFrame.new(0, 0.56, 0.04)
	hairBase.Parent = model

	local spikes: { { size: Vector3, cf: CFrame, bright: boolean } } = {
		{ size = Vector3.new(0.32, 1.05, 0.42), cf = CFrame.new(0, 0.96, -0.05) * CFrame.Angles(math.rad(-14), 0, 0), bright = true },
		{ size = Vector3.new(0.30, 0.96, 0.40), cf = CFrame.new(-0.46, 0.88, -0.10) * CFrame.Angles(math.rad(-12), math.rad(18), math.rad(28)), bright = false },
		{ size = Vector3.new(0.30, 0.96, 0.40), cf = CFrame.new(0.46, 0.88, -0.10) * CFrame.Angles(math.rad(-12), math.rad(-18), math.rad(-28)), bright = false },
		{ size = Vector3.new(0.28, 0.90, 0.38), cf = CFrame.new(-0.62, 0.64, 0.24) * CFrame.Angles(math.rad(16), math.rad(35), math.rad(46)), bright = true },
		{ size = Vector3.new(0.28, 0.90, 0.38), cf = CFrame.new(0.62, 0.64, 0.24) * CFrame.Angles(math.rad(16), math.rad(-35), math.rad(-46)), bright = true },
		{ size = Vector3.new(0.32, 0.94, 0.42), cf = CFrame.new(0, 0.86, 0.44) * CFrame.Angles(math.rad(36), 0, 0), bright = false },
		{ size = Vector3.new(0.26, 0.78, 0.34), cf = CFrame.new(-0.32, 0.72, 0.50) * CFrame.Angles(math.rad(42), math.rad(22), math.rad(18)), bright = true },
		{ size = Vector3.new(0.26, 0.78, 0.34), cf = CFrame.new(0.32, 0.72, 0.50) * CFrame.Angles(math.rad(42), math.rad(-22), math.rad(-18)), bright = true },
		-- Side-front anime bangs framing the skull
		{ size = Vector3.new(0.22, 0.64, 0.26), cf = CFrame.new(-0.56, 0.26, -0.44) * CFrame.Angles(math.rad(-18), math.rad(16), math.rad(14)), bright = false },
		{ size = Vector3.new(0.22, 0.64, 0.26), cf = CFrame.new(0.56, 0.26, -0.44) * CFrame.Angles(math.rad(-18), math.rad(-16), math.rad(-14)), bright = false },
	}
	for i, sp in spikes do
		local w = makeWedge("HairSpike" .. tostring(i), sp.size, if sp.bright then hairBright else hairOrange, Enum.Material.SmoothPlastic)
		w.CFrame = head.CFrame * sp.cf
		w.Parent = model
	end

	-- Skeletal bone arms resting gently toward knees + crossed legs sitting by the campfire!
	local rArm = makePart("Right Arm", Vector3.new(0.84, 1.8, 0.84), cloakCol, Enum.Material.Fabric, false)
	rArm.CFrame = baseCF * CFrame.new(1.36, -0.18, -0.35) * CFrame.Angles(math.rad(28), 0, math.rad(-10))
	rArm.Parent = model
	local rHand = makePart("RightBoneHand", Vector3.new(0.56, 0.44, 0.56), boneCol, Enum.Material.SmoothPlastic, false)
	rHand.CFrame = rArm.CFrame * CFrame.new(0, -0.98, 0)
	rHand.Parent = model

	local lArm = makePart("Left Arm", Vector3.new(0.84, 1.8, 0.84), cloakCol, Enum.Material.Fabric, false)
	lArm.CFrame = baseCF * CFrame.new(-1.36, -0.18, -0.35) * CFrame.Angles(math.rad(28), 0, math.rad(10))
	lArm.Parent = model
	local lHand = makePart("LeftBoneHand", Vector3.new(0.56, 0.44, 0.56), boneCol, Enum.Material.SmoothPlastic, false)
	lHand.CFrame = lArm.CFrame * CFrame.new(0, -0.98, 0)
	lHand.Parent = model

	local rLeg = makePart("Right Leg", Vector3.new(0.68, 1.85, 0.68), boneDark, Enum.Material.SmoothPlastic, true)
	rLeg.CFrame = baseCF * CFrame.new(0.58, -1.45, -0.78) * CFrame.Angles(math.rad(82), math.rad(-26), 0)
	rLeg.Parent = model
	local lLeg = makePart("Left Leg", Vector3.new(0.68, 1.85, 0.68), boneDark, Enum.Material.SmoothPlastic, true)
	lLeg.CFrame = baseCF * CFrame.new(-0.58, -1.45, -0.78) * CFrame.Angles(math.rad(82), math.rad(26), 0)
	lLeg.Parent = model

	-- Overhead Nameplate
	local bb = Instance.new("BillboardGui")
	bb.Name = "TutorNpcPlate"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(180, 56)
	bb.StudsOffset = Vector3.new(0, 2.9, 0)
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
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = torso

	model.PrimaryPart = hrp
	model.Parent = npcFolder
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

local function buildElderTonDialogue(slot: PlayerDataService.SaveSlotData, token: number)
	local spk = WorldZones.TutorNpc.displayName .. " — " .. WorldZones.TutorNpc.roleTitle
	if slot.tutorialState == "Pending" then
		return {
			sessionToken = token,
			speaker = spk,
			text = "Ah, adventurer, you've arrived! Come warm up by the fire. Want a quick combat tutorial once you head out to Havenbrook Village, or skip straight ahead?",
			choices = {
				{ id = "tutor:start", label = "Yes, teach me the basics! (Tutorial)" },
				{ id = "tutor:skip", label = "Skip Tutorial (Open Cave Exit)" },
			},
		}
	elseif slot.tutorialState == "Active" then
		return {
			sessionToken = token,
			speaker = spk,
			text = "The red barrier is open! Follow the stone exit tunnel east across Sunlit Prairie into Havenbrook Village and hit a Training Dummy. Controls: Click = Attack, R = Heavy, F = Block/Parry, Q = Roll/Dive.",
			choices = {
				{ id = "tutor:warp", label = "Fast-Warp to Havenbrook Village" },
				{ id = "close", label = "I'll run through the tunnel!" },
			},
		}
	end
	return {
		sessionToken = token,
		speaker = spk,
		text = "Well then, off you go! Head east down the cave exit tunnel across Sunlit Prairie to reach Havenbrook Village — spend Skill Points at the Cabinet and store Gold with Teller!",
		choices = {
			{ id = "tutor:warp", label = "Fast-Warp to Havenbrook Village" },
			{ id = "close", label = "I'll run out the cave!" },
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

		if choiceId == "tutor:start" and slot.tutorialState == "Pending" then
			slot.tutorialState = "Active"
			slot.tutorialStep = 1
			player:SetAttribute("TutorialState", "Active")
			PlayerDataService.MarkDirty(player)
			pushQuestSnapshot(player, slot)
			rewardNotify:FireClient(player, "Quest", { text = "Cave Exit Unlocked! Run east down the tunnel into Havenbrook Village!" })
			closeSession(player)
			return
		elseif choiceId == "tutor:skip" and slot.tutorialState ~= "Done" then
			slot.tutorialState = "Done"
			slot.tutorialStep = 3
			player:SetAttribute("TutorialState", "Done")
			PlayerDataService.MarkDirty(player)
			closeSession(player)
			pushQuestSnapshot(player, slot)
			ProgressionService.GrantReward(player, 40, 35, "Skipped Tutorial Bonus")
			rewardNotify:FireClient(player, "Quest", { text = "Cave Exit Unlocked! Follow the tunnel out to Havenbrook Village!" })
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
