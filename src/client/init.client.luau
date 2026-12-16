--!strict
-- Pilgrammed-inspired R6 Movement Client Controller:
-- Explicit State Machine (Ground | Air | RollDash | Dive | WallClimb | Mantle | Locked),
-- Control-key Toggle Sprint (moves ONLY on manual input),
-- Q only (keeps LeftShift free for Shift Lock):
--   Ground: 360-deg Roll (W/S/neutral) or Directional Side Dash Left (A) / Right (D)
--   Airborne/Swimming: Continuous Dive (keeps full horizontal velocity & dive pose until touching ground!)
-- Double Jump (Space in mid-air), Smooth Constraint Wall Climb + Bezier Ledge Mantle + Wall Jump,
-- R6 KeyframePlayer animations, and compact auto-hiding 2-icon Pilgrammed Cooldown HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))
local KeyframePlayer = require(Shared:WaitForChild("KeyframePlayer"))
local R6Clips = require(Shared:WaitForChild("R6Clips"))
local PilgrammedAdminController = require(script:WaitForChild("PilgrammedAdminController"))
local PilgrammedBagController = require(script:WaitForChild("PilgrammedBagController"))
local PilgrammedBookController = require(script:WaitForChild("PilgrammedBookController"))
local PilgrammedCooldownHud = require(script:WaitForChild("PilgrammedCooldownHud"))
local PilgrammedCustomizerController = require(script:WaitForChild("PilgrammedCustomizerController"))
local PilgrammedInkTheme = require(script:WaitForChild("PilgrammedInkTheme"))
local PilgrammedMenusController = require(script:WaitForChild("PilgrammedMenusController"))
local PilgrammedRightHud = require(script:WaitForChild("PilgrammedRightHud"))
local PilgrammedStatusHud = require(script:WaitForChild("PilgrammedStatusHud"))
local PilgrammedVFX = require(script:WaitForChild("PilgrammedVFX"))
local QuestHudController = require(script:WaitForChild("QuestHudController"))
local TitleSaveController = require(script:WaitForChild("TitleSaveController"))
local WorldAmbientVFX = require(script:WaitForChild("WorldAmbientVFX"))
local WorldTravelController = require(script:WaitForChild("WorldTravelController"))
local ZoneAudioController = require(script:WaitForChild("ZoneAudioController"))
local SfxController = require(script:WaitForChild("SfxController"))
local CombatClient = require(script:WaitForChild("CombatClient"))
local EnemyClient = require(script:WaitForChild("EnemyClient"))
local BanditKingBossClient = require(script:WaitForChild("BanditKingBossClient"))

local LocalPlayer = Players.LocalPlayer
local movementEvent = Net.WaitForMovementEvent()
R6Clips.PreloadAll()
PilgrammedInkTheme.Warmup()
PilgrammedStatusHud.Start()
TitleSaveController.Start(PilgrammedStatusHud.ShowToast)
PilgrammedRightHud.Start(TitleSaveController.ToggleSettings, PilgrammedStatusHud.ShowToast)
PilgrammedBookController.Start(function()
	PilgrammedRightHud.CloseModals()
	PilgrammedBagController.CloseAll()
end)
PilgrammedBagController.Start(PilgrammedStatusHud.ShowToast, function()
	PilgrammedRightHud.CloseModals()
	PilgrammedBookController.Close()
end)
PilgrammedCustomizerController.Start(PilgrammedStatusHud.ShowToast, function()
	PilgrammedRightHud.CloseModals()
	PilgrammedBookController.Close()
	PilgrammedBagController.CloseAll()
	PilgrammedAdminController.Close()
end)
PilgrammedAdminController.Start(PilgrammedStatusHud.ShowToast, function()
	PilgrammedRightHud.CloseModals()
	PilgrammedBookController.Close()
	PilgrammedBagController.CloseAll()
end)
PilgrammedMenusController.Start(PilgrammedStatusHud.ShowToast)
ZoneAudioController.Start()
SfxController.Start()
WorldTravelController.Start(PilgrammedStatusHud.ShowToast)
WorldAmbientVFX.Start()
QuestHudController.Start()
CombatClient.Start()
EnemyClient.Start()
BanditKingBossClient.Start()
-- GroundSlamVFX temporarily disabled from base fall movement (reserved for future Weapon Technique)

local controlsModule: any = nil
task.spawn(function()
	local ps = LocalPlayer:WaitForChild("PlayerScripts", 5)
	local pm = if ps then ps:WaitForChild("PlayerModule", 3) else nil
	if pm then
		local ok, mod = pcall(require, pm)
		if ok and mod and mod.GetControls then
			controlsModule = mod:GetControls()
		end
	end
end)

-- ================================================================ State & Key Maps
type MoveState = "Ground" | "Air" | "RollDash" | "Dive" | "WallClimb" | "Mantle" | "Locked"

local moveState: MoveState = "Ground"
local sprintEnabled = false
local speedMults: { [string]: number } = {}

-- Jump / Double Jump / Coyote / Buffer
local airJumpsLeft = MovementConfig.MaxAirJumps
local lastGroundedAt = os.clock()
local lastJumpActionAt = -math.huge
local consumedGroundJump = false
local jumpBufferUntil = -math.huge

-- Roll / Side Dash / Continuous Dive
local dashCooldownUntil = -math.huge
local diveCooldownUntil = -math.huge
local moveEndsAt = -math.huge
local moveStartedAt = -math.huge
local moveDir = Vector3.new(0, 0, -1)
local activeMoverCleanup: (() -> ())? = nil
local activeDashLV: LinearVelocity? = nil
local activeDiveLV: LinearVelocity? = nil

local function isUiInputBlocked(): boolean
	return LocalPlayer:GetAttribute("ActiveSaveSlot") == nil
		or LocalPlayer:GetAttribute("MenuModalOpen") == true
end

-- Smooth Wall Climb (LinearVelocity + AlignOrientation)
local wallClimbRemaining = MovementConfig.WallClimbMaxDuration
local wallChainsUsed = 0
local wallRegrabCooldownUntil = -math.huge
local currentWallNormal = Vector3.new(0, 0, 1)
local smoothClimbVelY = 0
local smoothStrafeSpeed = 0
local wallAtt: Attachment? = nil
local wallLV: LinearVelocity? = nil
local wallAO: AlignOrientation? = nil

-- Smooth Bezier Ledge Mantle
local mantleStart = Vector3.zero
local mantleMid = Vector3.zero
local mantleLanding = Vector3.zero
local mantleLook = Vector3.new(0, 0, -1)
local mantleElapsed = 0

-- Camera FOV pop envelope
local jumpFovPopUntil = -math.huge

local sprintKeySet: { [Enum.KeyCode]: boolean } = {}
for _, k in MovementConfig.SprintToggleKeys do
	sprintKeySet[k] = true
end
local dashKeySet: { [Enum.KeyCode]: boolean } = {}
for _, k in MovementConfig.DashKeys do
	dashKeySet[k] = true
end

-- ================================================================ Character Lookup Helpers
local function getCharParts(): (Model?, Humanoid?, BasePart?)
	local char = LocalPlayer.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrpInst = char:FindFirstChild("HumanoidRootPart")
	local root = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
	return char, hum, root
end

-- ================================================================ Input Helpers
local function getRawInputAxes(): (number, number)
	if controlsModule then
		local mv: Vector3 = controlsModule:GetMoveVector()
		if mv.Magnitude >= 0.05 then
			return math.clamp(mv.X, -1, 1), math.clamp(-mv.Z, -1, 1)
		end
	end
	local right = 0
	local fwd = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		fwd += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		fwd -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		right += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		right -= 1
	end
	return right, fwd
