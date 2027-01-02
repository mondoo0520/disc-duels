--!strict
-- Disc bodies, picked by `look.pattern` of the disc cosmetic. To add one, add a function to PATTERNS.
-- Pieces are clamped inside the rim, so no pattern can change the visible size or cover the team color.
-- Budget: 8 pieces per skin. Raise the height by 0.04 or more per layer, so faces never overlap.

export type Piece = {
	part: Part,
	offset: CFrame, -- from the disc center, Y is the disc axis
	size: Vector3,
	color: Color3,
	material: Enum.Material,
}
-- Diameters, lengths, widths and distances are fractions of the disc diameter, heights are studs.
-- `degrees` turns the piece around the disc axis, `out` moves it along that direction, `side` across it.
type Builder = {
	puck: (width: number, height: number, color: Color3, material: Enum.Material?) -> (),
	dot: (width: number, height: number, degrees: number, out: number, color: Color3, material: Enum.Material?) -> (),
	strip: (
		length: number,
		width: number,
		height: number,
		degrees: number,
		side: number,
		color: Color3,
		material: Enum.Material?
	) -> (),
	-- Flat right triangle: `wide` at the inner end, a point at the outer end, straight edge along the direction.
	fin: (
		length: number,
		wide: number,
		height: number,
		degrees: number,
		out: number,
		flip: boolean,
		color: Color3,
		material: Enum.Material?
	) -> (),
}

local BODY = 0.78 -- everything a skin draws stays inside this share of the diameter
local REACH = BODY / 2
local MAX_HEIGHT = 0.5
local WHITE = Color3.fromRGB(250, 252, 255)
local DARK = Color3.fromRGB(45, 50, 62)
local NEON = Enum.Material.Neon

local PATTERNS: { [string]: (look: any, add: Builder, material: Enum.Material) -> () } = {}

function PATTERNS.Plain(look, add, material)
	add.puck(BODY, 0.34, look.body, material)
	add.puck(0.3, 0.42, look.accent or DARK)
end

function PATTERNS.Button(look, add, material)
	add.puck(BODY, 0.3, look.body, material)
	add.puck(0.58, 0.35, look.accent or WHITE, material)
	for index = 0, 3 do
		add.dot(0.13, 0.41, 45 + index * 90, 0.14, look.detail or DARK)
	end
end

function PATTERNS.Slices(look, add, material)
	local pith = look.detail or WHITE
	add.puck(BODY, 0.28, look.body, material)
	add.puck(0.68, 0.32, pith, material)
	add.puck(0.6, 0.36, look.accent or WHITE, material)
	for index = 0, 2 do
		add.strip(0.62, 0.05, 0.4, index * 60, 0, pith, material)
	end
	add.puck(0.12, 0.44, pith, material)
end

function PATTERNS.Target(look, add, material)
	local light = look.accent or WHITE
	add.puck(BODY, 0.28, look.body, material)
	add.puck(0.58, 0.33, light, material)
	add.puck(0.38, 0.38, look.body, material)
	add.puck(0.18, 0.43, light, material)
end

function PATTERNS.Stripe(look, add, material)
	add.puck(BODY, 0.3, look.body, material)
	add.strip(0.68, 0.12, 0.36, 0, 0.12, look.accent or WHITE, material)
	add.strip(0.68, 0.12, 0.36, 0, -0.12, look.accent or WHITE, material)
	add.strip(0.76, 0.05, 0.36, 0, 0, look.detail or DARK, material)
end

function PATTERNS.Flower(look, add, material)
	add.puck(BODY, 0.26, look.detail or DARK, material)
	for index = 0, 5 do
		add.dot(0.24, 0.35, index * 60, 0.25, look.body, material)
	end
	add.puck(0.3, 0.42, look.accent or WHITE, material)
end

function PATTERNS.Gear(look, add, material)
	local dark = look.detail or DARK
	add.puck(BODY, 0.24, dark)
	for index = 0, 2 do
		add.strip(0.75, 0.17, 0.33, index * 60, 0, look.body, material)
	end
	add.puck(0.54, 0.37, look.body, material)
	add.puck(0.3, 0.42, look.accent or WHITE, material)
	add.puck(0.14, 0.47, dark)
end

function PATTERNS.Paw(look, add, material)
	local pad = look.accent or WHITE
	add.puck(BODY, 0.3, look.body, material)
	add.dot(0.34, 0.38, 180, 0.11, pad, material)
	for index = 0, 3 do
		add.dot(0.15, 0.38, -63 + index * 42, 0.25, pad, material)
	end
