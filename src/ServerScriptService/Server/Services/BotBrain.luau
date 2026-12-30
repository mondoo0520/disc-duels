--!strict
-- Bot decisions as plain functions: a snapshot, the bot's memory and a Random in, an intent out.
-- No instances and no clock, so ServerStorage.Tests.BotBrainTests can run it in Edit.
-- BotService builds the snapshot and sends the result to the simulation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

-- Distance a disc-sized sphere travels before it touches a wall, or nil when the way is free.
export type CastWall = (from: Vector3, dir: Vector3, distance: number) -> number?

export type Level = {
	think: number,
	reaction: number,
	aimError: number, -- degrees
	parryChance: number,
	throwDelay: number,
	moveSpeedMul: number,
	bankChance: number, -- throws off a side wall even though the straight line is free
	dodgeChance: number, -- dashes aside after deciding not to parry
	lead: number, -- 0..1, how much of the enemy's movement the aim may anticipate
}

export type Snapshot = {
	now: number, -- os.clock(), never the simulation time
	myPos: Vector3,
	center: Vector3, -- arena center
	homeSign: number, -- 1 when the bot's half is on the +Z side, else -1
	hasDisc: boolean,
	enemyPos: Vector3?, -- nearest enemy still in the round
	enemyVelocity: Vector3,
	castWall: CastWall,
	sudden: boolean?, -- sudden death: the bot leaves its half and looks for the hit
}

-- A flying disc that can hit the bot.
export type Threat = {
	slot: number, -- owner slot, tells discs apart
	attackId: number, -- grows with every throw and parry of this disc
	pos: Vector3,
	dir: Vector3,
	speed: number,
}

type Attack = { id: number, seenAt: number, parry: boolean, dodge: boolean, done: boolean }

export type Memory = {
	attacks: { [number]: Attack },
	goal: Vector3?,
	goalUntil: number,
	throwAt: number?, -- set while the disc is in the hand
	shot: number?, -- 0 straight, -1 or 1 off that side wall; kept until the disc has left
	aimOffset: number, -- degrees
	leadScale: number,
}

local RANGE_X = Config.ArenaWidth / 2 - 4
local MIN_DEPTH = 8 -- distance from the center line, inside the bot's own half
local MAX_DEPTH = Config.ArenaLength / 2 - 5
-- Depth change per walk: steps up out of cover with the disc in hand, falls back without it.
local ARMED_STEP = NumberRange.new(-12, 4)
local UNARMED_STEP = NumberRange.new(-6, 10)
local MIN_SIDESTEP = 6
local KEEP_DISTANCE = 26
local GOAL_REACHED = 2
local GOAL_TRIES = 8
-- Sudden death has to end: bots close in, look harder for a free line and aim better.
local HUNT_TRIES = 24
local HUNT_MARGIN = 14 -- studs beyond the bot and its enemy: from behind a cover wall the line is free
local HUNT_GAP = 8 -- never walks into the enemy
local HUNT_PATIENCE = 2.5 -- a blind throw costs more here than waiting for a free line
local SUDDEN_AIM = 0.35 -- share of the aim error
local SUDDEN_DELAY = 0.5 -- share of the wait before a throw
local SUDDEN_SPEED = 0.9 -- slow bots walk at least this fast

local DELAY_JITTER = 0.3 -- up to this share is added to throwDelay
local THROW_PATIENCE = 1 -- waits this long for a free line, then throws anyway
local THREAT_RADIUS = Config.HitRadius * 1.5
local PARRY_LEAD = math.min(0.21, Config.ParryWindow * 0.7) -- fixed: a wider window for people must not change the bots
local DODGE_LEAD = Config.DashTime * 1.5
local DASH_DISTANCE = Config.DashSpeed * Config.DashTime
local BANK_X = Config.ArenaWidth / 2 - Config.DiscRadius -- disc center when it touches a side wall

local BotBrain = {}

local levels: { Level } = Config.BotLevels :: any

