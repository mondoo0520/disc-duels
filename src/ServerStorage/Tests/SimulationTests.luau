--!strict
-- Runs the real group modules in Edit with a fake clock, fake input and a private WorldModel.
-- The WorldModel sits under ServerStorage.Tests while a case runs and is removed afterwards. Running this source returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.SimulationTests.Source)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Edit mode caches required modules: a clone always has the current values.
local Config = require(ReplicatedStorage.Shared.Config:Clone()) :: typeof(require(ReplicatedStorage.Shared.Config))
local Simulation = ReplicatedStorage.Simulation

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: boolean, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

local WORLD_NAME = "SimulationTestWorld"
local leftover = ServerStorage.Tests:FindFirstChild(WORLD_NAME) -- from a run that errored
while leftover do
	leftover:Destroy()
	leftover = ServerStorage.Tests:FindFirstChild(WORLD_NAME)
end

local STEP = 1 / Config.StepHz
local PLAYER_ID, BOT_ID = 7, -1001
local north, south, east = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0)

-- Builds one 1v1 match: slot 1 is a fake player at z = -30, slot 2 a bot at z = 30.
local function newWorld(isServer: boolean): any
	local world: any = { now = 1000, input = {}, isServer = isServer }
	local space = Instance.new("WorldModel")
	space.Name = WORLD_NAME
	space.Parent = ServerStorage.Tests -- casts find nothing in a WorldModel outside the game tree

	local function folder(name: string, parent: Instance): Folder
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

	local walls = folder("Walls", folder("M1", folder("Arenas", space)))
	local halfW, halfL = Config.ArenaWidth / 2, Config.ArenaLength / 2
	for _, spec in
		{
			{ Vector3.new(halfW + 1, 5, 0), Vector3.new(2, 10, Config.ArenaLength + 4) },
			{ Vector3.new(-halfW - 1, 5, 0), Vector3.new(2, 10, Config.ArenaLength + 4) },
			{ Vector3.new(0, 5, halfL + 1), Vector3.new(Config.ArenaWidth + 4, 10, 2) },
			{ Vector3.new(0, 5, -halfL - 1), Vector3.new(Config.ArenaWidth + 4, 10, 2) },
		}
	do
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Position = spec[1]
		wall.Size = spec[2]
		wall.Parent = walls
	end

	local function character(name: string, parent: Instance): (Model, BasePart, Humanoid)
		local model = Instance.new("Model")
		model.Name = name
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.Parent = model
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		model.Parent = parent
		return model, root, humanoid
	end
	local playerModel, playerRoot, playerHumanoid = character("Player", space)
	local botModel, botRoot, botHumanoid = character("Bot", folder("Bots", space))
	botModel:SetAttribute("BotId", BOT_ID)

	local match = folder("M1", folder("Matches", space))
	for name, value in
		{
			Phase = "Round" :: any,
			RoundId = 1,
			LiveAt = world.now + 1,
			SuddenAt = world.now + 1 + Config.SuddenDeathAfter,
			Slot1 = PLAYER_ID,
			Slot2 = BOT_ID,
			Slot3 = 0,
			Slot4 = 0,
			Team1 = 1,
			Team2 = 2,
			Spawn1 = Vector3.new(0, 0, -30),
			Spawn2 = Vector3.new(0, 0, 30),
			Face1 = south,
			Face2 = north,
			ExitPos = Vector3.new(500, 0, 0),
			DiscY = Config.DiscHeight,
		}
	do
		match:SetAttribute(name, value)
	end
	local discs = Instance.new("Model")
	discs.Name = "Discs"
	discs.Parent = match
	for slot = 1, 2 do
		local disc = Instance.new("Part")
		disc.Name = "Disc"
		disc.Anchored = true
		disc:SetAttribute("OwnerSlot", slot)
		disc.Parent = discs
		world["disc" .. slot] = disc
	end

	local context = {
		FindFirstChild = function(_self: any, name: string): any
			return {
				GetState = function()
					return world.input[name]
				end,
			}
		end,
	}
	local player = {
		UserId = PLAYER_ID,
		Character = playerModel,
		FindFirstChild = function()
			return context
		end,
	}
	local services: any = {
		Workspace = space,
		ReplicatedStorage = ReplicatedStorage,
		Players = {
			LocalPlayer = player,
			GetPlayers = function()
				return { player }
			end,
		},
		RunService = {
			IsServer = function()
				return world.isServer
			end,
			IsClient = function()
				return not world.isServer
			end,
			IsResimulating = function()
				return false
			end,
			GetPredictionStatus = function(_self: any, inst: Instance)
				if world.isServer then
					return Enum.PredictionStatus.Authoritative
				end
				return if inst == botRoot then Enum.PredictionStatus.None else Enum.PredictionStatus.Predicted
			end,
		},
	}
	local fakeGame = {
		GetService = function(_self: any, name: string)
			return services[name]
		end,
	}
	local loaded: { [Instance]: any } = {}
	local env: any
	local function load(module: ModuleScript): any
		if module == ReplicatedStorage.Shared.Config then
			return Config
		end
		if loaded[module] == nil then
			local chunk = assert((loadstring :: any)(module.Source, module.Name))
			local own = setmetatable({ script = module }, { __index = env })
			loaded[module] = (setfenv :: any)(chunk, own)()
		end
		return loaded[module]
	end
	env = setmetatable({
		game = fakeGame,
		require = load,
		time = function()
			return world.now
		end,
	}, { __index = (getfenv :: any)() })

	world.entry = load(Simulation :: any)
	world.intents = load(Simulation.ServerIntents)
	world.match, world.space = match, space
	world.root, world.humanoid = playerRoot, playerHumanoid
	world.botRoot, world.botHumanoid = botRoot, botHumanoid

	function world.run(seconds: number)
		for _ = 1, math.round(seconds / STEP) do
			world.now += STEP
			world.entry.Simulate(STEP)
		end
	end
	function world.runUntil(done: () -> boolean, limit: number): boolean
		for _ = 1, math.round(limit / STEP) do
			if done() then
				return true
			end
			world.run(STEP)
		end
		return done()
	end
	function world.tap(name: string)
		world.input[name] = true
		world.run(STEP)
		world.input[name] = false
	end
	return world
