--!strict
-- What the shop shows, worked out from the player's attributes. No instances and no remotes here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Defs = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs")
local Cosmetics = (require :: any)(Defs:WaitForChild("Cosmetics"))
local Products = (require :: any)(Defs:WaitForChild("Products"))
local Growth = (require :: any)(Defs:WaitForChild("Growth"))
local LongValue = (require :: any)(Defs.Parent:WaitForChild("LongValue"))
local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any

export type View = {
	ready: boolean,
	coins: number,
	level: number,
	owned: { [string]: boolean },
	equip: { [string]: string }, -- kind to id
	passes: { [string]: boolean },
}
-- What the one button of the large view does. `act` nil: nothing.
export type Action = {
	text: string,
	style: string,
	act: string?, -- "Buy", "Equip", "Products" (opens the bundle window), "BattlePass" or "Boxes"
	coin: boolean, -- coin icon in front of the text
	note: string, -- line above the button
	short: boolean, -- not enough coins
}

local PASS_NOTE = { Vip = "VIP 전용", LimitedBundle = "한정 묶음" }
local SOURCE_ORDER = { Default = 0, Coins = 1, Level = 2, Box = 3, Season = 4, Pass = 5, Rebirth = 6 }

local Model = {}

Model.KINDS = { "Disc", "Trail", "KO", "Skill", "Emote" }
Model.TABS = { "원반", "궤적", "KO", "스킬", "승리 춤" }
-- The list of owned ids is not here: it is the StringValue Owned under the player (LongValue).
Model.ATTRIBUTES = {
	"Coins",
	"Level",
	"EquipDisc",
	"EquipTrail",
	"EquipKO",
	"EquipSkill",
	"EquipEmote",
	"PassDoubleCoins",
	"PassVip",
	"PassLimitedBundle",
	"DataReady",
}

function Model.read(player: Instance): View
	local coins, level, list = player:GetAttribute("Coins"), player:GetAttribute("Level"), LongValue.get(player, "Owned")
	local owned = {}
	if type(list) == "string" then
		for _, id in string.split(list, ",") do
			if id ~= "" then
				owned[id] = true
			end
		end
	end
	local equip = {}
	for _, kind in Model.KINDS do
		equip[kind] = Cosmetics.get(kind, player:GetAttribute("Equip" .. kind)).id
	end
	local passes = {}
	for _, product in Products.list("Pass") do
		passes[product.key] = player:GetAttribute("Pass" .. product.key) == true
	end
	return {
		ready = player:GetAttribute("DataReady") == true,
		coins = if type(coins) == "number" then coins else 0,
		level = if type(level) == "number" then level else 1,
		owned = owned,
		equip = equip,
		passes = passes,
	}
end

-- Default first, then by rarity; inside a rarity what coins can buy comes first.
function Model.items(kind: string): { any }
	local items = Cosmetics.list(kind)
	local rank = {}
	for index, item in items do
		local rarity = Kit.RARITY[item.rarity] or Kit.RARITY.Default
		rank[item] = rarity.order * 1000 + ((SOURCE_ORDER :: any)[item.source] or 9) * 100 + index
	end
	table.sort(items, function(a, b)
		return rank[a] < rank[b]
	end)
	return items
end

function Model.owns(item: any, view: View): boolean
	return item.source == "Default" or view.owned[item.id] == true
end

-- State and detail for Kit.newCard.
function Model.card(item: any, view: View): (string, any)
	if view.equip[item.kind] == item.id then
		return "Equipped", nil
	elseif Model.owns(item, view) then
		return "Owned", nil
	elseif item.source == "Level" then
		return "Note", `레벨 {item.level} 보상`
	elseif item.source == "Season" then
		return "Note", "배틀 패스"
	elseif item.source == "Box" then
		return "Note", "상자에서 나옴"
	elseif item.source == "Rebirth" then
		return "Note", `환생 {item.rebirth}번 보상`
	elseif item.source == "Pass" then
		return "Note", (PASS_NOTE :: any)[item.pass] or "번들 전용"
	end
	return "Price", item.price
end

