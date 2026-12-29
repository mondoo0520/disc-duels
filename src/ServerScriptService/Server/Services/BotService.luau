--!strict
-- Creates and removes bot characters and runs their brains. Runs outside the simulation: a brain
-- reads the match and speaks only through ServerIntents. The decisions themselves are in BotBrain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BotBrain = require(script.Parent.BotBrain)
local Config = require(ReplicatedStorage.Shared.Config)
local EquipService = require(script.Parent.EquipService)
local MatchState = require(ReplicatedStorage.Simulation.MatchState)
local ServerIntents = require(ReplicatedStorage.Simulation.ServerIntents)

export type BrainSetup = {
	botId: number,
	slot: number,
	folder: Folder, -- match folder
	walls: Instance, -- the arena's Walls folder
	center: Vector3, -- arena center
	spawnAt: Vector3,
	discs: { BasePart },
	difficulty: number,
	enabled: boolean,
}

type Brain = {
	botId: number,
	slot: number,
	team: number,
	folder: Folder,
	discs: { BasePart },
	level: BotBrain.Level,
	enabled: boolean,
	acting: boolean, -- false while the bot is told to stand still
	nextThinkAt: number,
	memory: BotBrain.Memory,
	rng: Random,
	-- Reused every frame
	snapshot: BotBrain.Snapshot,
	threat: BotBrain.Threat,
	intent: ServerIntents.BotIntent,
}

local BotService = {}

local nextBotId = -1001 -- Studio test clients use small negative UserIds
local brains: { [number]: Brain } = {}
local started = false

function BotService.hasTemplate(): boolean
	local template = ServerStorage.Templates:FindFirstChild("Bot")
	return template ~= nil and template:IsA("Model")
end

-- Returns an unparented bot already standing at `at`. The caller parents it with `place`,
-- so nothing predicted is written after it enters the world.
function BotService.create(at: CFrame): (Model, number)
	local bot = (ServerStorage.Templates :: any).Bot:Clone() :: Model
	local id = nextBotId
	nextBotId -= 1
	bot.Name = "Bot" .. tostring(-id - 1000)
	bot:SetAttribute("BotId", id)
	-- M2: the test items, to see that an opponent's cosmetics show up.
	EquipService.set(bot, "Disc", "disc_test")
	EquipService.set(bot, "Trail", "trail_test")
	EquipService.set(bot, "KO", "ko_test")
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

local function makeCastWall(walls: Instance): BotBrain.CastWall
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { walls }
	return function(from: Vector3, dir: Vector3, distance: number): number?
		local hit = workspace:Spherecast(from, Config.DiscRadius, dir * distance, params)
		return if hit then hit.Distance else nil
	end
end

-- The brain lives until BotService.remove.
function BotService.startBrain(setup: BrainSetup)
	brains[setup.botId] = {
		botId = setup.botId,
		slot = setup.slot,
		team = MatchState.teamOf(setup.folder, setup.slot),
		folder = setup.folder,
		discs = setup.discs,
		level = BotBrain.level(setup.difficulty),
		enabled = setup.enabled,
		acting = false,
		nextThinkAt = 0,
		memory = BotBrain.newMemory(),
		rng = Random.new(),
		snapshot = {
			now = 0,
			myPos = setup.spawnAt,
			center = setup.center,
			homeSign = if setup.spawnAt.Z >= setup.center.Z then 1 else -1,
			hasDisc = false,
			enemyPos = nil,
			enemyVelocity = Vector3.zero,
			castWall = makeCastWall(setup.walls),
		},
		threat = { slot = 0, attackId = 0, pos = Vector3.zero, dir = Vector3.zero, speed = 0 },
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
		brain.intent.move = nil
		brain.intent.aim = nil
	end
	local s, intent = brain.snapshot, brain.intent
	s.now = now
	s.myPos = root.Position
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
