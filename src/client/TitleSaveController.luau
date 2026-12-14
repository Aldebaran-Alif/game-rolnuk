--!strict
-- Pilgrammed-inspired Stylized Main Menu (curved arc navigation, dynamic undulating wave ribbon,
-- live R6 character silhouette ViewportFrame, tilted serif logo + clickable splash text),
-- integrated 5 Save File Slots (File 1..5), Controls/Credits drawers, Top-Left Utility Bar,
-- and Settings Modal (Damage Numbers, Quest Guide Beam, Show DPS, Reduced Motion, Manual Save).
-- Zero external asset IDs; single RenderStepped loop disconnected automatically once in-game.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local InkTheme = require(script.Parent:WaitForChild("PilgrammedInkTheme"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

local LocalPlayer = Players.LocalPlayer
local FONT_BOLD = InkTheme.FONT_BOLD
local FONT_ITALIC = InkTheme.FONT_ITALIC_REG
local FONT_SANS_BOLD = InkTheme.FONT_BOLD

local TitleSaveController = {}

-- ================================================================ Types & Pilgrammed Tokens
type SlotMeta = {
	exists: boolean,
	level: number?,
	gold: number?,
	bankGold: number?,
	playSeconds: number?,
	createdAt: number?,
	lastPlayed: number?,
	tutorialState: string?,
}

type MenuId = "Play" | "Files" | "Settings" | "Controls" | "Credits"

type MenuSpec = {
	id: MenuId,
	label: string,
	subtitle: string,
	posX: number, -- normalized 0..1 on viewport
	posY: number,
	rotDeg: number,
	accent: Color3,
}

type MenuRow = {
	spec: MenuSpec,
	btn: TextButton,
	scaleObj: UIScale,
	mainLbl: TextLabel,
	shadowLbl: TextLabel,
	stroke: UIStroke,
	curScale: number,
	curShiftX: number,
}

local PALETTE = table.freeze({
	BgTop = Color3.fromRGB(32, 62, 118),
	BgMid = Color3.fromRGB(18, 36, 76),
	BgBot = Color3.fromRGB(11, 21, 46),
	SweepDark = Color3.fromRGB(24, 54, 114),
	SweepMid = Color3.fromRGB(52, 108, 198),
	SweepTrim = Color3.fromRGB(242, 236, 218),
	InkSurface = Color3.fromRGB(14, 13, 16),
	InkSlot = Color3.fromRGB(24, 24, 30),
	InkSlotActive = Color3.fromRGB(40, 48, 72),
	InkWhite = Color3.fromRGB(250, 246, 234),
	SplashYellow = Color3.fromRGB(245, 228, 0),
	CloseCoral = Color3.fromRGB(255, 92, 108),
	SilhouetteBody = Color3.fromRGB(12, 24, 48),
	SilhouetteHead = Color3.fromRGB(24, 48, 92),
	SilhouetteHair = Color3.fromRGB(16, 32, 64),
})

local MENU_SPECS: { MenuSpec } = {
	{
		id = "Play",
		label = "PLAY",
		subtitle = "BEGIN PILGRIMAGE",
		posX = 0.65,
		posY = 0.25,
		rotDeg = -15,
		accent = Color3.fromRGB(222, 184, 78), -- Pilgrammed Gold
	},
	{
		id = "Files",
		label = "FILES",
		subtitle = "SAVE SLOTS 1 - 5",
		posX = 0.685,
		posY = 0.375,
		rotDeg = -7,
		accent = Color3.fromRGB(78, 152, 255), -- Pilgrammed Mana Blue
	},
	{
		id = "Settings",
		label = "SETTINGS",
		subtitle = "COMFORT & DISPLAY",
		posX = 0.705,
		posY = 0.50,
		rotDeg = 1,
		accent = Color3.fromRGB(78, 214, 162), -- Pilgrammed Soul Mint
	},
	{
		id = "Controls",
		label = "CONTROLS",
		subtitle = "COMBAT & MOVES",
		posX = 0.69,
		posY = 0.625,
		rotDeg = 9,
		accent = Color3.fromRGB(232, 130, 48), -- Pilgrammed Strength Ember
	},
	{
		id = "Credits",
		label = "LORE",
		subtitle = "HAVENBROOK CHRONICLE",
		posX = 0.655,
		posY = 0.745,
		rotDeg = 16,
		accent = Color3.fromRGB(150, 174, 218), -- Moonlight Silver
	},
}

local SPLASH_TEXTS: { string } = {
	"Parry everything, fear nothing!",
	"Press C mid-air to crash the earth!",
	"Bank your Gold before the Thieves do!",
	"Now with 100% pure R6 energy!",
	"Elder-ton is still waiting in the grotto...",
	"Tip: F to Parry, Q to Roll or Dive!",
}

-- ================================================================ Pure Helpers
local function formatPlayTime(sec: number): string
	local s = math.max(0, math.floor(sec))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local r = s % 60
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%02dm %02ds", m, r)
end

local function formatUnixDate(ts: number?): string
	if not ts or ts <= 0 then
		return "New File"
	end
	local ok, formatted = pcall(function()
		return os.date("%b %d, %H:%M", ts)
	end)
	return if ok and typeof(formatted) == "string" then formatted else "Saved"
end

local function evalQuadBezier(p0: Vector2, p1: Vector2, p2: Vector2, t: number): Vector2
	local u = 1 - t
	return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t)
end

-- Smooth cosine S-curve transition from leftY to rightY across [x0, x1]
local function smoothStep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function positionRibbonSegment(seg: Frame, a: Vector2, b: Vector2, thickness: number)
	local diff = b - a
	local len = diff.Magnitude
	local mid = (a + b) * 0.5
	local overlap = math.max(6, thickness * 0.36)
	seg.Position = UDim2.fromOffset(mid.X, mid.Y)
	seg.Size = UDim2.fromOffset(math.max(2, len + overlap), thickness)
	seg.Rotation = math.deg(math.atan2(diff.Y, diff.X))
end

local function makeBorderedFrame(parent: Instance, name: string, bg: Color3, rimCol: Color3, _rimThick: number): Frame
	local f = InkTheme.CreateWobblyFrame(parent, name, UDim2.fromOffset(100, 40), bg, 0.04, rimCol, 5, 0.44)
	return f
end

local function makeCloseCircle(parent: Instance, zIndex: number): TextButton
	local btn = InkTheme.CreateSketchCloseButton(parent, UDim2.new(1, -8, 0, 10), 44, zIndex)
	btn.Name = "CloseBtn"
	return btn
end

-- ================================================================ R6 Silhouette Viewport Builder
local NECK_PIVOT = Vector3.new(0, 1.02, 0)
local HEAD_SCREEN_ANCHOR = Vector2.new(0.31, 0.56)

type RigPartEntry = {
	part: BasePart,
	offset: CFrame,
}

type SilhouetteRigData = {
	model: Model,
	headEntries: { RigPartEntry },
	bodyEntries: { RigPartEntry },
}

-- Computes neck-local rotation CFrame so character's front (-Z) turns toward a normalized screen point (x, y).
-- Camera sits at -Z looking toward +Z, so screen-right is -X and screen-up is +Y.
local function computeHeadLookCFrame(targetX: number, targetY: number): CFrame
	local dx = math.clamp(targetX - HEAD_SCREEN_ANCHOR.X, -0.45, 0.55)
	local dy = math.clamp(HEAD_SCREEN_ANCHOR.Y - targetY, -0.42, 0.42) -- positive = UP on screen

	local lookTarget = NECK_PIVOT + Vector3.new(-dx * 8.2, dy * 6.8, -5.2)
	local baseLook = CFrame.lookAt(NECK_PIVOT, lookTarget)
	local lookRot = baseLook - baseLook.Position
	-- Expressive Persona-style tilt: slightly lean head back when looking up at PLAY, dip forward for LORE
	local rollRad = math.rad(math.clamp(-dy * 26, -11, 11))
	return lookRot * CFrame.Angles(0, 0, rollRad)
end

local HEAD_ATTACHMENT_NAMES: { [string]: boolean } = {
	HatAttachment = true,
	HairAttachment = true,
	FaceFrontAttachment = true,
	FaceCenterAttachment = true,
	NeckAttachment = true,
}

local function isHeadAccessoryPart(part: BasePart, origTorsoCF: CFrame): boolean
	for _, ch in part:GetChildren() do
		if ch:IsA("Attachment") and HEAD_ATTACHMENT_NAMES[ch.Name] then
			return true
		end
	end
	local relY = origTorsoCF:PointToObjectSpace(part.Position).Y
	return relY > 0.65
end

local function buildFallbackR6Silhouette(worldModel: WorldModel): SilhouetteRigData
	local rig = Instance.new("Model")
	rig.Name = "SilhouetteRig"

	local function part(name: string, size: Vector3, cf: CFrame, col: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = col
		p.Size = size
		p.CFrame = cf
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = rig
		return p
	end

	local torso = part("Torso", Vector3.new(2, 2, 1), CFrame.new(0, 0, 0), PALETTE.SilhouetteBody)
	local head = part("Head", Vector3.new(1.22, 1.22, 1.22), CFrame.new(0, 1.54, 0), PALETTE.SilhouetteHead)
	local hm = Instance.new("SpecialMesh")
	hm.MeshType = Enum.MeshType.Head
	hm.Scale = Vector3.new(1.22, 1.22, 1.22)
	hm.Parent = head

	local rArm = part("Right Arm", Vector3.new(0.98, 2, 1), CFrame.new(1.52, 0, 0), PALETTE.SilhouetteBody)
	local lArm = part("Left Arm", Vector3.new(0.98, 2, 1), CFrame.new(-1.52, 0, 0), PALETTE.SilhouetteBody)
	local rLeg = part("Right Leg", Vector3.new(1, 2, 1), CFrame.new(0.5, -2, 0), PALETTE.SilhouetteBody)
	local lLeg = part("Left Leg", Vector3.new(1, 2, 1), CFrame.new(-0.5, -2, 0), PALETTE.SilhouetteBody)

	local neckCF = CFrame.new(NECK_PIVOT)
	local headEntries: { RigPartEntry } = {
		{ part = head, offset = neckCF:ToObjectSpace(head.CFrame) },
	}
	local bodyEntries: { RigPartEntry } = {
		{ part = torso, offset = torso.CFrame },
		{ part = rArm, offset = rArm.CFrame },
		{ part = lArm, offset = lArm.CFrame },
		{ part = rLeg, offset = rLeg.CFrame },
		{ part = lLeg, offset = lLeg.CFrame },
	}

	rig.PrimaryPart = torso
	rig.Parent = worldModel
	return { model = rig, headEntries = headEntries, bodyEntries = bodyEntries }
end

local R6_CLEAN_OFFSETS: { [string]: CFrame } = {
	Torso = CFrame.new(0, 0, 0),
	Head = CFrame.new(0, 1.56, 0),
	["Right Arm"] = CFrame.new(1.52, 0, 0),
	["Left Arm"] = CFrame.new(-1.52, 0, 0),
	["Right Leg"] = CFrame.new(0.5, -2, 0),
	["Left Leg"] = CFrame.new(-0.5, -2, 0),
}

local function populateAvatarSilhouette(worldModel: WorldModel, character: Model?): SilhouetteRigData
	worldModel:ClearAllChildren()
	if not character then
		return buildFallbackR6Silhouette(worldModel)
	end

	local torsoInst = character:FindFirstChild("Torso")
	local headInst = character:FindFirstChild("Head")
	if not (torsoInst and torsoInst:IsA("BasePart") and headInst and headInst:IsA("BasePart")) then
		return buildFallbackR6Silhouette(worldModel)
	end

	local prevArch = character.Archivable
	character.Archivable = true
	local ok, cloned = pcall(function()
		return character:Clone()
	end)
	character.Archivable = prevArch
	if not (ok and cloned and cloned:IsA("Model")) then
		return buildFallbackR6Silhouette(worldModel)
	end

	local cloneTorso = cloned:FindFirstChild("Torso")
	local cloneHead = cloned:FindFirstChild("Head")
	if not (cloneTorso and cloneTorso:IsA("BasePart") and cloneHead and cloneHead:IsA("BasePart")) then
		cloned:Destroy()
		return buildFallbackR6Silhouette(worldModel)
	end

	local origHeadCF = cloneHead.CFrame
	local origTorsoCF = cloneTorso.CFrame

	-- Strip runtime scripts/sounds/decals/tools/joints; keep real Head FileMesh & Accessories intact
	for _, desc in cloned:GetDescendants() do
		if desc:IsA("BaseScript") or desc:IsA("Sound") or desc:IsA("Decal") or desc:IsA("Texture")
			or desc:IsA("BillboardGui") or desc:IsA("ParticleEmitter") or desc:IsA("Trail")
			or desc:IsA("Humanoid") or desc:IsA("Tool") or desc:IsA("Shirt") or desc:IsA("Pants")
			or desc:IsA("ShirtGraphic") or desc:IsA("BodyColors") or desc:IsA("Highlight")
			or desc:IsA("JointInstance") or desc:IsA("SurfaceAppearance")
		then
			desc:Destroy()
		elseif desc:IsA("SpecialMesh") then
			desc.TextureId = ""
		elseif desc:IsA("MeshPart") then
			desc.TextureID = ""
		end
	end

	-- Snap standard R6 limbs upright and partition parts into Head rig (pivots at Neck) vs Body rig
	local neckCF = CFrame.new(NECK_PIVOT)
	local headEntries: { RigPartEntry } = {}
	local bodyEntries: { RigPartEntry } = {}

	for _, desc in cloned:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "HumanoidRootPart" then
				desc.Transparency = 1
			else
				desc.Anchored = true
				desc.CanCollide = false
				desc.Material = Enum.Material.SmoothPlastic
				local cleanCF = R6_CLEAN_OFFSETS[desc.Name]
				if cleanCF then
					desc.CFrame = cleanCF
					if desc.Name == "Head" then
						desc.Color = PALETTE.SilhouetteHead
						table.insert(headEntries, { part = desc, offset = neckCF:ToObjectSpace(cleanCF) })
					else
						desc.Color = PALETTE.SilhouetteBody
						table.insert(bodyEntries, { part = desc, offset = cleanCF })
					end
				elseif desc:FindFirstAncestorOfClass("Accessory") then
					if isHeadAccessoryPart(desc, origTorsoCF) then
						local relToHead = origHeadCF:ToObjectSpace(desc.CFrame)
						local placedCF = R6_CLEAN_OFFSETS.Head * relToHead
						desc.CFrame = placedCF
						desc.Color = PALETTE.SilhouetteHair
						table.insert(headEntries, { part = desc, offset = neckCF:ToObjectSpace(placedCF) })
					else
						local placedCF = origTorsoCF:ToObjectSpace(desc.CFrame)
						desc.CFrame = placedCF
						desc.Color = PALETTE.SilhouetteBody
						table.insert(bodyEntries, { part = desc, offset = placedCF })
					end
				else
					local placedCF = origTorsoCF:ToObjectSpace(desc.CFrame)
					desc.CFrame = placedCF
					desc.Color = PALETTE.SilhouetteBody
					table.insert(bodyEntries, { part = desc, offset = placedCF })
				end
			end
		end
	end

	cloned.PrimaryPart = cloneTorso
	cloned.Parent = worldModel
	return { model = cloned, headEntries = headEntries, bodyEntries = bodyEntries }
end

-- ================================================================ Main Controller
local started = false
local toggleSettingsImpl: (() -> ())? = nil
local closeSettingsImpl: (() -> ())? = nil

function TitleSaveController.ToggleSettings()
	if toggleSettingsImpl then
		toggleSettingsImpl()
	end
end

function TitleSaveController.CloseSettings()
	if closeSettingsImpl then
		closeSettingsImpl()
	end
end

function TitleSaveController.Start(showToast: ((string, Color3?) -> ())?)
	if started then
		return
	end
	started = true

	local saveSlotAction = Net.WaitForSaveSlotActionEvent()
	local profileSync = Net.WaitForProfileSyncEvent()
	local settingsAction = Net.WaitForSettingsActionEvent()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	for _, oldName in { "PilgrammedTitleGui", "PilgrammedUtilityGui" } do
		local old = playerGui:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end

	-- ================================================================ 1. Stylized Main Menu ScreenGui
	local titleGui = Instance.new("ScreenGui")
	titleGui.Name = "PilgrammedTitleGui"
	titleGui.ResetOnSpawn = false
	titleGui.DisplayOrder = 90
	titleGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	titleGui.ScreenInsets = Enum.ScreenInsets.None
	titleGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	titleGui.Parent = playerGui

	-- Full-bleed twilight ink click-shield backdrop (white base so UIGradient renders true colors)
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "TitleBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.ZIndex = 1
	backdrop.Parent = titleGui

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Rotation = 124
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, PALETTE.BgTop),
		ColorSequenceKeypoint.new(0.55, PALETTE.BgMid),
		ColorSequenceKeypoint.new(1, PALETTE.BgBot),
	})
	bgGrad.Parent = backdrop

	-- Subtle classic Pilgrammed faint grid overlay (homage to MENUPILGRAMMED.png)
	local gridLayer = Instance.new("Frame")
	gridLayer.Name = "PilgrammedGrid"
	gridLayer.Size = UDim2.fromScale(1, 1)
	gridLayer.BackgroundTransparency = 1
	gridLayer.ZIndex = 2
	gridLayer.Parent = backdrop
	for i = 1, 11 do
		local vLine = Instance.new("Frame")
		vLine.Position = UDim2.fromScale(i / 12, 0)
		vLine.Size = UDim2.new(0, 1, 1, 0)
		vLine.BackgroundColor3 = PALETTE.InkWhite
		vLine.BackgroundTransparency = 0.95
		vLine.BorderSizePixel = 0
		vLine.Parent = gridLayer
	end
	for j = 1, 6 do
		local hLine = Instance.new("Frame")
		hLine.Position = UDim2.fromScale(0, j / 7)
		hLine.Size = UDim2.new(1, 0, 0, 1)
		hLine.BackgroundColor3 = PALETTE.InkWhite
		hLine.BackgroundTransparency = 0.95
		hLine.BorderSizePixel = 0
		hLine.Parent = gridLayer
	end

	-- Top-left sweeping decorative curved ink arcs (3 layered bands like reference video)
	local sweepLayer = Instance.new("Frame")
	sweepLayer.Name = "TopLeftSweeps"
	sweepLayer.Size = UDim2.fromScale(1, 1)
	sweepLayer.BackgroundTransparency = 1
	sweepLayer.ClipsDescendants = true
	sweepLayer.ZIndex = 3
	sweepLayer.Parent = backdrop

	local SWEEP_SEGS = 12
	type SweepBand = {
		segs: { Frame },
		p0: Vector2,
		p1: Vector2,
		p2: Vector2,
		thickRatio: number,
	}
	local sweepBands: { SweepBand } = {}
	local function addSweepBand(name: string, color: Color3, p0: Vector2, p1: Vector2, p2: Vector2, thickRatio: number, z: number)
		local segs: { Frame } = table.create(SWEEP_SEGS)
		for i = 1, SWEEP_SEGS do
			local f = Instance.new("Frame")
			f.Name = name .. "_" .. tostring(i)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.BackgroundColor3 = color
			f.BorderSizePixel = 0
			f.ZIndex = z
			f.Parent = sweepLayer
			segs[i] = f
		end
		table.insert(sweepBands, { segs = segs, p0 = p0, p1 = p1, p2 = p2, thickRatio = thickRatio })
	end

	addSweepBand("SweepDark", PALETTE.SweepDark, Vector2.new(0.22, 0.66), Vector2.new(0.26, 0.14), Vector2.new(0.62, -0.18), 0.16, 3)
	addSweepBand("SweepMid", PALETTE.SweepMid, Vector2.new(0.19, 0.64), Vector2.new(0.23, 0.10), Vector2.new(0.56, -0.18), 0.085, 4)
	addSweepBand("SweepTrim", PALETTE.SweepTrim, Vector2.new(0.17, 0.62), Vector2.new(0.21, 0.07), Vector2.new(0.51, -0.18), 0.020, 5)

	-- Dynamic undulating selection ribbon sweeping behind the silhouette and bending into selected item
	local ribbonLayer = Instance.new("Frame")
	ribbonLayer.Name = "SelectionRibbon"
	ribbonLayer.Size = UDim2.fromScale(1, 1)
	ribbonLayer.BackgroundTransparency = 1
	ribbonLayer.ClipsDescendants = true
	ribbonLayer.ZIndex = 4
	ribbonLayer.Parent = backdrop

	local RIBBON_SEGS = 26
	local ribbonShadowSegs: { Frame } = table.create(RIBBON_SEGS)
	local ribbonMainSegs: { Frame } = table.create(RIBBON_SEGS)
	local ribbonTrimSegs: { Frame } = table.create(RIBBON_SEGS)
	for i = 1, RIBBON_SEGS do
		local sh = Instance.new("Frame")
		sh.Name = "RibShadow_" .. tostring(i)
		sh.AnchorPoint = Vector2.new(0.5, 0.5)
		sh.BackgroundColor3 = Color3.fromRGB(5, 6, 12)
		sh.BackgroundTransparency = 0.42
		sh.BorderSizePixel = 0
		sh.ZIndex = 4
		sh.Parent = ribbonLayer
		ribbonShadowSegs[i] = sh

		local mn = Instance.new("Frame")
		mn.Name = "RibMain_" .. tostring(i)
		mn.AnchorPoint = Vector2.new(0.5, 0.5)
		mn.BackgroundColor3 = MENU_SPECS[1].accent
		mn.BorderSizePixel = 0
		mn.ZIndex = 5
		mn.Parent = ribbonLayer
		ribbonMainSegs[i] = mn

		local tr = Instance.new("Frame")
		tr.Name = "RibTrim_" .. tostring(i)
		tr.AnchorPoint = Vector2.new(0.5, 0.5)
		tr.BackgroundColor3 = PALETTE.InkWhite
		tr.BackgroundTransparency = 0.35
		tr.BorderSizePixel = 0
		tr.ZIndex = 6
		tr.Parent = ribbonLayer
		ribbonTrimSegs[i] = tr
	end

	-- Left Foreground: Stylized Cel-Shaded R6 Character Silhouette ViewportFrame (soft twilight rim light)
	local silhouetteVP = Instance.new("ViewportFrame")
	silhouetteVP.Name = "CharacterSilhouette"
	silhouetteVP.AnchorPoint = Vector2.new(0.5, 1)
	silhouetteVP.Position = UDim2.fromScale(0.31, 1.03)
	silhouetteVP.Size = UDim2.fromScale(0.34, 0.74)
	silhouetteVP.BackgroundTransparency = 1
	silhouetteVP.Ambient = Color3.fromRGB(195, 210, 236)
	silhouetteVP.LightColor = Color3.fromRGB(110, 154, 224)
	silhouetteVP.LightDirection = Vector3.new(0.85, -0.25, 0.45)
	silhouetteVP.ZIndex = 6
	silhouetteVP.Parent = titleGui

	local vpWorld = Instance.new("WorldModel")
	vpWorld.Parent = silhouetteVP

	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 30
	vpCam.CFrame = CFrame.lookAt(Vector3.new(0.22, 0.58, -8.3), Vector3.new(0, 0.48, 0))
	vpCam.Parent = silhouetteVP
	silhouetteVP.CurrentCamera = vpCam

	local activeRig: SilhouetteRigData = buildFallbackR6Silhouette(vpWorld)
	local curHeadRotCF: CFrame = computeHeadLookCFrame(MENU_SPECS[1].posX, MENU_SPECS[1].posY)
	local curBodyYaw = 0

	local accRefreshPending = false
	local function refreshSilhouette(char: Model?)
		activeRig = populateAvatarSilhouette(vpWorld, char)
	end
	local function scheduleSilhouetteRefresh(char: Model)
		if not titleGui.Enabled or accRefreshPending then
			return
		end
		accRefreshPending = true
		task.delay(0.18, function()
			accRefreshPending = false
			if titleGui.Enabled and char.Parent then
				refreshSilhouette(char)
			end
		end)
	end
	local function watchCharacterAppearance(char: Model)
		refreshSilhouette(char)
		char.ChildAdded:Connect(function(ch: Instance)
			if ch:IsA("Accessory") or ch.Name == "Head" then
				scheduleSilhouetteRefresh(char)
			end
		end)
		local headInst = char:FindFirstChild("Head")
		if headInst then
			headInst.ChildAdded:Connect(function(sub: Instance)
				if sub:IsA("DataModelMesh") then
					scheduleSilhouetteRefresh(char)
				end
			end)
		end
	end
	if LocalPlayer.Character then
		watchCharacterAppearance(LocalPlayer.Character)
	else
		refreshSilhouette(nil)
	end
	LocalPlayer.CharacterAdded:Connect(function(char: Model)
		task.delay(0.2, function()
			if titleGui.Enabled then
				watchCharacterAppearance(char)
			end
		end)
	end)
	LocalPlayer.CharacterAppearanceLoaded:Connect(function(char: Model)
		if titleGui.Enabled then
			scheduleSilhouetteRefresh(char)
		end
	end)

	-- Safe-area HUD overlay for brand title, curved menu arc, and bottom-left info
	local menuStage = Instance.new("Frame")
	menuStage.Name = "MenuStage"
	menuStage.Size = UDim2.fromScale(1, 1)
	menuStage.BackgroundTransparency = 1
	menuStage.ZIndex = 8
	menuStage.Parent = titleGui

	-- Top-Left Pilgrammed Tilted Brand Logo + Clickable Splash Text (respects TopbarInset)
	local brandFrame = Instance.new("Frame")
	brandFrame.Name = "BrandHeader"
	brandFrame.Position = UDim2.fromOffset(28, 56)
	brandFrame.Size = UDim2.fromOffset(320, 78)
	brandFrame.BackgroundTransparency = 1
	brandFrame.Rotation = -4
	brandFrame.ZIndex = 9
	brandFrame.Parent = menuStage

	local brandTitle = Instance.new("TextLabel")
	brandTitle.Name = "TitleText"
	brandTitle.Size = UDim2.new(1, 0, 0, 40)
	brandTitle.BackgroundTransparency = 1
	brandTitle.FontFace = FONT_BOLD
	brandTitle.TextSize = 34
	brandTitle.TextXAlignment = Enum.TextXAlignment.Left
	brandTitle.TextColor3 = PALETTE.InkWhite
	brandTitle.Text = "HAVENBROOK"
	brandTitle.ZIndex = 10
	brandTitle.Parent = brandFrame
	local btStroke = Instance.new("UIStroke")
	btStroke.Color = Color3.new(0, 0, 0)
	btStroke.Thickness = 2.8
	btStroke.Parent = brandTitle

	-- Artistic dark ink splatter accent + hand-drawn wavy ivory rule beneath HAVENBROOK logo!
	InkTheme.CreateInkSplatter(brandFrame, UDim2.fromOffset(18, 22), 92, InkTheme.COLORS.InkBlack, 0.58, -14, 9)
	InkTheme.CreateSketchDivider(brandFrame, UDim2.fromOffset(-4, 38), UDim2.fromOffset(244, 10), 10)

	local splashIndex = math.random(1, #SPLASH_TEXTS)
	local splashBtn = Instance.new("TextButton")
	splashBtn.Name = "SplashTextBtn"
	splashBtn.Position = UDim2.fromOffset(4, 46)
	splashBtn.Size = UDim2.new(1, 40, 0, 26)
	splashBtn.BackgroundTransparency = 1
	splashBtn.AutoButtonColor = false
	splashBtn.FontFace = FONT_ITALIC
	splashBtn.TextSize = 14
	splashBtn.TextXAlignment = Enum.TextXAlignment.Left
	splashBtn.TextColor3 = PALETTE.SplashYellow
	splashBtn.Text = SPLASH_TEXTS[splashIndex]
	splashBtn.ZIndex = 10
	splashBtn.Parent = brandFrame
	local spStroke = Instance.new("UIStroke")
	spStroke.Color = Color3.new(0, 0, 0)
	spStroke.Thickness = 1.6
	spStroke.Parent = splashBtn

	splashBtn.Activated:Connect(function()
		splashIndex = (splashIndex % #SPLASH_TEXTS) + 1
		splashBtn.Text = SPLASH_TEXTS[splashIndex]
	end)

	-- Bottom-Left Active File Badge & Keybind Footer (matches reference bottom-left signature)
	local footerFrame = Instance.new("Frame")
	footerFrame.Name = "MenuFooter"
	footerFrame.AnchorPoint = Vector2.new(0, 1)
	footerFrame.Position = UDim2.new(0, 24, 1, -18)
	footerFrame.Size = UDim2.fromOffset(360, 44)
	footerFrame.BackgroundTransparency = 1
	footerFrame.ZIndex = 9
	footerFrame.Parent = menuStage

	local activeSlotBadge = Instance.new("TextLabel")
	activeSlotBadge.Size = UDim2.new(1, 0, 0, 22)
	activeSlotBadge.BackgroundTransparency = 1
	activeSlotBadge.FontFace = FONT_BOLD
	activeSlotBadge.TextSize = 16
	activeSlotBadge.TextXAlignment = Enum.TextXAlignment.Left
	activeSlotBadge.TextColor3 = PALETTE.InkWhite
	activeSlotBadge.Text = "File 1  •  Loading..."
	activeSlotBadge.ZIndex = 10
	activeSlotBadge.Parent = footerFrame
	local asStroke = Instance.new("UIStroke")
	asStroke.Color = Color3.new(0, 0, 0)
	asStroke.Thickness = 1.8
	asStroke.Parent = activeSlotBadge

	local footerHint = Instance.new("TextLabel")
	footerHint.Position = UDim2.fromOffset(0, 23)
	footerHint.Size = UDim2.new(1, 0, 0, 18)
	footerHint.BackgroundTransparency = 1
	footerHint.FontFace = FONT_SANS_BOLD
	footerHint.TextSize = 12
	footerHint.TextXAlignment = Enum.TextXAlignment.Left
	footerHint.TextColor3 = Color3.fromRGB(184, 206, 238)
	footerHint.Text = "HAVENBROOK  /  [W/S] SELECT  •  [ENTER] CONFIRM"
	footerHint.ZIndex = 10
	footerHint.Parent = footerFrame

	-- Floating Subtitle Callout riding right on the wave ribbon next to the selected item
	local subtitleTag = Instance.new("TextLabel")
	subtitleTag.Name = "RibbonSubtitle"
	subtitleTag.AnchorPoint = Vector2.new(0, 0.5)
	subtitleTag.Size = UDim2.fromOffset(240, 26)
	subtitleTag.BackgroundTransparency = 1
	subtitleTag.FontFace = FONT_SANS_BOLD
	subtitleTag.TextSize = 15
	subtitleTag.TextXAlignment = Enum.TextXAlignment.Left
	subtitleTag.TextColor3 = Color3.fromRGB(14, 16, 24)
	subtitleTag.Text = MENU_SPECS[1].subtitle
	subtitleTag.ZIndex = 9
	subtitleTag.Parent = menuStage
	local subStroke = Instance.new("UIStroke")
	subStroke.Color = PALETTE.InkWhite
	subStroke.Thickness = 1.6
	subStroke.Parent = subtitleTag

	-- Right Curved Arc of Floating Serif Menu Items
	local menuRows: { MenuRow } = {}
	local selectedIndex = 1
	local curRibbonY = MENU_SPECS[1].posY
	local curRibbonColor = MENU_SPECS[1].accent
	local openDrawer: ("None" | "Files" | "Controls" | "Credits") = "None"
	local settingsOpen = false
	local setSettingsOpen: (boolean) -> ()
	local openSubDrawer: ("None" | "Files" | "Controls" | "Credits") -> ()
	local playSelectedSlot: () -> ()

	local function selectMenuIndex(idx: number)
		local clamped = ((idx - 1) % #MENU_SPECS) + 1
		if clamped ~= selectedIndex then
			SfxController.PlayUI("UIHover")
		end
		selectedIndex = clamped
		local spec = MENU_SPECS[clamped]
		subtitleTag.Text = spec.subtitle
	end

	local function activateMenuId(id: MenuId)
		SfxController.PlayUI("UIClick")
		if id == "Play" then
			playSelectedSlot()
		elseif id == "Files" then
			openSubDrawer("Files")
		elseif id == "Settings" then
			openSubDrawer("None")
			setSettingsOpen(true)
		elseif id == "Controls" then
			openSubDrawer("Controls")
		elseif id == "Credits" then
			openSubDrawer("Credits")
		end
	end

	for idx, spec in MENU_SPECS do
		local btn = Instance.new("TextButton")
		btn.Name = "MenuArc_" .. spec.id
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Position = UDim2.fromScale(spec.posX, spec.posY)
		btn.Size = UDim2.fromOffset(290, 58)
		btn.Rotation = spec.rotDeg
		btn.BackgroundTransparency = 1
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.ZIndex = 10
		btn.Parent = menuStage

		local sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = btn

		local sh = Instance.new("TextLabel")
		sh.Name = "Shadow"
		sh.Position = UDim2.fromOffset(4, 5)
		sh.Size = UDim2.fromScale(1, 1)
		sh.BackgroundTransparency = 1
		sh.FontFace = FONT_BOLD
		sh.TextSize = 54
		sh.TextColor3 = Color3.fromRGB(6, 8, 14)
		sh.TextTransparency = 0.25
		sh.Text = spec.label
		sh.Active = false
		sh.ZIndex = 10
		sh.Parent = btn

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Label"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_BOLD
		lbl.TextSize = 54
		lbl.TextColor3 = PALETTE.InkWhite
		lbl.Text = spec.label
		lbl.Active = false
		lbl.ZIndex = 11
		lbl.Parent = btn

		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(8, 10, 18)
		st.Thickness = 3.2
		st.Parent = lbl

		local myIdx = idx
		local myId = spec.id
		btn.MouseEnter:Connect(function()
			if openDrawer ~= "None" or settingsOpen then
				return
			end
			selectMenuIndex(myIdx)
		end)
		btn.SelectionGained:Connect(function()
			if openDrawer ~= "None" or settingsOpen then
				return
			end
			selectMenuIndex(myIdx)
		end)
		btn.Activated:Connect(function()
			if openDrawer ~= "None" or settingsOpen then
				return
			end
			selectMenuIndex(myIdx)
			activateMenuId(myId)
		end)

		table.insert(menuRows, {
			spec = spec,
			btn = btn,
			scaleObj = sc,
			mainLbl = lbl,
			shadowLbl = sh,
			stroke = st,
			curScale = if idx == 1 then 1.12 else 1.0,
			curShiftX = 0,
		})
	end

	-- ================================================================ 2. Pilgrammed Ink Sub-Drawers (Files / Controls / Lore)
	local drawerBackdrop = Instance.new("TextButton")
	drawerBackdrop.Name = "SubDrawerBackdrop"
	drawerBackdrop.Size = UDim2.fromScale(1, 1)
	drawerBackdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	drawerBackdrop.BackgroundTransparency = 0.45
	drawerBackdrop.BorderSizePixel = 0
	drawerBackdrop.AutoButtonColor = false
	drawerBackdrop.Text = ""
	drawerBackdrop.Visible = false
	drawerBackdrop.ZIndex = 20
	drawerBackdrop.Parent = titleGui

	-- Save Files Drawer (Pilgrammed Ink Cloud + Filigree + Ink Splatter + 5 Save Slots!)
	local filesWin = Instance.new("Frame")
	filesWin.Name = "SaveFilesWindow"
	filesWin.AnchorPoint = Vector2.new(0.5, 0.5)
	filesWin.Position = UDim2.fromScale(0.5, 0.52)
	filesWin.Size = UDim2.fromOffset(694, 392)
	filesWin.BackgroundTransparency = 1
	filesWin.BorderSizePixel = 0
	filesWin.Visible = false
	filesWin.ZIndex = 21
	filesWin.Parent = drawerBackdrop

	InkTheme.CreateInkCloudBackdrop(filesWin, InkTheme.COLORS.CloudDeep, 0.10, 21, true, 0.91, true)
	InkTheme.CreateSketchDivider(filesWin, UDim2.fromOffset(16, 42), UDim2.new(1, -32, 0, 10), 22)

	local filesWinScale = Instance.new("UIScale")
	filesWinScale.Parent = filesWin

	local fwTitle = Instance.new("TextLabel")
	fwTitle.Position = UDim2.fromOffset(18, 12)
	fwTitle.Size = UDim2.new(1, -70, 0, 28)
	fwTitle.BackgroundTransparency = 1
	fwTitle.FontFace = FONT_BOLD
	fwTitle.TextSize = 22
	fwTitle.TextXAlignment = Enum.TextXAlignment.Left
	fwTitle.TextColor3 = Color3.fromRGB(255, 228, 134)
	fwTitle.Text = "SAVE FILES"
	fwTitle.ZIndex = 22
	fwTitle.Parent = filesWin

	local fwClose = makeCloseCircle(filesWin, 22)

	local filesList = Instance.new("Frame")
	filesList.Position = UDim2.fromOffset(16, 52)
	filesList.Size = UDim2.fromOffset(356, 316)
	filesList.BackgroundTransparency = 1
	filesList.ZIndex = 22
	filesList.Parent = filesWin

	local fLayout = Instance.new("UIListLayout")
	fLayout.Padding = UDim.new(0, 8)
	fLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fLayout.Parent = filesList

	local detailBox = makeBorderedFrame(filesWin, "SlotDetail", Color3.fromRGB(18, 18, 24), Color3.fromRGB(160, 166, 184), 1.3)
	detailBox.Position = UDim2.fromOffset(386, 52)
	detailBox.Size = UDim2.fromOffset(288, 316)
	detailBox.ZIndex = 22

	local detailTitle = Instance.new("TextLabel")
	detailTitle.Position = UDim2.fromOffset(14, 12)
	detailTitle.Size = UDim2.new(1, -28, 0, 26)
	detailTitle.BackgroundTransparency = 1
	detailTitle.FontFace = FONT_BOLD
	detailTitle.TextSize = 20
	detailTitle.TextXAlignment = Enum.TextXAlignment.Left
	detailTitle.TextColor3 = Color3.fromRGB(255, 232, 148)
	detailTitle.Text = "File 1"
	detailTitle.ZIndex = 23
	detailTitle.Parent = detailBox

	local detailBody = Instance.new("TextLabel")
	detailBody.Position = UDim2.fromOffset(14, 46)
	detailBody.Size = UDim2.new(1, -28, 0, 136)
	detailBody.BackgroundTransparency = 1
	detailBody.FontFace = FONT_SANS_BOLD
	detailBody.TextSize = 13
	detailBody.TextXAlignment = Enum.TextXAlignment.Left
	detailBody.TextYAlignment = Enum.TextYAlignment.Top
	detailBody.TextWrapped = true
	detailBody.TextColor3 = Color3.fromRGB(232, 236, 244)
	detailBody.Text = "Loading save data..."
	detailBody.ZIndex = 23
	detailBody.Parent = detailBox

	local studioNote = Instance.new("TextLabel")
	studioNote.Position = UDim2.fromOffset(14, 186)
	studioNote.Size = UDim2.new(1, -28, 0, 22)
	studioNote.BackgroundTransparency = 1
	studioNote.FontFace = FONT_ITALIC
	studioNote.TextSize = 12
	studioNote.TextXAlignment = Enum.TextXAlignment.Left
	studioNote.TextColor3 = Color3.fromRGB(168, 204, 248)
	studioNote.Text = "Autosaves every 45s & on leave"
	studioNote.ZIndex = 23
	studioNote.Parent = detailBox

	local playBtn = Instance.new("TextButton")
	playBtn.Name = "PlaySlotBtn"
	playBtn.Position = UDim2.fromOffset(14, 214)
	playBtn.Size = UDim2.new(1, -28, 0, 46)
	playBtn.BackgroundColor3 = Color3.fromRGB(48, 142, 74)
	playBtn.BorderSizePixel = 0
	playBtn.FontFace = FONT_BOLD
	playBtn.TextSize = 20
	playBtn.TextColor3 = Color3.new(1, 1, 1)
	playBtn.Text = "PLAY!"
	playBtn.ZIndex = 23
	playBtn.Parent = detailBox
	local playRim = Instance.new("UIStroke")
	playRim.Color = Color3.fromRGB(214, 255, 224)
	playRim.Thickness = 1.6
	playRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	playRim.Parent = playBtn

	local resetBtn = Instance.new("TextButton")
	resetBtn.Name = "ResetSlotBtn"
	resetBtn.Position = UDim2.fromOffset(14, 270)
	resetBtn.Size = UDim2.new(1, -28, 0, 34)
	resetBtn.BackgroundColor3 = Color3.fromRGB(84, 30, 36)
	resetBtn.BorderSizePixel = 0
	resetBtn.FontFace = FONT_BOLD
	resetBtn.TextSize = 13
	resetBtn.TextColor3 = Color3.fromRGB(255, 208, 212)
	resetBtn.Text = "Reset Save File"
	resetBtn.ZIndex = 23
	resetBtn.Parent = detailBox
	local resetRim = Instance.new("UIStroke")
	resetRim.Color = Color3.fromRGB(224, 108, 118)
	resetRim.Thickness = 1.3
	resetRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	resetRim.Parent = resetBtn

	-- Info Drawer (Controls & Havenbrook Lore — Pilgrammed Ink Cloud!)
	local infoWin = Instance.new("Frame")
	infoWin.Name = "InfoWindow"
	infoWin.AnchorPoint = Vector2.new(0.5, 0.5)
	infoWin.Position = UDim2.fromScale(0.5, 0.52)
	infoWin.Size = UDim2.fromOffset(490, 326)
	infoWin.BackgroundTransparency = 1
	infoWin.BorderSizePixel = 0
	infoWin.Visible = false
	infoWin.ZIndex = 21
	infoWin.Parent = drawerBackdrop

	InkTheme.CreateInkCloudBackdrop(infoWin, InkTheme.COLORS.CloudDeep, 0.10, 21, true, 0.91, true)

	local infoWinScale = Instance.new("UIScale")
	infoWinScale.Parent = infoWin

	local infoTitle = Instance.new("TextLabel")
	infoTitle.Position = UDim2.fromOffset(18, 12)
	infoTitle.Size = UDim2.new(1, -68, 0, 30)
	infoTitle.BackgroundTransparency = 1
	infoTitle.FontFace = FONT_BOLD
	infoTitle.TextSize = 24
	infoTitle.TextXAlignment = Enum.TextXAlignment.Left
	infoTitle.TextColor3 = Color3.fromRGB(255, 228, 134)
	infoTitle.Text = "CONTROLS"
	infoTitle.ZIndex = 22
	infoTitle.Parent = infoWin
	InkTheme.AddInkTextStroke(infoTitle, 2.0)

	InkTheme.CreateSketchDivider(infoWin, UDim2.fromOffset(16, 44), UDim2.new(1, -32, 0, 10), 22)

	local infoBody = Instance.new("TextLabel")
	infoBody.Position = UDim2.fromOffset(18, 60)
	infoBody.Size = UDim2.new(1, -36, 1, -76)
	infoBody.BackgroundTransparency = 1
	infoBody.FontFace = FONT_SANS_BOLD
	infoBody.TextSize = 14
	infoBody.TextWrapped = true
	infoBody.TextXAlignment = Enum.TextXAlignment.Left
	infoBody.TextYAlignment = Enum.TextYAlignment.Top
	infoBody.TextColor3 = Color3.fromRGB(236, 238, 246)
	infoBody.Text = ""
	infoBody.ZIndex = 22
	infoBody.Parent = infoWin

	local infoClose = makeCloseCircle(infoWin, 22)

	local CONTROLS_TEXT = table.concat({
		"Left Click  —  Light Attack Combo (M1)",
		"R           —  Heavy Attack / Weapon Art",
		"F           —  Block / Timed Perfect Parry",
		"Q           —  Roll / Side Dash (Ground)  |  Dive (Air)",
		"Space + C   —  Air Stomp (Crash Down + Airborne Launch)",
		"Ctrl        —  Toggle Sprint",
		"1 - 9       —  Equip Weapon / Hotbar Slots",
		"E           —  Interact (NPCs, Shop, Bank, Mirrors)",
	}, "\n\n")

	local LORE_TEXT = table.concat({
		"HAVENBROOK — An Open-World R6 Action-RPG",
		"",
		"Awaken inside Echoing Grotto, master timed parries and aerial stomps, bank your Gold safely in Havenbrook Village, and challenge the roaming Thieves of the frontier.",
		"",
		"• 5 Independent Cloud Save Slots",
		"• Procedural R6 Combat, High-Fall Impacts & Air Stomps",
		"• Pilgrammed-Inspired Retro-RPG Interface",
	}, "\n")

	openSubDrawer = function(kind: "None" | "Files" | "Controls" | "Credits")
		openDrawer = kind
		local anyOpen = (kind ~= "None")
		drawerBackdrop.Visible = anyOpen
		filesWin.Visible = (kind == "Files")
		infoWin.Visible = (kind == "Controls" or kind == "Credits")
		if kind == "Controls" then
			infoTitle.Text = "COMBAT & MOVEMENT"
			infoBody.Text = CONTROLS_TEXT
		elseif kind == "Credits" then
			infoTitle.Text = "HAVENBROOK CHRONICLE"
			infoBody.Text = LORE_TEXT
		end
	end

	fwClose.Activated:Connect(function()
		openSubDrawer("None")
	end)
	infoClose.Activated:Connect(function()
		openSubDrawer("None")
	end)
	drawerBackdrop.Activated:Connect(function()
		openSubDrawer("None")
	end)

	-- ================================================================ 3. Save Slot State & Rows
	local slotMetaMap: { [string]: SlotMeta } = {}
	local selectedSlotId = "1"
	local pendingResetConfirm = false
	local menuReceived = false

	type SlotRow = { btn: TextButton, rim: UIStroke, title: TextLabel, info: TextLabel }
	local slotRows: { [string]: SlotRow } = {}

	local function refreshSelectionUI()
		pendingResetConfirm = false
		resetBtn.Text = "Reset Save File"

		for i = 1, 5 do
			local sid = tostring(i)
			local row = slotRows[sid]
			local meta = slotMetaMap[sid]
			local isSel = (sid == selectedSlotId)
			if row then
				row.btn.BackgroundColor3 = if isSel then PALETTE.InkSlotActive else PALETTE.InkSlot
				row.rim.Color = if isSel then Color3.fromRGB(255, 226, 124) else Color3.fromRGB(168, 172, 186)
				row.rim.Thickness = if isSel then 2.0 else 1.2
				if meta and meta.exists then
					row.info.Text = string.format("Lv. %d  |  %dG  |  %s", meta.level or 1, (meta.gold or 0) + (meta.bankGold or 0), formatPlayTime(meta.playSeconds or 0))
					row.info.TextColor3 = Color3.fromRGB(222, 232, 246)
				else
					row.info.Text = "EMPTY FILE — Click Play to start"
					row.info.TextColor3 = Color3.fromRGB(154, 162, 178)
				end
			end
		end

		local selMeta = slotMetaMap[selectedSlotId]
		detailTitle.Text = "File " .. selectedSlotId
		if selMeta and selMeta.exists then
			detailBody.Text = string.format(
				"Level: %d\nCarried Gold: %d G\nBank Gold: %d G (Safe)\nPlay Time: %s\nLast Played: %s\nTutorial: %s",
				selMeta.level or 1,
				selMeta.gold or 0,
				selMeta.bankGold or 0,
				formatPlayTime(selMeta.playSeconds or 0),
				formatUnixDate(selMeta.lastPlayed),
				tostring(selMeta.tutorialState or "Pending")
			)
			playBtn.Text = "PLAY!"
			resetBtn.Visible = true
			activeSlotBadge.Text = string.format(
				"File %s  •  Lv. %d  •  %d G",
				selectedSlotId,
				selMeta.level or 1,
				(selMeta.gold or 0) + (selMeta.bankGold or 0)
			)
			MENU_SPECS[1].subtitle = "CONTINUE FILE " .. selectedSlotId
		else
			detailBody.Text = "Empty Save Slot\n\nStarts a fresh adventure inside Echoing Grotto with Elder-ton (tutorial optional).\n\nProgress autosaves automatically!"
			playBtn.Text = "NEW GAME!"
			resetBtn.Visible = false
			activeSlotBadge.Text = "File " .. selectedSlotId .. "  •  New Adventure"
			MENU_SPECS[1].subtitle = "NEW GAME (FILE " .. selectedSlotId .. ")"
		end
		if selectedIndex == 1 then
			subtitleTag.Text = MENU_SPECS[1].subtitle
		end
	end

	for i = 1, 5 do
		local sid = tostring(i)
		local rowBtn = Instance.new("TextButton")
		rowBtn.Name = "FileRow" .. sid
		rowBtn.LayoutOrder = i
		rowBtn.Size = UDim2.new(1, 0, 0, 56)
		rowBtn.BackgroundColor3 = PALETTE.InkSlot
		rowBtn.BorderSizePixel = 0
		rowBtn.AutoButtonColor = false
		rowBtn.Text = ""
		rowBtn.ZIndex = 23
		rowBtn.Parent = filesList

		local rim = Instance.new("UIStroke")
		rim.Color = Color3.fromRGB(168, 172, 186)
		rim.Thickness = 1.2
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = rowBtn

		local tLbl = Instance.new("TextLabel")
		tLbl.Position = UDim2.fromOffset(12, 7)
		tLbl.Size = UDim2.new(1, -76, 0, 20)
		tLbl.BackgroundTransparency = 1
		tLbl.FontFace = FONT_BOLD
		tLbl.TextSize = 15
		tLbl.TextXAlignment = Enum.TextXAlignment.Left
		tLbl.TextColor3 = Color3.fromRGB(255, 244, 212)
		tLbl.Text = "File " .. sid
		tLbl.Active = false
		tLbl.ZIndex = 24
		tLbl.Parent = rowBtn

		local iLbl = Instance.new("TextLabel")
		iLbl.Position = UDim2.fromOffset(12, 29)
		iLbl.Size = UDim2.new(1, -76, 0, 18)
		iLbl.BackgroundTransparency = 1
		iLbl.FontFace = FONT_SANS_BOLD
		iLbl.TextSize = 12
		iLbl.TextXAlignment = Enum.TextXAlignment.Left
		iLbl.TextColor3 = Color3.fromRGB(168, 174, 188)
		iLbl.Text = "Loading..."
		iLbl.Active = false
		iLbl.ZIndex = 24
		iLbl.Parent = rowBtn

		local loadTag = Instance.new("TextLabel")
		loadTag.AnchorPoint = Vector2.new(1, 0.5)
		loadTag.Position = UDim2.new(1, -10, 0.5, 0)
		loadTag.Size = UDim2.fromOffset(54, 24)
		loadTag.BackgroundColor3 = Color3.fromRGB(36, 42, 58)
		loadTag.BorderSizePixel = 0
		loadTag.FontFace = FONT_BOLD
		loadTag.TextSize = 12
		loadTag.TextColor3 = Color3.fromRGB(236, 242, 255)
		loadTag.Text = "Select"
		loadTag.Active = false
		loadTag.ZIndex = 24
		loadTag.Parent = rowBtn
		local ltRim = Instance.new("UIStroke")
		ltRim.Color = Color3.fromRGB(184, 198, 224)
		ltRim.Thickness = 1
		ltRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ltRim.Parent = loadTag

		rowBtn.Activated:Connect(function()
			selectedSlotId = sid
			refreshSelectionUI()
		end)

		slotRows[sid] = { btn = rowBtn, rim = rim, title = tLbl, info = iLbl }
	end

	playSelectedSlot = function()
		playBtn.Text = "LOADING..."
		menuRows[1].mainLbl.Text = "LOADING..."
		menuRows[1].shadowLbl.Text = "LOADING..."
		saveSlotAction:FireServer("PlaySlot", selectedSlotId)
	end

	playBtn.Activated:Connect(playSelectedSlot)

	resetBtn.Activated:Connect(function()
		if not pendingResetConfirm then
			pendingResetConfirm = true
			resetBtn.Text = "Click Again to Confirm Reset"
			return
		end
		pendingResetConfirm = false
		resetBtn.Text = "Resetting..."
		saveSlotAction:FireServer("ResetSlot", selectedSlotId)
	end)

	-- ================================================================ 4. Top-Left In-Game Utility Bar & Shared Settings Modal
	local utilGui = Instance.new("ScreenGui")
	utilGui.Name = "PilgrammedUtilityGui"
	utilGui.ResetOnSpawn = false
	utilGui.DisplayOrder = 95 -- Above TitleGui so Settings can open cleanly from Main Menu OR in-game
	utilGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	utilGui.ScreenInsets = Enum.ScreenInsets.None
	utilGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	utilGui.Enabled = true
	utilGui.Parent = playerGui

	local topBar = Instance.new("Frame")
	topBar.Name = "UtilityButtons"
	topBar.Position = UDim2.fromOffset(14, 62)
	topBar.Size = UDim2.fromOffset(186, 32)
	topBar.BackgroundTransparency = 1
	topBar.Visible = false -- Shown once SlotReady enters gameplay
	topBar.Parent = utilGui

	local tbLayout = Instance.new("UIListLayout")
	tbLayout.FillDirection = Enum.FillDirection.Horizontal
	tbLayout.Padding = UDim.new(0, 8)
	tbLayout.Parent = topBar

	local function makeUtilBtn(name: string, label: string, width: number): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.fromOffset(width, 30)
		b.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
		b.BackgroundTransparency = 0.14
		b.BorderSizePixel = 0
		b.FontFace = FONT_BOLD
		b.TextSize = 13
		b.TextColor3 = Color3.fromRGB(244, 244, 250)
		b.Text = label
		b.Parent = topBar
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(228, 228, 236)
		st.Thickness = 1.4
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = b
		return b
	end

	local settingsBtn = makeUtilBtn("SettingsBtn", "Settings", 86)
	local saveBtn = makeUtilBtn("SaveNowBtn", "Save", 68)

	local settingsOverlay = Instance.new("TextButton")
	settingsOverlay.Name = "SettingsBackdrop"
	settingsOverlay.Size = UDim2.fromScale(1, 1)
	settingsOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
	settingsOverlay.BackgroundTransparency = 0.45
	settingsOverlay.BorderSizePixel = 0
	settingsOverlay.AutoButtonColor = false
	settingsOverlay.Text = ""
	settingsOverlay.Visible = false
	settingsOverlay.ZIndex = 20
	settingsOverlay.Parent = utilGui

	local settingsWin = Instance.new("Frame")
	settingsWin.Name = "SettingsWindow"
	settingsWin.AnchorPoint = Vector2.new(0.5, 0.5)
	settingsWin.Position = UDim2.fromScale(0.5, 0.52)
	settingsWin.Size = UDim2.fromOffset(452, 566)
	settingsWin.BackgroundTransparency = 1
	settingsWin.BorderSizePixel = 0
	settingsWin.ZIndex = 21
	settingsWin.Parent = settingsOverlay

	InkTheme.CreateInkCloudBackdrop(settingsWin, InkTheme.COLORS.CloudSlate, 0.12, 21, true, 0.91, true)
	InkTheme.CreateSketchDivider(settingsWin, UDim2.fromOffset(14, 42), UDim2.new(1, -28, 0, 10), 22)

	local settingsWinScale = Instance.new("UIScale")
	settingsWinScale.Scale = 1
	settingsWinScale.Parent = settingsWin

	local sHeader = Instance.new("TextLabel")
	sHeader.Position = UDim2.fromOffset(16, 12)
	sHeader.Size = UDim2.new(1, -60, 0, 28)
	sHeader.BackgroundTransparency = 1
	sHeader.FontFace = FONT_BOLD
	sHeader.TextSize = 20
	sHeader.TextXAlignment = Enum.TextXAlignment.Left
	sHeader.TextColor3 = Color3.fromRGB(255, 228, 134)
	sHeader.Text = "SETTINGS"
	sHeader.ZIndex = 22
	sHeader.Parent = settingsWin

	local closeSettingsBtn = makeCloseCircle(settingsWin, 22)

	local toggleList = Instance.new("ScrollingFrame")
	toggleList.Name = "SettingsList"
	toggleList.Position = UDim2.fromOffset(16, 52)
	toggleList.Size = UDim2.new(1, -32, 0, 380)
	toggleList.BackgroundTransparency = 1
	toggleList.BorderSizePixel = 0
	toggleList.ScrollBarThickness = 5
	toggleList.ScrollBarImageColor3 = InkTheme.COLORS.InkWhite
	toggleList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	toggleList.CanvasSize = UDim2.new(0, 0, 0, 0)
	toggleList.ClipsDescendants = true
	toggleList.ZIndex = 22
	toggleList.Parent = settingsWin

	local tPad = Instance.new("UIPadding")
	tPad.PaddingRight = UDim.new(0, 8)
	tPad.PaddingTop = UDim.new(0, 2)
	tPad.PaddingBottom = UDim.new(0, 4)
	tPad.Parent = toggleList

	local tLayout = Instance.new("UIListLayout")
	tLayout.Padding = UDim.new(0, 8)
	tLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tLayout.Parent = toggleList

	local currentSettings: { [string]: boolean } = {
		damageNumbers = true,
		guideBeam = true,
		showDps = true,
		reducedMotion = false,
	}
	local toggleButtons: { [string]: TextButton } = {}

	local toggleSpecs: { { key: string, label: string } } = {
		{ key = "damageNumbers", label = "Damage Numbers" },
		{ key = "guideBeam", label = "Quest Guide Beam" },
		{ key = "showDps", label = "Show DPS Counter" },
		{ key = "reducedMotion", label = "Reduced Motion" },
	}

	local function refreshToggleButtons()
		for _, spec in toggleSpecs do
			local btn = toggleButtons[spec.key]
			local on = currentSettings[spec.key] == true
			if btn then
				btn.Text = if on then "ON" else "OFF"
				btn.BackgroundColor3 = if on then Color3.fromRGB(48, 134, 74) else Color3.fromRGB(68, 34, 40)
			end
		end
	end

	for idx, spec in toggleSpecs do
		local row = makeBorderedFrame(toggleList, "Toggle_" .. spec.key, PALETTE.InkSlot, Color3.fromRGB(110, 114, 128), 1.1)
		row.LayoutOrder = idx
		row.Size = UDim2.new(1, 0, 0, 38)
		row.ZIndex = 22

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.fromOffset(12, 0)
		lbl.Size = UDim2.new(1, -96, 1, 0)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_SANS_BOLD
		lbl.TextSize = 14
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = Color3.fromRGB(238, 240, 248)
		lbl.Text = spec.label
		lbl.ZIndex = 23
		lbl.Parent = row

		local tb = Instance.new("TextButton")
		tb.AnchorPoint = Vector2.new(1, 0.5)
		tb.Position = UDim2.new(1, -8, 0.5, 0)
		tb.Size = UDim2.fromOffset(66, 26)
		tb.BackgroundColor3 = Color3.fromRGB(48, 134, 74)
		tb.BorderSizePixel = 0
		tb.FontFace = FONT_BOLD
		tb.TextSize = 13
		tb.TextColor3 = Color3.new(1, 1, 1)
		tb.Text = "ON"
		tb.ZIndex = 23
		tb.Parent = row

		local k = spec.key
		tb.Activated:Connect(function()
			SfxController.PlayUI("UIClick")
			local nextVal = not (currentSettings[k] == true)
			currentSettings[k] = nextVal
			refreshToggleButtons()
			settingsAction:FireServer(k, nextVal)
		end)
		toggleButtons[k] = tb
	end

	-- HUD / UI Size Control Row (75% - 140%, step 5%, live preview + DataStore save)
	local HUD_SCALE_MIN = 0.75
	local HUD_SCALE_MAX = 1.40
	local HUD_SCALE_STEP = 0.05
	local currentHudScale = math.clamp((LocalPlayer:GetAttribute("SettingHudScale") :: number?) or 1.0, HUD_SCALE_MIN, HUD_SCALE_MAX)

	local scaleRow = makeBorderedFrame(toggleList, "Scale_hudScale", PALETTE.InkSlot, Color3.fromRGB(110, 114, 128), 1.1)
	scaleRow.LayoutOrder = #toggleSpecs + 1
	scaleRow.Size = UDim2.new(1, 0, 0, 56)
	scaleRow.ZIndex = 22

	local scaleLbl = Instance.new("TextLabel")
	scaleLbl.Position = UDim2.fromOffset(12, 4)
	scaleLbl.Size = UDim2.new(0, 140, 0, 28)
	scaleLbl.BackgroundTransparency = 1
	scaleLbl.FontFace = FONT_SANS_BOLD
	scaleLbl.TextSize = 14
	scaleLbl.TextXAlignment = Enum.TextXAlignment.Left
	scaleLbl.TextColor3 = Color3.fromRGB(238, 240, 248)
	scaleLbl.Text = "HUD / UI Size"
	scaleLbl.ZIndex = 23
	scaleLbl.Parent = scaleRow

	local function makeScaleStepBtn(name: string, text: string, xRightOffset: number, w: number, bg: Color3): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.new(1, xRightOffset, 0, 6)
		b.Size = UDim2.fromOffset(w, 26)
		b.BackgroundColor3 = bg
		b.BorderSizePixel = 0
		b.AutoButtonColor = false
		b.FontFace = FONT_BOLD
		b.TextSize = 13
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = text
		b.ZIndex = 23
		b.Parent = scaleRow
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(162, 168, 186)
		st.Thickness = 1.1
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = b
		return b
	end

	local resetScaleBtn = makeScaleStepBtn("ResetScaleBtn", "Reset", -8, 48, Color3.fromRGB(48, 46, 60))
	local plusScaleBtn = makeScaleStepBtn("PlusScaleBtn", "+", -62, 28, Color3.fromRGB(48, 118, 72))

	local scaleValLbl = Instance.new("TextLabel")
	scaleValLbl.Name = "ScaleValueLabel"
	scaleValLbl.AnchorPoint = Vector2.new(1, 0)
	scaleValLbl.Position = UDim2.new(1, -94, 0, 6)
	scaleValLbl.Size = UDim2.fromOffset(52, 26)
	scaleValLbl.BackgroundTransparency = 1
	scaleValLbl.FontFace = FONT_BOLD
	scaleValLbl.TextSize = 14
	scaleValLbl.TextColor3 = Color3.fromRGB(255, 226, 108)
	scaleValLbl.Text = "100%"
	scaleValLbl.ZIndex = 23
	scaleValLbl.Parent = scaleRow

	local minusScaleBtn = makeScaleStepBtn("MinusScaleBtn", "-", -150, 28, Color3.fromRGB(116, 44, 52))

	local scaleTrack = Instance.new("Frame")
	scaleTrack.Name = "ScaleBarTrack"
	scaleTrack.Position = UDim2.fromOffset(12, 39)
	scaleTrack.Size = UDim2.new(1, -24, 0, 8)
	scaleTrack.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
	scaleTrack.BorderSizePixel = 0
	scaleTrack.ZIndex = 23
	scaleTrack.Parent = scaleRow
	local stRim = Instance.new("UIStroke")
	stRim.Color = Color3.fromRGB(92, 96, 112)
	stRim.Thickness = 1.0
	stRim.Parent = scaleTrack

	local scaleFill = Instance.new("Frame")
	scaleFill.Name = "ScaleBarFill"
	scaleFill.Size = UDim2.fromScale(0.38, 1)
	scaleFill.BackgroundColor3 = Color3.fromRGB(246, 206, 86)
	scaleFill.BorderSizePixel = 0
	scaleFill.ZIndex = 24
	scaleFill.Parent = scaleTrack

	local function refreshHudScaleUi()
		local pct = math.floor(currentHudScale * 100 + 0.5)
		scaleValLbl.Text = tostring(pct) .. "%"
		local ratio = math.clamp((currentHudScale - HUD_SCALE_MIN) / (HUD_SCALE_MAX - HUD_SCALE_MIN), 0, 1)
		scaleFill.Size = UDim2.fromScale(ratio, 1)
		minusScaleBtn.BackgroundTransparency = if currentHudScale <= HUD_SCALE_MIN + 0.001 then 0.55 else 0
		plusScaleBtn.BackgroundTransparency = if currentHudScale >= HUD_SCALE_MAX - 0.001 then 0.55 else 0
	end

	local function applyHudScale(nextVal: number, sendToServer: boolean)
		local snapped = math.clamp(math.floor(nextVal * 20 + 0.5) / 20, HUD_SCALE_MIN, HUD_SCALE_MAX)
		currentHudScale = snapped
		LocalPlayer:SetAttribute("SettingHudScale", snapped)
		refreshHudScaleUi()
		if sendToServer then
			settingsAction:FireServer("hudScale", snapped)
		end
	end

	minusScaleBtn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
		applyHudScale(currentHudScale - HUD_SCALE_STEP, true)
	end)
	plusScaleBtn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
		applyHudScale(currentHudScale + HUD_SCALE_STEP, true)
	end)
	resetScaleBtn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
		applyHudScale(1.0, true)
	end)
	refreshHudScaleUi()

	-- Music & Ambience Volume + Mute Rows (live preview via Player Attributes -> ZoneAudioController SoundGroups!)
	local AUDIO_VOL_STEP = 0.10
	type AudioRowApi = {
		applyVolume: (nextVal: number, sendToServer: boolean) -> (),
		applyMuted: (muted: boolean, sendToServer: boolean) -> (),
	}

	local function buildAudioVolumeRow(
		rowName: string,
		layoutOrder: number,
		labelText: string,
		volSettingKey: string,
		muteSettingKey: string,
		volAttrName: string,
		muteAttrName: string,
		defaultVol: number,
		barColor: Color3
	): AudioRowApi
		local curVol = math.clamp((LocalPlayer:GetAttribute(volAttrName) :: number?) or defaultVol, 0, 1)
		local curMuted = LocalPlayer:GetAttribute(muteAttrName) == true

		local row = makeBorderedFrame(toggleList, rowName, PALETTE.InkSlot, Color3.fromRGB(110, 114, 128), 1.1)
		row.LayoutOrder = layoutOrder
		row.Size = UDim2.new(1, 0, 0, 56)
		row.ZIndex = 22

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.fromOffset(12, 4)
		lbl.Size = UDim2.new(0, 152, 0, 28)
		lbl.BackgroundTransparency = 1
		lbl.FontFace = FONT_SANS_BOLD
		lbl.TextSize = 14
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextColor3 = Color3.fromRGB(238, 240, 248)
		lbl.Text = labelText
		lbl.ZIndex = 23
		lbl.Parent = row

		local function makeRowBtn(name: string, text: string, xRightOffset: number, w: number, bg: Color3): TextButton
			local b = Instance.new("TextButton")
			b.Name = name
			b.AnchorPoint = Vector2.new(1, 0)
			b.Position = UDim2.new(1, xRightOffset, 0, 6)
			b.Size = UDim2.fromOffset(w, 26)
			b.BackgroundColor3 = bg
			b.BorderSizePixel = 0
			b.AutoButtonColor = false
			b.FontFace = FONT_BOLD
			b.TextSize = 12
			b.TextColor3 = Color3.new(1, 1, 1)
			b.Text = text
			b.ZIndex = 23
			b.Parent = row
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(162, 168, 186)
			st.Thickness = 1.1
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			st.Parent = b
			return b
		end

		local muteBtn = makeRowBtn("MuteBtn", "Mute", -8, 52, Color3.fromRGB(54, 48, 66))
		local plusBtn = makeRowBtn("PlusBtn", "+", -66, 28, Color3.fromRGB(48, 118, 72))

		local valLbl = Instance.new("TextLabel")
		valLbl.Name = "VolValueLabel"
		valLbl.AnchorPoint = Vector2.new(1, 0)
		valLbl.Position = UDim2.new(1, -98, 0, 6)
		valLbl.Size = UDim2.fromOffset(50, 26)
		valLbl.BackgroundTransparency = 1
		valLbl.FontFace = FONT_BOLD
		valLbl.TextSize = 14
		valLbl.TextColor3 = Color3.fromRGB(255, 226, 108)
		valLbl.Text = tostring(math.floor(curVol * 100 + 0.5)) .. "%"
		valLbl.ZIndex = 23
		valLbl.Parent = row

		local minusBtn = makeRowBtn("MinusBtn", "-", -152, 28, Color3.fromRGB(116, 44, 52))

		local track = Instance.new("Frame")
		track.Name = "VolBarTrack"
		track.Position = UDim2.fromOffset(12, 39)
		track.Size = UDim2.new(1, -24, 0, 8)
		track.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
		track.BorderSizePixel = 0
		track.ZIndex = 23
		track.Parent = row
		local trRim = Instance.new("UIStroke")
		trRim.Color = Color3.fromRGB(92, 96, 112)
		trRim.Thickness = 1.0
		trRim.Parent = track

		local fill = Instance.new("Frame")
		fill.Name = "VolBarFill"
		fill.Size = UDim2.fromScale(curVol, 1)
		fill.BackgroundColor3 = barColor
		fill.BorderSizePixel = 0
		fill.ZIndex = 24
		fill.Parent = track

		local function refreshRowUi()
			if curMuted then
				valLbl.Text = "MUTE"
				valLbl.TextColor3 = Color3.fromRGB(246, 122, 128)
				fill.Size = UDim2.fromScale(0, 1)
				muteBtn.Text = "Muted"
				muteBtn.BackgroundColor3 = Color3.fromRGB(132, 42, 50)
			else
				valLbl.Text = tostring(math.floor(curVol * 100 + 0.5)) .. "%"
				valLbl.TextColor3 = Color3.fromRGB(255, 226, 108)
				fill.Size = UDim2.fromScale(curVol, 1)
				muteBtn.Text = "Mute"
				muteBtn.BackgroundColor3 = Color3.fromRGB(54, 48, 66)
			end
			minusBtn.BackgroundTransparency = if curVol <= 0.001 then 0.55 else 0
			plusBtn.BackgroundTransparency = if curVol >= 0.999 then 0.55 else 0
		end

		local function applyVolume(nextVal: number, sendToServer: boolean)
			local snapped = math.clamp(math.floor(nextVal * 20 + 0.5) / 20, 0, 1)
			curVol = snapped
			if snapped > 0 and curMuted and sendToServer then
				curMuted = false
				LocalPlayer:SetAttribute(muteAttrName, false)
				settingsAction:FireServer(muteSettingKey, false)
			end
			LocalPlayer:SetAttribute(volAttrName, snapped)
			refreshRowUi()
			if sendToServer then
				settingsAction:FireServer(volSettingKey, snapped)
			end
		end

		local function applyMuted(muted: boolean, sendToServer: boolean)
			curMuted = muted
			LocalPlayer:SetAttribute(muteAttrName, muted)
			refreshRowUi()
			if sendToServer then
				settingsAction:FireServer(muteSettingKey, muted)
			end
		end

		minusBtn.Activated:Connect(function()
			applyVolume(curVol - AUDIO_VOL_STEP, true)
			if volSettingKey == "sfxVolume" then
				SfxController.Play("SwordSwing", nil, { isLocal = true, volumeMult = 0.72 })
			else
				SfxController.PlayUI("UIClick")
			end
		end)
		plusBtn.Activated:Connect(function()
			applyVolume(curVol + AUDIO_VOL_STEP, true)
			if volSettingKey == "sfxVolume" then
				SfxController.Play("SwordSwing", nil, { isLocal = true, volumeMult = 0.72 })
			else
				SfxController.PlayUI("UIClick")
			end
		end)
		muteBtn.Activated:Connect(function()
			applyMuted(not curMuted, true)
			SfxController.PlayUI("UIClick")
		end)
		refreshRowUi()

		return {
			applyVolume = applyVolume,
			applyMuted = applyMuted,
		}
	end

	local musicAudioUi = buildAudioVolumeRow(
		"Audio_musicVolume",
		#toggleSpecs + 2,
		"Music Volume",
		"musicVolume",
		"musicMuted",
		"SettingMusicVolume",
		"SettingMusicMuted",
		0.70,
		Color3.fromRGB(118, 198, 255)
	)
	local ambienceAudioUi = buildAudioVolumeRow(
		"Audio_ambienceVolume",
		#toggleSpecs + 3,
		"Ambience Volume",
		"ambienceVolume",
		"ambienceMuted",
		"SettingAmbienceVolume",
		"SettingAmbienceMuted",
		0.75,
		Color3.fromRGB(132, 226, 166)
	)
	local sfxAudioUi = buildAudioVolumeRow(
		"Audio_sfxVolume",
		#toggleSpecs + 4,
		"Combat SFX Volume",
		"sfxVolume",
		"sfxMuted",
		"SettingSfxVolume",
		"SettingSfxMuted",
		0.85,
		Color3.fromRGB(246, 174, 86)
	)
	local uiAudioUi = buildAudioVolumeRow(
		"Audio_uiVolume",
		#toggleSpecs + 5,
		"UI SFX Volume",
		"uiVolume",
		"uiMuted",
		"SettingUiVolume",
		"SettingUiMuted",
		0.80,
		Color3.fromRGB(196, 168, 252)
	)

	local modalSaveBtn = Instance.new("TextButton")
	modalSaveBtn.Position = UDim2.fromOffset(16, 442)
	modalSaveBtn.Size = UDim2.new(1, -32, 0, 36)
	modalSaveBtn.BackgroundColor3 = Color3.fromRGB(44, 86, 152)
	modalSaveBtn.BorderSizePixel = 0
	modalSaveBtn.FontFace = FONT_BOLD
	modalSaveBtn.TextSize = 14
	modalSaveBtn.TextColor3 = Color3.new(1, 1, 1)
	modalSaveBtn.Text = "Save Progress Now"
	modalSaveBtn.ZIndex = 22
	modalSaveBtn.Parent = settingsWin
	local msRim = Instance.new("UIStroke")
	msRim.Color = Color3.fromRGB(168, 212, 255)
	msRim.Thickness = 1.4
	msRim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	msRim.Parent = modalSaveBtn

	local controlsRef = Instance.new("TextLabel")
	controlsRef.Position = UDim2.fromOffset(16, 488)
	controlsRef.Size = UDim2.new(1, -32, 0, 56)
	controlsRef.BackgroundTransparency = 1
	controlsRef.FontFace = FONT_SANS_BOLD
	controlsRef.TextSize = 12
	controlsRef.TextWrapped = true
	controlsRef.TextXAlignment = Enum.TextXAlignment.Left
	controlsRef.TextColor3 = Color3.fromRGB(190, 198, 214)
	controlsRef.Text = "Click = Attack | R = Heavy | F = Parry/Block | Q = Roll/Dive\nSpace+C = Air Stomp | Ctrl = Sprint | 1-9 = Hotbar | E = Interact"
	controlsRef.ZIndex = 22
	controlsRef.Parent = settingsWin

	setSettingsOpen = function(open: boolean)
		local wasOpen = settingsOpen
		settingsOpen = open
		settingsOverlay.Visible = open
		LocalPlayer:SetAttribute("MenuModalOpen", open)
		if wasOpen ~= open then
			if open then
				SfxController.PlayUI("MenuOpen")
			else
				SfxController.PlayUI("MenuClose")
			end
		end
	end

	toggleSettingsImpl = function()
		setSettingsOpen(not settingsOverlay.Visible)
	end
	closeSettingsImpl = function()
		if settingsOverlay.Visible then
			setSettingsOpen(false)
		end
	end

	settingsBtn.Activated:Connect(function()
		setSettingsOpen(not settingsOverlay.Visible)
	end)
	closeSettingsBtn.Activated:Connect(function()
		setSettingsOpen(false)
	end)
	settingsOverlay.Activated:Connect(function()
		setSettingsOpen(false)
	end)
	saveBtn.Activated:Connect(function()
		saveSlotAction:FireServer("SaveNow")
		if showToast then
			showToast("Saving progress...", Color3.fromRGB(166, 224, 255))
		end
	end)
	modalSaveBtn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
		saveSlotAction:FireServer("SaveNow")
		if showToast then
			showToast("Saving progress...", Color3.fromRGB(166, 224, 255))
		end
	end)

	-- ================================================================ 5. Single RenderStepped Loop (Only While Menu Visible)
	local animConn: RBXScriptConnection? = nil
	local animTime = 0

	local function updateResponsiveInsets()
		local topInset = GuiService.TopbarInset
		local safeTopY = math.max(54, math.ceil(topInset.Max.Y) + 12)
		brandFrame.Position = UDim2.fromOffset(28, safeTopY)
		topBar.Position = UDim2.fromOffset(14, safeTopY)

		local cam = workspace.CurrentCamera
		if cam then
			local vp = cam.ViewportSize
			local modalScale = math.clamp(math.min((vp.X * 0.92) / 710, (vp.Y * 0.86) / 400), 0.62, 1.15)
			filesWinScale.Scale = modalScale
			infoWinScale.Scale = math.clamp(math.min((vp.X * 0.92) / 500, (vp.Y * 0.86) / 340), 0.68, 1.15)
			settingsWinScale.Scale = math.clamp(math.min((vp.X * 0.92) / 460, (vp.Y * 0.88) / 578), 0.58, 1.12)
		end
	end

	local function renderMenuFrame(dt: number)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local vp = cam.ViewportSize
		local vw, vh = vp.X, vp.Y
		if vw < 10 or vh < 10 then
			return
		end

		local reduced = GuiService.ReducedMotionEnabled or currentSettings.reducedMotion == true
		if not reduced then
			animTime += math.min(dt, 0.05)
		end

		local targetSpec = MENU_SPECS[selectedIndex]
		local lerpAlpha = if reduced then 1 else (1 - math.exp(-10 * math.min(dt, 0.05)))
		curRibbonY += (targetSpec.posY - curRibbonY) * lerpAlpha
		curRibbonColor = curRibbonColor:Lerp(targetSpec.accent, lerpAlpha)

		-- 1. Update top-left layered curved sweeps
		local sweepBreath = if reduced then 0 else math.sin(animTime * 1.1) * 0.01
		for idx, band in sweepBands do
			local thick = math.max(6, vh * band.thickRatio)
			local shift = Vector2.new(0, sweepBreath * idx)
			local p0 = (band.p0 + shift) * Vector2.new(vw, vh)
			local p1 = (band.p1 + shift) * Vector2.new(vw, vh)
			local p2 = (band.p2 + shift) * Vector2.new(vw, vh)
			local prev = p0
			for i = 1, SWEEP_SEGS do
				local pt = evalQuadBezier(p0, p1, p2, i / SWEEP_SEGS)
				positionRibbonSegment(band.segs[i], prev, pt, thick)
				prev = pt
			end
		end

		-- 2. Update dynamic undulating selection ribbon bending smoothly into selected item
		local ribThick = math.clamp(vh * 0.118, 46, 98)
		local leftBaseY = 0.42 + (curRibbonY - 0.50) * 0.18
		local prevPt: Vector2? = nil
		for i = 0, RIBBON_SEGS do
			local u = i / RIBBON_SEGS
			local xNorm = -0.04 + u * 1.08
			local bend = smoothStep(0.22, 0.60, xNorm)
			local wave = if reduced then 0 else math.sin(u * 5.2 - animTime * 2.1) * 0.015
			local yNorm = leftBaseY + (curRibbonY - leftBaseY) * bend + wave
			local pt = Vector2.new(xNorm * vw, yNorm * vh)

			if prevPt then
				local segIdx = i
				positionRibbonSegment(ribbonShadowSegs[segIdx], prevPt + Vector2.new(0, 6), pt + Vector2.new(0, 6), ribThick)
				local mainSeg = ribbonMainSegs[segIdx]
				mainSeg.BackgroundColor3 = curRibbonColor
				positionRibbonSegment(mainSeg, prevPt, pt, ribThick)
				positionRibbonSegment(ribbonTrimSegs[segIdx], prevPt - Vector2.new(0, ribThick * 0.48), pt - Vector2.new(0, ribThick * 0.48), 2.5)
			end
			prevPt = pt
		end

		-- 3. Animate curved arc menu items & ribbon subtitle tag
		local baseScale = math.clamp(math.min(vw / 1280, vh / 720), 0.66, 1.18)
		for idx, row in menuRows do
			local isSel = (idx == selectedIndex)
			local targetScale = baseScale * (if isSel then 1.16 else 0.96)
			local targetShiftX = if isSel then 14 * baseScale else 0
			row.curScale += (targetScale - row.curScale) * lerpAlpha
			row.curShiftX += (targetShiftX - row.curShiftX) * lerpAlpha
			row.scaleObj.Scale = row.curScale
			row.btn.Position = UDim2.new(row.spec.posX, math.floor(row.curShiftX + 0.5), row.spec.posY, 0)
			row.mainLbl.TextColor3 = if isSel then Color3.new(1, 1, 1) else Color3.fromRGB(224, 224, 232)
			row.mainLbl.TextTransparency = if isSel then 0 else 0.14
			row.stroke.Color = if isSel then Color3.fromRGB(10, 12, 20) else Color3.fromRGB(6, 8, 16)
		end

		local selRow = menuRows[selectedIndex]
		local subOffsetX = math.floor((92 + #selRow.spec.label * 15) * baseScale)
		subtitleTag.Position = UDim2.new(selRow.spec.posX, subOffsetX, curRibbonY, 0)
		subtitleTag.Rotation = selRow.spec.rotDeg * 0.35

		-- 4. Animate R6 Head (neck-pivoted) & subtle upper-body turn to look directly at active menu item / cursor
		local breathY = if reduced then 0 else math.sin(animTime * 1.5) * 0.04
		local goalX = targetSpec.posX
		local goalY = targetSpec.posY
		if openDrawer == "None" and not settingsOpen and UserInputService.MouseEnabled then
			local mPos = UserInputService:GetMouseLocation()
			if mPos.X > 0 and mPos.Y > 0 and mPos.X < vw and mPos.Y < vh then
				local mx = mPos.X / vw
				local my = mPos.Y / vh
				-- Blend softly toward live cursor while staying anchored to the hovered/selected menu label
				goalX = goalX * 0.78 + mx * 0.22
				goalY = goalY * 0.72 + my * 0.28
			end
		end

		local targetHeadRot = computeHeadLookCFrame(goalX, goalY)
		local headAlpha = if reduced then 1 else (1 - math.exp(-12 * math.min(dt, 0.05)))
		curHeadRotCF = curHeadRotCF:Lerp(targetHeadRot, headAlpha)

		local targetBodyYaw = math.rad(math.clamp((goalX - HEAD_SCREEN_ANCHOR.X) * 26, -10, 14))
		curBodyYaw += (targetBodyYaw - curBodyYaw) * headAlpha
		local bodyCF = CFrame.new(0, breathY, 0) * CFrame.Angles(0, curBodyYaw, 0)

		for _, entry in activeRig.bodyEntries do
			entry.part.CFrame = bodyCF * entry.offset
		end
		local neckWorldCF = bodyCF * CFrame.new(NECK_PIVOT) * curHeadRotCF
		for _, entry in activeRig.headEntries do
			entry.part.CFrame = neckWorldCF * entry.offset
		end

		local camPos = Vector3.new(0.22, 0.58 + breathY * 0.35, -8.3)
		vpCam.CFrame = CFrame.lookAt(camPos, Vector3.new(0, 0.48 + (curRibbonY - 0.5) * 0.08, 0))
	end

	local function stopMenuAnim()
		if animConn then
			animConn:Disconnect()
			animConn = nil
		end
	end

	local function startMenuAnim()
		if animConn then
			return
		end
		updateResponsiveInsets()
		renderMenuFrame(0)
		animConn = RunService.RenderStepped:Connect(renderMenuFrame)
	end

	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateResponsiveInsets)
	local cam0 = workspace.CurrentCamera
	if cam0 then
		cam0:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveInsets)
	end

	-- Keyboard & Gamepad navigation while Main Menu is active (plus Esc close for Settings in-game)
	UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Escape and settingsOverlay.Visible then
			setSettingsOpen(false)
			return
		end
		if not titleGui.Enabled then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			if openDrawer ~= "None" then
				openSubDrawer("None")
			end
			return
		end
		if UserInputService:GetFocusedTextBox() ~= nil or settingsOverlay.Visible or openDrawer ~= "None" then
			return
		end
		if input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up or input.KeyCode == Enum.KeyCode.DPadUp then
			selectMenuIndex(selectedIndex - 1)
		elseif input.KeyCode == Enum.KeyCode.S or input.KeyCode == Enum.KeyCode.Down or input.KeyCode == Enum.KeyCode.DPadDown then
			selectMenuIndex(selectedIndex + 1)
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			activateMenuId(MENU_SPECS[selectedIndex].id)
		end
	end)

	-- ================================================================ 6. Server ProfileSync Lifecycle
	profileSync.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
		if typeof(payload) ~= "table" then
			return
		end
		local data = payload :: { [string]: any }
		if kind == "SaveMenu" then
			menuReceived = true
			if typeof(data.slots) == "table" then
				slotMetaMap = data.slots :: { [string]: SlotMeta }
			end
			if typeof(data.defaultSlot) == "string" then
				selectedSlotId = data.defaultSlot
			end
			if data.localFallback == true then
				studioNote.Text = "Studio local session (enable API Services for cloud save)"
			else
				studioNote.Text = "Cloud DataStore active — autosaves every 45s & on leave"
			end
			menuRows[1].mainLbl.Text = MENU_SPECS[1].label
			menuRows[1].shadowLbl.Text = MENU_SPECS[1].label
			refreshSelectionUI()
			refreshSilhouette(LocalPlayer.Character)
			titleGui.Enabled = true
			startMenuAnim()
		elseif kind == "SlotReady" then
			menuReceived = true
			if typeof(data.settings) == "table" then
				for k, v in data.settings :: { [string]: any } do
					if k == "musicMuted" and typeof(v) == "boolean" then
						musicAudioUi.applyMuted(v, false)
					elseif k == "ambienceMuted" and typeof(v) == "boolean" then
						ambienceAudioUi.applyMuted(v, false)
					elseif k == "sfxMuted" and typeof(v) == "boolean" then
						sfxAudioUi.applyMuted(v, false)
					elseif k == "uiMuted" and typeof(v) == "boolean" then
						uiAudioUi.applyMuted(v, false)
					elseif typeof(v) == "boolean" then
						currentSettings[k] = v
					elseif k == "hudScale" and typeof(v) == "number" then
						applyHudScale(v, false)
					elseif k == "musicVolume" and typeof(v) == "number" then
						musicAudioUi.applyVolume(v, false)
					elseif k == "ambienceVolume" and typeof(v) == "number" then
						ambienceAudioUi.applyVolume(v, false)
					elseif k == "sfxVolume" and typeof(v) == "number" then
						sfxAudioUi.applyVolume(v, false)
					elseif k == "uiVolume" and typeof(v) == "number" then
						uiAudioUi.applyVolume(v, false)
					end
				end
				refreshToggleButtons()
			end
			openSubDrawer("None")
			setSettingsOpen(false)
			topBar.Visible = false
			stopMenuAnim()

			if GuiService.ReducedMotionEnabled or currentSettings.reducedMotion == true then
				titleGui.Enabled = false
			else
				menuStage.Visible = false
				silhouetteVP.Visible = false
				sweepLayer.Visible = false
				ribbonLayer.Visible = false
				gridLayer.Visible = false
				local tw = TweenService:Create(backdrop, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					BackgroundTransparency = 1,
				})
				tw:Play()
				tw.Completed:Once(function()
					titleGui.Enabled = false
					backdrop.BackgroundTransparency = 0
					menuStage.Visible = true
					silhouetteVP.Visible = true
					sweepLayer.Visible = true
					ribbonLayer.Visible = true
					gridLayer.Visible = true
				end)
			end

			if showToast then
				showToast("Loaded Save File " .. tostring(data.slotId or "1") .. "!", Color3.fromRGB(168, 246, 178))
			end
		elseif kind == "Snapshot" then
			if typeof(data.settings) == "table" then
				for k, v in data.settings :: { [string]: any } do
					if k == "musicMuted" and typeof(v) == "boolean" then
						musicAudioUi.applyMuted(v, false)
					elseif k == "ambienceMuted" and typeof(v) == "boolean" then
						ambienceAudioUi.applyMuted(v, false)
					elseif k == "sfxMuted" and typeof(v) == "boolean" then
						sfxAudioUi.applyMuted(v, false)
					elseif k == "uiMuted" and typeof(v) == "boolean" then
						uiAudioUi.applyMuted(v, false)
					elseif typeof(v) == "boolean" then
						currentSettings[k] = v
					elseif k == "hudScale" and typeof(v) == "number" then
						applyHudScale(v, false)
					elseif k == "musicVolume" and typeof(v) == "number" then
						musicAudioUi.applyVolume(v, false)
					elseif k == "ambienceVolume" and typeof(v) == "number" then
						ambienceAudioUi.applyVolume(v, false)
					elseif k == "sfxVolume" and typeof(v) == "number" then
						sfxAudioUi.applyVolume(v, false)
					elseif k == "uiVolume" and typeof(v) == "number" then
						uiAudioUi.applyVolume(v, false)
					end
				end
				refreshToggleButtons()
			end
		elseif kind == "SavedNotice" then
			if showToast then
				showToast("Progress Saved!", Color3.fromRGB(154, 232, 255))
			end
		end
	end)

	startMenuAnim()
	saveSlotAction:FireServer("RequestMenu")
	task.delay(0.75, function()
		if not menuReceived and LocalPlayer:GetAttribute("ActiveSaveSlot") == nil then
			saveSlotAction:FireServer("RequestMenu")
		end
	end)
end

-- ================================================================ Load-Time Self-Check
assert(#MENU_SPECS == 5, "Expected 5 main menu arc items")
assert(smoothStep(0, 1, 0) == 0 and smoothStep(0, 1, 1) == 1 and smoothStep(0, 1, 0.5) == 0.5, "smoothStep invariant failed")
assert((evalQuadBezier(Vector2.zero, Vector2.new(0.5, 1), Vector2.new(1, 0), 0.5) - Vector2.new(0.5, 0.5)).Magnitude < 1e-6, "Bezier invariant failed")
do
	local upRight = computeHeadLookCFrame(MENU_SPECS[1].posX, MENU_SPECS[1].posY).LookVector
	local downRight = computeHeadLookCFrame(MENU_SPECS[5].posX, MENU_SPECS[5].posY).LookVector
	assert(upRight.X < -0.2 and upRight.Y > 0.15, "Head look-up-right invariant failed for PLAY")
	assert(downRight.X < -0.2 and downRight.Y < -0.15, "Head look-down-right invariant failed for LORE")
end

return TitleSaveController