end

function PATTERNS.Pinwheel(look, add, material)
	add.puck(BODY, 0.26, look.detail or WHITE, material)
	for index = 0, 3 do
		local color = if index % 2 == 0 then look.body else look.accent or WHITE
		add.fin(0.38, 0.25, 0.36, index * 90, 0, false, color, material)
	end
	add.puck(0.15, 0.44, look.detail or WHITE, NEON)
end

function PATTERNS.Moon(look, add, material)
	local star = look.detail or WHITE
	add.puck(BODY, 0.28, look.body, material)
	add.dot(0.58, 0.34, 180, 0.05, look.accent or WHITE, NEON)
	add.dot(0.48, 0.39, 0, 0.09, look.body, material)
	add.dot(0.12, 0.45, 0, 0.1, star, NEON)
	add.dot(0.07, 0.45, 55, 0.22, star, NEON)
	add.dot(0.09, 0.45, -50, 0.25, star, NEON)
end

function PATTERNS.Bolt(look, add, material)
	local glow = look.accent or WHITE
	add.puck(BODY, 0.26, glow, NEON)
	add.puck(0.68, 0.32, look.body, material)
	add.fin(0.38, 0.19, 0.4, 0, -0.07, false, glow, NEON)
	add.fin(0.38, 0.19, 0.4, 180, -0.07, false, glow, NEON)
	add.dot(0.07, 0.38, 50, 0.27, glow, NEON)
	add.dot(0.07, 0.38, 230, 0.27, glow, NEON)
end

function PATTERNS.Galaxy(look, add, material)
	add.puck(BODY, 0.26, look.body, material)
	for arm, color in { look.accent or WHITE, look.detail or WHITE } do
		local from = arm * 180
		-- Not neon: glowing dots this close melt into one white blob.
		add.dot(0.17, 0.41, from, 0.15, color)
		add.dot(0.13, 0.37, from + 45, 0.24, color)
		add.dot(0.09, 0.33, from + 82, 0.31, color)
	end
	add.puck(0.15, 0.47, WHITE, NEON)
end

function PATTERNS.Blades(look, add, material)
	add.puck(BODY, 0.24, look.detail or DARK)
	for index = 0, 2 do
		add.fin(0.38, 0.17, 0.38, index * 120, 0, false, look.body, NEON)
		add.fin(0.38, 0.17, 0.38, index * 120, 0, true, look.accent or WHITE, material)
	end
	add.puck(0.2, 0.45, look.body, NEON)
end

function PATTERNS.Eclipse(look, add, material)
	local night = look.detail or DARK
	add.puck(BODY, 0.24, night, material)
	for index = 0, 2 do
		add.strip(0.76, 0.08, 0.3, index * 60, 0, look.body, NEON)
	end
	add.puck(0.58, 0.34, look.body, NEON)
	add.puck(0.48, 0.39, night, material)
	add.dot(0.4, 0.43, 180, 0.035, (look.accent or WHITE):Lerp(night, 0.55), material)
	add.dot(0.16, 0.49, 35, 0.24, WHITE, NEON)
end

-- Six arms with a dot between every second pair.
function PATTERNS.Snowflake(look, add, material)
	local snow = look.accent or WHITE
	add.puck(BODY, 0.28, look.body, material)
	for index = 0, 2 do
		add.strip(0.7, 0.07, 0.35, index * 60, 0, snow, material)
		add.dot(0.1, 0.35, 30 + index * 120, 0.24, snow, material)
	end
	add.puck(0.2, 0.41, snow, NEON)
end

-- A star drawn with five lines.
function PATTERNS.Pentagram(look, add, material)
	local line = look.accent or WHITE
	add.puck(BODY, 0.28, look.body, material)
	for index = 0, 4 do
		add.strip(0.63, 0.075, 0.34 + index * 0.012, index * 72, 0.102, line, NEON)
	end
	add.puck(0.18, 0.44, line, NEON)
end

-- Cut ice: three broad bars of glass with bright edges between them.
function PATTERNS.Crystal(look, add, material)
	add.puck(BODY, 0.24, look.detail or DARK)
	for index = 0, 2 do
		add.strip(0.72, 0.2, 0.34, index * 60, 0, look.body, material)
		add.strip(0.6, 0.035, 0.29, 30 + index * 60, 0, look.accent or WHITE, NEON)
	end
	add.puck(0.22, 0.42, look.accent or WHITE, NEON)
end

