--!strict
-- Our loading screen instead of the Roblox one. It closes as soon as the lobby can be played: the place is loaded,
-- the pictures of the first view are here, the character stands and the saved data is known. Never longer than LIMIT.
-- A new player goes on into the tutorial (Client.Controllers.Tutorial), so the screen waits for that match.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local Workspace = game:GetService("Workspace")

local LIMIT = 10 -- seconds, whatever is still missing
local SHORTEST = 1.5 -- no flicker on a fast computer
local PRELOAD_TIME = 4
local MESHES = 40 -- different meshes of the lobby at most
local POLL = 0.1

local LoadingScreen = (require :: any)(ReplicatedFirst:WaitForChild("LoadingScreen"))
LoadingScreen.show("boot", "로비", "원반 하나 챙겨서 들어가는 중", LIMIT, true)
ReplicatedFirst:RemoveDefaultLoadingScreen()
local beganAt = os.clock()

-- The large shapes of the first view, one part per mesh. The rest streams in while playing.
local function preloadLobby()
	local lobby = Workspace:WaitForChild("Lobby", LIMIT)
	if not lobby then
		return
	end
	local list: { Instance } = {}
	local seen: { [string]: boolean } = {}
	for _, object in lobby:GetDescendants() do
		if object:IsA("MeshPart") and not seen[object.MeshId] and #list < MESHES then
			seen[object.MeshId] = true
			table.insert(list, object)
		end
	end
	local done = false
	task.spawn(function()
		ContentProvider:PreloadAsync(list)
		done = true
	end)
	local giveUp = os.clock() + PRELOAD_TIME
	while not done and os.clock() < giveUp do
		task.wait(POLL)
	end
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
preloadLobby()

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
character:WaitForChild("HumanoidRootPart", LIMIT)

-- The screen closes by itself after LIMIT, so these waits only have to end some day.
local giveUp = beganAt + LIMIT
while player:GetAttribute("TutorialDone") == nil and os.clock() < giveUp do
	task.wait(POLL)
end
if player:GetAttribute("TutorialDone") == false then
	while (player:GetAttribute("TutorialStep") or 0) == 0 and os.clock() < giveUp do
		task.wait(POLL)
	end
	task.wait(0.3) -- Controllers.Transition takes over
end
task.wait(math.max(0, SHORTEST - (os.clock() - beganAt)))
LoadingScreen.hide("boot")
