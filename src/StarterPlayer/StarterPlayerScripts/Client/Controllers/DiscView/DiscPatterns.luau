--!strict
-- Disc bodies, picked by `look.pattern` of the disc cosmetic. To add one, add a function to PATTERNS.
-- Pieces are clamped inside the rim, so no pattern can change the visible size or cover the team color.

export type Piece = {
	part: Part,
	offset: CFrame, -- from the disc center, Y is the disc axis
	size: Vector3,
	color: Color3,
	material: Enum.Material,
}
-- Diameters, lengths and widths are fractions of the disc diameter, heights are studs.
type Builder = {
	puck: (diameter: number, height: number, color: Color3, material: Enum.Material) -> (),
	rod: (length: number, width: number, degrees: number, color: Color3, material: Enum.Material) -> (),
}

local BODY = 0.78 -- everything a skin draws stays inside this share of the diameter
local MAX_HEIGHT = 0.5
local WHITE = Color3.fromRGB(250, 252, 255)
local DARK = Color3.fromRGB(45, 50, 62)

local PATTERNS: { [string]: (look: any, add: Builder, material: Enum.Material) -> () } = {}

function PATTERNS.Plain(look, add, material)
	add.puck(BODY, 0.34, look.body, material)
	add.puck(0.3, 0.42, look.accent or DARK, Enum.Material.SmoothPlastic)
end

function PATTERNS.Spokes(look, add, material)
	add.puck(BODY, 0.26, look.body, material)
	for index = 0, 2 do
		add.rod(BODY, 0.14, index * 60, look.accent or WHITE, Enum.Material.Neon)
	end
	add.puck(0.24, 0.5, look.accent or WHITE, Enum.Material.Neon)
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

-- Unknown patterns are drawn as Plain. Parts are returned without a parent.
function DiscPatterns.build(look: any, diameter: number): { Piece }
	local pieces: { Piece } = {}
	local function push(offset: CFrame, size: Vector3, color: Color3, material: Enum.Material)
		local part = DiscPatterns.newPart(Enum.PartType.Cylinder)
		part.Name = "DiscPiece"
		table.insert(pieces, { part = part, offset = offset, size = size, color = color, material = material })
	end
	local builder: Builder = {
		puck = function(share, height, color, material)
			local width = math.min(share, BODY) * diameter
			local tall = math.min(height, MAX_HEIGHT)
			push(CFrame.Angles(0, 0, math.rad(90)), Vector3.new(tall, width, width), color, material)
		end,
		rod = function(length, width, degrees, color, material)
			local thick = math.min(width, 0.2) * diameter
			local size = Vector3.new(math.min(length, BODY) * diameter, thick, thick)
			-- Centered in the body, so only a low ridge shows on both faces.
			push(CFrame.Angles(0, math.rad(degrees), 0), size, color, material)
		end,
	}
	local pattern = PATTERNS[look.pattern] or PATTERNS.Plain
	pattern(look, builder, materialOf(look.material))
	return pieces
end

return DiscPatterns
