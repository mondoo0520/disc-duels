--!strict
-- Pure geometry for the threat warning.

local Threat = {}

-- True when a disc moving straight along `dir` for `reach` studs still has to pass within `radius`
-- of `target`, measured on the ground plane. False once it has gone past.
function Threat.passes(from: Vector3, dir: Vector3, target: Vector3, reach: number, radius: number): boolean
	local dx, dz = target.X - from.X, target.Z - from.Z
	local along = dx * dir.X + dz * dir.Z
	if along <= 0 then
		return false
	end
	local t = math.min(along, reach)
	local offX, offZ = dx - dir.X * t, dz - dir.Z * t
	return offX * offX + offZ * offZ <= radius * radius
end

return Threat
