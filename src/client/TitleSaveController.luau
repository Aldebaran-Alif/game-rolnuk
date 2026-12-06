--!strict
-- Pilgrammed-inspired Title Screen, 5 Save File Slots (File 1..5), Top-Left Utility Buttons,
-- and Settings Modal (Damage Numbers, Quest Guide Beam, Show DPS, Reduced Motion, Manual Save).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local LocalPlayer = Players.LocalPlayer
local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local FONT_BOLD = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local FONT_ITALIC = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

local TitleSaveController = {}

type SlotMeta = {
	exists: boolean,
	level: number?,
	gold: number?,
	bankGold: number?,
	playSeconds: number?,
	createdAt: number?,
	lastPlayed: number?,
	tutorialState: string?,
}

local function formatPlayTime(sec: number): string
	local s = math.max(0, math.floor(sec))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local r = s % 60
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%02dm %02ds", m, r)
end

local function formatUnixDate(ts: number?): string
	if not ts or ts <= 0 then
		return "New File"
	end
	local ok, formatted = pcall(function()
		return os.date("%b %d, %H:%M", ts)
	end)
	return if ok and typeof(formatted) == "string" then formatted else "Saved"
end

local function makeBorderedFrame(parent: Instance, name: string, bg: Color3, rimCol: Color3, rimThick: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = bg
	f.BorderSizePixel = 0
	f.Parent = parent

	local st = Instance.new("UIStroke")
	st.Color = rimCol
	st.Thickness = rimThick
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = f
	return f
end

local started = false

function TitleSaveController.Start(showToast: ((string, Color3?) -> ())?)
	if started then
		return
	end
	started = true

	local saveSlotAction = Net.WaitForSaveSlotActionEvent()
	local profileSync = Net.WaitForProfileSyncEvent()
	local settingsAction = Net.WaitForSettingsActionEvent()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	for _, oldName in { "PilgrammedTitleGui", "PilgrammedUtilityGui" } do
		local old = playerGui:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end

	-- ================================================================ 1. Full-bleed Title & 5 Save Files Screen
	local titleGui = Instance.new("ScreenGui")
	titleGui.Name = "PilgrammedTitleGui"
	titleGui.ResetOnSpawn = false
	titleGui.DisplayOrder = 90
	titleGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	titleGui.ScreenInsets = Enum.ScreenInsets.None
	titleGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	titleGui.Parent = playerGui

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "TitleBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(16, 44, 118)
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.ZIndex = 1
	backdrop.Parent = titleGui

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Rotation = 128
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(22, 62, 152)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(12, 34, 92)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 18, 48)),
	})
	bgGrad.Parent = backdrop

	local centerPanel = Instance.new("Frame")
	centerPanel.Name = "SaveSelectRoot"
	centerPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	centerPanel.Position = UDim2.fromScale(0.5, 0.5)
	centerPanel.Size = UDim2.fromOffset(700, 440)
	centerPanel.BackgroundTransparency = 1
	centerPanel.ZIndex = 2
	centerPanel.Parent = titleGui

	local titleScale = Instance.new("UIScale")
	titleScale.Scale = 1
	titleScale.Parent = centerPanel

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "GameTitle"
	titleLbl.Position = UDim2.fromOffset(0, 0)
	titleLbl.Size = UDim2.new(1, 0, 0, 52)
	titleLbl.BackgroundTransparency = 1
	titleLbl.FontFace = FONT_BOLD
	titleLbl.TextSize = 44
	titleLbl.TextColor3 = Color3.fromRGB(255, 246, 214)
	titleLbl.Text = "HAVENBROOK"
	titleLbl.ZIndex = 3
	titleLbl.Parent = centerPanel

	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(8, 12, 26)
	titleStroke.Thickness = 3.2
	titleStroke.Parent = titleLbl

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(0, 50)
	subLbl.Size = UDim2.new(1, 0, 0, 22)
	subLbl.BackgroundTransparency = 1
	subLbl.FontFace = FONT_ITALIC
	subLbl.TextSize = 15
	subLbl.TextColor3 = Color3.fromRGB(190, 216, 255)
	subLbl.Text = "Select a Save File to begin your adventure"
	subLbl.ZIndex = 3
	subLbl.Parent = centerPanel

	-- Left Column: 5 Save File Rows (File 1..5)
	local filesCol = makeBorderedFrame(centerPanel, "FilesColumn", Color3.fromRGB(16, 16, 22), Color3.fromRGB(232, 232, 240), 1.8)
	filesCol.Position = UDim2.fromOffset(0, 86)
	filesCol.Size = UDim2.fromOffset(370, 344)
	filesCol.BackgroundTransparency = 0.08
	filesCol.ZIndex = 3

	local filesHeader = Instance.new("TextLabel")
	filesHeader.Position = UDim2.fromOffset(14, 10)
	filesHeader.Size = UDim2.new(1, -28, 0, 24)
	filesHeader.BackgroundTransparency = 1
	filesHeader.FontFace = FONT_BOLD
	filesHeader.TextSize = 16
	filesHeader.TextXAlignment = Enum.TextXAlignment.Left
	filesHeader.TextColor3 = Color3.fromRGB(255, 228, 134)
	filesHeader.Text = "SAVE FILES"
	filesHeader.ZIndex = 4
	filesHeader.Parent = filesCol

	local filesList = Instance.new("Frame")
	filesList.Position = UDim2.fromOffset(12, 42)
	filesList.Size = UDim2.new(1, -24, 1, -54)
	filesList.BackgroundTransparency = 1
	filesList.ZIndex = 4
	filesList.Parent = filesCol

	local fLayout = Instance.new("UIListLayout")
	fLayout.Padding = UDim.new(0, 8)
	fLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fLayout.Parent = filesList

	-- Right Column: Selected File Details + PLAY! button
	local detailCol = makeBorderedFrame(centerPanel, "DetailColumn", Color3.fromRGB(16, 16, 22), Color3.fromRGB(232, 232, 240), 1.8)
	detailCol.Position = UDim2.fromOffset(386, 86)
	detailCol.Size = UDim2.fromOffset(314, 344)
	detailCol.BackgroundTransparency = 0.08
	detailCol.ZIndex = 3

	local detailTitle = Instance.new("TextLabel")
	detailTitle.Position = UDim2.fromOffset(16, 14)
	detailTitle.Size = UDim2.new(1, -32, 0, 28)
	detailTitle.BackgroundTransparency = 1
	detailTitle.FontFace = FONT_BOLD
	detailTitle.TextSize = 22
	detailTitle.TextXAlignment = Enum.TextXAlignment.Left
	detailTitle.TextColor3 = Color3.fromRGB(255, 232, 148)
	detailTitle.Text = "File 1"
	detailTitle.ZIndex = 4
	detailTitle.Parent = detailCol

	local detailBody = Instance.new("TextLabel")
	detailBody.Position = UDim2.fromOffset(16, 52)
	detailBody.Size = UDim2.new(1, -32, 0, 150)
	detailBody.BackgroundTransparency = 1
	detailBody.FontFace = FONT_BOLD
	detailBody.TextSize = 14
	detailBody.TextXAlignment = Enum.TextXAlignment.Left
	detailBody.TextYAlignment = Enum.TextYAlignment.Top
	detailBody.TextWrapped = true
	detailBody.TextColor3 = Color3.fromRGB(232, 236, 244)
	detailBody.Text = "Loading save data..."
	detailBody.ZIndex = 4
	detailBody.Parent = detailCol

	local studioNote = Instance.new("TextLabel")
	studioNote.Position = UDim2.fromOffset(16, 204)
	studioNote.Size = UDim2.new(1, -32, 0, 20)
	studioNote.BackgroundTransparency = 1
	studioNote.FontFace = FONT_ITALIC
	studioNote.TextSize = 11
	studioNote.TextXAlignment = Enum.TextXAlignment.Left
	studioNote.TextColor3 = Color3.fromRGB(168, 204, 248)
	studioNote.Text = "Autosaves every 45s & on leave"
	studioNote.ZIndex = 4
	studioNote.Parent = detailCol

	local playBtn = Instance.new("TextButton")
	playBtn.Name = "PlaySlotBtn"
	playBtn.Position = UDim2.fromOffset(16, 236)
	playBtn.Size = UDim2.new(1, -32, 0, 48)
	playBtn.BackgroundColor3 = Color3.fromRGB(48, 142, 74)
	playBtn.BorderSizePixel = 0
	playBtn.FontFace = FONT_BOLD
	playBtn.TextSize = 22
	playBtn.TextColor3 = Color3.new(1, 1, 1)
	playBtn.Text = "PLAY!"
	playBtn.ZIndex = 4
	playBtn.Parent = detailCol
	local playRim = Instance.new("UIStroke")
	playRim.Color = Color3.fromRGB(214, 255, 224)
	playRim.Thickness = 1.8
	playRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	playRim.Parent = playBtn

	local resetBtn = Instance.new("TextButton")
	resetBtn.Name = "ResetSlotBtn"
	resetBtn.Position = UDim2.fromOffset(16, 294)
	resetBtn.Size = UDim2.new(1, -32, 0, 34)
	resetBtn.BackgroundColor3 = Color3.fromRGB(84, 30, 36)
	resetBtn.BorderSizePixel = 0
	resetBtn.FontFace = FONT_BOLD
	resetBtn.TextSize = 13
	resetBtn.TextColor3 = Color3.fromRGB(255, 208, 212)
	resetBtn.Text = "Reset Save File"
	resetBtn.ZIndex = 4
	resetBtn.Parent = detailCol
	local resetRim = Instance.new("UIStroke")
	resetRim.Color = Color3.fromRGB(224, 108, 118)
	resetRim.Thickness = 1.3
	resetRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	resetRim.Parent = resetBtn

	local slotMetaMap: { [string]: SlotMeta } = {}
	local selectedSlotId = "1"
	local pendingResetConfirm = false
	local menuReceived = false

	type SlotRow = { btn: TextButton, rim: UIStroke, title: TextLabel, info: TextLabel }
	local slotRows: { [string]: SlotRow } = {}

	local function refreshSelectionUI()
		pendingResetConfirm = false
		resetBtn.Text = "Reset Save File"

		for i = 1, 5 do
			local sid = tostring(i)
			local row = slotRows[sid]
			local meta = slotMetaMap[sid]
			local isSel = (sid == selectedSlotId)
			if row then
				row.btn.BackgroundColor3 = if isSel then Color3.fromRGB(36, 52, 86) else Color3.fromRGB(24, 24, 32)
				row.rim.Color = if isSel then Color3.fromRGB(255, 226, 124) else Color3.fromRGB(168, 172, 186)
				row.rim.Thickness = if isSel then 2.0 else 1.2
				if meta and meta.exists then
					row.info.Text = string.format("Lv. %d  |  %dG  |  %s", meta.level or 1, (meta.gold or 0) + (meta.bankGold or 0), formatPlayTime(meta.playSeconds or 0))
					row.info.TextColor3 = Color3.fromRGB(222, 232, 246)
				else
					row.info.Text = "EMPTY FILE — Click Load to start"
					row.info.TextColor3 = Color3.fromRGB(154, 162, 178)
				end
			end
		end

		local selMeta = slotMetaMap[selectedSlotId]
		detailTitle.Text = "File " .. selectedSlotId
		if selMeta and selMeta.exists then
			detailBody.Text = string.format(
				"Level: %d\nCarried Gold: %d G\nBank Gold: %d G (Safe)\nPlay Time: %s\nLast Played: %s\nTutorial: %s",
				selMeta.level or 1,
				selMeta.gold or 0,
				selMeta.bankGold or 0,
				formatPlayTime(selMeta.playSeconds or 0),
				formatUnixDate(selMeta.lastPlayed),
				tostring(selMeta.tutorialState or "Pending")
			)
			playBtn.Text = "PLAY!"
			resetBtn.Visible = true
		else
			detailBody.Text = "Empty Save Slot\n\nStarts a fresh adventure inside Echoing Grotto with Elder-ton (tutorial optional).\n\nProgress autosaves automatically!"
			playBtn.Text = "NEW GAME!"
			resetBtn.Visible = false
		end
	end

	for i = 1, 5 do
		local sid = tostring(i)
		local rowBtn = Instance.new("TextButton")
		rowBtn.Name = "FileRow" .. sid
		rowBtn.LayoutOrder = i
		rowBtn.Size = UDim2.new(1, 0, 0, 52)
		rowBtn.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
		rowBtn.BorderSizePixel = 0
		rowBtn.AutoButtonColor = false
		rowBtn.Text = ""
		rowBtn.ZIndex = 4
		rowBtn.Parent = filesList

		local rim = Instance.new("UIStroke")
		rim.Color = Color3.fromRGB(168, 172, 186)
		rim.Thickness = 1.2
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = rowBtn

		local tLbl = Instance.new("TextLabel")
		tLbl.Position = UDim2.fromOffset(12, 6)
		tLbl.Size = UDim2.new(1, -76, 0, 20)
		tLbl.BackgroundTransparency = 1
		tLbl.FontFace = FONT_BOLD
		tLbl.TextSize = 15
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.TextColor3 = Color3.fromRGB(255, 244, 212)
		tLbl.Text = "File " .. sid
		tLbl.Active = false
		tLbl.ZIndex = 5
		tLbl.Parent = rowBtn

		local iLbl = Instance.new("TextLabel")
		iLbl.Position = UDim2.fromOffset(12, 27)
		iLbl.Size = UDim2.new(1, -76, 0, 18)
		iLbl.BackgroundTransparency = 1
		iLbl.FontFace = FONT_BOLD
		iLbl.TextSize = 12
		iLbl.TextXAlignment = Enum.TextXAlignment.Left
		iLbl.TextColor3 = Color3.fromRGB(168, 174, 188)
		iLbl.Text = "Loading..."
		iLbl.Active = false
		iLbl.ZIndex = 5
		iLbl.Parent = rowBtn

		local loadTag = Instance.new("TextLabel")
		loadTag.AnchorPoint = Vector2.new(1, 0.5)
		loadTag.Position = UDim2.new(1, -10, 0.5, 0)
		loadTag.Size = UDim2.fromOffset(54, 24)
		loadTag.BackgroundColor3 = Color3.fromRGB(36, 42, 58)
		loadTag.BorderSizePixel = 0
		loadTag.FontFace = FONT_BOLD
		loadTag.TextSize = 12
		loadTag.TextColor3 = Color3.fromRGB(236, 242, 255)
		loadTag.Text = "Load"
		loadTag.Active = false
		loadTag.ZIndex = 5
		loadTag.Parent = rowBtn
		local ltRim = Instance.new("UIStroke")
		ltRim.Color = Color3.fromRGB(184, 198, 224)
		ltRim.Thickness = 1
		ltRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ltRim.Parent = loadTag

		rowBtn.Activated:Connect(function()
			selectedSlotId = sid
			refreshSelectionUI()
		end)

		slotRows[sid] = { btn = rowBtn, rim = rim, title = tLbl, info = iLbl }
	end

	playBtn.Activated:Connect(function()
		playBtn.Text = "LOADING..."
		saveSlotAction:FireServer("PlaySlot", selectedSlotId)
	end)

	resetBtn.Activated:Connect(function()
		if not pendingResetConfirm then
			pendingResetConfirm = true
			resetBtn.Text = "Click Again to Confirm Reset"
			return
		end
		pendingResetConfirm = false
		resetBtn.Text = "Resetting..."
		saveSlotAction:FireServer("ResetSlot", selectedSlotId)
	end)

	-- ================================================================ 2. Top-Left Utility Bar & Settings Modal
	local utilGui = Instance.new("ScreenGui")
	utilGui.Name = "PilgrammedUtilityGui"
	utilGui.ResetOnSpawn = false
	utilGui.DisplayOrder = 40
	utilGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	utilGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	utilGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	utilGui.Enabled = false
	utilGui.Parent = playerGui

	local topBar = Instance.new("Frame")
	topBar.Name = "UtilityButtons"
	topBar.Position = UDim2.fromOffset(14, 14)
	topBar.Size = UDim2.fromOffset(186, 32)
	topBar.BackgroundTransparency = 1
	topBar.Parent = utilGui

	local tbLayout = Instance.new("UIListLayout")
	tbLayout.FillDirection = Enum.FillDirection.Horizontal
	tbLayout.Padding = UDim.new(0, 8)
	tbLayout.Parent = topBar

	local function makeUtilBtn(name: string, label: string, width: number): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.fromOffset(width, 30)
		b.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
		b.BackgroundTransparency = 0.14
		b.BorderSizePixel = 0
		b.FontFace = FONT_BOLD
		b.TextSize = 13
		b.TextColor3 = Color3.fromRGB(244, 244, 250)
		b.Text = label
		b.Parent = topBar
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(228, 228, 236)
		st.Thickness = 1.4
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = b
		return b
	end

	local settingsBtn = makeUtilBtn("SettingsBtn", "Settings", 86)
	local saveBtn = makeUtilBtn("SaveNowBtn", "Save", 68)

	-- Settings Modal with opaque click-shield backdrop
	local settingsOverlay = Instance.new("TextButton")
	settingsOverlay.Name = "SettingsBackdrop"
	settingsOverlay.Size = UDim2.fromScale(1, 1)
	settingsOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
	settingsOverlay.BackgroundTransparency = 0.45
	settingsOverlay.BorderSizePixel = 0
	settingsOverlay.AutoButtonColor = false
	settingsOverlay.Text = ""
	settingsOverlay.Visible = false
	settingsOverlay.ZIndex = 20
	settingsOverlay.Parent = utilGui

	local settingsWin = makeBorderedFrame(settingsOverlay, "SettingsWindow", Color3.fromRGB(16, 16, 22), Color3.fromRGB(236, 236, 244), 2.0)
	settingsWin.AnchorPoint = Vector2.new(0.5, 0.5)
	settingsWin.Position = UDim2.fromScale(0.5, 0.5)
	settingsWin.Size = UDim2.fromOffset(420, 356)
	settingsWin.ZIndex = 21

	local sHeader = Instance.new("TextLabel")
	sHeader.Position = UDim2.fromOffset(16, 12)
	sHeader.Size = UDim2.new(1, -60, 0, 28)
	sHeader.BackgroundTransparency = 1
	sHeader.FontFace = FONT_BOLD
	sHeader.TextSize = 20
	sHeader.TextXAlignment = Enum.TextXAlignment.Left
	sHeader.TextColor3 = Color3.fromRGB(255, 228, 134)
	sHeader.Text = "SETTINGS"
	sHeader.ZIndex = 22
	sHeader.Parent = settingsWin

	local closeSettingsBtn = Instance.new("TextButton")
	closeSettingsBtn.AnchorPoint = Vector2.new(1, 0)
	closeSettingsBtn.Position = UDim2.new(1, -10, 0, 10)
	closeSettingsBtn.Size = UDim2.fromOffset(30, 30)
	closeSettingsBtn.BackgroundColor3 = Color3.fromRGB(224, 72, 86)
	closeSettingsBtn.BorderSizePixel = 0
	closeSettingsBtn.FontFace = FONT_BOLD
	closeSettingsBtn.TextSize = 16
	closeSettingsBtn.TextColor3 = Color3.new(1, 1, 1)
	closeSettingsBtn.Text = "X"
	closeSettingsBtn.ZIndex = 22
	closeSettingsBtn.Parent = settingsWin

	local toggleList = Instance.new("Frame")
	toggleList.Position = UDim2.fromOffset(16, 52)
	toggleList.Size = UDim2.new(1, -32, 0, 184)
	toggleList.BackgroundTransparency = 1
	toggleList.ZIndex = 22
	toggleList.Parent = settingsWin

	local tLayout = Instance.new("UIListLayout")
	tLayout.Padding = UDim.new(0, 8)
	tLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tLayout.Parent = toggleList

	local currentSettings: { [string]: boolean } = {
		damageNumbers = true,
		guideBeam = true,
		showDps = true,
		reducedMotion = false,
	}
	local toggleButtons: { [string]: TextButton } = {}

	local toggleSpecs: { { key: string, label: string } } = {
		{ key = "damageNumbers", label = "Damage Numbers" },
		{ key = "guideBeam", label = "Quest Guide Beam" },
		{ key = "showDps", label = "Show DPS Counter" },
		{ key = "reducedMotion", label = "Reduced Motion" },
	}

	local function refreshToggleButtons()
		for _, spec in toggleSpecs do
			local btn = toggleButtons[spec.key]
			local on = currentSettings[spec.key] == true
			if btn then
				btn.Text = if on then "ON" else "OFF"
				btn.BackgroundColor3 = if on then Color3.fromRGB(48, 134, 74) else Color3.fromRGB(68, 34, 40)
			end
		end
	end

	for idx, spec in toggleSpecs do
		local row = makeBorderedFrame(toggleList, "Toggle_" .. spec.key, Color3.fromRGB(24, 24, 32), Color3.fromRGB(110, 114, 128), 1.1)
		row.LayoutOrder = idx
		row.Size = UDim2.new(1, 0, 0, 38)
		row.ZIndex = 22

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.fromOffset(12, 0)
		lbl.Size = UDim2.new(1, -96, 1, 0)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_BOLD
		lbl.TextSize = 14
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = Color3.fromRGB(238, 240, 248)
		lbl.Text = spec.label
		lbl.ZIndex = 23
		lbl.Parent = row

		local tb = Instance.new("TextButton")
		tb.AnchorPoint = Vector2.new(1, 0.5)
		tb.Position = UDim2.new(1, -8, 0.5, 0)
		tb.Size = UDim2.fromOffset(66, 26)
		tb.BackgroundColor3 = Color3.fromRGB(48, 134, 74)
		tb.BorderSizePixel = 0
		tb.FontFace = FONT_BOLD
		tb.TextSize = 13
		tb.TextColor3 = Color3.new(1, 1, 1)
		tb.Text = "ON"
		tb.ZIndex = 23
		tb.Parent = row

		local k = spec.key
		tb.Activated:Connect(function()
			local nextVal = not (currentSettings[k] == true)
			currentSettings[k] = nextVal
			refreshToggleButtons()
			settingsAction:FireServer(k, nextVal)
		end)
		toggleButtons[k] = tb
	end

	local modalSaveBtn = Instance.new("TextButton")
	modalSaveBtn.Position = UDim2.fromOffset(16, 246)
	modalSaveBtn.Size = UDim2.new(1, -32, 0, 36)
	modalSaveBtn.BackgroundColor3 = Color3.fromRGB(44, 86, 152)
	modalSaveBtn.BorderSizePixel = 0
	modalSaveBtn.FontFace = FONT_BOLD
	modalSaveBtn.TextSize = 14
	modalSaveBtn.TextColor3 = Color3.new(1, 1, 1)
	modalSaveBtn.Text = "Save Progress Now"
	modalSaveBtn.ZIndex = 22
	modalSaveBtn.Parent = settingsWin
	local msRim = Instance.new("UIStroke")
	msRim.Color = Color3.fromRGB(168, 212, 255)
	msRim.Thickness = 1.4
	msRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	msRim.Parent = modalSaveBtn

	local controlsRef = Instance.new("TextLabel")
	controlsRef.Position = UDim2.fromOffset(16, 290)
	controlsRef.Size = UDim2.new(1, -32, 0, 56)
	controlsRef.BackgroundTransparency = 1
	controlsRef.FontFace = FONT_BOLD
	controlsRef.TextSize = 11
	controlsRef.TextWrapped = true
	controlsRef.TextXAlignment = Enum.TextXAlignment.Left
	controlsRef.TextColor3 = Color3.fromRGB(190, 198, 214)
	controlsRef.Text = "Controls:  Click = Attack   |   R = Heavy   |   F = Block / Parry\nQ = Roll (Ground) / Dive (Air)   |   Ctrl = Sprint   |   1-9 = Hotbar   |   E = Interact"
	controlsRef.ZIndex = 22
	controlsRef.Parent = settingsWin

	local function setSettingsOpen(open: boolean)
		settingsOverlay.Visible = open
		LocalPlayer:SetAttribute("MenuModalOpen", open)
	end

	settingsBtn.Activated:Connect(function()
		setSettingsOpen(not settingsOverlay.Visible)
	end)
	closeSettingsBtn.Activated:Connect(function()
		setSettingsOpen(false)
	end)
	settingsOverlay.Activated:Connect(function()
		setSettingsOpen(false)
	end)
	saveBtn.Activated:Connect(function()
		saveSlotAction:FireServer("SaveNow")
		if showToast then
			showToast("Saving progress...", Color3.fromRGB(166, 224, 255))
		end
	end)
	modalSaveBtn.Activated:Connect(function()
		saveSlotAction:FireServer("SaveNow")
		if showToast then
			showToast("Saving progress...", Color3.fromRGB(166, 224, 255))
		end
	end)

	-- Responsive scaling for Title Screen
	local function updateTitleScale()
		local cam = workspace.CurrentCamera
		if cam then
			local byH = (cam.ViewportSize.Y * 0.88) / 460
			local byW = (cam.ViewportSize.X * 0.92) / 720
			titleScale.Scale = math.clamp(math.min(byH, byW), 0.62, 1.15)
		end
	end
	updateTitleScale()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateTitleScale)
	end

	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if typeof(payload) ~= "table" then
			return
		end
		local data = payload :: { [string]: any }
		if kind == "SaveMenu" then
			menuReceived = true
			if typeof(data.slots) == "table" then
				slotMetaMap = data.slots :: { [string]: SlotMeta }
			end
			if typeof(data.defaultSlot) == "string" then
				selectedSlotId = data.defaultSlot
			end
			if data.localFallback == true then
				studioNote.Text = "Studio local session (enable API Services for cloud save)"
			else
				studioNote.Text = "Cloud DataStore active — autosaves every 45s & on leave"
			end
			refreshSelectionUI()
			titleGui.Enabled = true
		elseif kind == "SlotReady" then
			menuReceived = true
			if typeof(data.settings) == "table" then
				for k, v in data.settings :: { [string]: any } do
					if typeof(v) == "boolean" then
						currentSettings[k] = v
					end
				end
				refreshToggleButtons()
			end
			utilGui.Enabled = true
			LocalPlayer:SetAttribute("MenuModalOpen", false)
			local tw = TweenService:Create(backdrop, TweenInfo.new(0.28), { BackgroundTransparency = 1 })
			tw:Play()
			centerPanel.Visible = false
			tw.Completed:Once(function()
				titleGui.Enabled = false
				backdrop.BackgroundTransparency = 0
				centerPanel.Visible = true
			end)
			if showToast then
				showToast("Loaded Save File " .. tostring(data.slotId or "1") .. "!", Color3.fromRGB(168, 246, 178))
			end
		elseif kind == "Snapshot" then
			if typeof(data.settings) == "table" then
				for k, v in data.settings :: { [string]: any } do
					if typeof(v) == "boolean" then
						currentSettings[k] = v
					end
				end
				refreshToggleButtons()
			end
		elseif kind == "SavedNotice" then
			if showToast then
				showToast("Progress Saved!", Color3.fromRGB(154, 232, 255))
			end
		end
	end)

	-- Request SaveMenu immediately on join (and retry once if server was still claiming lease)
	saveSlotAction:FireServer("RequestMenu")
	task.delay(0.75, function()
		if not menuReceived and LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
			saveSlotAction:FireServer("RequestMenu")
		end
	end)
end

return TitleSaveController
