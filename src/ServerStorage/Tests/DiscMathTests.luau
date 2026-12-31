--!strict
-- Logic tests for Simulation.DiscMath. Running this source returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.DiscMathTests.Source)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
-- A fresh clone, so an old cached copy is never tested.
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

local function near(a: Vector3, b: Vector3, tolerance: number?): boolean
	return (a - b).Magnitude <= (tolerance or 1e-3)
end

-- Fake walls: planes given by a point and a normal facing the room. Like the real cast,
-- a sphere that already touches a plane does not see it.
type Plane = { point: Vector3, normal: Vector3 }

local function castPlanes(planes: any, from: Vector3, radius: number, dir: Vector3, distance: number): (number?, Vector3?)
	local best: number?, bestNormal: Vector3? = nil, nil
	for _, plane: Plane in planes do
		local approach = -dir:Dot(plane.normal)
		local gap = (from - plane.point):Dot(plane.normal) - radius
		if approach > 1e-6 and gap > 1e-5 then
			local travel = gap / approach
			if travel <= distance and (best == nil or travel < best) then
				best, bestNormal = travel, plane.normal
			end
		end
	end
	return best, bestNormal
end

local function room(halfX: number, halfZ: number): { Plane }
	return {
		{ point = Vector3.new(halfX, 0, 0), normal = Vector3.new(-1, 0, 0) },
		{ point = Vector3.new(-halfX, 0, 0), normal = Vector3.new(1, 0, 0) },
		{ point = Vector3.new(0, 0, halfZ), normal = Vector3.new(0, 0, -1) },
		{ point = Vector3.new(0, 0, -halfZ), normal = Vector3.new(0, 0, 1) },
	}
end

local function noTarget(): number?
	return nil
end

local R, SKIN = Config.DiscRadius, Config.WallSkin
local STEP = 1 / Config.StepHz
local east = Vector3.new(1, 0, 0)
local diagonal = Vector3.new(1, 0, 1).Unit

-- Reflection
check("reflect head-on", near(DiscMath.reflect(east, -east), -east))
check("reflect 45 degrees", near(DiscMath.reflect(diagonal, -east), Vector3.new(-1, 0, 1).Unit))
local shallow = Vector3.new(math.cos(0.3), 0, math.sin(0.3))
check("reflect keeps the angle", near(DiscMath.reflect(shallow, -east), Vector3.new(-math.cos(0.3), 0, math.sin(0.3))))
check("reflect on a slanted wall", near(DiscMath.reflect(east, Vector3.new(-1, 0, 1).Unit), Vector3.new(0, 0, 1)))
local down = Vector3.new(1, -1, 0).Unit
check("reflect on the floor", near(DiscMath.reflect(down, Vector3.yAxis), Vector3.new(1, 1, 0).Unit))
check("reflect on a ceiling", near(DiscMath.reflect(-down, -Vector3.yAxis), Vector3.new(-1, -1, 0).Unit))
check("reflect on a ramp sends it up", near(DiscMath.reflect(east, Vector3.new(-1, 1, 0).Unit), Vector3.yAxis))
check("reflect leaves a disc alone that moves away", DiscMath.reflect(down, Vector3.new(1, 0, 0)) == down)
check("reflect without a normal turns back", DiscMath.reflect(east, Vector3.zero) == -east)

-- Three bounces, then the fourth contact starts the return
do
	local planes = room(20, 20)
	local outcome: string = "Flying"
	local pos, dir, bounces = Vector3.zero, east, 0
	local steps = 0
	local seen: { [number]: boolean } = {}
	while outcome == "Flying" and steps < 1000 do
		pos, dir, bounces, outcome = DiscMath.advance(
			planes, pos, dir, Config.DiscSpeed * STEP, bounces, 3, R, SKIN, castPlanes, noTarget
		)
		seen[bounces] = true
		steps += 1
	end
	check("fourth contact returns", outcome == "Returning" and bounces == 3 and seen[1] and seen[2], outcome .. bounces)
	check("fourth contact is at the wall", math.abs(math.abs(pos.X) - (20 - R)) < 0.2, pos)
	-- Path: 18.8 + 3 * 37.6 studs at DiscSpeed
	local expected = (18.8 + 3 * 37.6) / (Config.DiscSpeed * STEP)
	check("flight time", math.abs(steps - expected) <= 2, steps .. " vs " .. expected)
end

-- Exact corner: both walls touched at the same moment, nothing escapes
do
	local planes = room(20, 20)
	local outcome: string = "Flying"
	local pos, dir, bounces = Vector3.new(15, 0, 15), diagonal, 0
	local inside = true
	for _ = 1, 400 do
		pos, dir, bounces, outcome = DiscMath.advance(
			planes, pos, dir, Config.MaxDiscSpeed * STEP, bounces, 1000, R, SKIN, castPlanes, noTarget
		)
		inside = inside and math.abs(pos.X) <= 20 - R and math.abs(pos.Z) <= 20 - R
	end
	check("corner keeps the disc inside", inside and outcome == "Flying" and bounces > 2, pos)
	check("flight stays level", pos.Y == 0 and dir.Y == 0, pos)
