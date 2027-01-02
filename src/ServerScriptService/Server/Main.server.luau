--!strict
-- Server entry point: starts the services in order.
-- The fight (M1 to M3) must run even when a later service is broken, so the M4 services are started
-- one by one behind pcall: a failure is printed and the rest goes on.

local Services = script.Parent.Services

local EquipService = require(Services.EquipService)
local BotService = require(Services.BotService)
local BotAnimator = require(Services.BotAnimator)
local MatchService = require(Services.MatchService)
local DuelPadService = require(Services.DuelPadService)
local DebugService = require(Services.DebugService)

local function startOptional(name: string)
	local ok, message = pcall(function()
		local module = Services:FindFirstChild(name)
		if not module then
			error("module is missing")
		end
		local service = (require :: any)(module)
		service.start()
	end)
	if not ok then
		warn(`[DD] server {name} failed to start: {message}`)
	end
end

EquipService.start()
BotService.start()
BotAnimator.start()
MatchService.start()

-- Coins, quests, shop, products, leaderboards (M4) and saved settings (M5). Listeners first, saved data last: by the time the
-- first profile is loaded every service is already listening.
for _, name in { "RewardService", "QuestService", "ProductService", "ShopService", "GrowthService", "GiftService", "SeasonService", "LeaderboardService", "SettingsService", "MapService", "TutorialService", "DataService" } do
	startOptional(name)
end

DuelPadService.start()
startOptional("TravelService")
task.spawn(startOptional, "EmoteService") -- waits for the folder of the matches
DebugService.start() -- last: it waits for the Simulation modules
