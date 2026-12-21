--!strict
-- Retain enemy footwork, timing and markers. Only replace the weapon arm.
local Combat = require(script.Parent.R6CombatClips)
local Boss = require(script.Parent.R6BossClips)
local cache: {[KeyframeSequence]: {[string]: KeyframeSequence}} = {}

return function(base: KeyframeSequence, weapon: string?, boss: boolean?): KeyframeSequence
	if weapon ~= "OldSword" and weapon ~= "OldGreatsword" then
		return base
	end
	local key = if boss then "Boss" else weapon
	local variants = cache[base]
	if not variants then
		variants = {}
		cache[base] = variants
	end
	if variants[key] then return variants[key] end
	local source = if boss then Boss.Get("Idle")
		elseif weapon == "OldGreatsword" then Combat.Get("Greatsword_Idle")
		elseif base.Name == "Thief_Idle" then Combat.Get("Sword_Idle")
		else Combat.Get("Sword_Carry")
	local function sorted(clip: KeyframeSequence)
		local frames = clip:GetKeyframes()
		table.sort(frames, function(a,b) return a.Time < b.Time end)
		return frames
	end
	local samples = sorted(source)
	local clip = base:Clone()
	local frames = sorted(clip)
	for i, frame in frames do
		local j = 1 + math.floor((i-1)*(#samples-1)/math.max(1,#frames-1))
		local arm = frame:FindFirstChild("Right Arm", true)
		local pose = samples[j]:FindFirstChild("Right Arm", true)
		if arm and pose and arm:IsA("Pose") and pose:IsA("Pose") then
			arm.CFrame = pose.CFrame
			local handle = arm:FindFirstChild("Handle")
			local grip = pose:FindFirstChild("Handle")
			if grip and grip:IsA("Pose") then
				if handle and handle:IsA("Pose") then
					handle.CFrame = grip.CFrame
				else
					grip:Clone().Parent = arm
				end
			end
		end
	end
	variants[key] = clip
	return clip
end
