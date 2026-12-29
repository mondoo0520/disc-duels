--!strict
-- Quest logic on the `quests` part of a profile: today's three, progress, claiming, the client view.
-- Pure. Texts, goals and rewards are in Shared.Defs.Quests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Quests = require(ReplicatedStorage.Shared.Defs.Quests)
local MatchHooks = require(script.Parent.MatchHooks)
local Profile = require(script.Parent.Profile)

export type Amounts = { [string]: number } -- quest id to added progress
export type ViewItem = { id: string, progress: number, goal: number, claimed: boolean, reward: number? } -- reward: set by QuestService
export type View = { starter: { ViewItem }, daily: { ViewItem }, day: number }

local PER_DAY = 3
local DAY_STRIDE = 7 -- shares no factor with the 20 possible trios, so each comes up once in 20 days

local QuestRules = {}

local trios: { { string } } = {}
do
	local list = Quests.DAILY
	for a = 1, #list - 2 do
		for b = a + 1, #list - 1 do
			for c = b + 1, #list do
				table.insert(trios, { list[a].id, list[b].id, list[c].id })
			end
		end
	end
end

-- The same three quests on every server for the same day number.
function QuestRules.dailyIds(day: number): { string }
	return trios[(day * DAY_STRIDE) % #trios + 1]
end

function QuestRules.needsRefresh(quests: Profile.Quests, day: number): boolean
	if quests.daily.day ~= day or #quests.daily.list ~= PER_DAY then
		return true
	end
	for _, quest in Quests.STARTER do
		if not quests.starter[quest.id] then
			return true
		end
	end
	return false
end

-- Fills in missing starter quests and replaces the daily ones when the day changed.
function QuestRules.refresh(quests: Profile.Quests, day: number)
	for _, quest in Quests.STARTER do
		if not quests.starter[quest.id] then
			quests.starter[quest.id] = { progress = 0, claimed = false }
		end
	end
	if quests.daily.day ~= day or #quests.daily.list ~= PER_DAY then
		local list: { Profile.DailyQuest } = {}
		for i, id in QuestRules.dailyIds(day) do
			list[i] = { id = id, progress = 0, claimed = false }
		end
		quests.daily = { day = day, list = list }
	end
end

local function find(quests: Profile.Quests, id: string): { progress: number, claimed: boolean }?
	local starter = quests.starter[id]
	if starter then
		return starter
	end
	for _, state in quests.daily.list do
		if state.id == id then
			return state :: any
		end
	end
	return nil
end

-- Quests that are not on the player's list today are skipped.
function QuestRules.add(quests: Profile.Quests, amounts: Amounts)
	for id, amount in amounts do
		local def, state = Quests.get(id), find(quests, id)
		if def and state and amount > 0 and state.progress < def.goal then
			state.progress = math.min(def.goal, state.progress + amount)
		end
	end
end

-- Marks a finished quest as claimed and returns its reward. nil when there is nothing to claim.
-- `id` comes from the client.
function QuestRules.claim(quests: Profile.Quests, id: any): number?
	local def = Quests.get(id)
	local state = def and find(quests, def.id)
	if not def or not state or state.claimed or state.progress < def.goal then
		return nil
	end
	state.claimed = true
	return def.reward
end

-- Events to progress ---------------------------------------------------------

-- Every parry arrives here, practice included (the practice event "Parry" is the same parry).
function QuestRules.parryAmounts(mode: string): Amounts
	return { daily_parry = 1, starter_parry = if mode == "Practice" then 1 else 0 }
end

function QuestRules.practiceAmounts(kind: string): Amounts
	return { daily_practice = if kind == "Hit" or kind == "BounceHit" then 1 else 0 }
end

-- How many people of the other team this participant knocked out with a bounced disc in the round.
function QuestRules.bounceHits(result: MatchHooks.Result, participant: MatchHooks.ResultParticipant): number
	local hits = 0
	for _, other in result.participants do
		if other.team ~= participant.team and other.ko and other.koBySlot == participant.slot and other.koBounces > 0 then
			hits += 1
		end
	end
	return hits
end

function QuestRules.roundAmounts(result: MatchHooks.Result, participant: MatchHooks.ResultParticipant): Amounts
	return {
		daily_rounds = if result.winner == participant.team then 1 else 0,
		daily_bounce = QuestRules.bounceHits(result, participant),
	}
end

-- Nothing for cancelled matches and for people who left.
function QuestRules.matchAmounts(result: MatchHooks.Result, participant: MatchHooks.ResultParticipant): Amounts
	if result.cancelled or participant.gone then
		return {}
	end
	local win = if result.winner == participant.team then 1 else 0
	return { starter_match = 1, daily_play = 1, starter_win = win, daily_win = win }
end

-- Client view ----------------------------------------------------------------

local function item(id: string, state: { progress: number, claimed: boolean }): ViewItem?
	local def = Quests.get(id)
	if not def then
		return nil -- a quest that no longer exists
	end
	return { id = id, progress = math.min(state.progress, def.goal), goal = def.goal, claimed = state.claimed }
end

function QuestRules.view(quests: Profile.Quests): View
	local view: View = { starter = {}, daily = {}, day = quests.daily.day }
	for _, quest in Quests.STARTER do
		local state = quests.starter[quest.id]
		local entry = state and item(quest.id, state)
		if entry then
			table.insert(view.starter, entry)
		end
	end
	for _, state in quests.daily.list do
		local entry = item(state.id, state :: any)
		if entry then
			table.insert(view.daily, entry)
		end
	end
	return view
end

return QuestRules
