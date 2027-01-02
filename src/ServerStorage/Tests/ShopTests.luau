--!strict
-- Logic tests for ShopRules, ShopService, ProductService, LeaderboardService, Analytics and SettingsService.
-- Returns { passed, failed, messages }. In Edit: loadstring(game.ServerStorage.Tests.ShopTests.Source)()
-- Each world has its own clock, players, stores and MarketplaceService. No purchase window ever opens.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local Services = ServerScriptService.Server.Services :: any
local Shared = ReplicatedStorage.Shared :: any

local ATTRIBUTE_LIMIT = 50 -- characters, with server authority
local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
local NOT_YET = Enum.ProductPurchaseDecision.NotProcessedYet
-- Ids given to the products in tests, in catalog order.
local ID = { DoubleCoins = 101, Vip = 102, LimitedBundle = 103, CoinsSmall = 104, CoinsMedium = 105, CoinsLarge = 106 }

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

-- An error in one section must not hide the others.
local function section(name: string, fn: () -> ())
	local ok, err = xpcall(fn, debug.traceback :: any)
	if not ok then
		check(name .. " ran to the end", false, err)
	end
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = copy(item)
	end
	return out
end

local function run(source: string, name: string, env: any): any
	local chunk = assert((loadstring :: any)(source, name))
	return (setfenv :: any)(chunk, setmetatable(env, { __index = (getfenv :: any)() }))()
end

local function newSignal(): any
	local fns = {}
	return {
		Connect = function(_, fn)
			table.insert(fns, fn)
		end,
		fns = fns,
	}
end

-- Something with attributes and long values (Shared.LongValue).
local function newHolder(fields: any): any
	local attributes: { [string]: any } = {}
	fields.long = {}
	fields.SetAttribute = function(_, name: string, value: any)
		if type(value) == "string" and #value > ATTRIBUTE_LIMIT then
			error(`{name}: Attribute string value exceeds 50 character limit`)
		end
		attributes[name] = value
	end
	fields.GetAttribute = function(_, name: string): any
		return attributes[name]
	end
	return fields
end

local LongValueStub = {
	set = function(parent: any, name: string, text: string)
		assert(type(text) == "string", "text expected")
		parent.long[name] = text
	end,
	get = function(parent: any, name: string): string?
		return parent.long[name]
	end,
}

local Config = run(Shared.Config.Source, "Config", {})
local Cosmetics = run(Shared.Defs.Cosmetics.Source, "Cosmetics", {})
local Growth = run(Shared.Defs.Growth.Source, "Growth", {
	script = { Parent = { Cosmetics = "Cosmetics" } },
	require = function(): any
		return Cosmetics
	end,
})
local SettingsDefs = run(Shared.Defs.Settings.Source, "Settings", {})
local Profile = run(Services.Profile.Source, "Profile", {})
local ShopRules = run(Services.ShopRules.Source, "ShopRules", {})
local Seasons = run(Shared.Defs.Seasons.Source, "Seasons", {
	script = { Parent = { Parent = { Config = "Config" } } },
	require = function(): any
		return Config
	end,
})

