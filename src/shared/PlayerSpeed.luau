--!strict
-- Centralized WalkSpeed recompute shared by Server & Client (pilgrammed-combat).
-- Single source of truth across Sprint, Block/Parry, Swing Slowdown, GuardBreak/Hitstun, and Agility BonusWalkSpeed
-- so Humanoid.WalkSpeed can NEVER get stuck slow after Parry/Block/Roll/Swing transitions!

local CombatConfig = require(script.Parent:WaitForChild("CombatConfig"))
local MovementConfig = require(script.Parent:WaitForChild("MovementConfig"))

export type LocalSpeedOverrides = {
	sprinting: boolean?,
	blocking: boolean?,
	swinging: boolean?,
}

local PlayerSpeed = {}

local function getNumberAttr(character: Model?, player: Player?, attrName: string): number
	if character then
		local v = character:GetAttribute(attrName)
		if typeof(v) == "number" then
			return v
		end
	end
	if player then
		local v = player:GetAttribute(attrName)
		if typeof(v) == "number" then
			return v
		end
	end
	return 0
end

function PlayerSpeed.Compute(
	player: Player?,
	character: Model?,
	nowServer: number?,
	overrides: LocalSpeedOverrides?
): number
	local nowT = nowServer or workspace:GetServerTimeNow()
	local bonusWalk = if player then ((player:GetAttribute("BonusWalkSpeed") :: number?) or 0) else 0
	local adminMult = if player then ((player:GetAttribute("AdminSpeedMult") :: number?) or 1) else 1
	adminMult = math.clamp(adminMult, 1, 5)
	local base = math.max(8, (MovementConfig.WalkSpeed + bonusWalk) * adminMult)

	-- Heavyweight Boss Soul trade-off: heavier movement ONLY while holding a weapon or in-combat!
	local heavyActive = (player ~= nil and player:GetAttribute("SoulHeavyweightActive") == true)
		or (character ~= nil and character:GetAttribute("SoulHeavyweightActive") == true)
	if heavyActive then
		local armed = (character ~= nil and ((character:GetAttribute("EquippedWeaponId") :: string?) or "") ~= "")
		local inCombat = (player ~= nil and player:GetAttribute("InCombat") == true)
			or (character ~= nil and character:GetAttribute("InCombat") == true)
		if armed or inCombat then
			local mult = getNumberAttr(character, player, "SoulHeavyWalkMult")
			if mult > 0.1 and mult < 1.0 then
				base = math.max(8, base * mult)
			end
		end
	end

	-- Determine active combat / movement state cleanly
	local blocking: boolean
	if overrides and overrides.blocking ~= nil then
		blocking = overrides.blocking
	else
		blocking = (character ~= nil and character:GetAttribute(CombatConfig.AttrBlocking) == true)
			or (player ~= nil and player:GetAttribute(CombatConfig.AttrBlocking) == true)
	end

	local guardBroken = nowT < getNumberAttr(character, player, CombatConfig.AttrGuardBrokenUntil)
	local hitstunned = nowT < getNumberAttr(character, player, CombatConfig.AttrHitstunUntil)

	local swinging: boolean
	if overrides and overrides.swinging ~= nil then
		swinging = overrides.swinging
	else
		swinging = nowT < getNumberAttr(character, player, CombatConfig.AttrSwingSlowUntil)
	end

	local sprinting: boolean
	if overrides and overrides.sprinting ~= nil then
		sprinting = overrides.sprinting
	else
		sprinting = (character ~= nil and character:GetAttribute(MovementConfig.AttrSprinting) == true)
			or (player ~= nil and player:GetAttribute(MovementConfig.AttrSprinting) == true)
	end

	-- Priority order: Stun/GuardBreak -> Block -> Swing Slowdown -> Sprint -> Normal Walk
	local computed: number
	if guardBroken or hitstunned then
		computed = CombatConfig.StunWalkSpeed
	elseif blocking then
		computed = CombatConfig.BlockWalkSpeed
	elseif swinging then
		computed = math.max(10.5, base * CombatConfig.SwingWalkSpeedMult)
	elseif sprinting then
		computed = base * MovementConfig.SprintMultiplier
	else
		computed = base
	end

	-- Brief cinematic Boss Entrance slow-mo (e.g. 0.28x during ceiling plunge -> instant 100% snap on impact!)
	local slowMo = getNumberAttr(character, player, "BossSlowMoScale")
	if slowMo > 0.05 and slowMo < 1.0 then
		computed = math.max(2.5, computed * slowMo)
	end
	return computed
end

function PlayerSpeed.Apply(
	player: Player?,
	character: Model?,
	humanoid: Humanoid?,
	overrides: LocalSpeedOverrides?
): number
	if not (humanoid and humanoid.Health > 0) then
		return MovementConfig.WalkSpeed
	end
	local target = PlayerSpeed.Compute(player, character, workspace:GetServerTimeNow(), overrides)
	if math.abs(humanoid.WalkSpeed - target) > 0.01 then
		humanoid.WalkSpeed = target
	end
	return target
end

return PlayerSpeed
