--!strict
-- Authentic Pilgrammed Book / Encyclopedia UI (pilgrammed-ui + pilgrammed-enemies-ai):
--   - Matches Pilgrammed's Ink Cloud Book layout with 5 colored top tabs:
--       Quests | Bestiary | Achievements | Guild | Status
--   - Bestiary tab features brush-stroke Search, 3-column wobbly enemy grid, vertical & horizontal
--     hand-drawn dividers, live rotating 3D ViewportFrame preview, Size Class (Small / Medium / Big),
--     HP / DMG / DEF / Gold, exact Drop Table percentages (%), description, Location, and live Kill count.
--   - Quests tab renders live active, ready-to-turn-in, available, and completed quests from QuestDefs & ProfileSync.
--   - Styled 100% via PilgrammedInkTheme (zero Stud UI / zero raw unstyled panels).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local Net = require(Shared:WaitForChild("Net"))
local QuestDefs = require(Shared:WaitForChild("QuestDefs"))
local SkillCatalog = require(Shared:WaitForChild("SkillCatalog"))
local SoulCatalog = require(Shared:WaitForChild("SoulCatalog"))
local StatFormula = require(Shared:WaitForChild("StatFormula"))
local WeaponCatalog = require(Shared:WaitForChild("WeaponCatalog"))

local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

local LocalPlayer = Players.LocalPlayer
local profileSync = Net.WaitForProfileSyncEvent()
local questSync = Net.WaitForQuestSyncEvent()
local menuOpen = Net.WaitForMenuOpenEvent()
local soulAction = Net.WaitForSoulActionEvent()

local FONT_BOLD = InkTheme.FONT_BOLD
local FONT_SERIF = InkTheme.FONT_SERIF
local FONT_ITALIC = InkTheme.FONT_ITALIC_REG
local COLORS = InkTheme.COLORS

export type BookTabId = "Quests" | "Bestiary" | "Soul" | "Achievements" | "Guild" | "Status"

local PilgrammedBookController = {}

local started = false
local isOpen = false
local activeTab: BookTabId = "Bestiary"
local selectedEnemyId: string = "Thief"
local selectedSoulId: string = "Heavyweight"
local searchQuery = ""
local slotState: { [string]: any } = {}
local liveQuestTracker: { [string]: any }? = nil

local openFn: ((tab: BookTabId?) -> ())? = nil
local closeFn: (() -> ())? = nil
local refreshFn: (() -> ())? = nil

local SIZE_STYLE: { [string]: { label: string, color: Color3 } } = {
	Small = { label = "Size: Small", color = Color3.fromRGB(168, 232, 186) },
	Medium = { label = "Size: Medium", color = Color3.fromRGB(238, 226, 178) },
	Big = { label = "Size: Big  (Unstoppable)", color = Color3.fromRGB(255, 182, 92) },
}

local function formatDropChance(pct: number): string
	if pct >= 99.95 then
		return "100%"
	end
	return string.format("%.1f%%", pct)
end

local function getSlotNumber(key: string, attrFallback: string, defaultVal: number): number
	local v = slotState[key]
	if typeof(v) == "number" then
		return v
	end
	local attr = LocalPlayer:GetAttribute(attrFallback)
	if typeof(attr) == "number" then
		return attr
	end
	return defaultVal
end

local function getBestiaryKills(enemyId: string): number
	local attr = LocalPlayer:GetAttribute("Bestiary_" .. enemyId)
	if typeof(attr) == "number" and attr >= 0 then
		return math.floor(attr)
	end
	local bestiary = slotState.bestiary
	if typeof(bestiary) == "table" then
		local v = (bestiary :: { [string]: any })[enemyId]
		if typeof(v) == "number" and v >= 0 then
			return math.floor(v)
		end
	end
	return 0
end

local cachedLiveBestiaryClones: { [string]: Model } = {}

-- Strip scripts, HP nameplates, VFX, sounds & live Animator tracks from a cloned Workspace enemy
-- while keeping Humanoid + Shirt + Pants + Accessory + Head Face + Weapon intact for WorldModel rendering!
local function sanitizeClonedPreview(clone: Model, keepHumanoid: boolean): (Model, number, number)
	clone.Archivable = true
	for _, desc in clone:GetDescendants() do
		if desc:IsA("BaseScript")
			or desc:IsA("BillboardGui")
			or desc:IsA("SurfaceGui")
			or desc:IsA("Sound")
			or desc:IsA("ParticleEmitter")
			or desc:IsA("Trail")
			or desc:IsA("Beam")
			or desc:IsA("Highlight")
			or desc:IsA("Light")
			or desc:IsA("ForceField")
			or desc:IsA("Animator")
		then
			desc:Destroy()
		elseif (not keepHumanoid) and desc:IsA("Humanoid") then
			desc:Destroy()
		end
	end

	local hrpInst = clone:FindFirstChild("HumanoidRootPart")
	local hrp = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
	if hrp then
		clone.PrimaryPart = hrp
	end

	for _, desc in clone:GetDescendants() do
		if desc:IsA("Motor6D") then
			desc.Transform = CFrame.identity
		elseif desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			if desc.Name == "HumanoidRootPart" then
				desc.Transparency = 1
			end
			if keepHumanoid then
				-- Anchor ONLY HumanoidRootPart so WorldModel evaluates R6 Motor6D/AccessoryWeld transforms cleanly!
				desc.Anchored = (desc == hrp)
			else
				desc.Anchored = true
			end
		end
	end

	if keepHumanoid then
		local hum = clone:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			hum.PlatformStand = true
			hum.AutoRotate = false
		end
	end

	-- Orient front (-Z LookVector) to face +Z toward our front-angled ViewportFrame camera, centered at origin
	if hrp then
		clone:PivotTo(CFrame.Angles(0, math.pi, 0))
	end
	local boxCF, boxSize = clone:GetBoundingBox()
	local targetShift = Vector3.new(-boxCF.Position.X, -boxCF.Position.Y, -boxCF.Position.Z)
	clone:PivotTo(CFrame.new(targetShift) * clone:GetPivot())

	local span = math.max(boxSize.Y * 1.18, boxSize.X * 1.05, boxSize.Z * 1.05, 4.0)
	local camDist = math.clamp(span * 1.38, 5.2, 11.2)
	local lookY = if keepHumanoid then (boxSize.Y * 0.06) else 0.0
	return clone, camDist, lookY
end

-- Find & clone a live spawned enemy directly from Workspace.Enemies (preserving Shirt, Pants, Face, Helm & Weapon!)
local function tryCloneLiveEnemy(enemyId: string): Model?
	local enemiesFolder = workspace:FindFirstChild(EnemyConfig.FolderName)
	if enemiesFolder then
		local bestCand: Model? = nil
		for _, child in enemiesFolder:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("EnemyArchetype") == enemyId then
				local hrp = child:FindFirstChild("HumanoidRootPart")
				local hum = child:FindFirstChildOfClass("Humanoid")
				if hrp and hrp:IsA("BasePart") and hum and hum.Health > 0 then
					-- Prefer a Thief/Brute that has its full Shirt/Accessory/Head loaded
					if enemyId == "Thief" or enemyId == "ArmoredThief" then
						if child:FindFirstChildOfClass("Shirt") and child:FindFirstChild("Head") then
							if child:FindFirstChildOfClass("Accessory") then
								bestCand = child
								break
							end
							bestCand = bestCand or child
						end
					else
						bestCand = child
						break
					end
				end
			end
		end
		if bestCand then
			local prevArch = bestCand.Archivable
			bestCand.Archivable = true
			local ok, cloned = pcall(function()
				return bestCand:Clone()
			end)
			bestCand.Archivable = prevArch
			if ok and cloned and cloned:IsA("Model") then
				-- Cache a clean copy for streaming resilience when player is far from Prairie/Mine
				local oldCache = cachedLiveBestiaryClones[enemyId]
				if oldCache then
					oldCache:Destroy()
				end
				cachedLiveBestiaryClones[enemyId] = cloned:Clone()
				return cloned
			end
		end
	end

	local cached = cachedLiveBestiaryClones[enemyId]
	if cached then
		return cached:Clone()
	end

	-- Streaming-safe fallback published by ThiefService (exact same HumanoidDescription Shirt/Pants/Face/Helm + weapon!)
	local previewsFolder = ReplicatedStorage:FindFirstChild("BestiaryPreviews")
	local published = if previewsFolder then previewsFolder:FindFirstChild(enemyId) else nil
	if published and published:IsA("Model") then
		return published:Clone()
	end

	return nil
end

