--!strict
-- Authentic Pilgrammed First-Time Character Customizer (pilgrammed-ui / pilgrammed-core):
--   - Auto-opens when a new Save Slot enters the world (NeedsCustomize == true); skippable via Skip or red X
--   - Left dark warm-charcoal CanvasGroup ink-cloud ("Character"):
--       * Face tab: 3-column Skin Tone palette (30 swatches) + 3-column Classic Roblox Faces grid (22 real thumbnails)
--       * Hair tab: Primary Color & Secondary Color interactive HSV Rainbow + Value pickers + Copy + RGB/Hex inputs,
--                   plus dual side-by-side Classic Roblox Hair columns (Hide Hair + Hair1, Hide Hair2 + Hair2)
--   - Right dark CanvasGroup ink-cloud ("Race" — replaces Tribes):
--       * Starter Races: Human, Undead, Elves (live visual preview including R6 pointed Elf Ears)
--       * Finish & Skip buttons
--   - Live Scriptable front-view camera framing the character cleanly between both ink clouds (drag to orbit).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppearanceCatalog = require(Shared:WaitForChild("AppearanceCatalog"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))

local LocalPlayer = Players.LocalPlayer

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local SANS_BASE = Font.fromEnum(Enum.Font.BuilderSans)
local FONT_SERIF_REG = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
local FONT_SERIF_BOLD = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local FONT_SERIF_ITALIC = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local FONT_SANS_BOLD = Font.new(SANS_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local COLORS = table.freeze({
	CloudWarm = Color3.fromRGB(28, 21, 16),
	CardBg = Color3.fromRGB(22, 23, 28),
	CardHover = Color3.fromRGB(36, 38, 46),
	CardSelected = Color3.fromRGB(44, 48, 58),
	FaceTileBg = Color3.fromRGB(236, 234, 228),
	BorderWhite = Color3.fromRGB(242, 240, 236),
	BorderBlack = Color3.fromRGB(8, 8, 10),
	BorderGold = Color3.fromRGB(255, 222, 102),
	TextMain = Color3.fromRGB(248, 246, 240),
	TextMuted = Color3.fromRGB(192, 188, 180),
	CloseCoral = Color3.fromRGB(226, 76, 82),
	FinishGreen = Color3.fromRGB(76, 114, 66),
	SkipSlate = Color3.fromRGB(42, 42, 50),
})

local RAINBOW_SEQ = ColorSequence.new({
	ColorSequenceKeypoint.new(0.00, Color3.fromHSV(0.00, 1, 1)),
	ColorSequenceKeypoint.new(0.17, Color3.fromHSV(0.17, 1, 1)),
	ColorSequenceKeypoint.new(0.33, Color3.fromHSV(0.33, 1, 1)),
	ColorSequenceKeypoint.new(0.50, Color3.fromHSV(0.50, 1, 1)),
	ColorSequenceKeypoint.new(0.67, Color3.fromHSV(0.67, 1, 1)),
	ColorSequenceKeypoint.new(0.83, Color3.fromHSV(0.83, 1, 1)),
	ColorSequenceKeypoint.new(1.00, Color3.fromHSV(1.00, 1, 1)),
})

type ActiveTab = "Face" | "Hair"

local PilgrammedCustomizerController = {}
local isOpen = false
local internalOpenFn: (() -> ())? = nil

-- ================================================================ Helpers
local function addTextStroke(lbl: GuiObject, thickness: number)
	local st = Instance.new("UIStroke")
	st.Color = COLORS.BorderBlack
	st.Thickness = thickness
	st.Parent = lbl
end

local function colorToHex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function parseColorText(text: string): Color3?
	local trimmed = string.gsub(text, "%s+", "")
	local hex = string.match(trimmed, "^#?(%x%x%x%x%x%x)$")
	if hex then
		local r = tonumber(string.sub(hex, 1, 2), 16)
		local g = tonumber(string.sub(hex, 3, 4), 16)
		local b = tonumber(string.sub(hex, 5, 6), 16)
		if r and g and b then
			return Color3.fromRGB(r, g, b)
		end
	end
	local rs, gs, bs = string.match(trimmed, "^(%d+),(%d+),(%d+)$")
	if rs and gs and bs then
		local r, g, b = tonumber(rs), tonumber(gs), tonumber(bs)
		if r and g and b then
			return Color3.fromRGB(math.clamp(r, 0, 255), math.clamp(g, 0, 255), math.clamp(b, 0, 255))
		end
	end
	return nil
end

-- Seamless CanvasGroup scalloped warm ink-cloud silhouette (exact Pilgrammed aesthetic!)
local function buildWarmInkCloud(parent: Instance, transparency: number, baseZ: number, filigreeSide: "Left" | "Right")
	local holder = Instance.new("CanvasGroup")
	holder.Name = "InkCloudLayer"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.new(1, 52, 1, 52)
	holder.BackgroundTransparency = 1
	holder.GroupTransparency = transparency
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = baseZ
	holder.Parent = parent

	local core = Instance.new("Frame")
	core.Size = UDim2.new(1, -68, 1, -68)
	core.Position = UDim2.fromOffset(34, 34)
	core.BackgroundColor3 = COLORS.CloudWarm
	core.BackgroundTransparency = 0
	core.BorderSizePixel = 0
	core.Active = false
	core.ZIndex = baseZ
	core.Parent = holder
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 26)
	cc.Parent = core

	local lobes: { { x: number, y: number, w: number, h: number } } = {
		{ x = 0.08, y = 0.02, w = 0.28, h = 0.14 },
		{ x = 0.36, y = 0.00, w = 0.30, h = 0.16 },
		{ x = 0.66, y = 0.02, w = 0.28, h = 0.15 },
		{ x = 0.10, y = 0.86, w = 0.28, h = 0.14 },
		{ x = 0.40, y = 0.87, w = 0.30, h = 0.14 },
		{ x = 0.68, y = 0.85, w = 0.26, h = 0.15 },
		{ x = 0.01, y = 0.16, w = 0.14, h = 0.28 },
		{ x = 0.01, y = 0.48, w = 0.14, h = 0.30 },
		{ x = 0.86, y = 0.18, w = 0.14, h = 0.28 },
		{ x = 0.85, y = 0.52, w = 0.15, h = 0.30 },
	}
	for idx, l in lobes do
		local puff = Instance.new("Frame")
		puff.Name = "Lobe_" .. tostring(idx)
		puff.AnchorPoint = Vector2.new(0.5, 0.5)
		puff.Position = UDim2.fromScale(l.x + l.w * 0.5, l.y + l.h * 0.5)
		puff.Size = UDim2.fromScale(l.w, l.h)
		puff.BackgroundColor3 = COLORS.CloudWarm
		puff.BackgroundTransparency = 0
		puff.BorderSizePixel = 0
		puff.Active = false
		puff.ZIndex = baseZ
		puff.Parent = holder
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = puff
	end

	local loops = if filigreeSide == "Left"
		then {
			{ x = 0.16, y = 0.66, sz = 66 },
			{ x = 0.24, y = 0.78, sz = 54 },
			{ x = 0.14, y = 0.86, sz = 46 },
		}
		else {
			{ x = 0.34, y = 0.68, sz = 58 },
			{ x = 0.64, y = 0.74, sz = 64 },
			{ x = 0.46, y = 0.84, sz = 50 },
		}
	for i, lp in loops do
		local ring = Instance.new("Frame")
		ring.Name = "Filigree_" .. tostring(i)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(lp.x, lp.y)
		ring.Size = UDim2.fromOffset(lp.sz, lp.sz)
		ring.BackgroundTransparency = 1
		ring.Active = false
		ring.ZIndex = baseZ + 1
		ring.Parent = holder
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = ring
		local rs = Instance.new("UIStroke")
		rs.Color = Color3.fromRGB(160, 146, 130)
		rs.Thickness = 3.2
		rs.Transparency = 0.84
		rs.Parent = ring
	end
