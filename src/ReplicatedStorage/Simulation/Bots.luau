--!strict
-- Bots. The brain (ordinary server code) only fills ServerIntents; this applies the intents through the
-- same functions people use. Clients never predict bots, so everything here is server only.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DiscMath = require(script.Parent.DiscMath)
local Discs = require(script.Parent.Discs)
local Inputs = require(script.Parent.Inputs)
local MatchState = require(script.Parent.MatchState)
local Movement = require(script.Parent.Movement)
local ServerIntents = require(script.Parent.ServerIntents)

local Bots = {}

local function stepBot(match: Folder, slot: number, id: number, humanoid: Humanoid, root: BasePart)
	local intent = ServerIntents.take(id)
	local move = if intent and intent.move then intent.move else Vector3.zero
	local moveDir = DiscMath.flatUnit(move)
	local scale = if moveDir then math.min(move.Magnitude, 1) else 1
	local wantAim = if intent then intent.aim else nil
	local wantThrow = intent ~= nil and intent.throw == true
	local wantParry = intent ~= nil and intent.parry == true
	local wantDash = intent ~= nil and intent.dash == true

	root:SetAttribute("BotMove", if moveDir then moveDir * scale else Vector3.zero)
	root:SetAttribute("BotAim", DiscMath.sanitizeAim(wantAim, root.CFrame.LookVector))
	root:SetAttribute("BotThrow", wantThrow)
	root:SetAttribute("BotParry", wantParry)
	root:SetAttribute("BotDash", wantDash)

	local aim = Inputs.aimOf(id, root)
	local canAct = MatchState.canAct(match, root)
	humanoid:Move(if canAct and moveDir then moveDir else Vector3.zero)
	Movement.step(match, slot, humanoid, root, if wantAim then aim else nil, scale, wantDash, moveDir)
	Discs.stepActions(match, slot, root, aim, wantThrow, wantParry)
	if intent then
		Discs.applyForced(match, slot, humanoid, root, intent)
	end
end

function Bots.Simulate(_deltaTime: number)
	if not RunService:IsServer() then
		return
	end
	for _, match in MatchState.getMatches() do
		for slot = 1, MatchState.MAX_SLOTS do
			local id = MatchState.idOf(match, slot)
			if id >= 0 or MatchState.getPlayer(id) then
				continue -- people are handled in SimulatePlayer
			end
			local root = MatchState.getRoot(id)
			local humanoid = if root and root.Parent then root.Parent:FindFirstChildOfClass("Humanoid") else nil
			if root and humanoid then
				stepBot(match, slot, id, humanoid, root)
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
