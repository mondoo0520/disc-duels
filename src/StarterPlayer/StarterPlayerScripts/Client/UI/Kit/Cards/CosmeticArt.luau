--!strict
-- Flat pictures of trails and KO effects for the cosmetic cards, one drawing per `look.style`.
-- To add one, add a function to TRAIL or KO. Unknown styles are drawn as the default one.
-- Drawings use a fixed set of rounded frames, later ones on top. Positions and sizes are shares of the picture.

local Kit = script.Parent.Parent
local Shapes = require(Kit:WaitForChild("Shapes")) :: any
local Tokens = require(Kit:WaitForChild("Tokens")) :: any
local COLOR = Tokens.COLOR

local BITS = 34
local CENTER = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
local NIGHT = Color3.fromRGB(18, 12, 30)

type Extra = {
	turn: number?, -- degrees
	round: number?, -- corner share, 0.5 when left out
	ring: number?, -- hollow, with a line this thick
	clear: number?, -- transparency
}
type Put = (x: number, y: number, width: number, height: number, color: Color3, extra: Extra?) -> ()
type Draw = (put: Put, colors: { Color3 }) -> ()

local function pick(colors: { Color3 }, index: number): Color3
	return colors[(index - 1) % #colors + 1]
end

-- Two crossed slivers read as a twinkle.
local function star(put: Put, x: number, y: number, size: number, color: Color3)
	put(x, y, size, size * 0.24, color)
	put(x, y, size * 0.24, size, color)
end

local function newCanvas(frame: Frame)
	local bits: { any } = {}
	for index = 1, BITS do
		local bit = Shapes.make("Frame", frame, { Name = "Bit", AnchorPoint = CENTER, Visible = false, ZIndex = 2 })
		local corner = Shapes.round(bit, UDim.new(0.5, 0))
		local line = Shapes.stroke(bit, WHITE, 0.1)
		line.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		line.Enabled = false
		bits[index] = { frame = bit, corner = corner, line = line }
	end
	local used = 0
	local function put(x: number, y: number, width: number, height: number, color: Color3, extra: Extra?)
		used += 1
		local bit = bits[used]
		if not bit then
			return
		end
		local ring = extra and extra.ring
		local clear = extra and extra.clear or 0
		bit.frame.Position = UDim2.fromScale(x, y)
		bit.frame.Size = UDim2.fromScale(width, height)
		bit.frame.Rotation = extra and extra.turn or 0
		bit.frame.BackgroundColor3 = color
		bit.frame.BackgroundTransparency = if ring then 1 else clear
		bit.corner.CornerRadius = UDim.new(extra and extra.round or 0.5, 0)
		bit.line.Enabled = ring ~= nil
		bit.line.Color = color
		bit.line.Thickness = ring or 0
		bit.line.Transparency = clear
		bit.frame.Visible = true
	end
	return function(draw: Draw, colors: { Color3 })
		used = 0
		draw(put, colors)
		for index = used + 1, BITS do
			bits[index].frame.Visible = false
		end
	end
end

-- ---------------------------------------------------------------- KO effects

local KO: { [string]: Draw } = {}

function KO.Pop(put, colors)
	for index = 0, 8 do
		local angle = index * math.pi * 2 / 9
		local size = if index % 2 == 0 then 0.2 else 0.14
		put(0.5 + math.cos(angle) * 0.27, 0.5 + math.sin(angle) * 0.27, size, size, pick(colors, index % 2 + 1))
	end
	put(0.5, 0.5, 0.36, 0.36, pick(colors, 1))
	star(put, 0.5, 0.5, 0.26, COLOR.Sub)
end

function KO.Confetti(put, colors)
	for index = 1, 26 do
		local angle, reach = index * 2.4, 0.14 + (index * 7 % 11) * 0.031
		put(0.5 + math.cos(angle) * reach, 0.5 + math.sin(angle) * reach, 0.1, 0.06, pick(colors, index), {
			turn = index * 47,
			round = if index % 3 == 0 then 0.5 else 0.12,
		})
	end
	star(put, 0.5, 0.5, 0.34, WHITE)
end

function KO.Bubbles(put, colors)
	local spots = {
		{ 0.46, 0.56, 0.4 },
		{ 0.75, 0.38, 0.28 },
		{ 0.27, 0.26, 0.26 },
		{ 0.78, 0.74, 0.2 },
		{ 0.18, 0.72, 0.18 },
		{ 0.55, 0.16, 0.16 },
	}
	for index, spot in spots do
		local x, y, size = spot[1], spot[2], spot[3]
		put(x, y, size, size, pick(colors, 2), { clear = 0.72 })
		put(x, y, size, size, pick(colors, 1), { ring = 0.1 })
		put(x - size * 0.2, y - size * 0.2, size * 0.22, size * 0.22, pick(colors, 3))
		put(0.5 + math.cos(index * 1.9) * 0.44, 0.5 + math.sin(index * 1.9) * 0.44, 0.045, 0.045, pick(colors, 3))
	end
end

function KO.Firework(put, colors)
	for index = 0, 9 do
		local angle = index * math.pi / 5
		local x, y = math.cos(angle), math.sin(angle)
		put(0.5 + x * 0.3, 0.5 + y * 0.3, 0.2, 0.035, pick(colors, 1), { turn = math.deg(angle) })
		put(0.5 + x * 0.44, 0.5 + y * 0.44, 0.085, 0.085, pick(colors, 1))
		local between = angle + math.pi / 10
		put(0.5 + math.cos(between) * 0.24, 0.5 + math.sin(between) * 0.24, 0.07, 0.07, pick(colors, 2))
	end
	star(put, 0.5, 0.5, 0.28, WHITE)
	star(put, 0.8, 0.2, 0.18, pick(colors, 3))
end

function KO.Spikes(put, colors)
	for index = 0, 13 do
		local angle = index * math.pi / 7
		local long = if index % 2 == 0 then 0.42 else 0.3
		put(0.5 + math.cos(angle) * long * 0.56, 0.5 + math.sin(angle) * long * 0.56, long, 0.09, pick(colors, index % 2 + 1), {
			turn = math.deg(angle),
		})
	end
	put(0.5, 0.5, 0.24, 0.24, pick(colors, 3))
	put(0.5, 0.5, 0.13, 0.13, WHITE)
end

function KO.Pillar(put, colors)
	put(0.5, 0.82, 0.92, 0.26, pick(colors, 3), { ring = 0.12 })
	put(0.5, 0.82, 0.62, 0.17, pick(colors, 2), { ring = 0.14 })
	put(0.5, 0.44, 0.36, 0.84, pick(colors, 1), { clear = 0.35 })
	put(0.5, 0.44, 0.22, 0.84, pick(colors, 1))
	put(0.5, 0.44, 0.1, 0.82, pick(colors, 2))
	star(put, 0.2, 0.5, 0.2, pick(colors, 2))
	star(put, 0.82, 0.32, 0.24, pick(colors, 2))
	star(put, 0.26, 0.17, 0.15, pick(colors, 3))
	star(put, 0.76, 0.6, 0.13, pick(colors, 3))
end

function KO.Portal(put, colors)
	put(0.5, 0.5, 0.94, 0.94, pick(colors, 1), { ring = 0.05 })
	put(0.5, 0.5, 0.8, 0.8, pick(colors, 1), { clear = 0.65 })
	for arm = 0, 2 do
		for step = 1, 8 do
			local angle = arm * math.pi * 2 / 3 + step * 0.36
			local reach, size = 0.05 + step * 0.046, 0.05 + step * 0.012
			put(0.5 + math.cos(angle) * reach, 0.5 + math.sin(angle) * reach, size, size, pick(colors, if step > 5 then 1 else 2))
		end
	end
	put(0.5, 0.5, 0.17, 0.17, pick(colors, 3))
end

function KO.Eclipse(put, colors)
	put(0.5, 0.5, 0.76, 0.76, pick(colors, 2), { clear = 0.5 })
	for index = 0, 11 do
		local angle = index * math.pi / 6
		local long = if index % 2 == 0 then 0.24 else 0.15
		local reach = 0.24 + long / 2
		put(0.5 + math.cos(angle) * reach, 0.5 + math.sin(angle) * reach, long, 0.07, pick(colors, 1), {
			turn = math.deg(angle),
		})
	end
	put(0.5, 0.5, 0.58, 0.58, pick(colors, 1))
	put(0.5, 0.5, 0.48, 0.48, NIGHT)
	put(0.68, 0.32, 0.13, 0.13, pick(colors, 3))
	star(put, 0.68, 0.32, 0.42, pick(colors, 3))
end

function KO.Meteors(put, colors)
	local streaks = { { 0.3, 0.3, 0.34 }, { 0.62, 0.22, 0.28 }, { 0.78, 0.5, 0.36 }, { 0.44, 0.58, 0.42 }, { 0.2, 0.68, 0.24 } }
	for index, streak in streaks do
		local x, y, long = streak[1], streak[2], streak[3]
		put(x, y, long, 0.05, pick(colors, 1), { turn = -52, clear = 0.45 })
		local dx, dy = math.cos(math.rad(-52)) * long / 2, math.sin(math.rad(-52)) * long / 2
		star(put, x - dx, y - dy, 0.19, pick(colors, index % 2 + 1))
	end
	put(0.5, 0.88, 0.7, 0.16, pick(colors, 3), { ring = 0.14 })
	star(put, 0.84, 0.16, 0.14, pick(colors, 3))
	star(put, 0.14, 0.16, 0.12, pick(colors, 3))
end

function KO.Aurora(put, colors)
	for index = 0, 8 do
		local x = 0.12 + index * 0.095
		local tall = 0.5 + math.sin(index * 1.1) * 0.16
		put(x, 0.5 - math.sin(index * 0.9) * 0.06, 0.1, tall, pick(colors, index % 2 + 1), { clear = 0.35 })
		put(x, 0.5 + tall * 0.34, 0.07, tall * 0.3, WHITE, { clear = 0.6 })
	end
	put(0.5, 0.86, 0.84, 0.14, pick(colors, 2), { ring = 0.16 })
	star(put, 0.24, 0.16, 0.18, pick(colors, 3))
	star(put, 0.72, 0.12, 0.14, pick(colors, 3))
	star(put, 0.88, 0.3, 0.1, pick(colors, 3))
end

-- ---------------------------------------------------------------- trails

-- `at` is the share of the way from the tail to the disc, `side` the distance from the path.
local function along(at: number, side: number): (number, number)
	return 0.1 + at * 0.64 + side * 0.65, 0.86 - at * 0.55 + side * 0.76
end

local PATH_TURN = -40.7
local TEAM = COLOR.Mine
local TRAIL: { [string]: Draw } = {}

function TRAIL.Ribbon() end

function TRAIL.Sparks(put, _colors)
	for index = 1, 8 do
		local x, y = along(index / 9, if index % 2 == 0 then 0.1 else -0.1)
		star(put, x, y, 0.07 + index * 0.017, TEAM:Lerp(WHITE, 0.55))
	end
end

function TRAIL.Bubbles(put, colors)
	for index = 1, 7 do
		local x, y = along(index / 8, if index % 2 == 0 then 0.09 else -0.1)
		local size = 0.2 - index * 0.013
		put(x, y, size, size, TEAM:Lerp(WHITE, 0.35), { ring = 0.13 })
		put(x - size * 0.18, y - size * 0.18, size * 0.24, size * 0.24, pick(colors, 1))
	end
end

function TRAIL.Twin(put, colors)
	for index = 0, 14 do
		local at = index / 15
		local swing = math.sin(at * math.pi * 3) * 0.13
		local size = 0.035 + at * 0.03
		local x, y = along(at, swing)
		put(x, y, size, size, TEAM:Lerp(WHITE, 0.25))
		x, y = along(at, -swing)
		put(x, y, size, size, pick(colors, 1))
	end
end

function TRAIL.Puffs(put, colors)
	for index = 1, 9 do
		local at = index / 10
		local x, y = along(at, if index % 2 == 0 then 0.055 else -0.055)
		local size = 0.27 - at * 0.08
		put(x, y, size, size, TEAM:Lerp(pick(colors, 1), 0.25 + at * 0.7), { clear = 0.4 - at * 0.35 })
	end
end

function TRAIL.Comet(put, colors)
	for index = 1, 12 do
		local at = index / 12
		local x, y = along(at, 0)
		local size = 0.03 + at * at * 0.42
		put(x, y, size, size, TEAM:Lerp(pick(colors, 1), at * 0.55), { clear = 0.6 })
	end
	for index = 1, 6 do
		local x, y = along(index / 7, if index % 2 == 0 then 0.17 else -0.17)
		star(put, x, y, 0.13, pick(colors, index % 2 + 1))
	end
end

function TRAIL.Ripples(put, colors)
	for index = 1, 5 do
		local at = index / 6
		local x, y = along(at, 0)
		local size = 0.46 - at * 0.26
		put(x, y, size, size * 0.5, pick(colors, 1), { ring = 0.13, clear = 0.45 - at * 0.45 })
		put(x, y, size * 0.5, size * 0.25, pick(colors, 2), { ring = 0.16, clear = 0.45 - at * 0.45 })
	end
end

function TRAIL.Rails(put, colors)
	for _, side in { -0.13, 0.13 } do
		local x, y = along(0.46, side)
		put(x, y, 0.8, 0.05, pick(colors, 1), { turn = PATH_TURN })
	end
	for index = 1, 4 do
		local x, y = along(index / 5 - 0.04, if index % 2 == 0 then 0.03 else -0.03)
		star(put, x, y, 0.13 + index * 0.02, pick(colors, 2))
	end
end

function TRAIL.Eclipse(put, colors)
	for index = 0, 11 do
		local at = index / 12
		local x, y = along(at, math.sin(at * math.pi * 3) * 0.16)
		put(x, y, 0.05, 0.05, pick(colors, 2))
	end
	for index = 1, 5 do
		local at = index / 6
		local x, y = along(at, 0)
		local size = 0.09 + at * 0.11
		put(x, y, size * 1.4, size * 1.4, pick(colors, 1))
		put(x, y, size, size, NIGHT)
	end
end

function TRAIL.Snowfall(put, colors)
	for index = 1, 14 do
		local at = index / 15
		local x, y = along(at, ((index * 5) % 7 - 3) * 0.045)
		local size = 0.045 + (index % 3) * 0.02
		put(x, y + (1 - at) * 0.08, size, size, pick(colors, 1), { clear = 0.45 * (1 - at) })
	end
	for index = 1, 3 do
		local x, y = along(index / 4, if index % 2 == 0 then 0.13 else -0.13)
		star(put, x, y, 0.13, pick(colors, 1))
	end
end

function TRAIL.Curtain(put, colors)
	for index = 0, 12 do
		local at = index / 13
		local x, y = along(at, math.sin(at * math.pi * 2.5) * 0.04)
		put(x, y - 0.13, 0.06, 0.3, pick(colors, 1), { clear = 0.35 + (1 - at) * 0.4 })
		put(x + 0.02, y - 0.25, 0.05, 0.22, pick(colors, 2), { clear = 0.45 + (1 - at) * 0.4 })
	end
end

function TRAIL.MilkyWay(put, colors)
	for index = 1, 6 do
		local at = index / 7
		local x, y = along(at, 0)
		put(x, y, 0.28, 0.28, pick(colors, 2), { clear = 0.68 })
	end
	for index = 1, 9 do
		local at = index / 10
		local x, y = along(at, ((index * 4) % 9 - 4) * 0.036)
		star(put, x, y, 0.07 + (index % 3) * 0.035, if index % 3 == 0 then WHITE else pick(colors, 1))
	end
end

-- ---------------------------------------------------------------- pictures

local CosmeticArt = {}

-- `kind` is "KO" or "Trail". True when the style has its own drawing.
function CosmeticArt.has(kind: string, style: any): boolean
	return (if kind == "KO" then KO else TRAIL)[style] ~= nil
end

local function colorsOf(look: any): { Color3 }
	local colors = look and look.colors
	return if type(colors) == "table" and #colors > 0 then colors else { COLOR.Text, COLOR.Sub }
end

-- Draws into `frame` (square). Returns set(look).
function CosmeticArt.newKo(frame: Frame): (look: any) -> ()
	local show = newCanvas(frame)
	return function(look)
		show(look and KO[look.style] or KO.Pop, colorsOf(look))
	end
end

-- The disc and the team colored path are always there, as in the arena. The style is drawn around them.
function CosmeticArt.newTrail(frame: Frame): (look: any) -> ()
	local ribbon = Shapes.make("Frame", frame, {
		Name = "Ribbon",
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.42, 0.58),
		Size = UDim2.fromScale(0.8, 0.16),
		Rotation = PATH_TURN,
		BackgroundColor3 = TEAM,
	})
	Shapes.round(ribbon, UDim.new(0.5, 0))
	Shapes.make("UIGradient", ribbon, { Transparency = NumberSequence.new(1, 0) })
	local show = newCanvas(frame)
	Shapes.icon(frame, "Disc", {
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.74, 0.31),
		Size = UDim2.fromScale(0.36, 0.36),
		ZIndex = 3,
	})
	return function(look)
		local draw = look and TRAIL[look.style] or TRAIL.Ribbon
		ribbon.Size = UDim2.fromScale(0.8, if draw == TRAIL.Ribbon then 0.16 else 0.09)
		show(draw, colorsOf(look))
	end
end

return CosmeticArt
