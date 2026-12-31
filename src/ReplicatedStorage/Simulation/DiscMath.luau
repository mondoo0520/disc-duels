--!strict
-- Pure disc math: no instances, no clock, no Config. Tested in Edit by ServerStorage.Tests.DiscMathTests.
-- Discs fly and bounce in all three axes. A person is an upright line around the root (from `low` below it to `high`
-- above it) with a radius around that line.
-- `ctx` is handed to the callbacks untouched, so callers need no closures per step.

-- Sphere cast against everything solid: returns the travel distance and the surface normal, or nil.
export type Cast = (ctx: any, from: Vector3, radius: number, dir: Vector3, distance: number) -> (number?, Vector3?)
-- Called for each straight piece of the path: returns the fraction (0..1) where the disc hits someone, or nil.
export type Visit = (ctx: any, from: Vector3, to: Vector3) -> number?
export type Outcome = "Flying" | "Returning" | "Hit"

local MAX_CONTACTS_PER_STEP = 4
local MIN_DISTANCE = 1e-3
local MIN_FLAT = 0.05
local PROBE_RADIUS = 0.2 -- thin enough to fit between a character's center and a wall it touches
local PROBE_COUNT = 8
local MAX_RISE = 0.985 -- steepest aim, up or down, as a sine (80 degrees)
local MAX_CLEAR_PASSES = 4

local PROBES: { Vector3 } = { Vector3.yAxis, -Vector3.yAxis }
for i = 1, PROBE_COUNT do
	local angle = (i - 1) * 2 * math.pi / PROBE_COUNT
	table.insert(PROBES, Vector3.new(math.cos(angle), 0, math.sin(angle)))
end

local DiscMath = {}