-- Curtains of light over a night sky: bars of uneven length that go from green to violet. `grade` 1 is painted,
-- 2 glows, 3 has more of them, stars, and burns all around.
function PATTERNS.Aurora(look, add, material)
	local grade = look.grade or 1
	local glow = if grade > 1 then NEON else material
	local green, violet = look.accent or WHITE, look.detail or WHITE
	local bars = if grade > 2 then { 0.3, 0.5, 0.4, 0.54, 0.34 } elseif grade > 1 then { 0.44, 0.66, 0.54, 0.4 } else { 0.5, 0.68, 0.44 }
	local reach = if grade > 2 then 0.21 elseif grade > 1 then 0.2 else 0.17
	if grade > 2 then
		add.puck(BODY, 0.24, violet:Lerp(WHITE, 0.15), NEON)
	end
	add.puck(if grade > 2 then 0.67 else BODY, 0.29, look.body, material)
	for index, length in bars do
		local at = (index - 1) / (#bars - 1)
		add.strip(length, if grade > 1 then 0.07 else 0.09, 0.36 + index * 0.012, 90, (at * 2 - 1) * reach, green:Lerp(violet, at), glow)
	end
	if grade > 1 then
		add.dot(0.06, 0.34, if grade > 2 then 49 else 54, if grade > 2 then 0.3 else 0.34, WHITE, NEON)
	end
end

local DiscPatterns = {}

-- Invisible until the caller sets Transparency.
function DiscPatterns.newPart(shape: Enum.PartType): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Transparency = 1
	return part
end

local function materialOf(name: any): Enum.Material
	local ok, material = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and material then material else Enum.Material.SmoothPlastic
end

-- Color for a ViewportFrame: neon burns out to white there, so it is given less to look as it does in the arena.
function DiscPatterns.viewColor(color: Color3, material: Enum.Material): Color3
	return if material == NEON then color:Lerp(Color3.new(), 0.34) else color
end

function DiscPatterns.has(pattern: any): boolean
	return PATTERNS[pattern] ~= nil
end

-- Unknown patterns are drawn as Plain. Parts are returned without a parent.
function DiscPatterns.build(look: any, diameter: number): { Piece }
	local pieces: { Piece } = {}
	local function push(shape: Enum.PartType, offset: CFrame, size: Vector3, color: Color3, material: Enum.Material?)
		local part = DiscPatterns.newPart(shape)
		part.Name = "DiscPiece"
		table.insert(pieces, {
			part = part,
			offset = offset,
			size = size,
			color = color,
			material = material or Enum.Material.SmoothPlastic,
		})
	end
	-- Shrinks a piece whose farthest corner would leave the body.
	local function fit(x: number, z: number): number
		return math.min(1, REACH / math.max(math.sqrt(x * x + z * z), 0.001)) * diameter
	end
	local function turned(degrees: number): CFrame
		return CFrame.Angles(0, math.rad(degrees), 0)
	end
	local builder: Builder = {} :: any
	function builder.dot(width, height, degrees, out, color, material)
		local unit = fit(out + width / 2, 0)
		push(
			Enum.PartType.Cylinder,
			turned(degrees) * CFrame.new(out * unit, 0, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Vector3.new(math.min(height, MAX_HEIGHT), width * unit, width * unit),
			color,
			material
		)
	end
	function builder.puck(width, height, color, material)
		builder.dot(width, height, 0, 0, color, material)
	end
	function builder.strip(length, width, height, degrees, side, color, material)
		local unit = fit(length / 2, math.abs(side) + width / 2)
		push(
			Enum.PartType.Block,
			turned(degrees) * CFrame.new(0, 0, side * unit),
			Vector3.new(length * unit, math.min(height, MAX_HEIGHT), width * unit),
			color,
			material
		)
	end
	function builder.fin(length, wide, height, degrees, out, flip, color, material)
		local unit = math.min(fit(out + length, 0), fit(out, wide))
		local across = if flip then -1 else 1
		-- A wedge on its side: its thickness points up and its point points outward.
		local lying = CFrame.fromMatrix(
			Vector3.new((out + length / 2) * unit, 0, across * wide / 2 * unit),
			Vector3.new(0, -across, 0),
			Vector3.new(0, 0, across),
			Vector3.new(-1, 0, 0)
		)
		push(
			Enum.PartType.Wedge,
			turned(degrees) * lying,
			Vector3.new(math.min(height, MAX_HEIGHT), wide * unit, length * unit),
			color,
			material
		)
	end
	local pattern = PATTERNS[look.pattern] or PATTERNS.Plain
	pattern(look, builder, materialOf(look.material))
	return pieces
end

return DiscPatterns
