--!strict
-- What a match pays and how levels grow. Pure: numbers come from Config.Reward, nothing is stored here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MatchHooks = require(script.Parent.MatchHooks)
local MatchRules = require(script.Parent.MatchRules)

local R = Config.Reward

-- The part of a profile a match result depends on.
export type State = {
	streak: number,
	xp: number, -- total
	botDay: { day: number, matches: number },
	today: number, -- UTC day number
	xpFactor: number?, -- from the experience chain
}

export type Outcome = {
	won: boolean,
	lost: boolean, -- false for a draw
	streak: number, -- after the match
	botDay: { day: number, matches: number }, -- after the match
	lines: { MatchRules.RewardLine }, -- without Double
	base: number, -- coins before multipliers
	xpGain: number,
	seasonGain: number, -- battle pass experience
	xp: number, -- total after the match
	levelsGained: number,
}

local RewardRules = {}

function RewardRules.dayOf(unixTime: number): number
	return math.floor(unixTime / 86400)
end

-- Levels ---------------------------------------------------------------------

-- Experience from `level` to the next one.
local function stepOf(level: number): number
	return R.XpBase + R.XpStep * (level - 1)
end

-- At the top level the bar is full: inLevel == toNext.
function RewardRules.level(xp: number): (number, number, number)
	local level, rest = 1, xp
	while level < R.MaxLevel do
		local need = stepOf(level)
		if rest < need then
			return level, rest, need
		end
		rest -= need
		level += 1
	end
	local last = stepOf(R.MaxLevel - 1)
	return level, last, last
end

-- Total experience at which `level` begins.
function RewardRules.xpForLevel(level: number): number
	local total = 0
	for n = 1, math.clamp(math.floor(level), 1, R.MaxLevel) - 1 do
		total += stepOf(n)
	end
	return total
end

-- Matches --------------------------------------------------------------------

-- nil when the match does not count: cancelled, or the participant is a bot.
function RewardRules.match(
	result: MatchHooks.Result,
	participant: MatchHooks.ResultParticipant,
	state: State
): Outcome?
	if result.cancelled or participant.isBot then
		return nil
	end
	local played = if state.botDay.day == state.today then state.botDay.matches else 0
	local botDay = { day = state.today, matches = played }
	if participant.gone then -- leaving is a loss without pay
		return {
			won = false,
			lost = true,
			streak = 0,
			botDay = botDay,
			lines = {},
			base = 0,
			xpGain = 0,
			seasonGain = 0,
			xp = state.xp,
			levelsGained = 0,
		}
	end

	local won = result.winner == participant.team
	local lost = result.winner ~= 0 and not won
	local streak = if won then state.streak + 1 elseif lost then 0 else state.streak
	local rounds = result.scores[participant.team] or 0
	local factor = 1
	if result.isBotMatch then
		botDay.matches += 1
		factor = if botDay.matches > R.BotDailyFull then R.BotOverFactor else R.BotFactor
	end

	local bonus = if won and streak >= 2 then math.min(R.StreakMax, R.StreakStep * (streak - 1)) else 0
	local lines: { MatchRules.RewardLine } = {
		{ id = "RoundWins", count = rounds, coins = math.floor(rounds * R.RoundWin * factor) },
		{ id = "Played", count = 1, coins = math.floor(R.Played * factor) },
		{ id = "Win", count = if won then 1 else 0, coins = if won then math.floor(R.Win * factor) else 0 },
		{ id = "Streak", count = if won then streak else 0, coins = math.floor(bonus * factor) },
	}
	local base = 0
	for _, line in lines do
		base += line.coins
	end

	local xpGain = R.XpPlayed + (if won then R.XpWin else 0) + rounds * R.XpRoundWin
	if result.isBotMatch then
		xpGain = math.floor(xpGain * R.BotFactor)
	end
	xpGain = math.floor(xpGain * (state.xpFactor or 1) + 1e-6)
	local S = Config.Season
	local seasonGain = math.floor((S.XpPlayed + (if won then S.XpWin else 0) + rounds * S.XpRoundWin) * factor)
	local before = RewardRules.level(state.xp)
	local after = RewardRules.level(state.xp + xpGain)
	return {
		won = won,
		lost = lost,
		streak = streak,
		botDay = botDay,
		lines = lines,
		base = base,
		xpGain = xpGain,
		seasonGain = seasonGain,
		xp = state.xp + xpGain,
		levelsGained = after - before,
	}
end

-- The result panel's table. `granted` is what RewardService.grant really paid for `outcome.base`.
function RewardRules.reward(outcome: Outcome, granted: number): MatchRules.Reward
	local lines = table.clone(outcome.lines)
	local extra = math.max(0, granted - outcome.base)
	if #lines > 0 then
		table.insert(lines, { id = "Double", count = if extra > 0 then 1 else 0, coins = extra })
	end
	local level, inLevel, toNext = RewardRules.level(outcome.xp)
	return {
		lines = lines,
		total = granted,
		doubled = extra > 0,
		xp = { gain = outcome.xpGain, level = level, inLevel = inLevel, toNext = toNext },
	}
end

-- Coins ----------------------------------------------------------------------

-- Bought and debug coins are never multiplied; battle pass, box and rebirth coins are what their window says.
function RewardRules.isMultiplied(reason: string): boolean
	return reason ~= "Purchase" and reason ~= "Debug" and reason ~= "Season" and reason ~= "Growth"
end

-- A whole number of coins, 0 for anything that is not a positive finite number.
function RewardRules.coins(value: any): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value == math.huge then
		return 0
	end
	return math.floor(value + 1e-6) -- a product like 39.9999999 must not lose a coin
end

return RewardRules
