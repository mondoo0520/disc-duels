--!strict
-- Logic tests for Services.BotBrain and Services.NavGrid. Running this source returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.BotBrainTests.Source)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Edit mode caches required modules, so both are loaded fresh (same way as RulesTests).
local Config = require(ReplicatedStorage.Shared.Config:Clone()) :: typeof(require(ReplicatedStorage.Shared.Config))
local source = ServerScriptService.Server.Services.BotBrain
local chunk = assert((loadstring :: any)(source.Source, "BotBrain"))
local DiscMath = require(ReplicatedStorage.Simulation.DiscMath:Clone()) :: typeof(require(
	ReplicatedStorage.Simulation.DiscMath
))
local env = setmetatable({
	require = function(module: ModuleScript)
		return if module.Name == "DiscMath" then DiscMath :: any else Config
	end,
}, { __index = (getfenv :: any)() })
local BotBrain = (setfenv :: any)(chunk, env)() :: typeof(require(source))
local NavGrid = require(ServerScriptService.Server.Services.NavGrid:Clone()) :: typeof(require(
	ServerScriptService.Server.Services.NavGrid
))

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: boolean, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

local CENTER = Vector3.new(400, 0, 1000)
local ME = CENTER + Vector3.new(0, 3, 30)
local ENEMY = CENTER + Vector3.new(10, 3, -30)

local function open(): (number?, Vector3?)
	return nil, nil
end

-- A walled room around CENTER with boxes in it, as plain numbers: what discs touch and where bots walk.
type Block = { x: number, z: number, halfX: number, halfZ: number }

local function room(halfX: number, halfZ: number, blocks: { Block }): (any, any)
	local solid = table.clone(blocks)
	for _, side in { -1, 1 } do
		table.insert(solid, { x = side * (halfX + 1), z = 0, halfX = 1, halfZ = halfZ + 2 })
		table.insert(solid, { x = 0, z = side * (halfZ + 1), halfX = halfX + 2, halfZ = 1 })
	end
	local function castWall(from: Vector3, dir: Vector3, distance: number): (number?, Vector3?)
		local best, normal = distance, nil :: Vector3?
		for _, b in solid do
			local ox, oz = from.X - CENTER.X - b.x, from.Z - CENTER.Z - b.z
			local first, last, n = -math.huge, math.huge, Vector3.zero
			for _, axis in
				{
					{ ox, dir.X, b.halfX + Config.DiscRadius, Vector3.xAxis },
					{ oz, dir.Z, b.halfZ + Config.DiscRadius, Vector3.zAxis },
				} :: { any }
			do
				local o, d, h = axis[1], axis[2], axis[3]
				if math.abs(d) < 1e-9 then
					if math.abs(o) >= h then
						last = -math.huge
					end
				else
					local near = (-math.sign(d) * h - o) / d
					if near > first then
						first, n = near, axis[4] * -math.sign(d)
					end
					last = math.min(last, (math.sign(d) * h - o) / d)
				end
			end
			if first <= last and first >= 0 and first < best then
				best, normal = first, n
			end
		end
		return if normal then best else nil, normal
	end
	local boxes = {}
	for _, b in blocks do
		table.insert(boxes, { cframe = CFrame.new(b.x, 5, b.z), half = Vector3.new(b.halfX, 5, b.halfZ), round = false })
	end
	local grid = NavGrid.build(halfX, halfZ, boxes)
	local function place(p: Vector3): Vector3
		return CENTER + Vector3.new(p.X, 3, p.Z)
	end
	return castWall,
		{
			canWalk = function(from: Vector3, to: Vector3): boolean
				local a, b = from - CENTER, to - CENTER
				return NavGrid.canWalk(grid, a.X, a.Z, b.X, b.Z)
			end,
			route = function(from: Vector3, to: Vector3): { Vector3 }?
				local a, b = from - CENTER, to - CENTER
				local path = NavGrid.route(grid, a.X, a.Z, b.X, b.Z)
				if path then
					for i, p in path do
						path[i] = place(p)
					end
				end
				return path
			end,
			spot = function(around: Vector3, least: number, most: number, rng: Random): Vector3?
				local a = around - CENTER
				local p = NavGrid.spot(grid, a.X, a.Z, least, most, rng)
				return if p then place(p) else nil
			end,
		}
end

local HALF_X, HALF_Z = Config.ArenaWidth / 2, Config.ArenaLength / 2
local _, openWays = room(HALF_X, HALF_Z, {})

