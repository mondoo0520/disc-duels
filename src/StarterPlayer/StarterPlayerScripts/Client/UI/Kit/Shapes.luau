--!strict
-- Smallest parts of the UI kit: instances with kit defaults, layouts, labels, panels and icons.
-- Icons are drawn from rounded shapes, so no image assets are needed.

local Tokens = require(script.Parent:WaitForChild("Tokens")) :: any
local COLOR = Tokens.COLOR

type Props = { [string]: any }

local ICON_SIZE = 28

local Shapes = {}

function Shapes.comma(value: number): string
	local text = tostring(math.floor(math.abs(value)))
	local out = string.gsub(string.reverse(text), "(%d%d%d)", "%1,")
	out = string.gsub(string.reverse(out), "^,", "")
	return (if value < 0 then "-" else "") .. out
end

-- Parent is set last, so nothing is laid out twice.
function Shapes.make(class: string, parent: Instance?, props: Props?): any
	local object = Instance.new(class :: any) :: any
	if object:IsA("GuiObject") then
		object.BorderSizePixel = 0
	end
	if props then
		for key, value in props do
			object[key] = value
		end
	end
	object.Parent = parent
	return object
end

function Shapes.round(object: Instance, radius: number | UDim): UICorner
	return Shapes.make("UICorner", object, {
		CornerRadius = if type(radius) == "number" then UDim.new(0, radius) else radius,
	})
end

