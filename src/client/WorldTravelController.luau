--!strict
-- Client World Presentation & Fast Travel UI Controller:
--   - Smooth Zone Banner & Lighting crossfade driven purely by WorldZones.ResolveZone (zero Touched)
--   - Pilgrammed-styled Mirror Warp destination modal + white flash effect
--   - Remaps ProximityPrompt GamepadKeyCode away from ability buttons (pilgrammed-npc-quests)

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local LocalPlayer = Players.LocalPlayer
local SERIF_BASE = Font.fromEnum(Enum.Font.Merriweather)
local PILGRAMMED_FONT = Font.new(SERIF_BASE.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local WorldTravelController = {}

local function remapPromptKey(inst: Instance)
	if inst:IsA("ProximityPrompt") and inst.GamepadKeyCode == Enum.KeyCode.ButtonX then
		inst.GamepadKeyCode = Enum.KeyCode.ButtonY
	end
end

local started = false

function WorldTravelController.Start(onToast: ((msg: string, col: Color3?) -> ())?)
	if started then
		return
	end
	started = true

	-- Global GamepadKeyCode safety per ProximityPrompt Gamepad Keys note
	for _, desc in workspace:GetDescendants() do
		remapPromptKey(desc)
	end
	workspace.DescendantAdded:Connect(remapPromptKey)
	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		remapPromptKey(prompt)
	end)

	local worldTravel = Net.WaitForWorldTravelEvent()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local old = playerGui:FindFirstChild("PilgrammedWorldGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedWorldGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	-- Subtle Pilgrammed Top-Center Zone Banner
	local zoneBanner = Instance.new("Frame")
	zoneBanner.Name = "ZoneBanner"
	zoneBanner.AnchorPoint = Vector2.new(0.5, 0)
	zoneBanner.Position = UDim2.new(0.5, 0, 0, 14)
	zoneBanner.Size = UDim2.fromOffset(300, 46)
	zoneBanner.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
	zoneBanner.BackgroundTransparency = 1
	zoneBanner.BorderSizePixel = 0
	zoneBanner.Visible = false
	zoneBanner.Active = false
	zoneBanner.Parent = gui

	local zbTitle = Instance.new("TextLabel")
	zbTitle.Size = UDim2.new(1, 0, 0, 26)
	zbTitle.BackgroundTransparency = 1
	zbTitle.FontFace = PILGRAMMED_FONT
	zbTitle.TextSize = 22
	zbTitle.TextColor3 = Color3.fromRGB(255, 240, 204)
	zbTitle.Text = ""
	zbTitle.TextTransparency = 1
	zbTitle.Active = false
	zbTitle.Parent = zoneBanner

	local zbTitleStroke = Instance.new("UIStroke")
	zbTitleStroke.Color = Color3.new(0, 0, 0)
	zbTitleStroke.Thickness = 2
	zbTitleStroke.Transparency = 1
	zbTitleStroke.Parent = zbTitle

	local zbSub = Instance.new("TextLabel")
	zbSub.Position = UDim2.fromOffset(0, 25)
	zbSub.Size = UDim2.new(1, 0, 0, 18)
	zbSub.BackgroundTransparency = 1
	zbSub.FontFace = PILGRAMMED_FONT
	zbSub.TextSize = 13
	zbSub.TextColor3 = Color3.fromRGB(204, 224, 238)
	zbSub.Text = ""
	zbSub.TextTransparency = 1
	zbSub.Active = false
	zbSub.Parent = zoneBanner

	local zbSubStroke = Instance.new("UIStroke")
	zbSubStroke.Color = Color3.new(0, 0, 0)
	zbSubStroke.Thickness = 1.5
	zbSubStroke.Transparency = 1
	zbSubStroke.Parent = zbSub

	-- Mirror Warp Flash Overlay (brief Pilgrammed white flash on teleport)
	local flashFrame = Instance.new("Frame")
	flashFrame.Name = "MirrorFlash"
	flashFrame.Size = UDim2.fromScale(1.4, 1.4)
	flashFrame.Position = UDim2.fromScale(-0.2, -0.2)
	flashFrame.BackgroundColor3 = Color3.fromRGB(242, 250, 255)
	flashFrame.BackgroundTransparency = 1
	flashFrame.BorderSizePixel = 0
	flashFrame.Active = false
	flashFrame.ZIndex = 20
	flashFrame.Parent = gui

	-- Mirror Destination Modal
	local mirrorModal = Instance.new("Frame")
	mirrorModal.Name = "MirrorWarpModal"
	mirrorModal.AnchorPoint = Vector2.new(0.5, 0.5)
	mirrorModal.Position = UDim2.fromScale(0.5, 0.46)
	mirrorModal.Size = UDim2.fromOffset(368, 326)
	mirrorModal.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
	mirrorModal.BackgroundTransparency = 0.08
	mirrorModal.BorderSizePixel = 0
	mirrorModal.Visible = false
	mirrorModal.ZIndex = 12
	mirrorModal.Parent = gui

	local mRim = Instance.new("UIStroke")
	mRim.Color = Color3.fromRGB(168, 226, 255)
	mRim.Thickness = 2
	mRim.Parent = mirrorModal

	local mTitle = Instance.new("TextLabel")
	mTitle.Position = UDim2.fromOffset(14, 10)
	mTitle.Size = UDim2.new(1, -50, 0, 26)
	mTitle.BackgroundTransparency = 1
	mTitle.FontFace = PILGRAMMED_FONT
	mTitle.TextSize = 18
	mTitle.TextXAlignment = Enum.TextXAlignment.Left
	mTitle.TextColor3 = Color3.fromRGB(204, 242, 255)
	mTitle.Text = "Mirror Warp"
	mTitle.ZIndex = 13
	mTitle.Parent = mirrorModal

	local mClose = Instance.new("TextButton")
	mClose.AnchorPoint = Vector2.new(1, 0)
	mClose.Position = UDim2.new(1, -10, 0, 10)
	mClose.Size = UDim2.fromOffset(28, 26)
	mClose.BackgroundColor3 = Color3.fromRGB(48, 28, 34)
	mClose.BorderSizePixel = 0
	mClose.FontFace = PILGRAMMED_FONT
	mClose.TextSize = 15
	mClose.TextColor3 = Color3.new(1, 1, 1)
	mClose.Text = "X"
	mClose.ZIndex = 13
	mClose.Parent = mirrorModal
	mClose.Activated:Connect(function()
		mirrorModal.Visible = false
	end)

	local mList = Instance.new("ScrollingFrame")
	mList.Position = UDim2.fromOffset(14, 46)
	mList.Size = UDim2.new(1, -28, 1, -60)
	mList.BackgroundTransparency = 1
	mList.BorderSizePixel = 0
	mList.ScrollBarThickness = 5
	mList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	mList.CanvasSize = UDim2.new(0, 0, 0, 0)
	mList.ZIndex = 13
	mList.Parent = mirrorModal

	local mLayout = Instance.new("UIListLayout")
	mLayout.Padding = UDim.new(0, 8)
	mLayout.SortOrder = Enum.SortOrder.LayoutOrder
	mLayout.Parent = mList

	local bannerToken = 0
	local function showZoneBanner(zone: WorldZones.ZoneDef)
		bannerToken += 1
		local tok = bannerToken
		zoneBanner.Visible = true
		zbTitle.Text = zone.displayName
		zbTitle.TextColor3 = zone.accentColor
		zbSub.Text = if zone.safeZone then (zone.subtitle .. "  [Safe Zone]") else zone.subtitle

		zbTitle.TextTransparency = 1
		zbTitleStroke.Transparency = 1
		zbSub.TextTransparency = 1
		zbSubStroke.Transparency = 1

		local fadeIn = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(zbTitle, fadeIn, { TextTransparency = 0 }):Play()
		TweenService:Create(zbTitleStroke, fadeIn, { Transparency = 0 }):Play()
		TweenService:Create(zbSub, fadeIn, { TextTransparency = 0 }):Play()
		TweenService:Create(zbSubStroke, fadeIn, { Transparency = 0 }):Play()

		task.delay(2.4, function()
			if bannerToken ~= tok then
				return
			end
			local fadeOut = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(zbTitle, fadeOut, { TextTransparency = 1 }):Play()
			TweenService:Create(zbTitleStroke, fadeOut, { Transparency = 1 }):Play()
			TweenService:Create(zbSub, fadeOut, { TextTransparency = 1 }):Play()
			TweenService:Create(zbSubStroke, fadeOut, { Transparency = 1 }):Play()
			task.delay(0.5, function()
				if bannerToken == tok then
					zoneBanner.Visible = false
				end
			end)
		end)
	end

	local function triggerWarpFlash()
		if GuiService.ReducedMotionEnabled then
			return
		end
		flashFrame.BackgroundTransparency = 0.08
		TweenService:Create(flashFrame, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
	end

	local function openMirrorModal(sourceMirrorId: string, unlockedIds: { string })
		for _, ch in mList:GetChildren() do
			if ch:IsA("TextButton") or ch:IsA("TextLabel") then
				ch:Destroy()
			end
		end

		local order = 0
		for id, def in WorldZones.Mirrors do
			order += 1
			local isUnlocked = table.find(unlockedIds, id) ~= nil
			local isHere = (id == sourceMirrorId)

			local btn = Instance.new("TextButton")
			btn.LayoutOrder = order
			btn.Size = UDim2.new(1, 0, 0, 44)
			btn.BorderSizePixel = 0
			btn.AutoButtonColor = isUnlocked and not isHere
			btn.FontFace = PILGRAMMED_FONT
			btn.TextSize = 14
			btn.ZIndex = 14
			btn.Parent = mList

			local st = Instance.new("UIStroke")
			st.Thickness = 1.4
			st.Parent = btn

			if isHere then
				btn.BackgroundColor3 = Color3.fromRGB(32, 44, 54)
				btn.TextColor3 = Color3.fromRGB(168, 224, 245)
				btn.Text = def.displayName .. "  (Current Mirror)"
				st.Color = Color3.fromRGB(118, 186, 220)
			elseif isUnlocked then
				btn.BackgroundColor3 = Color3.fromRGB(34, 48, 66)
				btn.TextColor3 = Color3.new(1, 1, 1)
				btn.Text = "Warp -> " .. def.displayName .. "  [" .. def.zoneName .. "]"
				st.Color = Color3.fromRGB(142, 226, 255)
				btn.Activated:Connect(function()
					mirrorModal.Visible = false
					worldTravel:FireServer("WarpMirror", sourceMirrorId, id)
				end)
			else
				btn.BackgroundColor3 = Color3.fromRGB(26, 24, 30)
				btn.TextColor3 = Color3.fromRGB(140, 140, 152)
				btn.Text = "Locked (" .. def.displayName .. " — Discover in " .. def.zoneName .. ")"
				st.Color = Color3.fromRGB(74, 72, 82)
			end
		end

		mirrorModal.Visible = true
	end

	worldTravel.OnClientEvent:Connect(function(kind: unknown, arg1: unknown, arg2: unknown)
		if kind == "Toast" and typeof(arg1) == "string" then
			if onToast then
				onToast(arg1, if typeof(arg2) == "Color3" then arg2 else nil)
			end
		elseif kind == "WarpFlash" then
			mirrorModal.Visible = false
			triggerWarpFlash()
		elseif kind == "OpenMirrorMenu" and typeof(arg1) == "string" and typeof(arg2) == "table" then
			openMirrorModal(arg1, arg2 :: { string })
		end
	end)

	-- Single-owner Pilgrammed Lighting + Atmosphere + ColorCorrection crossfade (pilgrammed-world 3.2)
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		local na = Instance.new("Atmosphere")
		na.Name = "PilgrammedAtmosphere"
		na.Offset = 0.14
		na.Glare = 0.08
		na.Parent = Lighting
		atmo = na
	end
	local cc = Lighting:FindFirstChild("PilgrammedColorGrade")
	if not (cc and cc:IsA("ColorCorrectionEffect")) then
		local ncc = Instance.new("ColorCorrectionEffect")
		ncc.Name = "PilgrammedColorGrade"
		ncc.Enabled = true
		ncc.Parent = Lighting
		cc = ncc
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = 0.32
		bloom.Size = 18
		bloom.Threshold = 1.25
	end
	local sunRays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if sunRays then
		sunRays.Intensity = 0.055
		sunRays.Spread = 0.55
	end
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.Enabled = false -- Keep crisp Pilgrammed distant hills & landmarks sharp!
	end

	local activeZoneId = ""
	local function applyLightingPreset(zone: WorldZones.ZoneDef, immediate: boolean)
		local tweenTime = if immediate then 0.05 else 0.95
		local ti = TweenInfo.new(tweenTime, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		TweenService:Create(Lighting, ti, {
			Ambient = zone.ambientColor,
			OutdoorAmbient = zone.outdoorAmbient,
			Brightness = zone.brightness,
			ClockTime = zone.clockTime,
		}):Play()
		if atmo then
			TweenService:Create(atmo, ti, {
				Density = zone.atmoDensity,
				Haze = zone.atmoHaze,
				Color = zone.atmoColor,
				Decay = zone.atmoDecay,
			}):Play()
		end
		if cc and cc:IsA("ColorCorrectionEffect") then
			TweenService:Create(cc, ti, {
				Saturation = zone.ccSaturation,
				Contrast = zone.ccContrast,
			}):Play()
		end
	end

	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			local z = WorldZones.ResolveZone(hrp.Position, if activeZoneId ~= "" then activeZoneId else nil)
			if z.id ~= activeZoneId then
				local first = (activeZoneId == "")
				activeZoneId = z.id
				applyLightingPreset(z, first)
				showZoneBanner(z)
			end
			if mirrorModal.Visible then
				-- Auto-close mirror UI if player walks away
				local nearAny = false
				for _, m in WorldZones.Mirrors do
					if (hrp.Position - m.interactPos).Magnitude <= 18 then
						nearAny = true
						break
					end
				end
				if not nearAny then
					mirrorModal.Visible = false
				end
			end
		end
	end)
end

return WorldTravelController