local function snapshot(): any
	return {
		now = 100,
		myPos = ME,
		hasDisc = true,
		enemyPos = ENEMY,
		enemyVelocity = Vector3.zero,
		castWall = open,
		ways = openWays,
	}
end

local function threatAt(distance: number, id: number): any
	return {
		slot = 1,
		attackId = id,
		pos = ME - Vector3.new(0, 0, distance),
		dir = Vector3.new(0, 0, 1),
		speed = Config.DiscSpeed,
	}
end

-- Lets a disc fly at a standing bot. Returns the distance at which it pressed (or nil) and the dash.
local function flyBy(memory: any, level: any, rng: Random, id: number, start: number): (number?, Vector3?)
	local s = snapshot()
	local distance = start
	while distance > Config.HitRadius do
		local parry, dash = BotBrain.react(memory, s, threatAt(distance, id), level, rng)
		if parry or dash then
			return if parry then distance else nil, dash
		end
		s.now += 1 / 60
		distance -= Config.DiscSpeed / 60
	end
	return nil, nil
end

local function angleBetween(a: Vector3, b: Vector3): number
	return math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
end

-- Throws once the delay is over; returns the aim used.
local function throwOnce(s: any, level: any, rng: Random): (Vector3?, boolean)
	local memory = BotBrain.newMemory()
	BotBrain.think(memory, s, level, rng)
	s.now += level.throwDelay * 2
	local _, aim, throw = BotBrain.think(memory, s, level, rng)
	return aim, throw
end

local function flatUnit(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z).Unit
end

-- Angle between two directions seen from above.
local function turnBetween(a: Vector3, b: Vector3): number
	return angleBetween(flatUnit(a), flatUnit(b))
end

-- Difficulty input
check("difficulty default", BotBrain.sanitizeDifficulty(nil) == 1)
check("difficulty is clamped", BotBrain.sanitizeDifficulty(99) == 3 and BotBrain.sanitizeDifficulty(-4) == 1)
check("difficulty NaN", BotBrain.sanitizeDifficulty(0 / 0) == 1)

-- Aim error stays within the level's limit and uses the range on both sides
for difficulty = 1, 3 do
	local level = BotBrain.level(difficulty)
	local straight = table.clone(level :: any)
	straight.bankChance = 0
	local rng = Random.new(10 + difficulty)
	local want = flatUnit(ENEMY - ME)
	local worst, left, right, thrown = 0, 0, 0, 0
	for _ = 1, 300 do
		local aim, throw = throwOnce(snapshot(), straight, rng)
		if aim and throw then
			thrown += 1
			worst = math.max(worst, turnBetween(aim, want))
			if want:Cross(aim).Y > 0 then
				left += 1
			else
				right += 1
			end
		end
	end
	check(`level {difficulty} throws after the delay`, thrown == 300, thrown)
	check(`level {difficulty} aim error limit`, worst <= level.aimError + 0.05, worst)
	check(`level {difficulty} aim error is used`, worst > level.aimError * 0.8 and left > 90 and right > 90, worst)
end

-- Throw timing and the disc
do
	local level = BotBrain.level(1)
	local rng = Random.new(3)
	local s = snapshot()
	local memory = BotBrain.newMemory()
	local early = false
	local start = s.now
	while s.now < start + level.throwDelay - 0.01 do
		local _, _, throw = BotBrain.think(memory, s, level, rng)
		early = early or throw
		s.now += 0.05
	end
	check("no throw before throwDelay", not early)

	s = snapshot()
	s.hasDisc = false
	memory = BotBrain.newMemory()
	local threw = false
	for _ = 1, 200 do
		local _, _, throw = BotBrain.think(memory, s, level, rng)
		threw = threw or throw
		s.now += 0.1
	end
	check("no throw without the disc", not threw)

	s = snapshot()
	s.enemyPos = nil
	local aim, throw = throwOnce(s, level, rng)
	check("no throw without an enemy", aim == nil and not throw)
end

