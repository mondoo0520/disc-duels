--!strict
-- Robux side of the shop: game pass ownership, purchase prompts, developer product receipts, pass effects.
-- Everything comes from Shared.Defs.Products. Writing an id there is all it takes to start selling.
-- This is the only place that sets MarketplaceService.ProcessReceipt. Do not add BindReceiptHandler anywhere:
-- a bound handler takes precedence and would swallow these receipts.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Products = require(ReplicatedStorage.Shared.Defs.Products)
local Seasons = require(ReplicatedStorage.Shared.Defs.Seasons)
local DataService = require(script.Parent.DataService) :: any
local RewardService = require(script.Parent.RewardService) :: any

local DOUBLE_COINS = 2 -- on match coins
local VIP_QUEST = 1.5 -- on quest coins
local MAX_RECEIPTS = 50
-- Receipts have no timed retry: a refused one comes back only on a rejoin or another purchase.
-- A receipt that arrives on join therefore waits for the profile instead of failing at once.
local DATA_WAIT = 60
local DATA_POLL = 0.5
local PASS_RETRIES = { 2, 4, 8, 16, 30 }
local CONFIRM_WAITS = { 1, 2, 4, 8, 15 } -- right after a purchase the answer may still be an old no
local FORGET_DELAY = 5 -- quests are paid while a player leaves and still need the VIP multiplier
local SAVE_RETRIES = { 2, 5 }

local ProductService = {}

local passes: { [Player]: { [string]: boolean } } = {}
local confirming: { [Player]: { [string]: boolean } } = {} -- purchases being checked with Roblox
local passListeners: { (player: Player) -> () } = {}
local purchaseListeners: { (player: Player, key: string) -> () } = {}
local started = false
-- Products other than passes and coin packs belong to other services. By the field of the product that marks them:
-- `gate` says whether a prompt may open, `give` writes the purchase into the profile (no yield) and returns success.
type Shelf = { gate: (player: Player, product: any) -> (boolean, string?), give: (player: Player, product: any, purchaseId: string) -> boolean }
local shelves: { [string]: Shelf } = {}

local function shelfOf(product: any): Shelf?
	for field, shelf in shelves do
		if product[field] ~= nil then
			return shelf
		end
	end
	return nil
end

local function notify(listeners: { any }, ...: any)
	for _, fn in listeners do
		local ok, err = pcall(fn, ...)
		if not ok then
			warn(`[DD] products: listener failed: {err}`)
		end
	end
end

local function isHere(player: Player): boolean
	return Players:GetPlayerByUserId(player.UserId) == player
end

local function setOwned(player: Player, key: string)
	local owned = passes[player]
	if not owned or owned[key] then
		return
	end
	owned[key] = true
	player:SetAttribute("Pass" .. key, true)
	notify(passListeners, player)
end

-- Only ever turns a pass on: a slow "no" must not undo a purchase made in the meantime.
local function checkPass(player: Player, key: string, id: number)
	for attempt = 0, #PASS_RETRIES do
		if attempt > 0 then
			task.wait(PASS_RETRIES[attempt])
		end
		if not isHere(player) then
			return
		end
		local ok, owned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
		end)
		if ok then
			if owned then
				setOwned(player, key)
			end
			return
		end
	end
	warn(`[DD] products: could not check the pass {key}`)
end

local function onPlayerAdded(player: Player)
	if passes[player] then
		return
	end
	passes[player] = {}
	for _, product in Products.list("Pass") do
		player:SetAttribute("Pass" .. product.key, false)
		if Products.isReady(product.key) then
			task.spawn(checkPass, player, product.key, product.id)
		end
	end
end

function ProductService.owns(player: Player, key: string): boolean
	local owned = passes[player]
	return owned ~= nil and owned[key] == true
end

-- Owned passes by key. Read only.
function ProductService.passes(player: Player): { [string]: boolean }
	return passes[player] or {}
