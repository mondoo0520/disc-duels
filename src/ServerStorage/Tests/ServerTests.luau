--!strict
-- Logic tests for the server part: RateLimit, PadLogic, MatchRules, MatchBuilder, and whole matches of
-- MatchService, BotService and DuelPadService in a fake world. Returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.ServerTests.Source)()
-- The fake world is a WorldModel that is never parented (casts find nothing in it), with its own clock, players and simulation state.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Services = ServerScriptService.Server.Services
local Config = require(ReplicatedStorage.Shared.Config:Clone()) :: typeof(require(ReplicatedStorage.Shared.Config))
local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics:Clone()) :: any

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: boolean, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

-- Edit mode caches required modules, so every service is loaded from its source.
-- `stubs` answers require() by module name, `globals` replaces globals.
local function load(name: string, stubs: { [string]: any }, globals: { [string]: any }?): any
	local source = (Services :: any)[name].Source
	-- The fake world is a Folder, which has no clock of its own.
	source = string.gsub(source, "workspace:GetServerTimeNow%(%)", "serverNow()")
	local chunk = assert((loadstring :: any)(source, name))
	local env: any = globals or {}
	env.require = function(module: Instance): any
		local stub = stubs[module.Name]
		assert(stub ~= nil, `{name} requires {module.Name}, which has no stub`)
		return stub
	end
	return (setfenv :: any)(chunk, setmetatable(env, { __index = (getfenv :: any)() }))()
end

local RateLimit = load("RateLimit", {})
local PadLogic = load("PadLogic", {})
local MatchRules = load("MatchRules", {})
local CountSolids = { countSolids = require(ReplicatedStorage.Simulation.MatchState:Clone()).countSolids }
local MatchBuilder = load("MatchBuilder", { Config = Config, MatchState = CountSolids })
local NavGrid = load("NavGrid", {})

-- RateLimit ------------------------------------------------------------------

do
	local limit = RateLimit.new(0.5)
	check("first call passes", limit.allow("a", 10))
	check("call inside the interval is refused", not limit.allow("a", 10.4))
	check("a refused call does not extend the wait", limit.allow("a", 10.5))
	check("keys are separate", limit.allow("b", 10.5))
	limit.forget("a")
	check("a forgotten key starts over", limit.allow("a", 10.6))
end

-- PadLogic -------------------------------------------------------------------

