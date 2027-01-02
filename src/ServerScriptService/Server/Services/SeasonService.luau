--!strict
-- Battle pass on the server (contract 25.4): hands out rewards and writes the StringValue Season the client draws from.
-- Experience comes in with match results (RewardService) and claimed missions (QuestService). Rows are game passes, so
-- ProductService knows who owns them. The client can only name a reward to take.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local LongValue = require(ReplicatedStorage.Shared.LongValue)
local ProductService = require(script.Parent.ProductService)
local RateLimit = require(script.Parent.RateLimit)
local RewardService = require(script.Parent.RewardService)
local SeasonRules = require(script.Parent.SeasonRules)
local Seasons = require(ReplicatedStorage.Shared.Defs.Seasons)

local REQUEST_INTERVAL = 0.3
local CHECK = 20 -- seconds between looks at the calendar

local SeasonService = {}

local limit = RateLimit.new(REQUEST_INTERVAL)
local started = false

local function rowsOf(player: Player, season: Seasons.Season): Seasons.Rows
	return Seasons.rows(season, function(key: string): boolean
		return ProductService.owns(player, key)
	end)
end

local function writeView(player: Player, profile: any)
	local now = os.time()
	local season = Seasons.shown(now)
	if not season then
		LongValue.set(player, "Season", "")
		return
	end
	local state = SeasonRules.state(profile, season.id)
	local claimed = {}
	for key in state.claimed do
		table.insert(claimed, key)
	end
	table.sort(claimed)
	LongValue.set(
		player,
		"Season",
		HttpService:JSONEncode({
			id = season.id,
			live = Seasons.isLive(season, now),
			xp = state.xp,
			claimed = claimed,
			endless = state.endless,
			rows = rowsOf(player, season),
		})
	)
end

-- Runs one claim and pays its coins. No yield in between. nil when there was nothing to take.
local function take(player: Player, season: Seasons.Season, fn: (draft: any, haul: SeasonRules.Haul) -> boolean): SeasonRules.Haul?
	local haul = SeasonRules.newHaul()
	local took = false
	local ok = DataService.update(player, function(draft: any)
		took = fn(draft, haul)
	end)
	if not ok or not took then
		return nil
	end
	if haul.coins > 0 then
		RewardService.grant(player, "Season", haul.coins, "season_" .. season.id)
	end
	print(`[DD] season {season.id} claimed: +{haul.coins} coins, {#haul.items} cosmetics`)
	return haul
end

-- Rewards of seasons that are over go to their owner by themselves. Row ownership may arrive later than the
-- profile: this runs again then, and only what is newly open is left to take.
local function settleOld(player: Player, profile: any)
	local shown = Seasons.shown(os.time())
	for _, season in Seasons.LIST do
		if shown and season.id ~= shown.id and profile.seasons[tostring(season.id)] then
			local rows = rowsOf(player, season)
			if Seasons.waiting(SeasonRules.state(profile, season.id), rows) > 0 then
				take(player, season, function(draft, haul)
					return SeasonRules.claimAll(draft, season, rows, Config.Season.EndlessCoins, haul)
				end)
			end
		end
	end
end

local function refresh(player: Player, profile: any)
	writeView(player, profile)
	settleOld(player, profile)
end

-- `action` and the rest come from the client.
function SeasonService.claim(player: Player, action: any, row: any, level: any): SeasonRules.Haul?
	local season = Seasons.shown(os.time())
	if not season then
		return nil
	end
	return take(player, season, function(draft, haul)
		local rows = rowsOf(player, season)
		if action == "Claim" then
			return SeasonRules.claim(draft, season, rows, row, level, haul)
		elseif action == "ClaimEndless" then
			return SeasonRules.claimEndless(draft, season, Config.Season.EndlessCoins, haul)
		elseif action == "ClaimAll" then
			return SeasonRules.claimAll(draft, season, rows, Config.Season.EndlessCoins, haul)
		end
		return false
	end)
end

function SeasonService.start()
	if started then
		return
	end
	started = true
	DataService.onChanged(writeView)
	DataService.onLoaded(refresh)
	ProductService.onPassesChanged(function(player: Player)
		local profile = DataService.get(player)
		if profile then
			refresh(player, profile)
		end
	end)
	local remotes = ReplicatedStorage.Shared.Remotes
	remotes.SeasonRequest.OnServerEvent:Connect(function(player: Player, action: any, row: any, level: any)
		if not limit.allow(player, os.clock()) then
			return
		end
		local haul = SeasonService.claim(player, action, row, level)
		remotes.SeasonResult:FireClient(
			player,
			if haul then { ok = true, coins = haul.coins, items = haul.items } else { ok = false, coins = 0, items = {} }
		)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		limit.forget(player)
	end)
	-- A season starts or ends while people are here.
	task.spawn(function()
		local last = ""
		while true do
			local now = os.time()
			local season = Seasons.shown(now)
			local mark = if season then `{season.id} {Seasons.isLive(season, now)}` else "none"
			if mark ~= last then
				last = mark
				for _, player in Players:GetPlayers() do
					local profile = DataService.get(player)
					if profile then
						refresh(player, profile)
					end
				end
			end
			task.wait(CHECK)
		end
	end)
end

return SeasonService
