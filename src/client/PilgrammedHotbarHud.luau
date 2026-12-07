--!strict
-- Authentic 9-Slot Pilgrammed Text-First Hotbar UI (matching user's revised mockup & pilgrammed-ui):
--   - Deep dark charcoal boxes (#16161C), 0px sharp corners, organic hand-inked double white-on-black frame
--   - Centered top slot number (1..9) + crisp wrapped serif Item Name in exact Pilgrammed Rarity color
--     (zero cartoon icon clutter — identical to Pilgrammed's "1 / Old Sword" slot layout!)
--   - Clean combo cooldown sweep, Heavy (R) timer badge, and stack counter on consumables.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local SLOT_SIZE = 58
local SLOT_GAP = 6

local PilgrammedHotbarHud = {}

export type HotbarHandle = {
	SetSlots: (weaponIds: { string }) -> (),
	SetEquippedWeapon: (weaponId: string) -> (),
	UpdateHeavyCooldown: (remaining: number, total: number) -> (),
	UpdateComboCooldown: (remaining: number, total: number) -> (),
	UpdateBranchHeavyCooldown: (remaining: number, total: number) -> (),
}

type SlotWidget = {
	holder: Frame,
	btn: TextButton,
	rim: UIStroke,
	outerRim: UIStroke,
	numLbl: TextLabel,
	nameLbl: TextLabel,
	countLbl: TextLabel,
	comboSweep: Frame,
	heavyBg: Frame,
	heavyTxt: TextLabel,
	weaponId: string,
}

local function createTimerBadge(parent: Instance, strokeCol: Color3, textCol: Color3): (Frame, TextLabel)
	local bg = Instance.new("Frame")
	bg.Name = "HeavyBadgeBg"
	bg.AnchorPoint = Vector2.new(1, 0)
	bg.Position = UDim2.new(1, -2, 0, 2)
	bg.Size = UDim2.fromOffset(22, 13)
	bg.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
	bg.BackgroundTransparency = 0.12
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

local function addSketchyCornerNotches(parent: GuiObject)
	-- Subtle hand-inked outer corner accent pips evoking Pilgrammed's sketchy white-on-black frame
	local coords = {
		{ ax = 0, ay = 0, px = 0, py = 0 },
		{ ax = 1, ay = 0, px = 0, py = 0 },
		{ ax = 0, ay = 1, px = 0, py = 0 },
		{ ax = 1, ay = 1, px = 0, py = 0 },
	}
	for idx, c in coords do
		local notch = Instance.new("Frame")
		notch.Name = "CornerPip" .. tostring(idx)
		notch.AnchorPoint = Vector2.new(c.ax, c.ay)
		notch.Position = UDim2.new(c.ax, c.px, c.ay, c.py)
		notch.Size = UDim2.fromOffset(4, 4)
		notch.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
		notch.BorderSizePixel = 0
		notch.Active = false
		notch.ZIndex = 6
		notch.Parent = parent
	end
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
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	local count = CombatConfig.HotbarSlotCount
	local totalW = count * SLOT_SIZE + (count - 1) * SLOT_GAP

	local row = Instance.new("Frame")
	row.Name = "HotbarRow"
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, -22)
	row.Size = UDim2.fromOffset(totalW, SLOT_SIZE + 6)
	row.BackgroundTransparency = 1
	row.Active = false
	row.Parent = gui

	local deviceScale = Instance.new("UIScale")
	deviceScale.Scale = 1
	deviceScale.Parent = row

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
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

		sw.btn.Position = if equipped then UDim2.fromOffset(0, -3) else UDim2.fromOffset(0, 0)
		sw.btn.BackgroundTransparency = if equipped then 0.04 elseif filled then 0.10 else 0.24
		sw.numLbl.TextTransparency = if filled then 0 else 0.42

		if equipped then
			if wid == "MagicBranch" then
				sw.rim.Color = Color3.fromRGB(128, 228, 255)
				sw.btn.BackgroundColor3 = Color3.fromRGB(24, 34, 48)
			elseif wid == "HealthPotion" then
				sw.rim.Color = Color3.fromRGB(255, 134, 146)
				sw.btn.BackgroundColor3 = Color3.fromRGB(44, 22, 28)
			else
				sw.rim.Color = Color3.fromRGB(255, 252, 236)
				sw.btn.BackgroundColor3 = Color3.fromRGB(44, 44, 54)
			end
			sw.rim.Thickness = 2.4
			sw.rim.Transparency = 0
		elseif spec then
			sw.rim.Color = Color3.fromRGB(238, 238, 246)
			sw.rim.Thickness = 1.8
			sw.rim.Transparency = 0.08
			sw.btn.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
		else
			sw.rim.Color = Color3.fromRGB(224, 224, 234)
			sw.rim.Thickness = 1.6
			sw.rim.Transparency = 0.22
			sw.btn.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
		end

		if spec then
			sw.nameLbl.Visible = true
			sw.nameLbl.Text = spec.displayName
			-- Authentic Pilgrammed rarity colors matching mockup ("Old Sword" ivory, "Magic Branch" cyan, etc.)
			if wid == "MagicBranch" then
				sw.nameLbl.TextColor3 = Color3.fromRGB(118, 228, 255)
			elseif wid == "HealthPotion" then
				sw.nameLbl.TextColor3 = Color3.fromRGB(255, 138, 146)
			elseif wid == "CopperSword" then
				sw.nameLbl.TextColor3 = Color3.fromRGB(255, 192, 122)
			else
				sw.nameLbl.TextColor3 = Color3.fromRGB(244, 242, 236)
			end
		else
			sw.nameLbl.Visible = false
			sw.nameLbl.Text = ""
		end

		if wid == CombatConfig.HealthPotionId then
			local pots = (lp:GetAttribute("Potions") :: number?) or 0
			sw.countLbl.Visible = true
			sw.countLbl.Text = "x" .. tostring(pots)
			sw.countLbl.TextColor3 = if pots > 0 then Color3.fromRGB(255, 234, 234) else Color3.fromRGB(156, 118, 122)
		else
			sw.countLbl.Visible = false
		end

		local badgeStroke = sw.heavyBg:FindFirstChildOfClass("UIStroke")
		if wid == "MagicBranch" then
			if badgeStroke then
				badgeStroke.Color = Color3.fromRGB(92, 218, 255)
			end
			sw.heavyTxt.TextColor3 = Color3.fromRGB(190, 244, 255)
		else
			if badgeStroke then
				badgeStroke.Color = Color3.fromRGB(255, 200, 96)
			end
			sw.heavyTxt.TextColor3 = Color3.fromRGB(255, 228, 142)
		end
	end

	for i = 1, count do
		-- Fixed slot wrapper so equipped slot can lift -3px cleanly without shifting UIListLayout!
		local holder = Instance.new("Frame")
		holder.Name = "SlotWrap" .. tostring(i)
		holder.LayoutOrder = i
		holder.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		holder.BackgroundTransparency = 1
		holder.Active = false
		holder.Parent = row

		local btn = Instance.new("TextButton")
		btn.Name = "Slot" .. tostring(i)
		btn.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
		btn.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
		btn.BackgroundTransparency = 0.24
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ClipsDescendants = false
		btn.Parent = holder

		-- Thick outer black ink outline (gives Pilgrammed hand-drawn silhouette against bright sky/grass!)
		local outerRim = Instance.new("UIStroke")
		outerRim.Name = "OuterBlackRim"
		outerRim.Color = Color3.fromRGB(6, 6, 8)
		outerRim.Thickness = 3.2
		outerRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outerRim.Parent = btn

		-- Crisp white inner frame right inside the black outline
		local innerFrame = Instance.new("Frame")
		innerFrame.Name = "WhiteInnerFrame"
		innerFrame.Position = UDim2.fromOffset(1, 1)
		innerFrame.Size = UDim2.new(1, -2, 1, -2)
		innerFrame.BackgroundTransparency = 1
		innerFrame.Active = false
		innerFrame.ZIndex = 4
		innerFrame.Parent = btn

		local rim = Instance.new("UIStroke")
		rim.Name = "SlotRim"
		rim.Color = Color3.fromRGB(234, 234, 242)
		rim.Thickness = 1.6
		rim.Transparency = 0.22
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = innerFrame

		addSketchyCornerNotches(btn)

		-- Top-center crisp serif slot number (exact Pilgrammed mockup style: "1" above "Old Sword")
		local numLbl = Instance.new("TextLabel")
		numLbl.Name = "SlotNumber"
		numLbl.AnchorPoint = Vector2.new(0.5, 0)
		numLbl.Position = UDim2.new(0.5, 0, 0, 2)
		numLbl.Size = UDim2.fromOffset(24, 15)
		numLbl.BackgroundTransparency = 1
		numLbl.FontFace = PILGRAMMED_FONT
		numLbl.TextSize = 12
		numLbl.TextXAlignment = Enum.TextXAlignment.Center
		numLbl.TextColor3 = Color3.fromRGB(240, 240, 248)
		numLbl.TextTransparency = 0.42
		numLbl.Text = tostring(i)
		numLbl.Active = false
		numLbl.ZIndex = 6
		numLbl.Parent = btn
		local numStroke = Instance.new("UIStroke")
		numStroke.Color = Color3.new(0, 0, 0)
		numStroke.Thickness = 1.6
		numStroke.Parent = numLbl

		-- Centered multi-line serif item name filling the slot cleanly (Pilgrammed text-first slot!)
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "WeaponName"
		nameLbl.Position = UDim2.fromOffset(3, 15)
		nameLbl.Size = UDim2.new(1, -6, 1, -17)
		nameLbl.BackgroundTransparency = 1
		nameLbl.FontFace = PILGRAMMED_FONT
		nameLbl.TextSize = 14
		nameLbl.TextScaled = true
		nameLbl.TextWrapped = true
		nameLbl.TextXAlignment = Enum.TextXAlignment.Center
		nameLbl.TextYAlignment = Enum.TextYAlignment.Center
		nameLbl.TextColor3 = Color3.fromRGB(246, 244, 238)
		nameLbl.Text = ""
		nameLbl.Visible = false
		nameLbl.Active = false
		nameLbl.ZIndex = 6
		nameLbl.Parent = btn
		local nameSizeLimit = Instance.new("UITextSizeConstraint")
		nameSizeLimit.MinTextSize = 11
		nameSizeLimit.MaxTextSize = 15
		nameSizeLimit.Parent = nameLbl
		local nameStroke = Instance.new("UIStroke")
		nameStroke.Color = Color3.new(0, 0, 0)
		nameStroke.Thickness = 1.8
		nameStroke.Parent = nameLbl

		-- Bottom-right stack counter (e.g. x2 on Health Potion)
		local countLbl = Instance.new("TextLabel")
		countLbl.Name = "StackCount"
		countLbl.AnchorPoint = Vector2.new(1, 1)
		countLbl.Position = UDim2.new(1, -3, 1, -2)
		countLbl.Size = UDim2.fromOffset(26, 13)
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
		cStroke.Thickness = 1.4
		cStroke.Parent = countLbl

		-- Cooldown sweep clipped cleanly inside slot interior
		local sweepClip = Instance.new("Frame")
		sweepClip.Name = "SweepClip"
		sweepClip.Position = UDim2.fromOffset(2, 2)
		sweepClip.Size = UDim2.new(1, -4, 1, -4)
		sweepClip.BackgroundTransparency = 1
		sweepClip.ClipsDescendants = true
		sweepClip.Active = false
		sweepClip.ZIndex = 5
		sweepClip.Parent = btn

		local cSweep = Instance.new("Frame")
		cSweep.Name = "ComboCooldownSweep"
		cSweep.AnchorPoint = Vector2.new(0, 1)
		cSweep.Position = UDim2.fromScale(0, 1)
		cSweep.Size = UDim2.fromScale(1, 0)
		cSweep.BackgroundColor3 = Color3.fromRGB(12, 12, 20)
		cSweep.BackgroundTransparency = 0.48
		cSweep.BorderSizePixel = 0
		cSweep.Active = false
		cSweep.ZIndex = 5
		cSweep.Parent = sweepClip

		local heavyBg, heavyTxt = createTimerBadge(btn, Color3.fromRGB(255, 200, 96), Color3.fromRGB(255, 228, 142))

		local slotIdx = i
		btn.Activated:Connect(function()
			if slots[slotIdx].weaponId ~= "" then
				onToggleSlot(slotIdx)
			end
		end)

		slots[i] = {
			holder = holder,
			btn = btn,
			rim = rim,
			outerRim = outerRim,
			numLbl = numLbl,
			nameLbl = nameLbl,
			countLbl = countLbl,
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
			local userScale = math.clamp((lp:GetAttribute("SettingHudScale") :: number?) or 1.0, 0.75, 1.40)
			local byH = cam.ViewportSize.Y / 1080
			local byW = (cam.ViewportSize.X * 0.90) / totalW
			local baseSc = math.clamp(math.min(byH, byW), 0.70, 1.12)
			local maxFit = (cam.ViewportSize.X * 0.94) / totalW
			local finalSc = math.clamp(math.min(baseSc * userScale, maxFit), 0.56, 1.48)
			deviceScale.Scale = finalSc
			row.Position = UDim2.new(0.5, 0, 1, -math.floor(18 * finalSc + 4))
		end
	end
	updateScale()
	lp:GetAttributeChangedSignal("SettingHudScale"):Connect(updateScale)
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local function applySlots(weaponIds: { string })
		for idx, sw in slots do
			sw.weaponId = weaponIds[idx] or ""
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
