--!strict
-- The winners dance on the result screen (contract 26.5): plays the animation of EquipEmote on everybody in the winning
-- team, bots too, from the moment the result begins until it ends. Roblox's own R15 animations; an R6 body stands still.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics)
local MatchState = (require :: any)(ReplicatedStorage.Simulation.MatchState)

local FADE = 0.2

local EmoteService = {}

local playing: { [Instance]: { AnimationTrack } } = {} -- by match folder
local started = false

local function stop(folder: Instance)
	for _, track in playing[folder] or {} do
		track:Stop(FADE)
		track:Destroy()
	end
	playing[folder] = nil
end

local function dance(folder: Folder)
	stop(folder)
	local winner = folder:GetAttribute("Winner")
	if type(winner) ~= "number" or winner == 0 then
		return
	end
	local tracks = {}
	playing[folder] = tracks
	for slot = 1, MatchState.MAX_SLOTS do
		local id = MatchState.idOf(folder, slot)
		local root = if id ~= 0 and MatchState.teamOf(folder, slot) == winner then MatchState.getRoot(id) else nil
		local body = root and root.Parent
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if not animator or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
			continue
		end
		local holder: Instance? = MatchState.getPlayer(id) or body
		local item = Cosmetics.get("Emote", holder and holder:GetAttribute("EquipEmote"))
		local animation = Instance.new("Animation")
		animation.AnimationId = item.look.animation
		local ok, track = pcall(animator.LoadAnimation, animator, animation)
		if ok and track then
			track.Priority = Enum.AnimationPriority.Action4
			track.Looped = true
			track:Play(FADE)
			table.insert(tracks, track)
		end
	end
end

local function watch(folder: Instance)
	folder:GetAttributeChangedSignal("Phase"):Connect(function()
		if folder:GetAttribute("Phase") == "Result" then
			dance(folder :: Folder)
		else
			stop(folder)
		end
	end)
	folder.Destroying:Once(function()
		playing[folder] = nil
	end)
end

function EmoteService.start()
	if started then
		return
	end
	started = true
	local matches = workspace:WaitForChild("Matches")
	matches.ChildAdded:Connect(watch)
	for _, folder in matches:GetChildren() do
		watch(folder)
	end
end

return EmoteService