-- Bank shots
do
	local cast = room(HALF_X, HALF_Z, {})
	local s = snapshot()
	s.castWall = cast
	local rng = Random.new(9)
	local found, reached = 0, 0
	for _ = 1, 60 do
		local first = BotBrain.findBank(s, ENEMY, rng)
		if first then
			found += 1
			local pos, dir, left, closest, bounces = ME, first, 100, math.huge, 0
			while left > 0 and bounces <= 2 do
				local distance, normal = cast(pos, dir, left)
				local length = distance or left
				local along = math.clamp((ENEMY - pos):Dot(dir), 0, length)
				if bounces > 0 then
					closest = math.min(closest, (ENEMY - pos - dir * along).Magnitude)
				end
				if not normal then
					break
				end
				pos += dir * (length - 0.05)
				left -= length
				dir -= 2 * dir:Dot(normal) * normal
				bounces += 1
			end
			reached += if closest < Config.HitRadius then 1 else 0
		end
	end
	check("a throw off a wall is found", found > 15, found)
	check("and reaches the enemy", reached == found, `{reached} of {found}`)

	local want = flatUnit(ENEMY - ME)
	local function countBanks(difficulty: number): number
		local level = BotBrain.level(difficulty)
		local rng = Random.new(50)
		local banks = 0
		for _ = 1, 200 do
			local snap = snapshot()
			snap.castWall = cast
			local aim = throwOnce(snap, level, rng)
			if aim and turnBetween(aim, want) > level.aimError + 1 then
				banks += 1
			end
		end
		return banks
	end
	check("level 1 only throws straight", countBanks(1) == 0)
	local two, three = countBanks(2), countBanks(3)
	check("levels 2 and 3 sometimes bank", two > 5 and two < 100 and three > 20 and three < 140, two .. ", " .. three)

	-- Straight line blocked: level 3 throws off a wall, level 1 waits, and throws anyway only at an enemy close by.
	local cover = { { x = 5, z = 0, halfX = 7, halfZ = 1 } }
	local blocked, ways = room(HALF_X, HALF_Z, cover)
	local banks, straight = 0, 0
	local rng3 = Random.new(1)
	for _ = 1, 40 do
		local snap = snapshot()
		snap.castWall, snap.ways = blocked, ways
		local aim, throw = throwOnce(snap, BotBrain.level(3), rng3)
		if throw and aim then
			if turnBetween(aim, want) > 8 then
				banks += 1
			else
				straight += 1
			end
		end
	end
	check("level 3 throws around cover", banks > 10 and straight == 0, `{banks}, {straight}`)

	local function late(enemyPos: Vector3): (boolean, boolean)
		local snap = snapshot()
		snap.castWall, snap.ways, snap.enemyPos = blocked, ways, enemyPos
		snap.myPos = CENTER + Vector3.new(5, 3, 12)
		local level = BotBrain.level(1)
		local memory = BotBrain.newMemory()
		local rng1 = Random.new(1)
		BotBrain.think(memory, snap, level, rng1)
		snap.now = (memory.throwAt :: number) + 0.1
		local _, _, soon = BotBrain.think(memory, snap, level, rng1)
		snap.now += 2
		local _, _, after = BotBrain.think(memory, snap, level, rng1)
		return soon, after
	end
	local soon, after = late(CENTER + Vector3.new(5, 3, -12))
	check("level 1 waits for a free line, but not forever", not soon and after)
	soon, after = late(CENTER + Vector3.new(5, 3, -38))
	check("nobody throws at a wall for an enemy far away", not soon and not after)

	local far = snapshot()
	far.enemyPos = ME - Vector3.new(0, 0, 120)
	local _, throw = throwOnce(far, BotBrain.level(3), Random.new(2))
	check("nobody throws across a whole map", not throw)
end

-- Parry: chance, one roll per attack, timing
for difficulty = 1, 3 do
	local level = BotBrain.level(difficulty)
	local rng = Random.new(70 + difficulty)
	local memory = BotBrain.newMemory()
	local pressed, tooSoon, tooLate = 0, false, false
	local rounds = 1000
	for id = 1, rounds do
		local at = flyBy(memory, level, rng, id, 60)
		if at then
			pressed += 1
			tooSoon = tooSoon or (at - Config.ParryRadius) / Config.DiscSpeed > Config.ParryWindow
			tooLate = tooLate or at <= Config.HitRadius
		end
	end
	check(`level {difficulty} parry chance`, math.abs(pressed / rounds - level.parryChance) < 0.05, pressed / rounds)
	check(`level {difficulty} presses inside the window`, not tooSoon and not tooLate)
end