function Model.action(item: any, view: View, locked: boolean): Action
	local result: Action = { text = "", style = "Off", act = nil, coin = false, note = "", short = false }
	local open = view.ready and not locked
	if view.equip[item.kind] == item.id then
		result.text = "끼는 중"
		result.note = "지금 끼고 있어요"
	elseif Model.owns(item, view) then
		result.text = "끼기"
		result.note = "가지고 있어요"
		result.act = "Equip"
	elseif item.source == "Level" then
		result.text = `레벨 {item.level}에 열림`
		result.note = `지금 레벨 {view.level}`
	elseif item.source == "Season" then
		result.text = "배틀 패스 보기"
		result.note = `시즌 {item.season} 배틀 패스 보상`
		result.act = "BattlePass"
		result.style = "Second"
	elseif item.source == "Box" then
		result.text = "상자 보기"
		result.note = `{Growth.BOX_NAMES[item.kind]}에서 {item.weight}% 확률로 나와요`
		result.act = "Boxes"
		result.style = "Second"
	elseif item.source == "Rebirth" then
		result.text = `환생 {item.rebirth}번에 열림`
		result.note = "환생하면 받아요"
	elseif item.source == "Pass" then
		local product = Products.get(item.pass)
		result.text = "번들 보기"
		result.note = if product then `{product.name}에 들어 있어요` else ""
		result.act = "Products"
		result.style = "Second"
	elseif type(item.price) == "number" then
		local left = view.coins - item.price
		result.coin = true
		if not view.ready then
			result.text = `{Kit.comma(item.price)} 사기`
		elseif left < 0 then
			result.text = `{Kit.comma(item.price)} 모자람`
			result.note = `{Kit.comma(-left)} 코인 모자람`
			result.short = true
		else
			result.text = `{Kit.comma(item.price)} 사기`
			result.note = `산 뒤 {Kit.comma(left)} 남음`
			result.act = "Buy"
		end
	end
	if result.act == "Buy" or result.act == "Equip" then
		if open then
			result.style = "Main"
		else
			result.act = nil
		end
	end
	return result
end

-- Tab and picked ids for a window that has just opened: what the player wears. Someone who has bought and worn
-- nothing yet starts on the first disc the coins can pay for, so the first purchase is one press away.
function Model.start(view: View): (number, { [string]: string })
	local chosen = table.clone(view.equip)
	for index, kind in Model.KINDS do
		if view.equip[kind] ~= Cosmetics.defaultId(kind) then
			return index, chosen
		end
	end
	local pick: string? = nil
	for _, kind in Model.KINDS do
		for _, item in Model.items(kind) do
			if item.source == "Coins" then
				if view.owned[item.id] then
					return 1, chosen
				elseif not pick and kind == "Disc" and view.coins >= (item.price or math.huge) then
					pick = item.id
				end
			end
		end
	end
	if view.ready and pick then
		chosen.Disc = pick
	end
	return 1, chosen
end

function Model.item(kind: string, id: string): any
	return Cosmetics.get(kind, id)
end

-- The attributes already show the outcome of a request that the server accepted.
function Model.settled(action: string, kind: string?, id: string?, view: View): boolean
	if action == "Buy" then
		return id ~= nil and view.owned[id] == true
	elseif action == "Equip" then
		return kind ~= nil and view.equip[kind] == id
	end
	return true
end

-- What the bundle window sells. Rows of the battle pass have their own window.
function Model.products(kind: string): { any }
	local out = {}
	for _, product in Products.list(kind) do
		if not (product.season or product.boost or product.gift or product.box) then
			table.insert(out, product)
		end
	end
	return out
end

function Model.productName(key: any): string?
	local product = Products.get(key)
	return if product then product.name else nil
end

-- Text and style of a product button. `robux` is the price on Roblox, nil until it is known.
-- The price stays on an owned pass: the owner of the game owns every pass and still wants to see what it costs.
function Model.product(product: any, view: View, robux: number?): (string, string)
	local price = if robux then `{Kit.comma(robux)} 로벅스` else nil
	if view.passes[product.key] then
		return if price then `가짐 · {price}` else "가짐", "Off"
	elseif not Products.isReady(product.key) then
		return Kit.SOON, "Off"
	end
	return price or "사기", if view.ready then "Buy" else "Off"
end

function Model.packsReady(): boolean
	for _, product in Products.list("Product") do
		if product.coins and Products.isReady(product.key) then
			return true
		end
	end
	return false
end

return Model
