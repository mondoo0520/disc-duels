--!strict
-- Presents (contract 26.8). GiftRequest takes ("Send", userId, giftKey): opens the Roblox purchase window; ("Give", userId,
-- entryId): hands on something that waits in the locker; ("Use", entryId): keeps it. GiftResult answers, and tells the
-- other one what came. What is bought goes into the buyer's locker first, so nothing is lost when somebody leaves.

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LongValue = require(ReplicatedStorage.Shared.LongValue)
local Products = require(ReplicatedStorage.Shared.Defs.Products) :: any
local Analytics = require(script.Parent.Analytics) :: any
local DataService = require(script.Parent.DataService) :: any
local PolicyCheck = require(script.Parent.PolicyCheck)
local ProductService = require(script.Parent.ProductService)
local RateLimit = require(script.Parent.RateLimit)
local RewardService = require(script.Parent.RewardService) :: any

local REQUEST_INTERVAL = 1
local MAX_LENGTH = 64

local GiftService = {}

local limit = RateLimit.new(REQUEST_INTERVAL)
local wanted: { [Player]: { target: Player, key: string } } = {} -- who the open purchase window is for
local started = false

local function isReady(player: Player): boolean
	return DataService.get(player) ~= nil and player:GetAttribute("DataReady") == true
end

-- The price level follows the country. Somebody where things are cheap must not buy for somebody where they are not.
local function pricesAllow(sender: Player, target: Player): boolean
	local ok, list = pcall(function(): any
		return (MarketplaceService :: any):GetUsersPriceLevelsAsync({ sender.UserId, target.UserId })
	end)
	local levels: { [number]: number } = {}
	if ok and type(list) == "table" then
		for _, info in list do
			levels[tonumber(info.UserId) or 0] = info.PriceLevel
		end
	end
	local mine, theirs = levels[sender.UserId], levels[target.UserId]
	if not mine or not theirs then
		return RunService:IsStudio() -- no prices there; on Roblox an unknown price closes the gift
	end
	return mine >= theirs
end

-- Yields. Everything that can be said before money moves.
local function judge(sender: Player, target: Player?, giftKey: any): (boolean, string?)
	local product = Products.get(giftKey)
	local content = if product and product.gift then Products.get(product.gift) else nil
	if not content then
		return false, "Unknown"
	elseif not target or target == sender or target.Parent ~= Players then
		return false, "Gone"
	elseif not isReady(sender) or not isReady(target) then
		return false, "NotReady"
	elseif content.kind == "Pass" and ProductService.owns(target, content.key) then
		return false, "Has"
	elseif not PolicyCheck.get(sender).trade or not PolicyCheck.get(target).trade then
		return false, "Country"
	elseif not pricesAllow(sender, target) then
		return false, "Price"
	end
	return true
end

local function receive(player: Player, content: any): boolean
	if content.coins then
		return RewardService.grant(player, "Purchase", content.coins, "gift_" .. content.key) > 0
	end
	local ok = DataService.update(player, function(draft: any)
		draft.gifts.passes[content.key] = true
	end)
	if ok then
		ProductService.grantPass(player, content.key)
	end
	return ok
end

local function findEntry(player: Player, id: string): any
	local profile = DataService.get(player)
	if profile then
		for _, entry in profile.gifts.locker do
			if entry.id == id then
				return entry
			end
		end
	end
	return nil
end

