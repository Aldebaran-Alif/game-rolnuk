--!strict
-- Pilgrammed-inspired bottom-center Dual Status Bars:
-- Left = Vivid Red Health Bar, Right = Vivid Royal Blue Mana Bar with authentic white filigree accents,
-- Lv / EXP / Free SP / Gold / BankGold strip, live rolling 3-second "0 DPS" counter,
-- trailing drain bar, full-bleed crimson hit flash, and toast stack.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local BAR_WIDTH = 224
local BAR_HEIGHT = 24
local BAR_GAP = 10

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_NUM_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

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

local function addFiligreeAccent(parent: Frame, side: "Left" | "Right")
	-- Crisp white Pilgrammed diamond + bracket filigree ornament on outer edges of HP & Mana bars
	local isLeft = (side == "Left")
	local anchorX = if isLeft then 0 else 1
	local xOff = if isLeft then -6 else 6

	local diamond = Instance.new("Frame")
	diamond.Name = "FiligreeDiamond_" .. side
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.new(anchorX, xOff, 0.5, 0)
	diamond.Size = UDim2.fromOffset(10, 10)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = Color3.fromRGB(246, 246, 252)
	diamond.BorderSizePixel = 0
	diamond.Active = false
	diamond.ZIndex = 6
	diamond.Parent = parent

	local ds = Instance.new("UIStroke")
	ds.Color = Color3.new(0, 0, 0)
	ds.Thickness = 1.4
	ds.Parent = diamond

	for _, yPos in { 0, 1 } do
		local tick = Instance.new("Frame")
		tick.Name = "FiligreeTick"
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.new(anchorX, if isLeft then 3 else -3, yPos, if yPos == 0 then -1 else 1)
		tick.Size = UDim2.fromOffset(14, 2)
		tick.BackgroundColor3 = Color3.fromRGB(246, 246, 252)
		tick.BorderSizePixel = 0
		tick.Active = false
		tick.ZIndex = 6
		tick.Parent = parent
	end
end

