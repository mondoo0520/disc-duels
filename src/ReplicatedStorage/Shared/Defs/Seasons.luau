--!strict
-- Seasons of the battle pass and the arithmetic both sides share (contract 25.2). Numbers are in Config.Season.
-- A new season: add an entry at the end, its cosmetics in Defs.Cosmetics (source "Season") and its rows in Defs.Products.
-- Never change `id` or the keys of a season that has started: saved progress is found by them.

local Config = require(script.Parent.Parent.Config)

local S = Config.Season

export type Row = "free" | "star" | "galaxy"
export type Item = { level: number, kind: "Disc" | "Trail" | "KO", id: string } -- level 0: the last level
export type Season = {
	id: number,
	name: string,
	startsAt: number, -- unix time
	endsAt: number, -- no experience from here on; rewards can be taken until the next season starts
	products: { star: string, galaxy: string, upgrade: string }, -- keys in Defs.Products
	items: { [Row]: { Item } },
}
export type Reward = { coins: number?, kind: string?, id: string? }
export type State = { xp: number, claimed: { [string]: boolean }, endless: number }
export type Rows = { [string]: boolean }

local Seasons = {}

Seasons.ROWS = { "free", "star", "galaxy" } :: { Row }
Seasons.ROW_NAMES = { free = "기본", star = "별빛", galaxy = "은하" } :: { [string]: string }

local LIST: { Season } = {
	{
		id = 1,
		name = "오로라의 밤",
		startsAt = 1798848000, -- 2027-01-02 00:00 UTC
		endsAt = 1803826800, -- 2027-03-01 00:00 in Korea
		products = { star = "S1Star", galaxy = "S1Galaxy", upgrade = "S1Upgrade" },
		items = {
			free = {
				{ level = 5, kind = "Disc", id = "disc_s1_snow" },
				{ level = 15, kind = "Trail", id = "trail_s1_snow" },
				{ level = 0, kind = "Disc", id = "disc_s1_aurora1" },
			},
			star = {
				{ level = 1, kind = "Disc", id = "disc_s1_star" },
				{ level = 10, kind = "Trail", id = "trail_s1_curtain" },
				{ level = 20, kind = "KO", id = "ko_s1_meteor" },
				{ level = 0, kind = "Disc", id = "disc_s1_aurora2" },
			},
			galaxy = {
				{ level = 1, kind = "Trail", id = "trail_s1_milky" },
				{ level = 8, kind = "Disc", id = "disc_s1_crystal" },
				{ level = 18, kind = "KO", id = "ko_s1_aurora" },
				{ level = 0, kind = "Disc", id = "disc_s1_aurora3" },
			},
		},
	},
}
Seasons.LIST = LIST

-- Seasons by time -------------------------------------------------------------

function Seasons.get(id: any): Season?
	for _, season in LIST do
		if season.id == id then
			return season
		end
	end
	return nil
end

-- The season on the screen: the last one that has started, also after its end.
function Seasons.shown(now: number): Season?
	local found: Season? = nil
	for _, season in LIST do
		if now >= season.startsAt then
			found = season
		end
	end
	return found
end

function Seasons.isLive(season: Season, now: number): boolean
	return now >= season.startsAt and now < season.endsAt
end

-- Levels ----------------------------------------------------------------------

-- Experience from `level - 1` to `level`.
function Seasons.need(level: number): number
	return S.NeedBase + S.NeedStep * (level - 1)
end

-- All experience it takes to be at `level`.
function Seasons.xpFor(level: number): number
	local total = 0
	for n = 1, math.clamp(math.floor(level), 0, S.Levels) do
		total += Seasons.need(n)
	end
	return total
end

-- Level, experience inside it, and what the next one needs. After the last level: progress to the next endless reward.
function Seasons.levelOf(xp: number): (number, number, number)
	local level, rest = 0, xp
	while level < S.Levels do
		local need = Seasons.need(level + 1)
		if rest < need then
			return level, rest, need
		end
		rest -= need
		level += 1
	end
	return level, rest % S.EndlessNeed, S.EndlessNeed
end

-- How many endless rewards this much experience has earned.
function Seasons.endlessOf(xp: number): number
	return math.floor(math.max(0, xp - Seasons.xpFor(S.Levels)) / S.EndlessNeed)
end

-- Rewards ---------------------------------------------------------------------

function Seasons.reward(season: Season, row: Row, level: number): Reward
	for _, item in season.items[row] do
		if (if item.level == 0 then S.Levels else item.level) == level then
			return { kind = item.kind, id = item.id }
		end
	end
	local coins = (S.Coins :: any)[row]
	return { coins = if level % S.BigEvery == 0 then coins * S.BigFactor else coins }
end

function Seasons.key(row: string, level: number): string
	return row .. "_" .. level
end

-- Which rows are open. The upgrade is sold to owners of the star row and does nothing without it.
function Seasons.rows(season: Season, owns: (key: string) -> boolean): Rows
	local products = season.products
	local star = owns(products.star)
	local galaxy = owns(products.galaxy) or (star and owns(products.upgrade))
	return { free = true, star = star or galaxy, galaxy = galaxy }
end

function Seasons.canClaim(state: State, rows: Rows, row: string, level: number): boolean
	return rows[row] == true
		and level >= 1
		and level <= (Seasons.levelOf(state.xp))
		and state.claimed[Seasons.key(row, level)] ~= true
end

function Seasons.endlessReady(state: State): number
	return math.max(0, Seasons.endlessOf(state.xp) - state.endless)
end

-- Number of rewards waiting, endless ones included.
function Seasons.waiting(state: State, rows: Rows): number
	local count = Seasons.endlessReady(state)
	for level = 1, (Seasons.levelOf(state.xp)) do
		for _, row in Seasons.ROWS do
			if Seasons.canClaim(state, rows, row, level) then
				count += 1
			end
		end
	end
	return count
end

return Seasons
