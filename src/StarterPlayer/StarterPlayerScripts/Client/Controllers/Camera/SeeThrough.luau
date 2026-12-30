--!strict
-- Walls between the camera and my character turn see-through on this screen, so the view keeps its distance when I
-- stand with my back to a wall. Looks only: the walls and what bounces off them stay as they are.

-- How see-through things get. Discs still bounce off the wall, so it stays readable as glass: its foot on the floor and
-- its upper edge mark where it stands. The rest that hangs on it would cover my body.
local WALL = 0.65
local PILLAR = 0.55 -- pillars and walls inside: only their sides show where they end
local FOOT = 0.5
local EDGE = 0.4
local DECOR = 1
local MARGIN = 0.3 -- studs around a wall that count as the wall. My shoulder never comes this close to one.
local RATE = 10 -- share of the change per second
local OWN = 1.2 -- a decoration this close to a wall, seen from above, hangs on it
local FLOOR = 0.2 -- decorations with a lower center lie on the floor and stay

export type Wall = { cframe: CFrame, half: Vector3, out: Vector3?, value: number }
type Piece = { part: any, top: number, owners: { Wall } }

local SeeThrough = {}

local arena: Instance? = nil
local added: RBXScriptConnection? = nil
local stale = false -- parts streamed in since the last look
local walls: { Wall } = {}
local pieces: { Piece } = {}

local function topOf(name: string): number
	return if string.match(name, "Skirt$") then FOOT elseif string.match(name, "Cap$") then EDGE else DECOR
end

-- The straight line from `from` to `to` meets the wall.
function SeeThrough.blocks(wall: Wall, from: Vector3, to: Vector3): boolean
	local origin = wall.cframe:PointToObjectSpace(from)
	local move = wall.cframe:PointToObjectSpace(to) - origin
	local first, last = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local o, m, h = (origin :: any)[axis], (move :: any)[axis], (wall.half :: any)[axis] + MARGIN
		if math.abs(m) < 1e-6 then
			if math.abs(o) > h then
				return false
			end
		else
			local a, b = (-h - o) / m, (h - o) / m
			first, last = math.max(first, math.min(a, b)), math.min(last, math.max(a, b))
			if first > last then
				return false
			end
		end
	end
	return true
end

-- A decoration belongs to the walls it hangs on, and to an outer wall when it stands behind it.
function SeeThrough.owns(wall: Wall, position: Vector3): boolean
	if wall.out and (position - wall.cframe.Position):Dot(wall.out) > -1.5 then
		return true
	end
	-- Pillars lie on their side, so the box is measured in world axes around its own flat turn.
	local delta = wall.cframe:PointToObjectSpace(Vector3.new(position.X, wall.cframe.Position.Y, position.Z))
	local x = math.max(0, math.abs(delta.X) - wall.half.X)
	local y = math.max(0, math.abs(delta.Y) - wall.half.Y)
	local z = math.max(0, math.abs(delta.Z) - wall.half.Z)
	return Vector3.new(x, y, z).Magnitude <= OWN
end

local function paint()
	for _, piece in pieces do
		local value = 0
		for _, wall in piece.owners do
			value = math.max(value, wall.value)
		end
		piece.part.LocalTransparencyModifier = value * piece.top
	end
end

local function solid()
	local changed = false
	for _, wall in walls do
		changed = changed or wall.value > 0
		wall.value = 0
	end
	if changed then
		paint()
	end
end

local function read(model: Instance)
	solid()
	table.clear(walls)
	table.clear(pieces)
	local folder = model:FindFirstChild("Walls")
	if not folder then
		return
	end
	local parts: { BasePart } = {}
	local middle = Vector3.zero
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
			middle += part.Position
		end
	end
	middle /= math.max(1, #parts)
	for _, part in parts do
		local half = part.Size / 2
		local out: Vector3? = nil
		if string.sub(part.Name, 1, 5) == "Outer" then
			local normal = if half.X < half.Z then part.CFrame.RightVector else part.CFrame.LookVector
			out = if (part.Position - middle):Dot(normal) > 0 then normal else -normal
		end
		local wall: Wall = { cframe = part.CFrame, half = half, out = out, value = 0 }
		table.insert(walls, wall)
		table.insert(pieces, { part = part, top = if out then WALL else PILLAR, owners = { wall } })
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Position.Y > FLOOR and not part:IsDescendantOf(folder) then
			local owners: { Wall } = {}
			for _, wall in walls do
				if SeeThrough.owns(wall, part.Position) then
					table.insert(owners, wall)
				end
			end
			if #owners > 0 then
				table.insert(pieces, { part = part, top = topOf(part.Name), owners = owners })
			end
		end
	end
end

function SeeThrough.setArena(model: Instance?)
	if model == arena then
		return
	end
	if added then
		added:Disconnect()
		added = nil
	end
	solid()
	table.clear(walls)
	table.clear(pieces)
	arena = model
	if model then
		stale = true
		added = model.DescendantAdded:Connect(function()
			stale = true
		end)
	end
end

-- Every frame of the fight view, with my shoulder, the camera and my body. Without them every wall is solid.
function SeeThrough.update(from: Vector3?, to: Vector3?, dt: number, body: Vector3?)
	if not from or not to then
		solid()
		return
	end
	if stale and arena then
		stale = false
		read(arena)
	end
	local changed = false
	for _, wall in walls do
		local hides = SeeThrough.blocks(wall, from, to) or (body ~= nil and SeeThrough.blocks(wall, body, to))
		local target = if hides then 1 else 0
		if wall.value ~= target then
			local step = math.min(math.abs(target - wall.value), RATE * dt)
			wall.value += if target > wall.value then step else -step
			changed = true
		end
	end
	if changed then
		paint()
	end
end

return SeeThrough