end

local function liveWorld(): any
	local w = newWorld(true)
	w.input.AimAction = south
	w.run(1.1)
	return w
end

-- Countdown: locked, facing the start direction
do
	local w = newWorld(true)
	w.input.AimAction = east
	w.run(0.5)
	check("countdown facing", w.root.CFrame.LookVector:Dot(south) > 0.999, w.root.CFrame.LookVector)
	check("countdown walk speed", w.humanoid.WalkSpeed == 0 and w.botHumanoid.WalkSpeed == 0)
	w.tap("DashAction")
	w.tap("ParryAction")
	w.tap("ThrowAction")
	check("countdown blocks dash", w.root:GetAttribute("DashSeq") == 0)
	check("countdown blocks parry", w.root:GetAttribute("ParryUntil") == 0)
	w.run(0.6)
	check("live facing follows the aim", w.root.CFrame.LookVector:Dot(east) > 0.999, w.root.CFrame.LookVector)
	check("live walk speed", w.humanoid.WalkSpeed == Config.ArenaWalkSpeed and w.humanoid.AutoRotate == false)
	check("countdown throw is dropped", w.disc1:GetAttribute("State") == "Held")
	w.match:SetAttribute("Slot1", 0)
	w.run(STEP)
	check("lobby control is back", w.humanoid.AutoRotate and w.humanoid.WalkSpeed == Config.LobbyWalkSpeed)
	w.space:Destroy()
end

-- Wind-up, the aim at release counts, hit and KO record
do
	local w = liveWorld()
	w.input.AimAction = east
	w.tap("ThrowAction")
	check("wind-up holds the disc", w.disc1:GetAttribute("State") == "Held" and w.root:GetAttribute("ThrowAt") > w.now)
	w.input.AimAction = south
	w.run(Config.ThrowWindup - STEP)
	check("still held one step early", w.disc1:GetAttribute("ThrowSeq") == nil, w.disc1:GetAttribute("ThrowSeq"))
	w.run(STEP)
	check("released on time", w.disc1:GetAttribute("ThrowSeq") == 1 and w.disc1:GetAttribute("State") == "Flying")
	check("released with the newest aim", w.disc1:GetAttribute("Dir"):Dot(south) > 0.999)
	check("normal limit", w.disc1:GetAttribute("MaxBounces") == Config.MaxBounces)
	local hit = w.runUntil(function()
		return w.botRoot:GetAttribute("KO") == true
	end, 2)
	check("hit knocks out", hit and w.disc1:GetAttribute("HitSeq") == 1)
	check("KO record", w.botRoot:GetAttribute("KOBySlot") == 1 and w.botRoot:GetAttribute("KOBounces") == 0)
	check("disc returns after the hit", w.disc1:GetAttribute("State") == "Returning")
	w.match:SetAttribute("RoundId", 2)
	w.match:SetAttribute("LiveAt", w.now + 1)
	w.run(STEP)
	check(
		"round reset clears the KO",
		w.botRoot:GetAttribute("KO") == false and w.botRoot:GetAttribute("KOBySlot") == 0
	)
	w.space:Destroy()
end