end

local function hasManualMoveInput(): boolean
	local rx, fz = getRawInputAxes()
	return (rx * rx + fz * fz) >= 0.01
end

local function getCameraFlatVectors(): (Vector3, Vector3)
	local cam = workspace.CurrentCamera
	if not cam then
		return Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)
	end
	local look = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
	local flatFwd = if look.Magnitude > 1e-4 then look.Unit else Vector3.new(0, 0, -1)
	local flatRight = Vector3.new(-flatFwd.Z, 0, flatFwd.X)
	return flatFwd, flatRight
end

local function getDesiredWorldDir(root: BasePart): Vector3
	local rx, fz = getRawInputAxes()
	local flatFwd, flatRight = getCameraFlatVectors()
	if rx * rx + fz * fz >= 0.01 then
		local dir = flatFwd * fz + flatRight * rx
		if dir.Magnitude > 1e-4 then
			return dir.Unit
		end
	end
	local rootLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	return if rootLook.Magnitude > 1e-4 then rootLook.Unit else flatFwd
end

-- ================================================================ Math & Raycast Probes
local function quadBezier(a: Vector3, b: Vector3, c: Vector3, t: number): Vector3
	local u = 1 - t
	return a * (u * u) + b * (2 * u * t) + c * (t * t)
end

local function isSolidFloor(character: Model, root: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local half = root.Size * 0.5
	local offsets = {
		Vector3.zero,
		Vector3.new(half.X * 0.85, 0, 0),
		Vector3.new(-half.X * 0.85, 0, 0),
		Vector3.new(0, 0, half.Z * 0.85),
		Vector3.new(0, 0, -half.Z * 0.85),
	}
	local reach = half.Y + 2.0 + 0.35
	for _, o in offsets do
		local origin = root.CFrame:PointToWorldSpace(o)
		local hit = workspace:Raycast(origin, Vector3.new(0, -reach, 0), params)
		if hit and hit.Instance and hit.Instance.CanCollide and hit.Normal.Y >= MovementConfig.FloorMinNormalY then
			return true
		end
	end
	return false
end

local function probeWall(character: Model, origin: Vector3, dir: Vector3, distance: number): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(origin, dir * distance, params)
	if not (hit and hit.Instance and hit.Instance.CanCollide) then
		return nil
	end
	if hit.Instance:GetAttribute("NoParkour") == true then
		return nil
	end
	if math.abs(hit.Normal.Y) >= MovementConfig.WallMaxNormalY then
		return nil
	end
	return hit
end

local function checkMantleClearance(character: Model, ledgePoint: Vector3): boolean
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character }
	local boxCenter = CFrame.new(ledgePoint + Vector3.new(0, 2.8, 0))
	local blocking = workspace:GetPartBoundsInBox(boxCenter, Vector3.new(1.6, 4.4, 1.0), overlap)
	for _, part in blocking do
		if part.CanCollide then
			return false
		end
	end
	return true
end

-- ================================================================ Centralized WalkSpeed Recompute
local function applySpeed(humanoid: Humanoid)
	local char = humanoid.Parent
	local charModel = if char and char:IsA("Model") then char else nil
	PlayerSpeed.Apply(LocalPlayer, charModel, humanoid, {
		sprinting = sprintEnabled,
		blocking = CombatClient.IsLocalBlocking(),
		swinging = CombatClient.IsLocalSwinging(os.clock()),
	})
end

LocalPlayer:GetAttributeChangedSignal("BonusWalkSpeed"):Connect(function()
	local _, hum = getCharParts()
	if hum and hum.Health > 0 then
		applySpeed(hum)
	end
end)

local function setSpeedMult(key: string, value: number?)
	speedMults[key] = value
	local _, hum = getCharParts()
	if hum and hum.Health > 0 then
		applySpeed(hum)
	end
end

-- ================================================================ Pilgrammed Compact Auto-Hide 2-Icon HUD
local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
local cooldownHud = PilgrammedCooldownHud.Create(
	playerGui,
	MovementConfig.HudIcons.Roll,
	MovementConfig.HudIcons.Dive
)

-- ================================================================ R6 Animation Manager (Local + Remote)
type LocoState = "None" | "Idle" | "Walk" | "Run" | "Jump" | "Fall"

type AnimTracks = {
	Idle: any,
	Walk: any,
	Run: any,
	Jump: any,
	Fall: any,
	Roll: any,
	DashLeft: any,
	DashRight: any,
	Dive: any,
	DoubleJump: any,
	WallClimb: any,
	SitPlantEnter: any,
	SitPlantLoop: any,
}

type AnimEntry = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	tracks: AnimTracks,
	locoState: LocoState,
	airSince: number?,
	climbPlaying: boolean,
	divePlaying: boolean,
	sitIdlePlaying: boolean,
	sitIdleToken: number,
	sitGripWeld: JointInstance?,
	sitGripOrigC0: CFrame?,
	lastHealth: number,
	climbRate: number,
	lastSeq: number,
	conns: { RBXScriptConnection },
}

local trackedAnims: { [Model]: AnimEntry } = {}
local lastLocalActivityAt = os.clock()
local localSitDirty = false

local function loadClipTrack(
	character: Model,
	animator: Animator?,
	clipName: R6Clips.ClipName,
	priority: Enum.AnimationPriority,
	looped: boolean
): any
	local animId = (MovementConfig.AnimationIds :: any)[clipName] :: string?
	if animId and animId ~= "" and animator then
		local anim = Instance.new("Animation")
		anim.AnimationId = animId
		local tr = animator:LoadAnimation(anim)
		tr.Priority = priority
		tr.Looped = looped
		return tr
	end
	return KeyframePlayer.Load(character, R6Clips.Get(clipName))
end

local function playLocalOneShot(clipName: "Roll" | "DashLeft" | "DashRight" | "DoubleJump", speed: number?, fadeIn: number?)
	local char = LocalPlayer.Character
	local entry = if char then trackedAnims[char] else nil
	if not entry then
		return
	end
	local tr = (entry.tracks :: any)[clipName]
	if tr then
		tr:Play(fadeIn or 0.08, 1, speed or 1)
	end
end

local function getLocoTrack(tracks: AnimTracks, state: LocoState): any?
	if state == "Idle" then
		return tracks.Idle
	elseif state == "Walk" then
		return tracks.Walk
	elseif state == "Run" then
		return tracks.Run
	elseif state == "Jump" then
		return tracks.Jump
	elseif state == "Fall" then
		return tracks.Fall
	end
	return nil
end

local function setLocoState(entry: AnimEntry, nextState: LocoState, fade: number?, speed: number?)
	local cur = entry.locoState
	if cur == nextState then
		if speed then
			local tr = getLocoTrack(entry.tracks, cur)
			if tr and tr.IsPlaying then
				tr:AdjustSpeed(speed)
			end
		end
		return
	end
	local f = fade or 0.12
	local oldTrack = getLocoTrack(entry.tracks, cur)
	if oldTrack and oldTrack.IsPlaying then
		oldTrack:Stop(f)
	end
	entry.locoState = nextState
	local newTrack = getLocoTrack(entry.tracks, nextState)
	if newTrack then
		newTrack:Play(f, 1, speed or 1)
	end
end

local function restoreSitGrip(entry: AnimEntry)
	if entry.sitGripWeld and entry.sitGripWeld.Parent and entry.sitGripOrigC0 then
		entry.sitGripWeld.C0 = entry.sitGripOrigC0
	end
	entry.sitGripWeld = nil
	entry.sitGripOrigC0 = nil