end

local function makeBorderBtn(
	parent: Instance,
	name: string,
	size: UDim2,
	bg: Color3,
	text: string,
	textSize: number,
	zIndex: number
): (TextButton, UIStroke)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.BackgroundColor3 = bg
	b.BorderSizePixel = 1
	b.BorderColor3 = COLORS.BorderBlack
	b.AutoButtonColor = false
	b.FontFace = FONT_SERIF_BOLD
	b.TextSize = textSize
	b.TextColor3 = COLORS.TextMain
	b.Text = text
	b.ZIndex = zIndex
	b.Parent = parent

	local rim = Instance.new("UIStroke")
	rim.Name = "Rim"
	rim.Color = COLORS.BorderWhite
	rim.Thickness = 1.6
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = b

	addTextStroke(b, 1.4)
	return b, rim
end

-- Interactive HSV Rainbow + Value Picker Column (exact Screenshot 2 Primary/Secondary Color picker!)
type ColorPickerHandle = {
	SetColor: (c: Color3) -> (),
	GetColor: () -> Color3,
}

local function buildHsvPickerColumn(
	parent: Instance,
	pos: UDim2,
	titleText: string,
	withCopyBtn: boolean,
	initialColor: Color3,
	onChanged: (c: Color3) -> (),
	onCopyPressed: (() -> ())?
): ColorPickerHandle
	local col = Instance.new("Frame")
	col.Name = titleText .. "_Col"
	col.Position = pos
	col.Size = UDim2.fromOffset(92, 434)
	col.BackgroundTransparency = 1
	col.ZIndex = 6
	col.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Position = UDim2.fromOffset(0, 0)
	lbl.Size = UDim2.fromOffset(92, 34)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = FONT_SERIF_REG
	lbl.TextSize = 15
	lbl.TextWrapped = true
	lbl.TextColor3 = COLORS.TextMain
	lbl.Text = titleText
	lbl.ZIndex = 6
	lbl.Parent = col
	addTextStroke(lbl, 1.4)

	local pickerTopY = 44
	if withCopyBtn then
		local copyBtn = makeBorderBtn(col, "CopyColorBtn", UDim2.fromOffset(86, 26), COLORS.CardBg, "Copy", 14, 7)
		copyBtn.Position = UDim2.fromOffset(3, 38)
		copyBtn.Activated:Connect(function()
			if onCopyPressed then
				onCopyPressed()
			end
		end)
		pickerTopY = 70
	end

	local pickerH = 382 - pickerTopY

	-- Hue (horizontal) + Saturation (vertical) rainbow square
	local hsFrame = Instance.new("TextButton")
	hsFrame.Name = "RainbowArea"
	hsFrame.Position = UDim2.fromOffset(2, pickerTopY)
	hsFrame.Size = UDim2.fromOffset(66, pickerH)
	hsFrame.BackgroundColor3 = Color3.new(1, 1, 1)
	hsFrame.BorderSizePixel = 1
	hsFrame.BorderColor3 = COLORS.BorderBlack
	hsFrame.AutoButtonColor = false
	hsFrame.Text = ""
	hsFrame.ZIndex = 6
	hsFrame.Parent = col

	local rainbowGrad = Instance.new("UIGradient")
	rainbowGrad.Color = RAINBOW_SEQ
	rainbowGrad.Rotation = 0
	rainbowGrad.Parent = hsFrame

	-- White-to-transparent vertical saturation overlay (top = vivid, bottom = pastel/white just like Screenshot 2!)
	local satOverlay = Instance.new("Frame")
	satOverlay.Size = UDim2.fromScale(1, 1)
	satOverlay.BackgroundColor3 = Color3.new(1, 1, 1)
	satOverlay.BorderSizePixel = 0
	satOverlay.Active = false
	satOverlay.ZIndex = 7
	satOverlay.Parent = hsFrame
	local satGrad = Instance.new("UIGradient")
	satGrad.Rotation = 90
	satGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	satGrad.Parent = satOverlay

	local hsDot = Instance.new("Frame")
	hsDot.Name = "HSDot"
	hsDot.AnchorPoint = Vector2.new(0.5, 0.5)
	hsDot.Size = UDim2.fromOffset(10, 10)
	hsDot.BackgroundColor3 = Color3.new(1, 1, 1)
	hsDot.BorderSizePixel = 0
	hsDot.Active = false
	hsDot.ZIndex = 9
	hsDot.Parent = hsFrame
	local hdc = Instance.new("UICorner")
	hdc.CornerRadius = UDim.new(1, 0)
	hdc.Parent = hsDot
	local hds = Instance.new("UIStroke")
	hds.Color = COLORS.BorderBlack
	hds.Thickness = 2
	hds.Parent = hsDot

	-- Brightness / Value vertical strip right next to rainbow
	local valFrame = Instance.new("TextButton")
	valFrame.Name = "ValueStrip"
	valFrame.Position = UDim2.fromOffset(72, pickerTopY)
	valFrame.Size = UDim2.fromOffset(16, pickerH)
	valFrame.BackgroundColor3 = Color3.new(1, 1, 1)
	valFrame.BorderSizePixel = 1
	valFrame.BorderColor3 = COLORS.BorderBlack
	valFrame.AutoButtonColor = false
	valFrame.Text = ""
	valFrame.ZIndex = 6
	valFrame.Parent = col

	local valGrad = Instance.new("UIGradient")
	valGrad.Rotation = 90
	valGrad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0, 0, 0))
	valGrad.Parent = valFrame

	local valBar = Instance.new("Frame")
	valBar.Name = "ValMarker"
	valBar.AnchorPoint = Vector2.new(0.5, 0.5)
	valBar.Size = UDim2.new(1, 4, 0, 5)
	valBar.BackgroundColor3 = COLORS.BorderWhite
	valBar.BorderSizePixel = 0
	valBar.Active = false
	valBar.ZIndex = 9
	valBar.Parent = valFrame
	local vbs = Instance.new("UIStroke")
	vbs.Color = COLORS.BorderBlack
	vbs.Thickness = 1.5
	vbs.Parent = valBar

	-- RGB/Hex input box at bottom
	local hexBox = Instance.new("TextBox")
	hexBox.Name = "HexInput"
	hexBox.Position = UDim2.fromOffset(2, 392)
	hexBox.Size = UDim2.fromOffset(88, 28)
	hexBox.BackgroundColor3 = COLORS.CardBg
	hexBox.BorderSizePixel = 1
	hexBox.BorderColor3 = COLORS.BorderBlack
	hexBox.ClearTextOnFocus = false
	hexBox.FontFace = FONT_SANS_BOLD
	hexBox.TextSize = 12
	hexBox.TextColor3 = COLORS.TextMain
	hexBox.PlaceholderColor3 = COLORS.TextMuted
	hexBox.PlaceholderText = "RGB/Hex"
	hexBox.Text = colorToHex(initialColor)
	hexBox.ZIndex = 7
	hexBox.Parent = col
	local hbr = Instance.new("UIStroke")
	hbr.Color = COLORS.BorderWhite
	hbr.Thickness = 1.2
	hbr.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hbr.Parent = hexBox

	local curH, curS, curV = initialColor:ToHSV()
	local draggingHS = false
	local draggingVal = false

	local function refreshVisuals(fireCallback: boolean)
		local c = Color3.fromHSV(curH, curS, curV)
		hsDot.Position = UDim2.fromScale(curH, 1 - curS)
		valBar.Position = UDim2.fromScale(0.5, 1 - curV)
		valGrad.Color = ColorSequence.new(Color3.fromHSV(curH, curS, 1), Color3.new(0, 0, 0))
		hexBox.Text = colorToHex(c)
		if fireCallback then
			onChanged(c)
		end
	end

	local function updateHSFromPointer(pos2: Vector2)
		local absPos = hsFrame.AbsolutePosition
		local absSize = hsFrame.AbsoluteSize
		if absSize.X <= 1 or absSize.Y <= 1 then
			return
		end
		curH = math.clamp((pos2.X - absPos.X) / absSize.X, 0, 0.999)
		curS = math.clamp(1 - (pos2.Y - absPos.Y) / absSize.Y, 0, 1)
		refreshVisuals(true)
	end

	local function updateValFromPointer(pos2: Vector2)
		local absPos = valFrame.AbsolutePosition
		local absSize = valFrame.AbsoluteSize
		if absSize.Y <= 1 then
			return
		end
		curV = math.clamp(1 - (pos2.Y - absPos.Y) / absSize.Y, 0.04, 1)
		refreshVisuals(true)
	end

	hsFrame.InputBegan:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			draggingHS = true
			updateHSFromPointer(Vector2.new(inp.Position.X, inp.Position.Y))
		end
	end)
	valFrame.InputBegan:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			draggingVal = true
			updateValFromPointer(Vector2.new(inp.Position.X, inp.Position.Y))
		end
	end)
	UserInputService.InputChanged:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
			if draggingHS then
				updateHSFromPointer(Vector2.new(inp.Position.X, inp.Position.Y))
			elseif draggingVal then
				updateValFromPointer(Vector2.new(inp.Position.X, inp.Position.Y))
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			draggingHS = false
			draggingVal = false
		end
	end)

	hexBox.FocusLost:Connect(function()
		local parsed = parseColorText(hexBox.Text)
		if parsed then
			curH, curS, curV = parsed:ToHSV()
			refreshVisuals(true)
		else
			refreshVisuals(false)
		end
	end)

	refreshVisuals(false)

	return {
		SetColor = function(c: Color3)
			curH, curS, curV = c:ToHSV()
			refreshVisuals(false)
		end,
		GetColor = function(): Color3
			return Color3.fromHSV(curH, curS, curV)
		end,
	}
