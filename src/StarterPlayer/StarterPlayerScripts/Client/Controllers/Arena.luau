--!strict
-- Tracks the local player's match and tells the server when its arena has streamed in.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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

local function isLoaded(match: Folder): boolean
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild(match.Name)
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
