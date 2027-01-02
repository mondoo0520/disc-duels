--!strict
-- Server side of the shop: the ShopRequest remote, buying with coins, wearing, and the Owned value.
-- The client sends ids only. Prices come from the catalog, ownership from the profile and the passes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics) :: any
local LongValue = require(ReplicatedStorage.Shared.LongValue) :: any
local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.DataService) :: any
local EquipService = require(script.Parent.EquipService)
local ProductService = require(script.Parent.ProductService)
local RateLimit = require(script.Parent.RateLimit)
local RewardRules = require(script.Parent.RewardRules) :: any
local RewardService = require(script.Parent.RewardService) :: any
local ShopRules = require(script.Parent.ShopRules)

local REQUEST_INTERVAL = 0.3
local MAX_LENGTH = 40 -- of every string a client sends
local FUNNEL = "Shop"
local TRACK_STEPS = { "Opened Shop", "Picked Item" } -- the client reports these two
local BOUGHT_STEP = 3
local FIRST_PURCHASE_STEP = 5 -- of the onboarding funnel

export type Result = {
	action: string, -- Buy, Equip, Prompt, or Purchased (a Robux purchase went through)
	ok: boolean,
	kind: string?,
	id: string?,
	key: string?,
	reason: string?,
	short: number?, -- missing coins, with NotEnough
}

local ShopService = {}

local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local trackLimit = RateLimit.new(REQUEST_INTERVAL) -- apart, so opening the shop never blocks a purchase
local refusalLimit = RateLimit.new(REQUEST_INTERVAL) -- a flood gets one TooFast answer per interval
local shortNoted: { [Player]: { [string]: boolean } } = {}
local started = false
local boughtListeners: { (player: Player, item: any) -> () } = {}

local function find(kind: string, id: string): any
	return if Cosmetics.exists(kind, id) then Cosmetics.get(kind, id) else nil
end

-- The best level ever: a rebirth takes no reward away.
local function levelOf(profile: any): number
	return math.max((RewardRules.level(profile.xp)), profile.bestLevel)
end

-- Writes Owned and what the player wears. Something not owned shows as the default, but the profile keeps the
-- choice: pass ownership arrives later than the profile, and the choice must survive that gap.
local function refresh(player: Player, profile: any)
	local level, passes = levelOf(profile), ProductService.passes(player)
	local owned = {}
	for _, kind in ShopRules.KINDS do
		local ids = ShopRules.ownedString(Cosmetics.list(kind), profile, level, passes)
		if ids ~= "" then
			table.insert(owned, ids)
		end
		local id = profile.equip[kind]
		if not ShopRules.judgeEquip(find(kind, id), profile, level, passes) then
			id = Cosmetics.defaultId(kind)
		end
		EquipService.set(player, kind, id)
	end
	LongValue.set(player, "Owned", table.concat(owned, ",")) -- an attribute holds 50 characters at most
end

-- Where players run out of coins, once per item and visit.
local function noteShort(player: Player, id: string, short: number)
	local noted = shortNoted[player]
	if not noted then
		noted = {}
		shortNoted[player] = noted
	end
	if not noted[id] then
		noted[id] = true
		Analytics.custom(player, "ShopNotEnough", short)
	end
end

local function buy(player: Player, kind: string, id: string): (boolean, string?, number?)
	local profile = DataService.get(player)
	if not profile then
		return false, "NotReady"
	end
	local item = find(kind, id)
	local ok, reason, short = ShopRules.judgeBuy(item, profile, levelOf(profile), ProductService.passes(player))
	if not ok then
		if short then
			noteShort(player, id, short)
		end
		return false, reason, short
	end

	-- No yield from the payment to the item.
	if not RewardService.spend(player, item.price, "Shop", item.id) then
		return false, "NotEnough"
	end
	local wrote = DataService.update(player, function(data: any)
		data.owned[item.id] = true
	end)
	if not wrote then
		warn("[DD] shop: item not written, coins returned")
		RewardService.grant(player, "Purchase", item.price, "Refund") -- "Purchase" has no multiplier
		return false, "NotReady"
	end
	Analytics.funnel(player, FUNNEL, BOUGHT_STEP, "Bought Item")
	Analytics.onboarding(player, FIRST_PURCHASE_STEP, "First Purchase")
	print(`[DD] shop: bought {item.id} for {item.price}`)
	for _, listener in boughtListeners do
		task.spawn(listener, player, item)
	end
	return true
end

local function equip(player: Player, kind: string, id: string): (boolean, string?)
	local profile = DataService.get(player)
	if not profile then
		return false, "NotReady"
	end
	local ok, reason =
		ShopRules.judgeEquip(find(kind, id), profile, levelOf(profile), ProductService.passes(player))
	if not ok then
		return false, reason
	end
	if profile.equip[kind] ~= id then
		local wrote = DataService.update(player, function(data: any)
			data.equip[kind] = id
		end)
		if not wrote then
			return false, "NotReady"
		end
	end
	EquipService.set(player, kind, id)
	return true
end

local function isText(value: unknown): boolean
	return type(value) == "string" and #value > 0 and #value <= MAX_LENGTH
end

-- Malformed requests get no answer: our own client never sends them.
local function onRequest(player: Player, action: unknown, a: unknown, b: unknown)
	if action == "Track" then
		if (a == 1 or a == 2) and trackLimit.allow(player, os.clock()) then
			Analytics.funnel(player, FUNNEL, a :: number, TRACK_STEPS[a :: number])
		end
		return
	end

	local result: Result
	if action == "Prompt" then
		if not isText(a) then
			return
		end
		result = { action = "Prompt", key = a :: string, ok = false }
	elseif action == "Buy" or action == "Equip" then
		if not isText(a) or not isText(b) then
			return
		end
		result = { action = action :: string, kind = a :: string, id = b :: string, ok = false }
	else
		return
	end

	local remote = ReplicatedStorage.Shared.Remotes.ShopResult
	if not requestLimit.allow(player, os.clock()) then
		if refusalLimit.allow(player, os.clock()) then
			result.reason = "TooFast"
			remote:FireClient(player, result)
		end
		return
	end

	if action == "Prompt" then
		if DataService.get(player) then
			result.ok, result.reason = ProductService.prompt(player, a)
		else
			result.reason = "NotReady"
		end
	elseif action == "Buy" then
		result.ok, result.reason, result.short = buy(player, a :: string, b :: string)
	else
		result.ok, result.reason = equip(player, a :: string, b :: string)
	end
	remote:FireClient(player, result)
end

local function onPlayerAdded(player: Player)
	Analytics.onboarding(player, 1, "Joined")
end

-- `fn` runs after a cosmetic was bought with coins (not for Robux purchases).
function ShopService.onBought(fn: (player: Player, item: any) -> ())
	table.insert(boughtListeners, fn)
end

function ShopService.start()
	if started then
		return
	end
	started = true

	DataService.onLoaded(refresh)
	DataService.onChanged(refresh)
	ProductService.onPassesChanged(function(player: Player)
		local profile = DataService.get(player)
		if profile then
			refresh(player, profile)
		end
	end)
	ProductService.onPurchased(function(player: Player, key: string)
		local result: Result = { action = "Purchased", key = key, ok = true }
		ReplicatedStorage.Shared.Remotes.ShopResult:FireClient(player, result)
	end)

	ReplicatedStorage.Shared.Remotes.ShopRequest.OnServerEvent:Connect(onRequest)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		requestLimit.forget(player)
		trackLimit.forget(player)
		refusalLimit.forget(player)
		shortNoted[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return ShopService
