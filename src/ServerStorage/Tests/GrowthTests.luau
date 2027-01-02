--!strict
-- Logic tests for boxes, rebirths, the experience chain and gifts (contract 26.5 to 26.8).
-- In Edit: loadstring(game.ServerStorage.Tests.GrowthTests.Source)()

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Services = ServerScriptService.Server.Services :: any
local Defs = ReplicatedStorage.Shared.Defs :: any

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

local function load(source: string, name: string, stubs: any, globals: any?): any
	local env: any = table.clone(globals or {})
	env.require = function(module: any): any
		local stub = stubs[module.Name]
		assert(stub ~= nil, `{name} requires {module.Name}, which has no stub`)
		return stub
	end
	local chunk = assert((loadstring :: any)(source, name))
	return (setfenv :: any)(chunk, setmetatable(env, { __index = (getfenv :: any)() }))()
end
local function real(module: any, stubs: any): any
	return load(module.Source, module.Name, stubs, { script = module })
end

local Config = real(ReplicatedStorage.Shared.Config, {})
local Cosmetics = real(Defs.Cosmetics, {})
local Growth = real(Defs.Growth, { Cosmetics = Cosmetics })
local Profile = real(Services.Profile, {})
local RewardRules = real(Services.RewardRules, { Config = Config, MatchHooks = {}, MatchRules = {} })
local nextId = 100
local productSource = string.gsub(Defs.Products.Source, "id = %d+,", function()
	nextId += 1
	return `id = {nextId},`
end)
local Products = load(productSource, "Products", {}, { script = Defs.Products })

local function xpOf(level: number): number
	local xp = 0
	while RewardRules.level(xp) < level do
		xp += 10
	end
	return xp
end

-- Numbers --------------------------------------------------------------------

