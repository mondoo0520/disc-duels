--!strict
-- Counts quest progress from server hooks, hands out claimed rewards, and writes the StringValue Quests
-- the client draws from (an attribute holds 50 characters at most). The client can only name a quest to claim.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local MatchHooks = require(script.Parent.MatchHooks)
local MatchService = require(script.Parent.MatchService)
local Profile = require(script.Parent.Profile)
local LongValue = require(ReplicatedStorage.Shared.LongValue)
local Quests = require(ReplicatedStorage.Shared.Defs.Quests)
local QuestRules = require(script.Parent.QuestRules)
local RateLimit = require(script.Parent.RateLimit)
local RewardRules = require(script.Parent.RewardRules)
local RewardService = require(script.Parent.RewardService)
local SeasonRules = require(script.Parent.SeasonRules)

local REQUEST_INTERVAL = 0.3
local DAY_CHECK = 30
local MAX_ID_LENGTH = 40

local QuestService = {}

local limit = RateLimit.new(REQUEST_INTERVAL)
local started = false

local function today(): number
	return RewardRules.dayOf(os.time())
end

local function writeView(player: Player, profile: Profile.Profile)
	local view = QuestRules.view(profile.quests)
	-- Coins as they would be paid now (a pass may multiply them), so the panel shows the real number.
	for _, list in { view.starter, view.daily } do
		for _, entry in list do
			local def = Quests.get(entry.id)
			if def then
				entry.reward = RewardService.preview(player, "Quest", def.reward)
			end
		end
	end
	LongValue.set(player, "Quests", HttpService:JSONEncode(view))
end

local function refresh(player: Player, profile: Profile.Profile)
	local day = today()
	if QuestRules.needsRefresh(profile.quests, day) then
		DataService.update(player, function(draft: Profile.Profile)
			QuestRules.refresh(draft.quests, day)
		end)
	else
		writeView(player, profile)
	end
end

-- Adds quest progress and lifetime counters in one update.
local function progress(player: Player, amounts: QuestRules.Amounts, stats: { [string]: number }?)
	DataService.update(player, function(draft: Profile.Profile)
		QuestRules.refresh(draft.quests, today())
		QuestRules.add(draft.quests, amounts)
		if stats then
			for name, amount in stats do
				draft.stats[name] = (draft.stats[name] or 0) + amount
			end
		end
	end)
end

-- The person behind a participant who is still in the match.
local function personOf(participant: MatchHooks.ResultParticipant): Player?
	return if participant.isBot or participant.gone then nil else Players:GetPlayerByUserId(participant.id)
end

local function onRoundEnded(result: MatchHooks.Result)
	if result.cancelled then
		return
	end
	for _, participant in result.participants do
		local player = personOf(participant)
		if player then
			local amounts = QuestRules.roundAmounts(result, participant)
			if amounts.daily_rounds > 0 or amounts.daily_bounce > 0 then
				progress(player, amounts, { roundWins = amounts.daily_rounds, bounceHits = amounts.daily_bounce })
			end
		end
	end
end

local function onMatchEnded(result: MatchHooks.Result)
	if result.cancelled then
		return
	end
	for _, participant in result.participants do
		local player = personOf(participant)
		if player then
			progress(player, QuestRules.matchAmounts(result, participant))
		end
	end
end

-- Returns the coins given, nil when there was nothing to claim. `id` comes from the client.
function QuestService.claim(player: Player, id: any): number?
	local reward: number? = nil
	local ok = DataService.update(player, function(draft: Profile.Profile)
		reward = QuestRules.claim(draft.quests, id)
		if reward then
			SeasonRules.gain(draft, os.time(), Config.Season.XpQuest)
		end
	end)
	local base = reward
	if not ok or not base then
		return nil
	end
	local granted = RewardService.grant(player, "Quest", base, id)
	print(`[DD] quest {id} claimed: +{granted} coins`)
	RewardService.onboard(player, 4, "FirstQuestClaim")
	return granted
end

local function onRequest(player: Player, action: any, id: any)
	if not limit.allow(player, os.clock()) then
		return
	end
	if action == "Claim" and type(id) == "string" and #id <= MAX_ID_LENGTH then
		QuestService.claim(player, id)
	end
end

function QuestService.start()
	if started then
		return
	end
	started = true
	DataService.onChanged(writeView)
	DataService.onLoaded(refresh)
	MatchService.onRoundEnded(onRoundEnded)
	MatchService.onMatchEnded(onMatchEnded)
	MatchService.onPracticeEvent(function(event)
		if event.kind ~= "Parry" then -- parries are counted by onParry
			progress(event.player, QuestRules.practiceAmounts(event.kind))
		end
	end)
	MatchService.onParry(function(event)
		if event.player then
			progress(event.player, QuestRules.parryAmounts(event.mode), { parries = 1 })
		end
	end)
	-- The client claims full quests when it is back in the lobby. Someone who leaves straight from a
	-- match never gets there, so full quests are paid on the way out (a daily one would be gone tomorrow).
	DataService.onReleasing(function(player: Player)
		for _, list in { Quests.STARTER, Quests.DAILY } do
			for _, quest in list do
				QuestService.claim(player, quest.id)
			end
		end
	end)
	-- starter_shop: a cosmetic bought with coins. The shop is looked up here and behind pcall so quests
	-- still work when the shop module is broken.
	local hooked, message = pcall(function()
		local shop = (require :: any)(script.Parent.ShopService)
		shop.onBought(function(player: Player)
			progress(player, { starter_shop = 1 })
		end)
	end)
	if not hooked then
		warn(`[DD] quests: shop purchases are not counted: {message}`)
	end
	-- Passes are known only after the profile, and VIP changes what a quest pays.
	local watching, reason = pcall(function()
		local products = (require :: any)(script.Parent.ProductService)
		products.onPassesChanged(function(player: Player)
			local profile = DataService.get(player)
			if profile then
				writeView(player, profile)
			end
		end)
	end)
	if not watching then
		warn(`[DD] quests: pass rewards show late: {reason}`)
	end
	local request = ReplicatedStorage.Shared.Remotes.QuestRequest :: RemoteEvent
	request.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		limit.forget(player)
	end)
	-- New daily quests at midnight UTC for people who are already here.
	task.spawn(function()
		while true do
			task.wait(DAY_CHECK)
			for _, player in Players:GetPlayers() do
				local profile = DataService.get(player)
				if profile and QuestRules.needsRefresh(profile.quests, today()) then
					refresh(player, profile)
				end
			end
		end
	end)
end

return QuestService
