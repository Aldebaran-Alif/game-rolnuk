--!strict
-- Authentic Pilgrammed Bottom-Right HUD & RPG Utility Modals (pilgrammed-ui):
--   1. Dynamic Move Keybind Hints (right-aligned serif text, 100% transparent bg, reacts to equipped weapon & Apples)
--   2. Vertical 5-Icon Floating Utility Rail (Map/Atlas, Book, Backpack, Settings, Help) — crisp black-outlined
--      white hand-drawn pixel icons, 100% transparent bg, hover pop & dark-ink tooltip
--   3. Working Pilgrammed RPG Modals:
--      - World Atlas (live 2D schematic map with real-time player pin + zone info + Mirrors + Manual Save)
--      - Adventurer's Book (live StatFormula breakdown, EXP/SP, active quests & equipped loadout)
--      - Backpack (Sort By Tier / Name, Weapons, Equipment with Tier badges, Potions, Wood & Eat Apple action)
--      - Classic #000000 Pilgrammed Help Menu (left sidebar tabs + color-coded RPG mechanics guide)
-- Zero external asset IDs; single-modal stack synced with MenuModalOpen attribute.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local Net = require(Shared:WaitForChild("Net"))
local SkillCatalog = require(Shared:WaitForChild("SkillCatalog"))
local StatFormula = require(Shared:WaitForChild("StatFormula"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PilgrammedBagController = require(script.Parent:WaitForChild("PilgrammedBagController"))

local LocalPlayer = Players.LocalPlayer

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local SANS_BASE = Font.fromEnum(Enum.Font.BuilderSans)
local FONT_SERIF_REG = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
local FONT_SERIF_BOLD = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local FONT_SERIF_ITALIC = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local FONT_SANS_REG = Font.new(SANS_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
local FONT_SANS_BOLD = Font.new(SANS_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local ICON_GRID = 18

-- 5 Crisp 18x18 Monochrome White Pixel Icons (auto-outlined with thick black ink stroke)
local MAP_ICON_MASK: { string } = {
	"..................";
	"..WWWWWWWWWWWWWW..";
	"..W............W..";
	"..W..WW..WWWW..W..";
	"..W.WWWW....W..W..";
	"..W.WWWW..WWW..W..";
	"..W..WW...W....W..";
	"..W.......W.WW.W..";
	"..W..WWWWWW.WW.W..";
	"..W..W.........W..";
	"..W..W...WWWW..W..";
	"..W..WWW.W..W..W..";
	"..W....W.WWWW..W..";
	"..W.WW.W.......W..";
	"..W.WW...WWWWW.W..";
	"..W............W..";
	"..WWWWWWWWWWWWWW..";
	"..................";
}

local BOOK_ICON_MASK: { string } = {
	"..................";
	"....WWWWWWWWWW....";
	"...WWWWWWWWWWWW...";
	"...WW........WW...";
	"...WW.WWWWWW.WW...";
	"...WW........WW...";
	"...WW.WWWWWW.WW...";
	"...WW........WW...";
	"...WW.WWWW...WW...";
	"...WW........WW...";
	"...WW........WW...";
	"...WW........WW...";
	"...WWWWWWWWWWWW...";
	"...WW........WW...";
	"...WWWWWWWWWWWW...";
	"....WWWWWWWWWW....";
	".......WW.........";
	"..................";
}

local BACKPACK_ICON_MASK: { string } = {
	"..................";
	"......WWWWWW......";
	".....WW....WW.....";
	"....WWWWWWWWWW....";
	"...WWWWWWWWWWWW...";
	"...WW........WW...";
	"..WWW.WWWWWW.WWW..";
	"..WWW.W....W.WWW..";
	"..WWW.WW..WW.WWW..";
	"..WWW..WWWW..WWW..";
	"..WWW........WWW..";
	"..WWW.WWWWWW.WWW..";
	"..WWW.W....W.WWW..";
	"..WWW.WWWWWW.WWW..";
	"...WW........WW...";
	"...WWWWWWWWWWWW...";
	"....WWWWWWWWWW....";
	"..................";
}

local GEAR_ICON_MASK: { string } = {
	"..................";
	".......WWWW.......";
	".......WWWW.......";
	"...WW..WWWW..WW...";
	"..WWWWWWWWWWWWWW..";
	"..WWWWWWWWWWWWWW..";
	"...WWWW....WWWW...";
	".WWWWW......WWWWW.";
	".WWWWW......WWWWW.";
	".WWWWW......WWWWW.";
	".WWWWW......WWWWW.";
	"...WWWW....WWWW...";
	"..WWWWWWWWWWWWWW..";
	"..WWWWWWWWWWWWWW..";
	"...WW..WWWW..WW...";
	".......WWWW.......";
	".......WWWW.......";
	"..................";
}

local HELP_ICON_MASK: { string } = {
	"..................";
	".....WWWWWWWW.....";
	"...WWWWWWWWWWWW...";
	"..WWWWWWWWWWWWWW..";
	"..WWWW......WWWW..";
	"..WWWW......WWWW..";
	"............WWWW..";
	"..........WWWWW...";
	"........WWWWWW....";
	".......WWWWW......";
	".......WWWW.......";
	".......WWWW.......";
	"..................";
	".......WWWW.......";
	".......WWWW.......";
	".......WWWW.......";
	"..................";
	"..................";
}

local PALETTE = table.freeze({
	InkBg = Color3.fromRGB(14, 13, 18),
	InkCard = Color3.fromRGB(22, 22, 28),
	InkCardAlt = Color3.fromRGB(28, 28, 36),
	PureBlack = Color3.fromRGB(0, 0, 0),
	BorderWhite = Color3.fromRGB(242, 240, 236),
	BorderDim = Color3.fromRGB(108, 110, 124),
	TextMain = Color3.fromRGB(246, 244, 238),
	TextMuted = Color3.fromRGB(178, 182, 198),
	CloseCoral = Color3.fromRGB(255, 92, 108),
	Gold = Color3.fromRGB(255, 224, 92),
	Strength = Color3.fromRGB(230, 126, 0),
	Intellect = Color3.fromRGB(43, 130, 255),
	Agility = Color3.fromRGB(76, 217, 100),
	Dexterity = Color3.fromRGB(240, 196, 70),
	Defense = Color3.fromRGB(186, 198, 220),
	HpRed = Color3.fromRGB(238, 72, 72),
})

type ActiveModal = "None" | "Map" | "Book" | "Backpack" | "Help"
type HelpTabId = "Combat" | "Movement" | "Stats" | "World" | "Gathering"

type HintEntry = {
	label: string,
	key: string,
}

type HelpSection = {
	id: HelpTabId,
	title: string,
	lines: { { text: string, color: Color3? } },
}

local HELP_SECTIONS: { HelpSection } = {
	{
		id = "Combat",
		title = "COMBAT & PARRYING",
		lines = {
			{ text = "Left Click (M1) — Chain a 3-hit melee combo or fire Mana bolts with Magic Branch." },
			{ text = "Heavy Attack [R] — Unleash a high-impact spinning strike or explosive Mana orb.", color = PALETTE.Gold },
			{ text = "Parry / Block [F] — Tap right before impact for a Perfect Parry that reflects damage and staggers enemies!", color = Color3.fromRGB(162, 226, 255) },
			{ text = "Hold [F] to Block incoming swings at reduced damage; breaking guard opens you to hits." },
			{ text = "Air Stomp [C] — Press C while airborne to slam downward with an AoE shockwave.", color = PALETTE.Strength },
			{ text = "Hotbar [1 - 9] — Equip Weapons or Drink Health Potions straight from your bottom bar." },
			{ text = "Weapons Backpack [E] — Open your Weapons Backpack; hover any weapon to inspect its stats & lore.", color = PALETTE.Gold },
		},
	},
	{
		id = "Movement",
		title = "MOVEMENT & PARKOUR",
		lines = {
			{ text = "Sprint Toggle [Ctrl] — Toggle fast running across Havenbrook and The Prairie." },
			{ text = "Roll / Side Dash [Q] — On ground, tap Q for an evasive 360 roll or side-step dash.", color = PALETTE.Agility },
			{ text = "Air Dive [Q in mid-air] — Launch forward in a continuous glide to cross wide gaps!", color = Color3.fromRGB(162, 226, 255) },
			{ text = "Double Jump [Space] — Press Space again in mid-air for an extra upward vault." },
			{ text = "Wall Climb & Mantle — Jump onto vertical cliffs to climb and automatically vault ledges." },
		},
	},
	{
		id = "Stats",
		title = "STATS, SKILLS & EQUIPMENT",
		lines = {
			{ text = "Strength — Increases Melee weapon damage (+0.5% per point).", color = PALETTE.Strength },
			{ text = "Intellect — Increases Magic damage (+0.5%) and boosts Max Mana (+1 per point).", color = PALETTE.Intellect },
			{ text = "Agility — Increases WalkSpeed for faster exploration and kiting.", color = PALETTE.Agility },
			{ text = "Dexterity — Boosts melee swing speed (+0.5% per point).", color = PALETTE.Dexterity },
			{ text = "Defense — Reduces incoming damage via flat armor and diminishing DR.", color = PALETTE.Defense },
			{ text = "Visit the Cabinet inside 1F of Havenbrook Inn to spend Skill Points & equip Armor, Helmets, and Accessories." },
		},
	},
	{
		id = "World",
		title = "HAVENBROOK & OVERWORLD REGIONS",
		lines = {
			{ text = "Echoing Grotto — Starting cave carved into the Western Mountains. Speak to Elder-ton by the campfire." },
			{ text = "Havenbrook Village — Walled safe town! Inside the 2-Story Inn: Floor 1 has Captain Bram & Cabinet, Floor 2 has Spawn Beds.", color = PALETTE.Gold },
			{ text = "The Prairie Crossroads — Follow the dirt highway east of Havenbrook Bridge to branch into 3 new regions:", color = PALETTE.Agility },
			{ text = "  • Turn LEFT (-Z) -> Big Bay (sandy harbor, pier, sailboat & Big Bay Mirror).", color = Color3.fromRGB(132, 232, 255) },
			{ text = "  • Turn RIGHT (+Z) -> The Forest (stone canyon staircase, ancient woodland & Björn Cave).", color = Color3.fromRGB(132, 234, 134) },
			{ text = "  • Go FORWARD (+X) -> Desert of Foreboding Terror (sandstone canyon arch, dunes, oasis & Temple).", color = PALETTE.Gold },
			{ text = "Teller's Bank & Blacksmith — Store Gold safely at the Bank; sell Wood/Apples and buy gear at the Blacksmith Forge." },
		},
	},
	{
		id = "Gathering",
		title = "CHOPPING TREES & LOOT",
		lines = {
			{ text = "Every tree outside the village can be chopped down with your weapon!", color = PALETTE.Agility },
			{ text = "Larger trees have more health and yield significantly more Wood and crisp Apples.", color = PALETTE.Gold },
			{ text = "Eat Apple [G] — Restore +20 HP anywhere in the world (or click Eat inside Backpack).", color = PALETTE.HpRed },
			{ text = "Sell spare Wood and Apples to the Blacksmith in Havenbrook Village for extra Gold." },
			{ text = "Thieves roaming The Prairie drop Gold, EXP, Wooden Daggers, Copper Swords, and rare Bandit Bandanas." },
		},
	},
}

-- ================================================================ Pixel Icon Renderer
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

local function renderMonochromeIcon(parent: Instance, mask: { string })
	local grid = buildOutlinedPixels(mask)
	local cell = 1 / ICON_GRID
	local white = Color3.fromRGB(252, 250, 246)
	local black = Color3.fromRGB(8, 8, 10)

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
			local px = Instance.new("Frame")
			px.Name = "Px"
			px.BorderSizePixel = 0
			px.Active = false
			px.BackgroundColor3 = if v == 2 then white else black
			px.Position = UDim2.fromScale((x - 1) * cell, (y - 1) * cell)
			px.Size = UDim2.fromScale((runEnd - x + 1) * cell + 0.003, cell + 0.003)
			px.ZIndex = if v == 2 then 4 else 3
			px.Parent = parent
			x = runEnd + 1
		end
	end
end

-- ================================================================ Pure Helpers
local function makeBorderBox(parent: Instance, name: string, bg: Color3, rimCol: Color3, rimThick: number): Frame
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

local function makeCloseCircle(parent: Instance, zIndex: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = "CloseBtn"
	btn.AnchorPoint = Vector2.new(1, 0)
	btn.Position = UDim2.new(1, -10, 0, 10)
	btn.Size = UDim2.fromOffset(30, 30)
	btn.BackgroundColor3 = PALETTE.CloseCoral
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.FontFace = FONT_SERIF_BOLD
	btn.TextSize = 15
	btn.TextColor3 = Color3.fromRGB(16, 12, 16)
	btn.Text = "X"
	btn.ZIndex = zIndex
	btn.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = btn

	local rim = Instance.new("UIStroke")
	rim.Color = Color3.new(0, 0, 0)
	rim.Thickness = 2
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = btn
	return btn
end

local function clearListItems(container: Instance)
	for _, ch in container:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
end

local function formatEquipStats(stats: { [string]: number }): string
	local parts: { string } = {}
	if stats.max_health then
		table.insert(parts, string.format("+%d HP", stats.max_health))
	end
	if stats.max_mana then
		table.insert(parts, string.format("+%d Mana", stats.max_mana))
	end
	if stats.strength then
		table.insert(parts, string.format("+%d STR", stats.strength))
	end
	if stats.intellect then
		table.insert(parts, string.format("+%d INT", stats.intellect))
	end
	if stats.dexterity then
		table.insert(parts, string.format("+%d DEX", stats.dexterity))
	end
	if stats.defense then
		table.insert(parts, string.format("+%d DEF", stats.defense))
	end
	if stats.agility then
		table.insert(parts, string.format("+%d AGI", stats.agility))
	end
	if stats.crit_chance then
		table.insert(parts, string.format("+%d%% Crit", math.floor(stats.crit_chance * 100 + 0.5)))
	end
	if stats.parry_window then
		table.insert(parts, string.format("+%.2fs Parry", stats.parry_window))
	end
	return table.concat(parts, "  •  ")
end

local function buildWeaponHints(weaponId: string, appleCount: number): { HintEntry }
	local spec = WeaponCatalog.Get(weaponId)
	local out: { HintEntry } = {}
	if spec then
		if spec.kind == "Melee" then
			table.insert(out, { label = "Heavy Attack", key = "R" })
			table.insert(out, { label = "Parry / Block", key = "F" })
			table.insert(out, { label = "Roll / Dive", key = "Q" })
			table.insert(out, { label = "Air Stomp", key = "C" })
		elseif spec.kind == "Mage" then
			table.insert(out, { label = "Heavy Orb", key = "R" })
			table.insert(out, { label = "Parry / Block", key = "F" })
			table.insert(out, { label = "Roll / Dive", key = "Q" })
			table.insert(out, { label = "Air Stomp", key = "C" })
		else
			table.insert(out, { label = "Drink Potion", key = "Click" })
			table.insert(out, { label = "Parry / Block", key = "F" })
			table.insert(out, { label = "Roll / Dive", key = "Q" })
		end
	else
		table.insert(out, { label = "Parry / Block", key = "F" })
		table.insert(out, { label = "Roll / Dive", key = "Q" })
		table.insert(out, { label = "Air Stomp", key = "C" })
	end
	if appleCount > 0 then
		table.insert(out, { label = "Eat Apple", key = "G" })
	end
	table.insert(out, { label = "Backpack", key = "E" })
	return out
end

local MAP_MIN_X, MAP_MAX_X = -420, 1420
local MAP_MIN_Z, MAP_MAX_Z = -780, 560

local function worldToMapUV(x: number, z: number): (number, number)
	local u = math.clamp((x - MAP_MIN_X) / (MAP_MAX_X - MAP_MIN_X), 0.03, 0.97)
	local v = math.clamp((z - MAP_MIN_Z) / (MAP_MAX_Z - MAP_MIN_Z), 0.05, 0.95)
	return u, v
end

-- ================================================================ Module
local PilgrammedRightHud = {}
local started = false
local internalCloseModalsFn: (() -> ())? = nil

function PilgrammedRightHud.CloseModals()
	if internalCloseModalsFn then
		internalCloseModalsFn()
	end
end

function PilgrammedRightHud.Start(
	onToggleSettings: (() -> ())?,
	onToast: ((msg: string, col: Color3?) -> ())?
)
	if started then
		return
	end
	started = true

	local profileSync = Net.WaitForProfileSyncEvent()
	local saveSlotAction = Net.WaitForSaveSlotActionEvent()
	local shopAction = Net.WaitForShopActionEvent()
	local menuOpen = Net.WaitForMenuOpenEvent()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	for _, oldName in { "PilgrammedRightHudGui", "PilgrammedRightModalGui" } do
		local old = playerGui:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end

	-- ================================================================ 1. Always-On Bottom-Right HUD Layer (DisplayOrder 10)
	local hudGui = Instance.new("ScreenGui")
	hudGui.Name = "PilgrammedRightHudGui"
	hudGui.ResetOnSpawn = false
	hudGui.DisplayOrder = 10
	hudGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	hudGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	hudGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	hudGui.Parent = playerGui

	-- Root holder hidden on Title Screen until Save Slot is active
	local hudRoot = Instance.new("Frame")
	hudRoot.Name = "BottomRightCluster"
	hudRoot.AnchorPoint = Vector2.new(1, 1)
	hudRoot.Position = UDim2.new(1, -10, 1, -12)
	hudRoot.Size = UDim2.fromOffset(344, 248)
	hudRoot.BackgroundTransparency = 1
	hudRoot.Visible = LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil
	hudRoot.Active = false
	hudRoot.Parent = hudGui

	local hudScale = Instance.new("UIScale")
	hudScale.Scale = 1
	hudScale.Parent = hudRoot

	-- 1A. Vertical 5-Icon Pilgrammed Floating Utility Rail (far right, 100% transparent bg)
	local railFrame = Instance.new("Frame")
	railFrame.Name = "UtilityRail"
	railFrame.AnchorPoint = Vector2.new(1, 1)
	railFrame.Position = UDim2.new(1, 0, 1, 0)
	railFrame.Size = UDim2.fromOffset(46, 244)
	railFrame.BackgroundTransparency = 1
	railFrame.Active = false
	railFrame.Parent = hudRoot

	local railLayout = Instance.new("UIListLayout")
	railLayout.FillDirection = Enum.FillDirection.Vertical
	railLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	railLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	railLayout.SortOrder = Enum.SortOrder.LayoutOrder
	railLayout.Padding = UDim.new(0, 7)
	railLayout.Parent = railFrame

	-- 1B. Dynamic Move Keybind Hints (right-aligned serif with authentic Pilgrammed right-to-left fading black ribbon)
	local hintsFrame = Instance.new("Frame")
	hintsFrame.Name = "MoveHints"
	hintsFrame.AnchorPoint = Vector2.new(1, 1)
	hintsFrame.Position = UDim2.new(1, -56, 1, -24)
	hintsFrame.Size = UDim2.fromOffset(278, 224)
	hintsFrame.BackgroundTransparency = 1
	hintsFrame.Active = false
	hintsFrame.Parent = hudRoot

	local hintsLayout = Instance.new("UIListLayout")
	hintsLayout.FillDirection = Enum.FillDirection.Vertical
	hintsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	hintsLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	hintsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	hintsLayout.Padding = UDim.new(0, 6)
	hintsLayout.Parent = hintsFrame

	-- Pre-allocate 6 crisp move-hint rows with Pilgrammed fading black pill backing (zero per-frame allocations)
	local HINT_FADE_SEQ = NumberSequence.new({
		NumberSequenceKeypoint.new(0.00, 1.00),
		NumberSequenceKeypoint.new(0.26, 0.88),
		NumberSequenceKeypoint.new(0.56, 0.44),
		NumberSequenceKeypoint.new(0.84, 0.24),
		NumberSequenceKeypoint.new(1.00, 0.20),
	})

	type HintRowWidgets = { row: Frame, moveLbl: TextLabel, keyLbl: TextLabel }
	local hintRows: { HintRowWidgets } = {}
	for i = 1, 6 do
		local row = Instance.new("Frame")
		row.Name = "HintRow_" .. tostring(i)
		row.LayoutOrder = i
		row.Size = UDim2.fromOffset(278, 31)
		row.BackgroundTransparency = 1
		row.Visible = false
		row.Active = false
		row.Parent = hintsFrame

		-- Authentic Pilgrammed dark ribbon: richest black behind right keybind, smoothly fading to transparent leftward
		local fadeRibbon = Instance.new("Frame")
		fadeRibbon.Name = "FadeRibbon"
		fadeRibbon.Size = UDim2.fromScale(1, 1)
		fadeRibbon.BackgroundColor3 = Color3.new(0, 0, 0)
		fadeRibbon.BackgroundTransparency = 0
		fadeRibbon.BorderSizePixel = 0
		fadeRibbon.Active = false
		fadeRibbon.ZIndex = 1
		fadeRibbon.Parent = row

		local ribbonCorner = Instance.new("UICorner")
		ribbonCorner.CornerRadius = UDim.new(0.5, 0)
		ribbonCorner.Parent = fadeRibbon

		local ribbonGrad = Instance.new("UIGradient")
		ribbonGrad.Rotation = 0
		ribbonGrad.Transparency = HINT_FADE_SEQ
		ribbonGrad.Parent = fadeRibbon

		local keyLbl = Instance.new("TextLabel")
		keyLbl.Name = "KeyTag"
		keyLbl.AnchorPoint = Vector2.new(1, 0.5)
		keyLbl.Position = UDim2.new(1, -8, 0.5, 0)
		keyLbl.Size = UDim2.fromOffset(40, 29)
		keyLbl.BackgroundTransparency = 1
		keyLbl.FontFace = FONT_SERIF_BOLD
		keyLbl.TextSize = 21
		keyLbl.TextXAlignment = Enum.TextXAlignment.Center
		keyLbl.TextColor3 = Color3.new(1, 1, 1)
		keyLbl.Text = ""
		keyLbl.Active = false
		keyLbl.ZIndex = 3
		keyLbl.Parent = row
		local ks = Instance.new("UIStroke")
		ks.Color = Color3.new(0, 0, 0)
		ks.Thickness = 1.6
		ks.Transparency = 0.25
		ks.Parent = keyLbl

		local moveLbl = Instance.new("TextLabel")
		moveLbl.Name = "MoveName"
		moveLbl.AnchorPoint = Vector2.new(1, 0.5)
		moveLbl.Position = UDim2.new(1, -50, 0.5, 0)
		moveLbl.Size = UDim2.fromOffset(212, 29)
		moveLbl.BackgroundTransparency = 1
		moveLbl.FontFace = FONT_SERIF_REG
		moveLbl.TextSize = 18
		moveLbl.TextXAlignment = Enum.TextXAlignment.Right
		moveLbl.TextColor3 = Color3.fromRGB(250, 248, 244)
		moveLbl.Text = ""
		moveLbl.Active = false
		moveLbl.ZIndex = 3
		moveLbl.Parent = row
		local ms = Instance.new("UIStroke")
		ms.Color = Color3.new(0, 0, 0)
		ms.Thickness = 1.4
		ms.Transparency = 0.30
		ms.Parent = moveLbl

		table.insert(hintRows, { row = row, moveLbl = moveLbl, keyLbl = keyLbl })
	end

	local function refreshMoveHints()
		local char = LocalPlayer.Character
		local eqId = if char then ((char:GetAttribute(CombatConfig.AttrEquippedWeapon) :: string?) or "") else ""
		local apples = (LocalPlayer:GetAttribute("Mat_Apple") :: number?) or 0
		local entries = buildWeaponHints(eqId, apples)
		for idx, w in hintRows do
			local e = entries[idx]
			if e then
				w.moveLbl.Text = e.label
				w.keyLbl.Text = e.key
				w.row.Visible = true
			else
				w.row.Visible = false
			end
		end
	end

	local charAttrConn: RBXScriptConnection? = nil
	local function bindCharHints(char: Model)
		if charAttrConn then
			charAttrConn:Disconnect()
			charAttrConn = nil
		end
		charAttrConn = char:GetAttributeChangedSignal(CombatConfig.AttrEquippedWeapon):Connect(refreshMoveHints)
		refreshMoveHints()
	end
	if LocalPlayer.Character then
		bindCharHints(LocalPlayer.Character)
	end
	LocalPlayer.CharacterAdded:Connect(bindCharHints)
	LocalPlayer:GetAttributeChangedSignal("Mat_Apple"):Connect(refreshMoveHints)
	LocalPlayer:GetAttributeChangedSignal("ActiveSaveSlot"):Connect(function()
		hudRoot.Visible = LocalPlayer:GetAttribute("ActiveSaveSlot") ~= nil
		refreshMoveHints()
	end)
	refreshMoveHints()

	-- ================================================================ 2. Modal Layer (DisplayOrder 36)
	local modalGui = Instance.new("ScreenGui")
	modalGui.Name = "PilgrammedRightModalGui"
	modalGui.ResetOnSpawn = false
	modalGui.DisplayOrder = 36
	modalGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	modalGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	modalGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	modalGui.Parent = playerGui

	-- Opaque dim click-shield backdrop
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "RightModalBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.46
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = modalGui

	-- Main RPG Modal Window (used by Map, Book, Backpack)
	local mainWin = makeBorderBox(backdrop, "PilgrammedWindow", PALETTE.InkBg, PALETTE.BorderWhite, 2.2)
	mainWin.AnchorPoint = Vector2.new(0.5, 0.5)
	mainWin.Position = UDim2.fromScale(0.5, 0.5)
	mainWin.Size = UDim2.fromOffset(660, 444)
	mainWin.ZIndex = 3
	mainWin.Visible = false

	local mainWinScale = Instance.new("UIScale")
	mainWinScale.Scale = 1
	mainWinScale.Parent = mainWin

	local mainTitle = Instance.new("TextLabel")
	mainTitle.Name = "Title"
	mainTitle.Position = UDim2.fromOffset(18, 12)
	mainTitle.Size = UDim2.new(1, -180, 0, 28)
	mainTitle.BackgroundTransparency = 1
	mainTitle.FontFace = FONT_SERIF_BOLD
	mainTitle.TextSize = 21
	mainTitle.TextXAlignment = Enum.TextXAlignment.Left
	mainTitle.TextColor3 = PALETTE.Gold
	mainTitle.Text = ""
	mainTitle.ZIndex = 5
	mainTitle.Parent = mainWin

	local mainSub = Instance.new("TextLabel")
	mainSub.Name = "Subtitle"
	mainSub.Position = UDim2.fromOffset(18, 40)
	mainSub.Size = UDim2.new(1, -180, 0, 18)
	mainSub.BackgroundTransparency = 1
	mainSub.FontFace = FONT_SERIF_ITALIC
	mainSub.TextSize = 13
	mainSub.TextXAlignment = Enum.TextXAlignment.Left
	mainSub.TextColor3 = PALETTE.TextMuted
	mainSub.Text = ""
	mainSub.ZIndex = 5
	mainSub.Parent = mainWin

	local mainHeaderRule = Instance.new("Frame")
	mainHeaderRule.Position = UDim2.fromOffset(16, 62)
	mainHeaderRule.Size = UDim2.new(1, -32, 0, 1)
	mainHeaderRule.BackgroundColor3 = PALETTE.BorderDim
	mainHeaderRule.BorderSizePixel = 0
	mainHeaderRule.ZIndex = 5
	mainHeaderRule.Parent = mainWin

	local mainCloseBtn = makeCloseCircle(mainWin, 7)

	-- Backpack Sort Toggle (visible only in Backpack modal)
	local sortBtn = Instance.new("TextButton")
	sortBtn.Name = "SortToggleBtn"
	sortBtn.AnchorPoint = Vector2.new(1, 0)
	sortBtn.Position = UDim2.new(1, -50, 0, 12)
	sortBtn.Size = UDim2.fromOffset(118, 28)
	sortBtn.BackgroundColor3 = PALETTE.InkCardAlt
	sortBtn.BorderSizePixel = 0
	sortBtn.AutoButtonColor = false
	sortBtn.FontFace = FONT_SANS_BOLD
	sortBtn.TextSize = 12
	sortBtn.TextColor3 = PALETTE.TextMain
	sortBtn.Text = "Sort: By Tier"
	sortBtn.Visible = false
	sortBtn.ZIndex = 6
	sortBtn.Parent = mainWin
	local sbRim = Instance.new("UIStroke")
	sbRim.Color = PALETTE.BorderDim
	sbRim.Thickness = 1.2
	sbRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	sbRim.Parent = sortBtn

	local mainScroll = Instance.new("ScrollingFrame")
	mainScroll.Name = "BodyScroll"
	mainScroll.Position = UDim2.fromOffset(16, 72)
	mainScroll.Size = UDim2.new(1, -32, 1, -86)
	mainScroll.BackgroundTransparency = 1
	mainScroll.BorderSizePixel = 0
	mainScroll.ScrollBarThickness = 6
	mainScroll.ScrollBarImageColor3 = PALETTE.BorderDim
	mainScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	mainScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	mainScroll.ZIndex = 4
	mainScroll.Parent = mainWin

	local mainListLayout = Instance.new("UIListLayout")
	mainListLayout.FillDirection = Enum.FillDirection.Vertical
	mainListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	mainListLayout.Padding = UDim.new(0, 8)
	mainListLayout.Parent = mainScroll

	-- Classic Pilgrammed Pure-Black #000000 Help Modal (with left sidebar tabs!)
	local helpWin = makeBorderBox(backdrop, "PilgrammedHelpWindow", PALETTE.PureBlack, PALETTE.BorderWhite, 2.2)
	helpWin.AnchorPoint = Vector2.new(0.5, 0.5)
	helpWin.Position = UDim2.fromScale(0.5, 0.5)
	helpWin.Size = UDim2.fromOffset(640, 410)
	helpWin.ZIndex = 3
	helpWin.Visible = false

	local helpWinScale = Instance.new("UIScale")
	helpWinScale.Scale = 1
	helpWinScale.Parent = helpWin

	local helpHeader = Instance.new("TextLabel")
	helpHeader.Position = UDim2.fromOffset(18, 12)
	helpHeader.Size = UDim2.new(1, -70, 0, 28)
	helpHeader.BackgroundTransparency = 1
	helpHeader.FontFace = FONT_SERIF_BOLD
	helpHeader.TextSize = 20
	helpHeader.TextXAlignment = Enum.TextXAlignment.Left
	helpHeader.TextColor3 = Color3.new(1, 1, 1)
	helpHeader.Text = "HELP & CODEX"
	helpHeader.ZIndex = 5
	helpHeader.Parent = helpWin

	local helpTopRule = Instance.new("Frame")
	helpTopRule.Position = UDim2.fromOffset(0, 48)
	helpTopRule.Size = UDim2.new(1, 0, 0, 1)
	helpTopRule.BackgroundColor3 = PALETTE.BorderWhite
	helpTopRule.BorderSizePixel = 0
	helpTopRule.ZIndex = 5
	helpTopRule.Parent = helpWin

	local helpVertRule = Instance.new("Frame")
	helpVertRule.Position = UDim2.fromOffset(162, 48)
	helpVertRule.Size = UDim2.new(0, 1, 1, -48)
	helpVertRule.BackgroundColor3 = PALETTE.BorderWhite
	helpVertRule.BorderSizePixel = 0
	helpVertRule.ZIndex = 5
	helpVertRule.Parent = helpWin

	local helpCloseBtn = makeCloseCircle(helpWin, 7)

	local helpSidebar = Instance.new("Frame")
	helpSidebar.Name = "HelpSidebar"
	helpSidebar.Position = UDim2.fromOffset(8, 58)
	helpSidebar.Size = UDim2.new(0, 146, 1, -68)
	helpSidebar.BackgroundTransparency = 1
	helpSidebar.ZIndex = 5
	helpSidebar.Parent = helpWin

	local helpSideLayout = Instance.new("UIListLayout")
	helpSideLayout.Padding = UDim.new(0, 6)
	helpSideLayout.SortOrder = Enum.SortOrder.LayoutOrder
	helpSideLayout.Parent = helpSidebar

	local helpBody = Instance.new("ScrollingFrame")
	helpBody.Name = "HelpBody"
	helpBody.Position = UDim2.fromOffset(176, 58)
	helpBody.Size = UDim2.new(1, -190, 1, -70)
	helpBody.BackgroundTransparency = 1
	helpBody.BorderSizePixel = 0
	helpBody.ScrollBarThickness = 5
	helpBody.ScrollBarImageColor3 = PALETTE.BorderWhite
	helpBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	helpBody.CanvasSize = UDim2.new(0, 0, 0, 0)
	helpBody.ZIndex = 5
	helpBody.Parent = helpWin

	local helpBodyLayout = Instance.new("UIListLayout")
	helpBodyLayout.Padding = UDim.new(0, 10)
	helpBodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	helpBodyLayout.Parent = helpBody

	-- ================================================================ 3. State & Renderers
	local activeModal: ActiveModal = "None"
	local activeHelpTab: HelpTabId = "Combat"
	local sortByTier = true
	local slotState: { [string]: any } = {}
	local livePlayerPin: Frame? = nil

	local function getSlotNumber(key: string, attrName: string, fallback: number): number
		local v = slotState[key]
		if typeof(v) == "number" then
			return v
		end
		local av = LocalPlayer:GetAttribute(attrName)
		if typeof(av) == "number" then
			return av
		end
		return fallback
	end

	local function renderHelpContent()
		clearListItems(helpBody)
		local target: HelpSection = HELP_SECTIONS[1]
		for _, sec in HELP_SECTIONS do
			if sec.id == activeHelpTab then
				target = sec
				break
			end
		end

		local secTitle = Instance.new("TextLabel")
		secTitle.LayoutOrder = 1
		secTitle.Size = UDim2.new(1, -6, 0, 24)
		secTitle.BackgroundTransparency = 1
		secTitle.FontFace = FONT_SERIF_BOLD
		secTitle.TextSize = 17
		secTitle.TextXAlignment = Enum.TextXAlignment.Left
		secTitle.TextColor3 = PALETTE.Gold
		secTitle.Text = target.title
		secTitle.ZIndex = 6
		secTitle.Parent = helpBody

		for idx, item in target.lines do
			local line = Instance.new("TextLabel")
			line.LayoutOrder = idx + 1
			line.Size = UDim2.new(1, -8, 0, 0)
			line.AutomaticSize = Enum.AutomaticSize.Y
			line.BackgroundTransparency = 1
			line.FontFace = FONT_SANS_REG
			line.TextSize = 14
			line.TextWrapped = true
			line.TextXAlignment = Enum.TextXAlignment.Left
			line.TextColor3 = item.color or PALETTE.TextMain
			line.Text = "•  " .. item.text
			line.ZIndex = 6
			line.Parent = helpBody
		end
	end

	local helpTabButtons: { [HelpTabId]: TextButton } = {}
	local function refreshHelpTabStyles()
		for id, btn in helpTabButtons do
			local sel = (id == activeHelpTab)
			btn.BackgroundColor3 = if sel then Color3.fromRGB(36, 36, 44) else PALETTE.PureBlack
			btn.TextColor3 = if sel then PALETTE.Gold else Color3.new(1, 1, 1)
		end
	end

	for idx, sec in HELP_SECTIONS do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. sec.id
		tb.LayoutOrder = idx
		tb.Size = UDim2.new(1, 0, 0, 34)
		tb.BackgroundColor3 = PALETTE.PureBlack
		tb.BorderSizePixel = 0
		tb.AutoButtonColor = false
		tb.FontFace = FONT_SERIF_BOLD
		tb.TextSize = 14
		tb.TextColor3 = Color3.new(1, 1, 1)
		tb.Text = sec.id
		tb.ZIndex = 6
		tb.Parent = helpSidebar
		local st = Instance.new("UIStroke")
		st.Color = PALETTE.BorderDim
		st.Thickness = 1.0
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = tb

		local tabId = sec.id
		tb.Activated:Connect(function()
			activeHelpTab = tabId
			refreshHelpTabStyles()
			renderHelpContent()
		end)
		helpTabButtons[tabId] = tb
	end

	local function addSectionHeader(order: number, text: string, color: Color3?)
		local lbl = Instance.new("TextLabel")
		lbl.LayoutOrder = order
		lbl.Size = UDim2.new(1, -6, 0, 22)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_SERIF_BOLD
		lbl.TextSize = 14
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = color or PALETTE.Gold
		lbl.Text = text
		lbl.ZIndex = 5
		lbl.Parent = mainScroll
	end

	local function renderMapModal()
		clearListItems(mainScroll)
		livePlayerPin = nil
		sortBtn.Visible = false

		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		local pos = if hrp and hrp:IsA("BasePart") then hrp.Position else Vector3.new(-30, 10, 0)
		local curZone = WorldZones.ResolveZone(pos, nil)

		mainTitle.Text = "WORLD ATLAS"
		mainSub.Text = string.format(
			"Current Region: %s  (%s)  —  %s",
			curZone.displayName,
			if curZone.safeZone then "Safe Zone" else "Wilderness",
			curZone.subtitle
		)

		-- Schematic 2D Region Map
		local mapFrame = makeBorderBox(mainScroll, "AtlasCanvas", Color3.fromRGB(16, 26, 36), PALETTE.BorderDim, 1.5)
		mapFrame.LayoutOrder = 1
		mapFrame.Size = UDim2.new(1, -6, 0, 184)
		mapFrame.ClipsDescendants = true
		mapFrame.ZIndex = 5

		local function addRegionPatch(name: string, x0: number, x1: number, z0: number, z1: number, col: Color3, label: string, labelBelow: boolean?)
			local u0, v0 = worldToMapUV(x0, z0)
			local u1, v1 = worldToMapUV(x1, z1)
			local patch = Instance.new("Frame")
			patch.Name = name
			patch.Position = UDim2.fromScale(u0, v0)
			patch.Size = UDim2.fromScale(math.max(0.05, u1 - u0), math.max(0.08, v1 - v0))
			patch.BackgroundColor3 = col
			patch.BackgroundTransparency = 0.22
			patch.BorderSizePixel = 0
			patch.ZIndex = 6
			patch.Parent = mapFrame
			local st = Instance.new("UIStroke")
			st.Color = Color3.new(0, 0, 0)
			st.Thickness = 1.2
			st.Parent = patch

			local tag = Instance.new("TextLabel")
			if labelBelow then
				tag.AnchorPoint = Vector2.new(0.5, 0)
				tag.Position = UDim2.new(0.5, 0, 1, 3)
				tag.Size = UDim2.new(1.3, 0, 0, 26)
			else
				tag.Size = UDim2.fromScale(1, 1)
			end
			tag.BackgroundTransparency = 1
			tag.FontFace = FONT_SERIF_BOLD
			tag.TextSize = 11
			tag.TextWrapped = true
			tag.TextColor3 = Color3.new(1, 1, 1)
			tag.Text = label
			tag.ZIndex = 7
			tag.Parent = patch
			local ts = Instance.new("UIStroke")
			ts.Color = Color3.new(0, 0, 0)
			ts.Thickness = 1.5
			ts.Parent = tag
		end

		addRegionPatch("Grotto", -395, -200, -100, 100, Color3.fromRGB(116, 86, 56), "Grotto &\nMountains", false)
		addRegionPatch("WestPrairie", -198, -94, -180, 180, Color3.fromRGB(78, 124, 68), "Western\nPrairie", false)
		addRegionPatch("Havenbrook", -92, 34, -72, 72, Color3.fromRGB(142, 134, 108), "Havenbrook", true)
		addRegionPatch("Prairie", 52, 316, -290, 290, Color3.fromRGB(68, 140, 68), "The Prairie", false)
		addRegionPatch("TheForest", 336, 1110, -430, 440, Color3.fromRGB(36, 98, 46), "THE FOREST\n(Central Hub)", false)
		addRegionPatch("BjornCave", 425, 515, -470, -385, Color3.fromRGB(34, 92, 128), "Bjorn", false)
		addRegionPatch("BigBay", 560, 964, -700, -445, Color3.fromRGB(52, 154, 198), "Big Bay (North)", false)
		addRegionPatch("DojoApproach", 480, 564, -676, -624, Color3.fromRGB(58, 92, 102), "Dojo", false)
		addRegionPatch("Desert", 1114, 1360, -215, 215, Color3.fromRGB(204, 162, 92), "Desert\n(East)", false)

		-- Landmark Dots
		local function addLandmarkPin(pPos: Vector3, col: Color3, tagText: string)
			local u, v = worldToMapUV(pPos.X, pPos.Z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale(u, v)
			dot.Size = UDim2.fromOffset(8, 8)
			dot.BackgroundColor3 = col
			dot.BorderSizePixel = 0
			dot.ZIndex = 8
			dot.Parent = mapFrame
			local dc = Instance.new("UICorner")
			dc.CornerRadius = UDim.new(1, 0)
			dc.Parent = dot
			local ds = Instance.new("UIStroke")
			ds.Color = Color3.new(0, 0, 0)
			ds.Thickness = 1.2
			ds.Parent = dot

			local lbl = Instance.new("TextLabel")
			lbl.AnchorPoint = Vector2.new(0.5, 1)
			lbl.Position = UDim2.new(0.5, 0, 0, -2)
			lbl.Size = UDim2.fromOffset(96, 13)
			lbl.BackgroundTransparency = 1
			lbl.FontFace = FONT_SANS_BOLD
			lbl.TextSize = 10
			lbl.TextColor3 = col
			lbl.Text = tagText
			lbl.ZIndex = 8
			lbl.Parent = dot
			local ls = Instance.new("UIStroke")
			ls.Color = Color3.new(0, 0, 0)
			ls.Thickness = 1.3
			ls.Parent = lbl
		end

		addLandmarkPin(WorldZones.Stations.Shop.position, Color3.fromRGB(255, 176, 86), "Blacksmith")
		addLandmarkPin(WorldZones.Stations.Bank.position, Color3.fromRGB(132, 240, 176), "Bank")
		addLandmarkPin(WorldZones.QuestNpc.position, Color3.fromRGB(255, 232, 132), "2F Inn")
		for _, m in WorldZones.Mirrors do
			addLandmarkPin(m.interactPos, Color3.fromRGB(118, 224, 255), "Mirror")
		end

		-- Live Player Gold Pin
		local pu, pv = worldToMapUV(pos.X, pos.Z)
		local pPin = Instance.new("Frame")
		pPin.Name = "PlayerPin"
		pPin.AnchorPoint = Vector2.new(0.5, 0.5)
		pPin.Position = UDim2.fromScale(pu, pv)
		pPin.Size = UDim2.fromOffset(12, 12)
		pPin.BackgroundColor3 = PALETTE.Gold
		pPin.BorderSizePixel = 0
		pPin.ZIndex = 10
		pPin.Parent = mapFrame
		local pc = Instance.new("UICorner")
		pc.CornerRadius = UDim.new(1, 0)
		pc.Parent = pPin
		local ps = Instance.new("UIStroke")
		ps.Color = Color3.new(0, 0, 0)
		ps.Thickness = 2
		ps.Parent = pPin
		livePlayerPin = pPin

		addSectionHeader(2, "TELEPORT MIRRORS & SPAWN POINT", Color3.fromRGB(142, 224, 255))

		local unlockedMap = (slotState.unlockedMirrors :: { [string]: boolean }?) or {}
		local order = 3
		for id, m in WorldZones.Mirrors do
			local unlocked = m.unlockedByDefault or unlockedMap[id] == true
			local card = makeBorderBox(mainScroll, "Mirror_" .. id, PALETTE.InkCard, PALETTE.BorderDim, 1.1)
			card.LayoutOrder = order
			order += 1
			card.Size = UDim2.new(1, -6, 0, 38)
			card.ZIndex = 5

			local lbl = Instance.new("TextLabel")
			lbl.Position = UDim2.fromOffset(12, 0)
			lbl.Size = UDim2.new(1, -140, 1, 0)
			lbl.BackgroundTransparency = 1
			lbl.FontFace = FONT_SERIF_BOLD
			lbl.TextSize = 14
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextColor3 = if unlocked then Color3.fromRGB(162, 232, 255) else PALETTE.TextMuted
			lbl.Text = m.displayName .. "  [" .. m.zoneName .. "]"
			lbl.ZIndex = 6
			lbl.Parent = card

			local badge = Instance.new("TextLabel")
			badge.AnchorPoint = Vector2.new(1, 0.5)
			badge.Position = UDim2.new(1, -12, 0.5, 0)
			badge.Size = UDim2.fromOffset(118, 22)
			badge.BackgroundTransparency = 1
			badge.FontFace = FONT_SANS_BOLD
			badge.TextSize = 12
			badge.TextXAlignment = Enum.TextXAlignment.Right
			badge.TextColor3 = if unlocked then PALETTE.Agility else PALETTE.TextMuted
			badge.Text = if unlocked then "DISCOVERED" else "UNDISCOVERED"
			badge.ZIndex = 6
			badge.Parent = card
		end

		local spawnBedId = slotState.spawnBedId :: string?
		local bedDef = if spawnBedId then WorldZones.Beds[spawnBedId] else nil
		local spawnCard = makeBorderBox(mainScroll, "SpawnRow", PALETTE.InkCard, PALETTE.BorderDim, 1.1)
		spawnCard.LayoutOrder = order
		order += 1
		spawnCard.Size = UDim2.new(1, -6, 0, 38)
		spawnCard.ZIndex = 5
		local spawnLbl = Instance.new("TextLabel")
		spawnLbl.Position = UDim2.fromOffset(12, 0)
		spawnLbl.Size = UDim2.new(1, -24, 1, 0)
		spawnLbl.BackgroundTransparency = 1
		spawnLbl.FontFace = FONT_SANS_BOLD
		spawnLbl.TextSize = 13
		spawnLbl.TextXAlignment = Enum.TextXAlignment.Left
		spawnLbl.TextColor3 = PALETTE.TextMain
		spawnLbl.Text = "Respawn Point:  " .. (if bedDef then bedDef.displayName else "Havenbrook Village Square (Set spawn at 2F Inn Bed)")
		spawnLbl.ZIndex = 6
		spawnLbl.Parent = spawnCard

		-- Quick Manual Save button right inside Atlas
		local saveBtn = Instance.new("TextButton")
		saveBtn.LayoutOrder = order
		saveBtn.Size = UDim2.new(1, -6, 0, 36)
		saveBtn.BackgroundColor3 = Color3.fromRGB(38, 76, 134)
		saveBtn.BorderSizePixel = 0
		saveBtn.AutoButtonColor = false
		saveBtn.FontFace = FONT_SERIF_BOLD
		saveBtn.TextSize = 14
		saveBtn.TextColor3 = Color3.new(1, 1, 1)
		saveBtn.Text = "Save Progress Now"
		saveBtn.ZIndex = 6
		saveBtn.Parent = mainScroll
		local svRim = Instance.new("UIStroke")
		svRim.Color = Color3.fromRGB(168, 212, 255)
		svRim.Thickness = 1.4
		svRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		svRim.Parent = saveBtn
		saveBtn.Activated:Connect(function()
			saveSlotAction:FireServer("SaveNow")
			if onToast then
				onToast("Saving progress...", Color3.fromRGB(166, 224, 255))
			end
		end)
	end

	local function renderBookModal()
		clearListItems(mainScroll)
		livePlayerPin = nil
		sortBtn.Visible = false

		local lv = getSlotNumber("level", "Level", 1)
		local exp = getSlotNumber("exp", "Exp", 0)
		local nextExp = StatFormula.ExpRequiredForLevel(lv)
		local gold = getSlotNumber("gold", "Gold", 0)
		local bankGold = getSlotNumber("bankGold", "BankGold", 0)
		local kills = if typeof(slotState.kills) == "number" then slotState.kills else 0

		local equipped = (slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?)
			or { helmet = nil, armor = nil, accessories = {} }
		local skills = (slotState.skills :: { [string]: number }?) or {}
		local usedSp = SkillCatalog.ComputeUsedPoints(skills)
		local freeSp = math.max(0, StatFormula.MaxSkillPoints(lv) - usedSp)
		local eqDelta = EquipmentCatalog.AccumulateStats(equipped)
		local skDelta = SkillCatalog.AccumulateStats(skills)
		local final = StatFormula.Compute(lv, eqDelta, skDelta)

		mainTitle.Text = "ADVENTURER'S BOOK"
		mainSub.Text = string.format(
			"Level %d  •  %d / %d EXP  •  %d Free SP  •  %d Enemies Defeated",
			lv,
			math.floor(exp),
			nextExp,
			freeSp,
			kills
		)

		-- Progression Summary Card
		local summaryCard = makeBorderBox(mainScroll, "BookSummary", PALETTE.InkCard, PALETTE.BorderDim, 1.2)
		summaryCard.LayoutOrder = 1
		summaryCard.Size = UDim2.new(1, -6, 0, 60)
		summaryCard.ZIndex = 5

		local goldLine = Instance.new("TextLabel")
		goldLine.Position = UDim2.fromOffset(12, 6)
		goldLine.Size = UDim2.new(1, -24, 0, 20)
		goldLine.BackgroundTransparency = 1
		goldLine.FontFace = FONT_SERIF_BOLD
		goldLine.TextSize = 14
		goldLine.TextXAlignment = Enum.TextXAlignment.Left
		goldLine.TextColor3 = PALETTE.Gold
		goldLine.Text = string.format("Pocket Gold: %dG    |    Bank Vault: %dG", math.floor(gold), math.floor(bankGold))
		goldLine.ZIndex = 6
		goldLine.Parent = summaryCard

		local expTrack = Instance.new("Frame")
		expTrack.Position = UDim2.fromOffset(12, 34)
		expTrack.Size = UDim2.new(1, -24, 0, 14)
		expTrack.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
		expTrack.BorderSizePixel = 0
		expTrack.ZIndex = 6
		expTrack.Parent = summaryCard
		local etRim = Instance.new("UIStroke")
		etRim.Color = PALETTE.BorderDim
		etRim.Thickness = 1
		etRim.Parent = expTrack

		local expFill = Instance.new("Frame")
		expFill.Size = UDim2.fromScale(math.clamp(exp / math.max(1, nextExp), 0, 1), 1)
		expFill.BackgroundColor3 = PALETTE.Agility
		expFill.BorderSizePixel = 0
		expFill.ZIndex = 7
		expFill.Parent = expTrack

		local expTxt = Instance.new("TextLabel")
		expTxt.Size = UDim2.fromScale(1, 1)
		expTxt.BackgroundTransparency = 1
		expTxt.FontFace = FONT_SANS_BOLD
		expTxt.TextSize = 11
		expTxt.TextColor3 = Color3.new(1, 1, 1)
		expTxt.Text = string.format("EXP %d / %d", math.floor(exp), nextExp)
		expTxt.ZIndex = 8
		expTxt.Parent = expTrack

		addSectionHeader(2, "CHARACTER ATTRIBUTES", PALETTE.BorderWhite)

		local statGrid = Instance.new("Frame")
		statGrid.LayoutOrder = 3
		statGrid.Size = UDim2.new(1, -6, 0, 168)
		statGrid.BackgroundTransparency = 1
		statGrid.ZIndex = 5
		statGrid.Parent = mainScroll

		local uig = Instance.new("UIGridLayout")
		uig.CellSize = UDim2.new(0.5, -5, 0, 30)
		uig.CellPadding = UDim2.fromOffset(8, 5)
		uig.SortOrder = Enum.SortOrder.LayoutOrder
		uig.Parent = statGrid

		local statEntries: { { label: string, val: string, col: Color3 } } = {
			{ label = "Max Health", val = tostring(final.maxHealth), col = PALETTE.HpRed },
			{ label = "Max Mana", val = tostring(final.maxMana), col = PALETTE.Intellect },
			{ label = "Strength", val = string.format("%d  (+%d%% Melee)", final.strength, math.floor((final.meleeDamageMult - 1) * 100 + 0.5)), col = PALETTE.Strength },
			{ label = "Intellect", val = string.format("%d  (+%d%% Magic)", final.intellect, math.floor((final.magicDamageMult - 1) * 100 + 0.5)), col = PALETTE.Intellect },
			{ label = "Dexterity", val = string.format("%d  (+%d%% Speed)", final.dexterity, math.floor(final.swingSpeedBonus * 100 + 0.5)), col = PALETTE.Dexterity },
			{ label = "Defense", val = string.format("%d  (-%d%% DR)", final.defense, math.floor(final.damageReduction * 100 + 0.5)), col = PALETTE.Defense },
			{ label = "Agility", val = string.format("%d  (+%.1f Spd)", final.agility, final.bonusWalkSpeed), col = PALETTE.Agility },
			{ label = "Crit Chance", val = string.format("%d%%  (%.2fx)", math.floor(final.critChance * 100 + 0.5), final.critDamage), col = PALETTE.Gold },
			{ label = "Parry Window", val = string.format("+%.2fs Bonus", final.parryWindowBonus), col = Color3.fromRGB(168, 228, 255) },
			{ label = "Heal On Kill", val = string.format("+%d HP", final.healOnKill), col = Color3.fromRGB(142, 240, 174) },
		}

		for idx, stItem in statEntries do
			local cell = makeBorderBox(statGrid, "Stat_" .. tostring(idx), PALETTE.InkCard, Color3.fromRGB(58, 60, 72), 1.0)
			cell.LayoutOrder = idx
			cell.ZIndex = 5

			local nLbl = Instance.new("TextLabel")
			nLbl.Position = UDim2.fromOffset(10, 0)
			nLbl.Size = UDim2.new(0.45, 0, 1, 0)
			nLbl.BackgroundTransparency = 1
			nLbl.FontFace = FONT_SANS_BOLD
			nLbl.TextSize = 13
			nLbl.TextXAlignment = Enum.TextXAlignment.Left
			nLbl.TextColor3 = stItem.col
			nLbl.Text = stItem.label
			nLbl.ZIndex = 6
			nLbl.Parent = cell

			local vLbl = Instance.new("TextLabel")
			vLbl.AnchorPoint = Vector2.new(1, 0)
			vLbl.Position = UDim2.new(1, -10, 0, 0)
			vLbl.Size = UDim2.new(0.55, -10, 1, 0)
			vLbl.BackgroundTransparency = 1
			vLbl.FontFace = FONT_SANS_BOLD
			vLbl.TextSize = 12
			vLbl.TextXAlignment = Enum.TextXAlignment.Right
			vLbl.TextColor3 = PALETTE.TextMain
			vLbl.Text = stItem.val
			vLbl.ZIndex = 6
			vLbl.Parent = cell
		end

		addSectionHeader(4, "EQUIPPED LOADOUT (CHANGE AT 1F INN CABINET)", PALETTE.Gold)

		local helmetDef = EquipmentCatalog.Get(equipped.helmet)
		local armorDef = EquipmentCatalog.Get(equipped.armor)
		local accNames: { string } = {}
		if equipped.accessories then
			for _, accId in equipped.accessories do
				local ad = EquipmentCatalog.Get(accId)
				if ad then
					table.insert(accNames, ad.name)
				end
			end
		end

		local loadCard = makeBorderBox(mainScroll, "LoadoutCard", PALETTE.InkCard, PALETTE.BorderDim, 1.1)
		loadCard.LayoutOrder = 5
		loadCard.Size = UDim2.new(1, -6, 0, 68)
		loadCard.ZIndex = 5
		local loadTxt = Instance.new("TextLabel")
		loadTxt.Position = UDim2.fromOffset(12, 6)
		loadTxt.Size = UDim2.new(1, -24, 1, -12)
		loadTxt.BackgroundTransparency = 1
		loadTxt.FontFace = FONT_SANS_REG
		loadTxt.TextSize = 13
		loadTxt.TextWrapped = true
		loadTxt.TextXAlignment = Enum.TextXAlignment.Left
		loadTxt.TextYAlignment = Enum.TextYAlignment.Top
		loadTxt.TextColor3 = PALETTE.TextMain
		loadTxt.Text = string.format(
			"Helmet: %s\nArmor: %s\nAccessories (%d/%d): %s",
			if helmetDef then helmetDef.name else "None",
			if armorDef then armorDef.name else "None",
			#accNames,
			EquipmentCatalog.AccessorySlots,
			if #accNames > 0 then table.concat(accNames, ", ") else "None"
		)
		loadTxt.ZIndex = 6
		loadTxt.Parent = loadCard
	end

	local function renderBackpackModal()
		clearListItems(mainScroll)
		livePlayerPin = nil
		sortBtn.Visible = true
		sortBtn.Text = if sortByTier then "Sort: By Tier" else "Sort: By Name"

		local potions = getSlotNumber("potions", "Potions", 0)
		local wood = (LocalPlayer:GetAttribute("Mat_Wood") :: number?) or 0
		local apples = (LocalPlayer:GetAttribute("Mat_Apple") :: number?) or 0
		local materials = slotState.materials :: { wood: number?, apple: number? }?
		if materials then
			if typeof(materials.wood) == "number" then
				wood = materials.wood
			end
			if typeof(materials.apple) == "number" then
				apples = materials.apple
			end
		end

		mainTitle.Text = "BACKPACK"
		mainSub.Text = "Weapons, Equipment, Potions & Gathered Materials"

		local order = 1
		addSectionHeader(order, "SUPPLIES & GATHERED MATERIALS", PALETTE.Agility)
		order += 1

		-- Potions + Wood + Apples row with direct Eat Apple button
		local matCard = makeBorderBox(mainScroll, "SuppliesCard", PALETTE.InkCard, PALETTE.BorderDim, 1.1)
		matCard.LayoutOrder = order
		order += 1
		matCard.Size = UDim2.new(1, -6, 0, 56)
		matCard.ZIndex = 5

		local matInfo = Instance.new("TextLabel")
		matInfo.Position = UDim2.fromOffset(12, 6)
		matInfo.Size = UDim2.new(1, -158, 1, -12)
		matInfo.BackgroundTransparency = 1
		matInfo.FontFace = FONT_SANS_BOLD
		matInfo.TextSize = 13
		matInfo.TextWrapped = true
		matInfo.TextXAlignment = Enum.TextXAlignment.Left
		matInfo.TextColor3 = PALETTE.TextMain
		matInfo.Text = string.format(
			"Health Potions: x%d    |    Wood: x%d    |    Crisp Apples: x%d\nSell Wood & Apples to the Blacksmith in Havenbrook Village.",
			potions,
			wood,
			apples
		)
		matInfo.ZIndex = 6
		matInfo.Parent = matCard

		local eatBtn = Instance.new("TextButton")
		eatBtn.AnchorPoint = Vector2.new(1, 0.5)
		eatBtn.Position = UDim2.new(1, -10, 0.5, 0)
		eatBtn.Size = UDim2.fromOffset(132, 34)
		eatBtn.BackgroundColor3 = if apples > 0 then Color3.fromRGB(168, 44, 48) else Color3.fromRGB(44, 42, 48)
		eatBtn.BorderSizePixel = 0
		eatBtn.AutoButtonColor = false
		eatBtn.FontFace = FONT_SERIF_BOLD
		eatBtn.TextSize = 13
		eatBtn.TextColor3 = if apples > 0 then Color3.new(1, 1, 1) else PALETTE.TextMuted
		eatBtn.Text = if apples > 0 then "Eat Apple (+20)" else "No Apples"
		eatBtn.ZIndex = 6
		eatBtn.Parent = matCard
		local eatRim = Instance.new("UIStroke")
		eatRim.Color = if apples > 0 then Color3.fromRGB(255, 168, 168) else PALETTE.BorderDim
		eatRim.Thickness = 1.2
		eatRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		eatRim.Parent = eatBtn
		eatBtn.Activated:Connect(function()
			if apples > 0 then
				shopAction:FireServer("EatApple", "apple")
			elseif onToast then
				onToast("Chop Prairie trees to gather Crisp Apples!", Color3.fromRGB(255, 188, 132))
			end
		end)

		addSectionHeader(order, "OWNED WEAPONS", PALETTE.Gold)
		order += 1

		local char = LocalPlayer.Character
		local eqWeapon = if char then ((char:GetAttribute(CombatConfig.AttrEquippedWeapon) :: string?) or "") else ""
		local ownedWepList: { string } = {}
		if typeof(slotState.ownedWeapons) == "table" and #(slotState.ownedWeapons :: { string }) > 0 then
			for _, wid in slotState.ownedWeapons :: { string } do
				if typeof(wid) == "string" and WeaponCatalog.Get(wid) then
					table.insert(ownedWepList, wid)
				end
			end
		else
			ownedWepList = { "OldSword", "HealthPotion", "MagicBranch" }
		end

		for _, wid in ownedWepList do
			local spec = WeaponCatalog.Get(wid)
			if not spec then
				continue
			end
			local isEq = (wid == eqWeapon)
			local row = makeBorderBox(
				mainScroll,
				"Wep_" .. wid,
				if isEq then PALETTE.InkCardAlt else PALETTE.InkCard,
				if isEq then PALETTE.Gold else PALETTE.BorderDim,
				if isEq then 1.5 else 1.0
			)
			row.LayoutOrder = order
			order += 1
			row.Size = UDim2.new(1, -6, 0, 48)
			row.ZIndex = 5

			local title = Instance.new("TextLabel")
			title.Position = UDim2.fromOffset(12, 4)
			title.Size = UDim2.new(1, -130, 0, 20)
			title.BackgroundTransparency = 1
			title.FontFace = FONT_SERIF_BOLD
			title.TextSize = 14
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.TextColor3 = spec.rarityColor
			title.Text = spec.displayName .. (if isEq then "  [EQUIPPED]" else "")
			title.ZIndex = 6
			title.Parent = row

			local desc = Instance.new("TextLabel")
			desc.Position = UDim2.fromOffset(12, 24)
			desc.Size = UDim2.new(1, -130, 0, 18)
			desc.BackgroundTransparency = 1
			desc.FontFace = FONT_SANS_REG
			desc.TextSize = 12
			desc.TextXAlignment = Enum.TextXAlignment.Left
			desc.TextColor3 = PALETTE.TextMuted
			desc.Text = spec.description
			desc.ZIndex = 6
			desc.Parent = row

			local tag = Instance.new("TextLabel")
			tag.AnchorPoint = Vector2.new(1, 0.5)
			tag.Position = UDim2.new(1, -12, 0.5, 0)
			tag.Size = UDim2.fromOffset(108, 22)
			tag.BackgroundTransparency = 1
			tag.FontFace = FONT_SANS_BOLD
			tag.TextSize = 11
			tag.TextXAlignment = Enum.TextXAlignment.Right
			tag.TextColor3 = spec.rarityColor
			tag.Text = spec.rarity .. "  •  " .. spec.kind
			tag.ZIndex = 6
			tag.Parent = row
		end

		addSectionHeader(order, "OWNED EQUIPMENT (EQUIP AT 1F INN CABINET)", Color3.fromRGB(168, 214, 255))
		order += 1

		local ownedGear = (slotState.ownedGear :: { [string]: boolean }?) or {}
		local equipped = (slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?)
			or { helmet = nil, armor = nil, accessories = {} }
		local eqGearSet: { [string]: boolean } = {}
		if equipped.helmet then
			eqGearSet[equipped.helmet] = true
		end
		if equipped.armor then
			eqGearSet[equipped.armor] = true
		end
		if equipped.accessories then
			for _, id in equipped.accessories do
				eqGearSet[id] = true
			end
		end

		local gearList: { EquipmentCatalog.EquipItemDef } = {}
		for _, gid in EquipmentCatalog.OrderedIds do
			if ownedGear[gid] then
				local gd = EquipmentCatalog.Get(gid)
				if gd then
					table.insert(gearList, gd)
				end
			end
		end

		if sortByTier then
			table.sort(gearList, function(a, b)
				if a.rarityTier ~= b.rarityTier then
					return a.rarityTier > b.rarityTier
				end
				return a.name < b.name
			end)
		else
			table.sort(gearList, function(a, b)
				return a.name < b.name
			end)
		end

		if #gearList == 0 then
			local emptyLbl = Instance.new("TextLabel")
			emptyLbl.LayoutOrder = order
			emptyLbl.Size = UDim2.new(1, -6, 0, 32)
			emptyLbl.BackgroundTransparency = 1
			emptyLbl.FontFace = FONT_SERIF_ITALIC
			emptyLbl.TextSize = 13
			emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
			emptyLbl.TextColor3 = PALETTE.TextMuted
			emptyLbl.Text = "No armor or accessories yet — buy gear from the Blacksmith or defeat Prairie Thieves!"
			emptyLbl.ZIndex = 5
			emptyLbl.Parent = mainScroll
		else
			for _, gd in gearList do
				local isEq = eqGearSet[gd.id] == true
				local row = makeBorderBox(
					mainScroll,
					"Gear_" .. gd.id,
					if isEq then PALETTE.InkCardAlt else PALETTE.InkCard,
					if isEq then PALETTE.Gold else PALETTE.BorderDim,
					if isEq then 1.5 else 1.0
				)
				row.LayoutOrder = order
				order += 1
				row.Size = UDim2.new(1, -6, 0, 48)
				row.ZIndex = 5

				local title = Instance.new("TextLabel")
				title.Position = UDim2.fromOffset(12, 4)
				title.Size = UDim2.new(1, -132, 0, 20)
				title.BackgroundTransparency = 1
				title.FontFace = FONT_SERIF_BOLD
				title.TextSize = 14
				title.TextXAlignment = Enum.TextXAlignment.Left
				title.TextColor3 = gd.rarityColor
				title.Text = gd.name .. (if isEq then "  [EQUIPPED]" else "")
				title.ZIndex = 6
				title.Parent = row

				local statsTxt = Instance.new("TextLabel")
				statsTxt.Position = UDim2.fromOffset(12, 24)
				statsTxt.Size = UDim2.new(1, -132, 0, 18)
				statsTxt.BackgroundTransparency = 1
				statsTxt.FontFace = FONT_SANS_REG
				statsTxt.TextSize = 12
				statsTxt.TextXAlignment = Enum.TextXAlignment.Left
				statsTxt.TextColor3 = PALETTE.TextMuted
				statsTxt.Text = formatEquipStats(gd.stats)
				statsTxt.ZIndex = 6
				statsTxt.Parent = row

				local tierBadge = Instance.new("TextLabel")
				tierBadge.AnchorPoint = Vector2.new(1, 0.5)
				tierBadge.Position = UDim2.new(1, -12, 0.5, 0)
				tierBadge.Size = UDim2.fromOffset(116, 22)
				tierBadge.BackgroundTransparency = 1
				tierBadge.FontFace = FONT_SANS_BOLD
				tierBadge.TextSize = 11
				tierBadge.TextXAlignment = Enum.TextXAlignment.Right
				tierBadge.TextColor3 = gd.rarityColor
				tierBadge.Text = string.format("Tier %d  •  %s", gd.rarityTier, gd.slot)
				tierBadge.ZIndex = 6
				tierBadge.Parent = row
			end
		end
	end

	local function renderActiveModal()
		if activeModal == "Map" then
			renderMapModal()
		elseif activeModal == "Book" then
			renderBookModal()
		elseif activeModal == "Backpack" then
			renderBackpackModal()
		elseif activeModal == "Help" then
			refreshHelpTabStyles()
			renderHelpContent()
		end
	end

	local function setActiveModal(nextModal: ActiveModal)
		if nextModal ~= "None" then
			PilgrammedBagController.CloseAll()
		end
		activeModal = nextModal
		local isOpen = (nextModal ~= "None")
		backdrop.Visible = isOpen
		mainWin.Visible = (nextModal == "Map" or nextModal == "Book" or nextModal == "Backpack")
		helpWin.Visible = (nextModal == "Help")
		LocalPlayer:SetAttribute("MenuModalOpen", isOpen)
		if isOpen then
			renderActiveModal()
		end
	end

	internalCloseModalsFn = function()
		if activeModal ~= "None" then
			activeModal = "None"
			backdrop.Visible = false
			mainWin.Visible = false
			helpWin.Visible = false
		end
	end

	-- ================================================================ 4. Build Vertical 5-Icon Pilgrammed Rail
	local POP_IN = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local POP_OUT = TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	type RailSpec = {
		id: "Map" | "Book" | "Backpack" | "Settings" | "Help",
		tooltip: string,
		mask: { string },
	}

	local railSpecs: { RailSpec } = {
		{ id = "Map", tooltip = "World Atlas", mask = MAP_ICON_MASK },
		{ id = "Book", tooltip = "Adventurer's Book", mask = BOOK_ICON_MASK },
		{ id = "Backpack", tooltip = "Bag (Materials)", mask = BACKPACK_ICON_MASK },
		{ id = "Settings", tooltip = "Settings", mask = GEAR_ICON_MASK },
		{ id = "Help", tooltip = "Help & Codex", mask = HELP_ICON_MASK },
	}

	for idx, spec in railSpecs do
		local slotHolder = Instance.new("Frame")
		slotHolder.Name = "RailSlot_" .. spec.id
		slotHolder.LayoutOrder = idx
		slotHolder.Size = UDim2.fromOffset(42, 42)
		slotHolder.BackgroundTransparency = 1
		slotHolder.Active = false
		slotHolder.Parent = railFrame

		local hoverHalo = Instance.new("Frame")
		hoverHalo.Name = "HoverHalo"
		hoverHalo.AnchorPoint = Vector2.new(0.5, 0.5)
		hoverHalo.Position = UDim2.fromScale(0.5, 0.5)
		hoverHalo.Size = UDim2.fromOffset(46, 46)
		hoverHalo.BackgroundColor3 = Color3.new(1, 1, 1)
		hoverHalo.BackgroundTransparency = 1
		hoverHalo.BorderSizePixel = 0
		hoverHalo.Active = false
		hoverHalo.ZIndex = 1
		hoverHalo.Parent = slotHolder
		local haloCorner = Instance.new("UICorner")
		haloCorner.CornerRadius = UDim.new(1, 0)
		haloCorner.Parent = hoverHalo

		local btn = Instance.new("TextButton")
		btn.Name = "Btn_" .. spec.id
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Position = UDim2.fromScale(0.5, 0.5)
		btn.Size = UDim2.fromOffset(40, 40)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ZIndex = 3
		btn.Parent = slotHolder

		local btnScale = Instance.new("UIScale")
		btnScale.Scale = 1
		btnScale.Parent = btn

		local iconLayer = Instance.new("Frame")
		iconLayer.Name = "PixelIcon"
		iconLayer.Size = UDim2.fromScale(1, 1)
		iconLayer.BackgroundTransparency = 1
		iconLayer.Active = false
		iconLayer.ZIndex = 3
		iconLayer.Parent = btn
		renderMonochromeIcon(iconLayer, spec.mask)

		local tip = makeBorderBox(slotHolder, "Tooltip", PALETTE.InkBg, PALETTE.BorderWhite, 1.3)
		tip.AnchorPoint = Vector2.new(1, 0.5)
		tip.Position = UDim2.new(0, -10, 0.5, 0)
		tip.Size = UDim2.fromOffset(118, 24)
		tip.Visible = false
		tip.Active = false
		tip.ZIndex = 9

		local tipLbl = Instance.new("TextLabel")
		tipLbl.Size = UDim2.fromScale(1, 1)
		tipLbl.BackgroundTransparency = 1
		tipLbl.FontFace = FONT_SERIF_BOLD
		tipLbl.TextSize = 12
		tipLbl.TextColor3 = PALETTE.TextMain
		tipLbl.Text = spec.tooltip
		tipLbl.Active = false
		tipLbl.ZIndex = 10
		tipLbl.Parent = tip

		btn.MouseEnter:Connect(function()
			tip.Visible = true
			if GuiService.ReducedMotionEnabled then
				hoverHalo.BackgroundTransparency = 0.72
			else
				TweenService:Create(btnScale, POP_IN, { Scale = 1.14 }):Play()
				TweenService:Create(hoverHalo, POP_IN, { BackgroundTransparency = 0.72 }):Play()
			end
		end)
		btn.MouseLeave:Connect(function()
			tip.Visible = false
			if GuiService.ReducedMotionEnabled then
				hoverHalo.BackgroundTransparency = 1
			else
				TweenService:Create(btnScale, POP_OUT, { Scale = 1.0 }):Play()
				TweenService:Create(hoverHalo, POP_OUT, { BackgroundTransparency = 1 }):Play()
			end
		end)

		local specId = spec.id
		btn.Activated:Connect(function()
			if LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
				return
			end
			if specId == "Settings" then
				if activeModal ~= "None" then
					setActiveModal("None")
				end
				PilgrammedBagController.CloseAll()
				if onToggleSettings then
					onToggleSettings()
				end
			elseif specId == "Backpack" then
				if activeModal ~= "None" then
					setActiveModal("None")
				end
				PilgrammedBagController.ToggleMaterialsBag()
			else
				local targetModal = specId :: ActiveModal
				if activeModal == targetModal then
					setActiveModal("None")
				else
					setActiveModal(targetModal)
				end
			end
		end)
	end

	-- ================================================================ 5. Interactions, Hotkeys & Sync
	sortBtn.Activated:Connect(function()
		sortByTier = not sortByTier
		if activeModal == "Backpack" then
			renderBackpackModal()
		end
	end)

	mainCloseBtn.Activated:Connect(function()
		setActiveModal("None")
	end)
	helpCloseBtn.Activated:Connect(function()
		setActiveModal("None")
	end)
	backdrop.Activated:Connect(function()
		setActiveModal("None")
	end)

	-- Close our modal cleanly if a world station (Cabinet / Shop / Bank) opens
	menuOpen.OnClientEvent:Connect(function()
		if activeModal ~= "None" then
			activeModal = "None"
			backdrop.Visible = false
			mainWin.Visible = false
			helpWin.Visible = false
		end
	end)

	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if (kind == "Snapshot" or kind == "SlotReady") and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			if typeof(data.slot) == "table" then
				slotState = data.slot :: { [string]: any }
				if activeModal ~= "None" then
					renderActiveModal()
				end
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Escape and activeModal ~= "None" then
			setActiveModal("None")
			return
		end
		if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if LocalPlayer:GetAttribute("ActiveSaveSlot") == nil or LocalPlayer:GetAttribute("MenuModalOpen") == true then
			return
		end
		-- G hotkey -> Eat Apple anywhere in the world (+20 HP)
		if input.KeyCode == Enum.KeyCode.G then
			local apples = (LocalPlayer:GetAttribute("Mat_Apple") :: number?) or 0
			if apples > 0 then
				shopAction:FireServer("EatApple", "apple")
			end
		end
	end)

	-- Update live player pin while World Atlas is open (lightweight, gated to activeModal == "Map")
	RunService.Heartbeat:Connect(function()
		if activeModal ~= "Map" or not livePlayerPin or not livePlayerPin.Parent then
			return
		end
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			local u, v = worldToMapUV(hrp.Position.X, hrp.Position.Z)
			livePlayerPin.Position = UDim2.fromScale(u, v)
		end
	end)

	-- Responsive Viewport Scaling for both Right Cluster and Modals
	local function updateScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local userScale = math.clamp((LocalPlayer:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.40)
		local maxRightH = (vp.Y * 0.58) / 248
		hudScale.Scale = math.clamp(math.min((vp.Y / 1080) * userScale, maxRightH), 0.62, 1.45)
		mainWinScale.Scale = math.clamp(math.min((vp.X * 0.92) / 680, (vp.Y * 0.88) / 464), 0.62, 1.12)
		helpWinScale.Scale = math.clamp(math.min((vp.X * 0.92) / 660, (vp.Y * 0.88) / 430), 0.62, 1.12)
	end
	updateScale()
	LocalPlayer:GetAttributeChangedSignal("SettingHudScale"):Connect(updateScale)
	local cam0 = workspace.CurrentCamera
	if cam0 then
		cam0:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
end

-- Load-time self-check
assert(#HELP_SECTIONS == 5, "Expected 5 Pilgrammed Help sections")
do
	local u, v = worldToMapUV(-30, 0)
	assert(u > 0.1 and u < 0.9 and v > 0.1 and v < 0.9, "Atlas UV mapping invariant failed")
end

return PilgrammedRightHud