-- A KO during the wind-up cancels the throw; a KO after a bounce is counted
do
	local w = liveWorld()
	w.tap("ThrowAction")
	w.intents.forceKO(PLAYER_ID)
	w.run(0.5)
	check("KO cancels the wind-up", w.root:GetAttribute("KO") and w.disc1:GetAttribute("State") == "Held")
	check("forced KO record", w.root:GetAttribute("KOBySlot") == 0 and w.root:GetAttribute("KOBounces") == 0)
	w.space:Destroy()

	w = liveWorld()
	-- Aim at the bot's mirror image behind the side wall
	local wallX = Config.ArenaWidth / 2 - Config.DiscRadius
	w.input.AimAction = Vector3.new(2 * wallX, 0, 60).Unit
	w.tap("ThrowAction")
	w.runUntil(function()
		return w.botRoot:GetAttribute("KO") == true
	end, 2)
	check("bank shot record", w.botRoot:GetAttribute("KOBounces") == 1, w.botRoot:GetAttribute("KOBounces"))
	w.space:Destroy()
end

-- Parry: success, refund, rally, the owner can be hit by their own disc
do
	local w = liveWorld()
	w.intents.setBot(BOT_ID, { aim = north, throw = true })
	local near = w.runUntil(function()
		return w.disc2:GetAttribute("State") == "Flying" and w.disc2.Position.Z < -30 + Config.ParryRadius + 5
	end, 3)
	check("bot throws with the wind-up", near and w.disc2:GetAttribute("ThrowSeq") == 1)
	w.tap("ParryAction")
	w.runUntil(function()
		return w.disc2:GetAttribute("ParrySeq") == 1
	end, Config.ParryWindow)
	check("parry works", w.disc2:GetAttribute("ParrySeq") == 1 and w.root:GetAttribute("KO") == false)
	check("parry changes the attacker", w.disc2:GetAttribute("AttackSlot") == 1 and w.disc2:GetAttribute("OwnerSlot") == 2)
	check(
		"parry speed",
		math.abs(w.disc2:GetAttribute("Speed") - Config.DiscSpeed * Config.ParrySpeedMul) < 1e-3,
		w.disc2:GetAttribute("Speed")
	)
	check("parry direction is the aim", w.disc2:GetAttribute("Dir"):Dot(south) > 0.999)
	check("parry start point", math.abs(w.disc2.Position.Z - (-30 + Config.ThrowOffset)) < 0.01, w.disc2.Position)
	check("parry refunds", w.root:GetAttribute("ParryReadyAt") <= w.now and w.root:GetAttribute("ParryUntil") == 0)
	check("my disc is still in hand", w.disc1:GetAttribute("State") == "Held")
	w.runUntil(function()
		return w.disc2.Position.Z > 30 - Config.ParryRadius - 5
	end, 2)
	w.intents.setBot(BOT_ID, { aim = north, parry = true })
	w.run(0.15)
	check("bot parries back", w.disc2:GetAttribute("ParrySeq") == 2 and w.disc2:GetAttribute("AttackSlot") == 2)
	w.runUntil(function()
		return w.disc2.Position.Z < -30 + Config.ParryRadius + 5
	end, 2)
	w.tap("ParryAction")
	local ownerHit = w.runUntil(function()
		return w.botRoot:GetAttribute("KO") == true
	end, 2)
	check("rally ends with the owner hit", ownerHit and w.botRoot:GetAttribute("KOBySlot") == 1)
	check("no miss was counted", w.root:GetAttribute("ParryMissSeq") == 0, w.root:GetAttribute("ParryMissSeq"))
	w.space:Destroy()
end

-- Parry: miss and lockout, forced parry
do
	local w = liveWorld()
	w.tap("ParryAction")
	local readyAt = w.root:GetAttribute("ParryReadyAt")
	w.run(Config.ParryWindow + STEP)
	check("miss is counted once", w.root:GetAttribute("ParryMissSeq") == 1 and w.root:GetAttribute("ParryUntil") == 0)
	w.tap("ParryAction")
	check("lockout ignores the press", w.root:GetAttribute("ParryReadyAt") == readyAt)
	w.intents.setBot(BOT_ID, { aim = north, throw = true })
	local hit = w.runUntil(function()
		return w.root:GetAttribute("KO") == true
	end, 1.4)
	check("a miss leaves me open", hit and w.root:GetAttribute("KOBySlot") == 2)
	w.space:Destroy()

	w = liveWorld()
	w.intents.forceParry(PLAYER_ID)
	w.intents.forceParry(BOT_ID)
	w.run(STEP)
	check("forced parry", w.root:GetAttribute("ParryUntil") > w.now and w.botRoot:GetAttribute("ParryUntil") > w.now)
	w.space:Destroy()
end

