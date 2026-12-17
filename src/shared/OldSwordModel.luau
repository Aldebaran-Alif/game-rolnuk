--!strict
-- Thin compatibility wrapper for OldSwordModel -> delegates directly to the unified
-- Pilgrammed faceted low-poly sword builder in MeleeWeaponModels.luau.

local MeleeWeaponModels = require(script.Parent.MeleeWeaponModels)

export type BuiltOldSword = MeleeWeaponModels.BuiltMeleeModel

local OldSwordModel = {}

function OldSwordModel.BuildInto(container: Instance, baseCFrame: CFrame?, scaleOpt: number?): BuiltOldSword
	return MeleeWeaponModels.BuildInto("OldSword", container, baseCFrame, scaleOpt)
end

return OldSwordModel
