--!strict
-- Maps a player may pick before a duel. `id` is the template in ServerStorage.Arenas; "Random" leaves it to the server.

export type Map = { id: string, name: string, color: Color3 }

local Maps = {}

Maps.RANDOM = "Random"
Maps.LIST = {
	{ id = "Random", name = "아무 맵", color = Color3.fromRGB(200, 208, 224) },
	{ id = "Open", name = "너른 경기장", color = Color3.fromRGB(150, 214, 50) },
	{ id = "Pillars", name = "기둥 경기장", color = Color3.fromRGB(232, 190, 60) },
	{ id = "Angles", name = "수정 경기장", color = Color3.fromRGB(176, 128, 255) },
	{ id = "Hospital", name = "병원", color = Color3.fromRGB(90, 210, 190) },
} :: { Map }

function Maps.get(id: any): Map?
	for _, map in Maps.LIST do
		if map.id == id then
			return map
		end
	end
	return nil
end

-- The map most people asked for. `pick(n)` chooses between equals: a whole number from 1 to n.
-- nil when nobody asked for one: then the server draws as before.
function Maps.vote(votes: { any }, pick: (count: number) -> number): string?
	local count: { [string]: number } = {}
	local best = 0
	for _, id in votes do
		if id ~= Maps.RANDOM and Maps.get(id) then
			count[id] = (count[id] or 0) + 1
			best = math.max(best, count[id])
		end
	end
	local top: { string } = {}
	for _, map in Maps.LIST do -- in a fixed order, so `pick` alone decides
		if best > 0 and count[map.id] == best then
			table.insert(top, map.id)
		end
	end
	return if #top > 0 then top[pick(#top)] else nil
end

return Maps
