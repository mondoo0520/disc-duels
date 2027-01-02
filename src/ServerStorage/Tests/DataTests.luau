--!strict
-- Logic tests for saving, rewards and quests: Profile, DataService, RewardRules, RewardService, QuestRules,
-- QuestService and the coin economy. Returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.DataTests.Source)()
-- Every server is a fake world with its own clock, players and data store. No real store, no real waiting.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Services = ServerScriptService.Server.Services
local Shared = ReplicatedStorage.Shared

local DAY = 86400
local TODAY = 20000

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

-- Edit mode caches required modules, so everything is loaded from its source.
local function loadModule(module: any, stubs: { [string]: any }, globals: { [string]: any }?): any
	local chunk = assert((loadstring :: any)(module.Source, module.Name))
	local env: any = table.clone(globals or {})
	env.script = module
	env.require = function(wanted: any): any
		local stub = stubs[wanted.Name]
		assert(stub ~= nil, `{module.Name} requires {wanted.Name}, which has no stub`)
		return stub
	end
	return (setfenv :: any)(chunk, setmetatable(env, { __index = (getfenv :: any)() }))()
end

local Config = loadModule(Shared.Config, {})
local QuestDefs = loadModule(Shared.Defs.Quests, { Config = Config })
local Cosmetics = loadModule(Shared.Defs.Cosmetics, { Config = Config })
local Seasons = loadModule(Shared.Defs.Seasons, { Config = Config })
local Growth = loadModule(Shared.Defs.Growth, { Cosmetics = Cosmetics })
local LongValue = loadModule((Shared :: any).LongValue, {})
local Profile = loadModule(Services.Profile, {})
local MatchRules = loadModule(Services.MatchRules, {})
local RewardRules = loadModule(Services.RewardRules, { Config = Config, MatchHooks = {}, MatchRules = MatchRules })
local SeasonRules = loadModule(Services.SeasonRules, { Seasons = Seasons })
local QuestRules = loadModule(Services.QuestRules, { Quests = QuestDefs, MatchHooks = {}, Profile = Profile })

local function exists(kind: string, id: string): boolean
	return Cosmetics.exists(kind, id)
end

-- Fake world -------------------------------------------------------------------

local function newStore(): any
	local store: any = { values = {}, fail = 0, calls = 0, delays = {} }
	-- Values are kept as JSON, so anything a data store cannot hold shows up.
	function store.put(key: string, value: any)
		store.values[key] = HttpService:JSONEncode(value)
	end
	function store.peek(key: string): any
		local text = store.values[key]
		return if text then HttpService:JSONDecode(text) else nil
	end
	return store
end

