--!strict
-- Coins, experience and streaks. `grant` is the only way coins come in, `spend` the only way out.
-- Settles a match once per person: from the result provider (so the panel shows it) or from onMatchEnded.
-- Nothing here yields, so a match result is never late.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local MatchHooks = require(script.Parent.MatchHooks)
local MatchRules = require(script.Parent.MatchRules)
local MatchService = require(script.Parent.MatchService)
local Profile = require(script.Parent.Profile)
local RewardRules = require(script.Parent.RewardRules)

export type Reason = "Match" | "Quest" | "LevelUp" | "Purchase" | "Debug"
export type Multiplier = (player: Player, reason: string) -> number

local KEEP_SETTLED = 50 -- matches remembered against paying twice
local MAX_SLOTS = 4

local RewardService = {}

local multipliers: { [string]: Multiplier } = {}
local settled: { [number]: { [number]: MatchRules.Reward } } = {} -- [last RoundId of the match][UserId]
local settledOrder: { number } = {}
local leftEarly: { [string]: { [number]: boolean } } = {} -- [match name][UserId], loss already counted
local started = false

-- Analytics ------------------------------------------------------------------

-- Analytics belongs to another part and is optional: without it, or when it fails, nothing happens.
local function analytics(method: string, ...: any)
	local module = script.Parent:FindFirstChild("Analytics")
	if not module then
		return
	end
	local ok, err: any = pcall(function(...: any)
		local fn = (require :: any)(module)[method]
		if fn then
			fn(...)
		end
	end, ...)
	if not ok then
		warn(`[DD] analytics {method} failed: {err}`)
	end
end

-- A step of the first-session funnel, once per player ever.
function RewardService.onboard(player: Player, step: number, name: string)
	local profile = DataService.get(player)
	if not profile or profile.onboarding[name] then
		return
	end
	local ok = DataService.update(player, function(draft: Profile.Profile)
		draft.onboarding[name] = true
	end)
	if ok then
		analytics("onboarding", player, step, name)
	end
end

-- Coins ----------------------------------------------------------------------

-- `fn` must not yield. nil removes it. Several multipliers are multiplied together.
function RewardService.setMultiplier(name: string, fn: Multiplier?)
	multipliers[name] = fn :: any
end

local function multiplierFor(player: Player, reason: string): number
	if not RewardRules.isMultiplied(reason) then
		return 1
	end
	local product = 1
	for name, fn in multipliers do
		local ok, value: any = pcall(fn, player, reason)
		if ok and type(value) == "number" and value > 0 and value < math.huge then
			product *= value
		else
			warn(`[DD] multiplier {name} ignored: {value}`)
		end
	end
	return product
end

-- What a grant of `base` would pay right now, without paying it (for showing a reward).
function RewardService.preview(player: Player, reason: Reason, base: number): number
	return RewardRules.coins(RewardRules.coins(base) * multiplierFor(player, reason))
end

-- Returns the coins really given, 0 when the data is not loaded. `sku` (item id or product key) is only
-- for analytics, here and in spend.
function RewardService.grant(player: Player, reason: Reason, base: number, sku: string?): number
	local amount = RewardRules.coins(RewardRules.coins(base) * multiplierFor(player, reason))
	if amount == 0 then
		return 0
	end
	local balance = 0
	local ok = DataService.update(player, function(profile: Profile.Profile)
		profile.coins += amount
		balance = profile.coins
	end)
	if not ok then
		return 0
	end
	analytics("economy", player, "Source", amount, balance, reason, sku)
	return amount
end

-- False when there are not enough coins or the data is not loaded; then nothing changes.
function RewardService.spend(player: Player, amount: number, sink: string, sku: string?): boolean
	local profile = DataService.get(player)
	if not profile or RewardRules.coins(amount) ~= amount or profile.coins < amount then
		return false
	end
	local balance = 0
	local ok = DataService.update(player, function(draft: Profile.Profile)
		draft.coins -= amount
		balance = draft.coins
	end)
	if ok then
		analytics("economy", player, "Sink", amount, balance, sink, sku)
	end
	return ok
end

-- Matches --------------------------------------------------------------------

local function settledFor(roundId: number): { [number]: MatchRules.Reward }
	local entry = settled[roundId]
	if not entry then
		entry = {}
		settled[roundId] = entry
		table.insert(settledOrder, roundId)
		if #settledOrder > KEEP_SETTLED then
			settled[table.remove(settledOrder, 1) :: number] = nil
		end
	end
	return entry
end

local function countLoss(profile: Profile.Profile)
	profile.matches += 1
	profile.losses += 1
	profile.streak = 0
end

