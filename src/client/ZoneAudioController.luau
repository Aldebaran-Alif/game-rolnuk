--!strict
-- Client-Side 2-Layer Zone Music & Ambience Crossfade Controller (pilgrammed-animation-vfx-sfx / pilgrammed-world):
--   - Driven purely by WorldTravelController -> WorldZones.ResolveZone (zero Part.Touched!)
--   - 2 independent SoundGroup buses (`MusicBus` & `AmbienceBus`) synced live with Settings sliders & Mute toggles
--   - Perceptual quadratic volume curve `slider ^ 2` so low settings sound natural (pilgrammed-animation-vfx-sfx)
--   - 2-Deck crossfader per layer (4 reusable Sound instances total, zero Instance.new per zone transition):
--     * Same asset across adjacent zones (e.g. cold_trail -> the_mountain -> mountain_outpost) never restarts;
--       smoothly eases only Volume & PlaybackSpeed!
--     * Different asset crossfades cleanly over 1.75s using TweenService:GetValue Sine easing on an
--       auto-disconnecting Heartbeat loop (zero idle CPU, works even when window is unfocused!).

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ZoneAudioConfig = require(Shared:WaitForChild("ZoneAudioConfig"))

local LocalPlayer = Players.LocalPlayer

type FadeJob = {
	sound: Sound,
	fromVol: number,
	toVol: number,
	fromSpeed: number,
	toSpeed: number,
	duration: number,
	elapsed: number,
	easingDir: Enum.EasingDirection,
	onComplete: (() -> ())?,
}

type DeckPair = {
	layerName: "Music" | "Ambience",
	decks: { Sound },
	activeIdx: number,
	activeSoundId: string,
	pausedPositions: { [string]: number },
}

local ZoneAudioController = {}

local started = false
local currentZoneId = ""
local bossMusicOverride: ZoneAudioConfig.TrackSpec? = nil
local audioRoot: Folder? = nil
local musicBus: SoundGroup? = nil
local ambienceBus: SoundGroup? = nil
local musicPair: DeckPair? = nil
local ambiencePair: DeckPair? = nil
local musicDuckMult = 1.0
local musicDuckToken = 0

local activeFades: { [Sound]: FadeJob } = {}
local fadeConn: RBXScriptConnection? = nil

local function computeBusGain(slider: number, muted: boolean): number
	if muted then
		return 0
	end
	local clamped = math.clamp(slider, 0, 1)
	-- Perceptual quadratic volume curve (pilgrammed-animation-vfx-sfx §3.4)
	return clamped * clamped
end

local function syncBusVolumes()
	local mSlider = (LocalPlayer:GetAttribute("SettingMusicVolume") :: number?) or ZoneAudioConfig.DefaultMusicVolume
	local aSlider = (LocalPlayer:GetAttribute("SettingAmbienceVolume") :: number?) or ZoneAudioConfig.DefaultAmbienceVolume
	local mMuted = LocalPlayer:GetAttribute("SettingMusicMuted") == true
	local aMuted = LocalPlayer:GetAttribute("SettingAmbienceMuted") == true

	if musicBus then
		musicBus.Volume = computeBusGain(mSlider, mMuted) * musicDuckMult
	end
	if ambienceBus then
		ambienceBus.Volume = computeBusGain(aSlider, aMuted)
	end
end

function ZoneAudioController.DuckMusic(mult: number, durationSec: number)
	if not musicBus then
		return
	end
	musicDuckToken += 1
	local myTok = musicDuckToken
	musicDuckMult = math.clamp(mult, 0.25, 1.0)
	syncBusVolumes()
	task.delay(math.clamp(durationSec, 0.1, 1.0), function()
		if musicDuckToken == myTok then
			musicDuckMult = 1.0
			syncBusVolumes()
		end
	end)
end

local function ensureFadeLoop()
	if fadeConn then
		return
	end
	fadeConn = RunService.Heartbeat:Connect(function(dt: number)
		local stepDt = math.min(dt, 0.1)
		local finished: { FadeJob }? = nil
		local anyLeft = false

		for sound, job in activeFades do
			job.elapsed += stepDt
			local alpha = math.clamp(job.elapsed / math.max(0.01, job.duration), 0, 1)
			local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Sine, job.easingDir)
			sound.Volume = job.fromVol + (job.toVol - job.fromVol) * eased
			sound.PlaybackSpeed = job.fromSpeed + (job.toSpeed - job.fromSpeed) * eased

			if alpha >= 1 then
				sound.Volume = job.toVol
				sound.PlaybackSpeed = job.toSpeed
				if not finished then
					finished = {}
				end
				table.insert(finished :: { FadeJob }, job)
			else
				anyLeft = true
			end
		end

		if finished then
			for _, job in finished do
				if activeFades[job.sound] == job then
					activeFades[job.sound] = nil
					if job.onComplete then
						job.onComplete()
					end
				end
			end
		end

		if not anyLeft and next(activeFades) == nil and fadeConn then
			fadeConn:Disconnect()
			fadeConn = nil
		end
	end)
