--!strict
-- Server-authoritative World Travel, Zone Tracking, Bed Spawn, and Mirror Fast Travel.
-- Persists Bed Spawn & Unlocked Mirrors inside PlayerDataService active save slot.
-- Spawns brand-new players inside the Starter Cave (Echoing Grotto) in front of Elder-ton;
-- once tutorial is Done/Skipped, spawns at Bed or Havenbrook Village!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local worldTravel = Net.GetOrCreateWorldTravelEvent()

type TravelRuntime = {
	currentZoneId: string,
	lastActionAt: number,
}

local WorldTravelService = {}
local runtimeByPlayer: { [Player]: TravelRuntime } = {}

local function getRuntime(player: Player): TravelRuntime
	local r = runtimeByPlayer[player]
	if r then
		return r
	end
	local nr: TravelRuntime = {
		currentZoneId = WorldZones.DefaultZone.id,
		lastActionAt = -math.huge,
	}
	runtimeByPlayer[player] = nr
	return nr
end

local function syncTravelAttrs(player: Player, slot: PlayerDataService.SaveSlotData)
	player:SetAttribute("SpawnBedId", slot.spawnBedId or "")
	for id in WorldZones.Mirrors do
		player:SetAttribute("MirrorUnlocked_" .. id, slot.unlockedMirrors[id] == true)
	end
end

function WorldTravelService.SafeWarpCharacter(player: Player, destCF: CFrame, sendFlash: boolean)
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if hum then hum.RootPart else nil
	if not (char and hum and hrp) or hum.Health <= 0 then
		return
	end
	pcall(function()
		player:RequestStreamAroundAsync(destCF.Position, 5)
	end)
	player:SetAttribute("ServerTeleported", true)
	char:PivotTo(destCF)
	hrp.AssemblyLinearVelocity = Vector3.zero
	local z = WorldZones.ResolveZone(destCF.Position, nil)
	local rt = getRuntime(player)
	rt.currentZoneId = z.id
	player:SetAttribute("CurrentZoneId", z.id)
	if sendFlash then
		worldTravel:FireClient(player, "WarpFlash", z.id)
	end
end

local function resolveSpawnCFrame(slot: PlayerDataService.SaveSlotData?): CFrame
	if not slot or slot.tutorialState ~= "Done" then
		return WorldZones.CaveSpawnCFrame
	end
	if slot.spawnBedId then
		local bed = WorldZones.Beds[slot.spawnBedId]
		if bed then
			return bed.spawnCFrame
		end
	end
	return WorldZones.DefaultSpawnCFrame
end

local function handleBedInteract(player: Player, bedId: string)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	local bed = WorldZones.Beds[bedId]
	if not (slot and bed) then
		return
	end
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not (hrp and hrp:IsA("BasePart")) then
		return
	end
	if (hrp.Position - bed.interactPos).Magnitude > 18 then
		return
	end

	if slot.spawnBedId == bedId then
		slot.spawnBedId = nil
		worldTravel:FireClient(player, "Toast", "Spawn point removed.", Color3.fromRGB(220, 224, 232))
	else
		slot.spawnBedId = bedId
		worldTravel:FireClient(player, "Toast", "Spawn point set at " .. bed.displayName .. "!", Color3.fromRGB(255, 224, 122))
	end
	syncTravelAttrs(player, slot)
	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
end

local function handleMirrorInteract(player: Player, mirrorId: string)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	local mirror = WorldZones.Mirrors[mirrorId]
	if not (slot and mirror) then
		return
	end
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if hum then hum.RootPart else nil
	if not (char and hum and hrp) or hum.Health <= 0 then
		return
	end
	if (hrp.Position - mirror.interactPos).Magnitude > 18 then
		return
	end

	if not slot.unlockedMirrors[mirrorId] then
		slot.unlockedMirrors[mirrorId] = true
		syncTravelAttrs(player, slot)
		PlayerDataService.MarkDirty(player)
		PlayerDataService.PushProfileState(player)
		worldTravel:FireClient(player, "Toast", "Mirror unlocked: " .. mirror.displayName .. "!", Color3.fromRGB(168, 236, 255))
	end

	local unlockedList: { string } = {}
	for id in WorldZones.Mirrors do
		if slot.unlockedMirrors[id] then
			table.insert(unlockedList, id)
		end
	end
	worldTravel:FireClient(player, "OpenMirrorMenu", mirrorId, unlockedList)
