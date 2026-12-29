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
