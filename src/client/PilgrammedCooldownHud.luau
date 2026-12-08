--!strict
-- Pilgrammed-style 4-icon Cooldown HUD (Roll, Dive, Heavy [R], Parry [F]).
-- Crisp black-outlined white pixel silhouettes with bottom-to-top cooldown fill,
-- auto-hides when all 4 abilities are ready, and pops cleanly on ready!

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))

local ICON_GRID = 20
local SERIF_FONT = InkTheme.FONT_BOLD

local ROLL_MASK: { string } = {
	"....................",
	".......WWWWWW.......",
	".....WWWWWWWWWW.....",
	"....WWWWWWWWWWWW....",
	"....WWW......WWW....",
	"...WWW........WWW...",
	"...WWW........WWW...",
	"...WWW........WWW...",
	"...WWW........WWW...",
	"...WWW........WWW...",
	"...WWW........WWW...",
	".WWWWWWW......WWW...",
	".WWWWWWW......WWW...",
	"..WWWWW......WWWW...",
	"...WWW.......WWW....",
	"....W.......WWW.....",
	"............WW......",
	"....................",
	"....................",
	"....................",
}

local DIVE_MASK: { string } = {
	"....................",
	"....................",
	"....................",
	"............WW......",
	"............WWW.....",
	"............WWWW....",
	".......WWWWWWWWWW...",
	".....WWWWWWWWWWWWW..",
	"....WWWWWWWWWWWWWW..",
	"...WWWWWWWWWWWWWW...",
	"...WWWW.....WWWW....",
	"..WWWW......WWW.....",
	"..WWW.......WW......",
	".WWW................",
	".WWW................",
	".WW.................",
	"....................",
	"....................",
	"....................",
	"....................",
}

local HEAVY_MASK: { string } = {
	"....................",
	"..............WWW...",
	".............WWWW...",
	"............WWWW....",
	"...........WWWW.....",
	"..........WWWW......",
	".........WWWW.......",
	"........WWWW........",
	".......WWWW.........",
	"....W.WWWW..........",
	"....WWWWWW..........",
	".....WWWW...........",
	"....WWWWWW..........",
	"...WWWW..WW.........",
	"..WWWW..............",
	"..WWW...............",
	"....................",
	"....................",
	"....................",
	"....................",
}

local PARRY_MASK: { string } = {
	"....................",
	"....................",
	"....WWWWWWWWWWWW....",
	"...WWWWWWWWWWWWWW...",
	"...WWWWWWWWWWWWWW...",
	"...WWW........WWW...",
	"...WWW...WW...WWW...",
	"...WWW..WWWW..WWW...",
	"...WWW...WW...WWW...",
	"....WWW......WWW....",
	"....WWW......WWW....",
	".....WWW....WWW.....",
	"......WWW..WWW......",
	".......WWWWWW.......",
	"........WWWW........",
	".........WW.........",
	"....................",
	"....................",
	"....................",
	"....................",
}

local function buildOutlinedPixels(mask: { string }): { { number } }
	local grid: { { number } } = table.create(ICON_GRID)
	for y = 1, ICON_GRID do
		local row = table.create(ICON_GRID, 0)
		local line = mask[y]
		for x = 1, ICON_GRID do
			if string.sub(line, x, x) == "W" then
				row[x] = 2
			end
		end
		grid[y] = row
	end

	for y = 1, ICON_GRID do
		for x = 1, ICON_GRID do
			if grid[y][x] == 2 then
				for dy = -1, 1 do
					for dx = -1, 1 do
						local ny, nx = y + dy, x + dx
						if ny >= 1 and ny <= ICON_GRID and nx >= 1 and nx <= ICON_GRID and grid[ny][nx] == 0 then
							grid[ny][nx] = 1
						end
					end
				end
			end
		end
	end
	return grid
end

local function renderPixelIcon(parent: Instance, mask: { string })
	local grid = buildOutlinedPixels(mask)
	local cell = 1 / ICON_GRID
	local white = Color3.new(1, 1, 1)
	local black = Color3.new(0, 0, 0)

	for y = 1, ICON_GRID do
		local row = grid[y]
		local x = 1
		while x <= ICON_GRID do
			local v = row[x]
			if v == 0 then
				x += 1
				continue
			end
			local runEnd = x
			while runEnd < ICON_GRID and row[runEnd + 1] == v do
				runEnd += 1
			end
			local span = runEnd - x + 1
			local px = Instance.new("Frame")
			px.Name = "Px"
			px.BorderSizePixel = 0
			px.Active = false
			px.BackgroundColor3 = if v == 2 then white else black
			px.Position = UDim2.fromScale((x - 1) * cell, (y - 1) * cell)
			px.Size = UDim2.fromScale(span * cell + 0.002, cell + 0.002)
			px.ZIndex = if v == 2 then 3 else 2
			px.Parent = parent
			x = runEnd + 1
		end
	end
