--!strict
-- Disc Duels tuning values. Owned by the lead: every other part only reads this.
-- Units: studs, seconds, studs per second.

local Config = {
	-- Simulation
	StepHz = 60,

	-- Disc flight
	DiscRadius = 1.2, -- sphere radius used for wall casts
	DiscHeight = 3, -- flight plane above the arena floor (match attribute DiscY)
	DiscSpeed = 90,
	MaxDiscSpeed = 220,
	MaxBounces = 3, -- the 4th wall contact starts the return
	WallSkin = 0.05, -- push-off distance after a bounce
	ThrowOffset = 2.5, -- the disc starts this far in front of the thrower
	ThrowWindup = 0, -- M1: 0, M2: 0.1
	ReturnSpeed = 140,
	CatchRadius = 3, -- a returning disc is caught inside this horizontal distance

	-- Hit
	HitRadius = 2.7, -- horizontal distance from disc center to root that counts as a hit

	-- Parry (M2)
	ParryWindow = 0.3,
	ParryPenalty = 1.5, -- lockout after a parry attempt
	ParryRadius = 6,
	ParrySpeedMul = 1.15,

	-- Dash (M2)
	DashSpeed = 70,
	DashTime = 0.18,
	DashCooldown = 3,

	-- Sudden death (M2)
	SuddenDeathAfter = 25,
	SuddenMaxBounces = 5,
	SuddenSpeedMul = 1.3,

	-- Movement
	ArenaWalkSpeed = 18,
	LobbyWalkSpeed = 16,

	-- Match flow
	IntroPause = 2, -- first round only: screen transition 1 + arena name 1, then the countdown
	Countdown = 3, -- movement and actions are locked while it runs
	RoundEndPause = 3, -- KO linger 1 + result 2, then the countdown (6 s from KO to next round)
	WinScore = 5,
	LoadTimeout = 5,
	LoadTimeoutExtra = 5,
	CloseTimeout = 3,
	MaxMatches = 10,

	-- Arena (template is built around the origin, clones are placed by MatchService)
	ArenaLength = 80,
	ArenaWidth = 50,
	ArenaWallHeight = 16,
	ArenaOrigin = Vector3.new(0, 0, 1000),
	ArenaSpacing = 400,
}

return table.freeze(Config)
