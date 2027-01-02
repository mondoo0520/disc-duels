--!strict
-- Boxes, rebirths and the experience chain (contract 26.5 to 26.7). GrowthRequest takes ("Open", kind), ("Buy", kind) and
-- ("Rebirth"); GrowthResult answers with a table. The client draws from the StringValue Growth.
-- Robux purchases (chain steps, boxes) come in through ProductService.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Growth = require(ReplicatedStorage.Shared.Defs.Growth) :: any
local LongValue = require(ReplicatedStorage.Shared.LongValue)
local Analytics = require(script.Parent.Analytics) :: any
local DataService = require(script.Parent.DataService) :: any
local MatchService = require(script.Parent.MatchService) :: any
local PolicyCheck = require(script.Parent.PolicyCheck)
local ProductService = require(script.Parent.ProductService)
local RateLimit = require(script.Parent.RateLimit)
local RewardRules = require(script.Parent.RewardRules) :: any
local RewardService = require(script.Parent.RewardService) :: any

local REQUEST_INTERVAL = 0.3

export type Result = {
	action: string,
	ok: boolean,
	reason: string?,
	kind: string?,
	id: string?, -- what came out of the box
	duplicate: boolean?,
	coins: number?,
	short: number?,
	rebirth: number?,
}

local GrowthService = {}

local limit = RateLimit.new(REQUEST_INTERVAL)
local rng = Random.new()
local started = false

local function maySell(player: Player): boolean
	return (Growth.SELL_BOXES or RunService:IsStudio()) and PolicyCheck.get(player).boxes
end

local function writeView(player: Player, profile: any)
	LongValue.set(
		player,
		"Growth",
		HttpService:JSONEncode({
			boost = profile.boost,
			rebirth = profile.rebirth,
			need = Growth.rebirthLevel(profile.rebirth),
			boxes = profile.boxes,
			sell = maySell(player),
		})
	)
	player:SetAttribute("Rebirth", profile.rebirth) -- the title over the head is for everybody
end

-- Boxes of the levels reached since the last time.
local function handOut(player: Player, profile: any)
	local level = RewardRules.level(profile.xp)
	if level <= profile.boxLevel then
		return
	end
	DataService.update(player, function(draft: any)
		for reached = draft.boxLevel + 1, level do
			local kind = Growth.boxOfLevel(reached)
			draft.boxes[kind] += 1
		end
		draft.boxLevel = level
	end)
end

local function refresh(player: Player, profile: any)
	writeView(player, profile)
	handOut(player, profile) -- an update brings us back here with the new numbers
end

function GrowthService.open(player: Player, kind: any): Result
	local result: Result = { action = "Open", ok = false, kind = kind }
	local profile = DataService.get(player)
	if not profile then
		result.reason = "NotReady"
		return result
	elseif profile.boxes[kind] < 1 then
		result.reason = "NoBox"
		return result
	end
	local item = Growth.draw(kind, rng:NextNumber())
	local duplicate = profile.owned[item.id] == true
	local ok = DataService.update(player, function(draft: any)
		draft.boxes[kind] -= 1
		draft.owned[item.id] = true
	end)
	if not ok then
		result.reason = "NotReady"
		return result
	end
	result.ok, result.id, result.duplicate = true, item.id, duplicate
	if duplicate then
		result.coins = RewardService.grant(player, "Growth", Growth.DUPLICATE, "duplicate_" .. kind)
	end
	Analytics.custom(player, "BoxOpen" .. kind, item.weight)
	return result
end

function GrowthService.buy(player: Player, kind: any): Result
	local result: Result = { action = "Buy", ok = false, kind = kind }
	local profile = DataService.get(player)
	if not profile then
		result.reason = "NotReady"
	elseif not maySell(player) then
		result.reason = "NotForSale"
	elseif profile.coins < Growth.BOX_PRICE then
		result.reason, result.short = "NotEnough", Growth.BOX_PRICE - profile.coins
	elseif RewardService.spend(player, Growth.BOX_PRICE, "Shop", "box_" .. kind) then
		result.ok = DataService.update(player, function(draft: any)
			draft.boxes[kind] += 1
		end)
		if not result.ok then
			RewardService.grant(player, "Purchase", Growth.BOX_PRICE, "refund")
			result.reason = "NotReady"
		end
	else
		result.reason = "NotReady"
	end
	return result
end

function GrowthService.rebirth(player: Player): Result
	local result: Result = { action = "Rebirth", ok = false }
	local profile = DataService.get(player)
	if not profile then
		result.reason = "NotReady"
		return result
	elseif MatchService.isInMatch(player) then
		result.reason = "InMatch"
		return result
	end
	local level = RewardRules.level(profile.xp)
	if level < Growth.rebirthLevel(profile.rebirth) then
		result.reason = "Level"
		return result
	end
	local done = profile.rebirth + 1
	local ok = DataService.update(player, function(draft: any)
		draft.rebirth = done
		draft.bestLevel = math.max(draft.bestLevel, level)
		draft.xp = 0
		draft.boxLevel = 1
	end)
	if not ok then
		result.reason = "NotReady"
		return result
	end
	result.ok, result.rebirth = true, done
	result.coins = RewardService.grant(player, "Growth", Growth.REBIRTH_COINS, "rebirth")
	Analytics.custom(player, "Rebirth", done)
	Analytics.custom(player, "RebirthHours", math.floor((os.time() - profile.firstSeen) / 3600))
	print(`[DD] growth: rebirth {done} at level {level}`)
	return result
end

-- Chain steps. Somebody who pays for a step that is already behind them gets coins instead.
local function giveBoost(player: Player, product: any): boolean
	local profile = DataService.get(player)
	if not profile then
		return false
	end
	if product.boost <= profile.boost then
		return RewardService.grant(player, "Purchase", product.price * Growth.BOOST_COINS, product.key) > 0
	end
	return DataService.update(player, function(draft: any)
		draft.boost = product.boost
	end)
end

local function onRequest(player: Player, action: unknown, kind: unknown)
	local known = action == "Rebirth" or ((action == "Open" or action == "Buy") and Growth.isBox(kind))
	if not known or not limit.allow(player, os.clock()) then
		return
	end
	local result = if action == "Open"
		then GrowthService.open(player, kind)
		elseif action == "Buy" then GrowthService.buy(player, kind)
		else GrowthService.rebirth(player)
	ReplicatedStorage.Shared.Remotes.GrowthResult:FireClient(player, result)
end

function GrowthService.start()
	if started then
		return
	end
	started = true
	ProductService.addShelf("boost", {
		gate = function(player: Player, product: any): (boolean, string?)
			local profile = DataService.get(player)
			if not profile then
				return false, "NotReady"
			elseif product.boost <= profile.boost then
				return false, "Owned"
			end
			return product.boost == profile.boost + 1, "NotForSale"
		end,
		give = giveBoost,
	})
	ProductService.addShelf("box", {
		gate = function(player: Player): (boolean, string?)
			return maySell(player), "NotForSale"
		end,
		give = function(player: Player, product: any): boolean
			return DataService.update(player, function(draft: any)
				draft.boxes[product.box] += 1
			end)
		end,
	})
	DataService.onLoaded(refresh)
	DataService.onChanged(refresh)
	PolicyCheck.onKnown(function(player: Player)
		local profile = DataService.get(player)
		if profile then
			writeView(player, profile)
		end
	end)
	PolicyCheck.start()
	ReplicatedStorage.Shared.Remotes.GrowthRequest.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(limit.forget)
end

return GrowthService
