--!strict
-- Creates and removes bot characters and runs their brains. Runs outside the simulation: a brain
-- reads the match and speaks only through ServerIntents. The decisions themselves are in BotBrain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BotBrain = require(script.Parent.BotBrain)
local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics)
local EquipService = require(script.Parent.EquipService)
local MatchState = require(ReplicatedStorage.Simulation.MatchState)
local NavGrid = require(script.Parent.NavGrid)
local ServerIntents = require(ReplicatedStorage.Simulation.ServerIntents)

local COSMETIC_KINDS: { Cosmetics.Kind } = { "Disc", "Trail", "KO", "Emote" }
local TRAINER_AIM_INTERVAL = 0.1
local GROUND_REACH = 14 -- studs below an enemy to look for the ground it jumped from

-- Made up for this game. "봇" in front, so nobody takes them for a person.
local NAMES = {
	"봇 솔방울",
	"봇 달그락",
	"봇 휘리릭",
	"봇 말랑돌",
	"봇 찌릿콩",
	"봇 모래톨",
	"봇 반짝못",
	"봇 통통이끼",
	"봇 쿵짝나사",
	"봇 데굴밤",
	"봇 삐걱문",
	"봇 졸린태엽",
}

export type BrainSetup = {
	botId: number,
	slot: number,
	folder: Folder, -- match folder
	arena: Model,
	nav: NavGrid.Grid, -- of the arena template
	center: Vector3, -- arena center
	spawnAt: Vector3,
	discs: { BasePart },
	difficulty: number,
	enabled: boolean,
	trainer: boolean, -- practice: stands still and throws at a fixed pace
}

type Brain = {
	botId: number,
	slot: number,
	team: number,
	folder: Folder,
	discs: { BasePart },
	level: BotBrain.Level,
	enabled: boolean,
	trainer: boolean,
	nextThrowAt: number, -- trainer only
	acting: boolean, -- false while the bot is told to stand still
	nextThinkAt: number,
	memory: BotBrain.Memory,
	rng: Random,
	-- Reused every frame
	snapshot: BotBrain.Snapshot,
	threat: BotBrain.Threat,
	solids: RaycastParams, -- everything that stops discs in this arena
	intent: ServerIntents.BotIntent,
}

local BotService = {}

local nextBotId = -1001 -- Studio test clients use small negative UserIds
local lookRng = Random.new()
local brains: { [number]: Brain } = {}
local started = false

function BotService.hasTemplate(): boolean
	local template = ServerStorage.Templates:FindFirstChild("Bot")
	return template ~= nil and template:IsA("Model")
end

-- A look the player may not own yet: the opponent is the shop window. Defaults only when nothing else exists.
local function dress(bot: Model)
	for _, kind in COSMETIC_KINDS do
		local choices: { string } = {}
		for _, item in Cosmetics.list(kind) do
			if item.source ~= "Default" then
				table.insert(choices, item.id)
			end
		end
		local id = if #choices > 0 then choices[lookRng:NextInteger(1, #choices)] else Cosmetics.defaultId(kind)
		EquipService.set(bot, kind, id)
	end
end

-- `count` different names.
function BotService.pickNames(count: number): { string }
	local pool = table.clone(NAMES)
	lookRng:Shuffle(pool)
	return table.move(pool, 1, count, 1, {})
end

-- Returns an unparented bot already standing at `at`. The caller parents it with `place`,
-- so nothing predicted is written after it enters the world.
-- Without a name it keeps the template's; without a color its accents stay neutral.
function BotService.create(at: CFrame, displayName: string?, accent: Color3?): (Model, number)
	local bot = (ServerStorage.Templates :: any).Bot:Clone() :: Model
	local id = nextBotId
	nextBotId -= 1
	bot.Name = "Bot" .. tostring(-id - 1000)
	bot:SetAttribute("BotId", id)
	dress(bot)
	if displayName then
		(bot :: any).Humanoid.DisplayName = displayName
	end
	if accent then
		for _, part in bot:GetDescendants() do
			if part.Name == "Accent" and part:IsA("BasePart") then
				part.Color = accent
			end
		end
	end
	bot:PivotTo(at)
	return bot, id