for _, kind in Growth.BOX_KINDS do
	local total, last = 0, math.huge
	for _, item in Growth.pool(kind) do
		total += item.weight
		check(kind .. " box: the likely things come first", item.weight <= last)
		last = item.weight
	end
	equal(kind .. " box: the shown chances add up to 100", total, 100)
	local pool = Growth.pool(kind)
	equal(kind .. " box: lowest roll", Growth.draw(kind, 0).id, pool[1].id)
	equal(kind .. " box: highest roll", Growth.draw(kind, 0.999999).id, pool[#pool].id)
	local seen: { [string]: number } = {}
	for roll = 0, 999 do
		local id = Growth.draw(kind, roll / 1000).id
		seen[id] = (seen[id] or 0) + 1
	end
	for _, item in pool do
		check(`{item.id} comes as often as it says`, math.abs((seen[item.id] or 0) - item.weight * 10) <= 1, seen[item.id])
	end
end
equal("first rebirth", Growth.rebirthLevel(0), 5)
equal("second rebirth", Growth.rebirthLevel(1), 8)
equal("rebirths stop getting harder", Growth.rebirthLevel(50), Growth.REBIRTH_TOP)
equal("no step, no bonus", Growth.boostFactor(0), 1)
do
	local steps, lastPrice, lastFactor = 0, 0, 1
	for _, product in Products.list("Product") do
		if product.boost then
			steps += 1
			equal(product.key .. " is the next step", product.boost, steps)
			check(product.key .. " costs more and gives more", product.price > lastPrice and Growth.boostFactor(steps) > lastFactor)
			lastPrice, lastFactor = product.price, Growth.boostFactor(steps)
		end
	end
	equal("a product for every step", steps, #Growth.BOOSTS)
end

-- Services -------------------------------------------------------------------

local function newWorld(studio: boolean): any
	local world: any = { now = 1000, people = {}, sent = {}, prompts = {}, shelves = {}, policy = {}, prices = {}, inMatch = {}, views = {} }
	local changed, loadedFns, bought = {}, {}, {}
	local profiles: { [any]: any } = {}
	local owns: { [any]: { [string]: boolean } } = {}
	local requests: { [string]: any } = {}
	local function remote(name: string): any
		return {
			OnServerEvent = {
				Connect = function(_self: any, fn: any)
					requests[name] = fn
				end,
			},
			FireClient = function(_self: any, player: any, answer: any)
				table.insert(world.sent, { to = player, answer = answer })
				world.last = answer
			end,
		}
	end
	local function named(names: { string }): any
		local out = {}
		for _, name in names do
			out[name] = { Name = name }
		end
		return out
	end
	local players: any = {
		GetPlayerByUserId = function(_self: any, id: number): any
			for _, player in world.people do
				if player.UserId == id then
					return player
				end
			end
			return nil
		end,
		PlayerRemoving = { Connect = function() end },
	}
	local services: any = {
		HttpService = HttpService,
		Players = players,
		RunService = {
			IsStudio = function()
				return studio
			end,
		},
		MarketplaceService = {
			GetUsersPriceLevelsAsync = function(_self: any, ids: { number })
				local out = {}
				for _, id in ids do
					table.insert(out, { UserId = id, PriceLevel = world.prices[id] or 1000 })
				end
				return out
			end,
		},
		ReplicatedStorage = {
			Shared = {
				LongValue = { Name = "LongValue" },
				Defs = named({ "Growth", "Products" }),
				Remotes = {
					GrowthRequest = remote("Growth"),
					GrowthResult = remote("GrowthResult"),
					GiftRequest = remote("Gift"),
					GiftResult = remote("GiftResult"),
				},
			},
		},
	}
	local globals = {
		game = {
			GetService = function(_self: any, name: string): any
				return services[name]
			end,
		},
		script = {
			Parent = named({
				"Analytics",
				"DataService",
				"MatchService",
				"PolicyCheck",
				"ProductService",
				"RateLimit",
				"RewardRules",
				"RewardService",
			}),
		},
		os = {
			clock = function(): number
				return world.now
			end,
			time = function(): number
				return world.now
			end,
		},
		task = {
			spawn = function(fn: any, ...: any)
				fn(...)
			end,
		},
		print = function() end,
	}
	local Data: any = {
		get = function(player: any): any
			return profiles[player]
		end,
		update = function(player: any, fn: any): boolean
			if not profiles[player] or world.broken then
				return false
			end
			local draft = Profile.copy(profiles[player])
			fn(draft)
			profiles[player] = Profile.freeze(draft)
			for _, listener in changed do
				listener(player, profiles[player])
			end
			return true
		end,
		save = function(): boolean
			return true
		end,
		onLoaded = function(fn: any)
			table.insert(loadedFns, fn)
		end,
		onChanged = function(fn: any)
			table.insert(changed, fn)
		end,
	}
	local stubs: any = {
		Growth = Growth,
		Products = Products,
		RewardRules = RewardRules,
		RateLimit = real(Services.RateLimit, {}),
		LongValue = {
			set = function(player: any, name: string, text: string)
				world.views[player] = world.views[player] or {}
				world.views[player][name] = HttpService:JSONDecode(text)
			end,
		},
		Analytics = { custom = function() end },
		DataService = Data,
		MatchService = {
			isInMatch = function(player: any): boolean
				return world.inMatch[player] == true
			end,
		},
		PolicyCheck = {
			get = function(player: any): any
				return world.policy[player] or { boxes = true, trade = true }
			end,
			onKnown = function() end,
			start = function() end,
		},
		RewardService = {
			grant = function(player: any, _reason: string, amount: number): number
				return if Data.update(player, function(draft: any)
						draft.coins += amount
					end)
					then amount
					else 0
			end,
			spend = function(player: any, amount: number): boolean
				if profiles[player].coins < amount then
					return false
				end
				return Data.update(player, function(draft: any)
					draft.coins -= amount
				end)
			end,
		},
		ProductService = {
			addShelf = function(field: string, shelf: any)
				world.shelves[field] = shelf
			end,
			owns = function(player: any, key: string): boolean
				return owns[player][key] == true
			end,
			grantPass = function(player: any, key: string)
				owns[player][key] = true
			end,
			onPurchased = function(fn: any)
				table.insert(bought, fn)
			end,
			prompt = function(player: any, key: string): (boolean, string?)
				local product = Products.get(key)
				local ok, reason = world.shelves[if product.gift then "gift" elseif product.boost then "boost" else "box"].gate(player, product)
				if ok then
					table.insert(world.prompts, key)
				end
				return ok, if ok then nil else reason
			end,
		},
	}
	world.growth = load(Services.GrowthService.Source, "GrowthService", stubs, globals)
	world.gifts = load(Services.GiftService.Source, "GiftService", stubs, globals)
	world.growth.start()
	world.gifts.start()

	function world.join(id: number, fields: any?): any
		local attributes: any = { DataReady = true }
		local player: any = { UserId = id, DisplayName = "P" .. id, Parent = players }
		function player.GetAttribute(_self: any, name: string): any
			return attributes[name]
		end
		function player.SetAttribute(_self: any, name: string, value: any)
			attributes[name] = value
		end
		table.insert(world.people, player)
		owns[player] = {}
		local profile = Profile.default()
		for key, value in fields or {} do
			profile[key] = value
		end
		profiles[player] = Profile.freeze(profile)
		for _, fn in loadedFns do
			fn(player, profiles[player])
		end
		return player
	end
	function world.leave(player: any)
		player.Parent = nil
		table.remove(world.people, table.find(world.people, player))
	end
	function world.ask(remoteName: string, player: any, ...: any): any
		world.now += 2
		world.last = nil
		requests[remoteName](player, ...)
		return world.last
	end
	-- What ProductService does with a receipt.
	function world.buy(player: any, key: string, purchaseId: string): boolean
		local product = Products.get(key)
		local shelf = world.shelves[if product.gift then "gift" elseif product.boost then "boost" else "box"]
		local ok = shelf.give(player, product, purchaseId)
		for _, fn in bought do
			fn(player, key)
		end
		return ok
	end
	world.get, world.owns = Data.get, stubs.ProductService.owns
	return world
end

do -- boxes of levels
	local world = newWorld(true)
	local player = world.join(1, { xp = xpOf(5) })
	local boxes = world.get(player).boxes
	check("levels 2 to 5 give two boxes of each", boxes.Skill == 2 and boxes.Emote == 2, `{boxes.Skill} {boxes.Emote}`)
	equal("the client sees them", world.views[player].Growth.boxes.Skill, 2)
	local answer = world.ask("Growth", player, "Open", "Skill")
	check("a box opens", answer.ok and answer.action == "Open" and Cosmetics.exists("Skill", answer.id), answer.reason)
	check("and is used up", world.get(player).boxes.Skill == 1 and world.get(player).owned[answer.id] == true)
	check("first thing is new", not answer.duplicate)
	world.ask("Growth", player, "Open", "Skill")
	answer = world.ask("Growth", player, "Open", "Skill")
	check("no box, nothing opens", not answer.ok and answer.reason == "NoBox")
	for _, bad in { { "Open", "Disc" }, { "Open" }, { "Nope", "Skill" }, { 5, 5 } } :: { any } do
		equal("bad request is ignored", world.ask("Growth", player, bad[1], bad[2]), nil)
	end

	local all = {}
	for _, item in Growth.pool("Emote") do
		all[item.id] = true
	end
	local rich = world.join(2, { owned = all, boxes = { Skill = 0, Emote = 1 } })
	answer = world.ask("Growth", rich, "Open", "Emote")
	check("a duplicate pays coins", answer.ok and answer.duplicate and world.get(rich).coins == Growth.DUPLICATE, world.get(rich).coins)
end

do -- buying boxes with coins
	local world = newWorld(true)
	local player = world.join(1, { coins = Growth.BOX_PRICE + 10 })
	local answer = world.ask("Growth", player, "Buy", "Emote")
	check("a box for coins", answer.ok and world.get(player).coins == 10 and world.get(player).boxes.Emote == 1)
	answer = world.ask("Growth", player, "Buy", "Emote")
	check("too few coins", not answer.ok and answer.reason == "NotEnough" and answer.short == Growth.BOX_PRICE - 10)
	local other = world.join(2, { coins = 5000 })
	world.policy[other] = { boxes = false, trade = true }
	answer = world.ask("Growth", other, "Buy", "Skill")
	check("closed by the rules of the country", not answer.ok and answer.reason == "NotForSale" and world.get(other).coins == 5000)
	check("for Robux too", not world.shelves.box.gate(other, Products.get("BoxSkill")))
	if not Growth.SELL_BOXES then
		local live = newWorld(false)
		local visitor = live.join(3, { coins = 5000, boxes = { Skill = 1, Emote = 0 } })
		equal("on Roblox nothing is sold yet", live.ask("Growth", visitor, "Buy", "Skill").reason, "NotForSale")
		check("but free boxes open", live.ask("Growth", visitor, "Open", "Skill").ok)
	end
	check("bought box arrives", world.buy(player, "BoxSkill", "x") and world.get(player).boxes.Skill == 1)
end

do -- rebirth
	local world = newWorld(true)
	local player = world.join(1, { xp = xpOf(4), coins = 7, owned = { disc_button = true }, boost = 2 })
	equal("too early", world.ask("Growth", player, "Rebirth").reason, "Level")
	local ready = world.join(2, { xp = xpOf(6), coins = 7, owned = { disc_button = true }, boost = 2 })
	world.inMatch[ready] = true
	equal("not in a match", world.ask("Growth", ready, "Rebirth").reason, "InMatch")
	world.inMatch[ready] = nil
	local answer = world.ask("Growth", ready, "Rebirth")
	local profile = world.get(ready)
	check("reborn", answer.ok and answer.rebirth == 1 and profile.rebirth == 1 and profile.xp == 0, answer.reason)
	check("everything else stays", profile.owned.disc_button and profile.boost == 2 and profile.coins == 7 + Growth.REBIRTH_COINS)
	check("level boxes come again", profile.boxLevel == 1 and profile.bestLevel == 6)
	equal("the next one needs more", world.views[ready].Growth.need, 8)
	equal("title for everybody", ready:GetAttribute("Rebirth"), 1)
	equal("not twice", world.ask("Growth", ready, "Rebirth").reason, "Level")
end

do -- chain
	local world = newWorld(true)
	local player = world.join(1)
	local gate = world.shelves.boost.gate
	check("the first step is on sale", gate(player, Products.get("Boost1")))
	check("the second is not yet", not gate(player, Products.get("Boost2")))
	check("bought", world.buy(player, "Boost1", "a") and world.get(player).boost == 1)
	check("once", not gate(player, Products.get("Boost1")) and gate(player, Products.get("Boost2")))
	world.buy(player, "Boost1", "b")
	check("paid twice: coins instead", world.get(player).boost == 1 and world.get(player).coins == 3 * Growth.BOOST_COINS, world.get(player).coins)
end

do -- gifts
	local world = newWorld(true)
	local a, b = world.join(1), world.join(2)
	check("only through a request", not world.shelves.gift.gate(a, Products.get("GiftVip")))
	equal("nobody there", world.ask("Gift", a, "Send", 99, "GiftVip").reason, "Gone")
	equal("not to myself", world.ask("Gift", a, "Send", 1, "GiftVip").reason, "Gone")
	equal("only gifts", world.ask("Gift", a, "Send", 2, "Vip").reason, "Unknown")
	world.policy[b] = { boxes = true, trade = false }
	equal("closed by the rules of a country", world.ask("Gift", a, "Send", 2, "GiftVip").reason, "Country")
	world.policy[b] = nil
	world.prices[1], world.prices[2] = 600, 1000
	equal("no cheap gifts into a dearer country", world.ask("Gift", a, "Send", 2, "GiftVip").reason, "Price")
	world.prices[1] = 1000
	local answer = world.ask("Gift", a, "Send", 2, "GiftVip")
	check("the purchase window opens", answer.ok and answer.to == "P2" and #world.prompts == 1, answer.reason)
	table.clear(world.sent)
	world.buy(a, "GiftVip", "g1")
	check("the other one has it", world.owns(b, "Vip") and not world.owns(a, "Vip") and world.get(b).gifts.passes.Vip == true)
	equal("nothing left over", #world.get(a).gifts.locker, 0)
	local told: any = {}
	for _, message in world.sent do
		told[message.to] = message.answer.action
	end
	check("both are told", told[a] == "Sent" and told[b] == "Received", `{told[a]} {told[b]}`)
	equal("not a second time", world.ask("Gift", a, "Send", 2, "GiftVip").reason, "Has")

	world.ask("Gift", a, "Send", 2, "GiftCoinsSmall")
	world.leave(b)
	world.buy(a, "GiftCoinsSmall", "g2")
	check("somebody who left: it waits", #world.get(a).gifts.locker == 1 and world.last.action == "Kept")
	local c = world.join(3)
	answer = world.ask("Gift", a, "Give", 3, "g2")
	check("and goes to somebody else", answer.ok and world.get(c).coins == 500 and #world.get(a).gifts.locker == 0, answer.reason)
	equal("only once", world.ask("Gift", a, "Give", 3, "g2").reason, "Unknown")
	world.buy(a, "GiftVip", "g3")
	check("without a name it waits too", #world.get(a).gifts.locker == 1)
	check("and can be kept", world.ask("Gift", a, "Use", "g3").ok and world.owns(a, "Vip"))
end

return result
