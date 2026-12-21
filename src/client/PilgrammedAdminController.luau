--!strict
-- Pilgrammed Hand-Drawn Ink Admin & Tester Panel UI (uses GitHub assets/ui/*.png via PilgrammedInkTheme):
--   - Only mounts if the Server grants LocalPlayer attribute "AdminRole" ("Tester" | "Admin").
--   - Toggle with [F2] or the compact top-left hand-drawn "ADMIN [F2]" button.
--   - 4 tabs: Player, Teleport (19 map locations + Unlock Mirrors), Items & Stats, World.
--   - All mutations execute strictly on the Server via AdminAction RemoteEvent.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local PilgrammedInkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))

local LocalPlayer = Players.LocalPlayer
local C = PilgrammedInkTheme.COLORS

local PilgrammedAdminController = {}
local started = false
local isOpen = false
local closePanelFn: (() -> ())? = nil

type TabId = "Player" | "Teleport" | "Items" | "World"

local TELEPORT_LIST: { { id: string, label: string, color: Color3 } } = {
	{ id = "grotto", label = "Dead Man's Grotto", color = Color3.fromRGB(76, 66, 56) },
	{ id = "cold_trail", label = "Cold Trail Cliff", color = Color3.fromRGB(68, 92, 118) },
	{ id = "havenbrook", label = "Havenbrook Village", color = Color3.fromRGB(76, 108, 72) },
	{ id = "inn", label = "Havenbrook Inn (2F)", color = Color3.fromRGB(108, 84, 58) },
	{ id = "prairie", label = "The Prairie", color = Color3.fromRGB(82, 118, 66) },
	{ id = "windmill", label = "Windmill Highlands", color = Color3.fromRGB(92, 116, 70) },
	{ id = "bandit_mine", label = "Bandit Mine", color = Color3.fromRGB(86, 74, 62) },
	{ id = "kings_den", label = "Bandit King's Den", color = Color3.fromRGB(116, 66, 66) },
	{ id = "forest_hub", label = "The Forest (Hub)", color = Color3.fromRGB(48, 96, 74) },
	{ id = "forest_mirror", label = "Forest Trailhead", color = Color3.fromRGB(54, 104, 82) },
	{ id = "bjorn_cave", label = "Bjorn Cave", color = Color3.fromRGB(52, 74, 112) },
	{ id = "theodore", label = "Theodore's Cabin", color = Color3.fromRGB(66, 98, 76) },
	{ id = "forest_dock", label = "Forest Coast Dock", color = Color3.fromRGB(56, 98, 104) },
	{ id = "big_bay", label = "Big Bay Beach", color = Color3.fromRGB(54, 110, 128) },
	{ id = "jared_house", label = "Jared's House", color = Color3.fromRGB(62, 102, 118) },
	{ id = "dojo", label = "Dojo's Approach", color = Color3.fromRGB(48, 86, 94) },
	{ id = "desert", label = "Desert Outpost", color = Color3.fromRGB(134, 102, 58) },
	{ id = "outpost", label = "Mountain Outpost", color = Color3.fromRGB(78, 94, 126) },
	{ id = "ice_gauntlet", label = "Ice Gauntlet", color = Color3.fromRGB(64, 92, 134) },
}

function PilgrammedAdminController.Close()
	if closePanelFn then
		closePanelFn()
	end
end

function PilgrammedAdminController.Start(
	onToast: ((msg: string, col: Color3?) -> ())?,
	onBeforeOpen: (() -> ())?
)
	if started then
		return
	end
	started = true

	local adminRemote = Net.WaitForAdminActionEvent()
	local mounted = false

	local function mountAdminUi(role: string)
		if mounted then
			return
		end
		mounted = true

		local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
		local old = playerGui:FindFirstChild("PilgrammedAdminGui")
		if old then
			old:Destroy()
		end

		local gui = Instance.new("ScreenGui")
		gui.Name = "PilgrammedAdminGui"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 42
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
		gui.Parent = playerGui

		-- 1. Compact Floating Top-Left Toggle Pill ("ADMIN [F2]") — hidden on Title Screen
		local toggleBtn, _, toggleBorder, toggleLbl = PilgrammedInkTheme.CreateWobblyLabeledButton(
			gui,
			"AdminToggleButton",
			UDim2.fromOffset(128, 36),
			Color3.fromRGB(28, 24, 38),
			"ADMIN [F2]",
			15,
			15
		)
		toggleBtn.Position = UDim2.fromOffset(14, 14)
		toggleBtn.Visible = LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil
		toggleBorder.ImageColor3 = C.InkGold
		toggleLbl.TextColor3 = C.InkGold

		-- Subtle doodle gear accent on toggle pill
		local gearIcon = PilgrammedInkTheme.CreateDoodleIcon(toggleBtn, "Gear", 18, 18)
		gearIcon.Position = UDim2.new(0, 15, 0.5, 0)
		gearIcon.ImageColor3 = C.InkGold
		toggleLbl.Position = UDim2.fromOffset(22, 1)
		toggleLbl.Size = UDim2.new(1, -26, 1, -2)

		-- 2. Main Hand-Drawn Ink Admin Window
		local win, closeBtn, titleLbl = PilgrammedInkTheme.CreateWobblyModalWindow(
			gui,
			"AdminWindow",
			UDim2.fromOffset(640, 468),
			C.CloudDeep,
			"Admin Panel (" .. role .. ")",
			20
		)
		win.Position = UDim2.fromScale(0.5, 0.45)
		titleLbl.TextColor3 = C.InkGold

		local winScale = Instance.new("UIScale")
		winScale.Scale = 1
		winScale.Parent = win

		local function updateScale()
			local cam = workspace.CurrentCamera
			if not cam then
				return
			end
			local vp = cam.ViewportSize
			local sc = math.min((vp.X * 0.92) / 640, (vp.Y * 0.86) / 490)
			winScale.Scale = math.clamp(sc, 0.58, 1.08)
		end
		updateScale()
		if workspace.CurrentCamera then
			workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
		end

		-- Live Telemetry Bar (Zone | Pos | HP | Gold | God | Speed)
		local statusBar = PilgrammedInkTheme.CreateWobblyFrame(
			win,
			"StatusBar",
			UDim2.new(1, -36, 0, 30),
			C.InkCharcoal,
			0.18,
			Color3.fromRGB(130, 136, 152),
			23,
			0.45
		)
		statusBar.Position = UDim2.fromOffset(18, 62)

		local statusLbl = Instance.new("TextLabel")
		statusLbl.Name = "StatusText"
		statusLbl.Size = UDim2.new(1, -16, 1, 0)
		statusLbl.Position = UDim2.fromOffset(8, 0)
		statusLbl.BackgroundTransparency = 1
		statusLbl.FontFace = PilgrammedInkTheme.FONT_SERIF
		statusLbl.TextSize = 14
		statusLbl.TextXAlignment = Enum.TextXAlignment.Left
		statusLbl.TextColor3 = C.InkWhite
		statusLbl.Text = "Ready."
		statusLbl.ZIndex = 25
		statusLbl.Parent = statusBar
		PilgrammedInkTheme.AddInkTextStroke(statusLbl, 1.2)

		-- Tab Bar (4 Color-Coded Pilgrammed Tabs)
		local tabRow = Instance.new("Frame")
		tabRow.Name = "TabRow"
		tabRow.Position = UDim2.fromOffset(18, 100)
		tabRow.Size = UDim2.new(1, -36, 0, 38)
		tabRow.BackgroundTransparency = 1
		tabRow.ZIndex = 24
		tabRow.Parent = win

		local tabLayout = Instance.new("UIListLayout")
		tabLayout.FillDirection = Enum.FillDirection.Horizontal
		tabLayout.Padding = UDim.new(0, 8)
		tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
		tabLayout.Parent = tabRow

		local TAB_SPECS: { { id: TabId, label: string, color: Color3 } } = {
			{ id = "Player", label = "Player", color = C.TabStats },
			{ id = "Teleport", label = "Teleport", color = C.TabAchieve },
			{ id = "Items", label = "Items & Stats", color = C.TabQuest },
			{ id = "World", label = "World", color = C.TabBestiary },
		}

		local tabButtons: { [TabId]: { btn: TextButton, fill: ImageLabel, border: ImageLabel, color: Color3 } } = {}
		local tabPages: { [TabId]: ScrollingFrame } = {}
		local activeTab: TabId = "Player"

		local contentHolder = Instance.new("Frame")
		contentHolder.Name = "ContentHolder"
		contentHolder.Position = UDim2.fromOffset(18, 146)
		contentHolder.Size = UDim2.new(1, -36, 1, -164)
		contentHolder.BackgroundTransparency = 1
		contentHolder.ZIndex = 23
		contentHolder.Parent = win

		local function makeScrollPage(name: string): ScrollingFrame
			local sf = Instance.new("ScrollingFrame")
			sf.Name = name
			sf.Size = UDim2.fromScale(1, 1)
			sf.BackgroundTransparency = 1
			sf.BorderSizePixel = 0
			sf.ScrollBarThickness = 6
			sf.ScrollBarImageColor3 = C.InkGold
			sf.CanvasSize = UDim2.new(0, 0, 0, 0)
			sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
			sf.Visible = false
			sf.ZIndex = 24
			sf.Parent = contentHolder

			local pad = Instance.new("UIPadding")
			pad.PaddingTop = UDim.new(0, 4)
			pad.PaddingBottom = UDim.new(0, 10)
			pad.PaddingLeft = UDim.new(0, 2)
			pad.PaddingRight = UDim.new(0, 8)
			pad.Parent = sf

			local list = Instance.new("UIListLayout")
			list.Padding = UDim.new(0, 10)
			list.SortOrder = Enum.SortOrder.LayoutOrder
			list.Parent = sf

			return sf
		end

		local function addSectionHeader(page: ScrollingFrame, text: string, order: number)
			local lbl = Instance.new("TextLabel")
			lbl.Name = "Hdr_" .. text
			lbl.LayoutOrder = order
			lbl.Size = UDim2.new(1, 0, 0, 22)
			lbl.BackgroundTransparency = 1
			lbl.FontFace = PilgrammedInkTheme.FONT_BOLD
			lbl.TextSize = 16
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = C.InkGold
			lbl.Text = text
			lbl.ZIndex = 25
			lbl.Parent = page
			PilgrammedInkTheme.AddInkTextStroke(lbl, 1.4)
		end

		local function addButtonGrid(page: ScrollingFrame, order: number, cols: number, cellHeight: number): Frame
			local grid = Instance.new("Frame")
			grid.Name = "Grid_" .. tostring(order)
			grid.LayoutOrder = order
			grid.Size = UDim2.new(1, 0, 0, 0)
			grid.AutomaticSize = Enum.AutomaticSize.Y
			grid.BackgroundTransparency = 1
			grid.ZIndex = 25
			grid.Parent = page

			local gl = Instance.new("UIGridLayout")
			gl.CellSize = UDim2.new(1 / cols, -8, 0, cellHeight)
			gl.CellPadding = UDim2.fromOffset(8, 8)
			gl.SortOrder = Enum.SortOrder.LayoutOrder
			gl.Parent = grid
			return grid
		end

		local function fireAdmin(cmd: string, arg: any?)
			adminRemote:FireServer(cmd, arg)
		end

		local function makeActionBtn(
			parent: Instance,
			order: number,
			label: string,
			fillCol: Color3,
			onClick: () -> ()
		): (TextButton, ImageLabel, ImageLabel, TextLabel)
			local btn, fill, border, lbl = PilgrammedInkTheme.CreateWobblyLabeledButton(
				parent,
				"Btn_" .. label,
				UDim2.fromOffset(140, 38),
				fillCol,
				label,
				15,
				26
			)
			btn.LayoutOrder = order
			btn.Activated:Connect(onClick)
			return btn, fill, border, lbl
		end

		local function selectTab(id: TabId)
			activeTab = id
			for tid, rec in pairs(tabButtons) do
				local on = (tid == id)
				rec.fill.ImageColor3 = if on then rec.color else C.InkCharcoal
				rec.border.ImageColor3 = if on then C.InkGold else C.InkWhite
			end
			for tid, pg in pairs(tabPages) do
				pg.Visible = (tid == id)
			end
		end

		for idx, spec in TAB_SPECS do
			local btn, fill, border = PilgrammedInkTheme.CreateWobblyLabeledButton(
				tabRow,
				"Tab_" .. spec.id,
				UDim2.new(0.25, -6, 1, 0),
				spec.color,
				spec.label,
				16,
				25
			)
			btn.LayoutOrder = idx
			tabButtons[spec.id] = { btn = btn, fill = fill, border = border, color = spec.color }
			tabPages[spec.id] = makeScrollPage("Page_" .. spec.id)
			btn.Activated:Connect(function()
				selectTab(spec.id)
			end)
		end

		-- ================================================================ TAB 1: PLAYER
		local pPage = tabPages.Player
		addSectionHeader(pPage, "Vitals & Invulnerability", 1)
		local pGrid1 = addButtonGrid(pPage, 2, 3, 40)

		makeActionBtn(pGrid1, 1, "Full Heal & Mana", C.BuyGreen, function()
			fireAdmin("HealFull")
		end)
		local _, godFill, godBorder, godLbl = makeActionBtn(pGrid1, 2, "God Mode: OFF", C.InkCharcoal, function()
			fireAdmin("ToggleGodMode")
		end)
		makeActionBtn(pGrid1, 3, "Clear Cooldowns", C.TabStats, function()
			fireAdmin("ClearCooldowns")
		end)

		addSectionHeader(pPage, "Movement & Testing Shortcuts", 3)
		local pGrid2 = addButtonGrid(pPage, 4, 3, 40)

		local _, spd1Fill, spd1Border = makeActionBtn(pGrid2, 1, "Speed: 1x", C.InkSelected, function()
			fireAdmin("SetSpeedMult", 1.0)
		end)
		local _, spd2Fill, spd2Border = makeActionBtn(pGrid2, 2, "Speed: 2x", C.InkCharcoal, function()
			fireAdmin("SetSpeedMult", 2.0)
		end)
		local _, spd3Fill, spd3Border = makeActionBtn(pGrid2, 3, "Speed: 3.5x", C.InkCharcoal, function()
			fireAdmin("SetSpeedMult", 3.5)
		end)
		local _, jumpFill, jumpBorder, jumpLbl = makeActionBtn(pGrid2, 4, "Jump Boost: OFF", C.InkCharcoal, function()
			fireAdmin("ToggleJumpBoost")
		end)
		makeActionBtn(pGrid2, 5, "Test Sit-Idle Now", C.TabAchieve, function()
			if closePanelFn then
				closePanelFn()
			end
			LocalPlayer:SetAttribute("LongIdleSitDelay", 0.25)
			task.delay(1.8, function()
				LocalPlayer:SetAttribute("LongIdleSitDelay", nil)
			end)
			if onToast then
				onToast("Triggering Sit & Plant Weapon Idle...", C.InkGold)
			end
		end)
		makeActionBtn(pGrid2, 6, "Kill Self (Fade)", C.DangerRed, function()
			fireAdmin("KillSelf")
		end)

		addSectionHeader(pPage, "Profile & Character", 5)
		local pGrid3 = addButtonGrid(pPage, 6, 2, 40)
		makeActionBtn(pGrid3, 1, "Save Profile Now", C.TabQuest, function()
			fireAdmin("SaveProfileNow")
		end)
		makeActionBtn(pGrid3, 2, "Re-open Customizer", C.TabGuild, function()
			if closePanelFn then
				closePanelFn()
			end
			fireAdmin("ReopenCustomizer")
		end)

		-- ================================================================ TAB 2: TELEPORT
		local tPage = tabPages.Teleport
		addSectionHeader(tPage, "Fast Travel & Mirrors", 1)
		local tTopGrid = addButtonGrid(tPage, 2, 1, 38)
		local _, _, unlockBorder = makeActionBtn(tTopGrid, 1, "Unlock All Fast-Travel Mirrors", Color3.fromRGB(64, 98, 128), function()
			fireAdmin("UnlockAllMirrors")
		end)
		unlockBorder.ImageColor3 = C.InkGold

		addSectionHeader(tPage, "Warp to Any Location (19 Presets)", 3)
		local tGrid = addButtonGrid(tPage, 4, 2, 38)
		for idx, preset in TELEPORT_LIST do
			makeActionBtn(tGrid, idx, preset.label, preset.color, function()
				fireAdmin("Teleport", preset.id)
			end)
		end

		-- ================================================================ TAB 3: ITEMS & STATS
		local iPage = tabPages.Items
		addSectionHeader(iPage, "Currency & Progression", 1)
		local iGrid1 = addButtonGrid(iPage, 2, 3, 38)
		makeActionBtn(iGrid1, 1, "+100 Gold", Color3.fromRGB(118, 94, 42), function()
			fireAdmin("GiveGold", 100)
		end)
		makeActionBtn(iGrid1, 2, "+1,000 Gold", Color3.fromRGB(134, 106, 44), function()
			fireAdmin("GiveGold", 1000)
		end)
		makeActionBtn(iGrid1, 3, "+10,000 Gold", Color3.fromRGB(150, 114, 42), function()
			fireAdmin("GiveGold", 10000)
		end)
		makeActionBtn(iGrid1, 4, "+1,000 BankG", Color3.fromRGB(92, 82, 54), function()
			fireAdmin("GiveBankGold", 1000)
		end)
		makeActionBtn(iGrid1, 5, "+1 Level", C.TabAchieve, function()
			fireAdmin("AddLevels", 1)
		end)
		makeActionBtn(iGrid1, 6, "+5 Levels", Color3.fromRGB(58, 118, 72), function()
			fireAdmin("AddLevels", 5)
		end)

		addSectionHeader(iPage, "Supplies & Full Kits", 3)
		local iGrid2 = addButtonGrid(iPage, 4, 2, 38)
		makeActionBtn(iGrid2, 1, "+5 Health Potions", Color3.fromRGB(136, 54, 62), function()
			fireAdmin("GivePotions", 5)
		end)
		makeActionBtn(iGrid2, 2, "+25 All Materials", Color3.fromRGB(88, 98, 64), function()
			fireAdmin("GiveMaterialsPack")
		end)
		local _, _, allWepBorder = makeActionBtn(iGrid2, 3, "Grant ALL Weapons", C.TabStats, function()
			fireAdmin("GiveWeapon", "ALL")
		end)
		allWepBorder.ImageColor3 = C.InkGold
		local _, _, allGearBorder = makeActionBtn(iGrid2, 4, "Grant ALL Gear", C.TabGuild, function()
			fireAdmin("GiveAllGear")
		end)
		allGearBorder.ImageColor3 = C.InkGold

		addSectionHeader(iPage, "Individual Weapons", 5)
		local iGrid3 = addButtonGrid(iPage, 6, 3, 36)
		local wOrder = 0
		for _, wid in WeaponCatalog.OrderedIds do
			if wid ~= "HealthPotion" then
				wOrder += 1
				local spec = WeaponCatalog.Get(wid)
				local label = if spec then spec.displayName else wid
				makeActionBtn(iGrid3, wOrder, label, C.InkCharcoal, function()
					fireAdmin("GiveWeapon", wid)
				end)
			end
		end

		makeActionBtn(iGrid3, wOrder + 1, "Equip Stormbreaker", C.TabStats, function()
			fireAdmin("EquipStormbreaker")
		end)

		-- ================================================================ TAB 4: WORLD
		local wPage = tabPages.World
		addSectionHeader(wPage, "Time of Day", 1)
		local wGrid1 = addButtonGrid(wPage, 2, 4, 40)
		makeActionBtn(wGrid1, 1, "Dawn", Color3.fromRGB(128, 92, 68), function()
			fireAdmin("SetTimeOfDay", "Dawn")
		end)
		makeActionBtn(wGrid1, 2, "Noon", Color3.fromRGB(72, 114, 134), function()
			fireAdmin("SetTimeOfDay", "Noon")
		end)
		makeActionBtn(wGrid1, 3, "Sunset", Color3.fromRGB(142, 78, 56), function()
			fireAdmin("SetTimeOfDay", "Sunset")
		end)
		makeActionBtn(wGrid1, 4, "Night", Color3.fromRGB(42, 48, 78), function()
			fireAdmin("SetTimeOfDay", "Night")
		end)

		addSectionHeader(wPage, "Enemies & Debug", 3)
		local wGrid2 = addButtonGrid(wPage, 4, 1, 42)
		makeActionBtn(wGrid2, 1, "Clear Nearby Enemies (140 Studs)", C.DangerRed, function()
			fireAdmin("ClearNearbyEnemies")
		end)

		-- ================================================================ Live State Refresh
		local function refreshAdminToggles()
			local god = LocalPlayer:GetAttribute("AdminGodMode") == true
			godLbl.Text = if god then "God Mode: ON" else "God Mode: OFF"
			godFill.ImageColor3 = if god then C.BuyGreen else C.InkCharcoal
			godBorder.ImageColor3 = if god then C.InkGold else C.InkWhite

			local jb = LocalPlayer:GetAttribute("AdminJumpBoost") == true
			jumpLbl.Text = if jb then "Jump Boost: ON" else "Jump Boost: OFF"
			jumpFill.ImageColor3 = if jb then C.BuyGreen else C.InkCharcoal
			jumpBorder.ImageColor3 = if jb then C.InkGold else C.InkWhite

			local mult = (LocalPlayer:GetAttribute("AdminSpeedMult") :: number?) or 1
			local is1 = mult < 1.5
			local is2 = mult >= 1.5 and mult < 2.8
			local is3 = mult >= 2.8
			spd1Fill.ImageColor3 = if is1 then C.TabStats else C.InkCharcoal
			spd1Border.ImageColor3 = if is1 then C.InkGold else C.InkWhite
			spd2Fill.ImageColor3 = if is2 then C.TabStats else C.InkCharcoal
			spd2Border.ImageColor3 = if is2 then C.InkGold else C.InkWhite
			spd3Fill.ImageColor3 = if is3 then C.TabStats else C.InkCharcoal
			spd3Border.ImageColor3 = if is3 then C.InkGold else C.InkWhite
		end
		refreshAdminToggles()
		LocalPlayer:GetAttributeChangedSignal("AdminGodMode"):Connect(refreshAdminToggles)
		LocalPlayer:GetAttributeChangedSignal("AdminJumpBoost"):Connect(refreshAdminToggles)
		LocalPlayer:GetAttributeChangedSignal("AdminSpeedMult"):Connect(refreshAdminToggles)

		-- Open / Close controls
		local function setOpen(nextOpen: boolean)
			if nextOpen and LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
				return
			end
			if nextOpen and onBeforeOpen then
				onBeforeOpen()
			end
			isOpen = nextOpen
			win.Visible = nextOpen
			LocalPlayer:SetAttribute("MenuModalOpen", nextOpen)
		end
		closePanelFn = function()
			if isOpen then
				setOpen(false)
			end
		end

		toggleBtn.Activated:Connect(function()
			setOpen(not isOpen)
		end)
		closeBtn.Activated:Connect(function()
			setOpen(false)
		end)

		LocalPlayer:GetAttributeChangedSignal("ActiveSaveSlot"):Connect(function()
			local inGame = LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil
			toggleBtn.Visible = inGame
			if not inGame and isOpen then
				setOpen(false)
			end
		end)

		UserInputService.InputBegan:Connect(function(input: InputObject, gpe: boolean)
			if gpe or UserInputService:GetFocusedTextBox() then
				return
			end
			if input.KeyCode == Enum.KeyCode.F2 then
				setOpen(not isOpen)
			elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
				setOpen(false)
			end
		end)

		-- Server result toast feedback
		adminRemote.OnClientEvent:Connect(function(kind: unknown, ok: unknown, msg: unknown)
			if kind == "Result" and typeof(msg) == "string" then
				if onToast then
					onToast("[Admin] " .. msg, if ok == true then C.InkGold else C.InkCoral)
				end
			end
		end)

		-- Lightweight 4 Hz telemetry refresh while modal is open
		local acc = 0
		RunService.Heartbeat:Connect(function(dt: number)
			if not isOpen then
				return
			end
			acc += dt
			if acc < 0.25 then
				return
			end
			acc = 0
			local char = LocalPlayer.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			local posTxt = if hrp and hrp:IsA("BasePart")
				then string.format("%.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
				else "-"
			local hpTxt = if hum then string.format("%.0f/%.0f", hum.Health, hum.MaxHealth) else "-"
			local zone = tostring(LocalPlayer:GetAttribute("CurrentZoneId") or "-")
			local gold = tostring(LocalPlayer:GetAttribute("Gold") or 0)
			local lv = tostring(LocalPlayer:GetAttribute("Level") or 1)
			statusLbl.Text = string.format(
				"Zone: %s  |  Pos: (%s)  |  HP: %s  |  Lv.%s  |  %sG",
				zone,
				posTxt,
				hpTxt,
				lv,
				gold
			)
		end)

		selectTab("Player")
	end

	-- Mount ONLY once Server sets AdminRole attribute
	local existingRole = LocalPlayer:GetAttribute("AdminRole")
	if typeof(existingRole) == "string" and existingRole ~= "" then
		mountAdminUi(existingRole)
	end
	LocalPlayer:GetAttributeChangedSignal("AdminRole"):Connect(function()
		local r = LocalPlayer:GetAttribute("AdminRole")
		if typeof(r) == "string" and r ~= "" then
			mountAdminUi(r)
		end
	end)
end

return PilgrammedAdminController
