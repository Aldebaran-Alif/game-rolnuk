--!strict
-- Shared configuration for the Pilgrammed-inspired R6 Movement System:
-- Toggle Auto-Run Sprint, Roll/Dash (with server i-frames), Double Jump, and Wall Climb + Mantle.

local MovementConfig = {
	-- Base speeds (studs/s)
	WalkSpeed = 16,
	SprintMultiplier = 1.5, -- 24 studs/s when sprinting

	-- Roll / Side Dash (ground dodge)
	DashSpeed = 46,
	DashDuration = 0.36,
	DashCooldown = 1.0,
	DashServerCooldown = 0.85, -- slight latency tolerance on server
	DashIFrameDuration = 0.32,
	DashAntiCheatBudget = 36, -- extra studs/s budget during dash
	DashBudgetWindow = 0.70,

	-- Dive (airborne / swimming dodge — persists continuously until touching ground!)
	DiveSpeed = 54,
	DiveUpVelocity = 16,
	DiveMinAirTime = 0.15, -- grace period so takeoff frame does not cancel immediately
	DiveMaxServerDuration = 15.0, -- anti-cheat safety ceiling for very tall drops
	DiveCooldown = 3.0,
	DiveServerCooldown = 2.75,
	DiveIFrameDuration = 0.35,
	DiveAntiCheatBudget = 48,
	DiveBudgetWindow = 0.85,

	-- Double Jump, Coyote Time, Jump Buffer
	MaxAirJumps = 1,
	DoubleJumpVelocityY = 54,
	DoubleJumpForwardBoost = 12,
	CoyoteTime = 0.12,
	JumpBufferTime = 0.12,
	FloorMinNormalY = 0.55, -- ray-verified ground slope threshold

	-- Wall Climb, Ledge Mantle & Wall Jump
	WallProbeDistance = 2.6,
	WallServerProbeTolerance = 6.0,
	WallMaxNormalY = 0.25, -- near-vertical surfaces only
	WallOffset = 1.45, -- root distance from wall surface
	WallClimbSpeed = 18,
	WallStrafeSpeed = 10,
	WallSlideSpeed = -1.5,
	WallAccelRate = 14, -- exponential velocity damping for silky start/stop
	WallNormalLerpRate = 16,
	WallStickGain = 14, -- gentle spring velocity holding distance to wall
	WallAlignResponsiveness = 26,
	WallClimbMaxDuration = 2.0, -- seconds of climbing per ground touch
	WallClimbRegrabCooldown = 0.28,
	WallMaxChainsPerGround = 3,
	WallJumpOutSpeed = 28,
	WallJumpUpSpeed = 52,
	MantleDuration = 0.28,
	MantleExitSpeed = 12,
	MantleUpBoost = 24,
	MantleForwardBoost = 16,

	-- Camera feedback (capped so combined effects stay comfortable)
	FovNormal = 70,
	FovSprintBonus = 8,
	FovDashBonus = 11,
	FovJumpBonus = 3,
	FovMaxBonus = 12,
	FovLerpRate = 11,

	-- Keybinds (Q only for Roll/Dive so LeftShift stays free for Shift Lock)
	SprintToggleKeys = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl },
	DashKeys = { Enum.KeyCode.Q },

	-- Networking & replicated attributes
	RemoteFolderName = "Remotes",
	MovementRemoteName = "MovementAction",
	AttrSprinting = "IsSprinting",
	AttrWallClimbing = "IsWallClimbing",
	AttrDiving = "IsDiving",
	AttrActionClip = "MovementClip",
	AttrActionSeq = "MovementClipSeq",
	AttrInvulnerableUntil = "InvulnerableUntil",
	AttrLocked = "MovementLocked",
	AttrLongIdleSitting = "LongIdleSitting",

	-- Long idle sit & weapon-plant delay (seconds of standing still)
	LongIdleSitDelay = 60,

	-- Server rate limiting
	RateLimitWindow = 2.0,
	RateLimitMax = 24,

	-- Animation playback
	MinWalkAnimSpeed = 1.1,
	MinRunAnimSpeed = 1.8,
	WalkBaseSpeed = 16,
	RunBaseSpeed = 24,
	RunFadeIn = 0.14,
	RunFadeOut = 0.16,

	-- Optional published Roblox AnimationIds ("rbxassetid://...").
	-- Empty strings use the built-in R6 KeyframeSequences via KeyframePlayer (Studio == Live).
	AnimationIds = {
		Idle = "",
		Walk = "",
		Run = "",
		Jump = "",
		Fall = "",
		Roll = "",
		DashLeft = "",
		DashRight = "",
		Dive = "",
		DoubleJump = "",
		WallClimb = "",
		SitPlantEnter = "",
		SitPlantLoop = "",
	},

	-- Optional custom decal asset IDs ("rbxassetid://...") for the 2 cooldown icons.
	-- Empty strings render the built-in crisp black-outlined pixel-art Pilgrammed icons.
	HudIcons = {
		Roll = "",
		Dive = "",
	},
}

assert(MovementConfig.WalkSpeed > 0, "WalkSpeed must be > 0")
assert(MovementConfig.SprintMultiplier >= 1, "SprintMultiplier must be >= 1")
assert(MovementConfig.DashDuration > 0 and MovementConfig.DashCooldown > MovementConfig.DashDuration, "Invalid Dash timings")
assert(MovementConfig.DiveCooldown > 0 and MovementConfig.DiveMinAirTime > 0, "Invalid Dive timings")
assert(MovementConfig.WallClimbMaxDuration > 0, "WallClimbMaxDuration must be > 0")
assert(MovementConfig.RateLimitWindow > 0 and MovementConfig.RateLimitMax >= 1, "Invalid rate limit config")

return table.freeze(MovementConfig)
