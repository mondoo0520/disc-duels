--!strict
-- What the rest of the server hears from matches: round, match and practice events, and the provider
-- that fills the reward lines. MatchService calls this; others register through MatchService.

local MatchRules = require(script.Parent.MatchRules)

export type ResultParticipant = {
	id: number,
	slot: number,
	team: number,
	isBot: boolean,
	gone: boolean, -- left the match
	ko: boolean, -- knocked out in the last round
	koBySlot: number, -- slot whose attack did it, 0 when none (or a forced KO)
	koBounces: number, -- wall bounces of that attack
}

-- Handed to onRoundEnded and onMatchEnded. Frozen, because all listeners share it.
export type Result = {
	matchName: string,
	mode: string, -- "1v1" or "2v2"; practice has no results
	isBotMatch: boolean, -- one team has only bots
	roundId: number, -- the round that ended, or the last one of the match
	winner: number, -- team, 0 for a draw or a cancelled match
	scores: { number },
	participants: { ResultParticipant },
	duration: number, -- seconds since this round (or the first round of the match) went live
	forfeit: boolean, -- decided because a team left
	cancelled: boolean, -- nobody won: load timeout, everyone left, ended by request
}

export type PracticeEvent = { player: Player, kind: "Hit" | "BounceHit" | "Parry" }
-- Every successful parry, in matches and in practice. `player` is nil when a bot did it.
export type ParryEvent = { matchName: string, mode: string, slot: number, player: Player? }

type Listener<T> = (event: T) -> ()
export type ResultProvider = (result: Result, participant: ResultParticipant) -> MatchRules.Reward?

local MatchHooks = {}

local roundListeners: { Listener<Result> } = {}
local matchListeners: { Listener<Result> } = {}
local practiceListeners: { Listener<PracticeEvent> } = {}
local parryListeners: { Listener<ParryEvent> } = {}
local resultProvider: ResultProvider? = nil

local function addListener<T>(list: { Listener<T> }, fn: Listener<T>): () -> ()
	table.insert(list, fn)
	return function()
		local index = table.find(list, fn)
		if index then
			table.remove(list, index)
		end
	end
end

-- Deferred: a listener's error or yield never reaches the match loop.
local function notify<T>(list: { Listener<T> }, event: T)
	for _, fn in list do
		task.defer(fn, event)
	end
end

-- Server-only hooks for rewards, quests, streaks, leaderboards and analytics.
-- Each returns a function that removes the listener.
function MatchHooks.onRoundEnded(fn: Listener<Result>): () -> ()
	return addListener(roundListeners, fn)
end

function MatchHooks.onMatchEnded(fn: Listener<Result>): () -> ()
	return addListener(matchListeners, fn)
end

function MatchHooks.onPracticeEvent(fn: Listener<PracticeEvent>): () -> ()
	return addListener(practiceListeners, fn)
end

-- The one place that fills the coin and level lines of the result panel. Called once per match for
-- every person still there, before the onMatchEnded listeners. It must not yield for long: a reward
-- that arrives after the result stage is not shown.
function MatchHooks.setResultProvider(fn: ResultProvider?)
	resultProvider = fn
end

function MatchHooks.onParry(fn: Listener<ParryEvent>): () -> ()
	return addListener(parryListeners, fn)
end

function MatchHooks.parried(event: ParryEvent)
	notify(parryListeners, event)
end

function MatchHooks.roundEnded(result: Result)
	notify(roundListeners, result)
end

function MatchHooks.matchEnded(result: Result)
	notify(matchListeners, result)
end

function MatchHooks.practiceEvent(event: PracticeEvent)
	notify(practiceListeners, event)
end

-- Never errors: a broken provider gives the empty reward.
function MatchHooks.rewardFor(result: Result, participant: ResultParticipant): MatchRules.Reward
	local provider = resultProvider
	if provider then
		local ok, value = pcall(provider, result, participant)
		if ok and value then
			return value
		elseif not ok then
			warn(`[DD] {result.matchName} result provider failed: {value}`)
		end
	end
	return MatchRules.emptyReward()
end

return MatchHooks
