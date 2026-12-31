--!strict
-- Pure geometry for the threat warning.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local DiscMath = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("DiscMath"))

local Threat = {}

-- True when a disc moving straight along `dir` for `reach` studs still has to pass within `radius`
-- of the body around `target`. False once it has gone past.
function Threat.passes(from: Vector3, dir: Vector3, target: Vector3, reach: number, radius: number): boolean
	if (target - from):Dot(dir) <= 0 then
		return false
	end
	local distance = DiscMath.segmentBody(from, from + dir * reach, target, Config.BodyLow, Config.BodyHigh)
	return distance <= radius
end

return Threat
