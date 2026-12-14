--!strict
-- Client-only Elder-ton R6 Skeleton Procedural Animator, Combat Demo VFX, & O'Myers Fireside Cutscene Controller.
-- Follows pilgrammed-animation-vfx-sfx & pilgrammed-npc-quests:
--   - Drives tagged "AnimatedElderTon" Motor6D joints at 60fps (Idle, Block, BlockBreak, Parry, Roll, HeavyCombo, Wave)
--   - Uses PilgrammedVFX for authentic Block Sparks, Guard Break + Stagger Stars, Parry Starburst, Roll Wind Cubes,
--     M1 Sword Slash Arc, and Heavy [R] Wind-up Ring + Spin Cleave!
--   - Smooth fireside cutscene camera + brief black fade ("sit_fade") + clean player seating & guaranteed restore.
--   - Respects GuiService.ReducedMotionEnabled and SettingReducedMotion.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PilgrammedVFX = require(script.Parent:WaitForChild("PilgrammedVFX"))
local VfxAssets = require(script.Parent:WaitForChild("PilgrammedVfxAssets"))

local LocalPlayer = Players.LocalPlayer

export type DemoAnimName = "Idle" | "Block" | "BlockBreak" | "Parry" | "Roll" | "HeavyCombo" | "Wave"

type RigCache = {
	model: Model,
	hrp: BasePart,
	torso: BasePart,
	head: BasePart,
	rArm: BasePart,
	rootJoint: Motor6D,
	neck: Motor6D,
	rShoulder: Motor6D,
	lShoulder: Motor6D,
	rHip: Motor6D,
	lHip: Motor6D,
	origRoot: CFrame,
	origNeck: CFrame,
	origRS: CFrame,
	origLS: CFrame,
	origRH: CFrame,
	origLH: CFrame,
	swordParts: { BasePart },
	bladePart: BasePart?,
	-- Smoothly blended current pose offsets
	curRoot: CFrame,
	curNeck: CFrame,
	curRS: CFrame,
	curLS: CFrame,
	curRH: CFrame,
	curLH: CFrame,
	shieldPart: Part?,
}

local ElderTonCutsceneController = {}

local CAM_BIND_NAME = "ElderTonFiresideCam"

local started = false
local rig: RigCache? = nil
local currentAnim: DemoAnimName = "Idle"
local animElapsed = 0
local lastCycleIndex = -1
local firedCueFlags: { [string]: boolean } = {}
local waveReturnAt = -math.huge

local cutsceneActive = false
local cutscenePending = false
local camZoomExtra = 0
local fadeOverlay: Frame? = nil
local fadeToken = 0
local savedAnchorState: boolean? = nil

local function isReducedMotion(): boolean
	return GuiService.ReducedMotionEnabled or (LocalPlayer:GetAttribute("SettingReducedMotion") == true)
end

local function destroyShield(r: RigCache)
	if r.shieldPart and r.shieldPart.Parent then
		r.shieldPart:Destroy()
	end
	r.shieldPart = nil
end

local function ensureBlockShield(r: RigCache, color: Color3, scale: number, transparency: number)
	local sp = r.shieldPart
	if not (sp and sp.Parent) then
		local p = Instance.new("Part")
		p.Name = "_ElderTonDemoShield"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Parent = workspace
		for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
			local sg = Instance.new("SurfaceGui")
			sg.Name = "ShieldTex_" .. face.Name
			sg.Face = face
			sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			sg.CanvasSize = Vector2.new(256, 256)
			sg.LightInfluence = 0
			sg.Brightness = 1.9
			sg.Parent = p
			local img = Instance.new("ImageLabel")
			img.Name = "Sprite"
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.Image = VfxAssets.Textures.BlockShield
			img.Parent = sg
		end
		r.shieldPart = p
		sp = p
	end
	if sp then
		local sz = 4.4 * scale
		sp.Size = Vector3.new(sz, 0.05, sz)
		sp.CFrame = r.hrp.CFrame * CFrame.new(0, 0.85, -2.1) * CFrame.Angles(math.rad(90), 0, 0)
		for _, ch in sp:GetChildren() do
			if ch:IsA("SurfaceGui") then
				local img = ch:FindFirstChild("Sprite")
				if img and img:IsA("ImageLabel") then
					img.ImageColor3 = color
					img.ImageTransparency = transparency
				end
			end
		end
	end
