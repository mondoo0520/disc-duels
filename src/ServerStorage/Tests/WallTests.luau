--!strict
-- Disc flight against real parts: turned blocks, standing cylinders, acute corners and narrow gaps.
-- The walls sit in a WorldModel under ServerStorage.Tests while this runs. Returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.WallTests.Source)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config:Clone()) :: typeof(require(ReplicatedStorage.Shared.Config))
local DiscMath = require(ReplicatedStorage.Simulation.DiscMath:Clone()) :: typeof(require(
	ReplicatedStorage.Simulation.DiscMath
))

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: boolean, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

local WORLD_NAME = "WallTestWorld"
local leftover = ServerStorage.Tests:FindFirstChild(WORLD_NAME) -- from a run that errored
while leftover do
	leftover:Destroy()
	leftover = ServerStorage.Tests:FindFirstChild(WORLD_NAME)
end

local R, SKIN, STEP = Config.DiscRadius, Config.WallSkin, 1 / Config.StepHz
local Y = 3 -- a flat throw
local HALF_X, HALF_Z = Config.ArenaWidth / 2, Config.ArenaLength / 2
local MANY = 1e6 -- bounce limit that never ends a flight
local east = Vector3.new(1, 0, 0)

local space: WorldModel
local params: RaycastParams
local walls: { Part } = {}

local function newSpace()
	space = Instance.new("WorldModel")
	space.Name = WORLD_NAME
	space.Parent = ServerStorage.Tests
	params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { space }
	walls = {}
end

local function block(x: number, z: number, sizeX: number, sizeZ: number, degrees: number)
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = Vector3.new(sizeX, 10, sizeZ)
	part.CFrame = CFrame.new(x, 5, z) * CFrame.Angles(0, math.rad(degrees), 0)
	part.Parent = space
	table.insert(walls, part)
end

local function pillar(x: number, z: number, radius: number)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.Size = Vector3.new(10, 2 * radius, 2 * radius)
	part.CFrame = CFrame.new(x, 5, z) * CFrame.Angles(0, 0, math.pi / 2)
	part.Parent = space
	table.insert(walls, part)
end

local function outerWalls()
	block(HALF_X + 1, 0, 2, 2 * HALF_Z + 4, 0)
	block(-HALF_X - 1, 0, 2, 2 * HALF_Z + 4, 0)
	block(0, HALF_Z + 1, 2 * HALF_X + 4, 2, 0)
	block(0, -HALF_Z - 1, 2 * HALF_X + 4, 2, 0)
end

local function cast(_ctx: any, from: Vector3, radius: number, dir: Vector3, distance: number): (number?, Vector3?)
	local hit = space:Spherecast(from, radius, dir * distance, params)
	if hit == nil then
		return nil, nil
	end
	return hit.Distance, hit.Normal
end

local function noTarget(): number?
	return nil
end

-- Exact horizontal distance from a point to the closest wall. Negative inside a block.
local function clearance(point: Vector3): number
	local best = math.huge
	for _, part in walls do
		local p = part.CFrame:PointToObjectSpace(point)
		local d: number
		if part.Shape == Enum.PartType.Cylinder then
			d = math.sqrt(p.Y * p.Y + p.Z * p.Z) - part.Size.Y / 2
		else
			local a, b = math.abs(p.X) - part.Size.X / 2, math.abs(p.Z) - part.Size.Z / 2
			d = if a < 0 and b < 0 then math.max(a, b) else math.sqrt(math.max(a, 0) ^ 2 + math.max(b, 0) ^ 2)
		end
		best = math.min(best, d)
	end
	return best
end

local function advance(pos: Vector3, dir: Vector3, distance: number, bounces: number, limit: number)
	return DiscMath.advance(nil, pos, dir, distance, bounces, limit, R, SKIN, cast, noTarget)
end

