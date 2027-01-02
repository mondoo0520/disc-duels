--!strict
-- Battle pass rules on a profile: experience in, rewards out. Pure: the caller passes the clock and the open rows.
-- Everything here changes the draft of one DataService.update, so a reward is marked and handed out together.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Seasons = require(ReplicatedStorage.Shared.Defs.Seasons)

export type Haul = { coins: number, items: { string } }
export type Progress = { gain: number, level: number, inLevel: number, toNext: number }

local SeasonRules = {}

-- Progress of one season, never nil. Not stored until something changes.
function SeasonRules.state(profile: any, id: number): Seasons.State
	return profile.seasons[tostring(id)] or { xp = 0, claimed = {}, endless = 0 }
end

local function open(draft: any, id: number): Seasons.State
	local state = SeasonRules.state(draft, id)
	draft.seasons[tostring(id)] = state
	return state
end

-- Adds experience to the running season. nil when there is none.
function SeasonRules.gain(draft: any, now: number, amount: number): Progress?
	local season = Seasons.shown(now)
	if not season or not Seasons.isLive(season, now) then
		return nil
	end
	local state = open(draft, season.id)
	state.xp += math.max(0, math.floor(amount))
	local level, inLevel, toNext = Seasons.levelOf(state.xp)
	return { gain = amount, level = level, inLevel = inLevel, toNext = toNext }
end

function SeasonRules.newHaul(): Haul
	return { coins = 0, items = {} }
end

-- Takes one reward into `haul`. False, and nothing changes, when it is not there to take. `row` and `level` may come
-- from the client.
function SeasonRules.claim(draft: any, season: Seasons.Season, rows: Seasons.Rows, row: any, level: any, haul: Haul): boolean
	if not table.find(Seasons.ROWS, row) or type(level) ~= "number" or level % 1 ~= 0 then
		return false
	end
	if not Seasons.canClaim(SeasonRules.state(draft, season.id), rows, row, level) then
		return false
	end
	open(draft, season.id).claimed[Seasons.key(row, level)] = true
	local reward = Seasons.reward(season, row, level)
	if reward.id then
		draft.owned[reward.id] = true
		table.insert(haul.items, reward.id)
	else
		haul.coins += reward.coins or 0
	end
	return true
end

function SeasonRules.claimEndless(draft: any, season: Seasons.Season, coinsEach: number, haul: Haul): boolean
	local ready = Seasons.endlessReady(SeasonRules.state(draft, season.id))
	if ready == 0 then
		return false
	end
	open(draft, season.id).endless += ready
	haul.coins += ready * coinsEach
	return true
end

function SeasonRules.claimAll(draft: any, season: Seasons.Season, rows: Seasons.Rows, coinsEach: number, haul: Haul): boolean
	local any = false
	for level = 1, (Seasons.levelOf(SeasonRules.state(draft, season.id).xp)) do
		for _, row in Seasons.ROWS do
			any = SeasonRules.claim(draft, season, rows, row, level, haul) or any
		end
	end
	return SeasonRules.claimEndless(draft, season, coinsEach, haul) or any
end

return SeasonRules