end

function WorldTravelService.BindBedPrompt(bedId: string, prompt: ProximityPrompt)
	prompt.Triggered:Connect(function(player: Player)
		local rt = getRuntime(player)
		local now = os.clock()
		if (now - rt.lastActionAt) < 0.9 then
			return
		end
		rt.lastActionAt = now
		handleBedInteract(player, bedId)
	end)
end

function WorldTravelService.BindMirrorPrompt(mirrorId: string, prompt: ProximityPrompt)
	prompt.Triggered:Connect(function(player: Player)
		local rt = getRuntime(player)
		local now = os.clock()
		if (now - rt.lastActionAt) < 0.9 then
			return
		end
		rt.lastActionAt = now
		handleMirrorInteract(player, mirrorId)
	end)
end

local started = false

function WorldTravelService.Start()
	if started then
		return
	end
	started = true

	-- Whenever a player clicks PLAY! on a Save Slot -> sync & place them in Cave (new) or Village/Bed (returning)!
	PlayerDataService.RegisterSlotActivated(function(player: Player, slot: PlayerDataService.SaveSlotData)
		syncTravelAttrs(player, slot)
		local destCF = resolveSpawnCFrame(slot)
		if player.Character then
			WorldTravelService.SafeWarpCharacter(player, destCF, false)
		end
	end)

	local function setupPlayer(player: Player)
		getRuntime(player)
		player.CharacterAdded:Connect(function(char: Model)
			local hrp = char:WaitForChild("HumanoidRootPart", 8)
			if not hrp then
				return
			end
			task.defer(function()
				if not (player.Parent and char.Parent) then
					return
				end
				local slot = PlayerDataService.GetActiveSlot(player)
				local destCF = resolveSpawnCFrame(slot)
				WorldTravelService.SafeWarpCharacter(player, destCF, false)
			end)
		end)
	end

	Players.PlayerAdded:Connect(setupPlayer)
	for _, p in Players:GetPlayers() do
		setupPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(p: Player)
		runtimeByPlayer[p] = nil
	end)

	worldTravel.OnServerEvent:Connect(function(player: Player, action: unknown, sourceMirrorId: unknown, targetMirrorId: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		local rt = getRuntime(player)
		local now = os.clock()
		if (now - rt.lastActionAt) < 1.2 then
			return
		end
		rt.lastActionAt = now

		if action == "WarpMirror" then
			if not PlayerDataService.CanMutate(player) then
				return
			end
			local slot = PlayerDataService.GetActiveSlot(player)
			if not slot or typeof(sourceMirrorId) ~= "string" or typeof(targetMirrorId) ~= "string" then
				return
			end
			local src = WorldZones.Mirrors[sourceMirrorId]
			local dst = WorldZones.Mirrors[targetMirrorId]
			if not (src and dst) then
				return
			end
			if not slot.unlockedMirrors[sourceMirrorId] or not slot.unlockedMirrors[targetMirrorId] then
				return
			end
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			local hrp = if hum then hum.RootPart else nil
			if not (char and hum and hrp) or hum.Health <= 0 then
				return
			end
			if (hrp.Position - src.interactPos).Magnitude > 20 then
				return
			end
			local zNow = WorldZones.ResolveZone(hrp.Position, rt.currentZoneId)
			if not zNow.allowMirror then
				worldTravel:FireClient(player, "Toast", "Mirrors do not respond here.", Color3.fromRGB(255, 130, 110))
				return
			end
			WorldTravelService.SafeWarpCharacter(player, dst.warpCFrame, true)
		end
	end)

	-- 4 Hz data-driven Zone Detection (zero Part.Touched)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		for _, player in Players:GetPlayers() do
			local rt = runtimeByPlayer[player]
			local char = player.Character
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if rt and hrp and hrp:IsA("BasePart") then
				local z = WorldZones.ResolveZone(hrp.Position, rt.currentZoneId)
				if z.id ~= rt.currentZoneId then
					rt.currentZoneId = z.id
					player:SetAttribute("CurrentZoneId", z.id)
				end
			end
		end
	end)
end

return WorldTravelService
