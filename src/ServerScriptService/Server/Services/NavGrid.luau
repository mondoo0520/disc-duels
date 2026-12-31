--!strict
-- Where a bot can walk: a grid over an arena template, built once from the boxes in its Walls and Blocks folders and the
-- decks and ramps in Raised. Every cell has one height: people never walk under something.
-- Everything is in arena space (the middle of the floor is 0, 0, 0). Plain numbers, so tests can run it in Edit.

-- A wedge is low at its front (-Z) and high at its back.
export type Box = { cframe: CFrame, half: Vector3, round: boolean, wedge: boolean? }
export type Grid = {
	columns: number,
	rows: number,
	halfX: number,
	halfZ: number,
	free: { boolean }, -- row by row
	height: { number }, -- of the ground there
}

local CELL = 4
local RADIUS = 1.7 -- free floor a body needs around it
local TOO_HIGH = 6 -- what starts this far above the ground is over everybody's head (the wall over a door)
local TOO_LOW = 0.5 -- and what ends this close above it is under the feet (a deck stands over it)
local MAX_RISE = 2.2 -- from one cell up to the next: ramps are flatter, decks higher. Down is always fine
local LEDGE = 1.2 -- ground this much higher right beside a cell is a wall for it
local OFF_HEIGHT = 4 -- how much a wrong height counts against a cell when looking for the closest one
local STEP = 1.5 -- between two looks along a straight walk

local NavGrid = {}
local cache: { [Model]: Grid } = setmetatable({}, { __mode = "k" }) :: any

local function toCell(grid: Grid, x: number, z: number): (number, number)
	return math.clamp(math.floor((x + grid.halfX) / CELL) + 1, 1, grid.columns),
		math.clamp(math.floor((z + grid.halfZ) / CELL) + 1, 1, grid.rows)
end

local function middleOf(grid: Grid, index: number): (number, number)
	local column, row = (index - 1) % grid.columns, (index - 1) // grid.columns
	return (column + 0.5) * CELL - grid.halfX, (row + 0.5) * CELL - grid.halfZ
end

-- Flat distance from a point to the box, 0 inside.
local function distanceTo(box: Box, x: number, z: number): number
	local p = box.cframe:PointToObjectSpace(Vector3.new(x, box.cframe.Y, z))
	if box.round then -- a standing cylinder has its axis along X
		return math.max(0, Vector3.new(0, p.Y, p.Z).Magnitude - box.half.Y)
	end
	return Vector3.new(
		math.max(0, math.abs(p.X) - box.half.X),
		math.max(0, math.abs(p.Y) - box.half.Y),
		math.max(0, math.abs(p.Z) - box.half.Z)
	).Magnitude
end

-- Height of the ground a deck or a ramp makes at a point, taken at its closest edge when the point is outside, and how
-- far outside it is.
local function groundOf(box: Box, x: number, z: number): (number, number)
	local p = box.cframe:PointToObjectSpace(Vector3.new(x, box.cframe.Y, z))
	if box.wedge then
		local back = math.clamp(p.Z / box.half.Z, -1, 1)
		return box.cframe.Y + back * box.half.Y, distanceTo(box, x, z)
	end
	return box.cframe.Y + (if box.round then box.half.X else box.half.Y), distanceTo(box, x, z)
end

local function canStep(grid: Grid, from: number, to: number): boolean
	return grid.height[to] - grid.height[from] <= MAX_RISE
end

-- Closed pockets (behind a slanted corner, a deck without a ramp) are no floor: only the largest part where everybody
-- can walk everywhere and back stays free.
local function closePockets(grid: Grid)
	local columns, count = grid.columns, grid.columns * grid.rows
	local seen = table.create(count, false)
	local best: { number } = {}
	for first = 1, count do
		if grid.free[first] and not seen[first] then
			local group = { first }
			seen[first] = true
			local head = 1
			while head <= #group do
				local index = group[head]
				head += 1
				local column = (index - 1) % columns
				for _, other in
					{
						if column > 0 then index - 1 else 0,
						if column < columns - 1 then index + 1 else 0,
						index - columns,
						index + columns,
					}
				do
					if
						other >= 1
						and other <= count
						and grid.free[other]
						and not seen[other]
						and canStep(grid, index, other)
						and canStep(grid, other, index)
					then
						seen[other] = true
						table.insert(group, other)
					end
				end
			end
			if #group > #best then
				best = group
			end
		end
	end
	grid.free = table.create(count, false)
	for _, index in best do
		grid.free[index] = true
	end
