--!strict
-- Authentic Pilgrammed RPG/Fantasy HUD (pilgrammed-ui):
--   - Ornate Dual Vital Bars (50/50 split-gloss Red HP + Royal Blue Mana) with symmetrical
--     hand-drawn-style white-on-black filigree scrollwork flourishing around outer corners!
--   - Whisper-thin hairline EXP progress bar above HP/Mana (zero bulky boxes!)
--   - Bottom-Left hand-drawn Yellow Gold Money Sack + crisp serif gold readout (100% transparent bg!)
--   - Bottom-Right-of-Hotbar live "0 DPS" counter (100% transparent bg!)
--   - Full-bleed low-alpha crimson HitFlash (ScreenInsets.None) + clean Pilgrammed Toast stack.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local BAR_WIDTH = 224
local BAR_HEIGHT = 22
local BAR_GAP = 14

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local PilgrammedStatusHud = {}

type DamageSample = { t: number, dmg: number }
local dpsSamples: { DamageSample } = {}

function PilgrammedStatusHud.ShowToast(_message: string, _color: Color3?)
end

function PilgrammedStatusHud.RecordDamage(dmg: number)
	if dmg > 0 then
		table.insert(dpsSamples, { t = os.clock(), dmg = dmg })
	end
end

type BarWidgets = {
	outer: Frame,
	ghostFill: Frame,
	mainFill: Frame,
	label: TextLabel,
}

-- Hand-drawn 18x18 Pilgrammed Yellow Gold Money Sack icon (K=black outline, Y=gold, D=shade, T=tie)
local GOLD_SACK_PIXELS: { string } = {
	"..................";
	"......KKKKKK......";
	".....KYYYYYYK.....";
	"......KYYYYK......";
	".......KKKK.......";
	"......KDDDDK......";
	".....KYYYYYYK.....";
	"....KYYYYYYYYK....";
	"...KYYYKYYKYYYK...";
	"..KYYYKYYYYKYYYK..";
	"..KYYYKYYKKYYYYK..";
	"..KYYYYKYYKYYYYK..";
	"..KYYYYYKKYYYYDK..";
	"..KYYYYYYYYYYDDK..";
	"...KYYYYYYYYDDK...";
	"....KDDDDDDDDK....";
	".....KKKKKKKK.....";
	"..................";
}

local SACK_COLORS: { [string]: Color3 } = {
	K = Color3.fromRGB(10, 10, 12),
	Y = Color3.fromRGB(248, 212, 62),
	D = Color3.fromRGB(204, 156, 30),
}

local function renderColorPixelArt(parent: Instance, rows: { string }, palette: { [string]: Color3 })
	local gridH = #rows
	local gridW = #rows[1]
	local cellW = 1 / gridW
	local cellH = 1 / gridH
	for y = 1, gridH do
		local line = rows[y]
		local x = 1
		while x <= gridW do
			local ch = string.sub(line, x, x)
			local col = palette[ch]
			if not col then
				x += 1
				continue
			end
			local runEnd = x
			while runEnd < gridW and string.sub(line, runEnd + 1, runEnd + 1) == ch do
				runEnd += 1
			end
			local px = Instance.new("Frame")
			px.Name = "Px"
			px.BorderSizePixel = 0
			px.Active = false
			px.BackgroundColor3 = col
			px.Position = UDim2.fromScale((x - 1) * cellW, (y - 1) * cellH)
			px.Size = UDim2.fromScale((runEnd - x + 1) * cellW + 0.003, cellH + 0.003)
			px.ZIndex = 3
			px.Parent = parent
			x = runEnd + 1
		end
	end
end

