--!strict
-- Catalog of everything a player can own and wear. Apart from the kind "Skill" it is looks only: nothing else changes
-- hit size, visible size, or the team and threat colors.
-- The `look` fields are read only by the client view code (DiscPatterns, TrailStyles, KoStyles, Cards.CosmeticArt).
-- look fields:
--   Disc { pattern, material, body, accent?, detail?, grade? }  body and accent also color the chips of a parry or bounce
--   Trail { style, colors? }  colors: up to 2, for the decoration only; the threat color replaces them
--   KO { style, colors? }  colors: up to 4
--   Skill { icon, text }, Emote { animation }
-- Keep every color away from the team and threat colors: chips and bursts must not read as a team.

export type Kind = "Disc" | "Trail" | "KO" | "Skill" | "Emote"
export type Rarity = "Default" | "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"
export type Source = "Default" | "Coins" | "Level" | "Pass" | "Season" | "Box" | "Rebirth"

export type Cosmetic = {
	id: string,
	kind: Kind,
	name: string, -- shown to players
	rarity: Rarity,
	source: Source,
	price: number?, -- coins; nil when it cannot be bought with coins
	level: number?, -- source "Level": unlocked from this level on
	pass: string?, -- source "Pass": key in Defs.Products
	season: number?, -- source "Season": a reward of that battle pass (where it sits is in Defs.Seasons)
	weight: number?, -- source "Box": its chance in percent; all of one kind add up to 100
	rebirth: number?, -- source "Rebirth": unlocked from this many rebirths on
	look: { [string]: any },
}

local rgb = Color3.fromRGB

