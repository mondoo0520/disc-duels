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

-- Builds one match: slot 1 is a fake player at z = -30, slot 2 a bot at z = 30.
-- `mode` is the match attribute. `id3` and `id4` fill the other two slots (12 studs to the side) for 2v2.
local function newWorld(isServer: boolean, mode: string?, id3: number?, id4: number?): any
	local world: any = { now = 1000, input = {}, input3 = {}, isServer = isServer }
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
	local botFolder = folder("Bots", space)
	local botModel, botRoot, botHumanoid = character("Bot", botFolder)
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
			Slot3 = id3 or 0,
			Slot4 = id4 or 0,
			Team1 = 1,
			Team2 = 2,
			Team3 = if id3 then 1 else 0,
			Team4 = if id4 then 2 else 0,
			Spawn3 = Vector3.new(12, 0, -30),
			Spawn4 = Vector3.new(12, 0, 30),
			Face3 = south,
			Face4 = north,
			Spawn1 = Vector3.new(0, 0, -30),
			Spawn2 = Vector3.new(0, 0, 30),
			Face1 = south,
			Face2 = north,
			ExitPos = Vector3.new(500, 0, 0),
			FloorY = 0,
		}
	do
		match:SetAttribute(name, value)
	end
	match:SetAttribute("Mode", mode)
	local discs = Instance.new("Model")
	discs.Name = "Discs"
	discs.Parent = match
	for slot = 1, if id4 then 4 else 2 do
		local disc = Instance.new("Part")
		disc.Name = "Disc"
		disc.Anchored = true
		disc:SetAttribute("OwnerSlot", slot)
		disc.Parent = discs
		world["disc" .. slot] = disc
	end

	local function fakePlayer(userId: number, model: Model, inputKey: string): any
		local context = {
			FindFirstChild = function(_self: any, name: string): any
				return {
					GetState = function()
						return world[inputKey][name]
					end,
				}
			end,
		}
		return {
			UserId = userId,
			Character = model,
			GetAttribute = function(_self: any, name: string): any
				return if name == "EquipSkill" then world.skill else nil
			end,
			FindFirstChild = function()
				return context
			end,
		}
	end
	local player = fakePlayer(PLAYER_ID, playerModel, "input")
	local players = { player }
	for slot, id in { [3] = id3, [4] = id4 } :: { [number]: number } do
		local model, root, humanoid = character("Extra" .. slot, if id < 0 then botFolder else space)
		if id < 0 then
			model:SetAttribute("BotId", id)
		else
			table.insert(players, fakePlayer(id, model, "input" .. slot))
		end
		world["root" .. slot], world["humanoid" .. slot] = root, humanoid
	end
	local services: any = {
		Workspace = space,
		ReplicatedStorage = ReplicatedStorage,
		Players = {
			LocalPlayer = player,
			GetPlayers = function()
				return players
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
	world.match, world.space, world.walls = match, space, walls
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

local function liveWorld(mode: string?, id3: number?, id4: number?, skill: string?): any
	local w = newWorld(true, mode, id3, id4)
	w.skill = skill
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
	check("KO record: a throw", w.botRoot:GetAttribute("KOParried") == false)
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
	check("KO record: a parried disc", w.botRoot:GetAttribute("KOParried") == true)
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

-- The other skills in the slot of the dash (contract 26.4)
local function skillWorld(skill: string): any
	return liveWorld(nil, nil, nil, skill)
end
do
	local w = skillWorld("skill_leap")
	w.tap("DashAction")
	check("leap goes up", w.root.AssemblyLinearVelocity.Y > 50, w.root.AssemblyLinearVelocity)
	check("leap cooldown", math.abs(w.root:GetAttribute("DashReadyAt") - w.now - 4) < 0.1)
	w.space:Destroy()

	w = skillWorld("skill_sprint")
	w.tap("DashAction")
	w.run(0.1)
	check("sprint is faster", w.humanoid.WalkSpeed > Config.ArenaWalkSpeed * 1.4, w.humanoid.WalkSpeed)
	w.run(2.1)
	check("sprint ends", w.humanoid.WalkSpeed == Config.ArenaWalkSpeed, w.humanoid.WalkSpeed)
	w.space:Destroy()

	w = skillWorld("skill_blink")
	w.tap("DashAction")
	check("blink is quicker than a dash", w.root.AssemblyLinearVelocity.Magnitude > Config.DashSpeed * 1.3)
	w.run(0.2)
	check("blink stops", w.root.AssemblyLinearVelocity.Magnitude <= Config.ArenaWalkSpeed + 0.1)
	w.space:Destroy()

	local plain = skillWorld("skill_dash")
	plain.tap("ThrowAction")
	plain.run(Config.ThrowWindup)
	local speed = plain.disc1:GetAttribute("Speed")
	plain.space:Destroy()
	w = skillWorld("skill_power")
	w.tap("DashAction")
	check("power stays on the spot", w.root.AssemblyLinearVelocity.Magnitude < 1)
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup)
	check("power throw", w.disc1:GetAttribute("Speed") > speed * 1.2, `{w.disc1:GetAttribute("Speed")} against {speed}`)
	check("the charge is gone", (w.root:GetAttribute("Charge") or "") == "")
	w.space:Destroy()

	w = skillWorld("skill_ricochet")
	w.tap("DashAction")
	w.run(5.2)
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup)
	check("a charge runs out", w.disc1:GetAttribute("MaxBounces") == Config.MaxBounces, w.disc1:GetAttribute("MaxBounces"))
	w.space:Destroy()
	w = skillWorld("skill_ricochet")
	w.tap("DashAction")
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup)
	check("ricochet throw", w.disc1:GetAttribute("MaxBounces") == Config.MaxBounces + 3, w.disc1:GetAttribute("MaxBounces"))
	w.space:Destroy()

	w = skillWorld("skill_recall")
	w.tap("DashAction")
	check("recall waits for a disc in the air", w.root:GetAttribute("DashSeq") == 0)
	w.input.AimAction = east
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup + 2 * STEP)
	check("disc is out", w.disc1:GetAttribute("State") == "Flying")
	w.tap("DashAction")
	w.run(STEP)
	check("recall brings it back", w.disc1:GetAttribute("State") ~= "Flying" and w.root:GetAttribute("DashSeq") == 1, w.disc1:GetAttribute("State"))
	w.space:Destroy()

	w = newWorld(true)
	w.skill = "skill_leap"
	w.match:SetAttribute("Tutorial", true)
	w.run(1.1)
	check("the tutorial teaches the dash", w.root:GetAttribute("Skill") == "skill_dash")
	check("bots dash", w.botRoot:GetAttribute("Skill") == "skill_dash")
	w.space:Destroy()