-- Ornate white-on-black Pilgrammed filigree scrollwork flourishing around outer edges of HP & Mana bars
local function addOrnateFiligree(parent: Frame, side: "Left" | "Right", accentCol: Color3)
	local isLeft = (side == "Left")
	local sign = if isLeft then -1 else 1
	local edgeX = if isLeft then 0 else 1

	local holder = Instance.new("Frame")
	holder.Name = "Filigree_" .. side
	holder.AnchorPoint = Vector2.new(if isLeft then 1 else 0, 0.5)
	holder.Position = UDim2.new(edgeX, sign * -2, 0.5, 4)
	holder.Size = UDim2.fromOffset(48, 34)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = 7
	holder.Parent = parent

	-- Helper: white stroke with black outline border/curl
	local function makeCurl(name: string, px: number, py: number, w: number, h: number, rot: number, round: boolean, col: Color3, z: number)
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(if isLeft then px else (48 - px), py)
		f.Size = UDim2.fromOffset(w, h)
		f.Rotation = if isLeft then rot else -rot
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.Active = false
		f.ZIndex = z
		f.Parent = holder
		if round then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = f
		end
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(10, 10, 14)
		st.Thickness = 1.6
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = f
		return f
	end

	local function makeHollowRing(name: string, px: number, py: number, sz: number, col: Color3, thick: number, z: number)
		-- Black shadow ring underneath + crisp white curl ring on top
		local outer = Instance.new("Frame")
		outer.Name = name .. "_Rim"
		outer.AnchorPoint = Vector2.new(0.5, 0.5)
		outer.Position = UDim2.fromOffset(if isLeft then px else (48 - px), py)
		outer.Size = UDim2.fromOffset(sz, sz)
		outer.BackgroundTransparency = 1
		outer.Active = false
		outer.ZIndex = z
		outer.Parent = holder
		local oc = Instance.new("UICorner")
		oc.CornerRadius = UDim.new(1, 0)
		oc.Parent = outer
		local os = Instance.new("UIStroke")
		os.Color = Color3.fromRGB(10, 10, 14)
		os.Thickness = thick + 2.2
		os.Parent = outer

		local inner = Instance.new("Frame")
		inner.Name = name
		inner.AnchorPoint = Vector2.new(0.5, 0.5)
		inner.Position = outer.Position
		inner.Size = UDim2.fromOffset(sz, sz)
		inner.BackgroundTransparency = 1
		inner.Active = false
		inner.ZIndex = z + 1
		inner.Parent = holder
		local ic = Instance.new("UICorner")
		ic.CornerRadius = UDim.new(1, 0)
		ic.Parent = inner
		local is = Instance.new("UIStroke")
		is.Color = col
		is.Thickness = thick
		is.Parent = inner
	end

	local ivory = Color3.fromRGB(246, 246, 252)
	-- Sweeping underline vine running under the outer bottom corner of the bar
	local underline = Instance.new("Frame")
	underline.Name = "FiligreeUnderline"
	underline.AnchorPoint = Vector2.new(if isLeft then 0 else 1, 0.5)
	underline.Position = UDim2.new(edgeX, sign * 10, 1, 2)
	underline.Size = UDim2.fromOffset(76, 3)
	underline.BackgroundColor3 = ivory
	underline.BorderSizePixel = 0
	underline.Active = false
	underline.ZIndex = 7
	underline.Parent = parent
	local ulStroke = Instance.new("UIStroke")
	ulStroke.Color = Color3.fromRGB(10, 10, 14)
	ulStroke.Thickness = 1.5
	ulStroke.Parent = underline

	-- Subtle colored petal wisps behind the white swirls (red on HP, blue on Mana — matches mockup!)
	makeCurl("AccentWispA", 20, 19, 10, 5, -24, true, accentCol, 6)
	makeCurl("AccentWispB", 33, 10, 8, 4, 34, true, accentCol, 6)

	-- Double hand-inked white spiral loops curling elegantly off the bar corner
	makeHollowRing("OuterSpiral", 16, 21, 13, ivory, 2.0, 8)
	makeHollowRing("UpperSpiral", 30, 12, 11, ivory, 1.9, 8)
	makeCurl("ConnectingVine", 28, 22, 22, 3, -14, true, ivory, 10)
	makeCurl("TipCurl", 9, 24, 5, 5, 0, true, ivory, 11)
	makeCurl("CornerDiamond", 43, 13, 8, 8, 45, false, ivory, 11)
end