end

-- Studio only (DebugService): replaces what the player owns.
function ProductService.pretend(player: Player, keys: { string })
	if not RunService:IsStudio() then
		return
	end
	local owned: { [string]: boolean } = {}
	for _, key in keys do
		owned[key] = true
	end
	passes[player] = owned
	for _, product in Products.list("Pass") do
		player:SetAttribute("Pass" .. product.key, owned[product.key] == true)
	end
	notify(passListeners, player)
end

-- A pass that was a gift: the same as an owned one. Call it again after every join.
function ProductService.grantPass(player: Player, key: string)
	local product = Products.get(key)
	if product and product.kind == "Pass" then
		setOwned(player, key)
	end
end

function ProductService.addShelf(field: string, shelf: Shelf)
	shelves[field] = shelf
end

-- Called when a player turns out to own a pass, on join or right after buying it.
function ProductService.onPassesChanged(fn: (player: Player) -> ())
	table.insert(passListeners, fn)
end

-- Called after a purchase made in this server was granted (pass or coin pack).
function ProductService.onPurchased(fn: (player: Player, key: string) -> ())
	table.insert(purchaseListeners, fn)
end

-- A profile that is loaded and will be saved. A player whose load failed plays on defaults that are never stored.
local function isStored(player: Player): boolean
	return DataService.get(player) ~= nil and player:GetAttribute("DataReady") == true
end

-- A row of the battle pass is sold while its season runs, and never to somebody it would bring nothing.
local function judgeRow(player: Player, product: any): (boolean, string?)
	local season = Seasons.get(product.season)
	if not season or not Seasons.isLive(season, os.time()) then
		return false, "NotForSale"
	end
	local rows = Seasons.rows(season, function(key: string): boolean
		return ProductService.owns(player, key)
	end)
	if rows.galaxy or (product.key == season.products.star and rows.star) then
		return false, "Owned"
	elseif product.key == season.products.upgrade and not rows.star then
		return false, "NotForSale"
	end
	return true
end

-- Opens the Roblox purchase window. Call this only for a request the player made by pressing a button.
function ProductService.prompt(player: Player, key: any): (boolean, string?)
	local product = Products.get(key)
	if not product then
		return false, "Unknown"
	end
	if not Products.isReady(key) then
		return false, "NotReady"
	end
	if product.kind == "Pass" then
		if ProductService.owns(player, product.key) then
			return false, "Owned"
		end
		if product.season then
			local ok, reason = judgeRow(player, product)
			if not ok then
				return false, reason
			end
		end
	elseif not isStored(player) then
		return false, "NotReady" -- never take Robux for something that could not be saved
	elseif not product.coins then
		local shelf = shelfOf(product)
		if not shelf then
			return false, "NotForSale"
		end
		local ok, reason = shelf.gate(player, product)
		if not ok then
			return false, reason
		end
	end
	local ok, err = pcall(function()
		if product.kind == "Pass" then
			MarketplaceService:PromptGamePassPurchase(player, product.id)
		else
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
	end)
	if not ok then
		warn(`[DD] products: prompt {product.key} failed: {err}`)
		return false, "NotReady"
	end
	return true
end

-- True when Roblox confirms the purchase.
local function confirmPass(player: Player, id: number): boolean
	for attempt = 0, #CONFIRM_WAITS do
		if attempt > 0 then
			task.wait(CONFIRM_WAITS[attempt])
		end
		if not isHere(player) then
			return false
		end
		local ok, owned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
		end)
		if ok and owned then
			return true
		end
	end
	return false
end

