--!strict
-- Bots. In M1 they stand still and only obey forced throws and KOs. Movement and the brain's intents come in M2.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Discs = require(script.Parent.Discs)
local MatchState = require(script.Parent.MatchState)
local ServerIntents = require(script.Parent.ServerIntents)

local Bots = {}

function Bots.Simulate(_deltaTime: number)
	if not RunService:IsServer() then
		return
	end
	for _, match in MatchState.getMatches() do
		for slot = 1, MatchState.MAX_SLOTS do
			local id = MatchState.idOf(match, slot)
			if id >= 0 or MatchState.getPlayer(id) then
				continue -- people are handled in Discs.SimulatePlayer
			end
			local intent = ServerIntents.take(id)
			local root = MatchState.getRoot(id)
			if intent and root then
				Discs.applyForced(match, slot, root, intent)
			end
		end
	end
end

-- Client: never predict bots, so they behave like a human opponent instead of being
-- predicted automatically when they come close.
local function stopPredicting(inst: Instance)
	if inst.Name == "HumanoidRootPart" or inst:IsA("Humanoid") or inst:IsA("Animator") then
		RunService:SetPredictionMode(inst, Enum.PredictionMode.Off)
	end
end

function Bots.Start()
	if not RunService:IsClient() then
		return
	end
	task.spawn(function()
		local bots = Workspace:WaitForChild("Bots")
		bots.DescendantAdded:Connect(stopPredicting)
		for _, inst in bots:GetDescendants() do
			stopPredicting(inst)
		end
	end)
end

return Bots
