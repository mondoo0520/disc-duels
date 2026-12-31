--!strict
-- Reads InputActions and the aim of any participant. Never yields, safe inside the simulation.

local DiscMath = require(script.Parent.DiscMath)
local MatchState = require(script.Parent.MatchState)

local Inputs = {}

Inputs.CONTEXT_NAME = "GameplayContext"

function Inputs.read(context: Instance, name: string): any
	local action = context:FindFirstChild(name) :: InputAction?
	return if action then action:GetState() else nil
end

-- Checked aim, a unit vector that may point up or down. Falls back to where the character looks.
function Inputs.readAim(context: Instance, root: BasePart): Vector3
	return DiscMath.sanitizeAim(Inputs.read(context, "AimAction"), root.CFrame.LookVector)
end

-- Aim of a player or a bot, for code that has no input context at hand.
function Inputs.aimOf(id: number, root: BasePart): Vector3
	local player = MatchState.getPlayer(id)
	local context = if player then player:FindFirstChild(Inputs.CONTEXT_NAME) else nil
	if context then
		return Inputs.readAim(context, root)
	end
	return DiscMath.sanitizeAim(root:GetAttribute("BotAim"), root.CFrame.LookVector)
end

return Inputs
