--!strict
-- Pure disc math: no instances, no clock, no Config. Tested in Edit by ServerStorage.Tests.DiscMathTests.
-- `ctx` is handed to the callbacks untouched, so callers need no closures per step.

-- Sphere cast against walls: returns the travel distance and the surface normal, or nil.
export type Cast = (ctx: any, from: Vector3, radius: number, dir: Vector3, distance: number) -> (number?, Vector3?)
-- Called for each straight piece of the path: returns the fraction (0..1) where the disc hits someone, or nil.
export type Visit = (ctx: any, from: Vector3, to: Vector3) -> number?
export type Outcome = "Flying" | "Returning" | "Hit"

local MAX_CONTACTS_PER_STEP = 4
local MIN_DISTANCE = 1e-3
local MIN_FLAT = 0.05
local PROBE_RADIUS = 0.2 -- thin enough to fit between a character's center and a wall it touches
local PROBE_COUNT = 8
local MAX_CLEAR_PASSES = 4

local PROBES: { Vector3 } = {}
for i = 1, PROBE_COUNT do
	local angle = (i - 1) * 2 * math.pi / PROBE_COUNT
	PROBES[i] = Vector3.new(math.cos(angle), 0, math.sin(angle))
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

-- Client input is never trusted: wrong type, NaN, infinity or wrong length gives the fallback direction.
function DiscMath.sanitizeAim(value: any, fallback: Vector3): Vector3
	if typeof(value) == "Vector3" then
		local v = value :: Vector3
		local m = v.Magnitude
		if m == m and m >= 0.5 and m <= 1.5 then
			local flat = DiscMath.flatUnit(v)
			if flat then
				return flat
			end
		end
	end
	return DiscMath.flatUnit(fallback) or Vector3.new(0, 0, -1)
end

-- Mirrors a horizontal direction on a wall. Only the horizontal part of the normal counts.
function DiscMath.reflect(dir: Vector3, normal: Vector3): Vector3
	local n = DiscMath.flatUnit(normal)
	if n == nil then
		return -dir -- not a wall: go back the way it came
	end
	local along = dir:Dot(n)
	if along >= 0 then
		return dir -- already leaving this wall
	end
	return DiscMath.flatUnit(dir - 2 * along * n) or -dir
end

-- Closest horizontal distance from point p to segment a-b, and the fraction (0..1) where it happens.
function DiscMath.segmentPointXZ(a: Vector3, b: Vector3, p: Vector3): (number, number)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local px, pz = p.X - a.X, p.Z - a.Z
	local lengthSq = dx * dx + dz * dz
	local t = 0
	if lengthSq > 0 then
		t = math.clamp((px * dx + pz * dz) / lengthSq, 0, 1)
	end
	local ex, ez = px - dx * t, pz - dz * t
	return math.sqrt(ex * ex + ez * ez), t
end

-- Fraction of a-b where the disc is closest to p if it comes within radius, else nil.
function DiscMath.hitFraction(a: Vector3, b: Vector3, p: Vector3, radius: number): number?
	local distance, t = DiscMath.segmentPointXZ(a, b, p)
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
		local n = DiscMath.flatUnit(coreNormal)
		local approach = if n then -dir:Dot(n) else 0
		if approach > 0 then
			return math.max(0, core - (radius - PROBE_RADIUS) / approach), coreNormal
		end
	end
	return wide, wideNormal
end

-- One step of flight. Returns position, direction, bounce count and what happened.
-- The wall contact after `maxBounces` bounces starts the return.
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
		local n = DiscMath.flatUnit(normal)
		if n then
			-- In a narrow corner the push must not press the disc into the other wall.
			local room = cast(ctx, pos, radius, n, 2 * skin)
			pos += n * (if room then room / 2 else skin)
		end
	end
	return pos, dir, bounces, "Flying"
end

-- Moves a point away from nearby walls until a disc fits there. Without this a thrower
-- hugging a wall would start the disc inside it, and the cast would miss that wall.
function DiscMath.clearOfWalls(ctx: any, pos: Vector3, radius: number, skin: number, cast: Cast): Vector3
	-- Leaving one wall can press into another, so look again until nothing is too close.
	for _ = 1, MAX_CLEAR_PASSES do
		local moved = false
		for _, probe in PROBES do
			local distance, normal = cast(ctx, pos, PROBE_RADIUS, probe, radius)
			local n = if normal then DiscMath.flatUnit(normal) else nil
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
	local delta = Vector3.new(owner.X - pos.X, 0, owner.Z - pos.Z)
	local gap = delta.Magnitude
	if gap - distance <= catchRadius then
		local travel = math.max(0, gap - catchRadius)
		local dir = DiscMath.flatUnit(delta)
		return if dir then pos + dir * travel else pos, dir, true
	end
	local dir = delta / gap
	return pos + dir * distance, dir, false
end

return DiscMath
