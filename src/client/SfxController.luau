--!strict
-- Pooled Client-Side Combat & UI SFX Engine (pilgrammed-animation-vfx-sfx / fwjelaa-sfx):
--   - Fixed pre-allocated voice pool (24 PC / 16 Touch, zero Instance.new per hit/click!)
--   - 2 independent SoundGroup buses (`SfxBus` & `UiBus`) synced live with Settings sliders & Mute toggles (v^2 curve)
--   - Round-robin bag per layer (never repeats the same take twice in a row) + subtle pitch & volume jitter
--   - Anti-spam crowd protection: per-def cooldown, per-def maxInstances, choke option, distance culling,
--     and priority-based voice stealing (never steals priority 5 player cues!)
--   - Client-predicted neutral hit helper with 0.35s echo suppression per targetModel.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SfxConfig = require(Shared:WaitForChild("SfxConfig"))
local ZoneAudioController = require(script.Parent:WaitForChild("ZoneAudioController"))

local LocalPlayer = Players.LocalPlayer

type Voice = {
	sound: Sound,
	attachment: Attachment,
	defName: string,
	priority: number,
	startedAt: number,
	busyUntil: number,
	playToken: number,
}

type BagState = {
	order: { number },
	cursor: number,
	lastIdx: number,
}

export type PlayOptions = {
	volumeMult: number?,
	pitchMult: number?,
	priority: number?,
	isLocal: boolean?,
}

local SfxController = {}

local started = false
local sfxRoot: Folder? = nil
local anchorFolder: Folder? = nil
local sfxBus: SoundGroup? = nil
local uiBus: SoundGroup? = nil
local voices: { Voice } = {}
local lastPlayedAt: { [string]: number } = {}
local bags: { [string]: BagState } = {}
local predictedHitUntil: { [Model]: number } = {}
local playCounter = 0

local function computeBusGain(slider: number, muted: boolean): number
	if muted then
		return 0
	end
	local c = math.clamp(slider, 0, 1)
	return c * c
end

local function syncBusVolumes()
	local sSlider = (LocalPlayer:GetAttribute("SettingSfxVolume") :: number?) or SfxConfig.DefaultSfxVolume
	local uSlider = (LocalPlayer:GetAttribute("SettingUiVolume") :: number?) or SfxConfig.DefaultUiVolume
	local sMuted = LocalPlayer:GetAttribute("SettingSfxMuted") == true
	local uMuted = LocalPlayer:GetAttribute("SettingUiMuted") == true

	if sfxBus then
		sfxBus.Volume = computeBusGain(sSlider, sMuted)
	end
	if uiBus then
		uiBus.Volume = computeBusGain(uSlider, uMuted)
	end
end

local function drawFromBag(bagKey: string, ids: { string }): string
	local n = #ids
	if n == 1 then
		return ids[1]
	end
	local bag = bags[bagKey]
	if not bag then
		local order: { number } = table.create(n)
		for i = 1, n do
			order[i] = i
		end
		bag = { order = order, cursor = n + 1, lastIdx = 0 }
		bags[bagKey] = bag
	end
	if bag.cursor > n then
		-- Fisher-Yates shuffle avoiding immediate repeat of previous take
		for i = n, 2, -1 do
			local j = math.random(1, i)
			bag.order[i], bag.order[j] = bag.order[j], bag.order[i]
		end
		if bag.order[1] == bag.lastIdx and n > 1 then
			bag.order[1], bag.order[n] = bag.order[n], bag.order[1]
		end
		bag.cursor = 1
	end
	local idx = bag.order[bag.cursor]
	bag.cursor += 1
	bag.lastIdx = idx
	return ids[idx]
end

local function getListenerPos(): Vector3?
	local cam = workspace.CurrentCamera
	if cam then
		return cam.CFrame.Position
	end
	local char = LocalPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

local function countActiveForDef(defName: string, now: number): number
	local count = 0
	for _, v in voices do
		if v.defName == defName and (v.sound.IsPlaying or now < v.busyUntil) then
			count += 1
		end
	end
	return count