end

local function setSwordVisible(r: RigCache, visible: boolean)
	local targetT = if visible then 0 else 1
	for _, part in r.swordParts do
		if part.Parent then
			part.Transparency = targetT
		end
	end
end

local function buildRigCache(model: Model): RigCache?
	local hrp = model:FindFirstChild("HumanoidRootPart")
	local torso = model:FindFirstChild("Torso")
	local head = model:FindFirstChild("Head")
	local rArm = model:FindFirstChild("Right Arm")
	if not (hrp and hrp:IsA("BasePart") and torso and torso:IsA("BasePart") and head and head:IsA("BasePart") and rArm and rArm:IsA("BasePart")) then
		return nil
	end

	local rootJoint = hrp:FindFirstChild("RootJoint")
	local neck = torso:FindFirstChild("Neck")
	local rShoulder = torso:FindFirstChild("Right Shoulder")
	local lShoulder = torso:FindFirstChild("Left Shoulder")
	local rHip = torso:FindFirstChild("Right Hip")
	local lHip = torso:FindFirstChild("Left Hip")
	if not (
		rootJoint and rootJoint:IsA("Motor6D")
		and neck and neck:IsA("Motor6D")
		and rShoulder and rShoulder:IsA("Motor6D")
		and lShoulder and lShoulder:IsA("Motor6D")
		and rHip and rHip:IsA("Motor6D")
		and lHip and lHip:IsA("Motor6D")
	) then
		return nil
	end

	local swordParts: { BasePart } = {}
	local bladePart: BasePart? = nil
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") and desc:GetAttribute("IsElderTonSword") == true then
			table.insert(swordParts, desc)
			if desc.Name == "DemoSword_Blade" then
				bladePart = desc
			end
		end
	end

	return {
		model = model,
		hrp = hrp,
		torso = torso,
		head = head,
		rArm = rArm,
		rootJoint = rootJoint,
		neck = neck,
		rShoulder = rShoulder,
		lShoulder = lShoulder,
		rHip = rHip,
		lHip = lHip,
		origRoot = rootJoint.C0,
		origNeck = neck.C0,
		origRS = rShoulder.C0,
		origLS = lShoulder.C0,
		origRH = rHip.C0,
		origLH = lHip.C0,
		swordParts = swordParts,
		bladePart = bladePart,
		curRoot = CFrame.identity,
		curNeck = CFrame.identity,
		curRS = CFrame.identity,
		curLS = CFrame.identity,
		curRH = CFrame.identity,
		curLH = CFrame.identity,
		shieldPart = nil,
	}
end

