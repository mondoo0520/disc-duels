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

-- How dangerous one hostile disc is right now, 0 to 1. 0.45 is "it flies around here", 1 is "parry now".
-- `closing`: it comes nearer. `onCourse`: it will hit when nobody moves.
function Threat.danger(distance: number, speed: number, closing: boolean, onCourse: boolean): number
	local level = 0
	if closing or distance < Config.DangerClose then
		level = 0.45 * (1 - math.clamp((distance - Config.DangerClose) / (Config.DangerNear - Config.DangerClose), 0, 1))
	end
	if onCourse then
		local seconds = distance / math.max(speed, 1)
		local late = math.clamp((seconds - Config.ParryWindow) / (Config.DangerLook - Config.ParryWindow), 0, 1)
		level = math.max(level, 1 - 0.7 * late)
	end
	return level
end

return Threat
