--!strict
-- Robux products, created on Roblox on 2026-12-30 (the bundles) and 2027-01-02 (season 1, chain, gifts, boxes). They cannot be deleted there: look them up before making another.
-- An id of 0 means the product does not exist: its button reads "준비 중" and no purchase prompt opens.
-- The real price and the icon are set on Roblox and read from there; `price` is what it was created with.
-- Owned by the lead.

export type Kind = "Pass" | "Product"

export type Product = {
	key: string,
	kind: Kind, -- Pass: game pass, owned forever. Product: developer product, bought again and again.
	id: number, -- 0 while it does not exist
	price: number, -- price in Robux at creation, shown only when the id is 0
	name: string, -- shown to players
	note: string, -- one line under the name
	coins: number?, -- coin packs only
	boost: number?, -- a step of the experience chain (Defs.Growth.BOOSTS), sold one after the other
	box: string?, -- one box of this kind (Defs.Growth)
	gift: string?, -- key of the product that somebody else gets
	season: number?, -- a row of the battle pass of that season: sold in its window, not with the bundles
}

local ITEMS: { Product } = {
	{ key = "DoubleCoins", kind = "Pass", id = 2135228654, price = 149, name = "코인 2배", note = "매치에서 받는 코인이 두 배" },
	{ key = "Vip", kind = "Pass", id = 2134867926, price = 199, name = "VIP", note = "칭호, 전용 궤적, 미션 보상 +50%" },
	{ key = "LimitedBundle", kind = "Pass", id = 2134696167, price = 249, name = "한정 꾸미기 묶음", note = "원반, 궤적, KO 이펙트 한 벌" },
	{ key = "CoinsSmall", kind = "Product", id = 3755671011, price = 49, name = "코인 500", note = "고급 꾸미기 하나 값", coins = 500 },
	{ key = "CoinsMedium", kind = "Product", id = 3755671023, price = 129, name = "코인 1,500", note = "희귀 하나에 고급 하나 값", coins = 1500 },
	{ key = "CoinsLarge", kind = "Product", id = 3755671033, price = 299, name = "코인 4,000", note = "전설 KO 이펙트 하나 값", coins = 4000 },
	-- Battle pass, season 1.
	{ key = "S1Star", kind = "Pass", id = 2136487869, price = 249, name = "시즌 1 별빛 줄", note = "별빛 줄의 보상 30개", season = 1 },
	{ key = "S1Galaxy", kind = "Pass", id = 2136850719, price = 599, name = "시즌 1 은하 줄", note = "별빛 줄과 은하 줄의 보상 60개", season = 1 },
	{ key = "S1Upgrade", kind = "Pass", id = 2136878724, price = 349, name = "시즌 1 은하로 올리기", note = "별빛 줄이 있는 사람이 은하 줄을 더 열 때", season = 1 },
	-- Experience chain: one step at a time, each replaces the one before.
	{ key = "Boost1", kind = "Product", id = 3758711239, price = 3, name = "경험치 1.5배", note = "레벨 경험치가 계속 1.5배", boost = 1 },
	{ key = "Boost2", kind = "Product", id = 3758711259, price = 7, name = "경험치 2배", note = "레벨 경험치가 계속 2배", boost = 2 },
	{ key = "Boost3", kind = "Product", id = 3758711270, price = 15, name = "경험치 2.5배", note = "레벨 경험치가 계속 2.5배", boost = 3 },
	{ key = "Boost4", kind = "Product", id = 3758711278, price = 29, name = "경험치 3배", note = "레벨 경험치가 계속 3배", boost = 4 },
	{ key = "Boost5", kind = "Product", id = 3758711301, price = 59, name = "경험치 4배", note = "레벨 경험치가 계속 4배", boost = 5 },
	{ key = "Boost6", kind = "Product", id = 3758711320, price = 99, name = "경험치 5배", note = "레벨 경험치가 계속 5배", boost = 6 },
	-- Gifts: the same things for somebody else in the server.
	{ key = "GiftDoubleCoins", kind = "Product", id = 3758711344, price = 149, name = "선물: 코인 2배", note = "매치에서 받는 코인이 두 배", gift = "DoubleCoins" },
	{ key = "GiftVip", kind = "Product", id = 3758711373, price = 199, name = "선물: VIP", note = "칭호, 전용 궤적, 미션 보상 +50%", gift = "Vip" },
	{ key = "GiftLimitedBundle", kind = "Product", id = 3758711398, price = 249, name = "선물: 한정 꾸미기 묶음", note = "원반, 궤적, KO 이펙트 한 벌", gift = "LimitedBundle" },
	{ key = "GiftCoinsSmall", kind = "Product", id = 3758711420, price = 49, name = "선물: 코인 500", note = "고급 꾸미기 하나 값", gift = "CoinsSmall" },
	{ key = "GiftCoinsMedium", kind = "Product", id = 3758711438, price = 129, name = "선물: 코인 1,500", note = "희귀 하나에 고급 하나 값", gift = "CoinsMedium" },
	{ key = "GiftCoinsLarge", kind = "Product", id = 3758711459, price = 299, name = "선물: 코인 4,000", note = "전설 KO 이펙트 하나 값", gift = "CoinsLarge" },
	-- Boxes. Only while Defs.Growth.SELL_BOXES is on, and never where the law forbids paid random items.
	-- Both are off sale on Roblox too: put them on sale there when SELL_BOXES goes on.
	{ key = "BoxSkill", kind = "Product", id = 3758711482, price = 39, name = "스킬 상자", note = "스킬 하나가 나와요", box = "Skill" },
	{ key = "BoxEmote", kind = "Product", id = 3758711503, price = 39, name = "춤 상자", note = "승리 춤 하나가 나와요", box = "Emote" },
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