-- The signal starts on the client and may be made up, so it is only a reason to ask Roblox.
local function onPassPromptFinished(player: Player, passId: number, wasPurchased: boolean)
	local product = Products.byId("Pass", passId)
	if not product or not wasPurchased or not isHere(player) or ProductService.owns(player, product.key) then
		return
	end
	local key = product.key
	local running = confirming[player] or {}
	if running[key] then
		return
	end
	running[key] = true
	confirming[player] = running
	task.spawn(function()
		local confirmed = confirmPass(player, product.id)
		running[key] = nil
		if not isHere(player) then
			return
		end
		if not confirmed then
			warn(`[DD] products: pass {key} reported as bought, but not owned`)
			return
		end
		setOwned(player, key)
		print(`[DD] products: pass {key} bought`)
		notify(purchaseListeners, player, key)
	end)
end

local function waitForProfile(player: Player): boolean
	local waited = 0
	while not isStored(player) do
		if waited >= DATA_WAIT or not isHere(player) then
			return false
		end
		task.wait(DATA_POLL)
		waited += DATA_POLL
	end
	return true
end

local function saveNow(player: Player): boolean
	for attempt = 0, #SAVE_RETRIES do
		if attempt > 0 then
			task.wait(SAVE_RETRIES[attempt])
		end
		local ok, saved = pcall(DataService.save, player)
		if ok and saved == true then
			return true
		end
	end
	return false
end

-- PurchaseGranted closes the receipt for good, so it is returned only once the coins and the PurchaseId are stored.
local function processReceipt(info: any): Enum.ProductPurchaseDecision
	local notYet = Enum.ProductPurchaseDecision.NotProcessedYet
	local product = Products.byId("Product", info.ProductId)
	local coins = if product then product.coins else nil
	local shelf = if product then shelfOf(product) else nil
	if not product or not (coins or shelf) then
		warn(`[DD] products: receipt for an unknown product {info.ProductId}`)
		return notYet
	end
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player or not waitForProfile(player) then
		print(`[DD] products: receipt {product.key} postponed, no profile`)
		return notYet
	end
	local purchaseId = tostring(info.PurchaseId)
	if not table.find(DataService.get(player).receipts, purchaseId) then
		-- No yield between the goods and the PurchaseId: every save holds both or neither.
		if coins then
			local granted = RewardService.grant(player, "Purchase", coins, product.key)
			if type(granted) ~= "number" or granted <= 0 then
				return notYet
			end
		elseif not (shelf :: Shelf).give(player, product, purchaseId) then
			return notYet
		end
		DataService.update(player, function(profile: any)
			table.insert(profile.receipts, purchaseId)
			while #profile.receipts > MAX_RECEIPTS do
				table.remove(profile.receipts, 1)
			end
		end)
		notify(purchaseListeners, player, product.key)
	end
	if not saveNow(player) then
		warn(`[DD] products: receipt {product.key} granted but not saved yet`)
		return notYet -- the next call finds the PurchaseId and only saves
	end
	-- When another server took the lock between two saves, the profile was loaded anew without this grant.
	local stored = DataService.get(player)
	if not stored or not table.find(stored.receipts, purchaseId) then
		warn(`[DD] products: receipt {product.key} is not in the saved profile`)
		return notYet
	end
	print(`[DD] products: receipt {product.key} granted`)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function ProductService.start()
	if started then
		return
	end
	started = true

	RewardService.setMultiplier("DoubleCoins", function(player: Player, reason: string): number
		return if reason == "Match" and ProductService.owns(player, "DoubleCoins") then DOUBLE_COINS else 1
	end)
	RewardService.setMultiplier("Vip", function(player: Player, reason: string): number
		return if reason == "Quest" and ProductService.owns(player, "Vip") then VIP_QUEST else 1
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPromptFinished :: any)
	MarketplaceService.ProcessReceipt = processReceipt

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		confirming[player] = nil
		task.delay(FORGET_DELAY, function()
			passes[player] = nil
		end)
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	local ready = 0
	for _, product in Products.list() do
		if Products.isReady(product.key) then
			ready += 1
		end
	end
	print(`[DD] products: {ready} of {#Products.list()} have an id`)
end

return ProductService
