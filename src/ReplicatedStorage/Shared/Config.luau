--!strict
-- Disc Duels tuning values. Owned by the lead: every other part only reads this.
-- Units: studs, seconds, studs per second.

local Config = {
	-- Simulation
	StepHz = 60,

	-- Disc flight
	DiscRadius = 1.2, -- sphere radius used for wall casts
	Hand = Vector3.new(0, -0.2, 0), -- from the root to where a throw starts. The disc flies wherever the thrower looks
	DiscSpeed = 90,
	MaxDiscSpeed = 220,
	MaxBounces = 4, -- off walls, floors and ceilings alike; the 5th contact starts the return
	WallSkin = 0.05, -- push-off distance after a bounce
	ThrowOffset = 2.5, -- the disc starts this far in front of the thrower
	ThrowWindup = 0.1, -- short tell before the disc leaves the hand
	ReturnSpeed = 200,
	DiscRange = 800, -- farther from its owner's seat than this a flying disc turns back, wherever it is
	CatchRadius = 3, -- a returning disc is caught inside this distance

	-- Hit
	-- A body is an upright line around the root. The disc hits when its center comes this close to the line.
	HitRadius = 2.7,
	BodyLow = 2.2, -- the line starts this far below the root (the feet are 3.2 below it) ..
	BodyHigh = 1.4, -- .. and ends this far above it

	-- Parry (M2)
	-- Wide on purpose (contract 18.1): with ParryGrace a press counts from 0.47 s before the touch to 0.15 s after it.
	ParryWindow = 0.42,
	ParryPenalty = 1.2, -- lockout after a parry attempt
	ParryRadius = 7.5,
	ParryGrace = 0.15, -- the disc rests on a person this long before it knocks them out
	ParrySpeedMul = 1.15,

	-- Warning on the screen edges (contract 26.1). Yellow from DangerNear studs, red from ParryWindow seconds before the hit
	DangerNear = 45,
	DangerClose = 14,
	DangerLook = 1.3, -- seconds before the hit at which a disc on course starts to count

	-- Dash (M2)
	DashSpeed = 70,
	DashTime = 0.18,
	DashCooldown = 3,

	-- Sudden death (M2)
	SuddenDeathAfter = 45, -- long enough to meet on the largest map
	SuddenMaxBounces = 6,
	SuddenSpeedMul = 1.3,

	-- Movement
	ArenaWalkSpeed = 22,
	LobbyWalkSpeed = 32, -- the lobby is large

	-- Match flow
	IntroPause = 2, -- first round only: screen transition 1 + arena name 1, then the countdown
	Countdown = 3, -- movement and actions are locked while it runs
	RoundEndPause = 3, -- KO linger 1 + result 2, then the countdown (6 s from KO to next round)
	WinScore = 5,
	LoadTimeout = 5,
	LoadTimeoutExtra = 5,
	CloseTimeout = 3,
	MaxMatches = 20, -- as many as people on a server: everybody may be in a practice or bot match

	-- Duel pads and the result stage (M3)
	PadStartDelay = 3, -- both sides stay full for this long, then the match starts
	PadBotOfferAfter = 15, -- a lone waiter may fill the empty slots with bots after this
	FillBotLevel = 2,
	ResultShowcaseTime = 4, -- winner showcase before the result panel opens
	ResultTime = 15, -- the result stage closes by itself after this

	-- Coins and experience (M4, contract 15.3). Prices are in Shared.Defs.Cosmetics.
	Reward = {
		RoundWin = 3,
		Played = 5,
		Win = 15,
		StreakStep = 5, -- per win after the first of a streak
		StreakMax = 25,
		LevelUp = 50,
		BotFactor = 0.5, -- bot matches pay half
		BotDailyFull = 10, -- bot matches per UTC day at that rate
		BotOverFactor = 0.25, -- and this after them
		XpPlayed = 20,
		XpWin = 30,
		XpRoundWin = 5,
		XpBase = 100, -- level 1 to 2
		XpStep = 50, -- more for every level after
		MaxLevel = 30,
		QuestCoins = 50,
	},

	-- Battle pass (contract 25). Names, dates and cosmetics of a season are in Shared.Defs.Seasons.
	Season = {
		Levels = 30, -- the number of levels: cosmetics with level 0 there sit on the last one
		NeedBase = 100, -- experience for level 1 ..
		NeedStep = 14, -- .. and more for every level after it: 9,090 in all
		XpPlayed = 20, -- bot matches pay the share of Reward.BotFactor here too
		XpWin = 20,
		XpRoundWin = 4,
		XpQuest = 50, -- per mission that is claimed
		Coins = { free = 30, star = 60, galaxy = 90 }, -- per level without a cosmetic
		BigEvery = 5, -- every fifth level pays this much more
		BigFactor = 2,
		EndlessNeed = 500, -- after the last level: coins for everybody, again and again
		EndlessCoins = 50,
	},

	-- Practice (M3)
	PracticeRevive = 1.5,
	PracticeThrowEvery = 4,
	PracticeDiscSpeed = 45, -- 0.53 seconds from the bot to the player; 60 left 0.4, too short to see it coming
	-- Practice seats sit in the open middle: from the normal seats the cover walls hide the two sides from each other.
	-- The player keeps 10 studs of free floor behind for the camera.
	PracticePlayerZ = 9,
	PracticeBotZ = 15,

	-- Arena (template is built around the origin, clones are placed by MatchService)
	-- Size of the practice arena and of the test rooms. Match arenas carry their own half sizes (contract 20).
	ArenaLength = 80,
	ArenaWidth = 50,
	ArenaWallHeight = 16,
	ArenaOrigin = Vector3.new(0, 0, 1000),
	ArenaSpacing = 600,
	CoverHeight = 9, -- inner walls; taller than a jump, so only somebody on a deck gets on top of one

	-- Characters
	RootHeight = 3.2, -- bot root height above the floor
	ExitRadius = 12, -- a player this close to ExitPos counts as returned to the lobby

	-- Presentation shared by the client parts. Team and threat colors are never overridden by cosmetics.
	KoLinger = 1, -- the KO moment stays on screen this long before the result text
	TrailTime = 0.5,
	TeamColorMine = Color3.fromRGB(64, 200, 255),
	TeamColorEnemy = Color3.fromRGB(255, 120, 48),
	ThreatReach = 160, -- a disc on its way to me warns from this far away
	ThreatColor = Color3.fromRGB(255, 60, 90),

	-- Bots, index = difficulty 1..3. aimError is degrees, the rest seconds or ratios.
	-- bankChance: throws off a wall. dodgeChance: dashes aside instead of a parry. lead: 0..1 aim ahead.
	BotLevels = {
		{
			think = 0.25,
			reaction = 0.45,
			aimError = 14,
			parryChance = 0.25,
			throwDelay = 1.6,
			moveSpeedMul = 0.7,
			bankChance = 0,
			dodgeChance = 0.15,
			lead = 0,
		},
		{
			think = 0.15,
			reaction = 0.3,
			aimError = 7,
			parryChance = 0.55,
			throwDelay = 1.0,
			moveSpeedMul = 0.9,
			bankChance = 0.25,
			dodgeChance = 0.3,
			lead = 0.5,
		},
		{
			think = 0.1,
			reaction = 0.2,
			aimError = 3,
			parryChance = 0.8,
			throwDelay = 0.6,
			moveSpeedMul = 1,
			bankChance = 0.4,
			dodgeChance = 0.5,
			lead = 1,
		},
	},
}

return table.freeze(Config)
