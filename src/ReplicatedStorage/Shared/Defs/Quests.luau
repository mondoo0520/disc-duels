--!strict
-- Quest list: ids, texts, goals and rewards. The server counts progress (QuestRules), the client only shows it.

local Config = require(script.Parent.Parent.Config)

export type Quest = {
	id: string,
	group: "Starter" | "Daily",
	name: string, -- shown to players; the quest panel shows only this, so it says what to do
	desc: string,
	goal: number,
	reward: number, -- coins, before multipliers
}

local REWARD = Config.Reward.QuestCoins

local Quests = {}

-- Once per player, in this order.
Quests.STARTER = {
	{ id = "starter_parry", group = "Starter", name = "연습 받아치기 3번", desc = "연습장에서 원반을 3번 받아치세요", goal = 3, reward = REWARD },
	{ id = "starter_match", group = "Starter", name = "결투 한 판 하기", desc = "결투를 한 판 끝까지 하세요", goal = 1, reward = REWARD },
	{ id = "starter_win", group = "Starter", name = "결투 한 판 이기기", desc = "결투에서 한 판 이기세요", goal = 1, reward = REWARD },
	-- The three above pay for one common disc: this one walks a new player through the shop once.
	{ id = "starter_shop", group = "Starter", name = "상점에서 꾸미기 사기", desc = "상점에서 코인으로 꾸미기를 하나 사세요", goal = 1, reward = REWARD },
} :: { Quest }

-- Three of these every UTC day, the same for everyone.
Quests.DAILY = {
	{ id = "daily_parry", group = "Daily", name = "받아치기 10번", desc = "원반을 10번 받아치세요 (연습장도 돼요)", goal = 10, reward = REWARD },
	{ id = "daily_bounce", group = "Daily", name = "튕겨서 맞히기 3번", desc = "결투에서 벽에 튕긴 원반으로 3번 맞히세요", goal = 3, reward = REWARD },
	{ id = "daily_win", group = "Daily", name = "결투 3판 이기기", desc = "결투에서 3판 이기세요", goal = 3, reward = REWARD },
	{ id = "daily_play", group = "Daily", name = "결투 5판 하기", desc = "결투를 5판 하세요", goal = 5, reward = REWARD },
	{ id = "daily_rounds", group = "Daily", name = "라운드 10번 이기기", desc = "라운드를 10번 이기세요", goal = 10, reward = REWARD },
	{ id = "daily_practice", group = "Daily", name = "연습에서 5번 맞히기", desc = "연습장에서 상대를 5번 맞히세요", goal = 5, reward = REWARD },
} :: { Quest }

local byId: { [string]: Quest } = {}
for _, list in { Quests.STARTER, Quests.DAILY } do
	for _, quest in list do
		byId[quest.id] = quest
	end
end

-- nil for anything that is not a quest id, so it may take values from the client.
function Quests.get(id: any): Quest?
	return if type(id) == "string" then byId[id] else nil
end

return Quests