local function buildPilgrammedBar(
	name: string,
	layoutOrder: number,
	parent: Instance,
	gradientColors: ColorSequence,
	ghostColor: Color3,
	accentCol: Color3,
	initialText: string,
	filigreeSide: "Left" | "Right"
): BarWidgets
	local outer = Instance.new("Frame")
	outer.Name = name
	outer.LayoutOrder = layoutOrder
	outer.Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT)
	outer.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	outer.BorderSizePixel = 0
	outer.Active = false
	outer.Parent = parent

	-- Double-border Pilgrammed frame: black outer + crisp white inner rim
	local blackRim = Instance.new("UIStroke")
	blackRim.Name = "OuterBlack"
	blackRim.Color = Color3.fromRGB(6, 6, 8)
	blackRim.Thickness = 2.6
	blackRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	blackRim.Parent = outer

	local whiteRimFrame = Instance.new("Frame")
	whiteRimFrame.Name = "WhiteInnerRim"
	whiteRimFrame.Position = UDim2.fromOffset(1, 1)
	whiteRimFrame.Size = UDim2.new(1, -2, 1, -2)
	whiteRimFrame.BackgroundTransparency = 1
	whiteRimFrame.Active = false
	whiteRimFrame.ZIndex = 5
	whiteRimFrame.Parent = outer
	local whiteStroke = Instance.new("UIStroke")
	whiteStroke.Color = Color3.fromRGB(240, 240, 248)
	whiteStroke.Thickness = 1.4
	whiteStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	whiteStroke.Parent = whiteRimFrame

	addOrnateFiligree(outer, filigreeSide, accentCol)

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(2, 2)
	track.Size = UDim2.new(1, -4, 1, -4)
	track.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Active = false
	track.Parent = outer

	local ghostFill = Instance.new("Frame")
	ghostFill.Name = "GhostFill"
	ghostFill.Size = UDim2.fromScale(1, 1)
	ghostFill.BackgroundColor3 = ghostColor
	ghostFill.BorderSizePixel = 0
	ghostFill.Active = false
	ghostFill.ZIndex = 1
	ghostFill.Parent = track

	local mainFill = Instance.new("Frame")
	mainFill.Name = "MainFill"
	mainFill.Size = UDim2.fromScale(1, 1)
	mainFill.BackgroundColor3 = Color3.new(1, 1, 1)
	mainFill.BorderSizePixel = 0
	mainFill.Active = false
	mainFill.ZIndex = 2
	mainFill.Parent = track

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = gradientColors
	grad.Parent = mainFill

	-- Authentic Pilgrammed 50/50 split-gloss top sheen
	local splitSheen = Instance.new("Frame")
	splitSheen.Name = "SplitGloss"
	splitSheen.Size = UDim2.fromScale(1, 0.48)
	splitSheen.BackgroundColor3 = Color3.new(1, 1, 1)
	splitSheen.BackgroundTransparency = 0.80
	splitSheen.BorderSizePixel = 0
	splitSheen.Active = false
	splitSheen.ZIndex = 3
	splitSheen.Parent = mainFill

	local label = Instance.new("TextLabel")
	label.Name = "ValueText"
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromOffset(0, -1)
	label.BackgroundTransparency = 1
	label.FontFace = PILGRAMMED_FONT
	label.TextSize = 15
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = initialText
	label.Active = false
	label.ZIndex = 4
	label.Parent = track

	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Color3.new(0, 0, 0)
	textStroke.Thickness = 1.8
	textStroke.LineJoinMode = Enum.LineJoinMode.Round
	textStroke.Parent = label

	return {
		outer = outer,
		ghostFill = ghostFill,
		mainFill = mainFill,
		label = label,
	}
end