end

local function startFade(
	sound: Sound,
	toVol: number,
	toSpeed: number,
	duration: number,
	easingDir: Enum.EasingDirection,
	onComplete: (() -> ())?
)
	if duration <= 0.01 then
		activeFades[sound] = nil
		sound.Volume = toVol
		sound.PlaybackSpeed = toSpeed
		if onComplete then
			onComplete()
		end
		return
	end
	activeFades[sound] = {
		sound = sound,
		fromVol = sound.Volume,
		toVol = toVol,
		fromSpeed = sound.PlaybackSpeed,
		toSpeed = toSpeed,
		duration = duration,
		elapsed = 0,
		easingDir = easingDir,
		onComplete = onComplete,
	}
	ensureFadeLoop()
end

local function createDeckSound(name: string, bus: SoundGroup, parent: Instance): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = bus
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.Parent = parent
	return s
end

local function createDeckPair(layerName: "Music" | "Ambience", bus: SoundGroup, parent: Instance): DeckPair
	return {
		layerName = layerName,
		decks = {
			createDeckSound(layerName .. "DeckA", bus, parent),
			createDeckSound(layerName .. "DeckB", bus, parent),
		},
		activeIdx = 1,
		activeSoundId = "",
		pausedPositions = {},
	}
end

local function transitionLayer(pair: DeckPair, spec: ZoneAudioConfig.TrackSpec, fadeSeconds: number)
	local targetId = spec.soundId
	local targetVol = math.clamp(spec.volume, 0, 1)
	local targetSpeed = spec.playbackSpeed or 1.0

	-- Case 1: Same sound already playing on active deck -> smoothly adjust Volume & PlaybackSpeed without restarting!
	if pair.activeSoundId == targetId and targetId ~= "" then
		local deck = pair.decks[pair.activeIdx]
		if not deck.IsPlaying then
			deck:Play()
		end
		startFade(deck, targetVol, targetSpeed, fadeSeconds, Enum.EasingDirection.Out, nil)
		return
	end

	-- Case 2: Switching to a different track -> crossfade outgoing deck -> 0 and incoming deck 0 -> targetVol
	local oldIdx = pair.activeIdx
	local newIdx = if oldIdx == 1 then 2 else 1
	local oldDeck = pair.decks[oldIdx]
	local newDeck = pair.decks[newIdx]
	local oldId = pair.activeSoundId

	-- Fade out previous deck cleanly (and pause once silent so returning resumes smoothly!)
	if oldId ~= "" and (oldDeck.IsPlaying or oldDeck.Volume > 0.001) then
		startFade(oldDeck, 0, oldDeck.PlaybackSpeed, fadeSeconds, Enum.EasingDirection.In, function()
			pair.pausedPositions[oldId] = oldDeck.TimePosition
			oldDeck:Pause()
			oldDeck.Volume = 0
		end)
	end

	-- Prepare & fade in new deck
	pair.activeIdx = newIdx
	pair.activeSoundId = targetId

	if targetId == "" then
		activeFades[newDeck] = nil
		newDeck:Stop()
		newDeck.Volume = 0
		return
	end

	if newDeck.SoundId ~= targetId then
		newDeck.SoundId = targetId
	end
	newDeck.PlaybackSpeed = targetSpeed
	newDeck.Volume = 0

	local resumeAt = pair.pausedPositions[targetId]
	if resumeAt and resumeAt > 0 and (newDeck.TimeLength <= 0 or resumeAt < newDeck.TimeLength - 1) then
		newDeck.TimePosition = resumeAt
	elseif pair.layerName == "Ambience" and newDeck.TimeLength > 6 then
		-- Gentle randomized start offset on ambience loops so beds never feel repetitive on re-entry
		newDeck.TimePosition = math.random() * (newDeck.TimeLength * 0.5)
	else
		newDeck.TimePosition = 0
	end

	newDeck:Play()
	startFade(newDeck, targetVol, targetSpeed, fadeSeconds, Enum.EasingDirection.Out, nil)