end

type IconSlot = {
	button: TextButton,
	fillBar: Frame,
	popScale: UIScale,
	wasReady: boolean,
}

export type CooldownHud = {
	Gui: ScreenGui,
	Update: (self: CooldownHud, rollRatio: number, diveRatio: number, heavyRatio: number?, parryRatio: number?) -> (),
	OnRollActivated: (self: CooldownHud, fn: () -> ()) -> (),
	OnDiveActivated: (self: CooldownHud, fn: () -> ()) -> (),
	Destroy: (self: CooldownHud) -> (),
}

local POP_IN_INFO = TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP_OUT_INFO = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local function pulseSlot(slot: IconSlot)
	if GuiService.ReducedMotionEnabled then
		return
	end
	slot.popScale.Scale = 1
	local tIn = TweenService:Create(slot.popScale, POP_IN_INFO, { Scale = 1.12 })
	local tOut = TweenService:Create(slot.popScale, POP_OUT_INFO, { Scale = 1.0 })
	tIn.Completed:Once(function(playbackState)
		if playbackState == Enum.PlaybackState.Completed then
			tOut:Play()
		end
	end)
	tIn:Play()
end

local function createSlot(name: string, parent: Instance, mask: { string }, customAssetId: string, keyTag: string, fillCol: Color3): IconSlot
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(32, 32)
	btn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	btn.BackgroundTransparency = 0.70
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.ClipsDescendants = true
	btn.Text = ""
	btn.Parent = parent

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = btn

	local popScale = Instance.new("UIScale")
	popScale.Scale = 1
	popScale.Parent = btn

	local wobblyRim = Instance.new("ImageLabel")
	wobblyRim.Name = "WobblyBorder"
	wobblyRim.AnchorPoint = Vector2.new(0.5, 0.5)
	wobblyRim.Position = UDim2.fromScale(0.5, 0.5)
	wobblyRim.Size = UDim2.new(1, 4, 1, 4)
	wobblyRim.BackgroundTransparency = 1
	wobblyRim.Image = InkTheme.ASSETS.WobblyBorder
	wobblyRim.ScaleType = Enum.ScaleType.Slice
	wobblyRim.SliceCenter = Rect.new(44, 44, 212, 212)
	wobblyRim.SliceScale = 0.22
	wobblyRim.Active = false
	wobblyRim.ZIndex = 4
	wobblyRim.Parent = btn

	local fillBar = Instance.new("Frame")
	fillBar.Name = "FillBar"
	fillBar.AnchorPoint = Vector2.new(0, 1)
	fillBar.Position = UDim2.fromScale(0, 1)
	fillBar.Size = UDim2.fromScale(1, 1)
	fillBar.BackgroundColor3 = fillCol
	fillBar.BackgroundTransparency = 0
	fillBar.BorderSizePixel = 0
	fillBar.Active = false
	fillBar.ZIndex = 1
	fillBar.Parent = btn

	if customAssetId ~= "" then
		local img = Instance.new("ImageLabel")
		img.Name = "IconImage"
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = customAssetId
		img.ScaleType = Enum.ScaleType.Fit
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.Active = false
		img.ZIndex = 2
		img.Parent = btn
	else
		local iconLayer = Instance.new("Frame")
		iconLayer.Name = "IconLayer"
		iconLayer.Size = UDim2.fromScale(1, 1)
		iconLayer.BackgroundTransparency = 1
		iconLayer.Active = false
		iconLayer.ZIndex = 2
		iconLayer.Parent = btn
		renderPixelIcon(iconLayer, mask)
	end

	if keyTag ~= "" then
		local kl = Instance.new("TextLabel")
		kl.AnchorPoint = Vector2.new(1, 1)
		kl.Position = UDim2.new(1, -1, 1, 0)
		kl.Size = UDim2.fromOffset(12, 12)
		kl.BackgroundTransparency = 1
		kl.FontFace = SERIF_FONT
		kl.TextSize = 9
		kl.TextColor3 = Color3.new(1, 1, 1)
		kl.Text = keyTag
		kl.Active = false
		kl.ZIndex = 5
		kl.Parent = btn
		local ks = Instance.new("UIStroke")
		ks.Color = Color3.new(0, 0, 0)
		ks.Thickness = 1.4
		ks.Parent = kl
	end

	return {
		button = btn,
		fillBar = fillBar,
		popScale = popScale,
		wasReady = true,
	}
end

