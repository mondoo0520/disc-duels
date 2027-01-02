--!strict
-- Tests for the cosmetic catalog and the limits of its drawings: DiscPatterns, TrailStyles, KoStyles, CosmeticArt.
-- Returns { passed, failed, messages }. In Edit: loadstring(game.ServerStorage.Tests.CosmeticsTests.Source)()
-- Parts and emitters are made without a parent and destroyed again. How it looks is for a person to judge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage.Shared :: any
local Client = (StarterPlayer :: any).StarterPlayerScripts.Client

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: any, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

local function equal(name: string, got: any, want: any)
	check(name, got == want, `got {got}, want {want}`)
end

local function section(name: string, fn: () -> ())
	local ok, err = xpcall(fn, debug.traceback :: any)
	if not ok then
		check(name .. " ran to the end", false, err)
	end
end

-- Edit mode caches required modules, so everything is loaded from its source, required modules too.
local loaded: { [any]: any } = {}
local function load(module: any): any
	if loaded[module] == nil then
		local chunk = assert((loadstring :: any)(module.Source, module.Name))
		local env = setmetatable({ script = module, require = load }, { __index = (getfenv :: any)() })
		loaded[module] = (setfenv :: any)(chunk, env)()
	end
	return loaded[module]
end

local Config = load(Shared.Config)
local Cosmetics = load(Shared.Defs.Cosmetics)
local Products = load(Shared.Defs.Products)
local Seasons = load(Shared.Defs.Seasons)
local DiscPatterns = load(Client.Controllers.DiscView.DiscPatterns)
local TrailStyles = load(Client.Controllers.DiscView.TrailStyles)
local KoStyles = load(Client.Controllers.Effects.KoStyles)
local CosmeticArt = load(Client.UI.Kit.Cards.CosmeticArt)

local KINDS = { "Disc", "Trail", "KO", "Skill", "Emote" }
local PRICES = { Common = 150, Uncommon = 400, Rare = 900, Epic = 1800, Legendary = 3500 } :: { [string]: number }
local WHITE = Color3.new(1, 1, 1)
local LEVELS = "10 disc_paw, 15 disc_bolt, 2 emote_laugh, 2 skill_leap, 3 disc_stripe, 4 emote_point, 5 skill_sprint, 6 trail_spark"

-- Catalog --------------------------------------------------------------------

