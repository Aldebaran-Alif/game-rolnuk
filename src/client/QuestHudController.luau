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
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local ElderTonCutsceneController = require(script.Parent:WaitForChild("ElderTonCutsceneController"))
local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))

local LocalPlayer = Players.LocalPlayer
local PILGRAMMED_FONT = InkTheme.FONT_BOLD
local PILGRAMMED_SERIF = InkTheme.FONT_SERIF
local PILGRAMMED_ITALIC = InkTheme.FONT_ITALIC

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
	ElderTonCutsceneController.Start()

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

	-- 1. Hand-Drawn Pilgrammed Quest Tracker Scroll (Top-Right safe area, 9-Slice wobbly ink border)
	local tracker, _tFill, _tBord = InkTheme.CreateWobblyFrame(
		gui,
		"QuestTracker",
		UDim2.fromOffset(252, 86),
		Color3.fromRGB(16, 14, 20),
		0.14,
		Color3.fromRGB(238, 214, 146),
		4,
		0.50
	)
	tracker.AnchorPoint = Vector2.new(1, 0)
	tracker.Position = UDim2.new(1, -16, 0, 14)
	tracker.Active = false

	local trackerScale = Instance.new("UIScale")
	trackerScale.Scale = 1
	trackerScale.Parent = tracker
	local function updateTrackerScale()
		local cam = workspace.CurrentCamera
		if cam then
			local userScale = math.clamp((LocalPlayer:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.40)
			trackerScale.Scale = math.clamp((cam.ViewportSize.Y / 1080) * userScale, 0.70, 1.38)
		end
	end
	updateTrackerScale()
	LocalPlayer:GetAttributeChangedSignal("SettingHudScale"):Connect(updateTrackerScale)
	local qCam = workspace.CurrentCamera
	if qCam then
		qCam:GetPropertyChangedSignal("ViewportSize"):Connect(updateTrackerScale)
	end

	local tTitle = Instance.new("TextLabel")
	tTitle.Position = UDim2.fromOffset(12, 7)
	tTitle.Size = UDim2.new(1, -24, 0, 22)
	tTitle.BackgroundTransparency = 1
	tTitle.FontFace = PILGRAMMED_FONT
	tTitle.TextSize = 16
	tTitle.TextXAlignment = Enum.TextXAlignment.Left
	tTitle.TextColor3 = Color3.fromRGB(255, 226, 118)
	tTitle.Text = "Quest: Bandit Trouble"
	tTitle.Active = false
	tTitle.ZIndex = 6
	tTitle.Parent = tracker
	InkTheme.AddInkTextStroke(tTitle, 1.6)

	InkTheme.CreateSketchDivider(tracker, UDim2.fromOffset(10, 27), UDim2.new(1, -20, 0, 8), 6)

	local tObj = Instance.new("TextLabel")
	tObj.Position = UDim2.fromOffset(12, 35)
	tObj.Size = UDim2.new(1, -24, 0, 20)
	tObj.BackgroundTransparency = 1
	tObj.FontFace = PILGRAMMED_SERIF
	tObj.TextSize = 14
	tObj.TextXAlignment = Enum.TextXAlignment.Left
	tObj.TextColor3 = Color3.fromRGB(242, 240, 236)
	tObj.Text = "Talk to Captain Bram"
	tObj.Active = false
	tObj.ZIndex = 6
	tObj.Parent = tracker
	InkTheme.AddInkTextStroke(tObj, 1.4)

	local barBg, _bFill, _bBord = InkTheme.CreateWobblyFrame(
		tracker,
		"QuestProgressBar",
		UDim2.new(1, -24, 0, 16),
		Color3.fromRGB(24, 20, 30),
		0.05,
		Color3.fromRGB(224, 218, 208),
		6,
		0.28
	)
	barBg.Position = UDim2.fromOffset(12, 59)
	barBg.Active = false

	local barFill = Instance.new("Frame")
	barFill.Position = UDim2.fromOffset(2, 2)
	barFill.Size = UDim2.new(0, 0, 1, -4)
	barFill.BackgroundColor3 = Color3.fromRGB(246, 198, 72)
	barFill.BorderSizePixel = 0
	barFill.Active = false
	barFill.ZIndex = 6
	barFill.Parent = barBg

	local barText = Instance.new("TextLabel")
	barText.Size = UDim2.fromScale(1, 1)
	barText.BackgroundTransparency = 1
	barText.FontFace = PILGRAMMED_FONT
	barText.TextSize = 12
	barText.TextColor3 = Color3.new(1, 1, 1)
	barText.Text = "0 / 5"
	barText.ZIndex = 8
	barText.Active = false
	barText.Parent = barBg
	InkTheme.AddInkTextStroke(barText, 1.4)

	-- 2. Authentic Pilgrammed NPC Dialogue (Screenshot 5 "Vergil": ragged wide ink banner + tilted top-left speaker + floating wobbly choices below!)
	local dlgFrame = Instance.new("Frame")
	dlgFrame.Name = "DialogueBox"
	dlgFrame.AnchorPoint = Vector2.new(0.5, 1)
	dlgFrame.Position = UDim2.new(0.5, 0, 1, -116)
	dlgFrame.Size = UDim2.fromOffset(740, 214)
	dlgFrame.BackgroundTransparency = 1
	dlgFrame.BorderSizePixel = 0
	dlgFrame.Visible = false
	dlgFrame.ZIndex = 12
	dlgFrame.Parent = gui

	local dlgBanner = Instance.new("Frame")
	dlgBanner.Name = "BannerHost"
	dlgBanner.Position = UDim2.fromOffset(0, 6)
	dlgBanner.Size = UDim2.new(1, 0, 0, 138)
	dlgBanner.BackgroundTransparency = 1
	dlgBanner.ZIndex = 12
	dlgBanner.Parent = dlgFrame

	InkTheme.CreateDialogueBanner(dlgBanner, 12, 0.14)

	-- Iconic slightly tilted white serif speaker name perched on top-left corner (Screenshot 5!)
	local speakerLbl = Instance.new("TextLabel")
	speakerLbl.Name = "SpeakerName"
	speakerLbl.Position = UDim2.fromOffset(4, -22)
	speakerLbl.Size = UDim2.fromOffset(320, 42)
	speakerLbl.Rotation = -6
	speakerLbl.BackgroundTransparency = 1
	speakerLbl.FontFace = PILGRAMMED_FONT
	speakerLbl.TextSize = 32
	speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
	speakerLbl.TextColor3 = InkTheme.COLORS.InkWhite
	speakerLbl.Text = "Elder-ton"
	speakerLbl.ZIndex = 16
	speakerLbl.Parent = dlgBanner
	InkTheme.AddInkTextStroke(speakerLbl, 2.5)

	local bodyBtn = Instance.new("TextButton")
	bodyBtn.Position = UDim2.fromOffset(32, 18)
	bodyBtn.Size = UDim2.new(1, -64, 1, -30)
	bodyBtn.BackgroundTransparency = 1
	bodyBtn.FontFace = PILGRAMMED_SERIF
	bodyBtn.TextSize = 23
	bodyBtn.TextXAlignment = Enum.TextXAlignment.Center
	bodyBtn.TextYAlignment = Enum.TextYAlignment.Center
	bodyBtn.TextWrapped = true
	bodyBtn.RichText = true
	bodyBtn.TextColor3 = InkTheme.COLORS.InkWhite
	bodyBtn.Text = ""
	bodyBtn.AutoButtonColor = false
	bodyBtn.ZIndex = 15
	bodyBtn.Parent = dlgBanner
	InkTheme.AddInkTextStroke(bodyBtn, 2.0)

	-- Interactive Key-Practice Pill (sits unobtrusively on top-right of dialogue banner during O'Myers combat lessons!)
	local practicePill, practiceFill, practiceRim = InkTheme.CreateWobblyFrame(
		dlgBanner,
		"PracticeBadge",
		UDim2.fromOffset(254, 34),
		Color3.fromRGB(22, 18, 28),
		0.12,
		Color3.fromRGB(255, 224, 102),
		16,
		0.36
	)
	practicePill.AnchorPoint = Vector2.new(1, 0)
	practicePill.Position = UDim2.new(1, -18, 0, -18)
	practicePill.Visible = false

	local practiceLbl = Instance.new("TextLabel")
	practiceLbl.Size = UDim2.fromScale(1, 1)
	practiceLbl.BackgroundTransparency = 1
	practiceLbl.FontFace = PILGRAMMED_FONT
	practiceLbl.TextSize = 14
	practiceLbl.TextColor3 = Color3.fromRGB(255, 234, 142)
	practiceLbl.Text = "Try pressing [F]!"
	practiceLbl.ZIndex = 18
	practiceLbl.Parent = practicePill
	InkTheme.AddInkTextStroke(practiceLbl, 1.6)

	-- Iconic Pilgrammed Center-Screen "Quest Start — First Impressions" Dramatic Ink Banner (00:42 of tutor_myers.mp4!)
	local qBanner = Instance.new("Frame")
	qBanner.Name = "QuestStartBanner"
	qBanner.AnchorPoint = Vector2.new(0.5, 0)
	qBanner.Position = UDim2.new(0.5, 0, 0.16, 0)
	qBanner.Size = UDim2.fromOffset(520, 104)
	qBanner.BackgroundTransparency = 1
	qBanner.Visible = false
	qBanner.ZIndex = 20
	qBanner.Parent = gui

	InkTheme.CreateDialogueBanner(qBanner, 20, 0.20)

	local qBannerHeader = Instance.new("TextLabel")
	qBannerHeader.Position = UDim2.fromOffset(0, 10)
	qBannerHeader.Size = UDim2.new(1, 0, 0, 24)
	qBannerHeader.BackgroundTransparency = 1
	qBannerHeader.FontFace = PILGRAMMED_ITALIC
	qBannerHeader.TextSize = 18
	qBannerHeader.TextColor3 = Color3.fromRGB(255, 224, 106)
	qBannerHeader.Text = "Quest Start"
	qBannerHeader.ZIndex = 23
	qBannerHeader.Parent = qBanner
	InkTheme.AddInkTextStroke(qBannerHeader, 2.0)

	local qBannerTitle = Instance.new("TextLabel")
	qBannerTitle.Position = UDim2.fromOffset(0, 32)
	qBannerTitle.Size = UDim2.new(1, 0, 0, 40)
	qBannerTitle.BackgroundTransparency = 1
	qBannerTitle.FontFace = PILGRAMMED_FONT
	qBannerTitle.TextSize = 34
	qBannerTitle.TextColor3 = InkTheme.COLORS.InkWhite
	qBannerTitle.Text = "First Impressions"
	qBannerTitle.ZIndex = 23
	qBannerTitle.Parent = qBanner
	InkTheme.AddInkTextStroke(qBannerTitle, 2.6)

	local qBannerSub = Instance.new("TextLabel")
	qBannerSub.Position = UDim2.fromOffset(18, 72)
	qBannerSub.Size = UDim2.new(1, -36, 0, 22)
	qBannerSub.BackgroundTransparency = 1
	qBannerSub.FontFace = PILGRAMMED_SERIF
	qBannerSub.TextSize = 14
	qBannerSub.TextColor3 = Color3.fromRGB(224, 218, 208)
	qBannerSub.Text = ""
	qBannerSub.ZIndex = 23
	qBannerSub.Parent = qBanner
	InkTheme.AddInkTextStroke(qBannerSub, 1.5)

	local bannerToken = 0
	local function showQuestStartBanner(headerText: string, titleText: string, subText: string)
		bannerToken += 1
		local myTok = bannerToken
		qBannerHeader.Text = headerText
		qBannerTitle.Text = titleText
		qBannerSub.Text = subText
		qBanner.Visible = true
		local reduced = GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
		if not reduced then
			qBanner.Position = UDim2.new(0.5, 0, 0.13, 0)
			TweenService:Create(qBanner, TweenInfo.new(0.40, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Position = UDim2.new(0.5, 0, 0.16, 0),
			}):Play()
		else
			qBanner.Position = UDim2.new(0.5, 0, 0.16, 0)
		end
		task.delay(3.5, function()
			if bannerToken ~= myTok then
				return
			end
			if not reduced then
				TweenService:Create(qBanner, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Position = UDim2.new(0.5, 0, 0.12, 0),
				}):Play()
				task.delay(0.36, function()
					if bannerToken == myTok then
						qBanner.Visible = false
					end
				end)
			else
				qBanner.Visible = false
			end
		end)
	end

	local activePracticeKey: string? = nil
	local practiceDone = false

	UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
		if not (dlgFrame.Visible and activePracticeKey and not practiceDone) then
			return
		end
		local matched = false
		if activePracticeKey == "F" and input.KeyCode == Enum.KeyCode.F then
			matched = true
		elseif activePracticeKey == "Q" and input.KeyCode == Enum.KeyCode.Q then
			matched = true
		elseif activePracticeKey == "R" and (input.KeyCode == Enum.KeyCode.R or input.UserInputType == Enum.UserInputType.MouseButton1) then
			matched = true
		end
		if matched then
			practiceDone = true
			practiceFill.ImageColor3 = Color3.fromRGB(28, 72, 42)
			practiceRim.ImageColor3 = Color3.fromRGB(132, 244, 152)
			practiceLbl.TextColor3 = Color3.fromRGB(174, 255, 184)
			practiceLbl.Text = "✓ Practiced [" .. activePracticeKey .. "]!"
		end
	end)

	local choicesBox = Instance.new("Frame")
	choicesBox.Position = UDim2.fromOffset(0, 156)
	choicesBox.Size = UDim2.new(1, 0, 0, 52)
	choicesBox.BackgroundTransparency = 1
	choicesBox.ZIndex = 15
	choicesBox.Parent = dlgFrame

	local cLayout = Instance.new("UIListLayout")
	cLayout.FillDirection = Enum.FillDirection.Horizontal
	cLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cLayout.Padding = UDim.new(0, 18)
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
		bodyBtn.RichText = (screenData.richText == true)
		bodyBtn.Text = fullText

		-- Drive Elder-ton live R6 demo animation & fireside cutscene camera if specified!
		ElderTonCutsceneController.ApplyDialogueScreen(screenData)

		-- Update optional interactive Key-Practice pill (never blocks Next/mobile!)
		local pKey = screenData.practiceKey
		if typeof(pKey) == "string" and pKey ~= "" then
			activePracticeKey = pKey
			practiceDone = false
			practiceFill.ImageColor3 = Color3.fromRGB(22, 18, 28)
			practiceRim.ImageColor3 = Color3.fromRGB(255, 224, 102)
			practiceLbl.TextColor3 = Color3.fromRGB(255, 234, 142)
			practiceLbl.Text = tostring(screenData.practiceHint or ("Try pressing [" .. pKey .. "]!"))
			practicePill.Visible = true
		else
			activePracticeKey = nil
			practiceDone = false
			practicePill.Visible = false
		end

		for _, ch in choicesBox:GetChildren() do
			if ch:IsA("TextButton") then
				ch:Destroy()
			end
		end

		local choices = screenData.choices :: { { id: string, label: string } }?
		if choices then
			local btnW = if #choices == 1 then 320 elseif #choices == 2 then 258 else 214
			for idx, c in choices do
				local fillCol = InkTheme.COLORS.InkCharcoal
				local rimCol = InkTheme.COLORS.InkWhite
				local btn, fillImg, rimImg = InkTheme.CreateWobblyLabeledButton(
					choicesBox,
					"Choice_" .. tostring(idx),
					UDim2.fromOffset(btnW, 44),
					fillCol,
					c.label,
					17,
					16
				)
				btn.LayoutOrder = idx
				btn.Visible = false
				rimImg.ImageColor3 = rimCol

				btn.MouseEnter:Connect(function()
					fillImg.ImageColor3 = InkTheme.COLORS.InkHover
					rimImg.ImageColor3 = InkTheme.COLORS.InkGold
				end)
				btn.MouseLeave:Connect(function()
					fillImg.ImageColor3 = fillCol
					rimImg.ImageColor3 = rimCol
				end)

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
				-- Strip RichText tags so MaxVisibleGraphemes finishes right on the last visible character!
				local plainText = if bodyBtn.RichText then string.gsub(fullText, "<[^>]+>", "") else fullText
				local total = utf8.len(plainText) or #plainText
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
			barFill.Size = UDim2.new(frac, -4 * frac, 1, -4)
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

	local skipNextCloseReset = false
	questSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if kind == "DialogueScreen" and typeof(payload) == "table" then
			skipNextCloseReset = false
			showDialogue(payload :: { [string]: any })
		elseif kind == "CutsceneFinish" and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			skipNextCloseReset = true
			ElderTonCutsceneController.EndCutscene(data.demoAnim == "Wave")
			if typeof(data.bannerTitle) == "string" and data.bannerTitle ~= "" then
				showQuestStartBanner(
					tostring(data.bannerHeader or "Quest Start"),
					data.bannerTitle,
					tostring(data.bannerSub or "")
				)
			end
		elseif kind == "DialogueClose" then
			dlgFrame.Visible = false
			practicePill.Visible = false
			activePracticeKey = nil
			LocalPlayer:SetAttribute("MenuModalOpen", false)
			typeToken += 1
			if not skipNextCloseReset then
				ElderTonCutsceneController.EndCutscene(false)
			end
			skipNextCloseReset = false
		elseif kind == "Tracker" and typeof(payload) == "table" then
			applyTracker(payload :: TrackerState)
		end
	end)
end

return QuestHudController