end

local function preloadUniqueTracks()
	local seen: { [string]: boolean } = {}
	local preloadList: { Instance } = {}
	for _, spec in ZoneAudioConfig.Zones do
		for _, id in { spec.music.soundId, spec.ambience.soundId } do
			if id ~= "" and not seen[id] then
				seen[id] = true
				local tmp = Instance.new("Sound")
				tmp.SoundId = id
				table.insert(preloadList, tmp)
			end
		end
	end
	if #preloadList > 0 then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, preloadList)
			for _, inst in preloadList do
				inst:Destroy()
			end
		end)
	end
end

function ZoneAudioController.Start()
	if started then
		return
	end
	started = true

	-- Clean up any prior client folder (e.g. Studio hot-reload)
	local oldRoot = SoundService:FindFirstChild("PilgrammedZoneAudio")
	if oldRoot then
		oldRoot:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "PilgrammedZoneAudio"
	root.Parent = SoundService
	audioRoot = root

	local mBus = Instance.new("SoundGroup")
	mBus.Name = "MusicBus"
	mBus.Volume = computeBusGain(ZoneAudioConfig.DefaultMusicVolume, false)
	mBus.Parent = root
	musicBus = mBus

	local aBus = Instance.new("SoundGroup")
	aBus.Name = "AmbienceBus"
	aBus.Volume = computeBusGain(ZoneAudioConfig.DefaultAmbienceVolume, false)
	aBus.Parent = root
	ambienceBus = aBus

	musicPair = createDeckPair("Music", mBus, root)
	ambiencePair = createDeckPair("Ambience", aBus, root)

	-- Bind live Settings volume & mute controls (instant, never collides with crossfade easing!)
	for _, attrName in { "SettingMusicVolume", "SettingAmbienceVolume", "SettingMusicMuted", "SettingAmbienceMuted" } do
		LocalPlayer:GetAttributeChangedSignal(attrName):Connect(syncBusVolumes)
	end
	syncBusVolumes()

	preloadUniqueTracks()
end

function ZoneAudioController.SetZone(zoneId: string, isInitial: boolean?)
	if not started then
		ZoneAudioController.Start()
	end
	if zoneId == currentZoneId and not isInitial then
		return
	end
	currentZoneId = zoneId

	local spec = ZoneAudioConfig.GetForZone(zoneId)
	local fadeSec = if isInitial then ZoneAudioConfig.InitialFadeInSeconds else ZoneAudioConfig.CrossfadeSeconds

	if musicPair and not bossMusicOverride then
		transitionLayer(musicPair, spec.music, fadeSec)
	end
	if ambiencePair then
		transitionLayer(ambiencePair, spec.ambience, fadeSec)
	end
end

-- Override zone music cleanly during Boss fights (pass nil to crossfade back to current zone music!)
function ZoneAudioController.SetBossMusicOverride(track: ZoneAudioConfig.TrackSpec?, fadeSeconds: number?)
	if not started then
		ZoneAudioController.Start()
	end
	bossMusicOverride = track
	local fade = fadeSeconds or 0.85
	if musicPair then
		if track then
			transitionLayer(musicPair, track, fade)
		else
			local spec = ZoneAudioConfig.GetForZone(currentZoneId)
			transitionLayer(musicPair, spec.music, fade)
		end
	end
end

function ZoneAudioController.GetDebugState(): { [string]: any }
	local mDeck = if musicPair then musicPair.decks[musicPair.activeIdx] else nil
	local aDeck = if ambiencePair then ambiencePair.decks[ambiencePair.activeIdx] else nil
	return {
		zoneId = currentZoneId,
		musicBusVol = if musicBus then musicBus.Volume else -1,
		ambienceBusVol = if ambienceBus then ambienceBus.Volume else -1,
		musicSoundId = if mDeck then mDeck.SoundId else "",
		musicPlaying = if mDeck then mDeck.IsPlaying else false,
		musicVol = if mDeck then mDeck.Volume else 0,
		ambienceSoundId = if aDeck then aDeck.SoundId else "",
		ambiencePlaying = if aDeck then aDeck.IsPlaying else false,
		ambienceVol = if aDeck then aDeck.Volume else 0,
		rootExists = audioRoot ~= nil,
	}
end

return ZoneAudioController
