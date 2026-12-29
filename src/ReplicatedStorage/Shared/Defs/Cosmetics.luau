--!strict
-- Cosmetic catalog. Looks only: no cosmetic changes hit size, visible size, or the team and threat colors.
-- M2 holds the defaults and one test item per kind. The full catalog and prices land in M4.
-- Owned by the lead. The `look` fields are read only by the client view code, which may ask for more.
-- look fields: Disc { body, accent?, material, pattern }, Trail { style }, KO { style, colors? (up to 4) }.

export type Kind = "Disc" | "Trail" | "KO"
export type Rarity = "Default" | "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"
export type Source = "Default" | "Coins" | "Level" | "Pass"

export type Cosmetic = {
	id: string,
	kind: Kind,
	name: string, -- shown to players
	rarity: Rarity,
	source: Source,
	price: number?, -- coins; nil when it cannot be bought with coins
	look: { [string]: any },
}

local ITEMS: { Cosmetic } = {
	{
		id = "disc_default",
		kind = "Disc",
		name = "기본 원반",
		rarity = "Default",
		source = "Default",
		look = { body = Color3.fromRGB(235, 240, 245), material = "SmoothPlastic", pattern = "Plain" },
	},
	{
		id = "disc_test",
		kind = "Disc",
		name = "시험용 원반",
		rarity = "Common",
		source = "Coins",
		price = 150,
		look = {
			body = Color3.fromRGB(150, 110, 255),
			accent = Color3.fromRGB(255, 236, 150),
			material = "Glass",
			pattern = "Spokes",
		},
	},
	{
		id = "trail_default",
		kind = "Trail",
		name = "기본 궤적",
		rarity = "Default",
		source = "Default",
		look = { style = "Ribbon" },
	},
	{
		id = "trail_test",
		kind = "Trail",
		name = "시험용 궤적",
		rarity = "Uncommon",
		source = "Coins",
		price = 400,
		look = { style = "Sparks" },
	},
	{
		id = "ko_default",
		kind = "KO",
		name = "기본 KO",
		rarity = "Default",
		source = "Default",
		look = { style = "Pop" },
	},
	{
		id = "ko_test",
		kind = "KO",
		name = "시험용 KO",
		rarity = "Rare",
		source = "Coins",
		price = 900,
		look = {
			style = "Confetti",
			colors = {
				Color3.fromRGB(255, 214, 92),
				Color3.fromRGB(120, 220, 255),
				Color3.fromRGB(255, 130, 190),
				Color3.fromRGB(150, 255, 170),
			},
		},
	},
}

local DEFAULT_ID: { [Kind]: string } = {
	Disc = "disc_default",
	Trail = "trail_default",
	KO = "ko_default",
}

local byId: { [string]: Cosmetic } = {}
for _, item in ITEMS do
	byId[item.id] = item
end

local Cosmetics = {}

function Cosmetics.defaultId(kind: Kind): string
	return DEFAULT_ID[kind]
end

-- Unknown ids and ids of another kind fall back to the default of that kind.
function Cosmetics.get(kind: Kind, id: any): Cosmetic
	local item = if type(id) == "string" then byId[id] else nil
	if item and item.kind == kind then
		return item
	end
	return byId[DEFAULT_ID[kind]]
end

function Cosmetics.exists(kind: Kind, id: any): boolean
	local item = if type(id) == "string" then byId[id] else nil
	return item ~= nil and item.kind == kind
end

function Cosmetics.list(kind: Kind): { Cosmetic }
	local out = {}
	for _, item in ITEMS do
		if item.kind == kind then
			table.insert(out, item)
		end
	end
	return out
end

return Cosmetics