end

local function spawnPlantDustPuff(root: BasePart)
	local origin = (root.CFrame * CFrame.new(0.85, -2.92, -1.25)).Position
	local TweenService = game:GetService("TweenService")
	for i = 1, 5 do
		local ang = (i / 5) * math.pi * 2 + 0.3
		local dir = Vector3.new(math.cos(ang), 0.35, math.sin(ang))
		local p = Instance.new("Part")
		p.Name = "WeaponPlantDust"
		p.Shape = Enum.PartType.Ball
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromRGB(196, 188, 174)
		p.Transparency = 0.25
		p.Size = Vector3.new(0.45, 0.30, 0.45)
		p.CFrame = CFrame.new(origin + dir * 0.25)
		p.Parent = workspace
		local tw = TweenService:Create(
			p,
			TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(1.15, 0.45, 1.15),
				CFrame = CFrame.new(origin + dir * 1.15),
				Transparency = 1,
			}
		)
		tw.Completed:Connect(function()
			p:Destroy()
		end)
		tw:Play()
	end
end

local function stopSitPlant(entry: AnimEntry, isLocal: boolean, fade: number?)
	if not entry.sitIdlePlaying then
		return
	end
	entry.sitIdlePlaying = false
	entry.sitIdleToken += 1
	restoreSitGrip(entry)
	local f = fade or 0.18
	if entry.tracks.SitPlantEnter.IsPlaying then
		entry.tracks.SitPlantEnter:Stop(f)
	end
	if entry.tracks.SitPlantLoop.IsPlaying then
		entry.tracks.SitPlantLoop:Stop(f)
	end
	if isLocal then
		localSitDirty = false
		if entry.character.Parent then
			entry.character:SetAttribute(MovementConfig.AttrLongIdleSitting, false)
		end
		movementEvent:FireServer("LongIdle", false)
	end
end

local function startSitPlant(entry: AnimEntry, isLocal: boolean)
	if entry.sitIdlePlaying then
		return
	end
	entry.sitIdlePlaying = true
	entry.sitIdleToken += 1
	local myToken = entry.sitIdleToken

	if isLocal then
		localSitDirty = true
		entry.character:SetAttribute(MovementConfig.AttrLongIdleSitting, true)
		movementEvent:FireServer("LongIdle", true)
	end

	setLocoState(entry, "None", 0.20)
	KeyframePlayer.MarkDirty(entry.character)
	entry.tracks.SitPlantLoop:Stop(0)
	entry.tracks.SitPlantEnter:Play(0.22, 1, 1.0)

	-- Frame 34 (~0.56s): blade drives into the ground -> dust puff + tilt RightGrip tools (Magic Branch)
	task.delay(0.56, function()
		if entry.sitIdleToken ~= myToken or not entry.sitIdlePlaying or not entry.character.Parent then
			return
		end
		local equipped = (entry.character:GetAttribute(CombatConfig.AttrEquippedWeapon) :: string?) or ""
		if equipped ~= "" then
			spawnPlantDustPuff(entry.root)
			-- Non-Motor6D tools (e.g., Magic Branch using RightGrip Weld): gently angle tip into ground
			local rightArm = entry.character:FindFirstChild("Right Arm")
			if rightArm and not rightArm:FindFirstChild("Handle") then
				local rg = rightArm:FindFirstChild("RightGrip")
				if rg and rg:IsA("JointInstance") then
					entry.sitGripWeld = rg
					entry.sitGripOrigC0 = rg.C0
					rg.C0 = rg.C0 * CFrame.Angles(math.rad(-54), 0, 0)
				end
			end
		end
	end)

	-- Frame 90 (~1.48s): blend seamlessly from enter clip into breathing seated loop
	task.delay(1.48, function()
		if entry.sitIdleToken ~= myToken or not entry.sitIdlePlaying or not entry.character.Parent then
			return
		end
		entry.tracks.SitPlantLoop:Play(0.14, 1, 1.0)
	end)
end

local function markLocalActivity()
	lastLocalActivityAt = os.clock()
	if localSitDirty then
		local char = LocalPlayer.Character
		local entry = if char then trackedAnims[char] else nil
		if entry then
			stopSitPlant(entry, true, 0.16)
		else
			localSitDirty = false
		end
	end
end

local function cleanupAnimEntry(character: Model)
	PilgrammedVFX.StopDive(character, false)
	local entry = trackedAnims[character]
	if not entry then
		return
	end
	entry.sitIdleToken += 1
	entry.sitIdlePlaying = false
	restoreSitGrip(entry)
	entry.tracks.Idle:Stop(0)
	entry.tracks.Walk:Stop(0)
	entry.tracks.Run:Stop(0)
	entry.tracks.Jump:Stop(0)
	entry.tracks.Fall:Stop(0)
	entry.tracks.Roll:Stop(0)
	entry.tracks.DashLeft:Stop(0)
	entry.tracks.DashRight:Stop(0)
	entry.tracks.Dive:Stop(0)
	entry.tracks.DoubleJump:Stop(0)
	entry.tracks.WallClimb:Stop(0)
	entry.tracks.SitPlantEnter:Stop(0)
	entry.tracks.SitPlantLoop:Stop(0)
	for _, c in entry.conns do
		c:Disconnect()
	end
	trackedAnims[character] = nil
end

-- Forward declarations
local stopActiveRollOrDive: (boolean?, boolean?) -> ()
local destroyWallConstraints: () -> ()
local exitWallClimb: (boolean) -> ()
local exitMantle: () -> ()
local setSprint: (boolean) -> ()