-- Any input gives a valid difficulty; the default is the easiest.
function BotBrain.sanitizeDifficulty(value: any): number
	if type(value) ~= "number" or value ~= value then
		return 1
	end
	return math.clamp(math.floor(value), 1, #levels)
end

function BotBrain.level(difficulty: number): Level
	return levels[BotBrain.sanitizeDifficulty(difficulty)]
end

function BotBrain.newMemory(): Memory
	return {
		attacks = {},
		goal = nil,
		goalUntil = 0,
		throwAt = nil,
		shot = nil,
		aimOffset = 0,
		leadScale = 0,
	}
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDir(from: Vector3, to: Vector3): (Vector3?, number)
	local delta = flat(to - from)
	local distance = delta.Magnitude
	if distance < 0.05 then
		return nil, distance
	end
	return delta / distance, distance
end

local function isClear(s: Snapshot, from: Vector3, to: Vector3): boolean
	local dir, distance = flatDir(from, to)
	return dir == nil or s.castWall(from, dir, distance) == nil
end

function BotBrain.isInRange(s: Snapshot, pos: Vector3): boolean
	local depth = (pos.Z - s.center.Z) * s.homeSign
	local least = if s.sudden then -MAX_DEPTH else MIN_DEPTH
	return math.abs(pos.X - s.center.X) <= RANGE_X and depth >= least and depth <= MAX_DEPTH
end

-- Aim ---------------------------------------------------------------------------

-- The target mirrored behind a side wall: a throw at this point reaches the target after one bounce.
function BotBrain.mirror(center: Vector3, target: Vector3, side: number): Vector3
	local wallX = center.X + side * BANK_X
	return Vector3.new(2 * wallX - target.X, target.Y, target.Z)
end

local function isBankClear(s: Snapshot, target: Vector3, side: number): boolean
	local dir, distance = flatDir(s.myPos, BotBrain.mirror(s.center, target, side))
	if dir == nil or math.abs(dir.X) < 0.05 then
		return false
	end
	local firstLeg = (s.center.X + side * BANK_X - s.myPos.X) / dir.X
	if firstLeg <= 1 or firstLeg >= distance then
		return false
	end
	-- Both checks stay a little off the side wall itself.
	if s.castWall(s.myPos, dir, firstLeg - 0.5) ~= nil then
		return false
	end
	local bounce = s.myPos + dir * firstLeg - Vector3.new(side * 0.1, 0, 0)
	return isClear(s, bounce, target)
end

local function rollAim(memory: Memory, s: Snapshot, level: Level, rng: Random)
	local spread = level.aimError * (if s.sudden then SUDDEN_AIM else 1)
	memory.aimOffset = rng:NextNumber(-spread, spread)
	memory.leadScale = rng:NextNumber(0, 1) * level.lead
end

local function predictEnemy(memory: Memory, s: Snapshot, enemyPos: Vector3): Vector3
	local flightTime = flat(enemyPos - s.myPos).Magnitude / Config.DiscSpeed
	return enemyPos + flat(s.enemyVelocity) * (flightTime * memory.leadScale)
end

local function aimAt(memory: Memory, s: Snapshot, target: Vector3): Vector3?
	local side = memory.shot or 0
	local point = if side == 0 then target else BotBrain.mirror(s.center, target, side)
	local dir = flatDir(s.myPos, point)
	if dir == nil then
		return nil
	end
	return flat(CFrame.Angles(0, math.rad(memory.aimOffset), 0) * dir).Unit
end

-- 0 for a straight throw, a side for a bank shot, nil when no way is free.
local function chooseShot(s: Snapshot, target: Vector3, level: Level, rng: Random): number?
	local straight = isClear(s, s.myPos, target)
	if level.bankChance <= 0 or (straight and rng:NextNumber() >= level.bankChance) then
		return if straight then 0 else nil
	end
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	if isBankClear(s, target, side) then
		return side
	elseif isBankClear(s, target, -side) then
		return -side
	end
	return if straight then 0 else nil
end

-- Movement ------------------------------------------------------------------------

-- Mostly sideways walks inside the bot's half. With the disc in hand it prefers spots that see the enemy.
local function pickGoal(memory: Memory, s: Snapshot, rng: Random)
	local depth = (s.myPos.Z - s.center.Z) * s.homeSign
	local enemyPos = s.enemyPos
	local retreatDepth: number? = nil
	if enemyPos and flat(enemyPos - s.myPos).Magnitude < KEEP_DISTANCE then
		local enemyDepth = (enemyPos.Z - s.center.Z) * s.homeSign
		retreatDepth = if enemyDepth <= depth then MAX_DEPTH else MIN_DEPTH
	end
	local step = if s.hasDisc then ARMED_STEP else UNARMED_STEP
	local best: Vector3? = nil
	for _ = 1, GOAL_TRIES do
		local x = s.center.X + rng:NextNumber(-RANGE_X, RANGE_X)
		local wanted = retreatDepth or depth + rng:NextNumber(step.Min, step.Max)
		local z = s.center.Z + s.homeSign * math.clamp(wanted, MIN_DEPTH, MAX_DEPTH)
		local goal = Vector3.new(x, s.myPos.Y, z)
		if math.abs(x - s.myPos.X) < MIN_SIDESTEP or not isClear(s, s.myPos, goal) then
			continue
		end
		best = best or goal
		if not (s.hasDisc and enemyPos) or isClear(s, goal, enemyPos) then
			best = goal
			break
		end
	end
	memory.goal = best
	memory.goalUntil = s.now + rng:NextNumber(0.8, 2.2)
end

-- Sudden death: any spot of the arena that is free to walk to and sees the enemy. Without one it goes to the first
-- reachable spot and looks again from there, so no wall keeps it for long.
local function pickHunt(memory: Memory, s: Snapshot, enemyPos: Vector3, rng: Random)
	local low = math.max(math.min(s.myPos.Z, enemyPos.Z) - HUNT_MARGIN, s.center.Z - MAX_DEPTH)
	local high = math.min(math.max(s.myPos.Z, enemyPos.Z) + HUNT_MARGIN, s.center.Z + MAX_DEPTH)
	local best: Vector3? = nil
	for _ = 1, HUNT_TRIES do
		local goal = Vector3.new(s.center.X + rng:NextNumber(-RANGE_X, RANGE_X), s.myPos.Y, rng:NextNumber(low, high))
		if
			flat(goal - s.myPos).Magnitude < MIN_SIDESTEP
			or flat(goal - enemyPos).Magnitude < HUNT_GAP
			or not isClear(s, s.myPos, goal)
		then
			continue
		end
		best = best or goal
		if isClear(s, goal, enemyPos) then
			best = goal
			break
		end
	end
	memory.goal = best
	memory.goalUntil = s.now + rng:NextNumber(1.2, 2.5)
end

local function walk(memory: Memory, s: Snapshot, level: Level, rng: Random): Vector3
	local goal = memory.goal
	if goal == nil or s.now >= memory.goalUntil or flat(goal - s.myPos).Magnitude <= GOAL_REACHED then
		if s.sudden and s.enemyPos then
			pickHunt(memory, s, s.enemyPos, rng)
		else
			pickGoal(memory, s, rng)
		end
		goal = memory.goal
	end
	local dir = if goal then flatDir(s.myPos, goal) else nil
	local speed = if s.sudden then math.max(level.moveSpeedMul, SUDDEN_SPEED) else level.moveSpeedMul
	return if dir then dir * speed else Vector3.zero
end

-- Decisions -----------------------------------------------------------------------

-- Runs every `level.think` seconds. Returns move, aim (nil keeps the facing) and whether to throw.
function BotBrain.think(memory: Memory, s: Snapshot, level: Level, rng: Random): (Vector3, Vector3?, boolean)
	if not s.hasDisc then
		memory.throwAt = nil
		memory.shot = nil
	elseif memory.throwAt == nil then
		local delay = level.throwDelay * (if s.sudden then SUDDEN_DELAY else 1)
		memory.throwAt = s.now + delay * (1 + rng:NextNumber(0, DELAY_JITTER))
		rollAim(memory, s, level, rng)
	end

	local move = walk(memory, s, level, rng)
	local enemyPos = s.enemyPos
	if enemyPos == nil then
		return move, nil, false
	end
	local target = predictEnemy(memory, s, enemyPos)
	local throwAt = memory.throwAt
	if throwAt and s.now >= throwAt and memory.shot == nil then
		memory.shot = chooseShot(s, target, level, rng)
		if memory.shot == nil and s.now >= throwAt + (if s.sudden then HUNT_PATIENCE else THROW_PATIENCE) then
			memory.shot = 0
		end
	end
	local aim = aimAt(memory, s, target)
	return move, aim, aim ~= nil and memory.shot ~= nil
end

-- Seconds until the disc is close enough to parry, or nil when its straight path misses the bot
-- or meets a wall first.
function BotBrain.timeToReach(s: Snapshot, threat: Threat): number?
	local offset = flat(s.myPos - threat.pos)
	local along = offset:Dot(threat.dir)
	if along <= 0 or threat.speed <= 0 or (offset - threat.dir * along).Magnitude > THREAT_RADIUS then
		return nil
	end
	local beforeHit = along - Config.HitRadius
	if beforeHit > 0 and s.castWall(threat.pos, threat.dir, beforeHit) ~= nil then
		return nil
	end
	return math.max(0, along - Config.ParryRadius) / threat.speed
end

-- Sideways out of the disc's path, away from its line first. nil when neither side has room.
local function pickDodge(s: Snapshot, threat: Threat): Vector3?
	local side = Vector3.new(-threat.dir.Z, 0, threat.dir.X)
	if side:Dot(s.myPos - threat.pos) < 0 then
		side = -side
	end
	for _, dir in { side, -side } do
		local goal = s.myPos + dir * DASH_DISTANCE
		if BotBrain.isInRange(s, goal) and isClear(s, s.myPos, goal) then
			return dir
		end
	end
	return nil
end

-- Runs every frame for every threat, so the press is not rounded to the think interval.
-- Parry or not is rolled once per attack; a disc that was parried again is a new attack.
-- Returns whether to press parry, and the direction of a dodge dash.
function BotBrain.react(
	memory: Memory,
	s: Snapshot,
	threat: Threat,
	level: Level,
	rng: Random
): (boolean, Vector3?)
	local attack = memory.attacks[threat.slot]
	local isNew = attack == nil or attack.id ~= threat.attackId
	if not isNew and attack.done then
		return false, nil
	end
	local reach = BotBrain.timeToReach(s, threat)
	if reach == nil then
		return false, nil
	end
	if isNew then
		local parry = rng:NextNumber() < level.parryChance
		local dodge = not parry and rng:NextNumber() < level.dodgeChance
		attack = {
			id = threat.attackId,
			seenAt = s.now,
			parry = parry,
			dodge = dodge,
			done = not parry and not dodge,
		}
		memory.attacks[threat.slot] = attack
		if parry and memory.shot == nil then
			rollAim(memory, s, level, rng) -- the parried disc leaves along the current aim
		end
	end
	if attack.done or s.now < attack.seenAt + level.reaction then
		return false, nil
	end
	if reach > (if attack.parry then PARRY_LEAD else DODGE_LEAD) then
		return false, nil
	end
	attack.done = true
	if attack.parry then
		return true, nil
	end
	local dodgeDir = pickDodge(s, threat)
	if dodgeDir then
		memory.goal = s.myPos + dodgeDir * DASH_DISTANCE
		memory.goalUntil = s.now + Config.DashTime * 2
	end
	return false, dodgeDir
end

return BotBrain
