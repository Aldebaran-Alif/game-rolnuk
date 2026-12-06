--!strict
-- Authentic 9-slot Pilgrammed Hotbar UI (#18181A dark sharp boxes, crisp white 1.5px rim, 0px corners).
-- Disables Roblox's default Backpack GUI and renders owned weapons & consumables across Slots 1-9
-- (Old Sword, Health Potion with live stack count, Magic Branch, Wooden Dagger, Copper Sword).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local SLOT_SIZE = 48
local SLOT_GAP = 5

local PilgrammedHotbarHud = {}

export type HotbarHandle = {
	SetSlots: (weaponIds: { string }) -> (),
	SetEquippedWeapon: (weaponId: string) -> (),
	UpdateHeavyCooldown: (remaining: number, total: number) -> (),
	UpdateComboCooldown: (remaining: number, total: number) -> (),
	UpdateBranchHeavyCooldown: (remaining: number, total: number) -> (),
}

type SlotWidget = {
	btn: TextButton,
	rim: UIStroke,
	numLbl: TextLabel,
	nameLbl: TextLabel,
	countLbl: TextLabel,
	iconContainer: Frame,
	comboSweep: Frame,
	heavyBg: Frame,
	heavyTxt: TextLabel,
	weaponId: string,
}

local function iconPart(parent: Instance, name: string, x: number, y: number, w: number, h: number, rot: number, col: Color3, z: number, strokeCol: Color3?)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.Rotation = rot
	f.BackgroundColor3 = col
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = parent
	if strokeCol then
		local st = Instance.new("UIStroke")
		st.Color = strokeCol
		st.Thickness = 1.1
		st.Parent = f
	end
	return f
end

local function buildOldSwordIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "WeaponIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.44, 0)
	holder.Size = UDim2.fromOffset(32, 32)
	holder.Rotation = -45
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local darkOut = Color3.fromRGB(20, 18, 22)
	local steelCol = Color3.fromRGB(132, 138, 148)
	local rustCol = Color3.fromRGB(172, 78, 36)
	iconPart(holder, "Tip", 16, 2, 4, 4, 0, steelCol, 2, darkOut)
	iconPart(holder, "Blade", 16, 11, 5, 17, 0, steelCol, 2, darkOut)
	iconPart(holder, "Rust1", 15, 7, 3, 4, 0, rustCol, 4, nil)
	iconPart(holder, "Rust2", 17, 14, 3, 4, 0, rustCol, 4, nil)
	iconPart(holder, "Guard", 16, 21, 14, 3, 0, Color3.fromRGB(108, 76, 56), 4, darkOut)
	iconPart(holder, "Grip", 16, 26, 3, 7, 0, Color3.fromRGB(68, 44, 30), 3, darkOut)
	iconPart(holder, "Pommel", 16, 30, 5, 3, 0, Color3.fromRGB(82, 78, 84), 4, darkOut)
end

local function buildWoodenDaggerIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "WeaponIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.44, 0)
	holder.Size = UDim2.fromOffset(32, 32)
	holder.Rotation = -45
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local darkOut = Color3.fromRGB(28, 18, 10)
	iconPart(holder, "Tip", 16, 7, 3, 3, 0, Color3.fromRGB(204, 154, 94), 2, darkOut)
	iconPart(holder, "Blade", 16, 14, 4, 11, 0, Color3.fromRGB(178, 128, 74), 2, darkOut)
	iconPart(holder, "Guard", 16, 20, 10, 3, 0, Color3.fromRGB(116, 76, 42), 4, darkOut)
	iconPart(holder, "Grip", 16, 25, 3, 7, 0, Color3.fromRGB(196, 174, 134), 3, darkOut)
end

local function buildCopperSwordIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "WeaponIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.44, 0)
	holder.Size = UDim2.fromOffset(32, 32)
	holder.Rotation = -45
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local darkOut = Color3.fromRGB(28, 14, 8)
	local copperCol = Color3.fromRGB(224, 128, 68)
	iconPart(holder, "Tip", 16, 2, 4, 4, 0, Color3.fromRGB(244, 164, 98), 2, darkOut)
	iconPart(holder, "Blade", 16, 12, 6, 18, 0, copperCol, 2, darkOut)
	iconPart(holder, "Guard", 16, 21, 15, 3, 0, Color3.fromRGB(152, 84, 46), 4, darkOut)
	iconPart(holder, "Patina", 16, 21, 3, 3, 0, Color3.fromRGB(88, 164, 138), 5, nil)
	iconPart(holder, "Grip", 16, 26, 3, 7, 0, Color3.fromRGB(82, 48, 30), 3, darkOut)
end

local function buildMagicBranchIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "WeaponIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.45, 0)
	holder.Size = UDim2.fromOffset(32, 32)
	holder.Rotation = -38
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local barkOut = Color3.fromRGB(24, 14, 8)
	iconPart(holder, "Stem", 16, 23, 4, 14, 0, Color3.fromRGB(112, 74, 42), 2, barkOut)
	iconPart(holder, "ForkL", 11, 11, 3, 12, -26, Color3.fromRGB(134, 90, 52), 2, barkOut)
	iconPart(holder, "ForkR", 21, 11, 3, 12, 26, Color3.fromRGB(134, 90, 52), 2, barkOut)

	local orb = iconPart(holder, "ManaOrb", 16, 9, 8, 8, 0, Color3.fromRGB(212, 246, 255), 4, Color3.fromRGB(48, 178, 255))
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(1, 0)
	oc.Parent = orb
end

local function buildHealthPotionIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "WeaponIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.44, 0)
	holder.Size = UDim2.fromOffset(30, 30)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local outCol = Color3.fromRGB(22, 14, 18)
	iconPart(holder, "Cork", 15, 4, 6, 4, 0, Color3.fromRGB(146, 98, 56), 3, outCol)
	iconPart(holder, "Neck", 15, 8, 5, 5, 0, Color3.fromRGB(218, 230, 240), 2, outCol)
	local bulb = iconPart(holder, "Bulb", 15, 19, 16, 16, 0, Color3.fromRGB(224, 44, 62), 2, outCol)
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(1, 0)
	bc.Parent = bulb
	local shine = iconPart(holder, "Shine", 12, 16, 4, 4, 0, Color3.fromRGB(255, 198, 206), 4, nil)
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(1, 0)
	sc.Parent = shine
end

local function buildIconForWeapon(parent: Instance, weaponId: string)
	for _, ch in parent:GetChildren() do
		ch:Destroy()
	end
	if weaponId == "MagicBranch" then
		buildMagicBranchIcon(parent)
	elseif weaponId == "HealthPotion" then
		buildHealthPotionIcon(parent)
	elseif weaponId == "WoodenDagger" then
		buildWoodenDaggerIcon(parent)
	elseif weaponId == "CopperSword" then
		buildCopperSwordIcon(parent)
	elseif weaponId == "OldSword" then
		buildOldSwordIcon(parent)
	end
end

local function createTimerBadge(parent: Instance, strokeCol: Color3, textCol: Color3): (Frame, TextLabel)
	local bg = Instance.new("Frame")
	bg.Name = "HeavyBadgeBg"
	bg.AnchorPoint = Vector2.new(1, 0)
	bg.Position = UDim2.new(1, -2, 0, 2)
	bg.Size = UDim2.fromOffset(24, 14)
	bg.BackgroundColor3 = Color3.fromRGB(24, 20, 30)
	bg.BackgroundTransparency = 0.14
	bg.BorderSizePixel = 0
	bg.Visible = false
	bg.Active = false
	bg.ZIndex = 7
	bg.Parent = parent

	local st = Instance.new("UIStroke")
	st.Color = strokeCol
	st.Thickness = 1.0
	st.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Name = "HeavyTimer"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = PILGRAMMED_FONT
	lbl.TextSize = 9
	lbl.TextColor3 = textCol
	lbl.Text = ""
	lbl.Active = false
	lbl.ZIndex = 8
	lbl.Parent = bg

	return bg, lbl
end

function PilgrammedHotbarHud.Start(onToggleSlot: (slotIndex: number) -> ()): HotbarHandle
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	local lp = Players.LocalPlayer
	local playerGui = lp:WaitForChild("PlayerGui") :: PlayerGui

	local old = playerGui:FindFirstChild("PilgrammedHotbarGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedHotbarGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	local count = CombatConfig.HotbarSlotCount
	local totalW = count * SLOT_SIZE + (count - 1) * SLOT_GAP

	local row = Instance.new("Frame")
	row.Name = "HotbarRow"
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, -12)
	row.Size = UDim2.fromOffset(totalW, SLOT_SIZE)
	row.BackgroundTransparency = 1
	row.Active = false
	row.Parent = gui

	local deviceScale = Instance.new("UIScale")
	deviceScale.Scale = 1
	deviceScale.Parent = row

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, SLOT_GAP)
	layout.Parent = row

	local slots: { SlotWidget } = table.create(count)
	local equippedWeaponId = ""

	local function refreshSlotVisual(sw: SlotWidget)
		local wid = sw.weaponId
		local filled = (wid ~= "")
		local equipped = filled and (wid == equippedWeaponId)
		local spec = if filled then WeaponCatalog.Get(wid) else nil

		sw.btn.BackgroundTransparency = if filled then 0.10 else 0.34
		sw.numLbl.TextTransparency = if filled then 0 else 0.38

		if equipped then
			if wid == "MagicBranch" then
				sw.rim.Color = Color3.fromRGB(108, 224, 255)
				sw.btn.BackgroundColor3 = Color3.fromRGB(22, 34, 48)
			elseif wid == "HealthPotion" then
				sw.rim.Color = Color3.fromRGB(255, 118, 128)
				sw.btn.BackgroundColor3 = Color3.fromRGB(48, 22, 28)
			else
				sw.rim.Color = Color3.fromRGB(255, 228, 126)
				sw.btn.BackgroundColor3 = Color3.fromRGB(44, 34, 24)
			end
			sw.rim.Thickness = 2.0
			sw.rim.Transparency = 0
		elseif spec then
			sw.rim.Color = Color3.fromRGB(236, 236, 244)
			sw.rim.Thickness = 1.5
			sw.rim.Transparency = 0.12
			sw.btn.BackgroundColor3 = Color3.fromRGB(24, 24, 26)
		else
			sw.rim.Color = Color3.fromRGB(220, 220, 230)
			sw.rim.Thickness = 1.4
			sw.rim.Transparency = 0.42
			sw.btn.BackgroundColor3 = Color3.fromRGB(24, 24, 26)
		end

		if spec then
			sw.nameLbl.Visible = true
			sw.nameLbl.Text = spec.shortLabel
			sw.nameLbl.TextColor3 = spec.rarityColor
		else
			sw.nameLbl.Visible = false
			sw.nameLbl.Text = ""
		end

		if wid == CombatConfig.HealthPotionId then
			local pots = (lp:GetAttribute("Potions") :: number?) or 0
			sw.countLbl.Visible = true
			sw.countLbl.Text = "x" .. tostring(pots)
			sw.countLbl.TextColor3 = if pots > 0 then Color3.fromRGB(255, 232, 232) else Color3.fromRGB(160, 120, 120)
		else
			sw.countLbl.Visible = false
		end

		local badgeStroke = sw.heavyBg:FindFirstChildOfClass("UIStroke")
		if wid == "MagicBranch" then
			if badgeStroke then
				badgeStroke.Color = Color3.fromRGB(86, 212, 255)
			end
			sw.heavyTxt.TextColor3 = Color3.fromRGB(186, 242, 255)
		else
			if badgeStroke then
				badgeStroke.Color = Color3.fromRGB(255, 194, 88)
			end
			sw.heavyTxt.TextColor3 = Color3.fromRGB(255, 224, 134)
		end
	end

	for i = 1, count do
		local btn = Instance.new("TextButton")
		btn.Name = "Slot" .. tostring(i)
		btn.LayoutOrder = i
		btn.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		btn.BackgroundColor3 = Color3.fromRGB(24, 24, 26)
		btn.BackgroundTransparency = 0.34
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ClipsDescendants = true
		btn.Parent = row

		local rim = Instance.new("UIStroke")
		rim.Name = "SlotRim"
		rim.Color = Color3.fromRGB(230, 230, 238)
		rim.Thickness = 1.5
		rim.Transparency = 0.42
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = btn

		local innerFrame = Instance.new("Frame")
		innerFrame.Name = "InnerBorder"
		innerFrame.Position = UDim2.fromOffset(2, 2)
		innerFrame.Size = UDim2.new(1, -4, 1, -4)
		innerFrame.BackgroundTransparency = 1
		innerFrame.Active = false
		innerFrame.Parent = btn

		local innerStroke = Instance.new("UIStroke")
		innerStroke.Color = Color3.fromRGB(10, 8, 12)
		innerStroke.Thickness = 1.5
		innerStroke.Parent = innerFrame

		local iconContainer = Instance.new("Frame")
		iconContainer.Name = "IconHolder"
		iconContainer.Size = UDim2.fromScale(1, 1)
		iconContainer.BackgroundTransparency = 1
		iconContainer.Active = false
		iconContainer.Parent = btn

		local numLbl = Instance.new("TextLabel")
		numLbl.Name = "SlotNumber"
		numLbl.Position = UDim2.fromOffset(3, 1)
		numLbl.Size = UDim2.fromOffset(14, 14)
		numLbl.BackgroundTransparency = 1
		numLbl.FontFace = PILGRAMMED_FONT
		numLbl.TextSize = 11
		numLbl.TextXAlignment = Enum.TextXAlignment.Left
		numLbl.TextColor3 = Color3.fromRGB(238, 238, 244)
		numLbl.TextTransparency = 0.38
		numLbl.Text = tostring(i)
		numLbl.Active = false
		numLbl.ZIndex = 6
		numLbl.Parent = btn
		local numStroke = Instance.new("UIStroke")
		numStroke.Color = Color3.new(0, 0, 0)
		numStroke.Thickness = 1.3
		numStroke.Parent = numLbl

		local countLbl = Instance.new("TextLabel")
		countLbl.Name = "StackCount"
		countLbl.AnchorPoint = Vector2.new(1, 0)
		countLbl.Position = UDim2.new(1, -3, 0, 1)
		countLbl.Size = UDim2.fromOffset(24, 14)
		countLbl.BackgroundTransparency = 1
		countLbl.FontFace = PILGRAMMED_FONT
		countLbl.TextSize = 10
		countLbl.TextXAlignment = Enum.TextXAlignment.Right
		countLbl.TextColor3 = Color3.fromRGB(255, 236, 236)
		countLbl.Text = ""
		countLbl.Visible = false
		countLbl.Active = false
		countLbl.ZIndex = 7
		countLbl.Parent = btn
		local cStroke = Instance.new("UIStroke")
		cStroke.Color = Color3.new(0, 0, 0)
		cStroke.Thickness = 1.3
		cStroke.Parent = countLbl

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "WeaponName"
		nameLbl.AnchorPoint = Vector2.new(0.5, 1)
		nameLbl.Position = UDim2.new(0.5, 0, 1, -2)
		nameLbl.Size = UDim2.new(1, -4, 0, 11)
		nameLbl.BackgroundTransparency = 1
		nameLbl.FontFace = PILGRAMMED_FONT
		nameLbl.TextSize = 8
		nameLbl.TextColor3 = Color3.fromRGB(246, 238, 222)
		nameLbl.Text = ""
		nameLbl.Visible = false
		nameLbl.Active = false
		nameLbl.ZIndex = 6
		nameLbl.Parent = btn
		local nameStroke = Instance.new("UIStroke")
		nameStroke.Color = Color3.new(0, 0, 0)
		nameStroke.Thickness = 1.2
		nameStroke.Parent = nameLbl

		local cSweep = Instance.new("Frame")
		cSweep.Name = "ComboCooldownSweep"
		cSweep.AnchorPoint = Vector2.new(0, 1)
		cSweep.Position = UDim2.fromScale(0, 1)
		cSweep.Size = UDim2.fromScale(1, 0)
		cSweep.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
		cSweep.BackgroundTransparency = 0.52
		cSweep.BorderSizePixel = 0
		cSweep.Active = false
		cSweep.ZIndex = 5
		cSweep.Parent = btn

		local heavyBg, heavyTxt = createTimerBadge(btn, Color3.fromRGB(255, 194, 88), Color3.fromRGB(255, 224, 134))

		local slotIdx = i
		btn.Activated:Connect(function()
			if slots[slotIdx].weaponId ~= "" then
				onToggleSlot(slotIdx)
			end
		end)

		slots[i] = {
			btn = btn,
			rim = rim,
			numLbl = numLbl,
			nameLbl = nameLbl,
			countLbl = countLbl,
			iconContainer = iconContainer,
			comboSweep = cSweep,
			heavyBg = heavyBg,
			heavyTxt = heavyTxt,
			weaponId = "",
		}
	end

	lp:GetAttributeChangedSignal("Potions"):Connect(function()
		for _, sw in slots do
			if sw.weaponId == CombatConfig.HealthPotionId then
				refreshSlotVisual(sw)
			end
		end
	end)

	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local byH = cam.ViewportSize.Y / 1080
			local byW = (cam.ViewportSize.X * 0.92) / totalW
			deviceScale.Scale = math.clamp(math.min(byH, byW), 0.70, 1.12)
		end
	end
	updateScale()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local function applySlots(weaponIds: { string })
		for idx, sw in slots do
			local wid = weaponIds[idx] or ""
			if wid ~= sw.weaponId then
				sw.weaponId = wid
				buildIconForWeapon(sw.iconContainer, wid)
			end
			refreshSlotVisual(sw)
		end
	end

	applySlots({ CombatConfig.StarterWeaponId, CombatConfig.HealthPotionId, CombatConfig.MagicBranchId })

	local handle: HotbarHandle = {
		SetSlots = applySlots,
		SetEquippedWeapon = function(weaponId: string)
			equippedWeaponId = weaponId
			for _, sw in slots do
				refreshSlotVisual(sw)
			end
		end,
		UpdateHeavyCooldown = function(remaining: number, _total: number)
			for _, sw in slots do
				if WeaponCatalog.IsMelee(sw.weaponId) then
					if remaining > 0.05 then
						sw.heavyBg.Visible = true
						sw.heavyTxt.Text = string.format("%.1f", remaining)
					else
						sw.heavyBg.Visible = false
					end
				end
			end
		end,
		UpdateComboCooldown = function(remaining: number, total: number)
			for _, sw in slots do
				if WeaponCatalog.IsMelee(sw.weaponId) and remaining > 0.02 and total > 0 then
					sw.comboSweep.Size = UDim2.fromScale(1, math.clamp(remaining / total, 0, 1))
				else
					sw.comboSweep.Size = UDim2.fromScale(1, 0)
				end
			end
		end,
		UpdateBranchHeavyCooldown = function(remaining: number, _total: number)
			for _, sw in slots do
				if sw.weaponId == CombatConfig.MagicBranchId then
					if remaining > 0.05 then
						sw.heavyBg.Visible = true
						sw.heavyTxt.Text = string.format("%.1f", remaining)
					else
						sw.heavyBg.Visible = false
					end
				end
			end
		end,
	}

	return handle
end

return PilgrammedHotbarHud
