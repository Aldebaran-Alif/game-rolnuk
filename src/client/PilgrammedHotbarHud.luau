--!strict
-- Pilgrammed-inspired bottom Hotbar UI sitting cleanly in the 84px reserved space
-- beneath the Health & Mana bars. Disables Roblox's default Backpack GUI and displays:
--   Slot 1: Wooden Sword (procedural sword icon, combo sweep + R spin timer)
--   Slot 2: Magic Branch (procedural Y-branch + glowing cyan mana orb icon + R heavy orb timer)
--   Slots 3-5: Ready for future weapons/items.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local SLOT_SIZE = 56
local SLOT_GAP = 8

local PilgrammedHotbarHud = {}

export type HotbarHandle = {
	SetEquippedWeapon: (weaponId: string) -> (),
	UpdateHeavyCooldown: (remaining: number, total: number) -> (),
	UpdateComboCooldown: (remaining: number, total: number) -> (),
	UpdateBranchHeavyCooldown: (remaining: number, total: number) -> (),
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
		st.Thickness = 1.2
		st.Parent = f
	end
	return f
end

-- Crisp procedural Wooden Sword icon inside Hotbar Slot 1
local function buildWoodenSwordIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "SwordIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.45, 0)
	holder.Size = UDim2.fromOffset(38, 38)
	holder.Rotation = -45
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local darkOut = Color3.fromRGB(24, 16, 10)
	iconPart(holder, "Tip", 19, 4, 5, 5, 0, Color3.fromRGB(198, 152, 98), 2, darkOut)
	iconPart(holder, "Blade", 19, 14, 7, 19, 0, Color3.fromRGB(184, 138, 86), 2, darkOut)
	iconPart(holder, "Ridge", 19, 14, 2, 16, 0, Color3.fromRGB(142, 98, 54), 3, nil)
	iconPart(holder, "Guard", 19, 25, 17, 4, 0, Color3.fromRGB(132, 88, 48), 4, darkOut)
	iconPart(holder, "Grip", 19, 31, 4, 9, 0, Color3.fromRGB(78, 52, 34), 3, darkOut)
	iconPart(holder, "Pommel", 19, 36, 6, 4, 0, Color3.fromRGB(112, 74, 40), 4, darkOut)
end

-- Crisp procedural Y-forked Magic Branch + glowing blue mana orb icon inside Hotbar Slot 2
local function buildMagicBranchIcon(parent: Instance)
	local holder = Instance.new("Frame")
	holder.Name = "BranchIcon"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.45, 0)
	holder.Size = UDim2.fromOffset(38, 38)
	holder.Rotation = -38
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = parent

	local barkOut = Color3.fromRGB(24, 14, 8)
	-- Main stem + forked Y branches
	iconPart(holder, "Stem", 19, 27, 5, 17, 0, Color3.fromRGB(112, 74, 42), 2, barkOut)
	iconPart(holder, "ForkL", 13, 13, 4, 15, -26, Color3.fromRGB(134, 90, 52), 2, barkOut)
	iconPart(holder, "ForkR", 25, 13, 4, 15, 26, Color3.fromRGB(134, 90, 52), 2, barkOut)

	-- Glowing cyan mana orb nestled inside the Y-fork
	local halo = iconPart(holder, "ManaHalo", 19, 11, 13, 13, 0, Color3.fromRGB(54, 194, 255), 3, nil)
	halo.BackgroundTransparency = 0.45
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(1, 0)
	hc.Parent = halo

	local orb = iconPart(holder, "ManaOrb", 19, 11, 8, 8, 0, Color3.fromRGB(216, 248, 255), 4, Color3.fromRGB(48, 178, 255))
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(1, 0)
	oc.Parent = orb
end