end

-- Two walls in one step
do
	local pos, _, bounces = DiscMath.advance(
		room(20, 20), Vector3.new(18, 0, 17), diagonal, 10, 0, 3, R, SKIN, castPlanes, noTarget
	)
	check("two bounces in one step", bounces == 2 and pos.X < 18 and pos.Z < 18, bounces)
end

-- Hits
local a, b = Vector3.zero, Vector3.new(10, 0, 0)
check("hit inside", DiscMath.hitFraction(a, b, Vector3.new(5, 0, 2), 2.5) ~= nil)
check("hit outside", DiscMath.hitFraction(a, b, Vector3.new(5, 0, 2.6), 2.5) == nil)
check("hit on the edge", DiscMath.hitFraction(a, b, Vector3.new(5, 0, 2.5), 2.5) == 0.5)
check("hit past the end", DiscMath.hitFraction(a, b, Vector3.new(12, 0, 0), 2.5) == 1)
check("miss past the end", DiscMath.hitFraction(a, b, Vector3.new(12.6, 0, 0), 2.5) == nil)
check("height counts", DiscMath.hitFraction(a, b, Vector3.new(5, 2.6, 0), 2.5) == nil)
check("a tall body is hit low", DiscMath.hitFraction(a, b, Vector3.new(5, 4, 0), 2.5, 2, 1) ~= nil)
check("and missed below its end", DiscMath.hitFraction(a, b, Vector3.new(5, 4.6, 0), 2.5, 2, 1) == nil)
check("and missed above it", DiscMath.hitFraction(a, b, Vector3.new(5, -3.6, 0), 2.5, 2, 1) == nil)
do -- the closed form against a fine search, for paths in any direction
	local random = Random.new(11)
	local worst = 0
	for _ = 1, 400 do
		local from, to = random:NextUnitVector() * random:NextNumber(0, 12), random:NextUnitVector() * random:NextNumber(0, 12)
		if random:NextNumber() < 0.1 then
			to = Vector3.new(from.X, to.Y, from.Z) -- straight up or down
		end
		local root = random:NextUnitVector() * random:NextNumber(0, 6)
		local distance = DiscMath.segmentBody(from, to, root, 2.2, 1.4)
		local best = math.huge
		for i = 0, 400 do
			local p = from:Lerp(to, i / 400)
			local axis = Vector3.new(root.X, math.clamp(p.Y, root.Y - 2.2, root.Y + 1.4), root.Z)
			best = math.min(best, (p - axis).Magnitude)
		end
		worst = math.max(worst, math.abs(best - distance))
	end
	check("closest place to a body", worst < 0.05, worst)
end
check("still disc", DiscMath.hitFraction(a, a, Vector3.new(1, 0, 0), 2.5) == 0)

-- A fast disc that jumps over the target in one step still hits, with a target thinner than the step
do
	local travel = Config.MaxDiscSpeed * STEP
	local radius = travel / 8
	local target = Vector3.new(travel / 2, 0, 0)
	local function visit(_ctx: any, from: Vector3, to: Vector3): number?
		return DiscMath.hitFraction(from, to, target, radius)
	end
	check("start and end are clear", target.X > radius and travel - target.X > radius)
	local pos, _, _, outcome =
		DiscMath.advance({}, Vector3.zero, east, travel, 0, 3, R, SKIN, castPlanes, visit)
	check("fast disc hits", outcome == "Hit" and near(pos, target), pos)
end

-- A target behind the wall is not hit before the bounce turns the disc around
do
	local target = Vector3.new(26, 0, 0)
	local function visit(_ctx: any, from: Vector3, to: Vector3): number?
		return DiscMath.hitFraction(from, to, target, 2.5)
	end
	local _, dir, bounces, outcome =
		DiscMath.advance(room(20, 20), Vector3.new(15, 0, 0), east, 15, 0, 3, R, SKIN, castPlanes, visit)
	check("wall protects", outcome == "Flying" and bounces == 1 and near(dir, -east), outcome)
end

-- Aim input
local back = Vector3.new(0, 0, 1)
local nan = 0 / 0
for name, bad in
	{
		["number"] = 5 :: any,
		["string"] = "x",
		["zero"] = Vector3.zero,
		["nan"] = Vector3.new(nan, 0, 1),
		["inf"] = Vector3.new(math.huge, 0, 0),
		["long"] = Vector3.new(500, 0, 0),
		["short"] = Vector3.new(0.1, 0, 0),
	}
