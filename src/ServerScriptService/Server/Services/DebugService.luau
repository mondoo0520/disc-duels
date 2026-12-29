--!strict
-- Studio-only test hook: ServerStorage.DD_Debug:Invoke(op, a, b).
-- Failed calls return false (or nil for StartBotMatch) and a reason.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local MatchService = require(script.Parent.MatchService)

local SLOT_COUNT = 4

local DebugService = {}

type Op = (a: any, b: any) -> (any, string?)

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
					return flatten(root.Position - myRoot.Position)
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
		local aim = if typeof(dir) == "Vector3" then flatten(dir) else directionToOpponent(folder, slot)
		if not aim then
			return false, "no direction"
		end
		ServerIntents.forceThrow(id, aim)
		return true
	end

	local ops: { [string]: Op } = {
		StartBotMatch = function(userId)
			local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
			if not player then
				return nil, "no such player"
			end
			return MatchService.startBotMatch(player)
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
			local folder = if typeof(matchName) == "string" then workspace.Matches:FindFirstChild(matchName) else nil
			if not folder then
				return false, "no such match"
			end
			for slot = 1, SLOT_COUNT do
				local id = folder:GetAttribute("Slot" .. slot) :: number
				if id < 0 and not MatchState.getPlayer(id) then
					return throwFrom(id, dir)
				end
			end
			return false, "no bot in this match"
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
	}

	local hook = Instance.new("BindableFunction")
	hook.Name = "DD_Debug"
	hook.OnInvoke = function(op: any, a: any, b: any): (any, string?)
		local run = ops[op]
		if not run then
			return false, "unknown op"
		end
		return run(a, b)
	end
	hook.Parent = ServerStorage
end

return DebugService