-- Slanted wall and pillar: exact directions
do
	newSpace()
	block(10, 0, 20, 2, 45)
	local _, dir, bounces = advance(Vector3.new(0, Y, 0), east, 15, 0, 3)
	check("45 degree wall turns the disc 90 degrees", bounces == 1 and math.abs(dir.X) < 1e-3, dir)
	check("slanted bounce stays level", math.abs(dir.Y) < 1e-4 and math.abs(dir.Magnitude - 1) < 1e-4, dir)
	space:Destroy()

	newSpace()
	pillar(10, 0, 2)
	local pos
	pos, dir, bounces = advance(Vector3.new(0, Y, 0), east, 10, 0, 3)
	check("pillar head-on", bounces == 1 and dir:Dot(-east) > 0.999 and math.abs(pos.Y - Y) < 1e-3, dir)
	local offset = 2 -- off-center hit: the normal runs from the pillar axis to the disc center
	local n = Vector3.new(-math.sqrt((2 + R) ^ 2 - offset ^ 2), 0, offset).Unit
	pos, dir, bounces = advance(Vector3.new(0, Y, offset), east, 12, 0, 3)
	check("pillar off-center", bounces == 1 and dir:Dot(east - 2 * east:Dot(n) * n) > 0.999, dir)
	pos, dir, bounces = advance(Vector3.new(0, Y, 2 + R - 0.01), east, 20, 0, 3)
	check("pillar graze barely turns", dir:Dot(east) > 0.95 and pos.X > 19 and clearance(pos) > R, dir)
	pos, dir, bounces = advance(Vector3.new(0, Y, 2 + R + 0.05), east, 20, 0, 3)
	check("pillar near miss", bounces == 0 and dir == east, dir)
	space:Destroy()
end

-- Acute corner of 30 degrees, aimed at its tip: comes back out or ends by the bounce limit
do
	newSpace()
	local half = math.rad(15)
	block(-10 * math.cos(half), 10 * math.sin(half) + 0.5, 24, 1, 15)
	block(-10 * math.cos(half), -10 * math.sin(half) - 0.5, 24, 1, -15)
	local leaked, ended, left = 0, 0, 0
	for i = -20, 20 do
		local pos = Vector3.new(-24, Y, i * 0.1)
		local dir = (Vector3.new(0, Y, 0) - pos) * Vector3.new(1, 0, 1)
		dir = dir.Unit
		local bounces, outcome = 0, "Flying"
		for _ = 1, 60 do
			pos, dir, bounces, outcome = advance(pos, dir, Config.MaxDiscSpeed * STEP, bounces, Config.MaxBounces)
			if clearance(pos) < R - 0.1 or pos.X > 1 then
				leaked += 1
				break
			end
			if outcome == "Returning" then
				ended += 1
				break
			elseif pos.X < -26 then
				left += 1
				break
			end
		end
	end
	check("acute corner leaks nothing", leaked == 0, leaked)
	check("acute corner always finishes", ended + left == 41, `{ended} + {left}`)
	space:Destroy()
end

-- Random flights and throws in a room full of slanted walls, pillars, acute corners and a narrow gap
do
	newSpace()
	outerWalls()
	block(-10, 10, 14, 1, 30)
	block(12, -12, 16, 1, -40)
	block(20, 30, 18, 1, 35) -- cuts into two outer walls
	block(-20, -30, 16, 1, 75) -- 15 degrees off the side wall
	block(5, 20, 12, 1, 0)
	block(5.5, 22.5, 12, 1, 25) -- crosses the one above
	pillar(0, 0, 2)
	pillar(-14, -8, 1)
	pillar(14, 8, 3)
	pillar(-14, -3.8, 1) -- gap of 2.2 studs: narrower than a disc

	local random = Random.new(1)
	local function randomStart(minimum: number, maximum: number): Vector3
		while true do
			local p = Vector3.new(random:NextNumber(-HALF_X, HALF_X), Y, random:NextNumber(-HALF_Z, HALF_Z))
			local c = clearance(p)
			if c >= minimum and c <= maximum then
				return p
			end
		end
	end

	local leaked, pressed, stuck, worst = 0, 0, 0, math.huge
	local function fly(pos: Vector3, dir: Vector3, speed: number)
		local bounces = 0
		local mark, reach = pos, 0 -- how far it got from where the last half second began
		for step = 1, 150 do
			pos, dir, bounces = advance(pos, dir, speed * STEP, bounces, MANY)
			local c = clearance(pos)
			worst = math.min(worst, c)
			if c < R - 0.05 then
				pressed += 1
			end
			if c < 0.1 or math.abs(pos.X) > HALF_X or math.abs(pos.Z) > HALF_Z then
				leaked += 1
				return
			end
			reach = math.max(reach, (pos - mark).Magnitude)
			if step % 30 == 0 then
				if reach < 1 then
					stuck += 1
				end
				mark, reach = pos, 0
			end
		end
	end

	for i = 1, 3000 do
		local angle = random:NextNumber(0, 2 * math.pi)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		fly(randomStart(R + 0.1, math.huge), dir, if i % 2 == 0 then Config.DiscSpeed else Config.MaxDiscSpeed)
		if i % 200 == 0 then
			task.wait()
		end
	end
	check("random flights leak nothing", leaked == 0, `{leaked}, worst clearance {worst}`)
	check("random flights keep off the walls", pressed <= 5, `{pressed} steps, worst clearance {worst}`)
	check("random flights never get stuck", stuck == 0, stuck)

	-- Throws from a body that touches a wall: the disc must not start behind it
	leaked, stuck, worst = 0, 0, math.huge
	local through = 0
	for i = 1, 2000 do
		local angle = random:NextNumber(0, 2 * math.pi)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local from = randomStart(0.7, R + 0.1)
		local pos = DiscMath.launchPoint(nil, from, dir, Config.ThrowOffset, R, SKIN, cast)
		local path = pos - from
		if path.Magnitude > 0.01 and space:Raycast(from, path, params) then
			through += 1
		end
		fly(pos, dir, Config.MaxDiscSpeed)
		if i % 200 == 0 then
			task.wait()
		end
	end
	check("throws at a wall start on the thrower's side", through == 0, through)
	check("throws at a wall leak nothing", leaked == 0, `{leaked}, worst clearance {worst}`)
	check("throws at a wall never get stuck", stuck == 0, stuck)
	space:Destroy()
