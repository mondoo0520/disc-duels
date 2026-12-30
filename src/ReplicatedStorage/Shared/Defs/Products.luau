--!strict
-- Robux products, created on Roblox on 2026-12-30. They cannot be deleted there: look them up before making another.
-- An id of 0 means the product does not exist: its button reads "준비 중" and no purchase prompt opens.
-- The real price is set on Roblox and read from there; `price` is what it was created with.
-- Owned by the lead.

export type Kind = "Pass" | "Product"

export type Product = {
	key: string,
	kind: Kind, -- Pass: game pass, owned forever. Product: developer product, bought again and again.
	id: number, -- 0 while it does not exist
	price: number, -- price in Robux at creation, shown only when the id is 0
	icon: number, -- image id of its icon on Roblox (the shop shows the same picture); 0 while it has none
	name: string, -- shown to players
	note: string, -- one line under the name
	coins: number?, -- coin packs only
}

local ITEMS: { Product } = {
	{ key = "DoubleCoins", kind = "Pass", id = 2135228654, price = 149, icon = 0, name = "코인 2배", note = "매치에서 받는 코인이 두 배" },
	{ key = "Vip", kind = "Pass", id = 2134867926, price = 199, icon = 0, name = "VIP", note = "칭호, 전용 궤적, 일일 과제 보상 +50%" },
	{ key = "LimitedBundle", kind = "Pass", id = 2134696167, price = 249, icon = 0, name = "한정 꾸미기 묶음", note = "원반, 궤적, KO 이펙트 한 벌" },
	{ key = "CoinsSmall", kind = "Product", id = 3755671011, price = 49, icon = 0, name = "코인 500", note = "고급 꾸미기 하나 값", coins = 500 },
	{ key = "CoinsMedium", kind = "Product", id = 3755671023, price = 129, icon = 0, name = "코인 1,500", note = "희귀 하나에 고급 하나 값", coins = 1500 },
	{ key = "CoinsLarge", kind = "Product", id = 3755671033, price = 299, icon = 0, name = "코인 4,000", note = "전설 KO 이펙트 하나 값", coins = 4000 },
}

local byKey: { [string]: Product } = {}
for _, item in ITEMS do
	byKey[item.key] = item
end

local Products = {}

function Products.get(key: any): Product?
	return if type(key) == "string" then byKey[key] else nil
end

function Products.list(kind: Kind?): { Product }
	local out = {}
	for _, item in ITEMS do
		if kind == nil or item.kind == kind then
			table.insert(out, item)
		end
	end
	return out
end

-- True once the product exists and its id is written above.
function Products.isReady(key: any): boolean
	local item = Products.get(key)
	return item ~= nil and item.id > 0
end

-- Developer product id back to its entry (receipts carry only the id).
function Products.byId(kind: Kind, id: number): Product?
	if id <= 0 then
		return nil
	end
	for _, item in ITEMS do
		if item.kind == kind and item.id == id then
			return item
		end
	end
	return nil
end

return Products