do
	-- The same attack keeps coming: a "no" must never turn into a press later.
	local level = table.clone(BotBrain.level(2) :: any)
	level.dodgeChance = 0
	local rng = Random.new(5)
	local changed, twice = false, false
	for _ = 1, 200 do
		local memory = BotBrain.newMemory()
		local first = flyBy(memory, level, rng, 1, 60)
		for _ = 1, 5 do
			if flyBy(memory, level, rng, 1, 60) then
				changed = changed or first == nil
				twice = twice or first ~= nil
			end
		end
	end
	check("rolled once per attack", not changed)
	check("pressed once per attack", not twice)

	level.parryChance = 1
	local memory = BotBrain.newMemory()
	local first = flyBy(memory, level, rng, 1, 60)
	local again = flyBy(memory, level, rng, 2, 60)
	check("a disc parried back is a new attack", first ~= nil and again ~= nil)

	-- Thrown from too close: nobody presses faster than the reaction time.
	local close = Config.HitRadius + Config.DiscSpeed * level.reaction * 0.8
	check("reaction time holds", flyBy(BotBrain.newMemory(), level, rng, 1, close) == nil)
end

-- Threat detection
do
	local s = snapshot()
	local threat = threatAt(40, 1)
	check("incoming disc is seen", BotBrain.timeToReach(s, threat) ~= nil)
	threat.dir = Vector3.new(0, 0, -1)
	check("leaving disc is ignored", BotBrain.timeToReach(s, threat) == nil)
	threat = threatAt(40, 1)
	threat.pos += Vector3.new(10, 0, 0)
	check("disc passing by is ignored", BotBrain.timeToReach(s, threat) == nil)
	s.castWall = function()
		return 5
	end
	check("disc behind a wall is ignored", BotBrain.timeToReach(s, threatAt(40, 1)) == nil)
end

-- Dodging: only after deciding not to parry, sideways, and into free space
do
	local level = table.clone(BotBrain.level(3) :: any)
	level.parryChance = 0
	level.dodgeChance = 1
	local parry, dash = flyBy(BotBrain.newMemory(), level, Random.new(1), 1, 60)
	check("dodges sideways", parry == nil and dash ~= nil and math.abs(dash.Z) < 1e-6, dash)
	level.parryChance = 1
	local _, noDash = flyBy(BotBrain.newMemory(), level, Random.new(1), 1, 60)
	check("no dash while parrying", noDash == nil)
end