do
	local size = Vector3.new(8, 0.4, 4)
	local plate = CFrame.new(50, 0.2, -20) * CFrame.Angles(0, math.rad(45), 0)
	local function at(x: number, y: number, z: number): boolean
		return PadLogic.isOnPlate(plate, size, plate:PointToWorldSpace(Vector3.new(x, y, z)))
	end
	check("turned plate: middle", at(0, 3, 0))
	check("turned plate: long corner", at(3.9, 3, 1.9))
	check("turned plate: past the short side", not at(0, 3, 2.1))
	check("turned plate: past the long side", not at(4.1, 3, 0))
	check("a jump still counts", at(0, 8, 0))
	check("far above does not count", not at(0, 9, 0))
	check("below does not count", not at(0, -1, 0))

	local queue = {}
	local count, changed = PadLogic.updateQueue(queue, { "a" }, 1)
	check("arrival takes the seat", count == 1 and changed)
	count, changed = PadLogic.updateQueue(queue, { "b", "a" }, 1)
	check("a later person waits behind", count == 1 and not changed and queue[1] == "a" and queue[2] == "b")
	count, changed = PadLogic.updateQueue(queue, { "b" }, 1)
	check("the next one moves up and counts as a change", count == 1 and changed and queue[1] == "b")
	count, changed = PadLogic.updateQueue(queue, {}, 1)
	check("empty again", count == 0 and changed and #queue == 0)

	local a, b = {}, {}
	local countA, countB
	countA, countB, changed = PadLogic.updateSides(a, b, { "p" }, {}, 1)
	check("1v1: the first one sits on the own side", countA == 1 and countB == 0 and changed)
	countA, countB, changed = PadLogic.updateSides(a, b, { "p", "q" }, {}, 1)
	check("1v1: two on one plate play each other", countA == 1 and countB == 1 and changed and a[1] == "p" and b[1] == "q")
	countA, countB, changed = PadLogic.updateSides(a, b, { "q" }, { "p" }, 1)
	check("1v1: swapping plates changes nothing", a[1] == "p" and b[1] == "q" and not changed)
	countA, countB, changed = PadLogic.updateSides(a, b, { "q", "r" }, { "p" }, 1)
	check("1v1: a third one waits", countA == 1 and countB == 1 and not changed and #a + #b == 3)
	countA, countB, changed = PadLogic.updateSides(a, b, { "q", "r" }, {}, 1)
	check("1v1: and moves up when a seat gets free", countA == 1 and countB == 1 and changed and a[1] ~= b[1])
	countA, countB, changed = PadLogic.updateSides(a, b, {}, {}, 1)
	check("1v1: nobody left", countA == 0 and countB == 0 and changed and #a + #b == 0)
	countA, countB = PadLogic.updateSides(a, b, { "p" }, { "q" }, 1)
	check("1v1: one on each plate", countA == 1 and countB == 1 and a[1] == "p" and b[1] == "q")
	table.clear(a)
	table.clear(b)
	countA, countB = PadLogic.updateSides(a, b, { "p", "q" }, {}, 2)
	check("2v2: friends on one plate stay a team", countA == 2 and countB == 0)
	countA, countB = PadLogic.updateSides(a, b, { "p", "q", "r" }, {}, 2)
	check("2v2: the third one joins the other team", countA == 2 and countB == 1 and b[1] == "r")
	countA, countB = PadLogic.updateSides(a, b, { "p", "r" }, {}, 2)
	check("2v2: and comes back when the own side has room", countA == 2 and countB == 0)

	local function input(a: number, b: number, changedNow: boolean?): any
		return { countA = a, countB = b, needA = 1, needB = 1, changed = changedNow == true }
	end
	local pad = PadLogic.new()
	check("nobody: Idle", not PadLogic.step(pad, 0, input(0, 0), 3, 15) and pad.state == "Idle")
	PadLogic.step(pad, 1, input(1, 0, true), 3, 15)
	check("one side: Waiting", pad.state == "Waiting" and not pad.offer)
	check("no bots before the offer", not PadLogic.requestFill(pad))
	PadLogic.step(pad, 5, input(1, 1, true), 3, 15)
	check("both sides: Starting", pad.state == "Starting" and pad.startAt == 8)
	PadLogic.step(pad, 6, input(1, 0, true), 3, 15)
	check("stepping off cancels", pad.state == "Waiting" and pad.startAt == 0)
	PadLogic.step(pad, 7, input(1, 1, true), 3, 15)
	PadLogic.step(pad, 8, input(1, 1, true), 3, 15)
	check("a swapped person restarts the delay", pad.state == "Starting" and pad.startAt == 11)
	check("not early", not PadLogic.step(pad, 10.9, input(1, 1), 3, 15))
	check("starts on time", PadLogic.step(pad, 11, input(1, 1), 3, 15))
	PadLogic.startFailed(pad, 11, 2)
	check("failed start: Busy", not PadLogic.step(pad, 12, input(1, 1), 3, 15) and pad.state == "Busy")
	PadLogic.step(pad, 13, input(1, 1), 3, 15)
	check("tries again after the pause", pad.state == "Starting" and pad.startAt == 16)

	PadLogic.reset(pad)
	PadLogic.step(pad, 100, input(1, 0, true), 3, 15)
	PadLogic.step(pad, 114, input(1, 0), 3, 15)
	check("no offer yet", not pad.offer)
	PadLogic.step(pad, 115, input(1, 0), 3, 15)
	check("bots are offered", pad.offer and pad.state == "Waiting")
	check("the offer can be taken", PadLogic.requestFill(pad))
	PadLogic.step(pad, 116, input(1, 0), 3, 15)
	check("filling starts the pad", pad.state == "Starting" and not pad.offer and pad.startAt == 119)
	PadLogic.step(pad, 117, input(1, 1, true), 3, 15)
	check("a person arriving replaces the bots", not pad.fill and pad.state == "Starting" and pad.startAt == 120)

	local solo = PadLogic.new()
	local one = { countA = 1, countB = 0, needA = 1, needB = 0, changed = true }
	PadLogic.step(solo, 0, one, 3, 15)
	one.changed = false
	check("bot pad starts with one person", solo.state == "Starting" and PadLogic.step(solo, 3, one, 3, 15))
	check("bot pad never offers bots", not solo.offer)
end

-- MatchRules -----------------------------------------------------------------

do
	local function same(list: any, expected: { number }): boolean
		return list ~= nil and table.concat(list, ",") == table.concat(expected, ",")
	end
	check("1v1 seats", same(MatchRules.assignSlots("1v1", { 2, 1 }), { 2, 1 }))
	check("2v2 seats", same(MatchRules.assignSlots("2v2", { 1, 1, 2, 2 }), { 1, 3, 2, 4 }))
	check("too many on one team", MatchRules.assignSlots("1v1", { 1, 1 }) == nil)
	check("unknown team", MatchRules.assignSlots("2v2", { 3 }) == nil)
	check("modes", MatchRules.isMode("2v2") and not MatchRules.isMode("3v3") and not MatchRules.isMode(nil))

	local rng = Random.new(1)
	local seen: { [string]: boolean } = {}
	for _ = 1, 60 do
		local name = MatchRules.pickArena({
			{ name = "A", enabled = true },
			{ name = "B", enabled = false },
			{ name = "C", enabled = true },
		}, rng)
		seen[name] = true
	end
	check("enabled arenas only, all of them", seen.A and seen.C and not seen.B)
	local count, repeated, last = 0, false, nil :: string?
	for _ = 1, 3000 do
		local name = MatchRules.pickArena({
			{ name = "A", enabled = true },
			{ name = "B", enabled = true, weight = 2 },
			{ name = "C", enabled = true },
		}, rng)
		count += if name == "B" then 1 else 0
		local other = MatchRules.pickArena({ { name = "A", enabled = true }, { name = "B", enabled = true } }, rng, last)
		repeated = repeated or other == last
		last = other
	end
	check("a heavy arena comes more often", math.abs(count / 3000 - 0.5) < 0.05, count)
	check("never the same arena twice in a row", not repeated)
	check("the only arena comes again", MatchRules.pickArena({ { name = "A", enabled = true } }, rng, "A") == "A")
	check("no arena", MatchRules.pickArena({ { name = "B", enabled = false } }, rng) == nil)

	check("winner", MatchRules.decidedWinner({ 5, 3 }, 5) == 1 and MatchRules.decidedWinner({ 2, 5 }, 5) == 2)
	check("no winner yet", MatchRules.decidedWinner({ 4, 4 }, 5) == 0)

	local function ko(slot: number, by: number, at: number, present: boolean?): any
		return { slot = slot, team = MatchRules.teamOfSlot(slot), present = present ~= false, koBySlot = by, koAt = at }
	end
	check("showcase: last KO", MatchRules.showcaseSlot(1, { ko(1, 0, 0), ko(2, 1, 5), ko(3, 0, 0), ko(4, 3, 9) }) == 3)
	check("showcase: unknown", MatchRules.showcaseSlot(2, { ko(1, 0, 5), ko(2, 0, 0), ko(3, 0, 6), ko(4, 0, 0) }) == 2)
	check(
		"showcase: the scorer left",
		MatchRules.showcaseSlot(1, { ko(1, 0, 0, false), ko(2, 1, 5), ko(3, 0, 0), ko(4, 1, 6) }) == 3
	)

	local function vote(team: number, isBot: boolean, agreed: boolean): any
		return { team = team, isBot = isBot, agreed = agreed }
	end
	local decide = MatchRules.resultDecision
	check("bots agree", decide({ vote(1, false, true), vote(2, true, false) }, false) == "Rematch")
	check("one person is missing", decide({ vote(1, false, true), vote(2, false, false) }, false) == "Wait")
	check("both agreed", decide({ vote(1, false, true), vote(2, false, true) }, false) == "Rematch")
	check("time is up", decide({ vote(1, false, true), vote(2, false, false) }, true) == "ToLobby")
	check("only bots left", decide({ vote(1, true, true), vote(2, true, true) }, false) == "ToLobby")
	check("no opponent left", decide({ vote(1, false, true) }, false) == "ToLobby")
	check("no opponent, still looking", decide({ vote(1, false, false) }, false) == "Wait")

	local can = MatchRules.canRequest
	check("rematch only in the result stage", can("Rematch", "1v1", "Result") and not can("Rematch", "1v1", "Round"))
	check("to lobby only in the result stage", can("ToLobby", "2v2", "Result") and not can("ToLobby", "2v2", "RoundEnd"))
	check("leave practice any time", can("Leave", "Practice", "Round") and can("Leave", "Practice", "Loading"))
	check("nobody walks out on people", not can("Leave", "1v1", "Round") and not can("Leave", "2v2", "Round", false))
	check("leave a match with only bots", can("Leave", "1v1", "Round", true) and can("Leave", "2v2", "RoundEnd", true))
	check("not before or after the fight", not can("Leave", "1v1", "Loading", true) and not can("Leave", "1v1", "Result", true))
	check("no leaving twice", not can("Leave", "Practice", "Closing"))
	check("garbage", not can(nil, "1v1", "Result") and not can({}, "1v1", "Result") and not can("x", "1v1", "Result"))

	check("practice hits", MatchRules.practiceHit(1, 0, 1) == "Hit" and MatchRules.practiceHit(1, 2, 1) == "BounceHit")
	check("debug KO does not count", MatchRules.practiceHit(0, 0, 1) == nil)

	local payload = MatchRules.payload("M1", 2, { 3, 5 }, 2, MatchRules.emptyReward())
	check("payload: winner's view", payload.won and payload.scores.mine == 5 and payload.scores.theirs == 3)
	check(
		"payload: empty reward",
		#payload.lines == 0 and payload.total == 0 and payload.doubled == false and payload.xp.level == 1
			and payload.xp.toNext == 100 and payload.xp.gain == 0 and payload.xp.inLevel == 0
	)
	check("payload: loser's view", not MatchRules.payload("M1", 2, { 3, 5 }, 1, MatchRules.emptyReward()).won)
end

-- MatchBuilder on the real arenas ----------------------------------------------

local SOLID = { "Floor", "Walls", "Raised", "Shell", "Ceiling" }

for _, template in ServerStorage.Arenas:GetChildren() do
	local center = Vector3.new(800, 0, 1000)
	local duel = MatchBuilder.arena(template, "M9", center, "1v1")
	local layout = MatchBuilder.arena(template, "M9", center, "2v2")
	local label = template.Name .. ": "
	check(label .. "floor height", math.abs(layout.floorY) < 0.01, layout.floorY)
	local fits = true
	for slot = 1, 4 do
		local offset = layout.spawns[slot] - center
		local side = if slot % 2 == 1 then -1 else 1
		fits = fits and offset.Z * side > 0 and layout.faces[slot].Z * side < 0
	end
	check(label .. "teams start on their side and face the middle", fits)
	local gap = (duel.spawns[1] - duel.spawns[2]).Magnitude
	check(label .. "a 1v1 starts no farther apart than a 2v2", gap <= (layout.spawns[1] - layout.spawns[2]).Magnitude + 0.1, gap)
	duel.arena:Destroy()
	-- Both sides get the same ground: every wall has its twin after a turn of 180 degrees.
	local walls = (layout.arena :: any).Walls:GetChildren()
	table.move((layout.arena :: any).Raised:GetChildren(), 1, 999, #walls + 1, walls)
	table.move((layout.arena :: any).Shell:GetChildren(), 1, 999, #walls + 1, walls)
	local lonely = 0
	for _, wall in walls do
		local twin = center * 2 - wall.Position
		local found = false
		for _, other in walls do
			if (Vector3.new(other.Position.X - twin.X, other.Position.Y - wall.Position.Y, other.Position.Z - twin.Z)).Magnitude < 0.1 then
				found = (other.Size - wall.Size).Magnitude < 0.1
				if found then
					break
				end
			end
		end
		lonely += if found then 0 else 1
	end
	check(label .. "both halves are the same", lonely == 0, lonely)
	-- Every seat stands on free floor and has a way to the other side.
	local grid = NavGrid.of(template)
	local ways = true
	for slot = 1, 4 do
		local from, to = layout.spawns[slot] - center, layout.spawns[slot % 2 + 1] - center
		ways = ways and NavGrid.isFree(grid, from.X, from.Z) and NavGrid.route(grid, from.X, from.Z, to.X, to.Z) ~= nil
	end
	check(label .. "every seat has a way to the other side", ways)
	-- Every deck and ramp can be walked to and has room on it.
	local decks = ""
	for _, part in (template :: any).Raised:GetChildren() do
		local at = template:GetPivot():PointToObjectSpace(part.Position)
		local half = part.CFrame:VectorToWorldSpace(part.Size / 2):Abs()
		local room = 0
		for x = at.X - half.X + 0.5, at.X + half.X - 0.5 do
			for z = at.Z - half.Z + 0.5, at.Z + half.Z - 0.5 do
				room += if NavGrid.isFree(grid, x, z) and NavGrid.heightAt(grid, x, z) > 0.3 then 1 else 0
			end
		end
		local start = layout.spawns[1] - center
		if room < 24 or NavGrid.route(grid, start.X, start.Z, at.X, at.Z, 0, NavGrid.heightAt(grid, at.X, at.Z)) == nil then
			decks ..= `{part.Name} ({room}) `
		end
	end
	check(label .. "decks and ramps can be walked on", decks == "", decks)
	local loose = 0
	for _, part in template:GetDescendants() do
		if part:IsA("BasePart") and part.CanQuery and not table.find(SOLID, (part.Parent :: Instance).Name) then
			loose += 1
		end
	end
	check(label .. "only solid folders stop discs", loose == 0, loose)
	local seats = { { slot = 1, team = 1, id = 5 }, { slot = 2, team = 2, id = -1001 } }
	local folder, discs = MatchBuilder.folder("M9", "1v1", layout, seats, 7, Vector3.zero, 2)
	check(label .. "solid count", folder:GetAttribute("SolidCount") >= #(layout.arena :: any).Walls:GetChildren() + 1)
	check(label .. "one disc per seat", #discs == 2 and #(folder :: any).Discs:GetChildren() == 2)
	check(label .. "mode and slots", folder:GetAttribute("Mode") == "1v1" and folder:GetAttribute("Slot3") == 0)
	folder:Destroy()
	layout.arena:Destroy()
end

-- Fake world -------------------------------------------------------------------

type World = { [string]: any }

local function signal(): any
	local fns: { any } = {}
	return {
		Connect = function(_, fn: any)
			table.insert(fns, fn)
			return { Disconnect = function() end }
		end,
		fire = function(...)
			for _, fn in fns do
				fn(...)
			end
		end,
	}
end

local function newWorld(): World
	local world: World = { now = 1000, log = {}, sent = {}, intents = {}, people = {}, threads = {} }

	local root = Instance.new("WorldModel")
	for _, name in { "Matches", "Arenas", "Bots" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = root
	end
	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"
	local spawnPart = Instance.new("SpawnLocation")
	spawnPart.Position = Vector3.new(0, 0, 20)
	spawnPart.Parent = lobby
	local pads = Instance.new("Folder")
	pads.Name = "Pads"
	pads.Parent = lobby
	for _, real in (Workspace :: any).Lobby.Pads:GetChildren() do
		local pad = Instance.new("Model")
		pad.Name = real.Name
		for _, name in { "PadMode", "PerSide", "BotLevel" } do
			pad:SetAttribute(name, real:GetAttribute(name))
		end
		for _, name in { "SideA", "SideB" } do
			local plate = real:FindFirstChild(name)
			if plate then
				local copy = Instance.new("Part")
				copy.Name, copy.Size, copy.CFrame = name, plate.Size, plate.CFrame
				copy.Anchored = true
				copy.Parent = pad
			end
		end
		pad.Parent = pads
	end
	lobby.Parent = root
	world.root = root

	local players: any = { PlayerRemoving = signal(), PlayerAdded = signal() }
	function players.GetPlayers(_self): { any }
		return table.clone(world.people)
	end
	local remotes = {
		ArenaReady = { OnServerEvent = signal() },
		MatchRequest = { OnServerEvent = signal() },
		PadRequest = { OnServerEvent = signal() },
		TravelRequest = {
			OnServerEvent = signal(),
			FireClient = function(_, player: any, position: Vector3, face: Vector3)
				world.travelled = { player = player, position = position, face = face }
			end,
		},
		MatchResult = {
			FireClient = function(_, player: any, payload: any)
				table.insert(world.sent, { player = player, payload = payload })
			end,
		},
	}
	world.remotes = remotes
	local postSimulation = signal()
	world.postSimulation = postSimulation
	local fakes: { [string]: any } = {
		Players = players,
		RunService = { PostSimulation = postSimulation },
		ReplicatedStorage = {
			Shared = {
				Remotes = remotes,
				Config = { Name = "Config" },
				Defs = { Cosmetics = { Name = "Cosmetics" } },
			},
			Simulation = { MatchState = { Name = "MatchState" }, ServerIntents = { Name = "ServerIntents" } },
		},
		ServerStorage = ServerStorage,
	}

	-- Threads that wait are resumed by world.wake().
	local fakeTask = {
		spawn = function(fn: any, ...)
			local thread = coroutine.create(fn)
			table.insert(world.threads, thread)
			local ok, err = coroutine.resume(thread, ...)
			if not ok then
				error(err, 0)
			end
		end,
		defer = function(fn: any, ...)
			fn(...)
		end,
		wait = function()
			coroutine.yield()
		end,
	}
	function world.wake()
		for _, thread in world.threads do
			if coroutine.status(thread) == "suspended" then
				local ok, err = coroutine.resume(thread)
				if not ok then
					error(err, 0)
				end
			end
		end
	end

	local function globals(): any
		return {
			game = {
				GetService = function(_, name: string)
					return fakes[name]
				end,
			},
			script = { Parent = setmetatable({}, {
				__index = function(_, name)
					return { Name = name }
				end,
			}) },
			workspace = root,
			task = fakeTask,
			time = function()
				return world.now
			end,
			serverNow = function()
				return world.now + 5000
			end,
			os = { clock = function()
				return world.now
			end },
			print = function(line: any)
				table.insert(world.log, tostring(line))
			end,
			warn = function(line: any)
				table.insert(world.log, "warn " .. tostring(line))
			end,
		}
	end

	local MatchState: any = { MAX_SLOTS = 4 }
	function MatchState.idOf(match: Folder, slot: number): number
		return match:GetAttribute("Slot" .. slot) :: number
	end
	function MatchState.teamOf(match: Folder, slot: number): number
		return match:GetAttribute("Team" .. slot) :: number
	end
	function MatchState.getRoot(id: number): BasePart?
		for _, player in world.people do
			if player.UserId == id then
				return player.Character.HumanoidRootPart
			end
		end
		for _, bot in (root :: any).Bots:GetChildren() do
			if bot:GetAttribute("BotId") == id then
				return bot.HumanoidRootPart
			end
		end
		return nil
	end
	function MatchState.canAct(match: Folder, part: BasePart): boolean
		return match:GetAttribute("Phase") == "Round"
			and world.now >= (match:GetAttribute("LiveAt") :: number)
			and part:GetAttribute("KO") ~= true
	end
	function MatchState.isSudden(match: Folder): boolean
		return world.now >= (match:GetAttribute("SuddenAt") :: number)
	end

	local stubs: { [string]: any } = {
		NavGrid = NavGrid,
		DiscMath = require(ReplicatedStorage.Simulation.DiscMath:Clone()),
		Config = Config,
		Cosmetics = Cosmetics,
		MatchState = MatchState,
		ServerIntents = {
			setBot = function(id: number, intent: any)
				world.intents[id] = table.clone(intent)
				if intent.throw then
					world.throws = (world.throws or 0) + 1
				end
			end,
			clear = function(id: number)
				world.intents[id] = nil
			end,
		},
		RateLimit = RateLimit,
		PadLogic = PadLogic,
		MatchRules = MatchRules,
		MatchBuilder = MatchBuilder,
		MapService = {
			choose = function(): string?
				return world.map
			end,
		},
	}
	stubs.BotBrain = load("BotBrain", stubs)
	stubs.EquipService = load("EquipService", stubs, globals())
	stubs.BotService = load("BotService", stubs, globals())
	stubs.MatchHooks = load("MatchHooks", stubs, globals())
	stubs.MatchService = load("MatchService", stubs, globals())
	world.pads = load("DuelPadService", stubs, globals())
	world.service = stubs.MatchService
	stubs.DuelPadService = world.pads
	world.travel = load("TravelService", stubs, globals())
	stubs.BotService.start()
	stubs.MatchService.start()

	function world.join(id: number, position: Vector3?): any
		local character = Instance.new("Model")
		local part = Instance.new("Part")
		part.Name = "HumanoidRootPart"
		part.Position = position or Vector3.new(0, 3, 20)
		part.Parent = character
		Instance.new("Humanoid").Parent = character
		character.Parent = root
		local player: any = { UserId = id, Parent = players, Character = character }
		function player.LoadCharacterAsync(_self)
			player.respawned = true
		end
		table.insert(world.people, player)
		return player
	end
	function world.quit(player: any)
		table.remove(world.people, table.find(world.people, player) :: number)
		player.Parent = nil
		player.Character:Destroy()
		players.PlayerRemoving.fire(player)
	end
	-- What the simulation does between two server steps.
	function world.simulate()
		for _, match in (root :: any).Matches:GetChildren() do
			local closing = match:GetAttribute("Phase") == "Closing"
			for slot = 1, 4 do
				local part = MatchState.getRoot(match:GetAttribute("Slot" .. slot))
				if part and closing then
					part.Position = match:GetAttribute("ExitPos")
				elseif part and part:GetAttribute("RoundSeen") ~= match:GetAttribute("RoundId") then
					part:SetAttribute("RoundSeen", match:GetAttribute("RoundId"))
					part:SetAttribute("KO", false)
					part.Position = match:GetAttribute("Spawn" .. slot)
				end
			end
		end
	end
	function world.step(seconds: number)
		world.now += seconds
		world.simulate()
		postSimulation.fire()
	end
	function world.folder(name: string): any
		return (root :: any).Matches:FindFirstChild(name)
	end
	function world.phase(name: string): any
		local folder = world.folder(name)
		return folder and folder:GetAttribute("Phase")
	end
	function world.ready(name: string)
		world.step(0.1)
		for _, player in world.people do
			world.now += 1
			remotes.ArenaReady.OnServerEvent.fire(player, name)
		end
		world.step(0.1)
	end
	function world.ko(name: string, slot: number, bySlot: number, bounces: number?)
		local part = MatchState.getRoot(world.folder(name):GetAttribute("Slot" .. slot)) :: BasePart
		part:SetAttribute("KOBySlot", bySlot)
		part:SetAttribute("KOBounces", bounces or 0)
		part:SetAttribute("KOAt", world.now)
		part:SetAttribute("KOSeq", ((part:GetAttribute("KOSeq") :: number?) or 0) + 1)
		part:SetAttribute("KO", true)
	end
	-- Knocks these slots out in every round until the match is decided.
	function world.play(name: string, losers: { number }, bySlot: number)
		for _ = 1, Config.WinScore do
			world.step(Config.IntroPause + Config.Countdown + 0.1)
			for _, slot in losers do
				world.ko(name, slot, bySlot)
			end
			world.step(0.1)
			world.step(Config.RoundEndPause + 0.1)
		end
	end
	function world.request(player: any, action: any)
		world.now += 0.6
		remotes.MatchRequest.OnServerEvent.fire(player, action)
	end
	function world.logged(text: string): boolean
		for _, line in world.log do
			if string.find(line, text, 1, true) then
				return true
			end
		end
		return false
	end
	function world.isEmpty(): boolean
		local w = root :: any
		return #w.Matches:GetChildren() == 0 and #w.Arenas:GetChildren() == 0 and #w.Bots:GetChildren() == 0
	end
	return world
end

-- Walking out of a match against bots ---------------------------------------------

do
	local world = newWorld()
	local me = world.join(11)
	local ended: { any } = {}
	world.service.onMatchEnded(function(event: any)
		table.insert(ended, event)
	end)
	world.service.startBotMatch(me, 1, false)
	world.step(0.1)
	world.request(me, "Leave")
	check("give up: not while loading", world.phase("M1") == "Loading")
	world.ready("M1")
	world.step(Config.IntroPause + Config.Countdown + 0.1)
	world.request(me, "Leave")
	check("give up: closes", world.phase("M1") == "Closing", world.phase("M1"))
	local event = ended[1]
	check("give up: one result", #ended == 1)
	check("give up: a loss, not a cancelled match", event and event.winner == 2 and event.forfeit and not event.cancelled)
	check("give up: no pay, as for leaving the game", event and event.participants[1].gone and not event.participants[2].gone)
	world.request(me, "Leave")
	world.step(0.1)
	check("give up: back in the lobby", world.isEmpty() and not world.service.isInMatch(me) and #ended == 1)

	world.service.startBotMatch(me, 1, false)
	local name = world.root.Matches:GetChildren()[1].Name
	world.ready(name)
	world.play(name, { 2 }, 1)
	check("give up: too late after the last point", world.phase(name) == "Result" and #ended == 2 and ended[2].winner == 1)
end

-- 1v1 against a bot: result, rematch, lobby ---------------------------------------

do
	local world = newWorld()
	local me = world.join(11)
	local ended: { any } = {}
	local rounds = 0
	world.service.onMatchEnded(function(event: any)
		table.insert(ended, event)
	end)
	world.service.onRoundEnded(function()
		rounds += 1
	end)
	local asked: { any } = {}
	world.service.setResultProvider(function(event: any, participant: any)
		table.insert(asked, participant)
		return {
			lines = { { id = "Win", count = 1, coins = 20 } },
			total = 20,
			doubled = false,
			xp = { gain = 1, level = 2, inLevel = 3, toNext = 4 },
		}
	end)
	local name, reason = world.service.startBotMatch(me, 1, false)
	check("bot match starts", name == "M1", reason)
	check("no second match for the same person", (world.service.startBotMatch(me, 1, false)) == nil)
	local folder = world.folder("M1")
	local bot = world.root.Bots:GetChildren()[1]
	check("bot name", string.find(bot.Humanoid.DisplayName, "^봇 ") ~= nil, bot.Humanoid.DisplayName)
	check("bot wears a cosmetic", bot:GetAttribute("EquipDisc") ~= "disc_default" and bot:GetAttribute("EquipKO") ~= nil)
	check("enemy bot color", bot.Accent.Color == Config.TeamColorEnemy, bot.Accent.Color)
	check("bot level", folder:GetAttribute("BotLevel") == 1)

	world.step(0.1)
	check("waits for ArenaReady", world.phase("M1") == "Loading")
	world.ready("M1")
	check("first round", world.phase("M1") == "Round")
	local lead = folder:GetAttribute("LiveAt") - world.now
	check("intro and countdown", math.abs(lead - Config.IntroPause - Config.Countdown) < 0.01, lead)
	check("clock value", math.abs(folder:GetAttribute("LiveAtClock") - folder:GetAttribute("LiveAt") - 5000) < 0.01)
	world.request(me, "ToLobby")
	world.step(0.1)
	check("result requests are refused while fighting", world.phase("M1") == "Round")

	world.play("M1", { 2 }, 1)
	local attributesOk = folder:GetAttribute("Winner") == 1
		and folder:GetAttribute("ShowcaseSlot") == 1
		and folder:GetAttribute("ResultAtClock") > 0
		and math.abs(folder:GetAttribute("ResultEndsAtClock") - folder:GetAttribute("ResultAtClock") - Config.ResultTime) < 0.01
	check("result stage", world.phase("M1") == "Result", world.phase("M1"))
	check("result attributes", attributesOk)
	check("hooks: five rounds, one match", rounds == Config.WinScore and #ended == 1, `{rounds} {#ended}`)
	check("hook table", ended[1] and ended[1].winner == 1 and ended[1].isBotMatch and not ended[1].forfeit)
	check("provider asked for people only", #asked == 1 and asked[1].id == 11)
	local sent = world.sent[1]
	check("MatchResult sent once to the person", #world.sent == 1 and sent.player == me)
	check("MatchResult content", sent.payload.won and sent.payload.scores.mine == 5 and sent.payload.total == 20)

	local lastRound = folder:GetAttribute("RoundId")
	world.step(1)
	check("RoundId stays during the result", folder:GetAttribute("RoundId") == lastRound)
	world.remotes.MatchRequest.OnServerEvent.fire(me, 42)
	world.request(me, "Leave")
	check("Leave does nothing here", world.phase("M1") == "Result")
	world.request(me, "Rematch")
	check("vote is shown", folder:GetAttribute("Rematch1") == true)
	world.step(0.1)
	check("rematch in the same folder", world.folder("M1") == folder and world.phase("M1") == "Round")
	check("rematch: new round id", folder:GetAttribute("RoundId") > lastRound)
	check(
		"rematch: cleared",
		folder:GetAttribute("Score1") == 0 and folder:GetAttribute("Winner") == 0 and folder:GetAttribute("Rematch1") == false
	)
	world.play("M1", { 1 }, 2)
	check("second result: lost", #world.sent == 2 and not world.sent[2].payload.won and #ended == 2)
	check("second result: score from zero", world.sent[2].payload.scores.theirs == 5 and world.sent[2].payload.scores.mine == 0)
	check("second result: its own duration", ended[2].duration > 0 and math.abs(ended[2].duration - ended[1].duration) < 2)
	check("showcase is the bot", folder:GetAttribute("ShowcaseSlot") == 2)
	world.request(me, "ToLobby")
	check("to lobby closes", world.phase("M1") == "Closing")
	world.step(0.1)
	check("everything is cleaned up", world.isEmpty() and not world.service.isInMatch(me))
	check("console lines", world.logged("[DD] M1 result: rematch") and world.logged("[DD] M1 result: to lobby"))
	check("a new match can start", (world.service.startBotMatch(me, 1, false, "Pillars")) == "M2")
	check("arena by name", world.logged("[DD] M2 start: slot1=11") and world.logged("arena=Pillars"))
	check("unknown arena", (world.service.startBotMatch(world.join(12), 1, false, "Nope")) == nil)
end

-- Nobody answers, a failing provider, EndMatch in the result stage -----------------

do
	local world = newWorld()
	local a, b = world.join(1), world.join(2)
	local ended = 0
	world.service.onMatchEnded(function()
		ended += 1
	end)
	world.service.setResultProvider(function()
		error("broken")
	end)
	local people = { { player = a, team = 1 }, { player = b, team = 2 } }
	check("empty seats need a bot level", (world.service.startMatch({ mode = "2v2", people = people })) == nil)
	check("1v1 of people", (world.service.startMatch({ mode = "1v1", people = people })) == "M1")
	check("no bots", #world.root.Bots:GetChildren() == 0 and world.folder("M1"):GetAttribute("BotLevel") == nil)
	world.ready("M1")
	world.play("M1", { 1 }, 2)
	check("broken provider: empty lines arrive", #world.sent == 2 and #world.sent[1].payload.lines == 0)
	world.request(a, "Rematch")
	world.step(0.1)
	check("one vote of two waits", world.phase("M1") == "Result")
	world.request(b, "nonsense")
	world.remotes.MatchRequest.OnServerEvent.fire(b, "ToLobby")
	check("a request right after another is dropped", world.phase("M1") == "Result")
	world.step(Config.ResultTime)
	check("time runs out", world.phase("M1") == "Closing")
	world.step(0.1)
	check("both are back", world.isEmpty() and not world.service.isInMatch(a) and not world.service.isInMatch(b))

	world.service.startMatch({ mode = "1v1", people = people })
	world.ready("M2")
	world.play("M2", { 1 }, 2)
	local before = ended
	check("EndMatch in the result stage", world.service.endMatch("M2") and world.phase("M2") == "Closing")
	check("no second match-ended event", ended == before)
	world.step(0.1)

	-- The opponent leaves.
	world.service.startMatch({ mode = "1v1", people = people })
	world.ready("M3")
	world.step(Config.IntroPause + Config.Countdown + 0.1)
	world.quit(b)
	world.step(0.1)
	check("leaver loses", world.phase("M3") == "Result" and world.folder("M3"):GetAttribute("Winner") == 1)
	check("leaver's slot is free", world.folder("M3"):GetAttribute("Slot2") == 0)
	world.request(a, "Rematch")
	world.step(0.1)
	check("no opponent: rematch leads to the lobby", world.phase("M3") == "Closing")
	world.step(0.1)
	check("clean after a forfeit", world.isEmpty() and not world.service.isInMatch(a))
end

-- 2v2 --------------------------------------------------------------------------

do
	local world = newWorld()
	local me = world.join(1)
	check("2v2 with three bots", (world.service.startBotMatch(me, 2, false, nil, "2v2")) == "M1")
	local folder = world.folder("M1")
	local colors, names, unique = { mine = 0, enemy = 0 }, {}, 0
	for _, bot in world.root.Bots:GetChildren() do
		local color = bot.Accent.Color
		colors.mine += if color == Config.TeamColorMine then 1 else 0
		colors.enemy += if color == Config.TeamColorEnemy then 1 else 0
		if not names[bot.Humanoid.DisplayName] then
			names[bot.Humanoid.DisplayName] = true
			unique += 1
		end
	end
	check("one friend, two enemies", colors.mine == 1 and colors.enemy == 2)
	check("three different names", unique == 3)
	check("teams", folder:GetAttribute("Team3") == 1 and folder:GetAttribute("Team4") == 2)
	world.ready("M1")
	world.step(Config.IntroPause + Config.Countdown + 0.1)
	world.ko("M1", 2, 1)
	world.step(0.1)
	check("one KO does not end a 2v2 round", world.phase("M1") == "Round")
	world.ko("M1", 4, 3)
	world.step(0.1)
	check("both KOs do", world.phase("M1") == "RoundEnd" and folder:GetAttribute("Score1") == 1)
	world.step(Config.RoundEndPause + 0.1)
	world.step(Config.Countdown + 0.1)
	for slot = 1, 4 do
		world.ko("M1", slot, 0)
	end
	world.step(0.1)
	check("draw scores nothing", folder:GetAttribute("Score1") == 1 and folder:GetAttribute("Score2") == 0)
	world.quit(me)
	world.step(0.1)
	check("bots do not play on alone", world.phase("M1") == "Closing")
	world.step(0.1)
	check("clean after the last person left", world.isEmpty())
end

do
	local world = newWorld()
	local a, b, c = world.join(1), world.join(2), world.join(3)
	local people = { { player = a, team = 1 }, { player = b, team = 1 }, { player = c, team = 2 } }
	world.service.startMatch({ mode = "2v2", people = people, botLevel = 2, brain = false })
	check("mixed teams: neutral bot", world.root.Bots:GetChildren()[1].Accent.Color ~= Config.TeamColorEnemy)
	world.ready("M1")
	world.step(Config.IntroPause + Config.Countdown + 0.1)
	b.Character.Humanoid.Health = 0
	world.step(0.1)
	local folder = world.folder("M1")
	check("the others play on", world.phase("M1") == "Round" and folder:GetAttribute("Slot3") == 0)
	check("disc of the missing one is gone", #folder.Discs:GetChildren() == 3)
	check("the missing one is free again", not world.service.isInMatch(b))
	world.ko("M1", 1, 2)
	world.step(0.1)
	check("one short: a single KO ends the round", folder:GetAttribute("Score2") == 1)
	world.service.endMatch("M1")
	world.step(0.1)
	check("clean 2v2", world.isEmpty() and not world.service.isInMatch(a) and not world.service.isInMatch(c))

	world.quit(b)
	world.service.startMatch({ mode = "1v1", people = { people[1], people[3] } })
	world.quit(c)
	world.step(0.1)
	check("leaving while loading cancels", world.phase("M2") == "Closing" and world.logged("M2 cancelled"))
end

-- Practice ---------------------------------------------------------------------

do
	local world = newWorld()
	local me = world.join(1)
	local events: { string } = {}
	local ended = 0
	world.service.onPracticeEvent(function(event: any)
		table.insert(events, event.kind)
	end)
	world.service.onMatchEnded(function()
		ended += 1
	end)
	check("practice starts", (world.service.startMatch({ mode = "Practice", people = { { player = me, team = 1 } } })) == "P1")
	check("practice start line", world.logged("[DD] P1 practice start") and world.logged("arena=Practice"))
	world.ready("P1")
	local folder = world.folder("P1")
	check("practice: live time is set", folder:GetAttribute("LiveAt") > world.now)
	world.step(Config.IntroPause + 0.1)
	local botId = folder:GetAttribute("Slot2")
	world.step(0.2)
	check("trainer aims at the player", world.intents[botId].aim ~= nil and world.intents[botId].aim.Z < -0.5)
	check("trainer does not walk or throw at once", world.intents[botId].move == nil and world.throws == nil)
	for _ = 1, 10 do
		world.step(Config.PracticeThrowEvery / 4)
	end
	check("trainer throws at its pace", world.throws == 2, world.throws)
	world.ko("P1", 2, 1, 0)
	world.step(0.1)
	world.step(0.1)
	world.ko("P1", 2, 1, 2)
	world.step(0.1)
	world.ko("P1", 2, 0)
	world.step(0.1)
	world.ko("P1", 1, 2)
	world.step(0.1)
	for _, disc in folder.Discs:GetChildren() do
		if disc:GetAttribute("OwnerSlot") == 2 then
			disc:SetAttribute("AttackSlot", 1)
			disc:SetAttribute("ParrySeq", 1)
		end
	end
	world.step(0.1)
	world.step(0.1)
	check("practice events", table.concat(events, ",") == "Hit,BounceHit,Parry", table.concat(events, ","))
	check("practice never ends a round", world.phase("P1") == "Round" and folder:GetAttribute("Score1") == 0)
	world.request(me, "Rematch")
	check("no rematch in practice", folder:GetAttribute("Rematch1") == false)
	world.request(me, "Leave")
	world.step(0.1)
	check("practice closes", world.isEmpty() and world.logged("[DD] P1 practice closed") and ended == 0)
	world.service.startMatch({ mode = "Practice", people = { { player = me, team = 1 } } })
	world.quit(me)
	world.step(0.1)
	world.step(0.1)
	check("practice closes when the player quits", world.isEmpty())
end

-- Pads -------------------------------------------------------------------------

do
	local world = newWorld()
	local pads = world.root.Lobby.Pads
	local function on(pad: string, side: string): Vector3
		return pads[pad][side].Position + Vector3.new(0, 3, 0)
	end
	local function tick(seconds: number)
		world.now += seconds
		world.wake()
	end
	local function ask(player: any, ...)
		world.now += 0.6
		world.remotes.PadRequest.OnServerEvent.fire(player, ...)
	end
	world.pads.start()
	local _, lineCount = string.gsub(world.pads.getState(), "state=Idle", "")
	check("nine idle pads", lineCount == 9, world.pads.getState())

	local a, b = world.join(1, on("Duel1", "SideA")), world.join(2)
	tick(0.2)
	local duel = pads.Duel1
	check("one waits", duel:GetAttribute("State") == "Waiting" and duel:GetAttribute("CountA") == 1)
	ask(a, "Duel1", "FillBots")
	tick(0.2)
	check("no bots before the offer", duel:GetAttribute("State") == "Waiting")
	b.Character.HumanoidRootPart.Position = on("Duel1", "SideB")
	tick(0.2)
	check("both: starting", duel:GetAttribute("State") == "Starting" and duel:GetAttribute("StartAtClock") > world.now + 5000)
	tick(Config.PadStartDelay)
	check("people get a match", world.folder("M1") ~= nil and world.service.isInMatch(a) and world.service.isInMatch(b))
	check("sides are teams", world.folder("M1"):GetAttribute("Slot1") == 1 and world.folder("M1"):GetAttribute("Slot2") == 2)
	check("pad is free at once", duel:GetAttribute("State") == "Idle" and duel:GetAttribute("CountA") == 0)
	world.service.endMatch("M1")
	world.step(0.1)

	a.Character.HumanoidRootPart.Position = on("Team1", "SideB")
	tick(0.2)
	tick(Config.PadBotOfferAfter)
	local team = pads.Team1
	check("bots offered", team:GetAttribute("OfferBots") == true and team:GetAttribute("CountB") == 1)
	ask(b, "Team1", "FillBots")
	tick(0.2)
	check("only a waiting person may ask", team:GetAttribute("State") == "Waiting")
	ask(a, "Nope", "FillBots")
	ask(a, 5, {})
	ask(a, "Team1", "FillBots")
	world.remotes.PadRequest.OnServerEvent.fire(a, "Team1", "Leave") -- too soon after the last one
	tick(0.2)
	check("filled pad starts", team:GetAttribute("State") == "Starting")
	tick(Config.PadStartDelay)
	local match = world.folder("M2")
	check("2v2 with bots", match ~= nil and match:GetAttribute("Mode") == "2v2" and match:GetAttribute("Slot2") == 1)
	check("fill level", match:GetAttribute("BotLevel") == Config.FillBotLevel and #world.root.Bots:GetChildren() == 3)
	world.service.endMatch("M2")
	world.step(0.1)

	a.Character.HumanoidRootPart.Position = on("Bot2", "SideA")
	tick(0.2)
	ask(a, "Bot2", "Leave")
	tick(0.2)
	check("Leave stops counting", pads.Bot2:GetAttribute("State") == "Idle")
	a.Character.HumanoidRootPart.Position = Vector3.new(0, 3, 30)
	tick(0.2)
	a.Character.HumanoidRootPart.Position = on("Bot2", "SideA")
	tick(0.2)
	check("stepping back on counts again", pads.Bot2:GetAttribute("State") == "Starting")
	tick(Config.PadStartDelay)
	check("bot pad level", world.folder("M3") ~= nil and world.folder("M3"):GetAttribute("BotLevel") == 3)
	b.Character.HumanoidRootPart.Position = on("Practice", "SideA")
	tick(0.2)
	tick(Config.PadStartDelay)
	check("practice pad", world.folder("P1") ~= nil and world.folder("P1"):GetAttribute("Mode") == "Practice")
end

-- Travel to a pad ----------------------------------------------------------------

do
	local world = newWorld()
	local pads = world.root.Lobby.Pads
	local function tick(seconds: number)
		world.now += seconds
		world.wake()
	end
	local function go(player: any, target: any)
		world.travelled = nil
		world.now += 1
		world.remotes.TravelRequest.OnServerEvent.fire(player, target)
		tick(0.2)
	end
	local function mode(name: string): any
		return pads[name]:GetAttribute("PadMode")
	end
	world.pads.start()
	world.travel.start()
	tick(0.2)
	local a, b, c = world.join(1), world.join(2), world.join(3)

	go(a, "Duel1v1")
	local waiting: any = nil
	for _, pad in pads:GetChildren() do
		if pad:GetAttribute("State") == "Waiting" then
			waiting = pad
		end
	end
	check("travel puts me on a 1v1 pad", waiting ~= nil and mode(waiting.Name) == "1v1" and waiting:GetAttribute("CountA") == 1)
	check("the client hears where", world.travelled ~= nil and world.travelled.player == a)
	check("facing the other plate", world.travelled.face:Dot((waiting.SideB.Position - waiting.SideA.Position).Unit) > 0.99)
	go(b, "Duel1v1")
	check("the second one meets the first", waiting:GetAttribute("State") == "Starting" and waiting:GetAttribute("CountB") == 1)
	go(c, "Duel1v1")
	check("a starting pad is left alone", world.travelled ~= nil and waiting:GetAttribute("CountA") == 1 and waiting:GetAttribute("CountB") == 1)
	tick(Config.PadStartDelay)
	check("the two get a match", world.service.isInMatch(a) and world.service.isInMatch(b) and not world.service.isInMatch(c))
	go(a, "Practice")
	check("no travel in a match", world.travelled == nil)

	go(c, "BotHard")
	check("the hard bot pad", pads.Bot2:GetAttribute("State") == "Starting" and pads.Bot1:GetAttribute("State") == "Idle")
	world.now += 0.6
	world.remotes.PadRequest.OnServerEvent.fire(c, "Bot2", "Leave")
	tick(0.2)
	go(c, "BotHard")
	check("travel forgets an earlier Leave", pads.Bot2:GetAttribute("State") == "Starting")
	go(c, "BotEasy")
	check("the easy bot pad", pads.Bot1:GetAttribute("State") == "Starting" and pads.Bot2:GetAttribute("State") == "Idle")
	go(c, "Duel2v2")
	check("a 2v2 pad", pads.Team1:GetAttribute("State") == "Waiting" or pads.Team2:GetAttribute("State") == "Waiting")

	for _, bad in { "Nope", 5, {}, "" } :: { any } do
		go(c, bad)
		check(`target {tostring(bad)} is refused`, world.travelled == nil)
	end
	go(c, nil)
	check("no target is refused", world.travelled == nil)
	world.now += 1
	world.remotes.TravelRequest.OnServerEvent.fire(c, "Practice")
	world.travelled = nil
	world.remotes.TravelRequest.OnServerEvent.fire(c, "Duel2v2")
	check("one request per second", world.travelled == nil)
	c.Character.Humanoid.Health = 0
	go(c, "Practice")
	check("no travel without a living character", world.travelled == nil)

	-- Pads taken: in front of one, not on it
	local T = world.travel
	local only = { pads.Practice }
	pads.Practice:SetAttribute("State", "Busy")
	local pad, side, free = T.pick(only, "Practice")
	check("a taken pad is still a place to go", pad == pads.Practice and free == false)
	local spot = T.spot(pad, side, free, 0)
	local plate = pads.Practice.SideA
	check("in front of the plate", (spot - plate.Position).Magnitude > plate.Size.Z / 2 + 4)
	check("no such pad", T.pick({}, "Practice") == nil)
end

-- A disc that rests on a person (parry grace) holds the end of the round ------------

do
	local world = newWorld()
	local a, b = world.join(1), world.join(2)
	world.service.startMatch({ mode = "1v1", people = { { player = a, team = 1 }, { player = b, team = 2 } } })
	world.ready("M1")
	world.step(Config.IntroPause + Config.Countdown + 0.1)
	world.step(0.1)
	local folder = world.folder("M1")
	check("round is live", folder:GetAttribute("Phase") == "Round")
	local disc = folder.Discs:GetChildren()[1]
	disc:SetAttribute("StrikeAt", world.now + 0.05)
	world.ko("M1", 1, 2)
	world.step(0.02)
	check("the round waits for a resting disc", folder:GetAttribute("Phase") == "Round")
	world.ko("M1", 2, 1)
	disc:SetAttribute("StrikeAt", 0)
	world.step(0.02)
	check("both out: a draw", folder:GetAttribute("Phase") == "RoundEnd" and folder:GetAttribute("Score1") == 0 and folder:GetAttribute("Score2") == 0)
end

return result
