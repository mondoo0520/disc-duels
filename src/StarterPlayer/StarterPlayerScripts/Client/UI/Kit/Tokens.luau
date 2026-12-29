--!strict
-- Design tokens of the UI kit. Sizes are units: pixels on a 1920x1080 screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

return {
	COLOR = {
		Base = Color3.fromRGB(20, 24, 34), -- panels and windows
		Card = Color3.fromRGB(35, 42, 58),
		Picture = Color3.fromRGB(27, 33, 48), -- behind a large preview
		Line = Color3.fromRGB(58, 68, 89),
		Track = Color3.fromRGB(57, 67, 90), -- empty part of a meter
		Text = Color3.fromRGB(255, 255, 255),
		Sub = Color3.fromRGB(185, 195, 214),
		Faint = Color3.fromRGB(143, 154, 176), -- a line that does not apply
		Press = Color3.fromRGB(150, 215, 245),
		Off = Color3.fromRGB(44, 51, 68),
		OffText = Color3.fromRGB(164, 174, 194),
		Mine = Config.TeamColorMine,
		Enemy = Config.TeamColorEnemy,
		Threat = Config.ThreatColor,
		Sudden = Color3.fromRGB(255, 205, 80),
		Win = Color3.fromRGB(95, 230, 120),
		Lose = Color3.fromRGB(255, 85, 85),
		Coin = Color3.fromRGB(255, 215, 94),
		CoinMark = Color3.fromRGB(168, 116, 20),
	},
	PANEL_TRANSPARENCY = 0.35,

	FONT = Font.fromEnum(Enum.Font.BuilderSansExtraBold),
	FONT_SUB = Font.fromEnum(Enum.Font.BuilderSansBold), -- secondary text
	TEXT = {
		Huge = 72,
		Title = 36,
		Strong = 28,
		Button = 25,
		Tab = 24,
		Body = 23,
		Small = 20,
	},
	RADIUS = { Window = 22, Panel = 16, Button = 14, Card = 14 },
	SPACE = { Small = 8, Normal = 16, Large = 20 },
	POP = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	SLIDE = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	SOON = "준비 중",

	-- Keys match the rarity names of the cosmetics table.
	RARITY = {
		Default = { name = "기본", color = Color3.fromRGB(154, 163, 178), order = 0 },
		Common = { name = "일반", color = Color3.fromRGB(223, 229, 238), order = 1 },
		Uncommon = { name = "고급", color = Color3.fromRGB(105, 208, 138), order = 2 },
		Rare = { name = "희귀", color = Color3.fromRGB(108, 147, 255), order = 3 },
		Epic = { name = "영웅", color = Color3.fromRGB(187, 125, 255), order = 4 },
		Legendary = { name = "전설", color = Color3.fromRGB(255, 169, 40), order = 5 },
	},

	-- Touch buttons: share of the screen width, then pixels
	TOUCH_PARRY = 0.105,
	TOUCH_OTHER = 0.09,
	TOUCH_MIN = 44,
	TOUCH_MAX = 130,
	TOUCH_GAP = 8,

	KINDS = { "Disc", "Parry", "Dash" },
}
