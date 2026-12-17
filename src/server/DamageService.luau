--!strict
-- Server-authoritative DamageService (single damage entrypoint per Combat Systems Architecture).
-- Taken-side resolution order:
--   1. Roll / Side Dash / Dive i-frames -> Dodged (0 dmg)
--   2. Perfect Parry window (F) -> Parried (0 dmg, instant parry reset; Small/Medium recoil/stagger by Poise/Heavy, Big = Unstoppable!)
--   3. Held Block (F) -> Blocked (25% dmg on light) or GuardBroken (50% dmg + recoil on heavy)
--   4. Normal Hit -> applies Stagger punish multiplier (1.25x), damage, knockback, and Hit feedback.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local EnemyConfig = require(Shared:WaitForChild("EnemyConfig"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local Net = require(Shared:WaitForChild("Net"))
local PlayerSpeed = require(Shared:WaitForChild("PlayerSpeed"))

local combatFeedback = Net.GetOrCreateCombatFeedbackEvent()

export type DamageOutcome = "Hit" | "Dodged" | "Parried" | "Blocked" | "GuardBroken" | "Ignored"

type StaggerHandler = (targetModel: Model, duration: number, fromPos: Vector3?, isHeavyAttack: boolean?) -> ()
type ParryResetHandler = (player: Player) -> ()
type DamageDealtHandler = (targetModel: Model, sourceModel: Model?, amount: number, isHeavy: boolean?, allowHitstun: boolean?) -> ()
type PlayerHitHandler = (player: Player, sourceModel: Model?, isHeavy: boolean?, allowHitstun: boolean?) -> ()

local DamageService = {}
local staggerHandlers: { StaggerHandler } = {}
local parryResetHandlers: { ParryResetHandler } = {}
local damageDealtHandlers: { DamageDealtHandler } = {}
local playerHitHandlers: { PlayerHitHandler } = {}

function DamageService.RegisterStaggerHandler(fn: StaggerHandler)
	table.insert(staggerHandlers, fn)
end

function DamageService.RegisterParryResetHandler(fn: ParryResetHandler)
	table.insert(parryResetHandlers, fn)
end

function DamageService.RegisterDamageDealtHandler(fn: DamageDealtHandler)
	table.insert(damageDealtHandlers, fn)
end

function DamageService.RegisterPlayerHitHandler(fn: PlayerHitHandler)
	table.insert(playerHitHandlers, fn)
end

local function getNumberAttr(targetModel: Model, targetPlayer: Player?, attrName: string): number
	local best = (targetModel:GetAttribute(attrName) :: number?) or 0
	if targetPlayer then
		local pv = (targetPlayer:GetAttribute(attrName) :: number?) or 0
		if pv > best then
			best = pv
		end
	end
	return best
end

local function computeFlatKnockbackDir(root: BasePart, sourceModel: Model?, knockbackDir: Vector3?): Vector3
	if knockbackDir and knockbackDir.Magnitude > 1e-4 then
		local flat = Vector3.new(knockbackDir.X, 0, knockbackDir.Z)
		if flat.Magnitude > 1e-4 then
			return flat.Unit
		end
	elseif sourceModel then
		local srcHrp = sourceModel:FindFirstChild("HumanoidRootPart")
		if srcHrp and srcHrp:IsA("BasePart") then
			local diff = Vector3.new(root.Position.X - srcHrp.Position.X, 0, root.Position.Z - srcHrp.Position.Z)
			if diff.Magnitude > 1e-4 then
				return diff.Unit
			end
		end
	end
	return Vector3.zero
end

function DamageService.ApplyDamage(
	targetModel: Model,
	amount: number,
	sourceModel: Model?,
	knockbackDir: Vector3?,
	knockbackPower: number?,
	isHeavy: boolean?,
	critKind: string?,
	allowHitstun: boolean?,
	unparryable: boolean?,
	blockable: boolean?
): DamageOutcome
	-- Validate finite positive damage
	if typeof(amount) ~= "number" or amount ~= amount or amount <= 0 or amount >= math.huge then
		return "Ignored"
	end

	local hum = targetModel:FindFirstChildOfClass("Humanoid")
	local hrpInst = targetModel:FindFirstChild("HumanoidRootPart")
	local root = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
	if not (hum and root) or hum.Health <= 0 then
		return "Ignored"
	end

	local targetPlayer = Players:GetPlayerFromCharacter(targetModel)
	if targetPlayer and targetPlayer:GetAttribute("AdminGodMode") == true then
		return "Ignored"
	end
	local heavy = (isHeavy == true)
	local isUnparryable = (unparryable == true)
	local isBlockable = (blockable == true)
	local canHitstun = (allowHitstun ~= false)
	local now = workspace:GetServerTimeNow()
	local kbDir = computeFlatKnockbackDir(root, sourceModel, knockbackDir)
	local kbPower = if knockbackPower and knockbackPower > 0 then knockbackPower else 0
	if targetPlayer and kbPower > 0 then
		-- Heavyweight Soul & knockback resistance cleanly dampens incoming knockback on players!
		local kbRes = math.clamp(getNumberAttr(targetModel, targetPlayer, "SoulKnockbackResist"), 0, 0.90)
		kbPower *= (1 - kbRes)
	end

	-- 1. Check Roll / Side Dash / Dive server-authoritative i-frames
	--    NOTE: If player actively timed a fresh Parry (F) during post-parry i-frames (e.g. Boss Multi-Parry Spin!),
	--    let the active Parry window win so consecutive parries register as "Parried" instead of "Dodged"!
	local invulnUntil = getNumberAttr(targetModel, targetPlayer, MovementConfig.AttrInvulnerableUntil)
	local parryUntil = getNumberAttr(targetModel, targetPlayer, CombatConfig.AttrParryUntil)
	local parryBonus = getNumberAttr(targetModel, targetPlayer, "StatParryBonus")
	local hasActiveParry = (not isUnparryable)
		and parryUntil > 0
		and now <= parryUntil + CombatConfig.ParryGraceSeconds + parryBonus
	if (not hasActiveParry) and now <= invulnUntil + EnemyConfig.IFrameGraceSeconds then
		combatFeedback:FireAllClients("Dodge", targetModel, sourceModel, math.floor(amount + 0.5), heavy)
		return "Dodged"
	end

	-- 2. Check Perfect Parry timing window (Pilgrammed F parry -> 0 damage + staggers enemy!)
	--    Unparryable attacks pierce straight through Parry (player must Roll/Dive with i-frames!).
	if isUnparryable then
		-- Clear any active parry window so the unparryable blow cleanly pierces through Parry
		if parryUntil > 0 then
			targetModel:SetAttribute(CombatConfig.AttrParryUntil, 0)
			if targetPlayer then
				targetPlayer:SetAttribute(CombatConfig.AttrParryUntil, 0)
			end
		end
	elseif hasActiveParry then
		-- Consume parry window, release block state cleanly, grant brief post-parry protection, and reset parry cooldown immediately
		targetModel:SetAttribute(CombatConfig.AttrBlocking, false)
		targetModel:SetAttribute(CombatConfig.AttrParryUntil, 0)
		local postInvuln = math.max(invulnUntil, now + CombatConfig.ParryPostIFrames)
		targetModel:SetAttribute(MovementConfig.AttrInvulnerableUntil, postInvuln)
		if targetPlayer then
			targetPlayer:SetAttribute(CombatConfig.AttrBlocking, false)
			targetPlayer:SetAttribute(CombatConfig.AttrParryUntil, 0)
			targetPlayer:SetAttribute(MovementConfig.AttrInvulnerableUntil, postInvuln)
			PlayerSpeed.Apply(targetPlayer, targetModel, hum)
			for _, fn in parryResetHandlers do
				fn(targetPlayer)
			end
		end

		-- Resolve enemy Parry reaction by sizeClass:
		--   Big (Living Rock / Stone Golem): Unstoppable! Player still gets 0 dmg + parry reset + VFX/SFX,
		--     but Big enemies NEVER stop their attack, NEVER reset their combo, and NEVER stagger!
		--   Small / Medium: Basic Attack -> brief Parry Recoil + combo reset + Poise drain; Heavy or Poise 0 -> full Staggered!
		if sourceModel and sourceModel.Parent and sourceModel:GetAttribute("EnemySizeClass") ~= "Big" then
			local customDur = sourceModel:GetAttribute("EnemyStaggerDuration")
			local staggerDur = if typeof(customDur) == "number" and customDur > 0.3
				then customDur
				else CombatConfig.ParryStaggerDuration
			for _, fn in staggerHandlers do
				fn(sourceModel, staggerDur, root.Position, heavy)
			end
		end

		combatFeedback:FireAllClients("Parry", targetModel, sourceModel, math.floor(amount + 0.5), kbDir, 0, heavy)
		return "Parried"
	end

	-- 3. Check Held Block (reduces light damage; breaks guard on Heavy attacks)
	local isBlocking = targetModel:GetAttribute(CombatConfig.AttrBlocking) == true
		or (targetPlayer ~= nil and targetPlayer:GetAttribute(CombatConfig.AttrBlocking) == true)
	if isBlocking then
		-- Blockable Unparryable attacks (e.g. Sans-style Earthspike/Pillar Barrage) pierce Parry,
		-- but CAN be cleanly held with Block (F) for reduced damage instead of Guard Breaking!
		if (heavy or isUnparryable) and not isBlockable then
			local guardBreakUntil = now + CombatConfig.GuardBreakLockDuration
			targetModel:SetAttribute(CombatConfig.AttrBlocking, false)
			targetModel:SetAttribute(CombatConfig.AttrGuardBrokenUntil, guardBreakUntil)
			if targetPlayer then
				targetPlayer:SetAttribute(CombatConfig.AttrBlocking, false)
				targetPlayer:SetAttribute(CombatConfig.AttrGuardBrokenUntil, guardBreakUntil)
				PlayerSpeed.Apply(targetPlayer, targetModel, hum)
			end
			local gbDmg = math.max(1, math.floor(amount * CombatConfig.GuardBreakDamageMult + 0.5))
			if kbDir.Magnitude > 1e-4 then
				targetModel:SetAttribute("LastHitDir", kbDir)
			end
			targetModel:SetAttribute("LastHitPower", kbPower)
			targetModel:SetAttribute("LastHitHeavy", true)
			hum:TakeDamage(gbDmg)
			combatFeedback:FireAllClients("GuardBreak", targetModel, sourceModel, gbDmg, kbDir, kbPower, true)
			return "GuardBroken"
		else
			local blockDmg = math.max(1, math.floor(amount * CombatConfig.BlockDamageMult + 0.5))
			if kbDir.Magnitude > 1e-4 then
				targetModel:SetAttribute("LastHitDir", kbDir)
			end
			targetModel:SetAttribute("LastHitPower", kbPower * 0.45)
			targetModel:SetAttribute("LastHitHeavy", false)
			hum:TakeDamage(blockDmg)
			combatFeedback:FireAllClients("Block", targetModel, sourceModel, blockDmg, kbDir, kbPower * 0.45, false)
			return "Blocked"
		end
	end

	-- 4. Normal Hit (apply Defense flat + DR for players, Stagger punish bonus against staggered enemies)
	local finalAmount = amount
	if targetPlayer then
		local flatDef = getNumberAttr(targetModel, targetPlayer, "StatFlatDef")
		local dr = math.clamp(getNumberAttr(targetModel, targetPlayer, "StatDR"), 0, 0.85)
		finalAmount = math.max(1, (finalAmount - flatDef) * (1 - dr))
		for _, fn in playerHitHandlers do
			fn(targetPlayer, sourceModel, heavy, canHitstun)
		end
	else
		local enemyState = targetModel:GetAttribute("EnemyState")
		local enemyDef = (targetModel:GetAttribute("EnemyDefense") :: number?) or 0
		if enemyState == "Staggered" then
			-- pilgrammed-combat: Staggered enemies lose 80% Defense & take 1.25x punish damage!
			finalAmount = math.max(1, (finalAmount * CombatConfig.StaggerDamageMult) - enemyDef * 0.2)
		elseif enemyDef > 0 then
			finalAmount = math.max(1, finalAmount - enemyDef)
		end
	end

	local clamped = math.max(1, math.floor(finalAmount + 0.5))
	if kbDir.Magnitude > 1e-4 then
		targetModel:SetAttribute("LastHitDir", kbDir)
	end
	targetModel:SetAttribute("LastHitPower", kbPower)
	targetModel:SetAttribute("LastHitHeavy", heavy)
	hum:TakeDamage(clamped)

	for _, fn in damageDealtHandlers do
		fn(targetModel, sourceModel, clamped, heavy, canHitstun)
	end

	-- Apply knockback directly on server for NPCs (skip Test Dummies; Big golems resist knockback!)
	if not targetPlayer and targetModel:GetAttribute("IsTestDummy") ~= true then
		local isHeavyImmovable = targetModel:GetAttribute("EnemySizeClass") == "Big"
			or targetModel:GetAttribute("EnemyHeavyImmovable") == true
			or targetModel:GetAttribute("EnemyStaggerImmune") == true
		if kbPower > 0 and kbDir.Magnitude > 0.1 then
			if isHeavyImmovable then
				root.AssemblyLinearVelocity = kbDir * (kbPower * 0.12) + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			else
				root.AssemblyLinearVelocity = kbDir * kbPower + Vector3.new(0, if heavy then 10 else 6, 0)
			end
		end
		local enemyState = targetModel:GetAttribute("EnemyState")
		if enemyState ~= "Staggered" and enemyState ~= "Hitstun" and enemyState ~= "ParryRecoil" and hum.Health > 0 then
			targetModel:SetAttribute("EnemyFlinchT", now)
		end
	end

	combatFeedback:FireAllClients("Hit", targetModel, sourceModel, clamped, kbDir, kbPower, heavy, critKind or "Normal")
	return "Hit"
end

return DamageService