local function attachRigModel(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	task.spawn(function()
		-- Wait briefly for StreamingEnabled atomic replication of Motor6Ds
		for _ = 1, 20 do
			if not inst.Parent then
				return
			end
			local built = buildRigCache(inst)
			if built then
				if rig and rig.model ~= inst then
					destroyShield(rig)
				end
				rig = built
				setSwordVisible(built, currentAnim == "HeavyCombo")
				return
			end
			task.wait(0.1)
		end
	end)
end

-- ============================================================================
-- PROCEDURAL R6 SKELETON POSE EVALUATOR + LIVE PILGRAMMED VFX CUES
-- ============================================================================
local function evalPoseAndVfx(r: RigCache, anim: DemoAnimName, elapsed: number): (CFrame, CFrame, CFrame, CFrame, CFrame, CFrame)
	-- Base seated cross-legged fireside pose (grounded cleanly on Y = 29.0 floor for standard R6 rig with HRP at Y = 31.3!)
	local breath = math.sin(elapsed * 2.3) * 0.04
	local seatRoot = CFrame.new(0, -1.05 + breath, 0) * CFrame.Angles(math.rad(-4), 0, 0)
	local seatNeck = CFrame.Angles(math.rad(-4 + math.sin(elapsed * 1.4) * 4), math.rad(math.sin(elapsed * 0.8) * 7), 0)
	local seatRS = CFrame.Angles(math.rad(34), math.rad(-10), math.rad(-12))
	local seatLS = CFrame.Angles(math.rad(34), math.rad(10), math.rad(12))
	local seatRH = CFrame.Angles(math.rad(82), math.rad(-28), math.rad(14))
	local seatLH = CFrame.Angles(math.rad(82), math.rad(28), math.rad(-14))

	if anim == "Idle" then
		destroyShield(r)
		setSwordVisible(r, false)
		return seatRoot, seatNeck, seatRS, seatLS, seatRH, seatLH
	end

	if anim == "Wave" then
		destroyShield(r)
		setSwordVisible(r, false)
		local wag = math.sin(elapsed * 11.5) * 24
		local waveRS = CFrame.Angles(math.rad(148), math.rad(12), math.rad(18 + wag))
		local waveNeck = CFrame.Angles(math.rad(4), math.rad(6), math.rad(math.sin(elapsed * 5.7) * 6))
		return seatRoot * CFrame.new(0, 0.12, 0), waveNeck, waveRS, seatLS, seatRH, seatLH
	end

	-- Standing base pose (standard R6 HRP height = 3.0 above floor Y = 29.0 -> offset +0.70 from 31.3!)
	local standY = 0.70
	local standRH = CFrame.Angles(math.rad(-6), math.rad(-8), math.rad(5))
	local standLH = CFrame.Angles(math.rad(6), math.rad(8), math.rad(-5))

	if anim == "Block" then
		setSwordVisible(r, false)
		local cycleLen = 1.85
		local cycleIdx = math.floor(elapsed / cycleLen)
		local ct = elapsed % cycleLen
		if cycleIdx ~= lastCycleIndex then
			lastCycleIndex = cycleIdx
			table.clear(firedCueFlags)
		end

		local pulse = 1.0 + math.sin(elapsed * 7.0) * 0.05
		local recoil = 0
		if ct >= 0.35 and ct <= 0.62 then
			local rt = (ct - 0.35) / 0.27
			recoil = math.sin(rt * math.pi) * 0.35
			if not firedCueFlags.blockHit then
				firedCueFlags.blockHit = true
				local shieldPos = r.hrp.CFrame:PointToWorldSpace(Vector3.new(0, 0.75, -2.1))
				PilgrammedVFX.PlayBlockSparks(shieldPos, false)
			end
		end

		ensureBlockShield(r, Color3.fromRGB(255, 186, 74), pulse + recoil * 0.3, 0.42)
		local root = CFrame.new(0, standY - 0.14, recoil) * CFrame.Angles(math.rad(-10 + recoil * 18), 0, 0)
		local neck = CFrame.Angles(math.rad(8), 0, 0)
		local rs = CFrame.Angles(math.rad(84), math.rad(-42), math.rad(-32))
		local ls = CFrame.Angles(math.rad(84), math.rad(42), math.rad(32))
		return root, neck, rs, ls, standRH, standLH
	end

	if anim == "BlockBreak" then
		setSwordVisible(r, false)
		local cycleLen = 2.65
		local cycleIdx = math.floor(elapsed / cycleLen)
		local ct = elapsed % cycleLen
		if cycleIdx ~= lastCycleIndex then
			lastCycleIndex = cycleIdx
			table.clear(firedCueFlags)
		end

		if ct < 0.75 then
			-- Straining block shield flickering crimson right before guard shatter
			local strain = ct / 0.75
			local flicker = math.sin(elapsed * 32) * 0.12
			local shieldCol = Color3.fromRGB(255, 182, 71):Lerp(Color3.fromRGB(255, 68, 46), strain)
			ensureBlockShield(r, shieldCol, 1.05 - strain * 0.12, 0.36 + flicker)
			local root = CFrame.new(math.sin(elapsed * 45) * 0.06 * strain, standY - 0.16, 0.1) * CFrame.Angles(math.rad(-10), 0, 0)
			local rs = CFrame.Angles(math.rad(84), math.rad(-42), math.rad(-32))
			local ls = CFrame.Angles(math.rad(84), math.rad(42), math.rad(32))
			return root, CFrame.Angles(math.rad(8), 0, 0), rs, ls, standRH, standLH
		else
			destroyShield(r)
			if not firedCueFlags.guardBreak then
				firedCueFlags.guardBreak = true
				local shatterPos = r.hrp.CFrame:PointToWorldSpace(Vector3.new(0, 0.75, -2.0))
				PilgrammedVFX.PlayBlockSparks(shatterPos, true)
				PilgrammedVFX.PlayStaggerStars(r.head, 1.55)
			end
			-- Dizzy staggered recoil wobble!
			local st = (ct - 0.75) / 1.90
			local env = math.sin(math.clamp(st, 0, 1) * math.pi)
			local wobble = math.sin(elapsed * 8.5) * 18 * env
			local root = CFrame.new(0, standY - 0.18 * env, 0.65 * env) * CFrame.Angles(math.rad(20 * env), math.rad(wobble * 0.6), math.rad(wobble * 0.5))
			local neck = CFrame.Angles(math.rad(16 * env), math.rad(-wobble), math.rad(wobble * 1.1))
			local rs = CFrame.Angles(math.rad(18 * env), 0, math.rad(68 * env + wobble * 0.5))
			local ls = CFrame.Angles(math.rad(18 * env), 0, math.rad(-68 * env + wobble * 0.5))
			return root, neck, rs, ls, standRH, standLH
		end
	end

	if anim == "Parry" then
		destroyShield(r)
		setSwordVisible(r, false)
		local cycleLen = 2.15
		local cycleIdx = math.floor(elapsed / cycleLen)
		local ct = elapsed % cycleLen
		if cycleIdx ~= lastCycleIndex then
			lastCycleIndex = cycleIdx
			table.clear(firedCueFlags)
		end

		if ct < 0.52 then
			if ct >= 0.36 and not firedCueFlags.parryGlint then
				firedCueFlags.parryGlint = true
				PilgrammedVFX.PlayParryReadyGlint(r.rArm, Vector3.new(0, -0.75, 0))
			end
			-- Coiled parry anticipation stance
			local root = CFrame.new(0, standY - 0.18, 0.15) * CFrame.Angles(math.rad(-12), math.rad(26), 0)
			local rs = CFrame.Angles(math.rad(56), math.rad(-54), math.rad(-26))
			local ls = CFrame.Angles(math.rad(32), math.rad(20), math.rad(-16))
			return root, CFrame.Angles(math.rad(8), math.rad(-22), 0), rs, ls, standRH, standLH
		elseif ct < 1.55 then
			if not firedCueFlags.parryFlash then
				firedCueFlags.parryFlash = true
				PilgrammedVFX.PlayParryFlash(r.hrp, true)
			end
			-- Explosive Pilgrammed diagonal deflect sweep!
			local pt = math.clamp((ct - 0.52) / 0.22, 0, 1)
			local root = CFrame.new(0, standY + 0.08 * pt, -0.45 * pt) * CFrame.Angles(math.rad(-6), math.rad(26 - 64 * pt), math.rad(-8 * pt))
			local neck = CFrame.Angles(math.rad(4), math.rad(34 * pt), 0)
			local rs = CFrame.Angles(math.rad(56 + 76 * pt), math.rad(-54 + 92 * pt), math.rad(-26 + 64 * pt))
			local ls = CFrame.Angles(math.rad(24 - 52 * pt), math.rad(14), math.rad(-32 * pt))
			return root, neck, rs, ls, standRH, standLH
		else
			-- Smooth return to neutral combat stance
			local root = CFrame.new(0, standY - 0.05, 0)
			local rs = CFrame.Angles(math.rad(30), math.rad(-16), math.rad(-10))
			local ls = CFrame.Angles(math.rad(30), math.rad(16), math.rad(10))
			return root, CFrame.identity, rs, ls, standRH, standLH
		end
	end

	if anim == "Roll" then
		destroyShield(r)
		setSwordVisible(r, false)
		local cycleLen = 2.45
		local cycleIdx = math.floor(elapsed / cycleLen)
		local ct = elapsed % cycleLen
		if cycleIdx ~= lastCycleIndex then
			lastCycleIndex = cycleIdx
			table.clear(firedCueFlags)
		end

		if ct < 0.24 then
			-- Crouch anticipation to his side (away from campfire!)
			local root = CFrame.new(0.4, standY - 0.35, 0) * CFrame.Angles(math.rad(-24), math.rad(-90), 0)
			local rs = CFrame.Angles(math.rad(48), 0, math.rad(12))
			local ls = CFrame.Angles(math.rad(48), 0, math.rad(-12))
			return root, CFrame.Angles(math.rad(16), 0, 0), rs, ls, CFrame.Angles(math.rad(42), 0, 0), CFrame.Angles(math.rad(-28), 0, 0)
		elseif ct < 0.82 then
			if not firedCueFlags.rollVfx then
				firedCueFlags.rollVfx = true
				local sideDir = r.hrp.CFrame.RightVector
				PilgrammedVFX.PlayRollDash(r.model, r.hrp, sideDir, true)
			end
			-- Full 360-degree tucked somersault roll smoothly across +X beside the campfire!
			local rt = (ct - 0.24) / 0.58
			local xTravel = 0.4 + 4.4 * (1 - (1 - rt) * (1 - rt))
			local hopY = math.sin(rt * math.pi) * 0.72
			local spinRad = -rt * math.pi * 2
			local root = CFrame.new(xTravel, standY - 0.30 + hopY, 0) * CFrame.Angles(0, math.rad(-90), 0) * CFrame.Angles(spinRad, 0, 0)
			local tuckArm = CFrame.Angles(math.rad(108), 0, 0)
			local tuckLeg = CFrame.Angles(math.rad(88), 0, 0)
			return root, CFrame.Angles(math.rad(-28), 0, 0), tuckArm, tuckArm, tuckLeg, tuckLeg
		elseif ct < 1.60 then
			-- Heroic low landing stance beside campfire
			local root = CFrame.new(4.8, standY - 0.14, 0) * CFrame.Angles(math.rad(-8), math.rad(-18), 0)
			local rs = CFrame.Angles(math.rad(36), math.rad(-20), math.rad(-16))
			local ls = CFrame.Angles(math.rad(28), math.rad(16), math.rad(18))
			return root, CFrame.Angles(math.rad(6), math.rad(18), 0), rs, ls, standRH, standLH
		else
			-- Hop lightly back to fireside center before repeating
			local bt = (ct - 1.60) / 0.85
			local xBack = 4.8 * (1 - bt)
			local hop = math.sin(bt * math.pi) * 0.85
			local root = CFrame.new(xBack, standY + hop, 0) * CFrame.Angles(0, math.rad(18 * (1 - bt)), 0)
			local rs = CFrame.Angles(math.rad(22), 0, math.rad(16 * math.sin(bt * math.pi)))
			local ls = CFrame.Angles(math.rad(22), 0, math.rad(-16 * math.sin(bt * math.pi)))
			return root, CFrame.identity, rs, ls, standRH, standLH
		end
	end

	if anim == "HeavyCombo" then
		destroyShield(r)
		setSwordVisible(r, true)
		local cycleLen = 3.55
		local cycleIdx = math.floor(elapsed / cycleLen)
		local ct = elapsed % cycleLen
		if cycleIdx ~= lastCycleIndex then
			lastCycleIndex = cycleIdx
			table.clear(firedCueFlags)
		end

		if ct < 0.35 then
			-- Ready swordsman stance holding Demo Sword angled forward
			local root = CFrame.new(0, standY, 0) * CFrame.Angles(math.rad(-6), math.rad(-24), 0)
			local rs = CFrame.Angles(math.rad(72), math.rad(-22), math.rad(14))
			local ls = CFrame.Angles(math.rad(46), math.rad(24), math.rad(-14))
			return root, CFrame.Angles(0, math.rad(24), 0), rs, ls, standRH, standLH
		elseif ct < 1.05 then
			-- BEAT 1: Snappy M1 Horizontal Slash!
			local mt = math.clamp((ct - 0.35) / 0.28, 0, 1)
			if mt >= 0.25 and not firedCueFlags.m1Slash then
				firedCueFlags.m1Slash = true
				PilgrammedVFX.PlaySwordSlashArc(r.hrp, r.hrp.CFrame.LookVector, 1)
			end
			local root = CFrame.new(0, standY, -0.35 * mt) * CFrame.Angles(math.rad(-8), math.rad(-32 + 78 * mt), 0)
			local rs = CFrame.Angles(math.rad(88), math.rad(-54 + 112 * mt), math.rad(62 - 96 * mt))
			local ls = CFrame.Angles(math.rad(24), math.rad(28), math.rad(-24))
			return root, CFrame.Angles(0, math.rad(-32 * mt), 0), rs, ls, standRH, standLH
		elseif ct < 1.88 then
			-- BEAT 2A: Heavy Attack [R] Overhead Wind-up with White Charge Air Ring + Blade Glint!
			local wt = math.clamp((ct - 1.05) / 0.45, 0, 1)
			if wt >= 0.22 and not firedCueFlags.heavyCharge then
				firedCueFlags.heavyCharge = true
				PilgrammedVFX.PlayHeavyChargeRing(r.hrp, true)
				if r.bladePart and r.bladePart.Parent then
					PilgrammedVFX.PlayBladeGlint(r.bladePart, true)
				end
			end
			local tremor = math.sin(elapsed * 40) * 0.04 * wt
			local root = CFrame.new(tremor, standY + 0.14 * wt, 0.28 * wt) * CFrame.Angles(math.rad(14 * wt), math.rad(-18 * wt), 0)
			local rs = CFrame.Angles(math.rad(164 * wt + 20 * (1 - wt)), math.rad(-10), math.rad(8))
			local ls = CFrame.Angles(math.rad(142 * wt + 24 * (1 - wt)), math.rad(28), math.rad(-18))
			return root, CFrame.Angles(math.rad(-10 * wt), math.rad(14 * wt), 0), rs, ls, standRH, standLH
		elseif ct < 2.65 then
			-- BEAT 2B: Explosive Heavy [R] Cleave + Spin Wind Slash!
			local ht = math.clamp((ct - 1.88) / 0.22, 0, 1)
			if ht >= 0.2 and not firedCueFlags.heavyCleave then
				firedCueFlags.heavyCleave = true
				PilgrammedVFX.PlayPlayerSpinSlash(r.hrp)
				PilgrammedVFX.PlaySpinWindGust(r.hrp, 0.48, true)
			end
			local root = CFrame.new(0, standY - 0.18 * ht, -0.65 * ht) * CFrame.Angles(math.rad(14 - 36 * ht), math.rad(-18 + 68 * ht), math.rad(-10 * ht))
			local rs = CFrame.Angles(math.rad(164 - 148 * ht), math.rad(-10 + 38 * ht), math.rad(8 - 32 * ht))
			local ls = CFrame.Angles(math.rad(142 - 118 * ht), math.rad(28), math.rad(-26))
			return root, CFrame.Angles(math.rad(12 * ht), math.rad(-32 * ht), 0), rs, ls, standRH, standLH
		else
			-- Clean recovery back into swordsman ready pose
			local root = CFrame.new(0, standY, 0) * CFrame.Angles(math.rad(-6), math.rad(-20), 0)
			local rs = CFrame.Angles(math.rad(72), math.rad(-22), math.rad(14))
			local ls = CFrame.Angles(math.rad(46), math.rad(24), math.rad(-14))
			return root, CFrame.Angles(0, math.rad(20), 0), rs, ls, standRH, standLH
		end
	end

	return seatRoot, seatNeck, seatRS, seatLS, seatRH, seatLH
end

-- ============================================================================
-- FIRESIDE CUTSCENE CAMERA, BLACK FADE & PLAYER SEATING
-- ============================================================================
local function ensureFadeOverlay(): Frame
	if fadeOverlay and fadeOverlay.Parent then
		return fadeOverlay
	end
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local old = playerGui:FindFirstChild("PilgrammedCutsceneFadeGui")
	if old then
		old:Destroy()
	end
	local sg = Instance.new("ScreenGui")
	sg.Name = "PilgrammedCutsceneFadeGui"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 26
	sg.Parent = playerGui

	local f = Instance.new("Frame")
	f.Name = "BlackFade"
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.Parent = sg
	fadeOverlay = f
	return f
end

local function seatLocalPlayerAtCampfire()
	local char = LocalPlayer.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp and hrp:IsA("BasePart")) or hum.Health <= 0 then
		return
	end
	if savedAnchorState == nil then
		savedAnchorState = hrp.Anchored
	end
	local firePos = WorldZones.TutorNpc.campfirePos
	local elderPos = WorldZones.TutorNpc.position
	-- Seat player comfortably across the orange campfire facing straight at Elder-ton!
	local seatPos = Vector3.new(firePos.X, WorldZones.CaveRoom5FloorY + 2.2, firePos.Z + 5.2)
	local lookTarget = Vector3.new(elderPos.X, seatPos.Y, elderPos.Z)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.lookAt(seatPos, lookTarget)
	hrp.Anchored = true
	hum.Sit = true