end

-- Calls `visit` with the cells closer than RADIUS to a box, and some more.
local function around(grid: Grid, box: Box, visit: (index: number, x: number, z: number) -> ())
	local reach = box.half.Magnitude + RADIUS
	local c1, r1 = toCell(grid, box.cframe.X - reach, box.cframe.Z - reach)
	local c2, r2 = toCell(grid, box.cframe.X + reach, box.cframe.Z + reach)
	for row = r1, r2 do
		for column = c1, c2 do
			local index = (row - 1) * grid.columns + column
			visit(index, middleOf(grid, index))
		end
	end
end

function NavGrid.build(halfX: number, halfZ: number, boxes: { Box }, raised: { Box }?): Grid
	local grid: Grid = {
		columns = math.ceil(2 * halfX / CELL),
		rows = math.ceil(2 * halfZ / CELL),
		halfX = halfX,
		halfZ = halfZ,
		free = {},
		height = {},
	}
	local free = table.create(grid.columns * grid.rows, true)
	local height = table.create(grid.columns * grid.rows, 0)
	grid.free, grid.height = free, height
	for _, box in raised or {} do
		around(grid, box, function(index, x, z)
			local ground, off = groundOf(box, x, z)
			if off == 0 then
				height[index] = math.max(height[index], ground)
			end
		end)
	end
	for _, box in raised or {} do
		around(grid, box, function(index, x, z)
			local ground, off = groundOf(box, x, z)
			if off < RADIUS and ground - height[index] > LEDGE then
				free[index] = false
			end
		end)
	end
	for _, box in boxes do
		local up = box.cframe:VectorToObjectSpace(Vector3.yAxis):Abs():Dot(box.half)
		local low, high = box.cframe.Y - up, box.cframe.Y + up
		around(grid, box, function(index, x, z)
			local ground = height[index]
			if low < ground + TOO_HIGH and high > ground + TOO_LOW and distanceTo(box, x, z) < RADIUS then
				free[index] = false
			end
		end)
	end
	closePockets(grid)
	return grid
end

-- The grid of a template, built the first time somebody asks.
function NavGrid.of(template: Model): Grid
	local known = cache[template]
	if known then
		return known
	end
	local origin = template:GetPivot()
	local function boxesIn(list: { Box }, name: string)
		local folder = template:FindFirstChild(name)
		for _, part in if folder then folder:GetChildren() else {} do
			if part:IsA("BasePart") then
				table.insert(list, {
					cframe = origin:ToObjectSpace(part.CFrame),
					half = part.Size / 2,
					round = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder,
					wedge = part:IsA("WedgePart"),
				})
			end
		end
	end
	local boxes: { Box }, raised: { Box } = {}, {}
	boxesIn(boxes, "Walls")
	boxesIn(boxes, "Blocks")
	boxesIn(raised, "Raised")
	local halfX = template:GetAttribute("HalfX") :: number?
	local halfZ = template:GetAttribute("HalfZ") :: number?
	local grid = NavGrid.build(halfX or 25, halfZ or 40, boxes, raised)
	cache[template] = grid
	return grid
end

function NavGrid.isFree(grid: Grid, x: number, z: number): boolean
	if math.abs(x) > grid.halfX or math.abs(z) > grid.halfZ then
		return false
	end
	local column, row = toCell(grid, x, z)
	return grid.free[(row - 1) * grid.columns + column]
end

-- Height of the ground at a point.
function NavGrid.heightAt(grid: Grid, x: number, z: number): number
	local column, row = toCell(grid, x, z)
	return grid.height[(row - 1) * grid.columns + column]
end