local function setupCharacterAnims(player: Player, character: Model)
	cleanupAnimEntry(character)

	local hum = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not (hum and hum:IsA("Humanoid") and root and root:IsA("BasePart")) then
		return
	end
	if hum.RigType ~= Enum.HumanoidRigType.R6 then
		return
	end

	local animator = hum:FindFirstChildOfClass("Animator")
	if player == LocalPlayer then
		KeyframePlayer.SetImportant(character, true)
	end

	-- Mute default Roblox RbxCharacterSounds "Jumping" sound so normal jumps stay silent (only Double Jump plays SFX!)
	local function muteDefaultJumpSound(inst: Instance)
		if inst:IsA("Sound") and inst.Name == "Jumping" then
			inst.Volume = 0
		end
	end
	for _, ch in root:GetChildren() do
		muteDefaultJumpSound(ch)
	end

	local tracks: AnimTracks = {
		Idle = loadClipTrack(character, animator, "Idle", Enum.AnimationPriority.Core, true),
		Walk = loadClipTrack(character, animator, "Walk", Enum.AnimationPriority.Movement, true),
		Run = loadClipTrack(character, animator, "Run", Enum.AnimationPriority.Movement, true),
		Jump = loadClipTrack(character, animator, "Jump", Enum.AnimationPriority.Movement, false),
		Fall = loadClipTrack(character, animator, "Fall", Enum.AnimationPriority.Movement, true),
		Roll = loadClipTrack(character, animator, "Roll", Enum.AnimationPriority.Action3, false),
		DashLeft = loadClipTrack(character, animator, "DashLeft", Enum.AnimationPriority.Action3, false),
		DashRight = loadClipTrack(character, animator, "DashRight", Enum.AnimationPriority.Action3, false),
		Dive = loadClipTrack(character, animator, "Dive", Enum.AnimationPriority.Action3, true),
		DoubleJump = loadClipTrack(character, animator, "DoubleJump", Enum.AnimationPriority.Action3, false),
		WallClimb = loadClipTrack(character, animator, "WallClimb", Enum.AnimationPriority.Action, true),
		SitPlantEnter = loadClipTrack(character, animator, "SitPlantEnter", Enum.AnimationPriority.Action, false),
		SitPlantLoop = loadClipTrack(character, animator, "SitPlantLoop", Enum.AnimationPriority.Action, true),
	}

	local entry: AnimEntry = {
		player = player,
		character = character,
		humanoid = hum,
		root = root,
		tracks = tracks,
		locoState = "None",
		airSince = nil,
		climbPlaying = false,
		divePlaying = false,
		sitIdlePlaying = false,
		sitIdleToken = 0,
		sitGripWeld = nil,
		sitGripOrigC0 = nil,
		lastHealth = hum.Health,
		climbRate = 1,
		lastSeq = (character:GetAttribute(MovementConfig.AttrActionSeq) :: number?) or 0,
		conns = {},
	}
	setLocoState(entry, "Idle", 0.08, 1)

	table.insert(entry.conns, root.ChildAdded:Connect(muteDefaultJumpSound))

	if player == LocalPlayer then
		lastLocalActivityAt = os.clock()
		localSitDirty = false
		table.insert(entry.conns, character:GetAttributeChangedSignal(CombatConfig.AttrEquippedWeapon):Connect(function()
			markLocalActivity()
		end))
		table.insert(entry.conns, character:GetAttributeChangedSignal(CombatConfig.AttrCombatSeq):Connect(function()
			markLocalActivity()
		end))
		table.insert(entry.conns, hum.HealthChanged:Connect(function(newHp: number)
			if newHp < entry.lastHealth - 0.5 then
				markLocalActivity()
			end
			entry.lastHealth = newHp
		end))
	end

	table.insert(entry.conns, character:GetAttributeChangedSignal(MovementConfig.AttrActionSeq):Connect(function()
		local seq = (character:GetAttribute(MovementConfig.AttrActionSeq) :: number?) or 0
		if seq <= entry.lastSeq then
			return
		end
		entry.lastSeq = seq
		if player == LocalPlayer then
			return
		end
		local clipName = character:GetAttribute(MovementConfig.AttrActionClip)
		if clipName == "Roll" then
			entry.tracks.Roll:Play(0.05, 1, 1.0)
			PilgrammedVFX.PlayRollDash(character, root, root.AssemblyLinearVelocity, false)
			SfxController.Play("DashWhoosh", root.Position, { isLocal = false })
		elseif clipName == "DashLeft" then
			entry.tracks.DashLeft:Play(0.05, 1, 1.0)
			PilgrammedVFX.PlayRollDash(character, root, root.AssemblyLinearVelocity, false)
			SfxController.Play("DashWhoosh", root.Position, { isLocal = false })
		elseif clipName == "DashRight" then
			entry.tracks.DashRight:Play(0.05, 1, 1.0)
			PilgrammedVFX.PlayRollDash(character, root, root.AssemblyLinearVelocity, false)
			SfxController.Play("DashWhoosh", root.Position, { isLocal = false })
		elseif clipName == "DoubleJump" then
			entry.tracks.DoubleJump:Play(0.05, 1, 1.0)
			PilgrammedVFX.PlayDoubleJump(character, root, false)
			SfxController.Play("DoubleJump", root.Position, { isLocal = false })
		end
	end))

	table.insert(entry.conns, character.Destroying:Connect(function()
		if player == LocalPlayer then
			stopActiveRollOrDive(false)
			exitWallClimb(false)
			exitMantle()
		end
		cleanupAnimEntry(character)
	end))

	table.insert(entry.conns, hum.Died:Connect(function()
		if player == LocalPlayer then
			stopActiveRollOrDive(false)
			exitWallClimb(false)
			exitMantle()
			setSprint(false)
			moveState = "Locked"
		end
		setLocoState(entry, "None", 0.12)
		if entry.climbPlaying then
			entry.climbPlaying = false
			entry.tracks.WallClimb:Stop(0.1)
		end
		if entry.divePlaying then
			entry.divePlaying = false
			entry.tracks.Dive:Stop(0.1)
		end
		stopSitPlant(entry, player == LocalPlayer, 0.1)
	end))

	if player == LocalPlayer then
		stopActiveRollOrDive(false)
		exitWallClimb(false)
		exitMantle()
		moveState = "Ground"
		sprintEnabled = false
		airJumpsLeft = MovementConfig.MaxAirJumps
		wallClimbRemaining = MovementConfig.WallClimbMaxDuration
		wallChainsUsed = 0
		consumedGroundJump = false
		setSpeedMult("Sprint", nil)
		applySpeed(hum)
	end

	trackedAnims[character] = entry
end

-- ================================================================ Move Actions & Cleanup
stopActiveRollOrDive = function(notifyDiveEnd: boolean?, playLandVfx: boolean?)
	local wasDiving = (moveState == "Dive")
	local savedDiveDir = moveDir
	activeDashLV = nil
	activeDiveLV = nil
	if activeMoverCleanup then
		local fn = activeMoverCleanup
		activeMoverCleanup = nil
		fn()
	end
	local char, hum, root = getCharParts()
	if char then
		if char:GetAttribute("LocalRolling") == true then
			char:SetAttribute("LocalRolling", false)
		end
		if char:GetAttribute("LocalDiving") == true then
			char:SetAttribute("LocalDiving", false)
		end
	end
	if wasDiving and char then
		PilgrammedVFX.StopDive(char, playLandVfx == true, root, true)
		if playLandVfx == true and root then
			-- Carry gentle forward landing momentum into running so Dive touchdown feels fluid
			local carrySpeed = MovementConfig.DiveSpeed * 0.40
			root.AssemblyLinearVelocity = Vector3.new(
				savedDiveDir.X * carrySpeed,
				math.min(root.AssemblyLinearVelocity.Y, 0),
				savedDiveDir.Z * carrySpeed
			)
		end
	end
	if moveState == "RollDash" or moveState == "Dive" then
		if hum and hum.Health > 0 then
			hum.AutoRotate = true
		end
		moveState = if char and root and isSolidFloor(char, root) then "Ground" else "Air"
	end
	if wasDiving and notifyDiveEnd ~= false then
		movementEvent:FireServer("DiveEnd")
	end
end

destroyWallConstraints = function()
	if wallLV then
		if wallLV.Parent then
			wallLV:Destroy()
		end
		wallLV = nil
	end
	if wallAO then
		if wallAO.Parent then
			wallAO:Destroy()
		end
		wallAO = nil
	end
	if wallAtt then
		if wallAtt.Parent then
			wallAtt:Destroy()
		end
		wallAtt = nil
	end
end

exitWallClimb = function(notifyServer: boolean)
	destroyWallConstraints()
	if moveState ~= "WallClimb" then
		return
	end
	moveState = "Air"
	smoothClimbVelY = 0
	smoothStrafeSpeed = 0
	wallRegrabCooldownUntil = os.clock() + MovementConfig.WallClimbRegrabCooldown

	local _, hum = getCharParts()
	if hum and hum.Health > 0 then
		hum.PlatformStand = false
		hum.AutoRotate = true
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	if notifyServer then
		movementEvent:FireServer("WallClimbEnd")
	end
end

exitMantle = function()
	if moveState ~= "Mantle" then
		return
	end
	moveState = "Ground"
	local _, hum = getCharParts()
	if hum and hum.Health > 0 then
		hum.PlatformStand = false
		hum.AutoRotate = true
		hum:ChangeState(Enum.HumanoidStateType.Running)
	end
