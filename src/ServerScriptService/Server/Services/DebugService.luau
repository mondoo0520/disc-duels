--!strict
-- Studio-only test hook: ServerStorage.DD_Debug:Invoke(op, ...), up to five arguments.
-- Failed calls return false (or nil for StartBotMatch) and a reason.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DuelPadService = require(script.Parent.DuelPadService)
local EquipService = require(script.Parent.EquipService)
local MatchRules = require(script.Parent.MatchRules)
local MatchService = require(script.Parent.MatchService)

local SLOT_COUNT = 4

local DebugService = {}

type Op = (a: any, b: any, c: any, d: any, e: any) -> (any, string?)

local function flatten(dir: Vector3): Vector3?
	local flat = Vector3.new(dir.X, 0, dir.Z)
	local length = flat.Magnitude
	-- length ~= length catches NaN
	if length ~= length or length == math.huge or length < 0.001 then
		return nil
	end
	return flat / length
end

function DebugService.start()
	if not RunService:IsStudio() or ServerStorage:FindFirstChild("DD_Debug") then
		return
	end

	local simulation = ReplicatedStorage:WaitForChild("Simulation")
	local requireAny = require :: any
	local MatchState = requireAny(simulation:WaitForChild("MatchState"))
	local ServerIntents = requireAny(simulation:WaitForChild("ServerIntents"))

	-- M4 services are looked up when used, so the hook also works when one of them is missing or broken.
	local function service(name: string): any
		local module = script.Parent:FindFirstChild(name)
		if not module then
			return nil
		end
		local ok, value = pcall(requireAny, module)
		return if ok then value else nil
	end

	local function person(userId: any): Player?
		return if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	end

	local function directionToOpponent(folder: Folder, slot: number): Vector3?
		local myRoot = MatchState.getRoot(folder:GetAttribute("Slot" .. slot)) :: BasePart?
		if not myRoot then
			return nil
		end
		local myTeam = folder:GetAttribute("Team" .. slot)
		for other = 1, SLOT_COUNT do
			local id = folder:GetAttribute("Slot" .. other) :: number
			if id ~= 0 and folder:GetAttribute("Team" .. other) ~= myTeam then
				local root = MatchState.getRoot(id) :: BasePart?
				if root then
					return (root.Position - myRoot.Position).Unit
				end
			end
		end
		return nil
	end

	local function throwFrom(id: number, dir: any): (boolean, string?)
		local folder, slot = MatchState.findByParticipant(id)
		if not folder then
			return false, "not in a match"
		end
		local aim = if typeof(dir) == "Vector3" then dir.Unit else directionToOpponent(folder, slot)
		if not aim or aim ~= aim then
			return false, "no direction"
		end
		ServerIntents.forceThrow(id, aim)
		return true
	end

	local function botOf(matchName: any): (number?, string?)
		local folder = if typeof(matchName) == "string" then workspace.Matches:FindFirstChild(matchName) else nil
		if not folder then
			return nil, "no such match"
		end
		for slot = 1, SLOT_COUNT do
			local id = folder:GetAttribute("Slot" .. slot) :: number
			if id < 0 and not MatchState.getPlayer(id) then
				return id, nil
			end
		end
		return nil, "no bot in this match"
	end

	local function isParticipant(id: any): boolean
		return typeof(id) == "number" and MatchState.findByParticipant(id) ~= nil
	end

	local ops: { [string]: Op } = {
		StartBotMatch = function(userId, difficulty, brain, arenaName, mode)
			local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
			if not player then
				return nil, "no such player"
			end
			if arenaName ~= nil and typeof(arenaName) ~= "string" then
				return nil, "arenaName must be a string"
			end
			if mode ~= nil and not MatchRules.isMode(mode) then
				return nil, "mode must be 1v1, 2v2 or Practice"
			end
			return MatchService.startBotMatch(player, difficulty, brain, arenaName, mode)
		end,
		PadState = function()
			return DuelPadService.getState()
		end,
		SkipResult = function(matchName, choice)
			if typeof(matchName) ~= "string" or (choice ~= "Rematch" and choice ~= "ToLobby") then
				return false, "needs a match name and Rematch or ToLobby"
			end
			if not MatchService.skipResult(matchName, choice) then
				return false, "no such match in its result stage"
			end
			return true
		end,
		State = function(matchName)
			return MatchService.getState(if typeof(matchName) == "string" then matchName else nil)
		end,
		PlayerThrow = function(userId, dir)
			if typeof(userId) ~= "number" then
				return false, "userId must be a number"
			end
			return throwFrom(userId, dir)
		end,
		BotThrow = function(matchName, dir)
			local botId, reason = botOf(matchName)
			if not botId then
				return false, reason
			end
			return throwFrom(botId, dir)
		end,
		SetBotBrain = function(matchName, on)
			if typeof(matchName) ~= "string" or typeof(on) ~= "boolean" then
				return false, "needs a match name and a boolean"
			end
			if not MatchService.setBotBrain(matchName, on) then
				return false, "no bot in this match"
			end
			return true
		end,
		PlayerParry = function(userId)
			if not isParticipant(userId) then
				return false, "not in a match"
			end
			ServerIntents.forceParry(userId)
			return true
		end,
		BotParry = function(matchName)
			local botId, reason = botOf(matchName)
			if not botId then
				return false, reason
			end
			ServerIntents.forceParry(botId)
			return true
		end,
		PlayerDash = function(userId, dir)
			if not isParticipant(userId) then
				return false, "not in a match"
			end
			ServerIntents.forceDash(userId, if typeof(dir) == "Vector3" then flatten(dir) else nil)
			return true
		end,
		SetEquip = function(id, kind, cosmeticId)
			if typeof(id) ~= "number" then
				return false, "id must be a number"
			end
			-- People wear it on the Player, bots on their Model.
			local holder: Instance? = MatchState.getPlayer(id)
			if not holder then
				local root = MatchState.getRoot(id) :: BasePart?
				holder = if root then root.Parent else nil
			end
			if not holder then
				return false, "no such participant"
			end
			if not EquipService.set(holder, kind, cosmeticId) then
				return false, "unknown kind or cosmetic id"
			end
			return true
		end,
		ForceKO = function(id)
			if typeof(id) ~= "number" or not MatchState.findByParticipant(id) then
				return false, "not in a match"
			end
			ServerIntents.forceKO(id)
			return true
		end,
		EndMatch = function(matchName)
			if typeof(matchName) ~= "string" or not MatchService.endMatch(matchName) then
				return false, "no such match"
			end
			return true
		end,
		-- Coins through the one grant function; reason "Debug" takes no multiplier and is not sent to analytics.
		GiveCoins = function(userId, amount)
			local player = person(userId)
			local rewards = service("RewardService")
			if not player or typeof(amount) ~= "number" then
				return false, "need a userId in the server and an amount"
			elseif not rewards then
				return false, "RewardService is not there"
			end
			return rewards.grant(player, "Debug", amount)
		end,
		-- The saved data of one person as JSON text.
		Profile = function(userId)
			local player = person(userId)
			local data = service("DataService")
			local profile = if player and data then data.get(player) else nil
			if not profile then
				return false, "no profile loaded"
			end
			local ok, text = pcall(HttpService.JSONEncode, HttpService, profile)
			return if ok then text else false, if ok then nil else tostring(text)
		end,
		ResetProfile = function(userId)
			local player = person(userId)
			local data, profiles = service("DataService"), service("Profile")
			if not player or not data or not profiles then
				return false, "no such player or no DataService"
			end
			return data.update(player, profiles.reset)
		end,
		-- Battle pass experience, as a match would give it.
		SeasonXp = function(userId, amount)
			local player = person(userId)
			local data, rules = service("DataService"), service("SeasonRules")
			if not player or not data or not rules or typeof(amount) ~= "number" then
				return false, "need a userId in the server and an amount"
			end
			return data.update(player, function(profile)
				rules.gain(profile, os.time(), amount)
			end)
		end,
		-- Pretends to own products, to see the paid rows: a list of keys, {} to go back. Studio only, like every op here.
		PretendOwn = function(userId, keys)
			local player = person(userId)
			local products = service("ProductService")
			if not player or not products or typeof(keys) ~= "table" then
				return false, "need a userId in the server and a list of keys"
			end
			products.pretend(player, keys)
			return true
		end,
		-- Any number of the growth part: "boost", "rebirth", "Skill" or "Emote" (boxes).
		SetGrowth = function(userId, field, value)
			local player = person(userId)
			local data = service("DataService")
			if not player or not data or typeof(value) ~= "number" then
				return false, "need a userId in the server, a field and a number"
			end
			return data.update(player, function(profile)
				if field == "Skill" or field == "Emote" then
					profile.boxes[field] = value
				elseif field == "boost" or field == "rebirth" then
					profile[field] = value
				end
			end)
		end,
		SetLevel = function(userId, level)
			local player = person(userId)
			local data, rules = service("DataService"), service("RewardRules")
			if not player or not data or not rules or typeof(level) ~= "number" then
				return false, "need a userId in the server and a level"
			end
			return data.update(player, function(profile)
				profile.xp = rules.xpForLevel(level)
			end)
		end,
	}

	local hook = Instance.new("BindableFunction")
	hook.Name = "DD_Debug"
	hook.OnInvoke = function(op: any, a: any, b: any, c: any, d: any, e: any): (any, string?)
		local run = ops[op]
		if not run then
			return false, "unknown op"
		end
		return run(a, b, c, d, e)
	end
	hook.Parent = ServerStorage
end

return DebugService