-- A straight walk that keeps to free cells, up ramps and down from ledges. y1 is the height of the feet at the start.
function NavGrid.canWalk(grid: Grid, x1: number, z1: number, x2: number, z2: number, y1: number?): boolean
	local length = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
	local steps = math.max(1, math.ceil(length / STEP))
	local ground = y1 or NavGrid.heightAt(grid, x1, z1)
	for i = 1, steps do -- the start may be pressed against a wall
		local x, z = x1 + (x2 - x1) * i / steps, z1 + (z2 - z1) * i / steps
		if not NavGrid.isFree(grid, x, z) then
			return false
		end
		local height = NavGrid.heightAt(grid, x, z)
		if height - ground > MAX_RISE then
			return false
		end
		ground = height
	end
	return true
end

-- The free cell closest to a point, as an index. With y it prefers one at the height of the feet.
local function nearest(grid: Grid, x: number, z: number, y: number?): number?
	local column, row = toCell(grid, x, z)
	local best: number?, bestDistance = nil, math.huge
	for r = math.max(1, row - 4), math.min(grid.rows, row + 4) do
		for c = math.max(1, column - 4), math.min(grid.columns, column + 4) do
			local index = (r - 1) * grid.columns + c
			if grid.free[index] then
				local mx, mz = middleOf(grid, index)
				local off = if y then math.max(0, math.abs(grid.height[index] - y) - MAX_RISE) * OFF_HEIGHT else 0
				local distance = (mx - x) ^ 2 + (mz - z) ^ 2 + off * off
				if distance < bestDistance then
					best, bestDistance = index, distance
				end
			end
		end
	end
	return best
end

-- Cell middles on the ground from the first point to the second, nil when there is no way. Breadth first, from the end
-- to the start. y1 and y2 are the heights of the feet.
function NavGrid.route(
	grid: Grid,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	y1: number?,
	y2: number?
): { Vector3 }?
	local start, goal = nearest(grid, x1, z1, y1), nearest(grid, x2, z2, y2)
	if not start or not goal then
		return nil
	end
	local columns, free = grid.columns, grid.free
	local count = columns * grid.rows
	local after = table.create(count, 0) -- the next cell on the way to the goal
	local queue = { goal }
	after[goal] = goal
	local head = 1
	while head <= #queue and after[start] == 0 do
		local index = queue[head]
		head += 1
		local column = (index - 1) % columns
		local west, east = column > 0, column < columns - 1
		local north, south = index > columns, index <= count - columns
		-- The walk goes from `other` to `index`, past the cells a and b when it cuts a corner.
		local function visit(ok: boolean, other: number, a: number?, b: number?): boolean
			if not ok or not free[other] or not canStep(grid, other, index) then
				return false
			end
			if a and b and not (canStep(grid, other, a) and canStep(grid, other, b)) then
				return false
			end
			if after[other] == 0 then
				after[other] = index
				table.insert(queue, other)
			end
			return true
		end
		local w, e = visit(west, index - 1), visit(east, index + 1)
		local n, s = visit(north, index - columns), visit(south, index + columns)
		-- Corners are cut only where both sides are free.
		visit(n and w, index - columns - 1, index - columns, index - 1)
		visit(n and e, index - columns + 1, index - columns, index + 1)
		visit(s and w, index + columns - 1, index + columns, index - 1)
		visit(s and e, index + columns + 1, index + columns, index + 1)
	end
	if after[start] == 0 then
		return nil
	end
	local path: { Vector3 } = {}
	local at = start
	while at ~= goal do
		local x, z = middleOf(grid, at)
		table.insert(path, Vector3.new(x, grid.height[at], z))
		at = after[at]
	end
	local x, z = middleOf(grid, goal)
	table.insert(path, Vector3.new(x, grid.height[goal], z))
	return path
end

-- A random free point between two distances from a point, nil after a few misses.
function NavGrid.spot(grid: Grid, x: number, z: number, least: number, most: number, rng: Random): Vector3?
	for _ = 1, 8 do
		local angle, distance = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(least, most)
		local px, pz = x + math.cos(angle) * distance, z + math.sin(angle) * distance
		if NavGrid.isFree(grid, px, pz) then
			return Vector3.new(px, NavGrid.heightAt(grid, px, pz), pz)
		end
	end
	return nil
end

return NavGrid