end

local function chokeDef(defName: string)
	for _, v in voices do
		if v.defName == defName then
			v.playToken += 1
			v.sound:Stop()
			v.defName = ""
			v.priority = 0
			v.busyUntil = 0
		end
	end
end

local function acquireVoice(defName: string, priority: number, now: number): Voice?
	-- 1. First look for any free/idle voice in the fixed pool
	for _, v in voices do
		if not v.sound.IsPlaying and now >= v.busyUntil then
			return v
		end
	end

	-- 2. Pool saturated under crowd combat -> steal oldest lowest-priority voice (never steal priority 5!)
	local best: Voice? = nil
	for _, v in voices do
		if v.priority < 5 and v.priority <= priority then
			if not best or v.priority < best.priority or (v.priority == best.priority and v.startedAt < best.startedAt) then
				best = v
			end
		end
	end
	if best then
		best.playToken += 1
		best.sound:Stop()
		best.defName = ""
		best.priority = 0
		best.busyUntil = 0
	end
	return best
end

local function resolveTargetPosition(target: (BasePart | Vector3)?): Vector3?
	if typeof(target) == "Vector3" then
		return target
	elseif typeof(target) == "Instance" and target:IsA("BasePart") and target.Parent then
		return target.Position
	end
	return nil
end

local function playLayerOnVoice(
	defName: string,
	def: SfxConfig.SfxDef,
	layerIdx: number,
	layer: SfxConfig.LayerSpec,
	target: (BasePart | Vector3)?,
	opts: PlayOptions?
)
	local now = os.clock()
	local prio = if opts and opts.priority then opts.priority else def.priority
	local voice = acquireVoice(defName, prio, now)
	if not voice then
		return
	end

	local bus = if def.bus == "UI" then uiBus else sfxBus
	if not (bus and bus.Parent and sfxRoot and sfxRoot.Parent) then
		return
	end

	-- Self-heal pooled Sound/Attachment if an external reset ever destroyed them
	if not voice.attachment.Parent and anchorFolder and anchorFolder.Parent then
		local freshAtt = Instance.new("Attachment")
		freshAtt.Name = voice.attachment.Name
		freshAtt.Parent = anchorFolder
		voice.attachment = freshAtt
	end
	if not voice.sound.Parent then
		local freshSound = Instance.new("Sound")
		freshSound.Name = voice.sound.Name
		freshSound.Looped = false
		freshSound.Volume = 0
		freshSound.SoundGroup = bus
		freshSound.RollOffMode = Enum.RollOffMode.InverseTapered
		freshSound.Parent = sfxRoot
		freshSound.Ended:Connect(function()
			voice.defName = ""
			voice.priority = 0
			voice.busyUntil = 0
		end)
		voice.sound = freshSound
	end

	local sound = voice.sound
	local id = drawFromBag(defName .. "#" .. tostring(layerIdx), layer.ids)
	local pMin = layer.pitchMin or 1.0
	local pMax = layer.pitchMax or pMin
	local pitch = if pMax > pMin then (pMin + math.random() * (pMax - pMin)) else pMin
	if opts and opts.pitchMult then
		pitch *= opts.pitchMult
	end
	pitch = math.clamp(pitch, 0.45, 2.25)

	local vol = layer.volume
	if layer.volumeJitter and layer.volumeJitter > 0 then
		vol *= (1 + (math.random() * 2 - 1) * layer.volumeJitter)
	end
	if opts and opts.volumeMult then
		vol *= opts.volumeMult
	end

	-- 2D for UI & own-player feedback; 3D positional Attachment for world/enemy/other-player cues
	local pos = if opts and opts.isLocal == true then nil else resolveTargetPosition(target)
	local rolloffKey = def.rolloff or "melee"
	local rolloff = SfxConfig.Rolloffs[rolloffKey] or SfxConfig.Rolloffs.melee

	if pos then
		local listenerPos = getListenerPos()
		if listenerPos and (listenerPos - pos).Magnitude > rolloff.max then
			return -- Distance-culled cleanly before allocating voice!
		end
		if not (opts and opts.isLocal == true) and def.bus == "SFX" then
			vol *= SfxConfig.OnlookerVolumeScale
		end
		voice.attachment.WorldPosition = pos
		if sound.Parent ~= voice.attachment then
			sound.Parent = voice.attachment
		end
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = rolloff.min
		sound.RollOffMaxDistance = rolloff.max
	else
		if sfxRoot and sound.Parent ~= sfxRoot then
			sound.Parent = sfxRoot
		end
	end

	playCounter += 1
	voice.playToken = playCounter
	voice.defName = defName
	voice.priority = prio
	voice.startedAt = now
	voice.busyUntil = now + 0.32

	sound.SoundGroup = bus
	if sound.SoundId ~= id then
		sound:Stop()
		sound.SoundId = id
	end
	sound.Volume = math.clamp(vol, 0, 1.5)
	sound.PlaybackSpeed = pitch
	sound.TimePosition = layer.timePosition or 0
	sound:Play()

	local myToken = voice.playToken
	if not sound.IsLoaded then
		-- If triggered during the first ~200ms before async preload finishes, replay cleanly once decoded
		sound.Loaded:Once(function()
			if voice.playToken == myToken and sound.Parent and not sound.IsPlaying then
				sound.TimePosition = layer.timePosition or 0
				sound:Play()
			end
		end)
	end
	task.delay(2.6, function()
		if voice.playToken == myToken then
			voice.defName = ""
			voice.priority = 0
			voice.busyUntil = 0
		end
	end)
