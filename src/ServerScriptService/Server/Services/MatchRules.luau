--!strict
-- Match decisions as plain functions: seats, winners, rematch votes, allowed requests, result payload.
-- No instances and no clock, so ServerStorage.Tests.ServerTests can run it in Edit.

export type Mode = "1v1" | "2v2" | "Practice"

export type RewardLine = { id: string, count: number, coins: number }

-- What a result provider returns. M3 has no rewards, so the default is empty.
export type Reward = {
	lines: { RewardLine },
	total: number,
	doubled: boolean,
	xp: { gain: number, level: number, inLevel: number, toNext: number },
	season: { gain: number, level: number, inLevel: number, toNext: number }?, -- battle pass, nil between seasons
}

export type Payload = {
	matchName: string,
	won: boolean,
	scores: { mine: number, theirs: number },
	lines: { RewardLine },
	total: number,
	doubled: boolean,
	xp: { gain: number, level: number, inLevel: number, toNext: number },
	season: { gain: number, level: number, inLevel: number, toNext: number }?,
}

export type Knockout = {
	slot: number,
	team: number,
	present: boolean,
	koBySlot: number, -- 0 when not knocked out this round, or by a debug KO
	koAt: number,
}

export type Vote = { team: number, isBot: boolean, agreed: boolean }

local SLOTS: { [string]: { number } } = {
	["1v1"] = { 1, 2 },
	["2v2"] = { 1, 2, 3, 4 },
	Practice = { 1, 2 },
}

local MatchRules = {}

function MatchRules.isMode(value: any): boolean
	return type(value) == "string" and SLOTS[value] ~= nil
end

function MatchRules.slotsOf(mode: Mode): { number }
	return SLOTS[mode]
end

function MatchRules.teamOfSlot(slot: number): number
	return if slot % 2 == 1 then 1 else 2
end

-- One slot per entry of `teams`, or nil when a team has more people than the mode allows.
function MatchRules.assignSlots(mode: Mode, teams: { number }): { number }?
	local taken: { [number]: boolean } = {}
	local out: { number } = {}
	for i, team in teams do
		local found: number? = nil
		for _, slot in SLOTS[mode] do
			if not taken[slot] and MatchRules.teamOfSlot(slot) == team then
				found = slot
				break
			end
		end
		if not found then
			return nil
		end
		taken[found] = true
		out[i] = found
	end
	return out
end

-- Random name out of the enabled arenas, nil when there is none. An arena with weight 2 comes twice as often, and `last`
-- comes again only when there is no other.
function MatchRules.pickArena(
	arenas: { { name: string, enabled: boolean, weight: number? } },
	rng: Random,
	last: string?
): string?
	local open: { { name: string, weight: number } } = {}
	local total = 0
	for _, skipLast in { true, false } do
		for _, arena in arenas do
			if arena.enabled and not (skipLast and arena.name == last) then
				local weight = arena.weight or 1
				table.insert(open, { name = arena.name, weight = weight })
				total += weight
			end
		end
		if #open > 0 then
			break
		end
	end
	local roll = rng:NextNumber(0, total)
	for _, arena in open do
		roll -= arena.weight
		if roll <= 0 then
			return arena.name
		end
	end
	return nil
end

-- Team that has reached the winning score, 0 while the match goes on.
function MatchRules.decidedWinner(scores: { number }, winScore: number): number
	if scores[1] >= winScore then
		return 1
	elseif scores[2] >= winScore then
		return 2
	end
	return 0
end

-- Slot shown on the winner screen: the winner behind the last KO, else the lowest winning slot.
-- People who left cannot be shown and count only when nobody else is there.
function MatchRules.showcaseSlot(winner: number, knockouts: { Knockout }): number
	local present: { [number]: boolean } = {}
	local lowest, lowestAny = 0, 0
	for _, k in knockouts do
		if k.team == winner then
			lowestAny = if lowestAny == 0 then k.slot else math.min(lowestAny, k.slot)
			if k.present then
				present[k.slot] = true
				lowest = if lowest == 0 then k.slot else math.min(lowest, k.slot)
			end
		end
	end
	local best, bestAt = 0, -math.huge
	for _, k in knockouts do
		if k.team ~= winner and present[k.koBySlot] and k.koAt > bestAt then
			best, bestAt = k.koBySlot, k.koAt
		end
	end
	return if best ~= 0 then best elseif lowest ~= 0 then lowest else lowestAny
end

-- `votes` holds only participants who are still there. Bots always agree.
-- With nobody left on one side there is no opponent, so agreeing leads to the lobby.
function MatchRules.resultDecision(votes: { Vote }, timedOut: boolean): "Wait" | "Rematch" | "ToLobby"
	local people, agreed = 0, 0
	local has1, has2 = false, false
	for _, vote in votes do
		has1 = has1 or vote.team == 1
		has2 = has2 or vote.team == 2
		if not vote.isBot then
			people += 1
			if vote.agreed then
				agreed += 1
			end
		end
	end
	if people == 0 or timedOut then
		return "ToLobby"
	elseif agreed < people then
		return "Wait"
	end
	return if has1 and has2 then "Rematch" else "ToLobby"
end

-- Which MatchRequest actions a participant may use right now. `action` comes from the client.
-- `alone`: there is no other person in the match, so nobody is left standing when they go.
function MatchRules.canRequest(action: any, mode: string, phase: string, alone: boolean?): boolean
	if action == "Rematch" or action == "ToLobby" then
		return mode ~= "Practice" and phase == "Result"
	elseif action == "Leave" then
		if mode == "Practice" then
			return phase ~= "Closing"
		end
		return alone == true and (phase == "Round" or phase == "RoundEnd")
	end
	return false
end

-- What a KO of the practice bot counts as. nil for a KO that was not made by the player.
function MatchRules.practiceHit(koBySlot: number, koBounces: number, playerSlot: number): ("Hit" | "BounceHit")?
	if koBySlot ~= playerSlot then
		return nil
	end
	return if koBounces > 0 then "BounceHit" else "Hit"
end

function MatchRules.emptyReward(): Reward
	return {
		lines = {},
		total = 0,
		doubled = false,
		xp = { gain = 0, level = 1, inLevel = 0, toNext = 100 },
	}
end

-- The MatchResult remote's table, seen from `team`.
function MatchRules.payload(
	matchName: string,
	winner: number,
	scores: { number },
	team: number,
	reward: Reward
): Payload
	return {
		matchName = matchName,
		won = winner == team,
		scores = { mine = scores[team], theirs = scores[3 - team] },
		lines = reward.lines,
		total = reward.total,
		doubled = reward.doubled,
		xp = reward.xp,
		season = reward.season,
	}
end

return MatchRules
