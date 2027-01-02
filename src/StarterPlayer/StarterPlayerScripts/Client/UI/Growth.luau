--!strict
-- What the screens for boxes, rebirths, the experience chain and gifts share: my numbers, real prices, purchase prompts.
-- Nothing here draws.

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defs = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Growth"))
local LongValue = (require :: any)(Shared:WaitForChild("LongValue"))
local Products = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Products"))

export type View = { boost: number, rebirth: number, need: number, boxes: { [string]: number }, sell: boolean }

local REQUEST_GAP = 0.4

local Growth = {}

local player = Players.LocalPlayer
local prices: { [string]: number } = {}
local asking: { [string]: boolean } = {}
local lastPrompt = -math.huge

local function parse(text: string?): any
	local ok, value = pcall(function()
		return HttpService:JSONDecode(text or "")
	end)
	return if ok and type(value) == "table" then value else nil
end

-- nil until my data is loaded.
function Growth.read(): View?
	return parse(LongValue.get(player, "Growth"))
end

function Growth.observe(fn: (view: View?) -> ())
	LongValue.observe(player, "Growth", function(text: string?)
		fn(parse(text))
	end)
end

-- Bought gifts that wait for somebody: a list of { id, key }.
function Growth.observeLocker(fn: (locker: { any }) -> ())
	LongValue.observe(player, "Gifts", function(text: string?)
		fn(parse(text) or {})
	end)
end

-- Ids of everything I own.
function Growth.owned(): { [string]: boolean }
	local out = {}
	for _, id in string.split(LongValue.get(player, "Owned") or "", ",") do
		out[id] = true
	end
	return out
end

-- Products without an id are shown in Studio only.
function Growth.isOffered(product: any): boolean
	return Products.isReady(product.key) or RunService:IsStudio()
end

-- The next step of the experience chain, nil when there is none to offer.
function Growth.nextStep(view: View?): any
	if view then
		for _, product in Products.list("Product") do
			if product.boost == view.boost + 1 and Growth.isOffered(product) then
				return product
			end
		end
	end
	return nil
end

-- Calls `fn` with the price on Roblox as soon as it is known. Never for a product that does not exist yet.
function Growth.price(product: any, fn: (robux: number) -> ())
	local key = product.key
	if prices[key] then
		fn(prices[key])
		return
	elseif not Products.isReady(key) or asking[key] then
		return
	end
	asking[key] = true
	task.spawn(function()
		local ok, info = pcall(function()
			return (MarketplaceService :: any):GetProductInfoAsync(product.id, Enum.InfoType.Product)
		end)
		asking[key] = nil
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			prices[key] = info.PriceInRobux
			fn(info.PriceInRobux)
		end
	end)
end

-- Text of a price. Studio shows the planned one of a product that does not exist yet.
function Growth.priceText(product: any): string
	return `{prices[product.key] or product.price} 로벅스`
end

-- Opens the Roblox purchase window. Only from a button the player pressed.
function Growth.prompt(key: string)
	local now = os.clock()
	if now - lastPrompt >= REQUEST_GAP then
		lastPrompt = now
		;(Shared:WaitForChild("Remotes"):WaitForChild("ShopRequest") :: RemoteEvent):FireServer("Prompt", key)
	end
end

function Growth.send(...: any)
	(Shared:WaitForChild("Remotes"):WaitForChild("GrowthRequest") :: RemoteEvent):FireServer(...)
end

Growth.DEFS = Defs
Growth.PRODUCTS = Products

return Growth
