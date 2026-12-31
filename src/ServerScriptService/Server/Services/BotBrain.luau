--!strict
-- Bot decisions as plain functions: a snapshot, the bot's memory and a Random in, an intent out.
-- No instances and no clock, so ServerStorage.Tests.BotBrainTests can run it in Edit.
-- BotService builds the snapshot and sends the result to the simulation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DiscMath = require(ReplicatedStorage.Simulation.DiscMath)

-- Distance a disc-sized sphere travels before it touches something solid and the normal there, or nil when the way is
-- free.
export type CastWall = (from: Vector3, dir: Vector3, distance: number) -> (number?, Vector3?)
-- Walking ways of the arena. BotService makes them from NavGrid. Places are where the root of a standing body would be.
export type Ways = {
	canWalk: (from: Vector3, to: Vector3) -> boolean, -- straight, past walls and furniture
	route: (from: Vector3, to: Vector3) -> { Vector3 }?,
	spot: (around: Vector3, least: number, most: number, rng: Random) -> Vector3?, -- a random free place
}

export type Level = {
	think: number,
	reaction: number,
	aimError: number, -- degrees
	parryChance: number,
	throwDelay: number,
	moveSpeedMul: number,
	bankChance: number, -- throws off a wall even though the straight line is free
	dodgeChance: number, -- dashes aside after deciding not to parry
	lead: number, -- 0..1, how much of the enemy's movement the aim may anticipate
}

export type Snapshot = {
	now: number, -- os.clock(), never the simulation time
	myPos: Vector3,
	hasDisc: boolean,
	enemyPos: Vector3?, -- nearest enemy still in the round, as if it stood on the ground: a jump does not lift the aim
	enemyVelocity: Vector3,
	castWall: CastWall,
	ways: Ways,
	sudden: boolean?, -- sudden death: the bot comes closer and looks harder for the hit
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
	path: { Vector3 }?, -- places still to walk to, the last one is the goal
	pathAt: number,
	goalUntil: number,
	fighting: boolean, -- the path was picked with the enemy in sight
	slowSince: number, -- since when the bot has hardly moved, 0 while it does
	lastPos: Vector3?,
	throwAt: number?, -- set while the disc is in the hand
	shot: Vector3?, -- direction of a throw off a wall, zero for a straight one; kept until the disc has left
	aimOffset: number, -- degrees
	leadScale: number,
}

-- Fight: the enemy is in sight and close enough. Else the bot walks up on a way around the walls.
local FIGHT_RANGE = 62
local NEAR, FAR = 22, 46 -- distance it likes to keep
local SUDDEN_NEAR, SUDDEN_FAR = 12, 28
local FIGHT_TRIES = 10
local BACK_OFF = 12 -- never walks into the enemy
local GOAL_REACHED = 2.5
local HIGH_GROUND = 2.5 -- a place this far above the enemy is a better one
local LOOK_AHEAD = 6 -- places of the path checked for a shortcut
local STUCK_AFTER, STUCK_SPEED = 0.7, 3 -- seconds, studs per second
-- Sudden death has to end: bots close in, look harder for a free line and aim better.
local SUDDEN_AIM = 0.35 -- share of the aim error
local SUDDEN_DELAY = 0.5 -- share of the wait before a throw
local SUDDEN_SPEED = 0.9 -- slow bots walk at least this fast

