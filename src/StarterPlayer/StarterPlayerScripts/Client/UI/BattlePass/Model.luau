--!strict
-- What the battle pass shows, worked out from the StringValue Season. No instances and no remotes here.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require :: any)(Shared:WaitForChild("Config"))
local Cosmetics = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics"))
local Products = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Products"))
local Seasons = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Seasons"))
local LongValue = (require :: any)(Shared:WaitForChild("LongValue"))
local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any

export type View = {
	season: any,
	live: boolean,
	state: any, -- Seasons.State
	rows: { [string]: boolean },
	level: number,
	inLevel: number,
	need: number,
	waiting: number, -- rewards to take
	left: number, -- seconds to the end
}

local KIND_NAMES = { Disc = "원반 스킨", Trail = "궤적", KO = "KO 이펙트" }
local DAY, HOUR, MINUTE = 86400, 3600, 60

local Model = {}

Model.LEVELS = Config.Season.Levels
Model.ROWS = Seasons.ROWS
Model.ROW_NAMES = Seasons.ROW_NAMES
Model.KIND_NAMES = KIND_NAMES
Model.ROW_COLORS = {
	free = Color3.fromRGB(190, 204, 228),
	star = Color3.fromRGB(255, 220, 96),
	galaxy = Color3.fromRGB(206, 142, 255),
}

-- nil while there is no season or no data.
function Model.read(player: Instance): View?
	local text = LongValue.get(player, "Season")
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, text)
	local season = if ok and type(data) == "table" then Seasons.get(data.id) else nil
	if not season then
		return nil
	end
	local claimed = {}
	for _, key in data.claimed do
		claimed[key] = true
	end
	local state = { xp = data.xp, claimed = claimed, endless = data.endless }
	local level, inLevel, need = Seasons.levelOf(state.xp)
	return {
		season = season,
		live = data.live == true,
		state = state,
		rows = data.rows,
		level = level,
		inLevel = inLevel,
		need = need,
		waiting = Seasons.waiting(state, data.rows),
		left = math.max(0, season.endsAt - workspace:GetServerTimeNow()),
	}
end

-- "Ready": take it now. "Taken". "Closed": the row is not open. "Ahead": the level is not reached.
function Model.cell(view: View, row: string, level: number): string
	if view.state.claimed[Seasons.key(row, level)] then
		return "Taken"
	elseif not view.rows[row] then
		return "Closed"
	end
	return if level <= view.level then "Ready" else "Ahead"
end

-- Coins, or the entry of the cosmetics table.
function Model.reward(season: any, row: string, level: number): (number?, any)
	local reward = Seasons.reward(season, row, level)
	return reward.coins, if reward.id then Cosmetics.get(reward.kind, reward.id) else nil
end

function Model.endless(view: View): (number, number)
	return Seasons.endlessReady(view.state), Config.Season.EndlessCoins
end

Model.ENDLESS_NEED = Config.Season.EndlessNeed

function Model.leftText(view: View): string
	if not view.live then
		return "시즌이 끝났어요 · 남은 보상을 받으세요"
	elseif view.left >= DAY then
		return `{math.floor(view.left / DAY)}일 {math.floor(view.left % DAY / HOUR)}시간 남음`
	elseif view.left >= HOUR then
		return `{math.floor(view.left / HOUR)}시간 {math.floor(view.left % HOUR / MINUTE)}분 남음`
	end
	return `{math.max(1, math.ceil(view.left / MINUTE))}분 남음`
end

function Model.haulText(coins: any, items: any): string
	local parts = {}
	if type(coins) == "number" and coins > 0 then
		table.insert(parts, "코인 +" .. Kit.comma(coins))
	end
	if type(items) == "table" and #items > 0 then
		local name: string? = nil
		for _, kind in { "Disc", "Trail", "KO" } do
			if Cosmetics.exists(kind, items[1]) then
				name = Cosmetics.get(kind, items[1]).name
			end
		end
		table.insert(parts, if #items == 1 and name then name else `꾸미기 {#items}개`)
		table.insert(parts, "상점에서 낄 수 있어요")
	end
	return "받았어요: " .. table.concat(parts, " · ")
end

function Model.product(key: string): any
	return Products.get(key)
end

function Model.isRow(key: any): boolean
	local product = Products.get(key)
	return product ~= nil and product.season ~= nil
end

-- What may be bought now: both rows, only the step up, or nothing.
function Model.offers(view: View): { { product: any, row: string, text: string } }
	local keys = view.season.products
	if not view.live or view.rows.galaxy then
		return {}
	elseif view.rows.star then
		return { { product = Products.get(keys.upgrade), row = "galaxy", text = "은하로 올리기" } }
	end
	return {
		{ product = Products.get(keys.star), row = "star", text = "별빛 줄 열기" },
		{ product = Products.get(keys.galaxy), row = "galaxy", text = "은하 줄 열기" },
	}
end

return Model