-- Horizontal unit vector, or nil when the input has no usable horizontal part.
function DiscMath.flatUnit(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	local m = flat.Magnitude
	if m ~= m or m == math.huge or m < MIN_FLAT then
		return nil
	end
	return flat / m
end

-- Client input is never trusted: wrong type, NaN, infinity or wrong length gives the flat fallback direction.
-- A good aim keeps its rise up to MAX_RISE.
function DiscMath.sanitizeAim(value: any, fallback: Vector3): Vector3
	local level = DiscMath.flatUnit(fallback) or Vector3.new(0, 0, -1)
	if typeof(value) ~= "Vector3" then
		return level
	end
	local v = value :: Vector3
	local m = v.Magnitude
	if m ~= m or m < 0.5 or m > 1.5 then
		return level
	end
	local rise = math.clamp(v.Y / m, -MAX_RISE, MAX_RISE)
	return (DiscMath.flatUnit(v / m) or level) * math.sqrt(1 - rise * rise) + Vector3.yAxis * rise
end

-- Mirrors a direction on a surface.
function DiscMath.reflect(dir: Vector3, normal: Vector3): Vector3
	local m = normal.Magnitude
	if m ~= m or m < 0.5 then
		return -dir -- no usable normal: go back the way it came
	end
	local n = normal / m
	local along = dir:Dot(n)
	if along >= 0 then
		return dir -- already leaving this surface
	end
	return (dir - 2 * along * n).Unit
end

-- Closest distance from the segment a-b to a body around `root`, and the fraction (0..1) of a-b where it happens.
-- Without `low` and `high` the body is a point.
function DiscMath.segmentBody(a: Vector3, b: Vector3, root: Vector3, low: number?, high: number?): (number, number)
	local d = b - a
	local lengthSq = d:Dot(d)
	local bottom, top = root.Y - (low or 0), root.Y + (high or 0)
	local t = 0
	if lengthSq > 0 then
		local flatSq = d.X * d.X + d.Z * d.Z
		if flatSq > 1e-6 then
			t = ((root.X - a.X) * d.X + (root.Z - a.Z) * d.Z) / flatSq
		else
			t = (root.Y - a.Y) / d.Y
		end
		t = math.clamp(t, 0, 1)
		-- Above or below the body its end is what counts. The distance is convex along a-b, so when the best place for
		-- that end lies beside the body, the closest place is where the path passes the end.
		local y = a.Y + d.Y * t
		local edge = if y > top then top elseif y < bottom then bottom else nil
		if edge then
			local close = math.clamp((Vector3.new(root.X, edge, root.Z) - a):Dot(d) / lengthSq, 0, 1)
			local closeY = a.Y + d.Y * close
			t = if (y > top and closeY < top) or (y < bottom and closeY > bottom) then (edge - a.Y) / d.Y else close
		end
	end
	local p = a + d * t
	return (p - Vector3.new(root.X, math.clamp(p.Y, bottom, top), root.Z)).Magnitude, t
end

-- Fraction of a-b where the disc is closest to the body if it comes within radius, else nil.
function DiscMath.hitFraction(
	a: Vector3,
	b: Vector3,
	root: Vector3,
	radius: number,
	low: number?,
	high: number?
): number?
	local distance, t = DiscMath.segmentBody(a, b, root, low, high)
	return if distance <= radius then t else nil
end

-- Wall search for a flying disc. A cast does not see walls it already overlaps (acute corners, narrow gaps),
-- so a thin core is cast too: a wall that only the core meets counts as touched, and nothing gets through.
local function sweep(
	ctx: any,
	from: Vector3,
	radius: number,
	dir: Vector3,
	distance: number,
	cast: Cast
): (number?, Vector3?)
	local wide, wideNormal = cast(ctx, from, radius, dir, distance)
	local core, coreNormal = cast(ctx, from, PROBE_RADIUS, dir, distance)
	if core and coreNormal and (wide == nil or wide > core) then
		local approach = -dir:Dot(coreNormal)
		if approach > 0 then
			return math.max(0, core - (radius - PROBE_RADIUS) / approach), coreNormal
		end
	end
	return wide, wideNormal
end

-- One step of flight. Returns position, direction, bounce count and what happened.
-- The contact after `maxBounces` bounces starts the return.
function DiscMath.advance(
	ctx: any,
	pos: Vector3,
	dir: Vector3,
	distance: number,
	bounces: number,
	maxBounces: number,
	radius: number,
	skin: number,
	cast: Cast,
	visit: Visit
): (Vector3, Vector3, number, Outcome)
	local left = distance
	for _ = 1, MAX_CONTACTS_PER_STEP do
		if left <= MIN_DISTANCE then
			break
		end
		local hitDistance, normal = sweep(ctx, pos, radius, dir, left, cast)
		-- Stop a little short: a cast does not see walls it already touches (corners).
		local stop = pos + dir * (if hitDistance then math.max(0, hitDistance - skin) else left)
		local t = visit(ctx, pos, stop)
		if t then
			return pos:Lerp(stop, t), dir, bounces, "Hit"
		end
		pos = stop
		if hitDistance == nil or normal == nil then
			break
		end
		if bounces >= maxBounces then
			return pos, dir, bounces, "Returning"
		end
		left -= hitDistance
		bounces += 1
		dir = DiscMath.reflect(dir, normal)
		-- In a narrow corner the push must not press the disc into the other wall.
		local room = cast(ctx, pos, radius, normal, 2 * skin)
		pos += normal * (if room then room / 2 else skin)
	end
	return pos, dir, bounces, "Flying"
end

-- Moves a point away from nearby walls, floors and ceilings until a disc fits there. Without this a thrower
-- hugging a wall would start the disc inside it, and the cast would miss that wall.
function DiscMath.clearOfWalls(ctx: any, pos: Vector3, radius: number, skin: number, cast: Cast): Vector3
	-- Leaving one wall can press into another, so look again until nothing is too close.
	for _ = 1, MAX_CLEAR_PASSES do
		local moved = false
		for _, probe in PROBES do
			local distance, n = cast(ctx, pos, PROBE_RADIUS, probe, radius)
			if distance and n then
				local toWall = PROBE_RADIUS + distance * math.max(0, -probe:Dot(n))
				local push = radius + 2 * skin - toWall
				if push > MIN_DISTANCE then
					-- Never push the center through a wall on the other side.
					local room = cast(ctx, pos, PROBE_RADIUS, n, push)
					pos += n * (if room then room / 2 else push)
					moved = true
				end
			end
		end
		if not moved then
			break
		end
	end
	return pos
end

-- Where a thrown disc starts: `offset` in front of the thrower, or at the thrower if a wall is in between.
function DiscMath.launchPoint(
	ctx: any,
	from: Vector3,
	dir: Vector3,
	offset: number,
	radius: number,
	skin: number,
	cast: Cast
): Vector3
	local origin = DiscMath.clearOfWalls(ctx, from, radius, skin, cast)
	local blocked = sweep(ctx, origin, radius, dir, offset + skin, cast)
	return if blocked then origin else origin + dir * offset
end

-- One step of the return flight. Goes straight to the owner through walls.
-- Returns position, direction and whether the owner caught it.
function DiscMath.advanceReturn(
	pos: Vector3,
	owner: Vector3,
	distance: number,
	catchRadius: number
): (Vector3, Vector3?, boolean)
	local delta = owner - pos
	local gap = delta.Magnitude
	if gap < MIN_DISTANCE then
		return pos, nil, true
	end
	local dir = delta / gap
	if gap - distance <= catchRadius then
		return pos + dir * math.max(0, gap - catchRadius), dir, true
	end
	return pos + dir * distance, dir, false
end

return DiscMath