local PilgrammedCooldownHud = {}

function PilgrammedCooldownHud.Create(playerGui: PlayerGui, rollAssetId: string?, diveAssetId: string?): CooldownHud
	for _, n in { "PilgrammedMoveGui", "PilgrammedCooldownGui" } do
		local old = playerGui:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedCooldownGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	local container = Instance.new("Frame")
	container.Name = "CooldownIcons"
	container.AnchorPoint = Vector2.new(0.5, 1)
	container.Position = UDim2.new(0.5, 0, 1, -126)
	container.Size = UDim2.fromOffset(152, 32)
	container.BackgroundTransparency = 1
	container.Visible = false
	container.Active = false
	container.Parent = gui

	local deviceScale = Instance.new("UIScale")
	deviceScale.Scale = 1
	deviceScale.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = container

	local rollSlot = createSlot("RollIcon", container, ROLL_MASK, rollAssetId or "", "Q", Color3.new(1, 1, 1))
	rollSlot.button.LayoutOrder = 1
	local diveSlot = createSlot("DiveIcon", container, DIVE_MASK, diveAssetId or "", "", Color3.new(1, 1, 1))
	diveSlot.button.LayoutOrder = 2
	local heavySlot = createSlot("HeavyIcon", container, HEAVY_MASK, "", "R", Color3.fromRGB(255, 224, 134))
	heavySlot.button.LayoutOrder = 3
	local parrySlot = createSlot("ParryIcon", container, PARRY_MASK, "", "F", Color3.fromRGB(168, 226, 255))
	parrySlot.button.LayoutOrder = 4

	local camConn: RBXScriptConnection? = nil
	local scaleAttrConn: RBXScriptConnection? = nil
	local lp = Players.LocalPlayer
	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local userScale = if lp
				then math.clamp((lp:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.40)
				else 1.0
			local sc = math.clamp((cam.ViewportSize.Y / 1080) * userScale, 0.62, 1.48)
			deviceScale.Scale = sc
			container.Position = UDim2.new(0.5, 0, 1, -math.floor(132 * sc + 8))
		end
	end
	updateScale()
	if lp then
		scaleAttrConn = lp:GetAttributeChangedSignal("SettingHudScale"):Connect(updateScale)
	end
	local cam = workspace.CurrentCamera
	if cam then
		camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local readyHideAt = 0

	local function applySlotProgress(slot: IconSlot, ratio: number): boolean
		local r = math.clamp(ratio, 0, 1)
		local isReady = r >= 0.999
		slot.fillBar.Size = UDim2.fromScale(1, r)
		slot.button.BackgroundTransparency = if isReady then 1 else 0.70
		if isReady and not slot.wasReady then
			pulseSlot(slot)
		end
		slot.wasReady = isReady
		return isReady
	end

	local hud: CooldownHud = {
		Gui = gui,
		Update = function(_self: CooldownHud, rollRatio: number, diveRatio: number, heavyRatio: number?, parryRatio: number?)
			local rollReady = applySlotProgress(rollSlot, rollRatio)
			local diveReady = applySlotProgress(diveSlot, diveRatio)
			local heavyReady = applySlotProgress(heavySlot, if heavyRatio ~= nil then heavyRatio else 1)
			local parryReady = applySlotProgress(parrySlot, if parryRatio ~= nil then parryRatio else 1)

			-- Show only icons currently on cooldown (or all briefly during ready pop)
			rollSlot.button.Visible = not rollReady or not diveReady
			diveSlot.button.Visible = not diveReady or not rollReady
			heavySlot.button.Visible = not heavyReady
			parrySlot.button.Visible = not parryReady

			local anyBusy = (not rollReady) or (not diveReady) or (not heavyReady) or (not parryReady)
			if anyBusy then
				readyHideAt = 0
				container.Visible = true
			elseif container.Visible then
				local now = os.clock()
				if readyHideAt == 0 then
					readyHideAt = now + 0.25
				elseif now >= readyHideAt then
					container.Visible = false
					readyHideAt = 0
				end
			end
		end,
		OnRollActivated = function(_self: CooldownHud, fn: () -> ())
			rollSlot.button.Activated:Connect(fn)
		end,
		OnDiveActivated = function(_self: CooldownHud, fn: () -> ())
			diveSlot.button.Activated:Connect(fn)
		end,
		Destroy = function(_self: CooldownHud)
			if camConn then
				camConn:Disconnect()
				camConn = nil
			end
			if scaleAttrConn then
				scaleAttrConn:Disconnect()
				scaleAttrConn = nil
			end
			if gui.Parent then
				gui:Destroy()
			end
		end,
	}

	return hud
end

return PilgrammedCooldownHud