-- Pays one person for one match. The second call for the same match returns the first answer.
-- A rematch ends with a new RoundId, so it is a match of its own.
local function settle(result: MatchHooks.Result, participant: MatchHooks.ResultParticipant): MatchRules.Reward?
	if result.cancelled or participant.isBot then
		return nil
	end
	local player = Players:GetPlayerByUserId(participant.id)
	local profile = player and DataService.get(player)
	if not player or not profile then
		return nil
	end
	local entry = settledFor(result.roundId)
	local known = entry[participant.id]
	if known then
		return known
	end
	local early = leftEarly[result.matchName]
	if early and early[participant.id] then
		return nil -- left the game, came back, and the match went on without them
	end
	local outcome = RewardRules.match(result, participant, {
		streak = profile.streak,
		xp = profile.xp,
		botDay = profile.botDay,
		today = RewardRules.dayOf(os.time()),
	})
	if not outcome then
		return nil
	end
	local ok = DataService.update(player, function(draft: Profile.Profile)
		if participant.gone then
			countLoss(draft)
			return
		end
		draft.matches += 1
		draft.wins += if outcome.won then 1 else 0
		draft.losses += if outcome.lost then 1 else 0
		draft.streak = outcome.streak
		draft.bestStreak = math.max(draft.bestStreak, outcome.streak)
		draft.xp = outcome.xp
		draft.botDay = outcome.botDay
	end)
	if not ok then
		return nil
	end
	local granted = RewardService.grant(player, "Match", outcome.base)
	local reward = RewardRules.reward(outcome, granted)
	entry[participant.id] = reward
	if outcome.levelsGained > 0 then
		RewardService.grant(player, "LevelUp", outcome.levelsGained * Config.Reward.LevelUp, "level_" .. reward.xp.level)
	end
	print(
		`[DD] {result.matchName} reward slot{participant.slot}: +{granted} coins, +{outcome.xpGain} xp, `
			.. `level {reward.xp.level}, streak {outcome.streak}{if participant.gone then ", left" else ""}`
	)
	return reward
end

local function matchStarted(player: Player)
	RewardService.onboard(player, 2, "FirstMatchStart")
end

local function onMatchEnded(result: MatchHooks.Result)
	for _, participant in result.participants do
		settle(result, participant)
		local player = if participant.isBot then nil else Players:GetPlayerByUserId(participant.id)
		if player and not result.cancelled and not participant.gone then
			matchStarted(player) -- the data may have come in after the match began
			RewardService.onboard(player, 3, "FirstMatchEnd")
		end
	end
	leftEarly[result.matchName] = nil
end

-- A person who quits the game is no longer here when the match ends: the loss is counted on the way out.
local function onReleasing(player: Player, isClosing: boolean)
	local root = workspace:FindFirstChild("Matches")
	if isClosing or not root then
		return -- a shutdown is nobody's loss
	end
	for _, folder in root:GetChildren() do
		local phase = folder:GetAttribute("Phase")
		if folder:GetAttribute("Mode") == "Practice" or not (phase == "Round" or phase == "RoundEnd") then
			continue
		end
		for slot = 1, MAX_SLOTS do
			if folder:GetAttribute("Slot" .. slot) == player.UserId then
				if DataService.update(player, countLoss) then
					local early = leftEarly[folder.Name] or {}
					early[player.UserId] = true
					leftEarly[folder.Name] = early
					print(`[DD] {folder.Name} slot{slot} quit: counted as a loss`)
				end
				return
			end
		end
	end
end

-- Match starts are read from the folder's Phase: there is no start hook.
local function watchMatch(folder: Instance)
	local function check()
		if folder:GetAttribute("Phase") ~= "Round" or folder:GetAttribute("Mode") == "Practice" then
			return
		end
		for slot = 1, MAX_SLOTS do
			local id = folder:GetAttribute("Slot" .. slot)
			local player = if type(id) == "number" and id > 0 then Players:GetPlayerByUserId(id) else nil
			if player then
				matchStarted(player)
			end
		end
	end
	folder:GetAttributeChangedSignal("Phase"):Connect(check)
	check()
end

function RewardService.start()
	if started then
		return
	end
	started = true
	MatchService.setResultProvider(settle)
	MatchService.onMatchEnded(onMatchEnded)
	DataService.onReleasing(onReleasing)
	task.spawn(function()
		local root = workspace:WaitForChild("Matches", 30)
		if not root then
			warn("[DD] reward: no Matches folder, first match start is not reported")
			return
		end
		root.ChildAdded:Connect(watchMatch)
		for _, folder in root:GetChildren() do
			watchMatch(folder)
		end
	end)
end

return RewardService