-- options: start (services to start), ids (products get test ids), live (not Studio), ownsPass(userId, id, world),
-- stores ({ [name]: { [key]: value } })
local function newWorld(options: any): any
	local world: any = {
		now = 0,
		errors = {},
		warnings = {},
		prints = {},
		events = {}, -- AnalyticsService calls
		answers = {}, -- ShopResult payloads
		prompts = {},
		saves = 0,
		updates = 0,
		budget = 100,
		stores = options.stores or {},
		storeCalls = 0,
	}

	-- Clock and threads
	local waiting: { any } = {}
	local order = 0
	local function resume(thread: thread, ...: any)
		local ok, err = coroutine.resume(thread, ...)
		if not ok then
			table.insert(world.errors, tostring(err))
		end
	end
	local function schedule(seconds: number, thread: thread, args: any)
		order += 1
		table.insert(waiting, { at = world.now + seconds, order = order, thread = thread, args = args })
	end
	local fakeTask = {
		spawn = function(fn: any, ...: any)
			resume(coroutine.create(fn), ...)
		end,
		delay = function(seconds: number, fn: any, ...: any)
			schedule(seconds, coroutine.create(fn), table.pack(...))
		end,
		wait = function(seconds: number?): number
			schedule(seconds or 0.03, coroutine.running(), table.pack(seconds))
			return coroutine.yield()
		end,
	}
	world.task = fakeTask
	function world.advance(seconds: number)
		local target = world.now + seconds
		while true do
			table.sort(waiting, function(a, b)
				if a.at ~= b.at then
					return a.at < b.at
				end
				return a.order < b.order
			end)
			local first = waiting[1]
			if not first or first.at > target + 1e-9 then
				break
			end
			table.remove(waiting, 1)
			world.now = math.max(world.now, first.at)
			resume(first.thread, table.unpack(first.args, 1, first.args.n))
		end
		world.now = target
	end
	local function fire(signal: any, ...: any)
		for _, fn in table.clone(signal.fns) do
			fakeTask.spawn(fn, ...)
		end
	end
	world.fire = fire
	local closing = newSignal()
	function world.close()
		fire(closing)
	end

	-- Services
	local here: { any } = {}
	local Players = { PlayerAdded = newSignal(), PlayerRemoving = newSignal() } :: any
	function Players.GetPlayers()
		return table.clone(here)
	end
	function Players.GetPlayerByUserId(_, id: number): any
		for _, player in here do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end
	local Marketplace = { PromptGamePassPurchaseFinished = newSignal() } :: any
	function Marketplace.UserOwnsGamePassAsync(_, userId: number, id: number): boolean
		return if options.ownsPass then options.ownsPass(userId, id, world) else false
	end
	local function prompt(kind: string): any
		return function(_, player: any, id: number)
			if world.promptError then
				error("prompt refused")
			end
			table.insert(world.prompts, { kind = kind, player = player, id = id })
		end
	end
	Marketplace.PromptGamePassPurchase = prompt("Pass")
	Marketplace.PromptProductPurchase = prompt("Product")
	world.marketplace = Marketplace

	local function record(kind: string): any
		return function(_, player: any, ...: any)
			if world.analyticsError then
				error("analytics down")
			end
			table.insert(world.events, { kind = kind, player = player, args = { ... } })
		end
	end
	local AnalyticsService = {
		LogEconomyEvent = record("economy"),
		LogFunnelStepEvent = record("funnel"),
		LogOnboardingFunnelStepEvent = record("onboarding"),
		LogCustomEvent = record("custom"),
	}

	local DataStoreService = {} :: any
	function DataStoreService.GetRequestBudgetForRequestType(_, kind: any): number
		assert(typeof(kind) == "EnumItem", "budget type")
		if world.budgetError then
			error("budget down")
		end
		return world.budget
	end
	function DataStoreService.GetOrderedDataStore(_, name: string): any
		local values = world.stores[name] or {}
		world.stores[name] = values
		local function touch()
			world.storeCalls += 1
			if world.storeError then
				error(world.storeError)
			end
		end
		return {
			UpdateAsync = function(_, key: string, fn: any)
				touch()
				local new = fn(values[key])
				if new ~= nil then
					values[key] = new
				end
			end,
			GetSortedAsync = function(_, ascending: boolean, size: number): any
				touch()
				assert(ascending == false, "highest first")
				local rows = {}
				for key, value in values do
					table.insert(rows, { key = key, value = value })
				end
				table.sort(rows, function(a, b)
					return a.value > b.value
				end)
				return {
					GetCurrentPage = function()
						return table.move(rows, 1, math.min(size, #rows), 1, {})
					end,
				}
			end,
		}
	end
	local UserService = {
		GetUserInfosByUserIdsAsync = function(_, ids: { number }): any
			if world.namesError then
				error("names down")
			end
			local out = {}
			for _, id in ids do
				table.insert(out, { Id = id, DisplayName = "user" .. id })
			end
			return out
		end,
	}

	local remotes = {
		ShopRequest = { OnServerEvent = newSignal() },
		SettingsRequest = { OnServerEvent = newSignal() },
		ShopResult = {
			FireClient = function(_, player: any, payload: any)
				player.lastAnswer = copy(payload)
				table.insert(world.answers, player.lastAnswer)
			end,
		},
	}
	local function moduleName(_: any, name: string): any
		return { Name = name }
	end
	local services: { [string]: any } = {
		Players = Players,
		ReplicatedStorage = {
			Shared = setmetatable(
				{ Defs = setmetatable({}, { __index = moduleName }), Remotes = remotes },
				{ __index = moduleName }
			),
		},
		MarketplaceService = Marketplace,
		AnalyticsService = AnalyticsService,
		DataStoreService = DataStoreService,
		UserService = UserService,
		RunService = {
			IsStudio = function()
				return not options.live
			end,
		},
		HttpService = HttpService,
	}

	-- Fake DataService: real profiles, frozen like the real ones, and a save that can be told to fail.
	local Data = {} :: any
	local profiles: { [any]: any } = {}
	local loaded, changed = {}, {}
	function Data.get(player: any): any
		return profiles[player]
	end
	function Data.update(player: any, fn: any): boolean
		world.updates += 1
		if not profiles[player] or world.refuseUpdate == world.updates then
			return false
		end
		local draft = copy(profiles[player])
		fn(draft)
		profiles[player] = Profile.freeze(draft)
		for _, listener in changed do
			fakeTask.spawn(listener, player, profiles[player])
		end
		return true
	end
	function Data.save(player: any): boolean
		world.saves += 1
		if world.onSave then
			return world.onSave(player, world.saves)
		end
		return profiles[player] ~= nil
	end
	function Data.onLoaded(fn: any)
		table.insert(loaded, fn)
	end
	function Data.onChanged(fn: any)
		table.insert(changed, fn)
	end
	world.data = Data
	-- `fields` overwrites parts of a new profile.
	function world.load(player: any, fields: any?)
		local profile = Profile.default()
		for key, value in fields or {} do
			profile[key] = copy(value)
		end
		profiles[player] = Profile.freeze(profile)
		player:SetAttribute("DataReady", true)
		for _, listener in loaded do
			fakeTask.spawn(listener, player, profiles[player])
		end
	end
	function world.unload(player: any)
		profiles[player] = nil
		player:SetAttribute("DataReady", false)
	end

	function world.join(id: number, fields: any?): any
		local player = newHolder({ UserId = id, Name = "p" .. id, DisplayName = "P" .. id })
		player:SetAttribute("DataReady", false)
		table.insert(here, player)
		fire(Players.PlayerAdded, player)
		if fields then
			world.load(player, fields)
		end
		return player
	end
	function world.leave(player: any)
		table.remove(here, table.find(here, player) :: number)
		fire(Players.PlayerRemoving, player)
		profiles[player] = nil
	end

	-- Modules, loaded on first require
	-- Never the real ids: 101 and up with `ids`, otherwise 0 (products that do not exist yet).
	local id = 100
	local productSource, replaced = string.gsub(Shared.Defs.Products.Source, "id = %d+,", function()
		id += 1
		return `id = {if options.ids then id else 0},`
	end)
	assert(replaced == 23, "23 products expected")
	local modules: { [string]: any } = {
		Config = Config,
		Cosmetics = Cosmetics,
		LongValue = LongValueStub,
		Settings = SettingsDefs,
		Products = run(productSource, "Products", {}),
		Profile = Profile,
		ShopRules = ShopRules,
		Seasons = Seasons,
		Growth = Growth,
		DataService = Data,
		MatchHooks = {},
		MatchRules = {},
		MatchService = {},
	}
	local function load(name: string): any
		if modules[name] then
			return modules[name]
		end
		local env: any = {
			game = {
				GetService = function(_, service: string): any
					return assert(services[service], service .. " has no stub")
				end,
				BindToClose = closing.Connect,
			},
			script = { Parent = setmetatable({ FindFirstChild = moduleName }, { __index = moduleName }) },
			task = fakeTask,
			os = setmetatable({
				clock = function()
					return world.now
				end,
				time = function()
					return world.unixNow or os.time()
				end,
			}, { __index = os }),
			Instance = {
				new = function(className: string): any
					world.folder = newHolder({ ClassName = className })
					return world.folder
				end,
			},
			print = function(...: any)
				table.insert(world.prints, table.concat({ ... }, " "))
			end,
			warn = function(...: any)
				table.insert(world.warnings, table.concat({ ... }, " "))
			end,
		}
		env.require = function(module: any): any
			return load(module.Name)
		end
		modules[name] = run(Services[name].Source, name, env)
		return modules[name]
	end
	world.module = load

	-- Requests come well apart unless a test says otherwise. Returns the answer to this request.
	function world.askNow(player: any, ...: any): any
		player.lastAnswer = nil
		fire(remotes.ShopRequest.OnServerEvent, player, ...)
		return player.lastAnswer
	end
	function world.ask(player: any, ...: any): any
		world.advance(0.31)
		return world.askNow(player, ...)
	end
	function world.setNow(player: any, ...: any)
		fire(remotes.SettingsRequest.OnServerEvent, player, ...)
	end
	function world.set(player: any, ...: any)
		world.advance(0.21)
		world.setNow(player, ...)
	end
	function world.count(kind: string, match: ((args: any) -> boolean)?): number
		local total = 0
		for _, event in world.events do
			if event.kind == kind and (not match or match(event.args)) then
				total += 1
			end
		end
		return total
	end
	-- Runs a receipt. `.decision` stays nil while the handler waits.
	function world.receipt(purchaseId: string, productId: any, userId: number): any
		local out: any = {}
		fakeTask.spawn(function()
			out.decision = Marketplace.ProcessReceipt({
				PlayerId = userId,
				PlaceIdWherePurchased = 1,
				PurchaseId = purchaseId,
				ProductId = productId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 49,
			})
			out.at = world.now
		end)
		return out
	end
	function world.finish(name: string)
		check(name .. ": no script errors", #world.errors == 0, table.concat(world.errors, " | "))
	end

	for _, name in options.start or {} do
		load(name).start()
	end
	return world
end

local SHOP = { "ProductService", "ShopService" }

local function item(kind: string, id: string): any
	assert(Cosmetics.exists(kind, id), id)
	return Cosmetics.get(kind, id)
end

-- ShopRules ------------------------------------------------------------------

section("ShopRules", function()
	local profile = Profile.default()
	profile.coins = 400
	local button, stripe, limited = item("Disc", "disc_button"), item("Disc", "disc_stripe"), item("Disc", "disc_limited")
	check("default is owned", ShopRules.owns(item("KO", "ko_default"), profile, 1, {}))
	check("coin item is not owned at first", not ShopRules.owns(button, profile, 30, { Vip = true }))
	check("level item one level short", not ShopRules.owns(stripe, profile, 2, {}))
	check("level item at its level", ShopRules.owns(stripe, profile, 3, {}))
	check("pass item without the pass", not ShopRules.owns(limited, profile, 30, { Vip = true, LimitedBundle = false }))
	check("pass item with the pass", ShopRules.owns(limited, profile, 1, { LimitedBundle = true }))
	profile.owned.disc_stripe, profile.owned.disc_limited = true, true
	check("owned entry does not unlock a level item", not ShopRules.owns(stripe, profile, 1, {}))
	check("owned entry does not unlock a pass item", not ShopRules.owns(limited, profile, 1, {}))
	profile.owned = {}
	check("unknown source is not owned", not ShopRules.owns({ id = "x", kind = "Disc", source = "Gift" }, profile, 30, {}))
	check("level item without a level", not ShopRules.owns({ id = "x", kind = "Disc", source = "Level" }, profile, 30, {}))
	check("pass item without a key", not ShopRules.owns({ id = "x", kind = "Disc", source = "Pass" }, profile, 30, {}))

	local function buy(name: string, what: any, coins: number, wantReason: string?, wantShort: number?)
		profile.coins = coins
		local ok, reason, short = ShopRules.judgeBuy(what, profile, 30, { LimitedBundle = true })
		check(
			"buy " .. name,
			ok == (wantReason == nil) and reason == wantReason and short == wantShort,
			`{ok} {reason} {short}`
		)
	end
	buy("with enough coins", button, 400)
	buy("with exactly the price", button, 150)
	buy("one coin short", button, 149, "NotEnough", 1)
	buy("50 short", button, 100, "NotEnough", 50)
	buy("nothing", nil, 400, "Unknown")
	buy("a level item", stripe, 9999, "NotForSale")
	buy("a pass item", limited, 9999, "NotForSale")
	buy("a default item", item("Disc", "disc_default"), 9999, "NotForSale")
	profile.owned.disc_button = true
	buy("twice", button, 9999, "Owned")
	buy("twice without coins", button, 0, "Owned")
	profile.owned = {}
	for name, price in { zero = 0, negative = -5, fraction = 1.5, infinite = math.huge, nan = 0 / 0, text = "150" } :: any do
		buy("at a broken price: " .. name, { id = "x", kind = "Disc", source = "Coins", price = price }, 9999, "NotForSale")
	end
	buy("without a price", { id = "x", kind = "Disc", source = "Coins" }, 9999, "NotForSale")

	local ok, reason = ShopRules.judgeEquip(nil, profile, 1, {})
	check("equip nothing", not ok and reason == "Unknown")
	ok, reason = ShopRules.judgeEquip(button, profile, 1, {})
	check("equip not owned", not ok and reason == "NotOwned")
	ok, reason = ShopRules.judgeEquip(item("Trail", "trail_default"), profile, 1, {})
	check("equip a default", ok and reason == nil)

	profile.owned = { disc_lime = true, disc_button = true, ghost = true }
	equal(
		"owned list: catalog order, no defaults, no unknown ids",
		ShopRules.ownedString(Cosmetics.list("Disc"), profile, 3, {}),
		"disc_button,disc_lime,disc_stripe"
	)
	equal("owned list of nothing", ShopRules.ownedString(Cosmetics.list("KO"), profile, 30, {}), "")
end)

-- ShopService ----------------------------------------------------------------

section("Buying", function()
	local world = newWorld({ start = SHOP })
	local bought = {}
	world.module("ShopService").onBought(function(_, what)
		table.insert(bought, what.id)
	end)
	local p = world.join(1)
	for _, request in { { "Buy", "Disc", "disc_button" }, { "Equip", "Disc", "disc_default" }, { "Prompt", "CoinsSmall" } } do
		local answer = world.ask(p, table.unpack(request))
		check(request[1] .. " before the data is loaded", answer and not answer.ok and answer.reason == "NotReady")
	end
	equal("nothing is written before the data is loaded", world.updates, 0)

	world.load(p, { coins = 400 })
	equal("nothing owned at first", p.long.Owned, "")
	equal("default disc worn", p:GetAttribute("EquipDisc"), "disc_default")
	local answer = world.ask(p, "Buy", "Disc", "disc_button")
	check(
		"answer of a purchase",
		answer.ok and answer.action == "Buy" and answer.kind == "Disc" and answer.id == "disc_button" and answer.reason == nil
	)
	equal("400 - 150", world.data.get(p).coins, 250)
	check("item is owned", world.data.get(p).owned.disc_button == true)
	equal("Owned value", p.long.Owned, "disc_button")
	equal("a new item is not put on", p:GetAttribute("EquipDisc"), "disc_default")

	answer = world.ask(p, "Buy", "Disc", "disc_button")
	check("second purchase of the same item", answer.reason == "Owned" and world.data.get(p).coins == 250)
	answer = world.ask(p, "Buy", "Disc", "disc_flower")
	check("not enough coins", answer.reason == "NotEnough" and answer.short == 150 and world.data.get(p).coins == 250)
	world.ask(p, "Buy", "Disc", "disc_flower")
	equal("ShopNotEnough once per item", world.count("custom"), 1)
	for id, want in {
		disc_stripe = "NotForSale",
		disc_limited = "NotForSale",
		disc_default = "NotForSale",
		nope = "Unknown",
		ko_bubble = "Unknown", -- another kind
	} :: any do
		equal("buy " .. id, world.ask(p, "Buy", "Disc", id).reason, want)
	end
	equal("unknown kind", world.ask(p, "Buy", "Hat", "disc_lime").reason, "Unknown")
	equal("kind with other letters", world.ask(p, "Buy", "disc", "disc_lime").reason, "Unknown")
	equal("refusals cost nothing", world.data.get(p).coins, 250)

	answer = world.ask(p, "Buy", "Disc", "disc_lime", 1, { price = 0 })
	check("extra arguments do not change the price", answer.ok and world.data.get(p).coins == 100)
	answer = world.ask(p, "Buy", "Disc", "disc_target")
	check("100 coins for 150", answer.reason == "NotEnough" and answer.short == 50)
	equal("onBought once per purchase", table.concat(bought, ","), "disc_button,disc_lime")

	equal("economy event per purchase", world.count("economy"), 2)
	check(
		"economy event content",
		world.count("economy", function(args)
			return args[1] == Enum.AnalyticsEconomyFlowType.Sink
				and args[2] == "Coins"
				and args[3] == 150
				and args[4] == 250
				and args[5] == Enum.AnalyticsEconomyTransactionType.Shop.Name
				and args[6] == "disc_button"
		end) == 1
	)
	equal("funnel step 3 once for two purchases", world.count("funnel"), 1)
	equal("onboarding 1 and 5 once each", world.count("onboarding"), 2)
	world.finish("buying")
end)

section("Everything owned", function()
	local world = newWorld({
		ids = true,
		start = SHOP,
		ownsPass = function()
			return true
		end,
	})
	local owned, want = {}, {}
	for _, kind in ShopRules.KINDS do
		for _, entry in Cosmetics.list(kind) do
			if entry.source == "Coins" or entry.source == "Season" or entry.source == "Box" then
				owned[entry.id] = true
			end
			if entry.source ~= "Default" then
				table.insert(want, entry.id)
			end
		end
	end
	local p = world.join(1, { xp = 23200, owned = owned, rebirth = 5 })
	equal("all ids, defaults left out", p.long.Owned, table.concat(want, ","))
	equal("58 ids", #want, 58)
	check("every one can be worn", world.ask(p, "Equip", "KO", "ko_limited").ok and world.ask(p, "Equip", "Trail", "trail_vip").ok)
	world.finish("everything owned")

	-- The real module on a real instance.
	local LongValue = run(Shared.LongValue.Source, "LongValue", {})
	local folder = Instance.new("Folder")
	LongValue.set(folder, "Owned", "x")
	LongValue.set(folder, "Owned", p.long.Owned)
	check("LongValue keeps the whole list", LongValue.get(folder, "Owned") == p.long.Owned and #folder:GetChildren() == 1)
	folder:Destroy()
end)

section("Malformed requests", function()
	local world = newWorld({ start = SHOP })
	local p = world.join(1, { coins = 5000 })
	local long = string.rep("a", 41)
	local requests: { any } = {
		{},
		{ 5 },
		{ {} },
		{ "Give", "Disc", "disc_button" },
		{ "buy", "Disc", "disc_button" },
		{ "Buy" },
		{ "Buy", "Disc" },
		{ "Buy", "Disc", 5 },
		{ "Buy", "Disc", { "disc_button" } },
		{ "Buy", {}, "disc_button" },
		{ "Buy", "Disc", "" },
		{ "Buy", "Disc", long },
		{ "Buy", long, "disc_button" },
		{ "Equip", 1, 2 },
		{ "Equip", "Disc", true },
		{ "Prompt" },
		{ "Prompt", 104 },
		{ "Prompt", {} },
		{ "Prompt", long },
		{ "Track" },
		{ "Track", 3 },
		{ "Track", 0 },
		{ "Track", 1.5 },
		{ "Track", 0 / 0 },
		{ "Track", "1" },
		{ "Track", {} },
	}
	for _, request in requests do
		world.ask(p, table.unpack(request))
	end
	equal("no answer", #world.answers, 0)
	equal("no change", world.updates, 0)
	equal("no funnel event", world.count("funnel"), 0)
	equal("40 letters are answered", world.ask(p, "Buy", "Disc", string.rep("a", 40)).reason, "Unknown")
	world.finish("malformed")
end)

section("Rate limit", function()
	local world = newWorld({ start = SHOP })
	local p = world.join(1, { coins = 5000 })
	local q = world.join(2, { coins = 5000 })
	world.advance(1)
	for _ = 1, 10 do
		world.askNow(p, "Buy", "Disc", "disc_button")
	end
	equal("ten at once: one purchase", world.data.get(p).coins, 4850)
	check(
		"ten at once: the purchase and one TooFast",
		#world.answers == 2 and world.answers[1].ok and world.answers[2].reason == "TooFast",
		#world.answers
	)
	check("another player is not slowed", world.askNow(q, "Buy", "Disc", "disc_button").ok)
	world.advance(0.2)
	world.askNow(p, "Buy", "Disc", "disc_lime")
	equal("0.2 seconds later is too soon", world.data.get(p).coins, 4850)
	world.advance(0.11)
	check("0.31 seconds later passes", world.askNow(p, "Buy", "Disc", "disc_lime").ok)

	world.advance(1)
	world.askNow(p, "Track", 1)
	check("Track does not block a purchase", world.askNow(p, "Buy", "Disc", "disc_target").ok)
	world.ask(p, "Track", 1)
	world.ask(p, "Track", 2)
	world.ask(p, "Track", 2)
	local steps = { 0, 0, 0 }
	for _, event in world.events do
		if event.kind == "funnel" and event.player == p then
			steps[event.args[3]] += 1
		end
	end
	equal("funnel steps once each", table.concat(steps, ","), "1,1,1")
	world.finish("rate limit")
end)

section("Wearing", function()
	local world = newWorld({ start = SHOP })
	local p = world.join(1, { coins = 1000, xp = 250 })
	equal("level 3 reward is owned", p.long.Owned, "disc_stripe,skill_leap,emote_laugh")
	local answer = world.ask(p, "Equip", "Disc", "disc_button")
	check("not owned", answer.reason == "NotOwned" and p:GetAttribute("EquipDisc") == "disc_default")
	equal("unknown id", world.ask(p, "Equip", "Disc", "nope").reason, "Unknown")
	equal("id of another kind", world.ask(p, "Equip", "Trail", "disc_stripe").reason, "Unknown")
	check("level reward", world.ask(p, "Equip", "Disc", "disc_stripe").ok)
	check(
		"worn and stored",
		p:GetAttribute("EquipDisc") == "disc_stripe" and world.data.get(p).equip.Disc == "disc_stripe"
	)
	world.ask(p, "Buy", "Disc", "disc_button")
	equal("buying keeps what is worn", p:GetAttribute("EquipDisc"), "disc_stripe")
	check("bought item", world.ask(p, "Equip", "Disc", "disc_button").ok and p:GetAttribute("EquipDisc") == "disc_button")
	local before = world.updates
	check("same item again is fine and writes nothing", world.ask(p, "Equip", "Disc", "disc_button").ok and world.updates == before)
	check("default is always allowed", world.ask(p, "Equip", "Disc", "disc_default").ok)
	equal("back to the default", p:GetAttribute("EquipDisc"), "disc_default")

	local q = world.join(2, { equip = { Disc = "disc_moon", Trail = "trail_vip", KO = "ko_default" } })
	check(
		"saved choice that is not owned shows the default",
		q:GetAttribute("EquipDisc") == "disc_default" and q:GetAttribute("EquipTrail") == "trail_default"
	)
	check(
		"the profile keeps the choice",
		world.data.get(q).equip.Disc == "disc_moon" and world.data.get(q).equip.Trail == "trail_vip"
	)
	world.data.update(q, function(data)
		data.xp = 250
	end)
	equal("a level gained in play unlocks its reward", q.long.Owned, "disc_stripe,skill_leap,emote_laugh")
	world.finish("wearing")
end)

section("Item not written", function()
	local world = newWorld({ start = SHOP })
	local p = world.join(1, { coins = 400 })
	world.refuseUpdate = world.updates + 2 -- the payment goes through, the item does not
	local answer = world.ask(p, "Buy", "Disc", "disc_button")
	check("coins come back", answer.reason == "NotReady" and world.data.get(p).coins == 400, world.data.get(p).coins)
	check("no item", world.data.get(p).owned.disc_button == nil and p.long.Owned == "")
	equal("no purchase in the funnel", world.count("funnel"), 0)
	world.finish("item not written")
end)

-- ProductService: passes and prompts -----------------------------------------

section("Products without ids", function()
	local asked = 0
	local world = newWorld({
		start = SHOP,
		ownsPass = function()
			asked += 1
			return true
		end,
	})
	local p = world.join(1, { coins = 10 })
	for key in ID do
		local answer = world.ask(p, "Prompt", key)
		check(key .. " is not for sale yet", answer.action == "Prompt" and answer.key == key and answer.reason == "NotReady")
	end
	equal("unknown key", world.ask(p, "Prompt", "Nope").reason, "Unknown")
	equal("no window", #world.prompts, 0)
	world.fire(world.marketplace.PromptGamePassPurchaseFinished, p, 0, true)
	equal("ownership of id 0 is not asked", asked, 0)
	check(
		"pass attributes are false",
		p:GetAttribute("PassDoubleCoins") == false
			and p:GetAttribute("PassVip") == false
			and p:GetAttribute("PassLimitedBundle") == false
	)
	check("start line", table.find(world.prints, "[DD] products: 0 of 23 have an id"))
	local receipt = world.receipt("r0", 0, 1)
	check("receipt with product id 0", receipt.decision == NOT_YET and world.data.get(p).coins == 10)
	world.finish("products without ids")
end)

section("Pass effects", function()
	local owners = { { ID.DoubleCoins }, { ID.Vip }, { ID.DoubleCoins, ID.Vip }, {}, { ID.Vip } }
	local world = newWorld({
		ids = true,
		start = SHOP,
		ownsPass = function(userId, id)
			return table.find(owners[userId], id) ~= nil
		end,
	})
	local Rewards = world.module("RewardService")
	local base = { Match = 10, Quest = 50, LevelUp = 50, Purchase = 500, Debug = 7 }
	local want = {
		{ Match = 20, Quest = 50, LevelUp = 50, Purchase = 500, Debug = 7 },
		{ Match = 10, Quest = 75, LevelUp = 50, Purchase = 500, Debug = 7 },
		{ Match = 20, Quest = 75, LevelUp = 50, Purchase = 500, Debug = 7 },
		base,
	}
	for id, amounts in want do
		local p = world.join(id, {})
		for reason, amount in amounts :: any do
			equal(`player {id} {reason}`, Rewards.grant(p, reason, (base :: any)[reason]), amount)
		end
	end
	local vip = world.join(5, { equip = { Disc = "disc_default", Trail = "trail_vip", KO = "ko_default" } })
	check(
		"VIP trail",
		vip:GetAttribute("PassVip") == true
			and vip.long.Owned == "trail_vip"
			and vip:GetAttribute("EquipTrail") == "trail_vip"
	)
	world.leave(vip)
	equal("quests paid on the way out still get the VIP bonus", Rewards.preview(vip, "Quest", 50), 75)
	world.advance(6)
	equal("passes are forgotten afterwards", next(world.module("ProductService").passes(vip)), nil)
	world.finish("pass effects")
end)

section("Pass checks", function()
	local asked: { [number]: number } = {}
	local truth: { [number]: (count: number, world: any) -> boolean } = {}
	local world = newWorld({
		ids = true,
		start = SHOP,
		ownsPass = function(userId, id, w)
			if id ~= ID.LimitedBundle then
				return false
			end
			asked[userId] = (asked[userId] or 0) + 1
			return truth[userId](asked[userId], w)
		end,
	})
	truth[1] = function(count)
		if count <= 2 then
			error("HTTP 500")
		end
		return true
	end
	local p = world.join(1, { equip = { Disc = "disc_limited", Trail = "trail_limited", KO = "ko_limited" } })
	equal("default while the check is running", p:GetAttribute("EquipDisc"), "disc_default")
	world.advance(6) -- waits 2 and 4
	equal("found after two failed checks", p:GetAttribute("PassLimitedBundle"), true)
	check(
		"the saved set is put on",
		p:GetAttribute("EquipDisc") == "disc_limited"
			and p:GetAttribute("EquipTrail") == "trail_limited"
			and p:GetAttribute("EquipKO") == "ko_limited"
	)
	equal("set is owned", p.long.Owned, "disc_limited,trail_limited,ko_limited")

	truth[3] = function()
		error("HTTP 500")
	end
	local r = world.join(3, {})
	world.advance(100)
	check("gives up after six tries", asked[3] == 6 and #world.warnings == 1, `{asked[3]} calls, {#world.warnings} warnings`)
	world.leave(r)
	asked[3] = 0
	world.leave(world.join(3, {}))
	world.advance(100)
	equal("no tries after leaving", asked[3], 1)
	world.finish("pass checks")
end)

section("Pass bought in play", function()
	local asked = 0
	local answers: (count: number, world: any) -> boolean = function()
		return false
	end
	local world = newWorld({
		ids = true,
		start = SHOP,
		ownsPass = function(_, id, w)
			if id ~= ID.LimitedBundle then
				return false
			end
			asked += 1
			return answers(asked, w)
		end,
	})
	local finished = world.marketplace.PromptGamePassPurchaseFinished
	local set = "disc_limited,trail_limited,ko_limited"

	-- The signal starts on the client, so it is only a reason to ask Roblox.
	local p = world.join(1, {})
	asked = 0
	world.fire(finished, p, ID.LimitedBundle, false)
	world.fire(finished, p, 999, true)
	world.fire(finished, p, ID.CoinsSmall, true)
	equal("cancelled, unknown and product ids are not even checked", asked, 0)
	for _ = 1, 10 do
		world.fire(finished, p, ID.LimitedBundle, true)
	end
	equal("ten signals ask once", asked, 1)
	world.advance(120)
	check("a made-up signal gives nothing", p:GetAttribute("PassLimitedBundle") == false and p.long.Owned == "")
	equal("a made-up signal is not announced", #world.answers, 0)
	check("asked a few times, then stopped", asked > 1 and asked <= 10, asked)

	-- A real purchase, first answered from an old cache and then with an error.
	asked = 0
	answers = function(count)
		if count == 2 then
			error("HTTP 500")
		end
		return count >= 3
	end
	world.fire(finished, p, ID.LimitedBundle, true)
	equal("not owned on an old no", p:GetAttribute("PassLimitedBundle"), false)
	world.advance(10)
	check("owned once Roblox says so", p:GetAttribute("PassLimitedBundle") == true and p.long.Owned == set)
	local answer = p.lastAnswer
	check("bought pass is told", answer and answer.action == "Purchased" and answer.key == "LimitedBundle" and answer.ok)
	world.fire(finished, p, ID.LimitedBundle, true)
	world.advance(60)
	equal("told once", #world.answers, 1)

	-- The slow no of the check on join arrives after the purchase.
	asked = 0
	answers = function(count, w)
		if count == 1 then
			w.task.wait(10)
			return false
		end
		return true
	end
	local q = world.join(2, {})
	world.fire(finished, q, ID.LimitedBundle, true)
	equal("owned at once", q.long.Owned, set)
	world.advance(11)
	equal("a slow no does not undo it", q:GetAttribute("PassLimitedBundle"), true)

	answers = function()
		return false
	end
	local r = world.join(3, {})
	world.fire(finished, r, ID.LimitedBundle, true)
	world.leave(r)
	asked = 0
	world.advance(120)
	equal("no questions after leaving", asked, 0)
	world.finish("pass bought")
end)

section("Prompts", function()
	local world = newWorld({
		ids = true,
		start = SHOP,
		ownsPass = function(_, id)
			return id == ID.Vip
		end,
	})
	local p = world.join(1)
	equal("no window before the data is loaded", world.ask(p, "Prompt", "CoinsSmall").reason, "NotReady")
	world.load(p, {})
	equal("owned pass", world.ask(p, "Prompt", "Vip").reason, "Owned")
	equal("no window so far", #world.prompts, 0)
	local answer = world.ask(p, "Prompt", "DoubleCoins")
	local last = world.prompts[1]
	check("pass window", answer.ok and last.kind == "Pass" and last.id == ID.DoubleCoins and last.player == p)
	answer = world.ask(p, "Prompt", "CoinsLarge")
	last = world.prompts[2]
	check("coin pack window", answer.ok and last.kind == "Product" and last.id == ID.CoinsLarge and last.player == p)
	equal("an open window grants nothing", world.data.get(p).coins, 0)
	p:SetAttribute("DataReady", false)
	equal("no coin pack without storage", world.ask(p, "Prompt", "CoinsSmall").reason, "NotReady")
	p:SetAttribute("DataReady", true)
	world.promptError = true
	equal("a failing window", world.ask(p, "Prompt", "CoinsSmall").reason, "NotReady")
	for _, key in { 104, {}, true, "" } :: { any } do
		local ok, reason = world.module("ProductService").prompt(p, key)
		check(`prompt({typeof(key)})`, not ok and reason == "Unknown")
	end
	world.finish("prompts")
end)

section("Battle pass rows", function()
	local owned: { [number]: boolean } = {}
	local season = Seasons.LIST[1]
	local function visit(now: number, ...: string): any
		table.clear(owned)
		local world = newWorld({
			ids = true,
			start = SHOP,
			ownsPass = function(_, id, w)
				return owned[id] == true
			end,
		})
		world.unixNow = now
		local products = world.module("Products")
		for _, key in { ... } do
			owned[products.get(key).id] = true
		end
		local p = world.join(1, {})
		return function(key: string): string
			local answer = world.ask(p, "Prompt", key)
			return if answer.ok then "window" else answer.reason
		end
	end
	local during = season.startsAt + 1000
	local none = visit(during)
	equal("star for a newcomer", none("S1Star"), "window")
	equal("galaxy for a newcomer", none("S1Galaxy"), "window")
	equal("no upgrade without the star row", none("S1Upgrade"), "NotForSale")
	local star = visit(during, "S1Star")
	equal("star twice", star("S1Star"), "Owned")
	equal("upgrade after star", star("S1Upgrade"), "window")
	local galaxy = visit(during, "S1Galaxy")
	equal("star after galaxy", galaxy("S1Star"), "Owned")
	equal("upgrade after galaxy", galaxy("S1Upgrade"), "Owned")
	equal("nothing after the season", visit(season.endsAt + 1)("S1Star"), "NotForSale")
	local item = Cosmetics.get("Disc", "disc_s1_snow")
	check("a season cosmetic cannot be bought with coins", select(2, ShopRules.judgeBuy(item, Profile.default(), 1, {})) == "NotForSale")
end)

-- ProductService: receipts ---------------------------------------------------

local function receiptWorld(): any
	return newWorld({ ids = true, start = SHOP })
end

section("Receipts granted", function()
	local world = receiptWorld()
	local p = world.join(1, { coins = 10 })
	equal("granted", world.receipt("r1", ID.CoinsSmall, 1).decision, GRANTED)
	equal("500 coins", world.data.get(p).coins, 510)
	equal("saved before the answer", world.saves, 1)
	equal("PurchaseId is stored", table.concat(world.data.get(p).receipts, ","), "r1")
	local answer = p.lastAnswer
	check("player is told", answer and answer.action == "Purchased" and answer.key == "CoinsSmall" and answer.ok)
	check(
		"economy event",
		world.count("economy", function(args)
			return args[1] == Enum.AnalyticsEconomyFlowType.Source
				and args[3] == 500
				and args[4] == 510
				and args[5] == Enum.AnalyticsEconomyTransactionType.IAP.Name
				and args[6] == "CoinsSmall"
		end) == 1 and world.count("economy") == 1
	)

	equal("same receipt again: granted", world.receipt("r1", ID.CoinsSmall, 1).decision, GRANTED)
	equal("same receipt again: no coins", world.data.get(p).coins, 510)
	equal("same receipt again: no message", #world.answers, 1)
	equal("same receipt again: no event", world.count("economy"), 1)

	equal("same product, new receipt", world.receipt("r2", ID.CoinsSmall, 1).decision, GRANTED)
	equal("medium pack", world.receipt("r3", ID.CoinsMedium, 1).decision, GRANTED)
	equal("large pack", world.receipt("r4", ID.CoinsLarge, 1).decision, GRANTED)
	equal("all packs", world.data.get(p).coins, 10 + 500 + 500 + 1500 + 4000)
	equal("a Robux purchase is not onboarding step 5", world.count("onboarding"), 1)

	for index = 1, 51 do
		world.receipt("m" .. index, ID.CoinsSmall, 1)
	end
	local receipts = world.data.get(p).receipts
	check("last 50 receipts are kept", #receipts == 50 and receipts[1] == "m2" and receipts[50] == "m51", #receipts)
	world.finish("receipts granted")
end)

section("Receipts refused", function()
	local world = receiptWorld()
	local p = world.join(1, { coins = 10 })
	equal("unknown product", world.receipt("r1", 999, 1).decision, NOT_YET)
	equal("a pass id is not a product", world.receipt("r2", ID.Vip, 1).decision, NOT_YET)
	equal("player is not here", world.receipt("r3", ID.CoinsSmall, 77).decision, NOT_YET)
	check("nothing given", world.data.get(p).coins == 10 and world.updates == 0 and world.saves == 0)
	world.refuseUpdate = 1
	equal("coins could not be written", world.receipt("r4", ID.CoinsSmall, 1).decision, NOT_YET)
	check("no receipt without coins", #world.data.get(p).receipts == 0 and world.data.get(p).coins == 10)
	equal("later it goes through", world.receipt("r4", ID.CoinsSmall, 1).decision, GRANTED)
	equal("with coins once", world.data.get(p).coins, 510)
	world.finish("receipts refused")
end)

section("Receipts that wait for the profile", function()
	local world = receiptWorld()
	local p = world.join(1)
	local one, two = world.receipt("r1", ID.CoinsSmall, 1), world.receipt("r1", ID.CoinsSmall, 1)
	world.advance(10)
	check("waiting", one.decision == nil and two.decision == nil)
	world.load(p, { coins = 10 })
	world.advance(1)
	check("granted when the profile arrives", one.decision == GRANTED and two.decision == GRANTED)
	equal("two waiting calls give coins once", world.data.get(p).coins, 510)

	local q = world.join(2)
	local start = world.now
	local late = world.receipt("r2", ID.CoinsSmall, 2)
	world.advance(70)
	check("given up after 60 seconds", late.decision == NOT_YET and math.abs(late.at - start - 60) < 0.6, late.at)
	local left = world.receipt("r3", ID.CoinsSmall, 2)
	world.advance(1)
	world.leave(q)
	world.advance(1)
	equal("left while waiting", left.decision, NOT_YET)

	local r = world.join(3, { coins = 10 })
	r:SetAttribute("DataReady", false)
	local unsaved = world.receipt("r4", ID.CoinsSmall, 3)
	world.advance(70)
	check("a profile that is not stored", unsaved.decision == NOT_YET and world.data.get(r).coins == 10)
	world.finish("waiting receipts")
end)

section("Receipts and failed saves", function()
	local world = receiptWorld()
	local p = world.join(1, { coins = 10 })
	world.onSave = function()
		return false
	end
	local failed = world.receipt("r1", ID.CoinsSmall, 1)
	equal("not closed while saving is tried again", failed.decision, nil)
	world.advance(8)
	check("three saves failed", failed.decision == NOT_YET and world.saves == 3, `{failed.decision} {world.saves}`)
	equal("the player has the coins", world.data.get(p).coins, 510)
	world.onSave = nil
	local retry = world.receipt("r1", ID.CoinsSmall, 1)
	check("the next call only saves", retry.decision == GRANTED and world.data.get(p).coins == 510)
	equal("told once", #world.answers, 1)

	world.saves = 0
	world.onSave = function(_, count)
		if count == 1 then
			error("store down")
		end
		return true
	end
	local second = world.receipt("r2", ID.CoinsSmall, 1)
	world.advance(2)
	check("second save works", second.decision == GRANTED and world.saves == 2)

	-- Another server took the lock: the first save fails and the profile is loaded anew without this grant.
	world.saves = 0
	world.onSave = function(player, count)
		if count == 1 then
			world.unload(player)
			world.task.delay(1, world.load, player, { coins = 1010, receipts = { "r1", "r2" } })
			return false
		end
		return world.data.get(player) ~= nil
	end
	local lost = world.receipt("r3", ID.CoinsSmall, 1)
	world.advance(8)
	equal("a grant lost in a reload is not closed", lost.decision, NOT_YET)
	world.onSave = nil
	equal("it is given on the next call", world.receipt("r3", ID.CoinsSmall, 1).decision, GRANTED)
	equal("coins after the reload", world.data.get(p).coins, 1510)

	-- The player leaves while the save is running. The next visit finds the PurchaseId.
	world.onSave = function(player)
		world.task.wait(1)
		world.leave(player)
		return true
	end
	local gone = world.receipt("r4", ID.CoinsSmall, 1)
	world.advance(10)
	equal("left while saving", gone.decision, NOT_YET)
	world.onSave = nil
	p = world.join(1, { coins = 2010, receipts = { "r1", "r2", "r3", "r4" } })
	local back = world.receipt("r4", ID.CoinsSmall, 1)
	check("closed on the next visit without more coins", back.decision == GRANTED and world.data.get(p).coins == 2010)
	world.finish("failed saves")
end)

section("One receipt handler", function()
	local owners, promptGrants = {}, {}
	for _, root in { ServerScriptService, ReplicatedStorage, StarterPlayer } :: { Instance } do
		for _, descendant in root:GetDescendants() do
			if descendant:IsA("LuaSourceContainer") then
				local source = (descendant :: any).Source
				if string.find(source, "%.ProcessReceipt%s*=") or string.find(source, ":BindReceiptHandler%(") then
					table.insert(owners, descendant.Name)
				end
				if string.find(source, "PromptProductPurchaseFinished") or string.find(source, "PromptPurchaseFinished") then
					table.insert(promptGrants, descendant.Name)
				end
			end
		end
	end
	equal("only ProductService handles receipts", table.concat(owners, ","), "ProductService")
	equal("nothing listens to the product prompt events", table.concat(promptGrants, ","), "")
end)

-- Analytics ------------------------------------------------------------------

section("Analytics", function()
	local world = newWorld({ live = true })
	local Analytics = world.module("Analytics")
	local p = world.join(1)
	Analytics.economy(p, "Source", 0, 10, "Match")
	Analytics.economy(p, "Source", 100, 110, "Debug")
	equal("no event for nothing and for test coins", #world.events, 0)
	local types = Enum.AnalyticsEconomyTransactionType
	for reason, want in {
		Match = types.Gameplay.Name,
		Quest = types.Gameplay.Name,
		LevelUp = types.Gameplay.Name,
		Purchase = types.IAP.Name,
	} :: any do
		Analytics.economy(p, "Source", 5, 15, reason)
		local args = world.events[#world.events].args
		check(
			"economy " .. reason,
			args[1] == Enum.AnalyticsEconomyFlowType.Source and args[5] == want and args[6] == reason,
			args[5]
		)
	end
	local function visit(player: any): string
		local before = #world.events
		for _ = 1, 3 do
			Analytics.funnel(player, "Shop", 1, "Opened Shop")
			Analytics.funnel(player, "Shop", 2, "Picked Item")
			Analytics.onboarding(player, 1, "Joined")
		end
		equal("each step once per visit", #world.events - before, 3)
		local one, two = world.events[before + 1].args, world.events[before + 2].args
		check("one session id for the visit", one[1] == "Shop" and one[2] == two[2] and #one[2] > 0)
		return one[2]
	end
	local session = visit(p)
	world.leave(p)
	world.advance(6)
	check("a new visit has a new session", visit(world.join(1)) ~= session)
	equal("quiet on a live server", #world.prints, 0)

	world.analyticsError = true
	local ok = pcall(function()
		Analytics.economy(p, "Sink", 5, 5, "Shop", "x")
		Analytics.custom(p, "X")
		Analytics.onboarding(p, 2, "Y")
		Analytics.funnel(p, "Z", 1, "Y")
	end)
	check("a failing service does not reach the game", ok and #world.warnings == 4, #world.warnings)
	world.finish("analytics")
end)

-- LeaderboardService ---------------------------------------------------------

local function rowsOf(world: any, key: string): string
	local out = {}
	for _, row in HttpService:JSONDecode(world.folder.long[key]) do
		table.insert(out, `{row.name}={row.value}`)
	end
	return table.concat(out, ",")
end

section("Leaderboard rules", function()
	local Board = newWorld({}).module("LeaderboardService")
	local entries = {}
	for id = 1, 12 do
		table.insert(entries, { userId = id, name = "n" .. id, value = id })
	end
	table.insert(entries, { userId = 40, name = "tie", value = 12 })
	table.insert(entries, { userId = 41, name = "zero", value = 0 })
	local ranked = Board.rank(entries, 10)
	check("ten rows", #ranked == 10 and #entries == 14)
	check("highest first, ties by id", ranked[1].userId == 12 and ranked[2].userId == 40 and ranked[3].userId == 11)
	equal("tenth", ranked[10].userId, 4)
	equal("zero is not a score", #Board.rank({ entries[14] }, 10), 0)
	equal("empty list", Board.encode(Board.rank({}, 10)), "[]")
	local name = '가"나'
	local rows = HttpService:JSONDecode(Board.encode({ { userId = 7, name = name, value = 3 } }))
	check("JSON rows", #rows == 1 and rows[1].name == name and rows[1].value == 3 and rows[1].userId == nil)
end)

section("Leaderboard with stores", function()
	local wins: { [string]: number } = { ["1"] = 3, ["50"] = 9, ["60"] = 40 }
	local world = newWorld({ live = true, stores = { DD_Wins_v1 = wins, DD_BestStreak_v1 = {} } })
	local Board = world.module("LeaderboardService")
	Board.start()
	equal("stored list at the start", rowsOf(world, "Wins"), "user60=40,user50=9,user1=3")
	equal("empty board", world.folder.long.BestStreak, "[]")
	local p = world.join(1, { wins = 12, bestStreak = 0 })
	local q = world.join(60, { wins = 5 }) -- the stored value is higher
	world.advance(5)
	equal("people here over the stored list", rowsOf(world, "Wins"), "user60=40,P1=12,user50=9")

	world.budget = 0
	world.advance(56)
	equal("no budget: nothing written", wins["1"], 3)
	equal("no budget: said", #world.warnings, 1)
	world.advance(120)
	equal("no budget: said once", #world.warnings, 1)
	world.budget = 100
	world.data.update(p, function(data)
		data.wins = 13
	end)
	world.advance(60)
	equal("written in the next round", wins["1"], 13)
	equal("a lower value does not replace a higher one", wins["60"], 40)
	equal("zero is not written", next(world.stores.DD_BestStreak_v1), nil)
	local calls = world.storeCalls
	Board.flush()
	equal("nothing left to write", world.storeCalls, calls)

	world.data.update(p, function(data)
		data.wins = 14
	end)
	world.leave(p)
	world.leave(q)
	world.advance(61)
	equal("last win of someone who left is still written", wins["1"], 14)
	world.advance(121)
	equal("board reads it back", rowsOf(world, "Wins"), "P60=40,P1=14,user50=9")

	world.storeError = "502"
	local shown = rowsOf(world, "Wins")
	world.advance(125)
	equal("a failed read keeps the last list", rowsOf(world, "Wins"), shown)
	world.storeError = nil
	wins["70"] = 50
	world.namesError = true
	world.advance(125)
	equal("a live server tries again, unknown name", rowsOf(world, "Wins"), "플레이어=50," .. shown)
	for id = 100, 115 do
		wins[tostring(id)] = id
	end
	world.advance(125)
	equal("ten rows are published", #HttpService:JSONDecode(world.folder.long.Wins), 10)

	world.join(2, { wins = 200 })
	world.close()
	equal("a closing server writes what is waiting", wins["2"], 200)
	world.finish("leaderboard")
end)

section("Leaderboard budget errors", function()
	local world = newWorld({ live = true })
	world.budgetError = true
	world.module("LeaderboardService").start()
	world.join(1, { wins = 1 })
	world.advance(200)
	equal("said once", #world.warnings, 1)
	world.finish("leaderboard budget errors")
end)

section("Leaderboard in Studio", function()
	local world = newWorld({ stores = { DD_Wins_v1 = { ["9"] = 99 } } })
	world.module("LeaderboardService").start()
	world.join(1, { wins = 7, bestStreak = 3 })
	world.advance(65)
	equal("live list is not read", rowsOf(world, "Wins"), "P1=7")
	check(
		"own stores are written",
		world.stores.DD_Wins_v1_Studio["1"] == 7 and world.stores.DD_BestStreak_v1_Studio["1"] == 3
	)
	check("live stores are left alone", world.stores.DD_Wins_v1["1"] == nil and world.stores.DD_BestStreak_v1 == nil)
	world.finish("leaderboard in Studio")

	world = newWorld({})
	world.storeError = "403"
	world.module("LeaderboardService").start()
	world.join(1, { wins = 1, bestStreak = 2 })
	world.join(2, { wins = 0 })
	world.advance(300)
	world.close()
	equal("no API access: people of this server", rowsOf(world, "Wins"), "P1=1")
	equal("no API access: best streak", rowsOf(world, "BestStreak"), "P1=2")
	check("no API access: said once, asked once", #world.prints == 1 and world.storeCalls == 1 and #world.warnings == 0)
	world.finish("leaderboard without access")
end)

-- SettingsService ------------------------------------------------------------

section("Settings", function()
	for _, setting in SettingsDefs.LIST do
		for _, option in setting.options do
			check(`{setting.key} {option.value} is allowed`, SettingsDefs.isValid(setting.key, option.value))
		end
		check(setting.key .. " default is allowed", SettingsDefs.isValid(setting.key, setting.default))
	end
	local longest = 0
	local function try(index: number, chosen: { [string]: number })
		local setting = SettingsDefs.LIST[index]
		if not setting then
			longest = math.max(longest, #HttpService:JSONEncode(chosen))
			return
		end
		for _, option in setting.options do
			chosen[setting.key] = option.value
			try(index + 1, chosen)
		end
	end
	try(1, {})
	check("settings JSON fits an attribute with every combination", longest > 0 and longest <= ATTRIBUTE_LIMIT, longest)

	local world = newWorld({ start = { "SettingsService" } })
	local p = world.join(1)
	world.set(p, "Set", "Shake", 0)
	check("ignored before the data is loaded", world.updates == 0 and p:GetAttribute("Settings") == nil)
	world.load(p, { settings = { Sound = 0.5 } })
	equal("saved settings on load", p:GetAttribute("Settings"), '{"Sound":0.5}')
	local bad: { any } = {
		{},
		{ "Set" },
		{ "Set", "Shake" },
		{ "Set", "Shake", 5 },
		{ "Set", "Shake", -1 },
		{ "Set", "Shake", 0.25 },
		{ "Set", "Shake", 0 / 0 },
		{ "Set", "Shake", math.huge },
		{ "Set", "Shake", "1" },
		{ "Set", "Shake", {} },
		{ "Set", "Shake", true },
		{ "Set", "X", 1 },
		{ "Set", {}, 1 },
		{ "Set", 1, 1 },
		{ "Set", string.rep("a", 5000), 1 },
		{ "Reset", "Shake", 0 },
		{ {}, {}, {} },
	}
	for _, request in bad do
		world.set(p, table.unpack(request, 1, 3))
	end
	check("bad requests change nothing", world.updates == 0 and p:GetAttribute("Settings") == '{"Sound":0.5}')
	world.set(p, "Set", "Shake", 0.5)
	local shown = HttpService:JSONDecode(p:GetAttribute("Settings"))
	check("good request", shown.Shake == 0.5 and shown.Sound == 0.5 and world.data.get(p).settings.Shake == 0.5)
	world.set(p, "Set", "Shake", 0.5)
	equal("same value writes nothing", world.updates, 1)
	world.set(p, "Set", "Sound", 0)
	equal("off", world.data.get(p).settings.Sound, 0)
	world.setNow(p, "Set", "Sound", 1)
	equal("too fast", world.data.get(p).settings.Sound, 0)
	world.set(p, "Set", "Sound", 1)
	equal("0.21 seconds later", world.data.get(p).settings.Sound, 1)
	world.finish("settings")
end)

return result