function Shapes.stroke(object: Instance, color: Color3, thickness: number): UIStroke
	return Shapes.make("UIStroke", object, {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Shapes.square(object: Instance): UIAspectRatioConstraint
	return Shapes.make("UIAspectRatioConstraint", object, { AspectRatio = 1 })
end

function Shapes.pad(object: Instance, x: number, y: number?): UIPadding
	local across, down = UDim.new(0, x), UDim.new(0, y or 0)
	return Shapes.make("UIPadding", object, {
		PaddingLeft = across,
		PaddingRight = across,
		PaddingTop = down,
		PaddingBottom = down,
	})
end

-- Centered by default. Children are ordered by LayoutOrder.
function Shapes.list(parent: Instance, direction: string, gap: number, props: Props?): UIListLayout
	local list = Shapes.make("UIListLayout", nil, {
		FillDirection = if direction == "X" then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, gap),
	})
	if props then
		for key, value in props do
			(list :: any)[key] = value
		end
	end
	list.Parent = parent
	return list
end

local function withDefaults(class: string, parent: Instance?, defaults: Props, props: Props?): any
	if props then
		for key, value in props do
			defaults[key] = value
		end
	end
	return Shapes.make(class, parent, defaults)
end

function Shapes.group(parent: Instance?, name: string, props: Props?): Frame
	return withDefaults("Frame", parent, {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, props)
end

function Shapes.panel(parent: Instance?, name: string, props: Props?): Frame
	local frame = withDefaults("Frame", parent, {
		Name = name,
		BackgroundColor3 = COLOR.Base,
		BackgroundTransparency = Tokens.PANEL_TRANSPARENCY,
	}, props)
	Shapes.round(frame, Tokens.RADIUS.Panel)
	return frame
end

function Shapes.dim(parent: Instance?, transparency: number): Frame
	return Shapes.make("Frame", parent, {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Base,
		BackgroundTransparency = transparency,
	})
end

-- Token sizes are font sizes of the mockup. TextSize counts the whole line, which is about 1.2 times that.
function Shapes.textSize(size: number): number
	return math.min(100, size * 1.2)
end

function Shapes.label(parent: Instance?, name: string, textSize: number, props: Props?): TextLabel
	return withDefaults("TextLabel", parent, {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		FontFace = Tokens.FONT,
		Text = "",
		TextColor3 = COLOR.Text,
		TextSize = Shapes.textSize(textSize),
	}, props)
end

-- Dark outline for text without a panel behind it.
function Shapes.edge(label: TextLabel): UIStroke
	return Shapes.make("UIStroke", label, { Color = COLOR.Base, Thickness = 3, Transparency = 0.15 })
end

-- Shrinks long text into its box instead of cutting it.
function Shapes.fit(label: TextLabel, maxTextSize: number)
	label.TextScaled = true
	Shapes.make("UITextSizeConstraint", label, { MaxTextSize = maxTextSize })
end

-- ---------------------------------------------------------------- icons

-- Center, size (shares of the icon) and rotation. `ring` draws only the outline, as a share of the size.
local function blob(icon: Instance, x: number, y: number, w: number, h: number, turn: number?, ring: number?): Frame
	local shape = Shapes.make("Frame", icon, {
		Name = "Shape",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		Rotation = turn or 0,
		BackgroundColor3 = COLOR.Text,
		BackgroundTransparency = if ring then 1 else 0,
	})
	Shapes.round(shape, UDim.new(0.5, 0))
	if ring then
		local line = Shapes.stroke(shape, COLOR.Text, ring)
		line.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	end
	return shape
end

local function corner(shape: Frame, radius: number)
	(shape:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(radius, 0)
end

local DRAW: { [string]: (icon: Instance) -> () } = {}

function DRAW.Disc(icon)
	blob(icon, 0.5, 0.5, 0.9, 0.9, 0, 0.11)
	blob(icon, 0.5, 0.5, 0.34, 0.34)
end

function DRAW.Parry(icon) -- tilted paddle with a disc bouncing off
	blob(icon, 0.33, 0.5, 0.18, 0.92, 20)
	blob(icon, 0.76, 0.34, 0.36, 0.36)
end

function DRAW.Dash(icon) -- double chevron
	for i = 0, 1 do
		local x = 0.3 + i * 0.38
		blob(icon, x, 0.35, 0.5, 0.15, 49)
		blob(icon, x, 0.65, 0.5, 0.15, -49)
	end
end

function DRAW.Leap(icon) -- an arrow up from the ground
	blob(icon, 0.5, 0.42, 0.16, 0.6)
	blob(icon, 0.34, 0.24, 0.46, 0.15, -45)
	blob(icon, 0.66, 0.24, 0.46, 0.15, 45)
	blob(icon, 0.5, 0.9, 0.8, 0.13)
end

function DRAW.Sprint(icon) -- three speed lines behind a point
	blob(icon, 0.72, 0.36, 0.5, 0.15, 45)
	blob(icon, 0.72, 0.64, 0.5, 0.15, -45)
	blob(icon, 0.38, 0.5, 0.66, 0.13)
	blob(icon, 0.24, 0.24, 0.4, 0.12)
	blob(icon, 0.24, 0.76, 0.4, 0.12)
end

function DRAW.Ricochet(icon) -- a path that bounces off a wall
	blob(icon, 0.5, 0.9, 0.94, 0.12)
	blob(icon, 0.28, 0.56, 0.72, 0.13, 58)
	blob(icon, 0.66, 0.6, 0.6, 0.13, -58)
	blob(icon, 0.82, 0.24, 0.3, 0.3)
end

function DRAW.Power(icon) -- a disc with its speed behind it
	blob(icon, 0.7, 0.5, 0.52, 0.52)
	blob(icon, 0.24, 0.3, 0.38, 0.12)
	blob(icon, 0.2, 0.5, 0.36, 0.12)
	blob(icon, 0.24, 0.7, 0.38, 0.12)
end

function DRAW.Recall(icon) -- a disc and an arrow back
	blob(icon, 0.8, 0.5, 0.32, 0.32)
	blob(icon, 0.36, 0.5, 0.52, 0.14)
	blob(icon, 0.2, 0.37, 0.42, 0.14, -45)
	blob(icon, 0.2, 0.63, 0.42, 0.14, 45)
end

function DRAW.Blink(icon) -- here, then there
	blob(icon, 0.24, 0.72, 0.38, 0.38, 0, 0.16)
	blob(icon, 0.47, 0.49, 0.1, 0.1)
	blob(icon, 0.56, 0.4, 0.1, 0.1)
	blob(icon, 0.76, 0.24, 0.42, 0.42)
end

function DRAW.Dance(icon) -- a figure with its arms up
	blob(icon, 0.5, 0.17, 0.26, 0.26)
	blob(icon, 0.5, 0.5, 0.2, 0.42)
	blob(icon, 0.27, 0.3, 0.42, 0.12, 50)
	blob(icon, 0.73, 0.3, 0.42, 0.12, -50)
	blob(icon, 0.34, 0.8, 0.44, 0.13, -55)
	blob(icon, 0.7, 0.78, 0.4, 0.13, 40)
end

function DRAW.Box(icon) -- a present
	corner(blob(icon, 0.5, 0.64, 0.8, 0.56), 0.12)
	corner(blob(icon, 0.5, 0.34, 0.94, 0.2), 0.3)
	blob(icon, 0.36, 0.15, 0.3, 0.22, 20, 0.2)
	blob(icon, 0.64, 0.15, 0.3, 0.22, -20, 0.2)
	local band = blob(icon, 0.5, 0.64, 0.14, 0.54)
	band.Name = "Hole"
	band.BackgroundColor3 = COLOR.Base
	corner(band, 0)
end

function DRAW.Rebirth(icon) -- a ring with an arrow up inside
	blob(icon, 0.5, 0.5, 0.94, 0.94, 0, 0.11)
	blob(icon, 0.5, 0.52, 0.13, 0.46)
	blob(icon, 0.4, 0.38, 0.32, 0.13, -45)
	blob(icon, 0.6, 0.38, 0.32, 0.13, 45)
end

function DRAW.Coin(icon)
	blob(icon, 0.5, 0.5, 0.88, 0.88).BackgroundColor3 = COLOR.Coin
	local ring = blob(icon, 0.5, 0.5, 0.6, 0.6, 0, 0.13)
	;(ring:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = COLOR.CoinMark
end

function DRAW.Crown(icon) -- three points on a band, always gold
	corner(blob(icon, 0.5, 0.8, 0.8, 0.18), 0.3)
	corner(blob(icon, 0.5, 0.62, 0.7, 0.26), 0.1)
	blob(icon, 0.5, 0.44, 0.24, 0.6)
	blob(icon, 0.22, 0.52, 0.2, 0.52, -18)
	blob(icon, 0.78, 0.52, 0.2, 0.52, 18)
	for _, x in { 0.12, 0.5, 0.88 } do
		blob(icon, x, if x == 0.5 then 0.14 else 0.27, 0.18, 0.18)
	end
	for _, shape in icon:GetChildren() do
		(shape :: Frame).BackgroundColor3 = COLOR.Coin
	end
end

function DRAW.Shop(icon) -- stall with an awning
	corner(blob(icon, 0.5, 0.65, 0.72, 0.46), 0.1)
	corner(blob(icon, 0.5, 0.26, 0.88, 0.28), 0.3)
	local door = blob(icon, 0.5, 0.72, 0.18, 0.32)
	door.Name = "Hole"
	door.BackgroundColor3 = COLOR.Base
	corner(door, 0.1)
end

function DRAW.Gear(icon)
	blob(icon, 0.5, 0.5, 0.66, 0.66, 0, 0.24)
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local tooth = blob(icon, 0.5 + math.cos(angle) * 0.38, 0.5 + math.sin(angle) * 0.38, 0.2, 0.14, math.deg(angle))
		corner(tooth, 0.25)
	end
end

function DRAW.Close(icon)
	blob(icon, 0.5, 0.5, 0.95, 0.14, 45)
	blob(icon, 0.5, 0.5, 0.95, 0.14, -45)
end

function DRAW.Play(icon) -- triangle: three thick lines around a filled middle
	blob(icon, 0.24, 0.5, 0.2, 0.86)
	blob(icon, 0.52, 0.31, 0.78, 0.2, 30)
	blob(icon, 0.52, 0.69, 0.78, 0.2, -30)
	blob(icon, 0.42, 0.5, 0.4, 0.4)
end

function DRAW.Mission(icon) -- list of three lines
	for i = 0, 2 do
		blob(icon, 0.14, 0.2 + i * 0.3, 0.2, 0.2)
		blob(icon, 0.64, 0.2 + i * 0.3, 0.66, 0.16)
	end
end

function DRAW.Check(icon)
	blob(icon, 0.27, 0.62, 0.48, 0.18, 45)
	blob(icon, 0.63, 0.48, 0.82, 0.18, -50)
end

-- Head and shoulders at x, as tall as the icon times `size`.
local function person(icon: Instance, x: number, y: number, size: number)
	blob(icon, x, y - 0.22 * size, 0.36 * size, 0.36 * size)
	corner(blob(icon, x, y + 0.22 * size, 0.6 * size, 0.4 * size), 0.45)
end

function DRAW.Duel(icon) -- one against one
	person(icon, 0.2, 0.5, 0.66)
	person(icon, 0.8, 0.5, 0.66)
	blob(icon, 0.5, 0.5, 0.08, 0.7, 20)
end

function DRAW.Team(icon) -- two against two
	for _, x in { 0.17, 0.83 } do
		person(icon, x, 0.25, 0.46)
		person(icon, x, 0.75, 0.46)
	end
	blob(icon, 0.5, 0.5, 0.08, 0.9, 20)
end

function DRAW.Bot(icon) -- head with two eyes, ears and an aerial
	corner(blob(icon, 0.5, 0.58, 0.7, 0.58), 0.25)
	blob(icon, 0.5, 0.18, 0.08, 0.28)
	blob(icon, 0.5, 0.08, 0.16, 0.16)
	for _, x in { 0.09, 0.91 } do
		blob(icon, x, 0.58, 0.1, 0.28)
	end
	for _, x in { 0.35, 0.65 } do
		local eye = blob(icon, x, 0.54, 0.15, 0.15)
		eye.Name = "Hole"
		eye.BackgroundColor3 = COLOR.Text
	end
end

function DRAW.Target(icon)
	blob(icon, 0.5, 0.5, 0.96, 0.96, 0, 0.1)
	blob(icon, 0.5, 0.5, 0.6, 0.6, 0, 0.15)
	blob(icon, 0.5, 0.5, 0.24, 0.24)
end

function DRAW.Lock(icon)
	blob(icon, 0.5, 0.36, 0.56, 0.66, 0, 0.16)
	corner(blob(icon, 0.5, 0.68, 0.8, 0.56), 0.2)
end

function DRAW.Clock(icon)
	blob(icon, 0.5, 0.5, 0.92, 0.92, 0, 0.13)
	blob(icon, 0.5, 0.36, 0.11, 0.34)
	blob(icon, 0.61, 0.5, 0.32, 0.11)
end

function DRAW.Star(icon) -- a twinkle with a small one beside it
	blob(icon, 0.44, 0.56, 0.86, 0.2)
	blob(icon, 0.44, 0.56, 0.2, 0.86)
	blob(icon, 0.44, 0.56, 0.38, 0.38)
	blob(icon, 0.84, 0.18, 0.3, 0.09)
	blob(icon, 0.84, 0.18, 0.09, 0.3)
end

function DRAW.Down(icon) -- chevron that points at something below
	blob(icon, 0.31, 0.5, 0.62, 0.24, 40)
	blob(icon, 0.69, 0.5, 0.62, 0.24, -40)
end

function Shapes.icon(parent: Instance?, kind: string, props: Props?): Frame
	local icon = withDefaults("Frame", nil, {
		Name = "Icon",
		Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE),
		BackgroundTransparency = 1,
	}, props)
	DRAW[kind](icon)
	icon.Parent = parent
	return icon
end

-- Recolors an icon. Do not use on "Coin" and "Crown".
function Shapes.tint(icon: Instance, color: Color3)
	for _, shape in icon:GetChildren() do
		if shape:IsA("Frame") and shape.Name == "Shape" then
			shape.BackgroundColor3 = color
			local line = shape:FindFirstChildOfClass("UIStroke")
			if line then
				line.Color = color
			end
		end
	end
end

return Shapes