end

-- The camera looks through what stands between it and me, on the real arenas
do
	local SeeThrough = (require :: any)(
		game.StarterPlayer.StarterPlayerScripts.Client.Controllers.Camera.SeeThrough:Clone()
	)
	local function wallOf(part: BasePart, out: Vector3?)
		return { cframe = part.CFrame, half = part.Size / 2, out = out, value = 0, reach = part.Size.Magnitude / 2 }
	end
	local pillars = ServerStorage.Arenas.Pillars
	local south = wallOf(pillars.Walls.OuterSouth12, -Vector3.zAxis) -- the middle piece of the south side
	local z = south.cframe.Z + 1 -- its inner face
	local back = Vector3.new(0, 4, z + 2)
	check("my back to a wall", SeeThrough.blocks(south, back, back + Vector3.new(0, 2, -11)))
	check("the wall I face stays", not SeeThrough.blocks(south, back, back + Vector3.new(0, 2, 11)))
	check("the wall beside me stays", not SeeThrough.blocks(south, Vector3.new(0, 4, z + 0.6), Vector3.new(11, 6, z + 0.6)))
	local middle = pillars.Walls.PillarCenter
	local pillar = wallOf(middle)
	local r = middle.Size.Y / 2
	check("a pillar behind me", SeeThrough.blocks(pillar, Vector3.new(0, 4, r + 2), Vector3.new(0, 6, -r - 2)))
	check("a pillar beside the view", not SeeThrough.blocks(pillar, Vector3.new(r + 2, 4, 5), Vector3.new(r + 2, 6, -6)))
	check("what stands behind an outer wall goes with it", SeeThrough.owns(south, Vector3.new(20, 10, z - 10)))
	check("what stands behind its neighbor stays", not SeeThrough.owns(south, Vector3.new(33, 10, z - 10)))
	check("what hangs on a wall goes with it", SeeThrough.owns(south, Vector3.new(0, 3, z)))
	check("the crown goes with its pillar", SeeThrough.owns(pillar, Vector3.new(0, 14, 0)))
	check("the middle of the arena stays", not SeeThrough.owns(south, Vector3.new(0, 3, 0)))

	-- The whole module on the largest map: quick to read, one wall fades, the ceiling and the far rooms stay.
	local hospital = ServerStorage.Arenas.Hospital:Clone()
	local startedAt = os.clock()
	SeeThrough.setArena(hospital)
	local from, to = Vector3.new(-90, 5.5, -158), Vector3.new(-90, 7, -168)
	SeeThrough.update(from, to, 1, from)
	local readTime = os.clock() - startedAt
	local faded, ceiling, far = 0, 0, 0
	for _, part in hospital:GetDescendants() do
		if part:IsA("BasePart") and part.LocalTransparencyModifier > 0 then
			faded += 1
			ceiling += if string.sub(part.Name, 1, 7) == "Ceiling" then 1 else 0
			far += if part.Position.Z > -120 then 1 else 0
		end
	end
	check("a large map is read fast", readTime < 0.25, readTime)
	check("the wall behind me fades", faded > 0 and faded < 40, faded)
	check("the ceiling and other rooms stay", ceiling == 0 and far == 0, `{ceiling}, {far}`)
	SeeThrough.setArena(nil)
	hospital:Destroy()
end

return result
