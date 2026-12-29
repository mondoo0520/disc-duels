--!strict
-- Robux products. The user creates them on Roblox and writes the ids here; nothing else changes.
-- While an id is 0 the product does not exist yet: buttons read "준비 중" and no purchase prompt opens.
-- Prices are drafts for the user (PLAN.md 8.2); the real price is set where the product is created.
-- Owned by the lead.

export type Kind = "Pass" | "Product"

export type Product = {
	key: string,
	kind: Kind, -- Pass: game pass, owned forever. Product: developer product, bought again and again.
	id: number, -- 0 until the user has created it
	price: number, -- draft price in Robux, shown only when the id is 0
	name: string, -- shown to players
	note: string, -- one line under the name
	coins: number?, -- coin packs only
}

local ITEMS: { Product } = {
	{ key = "DoubleCoins", kind = "Pass", id = 0, price = 149, name = "코인 2배", note = "매치에서 받는 코인이 두 배" },
	{ key = "Vip", kind = "Pass", id = 0, price = 199, name = "VIP", note = "칭호, 전용 궤적, 일일 과제 보상 +50%" },
	{ key = "LimitedBundle", kind = "Pass", id = 0, price = 249, name = "한정 꾸미기 묶음", note = "원반, 궤적, KO 이펙트 한 벌" },
	{ key = "CoinsSmall", kind = "Product", id = 0, price = 49, name = "코인 500", note = "고급 꾸미기 하나 값", coins = 500 },
	{ key = "CoinsMedium", kind = "Product", id = 0, price = 129, name = "코인 1,500", note = "희귀 하나에 고급 하나 값", coins = 1500 },
	{ key = "CoinsLarge", kind = "Product", id = 0, price = 299, name = "코인 4,000", note = "전설 KO 이펙트 하나 값", coins = 4000 },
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

-- True once the user has created the product and written its id above.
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
