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
local SfxController = require(script.Parent:WaitForChild("SfxController"))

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

export type QuestBannerKind = "Started" | "Updated" | "Completed"

type BannerQueueItem = {
	kind: QuestBannerKind,
	header: string,
	title: string,
	subtitle: string,
	ready: boolean?,
}

local started = false
local enqueueQuestBannerFn: ((BannerQueueItem) -> ())? = nil

-- Public API: any client controller can also trigger the unified Pilgrammed Ink Quest Banner
function QuestHudController.ShowQuestBanner(kind: QuestBannerKind, title: string, subtitle: string?, headerOverride: string?)
	if enqueueQuestBannerFn then
		local defaultHeader = if kind == "Started"
			then "Quest Started"
			elseif kind == "Completed" then "Quest Completed"
			else "Quest Updated"
		enqueueQuestBannerFn({
			kind = kind,
			header = headerOverride or defaultHeader,
			title = title,
			subtitle = subtitle or "",
		})
	end
end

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

	-- 1. Hand-Drawn Pilgrammed Quest Tracker Ink Cloud (Top-Right safe area — scalloped painted ink cloud + filigree + splatters!)
	local tracker = Instance.new("Frame")
	tracker.Name = "QuestTracker"
	tracker.AnchorPoint = Vector2.new(1, 0)
	tracker.Position = UDim2.new(1, -28, 0, 22)
	tracker.Size = UDim2.fromOffset(258, 92)
	tracker.BackgroundTransparency = 1
	tracker.BorderSizePixel = 0
	tracker.Active = false
	tracker.ZIndex = 4
	tracker.Parent = gui

	local trackerCloud = InkTheme.CreateInkCloudBackdrop(tracker, InkTheme.COLORS.CloudQuest, 0.12, 4, true, 0.91, true)
	trackerCloud.Size = UDim2.new(1, 48, 1, 42)
	trackerCloud.ScaleType = Enum.ScaleType.Stretch
	local splatTL = trackerCloud:FindFirstChild("InkSplatterTL")
	if splatTL and splatTL:IsA("ImageLabel") then
		splatTL.Size = UDim2.fromOffset(40, 40)
	end
	local splatBR = trackerCloud:FindFirstChild("InkSplatterBR")
	if splatBR and splatBR:IsA("ImageLabel") then
		splatBR.Size = UDim2.fromOffset(44, 44)
	end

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
	tTitle.Position = UDim2.fromOffset(14, 8)
	tTitle.Size = UDim2.new(1, -28, 0, 22)
	tTitle.BackgroundTransparency = 1
	tTitle.FontFace = PILGRAMMED_FONT
	tTitle.TextSize = 16
	tTitle.TextXAlignment = Enum.TextXAlignment.Left
	tTitle.TextColor3 = Color3.fromRGB(255, 226, 118)
	tTitle.Text = "Quest: Bandit Trouble"
	tTitle.Active = false
	tTitle.ZIndex = 7
	tTitle.Parent = tracker
	InkTheme.AddInkTextStroke(tTitle, 1.6)

	InkTheme.CreateSketchDivider(tracker, UDim2.fromOffset(12, 29), UDim2.new(1, -24, 0, 8), 7)

	local tObj = Instance.new("TextLabel")
	tObj.Position = UDim2.fromOffset(14, 37)
	tObj.Size = UDim2.new(1, -28, 0, 20)
	tObj.BackgroundTransparency = 1
	tObj.FontFace = PILGRAMMED_SERIF
	tObj.TextSize = 14
	tObj.TextXAlignment = Enum.TextXAlignment.Left
	tObj.TextColor3 = Color3.fromRGB(242, 240, 236)
	tObj.Text = "Talk to Captain Bram"
	tObj.Active = false
	tObj.ZIndex = 7
	tObj.Parent = tracker
	InkTheme.AddInkTextStroke(tObj, 1.4)

	local barBg = Instance.new("Frame")
	barBg.Name = "QuestProgressBar"
	barBg.Position = UDim2.fromOffset(14, 62)
	barBg.Size = UDim2.new(1, -28, 0, 18)
	barBg.BackgroundTransparency = 1
	barBg.BorderSizePixel = 0
	barBg.Active = false
	barBg.ZIndex = 7
	barBg.Parent = tracker

	InkTheme.CreateSketchBarFrame(barBg, 7, Color3.fromRGB(22, 18, 28), Color3.fromRGB(238, 224, 186), 0.06, false)

	local barTrack = Instance.new("Frame")
	barTrack.Name = "QuestProgressTrack"
	barTrack.Position = UDim2.fromOffset(4, 3)
	barTrack.Size = UDim2.new(1, -8, 1, -6)
	barTrack.BackgroundTransparency = 1
	barTrack.ClipsDescendants = true
	barTrack.Active = false
	barTrack.ZIndex = 8
	barTrack.Parent = barBg

	local barFill = Instance.new("Frame")
	barFill.Position = UDim2.fromOffset(0, 0)
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Color3.fromRGB(246, 198, 72)
	barFill.BorderSizePixel = 0
	barFill.Active = false
	barFill.ZIndex = 9
	barFill.Parent = barTrack

	local barText = Instance.new("TextLabel")
	barText.Size = UDim2.fromScale(1, 1)
	barText.BackgroundTransparency = 1
	barText.FontFace = PILGRAMMED_FONT
	barText.TextSize = 12
	barText.TextColor3 = Color3.new(1, 1, 1)
	barText.Text = "0 / 5"
	barText.ZIndex = 14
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

	-- Iconic Pilgrammed Hand-Drawn Ink "Quest Updated / Started / Completed" Banner (matches First Impressions!)
	-- Uses a dedicated CanvasGroup + FIFO queue + PilgrammedInkTheme (ragged ink cloud, twin filigree swirls,
	-- wavy sketch divider, subtle ink splatters, serif typography, clamped UIScale, ReducedMotion-safe).
	local qBanner = Instance.new("CanvasGroup")
	qBanner.Name = "PilgrammedQuestBanner"
	qBanner.AnchorPoint = Vector2.new(0.5, 0)
	qBanner.Position = UDim2.new(0.5, 0, 0, 34)
	qBanner.Size = UDim2.fromOffset(560, 118)
	qBanner.BackgroundTransparency = 1
	qBanner.GroupTransparency = 1
	qBanner.BorderSizePixel = 0
	qBanner.Visible = false
	qBanner.Active = false
	qBanner.ZIndex = 20
	qBanner.Parent = gui

	local qBannerScale = Instance.new("UIScale")
	qBannerScale.Scale = 1
	qBannerScale.Parent = qBanner

	local function updateBannerLayout()
		local cam = workspace.CurrentCamera
		local topY = math.ceil(GuiService.TopbarInset.Max.Y)
		local baseY = math.max(24, topY + 14)
		qBanner:SetAttribute("BaseOffsetY", baseY)
		if not qBanner.Visible then
			qBanner.Position = UDim2.new(0.5, 0, 0, baseY)
		end
		if cam then
			local vp = cam.ViewportSize
			local userScale = math.clamp((LocalPlayer:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.35)
			qBannerScale.Scale = math.clamp(math.min(vp.X / 1920, vp.Y / 1080) * 1.15 * userScale, 0.74, 1.24)
		end
	end
	updateBannerLayout()
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateBannerLayout)
	LocalPlayer:GetAttributeChangedSignal("SettingHudScale"):Connect(updateBannerLayout)
	if qCam then
		qCam:GetPropertyChangedSignal("ViewportSize"):Connect(updateBannerLayout)
	end

	-- Hand-drawn ragged ink cloud backdrop + twin ink splatters + flanking filigree swirls!
	InkTheme.CreateDialogueBanner(qBanner, 20, 0.14)
	local qFiligreeL = InkTheme.CreateBarFiligree(qBanner, "Left", UDim2.fromOffset(58, 48), UDim2.new(0, 6, 0.5, -24), 22)
	local qFiligreeR = InkTheme.CreateBarFiligree(qBanner, "Right", UDim2.fromOffset(58, 48), UDim2.new(1, -64, 0.5, -24), 22)
	local qSplatL = InkTheme.CreateInkSplatter(qBanner, UDim2.fromOffset(48, 28), 32, InkTheme.COLORS.InkGold, 0.68, -14, 21)
	local qSplatR = InkTheme.CreateInkSplatter(qBanner, UDim2.new(1, -48, 1, -26), 30, InkTheme.COLORS.InkGold, 0.72, 162, 21)

	local qBannerHeader = Instance.new("TextLabel")
	qBannerHeader.Name = "HeaderLabel"
	qBannerHeader.Position = UDim2.fromOffset(60, 10)
	qBannerHeader.Size = UDim2.new(1, -120, 0, 22)
	qBannerHeader.BackgroundTransparency = 1
	qBannerHeader.FontFace = PILGRAMMED_ITALIC
	qBannerHeader.TextSize = 18
	qBannerHeader.TextColor3 = InkTheme.COLORS.InkGold
	qBannerHeader.Text = "Quest Updated"
	qBannerHeader.Active = false
	qBannerHeader.ZIndex = 23
	qBannerHeader.Parent = qBanner
	InkTheme.AddInkTextStroke(qBannerHeader, 2.0)

	local qDivider = InkTheme.CreateSketchDivider(qBanner, UDim2.new(0.5, -145, 0, 31), UDim2.fromOffset(290, 8), 23)

	local qBannerTitle = Instance.new("TextLabel")
	qBannerTitle.Name = "QuestTitleLabel"
	qBannerTitle.Position = UDim2.fromOffset(48, 38)
	qBannerTitle.Size = UDim2.new(1, -96, 0, 40)
	qBannerTitle.BackgroundTransparency = 1
	qBannerTitle.FontFace = PILGRAMMED_FONT
	qBannerTitle.TextSize = 34
	qBannerTitle.TextColor3 = InkTheme.COLORS.InkWhite
	qBannerTitle.Text = "First Impressions"
	qBannerTitle.Active = false
	qBannerTitle.ZIndex = 23
	qBannerTitle.Parent = qBanner
	InkTheme.AddInkTextStroke(qBannerTitle, 2.6)

	local qBannerSub = Instance.new("TextLabel")
	qBannerSub.Name = "ObjectiveSubLabel"
	qBannerSub.Position = UDim2.fromOffset(44, 80)
	qBannerSub.Size = UDim2.new(1, -88, 0, 24)
	qBannerSub.BackgroundTransparency = 1
	qBannerSub.FontFace = PILGRAMMED_SERIF
	qBannerSub.TextSize = 16
	qBannerSub.TextColor3 = Color3.fromRGB(232, 226, 214)
	qBannerSub.Text = ""
	qBannerSub.TextTruncate = Enum.TextTruncate.AtEnd
	qBannerSub.Active = false
	qBannerSub.ZIndex = 23
	qBannerSub.Parent = qBanner
	InkTheme.AddInkTextStroke(qBannerSub, 1.6)

	-- Coalescing FIFO Queue so rapid step progress never overlaps & Started/Completed never get dropped!
	local bannerQueue: { BannerQueueItem } = {}
	local bannerPlaying = false

	local function getBannerAccent(item: BannerQueueItem): (Color3, Color3)
		if item.kind == "Completed" then
			return Color3.fromRGB(118, 246, 156), Color3.fromRGB(178, 255, 198)
		elseif item.kind == "Started" then
			return InkTheme.COLORS.InkGold, Color3.fromRGB(255, 236, 168)
		elseif item.ready == true then
			return Color3.fromRGB(154, 242, 168), Color3.fromRGB(214, 252, 218)
		end
		return Color3.fromRGB(255, 234, 152), Color3.fromRGB(236, 228, 204)
	end

	local function pumpBannerQueue()
		if bannerPlaying then
			return
		end
		local nextItem = table.remove(bannerQueue, 1)
		if not nextItem then
			return
		end
		bannerPlaying = true

		local accentCol, ornamentCol = getBannerAccent(nextItem)
		if nextItem.kind == "Completed" then
			SfxController.PlayUI("QuestCompleted")
		elseif nextItem.kind == "Started" then
			SfxController.PlayUI("QuestStarted")
		else
			SfxController.PlayUI("QuestUpdated")
		end
		qBannerHeader.Text = nextItem.header
		qBannerHeader.TextColor3 = accentCol
		qBannerTitle.Text = nextItem.title
		qBannerSub.Text = nextItem.subtitle
		qBannerSub.Visible = (nextItem.subtitle ~= "")
		qDivider.ImageColor3 = ornamentCol
		qFiligreeL.ImageColor3 = ornamentCol
		qFiligreeR.ImageColor3 = ornamentCol
		qSplatL.ImageColor3 = accentCol
		qSplatR.ImageColor3 = accentCol

		local baseY = (qBanner:GetAttribute("BaseOffsetY") :: number?) or 34
		local reduced = GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
		qBanner.Visible = true

		task.spawn(function()
			if reduced then
				qBanner.Position = UDim2.new(0.5, 0, 0, baseY)
				qBanner.GroupTransparency = 0
				task.wait(2.8)
				qBanner.GroupTransparency = 1
				qBanner.Visible = false
			else
				qBanner.Position = UDim2.new(0.5, 0, 0, baseY - 16)
				qBanner.GroupTransparency = 1
				local enterTween = TweenService:Create(qBanner, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					Position = UDim2.new(0.5, 0, 0, baseY),
					GroupTransparency = 0,
				})
				enterTween:Play()
				enterTween.Completed:Wait()

				-- Hold shorter if another quest banner is already waiting in queue!
				local holdTime = if #bannerQueue > 0 then 1.85 else 2.85
				task.wait(holdTime)

				local exitTween = TweenService:Create(qBanner, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Position = UDim2.new(0.5, 0, 0, baseY - 12),
					GroupTransparency = 1,
				})
				exitTween:Play()
				exitTween.Completed:Wait()
				qBanner.Visible = false
			end

			bannerPlaying = false
			if #bannerQueue > 0 then
				task.wait(0.12)
				pumpBannerQueue()
			end
		end)
	end

	local function enqueueQuestBanner(item: BannerQueueItem)
		-- Coalesce consecutive "Updated" notifications for the same quest title so rapid kills show latest progress!
		if item.kind == "Updated" then
			for i = #bannerQueue, 1, -1 do
				local queued = bannerQueue[i]
				if queued.kind == "Updated" and queued.title == item.title then
					bannerQueue[i] = item
					pumpBannerQueue()
					return
				end
			end
		end
		-- Cap queue at 4 entries so spam never builds an endless backlog
		if #bannerQueue >= 4 then
			table.remove(bannerQueue, 1)
		end
		table.insert(bannerQueue, item)
		pumpBannerQueue()
	end
	enqueueQuestBannerFn = enqueueQuestBanner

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

	-- ================================================================ 2b. Smooth NPC Dialogue Camera Framing
	-- Gently tweens CurrentCamera (~0.35s) to an angled front-portrait view (~6.6 studs, upper-center above
	-- dialogue banner) when talking to any NPC, respects ReducedMotionEnabled, never overrides Elder-ton's
	-- dedicated fireside cutscene camera, and always restores CameraType.Custom on close / death / respawn.
	local dlgCamActive = false
	local dlgCamToken = 0
	local dlgCamTween: Tween? = nil
	local dlgCamTargetRoot: BasePart? = nil
	local savedCamCFrame: CFrame? = nil

	local function isReducedMotion(): boolean
		return GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
	end

	local function cancelDialogueCamTween()
		if dlgCamTween then
			dlgCamTween:Cancel()
			dlgCamTween = nil
		end
	end

	local function resolveNpcRoot(screenData: { [string]: any }): BasePart?
		local sentRoot = screenData.npcRoot
		if typeof(sentRoot) == "Instance" and sentRoot:IsA("BasePart") and sentRoot.Parent then
			return sentRoot
		end
		-- Fallback: find nearest NPC model with a ProximityPrompt near the player
		local char = LocalPlayer.Character
		local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if not (pHrp and pHrp:IsA("BasePart")) then
			return nil
		end
		local enemiesFolder = workspace:FindFirstChild("Enemies")
		local bestRoot: BasePart? = nil
		local bestDist = 22
		for _, desc in workspace:GetDescendants() do
			if desc:IsA("ProximityPrompt") and desc.Parent then
				if enemiesFolder and desc:IsDescendantOf(enemiesFolder) then
					continue
				end
				local model = desc:FindFirstAncestorOfClass("Model")
				if model and model ~= char and model:FindFirstChildOfClass("Humanoid") then
					local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
					if root and root:IsA("BasePart") then
						local d = (root.Position - pHrp.Position).Magnitude
						if d < bestDist then
							bestDist = d
							bestRoot = root
						end
					end
				end
			end
		end
		return bestRoot
	end

	local function computeNpcDialogueCameraCFrame(npcRoot: BasePart): CFrame
		local npcModel = npcRoot:FindFirstAncestorOfClass("Model")
		local headInst = if npcModel then npcModel:FindFirstChild("Head") else nil
		local headPos = if headInst and headInst:IsA("BasePart")
			then headInst.Position
			else (npcRoot.Position + Vector3.new(0, 1.5, 0))

		local flatFwd = Vector3.new(npcRoot.CFrame.LookVector.X, 0, npcRoot.CFrame.LookVector.Z)
		if flatFwd.Magnitude < 1e-4 then
			flatFwd = Vector3.new(0, 0, 1)
		else
			flatFwd = flatFwd.Unit
		end
		local flatRight = Vector3.new(-flatFwd.Z, 0, flatFwd.X)

		-- Angle slightly toward the side the player approached from (~20 deg three-quarter front view)
		local sideSign = 1
		local char = LocalPlayer.Character
		local pHrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if pHrp and pHrp:IsA("BasePart") then
			local toPlayer = pHrp.Position - npcRoot.Position
			if toPlayer:Dot(flatRight) < -0.5 then
				sideSign = -1
			end
		end

		-- ~6.6 studs front-angled distance; look below chest so face & upper torso sit cleanly ABOVE the dialogue banner!
		local desiredPos = headPos + flatFwd * 6.2 + flatRight * (2.2 * sideSign) + Vector3.new(0, 0.30, 0)
		local lookTarget = headPos - Vector3.new(0, 1.85, 0)

		-- Prevent camera clipping behind cave/house walls
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local ignore: { Instance } = {}
		if npcModel then
			table.insert(ignore, npcModel)
		end
		if char then
			table.insert(ignore, char)
		end
		rayParams.FilterDescendantsInstances = ignore

		local offset = desiredPos - headPos
		local hit = workspace:Raycast(headPos, offset, rayParams)
		local finalPos = desiredPos
		if hit and offset.Magnitude > 1e-4 then
			local safeDist = math.max(3.2, (hit.Position - headPos).Magnitude - 0.65)
			finalPos = headPos + offset.Unit * safeDist
		end

		return CFrame.lookAt(finalPos, lookTarget)
	end

	local function focusDialogueCamera(screenData: { [string]: any })
		local mode = screenData.cutsceneMode
		if ElderTonCutsceneController.IsActive() or mode == "sit_fade" or mode == "active" then
			-- Yield camera cleanly to Elder-ton's dedicated fireside cutscene without resetting CameraType!
			dlgCamToken += 1
			cancelDialogueCamTween()
			dlgCamActive = false
			dlgCamTargetRoot = nil
			return
		end

		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local npcRoot = resolveNpcRoot(screenData)
		if not npcRoot then
			return
		end

		-- Already smoothly focused on this exact NPC across multi-page dialogue -> keep steady!
		if dlgCamActive and dlgCamTargetRoot == npcRoot then
			return
		end

		dlgCamToken += 1
		cancelDialogueCamTween()

		if not dlgCamActive then
			savedCamCFrame = cam.CFrame
			dlgCamActive = true
		end
		dlgCamTargetRoot = npcRoot
		cam.CameraType = Enum.CameraType.Scriptable

		local targetCF = computeNpcDialogueCameraCFrame(npcRoot)
		if isReducedMotion() then
			cam.CFrame = targetCF
		else
			local tw = TweenService:Create(
				cam,
				TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = targetCF }
			)
			dlgCamTween = tw
			tw:Play()
		end
	end

	local function releaseDialogueCamera(immediate: boolean?)
		dlgCamToken += 1
		local myTok = dlgCamToken
		cancelDialogueCamTween()

		local wasActive = dlgCamActive
		dlgCamActive = false
		dlgCamTargetRoot = nil

		if not wasActive then
			return
		end
		if ElderTonCutsceneController.IsActive() then
			return
		end

		local cam = workspace.CurrentCamera
		if not cam then
			return
		end

		if immediate or isReducedMotion() or not savedCamCFrame then
			savedCamCFrame = nil
			cam.CameraType = Enum.CameraType.Custom
			return
		end

		local returnCF = savedCamCFrame
		savedCamCFrame = nil
		local tw = TweenService:Create(
			cam,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = returnCF }
		)
		dlgCamTween = tw
		tw.Completed:Connect(function()
			if dlgCamToken ~= myTok or dlgCamActive or ElderTonCutsceneController.IsActive() then
				return
			end
			dlgCamTween = nil
			local c = workspace.CurrentCamera
			if c then
				c.CameraType = Enum.CameraType.Custom
			end
		end)
		tw:Play()
	end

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

		-- Focus portrait dialogue camera on NPC (automatically skips when Elder-ton cutscene owns the camera!)
		focusDialogueCamera(screenData)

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
			local btnW = if #choices == 1 then 320 elseif #choices == 2 then 258 elseif #choices == 3 then 214 else 164
			local txtSz = if #choices >= 4 then 15 else 17
			for idx, c in choices do
				local fillCol = InkTheme.COLORS.InkCharcoal
				local rimCol = InkTheme.COLORS.InkWhite
				local btn, fillImg, rimImg = InkTheme.CreateWobblyLabeledButton(
					choicesBox,
					"Choice_" .. tostring(idx),
					UDim2.fromOffset(btnW, 44),
					fillCol,
					c.label,
					txtSz,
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

	local function onCharacterSpawned(char: Model)
		-- Safety: always restore normal player camera on respawn / death so camera can never get stuck Scriptable!
		if dlgCamActive then
			dlgFrame.Visible = false
			practicePill.Visible = false
			activePracticeKey = nil
			LocalPlayer:SetAttribute("MenuModalOpen", false)
			typeToken += 1
			releaseDialogueCamera(true)
		end
		local hum = char:WaitForChild("Humanoid", 8)
		if hum and hum:IsA("Humanoid") then
			hum.Died:Connect(function()
				if dlgFrame.Visible or dlgCamActive then
					dlgFrame.Visible = false
					practicePill.Visible = false
					activePracticeKey = nil
					LocalPlayer:SetAttribute("MenuModalOpen", false)
					typeToken += 1
					releaseDialogueCamera(true)
				end
			end)
		end
		rebuildGuideForCharacter(char)
	end

	LocalPlayer.CharacterAdded:Connect(onCharacterSpawned)
	if LocalPlayer.Character then
		task.spawn(onCharacterSpawned, LocalPlayer.Character)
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

	local skipNextCloseReset = false
	questSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if kind == "DialogueScreen" and typeof(payload) == "table" then
			skipNextCloseReset = false
			showDialogue(payload :: { [string]: any })
		elseif kind == "QuestBanner" and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			local titleText = tostring(data.title or "")
			if titleText ~= "" then
				local bKind: QuestBannerKind = if data.kind == "Started" or data.kind == "Completed"
					then data.kind :: QuestBannerKind
					else "Updated"
				local defaultHeader = if bKind == "Started"
					then "Quest Started"
					elseif bKind == "Completed" then "Quest Completed"
					else "Quest Updated"
				enqueueQuestBanner({
					kind = bKind,
					header = tostring(data.header or defaultHeader),
					title = titleText,
					subtitle = tostring(data.subtitle or ""),
					ready = data.ready == true,
				})
			end
		elseif kind == "CutsceneFinish" and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			skipNextCloseReset = true
			ElderTonCutsceneController.EndCutscene(data.demoAnim == "Wave")
			if typeof(data.bannerTitle) == "string" and data.bannerTitle ~= "" then
				local bKind: QuestBannerKind = if data.bannerKind == "Started" or data.bannerKind == "Completed"
					then data.bannerKind :: QuestBannerKind
					else "Started"
				enqueueQuestBanner({
					kind = bKind,
					header = tostring(data.bannerHeader or "Quest Started"),
					title = data.bannerTitle,
					subtitle = tostring(data.bannerSub or ""),
				})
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
			releaseDialogueCamera(false)
			skipNextCloseReset = false
		elseif kind == "Tracker" and typeof(payload) == "table" then
			applyTracker(payload :: TrackerState)
		end
	end)
end

return QuestHudController