local function buildPilgrammedBar(
	name: string,
	layoutOrder: number,
	parent: Instance,
	gradientColors: ColorSequence,
	ghostColor: Color3,
	initialText: string,
	filigreeSide: "Left" | "Right"
): BarWidgets
	local outer = Instance.new("Frame")
	outer.Name = name
	outer.LayoutOrder = layoutOrder
	outer.Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT)
	outer.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
	outer.BorderSizePixel = 0
	outer.Active = false
	outer.Parent = parent

	local rim = Instance.new("UIStroke")
	rim.Name = "OuterRim"
	rim.Color = Color3.fromRGB(238, 238, 246)
	rim.Thickness = 1.6
	rim.Transparency = 0.08
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = outer

	addFiligreeAccent(outer, filigreeSide)

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(2, 2)
	track.Size = UDim2.new(1, -4, 1, -4)
	track.BackgroundColor3 = Color3.fromRGB(24, 20, 28)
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

	-- Sharp Pilgrammed 50/50 split-gloss top sheen matching video 00:10-00:35
	local splitSheen = Instance.new("Frame")
	splitSheen.Name = "SplitGloss"
	splitSheen.Size = UDim2.fromScale(1, 0.46)
	splitSheen.BackgroundColor3 = Color3.new(1, 1, 1)
	splitSheen.BackgroundTransparency = 0.84
	splitSheen.BorderSizePixel = 0
	splitSheen.Active = false
	splitSheen.ZIndex = 3
	splitSheen.Parent = mainFill

	local label = Instance.new("TextLabel")
	label.Name = "ValueText"
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromOffset(0, -1)
	label.BackgroundTransparency = 1
	label.FontFace = PILGRAMMED_NUM_FONT
	label.TextSize = 16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = initialText
	label.Active = false
	label.ZIndex = 4
	label.Parent = track

	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Color3.new(0, 0, 0)
	textStroke.Thickness = 1.7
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

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedStatusGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	local totalBarW = BAR_WIDTH * 2 + BAR_GAP

	local row = Instance.new("Frame")
	row.Name = "StatusBarRow"
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, -72)
	row.Size = UDim2.fromOffset(totalBarW, BAR_HEIGHT)
	row.BackgroundTransparency = 1
	row.Active = false
	row.Parent = gui

	-- Compact Pilgrammed Lv / EXP / Free SP / Gold / Bank strip sitting cleanly above HP & Mana
	local infoStrip = Instance.new("Frame")
	infoStrip.Name = "ProgInfoStrip"
	infoStrip.AnchorPoint = Vector2.new(0.5, 1)
	infoStrip.Position = UDim2.new(0.5, 0, 1, -100)
	infoStrip.Size = UDim2.fromOffset(totalBarW, 22)
	infoStrip.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
	infoStrip.BackgroundTransparency = 0.14
	infoStrip.BorderSizePixel = 0
	infoStrip.Active = false
	infoStrip.Parent = gui

	local infoScale = Instance.new("UIScale")
	infoScale.Scale = 1
	infoScale.Parent = infoStrip

	local infoRim = Instance.new("UIStroke")
	infoRim.Color = Color3.fromRGB(224, 224, 234)
	infoRim.Thickness = 1.2
	infoRim.Transparency = 0.22
	infoRim.Parent = infoStrip

	local expFill = Instance.new("Frame")
	expFill.Name = "ExpFill"
	expFill.Size = UDim2.fromScale(0, 1)
	expFill.BackgroundColor3 = Color3.fromRGB(98, 194, 88)
	expFill.BackgroundTransparency = 0.45
	expFill.BorderSizePixel = 0
	expFill.Active = false
	expFill.ZIndex = 1
	expFill.Parent = infoStrip

	local lvLabel = Instance.new("TextLabel")
	lvLabel.Name = "LevelExpLabel"
	lvLabel.Position = UDim2.fromOffset(8, 0)
	lvLabel.Size = UDim2.new(0.62, -8, 1, 0)
	lvLabel.BackgroundTransparency = 1
	lvLabel.FontFace = PILGRAMMED_NUM_FONT
	lvLabel.TextSize = 12
	lvLabel.TextXAlignment = Enum.TextXAlignment.Left
	lvLabel.TextColor3 = Color3.fromRGB(242, 246, 230)
	lvLabel.Text = "Lv. 1 (0/60 EXP)  •  SP: 2"
	lvLabel.Active = false
	lvLabel.ZIndex = 3
	lvLabel.Parent = infoStrip
	local lvStroke = Instance.new("UIStroke")
	lvStroke.Color = Color3.new(0, 0, 0)
	lvStroke.Thickness = 1.4
	lvStroke.Parent = lvLabel

	local goldLabel = Instance.new("TextLabel")
	goldLabel.Name = "GoldLabel"
	goldLabel.AnchorPoint = Vector2.new(1, 0)
	goldLabel.Position = UDim2.new(1, -8, 0, 0)
	goldLabel.Size = UDim2.new(0.38, -8, 1, 0)
	goldLabel.BackgroundTransparency = 1
	goldLabel.FontFace = PILGRAMMED_NUM_FONT
	goldLabel.TextSize = 13
	goldLabel.TextXAlignment = Enum.TextXAlignment.Right
	goldLabel.TextColor3 = Color3.fromRGB(255, 220, 86)
	goldLabel.Text = "0 G"
	goldLabel.Active = false
	goldLabel.ZIndex = 3
	goldLabel.Parent = infoStrip
	local goldStroke = Instance.new("UIStroke")
	goldStroke.Color = Color3.new(0, 0, 0)
	goldStroke.Thickness = 1.4
	goldStroke.Parent = goldLabel

	-- Live Pilgrammed "0 DPS" readout (matching video 00:26-00:35 right of bars!)
	local dpsLabel = Instance.new("TextLabel")
	dpsLabel.Name = "DpsLabel"
	dpsLabel.AnchorPoint = Vector2.new(0, 1)
	dpsLabel.Position = UDim2.new(0.5, totalBarW * 0.5 + 18, 1, -72)
	dpsLabel.Size = UDim2.fromOffset(104, 24)
	dpsLabel.BackgroundTransparency = 1
	dpsLabel.FontFace = PILGRAMMED_NUM_FONT
	dpsLabel.TextSize = 16
	dpsLabel.TextXAlignment = Enum.TextXAlignment.Left
	dpsLabel.TextColor3 = Color3.fromRGB(255, 212, 112)
	dpsLabel.Text = "0 DPS"
	dpsLabel.Active = false
	dpsLabel.Parent = gui
	local dpsStroke = Instance.new("UIStroke")
	dpsStroke.Color = Color3.new(0, 0, 0)
	dpsStroke.Thickness = 1.8
	dpsStroke.Parent = dpsLabel

	-- Toast Stack
	local toastContainer = Instance.new("Frame")
	toastContainer.Name = "ToastStack"
	toastContainer.AnchorPoint = Vector2.new(0.5, 1)
	toastContainer.Position = UDim2.new(0.5, 0, 1, -166)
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
		lbl.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
		lbl.BackgroundTransparency = 0.22
		lbl.BorderSizePixel = 0
		lbl.FontFace = PILGRAMMED_NUM_FONT
		lbl.TextSize = 14
		lbl.TextColor3 = col or Color3.fromRGB(255, 244, 214)
		lbl.Text = "  " .. msg .. "  "
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Active = false
		lbl.Parent = toastContainer

		local st = Instance.new("UIStroke")
		st.Color = Color3.new(0, 0, 0)
		st.Thickness = 1.5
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

	local deviceScale = Instance.new("UIScale")
	deviceScale.Scale = 1
	deviceScale.Parent = row

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, BAR_GAP)
	list.Parent = row

	local healthGrad = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(244, 38, 34)),
		ColorSequenceKeypoint.new(0.49, Color3.fromRGB(232, 30, 34)),
		ColorSequenceKeypoint.new(0.51, Color3.fromRGB(178, 28, 48)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(148, 24, 48)),
	})
	local healthBar = buildPilgrammedBar(
		"HealthBarFrame",
		1,
		row,
		healthGrad,
		Color3.fromRGB(255, 206, 134),
		"100 / 100",
		"Left"
	)

	local manaGrad = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(36, 114, 252)),
		ColorSequenceKeypoint.new(0.49, Color3.fromRGB(28, 96, 238)),
		ColorSequenceKeypoint.new(0.51, Color3.fromRGB(32, 66, 196)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(36, 52, 168)),
	})
	local manaBar = buildPilgrammedBar(
		"ManaBarFrame",
		2,
		row,
		manaGrad,
		Color3.fromRGB(142, 206, 255),
		"90 / 90",
		"Right"
	)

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

	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local byH = cam.ViewportSize.Y / 1080
			local byW = (cam.ViewportSize.X * 0.88) / totalBarW
			local sc = math.clamp(math.min(byH, byW), 0.72, 1.15)
			deviceScale.Scale = sc
			infoScale.Scale = sc
		end
	end
	updateScale()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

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
			or 90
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
			hpGhost = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
			syncHealth(hum, false)
			table.insert(conns, hum.HealthChanged:Connect(function()
				syncHealth(hum, true)
			end))
			table.insert(conns, hum:GetPropertyChangedSignal("MaxHealth"):Connect(function()
				syncHealth(hum, false)
			end))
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
		local lv = (lp:GetAttribute("Level") :: number?) or 1
		local xp = (lp:GetAttribute("Exp") :: number?) or 0
		local nx = math.max(1, (lp:GetAttribute("NextExp") :: number?) or 60)
		local gold = (lp:GetAttribute("Gold") :: number?) or 0
		local bank = (lp:GetAttribute("BankGold") :: number?) or 0
		local freeSP = (lp:GetAttribute("FreeSP") :: number?) or 0
		local spText = if freeSP > 0 then string.format("  •  %d SP!", freeSP) else ""
		lvLabel.Text = string.format("Lv. %d (%d/%d EXP)%s", lv, xp, nx, spText)
		lvLabel.TextColor3 = if freeSP > 0 then Color3.fromRGB(255, 236, 138) else Color3.fromRGB(242, 246, 230)
		local wood = (lp:GetAttribute("Mat_Wood") :: number?) or 0
		local apples = (lp:GetAttribute("Mat_Apple") :: number?) or 0
		local matStr = ""
		if wood > 0 then
			matStr ..= string.format("  •  Wood %d", wood)
		end
		if apples > 0 then
			matStr ..= string.format("  •  Apple %d [G]", apples)
		end
		goldLabel.Text = (if bank > 0
			then string.format("%dG (Bank %dG)", gold, bank)
			else string.format("%d G", gold)) .. matStr
		expFill.Size = UDim2.fromScale(math.clamp(xp / nx, 0, 1), 1)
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
				table.insert(parts, "+" .. tostring(g) .. " Gold")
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
				"LEVEL UP! Lv. " .. tostring(data.level) .. "  (+3 Skill Points — visit Cabinet!)",
				Color3.fromRGB(255, 224, 78)
			)
		elseif kind == "Quest" then
			pushToast(tostring(data.text or "Notice"), Color3.fromRGB(178, 240, 255))
		end
	end)

	lp.CharacterAdded:Connect(bindChar)
	if lp.Character then
		task.spawn(bindChar, lp.Character)
	else
		syncMana(nil)
	end

	RunService.Heartbeat:Connect(function(dt: number)
		if hpGhost > hpTarget then
			hpGhost = math.max(hpTarget, hpGhost - dt * 0.55)
			healthBar.ghostFill.Size = UDim2.fromScale(hpGhost, 1)
		else
			healthBar.ghostFill.Size = UDim2.fromScale(hpTarget, 1)
		end

		if manaGhost > manaTarget then
			manaGhost = math.max(manaTarget, manaGhost - dt * 0.70)
			manaBar.ghostFill.Size = UDim2.fromScale(manaGhost, 1)
		else
			manaBar.ghostFill.Size = UDim2.fromScale(manaTarget, 1)
		end

		if flashAlpha > 0.002 then
			flashAlpha = math.max(0, flashAlpha - dt * 1.4)
			hitFlash.BackgroundTransparency = 1 - flashAlpha
		else
			hitFlash.BackgroundTransparency = 1
		end

		-- Rolling 3-second DPS window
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
			dpsLabel.Text = tostring(dps) .. " DPS"
		end
	end)
end

return PilgrammedStatusHud