end

-- Camera lock in the lobby (contract 24.2): the body follows the view, and the dash key does nothing there.
do
	local w = liveWorld()
	w.match:SetAttribute("Slot1", 0)
	w.input.AimAction = Vector3.new(1, -0.4, 0).Unit
	w.run(2 * STEP)
	check("lobby: free body", w.humanoid.AutoRotate and w.root.CFrame.LookVector.X < 0.5, w.root.CFrame.LookVector)
	w.input.FaceAction = true
	w.run(2 * STEP)
	check("lobby lock: the body faces the view", w.root.CFrame.LookVector.X > 0.999 and not w.humanoid.AutoRotate)
	check("lobby lock: lobby speed", w.humanoid.WalkSpeed == Config.LobbyWalkSpeed, w.humanoid.WalkSpeed)
	w.tap("DashAction")
	check("lobby: no dash", (w.root:GetAttribute("DashSeq") or 0) == 0)
	w.input.FaceAction = false
	w.run(2 * STEP)
	check("lobby lock off", w.humanoid.AutoRotate)
	w.space:Destroy()
end

-- Keys (contract 24.1): the first one is the one the screens name.
do
	local keys: { [string]: { Enum.KeyCode } } = {}
	for _, name in { "Discs", "Movement" } do
		local source = (ReplicatedStorage :: any).Simulation[name]:Clone()
		for found, list in string.gmatch(source.Source, 'Name = "(%w+)",%s+Type = [%w%.]+,%s+Keys = {([^}]*)}') do
			local out = {}
			for key in string.gmatch(list, "KeyCode%.(%w+)") do
				table.insert(out, (Enum.KeyCode :: any)[key])
			end
			keys[found] = out
		end
	end
	check("parry keys", keys.ParryAction[1] == Enum.KeyCode.MouseRightButton and table.find(keys.ParryAction, Enum.KeyCode.F) ~= nil)
	check("dash keys", keys.DashAction[1] == Enum.KeyCode.LeftShift and table.find(keys.DashAction, Enum.KeyCode.Q) ~= nil)
	check("the default shift lock stays off", game:GetService("StarterPlayer").EnableMouseLockOption == false)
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
	w.disc2.CFrame = CFrame.new(0, 3, -20)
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