-- From the locker of one to the other (or to the same person). No yield between the two profiles.
local function hand(sender: Player, target: Player, id: string): (boolean, string?)
	local entry = findEntry(sender, id)
	local product = if entry then Products.get(entry.key) else nil
	local content = if product and product.gift then Products.get(product.gift) else nil
	if not content then
		return false, "Unknown"
	elseif not isReady(target) then
		return false, "NotReady"
	elseif content.kind == "Pass" and ProductService.owns(target, content.key) then
		return false, "Has"
	elseif not receive(target, content) then
		return false, "NotReady"
	end
	DataService.update(sender, function(draft: any)
		for index, item in draft.gifts.locker do
			if item.id == id then
				table.remove(draft.gifts.locker, index)
				break
			end
		end
	end)
	task.spawn(DataService.save, target)
	if target ~= sender then
		task.spawn(DataService.save, sender)
		Analytics.custom(sender, "GiftSent", product.price)
		ReplicatedStorage.Shared.Remotes.GiftResult:FireClient(target, {
			action = "Received",
			ok = true,
			key = content.key,
			from = sender.DisplayName,
		})
		print(`[DD] gift: {content.key} delivered`)
	end
	return true
end

local function answer(player: Player, action: string, ok: boolean, reason: string?, key: string?, to: string?)
	ReplicatedStorage.Shared.Remotes.GiftResult:FireClient(
		player,
		{ action = action, ok = ok, reason = if ok then nil else reason, key = key, to = to }
	)
end

local function isText(value: unknown): boolean
	return type(value) == "string" and #value > 0 and #value <= MAX_LENGTH
end

local function onRequest(player: Player, action: unknown, a: unknown, b: unknown)
	if not limit.allow(player, os.clock()) then
		return
	end
	if action == "Use" and isText(a) then
		local entry = findEntry(player, a :: string)
		local ok, reason = hand(player, player, a :: string)
		answer(player, "Use", ok, reason, if entry then entry.key else nil)
		return
	end
	if (action ~= "Send" and action ~= "Give") or type(a) ~= "number" or not isText(b) then
		return
	end
	local target = Players:GetPlayerByUserId(a)
	local entry = if action == "Give" then findEntry(player, b :: string) else nil
	local key = if action == "Send" then b :: string elseif entry then entry.key else ""
	local ok, reason = judge(player, target, key)
	if player.Parent ~= Players then
		return
	end
	if ok and target and action == "Give" then
		ok, reason = hand(player, target, b :: string)
	elseif ok and target then
		wanted[player] = { target = target, key = key }
		ok, reason = ProductService.prompt(player, key)
	end
	answer(player, action :: string, ok, reason, key, if target then target.DisplayName else nil)
end

-- The receipt has just put the gift into the locker: on to the person it was meant for.
local function onPurchased(player: Player, key: string)
	local product = Products.get(key)
	if not product or not product.gift then
		return
	end
	local want = wanted[player]
	wanted[player] = nil
	local profile = DataService.get(player)
	if want and want.key == key and profile and want.target.Parent == Players then
		for index = #profile.gifts.locker, 1, -1 do
			local entry = profile.gifts.locker[index]
			if entry.key == key then
				local ok = hand(player, want.target, entry.id)
				answer(player, if ok then "Sent" else "Kept", true, nil, key, want.target.DisplayName)
				return
			end
		end
	end
	answer(player, "Kept", true, nil, key)
end

local function refresh(player: Player, profile: any)
	for key in profile.gifts.passes do
		ProductService.grantPass(player, key)
	end
	LongValue.set(player, "Gifts", HttpService:JSONEncode(profile.gifts.locker))
end

function GiftService.start()
	if started then
		return
	end
	started = true
	ProductService.addShelf("gift", {
		gate = function(player: Player, product: any): (boolean, string?)
			local want = wanted[player]
			return want ~= nil and want.key == product.key, "NotForSale" -- only through a request that names somebody
		end,
		give = function(player: Player, product: any, purchaseId: string): boolean
			return DataService.update(player, function(draft: any)
				table.insert(draft.gifts.locker, { id = purchaseId, key = product.key })
			end)
		end,
	})
	ProductService.onPurchased(onPurchased)
	DataService.onLoaded(refresh)
	DataService.onChanged(refresh)
	ReplicatedStorage.Shared.Remotes.GiftRequest.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		limit.forget(player)
		wanted[player] = nil
	end)
end

return GiftService
