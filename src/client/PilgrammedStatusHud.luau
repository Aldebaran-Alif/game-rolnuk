--!strict
-- Pilgrammed-inspired bottom-center Dual Status Bars:
-- Left = Vivid Red Health Bar, Right = Vivid Royal Blue Mana Bar (reserved for future Mage weapons/spells;
-- never consumed by Sprint/Roll/Dash/Dive/DoubleJump/WallClimb).
-- Features Pilgrammed double-beveled border, diagonal gloss shading, trailing drain bar,
-- full-bleed crimson hit flash, and responsive clamped UIScale.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BAR_WIDTH = 224
local BAR_HEIGHT = 24
local BAR_GAP = 10

-- Authentic Pilgrammed RPG serif typography for Health & Mana numbers
local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_NUM_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local PilgrammedStatusHud = {}

type BarWidgets = {
	outer: Frame,
	ghostFill: Frame,
	mainFill: Frame,
	label: TextLabel,
}

local function buildPilgrammedBar(
	name: string,
	layoutOrder: number,
	parent: Instance,
	gradientColors: ColorSequence,
	ghostColor: Color3,
	initialText: string
): BarWidgets
	-- Outer crisp black frame with thin light-silver Pilgrammed outer rim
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
	rim.Color = Color3.fromRGB(230, 230, 238)
	rim.Thickness = 1.4
	rim.Transparency = 0.16
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = outer

	-- Inner clipped bar track (2px inset creates the crisp dark inner outline)
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(2, 2)
	track.Size = UDim2.new(1, -4, 1, -4)
	track.BackgroundColor3 = Color3.fromRGB(28, 22, 30)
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
	grad.Rotation = 104
	grad.Color = gradientColors
	grad.Parent = mainFill

	local topGloss = Instance.new("Frame")
	topGloss.Name = "TopGloss"
	topGloss.Size = UDim2.new(1, 0, 0, 2)
	topGloss.BackgroundColor3 = Color3.new(1, 1, 1)
	topGloss.BackgroundTransparency = 0.78
	topGloss.BorderSizePixel = 0
	topGloss.Active = false
	topGloss.ZIndex = 3
	topGloss.Parent = mainFill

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
	textStroke.Thickness = 1.6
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

	-- Main status HUD (inside CoreUISafeInsets)
	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedStatusGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	local row = Instance.new("Frame")
	row.Name = "StatusBarRow"
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, -84) -- Raised cleanly above bottom hotbar slot space
	row.Size = UDim2.fromOffset(BAR_WIDTH * 2 + BAR_GAP, BAR_HEIGHT)
	row.BackgroundTransparency = 1
	row.Active = false
	row.Parent = gui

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

	-- Left: Pilgrammed Vivid Red Health Bar (diagonal crimson shine matching reference)
	local healthGrad = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(248, 36, 30)),
		ColorSequenceKeypoint.new(0.46, Color3.fromRGB(234, 30, 34)),
		ColorSequenceKeypoint.new(0.58, Color3.fromRGB(174, 34, 56)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(144, 30, 56)),
	})
	local healthBar = buildPilgrammedBar(
		"HealthBarFrame",
		1,
		row,
		healthGrad,
		Color3.fromRGB(255, 206, 134),
		"100 / 100"
	)

	-- Right: Pilgrammed Royal Blue Mana Bar (for future Mage weapons/spells)
	local manaGrad = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(30, 108, 250)),
		ColorSequenceKeypoint.new(0.46, Color3.fromRGB(26, 94, 236)),
		ColorSequenceKeypoint.new(0.58, Color3.fromRGB(36, 68, 198)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(40, 54, 168)),
	})
	local manaBar = buildPilgrammedBar(
		"ManaBarFrame",
		2,
		row,
		manaGrad,
		Color3.fromRGB(142, 206, 255),
		"90 / 90"
	)

	-- Full-bleed subtle crimson hit flash in its own ScreenInsets.None overlay (no topbar seam)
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
			local byW = (cam.ViewportSize.X * 0.88) / (BAR_WIDTH * 2 + BAR_GAP)
			deviceScale.Scale = math.clamp(math.min(byH, byW), 0.72, 1.15)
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
	end)
end

return PilgrammedStatusHud