-- Puts a disc in flight by hand
local function setFlying(disc: BasePart, attackSlot: number, position: Vector3, dir: Vector3)
	disc:SetAttribute("State", "Flying")
	disc:SetAttribute("AttackSlot", attackSlot)
	disc:SetAttribute("Dir", dir)
	disc:SetAttribute("Speed", Config.DiscSpeed)
	disc:SetAttribute("Bounces", 0)
	disc.CFrame = CFrame.new(position.X, 3, position.Z)
end

local PLAYER3_ID, BOT4_ID = 8, -1002

-- 2v2: teammates are safe and cannot parry, someone who is out can do nothing, the others play on
do
	local w = liveWorld("2v2", PLAYER3_ID, BOT4_ID)
	check("2v2 spawns", w.root3.Position.X == 12 and w.root4.Position.Z == 30, w.root3.Position)
	check("2v2 all can walk", w.humanoid3.WalkSpeed == Config.ArenaWalkSpeed and w.humanoid4.WalkSpeed == Config.ArenaWalkSpeed)
	w.root3.CFrame = CFrame.new(0, w.root3.Position.Y, -15) -- teammate in the line of fire
	w.input.ThrowAction = true
	w.run(STEP)
	w.input3.ParryAction = true
	local hit = w.runUntil(function()
		return w.botRoot:GetAttribute("KO") == true
	end, 2)
	check("teammate is not hit", hit and w.root3:GetAttribute("KO") == false and w.root3:GetAttribute("KOSeq") == 0)
	check("teammate cannot parry it", w.disc1:GetAttribute("ParrySeq") == nil, w.disc1:GetAttribute("ParrySeq"))
	check("KO is counted once", w.botRoot:GetAttribute("KOSeq") == 1 and w.botRoot:GetAttribute("KOBySlot") == 1)
	w.input.ThrowAction, w.input3.ParryAction = false, false

	w.intents.setBot(BOT_ID, { move = east, aim = north, throw = true, parry = true, dash = true })
	w.run(Config.ThrowWindup + 2 * STEP)
	check("out: no throw", w.disc2:GetAttribute("State") == "Held" and w.disc2:GetAttribute("ThrowSeq") == nil)
	check(
		"out: no parry, dash or walk",
		w.botRoot:GetAttribute("ParryUntil") == 0
			and w.botRoot:GetAttribute("DashSeq") == 0
			and w.botHumanoid.WalkSpeed == 0
	)
	w.run(Config.PracticeRevive + 1)
	check("out until the round ends", w.botRoot:GetAttribute("KO") == true)

	-- The bot that is left throws at player 3, who parries it across at bot 2's side
	w.root3.CFrame = CFrame.new(12, w.root3.Position.Y, -30)
	w.input3.AimAction = south
	w.intents.setBot(BOT4_ID, { aim = north, throw = true })
	w.runUntil(function()
		return w.disc4:GetAttribute("State") == "Flying" and w.disc4.Position.Z < -30 + Config.ParryRadius + 5
	end, 3)
	w.input3.ParryAction = true
	w.runUntil(function()
		return w.disc4:GetAttribute("ParrySeq") == 1
	end, Config.ParryWindow)
	check("slot 3 parries slot 4", w.disc4:GetAttribute("AttackSlot") == 3 and w.root3:GetAttribute("KO") == false)
	w.root.CFrame = CFrame.new(12, w.root.Position.Y, -10)
	local ownerHit = w.runUntil(function()
		return w.root4:GetAttribute("KO") == true
	end, 2)
	check("parried disc counts for the parrying team", ownerHit and w.root4:GetAttribute("KOBySlot") == 3)
	check("parried disc passes the new teammate", w.root:GetAttribute("KO") == false)
	w.runUntil(function()
		return w.disc4:GetAttribute("State") == "Held"
	end, 2)
	check("parried disc goes back to its owner", w.disc4:GetAttribute("AttackSlot") == 4 and w.disc4:GetAttribute("State") == "Held")
	w.space:Destroy()