end

local function enterWallClimb(hum: Humanoid, root: BasePart, hitNormal: Vector3)
	destroyWallConstraints()
	currentWallNormal = Vector3.new(hitNormal.X, 0, hitNormal.Z).Unit
	moveState = "WallClimb"
	wallChainsUsed += 1

	smoothClimbVelY = math.clamp(root.AssemblyLinearVelocity.Y * 0.55, 0, MovementConfig.WallClimbSpeed)
	smoothStrafeSpeed = 0

	hum.AutoRotate = false
	hum.PlatformStand = true

	local att = Instance.new("Attachment")
	att.Name = "WallClimbAttachment"
	att.Parent = root

	local lv = Instance.new("LinearVelocity")
	lv.Name = "WallClimbVelocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = Vector3.new(0, smoothClimbVelY, 0)
	lv.ForceLimitsEnabled = true
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = root.AssemblyMass * 1200
	lv.Parent = root

	local ao = Instance.new("AlignOrientation")
	ao.Name = "WallClimbAlign"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = root.AssemblyMass * 8000
	ao.Responsiveness = MovementConfig.WallAlignResponsiveness
	ao.CFrame = CFrame.lookAt(Vector3.zero, -currentWallNormal)
	ao.Parent = root

	wallAtt = att
	wallLV = lv
	wallAO = ao

	movementEvent:FireServer("WallClimbStart")
end

local function beginMantle(root: BasePart, ledgePos: Vector3, intoWall: Vector3)
	destroyWallConstraints()
	moveState = "Mantle"
	smoothClimbVelY = 0
	smoothStrafeSpeed = 0
	wallRegrabCooldownUntil = os.clock() + MovementConfig.WallClimbRegrabCooldown

	mantleStart = root.Position
	mantleLanding = Vector3.new(ledgePos.X, ledgePos.Y + 3.0, ledgePos.Z) + intoWall * 0.65
	mantleMid = Vector3.new(
		mantleStart.X + intoWall.X * 0.2,
		math.max(mantleStart.Y, mantleLanding.Y) + 1.15,
		mantleStart.Z + intoWall.Z * 0.2
	)
	mantleLook = intoWall
	mantleElapsed = 0

	playLocalOneShot("DoubleJump", 1.05)
	movementEvent:FireServer("WallClimbEnd")
end

setSprint = function(enabled: boolean)
	if sprintEnabled == enabled then
		return
	end
	local _, hum = getCharParts()
	if enabled and (not hum or hum.Health <= 0 or moveState == "Locked") then
		return
	end

	sprintEnabled = enabled
	setSpeedMult("Sprint", if enabled then MovementConfig.SprintMultiplier else nil)
	movementEvent:FireServer("Sprint", enabled)
end

local function getEffectiveDashSpeed(): number
	local baseSpd = MovementConfig.DashSpeed
	if LocalPlayer:GetAttribute("SoulHeavyweightActive") == true then
		local equipped = LocalPlayer:GetAttribute("EquippedWeaponId")
		local armed = typeof(equipped) == "string" and equipped ~= ""
		local inCombat = LocalPlayer:GetAttribute("InCombat") == true
		if armed or inCombat then
			local mult = (LocalPlayer:GetAttribute("SoulHeavyRollMult") :: number?) or 0.78
			return baseSpd * math.clamp(mult, 0.55, 1.0)
		end
	end
	return baseSpd
end

local function performGroundRoll(hum: Humanoid, root: BasePart)
	local now = os.clock()
	local rx, fz = getRawInputAxes()
	local flatFwd, flatRight = getCameraFlatVectors()

	local clipName: "Roll" | "DashLeft" | "DashRight"
	local faceDir: Vector3

	-- Dominant A / D input -> directional Side Dash (facing forward so side tilt reads cleanly)
	if math.abs(rx) > 0.35 and math.abs(fz) < 0.55 then
		if rx < 0 then
			clipName = "DashLeft"
			moveDir = -flatRight
		else
			clipName = "DashRight"
			moveDir = flatRight
		end
		faceDir = flatFwd
	else
		clipName = "Roll"
		moveDir = getDesiredWorldDir(root)
		faceDir = moveDir
	end

	dashCooldownUntil = now + MovementConfig.DashCooldown
	moveStartedAt = now
	moveEndsAt = now + MovementConfig.DashDuration
	moveState = "RollDash"

	hum.AutoRotate = false
	root.CFrame = CFrame.lookAt(root.Position, root.Position + faceDir)

	local att = Instance.new("Attachment")
	att.Name = "DashAttachment"
	att.Parent = root

	local lv = Instance.new("LinearVelocity")
	lv.Name = "DashVelocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(moveDir.X, moveDir.Z) * getEffectiveDashSpeed()
	lv.ForceLimitsEnabled = true
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = root.AssemblyMass * 2000
	lv.Parent = root

	activeDashLV = lv
	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		if activeDashLV == lv then
			activeDashLV = nil
		end
		if lv.Parent then
			lv:Destroy()
		end
		if att.Parent then
			att:Destroy()
		end
	end
	activeMoverCleanup = cleanup

	local clipSpd = if clipName == "Roll" then 1.06 else 1.02
	playLocalOneShot(clipName, clipSpd, 0.04)
	local char = LocalPlayer.Character
	if char then
		char:SetAttribute("LocalRolling", true)
		PilgrammedVFX.PlayRollDash(char, root, moveDir, true)
	end
	SfxController.Play("DashWhoosh", nil, { isLocal = true })
	movementEvent:FireServer("RollDash", clipName)

	task.delay(MovementConfig.DashDuration, function()
		if activeMoverCleanup == cleanup then
			stopActiveRollOrDive(false)
		else
			cleanup()
		end
	end)
end

local function performAirDive(hum: Humanoid, root: BasePart)
	local now = os.clock()
	moveDir = getDesiredWorldDir(root)
	-- Pilgrammed: diving starts both Roll cooldown (1s) and longer Dive cooldown (3s)
	dashCooldownUntil = now + MovementConfig.DashCooldown
	diveCooldownUntil = now + MovementConfig.DiveCooldown
	moveStartedAt = now
	moveEndsAt = math.huge -- Continuous: Dive NEVER ends until touching solid ground (or water/wall/jump cancel)
	moveState = "Dive"

	hum.AutoRotate = false
	root.CFrame = CFrame.lookAt(root.Position, root.Position + moveDir)

	-- Initial forward-upward leaping arc; Y remains free for gravity while horizontal dive speed stays constant
	local curV = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(
		moveDir.X * MovementConfig.DiveSpeed,
		math.max(curV.Y, MovementConfig.DiveUpVelocity),
		moveDir.Z * MovementConfig.DiveSpeed
	)

	local att = Instance.new("Attachment")
	att.Name = "DiveAttachment"
	att.Parent = root

	local lv = Instance.new("LinearVelocity")
	lv.Name = "DiveVelocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(moveDir.X, moveDir.Z) * MovementConfig.DiveSpeed
	lv.ForceLimitsEnabled = true
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = root.AssemblyMass * 2200
	lv.Parent = root

	activeDiveLV = lv
	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		if activeDiveLV == lv then
			activeDiveLV = nil
		end
		if lv.Parent then
			lv:Destroy()
		end
		if att.Parent then
			att:Destroy()
		end
	end
	activeMoverCleanup = cleanup

	local char = LocalPlayer.Character
	if char then
		char:SetAttribute("LocalDiving", true)
		PilgrammedVFX.StartDive(char, root, moveDir, true)
	end
	SfxController.Play("DiveWhoosh", nil, { isLocal = true })
	movementEvent:FireServer("Dive")