-- The grid: walls, gaps, closed pockets, ways around
do
	local grid = NavGrid.build(40, 40, {
		{ cframe = CFrame.new(-6, 5, 0), half = Vector3.new(34, 5, 1), round = false }, -- a gap on the right
		{ cframe = CFrame.new(-30, 5, -30) * CFrame.Angles(0, math.rad(45), 0), half = Vector3.new(20, 5, 1), round = false },
		{ cframe = CFrame.new(20, 5, 20) * CFrame.Angles(0, 0, math.pi / 2), half = Vector3.new(5, 4, 4), round = true },
	})
	check("grid: open floor", NavGrid.isFree(grid, 10, -20) and NavGrid.isFree(grid, -20, 20))
	check("grid: a wall", not NavGrid.isFree(grid, 0, 0) and not NavGrid.isFree(grid, 20, 20))
	check("grid: outside", not NavGrid.isFree(grid, 41, 0) and not NavGrid.isFree(grid, 0, -41))
	check("grid: a closed pocket is no floor", not NavGrid.isFree(grid, -38, -38))
	check("grid: straight walk", NavGrid.canWalk(grid, 0, -20, 30, -20) and not NavGrid.canWalk(grid, 0, -10, 0, 10))
	local path = NavGrid.route(grid, -20, -10, -20, 10)
	local ok, last = path ~= nil, Vector3.new(-20, 0, -10)
	for _, p in path or {} do
		ok = ok and NavGrid.isFree(grid, p.X, p.Z) and (p - last).Magnitude < 7
		last = p
	end
	check("grid: a way around the wall", ok and path ~= nil and #path > 20 and (last - Vector3.new(-20, 0, 10)).Magnitude < 4)
	local split = NavGrid.build(20, 20, { { cframe = CFrame.new(0, 5, 0), half = Vector3.new(30, 5, 1), round = false } })
	check("grid: a wall across leaves one side", NavGrid.isFree(split, 0, 10) ~= NavGrid.isFree(split, 0, -10))
	local rng = Random.new(3)
	local fine = true
	for _ = 1, 200 do
		local p = NavGrid.spot(grid, 0, -20, 5, 15, rng)
		if p then
			local distance = (p - Vector3.new(0, 0, -20)).Magnitude
			fine = fine and NavGrid.isFree(grid, p.X, p.Z) and distance >= 4.9 and distance <= 15.1
		end
	end
	check("grid: random places", fine)
end

-- Decks and ramps: up only by the ramp, down anywhere
do
	local deck = { cframe = CFrame.new(0, 3, 10), half = Vector3.new(10, 3, 10), round = false }
	-- Comes up from z = -15 to the deck at z = 0
	local ramp = { cframe = CFrame.new(-6, 3, -7.5), half = Vector3.new(4, 3, 7.5), round = false, wedge = true }
	local over = { cframe = CFrame.new(6, 9, 10), half = Vector3.new(1, 3, 1), round = false } -- a wall on the deck
	local grid = NavGrid.build(40, 40, { over }, { deck, ramp })
	check("deck: heights", NavGrid.heightAt(grid, 2, 12) == 6 and NavGrid.heightAt(grid, 30, 0) == 0)
	local half = NavGrid.heightAt(grid, -6, -7)
	check("deck: the ramp rises", half > 2 and half < 4.5, half)
	check("deck: free on top, not beside it", NavGrid.isFree(grid, 2, 12) and not NavGrid.isFree(grid, 6, 10))
	check("deck: no way up its side", not NavGrid.canWalk(grid, 30, 10, 2, 10) and NavGrid.canWalk(grid, 2, 14, 30, 14))
	check("deck: up the ramp", NavGrid.canWalk(grid, -6, -30, -6, 12) and NavGrid.canWalk(grid, -6, 12, -6, -30))
	check("deck: somebody below it does not count as on it", not NavGrid.canWalk(grid, 2, 12, 2, 14, 0))
	local path = NavGrid.route(grid, 30, 14, 2, 14, 0, 6)
	local climbs, last = path ~= nil, 0
	for _, p in path or {} do
		climbs = climbs and p.Y - last <= 2.2
		last = p.Y
	end
	check("deck: the way up goes round to the ramp", climbs and last == 6 and path ~= nil and #path > 12, last)
	local back = NavGrid.route(grid, 2, 14, 30, 14, 6, 0)
	check("deck: the way down is short", back ~= nil and #back <= 8 and back[#back].Y == 0, back and #back)
	local shut = NavGrid.build(40, 40, {}, { deck })
	check("deck: one without a ramp is no floor", not NavGrid.isFree(shut, 2, 12) and NavGrid.isFree(shut, 30, 0))
end

-- Up and down: aims at a body on a deck, over cover off the ceiling, and sees discs from above
do
	local level = table.clone(BotBrain.level(3) :: any)
	level.aimError, level.bankChance = 0, 0
	local s = snapshot()
	s.enemyPos = ENEMY + Vector3.new(0, 6, 0)
	local aim = throwOnce(s, level, Random.new(1))
	local hand = ME + Config.Hand
	local closest = if aim then DiscMath.segmentBody(hand, hand + aim * 90, s.enemyPos, 1, 1) else 99
	check("aims up at a deck", aim ~= nil and aim.Y > 0.05 and closest < 0.1, aim)

	-- A wall across the whole room, open above, with a ceiling 20 above the floor
	local function under(from: Vector3, dir: Vector3, distance: number): (number?, Vector3?)
		local best, normal = distance, nil :: Vector3?
		local function plane(at: number, dirAt: number, n: Vector3, top: number)
			local t = if math.abs(dirAt) > 1e-6 then at / dirAt else -1
			if t >= 0 and t < best and (from + dir * t).Y <= top and dir:Dot(n) < 0 then
				best, normal = t, n
			end
		end
		plane(CENTER.Z + 1.5 - from.Z, dir.Z, Vector3.zAxis, 11)
		plane(CENTER.Z - 1.5 - from.Z, dir.Z, -Vector3.zAxis, 11)
		plane(18.8 - from.Y, dir.Y, -Vector3.yAxis, 99)
		plane(1.2 - from.Y, dir.Y, Vector3.yAxis, 99)
		return if normal then best else nil, normal
	end
	s = snapshot()
	s.castWall = under
	local rng = Random.new(4)
	local lobs, good = 0, true
	for _ = 1, 60 do
		local dir = BotBrain.findBank(s, ENEMY, rng)
		if dir then
			lobs += 1
			good = good and dir.Y > 0.2 and turnBetween(dir, ENEMY - ME) < 1
		end
	end
	check("throws over a wall off the ceiling", lobs > 5 and lobs < 45 and good, lobs)

	s = snapshot()
	local threat = threatAt(40, 1)
	local from = Vector3.new(0, 20, -20)
	threat.pos, threat.dir = ME + from, -from.Unit
	check("a disc from above is seen", BotBrain.timeToReach(s, threat) ~= nil)
	threat.pos, threat.dir = ME + from, Vector3.zAxis
	check("a disc high over the head is not", BotBrain.timeToReach(s, threat) == nil)
end

-- Walking in the open: keeps its distance, moves sideways, changes direction, stays inside
for difficulty = 1, 3 do
	local cast = room(50, 80, {})
	local _, ways = room(50, 80, {})
	local level = BotBrain.level(difficulty)
	local rng = Random.new(20 + difficulty)
	local memory = BotBrain.newMemory()
	local s = snapshot()
	s.castWall, s.ways = cast, ways
	s.myPos = CENTER + Vector3.new(8, 3, 60)
	local outside, tooFast, touching = false, false, 0
	local turns, lastSign, near, steps = 0, 0, 0, math.floor(90 / level.think)
	for i = 1, steps do
		s.enemyPos = CENTER + Vector3.new(20 * math.sin(s.now), 3, 25 * math.sin(s.now / 3))
		local move = BotBrain.think(memory, s, level, rng)
		tooFast = tooFast or move.Magnitude > level.moveSpeedMul + 1e-4
		s.myPos += move * Config.ArenaWalkSpeed * level.think
		s.now += level.think
		if math.sign(move.X) ~= 0 and math.sign(move.X) ~= lastSign then
			lastSign = math.sign(move.X)
			turns += 1
		end
		local offset = s.myPos - CENTER
		outside = outside or math.abs(offset.X) > 50 or math.abs(offset.Z) > 80
		local gap = (s.myPos - s.enemyPos).Magnitude
		touching += if gap < 6 then 1 else 0
		if i > steps / 6 and gap > 12 and gap < 65 then
			near += 1
		end
	end
	local label = `level {difficulty}`
	check(label .. " stays inside", not outside, s.myPos)
	check(label .. " keeps the speed limit", not tooFast)
	check(label .. " keeps its distance", near / steps > 0.6 and touching / steps < 0.1, `{near / steps}, {touching / steps}`)
	check(label .. " keeps turning", turns > 10, turns)
end

-- Around walls: every bot finds an enemy two rooms away and gets a free line to it. Sudden death: it comes closer.
for difficulty = 1, #(Config.BotLevels :: any) do
	local level = BotBrain.level(difficulty)
	local rng = Random.new(70 + difficulty)
	local cast, ways = room(50, 80, {
		{ x = -8, z = 25, halfX = 42, halfZ = 1 },
		{ x = 8, z = -25, halfX = 42, halfZ = 1 },
	})
	for _, sudden in { false, true } do
		local memory = BotBrain.newMemory()
		local s = snapshot()
		s.castWall, s.ways, s.sudden = cast, ways, sudden
		s.myPos = CENTER + Vector3.new(-30, 3, 70)
		s.enemyPos = CENTER + Vector3.new(20, 3, -60)
		local met, closest = 0, math.huge
		for _ = 1, math.floor(40 / level.think) do
			local move = BotBrain.think(memory, s, level, rng)
			-- Nobody walks through a wall, but a body slides along it.
			for _, step in { move * Vector3.xAxis, move * Vector3.zAxis } do
				step *= Config.ArenaWalkSpeed * level.think
				if step.Magnitude > 0.01 then
					local free = cast(s.myPos, step.Unit, step.Magnitude)
					s.myPos += if free then step.Unit * math.max(0, free - 0.05) else step
				end
			end
			s.now += level.think
			local delta = flatUnit(s.enemyPos - s.myPos)
			local gap = (s.enemyPos - s.myPos).Magnitude
			if gap < 62 and cast(s.myPos, delta, gap) == nil then
				met += 1
				closest = math.min(closest, gap)
			end
		end
		local label = `level {difficulty}{if sudden then " in sudden death" else ""}`
		check(label .. " walks around the walls", met > 5, `{met}, {s.myPos - CENTER}`)
		if sudden then
			check(label .. " comes close", closest < 30, closest)
		end
	end
	local widest = 0
	for _ = 1, 200 do
		local memory = BotBrain.newMemory()
		local s = snapshot()
		s.sudden = true
		BotBrain.think(memory, s, level, rng)
		widest = math.max(widest, math.abs(memory.aimOffset))
	end
	check(`sudden level {difficulty} aims better`, widest <= level.aimError * 0.36, widest)
end

return result
