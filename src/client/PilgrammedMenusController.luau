--!strict
-- Pilgrammed-inspired RPG Modal Manager:
--   - Cabinet (2 Tabs: Skill Tree allocation + Equipment Loadout & live Stat Summary)
--   - Milo's Early-Game Shop (Weapons, Potions, Helmets, Armors, Accessories)
--   - Teller's Bank (Deposit / Withdraw Gold safe from 50% carried-Gold death penalty)
-- Follows pilgrammed-ui: single-modal stack, opaque click-shield backdrop, coral-red X button,
-- sets MenuModalOpen attribute so world attacks/hotkeys are cleanly blocked while menus are open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local Net = require(Shared:WaitForChild("Net"))
local ShopCatalog = require(Shared:WaitForChild("ShopCatalog"))
local SkillCatalog = require(Shared:WaitForChild("SkillCatalog"))
local StatFormula = require(Shared:WaitForChild("StatFormula"))

local LocalPlayer = Players.LocalPlayer
local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local FONT_BOLD = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local FONT_ITALIC = Font.new(SERIF_BASE.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

local PilgrammedMenusController = {}

type ActiveMenu = "None" | "Cabinet" | "Shop" | "Bank"
type CabinetTab = "Skills" | "Equipment"

local function formatDeltaSummary(d: EquipmentCatalog.StatDelta): string
	local parts: { string } = {}
	if d.maxHealth then
		table.insert(parts, string.format("+%d HP", d.maxHealth))
	end
	if d.maxMana then
		table.insert(parts, string.format("+%d Mana", d.maxMana))
	end
	if d.strength then
		table.insert(parts, string.format("+%d STR", d.strength))
	end
	if d.intellect then
		table.insert(parts, string.format("+%d INT", d.intellect))
	end
	if d.defense then
		table.insert(parts, string.format("+%d DEF", d.defense))
	end
	if d.agility then
		table.insert(parts, string.format("+%d AGI", d.agility))
	end
	if d.critChance then
		table.insert(parts, string.format("+%d%% Crit", math.floor(d.critChance * 100 + 0.5)))
	end
	if d.swingSpeed then
		table.insert(parts, string.format("+%d%% Spd", math.floor(d.swingSpeed * 100 + 0.5)))
	end
	if d.parryWindow then
		table.insert(parts, string.format("+%.2fs Parry", d.parryWindow))
	end
	return table.concat(parts, "  ")
end

local function makeBox(parent: Instance, name: string, bg: Color3, rimCol: Color3, rimThick: number): Frame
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

local function clearChildrenOfClass(parent: Instance, className: string)
	for _, ch in parent:GetChildren() do
		if ch:IsA(className) then
			ch:Destroy()
		end
	end
end

local started = false

function PilgrammedMenusController.Start(_showToast: ((string, Color3?) -> ())?)
	if started then
		return
	end
	started = true

	local cabinetAction = Net.WaitForCabinetActionEvent()
	local shopAction = Net.WaitForShopActionEvent()
	local bankAction = Net.WaitForBankActionEvent()
	local menuOpen = Net.WaitForMenuOpenEvent()
	local profileSync = Net.WaitForProfileSyncEvent()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local old = playerGui:FindFirstChild("PilgrammedMenusGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedMenusGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 35
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	-- Click-shield dim backdrop
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "ModalBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.48
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = gui

	local win = makeBox(backdrop, "ModalWindow", Color3.fromRGB(16, 16, 22), Color3.fromRGB(234, 234, 242), 2.0)
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.fromOffset(680, 444)
	win.ZIndex = 2

	local winScale = Instance.new("UIScale")
	winScale.Scale = 1
	winScale.Parent = win

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Position = UDim2.fromOffset(16, 12)
	headerTitle.Size = UDim2.new(1, -180, 0, 28)
	headerTitle.BackgroundTransparency = 1
	headerTitle.FontFace = FONT_BOLD
	headerTitle.TextSize = 21
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.TextColor3 = Color3.fromRGB(255, 228, 134)
	headerTitle.Text = "CABINET"
	headerTitle.ZIndex = 3
	headerTitle.Parent = win

	local headerSub = Instance.new("TextLabel")
	headerSub.AnchorPoint = Vector2.new(1, 0)
	headerSub.Position = UDim2.new(1, -52, 0, 14)
	headerSub.Size = UDim2.fromOffset(210, 24)
	headerSub.BackgroundTransparency = 1
	headerSub.FontFace = FONT_BOLD
	headerSub.TextSize = 14
	headerSub.TextXAlignment = Enum.TextXAlignment.Right
	headerSub.TextColor3 = Color3.fromRGB(255, 226, 98)
	headerSub.Text = ""
	headerSub.ZIndex = 3
	headerSub.Parent = win

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseModalBtn"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -10, 0, 10)
	closeBtn.Size = UDim2.fromOffset(30, 30)
	closeBtn.BackgroundColor3 = Color3.fromRGB(224, 72, 86)
	closeBtn.BorderSizePixel = 0
	closeBtn.FontFace = FONT_BOLD
	closeBtn.TextSize = 16
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Text = "X"
	closeBtn.ZIndex = 4
	closeBtn.Parent = win

	-- Tab bar (visible only for Cabinet)
	local tabBar = Instance.new("Frame")
	tabBar.Position = UDim2.fromOffset(16, 48)
	tabBar.Size = UDim2.new(1, -32, 0, 32)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 3
	tabBar.Parent = win

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	local function makeTabBtn(label: string): TextButton
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(154, 30)
		b.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
		b.BorderSizePixel = 0
		b.FontFace = FONT_BOLD
		b.TextSize = 14
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = label
		b.ZIndex = 3
		b.Parent = tabBar
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(210, 214, 228)
		st.Thickness = 1.3
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = b
		return b
	end

	local skillsTabBtn = makeTabBtn("Skill Tree")
	local equipTabBtn = makeTabBtn("Equipment")

	-- Body scrolling region
	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Name = "ContentScroll"
	bodyScroll.Position = UDim2.fromOffset(16, 88)
	bodyScroll.Size = UDim2.new(1, -32, 1, -148)
	bodyScroll.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
	bodyScroll.BorderSizePixel = 0
	bodyScroll.ScrollBarThickness = 6
	bodyScroll.CanvasSize = UDim2.fromOffset(0, 0)
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.ZIndex = 3
	bodyScroll.Parent = win

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingTop = UDim.new(0, 8)
	scrollPad.PaddingBottom = UDim.new(0, 8)
	scrollPad.PaddingLeft = UDim.new(0, 8)
	scrollPad.PaddingRight = UDim.new(0, 8)
	scrollPad.Parent = bodyScroll

	local scrollList = Instance.new("UIListLayout")
	scrollList.Padding = UDim.new(0, 8)
	scrollList.SortOrder = Enum.SortOrder.LayoutOrder
	scrollList.Parent = bodyScroll

	-- Footer summary strip (Stats preview / Reset SP / Tips)
	local footer = makeBox(win, "FooterBar", Color3.fromRGB(22, 22, 30), Color3.fromRGB(120, 124, 142), 1.2)
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.new(0, 16, 1, -12)
	footer.Size = UDim2.new(1, -32, 0, 42)
	footer.ZIndex = 3

	local footerLbl = Instance.new("TextLabel")
	footerLbl.Position = UDim2.fromOffset(10, 0)
	footerLbl.Size = UDim2.new(1, -146, 1, 0)
	footerLbl.BackgroundTransparency = 1
	footerLbl.FontFace = FONT_BOLD
	footerLbl.TextSize = 12
	footerLbl.TextXAlignment = Enum.TextXAlignment.Left
	footerLbl.TextWrapped = true
	footerLbl.TextColor3 = Color3.fromRGB(226, 232, 244)
	footerLbl.Text = ""
	footerLbl.ZIndex = 4
	footerLbl.Parent = footer

	local resetSkillsBtn = Instance.new("TextButton")
	resetSkillsBtn.AnchorPoint = Vector2.new(1, 0.5)
	resetSkillsBtn.Position = UDim2.new(1, -8, 0.5, 0)
	resetSkillsBtn.Size = UDim2.fromOffset(124, 28)
	resetSkillsBtn.BackgroundColor3 = Color3.fromRGB(92, 36, 44)
	resetSkillsBtn.BorderSizePixel = 0
	resetSkillsBtn.FontFace = FONT_BOLD
	resetSkillsBtn.TextSize = 12
	resetSkillsBtn.TextColor3 = Color3.fromRGB(255, 224, 226)
	resetSkillsBtn.Text = "Reset Skills"
	resetSkillsBtn.ZIndex = 4
	resetSkillsBtn.Parent = footer

	-- Cached profile slot state synced from PlayerDataService
	local activeMenu: ActiveMenu = "None"
	local cabinetTab: CabinetTab = "Skills"
	local slotState: { [string]: any } = {
		level = 1,
		gold = 0,
		bankGold = 0,
		potions = 3,
		ownedWeapons = { "OldSword", "HealthPotion", "MagicBranch" },
		ownedGear = {},
		equipped = { helmet = nil, armor = nil, accessories = {} },
		skills = {},
	}

	local function setMenu(mode: ActiveMenu)
		activeMenu = mode
		local open = (mode ~= "None")
		backdrop.Visible = open
		LocalPlayer:SetAttribute("MenuModalOpen", open)
	end

	local function hasWeapon(wid: string): boolean
		local list = slotState.ownedWeapons :: { string }?
		if list then
			for _, w in list do
				if w == wid then
					return true
				end
			end
		end
		return false
	end

	local function isGearEquipped(itemId: string): boolean
		local eq = slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?
		if not eq then
			return false
		end
		if eq.helmet == itemId or eq.armor == itemId then
			return true
		end
		if eq.accessories then
			for _, v in eq.accessories do
				if v == itemId then
					return true
				end
			end
		end
		return false
	end

	local function renderActiveMenu()
		clearChildrenOfClass(bodyScroll, "Frame")
		clearChildrenOfClass(bodyScroll, "TextLabel")

		local level = (slotState.level :: number?) or 1
		local gold = (slotState.gold :: number?) or 0
		local bankGold = (slotState.bankGold :: number?) or 0
		local skillsMap = (slotState.skills :: { [string]: number }?) or {}
		local eq = (slotState.equipped :: EquipmentCatalog.EquippedLoadout?) or { accessories = {} }
		local stats = StatFormula.Compute(
			level,
			EquipmentCatalog.AccumulateStats(eq),
			SkillCatalog.AccumulateStats(skillsMap)
		)
		local totalSP = StatFormula.MaxSkillPoints(level)
		local usedSP = SkillCatalog.ComputeUsedPoints(skillsMap)
		local freeSP = math.max(0, totalSP - usedSP)

		if activeMenu == "Cabinet" then
			tabBar.Visible = true
			bodyScroll.Position = UDim2.fromOffset(16, 88)
			bodyScroll.Size = UDim2.new(1, -32, 1, -148)
			headerTitle.Text = "CABINET — Skills & Gear"
			headerSub.Text = string.format("Free SP: %d / %d", freeSP, totalSP)
			headerSub.TextColor3 = if freeSP > 0 then Color3.fromRGB(255, 228, 96) else Color3.fromRGB(190, 198, 214)

			skillsTabBtn.BackgroundColor3 = if cabinetTab == "Skills" then Color3.fromRGB(48, 72, 118) else Color3.fromRGB(26, 26, 36)
			equipTabBtn.BackgroundColor3 = if cabinetTab == "Equipment" then Color3.fromRGB(48, 72, 118) else Color3.fromRGB(26, 26, 36)

			resetSkillsBtn.Visible = (cabinetTab == "Skills")
			footerLbl.Text = string.format(
				"HP %d  |  Mana %d  |  STR %d  |  INT %d  |  DEF %d (%.0f%% DR)  |  Crit %.0f%%  |  Spd +%d%%",
				stats.maxHealth,
				stats.maxMana,
				stats.strength,
				stats.intellect,
				stats.flatDefense,
				stats.damageReduction * 100,
				stats.critChance * 100,
				math.floor(stats.swingSpeedBonus * 100 + 0.5)
			)

			if cabinetTab == "Skills" then
				for idx, sid in SkillCatalog.OrderedIds do
					local def = SkillCatalog.Get(sid)
					if not def then
						continue
					end
					local tier = skillsMap[sid] or 0
					local card = makeBox(
						bodyScroll,
						"Skill_" .. sid,
						if tier == 2 then Color3.fromRGB(36, 32, 22) elseif tier == 1 then Color3.fromRGB(24, 34, 28) else Color3.fromRGB(22, 22, 30),
						if tier == 2 then Color3.fromRGB(255, 212, 92) elseif tier == 1 then Color3.fromRGB(134, 228, 150) else Color3.fromRGB(108, 114, 132),
						1.4
					)
					card.LayoutOrder = idx
					card.Size = UDim2.new(1, -6, 0, 68)
					card.ZIndex = 4

					local title = Instance.new("TextLabel")
					title.Position = UDim2.fromOffset(10, 6)
					title.Size = UDim2.new(1, -210, 0, 20)
					title.BackgroundTransparency = 1
					title.FontFace = FONT_BOLD
					title.TextSize = 15
					title.TextXAlignment = Enum.TextXAlignment.Left
					title.TextColor3 = if tier == 2 then Color3.fromRGB(255, 228, 118) else Color3.fromRGB(244, 246, 252)
					local tag = if tier == 2 then " [ACED]" elseif tier == 1 then " [BASE]" else ""
					title.Text = string.format("%s (%s)%s", def.name, def.category, tag)
					title.ZIndex = 5
					title.Parent = card

					local desc = Instance.new("TextLabel")
					desc.Position = UDim2.fromOffset(10, 28)
					desc.Size = UDim2.new(1, -210, 0, 34)
					desc.BackgroundTransparency = 1
					desc.FontFace = FONT_BOLD
					desc.TextSize = 11
					desc.TextWrapped = true
					desc.TextXAlignment = Enum.TextXAlignment.Left
					desc.TextYAlignment = Enum.TextYAlignment.Top
					desc.TextColor3 = Color3.fromRGB(198, 206, 222)
					desc.Text = "Base: " .. def.baseDesc .. "  |  Aced: " .. def.acedDesc
					desc.ZIndex = 5
					desc.Parent = card

					-- Base button (Toggle 0 <-> 1)
					local baseBtn = Instance.new("TextButton")
					baseBtn.AnchorPoint = Vector2.new(1, 0.5)
					baseBtn.Position = UDim2.new(1, -104, 0.5, 0)
					baseBtn.Size = UDim2.fromOffset(88, 36)
					baseBtn.BackgroundColor3 = if tier >= 1 then Color3.fromRGB(48, 118, 66) else Color3.fromRGB(36, 44, 62)
					baseBtn.BorderSizePixel = 0
					baseBtn.FontFace = FONT_BOLD
					baseBtn.TextSize = 11
					baseBtn.TextColor3 = Color3.new(1, 1, 1)
					baseBtn.Text = if tier == 1 then "Remove" else string.format("Base (%d SP)", def.baseCost)
					baseBtn.ZIndex = 5
					baseBtn.Parent = card

					local aceBtn = Instance.new("TextButton")
					aceBtn.AnchorPoint = Vector2.new(1, 0.5)
					aceBtn.Position = UDim2.new(1, -8, 0.5, 0)
					aceBtn.Size = UDim2.fromOffset(88, 36)
					aceBtn.BackgroundColor3 = if tier == 2 then Color3.fromRGB(178, 128, 32) else Color3.fromRGB(44, 38, 60)
					aceBtn.BorderSizePixel = 0
					aceBtn.FontFace = FONT_BOLD
					aceBtn.TextSize = 11
					aceBtn.TextColor3 = Color3.new(1, 1, 1)
					aceBtn.Text = if tier == 2 then "ACED!" else string.format("Ace (%d SP)", def.baseCost + def.acedCost)
					aceBtn.ZIndex = 5
					aceBtn.Parent = card

					baseBtn.Activated:Connect(function()
						local nextT = if tier == 1 then 0 else 1
						cabinetAction:FireServer("AllocateSkill", sid, nextT)
					end)
					aceBtn.Activated:Connect(function()
						local nextT = if tier == 2 then 1 else 2
						cabinetAction:FireServer("AllocateSkill", sid, nextT)
					end)
				end
			else
				-- Equipment Tab: Equipped Loadout Row + Owned Equipment Cards
				local loadoutBox = makeBox(bodyScroll, "EquippedLoadout", Color3.fromRGB(24, 24, 34), Color3.fromRGB(210, 198, 148), 1.4)
				loadoutBox.LayoutOrder = 0
				loadoutBox.Size = UDim2.new(1, -6, 0, 74)
				loadoutBox.ZIndex = 4

				local lLayout = Instance.new("UIListLayout")
				lLayout.FillDirection = Enum.FillDirection.Horizontal
				lLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
				lLayout.VerticalAlignment = Enum.VerticalAlignment.Center
				lLayout.Padding = UDim.new(0, 8)
				lLayout.Parent = loadoutBox

				local slotDefs: { { label: string, slotKind: string, slotKey: string?, itemId: string? } } = {
					{ label = "Helmet", slotKind = "Helmet", slotKey = nil, itemId = eq.helmet },
					{ label = "Armor", slotKind = "Armor", slotKey = nil, itemId = eq.armor },
					{ label = "Acc 1", slotKind = "Accessory", slotKey = "1", itemId = eq.accessories["1"] },
					{ label = "Acc 2", slotKind = "Accessory", slotKey = "2", itemId = eq.accessories["2"] },
					{ label = "Acc 3", slotKind = "Accessory", slotKey = "3", itemId = eq.accessories["3"] },
				}
				for _, sd in slotDefs do
					local gDef = if sd.itemId then EquipmentCatalog.Get(sd.itemId) else nil
					local sb = Instance.new("TextButton")
					sb.Size = UDim2.fromOffset(114, 56)
					sb.BackgroundColor3 = if gDef then Color3.fromRGB(36, 46, 62) else Color3.fromRGB(20, 20, 28)
					sb.BorderSizePixel = 0
					sb.FontFace = FONT_BOLD
					sb.TextSize = 11
					sb.TextWrapped = true
					sb.TextColor3 = if gDef then gDef.rarityColor else Color3.fromRGB(150, 156, 172)
					sb.Text = sd.label .. "\n" .. (if gDef then gDef.name else "(Empty)")
					sb.ZIndex = 5
					sb.Parent = loadoutBox
					local sRim = Instance.new("UIStroke")
					sRim.Color = if gDef then gDef.rarityColor else Color3.fromRGB(96, 100, 116)
					sRim.Thickness = 1.2
					sRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
					sRim.Parent = sb
					if gDef then
						sb.Activated:Connect(function()
							cabinetAction:FireServer("UnequipSlot", sd.slotKind, sd.slotKey)
						end)
					end
				end

				local ownedGear = (slotState.ownedGear :: { [string]: boolean }?) or {}
				local ownedCount = 0
				for idx, gid in EquipmentCatalog.OrderedIds do
					if not ownedGear[gid] then
						continue
					end
					ownedCount += 1
					local def = EquipmentCatalog.Get(gid)
					if not def then
						continue
					end
					local equipped = isGearEquipped(gid)
					local card = makeBox(
						bodyScroll,
						"Gear_" .. gid,
						if equipped then Color3.fromRGB(28, 42, 34) else Color3.fromRGB(22, 22, 30),
						if equipped then Color3.fromRGB(134, 240, 156) else def.rarityColor,
						1.4
					)
					card.LayoutOrder = idx
					card.Size = UDim2.new(1, -6, 0, 58)
					card.ZIndex = 4

					local nm = Instance.new("TextLabel")
					nm.Position = UDim2.fromOffset(10, 6)
					nm.Size = UDim2.new(1, -130, 0, 20)
					nm.BackgroundTransparency = 1
					nm.FontFace = FONT_BOLD
					nm.TextSize = 14
					nm.TextXAlignment = Enum.TextXAlignment.Left
					nm.TextColor3 = def.rarityColor
					nm.Text = string.format("[%s] %s", def.slot, def.name)
					nm.ZIndex = 5
					nm.Parent = card

					local stLbl = Instance.new("TextLabel")
					stLbl.Position = UDim2.fromOffset(10, 28)
					stLbl.Size = UDim2.new(1, -130, 0, 22)
					stLbl.BackgroundTransparency = 1
					stLbl.FontFace = FONT_BOLD
					stLbl.TextSize = 12
					stLbl.TextXAlignment = Enum.TextXAlignment.Left
					stLbl.TextColor3 = Color3.fromRGB(218, 226, 240)
					stLbl.Text = formatDeltaSummary(def.stats)
					stLbl.ZIndex = 5
					stLbl.Parent = card

					local eqBtn = Instance.new("TextButton")
					eqBtn.AnchorPoint = Vector2.new(1, 0.5)
					eqBtn.Position = UDim2.new(1, -10, 0.5, 0)
					eqBtn.Size = UDim2.fromOffset(102, 34)
					eqBtn.BackgroundColor3 = if equipped then Color3.fromRGB(116, 48, 52) else Color3.fromRGB(48, 128, 72)
					eqBtn.BorderSizePixel = 0
					eqBtn.FontFace = FONT_BOLD
					eqBtn.TextSize = 13
					eqBtn.TextColor3 = Color3.new(1, 1, 1)
					eqBtn.Text = if equipped then "Unequip" else "Equip"
					eqBtn.ZIndex = 5
					eqBtn.Parent = card

					eqBtn.Activated:Connect(function()
						cabinetAction:FireServer("EquipGear", gid)
					end)
				end

				if ownedCount == 0 then
					local emptyLbl = Instance.new("TextLabel")
					emptyLbl.LayoutOrder = 99
					emptyLbl.Size = UDim2.new(1, -6, 0, 64)
					emptyLbl.BackgroundTransparency = 1
					emptyLbl.FontFace = FONT_ITALIC
					emptyLbl.TextSize = 14
					emptyLbl.TextWrapped = true
					emptyLbl.TextColor3 = Color3.fromRGB(178, 186, 204)
					emptyLbl.Text = "No equipment owned yet! Visit the Blacksmith's Forge in Havenbrook Village or defeat Thieves for rare gear drops."
					emptyLbl.ZIndex = 5
					emptyLbl.Parent = bodyScroll
				end
			end
		elseif activeMenu == "Shop" then
			tabBar.Visible = false
			bodyScroll.Position = UDim2.fromOffset(16, 52)
			bodyScroll.Size = UDim2.new(1, -32, 1, -112)
			headerTitle.Text = "BLACKSMITH'S FORGE & SHOP"
			headerSub.Text = string.format("Gold: %d G", gold)
			headerSub.TextColor3 = Color3.fromRGB(255, 224, 92)
			resetSkillsBtn.Visible = false
			footerLbl.Text = "Equip gear at the Cabinet inside the Inn (1F)! Chop Prairie trees for Wood & Apples (Press G to eat Apple)."

			-- Materials Pouch Row: Sell chopped Wood / Apples for Gold or eat an Apple!
			local mats = (slotState.materials :: { wood: number?, apple: number? }?) or {}
			local woodCount = math.floor(mats.wood or 0)
			local appleCount = math.floor(mats.apple or 0)
			local matCard = makeBox(bodyScroll, "MaterialsSellBar", Color3.fromRGB(26, 22, 18), Color3.fromRGB(218, 174, 102), 1.4)
			matCard.LayoutOrder = 0
			matCard.Size = UDim2.new(1, -6, 0, 56)
			matCard.ZIndex = 4

			local matLbl = Instance.new("TextLabel")
			matLbl.Position = UDim2.fromOffset(10, 6)
			matLbl.Size = UDim2.new(1, -290, 0, 44)
			matLbl.BackgroundTransparency = 1
			matLbl.FontFace = FONT_BOLD
			matLbl.TextSize = 13
			matLbl.TextWrapped = true
			matLbl.TextXAlignment = Enum.TextXAlignment.Left
			matLbl.TextColor3 = Color3.fromRGB(246, 226, 178)
			matLbl.Text = string.format("Foraged Pouch:\nWood: %d   |   Apples: %d", woodCount, appleCount)
			matLbl.ZIndex = 5
			matLbl.Parent = matCard

			local sellWoodBtn = Instance.new("TextButton")
			sellWoodBtn.AnchorPoint = Vector2.new(1, 0.5)
			sellWoodBtn.Position = UDim2.new(1, -148, 0.5, 0)
			sellWoodBtn.Size = UDim2.fromOffset(130, 34)
			sellWoodBtn.BackgroundColor3 = if woodCount > 0 then Color3.fromRGB(132, 86, 42) else Color3.fromRGB(48, 48, 56)
			sellWoodBtn.BorderSizePixel = 0
			sellWoodBtn.FontFace = FONT_BOLD
			sellWoodBtn.TextSize = 12
			sellWoodBtn.TextColor3 = Color3.new(1, 1, 1)
			sellWoodBtn.Text = if woodCount > 0 then string.format("Sell Wood (+%dG)", woodCount * 5) else "Sell Wood (5G)"
			sellWoodBtn.ZIndex = 5
			sellWoodBtn.Parent = matCard
			sellWoodBtn.Activated:Connect(function()
				shopAction:FireServer("SellMaterial", "wood")
			end)

			local sellAppleBtn = Instance.new("TextButton")
			sellAppleBtn.AnchorPoint = Vector2.new(1, 0.5)
			sellAppleBtn.Position = UDim2.new(1, -10, 0.5, 0)
			sellAppleBtn.Size = UDim2.fromOffset(130, 34)
			sellAppleBtn.BackgroundColor3 = if appleCount > 0 then Color3.fromRGB(154, 48, 52) else Color3.fromRGB(48, 48, 56)
			sellAppleBtn.BorderSizePixel = 0
			sellAppleBtn.FontFace = FONT_BOLD
			sellAppleBtn.TextSize = 12
			sellAppleBtn.TextColor3 = Color3.new(1, 1, 1)
			sellAppleBtn.Text = if appleCount > 0 then string.format("Sell Apples (+%dG)", appleCount * 4) else "Sell Apples (4G)"
			sellAppleBtn.ZIndex = 5
			sellAppleBtn.Parent = matCard
			sellAppleBtn.Activated:Connect(function()
				shopAction:FireServer("SellMaterial", "apple")
			end)

			local ownedGear = (slotState.ownedGear :: { [string]: boolean }?) or {}
			for idx, offer in ShopCatalog.Offers do
				local alreadyOwned = (offer.kind == "Weapon" and hasWeapon(offer.itemId))
					or (offer.kind == "Equipment" and ownedGear[offer.itemId] == true)
				local canAfford = gold >= offer.price

				local card = makeBox(
					bodyScroll,
					"Offer_" .. offer.id,
					Color3.fromRGB(22, 22, 30),
					offer.rarityColor,
					1.3
				)
				card.LayoutOrder = idx
				card.Size = UDim2.new(1, -6, 0, 58)
				card.ZIndex = 4

				local nm = Instance.new("TextLabel")
				nm.Position = UDim2.fromOffset(10, 6)
				nm.Size = UDim2.new(1, -140, 0, 20)
				nm.BackgroundTransparency = 1
				nm.FontFace = FONT_BOLD
				nm.TextSize = 15
				nm.TextXAlignment = Enum.TextXAlignment.Left
				nm.TextColor3 = offer.rarityColor
				nm.Text = string.format("[%s] %s", offer.kind, offer.name)
				nm.ZIndex = 5
				nm.Parent = card

				local ds = Instance.new("TextLabel")
				ds.Position = UDim2.fromOffset(10, 28)
				ds.Size = UDim2.new(1, -140, 0, 22)
				ds.BackgroundTransparency = 1
				ds.FontFace = FONT_BOLD
				ds.TextSize = 12
				ds.TextXAlignment = Enum.TextXAlignment.Left
				ds.TextColor3 = Color3.fromRGB(204, 212, 226)
				ds.Text = offer.description
				ds.ZIndex = 5
				ds.Parent = card

				local buyBtn = Instance.new("TextButton")
				buyBtn.AnchorPoint = Vector2.new(1, 0.5)
				buyBtn.Position = UDim2.new(1, -10, 0.5, 0)
				buyBtn.Size = UDim2.fromOffset(112, 34)
				buyBtn.BackgroundColor3 = if alreadyOwned
					then Color3.fromRGB(52, 56, 66)
					elseif canAfford then Color3.fromRGB(48, 134, 74)
					else Color3.fromRGB(88, 38, 42)
				buyBtn.BorderSizePixel = 0
				buyBtn.FontFace = FONT_BOLD
				buyBtn.TextSize = 13
				buyBtn.TextColor3 = Color3.new(1, 1, 1)
				buyBtn.Text = if alreadyOwned then "OWNED" else string.format("Buy %d G", offer.price)
				buyBtn.ZIndex = 5
				buyBtn.Parent = card

				if not alreadyOwned then
					local oid = offer.id
					buyBtn.Activated:Connect(function()
						shopAction:FireServer("Buy", oid)
					end)
				end
			end
		elseif activeMenu == "Bank" then
			tabBar.Visible = false
			bodyScroll.Position = UDim2.fromOffset(16, 52)
			bodyScroll.Size = UDim2.new(1, -32, 1, -112)
			headerTitle.Text = "HAVENBROOK BANK — Teller"
			headerSub.Text = string.format("Total: %d G", gold + bankGold)
			headerSub.TextColor3 = Color3.fromRGB(255, 224, 92)
			resetSkillsBtn.Visible = false
			footerLbl.Text = "Bank Gold is 100% protected when defeated by Thieves (carried Gold loses 50% on combat death)."

			local balBox = makeBox(bodyScroll, "Balances", Color3.fromRGB(22, 24, 34), Color3.fromRGB(246, 212, 92), 1.5)
			balBox.LayoutOrder = 1
			balBox.Size = UDim2.new(1, -6, 0, 76)
			balBox.ZIndex = 4

			local carriedLbl = Instance.new("TextLabel")
			carriedLbl.Position = UDim2.fromOffset(16, 12)
			carriedLbl.Size = UDim2.new(0.48, -16, 0, 52)
			carriedLbl.BackgroundTransparency = 1
			carriedLbl.FontFace = FONT_BOLD
			carriedLbl.TextSize = 18
			carriedLbl.TextXAlignment = Enum.TextXAlignment.Left
			carriedLbl.TextColor3 = Color3.fromRGB(255, 224, 108)
			carriedLbl.Text = string.format("Carried Gold\n%d G", gold)
			carriedLbl.ZIndex = 5
			carriedLbl.Parent = balBox

			local safeLbl = Instance.new("TextLabel")
			safeLbl.AnchorPoint = Vector2.new(1, 0)
			safeLbl.Position = UDim2.new(1, -16, 0, 12)
			safeLbl.Size = UDim2.new(0.48, -16, 0, 52)
			safeLbl.BackgroundTransparency = 1
			safeLbl.FontFace = FONT_BOLD
			safeLbl.TextSize = 18
			safeLbl.TextXAlignment = Enum.TextXAlignment.Right
			safeLbl.TextColor3 = Color3.fromRGB(134, 244, 174)
			safeLbl.Text = string.format("Bank Vault (Safe)\n%d G", bankGold)
			safeLbl.ZIndex = 5
			safeLbl.Parent = balBox

			local function makeActionRow(order: number, titleTxt: string, actionKey: "deposit" | "withdraw", accent: Color3)
				local rBox = makeBox(bodyScroll, titleTxt, Color3.fromRGB(22, 22, 30), accent, 1.3)
				rBox.LayoutOrder = order
				rBox.Size = UDim2.new(1, -6, 0, 86)
				rBox.ZIndex = 4

				local lbl = Instance.new("TextLabel")
				lbl.Position = UDim2.fromOffset(12, 8)
				lbl.Size = UDim2.new(1, -24, 0, 22)
				lbl.BackgroundTransparency = 1
				lbl.FontFace = FONT_BOLD
				lbl.TextSize = 15
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextColor3 = accent
				lbl.Text = titleTxt
				lbl.ZIndex = 5
				lbl.Parent = rBox

				local btnRow = Instance.new("Frame")
				btnRow.Position = UDim2.fromOffset(12, 38)
				btnRow.Size = UDim2.new(1, -24, 0, 36)
				btnRow.BackgroundTransparency = 1
				btnRow.ZIndex = 5
				btnRow.Parent = rBox
				local bl = Instance.new("UIListLayout")
				bl.FillDirection = Enum.FillDirection.Horizontal
				bl.Padding = UDim.new(0, 10)
				bl.Parent = btnRow

				local options: { { label: string, val: any } } = {
					{ label = "10 G", val = 10 },
					{ label = "50 G", val = 50 },
					{ label = "Half", val = "half" },
					{ label = "All", val = "all" },
				}
				for _, opt in options do
					local b = Instance.new("TextButton")
					b.Size = UDim2.fromOffset(132, 36)
					b.BackgroundColor3 = if actionKey == "deposit" then Color3.fromRGB(44, 118, 72) else Color3.fromRGB(52, 78, 134)
					b.BorderSizePixel = 0
					b.FontFace = FONT_BOLD
					b.TextSize = 14
					b.TextColor3 = Color3.new(1, 1, 1)
					b.Text = opt.label
					b.ZIndex = 6
					b.Parent = btnRow
					local v = opt.val
					b.Activated:Connect(function()
						bankAction:FireServer(actionKey, v)
					end)
				end
			end

			makeActionRow(2, "DEPOSIT INTO BANK VAULT", "deposit", Color3.fromRGB(134, 244, 174))
			makeActionRow(3, "WITHDRAW TO POCKET", "withdraw", Color3.fromRGB(154, 212, 255))
		end
	end

	skillsTabBtn.Activated:Connect(function()
		cabinetTab = "Skills"
		renderActiveMenu()
	end)
	equipTabBtn.Activated:Connect(function()
		cabinetTab = "Equipment"
		renderActiveMenu()
	end)
	resetSkillsBtn.Activated:Connect(function()
		cabinetAction:FireServer("ResetSkills")
	end)
	closeBtn.Activated:Connect(function()
		setMenu("None")
	end)
	backdrop.Activated:Connect(function()
		setMenu("None")
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, _gp: boolean)
		if input.KeyCode == Enum.KeyCode.Escape and activeMenu ~= "None" then
			setMenu("None")
		end
	end)

	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local byH = (cam.ViewportSize.Y * 0.88) / 460
			local byW = (cam.ViewportSize.X * 0.92) / 700
			winScale.Scale = math.clamp(math.min(byH, byW), 0.62, 1.12)
		end
	end
	updateScale()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	menuOpen.OnClientEvent:Connect(function(kind: unknown)
		if kind == "Cabinet" or kind == "Shop" or kind == "Bank" then
			setMenu(kind :: ActiveMenu)
			renderActiveMenu()
		end
	end)

	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if (kind == "Snapshot" or kind == "SlotReady") and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			if typeof(data.slot) == "table" then
				slotState = data.slot :: { [string]: any }
				if activeMenu ~= "None" then
					renderActiveMenu()
				end
			end
		end
	end)
end

return PilgrammedMenusController