end

local function tryRollOrDive(forceAirDive: boolean?)
	local now = os.clock()
	if moveState ~= "Ground" and moveState ~= "Air" then
		return
	end
	local char, hum, root = getCharParts()
	if not (char and hum and root) or hum.Health <= 0 then
		return
	end

	local isAirborneOrSwim = (moveState == "Air")
		or (hum:GetState() == Enum.HumanoidStateType.Swimming)
		or (root.AssemblyLinearVelocity.Y > 8)
		or ((now - lastJumpActionAt) <= 0.18)
		or (not isSolidFloor(char, root))

	if isAirborneOrSwim or forceAirDive then
		if now < diveCooldownUntil or now < dashCooldownUntil then
			return
		end
		performAirDive(hum, root)
	else
		if now < dashCooldownUntil then
			return
		end
		performGroundRoll(hum, root)
	end
end

local function performDoubleJump(hum: Humanoid, root: BasePart)
	local now = os.clock()
	airJumpsLeft = math.max(0, airJumpsLeft - 1)
	lastJumpActionAt = now
	jumpFovPopUntil = now + 0.16

	local curVel = root.AssemblyLinearVelocity
	local boostDir = if hasManualMoveInput() then getDesiredWorldDir(root) else Vector3.zero
	local horiz = Vector3.new(curVel.X, 0, curVel.Z)
	if boostDir.Magnitude > 0.1 then
		horiz = horiz:Lerp(boostDir * math.max(horiz.Magnitude, hum.WalkSpeed + MovementConfig.DoubleJumpForwardBoost), 0.6)
	end
	root.AssemblyLinearVelocity = Vector3.new(horiz.X, MovementConfig.DoubleJumpVelocityY, horiz.Z)

	playLocalOneShot("DoubleJump", 1.0)
	local char = LocalPlayer.Character
	if char then
		PilgrammedVFX.PlayDoubleJump(char, root, true)
	end
	SfxController.Play("DoubleJump", nil, { isLocal = true })
	movementEvent:FireServer("DoubleJump")
end

local function performWallJump(hum: Humanoid, root: BasePart)
	local now = os.clock()
	local normal = currentWallNormal
	exitWallClimb(false)
	lastJumpActionAt = now
	jumpFovPopUntil = now + 0.16

	local kick = normal * MovementConfig.WallJumpOutSpeed + Vector3.new(0, MovementConfig.WallJumpUpSpeed, 0)
	root.CFrame = CFrame.lookAt(root.Position + normal * 0.25, root.Position + normal * 2)
	root.AssemblyLinearVelocity = kick
	hum:ChangeState(Enum.HumanoidStateType.Jumping)

	playLocalOneShot("DoubleJump", 1.05)
	local char = LocalPlayer.Character
	if char then
		PilgrammedVFX.PlayDoubleJump(char, root, true)
	end
	movementEvent:FireServer("WallJump")
end

-- ================================================================ Input Bindings
cooldownHud:OnRollActivated(function()
	tryRollOrDive(false)
end)

cooldownHud:OnDiveActivated(function()
	tryRollOrDive(true)
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
	-- Reset 60s idle sit timer on gameplay inputs (allow camera orbit MouseButton2 / wheel without cancelling sit!)
	if
		input.UserInputType == Enum.UserInputType.Keyboard
		or input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Gamepad1
	then
		markLocalActivity()
	end
	if gameProcessedEvent or UserInputService:GetFocusedTextBox() or isUiInputBlocked() then
		return
	end
	if sprintKeySet[input.KeyCode] then
		setSprint(not sprintEnabled)
	elseif dashKeySet[input.KeyCode] then
		tryRollOrDive(false)
	end
end)

UserInputService.JumpRequest:Connect(function()
	markLocalActivity()
	local now = os.clock()
	if isUiInputBlocked() or moveState == "Locked" or moveState == "RollDash" or moveState == "Mantle" then
		return
	end
	local char, hum, root = getCharParts()
	if not (char and hum and root) or hum.Health <= 0 then
		return
	end

	-- Allow cancelling Dive into Double Jump in mid-air
	if moveState == "Dive" then
		if airJumpsLeft > 0 and (now - moveStartedAt) >= 0.14 then
			stopActiveRollOrDive(true)
			performDoubleJump(hum, root)
		end
		return
	end

	if moveState == "WallClimb" then
		performWallJump(hum, root)
		return
	end

	if moveState == "Ground" then
		consumedGroundJump = true
		lastJumpActionAt = now
		jumpFovPopUntil = now + 0.14
		return
	end

	if not consumedGroundJump and (now - lastGroundedAt) <= MovementConfig.CoyoteTime then
		consumedGroundJump = true
		lastJumpActionAt = now
		jumpFovPopUntil = now + 0.14
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, if hum.JumpPower > 0 then hum.JumpPower else 50, v.Z)
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		return
	end

	if airJumpsLeft > 0 and (now - lastJumpActionAt) >= 0.14 then
		performDoubleJump(hum, root)
		return
	end

	jumpBufferUntil = now + MovementConfig.JumpBufferTime
end)

-- ================================================================ RenderStep: Mover Agreement, Camera FOV & Auto-Hide HUD
RunService:BindToRenderStep("PilgrammedMoveController", Enum.RenderPriority.Input.Value + 1, function(dt: number)
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local char, hum, root = getCharParts()

	local locked = (LocalPlayer:GetAttribute(MovementConfig.AttrLocked) == true)
		or (char ~= nil and char:GetAttribute(MovementConfig.AttrLocked) == true)
		or (hum == nil or hum.Health <= 0)
	if locked then
		if moveState ~= "Locked" then
			stopActiveRollOrDive(true)
			exitWallClimb(true)
			exitMantle()
			moveState = "Locked"
		end
	elseif moveState == "Locked" then
		moveState = "Ground"
	end

	-- Camera FOV feedback
	if cam then
		local bonus = 0
		local isMovingHoriz = root ~= nil
			and Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude >= MovementConfig.MinRunAnimSpeed
		if moveState == "RollDash" or moveState == "Dive" then
			bonus += MovementConfig.FovDashBonus
		elseif sprintEnabled and isMovingHoriz and hum and hum.Health > 0 and moveState ~= "WallClimb" and moveState ~= "Mantle" then
			bonus += MovementConfig.FovSprintBonus
		end
		if now < jumpFovPopUntil then
			bonus += MovementConfig.FovJumpBonus
		end
		bonus = math.min(bonus, MovementConfig.FovMaxBonus)
		local targetFov = MovementConfig.FovNormal + bonus
		local alpha = 1 - math.exp(-MovementConfig.FovLerpRate * dt)
		cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * alpha
	end

	-- Update compact auto-hide Pilgrammed Cooldown HUD (Roll, Dive, Heavy R, Parry F)
	local rollLeft = math.max(0, dashCooldownUntil - now)
	local diveLeft = math.max(0, diveCooldownUntil - now)
	local rollRatio = 1 - math.clamp(rollLeft / MovementConfig.DashCooldown, 0, 1)
	local diveRatio = 1 - math.clamp(diveLeft / MovementConfig.DiveCooldown, 0, 1)
	local heavyRatio, parryRatio = CombatClient.GetCooldowns()
	cooldownHud:Update(rollRatio, diveRatio, heavyRatio, parryRatio)

	if not (char and hum and root) or moveState == "Locked" then
		return
	end

	-- Keep WalkSpeed continuously synchronized with active state (Sprint / Block / Swing Slowdown / Stun / Normal)
	applySpeed(hum)

	if moveState == "RollDash" or moveState == "Dive" then
		hum:Move(moveDir, false)
	end
end)

