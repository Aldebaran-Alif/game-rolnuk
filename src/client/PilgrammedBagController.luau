--!strict
-- Authentic Pilgrammed Bag (Materials / Key Items), E-Key Weapons Backpack, & Floating Hover Tooltip:
--   1. Bag Modal (opened via Right Rail Bag icon):
--      - Dark translucent ink-cloud silhouette with Materials (olive) & Key Items (khaki) tabs,
--        5-column scrollable grid on left (60%), white dividers, selected item title + description
--        + quick actions on right (40%), Sort By (Name / Count / Tier) + Asc/Desc + Search + coral-red X.
--   2. Weapons Backpack Modal (toggled via [E] when no ProximityPrompt is active):
--      - Centered serif "Backpack" header, Sort By (New / Name / Tier / Damage) + Asc/Desc,
--        Search box, Unlocked/Lock Mode + View Loadout sidebar buttons, 8-column dark square card grid
--        with rarity-colored names, cyan equipped diamond badge, click-to-equip via server remote.
--   3. Floating Black Ink Hover Tooltip (DisplayOrder 55):
--      - Jet-black scalloped ink card with subtle dark filigree swirls, centered serif title,
--        Class | Scaling subtitle, flavor lore, big Pilgrammed Damage / Element / Range / Speed stats
--        computed live from CombatConfig + WeaponCatalog + StatFormula, clamped inside viewport.
-- Strictly adheres to pilgrammed-ui (zero Gotham, zero Stud UI, GuiService accessibility, zero idle RenderStepped).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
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