do
	check("bad aim " .. name, near(DiscMath.sanitizeAim(bad, back), back))
end
check("bad aim nil", near(DiscMath.sanitizeAim(nil, back), back))
check("bad aim and bad fallback", near(DiscMath.sanitizeAim(nil, Vector3.yAxis), Vector3.new(0, 0, -1)))
check("good aim", near(DiscMath.sanitizeAim(east, back), east))
check("good aim keeps its rise", near(DiscMath.sanitizeAim(Vector3.new(0.8, 0.6, 0), back), Vector3.new(0.8, 0.6, 0)))
check("good aim gets length 1", near(DiscMath.sanitizeAim(Vector3.new(0.6, -0.45, 0), back), Vector3.new(0.8, -0.6, 0)))
for _, steep in { Vector3.yAxis, -Vector3.yAxis, Vector3.new(0.1, 0.99, 0) } do
	local aim = DiscMath.sanitizeAim(steep, back)
	check("steep aim is held back", math.abs(math.abs(aim.Y) - 0.985) < 1e-3 and math.abs(aim.Magnitude - 1) < 1e-4, aim)
end

-- A disc between a floor and a ceiling: all three axes, nothing gets out
do
	local planes = room(20, 20)
	table.insert(planes, { point = Vector3.new(0, 0, 0), normal = Vector3.yAxis })
	table.insert(planes, { point = Vector3.new(0, 18, 0), normal = -Vector3.yAxis })
	local random = Random.new(3)
	local escaped, slowest = 0, 1
	for _ = 1, 40 do
		local pos, dir, bounces = Vector3.new(0, 3, 0), random:NextUnitVector(), 0
		for _ = 1, 200 do
			pos, dir, bounces =
				DiscMath.advance(planes, pos, dir, Config.MaxDiscSpeed * STEP, bounces, 1e6, R, SKIN, castPlanes, noTarget)
			slowest = math.min(slowest, dir.Magnitude)
			if math.abs(pos.X) > 20 - R or math.abs(pos.Z) > 20 - R or pos.Y < R or pos.Y > 18 - R then
				escaped += 1
				break
			end
		end
	end
	check("a closed room keeps the disc", escaped == 0 and slowest > 0.999, escaped)
	local start = Vector3.new(0, 3, 0)
	local pos, dir, bounces = DiscMath.advance(planes, start, down, 4, 0, 3, R, SKIN, castPlanes, noTarget)
	check("one floor bounce", bounces == 1 and near(dir, Vector3.new(1, 1, 0).Unit) and pos.Y > R, pos)
end

-- Launch point
do
	local planes = room(20, 20)
	local open = DiscMath.launchPoint(planes, Vector3.zero, east, 2.5, R, SKIN, castPlanes)
	check("launch in the open", near(open, Vector3.new(2.5, 0, 0)), open)
	local blocked = DiscMath.launchPoint(planes, Vector3.new(17.5, 0, 0), east, 2.5, R, SKIN, castPlanes)
	check("launch blocked by a wall", near(blocked, Vector3.new(17.5, 0, 0)), blocked)
	-- Thrower pressed into a corner, closer to both walls than the disc radius
	local corner = DiscMath.launchPoint(planes, Vector3.new(19.4, 0, 19.4), diagonal, 2.5, R, SKIN, castPlanes)
	check("launch from a corner fits", corner.X < 20 - R and corner.Z < 20 - R and corner.X > 18, corner)
	local pos, _, bounces = DiscMath.advance(planes, corner, diagonal, 5, 0, 3, R, SKIN, castPlanes, noTarget)
	check("throw into the corner bounces", bounces == 2 and pos.X < 20 - R and pos.Z < 20 - R, pos)
end

-- Return
do
	local pos, dir, caught = DiscMath.advanceReturn(Vector3.new(20, 3, 0), Vector3.new(0, 3, 0), 2, 3)
	check("return moves to the owner", not caught and near(pos, Vector3.new(18, 3, 0)) and dir == -east, pos)
	pos, dir, caught = DiscMath.advanceReturn(Vector3.new(4.5, 3, 0), Vector3.new(0, 3, 0), 2, 3)
	check("return is caught", caught and near(pos, Vector3.new(3, 3, 0)), pos)
	pos, dir, caught = DiscMath.advanceReturn(Vector3.new(0, 12, 0), Vector3.zero, 2, 3)
	check("return comes down to the owner", not caught and near(pos, Vector3.new(0, 10, 0)) and dir == -Vector3.yAxis, pos)
	pos, dir, caught = DiscMath.advanceReturn(Vector3.zero, Vector3.zero, 2, 3)
	check("return on top of the owner", caught and near(pos, Vector3.zero) and dir == nil, pos)
end

return result
