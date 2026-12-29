--!strict
-- Walk speed. The only place in the game that writes Humanoid.WalkSpeed. Dash comes in M2.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local MatchState = require(script.Parent.MatchState)

local Movement = {}

Movement.Actions = {
	-- Declared now, read from M2 on.
	{
		Name = "DashAction",
		Type = Enum.InputActionType.Bool,
		Keys = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
		Scriptable = { "TouchBinding" },
	},
}

local function applyWalkSpeed(humanoid: Humanoid, root: BasePart, match: Folder?)
	local speed = Config.LobbyWalkSpeed
	if match then
		speed = if MatchState.canAct(match, root) then Config.ArenaWalkSpeed else 0
	end
	if humanoid.WalkSpeed ~= speed then
		humanoid.WalkSpeed = speed
	end
end

function Movement.SimulatePlayer(
	player: Player,
	humanoid: Humanoid,
	root: BasePart,
	_context: Instance,
	_deltaTime: number
)
	local match = MatchState.findByParticipant(player.UserId)
	applyWalkSpeed(humanoid, root, match)
end

-- Bots follow the same rule. Clients never predict them, so this is server only.
function Movement.Simulate(_deltaTime: number)
	if not RunService:IsServer() then
		return
	end
	for _, match in MatchState.getMatches() do
		for slot = 1, MatchState.MAX_SLOTS do
			local id = MatchState.idOf(match, slot)
			if id >= 0 or MatchState.getPlayer(id) then
				continue
			end
			local root = MatchState.getRoot(id)
			local humanoid = if root and root.Parent then root.Parent:FindFirstChildOfClass("Humanoid") else nil
			if root and humanoid then
				applyWalkSpeed(humanoid, root, match)
			end
		end
	end
end

return Movement