end

local function releaseLocalPlayerSeat()
	local char = LocalPlayer.Character
	if not char then
		savedAnchorState = nil
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		hrp.Anchored = savedAnchorState == true
	end
	if hum and hum.Health > 0 then
		hum.Sit = false
	end
	savedAnchorState = nil
end

local function bindFiresideCamera()
	if cutsceneActive then
		return
	end
	cutsceneActive = true
	local camT = 0
	RunService:BindToRenderStep(CAM_BIND_NAME, Enum.RenderPriority.Camera.Value + 6, function(dt: number)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		camT += dt
		local targetZoom = if currentAnim == "Roll" or currentAnim == "HeavyCombo" then 2.8 else 0
		camZoomExtra += (targetZoom - camZoomExtra) * math.clamp(dt * 4.5, 0, 1)

		local elderPos = WorldZones.TutorNpc.position
		local firePos = WorldZones.TutorNpc.campfirePos
		local swayX = if isReducedMotion() then 0 else math.sin(camT * 0.65) * 0.28
		local swayY = if isReducedMotion() then 0 else math.cos(camT * 0.90) * 0.12

		-- Over-the-shoulder Pilgrammed O'Myers framing: aims slightly lower so Elder-ton + all Block/Parry/Roll/Heavy VFX
		-- sit cleanly in the UPPER HALF of the viewport above the dialogue banner!
		local camPos = Vector3.new(
			firePos.X + 4.4 + camZoomExtra * 0.45 + swayX,
			firePos.Y + 4.2 + camZoomExtra * 0.25 + swayY,
			firePos.Z + 9.2 + camZoomExtra * 0.85
		)
		local focusOffsetX = if currentAnim == "Roll" then 1.4 else 0
		local lookAt = Vector3.new(elderPos.X + focusOffsetX, elderPos.Y - 1.45, elderPos.Z + 1.2)
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(camPos, lookAt)
	end)