function PilgrammedStatusHud.Start()
	local lp = Players.LocalPlayer
	local playerGui = lp:WaitForChild("PlayerGui") :: PlayerGui

	local old = playerGui:FindFirstChild("PilgrammedStatusGui")
	if old then
		old:Destroy()
	end
	local oldFlash = playerGui:FindFirstChild("PilgrammedHitFlashGui")
	if oldFlash then
		oldFlash:Destroy()
	end
	local oldDeathFade = playerGui:FindFirstChild("PilgrammedDeathFadeGui")
	if oldDeathFade then
		oldDeathFade:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedStatusGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	local totalBarW = BAR_WIDTH * 2 + BAR_GAP

	-- Bottom-center wrapper keeping HP/Mana bars + hairline EXP bar scaled together cleanly
	local vitalWrap = Instance.new("Frame")
	vitalWrap.Name = "VitalCluster"
	vitalWrap.AnchorPoint = Vector2.new(0.5, 1)
	vitalWrap.Position = UDim2.new(0.5, 0, 1, -88)
	vitalWrap.Size = UDim2.fromOffset(totalBarW + 100, BAR_HEIGHT + 12)
	vitalWrap.BackgroundTransparency = 1
	vitalWrap.Active = false
	vitalWrap.Parent = gui

	local deviceScale = Instance.new("UIScale")
	deviceScale.Scale = 1
	deviceScale.Parent = vitalWrap

	-- Whisper-thin 4px subtle EXP hairline bar right above HP/Mana (zero bulky text strip!)
	local expTrack = Instance.new("Frame")
	expTrack.Name = "ExpHairline"
	expTrack.AnchorPoint = Vector2.new(0.5, 0)
	expTrack.Position = UDim2.new(0.5, 0, 0, 1)
	expTrack.Size = UDim2.fromOffset(totalBarW - 36, 4)
	expTrack.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
	expTrack.BackgroundTransparency = 0.25
	expTrack.BorderSizePixel = 0
	expTrack.Active = false
	expTrack.Parent = vitalWrap
	local expStroke = Instance.new("UIStroke")
	expStroke.Color = Color3.fromRGB(0, 0, 0)
	expStroke.Thickness = 1.2
	expStroke.Parent = expTrack

	local expFill = Instance.new("Frame")
	expFill.Name = "ExpFill"
	expFill.Size = UDim2.fromScale(0, 1)
	expFill.BackgroundColor3 = Color3.fromRGB(116, 224, 128)
	expFill.BorderSizePixel = 0
	expFill.Active = false
	expFill.Parent = expTrack

	local row = Instance.new("Frame")
	row.Name = "StatusBarRow"
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, 0)
	row.Size = UDim2.fromOffset(totalBarW, BAR_HEIGHT)
	row.BackgroundTransparency = 1
	row.Active = false
	row.Parent = vitalWrap

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, BAR_GAP)
	list.Parent = row

	local healthGrad = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(252, 68, 58)),
		ColorSequenceKeypoint.new(0.49, Color3.fromRGB(238, 38, 36)),
		ColorSequenceKeypoint.new(0.51, Color3.fromRGB(184, 24, 34)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(146, 18, 28)),
	})
	local healthBar = buildPilgrammedBar(
		"HealthBarFrame",
		1,
		row,
		healthGrad,
		Color3.fromRGB(255, 206, 134),
		Color3.fromRGB(218, 44, 48),
		"100 / 100",
		"Left"
	)

	local manaGrad = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(68, 138, 255)),
		ColorSequenceKeypoint.new(0.49, Color3.fromRGB(40, 104, 248)),
		ColorSequenceKeypoint.new(0.51, Color3.fromRGB(26, 68, 208)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(22, 48, 168)),
	})
	local manaBar = buildPilgrammedBar(
		"ManaBarFrame",
		2,
		row,
		manaGrad,
		Color3.fromRGB(142, 206, 255),
		Color3.fromRGB(44, 112, 242),
		"60 / 60",
		"Right"
	)

	-- Center ornate diamond accent between HP & Mana bars
	local midGem = Instance.new("Frame")
	midGem.Name = "CenterFiligreeGem"
	midGem.AnchorPoint = Vector2.new(0.5, 0.5)
	midGem.Position = UDim2.new(0.5, 0, 1, -BAR_HEIGHT * 0.5)
	midGem.Size = UDim2.fromOffset(8, 8)
	midGem.Rotation = 45
	midGem.BackgroundColor3 = Color3.fromRGB(244, 244, 252)
	midGem.BorderSizePixel = 0
	midGem.Active = false
	midGem.ZIndex = 9
	midGem.Parent = vitalWrap
	local mgStroke = Instance.new("UIStroke")
	mgStroke.Color = Color3.new(0, 0, 0)
	mgStroke.Thickness = 1.6
	mgStroke.Parent = midGem

	-- ================================================================ Bottom-Left Gold Pouch (100% Transparent Background!)
	local goldCorner = Instance.new("Frame")
	goldCorner.Name = "BottomLeftGold"
	goldCorner.AnchorPoint = Vector2.new(0, 1)
	goldCorner.Position = UDim2.new(0, 18, 1, -16)
	goldCorner.Size = UDim2.fromOffset(220, 62)
	goldCorner.BackgroundTransparency = 1
	goldCorner.Active = false
	goldCorner.Parent = gui

	local goldScale = Instance.new("UIScale")
	goldScale.Scale = 1
	goldScale.Parent = goldCorner

	-- Subtle Wood / Apple / Lv info line above Gold sack (100% transparent, shown cleanly when needed)
	local subPouchLbl = Instance.new("TextLabel")
	subPouchLbl.Name = "SubPouchInfo"
	subPouchLbl.Position = UDim2.fromOffset(2, 0)
	subPouchLbl.Size = UDim2.fromOffset(240, 18)
	subPouchLbl.BackgroundTransparency = 1
	subPouchLbl.FontFace = PILGRAMMED_FONT
	subPouchLbl.TextSize = 12
	subPouchLbl.TextXAlignment = Enum.TextXAlignment.Left
	subPouchLbl.TextColor3 = Color3.fromRGB(236, 232, 214)
	subPouchLbl.Text = ""
	subPouchLbl.Active = false
	subPouchLbl.Parent = goldCorner
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = Color3.new(0, 0, 0)
	spStroke.Thickness = 1.6
	spStroke.Parent = subPouchLbl

	local goldRow = Instance.new("Frame")
	goldRow.Name = "GoldRow"
	goldRow.AnchorPoint = Vector2.new(0, 1)
	goldRow.Position = UDim2.new(0, 0, 1, 0)
	goldRow.Size = UDim2.fromOffset(220, 38)
	goldRow.BackgroundTransparency = 1
	goldRow.Active = false
	goldRow.Parent = goldCorner

	local sackIcon = Instance.new("Frame")
	sackIcon.Name = "GoldSackIcon"
	sackIcon.AnchorPoint = Vector2.new(0, 0.5)
	sackIcon.Position = UDim2.new(0, 0, 0.5, 0)
	sackIcon.Size = UDim2.fromOffset(36, 36)
	sackIcon.BackgroundTransparency = 1
	sackIcon.Active = false
	sackIcon.Parent = goldRow
	renderColorPixelArt(sackIcon, GOLD_SACK_PIXELS, SACK_COLORS)

	local goldLabel = Instance.new("TextLabel")
	goldLabel.Name = "GoldAmount"
	goldLabel.AnchorPoint = Vector2.new(0, 0.5)
	goldLabel.Position = UDim2.new(0, 42, 0.5, 1)
	goldLabel.Size = UDim2.fromOffset(190, 32)
	goldLabel.BackgroundTransparency = 1
	goldLabel.FontFace = PILGRAMMED_FONT
	goldLabel.TextSize = 23
	goldLabel.TextXAlignment = Enum.TextXAlignment.Left
	goldLabel.TextColor3 = Color3.fromRGB(255, 218, 72)
	goldLabel.Text = "0G"
	goldLabel.Active = false
	goldLabel.Parent = goldRow
	local goldStroke = Instance.new("UIStroke")
	goldStroke.Color = Color3.new(0, 0, 0)
	goldStroke.Thickness = 2.2
	goldStroke.LineJoinMode = Enum.LineJoinMode.Round
	goldStroke.Parent = goldLabel

	-- ================================================================ Live "0 DPS" tucked right under Slots 7-8 (Matching Mockup!)
	local dpsLabel = Instance.new("TextLabel")
	dpsLabel.Name = "DpsLabel"
	dpsLabel.AnchorPoint = Vector2.new(0.5, 1)
	dpsLabel.Position = UDim2.new(0.5, 178, 1, -2)
	dpsLabel.Size = UDim2.fromOffset(110, 18)
	dpsLabel.BackgroundTransparency = 1
	dpsLabel.FontFace = PILGRAMMED_FONT
	dpsLabel.TextSize = 14
	dpsLabel.TextXAlignment = Enum.TextXAlignment.Center
	dpsLabel.TextColor3 = Color3.fromRGB(246, 200, 96)
	dpsLabel.Text = "0 DPS"
	dpsLabel.Active = false
	dpsLabel.Parent = gui
	local dpsStroke = Instance.new("UIStroke")
	dpsStroke.Color = Color3.new(0, 0, 0)
	dpsStroke.Thickness = 1.8
	dpsStroke.Parent = dpsLabel

	-- ================================================================ Clean Pilgrammed Toast Stack
	local toastContainer = Instance.new("Frame")
	toastContainer.Name = "ToastStack"
	toastContainer.AnchorPoint = Vector2.new(0.5, 1)
	toastContainer.Position = UDim2.new(0.5, 0, 1, -158)
	toastContainer.Size = UDim2.fromOffset(440, 110)
	toastContainer.BackgroundTransparency = 1
	toastContainer.Active = false
	toastContainer.Parent = gui

	local toastLayout = Instance.new("UIListLayout")
	toastLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	toastLayout.Padding = UDim.new(0, 4)
	toastLayout.Parent = toastContainer

	local function pushToast(msg: string, col: Color3?)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromOffset(440, 22)
		lbl.BackgroundColor3 = Color3.fromRGB(14, 13, 18)
		lbl.BackgroundTransparency = 0.22
		lbl.BorderSizePixel = 0
		lbl.FontFace = PILGRAMMED_FONT
		lbl.TextSize = 14
		lbl.TextColor3 = col or Color3.fromRGB(255, 244, 214)
		lbl.Text = "  " .. msg .. "  "
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Active = false
		lbl.Parent = toastContainer

		local st = Instance.new("UIStroke")
		st.Color = Color3.new(0, 0, 0)
		st.Thickness = 1.6
		st.Parent = lbl

		task.delay(2.8, function()
			if lbl.Parent then
				local tw = TweenService:Create(lbl, TweenInfo.new(0.35), { TextTransparency = 1, BackgroundTransparency = 1 })
				TweenService:Create(st, TweenInfo.new(0.35), { Transparency = 1 }):Play()
				tw:Play()
				tw.Completed:Wait()
				if lbl.Parent then
					lbl:Destroy()
				end
			end
		end)
	end

	PilgrammedStatusHud.ShowToast = pushToast

	-- ================================================================ EdgeArt Hit Flash (ScreenInsets.None)
	local flashGui = Instance.new("ScreenGui")
	flashGui.Name = "PilgrammedHitFlashGui"
	flashGui.ResetOnSpawn = false
	flashGui.DisplayOrder = 8
	flashGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	flashGui.ScreenInsets = Enum.ScreenInsets.None
	flashGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	flashGui.Parent = playerGui

	local hitFlash = Instance.new("Frame")
	hitFlash.Name = "HitFlash"
	hitFlash.Size = UDim2.fromScale(1, 1)
	hitFlash.BackgroundColor3 = Color3.fromRGB(215, 36, 36)
	hitFlash.BackgroundTransparency = 1
	hitFlash.BorderSizePixel = 0
	hitFlash.Active = false
	hitFlash.ZIndex = 0
	hitFlash.Parent = flashGui

	-- ================================================================ Death Fade-to-Black Overlay (DisplayOrder 60, below TitleGui 90)
	local deathFadeGui = Instance.new("ScreenGui")
	deathFadeGui.Name = "PilgrammedDeathFadeGui"
	deathFadeGui.ResetOnSpawn = false
	deathFadeGui.DisplayOrder = 60
	deathFadeGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	deathFadeGui.ScreenInsets = Enum.ScreenInsets.None
	deathFadeGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	deathFadeGui.Parent = playerGui

	local deathFade = Instance.new("Frame")
	deathFade.Name = "DeathFade"
	deathFade.Size = UDim2.fromScale(1, 1)
	deathFade.BackgroundColor3 = Color3.new(0, 0, 0)
	deathFade.BackgroundTransparency = 1
	deathFade.BorderSizePixel = 0
	deathFade.Active = false
	deathFade.Visible = false
	deathFade.Parent = deathFadeGui

	local deathFadeToken = 0
	local deathFadeTween: Tween? = nil

	local function clearDeathFade()
		deathFadeToken += 1
		if deathFadeTween then
			deathFadeTween:Cancel()
			deathFadeTween = nil
		end
		deathFade.BackgroundTransparency = 1
		deathFade.Visible = false
	end

	local function playDeathFadeOut()
		if lp:GetAttribute("ActiveSaveSlot") == nil then
			return
		end
		deathFadeToken += 1
		if deathFadeTween then
			deathFadeTween:Cancel()
			deathFadeTween = nil
		end
		deathFade.Visible = true
		local tw = TweenService:Create(
			deathFade,
			TweenInfo.new(2.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
			{ BackgroundTransparency = 0 }
		)
		deathFadeTween = tw
		tw:Play()
	end

	local function playRespawnFadeIn()
		if not deathFade.Visible and deathFade.BackgroundTransparency >= 0.999 then
			return
		end
		deathFadeToken += 1
		local myToken = deathFadeToken
		if deathFadeTween then
			deathFadeTween:Cancel()
			deathFadeTween = nil
		end
		task.delay(0.15, function()
			if deathFadeToken ~= myToken then
				return
			end
			local tw = TweenService:Create(
				deathFade,
				TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			)
			deathFadeTween = tw
			tw.Completed:Connect(function()
				if deathFadeToken == myToken then
					deathFade.Visible = false
					deathFadeTween = nil
				end
			end)
			tw:Play()
		end)
	end

	lp:GetAttributeChangedSignal("ActiveSaveSlot"):Connect(function()
		if lp:GetAttribute("ActiveSaveSlot") == nil then
			clearDeathFade()
		end
	end)

	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local userScale = math.clamp((lp:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.40)
			local byH = cam.ViewportSize.Y / 1080
			local byW = (cam.ViewportSize.X * 0.90) / (totalBarW + 100)
			local baseSc = math.clamp(math.min(byH, byW), 0.72, 1.12)
			local maxFit = (cam.ViewportSize.X * 0.94) / (totalBarW + 100)
			local sc = math.clamp(math.min(baseSc * userScale, maxFit), 0.56, 1.48)
			deviceScale.Scale = sc
			vitalWrap.Position = UDim2.new(0.5, 0, 1, -math.floor(90 * sc + 4))
			goldScale.Scale = math.clamp(byH * userScale, 0.62, 1.48)
			dpsLabel.Position = UDim2.new(0.5, math.floor(194 * sc), 1, -2)
			dpsLabel.TextSize = math.clamp(math.floor(14 * sc + 0.5), 11, 20)
			toastContainer.Position = UDim2.new(0.5, 0, 1, -math.floor(168 * sc + 10))
		end
	end
	updateScale()
	lp:GetAttributeChangedSignal("SettingHudScale"):Connect(updateScale)
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	-- ================================================================ Live HP / Mana / Gold / EXP / DPS Binding
	local hpTarget = 1
	local hpGhost = 1
	local manaTarget = 1
	local manaGhost = 1
	local flashAlpha = 0
	local conns: { RBXScriptConnection } = {}

	local function syncHealth(hum: Humanoid, isDamage: boolean)
		local maxHp = math.max(1, hum.MaxHealth)
		local hp = math.clamp(hum.Health, 0, maxHp)
		local ratio = hp / maxHp
		if isDamage and ratio < hpTarget - 0.005 then
			flashAlpha = 0.24
		end
		hpTarget = ratio
		if ratio > hpGhost then
			hpGhost = ratio
		end
		healthBar.mainFill.Size = UDim2.fromScale(ratio, 1)
		healthBar.label.Text = string.format("%d / %d", math.ceil(hp), math.floor(maxHp + 0.5))
	end

	local function readMana(char: Model?): (number, number)
		local maxM = (if char then char:GetAttribute("MaxMana") else nil) :: number?
			or (lp:GetAttribute("MaxMana") :: number?)
			or 60
		local curM = (if char then char:GetAttribute("Mana") else nil) :: number?
			or (lp:GetAttribute("Mana") :: number?)
			or maxM
		maxM = math.max(1, maxM)
		curM = math.clamp(curM, 0, maxM)
		return curM, maxM
	end

	local function syncMana(char: Model?)
		local curM, maxM = readMana(char)
		local ratio = curM / maxM
		manaTarget = ratio
		if ratio > manaGhost then
			manaGhost = ratio
		end
		manaBar.mainFill.Size = UDim2.fromScale(ratio, 1)
		manaBar.label.Text = string.format("%d / %d", math.floor(curM + 0.5), math.floor(maxM + 0.5))
	end

	local function bindChar(char: Model)
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)

		local hum = char:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			if hum.Health > 0 then
				playRespawnFadeIn()
			end
			hpGhost = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
			syncHealth(hum, false)
			table.insert(conns, hum.HealthChanged:Connect(function()
				syncHealth(hum, true)
			end))
			table.insert(conns, hum:GetPropertyChangedSignal("MaxHealth"):Connect(function()
				syncHealth(hum, false)
			end))
			table.insert(conns, hum.Died:Connect(playDeathFadeOut))
		end

		local curM, maxM = readMana(char)
		manaGhost = curM / maxM
		syncMana(char)
		table.insert(conns, char:GetAttributeChangedSignal("Mana"):Connect(function()
			syncMana(char)
		end))
		table.insert(conns, char:GetAttributeChangedSignal("MaxMana"):Connect(function()
			syncMana(char)
		end))
	end

	lp:GetAttributeChangedSignal("Mana"):Connect(function()
		syncMana(lp.Character)
	end)
	lp:GetAttributeChangedSignal("MaxMana"):Connect(function()
		syncMana(lp.Character)
	end)

	local function refreshProg()
		local xp = (lp:GetAttribute("Exp") :: number?) or 0
		local nx = math.max(1, (lp:GetAttribute("NextExp") :: number?) or 60)
		local gold = (lp:GetAttribute("Gold") :: number?) or 0
		local bank = (lp:GetAttribute("BankGold") :: number?) or 0
		local wood = (lp:GetAttribute("Mat_Wood") :: number?) or 0
		local apples = (lp:GetAttribute("Mat_Apple") :: number?) or 0

		goldLabel.Text = string.format("%dG", math.floor(gold + 0.5))
		expFill.Size = UDim2.fromScale(math.clamp(xp / nx, 0, 1), 1)

		local extras: { string } = {}
		if bank > 0 then
			table.insert(extras, string.format("Bank %dG", bank))
		end
		if wood > 0 then
			table.insert(extras, string.format("Wood %d", wood))
		end
		if apples > 0 then
			table.insert(extras, string.format("Apple %d [G]", apples))
		end
		subPouchLbl.Text = table.concat(extras, "  •  ")
	end
	refreshProg()
	for _, attrName in { "Level", "Exp", "NextExp", "Gold", "BankGold", "FreeSP", "Mat_Wood", "Mat_Apple" } do
		lp:GetAttributeChangedSignal(attrName):Connect(refreshProg)
	end

	local rewardNotify = Net.WaitForRewardNotifyEvent()
	rewardNotify.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if typeof(payload) ~= "table" then
			return
		end
		local data = payload :: { [string]: any }
		if kind == "Currency" then
			local g = data.gold or 0
			local xp = data.exp or 0
			local parts: { string } = {}
			if g > 0 then
				table.insert(parts, "+" .. tostring(g) .. "G")
			end
			if xp > 0 then
				table.insert(parts, "+" .. tostring(xp) .. " EXP")
			end
			if #parts > 0 then
				pushToast(table.concat(parts, "  "), Color3.fromRGB(255, 234, 134))
			end
		elseif kind == "WeaponDrop" then
			pushToast(
				"NEW WEAPON DROP: " .. tostring(data.weaponName) .. " (Slot " .. tostring(data.slotIndex) .. ")!",
				Color3.fromRGB(132, 246, 174)
			)
		elseif kind == "LevelUp" then
			pushToast(
				"LEVEL UP! Lv. " .. tostring(data.level) .. "  (+3 Skill Points — visit Cabinet in the Inn!)",
				Color3.fromRGB(255, 224, 78)
			)
		elseif kind == "Quest" then
			pushToast(tostring(data.text or "Notice"), Color3.fromRGB(178, 240, 255))
		end
	end)

	lp.CharacterAdded:Connect(function(c: Model)
		task.spawn(bindChar, c)
	end)
	if lp.Character then
		task.spawn(bindChar, lp.Character)
	end

	local lastDpsText = "0 DPS"
	RunService.Heartbeat:Connect(function(dt: number)
		local chase = 1 - math.exp(-5.5 * dt)
		if hpGhost > hpTarget then
			hpGhost += (hpTarget - hpGhost) * chase
			if math.abs(hpGhost - hpTarget) < 0.002 then
				hpGhost = hpTarget
			end
			healthBar.ghostFill.Size = UDim2.fromScale(hpGhost, 1)
		else
			healthBar.ghostFill.Size = UDim2.fromScale(hpTarget, 1)
		end

		if manaGhost > manaTarget then
			manaGhost += (manaTarget - manaGhost) * chase
			if math.abs(manaGhost - manaTarget) < 0.002 then
				manaGhost = manaTarget
			end
			manaBar.ghostFill.Size = UDim2.fromScale(manaGhost, 1)
		else
			manaBar.ghostFill.Size = UDim2.fromScale(manaTarget, 1)
		end

		if flashAlpha > 0.005 then
			flashAlpha = math.max(0, flashAlpha - dt * 1.35)
			hitFlash.BackgroundTransparency = 1 - flashAlpha
		elseif hitFlash.BackgroundTransparency < 1 then
			hitFlash.BackgroundTransparency = 1
		end

		local showDps = lp:GetAttribute("SettingShowDps") ~= false
		dpsLabel.Visible = showDps
		if showDps then
			local now = os.clock()
			local cutoff = now - 3.0
			local totalDmg = 0
			local i = 1
			while i <= #dpsSamples do
				if dpsSamples[i].t < cutoff then
					table.remove(dpsSamples, i)
				else
					totalDmg += dpsSamples[i].dmg
					i += 1
				end
			end
			local dps = math.floor((totalDmg / 3.0) + 0.5)
			local txt = string.format("%d DPS", dps)
			if txt ~= lastDpsText then
				lastDpsText = txt
				dpsLabel.Text = txt
			end
		end
	end)
end

return PilgrammedStatusHud