end

local function preloadAllSfx()
	if not sfxRoot then
		return
	end
	local cacheFolder = Instance.new("Folder")
	cacheFolder.Name = "PreloadCache"
	cacheFolder.Parent = sfxRoot

	local seen: { [string]: boolean } = {}
	local list: { Instance } = {}
	for _, def in SfxConfig.Defs do
		for _, layer in def.layers do
			for _, id in layer.ids do
				if not seen[id] then
					seen[id] = true
					local s = Instance.new("Sound")
					s.Name = "Cache_" .. tostring(#list + 1)
					s.SoundId = id
					s.Volume = 0
					s.Parent = cacheFolder
					table.insert(list, s)
				end
			end
		end
	end
	if #list > 0 then
		-- Keep cache Sound instances parented in SoundService so Roblox retains decoded audio buffers for instant playback!
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, list)
		end)
	end
end

function SfxController.Start()
	if started then
		return
	end
	started = true

	local oldRoot = SoundService:FindFirstChild("PilgrammedAudioSfx")
	if oldRoot then
		oldRoot:Destroy()
	end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		local oldAtts = terrain:FindFirstChild("PilgrammedSfxAnchors")
		if oldAtts then
			oldAtts:Destroy()
		end
	end

	local root = Instance.new("Folder")
	root.Name = "PilgrammedAudioSfx"
	root.Parent = SoundService
	sfxRoot = root

	local sBus = Instance.new("SoundGroup")
	sBus.Name = "SfxBus"
	sBus.Volume = computeBusGain(SfxConfig.DefaultSfxVolume, false)
	sBus.Parent = root
	sfxBus = sBus

	local uBus = Instance.new("SoundGroup")
	uBus.Name = "UiBus"
	uBus.Volume = computeBusGain(SfxConfig.DefaultUiVolume, false)
	uBus.Parent = root
	uiBus = uBus

	-- Determine pool size from layout/input (16 Touch / 24 PC)
	local isCompactTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local poolSize = if isCompactTouch then SfxConfig.VoicePoolSizeTouch else SfxConfig.VoicePoolSizePC

	local anchorHost: Instance = terrain or workspace
	local attFolder = Instance.new("Folder")
	attFolder.Name = "PilgrammedSfxAnchors"
	attFolder.Parent = anchorHost
	anchorFolder = attFolder

	table.clear(voices)
	for i = 1, poolSize do
		local att = Instance.new("Attachment")
		att.Name = "SfxAtt_" .. tostring(i)
		att.Parent = attFolder

		local s = Instance.new("Sound")
		s.Name = "SfxVoice_" .. tostring(i)
		s.Looped = false
		s.Volume = 0
		s.SoundGroup = sBus
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.Parent = root

		local voice: Voice = {
			sound = s,
			attachment = att,
			defName = "",
			priority = 0,
			startedAt = 0,
			busyUntil = 0,
			playToken = 0,
		}
		s.Ended:Connect(function()
			voice.defName = ""
			voice.priority = 0
			voice.busyUntil = 0
		end)
		table.insert(voices, voice)
	end

	for _, attrName in { "SettingSfxVolume", "SettingUiVolume", "SettingSfxMuted", "SettingUiMuted" } do
		LocalPlayer:GetAttributeChangedSignal(attrName):Connect(syncBusVolumes)
	end
	syncBusVolumes()

	preloadAllSfx()