-- ================================================================ PreSimulation: Ground/Air, Continuous Dive, Smooth Wall Climb & Bezier Mantle
RunService.PreSimulation:Connect(function(dt: number)
	local now = os.clock()
	local char, hum, root = getCharParts()
	if not (char and hum and root) or moveState == "Locked" or hum.Health <= 0 then
		return
	end

	if moveState == "RollDash" then
		if now >= moveEndsAt then
			stopActiveRollOrDive(false)
		elseif activeDashLV then
			-- Smooth ease-out deceleration during final 35% of Roll/Side Dash (no clanky abrupt halt!)
			local prog = math.clamp((now - moveStartedAt) / math.max(0.05, MovementConfig.DashDuration), 0, 1)
			local speedFactor = 1
			if prog > 0.65 then
				local u = (prog - 0.65) / 0.35
				speedFactor = 1 - 0.62 * u * u
			end
			activeDashLV.PlaneVelocity = Vector2.new(moveDir.X, moveDir.Z) * (getEffectiveDashSpeed() * speedFactor)
		end
		return
	end

	if moveState == "Dive" then
		local elapsed = now - moveStartedAt
		-- Maintain full horizontal dive speed continuously while airborne
		if activeDiveLV then
			activeDiveLV.PlaneVelocity = Vector2.new(moveDir.X, moveDir.Z) * MovementConfig.DiveSpeed
		end

		-- End Dive ONLY when touching solid ground (after short takeoff grace) or entering water
		if elapsed >= MovementConfig.DiveMinAirTime then
			local touchedGround = isSolidFloor(char, root) and root.AssemblyLinearVelocity.Y <= 8
			local inWater = hum:GetState() == Enum.HumanoidStateType.Swimming
			if touchedGround or inWater then
				stopActiveRollOrDive(true, touchedGround)
				return
			end
		end

		-- Allow grabbing a climbable wall mid-dive if pressing W into it
		if now >= wallRegrabCooldownUntil and wallClimbRemaining > 0 and wallChainsUsed < MovementConfig.WallMaxChainsPerGround then
			local _, fz = getRawInputAxes()
			if fz > 0.25 then
				local hit = probeWall(char, root.Position + Vector3.new(0, 0.5, 0), moveDir, MovementConfig.WallProbeDistance)
				if hit and moveDir:Dot(-hit.Normal) > 0.35 then
					stopActiveRollOrDive(true)
					enterWallClimb(hum, root, hit.Normal)
				end
			end
		end
		return
	end

	if moveState == "Mantle" then
		mantleElapsed += dt
		local rawT = math.clamp(mantleElapsed / MovementConfig.MantleDuration, 0, 1)
		local easedT = 1 - (1 - rawT) * (1 - rawT)
		local p = quadBezier(mantleStart, mantleMid, mantleLanding, easedT)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = CFrame.lookAt(p, p + mantleLook)
		if rawT >= 1 then
			local exitDir = mantleLook
			exitMantle()
			root.AssemblyLinearVelocity = exitDir * MovementConfig.MantleExitSpeed
		end
		return
	end

	if moveState == "WallClimb" then
		local rx, fz = getRawInputAxes()
		if fz < -0.25 then
			exitWallClimb(true)
			return
		end

		local climbUp = fz > 0.15
		local drainMult = if climbUp then 1.0 else 0.35
		wallClimbRemaining = math.max(0, wallClimbRemaining - dt * drainMult)
		if wallClimbRemaining <= 0 then
			exitWallClimb(true)
			return
		end

		local intoWall = -currentWallNormal
		local chestHit = probeWall(char, root.Position + Vector3.new(0, 0.5, 0), intoWall, MovementConfig.WallProbeDistance + 1.1)
		local headHit = probeWall(char, root.Position + Vector3.new(0, 2.3, 0), intoWall, MovementConfig.WallProbeDistance + 1.1)

		if climbUp and not headHit then
			local ledgeParams = RaycastParams.new()
			ledgeParams.FilterType = Enum.RaycastFilterType.Exclude
			ledgeParams.FilterDescendantsInstances = { char }
			local ledgeOrigin = root.Position + intoWall * 2.0 + Vector3.new(0, 3.0, 0)
			local ledgeHit = workspace:Raycast(ledgeOrigin, Vector3.new(0, -4.8, 0), ledgeParams)
			if ledgeHit and ledgeHit.Instance and ledgeHit.Instance.CanCollide and ledgeHit.Normal.Y >= MovementConfig.FloorMinNormalY then
				if checkMantleClearance(char, ledgeHit.Position) then
					beginMantle(root, ledgeHit.Position, intoWall)
					return
				end
			end
		end

		if not chestHit then
			exitWallClimb(true)
			return
		end

		local rawNormal = Vector3.new(chestHit.Normal.X, 0, chestHit.Normal.Z)
		if rawNormal.Magnitude > 1e-4 then
			local nAlpha = 1 - math.exp(-MovementConfig.WallNormalLerpRate * dt)
			local blended = currentWallNormal:Lerp(rawNormal.Unit, nAlpha)
			if blended.Magnitude > 1e-4 then
				currentWallNormal = blended.Unit
			end
		end

		intoWall = -currentWallNormal
		local rightTangent = Vector3.yAxis:Cross(currentWallNormal).Unit

		local vAlpha = 1 - math.exp(-MovementConfig.WallAccelRate * dt)
		local targetVy = if climbUp then MovementConfig.WallClimbSpeed else MovementConfig.WallSlideSpeed
		local targetStrafe = rx * MovementConfig.WallStrafeSpeed
		smoothClimbVelY += (targetVy - smoothClimbVelY) * vAlpha
		smoothStrafeSpeed += (targetStrafe - smoothStrafeSpeed) * vAlpha

		local distToWall = (root.Position - chestHit.Position):Dot(currentWallNormal)
		local stickSpeed = math.clamp((MovementConfig.WallOffset - distToWall) * MovementConfig.WallStickGain, -12, 12)
		local desiredVel = rightTangent * smoothStrafeSpeed
			+ Vector3.new(0, smoothClimbVelY, 0)
			+ currentWallNormal * stickSpeed

		if wallLV then
			wallLV.VectorVelocity = desiredVel
		end
		if wallAO then
			wallAO.CFrame = CFrame.lookAt(Vector3.zero, intoWall)
		end
		return
	end

	-- Ground vs Air transitions (ray-verified solid floor)
	local grounded = isSolidFloor(char, root) and root.AssemblyLinearVelocity.Y <= 8
	if grounded then
		local justLanded = (moveState == "Air")
		moveState = "Ground"
		lastGroundedAt = now
		consumedGroundJump = false
		airJumpsLeft = MovementConfig.MaxAirJumps
		wallClimbRemaining = MovementConfig.WallClimbMaxDuration
		wallChainsUsed = 0

		if justLanded and now <= jumpBufferUntil then
			jumpBufferUntil = -math.huge
			consumedGroundJump = true
			lastJumpActionAt = now
			jumpFovPopUntil = now + 0.14
			hum.Jump = true
		end
	else
		moveState = "Air"
		if now >= wallRegrabCooldownUntil and wallClimbRemaining > 0 and wallChainsUsed < MovementConfig.WallMaxChainsPerGround then
			local _, fz = getRawInputAxes()
			if fz > 0.25 then
				local pushDir = getDesiredWorldDir(root)
				local hit = probeWall(char, root.Position + Vector3.new(0, 0.5, 0), pushDir, MovementConfig.WallProbeDistance)
				if hit and pushDir:Dot(-hit.Normal) > 0.35 then
					enterWallClimb(hum, root, hit.Normal)
				end
			end
		end
	end
end)