-- Build/clone a clean, zero-script 3D showcase model of each enemy for the Bestiary ViewportFrame
local function buildPreviewModel(enemyId: string): (Model, number, number)
	-- 1. Thief, Brute & Bandit King: ALWAYS clone real in-game R6 model (Workspace.Enemies or BestiaryPreviews)!
	if enemyId == "Thief" or enemyId == "ArmoredThief" or enemyId == "BanditKing" then
		local liveClone = tryCloneLiveEnemy(enemyId)
		if liveClone then
			return sanitizeClonedPreview(liveClone, true)
		end
		-- Empty placeholder while server finishes initial 0.5s HumanoidDescription pre-warm
		local waitModel = Instance.new("Model")
		waitModel.Name = "Loading_" .. enemyId
		return waitModel, 7.2, 0.2
	end

	-- 2. Mossbud & Pebble: clone directly from Workspace.Enemies or ReplicatedStorage["ModelEnemies/NPC"].Pebble
	if enemyId == "Mossbud" or enemyId == "Pebble" then
		local npcFolder = ReplicatedStorage:FindFirstChild("ModelEnemies/NPC")
		local tpl = if npcFolder then npcFolder:FindFirstChild("Pebble") else nil
		if tpl and tpl:IsA("Model") then
			local clone = tpl:Clone()
			if enemyId == "Pebble" then
				local fl = clone:FindFirstChild("Flower", true)
				if fl then
					fl:Destroy()
				end
				local caveRock = Color3.fromRGB(92, 86, 80)
				local caveSlate = Color3.fromRGB(68, 63, 58)
				for _, desc in clone:GetDescendants() do
					if desc:IsA("BasePart") then
						if desc.Name == "Body" then
							desc.Color = caveRock
							desc.Material = Enum.Material.Rock
						elseif desc.Name == "Rock1" or desc.Name == "Rock2" or desc.Name == "LeftLeg" or desc.Name == "RightLeg" then
							desc.Color = caveSlate
							desc.Material = Enum.Material.Slate
						end
					end
				end
			end
			return sanitizeClonedPreview(clone, false)
		end
		local liveSmall = tryCloneLiveEnemy(enemyId)
		if liveSmall then
			return sanitizeClonedPreview(liveSmall, false)
		end
	end

	-- 3. Living Rock: clone live Golem from Workspace.Enemies if streamed in, else sculpted stone golem miniature
	if enemyId == "LivingRock" then
		local liveGolem = tryCloneLiveEnemy(enemyId)
		if liveGolem then
			return sanitizeClonedPreview(liveGolem, false)
		end
	end

	local model = Instance.new("Model")
	model.Name = "Preview_" .. enemyId
	local function makePart(name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material, refl: number?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = col
		p.Material = mat
		p.Reflectance = refl or 0
		p.Anchored = true
		p.CanCollide = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local stoneMain = Color3.fromRGB(84, 78, 72)
	local stoneDark = Color3.fromRGB(62, 57, 52)
	local stoneRim = Color3.fromRGB(102, 94, 86)
	local copperCol = Color3.fromRGB(224, 132, 68)
	local ironCol = Color3.fromRGB(204, 214, 226)
	makePart("Torso", Vector3.new(3.2, 2.7, 2.1), CFrame.new(0, 0.4, 0), stoneMain, Enum.Material.Rock)
	makePart("Head", Vector3.new(1.65, 1.3, 1.5), CFrame.new(0, 2.15, 0.1), stoneDark, Enum.Material.Slate)
	makePart("Crown", Vector3.new(1.3, 0.6, 1.2), CFrame.new(0.05, 2.8, -0.05) * CFrame.Angles(0.1, 0.2, -0.1), stoneRim, Enum.Material.Rock)
	makePart("LeftArm", Vector3.new(1.25, 3.2, 1.25), CFrame.new(-2.25, 0.15, 0) * CFrame.Angles(0, 0, 0.12), stoneMain, Enum.Material.Rock)
	makePart("RightArm", Vector3.new(1.25, 3.2, 1.25), CFrame.new(2.25, 0.15, 0) * CFrame.Angles(0, 0, -0.12), stoneMain, Enum.Material.Rock)
	makePart("LeftLeg", Vector3.new(1.3, 2.1, 1.35), CFrame.new(-0.92, -1.9, 0), stoneDark, Enum.Material.Slate)
	makePart("RightLeg", Vector3.new(1.3, 2.1, 1.35), CFrame.new(0.92, -1.9, 0), stoneDark, Enum.Material.Slate)
	makePart("Ore1", Vector3.new(0.85, 1.0, 0.85), CFrame.new(-2.6, 1.4, 0.2) * CFrame.Angles(0.25, 0.3, 0.45), copperCol, Enum.Material.Metal, 0.22)
	makePart("Ore2", Vector3.new(0.95, 1.1, 0.9), CFrame.new(2.6, 1.35, -0.15) * CFrame.Angles(-0.2, -0.35, -0.48), ironCol, Enum.Material.Metal, 0.30)
	makePart("Ore3", Vector3.new(1.0, 0.9, 0.9), CFrame.new(0.75, 0.7, 1.05) * CFrame.Angles(0.3, -0.4, 0.2), copperCol, Enum.Material.Metal, 0.22)
	makePart("Ore4", Vector3.new(0.7, 0.8, 0.7), CFrame.new(-0.55, 2.55, 0.2) * CFrame.Angles(-0.2, 0.4, 0.35), ironCol, Enum.Material.Metal, 0.30)
	return model, 9.4, 0.2
end

function PilgrammedBookController.IsOpen(): boolean
	return isOpen
end

function PilgrammedBookController.Open(tab: BookTabId?)
	if openFn then
		openFn(tab)
	end
end

function PilgrammedBookController.Close()
	if closeFn then
		closeFn()
	end
end

function PilgrammedBookController.Toggle(tab: BookTabId?)
	if isOpen and (tab == nil or tab == activeTab) then
		PilgrammedBookController.Close()
	else
		PilgrammedBookController.Open(tab)
	end
end

function PilgrammedBookController.Start(onCloseOthers: (() -> ())?)
	if started then
		return
	end
	started = true

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local old = playerGui:FindFirstChild("PilgrammedBookGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PilgrammedBookGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 35
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.Parent = playerGui

	-- Modal click-catcher backdrop (prevents clicks passing through into 3D combat!)
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "BookBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.48
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.ZIndex = 1
	backdrop.Parent = gui

	local WIN_W = 796
	local WIN_H = 472

	local bookWin = Instance.new("Frame")
	bookWin.Name = "PilgrammedBookWindow"
	bookWin.AnchorPoint = Vector2.new(0.5, 0.5)
	bookWin.Position = UDim2.fromScale(0.5, 0.53)
	bookWin.Size = UDim2.fromOffset(WIN_W, WIN_H)
	bookWin.BackgroundTransparency = 1
	bookWin.BorderSizePixel = 0
	bookWin.ZIndex = 3
	bookWin.Parent = backdrop

	-- Authentic Pilgrammed scalloped Ink Cloud + subtle filigree vines + ink splatter accents
	InkTheme.CreateInkCloudBackdrop(bookWin, COLORS.CloudSlate, 0.08, 3, true, 0.90, true)

	local winScale = Instance.new("UIScale")
	winScale.Scale = 1
	winScale.Parent = bookWin

	-- Red coral close "X" circle perched at top-right corner of the Ink Cloud (exact screenshot placement!)
	local closeBtn = InkTheme.CreateSketchCloseButton(bookWin, UDim2.new(1, -4, 0, -18), 38, 12)
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)

	-- ================================================================ 1. Top 5 Colored Pilgrammed Tabs
	local tabBar = Instance.new("Frame")
	tabBar.Name = "BookTabBar"
	tabBar.Position = UDim2.fromOffset(18, -22)
	tabBar.Size = UDim2.new(1, -72, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 9
	tabBar.Parent = bookWin

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	type TabDef = { id: BookTabId, label: string, color: Color3, width: number }
	local tabDefs: { TabDef } = {
		{ id = "Quests", label = "Quests", color = COLORS.TabQuest, width = 104 },
		{ id = "Bestiary", label = "Bestiary", color = COLORS.TabBestiary, width = 112 },
		{ id = "Soul", label = "Soul", color = COLORS.TabSoul, width = 92 },
		{ id = "Achievements", label = "Achievements", color = COLORS.TabAchieve, width = 132 },
		{ id = "Guild", label = "Guild", color = COLORS.TabGuild, width = 96 },
		{ id = "Status", label = "Status", color = COLORS.TabStatus, width = 104 },
	}

	local tabButtons: { [BookTabId]: { btn: TextButton, baseColor: Color3 } } = {}

	-- Content container inside Ink Cloud
	local contentArea = Instance.new("Frame")
	contentArea.Name = "BookContentArea"
	contentArea.Position = UDim2.fromOffset(18, 22)
	contentArea.Size = UDim2.new(1, -36, 1, -36)
	contentArea.BackgroundTransparency = 1
	contentArea.ZIndex = 6
	contentArea.Parent = bookWin

	-- ================================================================ 2. Tab Pages
	local pages: { [BookTabId]: Frame } = {}
	for _, tdef in tabDefs do
		local pg = Instance.new("Frame")
		pg.Name = "Page_" .. tdef.id
		pg.Size = UDim2.fromScale(1, 1)
		pg.BackgroundTransparency = 1
		pg.Visible = false
		pg.ZIndex = 6
		pg.Parent = contentArea
		pages[tdef.id] = pg
	end

	-- ---------------------------------------------------------------- BESTIARY PAGE (Exact Reference Screenshot!)
	local bestiaryPage = pages.Bestiary

	local leftCol = Instance.new("Frame")
	leftCol.Name = "BestiaryLeft"
	leftCol.Position = UDim2.fromOffset(0, 0)
	leftCol.Size = UDim2.new(0, 232, 1, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.ZIndex = 6
	leftCol.Parent = bestiaryPage

	local searchHolder, searchBox = InkTheme.CreateBrushSearchBox(leftCol, "BestiarySearch", UDim2.new(1, -6, 0, 32), "Search", 8)
	searchHolder.Position = UDim2.fromOffset(3, 0)

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Name = "EnemyGrid"
	gridScroll.Position = UDim2.fromOffset(0, 40)
	gridScroll.Size = UDim2.new(1, 0, 1, -44)
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.ScrollBarThickness = 5
	gridScroll.ScrollBarImageColor3 = COLORS.InkWhite
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	gridScroll.ZIndex = 7
	gridScroll.Parent = leftCol

	local gridPad = Instance.new("UIPadding")
	gridPad.PaddingTop = UDim.new(0, 4)
	gridPad.PaddingBottom = UDim.new(0, 6)
	gridPad.PaddingLeft = UDim.new(0, 3)
	gridPad.PaddingRight = UDim.new(0, 6)
	gridPad.Parent = gridScroll

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(68, 68)
	gridLayout.CellPadding = UDim2.fromOffset(7, 7)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = gridScroll

	-- Crisp thin vertical ink divider separating left grid & right detail pane (exact screenshot!)
	local vDivider = Instance.new("Frame")
	vDivider.Name = "VerticalInkDivider"
	vDivider.Position = UDim2.fromOffset(240, 2)
	vDivider.Size = UDim2.new(0, 2, 1, -6)
	vDivider.BackgroundColor3 = COLORS.InkWhite
	vDivider.BackgroundTransparency = 0.14
	vDivider.BorderSizePixel = 0
	vDivider.ZIndex = 7
	vDivider.Parent = bestiaryPage

	local rightPane = Instance.new("Frame")
	rightPane.Name = "BestiaryRight"
	rightPane.Position = UDim2.fromOffset(250, 0)
	rightPane.Size = UDim2.new(1, -250, 1, 0)
	rightPane.BackgroundTransparency = 1
	rightPane.ZIndex = 6
	rightPane.Parent = bestiaryPage

	-- Top header row above horizontal divider: Selected Enemy Name (left) + Discovered Counter X/5 (right)
	local detailNameLbl = Instance.new("TextLabel")
	detailNameLbl.Name = "EnemyNameHeader"
	detailNameLbl.Position = UDim2.fromOffset(6, -2)
	detailNameLbl.Size = UDim2.new(0.68, 0, 0, 28)
	detailNameLbl.BackgroundTransparency = 1
	detailNameLbl.FontFace = FONT_BOLD
	detailNameLbl.TextSize = 23
	detailNameLbl.TextXAlignment = Enum.TextXAlignment.Left
	detailNameLbl.TextColor3 = COLORS.InkWhite
	detailNameLbl.Text = "Thief"
	detailNameLbl.ZIndex = 8
	detailNameLbl.Parent = rightPane
	InkTheme.AddInkTextStroke(detailNameLbl, 2.0)

	local discoveredLbl = Instance.new("TextLabel")
	discoveredLbl.Name = "DiscoveredCount"
	discoveredLbl.AnchorPoint = Vector2.new(1, 0)
	discoveredLbl.Position = UDim2.new(1, -8, 0, 2)
	discoveredLbl.Size = UDim2.fromOffset(100, 24)
	discoveredLbl.BackgroundTransparency = 1
	discoveredLbl.FontFace = FONT_SERIF
	discoveredLbl.TextSize = 18
	discoveredLbl.TextXAlignment = Enum.TextXAlignment.Right
	discoveredLbl.TextColor3 = COLORS.InkWhite
	discoveredLbl.Text = "0/5"
	discoveredLbl.ZIndex = 8
	discoveredLbl.Parent = rightPane
	InkTheme.AddInkTextStroke(discoveredLbl, 1.6)

	InkTheme.CreateSketchDivider(rightPane, UDim2.fromOffset(0, 27), UDim2.new(1, -2, 0, 9), 7)

	-- Left half of Right Pane: 3D Rotating Enemy Viewport + Description beneath it
	local previewVp = Instance.new("ViewportFrame")
	previewVp.Name = "EnemyPreviewViewport"
	previewVp.Position = UDim2.fromOffset(4, 42)
	previewVp.Size = UDim2.fromOffset(214, 224)
	previewVp.BackgroundTransparency = 1
	previewVp.LightColor = Color3.fromRGB(255, 248, 236)
	previewVp.Ambient = Color3.fromRGB(168, 172, 184)
	previewVp.LightDirection = Vector3.new(-0.5, -0.7, -0.8)
	previewVp.ZIndex = 7
	previewVp.Parent = rightPane

	local previewCam = Instance.new("Camera")
	previewCam.FieldOfView = 42
	previewCam.Parent = previewVp
	previewVp.CurrentCamera = previewCam

	local previewWorld = Instance.new("WorldModel")
	previewWorld.Parent = previewVp

	local activePreviewModel: Model? = nil
	local activePreviewDist = 7.4
	local activePreviewLookY = 0.2
	local previewSwayPhase = 0.0
	local BASE_FRONT_YAW = math.rad(-22) -- Slightly angled front-three-quarter view showing face, helm/hat & right-hand weapon!

	local descLbl = Instance.new("TextLabel")
	descLbl.Name = "EnemyDescription"
	descLbl.Position = UDim2.fromOffset(8, 270)
	descLbl.Size = UDim2.fromOffset(214, 114)
	descLbl.BackgroundTransparency = 1
	descLbl.FontFace = FONT_SERIF
	descLbl.TextSize = 16
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.TextColor3 = COLORS.InkWhite
	descLbl.Text = ""
	descLbl.ZIndex = 8
	descLbl.Parent = rightPane
	InkTheme.AddInkTextStroke(descLbl, 1.5)

	-- Right half of Right Pane: Big "HP  DMG" header, Size Class badge, Gold, and Drops (%) list
	local statsCol = Instance.new("Frame")
	statsCol.Name = "StatsColumn"
	statsCol.Position = UDim2.fromOffset(230, 42)
	statsCol.Size = UDim2.new(1, -236, 0, 342)
	statsCol.BackgroundTransparency = 1
	statsCol.ZIndex = 7
	statsCol.Parent = rightPane

	local hpDmgLbl = Instance.new("TextLabel")
	hpDmgLbl.Name = "HpDmgLine"
	hpDmgLbl.Position = UDim2.fromOffset(0, 0)
	hpDmgLbl.Size = UDim2.new(1, 0, 0, 36)
	hpDmgLbl.BackgroundTransparency = 1
	hpDmgLbl.FontFace = FONT_BOLD
	hpDmgLbl.TextSize = 27
	hpDmgLbl.TextXAlignment = Enum.TextXAlignment.Left
	hpDmgLbl.TextColor3 = COLORS.InkWhite
	hpDmgLbl.Text = "60 HP    10 DMG"
	hpDmgLbl.ZIndex = 8
	hpDmgLbl.Parent = statsCol
	InkTheme.AddInkTextStroke(hpDmgLbl, 2.2)

	local sizeDefLbl = Instance.new("TextLabel")
	sizeDefLbl.Name = "SizeDefLine"
	sizeDefLbl.Position = UDim2.fromOffset(0, 38)
	sizeDefLbl.Size = UDim2.new(1, 0, 0, 24)
	sizeDefLbl.BackgroundTransparency = 1
	sizeDefLbl.FontFace = FONT_BOLD
	sizeDefLbl.TextSize = 15
	sizeDefLbl.TextXAlignment = Enum.TextXAlignment.Left
	sizeDefLbl.TextColor3 = Color3.fromRGB(238, 226, 178)
	sizeDefLbl.Text = "Size: Medium  •  0 DEF"
	sizeDefLbl.ZIndex = 8
	sizeDefLbl.Parent = statsCol
	InkTheme.AddInkTextStroke(sizeDefLbl, 1.6)

	local goldLbl = Instance.new("TextLabel")
	goldLbl.Name = "GoldLine"
	goldLbl.Position = UDim2.fromOffset(0, 74)
	goldLbl.Size = UDim2.new(1, 0, 0, 32)
	goldLbl.BackgroundTransparency = 1
	goldLbl.FontFace = FONT_BOLD
	goldLbl.TextSize = 24
	goldLbl.TextXAlignment = Enum.TextXAlignment.Left
	goldLbl.TextColor3 = COLORS.InkWhite
	goldLbl.Text = "14–28 Gold"
	goldLbl.ZIndex = 8
	goldLbl.Parent = statsCol
	InkTheme.AddInkTextStroke(goldLbl, 2.0)

	local dropsTitleLbl = Instance.new("TextLabel")
	dropsTitleLbl.Name = "DropsHeader"
	dropsTitleLbl.Position = UDim2.fromOffset(0, 122)
	dropsTitleLbl.Size = UDim2.new(1, 0, 0, 30)
	dropsTitleLbl.BackgroundTransparency = 1
	dropsTitleLbl.FontFace = FONT_BOLD
	dropsTitleLbl.TextSize = 24
	dropsTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
	dropsTitleLbl.TextColor3 = COLORS.InkWhite
	dropsTitleLbl.Text = "Drops"
	dropsTitleLbl.ZIndex = 8
	dropsTitleLbl.Parent = statsCol
	InkTheme.AddInkTextStroke(dropsTitleLbl, 2.0)

	local dropsList = Instance.new("Frame")
	dropsList.Name = "DropsList"
	dropsList.Position = UDim2.fromOffset(0, 156)
	dropsList.Size = UDim2.new(1, 0, 0, 180)
	dropsList.BackgroundTransparency = 1
	dropsList.ZIndex = 8
	dropsList.Parent = statsCol

	local dropsLayout = Instance.new("UIListLayout")
	dropsLayout.FillDirection = Enum.FillDirection.Vertical
	dropsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dropsLayout.Padding = UDim.new(0, 4)
	dropsLayout.Parent = dropsList

	-- Bottom footer row across Right Pane: "Location: The Prairie" + "Killed: 0"
	local footerRow = Instance.new("Frame")
	footerRow.Name = "BestiaryFooter"
	footerRow.AnchorPoint = Vector2.new(0, 1)
	footerRow.Position = UDim2.new(0, 6, 1, -2)
	footerRow.Size = UDim2.new(1, -12, 0, 36)
	footerRow.BackgroundTransparency = 1
	footerRow.ZIndex = 8
	footerRow.Parent = rightPane

	local locationLbl = Instance.new("TextLabel")
	locationLbl.Name = "LocationLabel"
	locationLbl.Position = UDim2.fromOffset(0, 0)
	locationLbl.Size = UDim2.new(0.62, 0, 1, 0)
	locationLbl.BackgroundTransparency = 1
	locationLbl.FontFace = FONT_BOLD
	locationLbl.TextSize = 23
	locationLbl.TextXAlignment = Enum.TextXAlignment.Left
	locationLbl.TextColor3 = COLORS.InkWhite
	locationLbl.Text = "Location: The Prairie"
	locationLbl.ZIndex = 8
	locationLbl.Parent = footerRow
	InkTheme.AddInkTextStroke(locationLbl, 2.0)

	local killedLbl = Instance.new("TextLabel")
	killedLbl.Name = "KilledLabel"
	killedLbl.AnchorPoint = Vector2.new(1, 0)
	killedLbl.Position = UDim2.new(1, -4, 0, 0)
	killedLbl.Size = UDim2.new(0.38, 0, 1, 0)
	killedLbl.BackgroundTransparency = 1
	killedLbl.FontFace = FONT_BOLD
	killedLbl.TextSize = 23
	killedLbl.TextXAlignment = Enum.TextXAlignment.Right
	killedLbl.TextColor3 = COLORS.InkWhite
	killedLbl.Text = "Killed: 0"
	killedLbl.ZIndex = 8
	killedLbl.Parent = footerRow
	InkTheme.AddInkTextStroke(killedLbl, 2.0)

	-- ---------------------------------------------------------------- Scroll helpers for Quests / Achievements / Guild / Status
	local function makePageScroll(parent: Frame, name: string): ScrollingFrame
		local sc = Instance.new("ScrollingFrame")
		sc.Name = name
		sc.Position = UDim2.fromOffset(6, 4)
		sc.Size = UDim2.new(1, -12, 1, -8)
		sc.BackgroundTransparency = 1
		sc.BorderSizePixel = 0
		sc.ScrollBarThickness = 6
		sc.ScrollBarImageColor3 = COLORS.InkWhite
		sc.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sc.CanvasSize = UDim2.new(0, 0, 0, 0)
		sc.ZIndex = 7
		sc.Parent = parent

		local lay = Instance.new("UIListLayout")
		lay.FillDirection = Enum.FillDirection.Vertical
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Padding = UDim.new(0, 10)
		lay.Parent = sc

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 4)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = sc
		return sc
	end

	local questsScroll = makePageScroll(pages.Quests, "QuestsScroll")
	local achieveScroll = makePageScroll(pages.Achievements, "AchievementsScroll")
	local guildScroll = makePageScroll(pages.Guild, "GuildScroll")
	local statusScroll = makePageScroll(pages.Status, "StatusScroll")

	-- ---------------------------------------------------------------- SOUL PAGE (4-Slot Boss Souls & Heart Icons!)
	local soulPage = pages.Soul

	-- Crisp procedural ink-outlined Heart emblem builder (zero external font/asset issues, razor-sharp at any scale!)
	local function createHeartEmblem(parent: Instance, sizePx: number, fillCol: Color3, locked: boolean, zBase: number): Frame
		local root = Instance.new("Frame")
		root.Name = "SoulHeartEmblem"
		root.Size = UDim2.fromOffset(sizePx, sizePx)
		root.BackgroundTransparency = 1
		root.ZIndex = zBase
		root.Parent = parent

		local function addLayer(scaleOffset: number, col: Color3, z: number)
			local lobeSz = math.floor(sizePx * 0.44 + scaleOffset)
			local diaSz = math.floor(sizePx * 0.44 + scaleOffset)
			local lobeY = math.floor(sizePx * 0.16 - scaleOffset * 0.5)
			local leftX = math.floor(sizePx * 0.12 - scaleOffset * 0.5)
			local rightX = math.floor(sizePx * 0.44 - scaleOffset * 0.5)

			local lLobe = Instance.new("Frame")
			lLobe.Position = UDim2.fromOffset(leftX, lobeY)
			lLobe.Size = UDim2.fromOffset(lobeSz, lobeSz)
			lLobe.BackgroundColor3 = col
			lLobe.BorderSizePixel = 0
			lLobe.ZIndex = z
			lLobe.Parent = root
			local lc = Instance.new("UICorner")
			lc.CornerRadius = UDim.new(1, 0)
			lc.Parent = lLobe

			local rLobe = Instance.new("Frame")
			rLobe.Position = UDim2.fromOffset(rightX, lobeY)
			rLobe.Size = UDim2.fromOffset(lobeSz, lobeSz)
			rLobe.BackgroundColor3 = col
			rLobe.BorderSizePixel = 0
			rLobe.ZIndex = z
			rLobe.Parent = root
			local rc = Instance.new("UICorner")
			rc.CornerRadius = UDim.new(1, 0)
			rc.Parent = rLobe

			local dia = Instance.new("Frame")
			dia.AnchorPoint = Vector2.new(0.5, 0.5)
			dia.Position = UDim2.fromOffset(math.floor(sizePx * 0.50), math.floor(sizePx * 0.54))
			dia.Size = UDim2.fromOffset(diaSz, diaSz)
			dia.Rotation = 45
			dia.BackgroundColor3 = col
			dia.BorderSizePixel = 0
			dia.ZIndex = z
			dia.Parent = root
		end

		-- Thick black ink outline halo
		local outlinePx = math.max(4, math.floor(sizePx * 0.10))
		addLayer(outlinePx, COLORS.InkBlack, zBase)
		-- Crisp white hand-drawn inner ink rim
		addLayer(math.max(2, math.floor(outlinePx * 0.5)), if locked then Color3.fromRGB(134, 136, 152) else COLORS.InkWhite, zBase + 1)
		-- Core heart fill
		addLayer(0, if locked then Color3.fromRGB(40, 42, 52) else fillCol, zBase + 2)

		if locked then
			-- Crisp geometric padlock overlay centered inside locked heart
			local padW = math.max(12, math.floor(sizePx * 0.34))
			local padH = math.max(10, math.floor(sizePx * 0.27))
			local shackle = Instance.new("Frame")
			shackle.AnchorPoint = Vector2.new(0.5, 1)
			shackle.Position = UDim2.fromOffset(math.floor(sizePx * 0.5), math.floor(sizePx * 0.48))
			shackle.Size = UDim2.fromOffset(math.floor(padW * 0.68), math.floor(padH * 0.72))
			shackle.BackgroundTransparency = 1
			shackle.ZIndex = zBase + 3
			shackle.Parent = root
			local shC = Instance.new("UICorner")
			shC.CornerRadius = UDim.new(1, 0)
			shC.Parent = shackle
			local shS = Instance.new("UIStroke")
			shS.Color = COLORS.InkWhite
			shS.Thickness = math.max(1.8, sizePx * 0.045)
			shS.Parent = shackle

			local body = Instance.new("Frame")
			body.AnchorPoint = Vector2.new(0.5, 0)
			body.Position = UDim2.fromOffset(math.floor(sizePx * 0.5), math.floor(sizePx * 0.45))
			body.Size = UDim2.fromOffset(padW, padH)
			body.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
			body.BorderSizePixel = 0
			body.ZIndex = zBase + 4
			body.Parent = root
			local bC = Instance.new("UICorner")
			bC.CornerRadius = UDim.new(0, 3)
			bC.Parent = body
			local bS = Instance.new("UIStroke")
			bS.Color = COLORS.InkWhite
			bS.Thickness = math.max(1.5, sizePx * 0.04)
			bS.Parent = body

			local keyDot = Instance.new("Frame")
			keyDot.AnchorPoint = Vector2.new(0.5, 0.5)
			keyDot.Position = UDim2.fromScale(0.5, 0.48)
			keyDot.Size = UDim2.fromOffset(math.max(3, math.floor(padW * 0.24)), math.max(4, math.floor(padH * 0.42)))
			keyDot.BackgroundColor3 = COLORS.InkWhite
			keyDot.BorderSizePixel = 0
			keyDot.ZIndex = zBase + 5
			keyDot.Parent = body
			local kC = Instance.new("UICorner")
			kC.CornerRadius = UDim.new(1, 0)
			kC.Parent = keyDot
		else
			-- Subtle upper-left specular ink gloss dot on unlocked hearts
			local gloss = Instance.new("Frame")
			gloss.Position = UDim2.fromOffset(math.floor(sizePx * 0.22), math.floor(sizePx * 0.26))
			gloss.Size = UDim2.fromOffset(math.max(4, math.floor(sizePx * 0.14)), math.max(4, math.floor(sizePx * 0.14)))
			gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			gloss.BackgroundTransparency = 0.28
			gloss.BorderSizePixel = 0
			gloss.ZIndex = zBase + 3
			gloss.Parent = root
			local gC = Instance.new("UICorner")
			gC.CornerRadius = UDim.new(1, 0)
			gC.Parent = gloss
		end

		return root
	end

	-- Top 4 Active Boss Soul Slots Strip
	local soulTopStrip = Instance.new("Frame")
	soulTopStrip.Name = "SoulActiveStrip"
	soulTopStrip.Position = UDim2.fromOffset(2, 0)
	soulTopStrip.Size = UDim2.new(1, -4, 0, 82)
	soulTopStrip.BackgroundTransparency = 1
	soulTopStrip.ZIndex = 7
	soulTopStrip.Parent = soulPage

	local soulActiveTitle = Instance.new("TextLabel")
	soulActiveTitle.Name = "ActiveSoulsHeader"
	soulActiveTitle.Position = UDim2.fromOffset(4, 0)
	soulActiveTitle.Size = UDim2.new(0.48, 0, 0, 22)
	soulActiveTitle.BackgroundTransparency = 1
	soulActiveTitle.FontFace = FONT_BOLD
	soulActiveTitle.TextSize = 18
	soulActiveTitle.TextXAlignment = Enum.TextXAlignment.Left
	soulActiveTitle.TextColor3 = COLORS.InkGold
	soulActiveTitle.Text = "Active Boss Souls (0 / 4)"
	soulActiveTitle.ZIndex = 8
	soulActiveTitle.Parent = soulTopStrip
	InkTheme.AddInkTextStroke(soulActiveTitle, 1.6)

	local soulCombatBadge = Instance.new("TextLabel")
	soulCombatBadge.Name = "SoulCombatBadge"
	soulCombatBadge.AnchorPoint = Vector2.new(1, 0)
	soulCombatBadge.Position = UDim2.new(1, -4, 0, 2)
	soulCombatBadge.Size = UDim2.new(0.50, 0, 0, 20)
	soulCombatBadge.BackgroundTransparency = 1
	soulCombatBadge.FontFace = FONT_ITALIC
	soulCombatBadge.TextSize = 14
	soulCombatBadge.TextXAlignment = Enum.TextXAlignment.Right
	soulCombatBadge.TextColor3 = Color3.fromRGB(168, 232, 186)
	soulCombatBadge.Text = "Out of Combat — Click a Soul to Equip or Unequip"
	soulCombatBadge.ZIndex = 8
	soulCombatBadge.Parent = soulTopStrip
	InkTheme.AddInkTextStroke(soulCombatBadge, 1.3)

	local soulSlotsRow = Instance.new("Frame")
	soulSlotsRow.Name = "SoulSlotsRow"
	soulSlotsRow.Position = UDim2.fromOffset(2, 25)
	soulSlotsRow.Size = UDim2.new(1, -4, 0, 52)
	soulSlotsRow.BackgroundTransparency = 1
	soulSlotsRow.ZIndex = 7
	soulSlotsRow.Parent = soulTopStrip

	local soulSlotsLayout = Instance.new("UIListLayout")
	soulSlotsLayout.FillDirection = Enum.FillDirection.Horizontal
	soulSlotsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	soulSlotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	soulSlotsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	soulSlotsLayout.Padding = UDim.new(0, 10)
	soulSlotsLayout.Parent = soulSlotsRow

	InkTheme.CreateSketchDivider(soulPage, UDim2.fromOffset(0, 84), UDim2.new(1, -2, 0, 9), 7)

	-- Left Column: Boss Soul Heart Collection Grid
	local soulLeftCol = Instance.new("Frame")
	soulLeftCol.Name = "SoulLeftCol"
	soulLeftCol.Position = UDim2.fromOffset(0, 96)
	soulLeftCol.Size = UDim2.new(0, 252, 1, -98)
	soulLeftCol.BackgroundTransparency = 1
	soulLeftCol.ZIndex = 7
	soulLeftCol.Parent = soulPage

	local soulCollectionLbl = Instance.new("TextLabel")
	soulCollectionLbl.Position = UDim2.fromOffset(4, 0)
	soulCollectionLbl.Size = UDim2.new(1, -8, 0, 22)
	soulCollectionLbl.BackgroundTransparency = 1
	soulCollectionLbl.FontFace = FONT_BOLD
	soulCollectionLbl.TextSize = 16
	soulCollectionLbl.TextXAlignment = Enum.TextXAlignment.Left
	soulCollectionLbl.TextColor3 = COLORS.InkWhite
	soulCollectionLbl.Text = "Boss Soul Hearts (0 / 6)"
	soulCollectionLbl.ZIndex = 8
	soulCollectionLbl.Parent = soulLeftCol
	InkTheme.AddInkTextStroke(soulCollectionLbl, 1.5)

	local soulGridScroll = Instance.new("ScrollingFrame")
	soulGridScroll.Name = "SoulHeartGrid"
	soulGridScroll.Position = UDim2.fromOffset(0, 26)
	soulGridScroll.Size = UDim2.new(1, 0, 1, -28)
	soulGridScroll.BackgroundTransparency = 1
	soulGridScroll.BorderSizePixel = 0
	soulGridScroll.ScrollBarThickness = 5
	soulGridScroll.ScrollBarImageColor3 = COLORS.InkWhite
	soulGridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	soulGridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	soulGridScroll.ZIndex = 7
	soulGridScroll.Parent = soulLeftCol

	local soulGridPad = Instance.new("UIPadding")
	soulGridPad.PaddingTop = UDim.new(0, 4)
	soulGridPad.PaddingBottom = UDim.new(0, 6)
	soulGridPad.PaddingLeft = UDim.new(0, 3)
	soulGridPad.PaddingRight = UDim.new(0, 6)
	soulGridPad.Parent = soulGridScroll

	local soulGridLayout = Instance.new("UIGridLayout")
	soulGridLayout.CellSize = UDim2.fromOffset(74, 82)
	soulGridLayout.CellPadding = UDim2.fromOffset(8, 8)
	soulGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	soulGridLayout.Parent = soulGridScroll

	local soulVDivider = Instance.new("Frame")
	soulVDivider.Name = "SoulVerticalDivider"
	soulVDivider.Position = UDim2.fromOffset(258, 98)
	soulVDivider.Size = UDim2.new(0, 2, 1, -104)
	soulVDivider.BackgroundColor3 = COLORS.InkWhite
	soulVDivider.BackgroundTransparency = 0.14
	soulVDivider.BorderSizePixel = 0
	soulVDivider.ZIndex = 7
	soulVDivider.Parent = soulPage

	-- Right Pane: Selected Soul Detail & Equip/Unequip Action
	local soulRightPane = Instance.new("Frame")
	soulRightPane.Name = "SoulRightPane"
	soulRightPane.Position = UDim2.fromOffset(270, 96)
	soulRightPane.Size = UDim2.new(1, -274, 1, -98)
	soulRightPane.BackgroundTransparency = 1
	soulRightPane.ZIndex = 7
	soulRightPane.Parent = soulPage

	local soulDetailIconHost = Instance.new("Frame")
	soulDetailIconHost.Name = "SoulDetailIconHost"
	soulDetailIconHost.Position = UDim2.fromOffset(6, 4)
	soulDetailIconHost.Size = UDim2.fromOffset(74, 74)
	soulDetailIconHost.BackgroundTransparency = 1
	soulDetailIconHost.ZIndex = 8
	soulDetailIconHost.Parent = soulRightPane

	local soulDetailName = Instance.new("TextLabel")
	soulDetailName.Position = UDim2.fromOffset(90, 6)
	soulDetailName.Size = UDim2.new(1, -96, 0, 30)
	soulDetailName.BackgroundTransparency = 1
	soulDetailName.FontFace = FONT_BOLD
	soulDetailName.TextSize = 25
	soulDetailName.TextXAlignment = Enum.TextXAlignment.Left
	soulDetailName.TextColor3 = COLORS.InkGold
	soulDetailName.Text = "Heavyweight"
	soulDetailName.ZIndex = 8
	soulDetailName.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulDetailName, 2.0)

	local soulDetailSource = Instance.new("TextLabel")
	soulDetailSource.Position = UDim2.fromOffset(90, 38)
	soulDetailSource.Size = UDim2.new(1, -96, 0, 22)
	soulDetailSource.BackgroundTransparency = 1
	soulDetailSource.FontFace = FONT_SERIF
	soulDetailSource.TextSize = 15
	soulDetailSource.TextXAlignment = Enum.TextXAlignment.Left
	soulDetailSource.TextColor3 = COLORS.InkMuted
	soulDetailSource.Text = "Dropped by: The Bandit King"
	soulDetailSource.ZIndex = 8
	soulDetailSource.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulDetailSource, 1.3)

	local soulDetailStatus = Instance.new("TextLabel")
	soulDetailStatus.Position = UDim2.fromOffset(90, 58)
	soulDetailStatus.Size = UDim2.new(1, -96, 0, 20)
	soulDetailStatus.BackgroundTransparency = 1
	soulDetailStatus.FontFace = FONT_BOLD
	soulDetailStatus.TextSize = 14
	soulDetailStatus.TextXAlignment = Enum.TextXAlignment.Left
	soulDetailStatus.TextColor3 = Color3.fromRGB(168, 232, 186)
	soulDetailStatus.Text = "Locked"
	soulDetailStatus.ZIndex = 8
	soulDetailStatus.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulDetailStatus, 1.3)

	InkTheme.CreateSketchDivider(soulRightPane, UDim2.fromOffset(0, 82), UDim2.new(1, -4, 0, 8), 7)

	local soulBuffHeader = Instance.new("TextLabel")
	soulBuffHeader.Position = UDim2.fromOffset(6, 94)
	soulBuffHeader.Size = UDim2.new(1, -12, 0, 20)
	soulBuffHeader.BackgroundTransparency = 1
	soulBuffHeader.FontFace = FONT_BOLD
	soulBuffHeader.TextSize = 15
	soulBuffHeader.TextXAlignment = Enum.TextXAlignment.Left
	soulBuffHeader.TextColor3 = Color3.fromRGB(142, 236, 162)
	soulBuffHeader.Text = "Strengths"
	soulBuffHeader.ZIndex = 8
	soulBuffHeader.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulBuffHeader, 1.4)

	local soulBuffTxt = Instance.new("TextLabel")
	soulBuffTxt.Position = UDim2.fromOffset(6, 114)
	soulBuffTxt.Size = UDim2.new(1, -12, 0, 38)
	soulBuffTxt.BackgroundTransparency = 1
	soulBuffTxt.FontFace = FONT_SERIF
	soulBuffTxt.TextSize = 15
	soulBuffTxt.TextWrapped = true
	soulBuffTxt.TextXAlignment = Enum.TextXAlignment.Left
	soulBuffTxt.TextYAlignment = Enum.TextYAlignment.Top
	soulBuffTxt.TextColor3 = COLORS.InkWhite
	soulBuffTxt.Text = ""
	soulBuffTxt.ZIndex = 8
	soulBuffTxt.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulBuffTxt, 1.3)

	local soulTradeHeader = Instance.new("TextLabel")
	soulTradeHeader.Position = UDim2.fromOffset(6, 156)
	soulTradeHeader.Size = UDim2.new(1, -12, 0, 20)
	soulTradeHeader.BackgroundTransparency = 1
	soulTradeHeader.FontFace = FONT_BOLD
	soulTradeHeader.TextSize = 15
	soulTradeHeader.TextXAlignment = Enum.TextXAlignment.Left
	soulTradeHeader.TextColor3 = Color3.fromRGB(244, 154, 118)
	soulTradeHeader.Text = "Trade-Off"
	soulTradeHeader.ZIndex = 8
	soulTradeHeader.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulTradeHeader, 1.4)

	local soulTradeTxt = Instance.new("TextLabel")
	soulTradeTxt.Position = UDim2.fromOffset(6, 176)
	soulTradeTxt.Size = UDim2.new(1, -12, 0, 38)
	soulTradeTxt.BackgroundTransparency = 1
	soulTradeTxt.FontFace = FONT_SERIF
	soulTradeTxt.TextSize = 15
	soulTradeTxt.TextWrapped = true
	soulTradeTxt.TextXAlignment = Enum.TextXAlignment.Left
	soulTradeTxt.TextYAlignment = Enum.TextYAlignment.Top
	soulTradeTxt.TextColor3 = Color3.fromRGB(242, 220, 202)
	soulTradeTxt.Text = ""
	soulTradeTxt.ZIndex = 8
	soulTradeTxt.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulTradeTxt, 1.3)

	local soulLoreTxt = Instance.new("TextLabel")
	soulLoreTxt.Position = UDim2.fromOffset(6, 220)
	soulLoreTxt.Size = UDim2.new(1, -12, 0, 56)
	soulLoreTxt.BackgroundTransparency = 1
	soulLoreTxt.FontFace = FONT_ITALIC
	soulLoreTxt.TextSize = 14
	soulLoreTxt.TextWrapped = true
	soulLoreTxt.TextXAlignment = Enum.TextXAlignment.Left
	soulLoreTxt.TextYAlignment = Enum.TextYAlignment.Top
	soulLoreTxt.TextColor3 = COLORS.InkMuted
	soulLoreTxt.Text = ""
	soulLoreTxt.ZIndex = 8
	soulLoreTxt.Parent = soulRightPane
	InkTheme.AddInkTextStroke(soulLoreTxt, 1.2)

	local soulActionBtn = InkTheme.CreateWobblyLabeledButton(
		soulRightPane,
		"SoulEquipToggleBtn",
		UDim2.new(0, 240, 0, 38),
		COLORS.BuyGreen,
		"Equip Soul",
		16,
		10
	)
	soulActionBtn.AnchorPoint = Vector2.new(0, 1)
	soulActionBtn.Position = UDim2.new(0, 6, 1, -6)

	local function clearChildrenKeepLayout(container: Instance)
		for _, ch in container:GetChildren() do
			if not ch:IsA("UIListLayout") and not ch:IsA("UIGridLayout") and not ch:IsA("UIPadding") then
				ch:Destroy()
			end
		end
	end

	local function addSectionHeading(parent: Instance, order: number, title: string, accent: Color3?)
		local wrap = Instance.new("Frame")
		wrap.Name = "Section_" .. tostring(order)
		wrap.LayoutOrder = order
		wrap.Size = UDim2.new(1, 0, 0, 32)
		wrap.BackgroundTransparency = 1
		wrap.ZIndex = 7
		wrap.Parent = parent

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 0, 24)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_BOLD
		lbl.TextSize = 20
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = accent or COLORS.InkWhite
		lbl.Text = title
		lbl.ZIndex = 8
		lbl.Parent = wrap
		InkTheme.AddInkTextStroke(lbl, 1.8)

		InkTheme.CreateSketchDivider(wrap, UDim2.fromOffset(0, 24), UDim2.new(1, 0, 0, 8), 7)
	end

	-- ================================================================ 3. Bestiary Rendering
	local function setPreviewEnemy(enemyId: string)
		if activePreviewModel then
			activePreviewModel:Destroy()
			activePreviewModel = nil
		end
		local built, dist, lookY = buildPreviewModel(enemyId)
		built.Parent = previewWorld
		activePreviewModel = built
		activePreviewDist = dist
		activePreviewLookY = lookY
		previewSwayPhase = 0.0
		local yaw = BASE_FRONT_YAW
		previewCam.CFrame = CFrame.lookAt(
			Vector3.new(math.sin(yaw) * dist, lookY + 0.65, math.cos(yaw) * dist),
			Vector3.new(0, lookY, 0)
		)
	end

	local function renderBestiaryDetails()
		local def = EnemyConfig.Defs[selectedEnemyId] or EnemyConfig.Defs.Thief
		if not def then
			return
		end
		selectedEnemyId = def.id
		local b = def.bestiary

		-- Discovered counter across all active Bestiary enemies
		local discoveredCount = 0
		local totalCount = #EnemyConfig.BestiaryOrder
		for _, eid in EnemyConfig.BestiaryOrder do
			if getBestiaryKills(eid) > 0 then
				discoveredCount += 1
			end
		end
		discoveredLbl.Text = string.format("%d/%d", discoveredCount, totalCount)

		detailNameLbl.Text = def.displayName
		hpDmgLbl.Text = string.format("%d HP    %d DMG", def.maxHealth, b.baseDamage)

		local szInfo = SIZE_STYLE[def.sizeClass] or SIZE_STYLE.Medium
		sizeDefLbl.Text = string.format("%s  •  %d DEF", szInfo.label, def.defense)
		sizeDefLbl.TextColor3 = szInfo.color

		goldLbl.Text = b.goldText
		descLbl.Text = b.description
		locationLbl.Text = "Location: " .. b.location
		killedLbl.Text = "Killed: " .. tostring(getBestiaryKills(def.id))

		clearChildrenKeepLayout(dropsList)
		for idx, drop in b.drops do
			local row = Instance.new("TextLabel")
			row.Name = "Drop_" .. tostring(idx)
			row.LayoutOrder = idx
			row.Size = UDim2.new(1, 0, 0, 24)
			row.BackgroundTransparency = 1
			row.FontFace = FONT_SERIF
			row.TextSize = 17
			row.TextXAlignment = Enum.TextXAlignment.Left
			row.TextColor3 = COLORS.InkWhite
			row.Text = string.format("- %s (%s)", drop.name, formatDropChance(drop.chancePct))
			row.ZIndex = 8
			row.Parent = dropsList
			InkTheme.AddInkTextStroke(row, 1.6)
		end

		setPreviewEnemy(def.id)
	end

	local function renderBestiaryGrid()
		clearChildrenKeepLayout(gridScroll)
		local q = string.lower(string.gsub(searchQuery, "^%s*(.-)%s*$", "%1"))
		local firstVisibleId: string? = nil
		local selectedStillVisible = false

		for idx, enemyId in EnemyConfig.BestiaryOrder do
			local def = EnemyConfig.Defs[enemyId]
			if not def then
				continue
			end
			if q ~= "" then
				local hay = string.lower(def.displayName .. " " .. def.sizeClass .. " " .. def.bestiary.location)
				if not string.find(hay, q, 1, true) then
					continue
				end
			end

			if not firstVisibleId then
				firstVisibleId = enemyId
			end
			if enemyId == selectedEnemyId then
				selectedStillVisible = true
			end

			local isSel = (enemyId == selectedEnemyId)
			local kills = getBestiaryKills(enemyId)
			local btn, fillImg, borderImg = InkTheme.CreateStretchWobblySlotButton(
				gridScroll,
				"Card_" .. enemyId,
				UDim2.fromOffset(68, 68),
				if isSel then Color3.fromRGB(42, 44, 54) else Color3.fromRGB(20, 21, 26),
				if isSel then COLORS.InkWhite else Color3.fromRGB(210, 208, 204),
				8,
				(idx - 1) % 4
			)
			btn.LayoutOrder = idx
			fillImg.ImageTransparency = if isSel then 0.04 else 0.14
			borderImg.ImageTransparency = if isSel then 0 else 0.18

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Name = "CardName"
			nameLbl.Position = UDim2.fromOffset(4, 4)
			nameLbl.Size = UDim2.new(1, -8, 1, -8)
			nameLbl.BackgroundTransparency = 1
			nameLbl.FontFace = FONT_BOLD
			nameLbl.TextSize = 15
			nameLbl.TextScaled = true
			nameLbl.TextWrapped = true
			nameLbl.TextColor3 = COLORS.InkWhite
			nameLbl.Text = def.displayName
			nameLbl.Active = false
			nameLbl.ZIndex = 10
			nameLbl.Parent = btn
			local lim = Instance.new("UITextSizeConstraint")
			lim.MinTextSize = 11
			lim.MaxTextSize = 16
			lim.Parent = nameLbl
			InkTheme.AddInkTextStroke(nameLbl, 1.5)

			-- Tiny green discovered pip (matching Pilgrammed screenshot's top-right green mark!)
			if kills > 0 then
				local pip = Instance.new("Frame")
				pip.Name = "DiscoveredPip"
				pip.AnchorPoint = Vector2.new(1, 0)
				pip.Position = UDim2.new(1, -5, 0, 5)
				pip.Size = UDim2.fromOffset(7, 7)
				pip.BackgroundColor3 = Color3.fromRGB(92, 232, 134)
				pip.BorderSizePixel = 0
				pip.Active = false
				pip.ZIndex = 11
				pip.Parent = btn
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(1, 0)
				corner.Parent = pip
			end

			local capturedId = enemyId
			btn.Activated:Connect(function()
				selectedEnemyId = capturedId
				renderBestiaryGrid()
				renderBestiaryDetails()
			end)
		end

		if not selectedStillVisible and firstVisibleId then
			selectedEnemyId = firstVisibleId
		end
	end

	-- ================================================================ 4. Quests Tab (Live Quest Log!)
	local function renderQuestsTab()
		clearChildrenKeepLayout(questsScroll)
		local order = 1
		addSectionHeading(questsScroll, order, "Active Quests", COLORS.InkGold)
		order += 1

		local questsTable = (slotState.quests :: {
			active: { [string]: { state: string, progress: number } }?,
			completed: { [string]: number }?,
		}?) or {}
		local activeMap = questsTable.active or {}
		local completedMap = questsTable.completed or {}

		local activeCount = 0
		for _, qid in QuestDefs.OrderedIds do
			local qdef = QuestDefs.Get(qid)
			local qstate = activeMap[qid]
			if qdef and qstate then
				activeCount += 1
				local prog = math.floor(qstate.progress or 0)
				local req = math.max(1, qdef.requiredAmount)
				local isReady = (qstate.state == "ReadyToTurnIn") or (prog >= req)

				local card = InkTheme.CreateWobblyFrame(
					questsScroll,
					"ActiveQuest_" .. qid,
					UDim2.new(1, 0, 0, 96),
					Color3.fromRGB(24, 24, 30),
					0.10,
					if isReady then COLORS.InkGold else Color3.fromRGB(224, 222, 218),
					8
				)
				card.LayoutOrder = order
				order += 1

				local qTitle = Instance.new("TextLabel")
				qTitle.Position = UDim2.fromOffset(14, 8)
				qTitle.Size = UDim2.new(0.68, 0, 0, 24)
				qTitle.BackgroundTransparency = 1
				qTitle.FontFace = FONT_BOLD
				qTitle.TextSize = 18
				qTitle.TextXAlignment = Enum.TextXAlignment.Left
				qTitle.TextColor3 = if isReady then COLORS.InkGold else COLORS.InkWhite
				qTitle.Text = qdef.title .. (if isReady then "  [Ready to Turn In]" else "")
				qTitle.ZIndex = 10
				qTitle.Parent = card
				InkTheme.AddInkTextStroke(qTitle, 1.6)

				local rewText = string.format("+%dG  •  +%d EXP", qdef.goldReward, qdef.expReward)
				if qdef.rewardWeaponChoices and #qdef.rewardWeaponChoices > 0 then
					rewText ..= "  •  Weapon Choice"
				end
				local qRew = Instance.new("TextLabel")
				qRew.AnchorPoint = Vector2.new(1, 0)
				qRew.Position = UDim2.new(1, -14, 0, 10)
				qRew.Size = UDim2.new(0.32, 0, 0, 20)
				qRew.BackgroundTransparency = 1
				qRew.FontFace = FONT_BOLD
				qRew.TextSize = 13
				qRew.TextXAlignment = Enum.TextXAlignment.Right
				qRew.TextColor3 = COLORS.InkGold
				qRew.Text = rewText
				qRew.ZIndex = 10
				qRew.Parent = card
				InkTheme.AddInkTextStroke(qRew, 1.3)

				local qObj = Instance.new("TextLabel")
				qObj.Position = UDim2.fromOffset(14, 34)
				qObj.Size = UDim2.new(1, -28, 0, 20)
				qObj.BackgroundTransparency = 1
				qObj.FontFace = FONT_SERIF
				qObj.TextSize = 15
				qObj.TextXAlignment = Enum.TextXAlignment.Left
				qObj.TextColor3 = COLORS.InkMuted
				qObj.Text = if isReady then "Return to Captain Bram in Havenbrook Village" else qdef.shortObjective
				qObj.ZIndex = 10
				qObj.Parent = card
				InkTheme.AddInkTextStroke(qObj, 1.2)

				local barHolder = Instance.new("Frame")
				barHolder.Position = UDim2.fromOffset(14, 62)
				barHolder.Size = UDim2.new(1, -28, 0, 20)
				barHolder.BackgroundTransparency = 1
				barHolder.ZIndex = 9
				barHolder.Parent = card
				InkTheme.CreateSketchBarFrame(barHolder, 9, Color3.fromRGB(14, 14, 18), COLORS.InkWhite, 0.08, false)

				local barFill = Instance.new("Frame")
				barFill.Position = UDim2.fromOffset(2, 2)
				barFill.Size = UDim2.new(math.clamp(prog / req, 0, 1), -4, 1, -4)
				barFill.BackgroundColor3 = if isReady then Color3.fromRGB(98, 214, 128) else Color3.fromRGB(224, 186, 84)
				barFill.BorderSizePixel = 0
				barFill.ZIndex = 10
				barFill.Parent = barHolder

				local barLbl = Instance.new("TextLabel")
				barLbl.Size = UDim2.fromScale(1, 1)
				barLbl.BackgroundTransparency = 1
				barLbl.FontFace = FONT_BOLD
				barLbl.TextSize = 13
				barLbl.TextColor3 = COLORS.InkWhite
				barLbl.Text = string.format("%d / %d %s", prog, req, qdef.targetDisplayName)
				barLbl.ZIndex = 15
				barLbl.Parent = barHolder
				InkTheme.AddInkTextStroke(barLbl, 1.4)
			end
		end

		-- Fallback to liveQuestTracker if slotState snapshot hasn't refreshed yet
		if activeCount == 0 and liveQuestTracker and liveQuestTracker.mode == "Quest" then
			activeCount = 1
			local card = InkTheme.CreateWobblyFrame(
				questsScroll,
				"LiveQuestCard",
				UDim2.new(1, 0, 0, 72),
				Color3.fromRGB(24, 24, 30),
				0.10,
				COLORS.InkGold,
				8
			)
			card.LayoutOrder = order
			order += 1
			local qLbl = Instance.new("TextLabel")
			qLbl.Position = UDim2.fromOffset(14, 10)
			qLbl.Size = UDim2.new(1, -28, 1, -20)
			qLbl.BackgroundTransparency = 1
			qLbl.FontFace = FONT_SERIF
			qLbl.TextSize = 16
			qLbl.TextWrapped = true
			qLbl.TextXAlignment = Enum.TextXAlignment.Left
			qLbl.TextColor3 = COLORS.InkWhite
			qLbl.Text = string.format(
				"%s — %s (%d / %d)",
				tostring(liveQuestTracker.title or "Quest"),
				tostring(liveQuestTracker.objective or ""),
				math.floor((liveQuestTracker.progress :: number?) or 0),
				math.max(1, math.floor((liveQuestTracker.required :: number?) or 1))
			)
			qLbl.ZIndex = 10
			qLbl.Parent = card
			InkTheme.AddInkTextStroke(qLbl, 1.4)
		end

		if activeCount == 0 then
			local emptyCard = InkTheme.CreateWobblyFrame(
				questsScroll,
				"NoActiveQuests",
				UDim2.new(1, 0, 0, 60),
				Color3.fromRGB(20, 21, 26),
				0.12,
				Color3.fromRGB(162, 162, 174),
				8
			)
			emptyCard.LayoutOrder = order
			order += 1

			local emptyLbl = Instance.new("TextLabel")
			emptyLbl.Position = UDim2.fromOffset(14, 8)
			emptyLbl.Size = UDim2.new(1, -28, 1, -16)
			emptyLbl.BackgroundTransparency = 1
			emptyLbl.FontFace = FONT_ITALIC
			emptyLbl.TextSize = 15
			emptyLbl.TextWrapped = true
			emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
			emptyLbl.TextColor3 = COLORS.InkMuted
			emptyLbl.Text = "No active quests right now. Speak with Captain Bram in Havenbrook Village to take on a bounty."
			emptyLbl.ZIndex = 10
			emptyLbl.Parent = emptyCard
			InkTheme.AddInkTextStroke(emptyLbl, 1.2)
		end

		-- Available & Completed Quests Overview
		addSectionHeading(questsScroll, order, "Quest Archive", COLORS.InkWhite)
		order += 1

		for _, qid in QuestDefs.OrderedIds do
			local qdef = QuestDefs.Get(qid)
			if not qdef then
				continue
			end
			local timesDone = math.floor(completedMap[qid] or 0)
			local isActive = activeMap[qid] ~= nil
			local prereqOk = (qdef.prereqQuestId == nil) or ((completedMap[qdef.prereqQuestId] or 0) > 0)
			local statusStr = if isActive
				then "In Progress"
				elseif timesDone > 0 and not qdef.repeatable then "Completed"
				elseif timesDone > 0 then string.format("Completed x%d (Repeatable)", timesDone)
				elseif prereqOk then "Available (Captain Bram)"
				else "Locked"
			local statusCol = if isActive
				then COLORS.InkGold
				elseif timesDone > 0 then Color3.fromRGB(134, 232, 152)
				elseif prereqOk then Color3.fromRGB(164, 212, 255)
				else COLORS.InkMuted

			local row = InkTheme.CreateWobblyFrame(
				questsScroll,
				"Archive_" .. qid,
				UDim2.new(1, 0, 0, 54),
				Color3.fromRGB(20, 21, 26),
				0.12,
				Color3.fromRGB(154, 154, 166),
				8
			)
			row.LayoutOrder = order
			order += 1

			local tLbl = Instance.new("TextLabel")
			tLbl.Position = UDim2.fromOffset(14, 6)
			tLbl.Size = UDim2.new(0.60, 0, 0, 22)
			tLbl.BackgroundTransparency = 1
			tLbl.FontFace = FONT_BOLD
			tLbl.TextSize = 16
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.TextColor3 = COLORS.InkWhite
			tLbl.Text = qdef.title
			tLbl.ZIndex = 10
			tLbl.Parent = row
			InkTheme.AddInkTextStroke(tLbl, 1.5)

			local oLbl = Instance.new("TextLabel")
			oLbl.Position = UDim2.fromOffset(14, 28)
			oLbl.Size = UDim2.new(0.65, 0, 0, 18)
			oLbl.BackgroundTransparency = 1
			oLbl.FontFace = FONT_SERIF
			oLbl.TextSize = 13
			oLbl.TextXAlignment = Enum.TextXAlignment.Left
			oLbl.TextColor3 = COLORS.InkMuted
			oLbl.Text = qdef.shortObjective
			oLbl.ZIndex = 10
			oLbl.Parent = row

			local sLbl = Instance.new("TextLabel")
			sLbl.AnchorPoint = Vector2.new(1, 0.5)
			sLbl.Position = UDim2.new(1, -14, 0.5, 0)
			sLbl.Size = UDim2.new(0.35, 0, 0, 22)
			sLbl.BackgroundTransparency = 1
			sLbl.FontFace = FONT_BOLD
			sLbl.TextSize = 14
			sLbl.TextXAlignment = Enum.TextXAlignment.Right
			sLbl.TextColor3 = statusCol
			sLbl.Text = statusStr
			sLbl.ZIndex = 10
			sLbl.Parent = row
			InkTheme.AddInkTextStroke(sLbl, 1.3)
		end
	end

	-- ================================================================ 5. Achievements Tab (Compact Preview / Placeholder)
	local function renderAchievementsTab()
		clearChildrenKeepLayout(achieveScroll)
		local order = 1
		addSectionHeading(achieveScroll, order, "Achievements", Color3.fromRGB(142, 226, 152))
		order += 1

		local totalKills = getSlotNumber("kills", "Kills", 0)
		local lv = getSlotNumber("level", "Level", 1)
		local discovered = 0
		for _, eid in EnemyConfig.BestiaryOrder do
			if getBestiaryKills(eid) > 0 then
				discovered += 1
			end
		end

		local milestones = {
			{ title = "First Blood", desc = "Defeat your first enemy in Havenbrook.", done = totalKills >= 1 },
			{ title = "Prairie Explorer", desc = "Discover at least 3 creatures in the Bestiary.", done = discovered >= 3 },
			{ title = "Seasoned Adventurer", desc = "Reach Level 5 through quests and combat.", done = lv >= 5 },
			{ title = "Master Bestiary", desc = "Defeat every known creature across The Prairie & Bandit Mine.", done = discovered >= #EnemyConfig.BestiaryOrder },
		}

		for _, m in milestones do
			local card = InkTheme.CreateWobblyFrame(
				achieveScroll,
				"Ach_" .. m.title,
				UDim2.new(1, 0, 0, 56),
				if m.done then Color3.fromRGB(28, 42, 32) else Color3.fromRGB(20, 21, 26),
				0.12,
				if m.done then Color3.fromRGB(134, 232, 152) else Color3.fromRGB(154, 154, 166),
				8
			)
			card.LayoutOrder = order
			order += 1

			local tl = Instance.new("TextLabel")
			tl.Position = UDim2.fromOffset(14, 6)
			tl.Size = UDim2.new(0.70, 0, 0, 22)
			tl.BackgroundTransparency = 1
			tl.FontFace = FONT_BOLD
			tl.TextSize = 16
			tl.TextXAlignment = Enum.TextXAlignment.Left
			tl.TextColor3 = if m.done then Color3.fromRGB(156, 244, 168) else COLORS.InkWhite
			tl.Text = m.title
			tl.ZIndex = 10
			tl.Parent = card
			InkTheme.AddInkTextStroke(tl, 1.5)

			local dl = Instance.new("TextLabel")
			dl.Position = UDim2.fromOffset(14, 28)
			dl.Size = UDim2.new(0.75, 0, 0, 18)
			dl.BackgroundTransparency = 1
			dl.FontFace = FONT_SERIF
			dl.TextSize = 13
			dl.TextXAlignment = Enum.TextXAlignment.Left
			dl.TextColor3 = COLORS.InkMuted
			dl.Text = m.desc
			dl.ZIndex = 10
			dl.Parent = card

			local bl = Instance.new("TextLabel")
			bl.AnchorPoint = Vector2.new(1, 0.5)
			bl.Position = UDim2.new(1, -14, 0.5, 0)
			bl.Size = UDim2.fromOffset(100, 22)
			bl.BackgroundTransparency = 1
			bl.FontFace = FONT_BOLD
			bl.TextSize = 14
			bl.TextXAlignment = Enum.TextXAlignment.Right
			bl.TextColor3 = if m.done then Color3.fromRGB(134, 232, 152) else COLORS.InkMuted
			bl.Text = if m.done then "Unlocked" else "Locked"
			bl.ZIndex = 10
			bl.Parent = card
			InkTheme.AddInkTextStroke(bl, 1.3)
		end

		local note = Instance.new("TextLabel")
		note.LayoutOrder = order
		note.Size = UDim2.new(1, 0, 0, 28)
		note.BackgroundTransparency = 1
		note.FontFace = FONT_ITALIC
		note.TextSize = 14
		note.TextXAlignment = Enum.TextXAlignment.Left
		note.TextColor3 = COLORS.InkMuted
		note.Text = "More achievements & boss titles will be added in upcoming updates."
		note.ZIndex = 8
		note.Parent = achieveScroll
	end

	-- ================================================================ 6. Guild Tab (Compact Placeholder)
	local function renderGuildTab()
		clearChildrenKeepLayout(guildScroll)
		addSectionHeading(guildScroll, 1, "Guild Affiliation", Color3.fromRGB(198, 162, 236))

		local card = InkTheme.CreateWobblyFrame(
			guildScroll,
			"GuildPlaceholderCard",
			UDim2.new(1, 0, 0, 148),
			Color3.fromRGB(22, 20, 28),
			0.12,
			Color3.fromRGB(178, 148, 212),
			8
		)
		card.LayoutOrder = 2

		local h = Instance.new("TextLabel")
		h.Position = UDim2.fromOffset(16, 14)
		h.Size = UDim2.new(1, -32, 0, 26)
		h.BackgroundTransparency = 1
		h.FontFace = FONT_BOLD
		h.TextSize = 20
		h.TextXAlignment = Enum.TextXAlignment.Left
		h.TextColor3 = COLORS.InkWhite
		h.Text = "No Guild Joined"
		h.ZIndex = 10
		h.Parent = card
		InkTheme.AddInkTextStroke(h, 1.8)

		local p = Instance.new("TextLabel")
		p.Position = UDim2.fromOffset(16, 48)
		p.Size = UDim2.new(1, -32, 0, 84)
		p.BackgroundTransparency = 1
		p.FontFace = FONT_SERIF
		p.TextSize = 15
		p.TextWrapped = true
		p.TextXAlignment = Enum.TextXAlignment.Left
		p.TextYAlignment = Enum.TextYAlignment.Top
		p.TextColor3 = COLORS.InkMuted
		p.Text = "Guild Halls, Faction Quests, and Guild Ranks are coming soon.\n\nExplore Havenbrook, The Prairie, and the Bandit Mine to prepare for guild recruitment."
		p.ZIndex = 10
		p.Parent = card
		InkTheme.AddInkTextStroke(p, 1.2)
	end

	-- ================================================================ 7. Status Tab (Live Character Attributes & Loadout)
	local function renderStatusTab()
		clearChildrenKeepLayout(statusScroll)
		local lv = getSlotNumber("level", "Level", 1)
		local exp = getSlotNumber("exp", "Exp", 0)
		local nextExp = StatFormula.ExpRequiredForLevel(lv)
		local gold = getSlotNumber("gold", "Gold", 0)
		local bankGold = getSlotNumber("bankGold", "BankGold", 0)
		local totalKills = getSlotNumber("kills", "Kills", 0)

		local equipped = (slotState.equipped :: { helmet: string?, armor: string?, accessories: { [string]: string } }?)
			or { helmet = nil, armor = nil, accessories = {} }
		local skills = (slotState.skills :: { [string]: number }?) or {}
		local usedSp = SkillCatalog.ComputeUsedPoints(skills)
		local freeSp = math.max(0, StatFormula.MaxSkillPoints(lv) - usedSp)
		local eqDelta = EquipmentCatalog.AccumulateStats(equipped)
		local skDelta = SkillCatalog.AccumulateStats(skills)
		local final = StatFormula.Compute(lv, eqDelta, skDelta)

		addSectionHeading(
			statusScroll,
			1,
			string.format("Character Status  —  Lv.%d  (%d/%d EXP  •  %d Free SP)", lv, math.floor(exp), nextExp, freeSp),
			Color3.fromRGB(162, 188, 248)
		)

		local summary = InkTheme.CreateWobblyFrame(
			statusScroll,
			"StatusSummary",
			UDim2.new(1, 0, 0, 46),
			Color3.fromRGB(22, 23, 30),
			0.10,
			COLORS.InkWhite,
			8
		)
		summary.LayoutOrder = 2

		local sumLbl = Instance.new("TextLabel")
		sumLbl.Position = UDim2.fromOffset(14, 0)
		sumLbl.Size = UDim2.new(1, -28, 1, 0)
		sumLbl.BackgroundTransparency = 1
		sumLbl.FontFace = FONT_BOLD
		sumLbl.TextSize = 15
		sumLbl.TextXAlignment = Enum.TextXAlignment.Left
		sumLbl.TextColor3 = COLORS.InkGold
		sumLbl.Text = string.format(
			"Pocket Gold: %dG    |    Bank Vault: %dG    |    Total Kills: %d",
			math.floor(gold),
			math.floor(bankGold),
			math.floor(totalKills)
		)
		sumLbl.ZIndex = 10
		sumLbl.Parent = summary
		InkTheme.AddInkTextStroke(sumLbl, 1.4)

		local statGrid = Instance.new("Frame")
		statGrid.Name = "StatusStatGrid"
		statGrid.LayoutOrder = 3
		statGrid.Size = UDim2.new(1, 0, 0, 174)
		statGrid.BackgroundTransparency = 1
		statGrid.ZIndex = 7
		statGrid.Parent = statusScroll

		local uig = Instance.new("UIGridLayout")
		uig.CellSize = UDim2.new(0.5, -5, 0, 30)
		uig.CellPadding = UDim2.fromOffset(10, 6)
		uig.SortOrder = Enum.SortOrder.LayoutOrder
		uig.Parent = statGrid

		local entries = {
			{ k = "Max Health", v = tostring(final.maxHealth), col = Color3.fromRGB(255, 118, 108) },
			{ k = "Max Mana", v = tostring(final.maxMana), col = Color3.fromRGB(112, 176, 255) },
			{ k = "Strength", v = string.format("%d (+%d%% Melee)", final.strength, math.floor((final.meleeDamageMult - 1) * 100 + 0.5)), col = Color3.fromRGB(246, 162, 72) },
			{ k = "Intellect", v = string.format("%d (+%d%% Magic)", final.intellect, math.floor((final.magicDamageMult - 1) * 100 + 0.5)), col = Color3.fromRGB(112, 176, 255) },
			{ k = "Dexterity", v = string.format("%d (+%d%% Spd)", final.dexterity, math.floor(final.swingSpeedBonus * 100 + 0.5)), col = Color3.fromRGB(255, 234, 96) },
			{ k = "Defense", v = string.format("%d (-%d%% DR)", final.defense, math.floor(final.damageReduction * 100 + 0.5)), col = Color3.fromRGB(186, 198, 218) },
			{ k = "Agility", v = string.format("%d (+%.1f Spd)", final.agility, final.bonusWalkSpeed), col = Color3.fromRGB(116, 232, 146) },
			{ k = "Crit Chance", v = string.format("%d%% (%.2fx)", math.floor(final.critChance * 100 + 0.5), final.critDamage), col = COLORS.InkGold },
			{ k = "Parry Window", v = string.format("+%.2fs Bonus", final.parryWindowBonus), col = Color3.fromRGB(168, 228, 255) },
			{ k = "Heal On Kill", v = string.format("+%d HP", final.healOnKill), col = Color3.fromRGB(142, 240, 174) },
		}

		for idx, item in entries do
			local cell = InkTheme.CreateWobblyFrame(
				statGrid,
				"Stat_" .. tostring(idx),
				UDim2.fromOffset(100, 30),
				Color3.fromRGB(20, 21, 26),
				0.12,
				Color3.fromRGB(144, 146, 158),
				8
			)
			cell.LayoutOrder = idx

			local kl = Instance.new("TextLabel")
			kl.Position = UDim2.fromOffset(10, 0)
			kl.Size = UDim2.new(0.45, 0, 1, 0)
			kl.BackgroundTransparency = 1
			kl.FontFace = FONT_BOLD
			kl.TextSize = 14
			kl.TextXAlignment = Enum.TextXAlignment.Left
			kl.TextColor3 = item.col
			kl.Text = item.k
			kl.ZIndex = 10
			kl.Parent = cell
			InkTheme.AddInkTextStroke(kl, 1.2)

			local vl = Instance.new("TextLabel")
			vl.AnchorPoint = Vector2.new(1, 0)
			vl.Position = UDim2.new(1, -10, 0, 0)
			vl.Size = UDim2.new(0.55, -10, 1, 0)
			vl.BackgroundTransparency = 1
			vl.FontFace = FONT_SERIF
			vl.TextSize = 14
			vl.TextXAlignment = Enum.TextXAlignment.Right
			vl.TextColor3 = COLORS.InkWhite
			vl.Text = item.v
			vl.ZIndex = 10
			vl.Parent = cell
		end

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
		local char = LocalPlayer.Character
		local eqWepId = if char then (char:GetAttribute("EquippedWeapon") :: string?) else nil
		local eqWepSpec = if eqWepId then WeaponCatalog.Get(eqWepId) else nil

		local gearCard = InkTheme.CreateWobblyFrame(
			statusScroll,
			"EquippedGearCard",
			UDim2.new(1, 0, 0, 82),
			Color3.fromRGB(20, 21, 26),
			0.12,
			COLORS.InkGold,
			8
		)
		gearCard.LayoutOrder = 4

		local gearTxt = Instance.new("TextLabel")
		gearTxt.Position = UDim2.fromOffset(14, 8)
		gearTxt.Size = UDim2.new(1, -28, 1, -16)
		gearTxt.BackgroundTransparency = 1
		gearTxt.FontFace = FONT_SERIF
		gearTxt.TextSize = 14
		gearTxt.TextWrapped = true
		gearTxt.TextXAlignment = Enum.TextXAlignment.Left
		gearTxt.TextYAlignment = Enum.TextYAlignment.Top
		gearTxt.TextColor3 = COLORS.InkWhite
		gearTxt.Text = string.format(
			"Weapon: %s    |    Helmet: %s    |    Armor: %s\nAccessories (%d/%d): %s",
			if eqWepSpec then eqWepSpec.displayName else "Unarmed",
			if helmetDef then helmetDef.name else "None",
			if armorDef then armorDef.name else "None",
			#accNames,
			EquipmentCatalog.AccessorySlots,
			if #accNames > 0 then table.concat(accNames, ", ") else "None"
		)
		gearTxt.ZIndex = 10
		gearTxt.Parent = gearCard
	end

	-- ================================================================ 4B. Boss Soul Tab Rendering (4 Active Slots)
	local function getSoulState(): ({ [string]: boolean }, { string })
		local raw = slotState.souls
		local unlocked: { [string]: boolean } = {}
		local equipped: { string } = {}
		if typeof(raw) == "table" then
			local t = raw :: { [string]: any }
			if typeof(t.unlocked) == "table" then
				for k, v in t.unlocked :: { [string]: any } do
					if v == true then
						unlocked[k] = true
					end
				end
			end
			if typeof(t.equipped) == "table" then
				for _, sid in t.equipped :: { any } do
					if typeof(sid) == "string" then
						table.insert(equipped, sid)
					end
				end
			end
		end
		return unlocked, equipped
	end

	local renderSoulTab: () -> ()
	renderSoulTab = function()
		local unlockedMap, equippedList = getSoulState()
		local inCombat = LocalPlayer:GetAttribute("InCombat") == true

		soulActiveTitle.Text = string.format("Active Boss Souls (%d / %d)", #equippedList, SoulCatalog.MaxActiveSlots)
		if inCombat then
			soulCombatBadge.Text = "IN COMBAT — Soul Slots Locked"
			soulCombatBadge.TextColor3 = Color3.fromRGB(255, 118, 114)
		else
			soulCombatBadge.Text = "Out of Combat — Click a Soul to Equip or Unequip"
			soulCombatBadge.TextColor3 = Color3.fromRGB(168, 232, 186)
		end

		-- 1. Render 4 Active Soul Slots across top strip
		clearChildrenKeepLayout(soulSlotsRow)
		for slotIdx = 1, SoulCatalog.MaxActiveSlots do
			local eqId = equippedList[slotIdx]
			local eqDef = if eqId then SoulCatalog.Get(eqId) else nil
			local slotBtn = InkTheme.CreateStretchWobblySlotButton(
				soulSlotsRow,
				"ActiveSoulSlot_" .. tostring(slotIdx),
				UDim2.fromOffset(178, 48),
				if eqDef then Color3.fromRGB(34, 30, 38) else Color3.fromRGB(18, 19, 24),
				if eqDef then eqDef.heartColor else Color3.fromRGB(122, 124, 138),
				9,
				if slotIdx % 2 == 1 then 0 else 2
			)
			slotBtn.LayoutOrder = slotIdx

			if eqDef then
				local h = createHeartEmblem(slotBtn, 34, eqDef.heartColor, false, 11)
				h.AnchorPoint = Vector2.new(0, 0.5)
				h.Position = UDim2.new(0, 10, 0.5, 0)

				local nameL = Instance.new("TextLabel")
				nameL.Position = UDim2.fromOffset(50, 6)
				nameL.Size = UDim2.new(1, -58, 0, 20)
				nameL.BackgroundTransparency = 1
				nameL.FontFace = FONT_BOLD
				nameL.TextSize = 15
				nameL.TextXAlignment = Enum.TextXAlignment.Left
				nameL.TextColor3 = eqDef.accentColor
				nameL.Text = eqDef.displayName
				nameL.ZIndex = 12
				nameL.Parent = slotBtn
				InkTheme.AddInkTextStroke(nameL, 1.4)

				local subL = Instance.new("TextLabel")
				subL.Position = UDim2.fromOffset(50, 25)
				subL.Size = UDim2.new(1, -58, 0, 16)
				subL.BackgroundTransparency = 1
				subL.FontFace = FONT_ITALIC
				subL.TextSize = 12
				subL.TextXAlignment = Enum.TextXAlignment.Left
				subL.TextColor3 = if inCombat then Color3.fromRGB(224, 136, 132) else COLORS.InkMuted
				subL.Text = if inCombat then "Locked in combat" else "Click to unequip"
				subL.ZIndex = 12
				subL.Parent = slotBtn

				local sid = eqDef.id
				slotBtn.Activated:Connect(function()
					selectedSoulId = sid
					if not inCombat then
						SfxController.PlayUI("Click")
						soulAction:FireServer("Unequip", sid)
					else
						renderSoulTab()
					end
				end)
			else
				local h = createHeartEmblem(slotBtn, 30, Color3.fromRGB(48, 50, 60), true, 11)
				h.AnchorPoint = Vector2.new(0, 0.5)
				h.Position = UDim2.new(0, 10, 0.5, 0)

				local emptyL = Instance.new("TextLabel")
				emptyL.Position = UDim2.fromOffset(48, 0)
				emptyL.Size = UDim2.new(1, -54, 1, 0)
				emptyL.BackgroundTransparency = 1
				emptyL.FontFace = FONT_ITALIC
				emptyL.TextSize = 14
				emptyL.TextXAlignment = Enum.TextXAlignment.Left
				emptyL.TextColor3 = Color3.fromRGB(132, 134, 148)
				emptyL.Text = string.format("Slot %d  (Empty)", slotIdx)
				emptyL.ZIndex = 12
				emptyL.Parent = slotBtn
			end
		end

		-- 2. Render Boss Soul Heart Collection Grid (left column)
		clearChildrenKeepLayout(soulGridScroll)
		local unlockedCount = 0
		for idx, sid in SoulCatalog.OrderedIds do
			local def = SoulCatalog.Get(sid)
			if not def then
				continue
			end
			local isUnlocked = unlockedMap[sid] == true
			local isEquipped = table.find(equippedList, sid) ~= nil
			local isSelected = (sid == selectedSoulId)
			if isUnlocked then
				unlockedCount += 1
			end

			local tileFill = if isSelected
				then Color3.fromRGB(44, 42, 54)
				elseif isUnlocked then Color3.fromRGB(24, 24, 30)
				else Color3.fromRGB(16, 17, 22)
			local tileBorder = if isSelected
				then COLORS.InkGold
				elseif isEquipped then def.heartColor
				elseif isUnlocked then COLORS.InkWhite
				else Color3.fromRGB(116, 118, 132)

			local tile = InkTheme.CreateStretchWobblySlotButton(
				soulGridScroll,
				"SoulTile_" .. sid,
				UDim2.fromOffset(74, 82),
				tileFill,
				tileBorder,
				8,
				(idx - 1) % 4
			)
			tile.LayoutOrder = idx

			local heart = createHeartEmblem(tile, 44, def.heartColor, not isUnlocked, 11)
			heart.AnchorPoint = Vector2.new(0.5, 0)
			heart.Position = UDim2.new(0.5, 0, 0, 8)

			local lbl = Instance.new("TextLabel")
			lbl.AnchorPoint = Vector2.new(0.5, 1)
			lbl.Position = UDim2.new(0.5, 0, 1, -5)
			lbl.Size = UDim2.new(1, -8, 0, 22)
			lbl.BackgroundTransparency = 1
			lbl.FontFace = FONT_BOLD
			lbl.TextSize = 12
			lbl.TextScaled = true
			lbl.TextColor3 = if isUnlocked then def.accentColor else Color3.fromRGB(142, 144, 158)
			lbl.Text = if isUnlocked then def.displayName else "???"
			lbl.ZIndex = 12
			lbl.Parent = tile
			InkTheme.AddInkTextStroke(lbl, 1.3)
			local tc = Instance.new("UITextSizeConstraint")
			tc.MaxTextSize = 13
			tc.MinTextSize = 9
			tc.Parent = lbl

			if isEquipped then
				local dot = Instance.new("Frame")
				dot.AnchorPoint = Vector2.new(1, 0)
				dot.Position = UDim2.new(1, -6, 0, 6)
				dot.Size = UDim2.fromOffset(10, 10)
				dot.BackgroundColor3 = COLORS.InkGold
				dot.BorderSizePixel = 0
				dot.ZIndex = 15
				dot.Parent = tile
				local dc = Instance.new("UICorner")
				dc.CornerRadius = UDim.new(1, 0)
				dc.Parent = dot
				local ds = Instance.new("UIStroke")
				ds.Color = COLORS.InkBlack
				ds.Thickness = 1.5
				ds.Parent = dot
			end

			tile.Activated:Connect(function()
				selectedSoulId = sid
				SfxController.PlayUI("Click")
				renderSoulTab()
			end)
		end
		soulCollectionLbl.Text = string.format("Boss Soul Hearts (%d / %d)", unlockedCount, #SoulCatalog.OrderedIds)

		-- 3. Render Selected Soul Details (right pane)
		local def = SoulCatalog.Get(selectedSoulId) or SoulCatalog.Defs.Heavyweight
		if not def then
			return
		end
		local isUnlocked = unlockedMap[def.id] == true
		local isEquipped = table.find(equippedList, def.id) ~= nil

		for _, ch in soulDetailIconHost:GetChildren() do
			ch:Destroy()
		end
		local bigHeart = createHeartEmblem(soulDetailIconHost, 70, def.heartColor, not isUnlocked, 10)
		bigHeart.AnchorPoint = Vector2.new(0.5, 0.5)
		bigHeart.Position = UDim2.fromScale(0.5, 0.5)

		if isUnlocked then
			soulDetailName.Text = def.displayName
			soulDetailName.TextColor3 = def.accentColor
			soulDetailSource.Text = "Boss Source: " .. def.sourceBoss
			soulDetailStatus.Text = if isEquipped then "Equipped in Active Slot" else "Unlocked — Ready to Equip"
			soulDetailStatus.TextColor3 = if isEquipped then COLORS.InkGold else Color3.fromRGB(142, 236, 162)
			soulBuffTxt.Text = def.buffSummary
			soulTradeTxt.Text = def.tradeoffSummary
			soulLoreTxt.Text = '"' .. def.lore .. '"'
		else
			soulDetailName.Text = if def.implemented then "Locked Boss Soul" else "Uncharted Soul"
			soulDetailName.TextColor3 = Color3.fromRGB(168, 170, 184)
			soulDetailSource.Text = "Boss Source: " .. def.sourceBoss
			soulDetailStatus.Text = "Locked — Defeat this Boss to unlock its Heart"
			soulDetailStatus.TextColor3 = Color3.fromRGB(224, 152, 138)
			soulBuffTxt.Text = "???"
			soulTradeTxt.Text = "???"
			soulLoreTxt.Text = '"' .. def.lore .. '"'
		end

		local btnLbl = soulActionBtn:FindFirstChild("Label")
		local setBtnText = function(txt: string)
			if btnLbl and btnLbl:IsA("TextLabel") then
				btnLbl.Text = txt
			end
		end

		if not isUnlocked then
			InkTheme.SetButtonFill(soulActionBtn, Color3.fromRGB(48, 50, 60))
			InkTheme.SetButtonBorder(soulActionBtn, Color3.fromRGB(136, 138, 152))
			setBtnText("Locked Soul")
		elseif inCombat then
			InkTheme.SetButtonFill(soulActionBtn, Color3.fromRGB(84, 38, 42))
			InkTheme.SetButtonBorder(soulActionBtn, Color3.fromRGB(224, 118, 118))
			setBtnText("Locked While In Combat")
		elseif isEquipped then
			InkTheme.SetButtonFill(soulActionBtn, COLORS.DangerRed)
			InkTheme.SetButtonBorder(soulActionBtn, COLORS.InkWhite)
			setBtnText("Unequip Soul")
		elseif #equippedList >= SoulCatalog.MaxActiveSlots then
			InkTheme.SetButtonFill(soulActionBtn, Color3.fromRGB(98, 72, 36))
			InkTheme.SetButtonBorder(soulActionBtn, COLORS.InkGold)
			setBtnText("All 4 Slots Full")
		else
			InkTheme.SetButtonFill(soulActionBtn, COLORS.BuyGreen)
			InkTheme.SetButtonBorder(soulActionBtn, COLORS.InkWhite)
			setBtnText(string.format("Equip Soul (%d/%d)", #equippedList, SoulCatalog.MaxActiveSlots))
		end
	end

	soulActionBtn.Activated:Connect(function()
		local unlockedMap, equippedList = getSoulState()
		if LocalPlayer:GetAttribute("InCombat") == true then
			return
		end
		if unlockedMap[selectedSoulId] ~= true then
			return
		end
		SfxController.PlayUI("Click")
		if table.find(equippedList, selectedSoulId) then
			soulAction:FireServer("Unequip", selectedSoulId)
		elseif #equippedList < SoulCatalog.MaxActiveSlots then
			soulAction:FireServer("Equip", selectedSoulId)
		end
	end)

	LocalPlayer:GetAttributeChangedSignal("InCombat"):Connect(function()
		if isOpen and activeTab == "Soul" then
			renderSoulTab()
		end
	end)

	-- ================================================================ 8. Tab Switching & Wiring
	local function renderActiveTab()
		for id, pg in pages do
			pg.Visible = (id == activeTab)
		end
		for id, info in tabButtons do
			local active = (id == activeTab)
			local c = info.baseColor
			InkTheme.SetButtonFill(
				info.btn,
				if active then c else Color3.new(c.R * 0.58, c.G * 0.58, c.B * 0.58)
			)
			InkTheme.SetButtonBorder(
				info.btn,
				if active then COLORS.InkWhite else Color3.fromRGB(168, 166, 174)
			)
			info.btn.Size = UDim2.fromOffset(info.btn.Size.X.Offset, if active then 36 else 31)
		end

		if activeTab == "Bestiary" then
			renderBestiaryGrid()
			renderBestiaryDetails()
		elseif activeTab == "Soul" then
			renderSoulTab()
		elseif activeTab == "Quests" then
			renderQuestsTab()
		elseif activeTab == "Achievements" then
			renderAchievementsTab()
		elseif activeTab == "Guild" then
			renderGuildTab()
		elseif activeTab == "Status" then
			renderStatusTab()
		end
	end

	for idx, tdef in tabDefs do
		local btn = InkTheme.CreateWobblyLabeledButton(
			tabBar,
			"Tab_" .. tdef.id,
			UDim2.fromOffset(tdef.width, 32),
			tdef.color,
			tdef.label,
			16,
			10
		)
		btn.LayoutOrder = idx
		tabButtons[tdef.id] = { btn = btn, baseColor = tdef.color }

		local tabId = tdef.id
		btn.Activated:Connect(function()
			activeTab = tabId
			renderActiveTab()
		end)
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		searchQuery = searchBox.Text
		if isOpen and activeTab == "Bestiary" then
			renderBestiaryGrid()
			renderBestiaryDetails()
		end
	end)

	openFn = function(tab: BookTabId?)
		if onCloseOthers then
			onCloseOthers()
		end
		if tab then
			activeTab = tab
		end
		local wasOpen = isOpen
		isOpen = true
		backdrop.Visible = true
		LocalPlayer:SetAttribute("MenuModalOpen", true)
		if not wasOpen then
			SfxController.PlayUI("MenuOpen")
		end
		renderActiveTab()
	end

	closeFn = function()
		if not isOpen then
			return
		end
		isOpen = false
		backdrop.Visible = false
		LocalPlayer:SetAttribute("MenuModalOpen", false)
		SfxController.PlayUI("MenuClose")
	end

	refreshFn = function()
		if isOpen then
			renderActiveTab()
		end
	end

	closeBtn.Activated:Connect(function()
		PilgrammedBookController.Close()
	end)
	backdrop.Activated:Connect(function()
		PilgrammedBookController.Close()
	end)

	menuOpen.OnClientEvent:Connect(function()
		if isOpen then
			isOpen = false
			backdrop.Visible = false
		end
	end)

	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if (kind == "Snapshot" or kind == "SlotReady") and typeof(payload) == "table" then
			local data = payload :: { [string]: any }
			if typeof(data.slot) == "table" then
				slotState = data.slot :: { [string]: any }
				if refreshFn then
					refreshFn()
				end
			end
		end
	end)

	questSync.OnClientEvent:Connect(function(payload: unknown)
		if typeof(payload) == "table" then
			liveQuestTracker = payload :: { [string]: any }
			if isOpen and activeTab == "Quests" then
				renderQuestsTab()
			end
		end
	end)

	for _, eid in EnemyConfig.BestiaryOrder do
		LocalPlayer:GetAttributeChangedSignal("Bestiary_" .. eid):Connect(function()
			if isOpen and activeTab == "Bestiary" then
				renderBestiaryGrid()
				renderBestiaryDetails()
			end
		end)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Escape and isOpen then
			PilgrammedBookController.Close()
		end
	end)

	-- Gentle front-facing three-quarter showcase sway (always keeps face, helm/hat & weapon clearly visible!)
	RunService.RenderStepped:Connect(function(dt: number)
		if not isOpen or activeTab ~= "Bestiary" or not activePreviewModel then
			return
		end
		previewSwayPhase += dt * 0.85
		local yaw = BASE_FRONT_YAW + math.sin(previewSwayPhase) * math.rad(11)
		local dist = activePreviewDist
		local lookY = activePreviewLookY
		previewCam.CFrame = CFrame.lookAt(
			Vector3.new(math.sin(yaw) * dist, lookY + 0.65, math.cos(yaw) * dist),
			Vector3.new(0, lookY, 0)
		)
	end)

	-- Responsive clamped UIScale matching viewport (PC, Tablet & Phone safe!)
	local function updateScale()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local scale = math.min((vp.X * 0.92) / (WIN_W + 24), (vp.Y * 0.84) / (WIN_H + 46))
		winScale.Scale = math.clamp(scale, 0.56, 1.12)
	end
	updateScale()
	local cam0 = workspace.CurrentCamera
	if cam0 then
		cam0:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
end

return PilgrammedBookController
