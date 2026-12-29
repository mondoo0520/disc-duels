--!strict
-- Tracks the local player's match and tells the server when its arena has streamed in.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))

local LOOKUP_INTERVAL = 0.1
local CHECK_INTERVAL = 0.6 -- the server accepts two ArenaReady calls per second
local RESEND_INTERVAL = 2
local SLOT_NAMES = { "Slot1", "Slot2", "Slot3", "Slot4" }

local player = Players.LocalPlayer
local started = false
local lastLookup = -math.huge
local cachedMatch: Folder? = nil
local cachedSlot: number? = nil

local Arena = {}

-- Match folder and slot of the local player. Cached, so it is safe to call every frame.
function Arena.current(): (Folder?, number?)
	local now = os.clock()
	local match = cachedMatch
	if now - lastLookup >= LOOKUP_INTERVAL or (match and not match:IsDescendantOf(Workspace)) then
		lastLookup = now
		cachedMatch, cachedSlot = MatchState.findByParticipant(player.UserId)
	end
	return cachedMatch, cachedSlot
end

-- Cloned arena model of a match, or nil while it streams in.
function Arena.model(match: Instance): Instance?
	local arenas = Workspace:FindFirstChild("Arenas")
	return arenas and arenas:FindFirstChild(match.Name)
end

-- HumanoidRootPart of the local character.
function Arena.localRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- One team has the winning score: the match result is on screen, nobody fights anymore.
function Arena.isDecided(match: Instance): boolean
	local score1, score2 = match:GetAttribute("Score1"), match:GetAttribute("Score2")
	return (type(score1) == "number" and score1 >= Config.WinScore)
		or (type(score2) == "number" and score2 >= Config.WinScore)
end

-- The local player is inside a match that still has rounds to play (loading and round breaks included).
function Arena.isFighting(match: Instance?): boolean
	if not match then
		return false
	end
	local phase = match:GetAttribute("Phase")
	return (phase == "Loading" or phase == "Round" or phase == "RoundEnd") and not Arena.isDecided(match)
end

local function isLoaded(match: Folder): boolean
	local arena = Arena.model(match)
	if not arena then
		return false
	end

	local floor = arena:FindFirstChild("Floor")
	if not floor or #floor:GetChildren() == 0 then
		return false
	end

	local walls = arena:FindFirstChild("Walls")
	if not walls or #walls:GetChildren() ~= match:GetAttribute("WallCount") then
		return false
	end

	local participants = 0
	for _, name in SLOT_NAMES do
		local id = match:GetAttribute(name)
		if type(id) == "number" and id ~= 0 then
			participants += 1
		end
	end

	local folder = match:FindFirstChild("Discs")
	if not folder then
		return false
	end
	local discs = 0
	for _, child in folder:GetChildren() do
		if child.Name == "Disc" then
			discs += 1
		end
	end
	return participants > 0 and discs == participants
end

function Arena.start()
	if started then
		return
	end
	started = true

	local ready =
		ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("ArenaReady") :: RemoteEvent

	task.spawn(function()
		local sentMatch: Folder? = nil
		local sentAt = 0
		while true do
			local match = Arena.current()
			if not match then
				sentMatch = nil
			else
				local now = os.clock()
				local resend = match:GetAttribute("Phase") == "Loading" and now - sentAt >= RESEND_INTERVAL
				if (sentMatch ~= match or resend) and isLoaded(match) then
					sentMatch = match
					sentAt = now
					ready:FireServer(match.Name)
				end
			end
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return Arena
