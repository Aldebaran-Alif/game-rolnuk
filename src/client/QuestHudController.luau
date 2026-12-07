--!strict
-- Client Quest Tracker HUD + Ground Waypoint Guide Beam + Pilgrammed Typewriter Dialogue UI.
-- Follows pilgrammed-npc-quests & fwjelaa-tutorial:
--   - Typewriter uses MaxVisibleGraphemes (never string.sub), tap-to-finish before choosing
--   - Respects GuiService.ReducedMotionEnabled
--   - Rebuilds Ground Waypoint Beam on CharacterAdded so kids always see where to go!

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local LocalPlayer = Players.LocalPlayer
local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local PILGRAMMED_ITALIC = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Italic)

local QuestHudController = {}

type TrackerState = {
	mode: string,
	questId: string,
	title: string,
	objective: string,
	progress: number,
	required: number,
	guideTarget: string?,
}

local started = false

function QuestHudController.Start()
	if started then
		return
	end
	started = true

	local dialogueAction = Net.WaitForDialogueActionEvent()
	local questSync = Net.WaitForQuestSyncEvent()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local old = playerGui:FindFirstChild("PilgrammedQuestGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedQuestGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	-- 1. Compact Pilgrammed Quest Tracker (Top-Right safe area)
	local tracker = Instance.new("Frame")
	tracker.Name = "QuestTracker"
	tracker.AnchorPoint = Vector2.new(1, 0)
	tracker.Position = UDim2.new(1, -14, 0, 14)
	tracker.Size = UDim2.fromOffset(236, 74)
	tracker.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
	tracker.BackgroundTransparency = 0.16
	tracker.BorderSizePixel = 0
	tracker.Active = false
	tracker.Parent = gui

	local trackerScale = Instance.new("UIScale")
	trackerScale.Scale = 1
	trackerScale.Parent = tracker
	local function updateTrackerScale()
		local cam = workspace.CurrentCamera
		if cam then
			local userScale = math.clamp((LocalPlayer:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.40)
			trackerScale.Scale = math.clamp((cam.ViewportSize.Y / 1080) * userScale, 0.68, 1.38)
		end
	end
	updateTrackerScale()
	LocalPlayer:GetAttributeChangedSignal("SettingHudScale"):Connect(updateTrackerScale)
	local qCam = workspace.CurrentCamera
	if qCam then
		qCam:GetPropertyChangedSignal("ViewportSize"):Connect(updateTrackerScale)
	end

	local tRim = Instance.new("UIStroke")
	tRim.Color = Color3.fromRGB(224, 204, 142)
	tRim.Thickness = 1.6
	tRim.Transparency = 0.16
	tRim.Parent = tracker

	local tTitle = Instance.new("TextLabel")
	tTitle.Position = UDim2.fromOffset(10, 6)
	tTitle.Size = UDim2.new(1, -20, 0, 20)
	tTitle.BackgroundTransparency = 1
	tTitle.FontFace = PILGRAMMED_FONT
	tTitle.TextSize = 14
	tTitle.TextXAlignment = Enum.TextXAlignment.Left
	tTitle.TextColor3 = Color3.fromRGB(255, 226, 118)
	tTitle.Text = "Quest: Bandit Trouble"
	tTitle.Active = false
	tTitle.Parent = tracker

	local tObj = Instance.new("TextLabel")
	tObj.Position = UDim2.fromOffset(10, 26)
	tObj.Size = UDim2.new(1, -20, 0, 18)
	tObj.BackgroundTransparency = 1
	tObj.FontFace = PILGRAMMED_FONT
	tObj.TextSize = 12
	tObj.TextXAlignment = Enum.TextXAlignment.Left
	tObj.TextColor3 = Color3.fromRGB(238, 240, 246)
	tObj.Text = "Talk to Captain Bram"
	tObj.Active = false
	tObj.Parent = tracker

	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.fromOffset(10, 50)
	barBg.Size = UDim2.new(1, -20, 0, 14)
	barBg.BackgroundColor3 = Color3.fromRGB(28, 24, 34)
	barBg.BorderSizePixel = 0
	barBg.Active = false
	barBg.Parent = tracker

	local barRim = Instance.new("UIStroke")
	barRim.Color = Color3.new(0, 0, 0)
	barRim.Thickness = 1.3
	barRim.Parent = barBg

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Color3.fromRGB(246, 198, 72)
	barFill.BorderSizePixel = 0
	barFill.Active = false
	barFill.Parent = barBg

	local barText = Instance.new("TextLabel")
	barText.Size = UDim2.fromScale(1, 1)
	barText.BackgroundTransparency = 1
	barText.FontFace = PILGRAMMED_FONT
	barText.TextSize = 10
	barText.TextColor3 = Color3.new(1, 1, 1)
	barText.Text = "0 / 5"
	barText.ZIndex = 2
	barText.Active = false
	barText.Parent = barBg

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.new(0, 0, 0)
	bStroke.Thickness = 1.2
	bStroke.Parent = barText

	-- 2. Pilgrammed Ink-Cloud NPC Dialogue Modal (#0E0D10, italicized serif speaker, crisp choices)
	local dlgFrame = Instance.new("Frame")
	dlgFrame.Name = "DialogueBox"
	dlgFrame.AnchorPoint = Vector2.new(0.5, 1)
	dlgFrame.Position = UDim2.new(0.5, 0, 1, -138)
	dlgFrame.Size = UDim2.fromOffset(560, 186)
	dlgFrame.BackgroundColor3 = Color3.fromRGB(14, 13, 16)
	dlgFrame.BackgroundTransparency = 0.04
	dlgFrame.BorderSizePixel = 0
	dlgFrame.Visible = false
	dlgFrame.ZIndex = 12
	dlgFrame.Parent = gui

	local dRim = Instance.new("UIStroke")
	dRim.Color = Color3.fromRGB(238, 236, 242)
	dRim.Thickness = 2.0
	dRim.Parent = dlgFrame

	local innerInk = Instance.new("Frame")
	innerInk.Position = UDim2.fromOffset(4, 4)
	innerInk.Size = UDim2.new(1, -8, 1, -8)
	innerInk.BackgroundTransparency = 1
	innerInk.Active = false
	innerInk.ZIndex = 12
	innerInk.Parent = dlgFrame
	local innerRim = Instance.new("UIStroke")
	innerRim.Color = Color3.fromRGB(82, 76, 94)
	innerRim.Thickness = 1.1
	innerRim.Parent = innerInk

	local speakerLbl = Instance.new("TextLabel")
	speakerLbl.Position = UDim2.fromOffset(16, 10)
	speakerLbl.Size = UDim2.new(1, -32, 0, 24)
	speakerLbl.BackgroundTransparency = 1
	speakerLbl.FontFace = PILGRAMMED_ITALIC
	speakerLbl.TextSize = 17
	speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
	speakerLbl.TextColor3 = Color3.fromRGB(255, 226, 124)
	speakerLbl.Text = "Elder-ton"
	speakerLbl.ZIndex = 13
	speakerLbl.Parent = dlgFrame

	local bodyBtn = Instance.new("TextButton")
	bodyBtn.Position = UDim2.fromOffset(14, 36)
	bodyBtn.Size = UDim2.new(1, -28, 0, 60)
	bodyBtn.BackgroundTransparency = 1
	bodyBtn.FontFace = PILGRAMMED_FONT
	bodyBtn.TextSize = 14
	bodyBtn.TextXAlignment = Enum.TextXAlignment.Left
	bodyBtn.TextYAlignment = Enum.TextYAlignment.Top
	bodyBtn.TextWrapped = true
	bodyBtn.TextColor3 = Color3.fromRGB(242, 244, 250)
	bodyBtn.Text = ""
	bodyBtn.AutoButtonColor = false
	bodyBtn.ZIndex = 13
	bodyBtn.Parent = dlgFrame

	local choicesBox = Instance.new("Frame")
	choicesBox.Position = UDim2.fromOffset(14, 102)
	choicesBox.Size = UDim2.new(1, -28, 0, 64)
	choicesBox.BackgroundTransparency = 1
	choicesBox.ZIndex = 13
	choicesBox.Parent = dlgFrame

	local cLayout = Instance.new("UIListLayout")
	cLayout.FillDirection = Enum.FillDirection.Horizontal
	cLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	cLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cLayout.Padding = UDim.new(0, 10)
	cLayout.Parent = choicesBox

	-- Typewriter state (MaxVisibleGraphemes, tap-to-finish before choosing)
	local typingDone = true
	local typeToken = 0
	local currentToken = 0

	local function revealChoices(ready: boolean)
		for _, ch in choicesBox:GetChildren() do
			if ch:IsA("TextButton") then
				ch.Visible = ready
			end
		end
	end

	local function finishTyping()
		if typingDone then
			return
		end
		typeToken += 1
		typingDone = true
		bodyBtn.MaxVisibleGraphemes = -1
		revealChoices(true)
	end

	bodyBtn.Activated:Connect(finishTyping)

	local function showDialogue(screenData: { [string]: any })
		currentToken = screenData.sessionToken or 0
		speakerLbl.Text = tostring(screenData.speaker or "NPC")
		local fullText = tostring(screenData.text or "")
		bodyBtn.Text = fullText

		for _, ch in choicesBox:GetChildren() do
			if ch:IsA("TextButton") then
				ch:Destroy()
			end
		end

		local choices = screenData.choices :: { { id: string, label: string } }?
		if choices then
			local btnW = if #choices == 1 then 340 else 258
			for idx, c in choices do
				local btn = Instance.new("TextButton")
				btn.LayoutOrder = idx
				btn.Size = UDim2.fromOffset(btnW, 44)
				btn.BackgroundColor3 = if idx == 1 then Color3.fromRGB(40, 58, 42) else Color3.fromRGB(30, 28, 40)
				btn.BorderSizePixel = 0
				btn.FontFace = PILGRAMMED_FONT
				btn.TextSize = 13
				btn.TextWrapped = true
				btn.TextColor3 = Color3.new(1, 1, 1)
				btn.Text = c.label
				btn.Visible = false
				btn.ZIndex = 14
				btn.Parent = choicesBox

				local st = Instance.new("UIStroke")
				st.Color = if idx == 1 then Color3.fromRGB(168, 240, 148) else Color3.fromRGB(174, 174, 190)
				st.Thickness = 1.4
				st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				st.Parent = btn

				btn.Activated:Connect(function()
					if not typingDone then
						finishTyping()
						return
					end
					dialogueAction:FireServer("Select", currentToken, c.id)
				end)
			end
		end

		dlgFrame.Visible = true
		LocalPlayer:SetAttribute("MenuModalOpen", true)
		local reduced = GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
		if reduced then
			typingDone = true
			bodyBtn.MaxVisibleGraphemes = -1
			revealChoices(true)
		else
			typeToken += 1
			local myTok = typeToken
			typingDone = false
			bodyBtn.MaxVisibleGraphemes = 0
			revealChoices(false)
			task.spawn(function()
				local total = utf8.len(fullText) or #fullText
				for n = 1, total do
					if typeToken ~= myTok or not dlgFrame.Visible then
						return
					end
					bodyBtn.MaxVisibleGraphemes = n
					task.wait(0.014)
				end
				if typeToken == myTok then
					typingDone = true
					bodyBtn.MaxVisibleGraphemes = -1
					revealChoices(true)
				end
			end)
		end
	end

	-- 3. Kid-friendly Ground Guide Beam + Pilgrammed Floating Distance Waypoint ("145 Studs")
	local currentTracker: TrackerState? = nil
	local beamTargetPart: Part? = nil
	local guideBeam: Beam? = nil
	local guideA0: Attachment? = nil
	local guideA1: Attachment? = nil
	local waypointGui: BillboardGui? = nil
	local waypointDistLbl: TextLabel? = nil

	-- Per-player Crimson Cave Exit Barrier controller (dissolves smoothly once Elder-ton unlocks exit!)
	local cachedBarrier: BasePart? = nil
	local function syncCaveBarrier(animate: boolean)
		if not (cachedBarrier and cachedBarrier.Parent) then
			local world = workspace:FindFirstChild("HavenbrookWorld")
			local found = if world then world:FindFirstChild("CaveExitBarrier", true) else nil
			cachedBarrier = if found and found:IsA("BasePart") then found else nil
		end
		local b = cachedBarrier
		if not b then
			return
		end
		local unlocked = LocalPlayer:GetAttribute("TutorialState") == "Active"
			or LocalPlayer:GetAttribute("TutorialState") == "Done"
		local sg = b:FindFirstChildOfClass("SurfaceGui")
		if unlocked then
			b.CanCollide = false
			if sg then
				sg.Enabled = false
			end
			if animate and b.Transparency < 0.99 then
				TweenService:Create(b, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
			else
				b.Transparency = 1
			end
		else
			b.CanCollide = true
			b.Transparency = 0.52
			if sg then
				sg.Enabled = true
			end
		end
	end
	LocalPlayer:GetAttributeChangedSignal("TutorialState"):Connect(function()
		syncCaveBarrier(true)
	end)
	workspace.DescendantAdded:Connect(function(inst: Instance)
		if inst.Name == "CaveExitBarrier" and inst:IsA("BasePart") then
			cachedBarrier = inst
			syncCaveBarrier(false)
		end
	end)
	task.defer(function()
		syncCaveBarrier(false)
	end)

	local function destroyGuide()
		if guideBeam then
			guideBeam:Destroy()
			guideBeam = nil
		end
		if guideA0 then
			guideA0:Destroy()
			guideA0 = nil
		end
		if guideA1 then
			guideA1:Destroy()
			guideA1 = nil
		end
		if waypointGui then
			waypointGui:Destroy()
			waypointGui = nil
		end
		waypointDistLbl = nil
		if beamTargetPart then
			beamTargetPart:Destroy()
			beamTargetPart = nil
		end
	end

	local function getGuideTargetPos(st: TrackerState?): Vector3?
		if LocalPlayer:GetAttribute("SettingGuideBeam") == false then
			return nil
		end
		if not st then
			return WorldZones.TutorNpc.position
		end
		local gt = st.guideTarget
		if gt == "ElderTon" then
			return nil -- Linear torch-lit tutorial cave corridors lead straight to Elder-ton cleanly!
		elseif gt == "TrainingDummy" then
			return WorldZones.TrainingDummies[2]
		elseif gt == "CaptainBram" then
			return WorldZones.QuestNpc.position
		elseif gt == "BanditMeadows" then
			return WorldZones.QuestNpc.banditWaypoint
		elseif gt == "None" then
			return nil
		end
		if st.mode == "Available" or st.mode == "ReadyToTurnIn" then
			return WorldZones.QuestNpc.position
		elseif st.mode == "Active" then
			return WorldZones.QuestNpc.banditWaypoint
		end
		return nil
	end

	local function rebuildGuideForCharacter(char: Model)
		destroyGuide()
		local hrp = char:WaitForChild("HumanoidRootPart", 8)
		if not (hrp and hrp:IsA("BasePart")) then
			return
		end
		local targetPos = getGuideTargetPos(currentTracker)
		if not targetPos then
			return
		end

		local anchor = Instance.new("Part")
		anchor.Name = "_QuestGuideTarget"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.Position = targetPos
		anchor.Parent = workspace
		beamTargetPart = anchor

		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, -1.6, 0)
		a0.Parent = hrp
		guideA0 = a0

		local a1 = Instance.new("Attachment")
		a1.Parent = anchor
		guideA1 = a1

		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.Width0 = 0.35
		beam.Width1 = 0.55
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 224, 96))
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 0.55),
		})
		beam.Parent = hrp
		guideBeam = beam

		-- Pilgrammed-style floating downward arrow + live stud counter ("168 Studs")
		local wp = Instance.new("BillboardGui")
		wp.Name = "QuestWaypointPin"
		wp.Adornee = anchor
		wp.AlwaysOnTop = true
		wp.Size = UDim2.fromOffset(116, 46)
		wp.StudsOffset = Vector3.new(0, 4.5, 0)
		wp.MaxDistance = 600
		wp.Parent = anchor
		waypointGui = wp

		local arrow = Instance.new("TextLabel")
		arrow.Position = UDim2.fromOffset(0, 0)
		arrow.Size = UDim2.fromOffset(116, 22)
		arrow.BackgroundTransparency = 1
		arrow.FontFace = PILGRAMMED_FONT
		arrow.TextSize = 20
		arrow.TextColor3 = Color3.fromRGB(186, 152, 255)
		arrow.Text = "▼"
		arrow.Parent = wp
		local aSt = Instance.new("UIStroke")
		aSt.Color = Color3.new(0, 0, 0)
		aSt.Thickness = 2
		aSt.Parent = arrow

		local dLbl = Instance.new("TextLabel")
		dLbl.Position = UDim2.fromOffset(0, 22)
		dLbl.Size = UDim2.fromOffset(116, 20)
		dLbl.BackgroundTransparency = 1
		dLbl.FontFace = PILGRAMMED_FONT
		dLbl.TextSize = 13
		dLbl.TextColor3 = Color3.fromRGB(238, 226, 255)
		dLbl.Text = "0 Studs"
		dLbl.Parent = wp
		local dSt = Instance.new("UIStroke")
		dSt.Color = Color3.new(0, 0, 0)
		dSt.Thickness = 1.6
		dSt.Parent = dLbl
		waypointDistLbl = dLbl
	end

	LocalPlayer.CharacterAdded:Connect(rebuildGuideForCharacter)
	if LocalPlayer.Character then
		task.spawn(rebuildGuideForCharacter, LocalPlayer.Character)
	end

	RunService.Heartbeat:Connect(function()
		if not (guideBeam and beamTargetPart) then
			return
		end
		local targetPos = getGuideTargetPos(currentTracker)
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if targetPos and hrp and hrp:IsA("BasePart") then
			beamTargetPart.Position = targetPos
			local dist = (hrp.Position - targetPos).Magnitude
			local show = dist > 14
			guideBeam.Enabled = show
			if waypointGui then
				waypointGui.Enabled = show
			end
			if waypointDistLbl and show then
				waypointDistLbl.Text = string.format("%d Studs", math.floor(dist + 0.5))
			end
		else
			guideBeam.Enabled = false
			if waypointGui then
				waypointGui.Enabled = false
			end
		end
	end)

	local function applyTracker(st: TrackerState)
		currentTracker = st
		tTitle.Text = "Quest: " .. st.title
		tObj.Text = st.objective
		if st.required > 0 then
			barBg.Visible = true
			local frac = math.clamp(st.progress / st.required, 0, 1)
			barFill.Size = UDim2.fromScale(frac, 1)
			barFill.BackgroundColor3 = if st.mode == "ReadyToTurnIn"
				then Color3.fromRGB(118, 232, 118)
				else Color3.fromRGB(246, 198, 72)
			barText.Text = if st.mode == "ReadyToTurnIn"
				then "READY! Return to Captain Bram"
				elseif st.questId == "tutorial" or st.mode == "Tutorial" then string.format("Step %d / %d", st.progress, st.required)
				else string.format("%d / %d Thieves", st.progress, st.required)
		else
			barBg.Visible = false
		end
		if LocalPlayer.Character and not guideBeam then
			task.spawn(rebuildGuideForCharacter, LocalPlayer.Character)
		end
	end

	questSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if kind == "DialogueScreen" and typeof(payload) == "table" then
			showDialogue(payload :: { [string]: any })
		elseif kind == "DialogueClose" then
			dlgFrame.Visible = false
			LocalPlayer:SetAttribute("MenuModalOpen", false)
			typeToken += 1
		elseif kind == "Tracker" and typeof(payload) == "table" then
			applyTracker(payload :: TrackerState)
		end
	end)
end

return QuestHudController