end

function BotService.place(bot: Model)
	bot.Parent = workspace:WaitForChild("Bots")
end

function BotService.remove(bot: Model)
	local id = bot:GetAttribute("BotId") :: number
	brains[id] = nil
	ServerIntents.clear(id)
	bot:Destroy()
end

-- Brain ----------------------------------------------------------------------

local function makeCastWall(params: RaycastParams): BotBrain.CastWall
	return function(from: Vector3, dir: Vector3, distance: number): (number?, Vector3?)
		local hit = workspace:Spherecast(from, Config.DiscRadius, dir * distance, params)
		if hit then
			return hit.Distance, hit.Normal
		end
		return nil, nil
	end
end

-- The grid of the template, moved to where this arena stands.
local function makeWays(grid: NavGrid.Grid, center: Vector3): BotBrain.Ways
	local rise = Vector3.yAxis * Config.RootHeight -- NavGrid knows the ground and the feet, the brain the roots
	local function toGrid(root: Vector3): Vector3
		return root - center - rise
	end
	return {
		canWalk = function(from: Vector3, to: Vector3): boolean
			local a, b = toGrid(from), toGrid(to)
			return NavGrid.canWalk(grid, a.X, a.Z, b.X, b.Z, a.Y)
		end,
		route = function(from: Vector3, to: Vector3): { Vector3 }?
			local a, b = toGrid(from), toGrid(to)
			local path = NavGrid.route(grid, a.X, a.Z, b.X, b.Z, a.Y, b.Y)
			if path then
				for i, point in path do
					path[i] = center + point + rise
				end
			end
			return path
		end,
		spot = function(around: Vector3, least: number, most: number, rng: Random): Vector3?
			local point = NavGrid.spot(grid, around.X - center.X, around.Z - center.Z, least, most, rng)
			return if point then center + point + rise else nil
		end,
	}
end

-- The brain lives until BotService.remove.
function BotService.startBrain(setup: BrainSetup)
	local solids = RaycastParams.new()
	solids.FilterType = Enum.RaycastFilterType.Include
	solids.FilterDescendantsInstances = { setup.arena }
	brains[setup.botId] = {
		botId = setup.botId,
		slot = setup.slot,
		team = MatchState.teamOf(setup.folder, setup.slot),
		folder = setup.folder,
		discs = setup.discs,
		level = BotBrain.level(setup.difficulty),
		enabled = setup.enabled,
		trainer = setup.trainer,
		nextThrowAt = 0,
		acting = false,
		nextThinkAt = 0,
		memory = BotBrain.newMemory(),
		rng = Random.new(),
		snapshot = {
			now = 0,
			myPos = setup.spawnAt,
			hasDisc = false,
			enemyPos = nil,
			enemyVelocity = Vector3.zero,
			castWall = makeCastWall(solids),
			ways = makeWays(setup.nav, setup.center),
		},
		threat = { slot = 0, attackId = 0, pos = Vector3.zero, dir = Vector3.zero, speed = 0 },
		solids = solids,
		intent = {},
	}
end

function BotService.setBrainEnabled(botId: number, enabled: boolean): boolean
	local brain = brains[botId]
	if not brain then
		return false
	end
	brain.enabled = enabled
	return true
end

local function lookForEnemy(brain: Brain)
	local s = brain.snapshot
	local nearest = math.huge
	s.enemyPos = nil
	s.enemyVelocity = Vector3.zero
	for slot = 1, MatchState.MAX_SLOTS do
		local id = MatchState.idOf(brain.folder, slot)
		if id == 0 or MatchState.teamOf(brain.folder, slot) == brain.team then
			continue
		end
		local root = MatchState.getRoot(id)
		if root and root:GetAttribute("KO") ~= true then
			local distance = (root.Position - s.myPos).Magnitude
			if distance < nearest then
				nearest = distance
				s.enemyPos = root.Position
				s.enemyVelocity = root.AssemblyLinearVelocity
			end
		end
	end
	local at = s.enemyPos
	local ground = if at then workspace:Raycast(at, Vector3.new(0, -GROUND_REACH, 0), brain.solids) else nil
	if at and ground and at.Y - ground.Position.Y > Config.RootHeight then
		s.enemyPos = ground.Position + Vector3.yAxis * Config.RootHeight
	end