end

-- 2v2: the attack of someone who is out is called back, a parried disc belongs to the one who parried
do
	local w = liveWorld("2v2", PLAYER3_ID, BOT4_ID)
	setFlying(w.disc1, 1, Vector3.new(0, 0, 0), south)
	setFlying(w.disc2, 1, Vector3.new(-10, 0, 0), south)
	setFlying(w.disc4, 3, Vector3.new(20, 0, 0), north)
	w.intents.forceKO(PLAYER_ID)
	w.intents.forceKO(BOT4_ID)
	w.run(2 * STEP)
	check("disc of someone out returns", w.disc1:GetAttribute("State") == "Returning", w.disc1:GetAttribute("State"))
	check("disc they parried returns too", w.disc2:GetAttribute("State") == "Returning")
	check("owner out, attacker in: flies on", w.disc4:GetAttribute("State") == "Flying")
	w.runUntil(function()
		return w.disc1:GetAttribute("State") == "Held" and w.disc2:GetAttribute("State") == "Held"
	end, 2)
	check("called back discs reach their owners", w.disc1:GetAttribute("AttackSlot") == 1 and w.disc2:GetAttribute("AttackSlot") == 2)
	check("nobody was hit by them", w.botRoot:GetAttribute("KO") == false and w.root3:GetAttribute("KO") == false)
	w.space:Destroy()

	w = liveWorld()
	setFlying(w.disc1, 1, w.botRoot.Position - south * (Config.HitRadius + 0.5), south)
	setFlying(w.disc2, 2, w.root.Position - north * (Config.HitRadius + 0.5), north)
	w.run(STEP)
	check("a person gets the grace, a bot does not", w.root:GetAttribute("KO") ~= true and w.botRoot:GetAttribute("KO") == true)
	w.run(Config.ParryGrace + STEP)
	check("both can go out together", w.root:GetAttribute("KO") == true and w.botRoot:GetAttribute("KO") == true)
	w.space:Destroy()
end

-- Parry timing (contract 18.1): a disc comes from 50 studs away, the press moves one step at a time.
-- `accepted` is the length of the time in which a press turns the disc back.
for _, speed in { Config.PracticeDiscSpeed, Config.DiscSpeed, Config.MaxDiscSpeed } do
	local accepted, first, last, holes = 0, nil :: number?, nil :: number?, 0
	local touch = (50 - Config.HitRadius) / speed
	for press = 0, math.ceil((touch + 0.25) / STEP) do
		local w = liveWorld()
		setFlying(w.disc2, 2, w.root.Position - north * 50, north)
		w.disc2:SetAttribute("Speed", speed)
		w.run(press * STEP)
		w.tap("ParryAction")
		w.run(Config.ParryWindow + Config.ParryGrace + 2 * STEP)
		if w.disc2:GetAttribute("ParrySeq") == 1 and w.root:GetAttribute("KO") ~= true then
			accepted += STEP
			holes += if last and press - last > 1 then 1 else 0
			first, last = first or press, press
		end
		w.space:Destroy()
	end
	local want = Config.ParryWindow + Config.ParryGrace
	table.insert(result.messages, string.format("info: at speed %d a parry counts for %.2f s, from %.2f s before the touch to %.2f s after", speed, accepted, touch - (first or 0) * STEP, (last or 0) * STEP - touch))
	check(`parry time at speed {speed}`, holes == 0 and accepted > math.min(want, touch + Config.ParryGrace) - 3 * STEP, accepted)
