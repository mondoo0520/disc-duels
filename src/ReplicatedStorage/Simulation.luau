--!strict
-- The one entry point for Server Authority gameplay. Started by the Client and Server child Scripts.
-- Mechanics live in the group modules listed in GROUPS, never here.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Inputs = require(script.Inputs)

local CONTEXT_NAME = Inputs.CONTEXT_NAME

-- Run order inside each step. Discs is last so hits see every move and input of this step.
local GROUPS: { any } = {
	require(script.Round),
	require(script.Movement),
	require(script.Bots),
	require(script.Discs),
}

local module = {}

-- Server, outside the simulation: one shared InputContext per player with every group's actions.
local function ensureInputContext(player: Player)
	local existing = player:FindFirstChild(CONTEXT_NAME)
	local context: Instance = existing or Instance.new("InputContext")
	context.Name = CONTEXT_NAME
	for _, group in GROUPS do
		for _, spec in group.Actions or {} do
			if context:FindFirstChild(spec.Name) ~= nil then
				continue
			end
			local action = Instance.new("InputAction")
			action.Name = spec.Name
			action.Type = spec.Type
			for _, key in spec.Keys do
				local binding = Instance.new("InputBinding")
				binding.Name = key.Name
				binding.KeyCode = key
				binding.Parent = action
			end
			for _, bindingName in spec.Scriptable or {} do
				local binding = Instance.new("InputBinding")
				binding.Name = bindingName
				binding.Type = Enum.InputBindingType.Scriptable
				binding.Parent = action
			end
			action.Parent = context
		end
	end
	if existing == nil then
		context.Parent = player
	end
end

local function checkActionNames()
	local seen: { [string]: boolean } = {}
	for _, group in GROUPS do
		for _, spec in group.Actions or {} do
			assert(not seen[spec.Name], "Two groups declare the action " .. spec.Name)
			assert(spec.Name ~= "JumpAction", "JumpAction is a built-in action name")
			seen[spec.Name] = true
		end
	end
end

-- Runs on both sides, and again on every resimulation.
function module.Simulate(deltaTime: number)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character == nil then
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local context = player:FindFirstChild(CONTEXT_NAME)
		if root == nil or humanoid == nil or context == nil then
			continue
		end
		if RunService:GetPredictionStatus(root) == Enum.PredictionStatus.None then
			continue
		end
		for _, group in GROUPS do
			if group.SimulatePlayer then
				group.SimulatePlayer(player, humanoid, root, context, deltaTime)
			end
		end
	end
	for _, group in GROUPS do
		if group.Simulate then
			group.Simulate(deltaTime)
		end
	end
end

-- Runs once on each side, outside the simulation.
function module.Start()
	checkActionNames()
	for _, group in GROUPS do
		if group.Start then
			group.Start()
		end
	end
	if RunService:IsServer() then
		Players.PlayerAdded:Connect(ensureInputContext)
		for _, player in Players:GetPlayers() do
			ensureInputContext(player)
		end
	end
	RunService:BindToSimulation(module.Simulate, Enum.StepFrequency.Hz60)
end

return module