local function newWorld(options: any?): any
	local o = options or {}
	local world: any = {
		now = o.now or TODAY * DAY + DAY / 2,
		log = {},
		people = {},
		waiting = {},
		errors = {},
		analytics = {},
		store = newStore(),
	}

	local function run(thread: thread, ...: any)
		local ok, err = coroutine.resume(thread, ...)
		if not ok then
			table.insert(world.errors, tostring(err))
		end
	end
	function world.spawn(fn: any, ...: any): thread
		local thread = coroutine.create(fn)
		run(thread, ...)
		return thread
	end
	-- Moves the clock and resumes what was waiting, in order.
	function world.advance(seconds: number)
		local goal = world.now + seconds
		while true do
			local best: number? = nil
			for i, entry in world.waiting do
				if entry.at <= goal + 1e-6 and (not best or entry.at < world.waiting[best].at) then
					best = i
				end
			end
			if not best then
				break
			end
			local entry = table.remove(world.waiting, best) :: any
			world.now = math.max(world.now, entry.at)
			if coroutine.status(entry.thread) == "suspended" then
				run(entry.thread)
			end
		end
		world.now = goal
	end
	local fakeTask = {
		spawn = world.spawn,
		defer = world.spawn,
		wait = function(seconds: number?)
			table.insert(world.waiting, { at = world.now + (seconds or 0.03), thread = coroutine.running() })
			coroutine.yield()
		end,
	}

	local function signal(): any
		local fns: { any } = {}
		return {
			Connect = function(_, fn: any)
				table.insert(fns, fn)
				return { Disconnect = function() end }
			end,
			fire = function(...: any)
				for _, fn in fns do
					world.spawn(fn, ...)
				end
			end,
		}
	end

	function world.store.update(key: string, _userId: number, transform: any)
		world.store.calls += 1
		local delay = table.remove(world.store.delays, 1)
		if delay then
			fakeTask.wait(delay)
		end
		if world.store.fail > 0 then
			world.store.fail -= 1
			error("store is down")
		end
		local new = transform(world.store.peek(key))
		if new ~= nil then
			world.store.put(key, new)
		end
	end

	local players: any = { PlayerAdded = signal(), PlayerRemoving = signal() }
	function players.GetPlayers(_self): { any }
		return table.clone(world.people)
	end
	function players.GetPlayerByUserId(_self, id: number): any
		for _, player in world.people do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end
	world.request = signal()
	world.seasonRequest = signal()
	world.passes = {} -- [UserId] = { [product key] = true }

	local root = Instance.new("Folder")
	local matches = Instance.new("Folder")
	matches.Name = "Matches"
	matches.Parent = root
	world.matches = matches

	local fakes: any = {
		Players = players,
		ReplicatedStorage = {
			Shared = {
				Config = { Name = "Config" },
				LongValue = { Name = "LongValue" },
				Defs = { Quests = { Name = "Quests" }, Cosmetics = { Name = "Cosmetics" }, Seasons = { Name = "Seasons" }, Growth = { Name = "Growth" } },
				Remotes = {
					QuestRequest = { OnServerEvent = world.request },
					SeasonRequest = { OnServerEvent = world.seasonRequest },
					SeasonResult = {
						FireClient = function(_, _player: any, answer: any)
							world.seasonAnswer = answer
						end,
					},
				},
			},
		},
		RunService = {
			IsStudio = function(): boolean
				return o.studio ~= false
			end,
		},
		DataStoreService = o.dataStoreService,
	}
	local function log(...: any)
		table.insert(world.log, table.concat({ ... } :: any, " "))
	end
	local globals = {
		game = {
			GetService = function(_, name: string): any
				return fakes[name] or game:GetService(name :: any)
			end,
			BindToClose = function(_, fn: any)
				world.close = fn
			end,
		},
		workspace = root,
		task = fakeTask,
		os = {
			time = function(): number
				return math.floor(world.now)
			end,
			clock = function(): number
				return world.now
			end,
		},
		print = log,
		warn = log,
	}
	function world.logged(text: string): number
		local count = 0
		for _, line in world.log do
			if string.find(line, text, 1, true) then
				count += 1
			end
		end
		return count
	end

	local stubs: any = {
		Config = Config,
		Quests = QuestDefs,
		Cosmetics = Cosmetics,
		Profile = Profile,
		MatchRules = MatchRules,
		RewardRules = RewardRules,
		QuestRules = QuestRules,
		Seasons = Seasons,
		SeasonRules = SeasonRules,
		Growth = Growth,
		-- The real module on the folder that stands for the player's children.
		LongValue = {
			set = function(player: any, name: string, text: string)
				LongValue.set(player.folder, name, text)
			end,
		},
	}
	stubs.RateLimit = loadModule(Services.RateLimit, {})
	stubs.MatchHooks = loadModule(Services.MatchHooks, stubs, globals)
	stubs.MatchService = stubs.MatchHooks -- MatchService only passes the hooks on
	stubs.Analytics = {
		economy = function(_player: any, ...: any)
			table.insert(world.analytics, table.concat({ "economy", ... } :: any, " "))
		end,
		onboarding = function(_player: any, step: number, name: string)
			table.insert(world.analytics, `onboarding {step} {name}`)
		end,
	}
	local bought: { any } = {}
	stubs.ShopService = {
		onBought = function(fn: any)
			table.insert(bought, fn)
		end,
	}
	function world.bought(player: any)
		for _, fn in bought do
			world.spawn(fn, player, {})
		end
	end
	local passListeners: { any } = {}
	stubs.ProductService = {
		owns = function(player: any, key: string): boolean
			local owned = world.passes[player.UserId]
			return owned ~= nil and owned[key] == true
		end,
		onPassesChanged = function(fn: any)
			table.insert(passListeners, fn)
		end,
	}
	function world.passesChanged(player: any)
		for _, fn in passListeners do
			world.spawn(fn, player)
		end
	end
	stubs.DataService = loadModule(Services.DataService, stubs, globals)
	stubs.RewardService = loadModule(Services.RewardService, stubs, globals)
	stubs.QuestService = loadModule(Services.QuestService, stubs, globals)
	stubs.SeasonService = loadModule(Services.SeasonService, stubs, globals)
	world.seasons = stubs.SeasonService
	world.data, world.rewards, world.hooks = stubs.DataService, stubs.RewardService, stubs.MatchHooks

	function world.newPlayer(id: number): any
		local attributes: { [string]: any } = {}
		return {
			UserId = id,
			Name = "P" .. id,
			folder = Instance.new("Folder"),
			SetAttribute = function(_, name: string, value: any)
				-- As the engine does with AuthorityMode = Server.
				assert(type(value) ~= "string" or #value <= 50, name .. ": Attribute string value exceeds 50 character limit")
				attributes[name] = value
			end,
			GetAttribute = function(_, name: string): any
				return attributes[name]
			end,
		}
	end
	function world.join(id: number): any
		local player = world.newPlayer(id)
		table.insert(world.people, player)
		players.PlayerAdded.fire(player)
		return player
	end
	function world.remove(player: any)
		local index = table.find(world.people, player)
		if index then
			table.remove(world.people, index)
		end
	end
	function world.leave(player: any)
		players.PlayerRemoving.fire(player)
		world.remove(player)
	end
	function world.set(player: any, values: any): boolean
		return world.data.update(player, function(profile: any)
			for key, value in values do
				profile[key] = value
			end
		end)
	end
	-- Runs a function that waits. Returns a box with `done` and `value`.
	function world.call(fn: any, ...: any): any
		local box: any = { done = false }
		world.spawn(function(...: any)
			box.value = fn(...)
			box.done = true
		end, ...)
		return box
	end
	-- What the client reads.
	function world.view(player: any): any
		return HttpService:JSONDecode(LongValue.get(player.folder, "Quests") or '{"starter":[],"daily":[],"day":0}')
	end
	function world.quest(player: any, id: string): any
		local view = world.view(player)
		for _, list in { view.starter, view.daily } do
			for _, item in list do
				if item.id == id then
					return item
				end
			end
		end
		return {}
	end
	function world.claim(player: any, ...: any)
		world.advance(0.35)
		world.request.fire(player, "Claim", ...)
	end

	world.rewards.start()
	stubs.QuestService.start()
	stubs.SeasonService.start()
	if not o.idle then
		world.data.start(if o.dataStoreService then nil else world.store)
	end
	return world
end

-- Results as MatchService makes them.
local nextRound = 1
local function newResult(fields: any): any
	nextRound += 1
	local out: any = {
		matchName = "M1",
		mode = "1v1",
		isBotMatch = false,
		roundId = nextRound,
		winner = 1,
		scores = { 5, 2 },
		duration = 60,
		forfeit = false,
		cancelled = false,
	}
	for key, value in fields do
		out[key] = value
	end
	out.participants = {}
	for slot, entry in fields.participants do
		local p: any = {
			id = 0,
			slot = slot,
			team = (slot - 1) % 2 + 1,
			isBot = false,
			gone = false,
			ko = false,
			koBySlot = 0,
			koBounces = 0,
		}
		for key, value in entry do
			p[key] = value
		end
		out.participants[slot] = p
	end
	return out
end

-- Like MatchService.finish: the provider for everyone still there, then the listeners.
local function finish(world: any, fields: any): (any, any)
	local match = newResult(fields)
	local rewards: any = {}
	if not match.cancelled then
		for _, p in match.participants do
			if not p.isBot and not p.gone then
				rewards[p.id] = world.hooks.rewardFor(match, p)
			end
		end
	end
	world.hooks.matchEnded(match)
	return rewards, match
end

local function lineText(lines: any): string
	local out = {}
	for _, line in lines do
		table.insert(out, `{line.id} {line.count} {line.coins}`)
	end
	return table.concat(out, ", ")
end

-- Match folders are real instances, and their signals may be deferred.
local function flush()
	task.wait()
	task.wait()
end

local function setPhase(folder: Folder, phase: string)
	folder:SetAttribute("Phase", phase)
	flush()
end

local function newFolder(world: any, name: string, attributes: any): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	for key, value in attributes do
		folder:SetAttribute(key, value)
	end
	folder.Parent = world.matches
	flush()
	return folder
end

local function noErrors(name: string, world: any)
	check(name .. ": no errors", #world.errors == 0, table.concat(world.errors, " | "))
end

-- RewardRules ------------------------------------------------------------------

do
	local function state(streak: number, played: number?, xp: number?): any
		return { streak = streak, xp = xp or 0, botDay = { day = TODAY, matches = played or 0 }, today = TODAY }
	end
	local me = { { id = 1 }, { id = 2 } }
	local function match(fields: any, from: any, slot: number?): any
		local all = table.clone(fields)
		all.participants = all.participants or me
		local r = newResult(all)
		return RewardRules.match(r, r.participants[slot or 1], from)
	end

	local win = match({}, state(0))
	equal("win 5:2", lineText(win.lines), "RoundWins 5 15, Played 1 5, Win 1 15, Streak 1 0")
	equal("win 5:2 total", win.base, 35)
	check("win: streak 1 and 75 xp", win.streak == 1 and win.xpGain == 75 and win.won and not win.lost, win.xpGain)
	equal("streak 2 pays 5", match({}, state(1)).lines[4].coins, 5)
	equal("streak 3 pays 10", match({}, state(2)).lines[4].coins, 10)
	equal("streak 5 pays 20", match({}, state(4)).lines[4].coins, 20)
	equal("streak 6 pays 25", match({}, state(5)).lines[4].coins, 25)
	equal("streak 7 stops at 25", match({}, state(6)).lines[4].coins, 25)
	equal("streak 40 stops at 25", match({}, state(39)).lines[4].coins, 25)

	local loss = match({}, state(4), 2)
	equal("loss 2:5", lineText(loss.lines), "RoundWins 2 6, Played 1 5, Win 0 0, Streak 0 0")
	check("loss: streak 0 and 30 xp", loss.streak == 0 and loss.lost and loss.xpGain == 30, loss.xpGain)
	local draw = match({ winner = 0, scores = { 3, 3 } }, state(4))
	check("draw keeps the streak", draw.streak == 4 and not draw.won and not draw.lost)
	equal("draw", lineText(draw.lines), "RoundWins 3 9, Played 1 5, Win 0 0, Streak 0 0")

	local bots = { { id = 1 }, { id = -5, isBot = true } }
	local function botWin(streak: number, played: number): any
		return match({ isBotMatch = true, participants = bots, scores = { 5, 0 } }, state(streak, played))
	end
	equal("bot win: half", lineText(botWin(0, 0).lines), "RoundWins 5 7, Played 1 2, Win 1 7, Streak 1 0")
	check("bot win: 16 coins, 37 xp", botWin(0, 0).base == 16 and botWin(0, 0).xpGain == 37)
	equal("second bot win: 18 coins", botWin(1, 1).base, 18)
	equal("the 10th bot match still pays half", botWin(0, 9).base, 16)
	equal("the 11th pays a quarter", lineText(botWin(5, 10).lines), "RoundWins 5 3, Played 1 1, Win 1 3, Streak 6 6")
	equal("the 11th in a long streak: 13", botWin(5, 10).base, 13)
	equal("the 11th still gives 37 xp", botWin(5, 10).xpGain, 37)
	equal("bot matches are counted", botWin(0, 3).botDay.matches, 4)
	local old = state(0, 25)
	old.botDay.day = TODAY - 1
	local fresh = match({ isBotMatch = true, participants = bots, scores = { 5, 0 } }, old)
	check("a new day starts over", fresh.base == 16 and fresh.botDay.day == TODAY and fresh.botDay.matches == 1)
	equal("people matches are not bot matches", match({}, state(0, 3)).botDay.matches, 3)

	check("cancelled: nil", match({ cancelled = true, winner = 0 }, state(3)) == nil)
	check("a bot gets nothing", match({ participants = { { id = -5, isBot = true }, { id = 2 } } }, state(0)) == nil)
	local gone = match({ participants = { { id = 1, gone = true }, { id = 2 } } }, state(3, 2, 40))
	check(
		"gone: a loss without pay, even for the winning team",
		gone.lost and not gone.won and gone.streak == 0 and gone.base == 0 and gone.xp == 40 and #gone.lines == 0
	)
	equal("forfeit pays normally", match({ forfeit = true, scores = { 1, 0 } }, state(0)).base, 23)
	local four = { { id = 1 }, { id = 2 }, { id = 3 }, { id = 4 } }
	equal(
		"2v2: both winners get the same",
		lineText(match({ mode = "2v2", participants = four }, state(0), 1).lines),
		lineText(match({ mode = "2v2", participants = four }, state(0), 3).lines)
	)

	for _, case in
		{
			{ 0, 1, 0, 100 },
			{ 99, 1, 99, 100 },
			{ 100, 2, 0, 150 },
			{ 249, 2, 149, 150 },
			{ 250, 3, 0, 200 },
			{ 23199, 29, 1499, 1500 },
			{ 23200, 30, 1500, 1500 },
			{ 9999999, 30, 1500, 1500 },
		}
	do
		local level, inLevel, toNext = RewardRules.level(case[1])
		check(`level({case[1]})`, level == case[2] and inLevel == case[3] and toNext == case[4], `{level} {inLevel} {toNext}`)
	end
	local round = true
	for level = 1, 30 do
		round = round and RewardRules.level(RewardRules.xpForLevel(level)) == level
	end
	check("xpForLevel is the inverse of level", round)
	equal("xpForLevel stops at 30", RewardRules.xpForLevel(99), 23200)
	equal("two levels at once", match({ scores = { 50, 0 } }, state(0)).levelsGained, 2)
	equal("no levels above the top", match({}, state(0, 0, 23200)).levelsGained, 0)

	local double = RewardRules.reward(win, 70)
	check("Double line", double.doubled and double.total == 70 and double.lines[5].coins == 35 and double.lines[5].count == 1)
	local plain = RewardRules.reward(win, 35)
	check("Double line without the pass", not plain.doubled and plain.lines[5].coins == 0 and plain.lines[5].count == 0)
	check("xp of the panel", plain.xp.gain == 75 and plain.xp.level == 1 and plain.xp.inLevel == 75 and plain.xp.toNext == 100)

	equal("coins: rounding", RewardRules.coins(39.99999999), 40)
	equal("coins: down", RewardRules.coins(7.5), 7)
	local zero = true
	for _, bad in { -1, 0, 0 / 0, math.huge, "5", {} } :: { any } do
		zero = zero and RewardRules.coins(bad) == 0
	end
	check("coins: garbage is 0", zero)
end

-- Profile ----------------------------------------------------------------------

do
	local new = Profile.fromStored(nil, 1234, exists)
	check("new: numbers", new.coins == 0 and new.xp == 0 and new.version == Profile.VERSION and new.wins == 0 and new.streak == 0)
	check(
		"new: default cosmetics",
		new.equip.Disc == "disc_default" and new.equip.Trail == "trail_default" and new.equip.KO == "ko_default"
	)
	check("default cosmetics exist", exists("Disc", "disc_default") and exists("Trail", "trail_default") and exists("KO", "ko_default"))
	check("new: seen", new.firstSeen == 1234 and new.lastSeen == 1234 and next(new.owned) == nil)

	local long = string.rep("a", 65)
	local broken = Profile.fromStored({
		version = 1,
		coins = -50,
		xp = "many",
		wins = 0 / 0,
		losses = {},
		matches = 3.7,
		streak = 4,
		bestStreak = 1,
		owned = { disc_gone = true, disc_x = "yes", [5] = true, [long] = true } :: any,
		equip = { Disc = "no_such_disc", Trail = 7, KO = "disc_default" },
		quests = { starter = { starter_win = 5, starter_parry = { progress = -2, claimed = 1 } }, daily = "x" } :: any,
		botDay = false,
		receipts = { "a", 5, "", "b" } :: any,
		stats = { parries = "x", wins = 2 } :: any,
		settings = { Shake = 0.5, Bad = {}, Nan = 0 / 0 } :: any,
		onboarding = "x",
	}, 50, exists)
	check("broken numbers", broken.coins == 0 and broken.xp == 0 and broken.wins == 0 and broken.losses == 0 and broken.matches == 3)
	equal("best streak is at least the streak", broken.bestStreak, 4)
	check("unknown bought id stays", broken.owned.disc_gone == true)
	check("broken bought entries go", broken.owned.disc_x == nil and broken.owned[5] == nil and broken.owned[long] == nil)
	check(
		"broken equip falls back",
		broken.equip.Disc == "disc_default" and broken.equip.Trail == "trail_default" and broken.equip.KO == "ko_default"
	)
	local starter = broken.quests.starter
	check(
		"broken quests",
		starter.starter_win == nil
			and starter.starter_parry.progress == 0
			and starter.starter_parry.claimed == false
			and #broken.quests.daily.list == 0
	)
	equal("broken receipts", table.concat(broken.receipts, ","), "a,b")
	check(
		"broken stats and settings",
		broken.stats.parries == 0 and broken.settings.Shake == 0.5 and broken.settings.Bad == nil and broken.settings.Nan == nil
	)
	equal("a table without anything", Profile.fromStored({}, 1, exists).version, Profile.VERSION)
	check("not a table is refused", Profile.fromStored("x", 1, exists) == nil)
	check("a newer version is refused", Profile.fromStored({ version = Profile.VERSION + 1 }, 1, exists) == nil)

	local receipts = {}
	for i = 1, 55 do
		receipts[i] = "r" .. i
	end
	local many = Profile.fromStored({ version = 1, receipts = receipts }, 1, exists)
	check("the last 50 receipts stay", #many.receipts == 50 and many.receipts[1] == "r6" and many.receipts[50] == "r55")

	local data: any = { version = 1, coins = 5 }
	local steps = {
		[1] = function(d: any)
			d.gold = d.coins
		end,
		[2] = function(d: any)
			d.gold *= 2
		end,
	}
	check("migration runs every step", Profile.migrate(data, steps, 3) and data.gold == 10 and data.version == 3)
	check("a missing step stops", not Profile.migrate({ version = 1 }, {}, 2))

	local used = Profile.default()
	used.coins, used.receipts, used.firstSeen = 90, { "r" }, 7
	used.owned.disc_x = true
	Profile.reset(used)
	check(
		"reset keeps receipts and firstSeen",
		used.coins == 0 and next(used.owned) == nil and used.receipts[1] == "r" and used.firstSeen == 7
	)
end

-- DataService ------------------------------------------------------------------

do
	local world = newWorld({ idle = true })
	local player = world.newPlayer(7)
	check("no profile before the start", world.data.get(player) == nil and not world.set(player, { coins = 5 }))
end

do -- save, leave, come back
	local world = newWorld()
	local player = world.join(7)
	check("DataReady", player:GetAttribute("DataReady") == true)
	check(
		"attributes of a new player",
		player:GetAttribute("Coins") == 0
			and player:GetAttribute("Level") == 1
			and player:GetAttribute("Xp") == 0
			and player:GetAttribute("XpToNext") == 100
			and player:GetAttribute("Streak") == 0
			and player:GetAttribute("Wins") == 0
	)
	check("the profile is frozen", table.isfrozen(world.data.get(player)) and table.isfrozen(world.data.get(player).quests.daily.list))
	local daily = QuestRules.dailyIds(TODAY)[2]
	local ok = world.data.update(player, function(profile: any)
		profile.coins, profile.xp, profile.wins, profile.losses, profile.matches = 420, 260, 6, 2, 8
		profile.streak, profile.bestStreak = 2, 5
		profile.owned.disc_someday = true
		profile.equip.Trail = "trail_spark"
		profile.quests.starter.starter_parry.progress = 2
		profile.quests.daily.list[2].progress = 1
		profile.settings.Shake = 0.5
		table.insert(profile.receipts, "r1")
	end)
	check(
		"update writes the attributes",
		ok and player:GetAttribute("Coins") == 420 and player:GetAttribute("Level") == 3 and player:GetAttribute("Xp") == 10
	)
	world.leave(player)
	local stored = world.store.peek("p_7")
	check("the last save gives the lock back", stored and stored.lock == nil and stored.data.coins == 420)
	check("nobody after leaving", world.data.get(player) == nil and not world.set(player, { coins = 1 }))
	world.advance(20)
	local again = world.join(7)
	local p = world.data.get(again)
	check(
		"everything is back",
		p
			and p.coins == 420
			and p.xp == 260
			and p.wins == 6
			and p.losses == 2
			and p.matches == 8
			and p.streak == 2
			and p.bestStreak == 5
			and p.owned.disc_someday
			and p.equip.Trail == "trail_spark"
			and p.settings.Shake == 0.5
			and p.receipts[1] == "r1"
	)
	local quests = p.quests
	check(
		"quest progress is back",
		quests.starter.starter_parry.progress == 2 and quests.daily.list[2].id == daily and quests.daily.list[2].progress == 1
	)

	-- autosave
	world.set(again, { coins = 421 })
	equal("not saved yet", world.store.peek("p_7").data.coins, 420)
	world.advance(60)
	equal("autosave within a minute", world.store.peek("p_7").data.coins, 421)
	check("the lock is renewed", world.now - world.store.peek("p_7").lock.at <= 20)

	-- update rules
	local before = world.data.get(again)
	local refused = not world.data.update(again, function(profile: any)
		profile.coins = 1
		error("broken")
	end)
	check("an error changes nothing", refused and world.data.get(again) == before)
	refused = not world.data.update(again, function(profile: any)
		profile.coins = 1
		coroutine.yield()
	end)
	check("a yield changes nothing", refused and world.data.get(again) == before)
	local inner = true
	world.data.update(again, function(profile: any)
		inner = world.set(again, { coins = 1 })
		profile.coins += 1
	end)
	check("update inside update is refused", not inner and world.data.get(again).coins == 422)
	local seen = {}
	local stop = world.data.onChanged(function(_player: any, profile: any)
		table.insert(seen, profile.coins)
	end)
	world.set(again, { coins = 500 })
	stop()
	world.set(again, { coins = 501 })
	equal("onChanged, until it is removed", table.concat(seen, ","), "500")
	local loaded = 0
	world.data.onLoaded(function()
		loaded += 1
	end)
	equal("onLoaded also for people who are here", loaded, 1)
	noErrors("save and load", world)
end

do -- retries
	local world = newWorld()
	local player = world.join(7)
	world.set(player, { coins = 10 })
	world.store.fail, world.store.calls = 2, 0
	local save = world.call(world.data.save, player)
	world.advance(2.9)
	check("still trying", not save.done)
	world.advance(0.2)
	check("third try saves", save.value == true and world.store.peek("p_7").data.coins == 10 and world.store.calls == 3)

	world.set(player, { coins = 11 })
	world.store.fail = 3
	save = world.call(world.data.save, player)
	world.advance(7.1)
	check("fourth try saves", save.value == true and world.store.peek("p_7").data.coins == 11)

	world.set(player, { coins = 12 })
	world.store.fail, world.store.calls = 4, 0
	save = world.call(world.data.save, player)
	world.advance(7.1)
	check("four failures: false", save.value == false and world.store.calls == 4 and world.store.peek("p_7").data.coins == 11)
	check("a failed save keeps the player going", world.data.get(player).coins == 12 and player:GetAttribute("DataReady"))
	world.advance(60)
	equal("the next autosave catches up", world.store.peek("p_7").data.coins, 12)
	noErrors("retries", world)
end

do -- the last save during an outage
	local world = newWorld()
	local player = world.join(7)
	world.set(player, { coins = 10 })
	world.store.fail = 9
	world.leave(player)
	world.advance(7.1)
	check("last save: four tries failed", world.store.fail == 5 and world.store.peek("p_7").data.coins == 0)
	world.advance(60)
	local stored = world.store.peek("p_7")
	check("last save: made it after the outage", stored.data.coins == 10 and stored.lock == nil, stored.data.coins)

	player = world.join(7)
	world.set(player, { coins = 20 })
	world.store.fail, world.store.calls = 1000, 0
	world.leave(player)
	world.advance(300)
	local calls = world.store.calls
	world.advance(300)
	check("last save: gives up in the end", calls > 4 and calls <= 20 and world.store.calls == calls, `{calls} {world.store.calls}`)

	-- Another server took the data over in the meantime.
	world = newWorld()
	player = world.join(7)
	world.set(player, { coins = 20 })
	world.store.fail = 4
	world.leave(player)
	world.advance(7.1)
	world.store.put("p_7", { data = { version = 1, coins = 99 }, lock = { id = "other", at = world.now } })
	world.store.calls = 0
	world.advance(200)
	check("last save: never over another server", world.store.peek("p_7").data.coins == 99 and world.store.calls == 1, world.store.calls)

	-- The server shuts down between two tries.
	world = newWorld()
	player = world.join(7)
	world.set(player, { coins = 20 })
	world.store.fail = 4
	world.leave(player)
	world.advance(8)
	local close = world.call(world.close)
	world.advance(2)
	check("last save: a shutdown ends the wait", close.done and world.store.peek("p_7").data.coins == 20)

	-- Shutting down: only the short tries.
	world = newWorld()
	player = world.join(7)
	world.store.fail, world.store.calls = 1000, 0
	close = world.call(world.close)
	world.advance(8)
	check("shutdown: four tries", close.done and world.store.calls == 4, world.store.calls)
	noErrors("last save", world)
end

do -- a failed first load
	local world = newWorld()
	world.store.put("p_7", { data = { version = 1, coins = 77 } })
	world.store.fail = 4
	local player = world.join(7)
	local loaded = 0
	world.data.onLoaded(function()
		loaded += 1
	end)
	world.advance(7.1)
	check("load failed: DataReady false", player:GetAttribute("DataReady") == false and world.logged("not loaded") == 1)
	check(
		"load failed: no profile",
		world.data.get(player) == nil and not world.set(player, { coins = 1 }) and not world.data.save(player)
	)
	check("load failed: nothing is written", world.store.peek("p_7").lock == nil and world.store.peek("p_7").data.coins == 77)
	world.advance(30)
	check(
		"loaded in the background",
		player:GetAttribute("DataReady") == true and player:GetAttribute("Coins") == 77 and loaded == 1
	)
	noErrors("failed load", world)
end

do -- locks
	local world = newWorld()
	world.store.put("p_7", { data = { version = 1, coins = 9 }, lock = { id = "other", at = world.now } })
	local text = world.store.values.p_7
	local player = world.join(7)
	world.advance(29.9)
	check("fresh lock: still trying", world.logged("not loaded") == 0 and world.store.calls == 6, world.store.calls)
	world.advance(0.2)
	check(
		"fresh lock: gives up after 30 s",
		world.logged("not loaded") == 1 and player:GetAttribute("DataReady") == false and world.store.calls == 7
	)
	world.advance(100)
	check("fresh lock: the other data is untouched", world.store.values.p_7 == text)
	world.advance(90)
	check(
		"a dead server's lock is taken in the background",
		player:GetAttribute("DataReady") == true and world.data.get(player).coins == 9
	)

	world = newWorld()
	world.store.put("p_7", { data = { version = 1, coins = 9 }, lock = { id = "other", at = world.now - 180 } })
	check("180 s old lock: loaded", world.join(7):GetAttribute("DataReady") == true)
	world.store.put("p_8", { data = { version = 1, coins = 9 }, lock = { id = "other", at = world.now - 179 } })
	check("179 s old lock: not yet", world.join(8):GetAttribute("DataReady") == false)

	-- Another server takes over while we play.
	world = newWorld()
	player = world.join(7)
	world.set(player, { coins = 5 })
	world.store.put("p_7", { data = { version = 1, coins = 99 }, lock = { id = "thief", at = world.now } })
	local save = world.call(world.data.save, player)
	check("lock taken: save refuses", save.value == false and world.store.peek("p_7").data.coins == 99)
	check("lock taken: no profile", player:GetAttribute("DataReady") == false and world.data.get(player) == nil)
	world.leave(player)
	local stored = world.store.peek("p_7")
	check("lock taken: leaving writes nothing", stored.data.coins == 99 and stored.lock.id == "thief")
	noErrors("locks", world)
end

do -- a quick rejoin waits for the slow last save
	local world = newWorld()
	local player = world.join(7)
	world.set(player, { coins = 33 })
	world.store.delays = { 8 }
	world.leave(player)
	local again = world.join(7)
	check("rejoin waits", again:GetAttribute("DataReady") == false)
	world.advance(10.1)
	check("rejoin gets the last save", again:GetAttribute("DataReady") == true and world.data.get(again).coins == 33)

	-- Leaving while the data is still loading.
	world.store.delays = { 3 }
	local quick = world.join(8)
	world.advance(1)
	world.leave(quick)
	world.advance(5)
	local stored = world.store.peek("p_8")
	check("left while loading: no lock stays", stored ~= nil and stored.lock == nil)
	check("left while loading: never ready", quick:GetAttribute("DataReady") == false)
	noErrors("rejoin", world)
end

do -- data this server must not touch
	local world = newWorld()
	world.store.put("p_7", { data = { version = Profile.VERSION + 1, coins = 5, gems = 3 } })
	world.store.put("p_8", { nonsense = true })
	local a, b = world.store.values.p_7, world.store.values.p_8
	local newer, odd = world.join(7), world.join(8)
	world.advance(200)
	check("newer data is not loaded", newer:GetAttribute("DataReady") == false and world.data.get(newer) == nil)
	check("newer data is not written", world.store.values.p_7 == a)
	check("odd data is not loaded or written", odd:GetAttribute("DataReady") == false and world.store.values.p_8 == b)
	world.leave(newer)
	check("nor on leaving", world.store.values.p_7 == a)
	noErrors("foreign data", world)
end

do -- shutdown
	local world = newWorld()
	local a, b = world.join(1), world.join(2)
	world.set(a, { coins = 1, streak = 3 })
	world.set(b, { coins = 2 })
	newFolder(world, "M1", { Phase = "Round", Mode = "1v1", Slot1 = 1, Slot2 = 2 })
	world.store.delays = { 2, 2 }
	local close = world.call(world.close)
	check("shutdown waits for the saves", not close.done)
	world.advance(3)
	local one, two = world.store.peek("p_1"), world.store.peek("p_2")
	check(
		"shutdown saves everyone",
		close.done and one.data.coins == 1 and two.data.coins == 2 and one.lock == nil and two.lock == nil
	)
	check("a shutdown is nobody's loss", one.data.streak == 3 and one.data.losses == 0)
	check("nobody is loaded after it", world.join(3):GetAttribute("DataReady") == nil)
	noErrors("shutdown", world)
end

do -- the real store wrapper on a fake DataStoreService
	local written: any = {}
	local down = false
	local api = {
		GetDataStore = function(_, name: string): any
			written.name = name
			return {
				GetAsync = function()
					if down then
						error("403")
					end
				end,
				UpdateAsync = function(_, key: string, transform: any)
					if down then
						error("403")
					end
					local value, ids = transform(written[key])
					if value ~= nil then
						written[key], written.ids = Profile.copy(value), ids
					end
				end,
			}
		end,
	}
	local world = newWorld({ dataStoreService = api })
	world.join(7)
	world.advance(1)
	equal("Studio never opens the live store", written.name, "DD_Profile_v1_Studio")
	check("the key and its lock", written.p_7 ~= nil and written.p_7.lock ~= nil)
	check("the key is tied to the player", written.ids and written.ids[1] == 7)
	equal("no fallback when the API works", world.logged("memory fallback"), 0)
	newWorld({ dataStoreService = api, studio = false })
	equal("live store name", written.name, "DD_Profile_v1")

	down = true
	world = newWorld({ dataStoreService = api })
	local player = world.join(7)
	world.advance(1)
	check(
		"Studio without API: memory",
		world.logged("[DD] data: memory fallback") == 1 and player:GetAttribute("DataReady") == true
	)
	world.set(player, { coins = 64 })
	equal("memory: save works", world.call(world.data.save, player).value, true)
	world.leave(player)
	world.advance(1)
	equal("memory: kept until the server ends", world.join(7):GetAttribute("Coins"), 64)

	world = newWorld({ dataStoreService = api, studio = false })
	player = world.join(7)
	world.advance(8)
	check("live server: no memory fallback", world.logged("memory fallback") == 0 and player:GetAttribute("DataReady") == false)
	noErrors("store wrapper", world)
end

-- RewardService ----------------------------------------------------------------

do -- coins
	local world = newWorld()
	local player = world.join(7)
	local rewards = world.rewards
	check("grant returns the coins", rewards.grant(player, "Debug", 100) == 100 and player:GetAttribute("Coins") == 100)
	check("spend too much", not rewards.spend(player, 150, "Shop") and world.data.get(player).coins == 100)
	check("spend all", rewards.spend(player, 100, "Shop", "disc_x") and world.data.get(player).coins == 0)
	local refused = true
	for _, bad in { -5, 0.5, 0 / 0, math.huge } do
		refused = refused and not rewards.spend(player, bad, "Shop")
	end
	check("spend garbage", refused and world.data.get(player).coins == 0)
	check("grant garbage", rewards.grant(player, "Debug", -5) == 0 and rewards.grant(player, "Debug", 0 / 0) == 0)
	equal("analytics in", world.analytics[1], "economy Source 100 100 Debug")
	equal("analytics out", world.analytics[2], "economy Sink 100 0 Shop disc_x")

	rewards.setMultiplier("a", function()
		return 2
	end)
	rewards.setMultiplier("b", function()
		return 1.5
	end)
	equal("multipliers multiply", rewards.grant(player, "Match", 10), 30)
	equal("Purchase is never multiplied", rewards.grant(player, "Purchase", 10), 10)
	equal("Debug is never multiplied", rewards.grant(player, "Debug", 10), 10)
	check("preview does not pay", rewards.preview(player, "Quest", 50) == 150 and world.data.get(player).coins == 50)
	rewards.setMultiplier("b", function()
		error("broken")
	end)
	equal("a broken multiplier counts as 1", rewards.grant(player, "Match", 10), 20)
	rewards.setMultiplier("a", nil)
	rewards.setMultiplier("b", nil)
	equal("removed multipliers", rewards.grant(player, "Match", 10), 10)
	equal("nobody loaded: 0", rewards.grant(world.newPlayer(9), "Debug", 10), 0)
	noErrors("coins", world)
end

do -- matches
	local world = newWorld()
	local a, b = world.join(1), world.join(2)
	local pair = { { id = 1 }, { id = 2 } }
	local rewards, match = finish(world, { participants = pair })
	equal("panel lines", lineText(rewards[1].lines), "RoundWins 5 15, Played 1 5, Win 1 15, Streak 1 0, Double 0 0")
	check("panel total", rewards[1].total == 35 and not rewards[1].doubled and rewards[2].total == 11)
	local pa, pb = world.data.get(a), world.data.get(b)
	check(
		"the winner's record",
		pa.wins == 1 and pa.losses == 0 and pa.matches == 1 and pa.streak == 1 and pa.bestStreak == 1 and pa.coins == 35
	)
	check("the loser's record", pb.wins == 0 and pb.losses == 1 and pb.matches == 1 and pb.streak == 0 and pb.coins == 11)
	check(
		"attributes follow",
		a:GetAttribute("Coins") == 35 and a:GetAttribute("Wins") == 1 and a:GetAttribute("Xp") == 75 and a:GetAttribute("Streak") == 1
	)
	local twice = world.hooks.rewardFor(match, match.participants[1])
	world.hooks.matchEnded(match)
	pa = world.data.get(a)
	check("the same result pays once", twice.total == 35 and pa.coins == 35 and pa.matches == 1)
	equal("the console line", world.logged("[DD] M1 reward slot1: +35 coins, +75 xp, level 1, streak 1"), 1)

	-- 75 + 75 xp: level 2, and its 50 coins are not part of the panel's total
	rewards = finish(world, { participants = pair })
	check("streak 2 and level 2", rewards[1].total == 40 and rewards[1].xp.level == 2 and rewards[1].xp.inLevel == 50, rewards[1].total)
	equal("level coins come on top", world.data.get(a).coins, 35 + 40 + 50)

	local before = world.data.get(a)
	finish(world, { participants = pair, cancelled = true, winner = 0 })
	local after = world.data.get(a)
	check(
		"cancelled: nothing moves",
		after.coins == before.coins
			and after.xp == before.xp
			and after.streak == before.streak
			and after.matches == before.matches
			and after.losses == before.losses
	)

	finish(world, { participants = pair, winner = 0, scores = { 0, 0 } })
	pa = world.data.get(a)
	check("draw: streak stays, no win, no loss", pa.streak == 2 and pa.wins == 2 and pa.losses == 0 and pa.matches == 3)

	-- 2 resets their character and forfeits
	local coins = world.data.get(b).coins
	rewards = finish(world, { participants = { { id = 1 }, { id = 2, gone = true } }, scores = { 1, 0 }, forfeit = true })
	equal("forfeit: the winner is paid", rewards[1].total, 3 + 5 + 15 + 10)
	pb = world.data.get(b)
	check("forfeit: the one who left loses unpaid", pb.coins == coins and pb.losses == 3 and pb.streak == 0)

	world.set(a, { xp = 0, coins = 0, streak = 0 })
	rewards = finish(world, { participants = pair, scores = { 50, 0 } })
	check("two levels pay 50 each", world.data.get(a).coins == rewards[1].total + 100 and a:GetAttribute("Level") == 3)

	world.rewards.setMultiplier("DoubleCoins", function(_player: any, reason: string): number
		return if reason == "Match" then 2 else 1
	end)
	world.set(a, { xp = 90, coins = 0, streak = 0 })
	rewards = finish(world, { participants = pair })
	check("coins x2 on the panel", rewards[1].doubled and rewards[1].total == 70 and rewards[1].lines[5].coins == 35)
	equal("coins x2 leaves the level coins alone", world.data.get(a).coins, 120)
	noErrors("matches", world)
end

do -- bot matches of a day, and the first-session funnel
	local world = newWorld()
	local player = world.join(1)
	local pair = { { id = 1 }, { id = -5, isBot = true } }
	local folder = newFolder(world, "M1", { Phase = "Loading", Mode = "1v1", Slot1 = 1, Slot2 = -5 })
	equal("loading is not a start", #world.analytics, 0)
	setPhase(folder, "Round")
	setPhase(folder, "RoundEnd")
	setPhase(folder, "Round")
	equal("funnel 2 once", table.concat(world.analytics, ","), "onboarding 2 FirstMatchStart")
	local total = 0
	for i = 1, 11 do
		local rewards = finish(world, { participants = pair, isBotMatch = true, scores = { 5, 0 } })
		if i == 1 then
			check("first bot win: 16 coins and 37 xp", rewards[1].total == 16 and rewards[1].xp.gain == 37)
		elseif i == 2 then
			equal("second: 18", rewards[1].total, 18)
		end
		total = rewards[1].total
	end
	equal("eleventh of the day: 13", total, 13)
	local botDay = world.data.get(player).botDay
	check("bot matches of the day", botDay.matches == 11 and botDay.day == TODAY)
	world.advance(DAY)
	equal(
		"half again tomorrow",
		finish(world, { participants = pair, isBotMatch = true, scores = { 5, 0 } })[1].total,
		16 + 12
	)
	world.claim(player, "starter_match")
	world.claim(player, "starter_win")
	local funnel = {}
	for _, line in world.analytics do
		if string.find(line, "onboarding", 1, true) then
			table.insert(funnel, line)
		end
	end
	equal(
		"funnel 2, 3, 4 once each",
		table.concat(funnel, ","),
		"onboarding 2 FirstMatchStart,onboarding 3 FirstMatchEnd,onboarding 4 FirstQuestClaim"
	)

	local practice = world.join(3)
	newFolder(world, "P1", { Phase = "Round", Mode = "Practice", Slot1 = 3, Slot2 = -6 })
	check("practice is not a match start", next(world.data.get(practice).onboarding) == nil)
	world.leave(practice)
	equal("leaving practice is no loss", world.store.peek("p_3").data.losses, 0)
	noErrors("bot day", world)
end

do -- leaving the game during a match
	local world = newWorld()
	local function start(name: string, slots: any, mode: string?): Folder
		local attributes: any = { Phase = "Loading", Mode = mode or "1v1", Score1 = 0, Score2 = 0 }
		for slot, id in slots do
			attributes["Slot" .. slot] = id
		end
		local folder = newFolder(world, name, attributes)
		setPhase(folder, "Round")
		return folder
	end
	local function record(id: number): string
		local data = world.store.peek("p_" .. id).data
		return `{data.wins}-{data.losses} streak {data.streak}`
	end
	local a, b = world.join(1), world.join(2)
	world.join(3)
	world.join(4)
	world.set(a, { streak = 4, bestStreak = 4, coins = 70 })
	start("M1", { 1, 2 })
	world.leave(a)
	local gone = { { id = 1, gone = true }, { id = 2 } }
	finish(world, { participants = gone, winner = 2, scores = { 0, 0 }, forfeit = true })
	equal("quit: one loss", record(1), "0-1 streak 0")
	local stored = world.store.peek("p_1").data
	check("quit: coins and best streak stay", stored.matches == 1 and stored.bestStreak == 4 and stored.coins == 70)
	equal("quit: the other one wins", world.data.get(b).wins, 1)

	-- 2v2: quits, comes back, and the match ends without them
	local four = { { id = 1, gone = true }, { id = 2 }, { id = 3 }, { id = 4 } }
	a = world.join(1)
	start("M2", { 1, 2, 3, 4 }, "2v2")
	world.leave(a)
	a = world.join(1)
	finish(world, { matchName = "M2", mode = "2v2", participants = four })
	check("back before the end: still one loss", world.data.get(a).losses == 2 and world.data.get(a).wins == 0, world.data.get(a).losses)

	-- 2v2: resets the character (the slot is freed), then quits before the match ends
	world.set(a, { streak = 6 })
	local folder = start("M3", { 1, 2, 3, 4 }, "2v2")
	folder:SetAttribute("Slot1", 0)
	setPhase(folder, "RoundEnd")
	setPhase(folder, "Round")
	world.leave(a)
	finish(world, { matchName = "M3", mode = "2v2", participants = four })
	equal("reset, then quit: the loss still counts", record(1), "0-3 streak 0")

	-- 2v2: resets and stays in the game
	a = world.join(1)
	world.set(a, { streak = 6 })
	folder = start("M4", { 1, 2, 3, 4 }, "2v2")
	folder:SetAttribute("Slot1", 0)
	finish(world, { matchName = "M4", mode = "2v2", participants = four })
	world.leave(a)
	equal("reset, and quit after the match: one loss", record(1), "0-4 streak 0")

	-- The match notices first, PlayerRemoving comes after it.
	a = world.join(1)
	world.set(a, { streak = 2 })
	folder = start("M5", { 1, 2 })
	world.remove(a)
	folder:SetAttribute("Slot1", 0)
	setPhase(folder, "Result")
	finish(world, { matchName = "M5", participants = gone, winner = 2, forfeit = true })
	world.leave(a)
	equal("quit seen by the match first: one loss", record(1), "0-5 streak 0")

	-- Leaving in the pause after the last point.
	local function decided(name: string, id: number, reset: boolean): Folder
		local match = start(name, { 1, 2 })
		match:SetAttribute("Score1", Config.WinScore)
		setPhase(match, "RoundEnd")
		local player: any = nil
		for _, person in world.people do
			player = if person.UserId == id then person else player
		end
		if reset then
			match:SetAttribute("Slot" .. id, 0)
		else
			world.leave(player)
		end
		return match
	end
	a = world.join(1)
	world.set(a, { streak = 5 })
	decided("M6", 1, false)
	finish(world, { matchName = "M6", participants = gone })
	equal("won, then quit: no loss, the streak stays", record(1), "0-5 streak 5")
	a = world.join(1)
	decided("M7", 1, true)
	local coins = world.data.get(a).coins
	finish(world, { matchName = "M7", participants = gone })
	check("won, then reset: no loss, no pay", world.data.get(a).streak == 5 and world.data.get(a).losses == 5 and world.data.get(a).coins == coins)
	world.set(b, { streak = 5, losses = 0, wins = 0 })
	decided("M8", 2, false)
	finish(world, { matchName = "M8", participants = { { id = 1 }, { id = 2, gone = true } } })
	equal("lost, then quit: a loss", record(2), "0-1 streak 0")
	check("the winner who stays is paid", world.data.get(a).streak == 6 and world.data.get(a).wins == 1)
	world.join(2)

	-- Nothing to lose while loading or on the result screen.
	newFolder(world, "M9", { Phase = "Loading", Mode = "1v1", Slot1 = 1, Slot2 = 2 })
	world.leave(a)
	equal("quit while loading: no loss", record(1), "1-5 streak 6")
	a = world.join(1)
	folder = start("M10", { 1, 2 })
	setPhase(folder, "Result")
	finish(world, { matchName = "M10", participants = { { id = 1 }, { id = 2 } } })
	world.leave(a)
	equal("quit after the match: no loss", record(1), "2-5 streak 7")

	-- A rematch in the same folder is a match of its own.
	a = world.join(1)
	setPhase(folder, "Round")
	world.leave(a)
	equal("quit in the rematch: a loss", record(1), "2-6 streak 0")
	noErrors("quitting", world)
end

-- Quests -----------------------------------------------------------------------

-- A day whose three quests include all of `wanted`.
local function dayWith(...: string): number
	for day = TODAY, TODAY + 19 do
		local ids, all = QuestRules.dailyIds(day), true
		for _, id in { ... } do
			all = all and table.find(ids, id) ~= nil
		end
		if all then
			return day
		end
	end
	error("no such day")
end

do -- definitions and the daily draw
	equal("four starter quests", #QuestDefs.STARTER, 4)
	equal("six daily quests", #QuestDefs.DAILY, 6)
	local goals = {}
	local pay = true
	for _, list in { QuestDefs.STARTER, QuestDefs.DAILY } do
		for _, quest in list do
			table.insert(goals, `{quest.id} {quest.goal}`)
			pay = pay and quest.reward == 50 and QuestDefs.get(quest.id) == quest
		end
	end
	equal(
		"goals",
		table.concat(goals, ","),
		"starter_match 1,starter_win 1,starter_parry 3,starter_shop 1,daily_parry 10,daily_bounce 3,daily_win 3,daily_play 5,daily_rounds 10,daily_practice 5"
	)
	check("50 coins each", pay)
	check("get refuses garbage", QuestDefs.get("x") == nil and QuestDefs.get(5) == nil and QuestDefs.get(nil) == nil and QuestDefs.get({}) == nil)

	local seen, uses, count, clean = {}, {}, 0, true
	for day = TODAY, TODAY + 19 do
		local ids = QuestRules.dailyIds(day)
		local key = table.concat(ids, ",")
		clean = clean and #ids == 3 and ids[1] ~= ids[2] and ids[2] ~= ids[3] and ids[1] ~= ids[3]
		clean = clean and key == table.concat(QuestRules.dailyIds(day), ",")
		if not seen[key] then
			seen[key] = true
			count += 1
		end
		for _, id in ids do
			uses[id] = (uses[id] or 0) + 1
		end
	end
	check("three different quests, always the same for a day", clean)
	equal("20 days, 20 trios", count, 20)
	local even = true
	for _, quest in QuestDefs.DAILY do
		even = even and uses[quest.id] == 10
	end
	check("every daily quest comes equally often", even)
end

do -- parries, claiming
	local day = dayWith("daily_parry", "daily_bounce")
	local world = newWorld({ now = day * DAY + 1000 })
	local player = world.join(7)
	local value = player.folder:FindFirstChild("Quests")
	check(
		"the quest state is JSON in the StringValue Quests, not an attribute",
		value and value:IsA("StringValue") and #value.Value > 50 and player:GetAttribute("Quests") == nil
	)
	local view = world.view(player)
	check("four starter and three daily lines", #view.starter == 4 and #view.daily == 3 and view.day == day)
	local first = view.starter[3] or {}
	check(
		"one line",
		first.id == "starter_parry" and first.progress == 0 and first.goal == 3 and first.claimed == false and first.reward == 50
	)
	local function parry(mode: string, by: any)
		world.hooks.parried({ matchName = "P1", mode = mode, slot = 1, player = by })
	end
	parry("1v1", player)
	check(
		"a match parry is daily only",
		world.quest(player, "starter_parry").progress == 0 and world.quest(player, "daily_parry").progress == 1
	)
	parry("Practice", player)
	world.hooks.practiceEvent({ player = player, kind = "Parry" })
	check(
		"a practice parry counts once",
		world.quest(player, "starter_parry").progress == 1 and world.quest(player, "daily_parry").progress == 2
	)
	world.claim(player, "starter_parry")
	check("not full: refused", player:GetAttribute("Coins") == 0 and world.quest(player, "starter_parry").claimed == false)
	parry("Practice", player)
	parry("Practice", player)
	parry("Practice", player)
	parry("Practice", nil) -- a bot
	check("full at 3, no coins yet", world.quest(player, "starter_parry").progress == 3 and player:GetAttribute("Coins") == 0)
	equal("parries of a lifetime", world.data.get(player).stats.parries, 5)

	for _, bad in { "nothing", 5, true, {}, "", string.rep("x", 60) } :: { any } do
		world.claim(player, bad)
	end
	world.claim(player)
	world.advance(1)
	world.request.fire(player, "Give", "starter_parry")
	world.advance(1)
	world.request.fire(player)
	check(
		"garbage requests do nothing",
		player:GetAttribute("Coins") == 0
			and world.quest(player, "starter_parry").claimed == false
			and world.quest(player, "daily_parry").progress == 5
	)
	world.claim(player, "starter_parry")
	check("claimed: +50", player:GetAttribute("Coins") == 50 and world.quest(player, "starter_parry").claimed == true)
	world.claim(player, "starter_parry")
	equal("only once", player:GetAttribute("Coins"), 50)

	-- the 0.3 second limit
	world.data.update(player, function(profile: any)
		profile.quests.starter.starter_match.progress = 1
		profile.quests.starter.starter_win.progress = 1
	end)
	world.claim(player, "starter_match")
	world.request.fire(player, "Claim", "starter_win")
	equal("two in 0.3 s: the second is dropped", player:GetAttribute("Coins"), 100)
	world.claim(player, "starter_win")
	equal("later it works", player:GetAttribute("Coins"), 150)

	-- the shop
	world.bought(player)
	equal("bought a cosmetic", world.quest(player, "starter_shop").progress, 1)
	world.claim(player, "starter_shop")
	equal("starter_shop pays", player:GetAttribute("Coins"), 200)
	noErrors("claiming", world)
end

do -- progress from matches
	local day = dayWith("daily_bounce", "daily_win", "daily_play")
	local world = newWorld({ now = day * DAY + 1000 })
	local a, b = world.join(1), world.join(2)
	local function round(koBySlot: number, koBounces: number)
		world.hooks.roundEnded(newResult({
			participants = { { id = 1 }, { id = 2, ko = true, koBySlot = koBySlot, koBounces = koBounces } },
		}))
	end
	round(1, 2)
	equal("a bounced hit", world.quest(a, "daily_bounce").progress, 1)
	round(1, 0)
	round(0, 1)
	world.hooks.practiceEvent({ player = a, kind = "BounceHit" })
	equal("straight, forced and practice hits do not count", world.quest(a, "daily_bounce").progress, 1)
	local hit = { ko = true, koBySlot = 1, koBounces = 1 }
	local function out(id: number): any
		local p: any = table.clone(hit)
		p.id = id
		return p
	end
	world.hooks.roundEnded(newResult({ mode = "2v2", participants = { { id = 1 }, out(2), out(3), out(4) } }))
	equal("two in one round, the own team not counted", world.quest(a, "daily_bounce").progress, 3)
	local stats = world.data.get(a).stats
	check("lifetime counters", stats.bounceHits == 3 and stats.roundWins == 4)

	local pair = { { id = 1 }, { id = 2 } }
	finish(world, { participants = pair, cancelled = true, winner = 0 })
	check("cancelled: no progress", world.quest(a, "daily_play").progress == 0 and world.quest(a, "starter_match").progress == 0)
	finish(world, { participants = pair })
	check(
		"won",
		world.quest(a, "daily_win").progress == 1
			and world.quest(a, "daily_play").progress == 1
			and world.quest(a, "starter_win").progress == 1
	)
	check(
		"lost",
		world.quest(b, "daily_win").progress == 0
			and world.quest(b, "daily_play").progress == 1
			and world.quest(b, "starter_match").progress == 1
	)
	finish(world, { participants = { { id = 1 }, { id = 2, gone = true } }, forfeit = true })
	check("left: no progress", world.quest(b, "daily_play").progress == 1 and world.quest(a, "daily_play").progress == 2)
	for _ = 1, 8 do
		finish(world, { participants = pair })
	end
	equal("progress stops at the goal", world.quest(a, "daily_play").progress, 5)

	-- Full quests are paid on the way out: starter match and win, daily bounce, win and play.
	local coins = world.data.get(a).coins
	world.leave(a)
	equal("leaving claims full quests", world.store.peek("p_1").data.coins, coins + 5 * 50)
	world.advance(5)
	a = world.join(1)
	check("claimed after coming back", world.quest(a, "daily_win").claimed == true and world.quest(a, "starter_match").claimed == true)

	-- midnight UTC with people in the server
	world.advance((day + 1) * DAY - world.now - 1)
	equal("one second before midnight", world.view(a).day, day)
	world.advance(31.5)
	local view, other = world.view(a), world.view(b)
	local ids, zero, same = QuestRules.dailyIds(day + 1), true, #view.daily == 3 and #other.daily == 3
	for i, item in view.daily do
		zero = zero and item.progress == 0 and not item.claimed
		same = same and item.id == ids[i] and other.daily[i].id == ids[i]
	end
	check("new daily quests, the same for everyone", view.day == day + 1 and zero and same)
	check("starter quests stay", world.quest(a, "starter_win").claimed == true)
	noErrors("match quests", world)
end

do -- practice hits, rounds
	local day = dayWith("daily_practice", "daily_rounds")
	local world = newWorld({ now = day * DAY + 1000 })
	local a, b = world.join(1), world.join(2)
	world.hooks.practiceEvent({ player = a, kind = "Hit" })
	world.hooks.practiceEvent({ player = a, kind = "BounceHit" })
	world.hooks.practiceEvent({ player = a, kind = "Parry" })
	equal("practice hits", world.quest(a, "daily_practice").progress, 2)
	world.hooks.roundEnded(newResult({ participants = { { id = 1 }, { id = 2 } } }))
	world.hooks.roundEnded(newResult({ participants = { { id = 1 }, { id = 2 } }, winner = 0 }))
	check(
		"rounds: the winner only",
		world.quest(a, "daily_rounds").progress == 1 and world.quest(b, "daily_rounds").progress == 0
	)
	noErrors("practice", world)
end

do -- old profiles and the VIP multiplier
	local world = newWorld()
	local done = { progress = 1, claimed = true }
	world.store.put("p_7", {
		data = {
			version = 1,
			coins = 5,
			quests = {
				starter = { starter_parry = { progress = 2, claimed = false }, starter_match = done, starter_win = done },
			},
		},
	})
	local player = world.join(7)
	local shop = world.quest(player, "starter_shop")
	check("starter_shop appears in an old profile", shop.progress == 0 and shop.claimed == false)
	check(
		"the old quests stay",
		world.quest(player, "starter_parry").progress == 2 and world.quest(player, "starter_win").claimed == true
	)

	-- As ProductService does it: the multiplier is there from the start, the pass answer comes after the profile.
	local vip = false
	world.rewards.setMultiplier("Vip", function(_player: any, reason: string): number
		return if reason == "Quest" and vip then 1.5 else 1
	end)
	equal("reward without VIP", world.quest(player, "starter_shop").reward, 50)
	vip = true
	world.passesChanged(player)
	equal("reward with VIP, as soon as the pass is known", world.quest(player, "starter_shop").reward, 75)
	world.bought(player)
	world.claim(player, "starter_shop")
	equal("VIP is paid 75", player:GetAttribute("Coins"), 80)
	world.passesChanged(world.newPlayer(9)) -- not loaded
	noErrors("VIP", world)
end

-- Economy ----------------------------------------------------------------------

do
	local world = newWorld()
	local player = world.join(1)
	for _ = 1, 3 do
		world.hooks.parried({ matchName = "P1", mode = "Practice", slot = 1, player = player })
	end
	for _ = 1, 3 do
		finish(world, { participants = { { id = 1 }, { id = -5, isBot = true } }, isBotMatch = true, scores = { 5, 1 } })
	end
	for _, id in { "starter_parry", "starter_match", "starter_win" } do
		world.claim(player, id)
	end
	local cheapest, total, count = math.huge, 0, 0
	for _, kind in { "Disc", "Trail", "KO" } do
		for _, item in Cosmetics.list(kind) do
			if item.source == "Coins" then
				cheapest = math.min(cheapest, item.price)
				total += item.price
				count += 1
			end
		end
	end
	check(
		"a first visit pays for a common cosmetic",
		cheapest == 150 and player:GetAttribute("Coins") >= 150,
		player:GetAttribute("Coins")
	)
	check("20 coin items cost 24,850", count == 20 and total == 24850, `{count}: {total}`)

	-- One hour a day against people, half of them won, all quests done. Average of 40 players.
	local function hours(minutes: number): number
		local sum, runs = 0, 40
		local perDay = math.floor(60 / minutes)
		for seed = 1, runs do
			local rng = Random.new(seed)
			local coins, xp, streak, played = 4 * 50, 0, 0, 0
			while coins < total do
				if played % perDay == 0 then
					coins += 3 * 50
				end
				played += 1
				local won, other = rng:NextNumber() < 0.5, rng:NextInteger(0, 4)
				local r = newResult({
					participants = { { id = 1 }, { id = 2 } },
					winner = if won then 1 else 2,
					scores = if won then { 5, other } else { other, 5 },
				})
				local state = { streak = streak, xp = xp, botDay = { day = 0, matches = 0 }, today = 1 }
				local out = RewardRules.match(r, r.participants[1], state)
				coins += out.base + out.levelsGained * Config.Reward.LevelUp
				xp, streak = out.xp, out.streak
			end
			sum += played / perDay
		end
		return sum / runs
	end
	local fast, slow = hours(3), hours(4)
	check("3 minute matches: 35 to 65 hours", fast >= 35 and fast <= 65, fast)
	check("4 minute matches: 35 to 65 hours", slow >= 35 and slow <= 65, slow)
	;(result :: any).hours = { fast, slow }
end

-- Battle pass ------------------------------------------------------------------

local S = Config.Season
local SEASON = Seasons.LIST[1]
local LAST = S.Levels

do -- the arithmetic
	equal("level 0 at the start", (Seasons.levelOf(0)), 0)
	equal("just below level 1", (Seasons.levelOf(Seasons.need(1) - 1)), 0)
	local ok = true
	for level = 1, LAST do
		local at, inLevel = Seasons.levelOf(Seasons.xpFor(level))
		ok = ok and at == level and inLevel == 0 and (Seasons.levelOf(Seasons.xpFor(level) - 1)) == level - 1
	end
	check("every level begins where xpFor says", ok)
	local level, inLevel, need = Seasons.levelOf(Seasons.xpFor(LAST) + S.EndlessNeed + 7)
	check("after the last level", level == LAST and inLevel == 7 and need == S.EndlessNeed)
	equal("endless rewards earned", Seasons.endlessOf(Seasons.xpFor(LAST) + 2 * S.EndlessNeed), 2)
	equal("none before the last level", Seasons.endlessOf(Seasons.xpFor(LAST) - 1), 0)
	check(
		"time",
		Seasons.shown(SEASON.startsAt - 1) == nil
			and Seasons.shown(SEASON.startsAt) == SEASON
			and Seasons.isLive(SEASON, SEASON.endsAt - 1)
			and not Seasons.isLive(SEASON, SEASON.endsAt)
	)
	for index, season in Seasons.LIST do
		check("season is in order " .. season.id, season.endsAt > season.startsAt and (index == 1 or season.startsAt >= Seasons.LIST[index - 1].endsAt))
	end
	local function rows(...: string): string
		local owned = { ... }
		local open = Seasons.rows(SEASON, function(key)
			return table.find(owned, key) ~= nil
		end)
		return `{open.free} {open.star} {open.galaxy}`
	end
	equal("rows: nothing bought", rows(), "true false false")
	equal("rows: star", rows("S1Star"), "true true false")
	equal("rows: galaxy opens star too", rows("S1Galaxy"), "true true true")
	equal("rows: star and upgrade", rows("S1Star", "S1Upgrade"), "true true true")
	equal("rows: the upgrade alone does nothing", rows("S1Upgrade"), "true false false")
	local complete, paid = true, 0
	for _, row in Seasons.ROWS do
		for at = 1, LAST do
			local reward = Seasons.reward(SEASON, row, at)
			complete = complete and ((reward.coins or 0) > 0) ~= (reward.id ~= nil)
			paid += reward.coins or 0
		end
	end
	check("every cell holds coins or a cosmetic", complete)
	equal("coins of a whole season", paid, 900 + 1740 + 2790)
	for _, row in Seasons.ROWS do
		equal("the last level is the main disc: " .. row, Seasons.reward(SEASON, row, LAST).kind, "Disc")
	end
	for _, bad in { { "free", 0 }, { "free", LAST + 1 }, { "nope", 1 }, { "free", 1.5 }, { "free", "1" }, { 5, 1 }, { nil, nil } } :: { any } do
		local draft = Profile.default()
		draft.seasons["1"] = { xp = 1e6, claimed = {}, endless = 0 }
		local haul = SeasonRules.newHaul()
		local all = { free = true, star = true, galaxy = true }
		check("a bad request takes nothing", not SeasonRules.claim(draft, SEASON, all, bad[1], bad[2], haul) and haul.coins == 0)
	end
end

do -- saved data of the published game (version 1) goes through the new server and back
	local old = {
		version = 1,
		coins = 1234,
		xp = 900,
		wins = 12,
		losses = 7,
		matches = 19,
		streak = 2,
		bestStreak = 5,
		owned = { disc_button = true, ko_confetti = true },
		equip = { Disc = "disc_button", Trail = "trail_limited", KO = "ko_confetti" },
		quests = { starter = { starter_win = { progress = 1, claimed = true } }, daily = { day = 20455, list = {} } },
		botDay = { day = 20455, matches = 3 },
		receipts = { "r1", "r2" },
		stats = { parries = 44, bounceHits = 5, roundWins = 60 },
		settings = { Shake = 0.5 },
		onboarding = { tutorial = true },
		firstSeen = 100,
		lastSeen = 200,
	}
	local world = newWorld({ now = SEASON.startsAt + DAY })
	world.store.put("p_7", { data = old })
	local player = world.join(7)
	world.leave(player)
	local stored = world.store.peek("p_7").data
	equal("migrated to the new version", stored.version, Profile.VERSION)
	check("with an empty battle pass", type(stored.seasons) == "table" and next(stored.seasons) == nil)
	for key, value in old do
		if key ~= "version" and key ~= "lastSeen" and key ~= "quests" then
			local same = true
			if type(value) == "table" then
				for name, part in value do
					same = same and stored[key][name] == part
				end
			else
				same = stored[key] == value
			end
			check("kept: " .. key, same, HttpService:JSONEncode(stored[key]))
		end
	end
	check("kept: finished missions", stored.quests.starter.starter_win.claimed == true)
	noErrors("migration", world)
end

local function seasonWorld(options: any?): (any, any)
	local o = options or {}
	local world = newWorld({ now = o.now or SEASON.startsAt + DAY })
	world.passes[7] = o.passes or {}
	local player = world.join(7)
	if o.xp then
		world.set(player, { seasons = { ["1"] = { xp = o.xp, claimed = {}, endless = 0 } } })
	end
	return world, player
end
local function ask(world: any, player: any, ...: any): any
	world.advance(0.35)
	world.seasonAnswer = nil
	world.seasonRequest.fire(player, ...)
	return world.seasonAnswer
end
local function shownTo(player: any): any
	return HttpService:JSONDecode(LongValue.get(player.folder, "Season") :: string)
end

do -- experience comes in
	local world, player = seasonWorld()
	local rewards = finish(world, { participants = { { id = 7 }, { id = 9 } }, winner = 1, scores = { 5, 2 } })
	equal("a won match", rewards[7].season.gain, S.XpPlayed + S.XpWin + 5 * S.XpRoundWin)
	equal("is saved", world.data.get(player).seasons["1"].xp, 60)
	equal("and shown", shownTo(player).xp, 60)
	local bot = finish(world, { participants = { { id = 7 }, { id = -1, isBot = true } }, isBotMatch = true, winner = 2, scores = { 1, 5 } })
	equal("a lost bot match pays half", bot[7].season.gain, (S.XpPlayed + S.XpRoundWin) / 2)
	local before = world.data.get(player).seasons["1"].xp
	finish(world, { participants = { { id = 7 }, { id = 9 } }, cancelled = true, winner = 0 })
	finish(world, { participants = { { id = 7, gone = true }, { id = 9 } }, winner = 2 })
	equal("nothing for a cancelled match or for leaving", world.data.get(player).seasons["1"].xp, before)
	world.claim(player, "starter_match")
	equal("a claimed mission", world.data.get(player).seasons["1"].xp, before + S.XpQuest)
	world.claim(player, "starter_match")
	equal("only once", world.data.get(player).seasons["1"].xp, before + S.XpQuest)
	noErrors("season experience", world)
end

do -- taking rewards
	local world, player = seasonWorld({ xp = Seasons.xpFor(5) })
	local coins = player:GetAttribute("Coins")
	local answer = ask(world, player, "Claim", "free", 1)
	check("free level 1", answer.ok and answer.coins == S.Coins.free and player:GetAttribute("Coins") == coins + S.Coins.free)
	answer = ask(world, player, "Claim", "free", 1)
	check("not twice", not answer.ok and player:GetAttribute("Coins") == coins + S.Coins.free)
	check("not a closed row", not ask(world, player, "Claim", "star", 1).ok)
	check("not a level ahead", not ask(world, player, "Claim", "free", 6).ok)
	check("no nonsense", not ask(world, player, "Claim", "free", 0 / 0).ok and not ask(world, player, "Steal", "free", 2).ok)
	answer = ask(world, player, "Claim", "free", 5)
	check("a cosmetic", answer.ok and answer.items[1] == "disc_s1_snow" and world.data.get(player).owned.disc_s1_snow == true)
	world.seasonAnswer = nil
	world.seasonRequest.fire(player, "ClaimAll")
	check("too fast: no answer", world.seasonAnswer == nil)
	answer = ask(world, player, "ClaimAll")
	check("the rest of the free row", answer.ok and answer.coins == 3 * S.Coins.free, answer.coins)
	check("nothing is left", not ask(world, player, "ClaimAll").ok)

	-- Bought late: everything up to the level at once.
	world.passes[7] = { S1Star = true }
	world.passesChanged(player)
	check("the open row is shown", shownTo(player).rows.star == true and shownTo(player).rows.galaxy == false)
	answer = ask(world, player, "ClaimAll")
	check(
		"the star row after the fact",
		answer.coins == 3 * S.Coins.star + S.BigFactor * S.Coins.star and #answer.items == 1 and answer.items[1] == "disc_s1_star",
		answer.coins
	)
	world.passes[7] = { S1Star = true, S1Upgrade = true }
	answer = ask(world, player, "ClaimAll")
	check("then the galaxy row", #answer.items == 1 and answer.items[1] == "trail_s1_milky")

	-- Out and in again: nothing comes back.
	world.leave(player)
	world.advance(5)
	local again = world.join(7)
	equal("claimed rewards are remembered", #shownTo(again).claimed, 15)
	check("also after a new visit", not ask(world, again, "ClaimAll").ok)
	noErrors("season claims", world)
end

do -- coins are paid as written, whatever passes multiply
	local world, player = seasonWorld({ xp = Seasons.xpFor(1) })
	world.rewards.setMultiplier("Test", function()
		return 2
	end)
	local before = player:GetAttribute("Coins")
	ask(world, player, "ClaimAll")
	equal("no multiplier", player:GetAttribute("Coins") - before, S.Coins.free)
end

do -- the whole season and the endless part
	local world, player = seasonWorld({ xp = Seasons.xpFor(LAST) + 2 * S.EndlessNeed + 3, passes = { S1Galaxy = true } })
	local state = world.data.get(player).seasons["1"]
	equal("rewards waiting", Seasons.waiting(state, { free = true, star = true, galaxy = true }), 3 * LAST + 2)
	local answer = ask(world, player, "ClaimEndless")
	check("endless", answer.ok and answer.coins == 2 * S.EndlessCoins)
	check("endless once", not ask(world, player, "ClaimEndless").ok)
	answer = ask(world, player, "ClaimAll")
	check("everything", answer.coins == 900 + 1740 + 2790 and #answer.items == 11, answer.coins)
	local owned = world.data.get(player).owned
	check("three main discs", owned.disc_s1_aurora1 and owned.disc_s1_aurora2 and owned.disc_s1_aurora3)
	check("the view fits", #HttpService:JSONEncode(world.data.get(player)) < 20000)
	noErrors("season end", world)
end

do -- after the season
	local world, player = seasonWorld({ xp = Seasons.xpFor(2), now = SEASON.endsAt - 30 })
	check("live", shownTo(player).live == true)
	world.advance(60)
	check("over while playing", shownTo(player).live == false)
	local rewards = finish(world, { participants = { { id = 7 }, { id = 9 } } })
	check("no more experience", rewards[7].season == nil and world.data.get(player).seasons["1"].xp == Seasons.xpFor(2))
	check("rewards can still be taken", ask(world, player, "Claim", "free", 1).ok)
	-- The next season begins: what is left goes to its owner.
	local nextSeason = table.clone(SEASON)
	nextSeason.id, nextSeason.startsAt, nextSeason.endsAt = 2, SEASON.endsAt + DAY, SEASON.endsAt + 30 * DAY
	table.insert(Seasons.LIST, nextSeason)
	local before = player:GetAttribute("Coins")
	world.advance(DAY + 60)
	equal("old rewards come by themselves", player:GetAttribute("Coins") - before, S.Coins.free)
	check("the new season starts at 0", shownTo(player).id == 2 and shownTo(player).xp == 0)
	table.remove(Seasons.LIST)
	noErrors("next season", world)
end

do -- how long 30 levels take (the numbers of docs/CONTRACT.md 25.7)
	local function days(matches: number, bot: boolean): number
		local rng, xp, day = Random.new(3), 4 * S.XpQuest, 0
		while xp < Seasons.xpFor(LAST) do
			day += 1
			xp += 3 * S.XpQuest
			for _ = 1, matches do
				local won = rng:NextNumber() < 0.5
				local gain = S.XpPlayed + (if won then S.XpWin else 0) + (if won then 5 else rng:NextInteger(0, 4)) * S.XpRoundWin
				xp += if bot then math.floor(gain * Config.Reward.BotFactor) else gain
			end
		end
		return day
	end
	local five, eight, bots = days(5, false), days(8, false), days(5, true)
	local length = (SEASON.endsAt - SEASON.startsAt) / DAY
	check(`info: 20 minutes a day {five} days, 30 minutes {eight}, 20 minutes of bots {bots}, season {math.floor(length)}`, true)
	check("a casual player can finish", bots < length * 0.75 and five < bots and eight < five, bots)
	;(result :: any).season = { five, eight, bots }
end

return result
