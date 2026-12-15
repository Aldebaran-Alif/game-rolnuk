--!strict
-- Server-Authoritative Interactive Prairie Bushes System (pilgrammed-world, pilgrammed-economy-crafting, pilgrammed-enemies-ai):
--   - Scatters R6-matched stylized Prairie Bushes organically around perimeter tree groves & meadow edges:
--       1. Berry Bushes (Red Berry & Blue Berry): server-validated ProximityPrompt harvest yielding
--          Red Berries (+15 HP / 5G) or Blue Berries (+20 MP, +8 HP / 6G), toggled cleanly via
--          Transparency & Prompt.Enabled (zero Destroy/Clone churn) with 35-50s timestamp regrowth!
--       2. Hidden Mossbud Ambush Bushes (CollectionService tag "AmbushBush"): subtle visual tell
--          (tiny crimson Mossbud flower peeking from crown + client periodic leaf rustle), plus
--          decoy Red Berries prompt; triggers dramatic leaf burst + Mossbud leaping out on either
--          close proximity (<= 9.0 studs) OR player pick attempt!
--       3. Decorative Lush Prairie Bushes framing groves & boulders.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local WorldZones = require(Shared:WaitForChild("WorldZones"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local PrairieTerrainBuilder = require(script.Parent:WaitForChild("PrairieTerrainBuilder"))
local ThiefService = require(script.Parent:WaitForChild("ThiefService"))
local WorldFolder = script.Parent:WaitForChild("World")
local StylizedFoliageBuilder = require(WorldFolder:WaitForChild("StylizedFoliageBuilder"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()
local rewardNotify = Net.GetOrCreateRewardNotifyEvent()

type BushRole = "Decorative" | "RedBerry" | "BlueBerry" | "MossbudAmbush"

type BushNode = {
	id: number,
	role: BushRole,
	pos: Vector3,
	model: Model,
	primary: BasePart,
	berryParts: { BasePart },
	tellFlowerPart: BasePart?,
	prompt: ProximityPrompt?,
	available: boolean,
	regrowAt: number,
	ambushActive: boolean,
}

type BushSpec = {
	x: number,
	z: number,
	role: BushRole,
	scale: number?,
}

local BushGatheringService = {}

local bushesFolder: Folder? = nil
local nodes: { BushNode } = {}
local lastPickAt: { [Player]: number } = {}
local rng = Random.new(202619)

local PICK_RATE_LIMIT = 0.45
local MAX_PICK_DIST = 12.5
local BERRY_REGROW_MIN = 35.0
local BERRY_REGROW_MAX = 50.0
local AMBUSH_PROX_RANGE = 9.0
local AMBUSH_REARM_KILLED_MIN = 48.0
local AMBUSH_REARM_KILLED_MAX = 66.0
local AMBUSH_REARM_RETURNED = 12.0

-- Curated Prairie Bush placements nestled around the 10-12 perimeter tree groves & meadow fringes
-- (keeps trails, camps, and central combat plains completely clear!)
local CURATED_BUSHES: { BushSpec } = {
	-- Grove 1 & 2 (Near Bridge East Entrance — great early discovery of Red/Blue Berries!)
	{ x = 90, z = -30, role = "RedBerry", scale = 1.08 },
	{ x = 104, z = -44, role = "Decorative", scale = 0.96 },
	{ x = 86, z = -66, role = "BlueBerry", scale = 1.04 },
	{ x = 90, z = 36, role = "RedBerry", scale = 1.06 },
	{ x = 106, z = 62, role = "Decorative", scale = 0.94 },
	{ x = 96, z = 86, role = "BlueBerry", scale = 1.08 },
	-- Grove 3 (Northwest Watchtower Hill Fringe + 1 Ambush Bush!)
	{ x = 120, z = -122, role = "RedBerry", scale = 1.05 },
	{ x = 108, z = -142, role = "Decorative", scale = 0.95 },
	{ x = 158, z = -164, role = "MossbudAmbush", scale = 1.12 },
	{ x = 126, z = -188, role = "BlueBerry", scale = 1.02 },
	-- Grove 4 (Northern Sea Bluff Groves + 1 Ambush Bush!)
	{ x = 124, z = -268, role = "RedBerry", scale = 1.10 },
	{ x = 146, z = -286, role = "Decorative", scale = 1.02 },
	{ x = 222, z = -278, role = "BlueBerry", scale = 1.08 },
	{ x = 256, z = -296, role = "MossbudAmbush", scale = 1.10 },
	{ x = 270, z = -306, role = "Decorative", scale = 0.92 },
	-- Grove 5 (Bandit Mine Ridge Fringe + 1 Ambush Bush!)
	{ x = 238, z = -124, role = "RedBerry", scale = 1.08 },
	{ x = 262, z = -114, role = "Decorative", scale = 0.98 },
	{ x = 236, z = -204, role = "MossbudAmbush", scale = 1.12 },
	{ x = 258, z = -232, role = "BlueBerry", scale = 1.04 },
	-- Grove 6 (Eastern Forest Foothill Border North & South of Stairs + 1 Ambush Bush!)
	{ x = 250, z = -46, role = "BlueBerry", scale = 1.06 },
	{ x = 274, z = -58, role = "Decorative", scale = 1.00 },
	{ x = 276, z = -82, role = "RedBerry", scale = 1.04 },
	{ x = 256, z = 44, role = "RedBerry", scale = 1.10 },
	{ x = 278, z = 54, role = "Decorative", scale = 0.96 },
	{ x = 266, z = 84, role = "MossbudAmbush", scale = 1.12 },
	{ x = 276, z = 116, role = "BlueBerry", scale = 1.05 },
	{ x = 282, z = 138, role = "Decorative", scale = 0.92 },
	-- Grove 7 (Vista Arch Shoulder + Mid-South Meadow Fringe)
	{ x = 142, z = 108, role = "RedBerry", scale = 1.06 },
	{ x = 128, z = 128, role = "Decorative", scale = 0.94 },
	{ x = 158, z = 144, role = "MossbudAmbush", scale = 1.10 },
	-- Grove 8 (Southwest Coastal Meadow Grove)
	{ x = 94, z = 172, role = "BlueBerry", scale = 1.08 },
	{ x = 112, z = 192, role = "Decorative", scale = 1.00 },
	{ x = 98, z = 228, role = "RedBerry", scale = 1.04 },
	{ x = 112, z = 246, role = "Decorative", scale = 0.92 },
	-- Grove 9 (South Bandit Outpost Woodland Fringe + 1 Ambush Bush!)
	{ x = 266, z = 200, role = "RedBerry", scale = 1.08 },
	{ x = 280, z = 224, role = "Decorative", scale = 0.96 },
	{ x = 268, z = 266, role = "BlueBerry", scale = 1.06 },
	{ x = 252, z = 290, role = "MossbudAmbush", scale = 1.12 },
	-- Grove 10 (Far Southern Sea-Breeze Coastal Groves)
	{ x = 108, z = 304, role = "RedBerry", scale = 1.04 },
	{ x = 94, z = 326, role = "Decorative", scale = 0.95 },
	{ x = 224, z = 330, role = "BlueBerry", scale = 1.08 },
	{ x = 208, z = 348, role = "Decorative", scale = 0.96 },
	-- Grove 11 & 12 (New Mid-North & Mid-South Prairie Copses — extra Berry & Ambush Bushes!)
	{ x = 156, z = -82, role = "RedBerry", scale = 1.06 },
	{ x = 186, z = -232, role = "MossbudAmbush", scale = 1.12 },
	{ x = 204, z = -250, role = "BlueBerry", scale = 1.04 },
	{ x = 144, z = 44, role = "Decorative", scale = 0.96 },
	{ x = 232, z = 104, role = "RedBerry", scale = 1.08 },
	{ x = 174, z = 194, role = "BlueBerry", scale = 1.06 },
	{ x = 160, z = 202, role = "Decorative", scale = 0.94 },
	{ x = 148, z = 268, role = "MossbudAmbush", scale = 1.10 },
	{ x = 168, z = 286, role = "RedBerry", scale = 1.04 },
	{ x = 146, z = 318, role = "Decorative", scale = 0.98 },
}

local function setBushVisualAvailable(node: BushNode, available: boolean)
	node.available = available
	for _, b in node.berryParts do
		b.Transparency = if available then 0 else 1
	end
	if node.tellFlowerPart then
		node.tellFlowerPart.Transparency = if available then 0 else 1
		local core = node.model:FindFirstChild("MossbudTellCore")
		if core and core:IsA("BasePart") then
			core.Transparency = if available then 0 else 1
		end
	end
	if node.prompt then
		node.prompt.Enabled = available
	end
	node.model:SetAttribute("BushAvailable", available)
	if node.role == "MossbudAmbush" then
		node.model:SetAttribute("AmbushArmed", available)
	end
end

local function triggerBushAmbush(node: BushNode, target: Player?)
	if node.role ~= "MossbudAmbush" or not node.available or node.ambushActive then
		return
	end
	node.ambushActive = true
	setBushVisualAvailable(node, false)

	-- Dramatic burst of flying leaves + rustle sound across clients!
	-- (Ambush alert feedback is handled cleanly via "AmbushAlert" ink '!' BillboardGui + SFX in ThiefService -> EnemyClient!)
	combatFeedback:FireAllClients("BushAmbush", node.model, node.pos + Vector3.new(0, 1.8, 0), 0)

	local spawned = ThiefService.TriggerBushMossbudAmbush(node.pos, target, function(killed: boolean)
		node.ambushActive = false
		local delaySec = if killed
			then rng:NextNumber(AMBUSH_REARM_KILLED_MIN, AMBUSH_REARM_KILLED_MAX)
			else AMBUSH_REARM_RETURNED
		node.regrowAt = os.clock() + delaySec
	end)
	if not spawned then
		node.ambushActive = false
		node.regrowAt = os.clock() + 15.0
	end
end

local function onPromptTriggered(node: BushNode, player: Player)
	local now = os.clock()
	if now - (lastPickAt[player] or -math.huge) < PICK_RATE_LIMIT then
		return
	end
	lastPickAt[player] = now

	if not node.available then
		return
	end

	-- Validate player alive & within server-authoritative distance of the bush
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if hum then hum.RootPart else nil
	if not (char and hum and hrp) or hum.Health <= 0 then
		return
	end
	if (hrp.Position - node.pos).Magnitude > MAX_PICK_DIST then
		return
	end

	-- Hidden Mossbud Bush -> SURPRISE AMBUSH when trying to pick the decoy berries!
	if node.role == "MossbudAmbush" then
		triggerBushAmbush(node, player)
		return
	end

	-- Berry Bush harvest (synchronous zero-yield commit!)
	if not PlayerDataService.CanMutate(player) then
		return
	end
	local slot = PlayerDataService.GetActiveSlot(player)
	if not slot then
		return
	end

	setBushVisualAvailable(node, false)
	node.regrowAt = now + rng:NextNumber(BERRY_REGROW_MIN, BERRY_REGROW_MAX)

	local qty = rng:NextInteger(2, 3)
	if node.role == "RedBerry" then
		slot.materials.red_berry += qty
		player:SetAttribute("Mat_RedBerry", slot.materials.red_berry)
		combatFeedback:FireAllClients("BushHarvest", node.model, node.pos + Vector3.new(0, 1.6, 0), 1)
		rewardNotify:FireClient(player, "Quest", {
			text = string.format("+%d Red Berry (Total: %d — Eat in Bag for +15 HP)", qty, slot.materials.red_berry),
		})
	elseif node.role == "BlueBerry" then
		slot.materials.blue_berry += qty
		player:SetAttribute("Mat_BlueBerry", slot.materials.blue_berry)
		combatFeedback:FireAllClients("BushHarvest", node.model, node.pos + Vector3.new(0, 1.6, 0), 2)
		rewardNotify:FireClient(player, "Quest", {
			text = string.format("+%d Blue Berry (Total: %d — Eat in Bag for +20 MP)", qty, slot.materials.blue_berry),
		})
	end

	PlayerDataService.MarkDirty(player)
	PlayerDataService.PushProfileState(player)
end

local started = false

function BushGatheringService.Start()
	if started then
		return
	end
	started = true

	local world = workspace:FindFirstChild("HavenbrookWorld")
	if not world then
		return
	end

	local old = world:FindFirstChild("09_PrairieBushes")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "09_PrairieBushes"
	folder.Parent = world
	bushesFolder = folder

	local nextId = 1
	for _, spec in CURATED_BUSHES do
		if PrairieTerrainBuilder.IsOnPrairieTrail(spec.x, spec.z) then
			continue
		end
		local gy = PrairieTerrainBuilder.SampleWalkableGround(spec.x, spec.z)
		if not gy or gy < 3.0 or gy > 22.0 then
			continue
		end

		local pos = Vector3.new(spec.x, gy, spec.z)
		local yaw = rng:NextNumber(0, math.pi * 2)
		local scale = spec.scale or rng:NextNumber(0.88, 1.14)
		local berryKind: "None" | "Red" | "Blue" = if spec.role == "RedBerry" or spec.role == "MossbudAmbush"
			then "Red"
			elseif spec.role == "BlueBerry" then "Blue"
			else "None"
		local withTell = (spec.role == "MossbudAmbush")

		local built = StylizedFoliageBuilder.BuildStylizedBush(
			folder,
			string.format("PrairieBush_%s_%d", spec.role, nextId),
			pos,
			scale,
			yaw,
			nextId * 7 + 3,
			berryKind,
			withTell
		)

		local prompt: ProximityPrompt? = nil
		if spec.role ~= "Decorative" then
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "PickBerryPrompt"
			pr.ObjectText = if spec.role == "BlueBerry" then "Blue Berry Bush" else "Red Berry Bush"
			pr.ActionText = if spec.role == "BlueBerry" then "Pick Blue Berries" else "Pick Red Berries"
			pr.HoldDuration = 0.35
			pr.MaxActivationDistance = 9.0
			pr.RequiresLineOfSight = false
			pr.Parent = built.primary
			prompt = pr
		end

		local node: BushNode = {
			id = nextId,
			role = spec.role,
			pos = pos,
			model = built.model,
			primary = built.primary,
			berryParts = built.berryParts,
			tellFlowerPart = built.tellFlowerPart,
			prompt = prompt,
			available = true,
			regrowAt = 0,
			ambushActive = false,
		}
		built.model:SetAttribute("BushRole", spec.role)
		built.model:SetAttribute("BushAvailable", true)
		if spec.role == "MossbudAmbush" then
			built.model:SetAttribute("AmbushArmed", true)
			CollectionService:AddTag(built.model, "AmbushBush")
		end

		if prompt then
			prompt.Triggered:Connect(function(plr: Player)
				onPromptTriggered(node, plr)
			end)
		end

		table.insert(nodes, node)
		nextId += 1
	end

	Players.PlayerRemoving:Connect(function(p: Player)
		lastPickAt[p] = nil
	end)

	-- Shared lightweight Heartbeat (staggered ~5.5 Hz): regrows picked berries & detects players walking past Ambush Bushes!
	local nextTick = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextTick then
			return
		end
		nextTick = now + 0.18

		-- Gather active alive non-safe player positions once per tick
		local playerRoots: { { player: Player, pos: Vector3 } } = {}
		for _, p in Players:GetPlayers() do
			local ch = p.Character
			local hum = if ch then ch:FindFirstChildOfClass("Humanoid") else nil
			local hrp = if hum then hum.RootPart else nil
			if hum and hum.Health > 0 and hrp and not WorldZones.IsSafePosition(hrp.Position) then
				table.insert(playerRoots, { player = p, pos = hrp.Position })
			end
		end

		for _, node in nodes do
			if not node.available and not node.ambushActive and node.regrowAt > 0 and now >= node.regrowAt then
				node.regrowAt = 0
				setBushVisualAvailable(node, true)
			elseif node.role == "MossbudAmbush" and node.available and not node.ambushActive then
				for _, pr in playerRoots do
					if (pr.pos - node.pos).Magnitude <= AMBUSH_PROX_RANGE then
						triggerBushAmbush(node, pr.player)
						break
					end
				end
			end
		end
	end)
end

return BushGatheringService
