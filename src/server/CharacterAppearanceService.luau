--!strict
-- Server-authoritative Character Appearance & Race Applier:
--   - Applies Blotnik's White Tunic Shirt (3146718688) & White Tunic Pants (3146722506)
--   - Applies player-chosen Classic Roblox Face, dual Classic Roblox Hairs (Hair1 + Hair2),
--     Primary/Secondary Hair Colors, Skin Tone, and Starter Race visuals (Human / Undead / Elves)
--   - Fast zero-yield color/race updates when dragging HSV sliders; async ApplyDescription only
--     when Face or Hair asset IDs change, guarded by monotonic applySeq against races
--   - Rate-limited, allowlist-validated AppearanceAction remote (Preview / Confirm / Skip).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppearanceCatalog = require(Shared:WaitForChild("AppearanceCatalog"))
local Net = require(Shared:WaitForChild("Net"))

local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local appearanceAction = Net.GetOrCreateAppearanceActionEvent()

type AppliedCache = {
	character: Model?,
	faceId: number,
	hair1Id: number,
	hair2Id: number,
	seq: number,
	lastReqAt: number,
	reqCount: number,
	reqWindowStart: number,
}

local CharacterAppearanceService = {}
local cacheByPlayer: { [Player]: AppliedCache } = {}

local function getCache(player: Player): AppliedCache
	local c = cacheByPlayer[player]
	if c then
		return c
	end
	local nc: AppliedCache = {
		character = nil,
		faceId = -1,
		hair1Id = -1,
		hair2Id = -1,
		seq = 0,
		lastReqAt = 0,
		reqCount = 0,
		reqWindowStart = 0,
	}
	cacheByPlayer[player] = nc
	return nc
end

local function applySkinColors(character: Model, skin: Color3)
	local bc = character:FindFirstChildOfClass("BodyColors")
	if not bc then
		bc = Instance.new("BodyColors")
		bc.Name = "Body Colors"
		bc.Parent = character
	end
	bc.HeadColor3 = skin
	bc.TorsoColor3 = skin
	bc.LeftArmColor3 = skin
	bc.RightArmColor3 = skin
	bc.LeftLegColor3 = skin
	bc.RightLegColor3 = skin
end

local function tintHairAccessory(acc: Accessory, color: Color3)
	for _, desc in acc:GetDescendants() do
		if desc:IsA("SpecialMesh") then
			desc.TextureId = ""
			desc.VertexColor = Vector3.new(1, 1, 1)
		elseif desc:IsA("MeshPart") then
			desc.TextureID = ""
			desc.Color = color
			desc.Material = Enum.Material.SmoothPlastic
		elseif desc:IsA("BasePart") then
			desc.Color = color
			desc.Material = Enum.Material.SmoothPlastic
		end
	end
end

local function applyHairColors(character: Model, app: AppearanceCatalog.AppearanceData)
	local c1 = AppearanceCatalog.ToColor3(app.hair1Color)
	local c2 = AppearanceCatalog.ToColor3(app.hair2Color)
	local hairAccs: { Accessory } = {}
	for _, ch in character:GetChildren() do
		if ch:IsA("Accessory") then
			table.insert(hairAccs, ch)
		end
	end
	if app.hair1Id > 0 and app.hair2Id > 0 and app.hair1Id ~= app.hair2Id then
		if hairAccs[1] then
			tintHairAccessory(hairAccs[1], c1)
		end
		if hairAccs[2] then
			tintHairAccessory(hairAccs[2], c2)
		end
	elseif app.hair1Id > 0 then
		if hairAccs[1] then
			tintHairAccessory(hairAccs[1], c1)
		end
	elseif app.hair2Id > 0 then
		if hairAccs[1] then
			tintHairAccessory(hairAccs[1], c2)
		end
	end
end

local function applyRaceVisuals(character: Model, app: AppearanceCatalog.AppearanceData)
	local old = character:FindFirstChild("RaceVisuals")
	if old then
		old:Destroy()
	end
	local raceDef = AppearanceCatalog.Races[app.race]
	if not raceDef then
		return
	end
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end

	if raceDef.hasPointedEars then
		local folder = Instance.new("Folder")
		folder.Name = "RaceVisuals"
		folder.Parent = character

		local skin = AppearanceCatalog.ToColor3(app.skinColor)
		for _, side in { -1, 1 } do
			-- Sleek pointed Elven ear built from a tapered WedgePart + inner lobe
			local ear = Instance.new("WedgePart")
			ear.Name = if side == -1 then "ElfEar_L" else "ElfEar_R"
			ear.Size = Vector3.new(0.16, 0.28, 0.62)
			ear.Color = skin
			ear.Material = Enum.Material.SmoothPlastic
			ear.Anchored = false
			ear.CanCollide = false
			ear.CanQuery = false
			ear.CanTouch = false
			ear.Massless = true
			ear.CastShadow = false
			ear.TopSurface = Enum.SurfaceType.Smooth
			ear.BottomSurface = Enum.SurfaceType.Smooth
			ear.Parent = folder

			local yaw = math.rad(if side == -1 then 72 else -72)
			local pitch = math.rad(16)
			local roll = math.rad(if side == -1 then -12 else 12)
			ear.CFrame = head.CFrame
				* CFrame.new(side * 0.64, 0.06, 0.06)
				* CFrame.Angles(pitch, yaw, roll)

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = head
			weld.Part1 = ear
			weld.Parent = ear
		end
	end
end