local DELAY_JITTER = 0.3 -- up to this share is added to throwDelay
local THROW_RANGE = 80 -- beyond this a throw is a waste
local THROW_PATIENCE = 1 -- waits this long for a free line, then throws anyway at an enemy this close
local BLIND_RANGE = 32
local BANK_TRIES = 12 -- directions tried for a throw off a wall
local BANK_ANGLES = NumberRange.new(10, 80) -- degrees off the straight line
local BANK_REACH = 100 -- studs of flight, both legs together
local BANK_WIDTH = Config.HitRadius * 0.6
local LOB_CHANCE = 0.35 -- tries a throw over the walls, off the ceiling, before the ones off a wall
local LOB_REACH = 60 -- studs up to look for a ceiling
local AIM_POINT = Vector3.new(0, 0.8, 0) -- aims a little above the root: low jumps do not clear the disc
local THREAT_RADIUS = Config.HitRadius * 1.5
local PARRY_LEAD = math.min(0.21, Config.ParryWindow * 0.7) -- fixed: a wider window for people must not change the bots
local DODGE_LEAD = Config.DashTime * 1.5
local DASH_DISTANCE = Config.DashSpeed * Config.DashTime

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
		path = nil,
		pathAt = 1,
		goalUntil = 0,
		fighting = false,
		slowSince = 0,
		lastPos = nil,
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
	local delta = to - from
	local distance = delta.Magnitude
	return distance < 0.05 or s.castWall(from, delta / distance, distance) == nil
end

-- Aim ---------------------------------------------------------------------------

-- Whether a disc thrown this way reaches the target after one or two bounces.
local function reaches(s: Snapshot, first: Vector3, target: Vector3): boolean
	local pos, dir, left = s.myPos + Config.Hand, first, BANK_REACH
	for leg = 1, 3 do
		local distance, normal = s.castWall(pos, dir, left)
		local length = distance or left
		if leg > 1 and DiscMath.segmentBody(pos, pos + dir * length, target) <= BANK_WIDTH then
			return true
		end
		if distance == nil or normal == nil or length < 1 then
			return false
		end
		left -= length
		if left <= 0 then
			return false
		end
		pos += dir * (length - 0.05)
		dir = DiscMath.reflect(dir, normal)
	end
	return false
end

-- Up to the ceiling and down on the target, over whatever is in between. nil without a ceiling or a way.
local function findLob(s: Snapshot, target: Vector3): Vector3?
	local from = s.myPos + Config.Hand
	local up = s.castWall(from, Vector3.yAxis, LOB_REACH)
	if up == nil or up < 1 then
		return nil
	end
	local mirrored = Vector3.new(target.X, 2 * (from.Y + up) - target.Y, target.Z)
	local dir = DiscMath.sanitizeAim((mirrored - from).Unit, Vector3.zAxis)
	return if reaches(s, dir, target) then dir else nil
end

-- A direction that reaches the target after one or two bounces, nil when none of the tries does.
function BotBrain.findBank(s: Snapshot, target: Vector3, rng: Random): Vector3?
	local straight, distance = flatDir(s.myPos, target)
	if straight == nil then
		return nil
	end
	local lob = if rng:NextNumber() < LOB_CHANCE then findLob(s, target) else nil
	if lob then
		return lob
	end
	local climb = target.Y - (s.myPos + Config.Hand).Y
	for try = 1, BANK_TRIES do
		local degrees = rng:NextNumber(BANK_ANGLES.Min, BANK_ANGLES.Max) * (if try % 2 == 0 then 1 else -1)
		local level = CFrame.Angles(0, math.rad(degrees), 0) * straight
		-- Off a wall beside the line the way is this much longer; it climbs all along.
		local first = (level * (distance / math.cos(math.rad(degrees))) + Vector3.yAxis * climb).Unit
		if reaches(s, first, target) then
			return first
		end
	end
	return nil
end

local function rollAim(memory: Memory, s: Snapshot, level: Level, rng: Random)
	local spread = level.aimError * (if s.sudden then SUDDEN_AIM else 1)
	memory.aimOffset = rng:NextNumber(-spread, spread)
	memory.leadScale = rng:NextNumber(0, 1) * level.lead
end

local function predictEnemy(memory: Memory, s: Snapshot, enemyPos: Vector3): Vector3
	local flightTime = (enemyPos - s.myPos).Magnitude / Config.DiscSpeed
	return enemyPos + flat(s.enemyVelocity) * (flightTime * memory.leadScale)
end