end

-- The grace: a late press saves, no press is a KO by the thrower, a locked parry gets no grace
do
	local function touched(): any
		local w = liveWorld()
		setFlying(w.disc2, 2, w.root.Position - north * (Config.HitRadius + 0.5), north)
		return w
	end
	local w = touched()
	w.run(3 * STEP)
	check("the disc waits at the touch", (w.disc2:GetAttribute("StrikeAt") or 0) > 0 and w.root:GetAttribute("KO") ~= true)
	w.tap("ParryAction")
	check("a late press parries", w.disc2:GetAttribute("ParrySeq") == 1 and w.disc2:GetAttribute("AttackSlot") == 1 and w.disc2:GetAttribute("StrikeAt") == 0)
	w.run(0.3)
	check("and nobody is out", w.root:GetAttribute("KO") ~= true)
	w.space:Destroy()

	w = touched()
	w.run(Config.ParryGrace + 3 * STEP)
	check("without a press the hit lands", w.root:GetAttribute("KO") == true and w.root:GetAttribute("KOBySlot") == 2 and w.disc2:GetAttribute("HitSeq") == 1)
	check("the disc goes home", w.disc2:GetAttribute("State") == "Returning" and w.disc2:GetAttribute("StrikeAt") == 0)
	w.space:Destroy()

	w = liveWorld()
	w.tap("ParryAction")
	w.run(Config.ParryWindow + 2 * STEP)
	setFlying(w.disc2, 2, w.root.Position - north * (Config.HitRadius + 0.5), north)
	w.run(2 * STEP)
	check("no grace while the parry is locked", w.root:GetAttribute("KO") == true)
	w.space:Destroy()

	w = touched()
	w.isServer = false
	w.run(Config.ParryGrace + 5 * STEP)
	check("the client never decides the hit", w.root:GetAttribute("KO") ~= true)
	w.space:Destroy()
end

-- 2v2 with a person and three bots, everybody fighting for a while
do
	local ids = { PLAYER_ID, BOT_ID, -1003, BOT4_ID }
	local w = liveWorld("2v2", -1003, BOT4_ID)
	local roots = { w.root, w.botRoot, w.root3, w.root4 }
	local random = Random.new(5)
	local badDisc, friendly, rounds, doubleCount = 0, 0, 0, 0
	local seen = { 0, 0, 0, 0 }
	for round = 2, 41 do
		for _ = 1, 240 do
			for slot = 2, 4 do
				local foe = roots[(slot % 2) + 1 + 2 * random:NextInteger(0, 1)]
				w.intents.setBot(ids[slot], {
					move = Vector3.new(random:NextNumber(-1, 1), 0, random:NextNumber(-1, 1)),
					aim = (foe.Position - roots[slot].Position).Unit,
					throw = random:NextNumber() < 0.02,
					parry = random:NextNumber() < 0.02,
					dash = random:NextNumber() < 0.01,
				})
			end
			w.input.ThrowAction = random:NextNumber() < 0.05
			w.input.ParryAction = random:NextNumber() < 0.05
			w.run(STEP)
			for slot = 1, 4 do
				local p = w["disc" .. slot].Position
				if w["disc" .. slot]:GetAttribute("State") == "Flying" and (math.abs(p.X) > Config.ArenaWidth / 2 or math.abs(p.Z) > Config.ArenaLength / 2) then
					badDisc += 1
				end
				local count = roots[slot]:GetAttribute("KOSeq")
				if count > seen[slot] then
					doubleCount += if count > seen[slot] + 1 then 1 else 0
					friendly += if roots[slot]:GetAttribute("KOBySlot") % 2 == slot % 2 then 1 else 0
					seen[slot] = count
				end
			end
			local out1 = roots[1]:GetAttribute("KO") and roots[3]:GetAttribute("KO")
			local out2 = roots[2]:GetAttribute("KO") and roots[4]:GetAttribute("KO")
			if out1 or out2 then
				rounds += 1
				break
			end
		end
		w.match:SetAttribute("RoundId", round)
		w.match:SetAttribute("LiveAt", w.now + 0.1)
		w.run(0.2)
	end
	check("mixed 2v2 finishes rounds", rounds >= 16, rounds) -- random play ends 8 to 17 of 20, by the seed
	check("mixed 2v2 has no friendly KO", friendly == 0, friendly)
	check("mixed 2v2 counts every KO once", doubleCount == 0, doubleCount)
	check("mixed 2v2 keeps discs inside", badDisc == 0, badDisc)
	w.space:Destroy()