section("Catalog", function()
	local ids, names = {}, {}
	local counts: { [string]: number } = {}
	local levels, passes = {}, {}
	local total, forCoins = 0, 0
	local function add(key: string)
		counts[key] = (counts[key] or 0) + 1
	end
	for _, kind in KINDS do
		for _, item in Cosmetics.list(kind) do
			local id = item.id
			check(id .. " is unique", not ids[id])
			ids[id] = true
			check(id .. " has a name of its own", #item.name > 0 and not names[item.name], item.name)
			names[item.name] = true
			check(id .. " fits an attribute and a request", #id <= 40)
			check(id .. " has one way to get it", (item.price ~= nil) == (item.source == "Coins")
				and (item.level ~= nil) == (item.source == "Level")
				and (item.pass ~= nil) == (item.source == "Pass")
				and (item.season ~= nil) == (item.source == "Season")
				and (item.weight ~= nil) == (item.source == "Box")
				and (item.rebirth ~= nil) == (item.source == "Rebirth")
				and (item.rarity == "Default") == (item.source == "Default"))
			add(item.source)
			add(kind .. (if item.source == "Pass" then " pass" elseif item.source == "Default" then " default" else ""))
			local isLook = kind ~= "Skill" and kind ~= "Emote"
			if isLook and (item.source == "Coins" or item.source == "Level") then
				add(`{kind} {item.rarity}`)
			end
			if item.source == "Coins" then
				equal(id .. " price", item.price, PRICES[item.rarity])
				total += item.price
				forCoins += 1
			elseif item.source == "Level" then
				table.insert(levels, `{item.level} {id}`)
			elseif item.source == "Pass" then
				local product = Products.get(item.pass)
				check(id .. " pass exists", product and product.kind == "Pass", item.pass)
				table.insert(passes, `{id} {item.pass}`)
			end
		end
	end
	-- Every battle pass cosmetic sits in its season exactly once, and nothing else does.
	local placed: { [string]: number } = {}
	for _, season in Seasons.LIST do
		for _, row in Seasons.ROWS do
			for _, reward in season.items[row] do
				placed[reward.id] = (placed[reward.id] or 0) + 1
				local item = Cosmetics.exists(reward.kind, reward.id) and Cosmetics.get(reward.kind, reward.id)
				check(reward.id .. " is a cosmetic of that season", item and item.source == "Season" and item.season == season.id)
			end
		end
		for _, key in season.products do
			local product = Products.get(key)
			check(key .. " is a pass of that season", product and product.kind == "Pass" and product.season == season.id)
		end
	end
	for _, kind in KINDS do
		for _, item in Cosmetics.list(kind) do
			if item.source == "Season" then
				equal(item.id .. " can be earned once", placed[item.id], 1)
			end
		end
	end
	for key, want in {
		Default = 5,
		Coins = 20,
		Level = 8,
		Box = 12,
		Rebirth = 3,
		Skill = 6,
		Emote = 10,
		Pass = 4,
		Season = 11,
		Disc = 19,
		Trail = 10,
		KO = 9,
		["Disc pass"] = 1,
		["Trail pass"] = 2,
		["KO pass"] = 1,
		["Disc default"] = 1,
		["Trail default"] = 1,
		["KO default"] = 1,
		["Disc Common"] = 4,
		["Disc Uncommon"] = 3,
		["Disc Rare"] = 3,
		["Disc Epic"] = 2,
		["Trail Uncommon"] = 2,
		["Trail Rare"] = 2,
		["Trail Epic"] = 2,
		["KO Rare"] = 2,
		["KO Epic"] = 2,
		["KO Legendary"] = 2,
	} :: any do
		equal("count of " .. key, counts[key], want)
	end
	equal("coin items", forCoins, 20)
	equal("price of all coin items", total, 24850)
	table.sort(levels)
	equal("level rewards", table.concat(levels, ", "), LEVELS)
	table.sort(passes)
	equal(
		"pass items",
		table.concat(passes, ", "),
		"disc_limited LimitedBundle, ko_limited LimitedBundle, trail_limited LimitedBundle, trail_vip Vip"
	)
end)

section("Catalog lookup", function()
	for _, kind in KINDS do
		local default = Cosmetics.defaultId(kind)
		equal(kind .. " default", Cosmetics.get(kind, default).source, "Default")
		for _, id in { "nope", "", 5, {}, true } :: { any } do
			check(
				`{kind} {typeof(id)} id falls back`,
				Cosmetics.get(kind, id).id == default and not Cosmetics.exists(kind, id)
			)
		end
		equal(kind .. " nil id falls back", Cosmetics.get(kind, nil).id, default)
	end
	equal("id of another kind falls back", Cosmetics.get("Trail", "disc_button").id, "trail_default")
	check("id of another kind does not exist", not Cosmetics.exists("Trail", "disc_button"))
end)

section("Coin packs", function()
	equal("every product", #Products.list(), 23)
	local keys = {}
	for _, product in Products.list() do
		check(product.key .. " is unique", not keys[product.key])
		keys[product.key] = true
		local goods = 0
		for _, field in { "coins", "boost", "box", "gift" } do
			goods += if (product :: any)[field] ~= nil then 1 else 0
		end
		equal(product.key .. " developer products hold exactly one thing", goods, if product.kind == "Product" then 1 else 0)
		if product.gift then
			local content = Products.get(product.gift)
			check(product.key .. " gives something real for the same price", content and not content.gift and content.price == product.price)
		end
		check(product.key .. " is ready only with an id", Products.isReady(product.key) == (product.id > 0))
	end
	check(
		"coins of the packs",
		Products.get("CoinsSmall").coins == 500
			and Products.get("CoinsMedium").coins == 1500
			and Products.get("CoinsLarge").coins == 4000
	)
	equal("id 0 finds nothing", Products.byId("Product", 0), nil)
end)

section("Disc colors", function()
	local function distance(a: Color3, b: Color3): number
		return (Vector3.new(a.R, a.G, a.B) - Vector3.new(b.R, b.G, b.B)).Magnitude * 255
	end
	for _, item in Cosmetics.list("Disc") do
		for name, color in {
			mine = Config.TeamColorMine,
			enemy = Config.TeamColorEnemy,
			threat = Config.ThreatColor,
		} do
			local gap = distance(item.look.body, color)
			check(`{item.id} body against {name}`, gap >= 100, gap)
		end
	end
end)

-- Discs ----------------------------------------------------------------------

-- Farthest point of a piece from the disc axis, and from the disc plane.
local function reachOf(piece: any): (number, number)
	local half = piece.size / 2
	if piece.part.Shape == Enum.PartType.Cylinder then
		local at = piece.offset.Position
		local axis = piece.offset.XVector
		check("a dot lies flat", math.abs(axis.Y) > 0.999, axis)
		return Vector3.new(at.X, 0, at.Z).Magnitude + half.Y, math.abs(at.Y) + half.X
	end
	local far, high = 0, 0
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				-- A wedge has no corner at its upper front edge (-Z).
				if not (piece.part.Shape == Enum.PartType.Wedge and y == 1 and z == -1) then
					local corner = piece.offset * Vector3.new(half.X * x, half.Y * y, half.Z * z)
					far = math.max(far, Vector3.new(corner.X, 0, corner.Z).Magnitude)
					high = math.max(high, math.abs(corner.Y))
				end
			end
		end
	end
	return far, high
end

local function destroyPieces(pieces: { any })
	for _, piece in pieces do
		piece.part:Destroy()
	end
end

section("Disc patterns", function()
	local diameter = Config.DiscRadius * 2
	local limit = diameter * 0.78 / 2
	check("limit is 0.936 studs", math.abs(limit - 0.936) < 1e-6, limit)
	for _, item in Cosmetics.list("Disc") do
		local id = item.id
		check(id .. " pattern exists", DiscPatterns.has(item.look.pattern), item.look.pattern)
		check(id .. " material exists", pcall(function()
			return (Enum.Material :: any)[item.look.material]
		end))
		local pieces = DiscPatterns.build(item.look, diameter)
		check(id .. " has 1 to 8 pieces", #pieces >= 1 and #pieces <= 8, #pieces)
		local far, high = 0, 0
		local safe, typed = true, true
		for _, piece in pieces do
			local pieceFar, pieceHigh = reachOf(piece)
			far, high = math.max(far, pieceFar), math.max(high, pieceHigh)
			local part = piece.part
			safe = safe
				and part.Anchored
				and not part.CanCollide
				and not part.CanTouch
				and not part.CanQuery
				and part.Parent == nil
			typed = typed
				and typeof(piece.color) == "Color3"
				and typeof(piece.material) == "EnumItem"
				and piece.size.X > 0
				and piece.size.Y > 0
				and piece.size.Z > 0
		end
		check(id .. " stays inside the rim", far <= limit + 1e-3, far)
		check(id .. " is at most 0.5 high", high <= 0.25 + 1e-3, high)
		check(id .. " pieces never touch the game", safe)
		check(id .. " pieces are complete", typed)
		destroyPieces(pieces)
	end

	local body = Color3.fromRGB(1, 2, 3)
	local plain = DiscPatterns.build({ pattern = "Plain", body = body }, diameter)
	for name, look in {
		unknown = { pattern = "Nope", body = body },
		missing = { body = body },
		["odd material"] = { pattern = "Nope", body = body, material = "Cheese" },
	} :: any do
		local pieces = DiscPatterns.build(look, diameter)
		local same = #pieces == #plain
		for index, piece in pieces do
			same = same
				and piece.size == plain[index].size
				and piece.color == plain[index].color
				and piece.material == plain[index].material
		end
		check(name .. " pattern is drawn as Plain", same)
		destroyPieces(pieces)
	end
	destroyPieces(plain)
	check("has() of an unknown pattern", not DiscPatterns.has("Nope") and not DiscPatterns.has(5))
end)

-- Trails ---------------------------------------------------------------------

-- How far a color is from the line between `base` and white.
local function offShade(color: Color3, base: Color3): number
	local best = math.huge
	for step = 0, 10 do
		local shade = base:Lerp(WHITE, step * 0.05)
		best = math.min(best, math.abs(shade.R - color.R) + math.abs(shade.G - color.G) + math.abs(shade.B - color.B))
	end
	return best
end

section("Trails", function()
	local function countOf(host: Instance): (number, number)
		local trails, emitters = 0, 0
		for _, child in host:GetDescendants() do
			if child:IsA("Trail") then
				trails += 1
			elseif child:IsA("ParticleEmitter") then
				emitters += 1
			end
		end
		return trails, emitters
	end
	local looks: { [string]: any } = {
		unknown = { style = "Nope" },
		missing = {},
		["unknown with colors"] = { style = "Nope", colors = {} },
	}
	for _, item in Cosmetics.list("Trail") do
		looks[item.id] = item.look
		check(item.id .. " style exists", TrailStyles.has(item.look.style), item.look.style)
		check(item.id .. " has a card picture", CosmeticArt.has("Trail", item.look.style), item.look.style)
		check(item.id .. " has two colors at most", item.look.colors == nil or #item.look.colors <= 2)
	end
	check("has() of an unknown style", not TrailStyles.has("Nope"))
	for name, look in looks do
		local host = Instance.new("Part")
		local decor = TrailStyles.build(look, host, Config.TrailTime)
		local trails, emitters = countOf(host)
		check(name .. " has 2 trails and 2 emitters at most", trails <= 2 and emitters <= 2 and trails + emitters > 0, `{trails} {emitters}`)
		if string.find(name, "unknown") or name == "missing" then
			check(name .. " is drawn as Ribbon", trails == 1 and emitters == 0)
		end
		local off = true
		for _, child in host:GetDescendants() do
			if child:IsA("Trail") or child:IsA("ParticleEmitter") then
				off = off and not (child :: any).Enabled
			end
		end
		check(name .. " starts switched off", off)
		decor.setEnabled(true)
		for level = 0, 3 do
			decor.setLook(Config.TeamColorMine, level)
		end
		decor.setLook(Config.ThreatColor, 3)
		local worst = 0
		for _, child in host:GetDescendants() do
			if child:IsA("Trail") or child:IsA("ParticleEmitter") then
				check(name .. " is switched on", (child :: any).Enabled)
				for _, key in (child :: any).Color.Keypoints do
					local color: Color3 = key.Value
					if color.R + color.G + color.B > 0.4 then -- the dark core of the eclipse stays dark
						worst = math.max(worst, offShade(color, Config.ThreatColor))
					end
				end
			end
		end
		check(name .. " turns to the threat color", worst < 0.03, worst)
		decor.clear()
		decor.setEnabled(false)
		decor.destroy()
		equal(name .. " leaves nothing behind", #host:GetDescendants(), 0)
		host:Destroy()
	end
end)

-- KO effects -----------------------------------------------------------------

section("KO effects", function()
	for _, item in Cosmetics.list("KO") do
		local id, style = item.id, item.look.style
		local build = KoStyles[style]
		check(id .. " style exists", type(build) == "function", style)
		check(id .. " has a card picture", CosmeticArt.has("KO", style), style)
		check(id .. " has four colors at most", item.look.colors == nil or #item.look.colors <= 4)
		for name, look in { [id] = item.look, [id .. " without colors"] = { style = style } } do
			local specs = build(look)
			check(name .. " has 1 to 5 emitters", #specs >= 1 and #specs <= 5, #specs)
			local particles, life, size = 0, 0, 0
			for index, spec in specs do
				particles += spec.count
				check(`{name} {index} emits whole particles`, spec.count >= 1 and spec.count == math.floor(spec.count))
				check(
					`{name} {index} has Size and Speed for the scale`,
					typeof(spec.props.Size) == "NumberSequence" and typeof(spec.props.Speed) == "NumberRange"
				)
				local emitter = Instance.new("ParticleEmitter")
				local ok, err = pcall(function()
					for property, value in spec.props do
						(emitter :: any)[property] = value
					end
				end)
				check(`{name} {index} properties are valid`, ok, err)
				life = math.max(life, emitter.Lifetime.Max)
				for _, key in emitter.Size.Keypoints do
					size = math.max(size, key.Value + key.Envelope)
				end
				emitter:Destroy()
			end
			check(name .. " has 60 particles at most", particles <= 60, particles)
			check(name .. " is over in 1.5 seconds", life <= 1.5 + 1e-6, life)
			check(name .. " pieces are 14 studs at most", size <= 14, size)
		end
	end
	check("the default effect needs no colors", #KoStyles.Pop({}) > 0)
	equal("an unknown KO id gets the default look", Cosmetics.get("KO", "ko_nope").look.style, "Pop")
	equal("an unknown style has no function, Effects then uses Pop", KoStyles.Nope, nil)
end)

return result