local function aimAt(memory: Memory, s: Snapshot, target: Vector3): Vector3?
	local dir = memory.shot
	if dir == nil or dir == Vector3.zero then
		if flatDir(s.myPos, target) == nil then
			return nil
		end
		dir = (target - (s.myPos + Config.Hand)).Unit
	end
	return CFrame.Angles(0, math.rad(memory.aimOffset), 0) * dir
end

-- Zero for a straight throw, a direction for one with a bounce, nil when no way is free.
local function chooseShot(s: Snapshot, target: Vector3, level: Level, rng: Random): Vector3?
	local distance = (target - s.myPos).Magnitude
	if distance > THROW_RANGE then
		return nil
	end
	local straight = isClear(s, s.myPos + Config.Hand, target)
	if level.bankChance <= 0 or (straight and rng:NextNumber() >= level.bankChance) then
		return if straight then Vector3.zero else nil
	end
	return BotBrain.findBank(s, target, rng) or (if straight then Vector3.zero else nil)
end

-- Movement ------------------------------------------------------------------------

local function setGoal(memory: Memory, s: Snapshot, path: { Vector3 }?, seconds: number, fighting: boolean)
	memory.path = path
	memory.pathAt = 1
	memory.goalUntil = s.now + seconds
	memory.fighting = fighting
	memory.slowSince = 0
end

-- The enemy is in sight: sidesteps at a good distance. With the disc in hand it keeps the line, without it looks for cover.
local function pickFight(memory: Memory, s: Snapshot, enemyPos: Vector3, rng: Random)
	local near, far = if s.sudden then SUDDEN_NEAR else NEAR, if s.sudden then SUDDEN_FAR else FAR
	local toEnemy = flatDir(s.myPos, enemyPos) or Vector3.zAxis
	local best: Vector3?, bestScore = nil, -math.huge
	for _ = 1, FIGHT_TRIES do
		local goal = s.ways.spot(s.myPos, 6, 18, rng)
		if goal == nil or not s.ways.canWalk(s.myPos, goal) then
			continue
		end
		local distance = flat(enemyPos - goal).Magnitude
		if distance < BACK_OFF then
			continue
		end
		local dir = flatDir(s.myPos, goal) or Vector3.zAxis
		local sees = isClear(s, goal, enemyPos)
		local score = rng:NextNumber(0, 0.8) - math.max(0, near - distance, distance - far) * 0.12
		score += if math.abs(dir:Dot(toEnemy)) < 0.6 then 1 else 0
		score += if goal.Y - enemyPos.Y >= HIGH_GROUND then 0.6 else 0
		if s.hasDisc or s.sudden then
			score += if sees then 2 else 0
		else
			score += if sees then 0 else 1.2
		end
		if score > bestScore then
			best, bestScore = goal, score
		end
	end
	setGoal(memory, s, if best then { best } else nil, rng:NextNumber(0.8, 2), true)
end

-- The enemy is out of sight: a way to a place near it, one that sees it if a few tries find one. Every bot of a team
-- draws its own place, so they come from different sides.
local function pickHunt(memory: Memory, s: Snapshot, enemyPos: Vector3, rng: Random)
	local least, most = if s.sudden then SUDDEN_NEAR else NEAR * 0.7, if s.sudden then SUDDEN_FAR else FAR
	local goal: Vector3? = nil
	for _ = 1, 5 do
		local spot = s.ways.spot(enemyPos, least, most, rng)
		if spot then
			goal = goal or spot
			if isClear(s, spot, enemyPos) then
				goal = spot
				break
			end
		end
	end
	setGoal(memory, s, s.ways.route(s.myPos, goal or enemyPos), rng:NextNumber(2.5, 4), false)
end

local function stepAside(memory: Memory, s: Snapshot, rng: Random)
	local spot: Vector3? = nil
	for _ = 1, 4 do
		spot = s.ways.spot(s.myPos, 4, 9, rng) or spot
		if spot and s.ways.canWalk(s.myPos, spot) then
			break
		end
	end
	setGoal(memory, s, if spot then { spot } else nil, 0.7, memory.fighting)