end

-- ================================================================ Public API
function PilgrammedCustomizerController.IsOpen(): boolean
	return isOpen
end

function PilgrammedCustomizerController.Open()
	if internalOpenFn then
		internalOpenFn()
	end
end

-- ================================================================ Main Start
local started = false

function PilgrammedCustomizerController.Start(
	onToast: ((msg: string, col: Color3?) -> ())?,
	onCloseOtherModals: (() -> ())?
)
	if started then
		return
	end
	started = true

	local appearanceAction = Net.WaitForAppearanceActionEvent()
	local profileSync = Net.WaitForProfileSyncEvent()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local old = playerGui:FindFirstChild("PilgrammedCustomizerGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedCustomizerGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 42
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Enabled = false
	gui.Parent = playerGui

	-- Root viewport container (leaves center open for live 3D character + drag-to-rotate!)
	local rootFrame = Instance.new("Frame")
	rootFrame.Name = "CustomizerRoot"
	rootFrame.Size = UDim2.fromScale(1, 1)
	rootFrame.BackgroundTransparency = 1
	rootFrame.Active = false
	rootFrame.Parent = gui

	-- ================================================================ LEFT INK CLOUD: "Character"
	local leftPanel = Instance.new("Frame")
	leftPanel.Name = "CharacterPanel"
	leftPanel.AnchorPoint = Vector2.new(0, 0.5)
	leftPanel.Position = UDim2.new(0, 18, 0.5, 4)
	leftPanel.Size = UDim2.fromOffset(486, 536)
	leftPanel.BackgroundTransparency = 1
	leftPanel.ZIndex = 3
	leftPanel.Parent = rootFrame

	local leftScale = Instance.new("UIScale")
	leftScale.Scale = 1
	leftScale.Parent = leftPanel

	buildWarmInkCloud(leftPanel, 0.14, 2, "Left")

	local charTitle = Instance.new("TextLabel")
	charTitle.Name = "CharacterTitle"
	charTitle.AnchorPoint = Vector2.new(0.5, 0)
	charTitle.Position = UDim2.new(0.5, 0, 0, 8)
	charTitle.Size = UDim2.fromOffset(260, 40)
	charTitle.BackgroundTransparency = 1
	charTitle.FontFace = FONT_SERIF_BOLD
	charTitle.TextSize = 31
	charTitle.TextColor3 = COLORS.TextMain
	charTitle.Text = "Character"
	charTitle.ZIndex = 6
	charTitle.Parent = leftPanel
	addTextStroke(charTitle, 2.2)

	local charHLine = Instance.new("Frame")
	charHLine.Position = UDim2.fromOffset(18, 52)
	charHLine.Size = UDim2.new(1, -36, 0, 2)
	charHLine.BackgroundColor3 = COLORS.BorderWhite
	charHLine.BorderSizePixel = 0
	charHLine.ZIndex = 6
	charHLine.Parent = leftPanel

	-- Coral-red circular X button at top-right of Character cloud (exact Screenshot 1 & 2 position!)
	local closeXBtn = Instance.new("TextButton")
	closeXBtn.Name = "CloseCustomizerBtn"
	closeXBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeXBtn.Position = UDim2.new(1, 10, 0, 8)
	closeXBtn.Size = UDim2.fromOffset(46, 46)
	closeXBtn.BackgroundColor3 = COLORS.CloseCoral
	closeXBtn.BorderSizePixel = 0
	closeXBtn.AutoButtonColor = false
	closeXBtn.FontFace = FONT_SERIF_BOLD
	closeXBtn.TextSize = 24
	closeXBtn.TextColor3 = COLORS.BorderBlack
	closeXBtn.Text = "X"
	closeXBtn.ZIndex = 9
	closeXBtn.Parent = leftPanel
	local xCorner = Instance.new("UICorner")
	xCorner.CornerRadius = UDim.new(1, 0)
	xCorner.Parent = closeXBtn
	local xRim = Instance.new("UIStroke")
	xRim.Color = COLORS.BorderBlack
	xRim.Thickness = 2.8
	xRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	xRim.Parent = closeXBtn

	-- Vertical Face & Hair Tab Buttons on left edge
	local faceTabBtn, faceTabRim = makeBorderBtn(leftPanel, "FaceTabBtn", UDim2.fromOffset(82, 82), COLORS.CardSelected, "Face", 24, 6)
	faceTabBtn.Position = UDim2.fromOffset(16, 68)

	local hairTabBtn, hairTabRim = makeBorderBtn(leftPanel, "HairTabBtn", UDim2.fromOffset(82, 82), COLORS.CardBg, "Hair", 24, 6)
	hairTabBtn.Position = UDim2.fromOffset(16, 166)

	local dragHintLbl = Instance.new("TextLabel")
	dragHintLbl.Position = UDim2.fromOffset(14, 270)
	dragHintLbl.Size = UDim2.fromOffset(86, 86)
	dragHintLbl.BackgroundTransparency = 1
	dragHintLbl.FontFace = FONT_SERIF_ITALIC
	dragHintLbl.TextSize = 12
	dragHintLbl.TextWrapped = true
	dragHintLbl.TextColor3 = COLORS.TextMuted
	dragHintLbl.Text = "Drag screen\nto rotate\ncharacter"
	dragHintLbl.ZIndex = 6
	dragHintLbl.Parent = leftPanel
	addTextStroke(dragHintLbl, 1.2)

	-- ==================== TAB 1: FACE (Skin Palette + Classic Roblox Faces) ====================
	local faceTabBody = Instance.new("Frame")
	faceTabBody.Name = "FaceTabBody"
	faceTabBody.Position = UDim2.fromOffset(108, 64)
	faceTabBody.Size = UDim2.new(1, -120, 1, -78)
	faceTabBody.BackgroundTransparency = 1
	faceTabBody.Visible = true
	faceTabBody.ZIndex = 5
	faceTabBody.Parent = leftPanel

	-- Skin tone 3-column grid (left column)
	local skinScroll = Instance.new("ScrollingFrame")
	skinScroll.Name = "SkinPaletteScroll"
	skinScroll.Position = UDim2.fromOffset(0, 0)
	skinScroll.Size = UDim2.new(0, 102, 1, 0)
	skinScroll.BackgroundTransparency = 1
	skinScroll.BorderSizePixel = 0
	skinScroll.ScrollBarThickness = 4
	skinScroll.ScrollBarImageColor3 = COLORS.BorderWhite
	skinScroll.CanvasSize = UDim2.fromOffset(0, 0)
	skinScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	skinScroll.ZIndex = 6
	skinScroll.Parent = faceTabBody

	local skinPad = Instance.new("UIPadding")
	skinPad.PaddingTop = UDim.new(0, 2)
	skinPad.PaddingLeft = UDim.new(0, 2)
	skinPad.PaddingRight = UDim.new(0, 6)
	skinPad.PaddingBottom = UDim.new(0, 8)
	skinPad.Parent = skinScroll

	local skinGrid = Instance.new("UIGridLayout")
	skinGrid.CellSize = UDim2.fromOffset(26, 26)
	skinGrid.CellPadding = UDim2.fromOffset(5, 8)
	skinGrid.SortOrder = Enum.SortOrder.LayoutOrder
	skinGrid.Parent = skinScroll

	-- Classic Roblox Faces 3-column grid (right side of Face tab)
	local faceScroll = Instance.new("ScrollingFrame")
	faceScroll.Name = "ClassicFacesScroll"
	faceScroll.Position = UDim2.fromOffset(112, 0)
	faceScroll.Size = UDim2.new(1, -112, 1, 0)
	faceScroll.BackgroundTransparency = 1
	faceScroll.BorderSizePixel = 0
	faceScroll.ScrollBarThickness = 5
	faceScroll.ScrollBarImageColor3 = COLORS.BorderWhite
	faceScroll.CanvasSize = UDim2.fromOffset(0, 0)
	faceScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	faceScroll.ZIndex = 6
	faceScroll.Parent = faceTabBody

	local facePad = Instance.new("UIPadding")
	facePad.PaddingTop = UDim.new(0, 2)
	facePad.PaddingLeft = UDim.new(0, 4)
	facePad.PaddingRight = UDim.new(0, 8)
	facePad.PaddingBottom = UDim.new(0, 10)
	facePad.Parent = faceScroll

	local faceGrid = Instance.new("UIGridLayout")
	faceGrid.CellSize = UDim2.fromOffset(72, 72)
	faceGrid.CellPadding = UDim2.fromOffset(8, 8)
	faceGrid.SortOrder = Enum.SortOrder.LayoutOrder
	faceGrid.Parent = faceScroll

	-- ==================== TAB 2: HAIR (Primary & Secondary HSV Pickers + Dual Classic Hair Columns) ====================
	local hairTabBody = Instance.new("Frame")
	hairTabBody.Name = "HairTabBody"
	hairTabBody.Position = UDim2.fromOffset(104, 62)
	hairTabBody.Size = UDim2.new(1, -114, 1, -74)
	hairTabBody.BackgroundTransparency = 1
	hairTabBody.Visible = false
	hairTabBody.ZIndex = 5
	hairTabBody.Parent = leftPanel

	-- Hair Column 1 (Hide Hair + 18 Classic Roblox Hairs)
	local hideHair1Btn, hideHair1Rim = makeBorderBtn(hairTabBody, "HideHair1Btn", UDim2.fromOffset(82, 30), COLORS.CardBg, "Hide Hair", 13, 7)
	hideHair1Btn.Position = UDim2.fromOffset(194, 4)

	local hair1Scroll = Instance.new("ScrollingFrame")
	hair1Scroll.Name = "Hair1Scroll"
	hair1Scroll.Position = UDim2.fromOffset(194, 40)
	hair1Scroll.Size = UDim2.new(0, 84, 1, -46)
	hair1Scroll.BackgroundTransparency = 1
	hair1Scroll.BorderSizePixel = 0
	hair1Scroll.ScrollBarThickness = 4
	hair1Scroll.ScrollBarImageColor3 = COLORS.BorderWhite
	hair1Scroll.CanvasSize = UDim2.fromOffset(0, 0)
	hair1Scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	hair1Scroll.ZIndex = 6
	hair1Scroll.Parent = hairTabBody

	local h1List = Instance.new("UIListLayout")
	h1List.Padding = UDim.new(0, 8)
	h1List.SortOrder = Enum.SortOrder.LayoutOrder
	h1List.Parent = hair1Scroll
	local h1Pad = Instance.new("UIPadding")
	h1Pad.PaddingTop = UDim.new(0, 2)
	h1Pad.PaddingLeft = UDim.new(0, 2)
	h1Pad.PaddingRight = UDim.new(0, 6)
	h1Pad.PaddingBottom = UDim.new(0, 8)
	h1Pad.Parent = hair1Scroll

	-- Hair Column 2 (Hide Hair2 + 18 Classic Roblox Hairs)
	local hideHair2Btn, hideHair2Rim = makeBorderBtn(hairTabBody, "HideHair2Btn", UDim2.fromOffset(82, 30), COLORS.CardBg, "Hide Hair2", 13, 7)
	hideHair2Btn.Position = UDim2.fromOffset(284, 4)

	local hair2Scroll = Instance.new("ScrollingFrame")
	hair2Scroll.Name = "Hair2Scroll"
	hair2Scroll.Position = UDim2.fromOffset(284, 40)
	hair2Scroll.Size = UDim2.new(0, 84, 1, -46)
	hair2Scroll.BackgroundTransparency = 1
	hair2Scroll.BorderSizePixel = 0
	hair2Scroll.ScrollBarThickness = 4
	hair2Scroll.ScrollBarImageColor3 = COLORS.BorderWhite
	hair2Scroll.CanvasSize = UDim2.fromOffset(0, 0)
	hair2Scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	hair2Scroll.ZIndex = 6
	hair2Scroll.Parent = hairTabBody

	local h2List = Instance.new("UIListLayout")
	h2List.Padding = UDim.new(0, 8)
	h2List.SortOrder = Enum.SortOrder.LayoutOrder
	h2List.Parent = hair2Scroll
	local h2Pad = Instance.new("UIPadding")
	h2Pad.PaddingTop = UDim.new(0, 2)
	h2Pad.PaddingLeft = UDim.new(0, 2)
	h2Pad.PaddingRight = UDim.new(0, 6)
	h2Pad.PaddingBottom = UDim.new(0, 8)
	h2Pad.Parent = hair2Scroll

	-- ================================================================ RIGHT INK CLOUD: "Race" (replaces Tribes)
	local rightPanel = Instance.new("Frame")
	rightPanel.Name = "RacePanel"
	rightPanel.AnchorPoint = Vector2.new(1, 0.5)
	rightPanel.Position = UDim2.new(1, -24, 0.5, -10)
	rightPanel.Size = UDim2.fromOffset(238, 300)
	rightPanel.BackgroundTransparency = 1
	rightPanel.ZIndex = 3
	rightPanel.Parent = rootFrame

	local rightScale = Instance.new("UIScale")
	rightScale.Scale = 1
	rightScale.Parent = rightPanel

	buildWarmInkCloud(rightPanel, 0.16, 2, "Right")

	local raceHeader = Instance.new("TextLabel")
	raceHeader.Name = "RaceTitle"
	raceHeader.AnchorPoint = Vector2.new(0.5, 0)
	raceHeader.Position = UDim2.new(0.5, 0, 0, 14)
	raceHeader.Size = UDim2.new(1, -24, 0, 30)
	raceHeader.BackgroundTransparency = 1
	raceHeader.FontFace = FONT_SERIF_BOLD
	raceHeader.TextSize = 22
	raceHeader.TextColor3 = COLORS.TextMain
	raceHeader.Text = "Race"
	raceHeader.ZIndex = 6
	raceHeader.Parent = rightPanel
	addTextStroke(raceHeader, 1.8)

	local raceStack = Instance.new("Frame")
	raceStack.Position = UDim2.fromOffset(18, 52)
	raceStack.Size = UDim2.new(1, -36, 0, 118)
	raceStack.BackgroundTransparency = 1
	raceStack.ZIndex = 6
	raceStack.Parent = rightPanel

	local raceListLayout = Instance.new("UIListLayout")
	raceListLayout.Padding = UDim.new(0, 7)
	raceListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	raceListLayout.Parent = raceStack

	local raceTagline = Instance.new("TextLabel")
	raceTagline.Name = "RaceTagline"
	raceTagline.Position = UDim2.fromOffset(18, 174)
	raceTagline.Size = UDim2.new(1, -36, 0, 38)
	raceTagline.BackgroundTransparency = 1
	raceTagline.FontFace = FONT_SERIF_ITALIC
	raceTagline.TextSize = 13
	raceTagline.TextWrapped = true
	raceTagline.TextColor3 = COLORS.TextMuted
	raceTagline.Text = "Versatile wanderers of Havenbrook."
	raceTagline.ZIndex = 6
	raceTagline.Parent = rightPanel
	addTextStroke(raceTagline, 1.2)

	-- Finish & Skip buttons neatly anchored at bottom of Race panel
	local finishBtn = makeBorderBtn(rightPanel, "FinishBtn", UDim2.fromOffset(96, 36), COLORS.FinishGreen, "Finish", 16, 7)
	finishBtn.Position = UDim2.new(0, 18, 1, -54)

	local skipBtn = makeBorderBtn(rightPanel, "SkipBtn", UDim2.fromOffset(96, 36), COLORS.SkipSlate, "Skip", 16, 7)
	skipBtn.AnchorPoint = Vector2.new(1, 0)
	skipBtn.Position = UDim2.new(1, -18, 1, -54)

	-- ================================================================ State & Throttled Server Preview
	local draft: AppearanceCatalog.AppearanceData = AppearanceCatalog.NewDefault()
	local activeTab: ActiveTab = "Face"
	local pendingPreviewTask: thread? = nil
	local lastPreviewSentAt = 0

	local function pushPreview(immediate: boolean)
		if not isOpen then
			return
		end
		local now = os.clock()
		local elapsed = now - lastPreviewSentAt
		if immediate or elapsed >= 0.09 then
			if pendingPreviewTask then
				task.cancel(pendingPreviewTask)
				pendingPreviewTask = nil
			end
			lastPreviewSentAt = now
			appearanceAction:FireServer("Preview", draft)
		elseif not pendingPreviewTask then
			pendingPreviewTask = task.delay(0.09 - elapsed, function()
				pendingPreviewTask = nil
				if isOpen then
					lastPreviewSentAt = os.clock()
					appearanceAction:FireServer("Preview", draft)
				end
			end)
		end
	end

	-- Track highlights for swatches, faces, hairs, and races
	local skinBtns: { { rgb: AppearanceCatalog.RGBTriplet, rim: UIStroke } } = {}
	local faceBtns: { { id: number, rim: UIStroke } } = {}
	local hair1Btns: { { id: number, rim: UIStroke, btn: TextButton } } = {}
	local hair2Btns: { { id: number, rim: UIStroke, btn: TextButton } } = {}
	local raceBtns: { { id: AppearanceCatalog.RaceId, btn: TextButton, rim: UIStroke } } = {}

	local primaryPicker: ColorPickerHandle
	local secondaryPicker: ColorPickerHandle

	local function refreshSelections()
		-- Tabs
		faceTabBody.Visible = (activeTab == "Face")
		hairTabBody.Visible = (activeTab == "Hair")
		faceTabBtn.BackgroundColor3 = if activeTab == "Face" then COLORS.CardSelected else COLORS.CardBg
		hairTabBtn.BackgroundColor3 = if activeTab == "Hair" then COLORS.CardSelected else COLORS.CardBg
		faceTabRim.Color = if activeTab == "Face" then COLORS.BorderGold else COLORS.BorderWhite
		hairTabRim.Color = if activeTab == "Hair" then COLORS.BorderGold else COLORS.BorderWhite

		-- Skin swatches
		for _, sb in skinBtns do
			local match = (sb.rgb[1] == draft.skinColor[1] and sb.rgb[2] == draft.skinColor[2] and sb.rgb[3] == draft.skinColor[3])
			sb.rim.Color = if match then COLORS.BorderGold else COLORS.BorderWhite
			sb.rim.Thickness = if match then 2.4 else 1.2
		end

		-- Faces
		for _, fb in faceBtns do
			local match = (fb.id == draft.faceId)
			fb.rim.Color = if match then COLORS.BorderGold else COLORS.BorderWhite
			fb.rim.Thickness = if match then 2.6 else 1.6
		end

		-- Hair 1 & Hair 2
		hideHair1Rim.Color = if draft.hair1Id == 0 then COLORS.BorderGold else COLORS.BorderWhite
		hideHair2Rim.Color = if draft.hair2Id == 0 then COLORS.BorderGold else COLORS.BorderWhite
		for _, hb in hair1Btns do
			local match = (hb.id == draft.hair1Id)
			hb.rim.Color = if match then COLORS.BorderGold else COLORS.BorderWhite
			hb.btn.BackgroundColor3 = if match then COLORS.CardSelected else COLORS.CardBg
		end
		for _, hb in hair2Btns do
			local match = (hb.id == draft.hair2Id)
			hb.rim.Color = if match then COLORS.BorderGold else COLORS.BorderWhite
			hb.btn.BackgroundColor3 = if match then COLORS.CardSelected else COLORS.CardBg
		end

		-- Races
		for _, rb in raceBtns do
			local match = (rb.id == draft.race)
			rb.btn.BackgroundColor3 = if match then COLORS.CardSelected else COLORS.CardBg
			rb.rim.Color = if match then COLORS.BorderGold else COLORS.BorderWhite
			rb.rim.Thickness = if match then 2.2 else 1.5
		end
		local rDef = AppearanceCatalog.Races[draft.race]
		if rDef then
			raceTagline.Text = rDef.tagline
		end
	end

	-- Populate Skin Swatches (30)
	for idx, rgb in AppearanceCatalog.SkinPalette do
		local sw = Instance.new("TextButton")
		sw.Name = "Skin_" .. tostring(idx)
		sw.LayoutOrder = idx
		sw.BackgroundColor3 = AppearanceCatalog.ToColor3(rgb)
		sw.BorderSizePixel = 1
		sw.BorderColor3 = COLORS.BorderBlack
		sw.AutoButtonColor = false
		sw.Text = ""
		sw.ZIndex = 7
		sw.Parent = skinScroll
		local rim = Instance.new("UIStroke")
		rim.Color = COLORS.BorderWhite
		rim.Thickness = 1.2
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = sw
		table.insert(skinBtns, { rgb = rgb, rim = rim })

		local chosenRgb = { rgb[1], rgb[2], rgb[3] }
		sw.Activated:Connect(function()
			draft.skinColor = { chosenRgb[1], chosenRgb[2], chosenRgb[3] }
			refreshSelections()
			pushPreview(true)
		end)
	end

	-- Populate Classic Roblox Faces (22 real official Roblox thumbnails!)
	for idx, faceOpt in AppearanceCatalog.Faces do
		local tile = Instance.new("TextButton")
		tile.Name = "Face_" .. tostring(faceOpt.id)
		tile.LayoutOrder = idx
		tile.BackgroundColor3 = COLORS.FaceTileBg
		tile.BorderSizePixel = 1
		tile.BorderColor3 = COLORS.BorderBlack
		tile.AutoButtonColor = false
		tile.Text = ""
		tile.ZIndex = 7
		tile.Parent = faceScroll
		local rim = Instance.new("UIStroke")
		rim.Color = COLORS.BorderWhite
		rim.Thickness = 1.6
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = tile

		local img = Instance.new("ImageLabel")
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(0.88, 0.88)
		img.BackgroundTransparency = 1
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = AppearanceCatalog.GetThumbnailUrl(faceOpt.id)
		img.Active = false
		img.ZIndex = 8
		img.Parent = tile

		table.insert(faceBtns, { id = faceOpt.id, rim = rim })
		local fid = faceOpt.id
		tile.Activated:Connect(function()
			draft.faceId = fid
			refreshSelections()
			pushPreview(true)
		end)
	end

	-- Build Primary & Secondary HSV Color Pickers in Hair Tab
	primaryPicker = buildHsvPickerColumn(
		hairTabBody,
		UDim2.fromOffset(0, 0),
		"Primary\nColor",
		false,
		AppearanceCatalog.ToColor3(draft.hair1Color),
		function(c: Color3)
			draft.hair1Color = AppearanceCatalog.FromColor3(c)
			pushPreview(false)
		end,
		nil
	)
	secondaryPicker = buildHsvPickerColumn(
		hairTabBody,
		UDim2.fromOffset(96, 0),
		"Secondary\nColor",
		true,
		AppearanceCatalog.ToColor3(draft.hair2Color),
		function(c: Color3)
			draft.hair2Color = AppearanceCatalog.FromColor3(c)
			pushPreview(false)
		end,
		function()
			local c1 = primaryPicker.GetColor()
			secondaryPicker.SetColor(c1)
			draft.hair2Color = AppearanceCatalog.FromColor3(c1)
			pushPreview(true)
		end
	)

	-- Populate Dual Classic Roblox Hair Columns (18 real official Roblox hair thumbnails each!)
	local function populateHairColumn(
		scrollParent: ScrollingFrame,
		slotNum: number,
		targetList: { { id: number, rim: UIStroke, btn: TextButton } }
	)
		for idx, hOpt in AppearanceCatalog.Hairs do
			local tile = Instance.new("TextButton")
			tile.Name = string.format("Hair%d_%d", slotNum, hOpt.id)
			tile.LayoutOrder = idx
			tile.Size = UDim2.fromOffset(72, 72)
			tile.BackgroundColor3 = COLORS.CardBg
			tile.BorderSizePixel = 1
			tile.BorderColor3 = COLORS.BorderBlack
			tile.AutoButtonColor = false
			tile.Text = ""
			tile.ZIndex = 7
			tile.Parent = scrollParent

			local rim = Instance.new("UIStroke")
			rim.Color = COLORS.BorderWhite
			rim.Thickness = 1.6
			rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			rim.Parent = tile

			local img = Instance.new("ImageLabel")
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.44)
			img.Size = UDim2.fromScale(0.84, 0.78)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.Image = AppearanceCatalog.GetThumbnailUrl(hOpt.id)
			img.Active = false
			img.ZIndex = 8
			img.Parent = tile

			local nm = Instance.new("TextLabel")
			nm.AnchorPoint = Vector2.new(0.5, 1)
			nm.Position = UDim2.new(0.5, 0, 1, -2)
			nm.Size = UDim2.new(1, -4, 0, 14)
			nm.BackgroundTransparency = 1
			nm.FontFace = FONT_SANS_BOLD
			nm.TextSize = 10
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.TextColor3 = COLORS.TextMain
			nm.Text = hOpt.name
			nm.Active = false
			nm.ZIndex = 9
			nm.Parent = tile
			addTextStroke(nm, 1.1)

			table.insert(targetList, { id = hOpt.id, rim = rim, btn = tile })
			local hid = hOpt.id
			tile.Activated:Connect(function()
				if slotNum == 1 then
					draft.hair1Id = hid
				else
					draft.hair2Id = hid
				end
				refreshSelections()
				pushPreview(true)
			end)
		end
	end

	populateHairColumn(hair1Scroll, 1, hair1Btns)
	populateHairColumn(hair2Scroll, 2, hair2Btns)

	hideHair1Btn.Activated:Connect(function()
		draft.hair1Id = 0
		refreshSelections()
		pushPreview(true)
	end)
	hideHair2Btn.Activated:Connect(function()
		draft.hair2Id = 0
		refreshSelections()
		pushPreview(true)
	end)

	-- Populate Starter Races (Human, Undead, Elves)
	for idx, raceId in AppearanceCatalog.RaceOrder do
		local rDef = AppearanceCatalog.Races[raceId]
		local rb, rRim = makeBorderBtn(raceStack, "Race_" .. raceId, UDim2.new(1, 0, 0, 32), COLORS.CardBg, rDef.displayName, 16, 7)
		rb.LayoutOrder = idx
		table.insert(raceBtns, { id = raceId, btn = rb, rim = rRim })

		rb.Activated:Connect(function()
			draft.race = raceId
			draft.skinColor = { rDef.defaultSkin[1], rDef.defaultSkin[2], rDef.defaultSkin[3] }
			refreshSelections()
			pushPreview(true)
		end)
	end

	faceTabBtn.Activated:Connect(function()
		activeTab = "Face"
		refreshSelections()
	end)
	hairTabBtn.Activated:Connect(function()
		activeTab = "Hair"
		refreshSelections()
	end)

	-- ================================================================ Live Front-View Camera Framing
	local camConn: RBXScriptConnection? = nil
	local orbitYaw = 0
	local draggingCam = false
	local lastDragX = 0

	UserInputService.InputBegan:Connect(function(inp: InputObject, gp: boolean)
		if not isOpen or gp then
			return
		end
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.MouseButton2 then
			draggingCam = true
			lastDragX = inp.Position.X
		end
	end)
	UserInputService.InputChanged:Connect(function(inp: InputObject)
		if not isOpen or not draggingCam then
			return
		end
		if inp.UserInputType == Enum.UserInputType.MouseMovement then
			local dx = inp.Position.X - lastDragX
			lastDragX = inp.Position.X
			orbitYaw -= dx * 0.008
		end
	end)
	UserInputService.InputEnded:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.MouseButton2 then
			draggingCam = false
		end
	end)

	local function stopCameraPreview()
		draggingCam = false
		if camConn then
			camConn:Disconnect()
			camConn = nil
		end
		local cam = workspace.CurrentCamera
		if cam then
			cam.CameraType = Enum.CameraType.Custom
		end
	end

	local function startCameraPreview()
		stopCameraPreview()
		orbitYaw = 0
		camConn = RunService.RenderStepped:Connect(function()
			if not isOpen then
				stopCameraPreview()
				return
			end
			local cam = workspace.CurrentCamera
			local char = LocalPlayer.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if not (cam and hrp and hrp:IsA("BasePart")) then
				return
			end
			cam.CameraType = Enum.CameraType.Scriptable
			-- Frame character cleanly in the open center gap between the Left Character cloud & Right Race cloud!
			local baseCF = CFrame.new(hrp.Position) * CFrame.Angles(0, math.atan2(-hrp.CFrame.LookVector.X, -hrp.CFrame.LookVector.Z) + orbitYaw, 0)
			local camPos = (baseCF * CFrame.new(0.85, 1.15, -7.8)).Position
			local lookTarget = (baseCF * CFrame.new(0.85, 0.35, 0)).Position
			cam.CFrame = CFrame.lookAt(camPos, lookTarget)
		end)
	end

	local function closeCustomizer(actionKind: "Confirm" | "Skip")
		if not isOpen then
			return
		end
		isOpen = false
		if pendingPreviewTask then
			task.cancel(pendingPreviewTask)
			pendingPreviewTask = nil
		end
		gui.Enabled = false
		stopCameraPreview()
		LocalPlayer:SetAttribute("MenuModalOpen", false)
		LocalPlayer:SetAttribute(MovementConfig.AttrLocked, false)
		if LocalPlayer.Character then
			LocalPlayer.Character:SetAttribute(MovementConfig.AttrLocked, false)
		end
		if actionKind == "Confirm" then
			appearanceAction:FireServer("Confirm", draft)
			if onToast then
				onToast("Character saved! (" .. draft.race .. ")", Color3.fromRGB(168, 240, 174))
			end
		else
			appearanceAction:FireServer("Skip")
			if onToast then
				onToast("Skipped customization — welcome to Havenbrook!", Color3.fromRGB(238, 224, 152))
			end
		end
	end

	local function openCustomizer()
		if isOpen or LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
			return
		end
		if onCloseOtherModals then
			onCloseOtherModals()
		end
		isOpen = true
		activeTab = "Face"
		primaryPicker.SetColor(AppearanceCatalog.ToColor3(draft.hair1Color))
		secondaryPicker.SetColor(AppearanceCatalog.ToColor3(draft.hair2Color))
		refreshSelections()

		LocalPlayer:SetAttribute("MenuModalOpen", true)
		LocalPlayer:SetAttribute(MovementConfig.AttrLocked, true)
		if LocalPlayer.Character then
			LocalPlayer.Character:SetAttribute(MovementConfig.AttrLocked, true)
		end
		gui.Enabled = true
		startCameraPreview()
	end

	internalOpenFn = openCustomizer

	finishBtn.Activated:Connect(function()
		closeCustomizer("Confirm")
	end)
	skipBtn.Activated:Connect(function()
		closeCustomizer("Skip")
	end)
	closeXBtn.Activated:Connect(function()
		closeCustomizer("Confirm")
	end)

	-- Hover polish on red X
	local xScale = Instance.new("UIScale")
	xScale.Scale = 1
	xScale.Parent = closeXBtn
	local popIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local popOut = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	closeXBtn.MouseEnter:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(xScale, popIn, { Scale = 1.10 }):Play()
		end
	end)
	closeXBtn.MouseLeave:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(xScale, popOut, { Scale = 1.0 }):Play()
		end
	end)

	-- Auto-open when a brand-new Save Slot activates with appearance.customized == false!
	local function tryAutoOpenIfNeeded()
		if LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil and LocalPlayer:GetAttribute("NeedsCustomize") == true then
			task.delay(0.35, function()
				if not isOpen and LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil and LocalPlayer:GetAttribute("NeedsCustomize") == true then
					openCustomizer()
				end
			end)
		end
	end

	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if (kind == "Snapshot" or kind == "SlotReady") and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			if typeof(data.slot) == "table" then
				local slotTbl = data.slot :: { [string]: any }
				draft = AppearanceCatalog.Sanitize(slotTbl.appearance)
				if not draft.customized and LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil then
					tryAutoOpenIfNeeded()
				end
			end
		end
	end)

	LocalPlayer:GetAttributeChangedSignal("NeedsCustomize"):Connect(tryAutoOpenIfNeeded)
	LocalPlayer:GetAttributeChangedSignal("ActiveSaveSlot"):Connect(tryAutoOpenIfNeeded)

	-- Responsive clamped UIScale
	local function updateScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local ls = math.clamp(math.min((vp.X * 0.44) / 500, (vp.Y * 0.86) / 550), 0.56, 1.12)
		local rs = math.clamp(math.min((vp.X * 0.24) / 250, (vp.Y * 0.80) / 320), 0.62, 1.12)
		leftScale.Scale = ls
		rightScale.Scale = rs
	end
	updateScale()
	local cam0 = workspace.CurrentCamera
	if cam0 then
		cam0:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local c = workspace.CurrentCamera
		if c then
			c:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
			updateScale()
		end
	end)
end

return PilgrammedCustomizerController