-- ================================================================ Heartbeat: Unified Smooth R6 Locomotion (Idle, Walk, Run, Jump, Fall, WallClimb, Dive)
local NATIVE_OVERRIDE_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
}

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()
	local rateAlpha = 1 - math.exp(-12 * dt)
	for _, entry in trackedAnims do
		local hum = entry.humanoid
		local root = entry.root
		if hum.Health <= 0 or not entry.character.Parent then
			setLocoState(entry, "None", 0.12)
			if entry.climbPlaying then
				entry.climbPlaying = false
				entry.tracks.WallClimb:Stop(0.1)
			end
			if entry.divePlaying then
				entry.divePlaying = false
				entry.tracks.Dive:Stop(0.1)
			end
			stopSitPlant(entry, entry.player == LocalPlayer, 0.1)
			continue
		end

		local isLocal = (entry.player == LocalPlayer)
		local isDiving = if isLocal
			then (moveState == "Dive")
			else (entry.character:GetAttribute(MovementConfig.AttrDiving) == true)

		if isDiving then
			stopSitPlant(entry, isLocal, 0.10)
			if isLocal then
				lastLocalActivityAt = now
			end
			setLocoState(entry, "None", 0.10)
			if entry.climbPlaying then
				entry.climbPlaying = false
				entry.tracks.WallClimb:Stop(0.12)
			end
			if not entry.divePlaying then
				entry.divePlaying = true
				entry.tracks.Dive:Play(0.10, 1, 1.0)
				if not isLocal then
					PilgrammedVFX.StartDive(entry.character, root, root.AssemblyLinearVelocity, false)
				end
			end
			continue
		elseif entry.divePlaying then
			entry.divePlaying = false
			entry.tracks.Dive:Stop(0.16)
			if not isLocal then
				PilgrammedVFX.StopDive(entry.character, hum.FloorMaterial ~= Enum.Material.Air, root, false)
			end
		end

		local isClimbing = if isLocal
			then (moveState == "WallClimb")
			else (entry.character:GetAttribute(MovementConfig.AttrWallClimbing) == true)

		if isClimbing then
			stopSitPlant(entry, isLocal, 0.10)
			if isLocal then
				lastLocalActivityAt = now
			end
			setLocoState(entry, "None", 0.12)
			local moveMag = if isLocal
				then math.sqrt(smoothClimbVelY * smoothClimbVelY + smoothStrafeSpeed * smoothStrafeSpeed)
				else root.AssemblyLinearVelocity.Magnitude
			local targetRate = if moveMag > 2.2
				then math.clamp(moveMag / MovementConfig.WallClimbSpeed, 0.45, 1.35)
				else 0.08
			entry.climbRate += (targetRate - entry.climbRate) * rateAlpha
			if not entry.climbPlaying then
				entry.climbPlaying = true
				entry.tracks.WallClimb:Play(0.12, 1, entry.climbRate)
			else
				entry.tracks.WallClimb:AdjustSpeed(entry.climbRate)
			end
			continue
		elseif entry.climbPlaying then
			entry.climbPlaying = false
			entry.tracks.WallClimb:Stop(0.15)
		end

		local state = hum:GetState()
		if NATIVE_OVERRIDE_STATES[state] then
			entry.airSince = nil
			stopSitPlant(entry, isLocal, 0.12)
			if isLocal then
				lastLocalActivityAt = now
			end
			setLocoState(entry, "None", 0.12)
			continue
		end

		local vel = root.AssemblyLinearVelocity
		local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local grounded = (hum.FloorMaterial ~= Enum.Material.Air)
			and state ~= Enum.HumanoidStateType.Jumping
			and state ~= Enum.HumanoidStateType.Freefall

		if grounded then
			entry.airSince = nil
		elseif not entry.airSince then
			entry.airSince = now
		end

		-- Short 0.07s air hysteresis avoids stair-step jitter while jumping rises instantly!
		local airborneNow = not grounded
			and (state == Enum.HumanoidStateType.Jumping or vel.Y > 6 or (now - (entry.airSince or now)) >= 0.07)

		if airborneNow then
			stopSitPlant(entry, isLocal, 0.10)
			if isLocal then
				lastLocalActivityAt = now
			end
			if vel.Y > 4.5 or state == Enum.HumanoidStateType.Jumping then
				setLocoState(entry, "Jump", 0.07, 1.0)
			else
				setLocoState(entry, "Fall", 0.14, 1.0)
			end
			continue
		end

		local sprinting = if isLocal
			then (sprintEnabled and moveState ~= "RollDash" and moveState ~= "Mantle")
			else (entry.character:GetAttribute(MovementConfig.AttrSprinting) == true)
		local blocking = (entry.character:GetAttribute(CombatConfig.AttrBlocking) == true)
			or (isLocal and entry.character:GetAttribute("LocalBlocking") == true)
		local movingNow = if entry.locoState == "Walk" or entry.locoState == "Run"
			then (horizSpeed >= 0.75 or hum.MoveDirection.Magnitude > 0.08)
			else (horizSpeed >= MovementConfig.MinWalkAnimSpeed or hum.MoveDirection.Magnitude > 0.12)

		if movingNow then
			stopSitPlant(entry, isLocal, 0.16)
			if isLocal then
				lastLocalActivityAt = now
			end
			if sprinting and not blocking and horizSpeed >= MovementConfig.MinRunAnimSpeed then
				local runRatio = math.clamp(horizSpeed / MovementConfig.RunBaseSpeed, 0.80, 1.45)
				setLocoState(entry, "Run", MovementConfig.RunFadeIn, runRatio)
			else
				local walkRatio = math.clamp(horizSpeed / MovementConfig.WalkBaseSpeed, 0.55, 1.35)
				setLocoState(entry, "Walk", 0.12, walkRatio)
			end
		else
			if isLocal then
				local inTitleOrBusy = isUiInputBlocked()
					or blocking
					or moveState ~= "Ground"
					or horizSpeed >= 0.45
					or workspace:GetServerTimeNow() < ((entry.character:GetAttribute(CombatConfig.AttrHitstunUntil) :: number?) or 0)
				if inTitleOrBusy then
					lastLocalActivityAt = now
					stopSitPlant(entry, true, 0.16)
				else
					local sitDelay = (LocalPlayer:GetAttribute("LongIdleSitDelay") :: number?) or MovementConfig.LongIdleSitDelay
					if (now - lastLocalActivityAt) >= sitDelay then
						startSitPlant(entry, true)
					end
				end
			else
				local remoteSit = (entry.character:GetAttribute(MovementConfig.AttrLongIdleSitting) == true)
				if remoteSit then
					startSitPlant(entry, false)
				else
					stopSitPlant(entry, false, 0.18)
				end
			end

			if not entry.sitIdlePlaying then
				local idleFade = if entry.locoState == "Run" then MovementConfig.RunFadeOut else 0.15
				setLocoState(entry, "Idle", idleFade, 1.0)
			end
		end
	end
end)

-- ================================================================ Player Tracking
local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		setupCharacterAnims(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacterAnims, player, player.Character)
	end
end

Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	if player.Character then
		cleanupAnimEntry(player.Character)
	end
end)