end

local function isStuck(memory: Memory, s: Snapshot, level: Level): boolean
	local last = memory.lastPos
	memory.lastPos = s.myPos
	if last == nil or memory.path == nil or flat(s.myPos - last).Magnitude > STUCK_SPEED * level.think then
		memory.slowSince = 0
		return false
	end
	if memory.slowSince == 0 then
		memory.slowSince = s.now
	end
	return s.now - memory.slowSince >= STUCK_AFTER
end

local function walk(memory: Memory, s: Snapshot, level: Level, sees: boolean, rng: Random): Vector3
	local enemyPos = s.enemyPos
	if enemyPos == nil then
		return Vector3.zero
	end
	local fights = sees and flat(enemyPos - s.myPos).Magnitude <= FIGHT_RANGE
	local path = memory.path
	local done = path == nil or flat(path[#path] - s.myPos).Magnitude <= GOAL_REACHED
	if isStuck(memory, s, level) then
		stepAside(memory, s, rng)
	elseif done or s.now >= memory.goalUntil or fights ~= memory.fighting then
		if fights then
			pickFight(memory, s, enemyPos, rng)
		else
			pickHunt(memory, s, enemyPos, rng)
		end
	end
	path = memory.path
	if path == nil then
		return Vector3.zero
	end
	-- The farthest place it can walk to in a straight line.
	for i = math.min(#path, memory.pathAt + LOOK_AHEAD), memory.pathAt + 1, -1 do
		if s.ways.canWalk(s.myPos, path[i]) then
			memory.pathAt = i
			break
		end
	end
	if memory.pathAt < #path and flat(path[memory.pathAt] - s.myPos).Magnitude <= GOAL_REACHED then
		memory.pathAt += 1
	end
	local dir = flatDir(s.myPos, path[memory.pathAt])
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

	local enemyPos = s.enemyPos
	if enemyPos == nil then
		return Vector3.zero, nil, false
	end
	local sees = isClear(s, s.myPos, enemyPos)
	local move = walk(memory, s, level, sees, rng)
	local target = predictEnemy(memory, s, enemyPos) + AIM_POINT
	local throwAt = memory.throwAt
	if throwAt and s.now >= throwAt and memory.shot == nil then
		memory.shot = chooseShot(s, target, level, rng)
		local isClose = flat(enemyPos - s.myPos).Magnitude <= BLIND_RANGE
		if memory.shot == nil and isClose and s.now >= throwAt + THROW_PATIENCE then
			memory.shot = Vector3.zero
		end
	end
	if memory.shot == nil and not sees then
		return move, if move.Magnitude > 0.05 then move.Unit else nil, false -- looks where it goes
	end
	local aim = aimAt(memory, s, target)
	return move, aim, aim ~= nil and memory.shot ~= nil
end

-- Seconds until the disc is close enough to parry, or nil when its straight path misses the bot
-- or meets something solid first.
function BotBrain.timeToReach(s: Snapshot, threat: Threat): number?
	local ahead = threat.dir * ((s.myPos - threat.pos).Magnitude + Config.ParryRadius)
	local off, t = DiscMath.segmentBody(threat.pos, threat.pos + ahead, s.myPos, Config.BodyLow, Config.BodyHigh)
	local along = ahead.Magnitude * t
	if along <= 0 or threat.speed <= 0 or off > THREAT_RADIUS then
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
	local side = DiscMath.flatUnit(Vector3.new(-threat.dir.Z, 0, threat.dir.X)) or Vector3.xAxis
	if side:Dot(s.myPos - threat.pos) < 0 then
		side = -side
	end
	for _, dir in { side, -side } do
		local goal = s.myPos + dir * DASH_DISTANCE
		if s.ways.canWalk(s.myPos, goal) then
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
		setGoal(memory, s, { s.myPos + dodgeDir * DASH_DISTANCE }, Config.DashTime * 2, memory.fighting)
	end
	return false, dodgeDir
end

return BotBrain