local LocalPlayer = Players.LocalPlayer

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local SANS_BASE = Font.fromEnum(Enum.Font.BuilderSans)
local FONT_SERIF_REG = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
local FONT_SERIF_BOLD = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local FONT_SERIF_ITALIC = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local FONT_SANS_REG = Font.new(SANS_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
local FONT_SANS_BOLD = Font.new(SANS_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local COLORS = table.freeze({
	CloudFill = Color3.fromRGB(34, 40, 46),
	CloudDeep = Color3.fromRGB(22, 26, 31),
	CardBg = Color3.fromRGB(22, 23, 28),
	CardHover = Color3.fromRGB(36, 39, 48),
	CardSelected = Color3.fromRGB(40, 44, 56),
	TooltipBlack = Color3.fromRGB(6, 6, 8),
	FiligreeInk = Color3.fromRGB(30, 31, 36),
	BorderWhite = Color3.fromRGB(242, 240, 236),
	BorderBlack = Color3.fromRGB(8, 8, 10),
	BorderGold = Color3.fromRGB(255, 224, 112),
	TextMain = Color3.fromRGB(246, 244, 238),
	TextMuted = Color3.fromRGB(186, 190, 202),
	TabMaterialsOn = Color3.fromRGB(78, 106, 68),
	TabMaterialsOff = Color3.fromRGB(48, 62, 44),
	TabKeyOn = Color3.fromRGB(116, 108, 74),
	TabKeyOff = Color3.fromRGB(68, 64, 46),
	SortTeal = Color3.fromRGB(62, 98, 106),
	SortIndigo = Color3.fromRGB(74, 68, 110),
	LockMaroon = Color3.fromRGB(94, 62, 72),
	LockActive = Color3.fromRGB(146, 52, 64),
	LoadoutOlive = Color3.fromRGB(94, 92, 70),
	LoadoutActive = Color3.fromRGB(122, 118, 78),
	CloseCoral = Color3.fromRGB(226, 76, 82),
	EquipDiamond = Color3.fromRGB(96, 214, 255),
	SearchBg = Color3.fromRGB(10, 11, 14),
	SpeedFast = Color3.fromRGB(124, 236, 148),
	SpeedSlow = Color3.fromRGB(244, 142, 112),
	ManaBlue = Color3.fromRGB(108, 220, 255),
})

type ActiveView = "None" | "MaterialsBag" | "WeaponBackpack"
type BagTab = "Materials" | "KeyItems"
type BagSortKey = "Name" | "Count" | "Tier"
type WepSortKey = "New" | "Name" | "Tier" | "Damage"

type BagItemEntry = {
	id: string,
	name: string,
	count: number,
	tier: number,
	color: Color3,
	iconChar: string,
	iconTint: Color3,
	description: string,
	subNote: string,
	actionLabel: string?,
	onAction: (() -> ())?,
}

type WeaponCardEntry = {
	kind: "Weapon" | "Gear",
	id: string,
	name: string,
	rarityColor: Color3,
	tier: number,
	damageValue: number,
	orderIndex: number,
	slotIndex: number?,
	equipped: boolean,
	subtitleTag: string,
}

local PilgrammedBagController = {}

local activeView: ActiveView = "None"
local closeExternalModalsCb: (() -> ())? = nil
local internalCloseAllFn: (() -> ())? = nil
local internalToggleBagFn: (() -> ())? = nil
local internalToggleBackpackFn: (() -> ())? = nil

-- ================================================================ Reusable Visual Primitives
local function addTextStroke(lbl: GuiObject, thickness: number, transparency: number?)
	local st = Instance.new("UIStroke")
	st.Color = COLORS.BorderBlack
	st.Thickness = thickness
	st.Transparency = transparency or 0
	st.Parent = lbl
end

local function makePilgrammedButton(
	parent: Instance,
	name: string,
	size: UDim2,
	bg: Color3,
	text: string,
	textSize: number,
	zIndex: number
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = size
	btn.BackgroundColor3 = bg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.FontFace = FONT_SERIF_BOLD
	btn.TextSize = textSize
	btn.TextColor3 = COLORS.TextMain
	btn.Text = text
	btn.ZIndex = zIndex
	btn.Parent = parent

	local whiteRim = Instance.new("UIStroke")
	whiteRim.Name = "WhiteRim"
	whiteRim.Color = COLORS.BorderWhite
	whiteRim.Thickness = 1.7
	whiteRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	whiteRim.Parent = btn

	addTextStroke(btn, 1.5)
	return btn
end

-- Soft dark ink-cloud silhouette merged inside one CanvasGroup (zero overlap seams, zero external asset IDs!)
local function buildInkCloudBackdrop(parent: Instance, bgColor: Color3, transparency: number, baseZ: number, withFiligree: boolean)
	local holder = Instance.new("CanvasGroup")
	holder.Name = "InkCloudLayer"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.new(1, 56, 1, 56)
	holder.BackgroundTransparency = 1
	holder.GroupTransparency = transparency
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = baseZ
	holder.Parent = parent

	-- Main opaque cloud core (CanvasGroup applies unified transparency across all overlapping shapes!)
	local core = Instance.new("Frame")
	core.Size = UDim2.new(1, -76, 1, -76)
	core.Position = UDim2.fromOffset(38, 38)
	core.BackgroundColor3 = bgColor
	core.BackgroundTransparency = 0
	core.BorderSizePixel = 0
	core.Active = false
	core.ZIndex = baseZ
	core.Parent = holder
	local coreCorner = Instance.new("UICorner")
	coreCorner.CornerRadius = UDim.new(0, 28)
	coreCorner.Parent = core

	-- Organic scalloped ink cloud lobes around edges (seamlessly fused via CanvasGroup!)
	local lobeDefs: { { x: number, y: number, w: number, h: number } } = {
		-- Top edge puffs
		{ x = 0.08, y = 0.04, w = 0.22, h = 0.16 },
		{ x = 0.28, y = 0.01, w = 0.24, h = 0.18 },
		{ x = 0.50, y = 0.00, w = 0.26, h = 0.19 },
		{ x = 0.72, y = 0.02, w = 0.22, h = 0.18 },
		{ x = 0.86, y = 0.07, w = 0.16, h = 0.20 },
		-- Bottom edge puffs
		{ x = 0.10, y = 0.86, w = 0.24, h = 0.15 },
		{ x = 0.36, y = 0.87, w = 0.26, h = 0.16 },
		{ x = 0.64, y = 0.86, w = 0.24, h = 0.16 },
		{ x = 0.84, y = 0.82, w = 0.18, h = 0.18 },
		-- Left & Right side puffs
		{ x = 0.02, y = 0.22, w = 0.12, h = 0.28 },
		{ x = 0.02, y = 0.54, w = 0.12, h = 0.30 },
		{ x = 0.88, y = 0.24, w = 0.12, h = 0.30 },
		{ x = 0.87, y = 0.56, w = 0.13, h = 0.28 },
	}
	for idx, l in lobeDefs do
		local puff = Instance.new("Frame")
		puff.Name = "CloudLobe_" .. tostring(idx)
		puff.AnchorPoint = Vector2.new(0.5, 0.5)
		puff.Position = UDim2.fromScale(l.x + l.w * 0.5, l.y + l.h * 0.5)
		puff.Size = UDim2.fromScale(l.w, l.h)
		puff.BackgroundColor3 = bgColor
		puff.BackgroundTransparency = 0
		puff.BorderSizePixel = 0
		puff.Active = false
		puff.ZIndex = baseZ
		puff.Parent = holder
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = puff
	end

	-- Subtle curly Pilgrammed filigree rings in the right/background area (very low alpha so text pops!)
	if withFiligree then
		local loops: { { x: number, y: number, sz: number } } = {
			{ x = 0.72, y = 0.34, sz = 78 },
			{ x = 0.81, y = 0.45, sz = 64 },
			{ x = 0.70, y = 0.56, sz = 88 },
			{ x = 0.82, y = 0.68, sz = 72 },
			{ x = 0.73, y = 0.78, sz = 58 },
		}
		for i, lp in loops do
			local ring = Instance.new("Frame")
			ring.Name = "FiligreeLoop_" .. tostring(i)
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
			rs.Color = Color3.fromRGB(165, 178, 192)
			rs.Thickness = 4
			rs.Transparency = 0.86
			rs.Parent = ring
		end
	end
end

-- Crisp procedural vector silhouettes for Bag cards (100% font-independent, zero [X] missing glyphs!)
local function renderBagVectorIcon(card: Instance, itemId: string, tint: Color3, owned: boolean)
	local alpha = if owned then 0.45 else 0.74
	local holder = Instance.new("Frame")
	holder.Name = "VectorIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.52)
	holder.Size = UDim2.fromOffset(48, 48)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = 7
	holder.Parent = card

	if itemId == "apple" then
		local body = Instance.new("Frame")
		body.AnchorPoint = Vector2.new(0.5, 0.5)
		body.Position = UDim2.fromScale(0.5, 0.56)
		body.Size = UDim2.fromOffset(34, 32)
		body.BackgroundColor3 = tint
		body.BackgroundTransparency = alpha
		body.BorderSizePixel = 0
		body.Active = false
		body.ZIndex = 7
		body.Parent = holder
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(1, 0)
		bc.Parent = body
		local leaf = Instance.new("Frame")
		leaf.AnchorPoint = Vector2.new(0.5, 0.5)
		leaf.Position = UDim2.fromScale(0.58, 0.22)
		leaf.Size = UDim2.fromOffset(12, 7)
		leaf.Rotation = -26
		leaf.BackgroundColor3 = Color3.fromRGB(92, 186, 86)
		leaf.BackgroundTransparency = alpha
		leaf.BorderSizePixel = 0
		leaf.Active = false
		leaf.ZIndex = 7
		leaf.Parent = holder
		local lc = Instance.new("UICorner")
		lc.CornerRadius = UDim.new(1, 0)
		lc.Parent = leaf
	elseif itemId == "wood" then
		local log = Instance.new("Frame")
		log.AnchorPoint = Vector2.new(0.5, 0.5)
		log.Position = UDim2.fromScale(0.5, 0.54)
		log.Size = UDim2.fromOffset(40, 18)
		log.Rotation = -18
		log.BackgroundColor3 = tint
		log.BackgroundTransparency = alpha
		log.BorderSizePixel = 0
		log.Active = false
		log.ZIndex = 7
		log.Parent = holder
		local lc = Instance.new("UICorner")
		lc.CornerRadius = UDim.new(0, 6)
		lc.Parent = log
	elseif itemId == "health_potion" then
		local flask = Instance.new("Frame")
		flask.AnchorPoint = Vector2.new(0.5, 0.5)
		flask.Position = UDim2.fromScale(0.5, 0.62)
		flask.Size = UDim2.fromOffset(30, 28)
		flask.BackgroundColor3 = tint
		flask.BackgroundTransparency = alpha
		flask.BorderSizePixel = 0
		flask.Active = false
		flask.ZIndex = 7
		flask.Parent = holder
		local fc = Instance.new("UICorner")
		fc.CornerRadius = UDim.new(1, 0)
		fc.Parent = flask
		local neck = Instance.new("Frame")
		neck.AnchorPoint = Vector2.new(0.5, 0.5)
		neck.Position = UDim2.fromScale(0.5, 0.28)
		neck.Size = UDim2.fromOffset(12, 12)
		neck.BackgroundColor3 = Color3.fromRGB(200, 184, 152)
		neck.BackgroundTransparency = alpha
		neck.BorderSizePixel = 0
		neck.Active = false
		neck.ZIndex = 7
		neck.Parent = holder
		local nc = Instance.new("UICorner")
		nc.CornerRadius = UDim.new(0, 3)
		nc.Parent = neck
	elseif itemId == "pocket_mirror" then
		local gem = Instance.new("Frame")
		gem.AnchorPoint = Vector2.new(0.5, 0.5)
		gem.Position = UDim2.fromScale(0.5, 0.5)
		gem.Size = UDim2.fromOffset(26, 26)
		gem.Rotation = 45
		gem.BackgroundColor3 = tint
		gem.BackgroundTransparency = alpha
		gem.BorderSizePixel = 0
		gem.Active = false
		gem.ZIndex = 7
		gem.Parent = holder
	else
		local sheet = Instance.new("Frame")
		sheet.AnchorPoint = Vector2.new(0.5, 0.5)
		sheet.Position = UDim2.fromScale(0.5, 0.52)
		sheet.Size = UDim2.fromOffset(32, 36)
		sheet.BackgroundColor3 = tint
		sheet.BackgroundTransparency = alpha
		sheet.BorderSizePixel = 0
		sheet.Active = false
		sheet.ZIndex = 7
		sheet.Parent = holder
		local sc2 = Instance.new("UICorner")
		sc2.CornerRadius = UDim.new(0, 4)
		sc2.Parent = sheet
	end
end

local function makeRedCloseButton(parent: Instance, pos: UDim2, zIndex: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = "CloseCircleBtn"
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Position = pos
	btn.Size = UDim2.fromOffset(44, 44)
	btn.BackgroundColor3 = COLORS.CloseCoral
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.FontFace = FONT_SERIF_BOLD
	btn.TextSize = 24
	btn.TextColor3 = COLORS.BorderBlack
	btn.Text = "X"
	btn.ZIndex = zIndex
	btn.Parent = parent

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = btn

	local rim = Instance.new("UIStroke")
	rim.Color = COLORS.BorderBlack
	rim.Thickness = 2.8
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = btn

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = btn

	local popIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local popOut = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	btn.MouseEnter:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(scale, popIn, { Scale = 1.10 }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(scale, popOut, { Scale = 1.0 }):Play()
		end
	end)
	return btn
end

-- Pilgrammed dark square item card with crisp white inner border & black outer frame
local function makeItemSquareCard(parent: Instance, name: string, layoutOrder: number, zIndex: number): (TextButton, UIStroke, UIScale)
	local card = Instance.new("TextButton")
	card.Name = name
	card.LayoutOrder = layoutOrder
	card.BackgroundColor3 = COLORS.CardBg
	card.BorderSizePixel = 2
	card.BorderColor3 = COLORS.BorderBlack
	card.AutoButtonColor = false
	card.Text = ""
	card.ZIndex = zIndex
	card.Parent = parent

	local rim = Instance.new("UIStroke")
	rim.Name = "CardRim"
	rim.Color = COLORS.BorderWhite
	rim.Thickness = 2.0
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = card

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = card

	return card, rim, sc
end

-- ================================================================ Public API
function PilgrammedBagController.IsOpen(): boolean
	return activeView ~= "None"
end

function PilgrammedBagController.CloseAll()
	if internalCloseAllFn then
		internalCloseAllFn()
	end
end

function PilgrammedBagController.ToggleMaterialsBag()
	if internalToggleBagFn then
		internalToggleBagFn()
	end
end

function PilgrammedBagController.ToggleWeaponBackpack()
	if internalToggleBackpackFn then
		internalToggleBackpackFn()
	end
end

-- ================================================================ Main Start
local started = false

function PilgrammedBagController.Start(
	onToast: ((msg: string, col: Color3?) -> ())?,
	onCloseOtherModals: (() -> ())?
)
	if started then
		return
	end
	started = true
	closeExternalModalsCb = onCloseOtherModals

	local combatAction = Net.WaitForCombatActionEvent()
	local inventorySync = Net.WaitForInventorySyncEvent()
	local menuOpen = Net.WaitForMenuOpenEvent()
	local profileSync = Net.WaitForProfileSyncEvent()
	local shopAction = Net.WaitForShopActionEvent()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	for _, oldName in { "PilgrammedBagModalGui", "PilgrammedWeaponTooltipGui" } do
		local old = playerGui:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end

	-- Cached reactive state synced from PlayerDataService & CombatService
	local slotState: { [string]: any } = {
		level = 1,
		gold = 0,
		bankGold = 0,
		potions = 3,
		ownedWeapons = { "OldSword", "HealthPotion", "MagicBranch" },
		ownedGear = {},
		equipped = { helmet = nil, armor = nil, accessories = {} },
		skills = {},
		unlockedMirrors = { havenbrook_mirror = true },
		materials = { wood = 0, apple = 0 },
	}
	local hotbarSlots: { string } = { "OldSword", "HealthPotion", "MagicBranch" }
	local lockedWeapons: { [string]: boolean } = {}
	local activePromptCount = 0

	-- Bag & Backpack UI filter/sort state
	local bagTab: BagTab = "Materials"
	local bagSortKey: BagSortKey = "Name"
	local bagDescending = false
	local bagSearchText = ""
	local selectedBagItemId: string? = "apple"

	local wepSortKey: WepSortKey = "New"
	local wepDescending = true
	local wepSearchText = ""
	local lockModeEnabled = false
	local showLoadoutDrawer = false

	-- Track active world ProximityPrompts so [E] never steals NPC/Bed/Cabinet/Shop/Mirror prompts!
	ProximityPromptService.PromptShown:Connect(function()
		activePromptCount += 1
	end)
	ProximityPromptService.PromptHidden:Connect(function()
		activePromptCount = math.max(0, activePromptCount - 1)
	end)

	local function getSlotNumber(field: string, attrName: string, fallback: number): number
		local sv = slotState[field]
		if typeof(sv) == "number" then
			return sv
		end
		local av = LocalPlayer:GetAttribute(attrName)
		if typeof(av) == "number" then
			return av
		end
		return fallback
	end

	local function computeLivePlayerStats(): StatFormula.FinalStats
		local lv = getSlotNumber("level", "Level", 1)
		local equipped = (slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?)
			or { helmet = nil, armor = nil, accessories = {} }
		local skills = (slotState.skills :: { [string]: number }?) or {}
		return StatFormula.Compute(
			lv,
			EquipmentCatalog.AccumulateStats(equipped),
			SkillCatalog.AccumulateStats(skills)
		)
	end

	local function computeWeaponNumbers(spec: WeaponCatalog.WeaponSpec, stats: StatFormula.FinalStats): (number, number, number)
		-- Returns (effectiveDamage, rangeStuds, swingSpeedPct)
		if spec.kind == "Melee" then
			local baseDmg = CombatConfig.ComboSteps[1].damage * spec.damageMult
			local effDmg = math.max(1, math.floor(baseDmg * stats.meleeDamageMult + 0.5))
			local rangeStuds = math.floor(CombatConfig.ComboSteps[1].reach * spec.reachMult + 0.5)
			local spdPct = math.floor((spec.speedMult * (1 + stats.swingSpeedBonus) - 1) * 100 + 0.5)
			return effDmg, rangeStuds, spdPct
		elseif spec.kind == "Mage" then
			local baseDmg = CombatConfig.MagicBranchM1.damage * spec.damageMult
			local effDmg = math.max(1, math.floor(baseDmg * stats.magicDamageMult + 0.5))
			local rangeStuds = math.floor(CombatConfig.MagicBranchM1.maxRange + 0.5)
			return effDmg, rangeStuds, 0
		else
			return CombatConfig.HealthPotionHeal, 0, 0
		end
	end

	-- ================================================================ 1. Floating Black Ink Hover Tooltip (DisplayOrder 55)
	local tipGui = Instance.new("ScreenGui")
	tipGui.Name = "PilgrammedWeaponTooltipGui"
	tipGui.ResetOnSpawn = false
	tipGui.DisplayOrder = 55
	tipGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	tipGui.ScreenInsets = Enum.ScreenInsets.None
	tipGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	tipGui.Parent = playerGui

	local tipRoot = Instance.new("Frame")
	tipRoot.Name = "WeaponTooltipCard"
	tipRoot.Size = UDim2.fromOffset(296, 294)
	tipRoot.Position = UDim2.fromOffset(-999, -999)
	tipRoot.BackgroundColor3 = COLORS.TooltipBlack
	tipRoot.BackgroundTransparency = 0.02
	tipRoot.BorderSizePixel = 0
	tipRoot.Visible = false
	tipRoot.Active = false
	tipRoot.ZIndex = 10
	tipRoot.Parent = tipGui

	local tipCorner = Instance.new("UICorner")
	tipCorner.CornerRadius = UDim.new(0, 14)
	tipCorner.Parent = tipRoot

	-- Scalloped outer black ink puffs to match Pilgrammed's ragged hand-drawn tooltip silhouette
	local tipPuffs: { { x: number, y: number, w: number, h: number } } = {
		{ x = 0.16, y = -0.02, w = 0.34, h = 0.14 },
		{ x = 0.50, y = -0.03, w = 0.38, h = 0.15 },
		{ x = 0.84, y = -0.02, w = 0.34, h = 0.14 },
		{ x = 0.18, y = 1.02, w = 0.36, h = 0.14 },
		{ x = 0.52, y = 1.03, w = 0.40, h = 0.15 },
		{ x = 0.84, y = 1.02, w = 0.34, h = 0.14 },
		{ x = -0.02, y = 0.25, w = 0.12, h = 0.36 },
		{ x = -0.02, y = 0.72, w = 0.12, h = 0.38 },
		{ x = 1.02, y = 0.28, w = 0.12, h = 0.36 },
		{ x = 1.02, y = 0.74, w = 0.12, h = 0.38 },
	}
	for idx, pf in tipPuffs do
		local p = Instance.new("Frame")
		p.Name = "InkPuff_" .. tostring(idx)
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.Position = UDim2.fromScale(pf.x, pf.y)
		p.Size = UDim2.fromScale(pf.w, pf.h)
		p.BackgroundColor3 = COLORS.TooltipBlack
		p.BackgroundTransparency = 0.03
		p.BorderSizePixel = 0
		p.Active = false
		p.ZIndex = 9
		p.Parent = tipRoot
		local pc = Instance.new("UICorner")
		pc.CornerRadius = UDim.new(1, 0)
		pc.Parent = p
	end

	-- Subtle dark curly filigree swirls inside the black tooltip (exact Screenshot 3 texture!)
	local tipSwirls: { { x: number, y: number, sz: number } } = {
		{ x = 0.18, y = 0.26, sz = 46 },
		{ x = 0.36, y = 0.44, sz = 54 },
		{ x = 0.66, y = 0.40, sz = 58 },
		{ x = 0.84, y = 0.56, sz = 48 },
		{ x = 0.26, y = 0.72, sz = 56 },
		{ x = 0.58, y = 0.76, sz = 62 },
		{ x = 0.80, y = 0.84, sz = 44 },
	}
	for idx, sw in tipSwirls do
		local ring = Instance.new("Frame")
		ring.Name = "TipSwirl_" .. tostring(idx)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(sw.x, sw.y)
		ring.Size = UDim2.fromOffset(sw.sz, sw.sz)
		ring.BackgroundTransparency = 1
		ring.Active = false
		ring.ZIndex = 11
		ring.Parent = tipRoot
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = ring
		local rs = Instance.new("UIStroke")
		rs.Color = COLORS.FiligreeInk
		rs.Thickness = 2.6
		rs.Transparency = 0.32
		rs.Parent = ring
	end

	-- Tooltip Text Elements (faithful to Screenshot 3: Title -> Icon|Scaling -> Lore -> Big 2x2 Stats -> Footer)
	local tipTitle = Instance.new("TextLabel")
	tipTitle.Name = "TipTitle"
	tipTitle.Position = UDim2.fromOffset(14, 12)
	tipTitle.Size = UDim2.new(1, -28, 0, 36)
	tipTitle.BackgroundTransparency = 1
	tipTitle.FontFace = FONT_SERIF_BOLD
	tipTitle.TextSize = 29
	tipTitle.TextColor3 = COLORS.TextMain
	tipTitle.Text = "Old Sword"
	tipTitle.Active = false
	tipTitle.ZIndex = 13
	tipTitle.Parent = tipRoot

	local tipSub = Instance.new("TextLabel")
	tipSub.Name = "TipSub"
	tipSub.Position = UDim2.fromOffset(14, 50)
	tipSub.Size = UDim2.new(1, -28, 0, 20)
	tipSub.BackgroundTransparency = 1
	tipSub.FontFace = FONT_SERIF_REG
	tipSub.TextSize = 14
	tipSub.TextColor3 = Color3.fromRGB(224, 224, 232)
	tipSub.Text = "⚔  |  Scaling: Strength"
	tipSub.Active = false
	tipSub.ZIndex = 13
	tipSub.Parent = tipRoot

	local tipLore = Instance.new("TextLabel")
	tipLore.Name = "TipLore"
	tipLore.Position = UDim2.fromOffset(18, 74)
	tipLore.Size = UDim2.new(1, -36, 0, 46)
	tipLore.BackgroundTransparency = 1
	tipLore.FontFace = FONT_SERIF_REG
	tipLore.TextSize = 14
	tipLore.TextWrapped = true
	tipLore.TextYAlignment = Enum.TextYAlignment.Top
	tipLore.TextColor3 = Color3.fromRGB(234, 234, 240)
	tipLore.Text = "From your dear old creature..."
	tipLore.Active = false
	tipLore.ZIndex = 13
	tipLore.Parent = tipRoot

	-- 2x2 Big Stat Grid (Row 1: Damage + Element; Row 2: Range + Speed/Mana/Heal)
	local function makeStatPair(
		xScale: number,
		yOff: number,
		wScale: number,
		labelText: string,
		valSize: number
	): (TextLabel, TextLabel)
		local holder = Instance.new("Frame")
		holder.Position = UDim2.new(xScale, 14, 0, yOff)
		holder.Size = UDim2.new(wScale, -16, 0, 52)
		holder.BackgroundTransparency = 1
		holder.Active = false
		holder.ZIndex = 13
		holder.Parent = tipRoot

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.fromOffset(0, 14)
		lbl.Size = UDim2.fromOffset(62, 24)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_SERIF_REG
		lbl.TextSize = 14
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = Color3.fromRGB(224, 226, 234)
		lbl.Text = labelText
		lbl.Active = false
		lbl.ZIndex = 13
		lbl.Parent = holder

		local val = Instance.new("TextLabel")
		val.Position = UDim2.fromOffset(60, 0)
		val.Size = UDim2.new(1, -60, 1, 0)
		val.BackgroundTransparency = 1
		val.FontFace = FONT_SERIF_BOLD
		val.TextSize = valSize
		val.TextXAlignment = Enum.TextXAlignment.Left
		val.TextColor3 = COLORS.TextMain
		val.Text = "8"
		val.Active = false
		val.ZIndex = 13
		val.Parent = holder

		return lbl, val
	end

	local stat1Lbl, stat1Val = makeStatPair(0.0, 134, 0.48, "Damage", 38)
	local stat2Lbl, stat2Val = makeStatPair(0.48, 134, 0.52, "Element", 22)
	local stat3Lbl, stat3Val = makeStatPair(0.0, 194, 0.48, "Range", 34)
	local stat4Lbl, stat4Val = makeStatPair(0.48, 194, 0.52, "Speed", 21)

	local tipExtra = Instance.new("TextLabel")
	tipExtra.Name = "TipExtra"
	tipExtra.Position = UDim2.fromOffset(16, 248)
	tipExtra.Size = UDim2.new(1, -32, 0, 18)
	tipExtra.BackgroundTransparency = 1
	tipExtra.FontFace = FONT_SERIF_ITALIC
	tipExtra.TextSize = 12
	tipExtra.TextColor3 = COLORS.BorderGold
	tipExtra.Text = ""
	tipExtra.Active = false
	tipExtra.ZIndex = 13
	tipExtra.Parent = tipRoot

	local tipFooter = Instance.new("TextLabel")
	tipFooter.Name = "TipFooter"
	tipFooter.Position = UDim2.fromOffset(16, 268)
	tipFooter.Size = UDim2.new(1, -32, 0, 18)
	tipFooter.BackgroundTransparency = 1
	tipFooter.FontFace = FONT_SANS_BOLD
	tipFooter.TextSize = 12
	tipFooter.TextColor3 = COLORS.TextMuted
	tipFooter.Text = "Tier 1  •  Starter  •  Light Sword"
	tipFooter.Active = false
	tipFooter.ZIndex = 13
	tipFooter.Parent = tipRoot

	-- Mouse-following loop (connected ONLY while tooltip is visible -> zero idle RenderStepped!)
	local tipFollowConn: RBXScriptConnection? = nil

	local function positionTooltipAtMouse()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local m = UserInputService:GetMouseLocation()
		local cardW = tipRoot.AbsoluteSize.X
		local cardH = tipRoot.AbsoluteSize.Y
		local pad = 16
		local x = m.X + 18
		local y = m.Y + 14
		if x + cardW + pad > vp.X then
			x = math.max(pad, m.X - cardW - 18)
		end
		if y + cardH + pad > vp.Y then
			y = math.max(pad, vp.Y - cardH - pad)
		end
		tipRoot.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	end

	local function hideTooltip()
		tipRoot.Visible = false
		if tipFollowConn then
			tipFollowConn:Disconnect()
			tipFollowConn = nil
		end
	end

	local function startTooltipFollow()
		tipRoot.Visible = true
		positionTooltipAtMouse()
		if not tipFollowConn then
			tipFollowConn = RunService.RenderStepped:Connect(function()
				if not tipRoot.Visible then
					hideTooltip()
					return
				end
				positionTooltipAtMouse()
			end)
		end
	end

	local function showWeaponTooltip(weaponId: string)
		local spec = WeaponCatalog.Get(weaponId)
		if not spec then
			return
		end
		local stats = computeLivePlayerStats()
		local effDmg, rangeStuds, spdPct = computeWeaponNumbers(spec, stats)

		tipTitle.Text = spec.displayName
		tipTitle.TextColor3 = spec.rarityColor

		if spec.scaling ~= "None" then
			tipSub.Text = string.format("%s  |  Scaling: %s", spec.classLabel, spec.scaling)
		else
			tipSub.Text = spec.classLabel
		end
		tipLore.Text = spec.lore

		if spec.kind == "Melee" then
			stat1Lbl.Text = "Damage"
			stat1Val.Text = tostring(effDmg)
			stat1Val.TextSize = 38
			stat1Val.TextColor3 = COLORS.TextMain

			stat2Lbl.Text = "Element"
			stat2Val.Text = spec.element
			stat2Val.TextSize = 22
			stat2Val.TextColor3 = spec.elementColor

			stat3Lbl.Text = "Range"
			stat3Val.Text = "+" .. tostring(rangeStuds)
			stat3Val.TextSize = 34
			stat3Val.TextColor3 = COLORS.TextMain

			stat4Lbl.Text = "Speed"
			local spdSign = if spdPct > 0 then "+" else ""
			stat4Val.Text = spdSign .. tostring(spdPct) .. "%"
			stat4Val.TextSize = 22
			stat4Val.TextColor3 = if spdPct > 0
				then COLORS.SpeedFast
				elseif spdPct < 0 then COLORS.SpeedSlow
				else COLORS.TextMain

			if not spec.hitstunOnLight then
				tipExtra.Text = "Brief stun on Heavy (R) or Last Hit"
			else
				tipExtra.Text = string.format("Combo Finisher: %d DMG  •  Heavy (R)", math.floor(CombatConfig.ComboSteps[3].damage * spec.damageMult * stats.meleeDamageMult + 0.5))
			end
		elseif spec.kind == "Mage" then
			stat1Lbl.Text = "Damage"
			stat1Val.Text = tostring(effDmg)
			stat1Val.TextSize = 38
			stat1Val.TextColor3 = COLORS.TextMain

			stat2Lbl.Text = "Element"
			stat2Val.Text = spec.element
			stat2Val.TextSize = 22
			stat2Val.TextColor3 = spec.elementColor

			stat3Lbl.Text = "Range"
			stat3Val.Text = "+" .. tostring(rangeStuds)
			stat3Val.TextSize = 32
			stat3Val.TextColor3 = COLORS.TextMain

			stat4Lbl.Text = "Mana"
			stat4Val.Text = tostring(CombatConfig.MagicBranchM1.manaCost)
			stat4Val.TextSize = 28
			stat4Val.TextColor3 = COLORS.ManaBlue

			tipExtra.Text = string.format("Heavy Orb (R): %d Mana  •  AoE Blast", CombatConfig.MagicBranchHeavy.manaCost)
		else
			local pots = getSlotNumber("potions", "Potions", 0)
			stat1Lbl.Text = "Heal"
			stat1Val.Text = "+" .. tostring(CombatConfig.HealthPotionHeal)
			stat1Val.TextSize = 34
			stat1Val.TextColor3 = COLORS.SpeedFast

			stat2Lbl.Text = "Element"
			stat2Val.Text = spec.element
			stat2Val.TextSize = 20
			stat2Val.TextColor3 = spec.elementColor

			stat3Lbl.Text = "Stock"
			stat3Val.Text = "x" .. tostring(pots)
			stat3Val.TextSize = 30
			stat3Val.TextColor3 = COLORS.TextMain

			stat4Lbl.Text = "Cooldown"
			stat4Val.Text = string.format("%.0fs", CombatConfig.HealthPotionCooldown)
			stat4Val.TextSize = 24
			stat4Val.TextColor3 = COLORS.TextMuted

			tipExtra.Text = "Click while equipped to restore HP"
		end

		tipFooter.Text = string.format("Tier %d  •  %s  •  %s", spec.rarityTier, spec.rarity, spec.classLabel)
		startTooltipFollow()
	end

	local function showGearTooltip(gearId: string)
		local gd = EquipmentCatalog.Get(gearId)
		if not gd then
			return
		end
		tipTitle.Text = gd.name
		tipTitle.TextColor3 = gd.rarityColor
		tipSub.Text = string.format("Equipment  |  Slot: %s", gd.slot)
		tipLore.Text = gd.description

		-- Pick top 4 non-zero stat entries cleanly for the 2x2 grid
		local pairsList: { { lbl: string, val: string, col: Color3 } } = {}
		local s = gd.stats
		if s.defense then
			table.insert(pairsList, { lbl = "Defense", val = "+" .. tostring(s.defense), col = Color3.fromRGB(186, 198, 220) })
		end
		if s.max_health then
			table.insert(pairsList, { lbl = "Health", val = "+" .. tostring(s.max_health), col = Color3.fromRGB(255, 118, 122) })
		end
		if s.strength then
			table.insert(pairsList, { lbl = "Strength", val = "+" .. tostring(s.strength), col = Color3.fromRGB(240, 152, 64) })
		end
		if s.intellect then
			table.insert(pairsList, { lbl = "Intellect", val = "+" .. tostring(s.intellect), col = COLORS.ManaBlue })
		end
		if s.dexterity then
			table.insert(pairsList, { lbl = "Dexterity", val = "+" .. tostring(s.dexterity), col = COLORS.BorderGold })
		end
		if s.agility then
			table.insert(pairsList, { lbl = "Agility", val = "+" .. tostring(s.agility), col = COLORS.SpeedFast })
		end
		if s.max_mana then
			table.insert(pairsList, { lbl = "Mana", val = "+" .. tostring(s.max_mana), col = COLORS.ManaBlue })
		end
		if s.crit_chance then
			table.insert(pairsList, { lbl = "Crit", val = string.format("+%d%%", math.floor(s.crit_chance * 100 + 0.5)), col = COLORS.BorderGold })
		end
		if s.parry_window then
			table.insert(pairsList, { lbl = "Parry", val = string.format("+%.2fs", s.parry_window), col = COLORS.EquipDiamond })
		end

		local slotsUI = {
			{ l = stat1Lbl, v = stat1Val },
			{ l = stat2Lbl, v = stat2Val },
			{ l = stat3Lbl, v = stat3Val },
			{ l = stat4Lbl, v = stat4Val },
		}
		for i = 1, 4 do
			local entry = pairsList[i]
			if entry then
				slotsUI[i].l.Text = entry.lbl
				slotsUI[i].v.Text = entry.val
				slotsUI[i].v.TextSize = 26
				slotsUI[i].v.TextColor3 = entry.col
			else
				slotsUI[i].l.Text = ""
				slotsUI[i].v.Text = ""
			end
		end

		tipExtra.Text = "Equip at 1F Inn Cabinet"
		tipFooter.Text = string.format("Tier %d  •  %s Equipment", gd.rarityTier, gd.slot)
		startTooltipFollow()
	end

	-- ================================================================ 2. Modal ScreenGui (DisplayOrder 36)
	local modalGui = Instance.new("ScreenGui")
	modalGui.Name = "PilgrammedBagModalGui"
	modalGui.ResetOnSpawn = false
	modalGui.DisplayOrder = 36
	modalGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	modalGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	modalGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	modalGui.Parent = playerGui

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "BagModalBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = modalGui

	-- ================================================================ 2A. SCREEN A: Materials & Key Items Bag (Screenshot 1)
	local bagWin = Instance.new("Frame")
	bagWin.Name = "MaterialsBagWindow"
	bagWin.AnchorPoint = Vector2.new(0.5, 0.5)
	bagWin.Position = UDim2.fromScale(0.5, 0.52)
	bagWin.Size = UDim2.fromOffset(920, 540)
	bagWin.BackgroundTransparency = 1
	bagWin.Visible = false
	bagWin.ZIndex = 2
	bagWin.Parent = backdrop

	local bagScale = Instance.new("UIScale")
	bagScale.Scale = 1
	bagScale.Parent = bagWin

	buildInkCloudBackdrop(bagWin, COLORS.CloudFill, 0.16, 2, true)

	-- Top-left tabs: Materials (olive green) & Key Items (khaki)
	local tabMaterialsBtn = makePilgrammedButton(bagWin, "TabMaterials", UDim2.fromOffset(124, 38), COLORS.TabMaterialsOn, "Materials", 18, 6)
	tabMaterialsBtn.Position = UDim2.fromOffset(22, -6)

	local tabKeyItemsBtn = makePilgrammedButton(bagWin, "TabKeyItems", UDim2.fromOffset(128, 38), COLORS.TabKeyOff, "Key Items", 18, 6)
	tabKeyItemsBtn.Position = UDim2.fromOffset(156, -6)

	-- Centered large serif header
	local bagTitle = Instance.new("TextLabel")
	bagTitle.Name = "BagTitle"
	bagTitle.AnchorPoint = Vector2.new(0.5, 0)
	bagTitle.Position = UDim2.new(0.45, 0, 0, 14)
	bagTitle.Size = UDim2.fromOffset(320, 40)
	bagTitle.BackgroundTransparency = 1
	bagTitle.FontFace = FONT_SERIF_BOLD
	bagTitle.TextSize = 31
	bagTitle.TextColor3 = COLORS.TextMain
	bagTitle.Text = "Materials"
	bagTitle.ZIndex = 6
	bagTitle.Parent = bagWin
	addTextStroke(bagTitle, 2.2)

	-- Crisp white horizontal divider beneath header (Screenshot 1 signature!)
	local bagHLine = Instance.new("Frame")
	bagHLine.Name = "HeaderDivider"
	bagHLine.Position = UDim2.fromOffset(24, 62)
	bagHLine.Size = UDim2.new(0.84, 0, 0, 2)
	bagHLine.BackgroundColor3 = COLORS.BorderWhite
	bagHLine.BorderSizePixel = 0
	bagHLine.ZIndex = 6
	bagHLine.Parent = bagWin

	-- Right edge close button + Sort By + Name + Descending + Search column
	local bagCloseBtn = makeRedCloseButton(bagWin, UDim2.new(0.92, 0, 0, 22), 8)

	local bagSortLbl = Instance.new("TextLabel")
	bagSortLbl.Position = UDim2.new(0.86, 6, 0, 56)
	bagSortLbl.Size = UDim2.fromOffset(106, 20)
	bagSortLbl.BackgroundTransparency = 1
	bagSortLbl.FontFace = FONT_SERIF_BOLD
	bagSortLbl.TextSize = 14
	bagSortLbl.TextColor3 = COLORS.TextMain
	bagSortLbl.Text = "Sort By"
	bagSortLbl.ZIndex = 6
	bagSortLbl.Parent = bagWin
	addTextStroke(bagSortLbl, 1.5)

	local bagSortKeyBtn = makePilgrammedButton(bagWin, "BagSortKey", UDim2.fromOffset(104, 30), COLORS.CardBg, "Name", 14, 6)
	bagSortKeyBtn.Position = UDim2.new(0.86, 6, 0, 80)

	local bagSortDirBtn = makePilgrammedButton(bagWin, "BagSortDir", UDim2.fromOffset(104, 30), COLORS.CardBg, "Ascending", 13, 6)
	bagSortDirBtn.Position = UDim2.new(0.86, 6, 0, 118)

	local bagSearchBox = Instance.new("TextBox")
	bagSearchBox.Name = "BagSearchBox"
	bagSearchBox.Position = UDim2.new(0.86, 4, 0, 158)
	bagSearchBox.Size = UDim2.fromOffset(108, 32)
	bagSearchBox.BackgroundColor3 = COLORS.SearchBg
	bagSearchBox.BorderSizePixel = 0
	bagSearchBox.ClearTextOnFocus = false
	bagSearchBox.FontFace = FONT_SERIF_REG
	bagSearchBox.TextSize = 14
	bagSearchBox.TextColor3 = COLORS.TextMain
	bagSearchBox.PlaceholderColor3 = Color3.fromRGB(162, 166, 178)
	bagSearchBox.PlaceholderText = "Search"
	bagSearchBox.Text = ""
	bagSearchBox.ZIndex = 6
	bagSearchBox.Parent = bagWin
	local bsRim = Instance.new("UIStroke")
	bsRim.Color = Color3.fromRGB(78, 82, 92)
	bsRim.Thickness = 1.2
	bsRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bsRim.Parent = bagSearchBox

	-- Left 5-column scrollable grid
	local bagScroll = Instance.new("ScrollingFrame")
	bagScroll.Name = "MaterialsGridScroll"
	bagScroll.Position = UDim2.fromOffset(24, 74)
	bagScroll.Size = UDim2.new(0.56, 0, 1, -96)
	bagScroll.BackgroundTransparency = 1
	bagScroll.BorderSizePixel = 0
	bagScroll.ScrollBarThickness = 6
	bagScroll.ScrollBarImageColor3 = COLORS.BorderWhite
	bagScroll.CanvasSize = UDim2.fromOffset(0, 0)
	bagScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bagScroll.ZIndex = 5
	bagScroll.Parent = bagWin

	local bagGridPad = Instance.new("UIPadding")
	bagGridPad.PaddingTop = UDim.new(0, 4)
	bagGridPad.PaddingBottom = UDim.new(0, 10)
	bagGridPad.PaddingLeft = UDim.new(0, 4)
	bagGridPad.PaddingRight = UDim.new(0, 10)
	bagGridPad.Parent = bagScroll

	local bagGridLayout = Instance.new("UIGridLayout")
	bagGridLayout.CellSize = UDim2.fromOffset(92, 92)
	bagGridLayout.CellPadding = UDim2.fromOffset(8, 8)
	bagGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bagGridLayout.Parent = bagScroll

	-- Crisp white vertical divider separating grid (left) and item details (right)
	local bagVLine = Instance.new("Frame")
	bagVLine.Name = "VerticalDivider"
	bagVLine.Position = UDim2.new(0.585, 6, 0, 74)
	bagVLine.Size = UDim2.new(0, 2, 1, -96)
	bagVLine.BackgroundColor3 = COLORS.BorderWhite
	bagVLine.BorderSizePixel = 0
	bagVLine.ZIndex = 6
	bagVLine.Parent = bagWin

	-- Right detail pane (Title, Description, Sub-note, Action button, Shortcut to [E] Weapons Backpack)
	local bagDetailPane = Instance.new("Frame")
	bagDetailPane.Name = "ItemDetailPane"
	bagDetailPane.Position = UDim2.new(0.60, 4, 0, 74)
	bagDetailPane.Size = UDim2.new(0.255, 0, 1, -96)
	bagDetailPane.BackgroundTransparency = 1
	bagDetailPane.ZIndex = 6
	bagDetailPane.Parent = bagWin

	local detailTitle = Instance.new("TextLabel")
	detailTitle.Name = "DetailTitle"
	detailTitle.Position = UDim2.fromOffset(4, 6)
	detailTitle.Size = UDim2.new(1, -8, 0, 42)
	detailTitle.BackgroundTransparency = 1
	detailTitle.FontFace = FONT_SERIF_BOLD
	detailTitle.TextSize = 32
	detailTitle.TextWrapped = true
	detailTitle.TextColor3 = COLORS.TextMain
	detailTitle.Text = "Apple"
	detailTitle.ZIndex = 6
	detailTitle.Parent = bagDetailPane
	addTextStroke(detailTitle, 2.2)

	local detailDesc = Instance.new("TextLabel")
	detailDesc.Name = "DetailDesc"
	detailDesc.Position = UDim2.fromOffset(6, 56)
	detailDesc.Size = UDim2.new(1, -12, 0, 118)
	detailDesc.BackgroundTransparency = 1
	detailDesc.FontFace = FONT_SERIF_REG
	detailDesc.TextSize = 16
	detailDesc.TextWrapped = true
	detailDesc.TextXAlignment = Enum.TextXAlignment.Left
	detailDesc.TextYAlignment = Enum.TextYAlignment.Top
	detailDesc.TextColor3 = COLORS.TextMain
	detailDesc.Text = "An apple a day."
	detailDesc.ZIndex = 6
	detailDesc.Parent = bagDetailPane
	addTextStroke(detailDesc, 1.4)

	local detailSub = Instance.new("TextLabel")
	detailSub.Name = "DetailSub"
	detailSub.Position = UDim2.fromOffset(6, 184)
	detailSub.Size = UDim2.new(1, -12, 0, 62)
	detailSub.BackgroundTransparency = 1
	detailSub.FontFace = FONT_SANS_BOLD
	detailSub.TextSize = 13
	detailSub.TextWrapped = true
	detailSub.TextXAlignment = Enum.TextXAlignment.Left
	detailSub.TextYAlignment = Enum.TextYAlignment.Top
	detailSub.TextColor3 = Color3.fromRGB(224, 228, 236)
	detailSub.Text = ""
	detailSub.ZIndex = 6
	detailSub.Parent = bagDetailPane
	addTextStroke(detailSub, 1.2)

	local detailActionBtn = makePilgrammedButton(bagDetailPane, "DetailActionBtn", UDim2.new(1, -12, 0, 38), Color3.fromRGB(168, 48, 52), "Eat Apple (+20 HP)", 15, 7)
	detailActionBtn.Position = UDim2.new(0, 6, 1, -94)
	detailActionBtn.Visible = false
	local currentDetailAction: (() -> ())? = nil
	detailActionBtn.Activated:Connect(function()
		if currentDetailAction then
			currentDetailAction()
		end
	end)

	local switchToBackpackBtn = makePilgrammedButton(bagDetailPane, "OpenWeaponsBackpackBtn", UDim2.new(1, -12, 0, 36), COLORS.SortTeal, "Weapons Backpack [E]", 14, 7)
	switchToBackpackBtn.Position = UDim2.new(0, 6, 1, -46)

	-- ================================================================ 2B. SCREEN B: [E]-Key Weapons Backpack (Screenshot 2)
	local wepWin = Instance.new("Frame")
	wepWin.Name = "WeaponsBackpackWindow"
	wepWin.AnchorPoint = Vector2.new(0.5, 0.5)
	wepWin.Position = UDim2.fromScale(0.5, 0.52)
	wepWin.Size = UDim2.fromOffset(960, 520)
	wepWin.BackgroundTransparency = 1
	wepWin.Visible = false
	wepWin.ZIndex = 2
	wepWin.Parent = backdrop

	local wepScale = Instance.new("UIScale")
	wepScale.Scale = 1
	wepScale.Parent = wepWin

	buildInkCloudBackdrop(wepWin, COLORS.CloudDeep, 0.22, 2, false)

	-- Top bar: Sort By + [New] (teal) + [Descending] (indigo) | "Backpack" | [Search] + red X
	local wepSortLbl = Instance.new("TextLabel")
	wepSortLbl.Position = UDim2.fromOffset(118, 18)
	wepSortLbl.Size = UDim2.fromOffset(66, 26)
	wepSortLbl.BackgroundTransparency = 1
	wepSortLbl.FontFace = FONT_SERIF_BOLD
	wepSortLbl.TextSize = 15
	wepSortLbl.TextColor3 = COLORS.TextMain
	wepSortLbl.Text = "Sort By"
	wepSortLbl.ZIndex = 6
	wepSortLbl.Parent = wepWin
	addTextStroke(wepSortLbl, 1.6)

	local wepSortKeyBtn = makePilgrammedButton(wepWin, "WepSortKey", UDim2.fromOffset(92, 34), COLORS.SortTeal, "New", 15, 6)
	wepSortKeyBtn.Position = UDim2.fromOffset(188, 14)

	local wepSortDirBtn = makePilgrammedButton(wepWin, "WepSortDir", UDim2.fromOffset(96, 34), COLORS.SortIndigo, "Descending", 13, 6)
	wepSortDirBtn.Position = UDim2.fromOffset(288, 14)

	local wepTitle = Instance.new("TextLabel")
	wepTitle.Name = "BackpackTitle"
	wepTitle.AnchorPoint = Vector2.new(0.5, 0)
	wepTitle.Position = UDim2.new(0.52, 0, 0, 10)
	wepTitle.Size = UDim2.fromOffset(240, 42)
	wepTitle.BackgroundTransparency = 1
	wepTitle.FontFace = FONT_SERIF_BOLD
	wepTitle.TextSize = 32
	wepTitle.TextColor3 = COLORS.TextMain
	wepTitle.Text = "Backpack"
	wepTitle.ZIndex = 6
	wepTitle.Parent = wepWin
	addTextStroke(wepTitle, 2.4)

	local wepSearchBox = Instance.new("TextBox")
	wepSearchBox.Name = "WepSearchBox"
	wepSearchBox.AnchorPoint = Vector2.new(1, 0)
	wepSearchBox.Position = UDim2.new(1, -66, 0, 14)
	wepSearchBox.Size = UDim2.fromOffset(188, 34)
	wepSearchBox.BackgroundColor3 = COLORS.SearchBg
	wepSearchBox.BorderSizePixel = 0
	wepSearchBox.ClearTextOnFocus = false
	wepSearchBox.FontFace = FONT_SERIF_REG
	wepSearchBox.TextSize = 15
	wepSearchBox.TextColor3 = COLORS.TextMain
	wepSearchBox.PlaceholderColor3 = Color3.fromRGB(162, 166, 178)
	wepSearchBox.PlaceholderText = "Search"
	wepSearchBox.Text = ""
	wepSearchBox.ZIndex = 6
	wepSearchBox.Parent = wepWin
	local wsRim = Instance.new("UIStroke")
	wsRim.Color = Color3.fromRGB(76, 80, 92)
	wsRim.Thickness = 1.2
	wsRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	wsRim.Parent = wepSearchBox

	local wepCloseBtn = makeRedCloseButton(wepWin, UDim2.new(1, -24, 0, 30), 8)

	-- Left vertical sidebar buttons (exact Screenshot 2 placement: Unlocked + View Loadout)
	local lockModeBtn = makePilgrammedButton(wepWin, "UnlockedToggleBtn", UDim2.fromOffset(92, 36), COLORS.LockMaroon, "Unlocked", 14, 6)
	lockModeBtn.Position = UDim2.fromOffset(14, 64)

	local viewLoadoutBtn = makePilgrammedButton(wepWin, "ViewLoadoutBtn", UDim2.fromOffset(92, 36), COLORS.LoadoutOlive, "View Loadout", 12, 6)
	viewLoadoutBtn.Position = UDim2.fromOffset(14, 114)

	local openBagShortcutBtn = makePilgrammedButton(wepWin, "MaterialsBagBtn", UDim2.fromOffset(92, 36), COLORS.TabMaterialsOff, "Materials", 13, 6)
	openBagShortcutBtn.Position = UDim2.fromOffset(14, 164)

	-- Collapsible Loadout Drawer (shown when View Loadout is toggled ON!)
	local loadoutDrawer = Instance.new("Frame")
	loadoutDrawer.Name = "LoadoutDrawer"
	loadoutDrawer.Position = UDim2.fromOffset(118, 62)
	loadoutDrawer.Size = UDim2.new(1, -138, 0, 86)
	loadoutDrawer.BackgroundColor3 = Color3.fromRGB(16, 17, 22)
	loadoutDrawer.BorderSizePixel = 0
	loadoutDrawer.Visible = false
	loadoutDrawer.ZIndex = 6
	loadoutDrawer.Parent = wepWin
	local ldRim = Instance.new("UIStroke")
	ldRim.Color = COLORS.BorderWhite
	ldRim.Thickness = 1.6
	ldRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ldRim.Parent = loadoutDrawer

	local loadoutSlotsRow = Instance.new("Frame")
	loadoutSlotsRow.Position = UDim2.fromOffset(8, 6)
	loadoutSlotsRow.Size = UDim2.new(1, -16, 0, 50)
	loadoutSlotsRow.BackgroundTransparency = 1
	loadoutSlotsRow.ZIndex = 7
	loadoutSlotsRow.Parent = loadoutDrawer
	local lsLayout = Instance.new("UIListLayout")
	lsLayout.FillDirection = Enum.FillDirection.Horizontal
	lsLayout.Padding = UDim.new(0, 8)
	lsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	lsLayout.Parent = loadoutSlotsRow

	local loadoutStatLine = Instance.new("TextLabel")
	loadoutStatLine.Position = UDim2.fromOffset(10, 60)
	loadoutStatLine.Size = UDim2.new(1, -20, 0, 22)
	loadoutStatLine.BackgroundTransparency = 1
	loadoutStatLine.FontFace = FONT_SANS_BOLD
	loadoutStatLine.TextSize = 12
	loadoutStatLine.TextXAlignment = Enum.TextXAlignment.Left
	loadoutStatLine.TextColor3 = COLORS.TextMain
	loadoutStatLine.Text = ""
	loadoutStatLine.ZIndex = 7
	loadoutStatLine.Parent = loadoutDrawer

	-- Main 8-column scrollable weapon card grid
	local wepScroll = Instance.new("ScrollingFrame")
	wepScroll.Name = "BackpackGridScroll"
	wepScroll.Position = UDim2.fromOffset(118, 62)
	wepScroll.Size = UDim2.new(1, -136, 1, -86)
	wepScroll.BackgroundTransparency = 1
	wepScroll.BorderSizePixel = 0
	wepScroll.ScrollBarThickness = 7
	wepScroll.ScrollBarImageColor3 = COLORS.BorderWhite
	wepScroll.CanvasSize = UDim2.fromOffset(0, 0)
	wepScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	wepScroll.ZIndex = 5
	wepScroll.Parent = wepWin

	local wepGridPad = Instance.new("UIPadding")
	wepGridPad.PaddingTop = UDim.new(0, 4)
	wepGridPad.PaddingBottom = UDim.new(0, 12)
	wepGridPad.PaddingLeft = UDim.new(0, 4)
	wepGridPad.PaddingRight = UDim.new(0, 10)
	wepGridPad.Parent = wepScroll

	local wepGridLayout = Instance.new("UIGridLayout")
	wepGridLayout.CellSize = UDim2.fromOffset(92, 92)
	wepGridLayout.CellPadding = UDim2.fromOffset(9, 9)
	wepGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	wepGridLayout.Parent = wepScroll

	-- Subtle hint footer inside Backpack
	local wepHintFooter = Instance.new("TextLabel")
	wepHintFooter.AnchorPoint = Vector2.new(0, 1)
	wepHintFooter.Position = UDim2.new(0, 120, 1, -4)
	wepHintFooter.Size = UDim2.new(1, -140, 0, 20)
	wepHintFooter.BackgroundTransparency = 1
	wepHintFooter.FontFace = FONT_SANS_REG
	wepHintFooter.TextSize = 12
	wepHintFooter.TextXAlignment = Enum.TextXAlignment.Left
	wepHintFooter.TextColor3 = COLORS.TextMuted
	wepHintFooter.Text = "Hover any weapon to inspect stats & lore  •  Click to equip/unequip  •  Press [E] or [Esc] to close"
	wepHintFooter.ZIndex = 6
	wepHintFooter.Parent = wepWin
	addTextStroke(wepHintFooter, 1.1)

	-- ================================================================ 3. Render Materials & Key Items Bag
	local function clearGridChildren(container: Instance)
		for _, ch in container:GetChildren() do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
	end

	local function buildBagEntries(): { BagItemEntry }
		local items: { BagItemEntry } = {}
		local wood = (LocalPlayer:GetAttribute("Mat_Wood") :: number?) or 0
		local apples = (LocalPlayer:GetAttribute("Mat_Apple") :: number?) or 0
		local mats = slotState.materials :: { wood: number?, apple: number? }?
		if mats then
			if typeof(mats.wood) == "number" then
				wood = mats.wood
			end
			if typeof(mats.apple) == "number" then
				apples = mats.apple
			end
		end
		local potions = getSlotNumber("potions", "Potions", 0)

		if bagTab == "Materials" then
			table.insert(items, {
				id = "apple",
				name = "Apple",
				count = math.floor(apples),
				tier = 1,
				color = Color3.fromRGB(248, 244, 240),
				iconChar = "●",
				iconTint = Color3.fromRGB(196, 48, 52),
				description = "An apple a day.",
				subNote = string.format("Restores +20 HP (Press [G] anytime)\nSell value: 4G at Blacksmith  •  Owned: x%d", math.floor(apples)),
				actionLabel = if apples > 0 then "Eat Apple (+20 HP)" else nil,
				onAction = if apples > 0
					then function()
						shopAction:FireServer("EatApple", "apple")
					end
					else nil,
			})
			table.insert(items, {
				id = "wood",
				name = "Oak Wood",
				count = math.floor(wood),
				tier = 1,
				color = Color3.fromRGB(224, 184, 128),
				iconChar = "▮",
				iconTint = Color3.fromRGB(142, 92, 52),
				description = "Sturdy timber harvested from The Prairie trees.",
				subNote = string.format("Sell value: 5G per log at Blacksmith\nChop trees outside town to gather more  •  Owned: x%d", math.floor(wood)),
			})
			table.insert(items, {
				id = "health_potion",
				name = "Health Potion",
				count = math.floor(potions),
				tier = 2,
				color = Color3.fromRGB(255, 134, 144),
				iconChar = "✦",
				iconTint = Color3.fromRGB(214, 44, 62),
				description = "A crimson herbal brew that mends wounds in battle.",
				subNote = string.format("Restores +%d HP (%.0fs cooldown)\nBuy refills from the Blacksmith  •  Owned: x%d", CombatConfig.HealthPotionHeal, CombatConfig.HealthPotionCooldown, math.floor(potions)),
				actionLabel = if potions > 0 then "Equip Health Potion" else nil,
				onAction = if potions > 0
					then function()
						local idx = table.find(hotbarSlots, CombatConfig.HealthPotionId)
						if idx then
							combatAction:FireServer("ToggleSlot", idx)
						end
					end
					else nil,
			})
		else
			-- Key Items tab
			local unlockedMirrors = (slotState.unlockedMirrors :: { [string]: boolean }?) or {}
			local mirrorCount = 0
			for _ in unlockedMirrors do
				mirrorCount += 1
			end
			local totalMirrors = 0
			for _ in WorldZones.Mirrors do
				totalMirrors += 1
			end

			table.insert(items, {
				id = "pocket_mirror",
				name = "Waystone Mirror",
				count = 1,
				tier = 3,
				color = Color3.fromRGB(154, 232, 255),
				iconChar = "◈",
				iconTint = Color3.fromRGB(96, 198, 244),
				description = "A shimmering shard attuned to Warp Mirrors across the realm.",
				subNote = string.format("Mirrors discovered: %d / %d\nInteract with any standing Mirror to fast travel.", mirrorCount, math.max(1, totalMirrors)),
			})
			table.insert(items, {
				id = "realm_atlas",
				name = "Realm Atlas",
				count = 1,
				tier = 2,
				color = Color3.fromRGB(246, 224, 152),
				iconChar = "❖",
				iconTint = Color3.fromRGB(186, 152, 84),
				description = "Hand-inked chart of Echoing Grotto, Havenbrook, The Prairie, Big Bay, The Forest, and Desert.",
				subNote = "Open the Map icon on the right utility rail to view your live position.",
			})
			table.insert(items, {
				id = "soul_codex",
				name = "Adventurer's Book",
				count = 1,
				tier = 2,
				color = Color3.fromRGB(172, 240, 178),
				iconChar = "■",
				iconTint = Color3.fromRGB(92, 168, 108),
				description = "Records your character attributes, Skill Points, quests, and combat mastery.",
				subNote = string.format("Current Level: %d  •  Gold: %dG", getSlotNumber("level", "Level", 1), math.floor(getSlotNumber("gold", "Gold", 0))),
			})
		end

		-- Filter by search query
		local q = string.lower(string.gsub(bagSearchText, "^%s*(.-)%s*$", "%1"))
		if q ~= "" then
			local filtered: { BagItemEntry } = {}
			for _, it in items do
				if string.find(string.lower(it.name), q, 1, true) or string.find(string.lower(it.description), q, 1, true) then
					table.insert(filtered, it)
				end
			end
			items = filtered
		end

		-- Sort stably (strict weak ordering: cmp(x, x) is always false!)
		table.sort(items, function(a, b)
			if bagSortKey == "Count" and a.count ~= b.count then
				return if bagDescending then (a.count > b.count) else (a.count < b.count)
			elseif bagSortKey == "Tier" and a.tier ~= b.tier then
				return if bagDescending then (a.tier > b.tier) else (a.tier < b.tier)
			end
			if a.name ~= b.name then
				return if bagDescending then (a.name > b.name) else (a.name < b.name)
			end
			return a.id < b.id
		end)

		return items
	end

	local function renderMaterialsBag()
		hideTooltip()
		clearGridChildren(bagScroll)

		local isMat = (bagTab == "Materials")
		bagTitle.Text = if isMat then "Materials" else "Key Items"
		tabMaterialsBtn.BackgroundColor3 = if isMat then COLORS.TabMaterialsOn else COLORS.TabMaterialsOff
		tabKeyItemsBtn.BackgroundColor3 = if isMat then COLORS.TabKeyOff else COLORS.TabKeyOn
		bagSortKeyBtn.Text = bagSortKey
		bagSortDirBtn.Text = if bagDescending then "Descending" else "Ascending"

		local entries = buildBagEntries()
		local selectedEntry: BagItemEntry? = nil
		for _, it in entries do
			if it.id == selectedBagItemId then
				selectedEntry = it
				break
			end
		end
		if not selectedEntry and #entries > 0 then
			selectedEntry = entries[1]
			selectedBagItemId = entries[1].id
		end

		local popIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local popOut = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		for idx, item in entries do
			local isSel = (selectedEntry ~= nil and selectedEntry.id == item.id)
			local card, rim, sc = makeItemSquareCard(bagScroll, "BagItem_" .. item.id, idx, 6)
			card.BackgroundColor3 = if isSel then COLORS.CardSelected else COLORS.CardBg
			rim.Color = if isSel then COLORS.BorderGold else COLORS.BorderWhite

			-- Subtle centered vector silhouette icon behind text (like Pilgrammed Materials icons!)
			renderBagVectorIcon(card, item.id, item.iconTint, item.count > 0)

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Position = UDim2.fromOffset(4, 12)
			nameLbl.Size = UDim2.new(1, -8, 0, 44)
			nameLbl.BackgroundTransparency = 1
			nameLbl.FontFace = FONT_SERIF_BOLD
			nameLbl.TextSize = 14
			nameLbl.TextWrapped = true
			nameLbl.TextColor3 = if item.count > 0 then item.color else COLORS.TextMuted
			nameLbl.Text = item.name
			nameLbl.Active = false
			nameLbl.ZIndex = 8
			nameLbl.Parent = card
			addTextStroke(nameLbl, 1.5)

			local qtyLbl = Instance.new("TextLabel")
			qtyLbl.AnchorPoint = Vector2.new(0.5, 1)
			qtyLbl.Position = UDim2.new(0.5, 0, 1, -10)
			qtyLbl.Size = UDim2.new(1, -8, 0, 20)
			qtyLbl.BackgroundTransparency = 1
			qtyLbl.FontFace = FONT_SERIF_REG
			qtyLbl.TextSize = 14
			qtyLbl.TextColor3 = if item.count > 0 then Color3.fromRGB(218, 220, 228) else Color3.fromRGB(132, 136, 148)
			qtyLbl.Text = "x" .. tostring(item.count)
			qtyLbl.Active = false
			qtyLbl.ZIndex = 8
			qtyLbl.Parent = card
			addTextStroke(qtyLbl, 1.3)

			card.MouseEnter:Connect(function()
				if not isSel then
					card.BackgroundColor3 = COLORS.CardHover
				end
				if not GuiService.ReducedMotionEnabled then
					TweenService:Create(sc, popIn, { Scale = 1.04 }):Play()
				end
			end)
			card.MouseLeave:Connect(function()
				card.BackgroundColor3 = if isSel then COLORS.CardSelected else COLORS.CardBg
				if not GuiService.ReducedMotionEnabled then
					TweenService:Create(sc, popOut, { Scale = 1.0 }):Play()
				end
			end)
			card.Activated:Connect(function()
				selectedBagItemId = item.id
				renderMaterialsBag()
			end)
		end

		if selectedEntry then
			detailTitle.Text = selectedEntry.name
			detailTitle.TextColor3 = selectedEntry.color
			detailDesc.Text = selectedEntry.description
			detailSub.Text = selectedEntry.subNote
			if selectedEntry.actionLabel and selectedEntry.onAction then
				detailActionBtn.Visible = true
				detailActionBtn.Text = selectedEntry.actionLabel
				currentDetailAction = selectedEntry.onAction
			else
				detailActionBtn.Visible = false
				currentDetailAction = nil
			end
		else
			detailTitle.Text = "No Items"
			detailTitle.TextColor3 = COLORS.TextMuted
			detailDesc.Text = "No matching items found."
			detailSub.Text = ""
			detailActionBtn.Visible = false
			currentDetailAction = nil
		end
	end

	-- ================================================================ 4. Render [E]-Key Weapons Backpack (Screenshot 2)
	local function collectOwnedWeapons(): { string }
		local list: { string } = {}
		local seen: { [string]: boolean } = {}
		local function addId(wid: unknown)
			if typeof(wid) == "string" and wid ~= "" and not seen[wid] and WeaponCatalog.Get(wid) then
				seen[wid] = true
				table.insert(list, wid)
			end
		end
		-- Prioritize live hotbar slots so slot numbers match CombatService 1:1
		for _, wid in hotbarSlots do
			addId(wid)
		end
		for i = 1, CombatConfig.HotbarSlotCount do
			addId(LocalPlayer:GetAttribute("SlotWeapon" .. tostring(i)))
		end
		if typeof(slotState.ownedWeapons) == "table" then
			for _, wid in slotState.ownedWeapons :: { string } do
				addId(wid)
			end
		end
		if #list == 0 then
			for _, wid in { "OldSword", "HealthPotion", "MagicBranch" } do
				addId(wid)
			end
		end
		return list
	end

	local function renderLoadoutDrawer(stats: StatFormula.FinalStats)
		clearGridChildren(loadoutSlotsRow)
		local eq = (slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?)
			or { helmet = nil, armor = nil, accessories = {} }
		local acc = eq.accessories or {}
		local slots: { { label: string, itemId: string? } } = {
			{ label = "Helmet", itemId = eq.helmet },
			{ label = "Armor", itemId = eq.armor },
			{ label = "Acc 1", itemId = acc["1"] },
			{ label = "Acc 2", itemId = acc["2"] },
			{ label = "Acc 3", itemId = acc["3"] },
		}

		for idx, sd in slots do
			local gd = if sd.itemId then EquipmentCatalog.Get(sd.itemId) else nil
			local b = Instance.new("TextButton")
			b.Name = "LoadoutSlot_" .. tostring(idx)
			b.LayoutOrder = idx
			b.Size = UDim2.fromOffset(152, 46)
			b.BackgroundColor3 = if gd then Color3.fromRGB(32, 42, 56) else COLORS.CardBg
			b.BorderSizePixel = 0
			b.AutoButtonColor = false
			b.FontFace = FONT_SERIF_BOLD
			b.TextSize = 12
			b.TextWrapped = true
			b.TextColor3 = if gd then gd.rarityColor else COLORS.TextMuted
			b.Text = sd.label .. "\n" .. (if gd then gd.name else "(Empty)")
			b.ZIndex = 7
			b.Parent = loadoutSlotsRow
			local rim = Instance.new("UIStroke")
			rim.Color = if gd then gd.rarityColor else Color3.fromRGB(92, 96, 110)
			rim.Thickness = 1.4
			rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			rim.Parent = b
			if gd then
				local gid = gd.id
				b.MouseEnter:Connect(function()
					showGearTooltip(gid)
				end)
				b.MouseLeave:Connect(hideTooltip)
				b.Activated:Connect(function()
					showGearTooltip(gid)
				end)
			end
		end

		loadoutStatLine.Text = string.format(
			"HP %d   |   Mana %d   |   STR %d (+%d%%)   |   INT %d (+%d%%)   |   DEX %d (+%d%% Spd)   |   DEF %d (%d%% DR)   |   Crit %d%%",
			stats.maxHealth,
			stats.maxMana,
			stats.strength,
			math.floor((stats.meleeDamageMult - 1) * 100 + 0.5),
			stats.intellect,
			math.floor((stats.magicDamageMult - 1) * 100 + 0.5),
			stats.dexterity,
			math.floor(stats.swingSpeedBonus * 100 + 0.5),
			stats.defense,
			math.floor(stats.damageReduction * 100 + 0.5),
			math.floor(stats.critChance * 100 + 0.5)
		)
	end

	local function renderWeaponBackpack()
		hideTooltip()
		clearGridChildren(wepScroll)

		wepSortKeyBtn.Text = wepSortKey
		wepSortDirBtn.Text = if wepDescending then "Descending" else "Ascending"
		lockModeBtn.Text = if lockModeEnabled then "Locking" else "Unlocked"
		lockModeBtn.BackgroundColor3 = if lockModeEnabled then COLORS.LockActive else COLORS.LockMaroon
		viewLoadoutBtn.BackgroundColor3 = if showLoadoutDrawer then COLORS.LoadoutActive else COLORS.LoadoutOlive

		local stats = computeLivePlayerStats()
		loadoutDrawer.Visible = showLoadoutDrawer
		if showLoadoutDrawer then
			renderLoadoutDrawer(stats)
			wepScroll.Position = UDim2.fromOffset(118, 156)
			wepScroll.Size = UDim2.new(1, -136, 1, -180)
		else
			wepScroll.Position = UDim2.fromOffset(118, 62)
			wepScroll.Size = UDim2.new(1, -136, 1, -86)
		end

		local char = LocalPlayer.Character
		local equippedWepId = if char then ((char:GetAttribute(CombatConfig.AttrEquippedWeapon) :: string?) or "") else ""
		local ownedWeapons = collectOwnedWeapons()
		local entries: { WeaponCardEntry } = {}
		local orderCounter = 0

		for idx, wid in ownedWeapons do
			local spec = WeaponCatalog.Get(wid)
			if not spec then
				continue
			end
			orderCounter += 1
			local effDmg = computeWeaponNumbers(spec, stats)
			table.insert(entries, {
				kind = "Weapon",
				id = wid,
				name = spec.displayName,
				rarityColor = spec.rarityColor,
				tier = spec.rarityTier,
				damageValue = effDmg,
				orderIndex = orderCounter,
				slotIndex = idx,
				equipped = (wid == equippedWepId),
				subtitleTag = spec.classLabel,
			})
		end

		-- Also include owned Equipment so players can hover & inspect all owned gear from Backpack
		local ownedGear = (slotState.ownedGear :: { [string]: boolean }?) or {}
		local eqLoadout = (slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?)
			or { helmet = nil, armor = nil, accessories = {} }
		local eqGearMap: { [string]: boolean } = {}
		if eqLoadout.helmet then
			eqGearMap[eqLoadout.helmet] = true
		end
		if eqLoadout.armor then
			eqGearMap[eqLoadout.armor] = true
		end
		if eqLoadout.accessories then
			for _, aid in eqLoadout.accessories do
				eqGearMap[aid] = true
			end
		end
		for _, gid in EquipmentCatalog.OrderedIds do
			if ownedGear[gid] then
				local gd = EquipmentCatalog.Get(gid)
				if gd then
					orderCounter += 1
					table.insert(entries, {
						kind = "Gear",
						id = gid,
						name = gd.name,
						rarityColor = gd.rarityColor,
						tier = gd.rarityTier,
						damageValue = (gd.stats.defense or 0) + (gd.stats.strength or 0) + (gd.stats.intellect or 0),
						orderIndex = orderCounter,
						slotIndex = nil,
						equipped = eqGearMap[gid] == true,
						subtitleTag = gd.slot,
					})
				end
			end
		end

		-- Search filter
		local q = string.lower(string.gsub(wepSearchText, "^%s*(.-)%s*$", "%1"))
		if q ~= "" then
			local filtered: { WeaponCardEntry } = {}
			for _, e in entries do
				if string.find(string.lower(e.name), q, 1, true) or string.find(string.lower(e.subtitleTag), q, 1, true) then
					table.insert(filtered, e)
				end
			end
			entries = filtered
		end

		-- Sort stably (strict weak ordering: cmp(x, x) is always false!)
		table.sort(entries, function(a, b)
			if wepSortKey == "Name" then
				if a.name ~= b.name then
					return if wepDescending then (a.name > b.name) else (a.name < b.name)
				end
			elseif wepSortKey == "Tier" then
				if a.tier ~= b.tier then
					return if wepDescending then (a.tier > b.tier) else (a.tier < b.tier)
				end
				if a.name ~= b.name then
					return a.name < b.name
				end
			elseif wepSortKey == "Damage" then
				if a.damageValue ~= b.damageValue then
					return if wepDescending then (a.damageValue > b.damageValue) else (a.damageValue < b.damageValue)
				end
				if a.name ~= b.name then
					return a.name < b.name
				end
			else
				if a.orderIndex ~= b.orderIndex then
					return if wepDescending then (a.orderIndex > b.orderIndex) else (a.orderIndex < b.orderIndex)
				end
			end
			return a.id < b.id
		end)

		local popIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local popOut = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		for idx, entry in entries do
			local card, rim, sc = makeItemSquareCard(wepScroll, "BP_" .. entry.id, idx, 6)
			local isLocked = lockedWeapons[entry.id] == true
			card.BackgroundColor3 = if entry.equipped then COLORS.CardSelected else COLORS.CardBg
			rim.Color = if entry.equipped then COLORS.BorderWhite else COLORS.BorderWhite

			-- Centered rarity-colored serif weapon name (exact Screenshot 2 typography!)
			local nameLbl = Instance.new("TextLabel")
			nameLbl.AnchorPoint = Vector2.new(0.5, 0.5)
			nameLbl.Position = UDim2.fromScale(0.5, 0.5)
			nameLbl.Size = UDim2.new(1, -10, 1, -18)
			nameLbl.BackgroundTransparency = 1
			nameLbl.FontFace = FONT_SERIF_BOLD
			nameLbl.TextSize = 15
			nameLbl.TextWrapped = true
			nameLbl.TextColor3 = entry.rarityColor
			nameLbl.Text = entry.name
			nameLbl.Active = false
			nameLbl.ZIndex = 8
			nameLbl.Parent = card
			addTextStroke(nameLbl, 1.6)

			-- Cyan diamond badge in top-right when equipped (exact Screenshot 2 diamond!)
			if entry.equipped then
				local diamond = Instance.new("Frame")
				diamond.Name = "EquippedDiamond"
				diamond.AnchorPoint = Vector2.new(0.5, 0.5)
				diamond.Position = UDim2.new(1, -11, 0, 11)
				diamond.Size = UDim2.fromOffset(9, 9)
				diamond.Rotation = 45
				diamond.BackgroundColor3 = COLORS.EquipDiamond
				diamond.BorderSizePixel = 0
				diamond.Active = false
				diamond.ZIndex = 9
				diamond.Parent = card
				local dRim = Instance.new("UIStroke")
				dRim.Color = COLORS.BorderBlack
				dRim.Thickness = 1.2
				dRim.Parent = diamond
			end

			-- Bottom-left subtle hotbar slot number or Gear tag
			local cornerLbl = Instance.new("TextLabel")
			cornerLbl.AnchorPoint = Vector2.new(0, 1)
			cornerLbl.Position = UDim2.new(0, 5, 1, -3)
			cornerLbl.Size = UDim2.fromOffset(54, 14)
			cornerLbl.BackgroundTransparency = 1
			cornerLbl.FontFace = FONT_SANS_BOLD
			cornerLbl.TextSize = 11
			cornerLbl.TextXAlignment = Enum.TextXAlignment.Left
			cornerLbl.TextColor3 = Color3.fromRGB(162, 168, 184)
			cornerLbl.Text = if entry.slotIndex then ("[" .. tostring(entry.slotIndex) .. "]") else entry.subtitleTag
			cornerLbl.Active = false
			cornerLbl.ZIndex = 8
			cornerLbl.Parent = card

			-- Lock indicator badge (top-left)
			if isLocked then
				local lockTag = Instance.new("TextLabel")
				lockTag.Position = UDim2.fromOffset(4, 3)
				lockTag.Size = UDim2.fromOffset(36, 14)
				lockTag.BackgroundTransparency = 1
				lockTag.FontFace = FONT_SANS_BOLD
				lockTag.TextSize = 10
				lockTag.TextXAlignment = Enum.TextXAlignment.Left
				lockTag.TextColor3 = COLORS.BorderGold
				lockTag.Text = "LOCK"
				lockTag.Active = false
				lockTag.ZIndex = 9
				lockTag.Parent = card
			end

			-- Hover -> Floating Black Ink Pilgrammed Weapon / Gear Tooltip (Screenshot 3!)
			card.MouseEnter:Connect(function()
				card.BackgroundColor3 = COLORS.CardHover
				rim.Color = COLORS.BorderGold
				if not GuiService.ReducedMotionEnabled then
					TweenService:Create(sc, popIn, { Scale = 1.05 }):Play()
				end
				if entry.kind == "Weapon" then
					showWeaponTooltip(entry.id)
				else
					showGearTooltip(entry.id)
				end
			end)
			card.MouseLeave:Connect(function()
				card.BackgroundColor3 = if entry.equipped then COLORS.CardSelected else COLORS.CardBg
				rim.Color = COLORS.BorderWhite
				if not GuiService.ReducedMotionEnabled then
					TweenService:Create(sc, popOut, { Scale = 1.0 }):Play()
				end
				hideTooltip()
			end)

			card.Activated:Connect(function()
				if lockModeEnabled then
					lockedWeapons[entry.id] = not lockedWeapons[entry.id]
					renderWeaponBackpack()
					return
				end
				if entry.kind == "Weapon" and entry.slotIndex then
					combatAction:FireServer("ToggleSlot", entry.slotIndex)
					if UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
						showWeaponTooltip(entry.id)
					end
				else
					showGearTooltip(entry.id)
					if onToast then
						onToast("Visit the 1F Inn Cabinet to equip Armor & Accessories!", Color3.fromRGB(255, 224, 132))
					end
				end
			end)
		end
	end

	-- ================================================================ 5. View Management & Single-Modal Sync
	local function setActiveView(nextView: ActiveView)
		if nextView ~= "None" and closeExternalModalsCb then
			closeExternalModalsCb()
		end
		activeView = nextView
		local isOpen = (nextView ~= "None")
		backdrop.Visible = isOpen
		bagWin.Visible = (nextView == "MaterialsBag")
		wepWin.Visible = (nextView == "WeaponBackpack")
		if not isOpen then
			hideTooltip()
		end
		LocalPlayer:SetAttribute("MenuModalOpen", isOpen)
		if nextView == "MaterialsBag" then
			renderMaterialsBag()
		elseif nextView == "WeaponBackpack" then
			renderWeaponBackpack()
		end
	end

	internalCloseAllFn = function()
		if activeView ~= "None" then
			activeView = "None"
			backdrop.Visible = false
			bagWin.Visible = false
			wepWin.Visible = false
			hideTooltip()
		end
	end

	internalToggleBagFn = function()
		if LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
			return
		end
		if activeView == "MaterialsBag" then
			setActiveView("None")
		else
			setActiveView("MaterialsBag")
		end
	end

	internalToggleBackpackFn = function()
		if LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
			return
		end
		if activeView == "WeaponBackpack" then
			setActiveView("None")
		else
			setActiveView("WeaponBackpack")
		end
	end

	-- ================================================================ 6. Button Events & Server Sync
	tabMaterialsBtn.Activated:Connect(function()
		bagTab = "Materials"
		selectedBagItemId = nil
		renderMaterialsBag()
	end)
	tabKeyItemsBtn.Activated:Connect(function()
		bagTab = "KeyItems"
		selectedBagItemId = nil
		renderMaterialsBag()
	end)
	bagSortKeyBtn.Activated:Connect(function()
		if bagSortKey == "Name" then
			bagSortKey = "Count"
		elseif bagSortKey == "Count" then
			bagSortKey = "Tier"
		else
			bagSortKey = "Name"
		end
		renderMaterialsBag()
	end)
	bagSortDirBtn.Activated:Connect(function()
		bagDescending = not bagDescending
		renderMaterialsBag()
	end)
	bagSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		bagSearchText = bagSearchBox.Text
		if activeView == "MaterialsBag" then
			renderMaterialsBag()
		end
	end)
	switchToBackpackBtn.Activated:Connect(function()
		setActiveView("WeaponBackpack")
	end)
	bagCloseBtn.Activated:Connect(function()
		setActiveView("None")
	end)

	wepSortKeyBtn.Activated:Connect(function()
		if wepSortKey == "New" then
			wepSortKey = "Name"
		elseif wepSortKey == "Name" then
			wepSortKey = "Tier"
		elseif wepSortKey == "Tier" then
			wepSortKey = "Damage"
		else
			wepSortKey = "New"
		end
		renderWeaponBackpack()
	end)
	wepSortDirBtn.Activated:Connect(function()
		wepDescending = not wepDescending
		renderWeaponBackpack()
	end)
	wepSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		wepSearchText = wepSearchBox.Text
		if activeView == "WeaponBackpack" then
			renderWeaponBackpack()
		end
	end)
	lockModeBtn.Activated:Connect(function()
		lockModeEnabled = not lockModeEnabled
		renderWeaponBackpack()
	end)
	viewLoadoutBtn.Activated:Connect(function()
		showLoadoutDrawer = not showLoadoutDrawer
		renderWeaponBackpack()
	end)
	openBagShortcutBtn.Activated:Connect(function()
		setActiveView("MaterialsBag")
	end)
	wepCloseBtn.Activated:Connect(function()
		setActiveView("None")
	end)
	backdrop.Activated:Connect(function()
		setActiveView("None")
	end)

	-- Close cleanly if a world station (Cabinet / Shop / Bank) opens
	menuOpen.OnClientEvent:Connect(function()
		if activeView ~= "None" then
			activeView = "None"
			backdrop.Visible = false
			bagWin.Visible = false
			wepWin.Visible = false
			hideTooltip()
		end
	end)

	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if (kind == "Snapshot" or kind == "SlotReady") and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			if typeof(data.slot) == "table" then
				slotState = data.slot :: { [string]: any }
				if typeof(slotState.ownedWeapons) == "table" and #(slotState.ownedWeapons :: { string }) > 0 then
					hotbarSlots = table.clone(slotState.ownedWeapons :: { string })
				end
				if activeView == "MaterialsBag" then
					renderMaterialsBag()
				elseif activeView == "WeaponBackpack" then
					renderWeaponBackpack()
				end
			end
		end
	end)

	inventorySync.OnClientEvent:Connect(function(slots: unknown)
		if typeof(slots) == "table" then
			hotbarSlots = table.clone(slots :: { string })
			if activeView == "WeaponBackpack" then
				renderWeaponBackpack()
			end
		end
	end)

	local function refreshIfOpen()
		if activeView == "MaterialsBag" then
			renderMaterialsBag()
		elseif activeView == "WeaponBackpack" then
			renderWeaponBackpack()
		end
	end

	LocalPlayer:GetAttributeChangedSignal("Mat_Wood"):Connect(refreshIfOpen)
	LocalPlayer:GetAttributeChangedSignal("Mat_Apple"):Connect(refreshIfOpen)
	LocalPlayer:GetAttributeChangedSignal("Potions"):Connect(refreshIfOpen)
	LocalPlayer:GetAttributeChangedSignal(CombatConfig.AttrEquippedWeapon):Connect(function()
		if activeView == "WeaponBackpack" then
			renderWeaponBackpack()
		end
	end)

	-- ================================================================ 7. [E] & [Esc] Keybinds (Prompt-Safe!)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Escape and activeView ~= "None" then
			setActiveView("None")
			return
		end
		if UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.E then
			if activeView == "WeaponBackpack" then
				setActiveView("None")
				return
			end
			if gameProcessed or activePromptCount > 0 then
				return
			end
			if LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
				return
			end
			if LocalPlayer:GetAttribute("MenuModalOpen") == true and activeView == "None" then
				return
			end
			setActiveView("WeaponBackpack")
		end
	end)

	-- ================================================================ 8. Clamped Responsive UIScale
	local function updateScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local bagS = math.clamp(math.min((vp.X * 0.94) / 940, (vp.Y * 0.88) / 560), 0.56, 1.15)
		local wepS = math.clamp(math.min((vp.X * 0.94) / 980, (vp.Y * 0.88) / 540), 0.56, 1.15)
		bagScale.Scale = bagS
		wepScale.Scale = wepS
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

return PilgrammedBagController