-- Dash
do
	local w = liveWorld()
	w.tap("DashAction")
	local velocity = w.root.AssemblyLinearVelocity
	check("dash speed", math.abs(velocity.Z - Config.DashSpeed) < 0.1 and math.abs(velocity.X) < 0.1, velocity)
	check("dash bookkeeping", w.root:GetAttribute("DashSeq") == 1 and w.root:GetAttribute("DashReadyAt") > w.now + 2)
	w.run(Config.DashTime + STEP)
	velocity = w.root.AssemblyLinearVelocity
	check("dash ends at walking speed", velocity.Magnitude <= Config.ArenaWalkSpeed + 0.1, velocity)
	w.tap("DashAction")
	check("dash cooldown", w.root:GetAttribute("DashSeq") == 1)
	w.run(Config.DashCooldown)
	w.tap("DashAction")
	check("dash is ready again", w.root:GetAttribute("DashSeq") == 2)
	w.intents.forceDash(BOT_ID, east)
	w.run(2 * STEP)
	check("forced dash", w.botRoot.AssemblyLinearVelocity.X > Config.DashSpeed - 0.1, w.botRoot.AssemblyLinearVelocity)
	w.space:Destroy()
end

-- Sudden death
do
	local w = liveWorld()
	w.run(Config.SuddenDeathAfter)
	w.input.AimAction = east
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup)
	check("sudden limit", w.disc1:GetAttribute("MaxBounces") == Config.SuddenMaxBounces)
	check(
		"sudden speed",
		math.abs(w.disc1:GetAttribute("Speed") - Config.DiscSpeed * Config.SuddenSpeedMul) < 1e-3,
		w.disc1:GetAttribute("Speed")
	)
	w.runUntil(function()
		return w.disc1:GetAttribute("State") == "Returning"
	end, 5)
	check("sudden bounce count", w.disc1:GetAttribute("BounceSeq") == Config.SuddenMaxBounces, w.disc1:GetAttribute("BounceSeq"))
	w.runUntil(function()
		return w.disc1:GetAttribute("State") == "Held"
	end, 2)
	check("disc comes back", w.disc1:GetAttribute("State") == "Held" and w.disc1:GetAttribute("AttackSlot") == 1)
	w.space:Destroy()
end

-- Leaving the match: only people go home, once
do
	local w = liveWorld()
	w.match:SetAttribute("Phase", "Closing")
	w.run(STEP)
	local exit = Vector3.new(500, 0, 0)
	check("sent to the exit", (w.root.Position - exit).Magnitude < Config.ExitRadius, w.root.Position)
	w.root.CFrame += Vector3.new(Config.ExitRadius - 1, 0, 0)
	w.run(STEP)
	check("not pulled back inside ExitRadius", w.root.Position.X > 505, w.root.Position)
	w.space:Destroy()
end

-- Bot intents
do
	local w = liveWorld()
	w.intents.setBot(BOT_ID, { move = Vector3.new(0.5, 0, 0), aim = east, dash = true })
	w.run(STEP)
	check("bot aim turns the body", w.botRoot.CFrame.LookVector:Dot(east) > 0.999, w.botRoot.CFrame.LookVector)
	check("bot move length scales the speed", w.botHumanoid.WalkSpeed == Config.ArenaWalkSpeed / 2)
	check("bot dash follows the move", w.botRoot.AssemblyLinearVelocity.X > Config.DashSpeed - 0.1)
	check("bot intent attributes", w.botRoot:GetAttribute("BotMove").X == 0.5 and w.botRoot:GetAttribute("BotDash"))
	w.run(STEP)
	check("bot presses last one step", w.botRoot:GetAttribute("BotDash") == false)
	check("bot keeps moving", w.botRoot:GetAttribute("BotMove").X == 0.5)
	w.intents.setBot(BOT_ID, {})
	w.run(STEP)
	check("empty intent stops the bot", w.botRoot:GetAttribute("BotMove") == Vector3.zero)
	w.space:Destroy()
end

-- Client: my parry is predicted, KOs and misses are left to the server, the bot is not touched
do
	local w = liveWorld()
	w.isServer = false
	w.disc2:SetAttribute("State", "Flying")
	w.disc2:SetAttribute("AttackSlot", 2)
	w.disc2:SetAttribute("Dir", north)
	w.disc2:SetAttribute("Speed", Config.DiscSpeed)
	w.disc2.CFrame = CFrame.new(0, Config.DiscHeight, -20)
	w.tap("ParryAction")
	w.run(0.1)
	check("client predicts my parry", w.disc2:GetAttribute("ParrySeq") == 1)
	w.runUntil(function()
		return w.disc2.Position.Z > 35
	end, 1)
	check("client predicts no KO", w.botRoot:GetAttribute("KO") == false)
	w.run(0.2)
	w.tap("ParryAction")
	w.run(Config.ParryWindow + 0.1)
	check("client counts no miss", w.root:GetAttribute("ParryMissSeq") == 0)
	w.space:Destroy()
end

return result