end

-- Result: nobody acts, discs are back in hand, nobody is moved. Then a rematch without Loading
do
	local w = liveWorld()
	w.input.AimAction = east
	w.tap("DashAction")
	w.tap("ParryAction")
	w.intents.forceKO(BOT_ID)
	w.run(0.3)
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup + 2 * STEP)
	check("before the result a disc flies", w.disc1:GetAttribute("State") == "Flying")
	setFlying(w.disc2, 2, Vector3.new(0, 0, 0), north)
	w.disc2:SetAttribute("State", "Returning")
	w.root.CFrame += Vector3.new(5, 0, 4)
	local before = w.root.CFrame
	w.match:SetAttribute("Phase", "Result")
	w.run(STEP)
	check(
		"result takes the discs back at once",
		w.disc1:GetAttribute("State") == "Held" and w.disc2:GetAttribute("State") == "Held"
	)
	w.input.AimAction = north
	local dashes = w.root:GetAttribute("DashSeq")
	w.run(Config.DashCooldown)
	w.tap("DashAction")
	w.tap("ParryAction")
	w.tap("ThrowAction")
	w.intents.forceThrow(PLAYER_ID, south)
	w.run(0.5)
	check("result blocks throws", w.disc1:GetAttribute("State") == "Held" and w.root:GetAttribute("ThrowAt") == 0)
	check("result blocks parry and dash", w.root:GetAttribute("ParryUntil") == 0 and w.root:GetAttribute("DashSeq") == dashes)
	check("result stops walking", w.humanoid.WalkSpeed == 0 and w.botHumanoid.WalkSpeed == 0)
	check("result moves nobody", (w.root.Position - before.Position).Magnitude < 0.01, w.root.Position)
	check("result keeps the facing", w.root.CFrame.LookVector:Dot(before.LookVector) > 0.999, w.root.CFrame.LookVector)
	check("loser stays down", w.botRoot:GetAttribute("KO") == true)

	w.root:SetAttribute("DashReadyAt", w.now + 100)
	w.root:SetAttribute("ParryReadyAt", w.now + 100)
	w.match:SetAttribute("RoundId", 9)
	w.match:SetAttribute("LiveAt", w.now + 1)
	w.match:SetAttribute("SuddenAt", w.now + 1 + Config.SuddenDeathAfter)
	w.match:SetAttribute("Phase", "Round")
	w.run(STEP)
	check("rematch: back at the spawns", w.root.Position.X == 0 and w.root.Position.Z == -30, w.root.Position)
	check("rematch: KO cleared", w.botRoot:GetAttribute("KO") == false and w.botRoot:GetAttribute("KOBySlot") == 0)
	check("rematch: timers cleared", w.root:GetAttribute("DashReadyAt") == 0 and w.root:GetAttribute("ParryReadyAt") == 0)
	check("rematch: discs reset", w.disc1:GetAttribute("RoundSeen") == 9 and w.disc1:GetAttribute("State") == "Held")
	w.tap("ThrowAction")
	w.run(0.5)
	check("rematch: countdown locks", w.disc1:GetAttribute("State") == "Held" and w.humanoid.WalkSpeed == 0)
	check("rematch: countdown facing", w.root.CFrame.LookVector:Dot(south) > 0.999)
	w.run(0.6)
	w.input.AimAction = south
	w.tap("ThrowAction")
	local hit = w.runUntil(function()
		return w.botRoot:GetAttribute("KO") == true
	end, 2)
	check("rematch: the fight works", hit and w.botRoot:GetAttribute("KOBySlot") == 1)
	w.space:Destroy()

	w = liveWorld()
	w.isServer = false
	setFlying(w.disc1, 1, Vector3.zero, south)
	w.match:SetAttribute("Phase", "Result")
	w.run(STEP)
	check("client takes the disc back too", w.disc1:GetAttribute("State") == "Held")
	w.space:Destroy()
