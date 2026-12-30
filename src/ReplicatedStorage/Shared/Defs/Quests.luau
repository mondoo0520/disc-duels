--!strict
-- Quest list: ids, texts, goals and rewards. The server counts progress (QuestRules), the client only shows it.
-- Players read "미션"; ids and code keep the word quest.

local Config = require(script.Parent.Parent.Config)

export type Quest = {
	id: string,
	group: "Starter" | "Daily",
	name: string, -- shown to players; the list in the lobby shows only this, so it says what to do
	desc: string, -- the mission window: where it counts
	go: string, -- where the "go" button leads: a target of Client.Controllers.Travel, or "Shop"
	goal: number,
	reward: number, -- coins, before multipliers
}

local REWARD = Config.Reward.QuestCoins

local Quests = {}

-- Once per player, in this order. A duel comes first: that is where the end of the tutorial sends a new player.
Quests.STARTER = {
	{ id = "starter_match", group = "Starter", name = "결투 한 판 하기", desc = "결투를 끝까지 하세요. 봇 결투도 돼요", go = "BotEasy", goal = 1, reward = REWARD },
	{ id = "starter_win", group = "Starter", name = "결투 한 판 이기기", desc = "5점을 먼저 따면 이겨요. 봇을 이겨도 돼요", go = "BotEasy", goal = 1, reward = REWARD },
	{ id = "starter_parry", group = "Starter", name = "연습장에서 받아치기 3번", desc = "연습장에서 날아오는 원반을 받아치세요", go = "Practice", goal = 3, reward = REWARD },
	-- The three above pay for one common disc: this one walks a new player through the shop once.
	{ id = "starter_shop", group = "Starter", name = "상점에서 꾸미기 하나 사기", desc = "코인 150개부터 살 수 있어요", go = "Shop", goal = 1, reward = REWARD },
} :: { Quest }

-- Three of these every UTC day, the same for everyone.
Quests.DAILY = {
	{ id = "daily_parry", group = "Daily", name = "원반 받아치기 10번", desc = "결투에서도 연습장에서도 돼요", go = "Practice", goal = 10, reward = REWARD },
	{ id = "daily_bounce", group = "Daily", name = "벽에 튕겨서 맞히기 3번", desc = "결투에서 벽에 튕긴 원반으로 상대를 맞히세요", go = "Duel1v1", goal = 3, reward = REWARD },
	{ id = "daily_win", group = "Daily", name = "결투 3판 이기기", desc = "1대1, 2대2, 봇 결투 모두 돼요", go = "Duel1v1", goal = 3, reward = REWARD },
	{ id = "daily_play", group = "Daily", name = "결투 5판 하기", desc = "져도 돼요. 끝까지만 하세요", go = "Duel1v1", goal = 5, reward = REWARD },
	{ id = "daily_rounds", group = "Daily", name = "결투에서 10점 따기", desc = "라운드를 이길 때마다 1점이에요", go = "Duel1v1", goal = 10, reward = REWARD },
	{ id = "daily_practice", group = "Daily", name = "연습장에서 5번 맞히기", desc = "연습장의 봇을 원반으로 맞히세요", go = "Practice", goal = 5, reward = REWARD },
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
