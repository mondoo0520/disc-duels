--!strict
-- Pure shop rules: who owns what, what may be bought or worn. No services, no state.
-- Works from the fields of a catalog item (source, price, level, pass), never from an id.

export type Item = {
	id: string,
	kind: string,
	source: string, -- Default, Coins, Level, Pass, Season (taken from the battle pass), Box or Rebirth
	price: number?,
	level: number?,
	pass: string?,
	rebirth: number?,
}

export type Passes = { [string]: boolean }

export type Reason = "NotReady" | "Unknown" | "NotForSale" | "Owned" | "NotOwned" | "NotEnough" | "TooFast"

local ShopRules = {}

ShopRules.KINDS = { "Disc", "Trail", "KO", "Skill", "Emote" }

function ShopRules.owns(item: Item, profile: any, level: number, passes: Passes): boolean
	if item.source == "Default" then
		return true
	elseif item.source == "Coins" or item.source == "Season" or item.source == "Box" then
		return profile.owned[item.id] == true
	elseif item.source == "Level" then
		return item.level ~= nil and level >= item.level
	elseif item.source == "Pass" then
		return item.pass ~= nil and passes[item.pass] == true
	elseif item.source == "Rebirth" then
		return item.rebirth ~= nil and profile.rebirth >= item.rebirth
	end
	return false
end

-- A price that can be charged. A typo in the catalog must never give an item away.
local function isPrice(price: any): boolean
	return type(price) == "number" and price > 0 and price < math.huge and price == math.floor(price)
end

-- Returns ok, the reason when it is refused, and how many coins are missing for NotEnough.
function ShopRules.judgeBuy(item: Item?, profile: any, level: number, passes: Passes): (boolean, Reason?, number?)
	if not item then
		return false, "Unknown"
	end
	if item.source ~= "Coins" or not isPrice(item.price) then
		return false, "NotForSale"
	end
	if ShopRules.owns(item, profile, level, passes) then
		return false, "Owned"
	end
	local short = (item.price :: number) - profile.coins
	if short > 0 then
		return false, "NotEnough", short
	end
	return true
end

function ShopRules.judgeEquip(item: Item?, profile: any, level: number, passes: Passes): (boolean, Reason?)
	if not item then
		return false, "Unknown"
	end
	if not ShopRules.owns(item, profile, level, passes) then
		return false, "NotOwned"
	end
	return true
end

-- Value of the Owned attribute: every owned id in catalog order, defaults left out.
function ShopRules.ownedString(items: { Item }, profile: any, level: number, passes: Passes): string
	local ids = {}
	for _, item in items do
		if item.source ~= "Default" and ShopRules.owns(item, profile, level, passes) then
			table.insert(ids, item.id)
		end
	end
	return table.concat(ids, ",")
end

return ShopRules