local function applyToCharacter(player: Player, character: Model, app: AppearanceCatalog.AppearanceData, forceFull: boolean)
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end

	local c = getCache(player)
	local skin = AppearanceCatalog.ToColor3(app.skinColor)

	player:SetAttribute("PlayerRace", app.race)
	player:SetAttribute("NeedsCustomize", not app.customized)
	character:SetAttribute("PlayerRace", app.race)

	local needsAssetReload = forceFull
		or c.character ~= character
		or c.faceId ~= app.faceId
		or c.hair1Id ~= app.hair1Id
		or c.hair2Id ~= app.hair2Id

	if not needsAssetReload then
		-- Instant zero-yield update when dragging HSV color sliders or switching skin/race!
		applySkinColors(character, skin)
		applyHairColors(character, app)
		applyRaceVisuals(character, app)
		return
	end

	c.seq += 1
	local mySeq = c.seq
	c.character = character
	c.faceId = app.faceId
	c.hair1Id = app.hair1Id
	c.hair2Id = app.hair2Id

	local desc = Instance.new("HumanoidDescription")
	desc.Shirt = AppearanceCatalog.StarterShirtId
	desc.Pants = AppearanceCatalog.StarterPantsId
	desc.Face = app.faceId
	desc.HeadColor = skin
	desc.TorsoColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = skin
	desc.RightLegColor = skin

	local hairList: { string } = {}
	if app.hair1Id > 0 then
		table.insert(hairList, tostring(app.hair1Id))
	end
	if app.hair2Id > 0 and app.hair2Id ~= app.hair1Id then
		table.insert(hairList, tostring(app.hair2Id))
	end
	desc.HairAccessory = table.concat(hairList, ",")

	-- Clear non-starter Roblox avatar clutter so player wears Blotnik's Tunic + chosen Classic Hair/Face
	desc.HatAccessory = ""
	desc.FaceAccessory = ""
	desc.NeckAccessory = ""
	desc.BackAccessory = ""
	desc.FrontAccessory = ""
	desc.ShouldersAccessory = ""
	desc.WaistAccessory = ""
	desc.GraphicTShirt = 0

	task.spawn(function()
		local ok = pcall(function()
			hum:ApplyDescription(desc)
		end)
		if c.seq ~= mySeq or not character.Parent or hum.Health <= 0 then
			return
		end
		if not ok then
			-- Graceful fallback if Studio is offline: still apply skin & race visuals cleanly
			applySkinColors(character, skin)
			applyRaceVisuals(character, app)
			return
		end
		applySkinColors(character, skin)
		applyHairColors(character, app)
		applyRaceVisuals(character, app)
	end)
end

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		local hum = character:WaitForChild("Humanoid", 10)
		if not (hum and hum:IsA("Humanoid")) then
			return
		end
		local slot = PlayerDataService.GetActiveSlot(player)
		if slot then
			applyToCharacter(player, character, slot.appearance, true)
		else
			-- Still put Blotnik starter tunic on lobby character before slot selection
			applyToCharacter(player, character, AppearanceCatalog.NewDefault(), true)
		end
	end)
	if player.Character then
		local slot = PlayerDataService.GetActiveSlot(player)
		local app = if slot then slot.appearance else AppearanceCatalog.NewDefault()
		applyToCharacter(player, player.Character, app, true)
	end
end

local started = false

function CharacterAppearanceService.Start()
	if started then
		return
	end
	started = true

	PlayerDataService.RegisterSlotActivated(function(player: Player, slot: PlayerDataService.SaveSlotData)
		slot.appearance = AppearanceCatalog.Sanitize(slot.appearance)
		player:SetAttribute("PlayerRace", slot.appearance.race)
		player:SetAttribute("NeedsCustomize", not slot.appearance.customized)
		if player.Character then
			applyToCharacter(player, player.Character, slot.appearance, true)
		end
	end)

	Players.PlayerAdded:Connect(bindPlayer)
	for _, p in Players:GetPlayers() do
		task.spawn(bindPlayer, p)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		cacheByPlayer[player] = nil
	end)

	appearanceAction.OnServerEvent:Connect(function(player: Player, action: unknown, payload: unknown, ...: unknown)
		if select("#", ...) > 0 or typeof(action) ~= "string" then
			return
		end
		if action ~= "Preview" and action ~= "Confirm" and action ~= "Skip" then
			return
		end

		-- Per-player sliding rate limit (allows smooth preview updates without spam)
		local now = os.clock()
		local c = getCache(player)
		if (now - c.reqWindowStart) > 2.0 then
			c.reqWindowStart = now
			c.reqCount = 0
		end
		c.reqCount += 1
		if c.reqCount > 24 then
			return
		end
		c.lastReqAt = now

		local slot = PlayerDataService.GetActiveSlot(player)
		if not slot then
			return
		end

		if action == "Skip" then
			local cur = AppearanceCatalog.Sanitize(slot.appearance)
			cur.customized = true
			slot.appearance = cur
			player:SetAttribute("NeedsCustomize", false)
			player:SetAttribute("PlayerRace", cur.race)
			if player.Character then
				applyToCharacter(player, player.Character, cur, false)
			end
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
			return
		end

		local sanitized = AppearanceCatalog.Sanitize(payload)
		if action == "Preview" then
			sanitized.customized = slot.appearance.customized
			slot.appearance = sanitized
			if player.Character then
				applyToCharacter(player, player.Character, sanitized, false)
			end
		elseif action == "Confirm" then
			sanitized.customized = true
			slot.appearance = sanitized
			player:SetAttribute("NeedsCustomize", false)
			player:SetAttribute("PlayerRace", sanitized.race)
			if player.Character then
				applyToCharacter(player, player.Character, sanitized, false)
			end
			PlayerDataService.MarkDirty(player)
			PlayerDataService.PushProfileState(player)
		end
	end)
end

return CharacterAppearanceService
