--!strict
-- What the law of a player's country allows (PolicyService). Asked once per visit. Unknown counts as forbidden.

local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")

export type Policy = { boxes: boolean, trade: boolean } -- paid random items, handing bought things to others

local WAITS = { 1, 3, 9 }
local NOTHING: Policy = { boxes = false, trade = false }

local PolicyCheck = {}

local known: { [Player]: Policy } = {}
local listeners: { (player: Player) -> () } = {}
local started = false

function PolicyCheck.get(player: Player): Policy
	return known[player] or NOTHING
end

function PolicyCheck.onKnown(fn: (player: Player) -> ())
	table.insert(listeners, fn)
end

local function ask(player: Player)
	for attempt = 0, #WAITS do
		if attempt > 0 then
			task.wait(WAITS[attempt])
		end
		if player.Parent ~= Players then
			return
		end
		local ok, info = pcall(function(): any
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and type(info) == "table" and player.Parent == Players then
			known[player] = {
				boxes = info.ArePaidRandomItemsRestricted == false,
				trade = info.IsPaidItemTradingAllowed == true,
			}
			for _, fn in listeners do
				task.spawn(fn, player)
			end
			return
		end
	end
	warn("[DD] policy: no answer, paid boxes and gifts stay closed for one player")
end

function PolicyCheck.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(ask)
	Players.PlayerRemoving:Connect(function(player: Player)
		known[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(ask, player)
	end
end

return PolicyCheck
