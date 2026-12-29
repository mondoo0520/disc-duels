--!strict
-- The only caller of AnalyticsService. Nothing here yields or throws, so game code can call it anywhere.
-- Roblox does not record events sent from Studio, so in Studio each event is printed as well.

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CURRENCY = "Coins"

local TRANSACTION = Enum.AnalyticsEconomyTransactionType

-- Our reason -> the transaction type of the dashboard. Without a sku the reason itself becomes the sku,
-- which is what tells match, quest and level coins apart there.
local TRANSACTIONS: { [string]: string } = {
	Match = TRANSACTION.Gameplay.Name,
	Quest = TRANSACTION.Gameplay.Name,
	LevelUp = TRANSACTION.Gameplay.Name,
	Purchase = TRANSACTION.IAP.Name,
	Shop = TRANSACTION.Shop.Name,
}

local Analytics = {}

local isStudio = RunService:IsStudio()
local sessions: { [Player]: string } = {} -- funnel session id, one per visit
local logged: { [Player]: { [string]: boolean } } = {} -- funnel steps already sent in this visit

local function send(line: string, fn: () -> ())
	if isStudio then
		print(`[DD] analytics {line}`)
	end
	local ok, err = pcall(fn)
	if not ok then
		warn(`[DD] analytics failed: {err}`)
	end
end

-- Repeated steps do not count on the dashboard but still use the rate limit.
local function isFirst(player: Player, key: string): boolean
	local seen = logged[player]
	if not seen then
		seen = {}
		logged[player] = seen
	end
	if seen[key] then
		return false
	end
	seen[key] = true
	return true
end

-- `balance` is the balance after the change, `amount` is positive in both directions.
function Analytics.economy(player: Player, flow: string, amount: number, balance: number, reason: string, sku: string?)
	if amount <= 0 then
		return
	end
	local kind = TRANSACTIONS[reason] or reason
	local item = sku or reason
	send(`economy {flow} {amount} -> {balance} {kind}/{item}`, function()
		if reason == "Debug" then
			return -- printed only: test coins would spoil the charts
		end
		AnalyticsService:LogEconomyEvent(
			player,
			if flow == "Sink" then Enum.AnalyticsEconomyFlowType.Sink else Enum.AnalyticsEconomyFlowType.Source,
			CURRENCY,
			amount,
			balance,
			kind,
			item
		)
	end)
end

-- Each step is sent once per visit.
function Analytics.funnel(player: Player, funnel: string, step: number, name: string)
	if not isFirst(player, `{funnel}:{step}`) then
		return
	end
	local session = sessions[player]
	if not session then
		session = HttpService:GenerateGUID(false)
		sessions[player] = session
	end
	send(`funnel {funnel} {step} {name}`, function()
		AnalyticsService:LogFunnelStepEvent(player, funnel, session, step, name)
	end)
end

-- The first five minutes. Roblox keeps only the first time a player reaches a step.
function Analytics.onboarding(player: Player, step: number, name: string)
	if not isFirst(player, `onboarding:{step}`) then
		return
	end
	send(`onboarding {step} {name}`, function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

function Analytics.custom(player: Player, name: string, value: number?)
	send(`custom {name} {value or 1}`, function()
		AnalyticsService:LogCustomEvent(player, name, value or 1)
	end)
end

Players.PlayerRemoving:Connect(function(player: Player)
	-- Deferred: the last events of a leaving player may still be on their way.
	task.delay(5, function()
		sessions[player] = nil
		logged[player] = nil
	end)
end)

return Analytics