end

function SfxController.Play(defName: string, target: (BasePart | Vector3)?, opts: PlayOptions?)
	if not started then
		SfxController.Start()
	end
	local def = SfxConfig.Defs[defName]
	if not def then
		return
	end

	local now = os.clock()
	local lastAt = lastPlayedAt[defName] or -math.huge
	if (now - lastAt) < def.cooldown then
		return
	end

	-- Distance early-out before updating cooldown so far-away enemy spam cannot silence nearby sounds!
	if def.bus == "SFX" and not (opts and opts.isLocal == true) then
		local pos = resolveTargetPosition(target)
		if pos then
			local listenerPos = getListenerPos()
			local rKey = def.rolloff or "melee"
			local roll = SfxConfig.Rolloffs[rKey] or SfxConfig.Rolloffs.melee
			if listenerPos and (listenerPos - pos).Magnitude > roll.max then
				return
			end
		end
	end

	if def.choke then
		chokeDef(defName)
	elseif countActiveForDef(defName, now) >= def.maxInstances then
		return
	end
	lastPlayedAt[defName] = now

	-- Brief subtle Music ducking on local Parry / GuardBreak so metallic clang punches cleanly through the mix!
	if opts and opts.isLocal == true and (defName == "ParryClang" or defName == "GuardBreak") then
		ZoneAudioController.DuckMusic(0.62, 0.30)
	end

	for idx, layer in def.layers do
		if layer.delay and layer.delay > 0 then
			local capturedIdx = idx
			local capturedLayer = layer
			task.delay(capturedLayer.delay :: number, function()
				playLayerOnVoice(defName, def, capturedIdx, capturedLayer, target, opts)
			end)
		else
			playLayerOnVoice(defName, def, idx, layer, target, opts)
		end
	end
end

function SfxController.PlayUI(defName: string, opts: PlayOptions?)
	local merged: PlayOptions = {
		volumeMult = if opts then opts.volumeMult else nil,
		pitchMult = if opts then opts.pitchMult else nil,
		priority = if opts then opts.priority else nil,
		isLocal = true,
	}
	SfxController.Play(defName, nil, merged)
end

-- Client-predicted neutral melee contact (instant feel!) with 0.35s echo suppression per targetModel
function SfxController.PlayPredictedHit(targetModel: Model)
	predictedHitUntil[targetModel] = os.clock() + SfxConfig.PredictedHitEchoWindow
	SfxController.Play("HitNormal", nil, { isLocal = true })
end

function SfxController.ConsumePredictedHit(targetModel: Model): boolean
	local untilT = predictedHitUntil[targetModel]
	if untilT and os.clock() < untilT then
		predictedHitUntil[targetModel] = nil
		return true
	end
	return false
end

function SfxController.GetDebugState(): { [string]: any }
	local busy = 0
	local now = os.clock()
	for _, v in voices do
		if v.sound.IsPlaying or now < v.busyUntil then
			busy += 1
		end
	end
	return {
		poolSize = #voices,
		busyVoices = busy,
		sfxBusVol = if sfxBus then sfxBus.Volume else -1,
		uiBusVol = if uiBus then uiBus.Volume else -1,
		rootExists = sfxRoot ~= nil,
	}
end

return SfxController