end

-- Practice: slow bot disc, revival, no sudden death
do
	local w = liveWorld("Practice")
	w.root.CFrame += Vector3.new(0, 0, 3)
	w.intents.setBot(BOT_ID, { aim = north, throw = true })
	w.run(Config.ThrowWindup + 2 * STEP)
	check("practice bot throws slowly", w.disc2:GetAttribute("Speed") == Config.PracticeDiscSpeed, w.disc2:GetAttribute("Speed"))
	w.tap("DashAction")
	w.root.CFrame = CFrame.new(0, w.root.Position.Y, -27)
	w.runUntil(function()
		return w.root:GetAttribute("KO") == true
	end, 3)
	local koTime = w.now
	local fellAt = w.root.Position
	check("practice KO record", w.root:GetAttribute("KOSeq") == 1 and w.root:GetAttribute("KOBySlot") == 2)
	w.input.ThrowAction = true -- held through the whole break
	w.run(Config.PracticeRevive - 2 * STEP)
	check("practice KO lasts", w.root:GetAttribute("KO") == true and w.humanoid.WalkSpeed == 0)
	w.runUntil(function()
		return w.root:GetAttribute("KO") == false
	end, 1)
	check("revived on time", math.abs(w.now - koTime - Config.PracticeRevive) < 1.5 * STEP, w.now - koTime)
	check("revived where they fell", (w.root.Position - fellAt).Magnitude < 0.01, w.root.Position)
	check("revived with fresh timers", w.root:GetAttribute("DashReadyAt") == 0 and w.root:GetAttribute("ParryReadyAt") == 0)
	check("revival keeps the KO record", w.root:GetAttribute("KOSeq") == 1 and w.root:GetAttribute("KOBySlot") == 2)
	w.run(0.3)
	check("a held button does not throw after revival", w.disc1:GetAttribute("State") == "Held")
	w.input.ThrowAction = false
	w.run(STEP)

	w.botRoot.CFrame = CFrame.new(4, w.botRoot.Position.Y, 20)
	w.input.AimAction = ((w.botRoot.Position - w.root.Position) * Vector3.new(1, 0, 1)).Unit
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup)
	check("a person throws at full speed", w.disc1:GetAttribute("Speed") == Config.DiscSpeed, w.disc1:GetAttribute("Speed"))
	w.runUntil(function()
		return w.botRoot:GetAttribute("KO") == true
	end, 2)
	check("practice direct hit record", w.botRoot:GetAttribute("KOSeq") == 1 and w.botRoot:GetAttribute("KOBounces") == 0)
	setFlying(w.disc2, 1, Vector3.new(-10, 0, 0), north)
	w.disc2:SetAttribute("Speed", 1)
	w.run(Config.PracticeRevive + 2 * STEP)
	local at = w.botRoot.Position
	check("bot is back at its spawn", w.botRoot:GetAttribute("KO") == false and at.X == 0 and at.Z == 30, at)
	check("revival returns the disc", w.disc2:GetAttribute("State") == "Held" and w.disc2:GetAttribute("AttackSlot") == 2)
	check("phase is still Round", w.match:GetAttribute("Phase") == "Round")

	w.match:SetAttribute("SuddenAt", w.now - 1)
	w.runUntil(function()
		return w.disc1:GetAttribute("State") == "Held"
	end, 3)
	w.input.AimAction = east
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup)
	check(
		"no sudden death in practice",
		w.disc1:GetAttribute("MaxBounces") == Config.MaxBounces and w.disc1:GetAttribute("Speed") == Config.DiscSpeed
	)
	w.space:Destroy()

	-- Parry in practice: the usual multiplier on the slow disc
	w = liveWorld("Practice")
	w.intents.setBot(BOT_ID, { aim = north, throw = true })
	w.runUntil(function()
		return w.disc2:GetAttribute("State") == "Flying" and w.disc2.Position.Z < -30 + Config.ParryRadius + 3
	end, 3)
	w.tap("ParryAction")
	w.run(0.1)
	check(
		"practice parry speed",
		w.disc2:GetAttribute("ParrySeq") == 1
			and math.abs(w.disc2:GetAttribute("Speed") - Config.PracticeDiscSpeed * Config.ParrySpeedMul) < 1e-3,
		w.disc2:GetAttribute("Speed")
	)
	w.space:Destroy()