end

local function unbindFiresideCamera()
	if not cutsceneActive then
		return
	end
	cutsceneActive = false
	RunService:UnbindFromRenderStep(CAM_BIND_NAME)
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
	end
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function ElderTonCutsceneController.IsActive(): boolean
	return cutsceneActive or cutscenePending
end

function ElderTonCutsceneController.SetDemoAnim(animName: DemoAnimName)
	if currentAnim == animName and animName ~= "Wave" then
		return
	end
	currentAnim = animName
	animElapsed = 0
	lastCycleIndex = -1
	table.clear(firedCueFlags)
	if animName == "Wave" then
		waveReturnAt = os.clock() + 2.4
	else
		waveReturnAt = -math.huge
	end
end

function ElderTonCutsceneController.ApplyDialogueScreen(screenData: { [string]: any })
	local demo = screenData.demoAnim
	if typeof(demo) == "string" then
		ElderTonCutsceneController.SetDemoAnim(demo :: DemoAnimName)
	end

	local mode = screenData.cutsceneMode
	if mode == "sit_fade" then
		cutscenePending = true
		if isReducedMotion() then
			seatLocalPlayerAtCampfire()
			bindFiresideCamera()
			cutscenePending = false
		else
			fadeToken += 1
			local myTok = fadeToken
			local overlay = ensureFadeOverlay()
			local fadeIn = TweenService:Create(overlay, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 })
			fadeIn:Play()
			task.delay(0.34, function()
				if fadeToken ~= myTok then
					return
				end
				seatLocalPlayerAtCampfire()
				bindFiresideCamera()
				cutscenePending = false
				task.delay(0.24, function()
					if fadeToken ~= myTok then
						return
					end
					TweenService:Create(overlay, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
				end)
			end)
		end
	elseif mode == "active" then
		cutscenePending = false
		if not cutsceneActive then
			seatLocalPlayerAtCampfire()
			bindFiresideCamera()
		end
	elseif mode == "intro" then
		-- Keep free camera on initial greeting until player sits down!
		cutscenePending = false
		unbindFiresideCamera()
		releaseLocalPlayerSeat()
	end
end

function ElderTonCutsceneController.EndCutscene(playWave: boolean?)
	cutscenePending = false
	fadeToken += 1
	if fadeOverlay and fadeOverlay.Parent then
		fadeOverlay.BackgroundTransparency = 1
	end
	unbindFiresideCamera()
	releaseLocalPlayerSeat()
	if rig then
		destroyShield(rig)
	end
	if playWave then
		ElderTonCutsceneController.SetDemoAnim("Wave")
	else
		ElderTonCutsceneController.SetDemoAnim("Idle")
	end
end

function ElderTonCutsceneController.Start()
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged("AnimatedElderTon") do
		attachRigModel(inst)
	end
	CollectionService:GetInstanceAddedSignal("AnimatedElderTon"):Connect(attachRigModel)
	CollectionService:GetInstanceRemovedSignal("AnimatedElderTon"):Connect(function(inst: Instance)
		if rig and rig.model == inst then
			destroyShield(rig)
			rig = nil
		end
	end)

	LocalPlayer.CharacterAdded:Connect(function()
		if cutsceneActive then
			ElderTonCutsceneController.EndCutscene(false)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local r = rig
		if not (r and r.model.Parent and r.hrp.Parent) then
			return
		end
		if currentAnim == "Wave" and os.clock() >= waveReturnAt then
			ElderTonCutsceneController.SetDemoAnim("Idle")
		end

		animElapsed += math.min(dt, 0.05)
		local tRoot, tNeck, tRS, tLS, tRH, tLH = evalPoseAndVfx(r, currentAnim, animElapsed)
		local alpha = math.clamp(1 - math.exp(-dt * 15), 0, 1)

		r.curRoot = r.curRoot:Lerp(tRoot, alpha)
		r.curNeck = r.curNeck:Lerp(tNeck, alpha)
		r.curRS = r.curRS:Lerp(tRS, alpha)
		r.curLS = r.curLS:Lerp(tLS, alpha)
		r.curRH = r.curRH:Lerp(tRH, alpha)
		r.curLH = r.curLH:Lerp(tLH, alpha)

		-- Apply Character-Space poseOffset cleanly on standard Roblox R6 Motor6Ds (where C0.Rotation == C1.Rotation)!
		local function applyCharPose(motor: Motor6D, origC0: CFrame, poseOffset: CFrame)
			motor.C0 = CFrame.new(origC0.Position) * poseOffset * origC0.Rotation
		end

		applyCharPose(r.rootJoint, r.origRoot, r.curRoot)
		applyCharPose(r.neck, r.origNeck, r.curNeck)
		applyCharPose(r.rShoulder, r.origRS, r.curRS)
		applyCharPose(r.lShoulder, r.origLS, r.curLS)
		applyCharPose(r.rHip, r.origRH, r.curRH)
		applyCharPose(r.lHip, r.origLH, r.curLH)
	end)
end

return ElderTonCutsceneController