local ITEMS: { Cosmetic } = {
	-- discs ----------------------------------------------------------------
	{
		id = "disc_default",
		kind = "Disc",
		name = "기본 원반",
		rarity = "Default",
		source = "Default",
		look = { pattern = "Plain", material = "SmoothPlastic", body = rgb(235, 240, 245) },
	},
	{
		id = "disc_button",
		kind = "Disc",
		name = "단추",
		rarity = "Common",
		source = "Coins",
		price = 150,
		look = {
			pattern = "Button",
			material = "SmoothPlastic",
			body = rgb(255, 222, 110),
			accent = rgb(255, 242, 190),
			detail = rgb(110, 78, 50),
		},
	},
	{
		id = "disc_lime",
		kind = "Disc",
		name = "라임 조각",
		rarity = "Common",
		source = "Coins",
		price = 150,
		look = {
			pattern = "Slices",
			material = "SmoothPlastic",
			body = rgb(70, 165, 50),
			accent = rgb(170, 230, 90),
			detail = rgb(250, 255, 225),
		},
	},
	{
		id = "disc_target",
		kind = "Disc",
		name = "과녁",
		rarity = "Common",
		source = "Coins",
		price = 150,
		look = {
			pattern = "Target",
			material = "SmoothPlastic",
			body = rgb(62, 72, 160),
			accent = rgb(250, 250, 255),
		},
	},
	{
		id = "disc_stripe",
		kind = "Disc",
		name = "쌍줄",
		rarity = "Common",
		source = "Level",
		level = 3,
		look = {
			pattern = "Stripe",
			material = "SmoothPlastic",
			body = rgb(150, 110, 255),
			accent = rgb(255, 240, 180),
			detail = rgb(70, 45, 140),
		},
	},
	{
		id = "disc_flower",
		kind = "Disc",
		name = "들꽃",
		rarity = "Uncommon",
		source = "Coins",
		price = 400,
		look = {
			pattern = "Flower",
			material = "SmoothPlastic",
			body = rgb(208, 150, 255),
			accent = rgb(255, 226, 90),
			detail = rgb(50, 115, 70),
		},
	},
	{
		id = "disc_gear",
		kind = "Disc",
		name = "태엽 톱니",
		rarity = "Uncommon",
		source = "Coins",
		price = 400,
		look = {
			pattern = "Gear",
			material = "Metal",
			body = rgb(182, 190, 200),
			accent = rgb(235, 210, 100),
			detail = rgb(52, 56, 68),
		},
	},
	{
		id = "disc_paw",
		kind = "Disc",
		name = "발바닥",
		rarity = "Uncommon",
		source = "Level",
		level = 10,
		look = {
			pattern = "Paw",
			material = "SmoothPlastic",
			body = rgb(125, 85, 60),
			accent = rgb(255, 226, 205),
		},
	},
	{
		id = "disc_pinwheel",
		kind = "Disc",
		name = "바람개비",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = {
			pattern = "Pinwheel",
			material = "SmoothPlastic",
			body = rgb(196, 70, 225),
			accent = rgb(255, 226, 90),
			detail = rgb(246, 242, 255),
		},
	},
	{
		id = "disc_moon",
		kind = "Disc",
		name = "초승달",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = {
			pattern = "Moon",
			material = "SmoothPlastic",
			body = rgb(46, 48, 112),
			accent = rgb(255, 236, 150),
			detail = rgb(225, 215, 255),
		},
	},
	{
		id = "disc_bolt",
		kind = "Disc",
		name = "번개",
		rarity = "Rare",
		source = "Level",
		level = 15,
		look = {
			pattern = "Bolt",
			material = "SmoothPlastic",
			body = rgb(58, 46, 84),
			accent = rgb(255, 232, 70),
		},
	},
	{
		id = "disc_galaxy",
		kind = "Disc",
		name = "소용돌이 은하",
		rarity = "Epic",
		source = "Coins",
		price = 1800,
		look = {
			pattern = "Galaxy",
			material = "Glass",
			body = rgb(58, 34, 130),
			accent = rgb(200, 110, 255),
			detail = rgb(255, 238, 160),
		},
	},
	{
		id = "disc_blade",
		kind = "Disc",
		name = "비취 칼날",
		rarity = "Epic",
		source = "Coins",
		price = 1800,
		look = {
			pattern = "Blades",
			material = "Glass",
			body = rgb(60, 225, 120),
			accent = rgb(14, 120, 76),
			detail = rgb(16, 40, 36),
		},
	},
	{
		id = "disc_limited",
		kind = "Disc",
		name = "개기일식",
		rarity = "Legendary",
		source = "Pass",
		pass = "LimitedBundle",
		look = {
			pattern = "Eclipse",
			material = "SmoothPlastic",
			body = rgb(255, 214, 92),
			accent = rgb(150, 80, 235),
			detail = rgb(18, 12, 30),
		},
	},

	-- battle pass: discs
	{
		id = "disc_s1_snow",
		kind = "Disc",
		name = "눈송이",
		rarity = "Uncommon",
		source = "Season",
		season = 1,
		look = { pattern = "Snowflake", material = "SmoothPlastic", body = rgb(74, 84, 168), accent = rgb(248, 250, 255) },
	},
	{
		id = "disc_s1_star",
		kind = "Disc",
		name = "꼬마별",
		rarity = "Rare",
		source = "Season",
		season = 1,
		look = { pattern = "Pentagram", material = "SmoothPlastic", body = rgb(62, 40, 112), accent = rgb(255, 226, 96) },
	},
	{
		id = "disc_s1_crystal",
		kind = "Disc",
		name = "얼음 결정",
		rarity = "Epic",
		source = "Season",
		season = 1,
		look = { pattern = "Crystal", material = "Glass", body = rgb(206, 186, 255), accent = rgb(250, 245, 255), detail = rgb(70, 50, 130) },
	},
	{
		id = "disc_s1_aurora1",
		kind = "Disc",
		name = "새벽 오로라",
		rarity = "Epic",
		source = "Season",
		season = 1,
		look = {
			pattern = "Aurora",
			material = "SmoothPlastic",
			body = rgb(24, 26, 62),
			accent = rgb(120, 235, 160),
			detail = rgb(165, 110, 240),
			grade = 1,
		},
	},
	{
		id = "disc_s1_aurora2",
		kind = "Disc",
		name = "별빛 오로라",
		rarity = "Legendary",
		source = "Season",
		season = 1,
		look = {
			pattern = "Aurora",
			material = "SmoothPlastic",
			body = rgb(24, 26, 62),
			accent = rgb(90, 255, 150),
			detail = rgb(180, 90, 255),
			grade = 2,
		},
	},
	{
		id = "disc_s1_aurora3",
		kind = "Disc",
		name = "은하 오로라",
		rarity = "Legendary",
		source = "Season",
		season = 1,
		look = {
			pattern = "Aurora",
			material = "SmoothPlastic",
			body = rgb(16, 12, 40),
			accent = rgb(110, 255, 150),
			detail = rgb(200, 90, 255),
			grade = 3,
		},
	},

	-- trails ---------------------------------------------------------------
	{
		id = "trail_default",
		kind = "Trail",
		name = "기본 궤적",
		rarity = "Default",
		source = "Default",
		look = { style = "Ribbon" },
	},
	{
		id = "trail_bubble",
		kind = "Trail",
		name = "비눗방울",
		rarity = "Uncommon",
		source = "Coins",
		price = 400,
		look = { style = "Bubbles", colors = { rgb(235, 225, 255) } },
	},
	{
		id = "trail_spark",
		kind = "Trail",
		name = "별가루",
		rarity = "Uncommon",
		source = "Level",
		level = 6,
		look = { style = "Sparks" },
	},
	{
		id = "trail_twin",
		kind = "Trail",
		name = "쌍나선",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = { style = "Twin", colors = { rgb(190, 255, 120) } },
	},
	{
		id = "trail_puff",
		kind = "Trail",
		name = "뭉게구름",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = { style = "Puffs", colors = { rgb(250, 248, 255) } },
	},
	{
		id = "trail_comet",
		kind = "Trail",
		name = "혜성",
		rarity = "Epic",
		source = "Coins",
		price = 1800,
		look = { style = "Comet", colors = { rgb(255, 240, 170), rgb(190, 120, 255) } },
	},
	{
		id = "trail_ripple",
		kind = "Trail",
		name = "물결 고리",
		rarity = "Epic",
		source = "Coins",
		price = 1800,
		look = { style = "Ripples", colors = { rgb(150, 255, 190), rgb(240, 255, 245) } },
	},
	{
		id = "trail_vip",
		kind = "Trail",
		name = "황금 레일",
		rarity = "Epic",
		source = "Pass",
		pass = "Vip",
		look = { style = "Rails", colors = { rgb(255, 214, 92), rgb(255, 246, 205) } },
	},
	{
		id = "trail_limited",
		kind = "Trail",
		name = "일식 꼬리",
		rarity = "Legendary",
		source = "Pass",
		pass = "LimitedBundle",
		look = { style = "Eclipse", colors = { rgb(255, 214, 92), rgb(150, 80, 235) } },
	},

	-- battle pass: trails
	{
		id = "trail_s1_snow",
		kind = "Trail",
		name = "눈보라",
		rarity = "Rare",
		source = "Season",
		season = 1,
		look = { style = "Snowfall", colors = { rgb(250, 250, 255) } },
	},
	{
		id = "trail_s1_curtain",
		kind = "Trail",
		name = "오로라 커튼",
		rarity = "Epic",
		source = "Season",
		season = 1,
		look = { style = "Curtain", colors = { rgb(100, 255, 150), rgb(180, 90, 255) } },
	},
	{
		id = "trail_s1_milky",
		kind = "Trail",
		name = "은하수",
		rarity = "Legendary",
		source = "Season",
		season = 1,
		look = { style = "MilkyWay", colors = { rgb(255, 240, 190), rgb(170, 90, 255) } },
	},

	-- KO effects -----------------------------------------------------------
	{
		id = "ko_default",
		kind = "KO",
		name = "기본 KO",
		rarity = "Default",
		source = "Default",
		look = { style = "Pop" },
	},
	{
		id = "ko_confetti",
		kind = "KO",
		name = "색종이",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = {
			style = "Confetti",
			colors = { rgb(255, 214, 64), rgb(90, 220, 130), rgb(190, 120, 255), rgb(250, 250, 255) },
		},
	},
	{
		id = "ko_bubble",
		kind = "KO",
		name = "방울 팡",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = { style = "Bubbles", colors = { rgb(214, 190, 255), rgb(170, 255, 215), rgb(255, 255, 255) } },
	},
	{
		id = "ko_firework",
		kind = "KO",
		name = "불꽃놀이",
		rarity = "Epic",
		source = "Coins",
		price = 1800,
		look = { style = "Firework", colors = { rgb(255, 222, 80), rgb(200, 110, 255), rgb(130, 255, 150) } },
	},
	{
		id = "ko_spike",
		kind = "KO",
		name = "수정 가시",
		rarity = "Epic",
		source = "Coins",
		price = 1800,
		look = { style = "Spikes", colors = { rgb(168, 110, 255), rgb(236, 220, 255), rgb(110, 60, 210) } },
	},
	{
		id = "ko_pillar",
		kind = "KO",
		name = "하늘 기둥",
		rarity = "Legendary",
		source = "Coins",
		price = 3500,
		look = { style = "Pillar", colors = { rgb(255, 224, 110), rgb(255, 252, 230), rgb(190, 130, 255) } },
	},
	{
		id = "ko_portal",
		kind = "KO",
		name = "차원문",
		rarity = "Legendary",
		source = "Coins",
		price = 3500,
		look = { style = "Portal", colors = { rgb(150, 70, 255), rgb(110, 255, 140), rgb(245, 235, 255) } },
	},
	{
		id = "ko_limited",
		kind = "KO",
		name = "검은 태양",
		rarity = "Legendary",
		source = "Pass",
		pass = "LimitedBundle",
		look = { style = "Eclipse", colors = { rgb(255, 214, 92), rgb(150, 80, 235), rgb(255, 250, 225) } },
	},

	-- battle pass: KO effects
	{
		id = "ko_s1_meteor",
		kind = "KO",
		name = "별똥비",
		rarity = "Epic",
		source = "Season",
		season = 1,
		look = { style = "Meteors", colors = { rgb(255, 232, 120), rgb(250, 245, 255), rgb(190, 130, 255) } },
	},
	{
		id = "ko_s1_aurora",
		kind = "KO",
		name = "오로라 폭풍",
		rarity = "Legendary",
		source = "Season",
		season = 1,
		look = { style = "Aurora", colors = { rgb(100, 255, 150), rgb(180, 90, 255), rgb(250, 245, 255) } },
	},

	-- rebirths: known looks in gold and violet ---------------------------------
	{
		id = "disc_r1_gold",
		kind = "Disc",
		name = "황금 톱니",
		rarity = "Epic",
		source = "Rebirth",
		rebirth = 1,
		look = { pattern = "Gear", material = "Metal", body = rgb(250, 222, 105), accent = rgb(255, 246, 205), detail = rgb(110, 70, 20) },
	},
	{
		id = "trail_r3_gold",
		kind = "Trail",
		name = "황금 혜성",
		rarity = "Epic",
		source = "Rebirth",
		rebirth = 3,
		look = { style = "Comet", colors = { rgb(255, 214, 92), rgb(255, 250, 225) } },
	},
	{
		id = "ko_r5_gold",
		kind = "KO",
		name = "황금 기둥",
		rarity = "Legendary",
		source = "Rebirth",
		rebirth = 5,
		look = { style = "Pillar", colors = { rgb(255, 206, 70), rgb(255, 250, 225), rgb(200, 130, 255) } },
	},

	-- skills (what they do: Defs.Skills) --------------------------------------
	{
		id = "skill_dash",
		kind = "Skill",
		name = "대시",
		rarity = "Default",
		source = "Default",
		look = { icon = "Dash", text = "움직이는 쪽으로 빠르게 피해요" },
	},
	{
		id = "skill_leap",
		kind = "Skill",
		name = "높이뛰기",
		rarity = "Common",
		source = "Level",
		level = 2,
		look = { icon = "Leap", text = "높이 뛰어서 원반을 넘어요" },
	},
	{
		id = "skill_sprint",
		kind = "Skill",
		name = "질주",
		rarity = "Uncommon",
		source = "Level",
		level = 5,
		look = { icon = "Sprint", text = "2초 동안 빨리 달려요" },
	},
	{
		id = "skill_ricochet",
		kind = "Skill",
		name = "더 튕기기",
		rarity = "Uncommon",
		source = "Box",
		weight = 40,
		look = { icon = "Ricochet", text = "다음 원반이 벽에 3번 더 튕겨요" },
	},
	{
		id = "skill_power",
		kind = "Skill",
		name = "강속구",
		rarity = "Rare",
		source = "Box",
		weight = 25,
		look = { icon = "Power", text = "다음 원반이 35% 빨라요" },
	},
	{
		id = "skill_recall",
		kind = "Skill",
		name = "회수",
		rarity = "Rare",
		source = "Box",
		weight = 25,
		look = { icon = "Recall", text = "날아간 내 원반을 바로 불러와요" },
	},
	{
		id = "skill_blink",
		kind = "Skill",
		name = "점멸",
		rarity = "Epic",
		source = "Box",
		weight = 10,
		look = { icon = "Blink", text = "대시보다 멀리 순간 이동해요" },
	},

	-- dances of the winner: animations by Roblox -------------------------------
	{
		id = "emote_default",
		kind = "Emote",
		name = "둠칫둠칫",
		rarity = "Default",
		source = "Default",
		look = { animation = "rbxassetid://507771019" },
	},
	{
		id = "emote_laugh",
		kind = "Emote",
		name = "배꼽 잡기",
		rarity = "Common",
		source = "Level",
		level = 2,
		look = { animation = "rbxassetid://507770818" },
	},
	{
		id = "emote_point",
		kind = "Emote",
		name = "손가락질",
		rarity = "Common",
		source = "Level",
		level = 4,
		look = { animation = "rbxassetid://507770453" },
	},
	{
		id = "emote_cute",
		kind = "Emote",
		name = "귀요미 춤",
		rarity = "Uncommon",
		source = "Box",
		weight = 22,
		look = { animation = "rbxassetid://4265725525" },
	},
	{
		id = "emote_monkey",
		kind = "Emote",
		name = "원숭이 춤",
		rarity = "Uncommon",
		source = "Box",
		weight = 22,
		look = { animation = "rbxassetid://3333499508" },
	},
	{
		id = "emote_robot",
		kind = "Emote",
		name = "로봇 춤",
		rarity = "Rare",
		source = "Box",
		weight = 13,
		look = { animation = "rbxassetid://3338025566" },
	},
	{
		id = "emote_hype",
		kind = "Emote",
		name = "신난 춤",
		rarity = "Rare",
		source = "Box",
		weight = 13,
		look = { animation = "rbxassetid://3695333486" },
	},
	{
		id = "emote_toprock",
		kind = "Emote",
		name = "톱 록",
		rarity = "Rare",
		source = "Box",
		weight = 13,
		look = { animation = "rbxassetid://3361276673" },
	},
	{
		id = "emote_break",
		kind = "Emote",
		name = "브레이크댄스",
		rarity = "Epic",
		source = "Box",
		weight = 7,
		look = { animation = "rbxassetid://5915648917" },
	},
	{
		id = "emote_floss",
		kind = "Emote",
		name = "플로스",
		rarity = "Epic",
		source = "Box",
		weight = 7,
		look = { animation = "rbxassetid://5917459365" },
	},
	{
		id = "emote_fashion",
		kind = "Emote",
		name = "패션쇼",
		rarity = "Legendary",
		source = "Box",
		weight = 3,
		look = { animation = "rbxassetid://3333331310" },
	},
}

local DEFAULT_ID: { [Kind]: string } = {
	Disc = "disc_default",
	Trail = "trail_default",
	KO = "ko_default",
	Skill = "skill_dash",
	Emote = "emote_default",
}

local byId: { [string]: Cosmetic } = {}
for _, item in ITEMS do
	byId[item.id] = item
end

local Cosmetics = {}

Cosmetics.KINDS = { "Disc", "Trail", "KO", "Skill", "Emote" } :: { Kind }

function Cosmetics.defaultId(kind: Kind): string
	return DEFAULT_ID[kind]
end

-- Unknown ids and ids of another kind fall back to the default of that kind.
function Cosmetics.get(kind: Kind, id: any): Cosmetic
	local item = if type(id) == "string" then byId[id] else nil
	if item and item.kind == kind then
		return item
	end
	return byId[DEFAULT_ID[kind]]
end

function Cosmetics.exists(kind: Kind, id: any): boolean
	local item = if type(id) == "string" then byId[id] else nil
	return item ~= nil and item.kind == kind
end

function Cosmetics.list(kind: Kind): { Cosmetic }
	local out = {}
	for _, item in ITEMS do
		if item.kind == kind then
			table.insert(out, item)
		end
	end
	return out
end

return Cosmetics