end

-- Real casts through the whole simulation: a pillar throws the disc back, a turned block sends it sideways
do
	local w = liveWorld()
	local pillar = Instance.new("Part")
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Anchored = true
	pillar.Size = Vector3.new(10, 4, 4)
	pillar.CFrame = CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, math.pi / 2)
	pillar.Parent = w.walls
	w.tap("ThrowAction")
	w.runUntil(function()
		return w.disc1:GetAttribute("BounceSeq") == 1
	end, 2)
	check("pillar bounce", w.disc1:GetAttribute("Dir"):Dot(north) > 0.999, w.disc1:GetAttribute("Dir"))
	check("pillar shields", w.botRoot:GetAttribute("KO") == false)
	pillar:Destroy()
	w.space:Destroy()

	w = liveWorld()
	local slab = Instance.new("Part")
	slab.Anchored = true
	slab.Size = Vector3.new(14, 10, 1)
	slab.CFrame = CFrame.new(0, 5, 0) * CFrame.Angles(0, math.rad(45), 0)
	slab.Parent = w.walls
	w.tap("ThrowAction")
	w.runUntil(function()
		return w.disc1:GetAttribute("BounceSeq") == 1
	end, 2)
	check("slanted bounce", math.abs(w.disc1:GetAttribute("Dir").Z) < 0.01, w.disc1:GetAttribute("Dir"))
	w.space:Destroy()
end

-- Up and down: discs go where the thrower looks, bounce off the floor and pass under a jump
do
	local function floorIn(w: any)
		local floor = Instance.new("Part")
		floor.Name = "Ground"
		floor.Anchored = true
		floor.Size = Vector3.new(Config.ArenaWidth, 2, Config.ArenaLength)
		floor.CFrame = CFrame.new(0, -1, 0)
		floor.Parent = w.walls
	end

	local w = liveWorld()
	floorIn(w)
	w.input.AimAction = Vector3.new(0, 0.6, 0.8)
	w.run(STEP)
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup + 0.2)
	local dir = w.disc1:GetAttribute("Dir")
	check("a throw keeps its rise", math.abs(dir.Y - 0.6) < 1e-3 and w.disc1.Position.Y > 10, w.disc1.Position)
	check("the body stays upright", math.abs(w.root.CFrame.LookVector.Y) < 1e-3, w.root.CFrame.LookVector)
	w.run(0.5)
	check("a high disc misses", w.botRoot:GetAttribute("KO") == false)
	w.space:Destroy()

	w = liveWorld()
	floorIn(w)
	-- Down to the floor halfway, then up into the other one
	w.input.AimAction = (Vector3.new(0, 1.2, 0) - (w.root.Position + Config.Hand)).Unit
	w.run(STEP)
	w.tap("ThrowAction")
	w.run(Config.ThrowWindup + 1)
	check("off the floor into the enemy", w.botRoot:GetAttribute("KO") == true and w.botRoot:GetAttribute("KOBounces") == 1, w.botRoot:GetAttribute("KOBounces"))
	w.space:Destroy()

	for _, case in { { 0, true }, { 6.5, false }, { 3.5, true } } do
		w = liveWorld()
		floorIn(w)
		w.botRoot.Anchored = true
		w.botRoot.CFrame += Vector3.yAxis * case[1]
		w.tap("ThrowAction")
		w.run(Config.ThrowWindup + 0.9)
		check("flat throw at a body " .. case[1] .. " studs up", w.botRoot:GetAttribute("KO") == case[2])
		w.space:Destroy()
	end
end

return result