end

-- Looks at every enemy attack in the air. Returns whether to parry, and a dodge direction.
local function watchDiscs(brain: Brain): (boolean, Vector3?)
	local threat = brain.threat
	local parry = false
	local dodge: Vector3? = nil
	brain.snapshot.hasDisc = false
	for _, disc in brain.discs do
		local state = disc:GetAttribute("State")
		local owner = disc:GetAttribute("OwnerSlot") :: number
		if owner == brain.slot and state == "Held" then
			brain.snapshot.hasDisc = true
		end
		if state ~= "Flying" then
			continue
		end
		if MatchState.teamOf(brain.folder, disc:GetAttribute("AttackSlot") :: number) == brain.team then
			continue
		end
		threat.slot = owner
		threat.attackId = (disc:GetAttribute("ThrowSeq") :: number) + (disc:GetAttribute("ParrySeq") :: number)
		threat.pos = disc.Position
		threat.dir = disc:GetAttribute("Dir") :: Vector3
		threat.speed = disc:GetAttribute("Speed") :: number
		local wantsParry, dodgeDir = BotBrain.react(brain.memory, brain.snapshot, threat, brain.level, brain.rng)
		parry = parry or wantsParry
		dodge = dodge or dodgeDir
	end
	return parry, dodge
end

local function holdsDisc(brain: Brain): boolean
	for _, disc in brain.discs do
		if disc:GetAttribute("OwnerSlot") == brain.slot then
			return disc:GetAttribute("State") == "Held"
		end
	end
	return false
end

-- Practice: no walking and no parries. Keeps aiming at the player and throws every PracticeThrowEvery.
local function stepTrainer(brain: Brain, now: number)
	if now < brain.nextThinkAt then
		return
	end
	brain.nextThinkAt = now + TRAINER_AIM_INTERVAL
	lookForEnemy(brain)
	local s, intent = brain.snapshot, brain.intent
	local enemyPos = s.enemyPos
	local offset = if enemyPos then enemyPos - s.myPos else Vector3.zero
	intent.aim = if offset.Magnitude > 0.05 then offset.Unit else nil
	intent.throw = intent.aim ~= nil and now >= brain.nextThrowAt and holdsDisc(brain)
	if intent.throw then
		brain.nextThrowAt = now + Config.PracticeThrowEvery
	end
	ServerIntents.setBot(brain.botId, intent)
end

local function stepBrain(brain: Brain)
	local root = MatchState.getRoot(brain.botId)
	if not (brain.enabled and root and MatchState.canAct(brain.folder, root)) then
		if brain.acting then
			brain.acting = false
			ServerIntents.setBot(brain.botId, {})
		end
		return
	end
	local now = os.clock()
	if not brain.acting then
		brain.acting = true
		brain.memory = BotBrain.newMemory()
		brain.nextThinkAt = 0
		brain.nextThrowAt = now + Config.PracticeThrowEvery
		brain.intent.move = nil
		brain.intent.aim = nil
	end
	local s, intent = brain.snapshot, brain.intent
	s.now = now
	s.myPos = root.Position
	s.sudden = MatchState.isSudden(brain.folder)
	if brain.trainer then
		stepTrainer(brain, now)
		return
	end
	local parry, dodge = watchDiscs(brain)
	local thinks = now >= brain.nextThinkAt
	if not (thinks or parry or dodge) then
		return
	end
	intent.throw = false
	if thinks then
		brain.nextThinkAt = now + brain.level.think
		lookForEnemy(brain)
		intent.move, intent.aim, intent.throw = BotBrain.think(brain.memory, s, brain.level, brain.rng)
	end
	if dodge then
		intent.move = dodge -- a bot dashes the way it moves
	end
	intent.parry = parry
	intent.dash = dodge ~= nil
	ServerIntents.setBot(brain.botId, intent)
end

function BotService.start()
	if started then
		return
	end
	started = true
	RunService.PostSimulation:Connect(function()
		for _, brain in brains do
			stepBrain(brain)
		end
	end)
end

return BotService
