--!strict
-- Takes the player to a duel pad: the play window and the mission list call Travel.go (contract 18.2).
-- The server picks the pad and moves the character. The view turns once the character has arrived.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Arena = require(script.Parent:WaitForChild("Arena")) :: any
local Camera = require(script.Parent:WaitForChild("Camera")) :: any

local REQUEST_GAP = 1 -- the server takes one request per second
local ARRIVE_TIME = 2 -- seconds to wait for the character
local ARRIVE_RADIUS = 8

local Travel = {}

-- Pads of each target: PadMode and, for bot pads, BotLevel.
Travel.TARGETS = {
	Practice = { mode = "Practice" },
	BotEasy = { mode = "Bot", level = 1 },
	BotHard = { mode = "Bot", level = 3 },
	Duel1v1 = { mode = "1v1" },
	Duel2v2 = { mode = "2v2" },
} :: { [string]: { mode: string, level: number? } }

local lastRequest = -math.huge
local listening = false

local function getRemote(): RemoteEvent
	return ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("TravelRequest") :: RemoteEvent
end

-- The answer tells where the character stands and which way the pad faces.
local function onArrive(position: any, face: any)
	if typeof(position) ~= "Vector3" or typeof(face) ~= "Vector3" then
		return
	end
	local giveUp = os.clock() + ARRIVE_TIME
	while os.clock() < giveUp and Arena.current() == nil do
		local root = Arena.localRoot()
		local camera = Workspace.CurrentCamera
		if root and camera and (root.Position - position).Magnitude <= ARRIVE_RADIUS then
			task.wait() -- the camera follows the character first
			Camera.turnTo(face)
			return
		end
		task.wait()
	end
end

function Travel.go(target: string): boolean
	local now = os.clock()
	if not Travel.TARGETS[target] or now - lastRequest < REQUEST_GAP or Arena.current() then
		return false
	end
	lastRequest = now
	local remote = getRemote()
	if not listening then
		listening = true
		remote.OnClientEvent:Connect(onArrive)
	end
	remote:FireServer(target)
	return true
end

function Travel.matches(pad: Instance, target: string): boolean
	local want = Travel.TARGETS[target]
	return want ~= nil
		and pad:GetAttribute("PadMode") == want.mode
		and (want.level == nil or pad:GetAttribute("BotLevel") == want.level)
end

-- People who wait on the pads of this target.
function Travel.waiting(target: string): number
	local lobby = Workspace:FindFirstChild("Lobby")
	local pads = lobby and lobby:FindFirstChild("Pads")
	local people = 0
	for _, pad in if pads then pads:GetChildren() else {} do
		if Travel.matches(pad, target) then
			for _, name in { "CountA", "CountB" } do
				local count = pad:GetAttribute(name)
				people += if type(count) == "number" then count else 0
			end
		end
	end
	return people
end

return Travel
