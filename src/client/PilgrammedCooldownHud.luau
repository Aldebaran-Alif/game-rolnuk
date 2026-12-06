--!strict
-- Pilgrammed-style 2-icon Cooldown HUD (Roll circular arrow + Dive arched arrow).
-- Crisp black-outlined white icons with bottom-to-top white square cooldown fill,
-- safe-area insets, clamped responsive UIScale, and reduced-motion ready pop.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local ICON_GRID = 20

-- 20x20 white silhouettes ('W'); an 8-neighbor pass adds a crisp 1px solid black outline ('#').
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

local function buildOutlinedPixels(mask: { string }): { { number } }
	-- 0 = transparent, 1 = black outline, 2 = white fill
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
	Update: (self: CooldownHud, rollRatio: number, diveRatio: number) -> (),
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

local function createSlot(name: string, parent: Instance, mask: { string }, customAssetId: string): IconSlot
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(34, 34)
	btn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	btn.BackgroundTransparency = 0.72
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

	local fillBar = Instance.new("Frame")
	fillBar.Name = "FillBar"
	fillBar.AnchorPoint = Vector2.new(0, 1)
	fillBar.Position = UDim2.fromScale(0, 1)
	fillBar.Size = UDim2.fromScale(1, 1)
	fillBar.BackgroundColor3 = Color3.new(1, 1, 1)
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

	return {
		button = btn,
		fillBar = fillBar,
		popScale = popScale,
		wasReady = true,
	}
end

local PilgrammedCooldownHud = {}

function PilgrammedCooldownHud.Create(playerGui: PlayerGui, rollAssetId: string?, diveAssetId: string?): CooldownHud
	-- Remove any legacy movement HUD if present
	local old = playerGui:FindFirstChild("PilgrammedMoveGui")
	if old then
		old:Destroy()
	end
	local old2 = playerGui:FindFirstChild("PilgrammedCooldownGui")
	if old2 then
		old2:Destroy()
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
	container.Position = UDim2.new(0.5, 0, 1, -116) -- Sits cleanly above the raised Pilgrammed Health & Mana bars
	container.Size = UDim2.fromOffset(74, 34)
	container.BackgroundTransparency = 1
	container.Visible = false -- Hidden when both Roll and Dive are ready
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

	local rollSlot = createSlot("RollIcon", container, ROLL_MASK, rollAssetId or "")
	rollSlot.button.LayoutOrder = 1
	local diveSlot = createSlot("DiveIcon", container, DIVE_MASK, diveAssetId or "")
	diveSlot.button.LayoutOrder = 2

	local camConn: RBXScriptConnection? = nil
	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local vy = cam.ViewportSize.Y
			deviceScale.Scale = math.clamp(vy / 1080, 0.85, 1.15)
		end
	end
	updateScale()
	local cam = workspace.CurrentCamera
	if cam then
		camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local readyHideAt = 0

	local function applySlotProgress(slot: IconSlot, ratio: number): boolean
		local r = math.clamp(ratio, 0, 1)
		local isReady = r >= 0.999
		slot.fillBar.Size = UDim2.fromScale(1, r)
		slot.button.BackgroundTransparency = if isReady then 1 else 0.72
		if isReady and not slot.wasReady then
			pulseSlot(slot)
		end
		slot.wasReady = isReady
		return isReady
	end

	local hud: CooldownHud = {
		Gui = gui,
		Update = function(_self: CooldownHud, rollRatio: number, diveRatio: number)
			local rollReady = applySlotProgress(rollSlot, rollRatio)
			local diveReady = applySlotProgress(diveSlot, diveRatio)
			if not rollReady or not diveReady then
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
			if gui.Parent then
				gui:Destroy()
			end
		end,
	}

	return hud
end

return PilgrammedCooldownHud