local function createTimerBadge(parent: Instance, strokeCol: Color3, textCol: Color3): (Frame, TextLabel)
	local bg = Instance.new("Frame")
	bg.Name = "HeavyBadgeBg"
	bg.AnchorPoint = Vector2.new(1, 0)
	bg.Position = UDim2.new(1, -3, 0, 3)
	bg.Size = UDim2.fromOffset(26, 15)
	bg.BackgroundColor3 = Color3.fromRGB(24, 20, 30)
	bg.BackgroundTransparency = 0.14
	bg.BorderSizePixel = 0
	bg.Visible = false
	bg.Active = false
	bg.ZIndex = 7
	bg.Parent = parent

	local st = Instance.new("UIStroke")
	st.Color = strokeCol
	st.Thickness = 1.1
	st.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Name = "HeavyTimer"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = PILGRAMMED_FONT
	lbl.TextSize = 10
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
	row.Position = UDim2.new(0.5, 0, 1, -14)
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

	local slot1Stroke: UIStroke? = nil
	local slot1Bg: TextButton? = nil
	local slot2Stroke: UIStroke? = nil
	local slot2Bg: TextButton? = nil

	local swordHeavyBg: Frame? = nil
	local swordHeavyTxt: TextLabel? = nil
	local comboSweep: Frame? = nil

	local branchHeavyBg: Frame? = nil
	local branchHeavyTxt: TextLabel? = nil

	for i = 1, count do
		local filled = (i == 1 or i == 2)
		local btn = Instance.new("TextButton")
		btn.Name = "Slot" .. tostring(i)
		btn.LayoutOrder = i
		btn.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		btn.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
		btn.BackgroundTransparency = if filled then 0.14 else 0.36
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ClipsDescendants = true
		btn.Parent = row

		local rim = Instance.new("UIStroke")
		rim.Name = "SlotRim"
		rim.Color = Color3.fromRGB(224, 224, 232)
		rim.Thickness = 1.6
		rim.Transparency = if filled then 0.14 else 0.45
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
		innerStroke.Color = Color3.fromRGB(10, 8, 14)
		innerStroke.Thickness = 1.6
		innerStroke.Parent = innerFrame

		local numLbl = Instance.new("TextLabel")
		numLbl.Name = "SlotNumber"
		numLbl.Position = UDim2.fromOffset(4, 2)
		numLbl.Size = UDim2.fromOffset(16, 16)
		numLbl.BackgroundTransparency = 1
		numLbl.FontFace = PILGRAMMED_FONT
		numLbl.TextSize = 12
		numLbl.TextXAlignment = Enum.TextXAlignment.Left
		numLbl.TextColor3 = Color3.fromRGB(235, 235, 242)
		numLbl.TextTransparency = if filled then 0 else 0.4
		numLbl.Text = tostring(i)
		numLbl.Active = false
		numLbl.ZIndex = 6
		numLbl.Parent = btn

		local numStroke = Instance.new("UIStroke")
		numStroke.Color = Color3.new(0, 0, 0)
		numStroke.Thickness = 1.4
		numStroke.Parent = numLbl

		if i == 1 or i == 2 then
			local caption = if i == 1 then "Wooden" else "Branch"
			local nameLbl = Instance.new("TextLabel")
			nameLbl.Name = "WeaponName"
			nameLbl.AnchorPoint = Vector2.new(0.5, 1)
			nameLbl.Position = UDim2.new(0.5, 0, 1, -2)
			nameLbl.Size = UDim2.new(1, -4, 0, 13)
			nameLbl.BackgroundTransparency = 1
			nameLbl.FontFace = PILGRAMMED_FONT
			nameLbl.TextSize = 9
			nameLbl.TextColor3 = if i == 1 then Color3.fromRGB(246, 238, 222) else Color3.fromRGB(206, 242, 255)
			nameLbl.Text = caption
			nameLbl.Active = false
			nameLbl.ZIndex = 6
			nameLbl.Parent = btn

			local nameStroke = Instance.new("UIStroke")
			nameStroke.Color = Color3.new(0, 0, 0)
			nameStroke.Thickness = 1.3
			nameStroke.Parent = nameLbl

			local slotIdx = i
			btn.Activated:Connect(function()
				onToggleSlot(slotIdx)
			end)
		end

		if i == 1 then
			slot1Stroke = rim
			slot1Bg = btn
			buildWoodenSwordIcon(btn)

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
			comboSweep = cSweep

			swordHeavyBg, swordHeavyTxt = createTimerBadge(btn, Color3.fromRGB(255, 194, 88), Color3.fromRGB(255, 224, 134))
		elseif i == 2 then
			slot2Stroke = rim
			slot2Bg = btn
			buildMagicBranchIcon(btn)
			branchHeavyBg, branchHeavyTxt = createTimerBadge(btn, Color3.fromRGB(86, 212, 255), Color3.fromRGB(186, 242, 255))
		end
	end

	local function updateScale()
		local cam = workspace.CurrentCamera
		if cam then
			local byH = cam.ViewportSize.Y / 1080
			local byW = (cam.ViewportSize.X * 0.90) / totalW
			deviceScale.Scale = math.clamp(math.min(byH, byW), 0.72, 1.15)
		end
	end
	updateScale()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local handle: HotbarHandle = {
		SetEquippedWeapon = function(weaponId: string)
			local isSword = (weaponId == CombatConfig.StarterWeaponId)
			local isBranch = (weaponId == CombatConfig.MagicBranchId)

			if slot1Stroke and slot1Bg then
				slot1Stroke.Color = if isSword then Color3.fromRGB(255, 224, 118) else Color3.fromRGB(224, 224, 232)
				slot1Stroke.Thickness = if isSword then 2.2 else 1.6
				slot1Stroke.Transparency = if isSword then 0.0 else 0.16
				slot1Bg.BackgroundColor3 = if isSword then Color3.fromRGB(44, 34, 26) else Color3.fromRGB(20, 18, 24)
			end
			if slot2Stroke and slot2Bg then
				slot2Stroke.Color = if isBranch then Color3.fromRGB(108, 224, 255) else Color3.fromRGB(224, 224, 232)
				slot2Stroke.Thickness = if isBranch then 2.2 else 1.6
				slot2Stroke.Transparency = if isBranch then 0.0 else 0.16
				slot2Bg.BackgroundColor3 = if isBranch then Color3.fromRGB(22, 34, 48) else Color3.fromRGB(20, 18, 24)
			end
		end,
		UpdateHeavyCooldown = function(remaining: number, _total: number)
			if not (swordHeavyBg and swordHeavyTxt) then
				return
			end
			if remaining > 0.05 then
				swordHeavyBg.Visible = true
				swordHeavyTxt.Text = string.format("%.1f", remaining)
			else
				swordHeavyBg.Visible = false
			end
		end,
		UpdateComboCooldown = function(remaining: number, total: number)
			if not comboSweep then
				return
			end
			if remaining > 0.02 and total > 0 then
				comboSweep.Size = UDim2.fromScale(1, math.clamp(remaining / total, 0, 1))
			else
				comboSweep.Size = UDim2.fromScale(1, 0)
			end
		end,
		UpdateBranchHeavyCooldown = function(remaining: number, _total: number)
			if not (branchHeavyBg and branchHeavyTxt) then
				return
			end
			if remaining > 0.05 then
				branchHeavyBg.Visible = true
				branchHeavyTxt.Text = string.format("%.1f", remaining)
			else
				branchHeavyBg.Visible = false
			end
		end,
	}

	return handle
end

return PilgrammedHotbarHud
