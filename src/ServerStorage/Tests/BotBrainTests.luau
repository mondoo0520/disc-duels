--!strict
-- Logic tests for Services.BotBrain. Running this source returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.BotBrainTests.Source)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Edit mode caches required modules, so both are loaded fresh (same way as RulesTests).
local Config = require(ReplicatedStorage.Shared.Config:Clone()) :: typeof(require(ReplicatedStorage.Shared.Config))
local source = ServerScriptService.Server.Services.BotBrain
local chunk = assert((loadstring :: any)(source.Source, "BotBrain"))
local env = setmetatable({
	require = function()
		return Config
	end,
}, { __index = (getfenv :: any)() })
local BotBrain = (setfenv :: any)(chunk, env)() :: typeof(require(source))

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

local function open(): number?
	return nil
end

local function snapshot(): any
	return {
		now = 100,
		myPos = ME,
		center = CENTER,
		homeSign = 1,
		hasDisc = true,
		enemyPos = ENEMY,
		enemyVelocity = Vector3.zero,
		castWall = open,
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
			worst = math.max(worst, angleBetween(aim, want))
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
	local wall = Config.ArenaWidth / 2 - Config.DiscRadius
	local hits = true
	for _, side in { -1, 1 } do
		local dir = flatUnit(BotBrain.mirror(CENTER, ENEMY, side) - ME)
		local leg = (CENTER.X + side * wall - ME.X) / dir.X
		local bounce = ME + dir * leg
		local after = Vector3.new(-dir.X, 0, dir.Z)
		hits = hits and (flatUnit(ENEMY - bounce) - after).Magnitude < 1e-3
	end
	check("mirrored aim reaches the enemy after one bounce", hits)

	local want = flatUnit(ENEMY - ME)
	local function countBanks(difficulty: number): number
		local level = BotBrain.level(difficulty)
		local rng = Random.new(50)
		local banks = 0
		for _ = 1, 200 do
			local aim = throwOnce(snapshot(), level, rng)
			if aim and angleBetween(aim, want) > level.aimError + 1 then
				banks += 1
			end
		end
		return banks
	end
	check("level 1 only throws straight", countBanks(1) == 0)
	local two, three = countBanks(2), countBanks(3)
	check("levels 2 and 3 sometimes bank", two > 20 and two < 100 and three > 40 and three < 140, two .. ", " .. three)

	-- Straight line blocked: level 3 banks at once, level 1 waits and then throws anyway.
	local function straightBlocked(_: Vector3, dir: Vector3): number?
		return if angleBetween(dir, want) < 8 then 10 else nil
	end
	local s = snapshot()
	s.castWall = straightBlocked
	local aim, throw = throwOnce(s, BotBrain.level(3), Random.new(1))
	check("level 3 banks around cover", throw and aim ~= nil and angleBetween(aim, want) > 8)

	s = snapshot()
	s.castWall = straightBlocked
	local level = BotBrain.level(1)
	local memory = BotBrain.newMemory()
	local rng = Random.new(1)
	BotBrain.think(memory, s, level, rng)
	s.now = (memory.throwAt :: number) + 0.1
	local _, _, soon = BotBrain.think(memory, s, level, rng)
	s.now += 2
	local _, _, late = BotBrain.think(memory, s, level, rng)
	check("level 1 waits for a free line, but not forever", not soon and late)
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

-- Walking: stays in its own half on both sides of the arena, moves sideways, changes direction
for _, homeSign in { 1, -1 } do
	for difficulty = 1, 3 do
		local level = BotBrain.level(difficulty)
		local rng = Random.new(20 + difficulty)
		local memory = BotBrain.newMemory()
		local s = snapshot()
		s.homeSign = homeSign
		s.myPos = CENTER + Vector3.new(8, 3, 34 * homeSign)
		local outside, tooFast = false, false
		local sideways, forward, turns, lastSign = 0, 0, 0, 0
		for _ = 1, math.floor(90 / level.think) do
			-- The enemy wanders, sometimes right next to the bot
			s.enemyPos = CENTER + Vector3.new(20 * math.sin(s.now), 3, 25 * homeSign * math.sin(s.now / 3))
			local move = BotBrain.think(memory, s, level, rng)
			tooFast = tooFast or move.Magnitude > level.moveSpeedMul + 1e-4
			s.myPos += move * Config.ArenaWalkSpeed * level.think
			s.now += level.think
			sideways += math.abs(move.X)
			forward += math.abs(move.Z)
			if math.sign(move.X) ~= 0 and math.sign(move.X) ~= lastSign then
				lastSign = math.sign(move.X)
				turns += 1
			end
			local x = math.abs(s.myPos.X - CENTER.X)
			local depth = (s.myPos.Z - CENTER.Z) * homeSign
			outside = outside or x > Config.ArenaWidth / 2 - 2 or depth > Config.ArenaLength / 2 - 2 or depth < 4
		end
		local label = `side {homeSign} level {difficulty}`
		check(label .. " stays in its half", not outside, s.myPos)
		check(label .. " keeps the speed limit", not tooFast)
		check(label .. " moves sideways and turns", sideways > forward and turns > 10, turns)
	end
end

-- Sudden death: bots leave their half, come close and see the enemy; they never leave the arena.
for difficulty = 1, #(Config.BotLevels :: any) do
	local level = BotBrain.level(difficulty)
	local rng = Random.new(70 + difficulty)
	for _, homeSign in { 1, -1 } do
		local memory = BotBrain.newMemory()
		local s = snapshot()
		s.sudden = true
		s.homeSign = homeSign
		s.myPos = CENTER + Vector3.new(8, 3, 34 * homeSign)
		s.enemyPos = CENTER + Vector3.new(-6, 3, -20 * homeSign)
		local outside = false
		for _ = 1, math.floor(10 / level.think) do
			local move = BotBrain.think(memory, s, level, rng)
			s.myPos += move * Config.ArenaWalkSpeed * level.think
			s.now += level.think
			local offset = s.myPos - CENTER
			outside = outside or math.abs(offset.X) > Config.ArenaWidth / 2 - 2 or math.abs(offset.Z) > Config.ArenaLength / 2 - 2
		end
		local gap = math.abs(s.myPos.Z - s.enemyPos.Z)
		check(`sudden side {homeSign} level {difficulty} closes in`, gap < 24, gap)
		check(`sudden side {homeSign} level {difficulty} stays inside`, not outside, s.myPos)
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
