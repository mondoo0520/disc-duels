--!strict
-- Colors, sizes and small parts shared by the HUD and the touch buttons. Moves into the UI kit in M3.

local UserInputService = game:GetService("UserInputService")

local Abilities = require(script.Parent.Parent.Parent.Controllers.Input.Abilities) :: any

local Kit = {
	WIN_COLOR = Color3.fromRGB(95, 230, 120),
	LOSE_COLOR = Color3.fromRGB(255, 85, 85),
	PLAIN_COLOR = Color3.fromRGB(255, 255, 255),
	SUDDEN_COLOR = Color3.fromRGB(255, 205, 80),
	PANEL_COLOR = Color3.fromRGB(20, 24, 34),
	PRESSED_COLOR = Color3.fromRGB(150, 215, 245),
	PANEL_TRANSPARENCY = 0.35,
	COOLDOWN_TRANSPARENCY = 0.3,
	FONT = Font.fromEnum(Enum.Font.BuilderSansExtraBold),

	SCORE_SIZE = UDim2.fromScale(0.19, 0.075),
	STATUS_SIZE = UDim2.fromScale(0.17, 0.09), -- outer limit, STATUS_RATIO fits inside it
	STATUS_RATIO = 3.24, -- three square cells and two gaps

	-- Touch buttons, share of the screen width
	TOUCH_PARRY = 0.105,
	TOUCH_OTHER = 0.09,
	TOUCH_MIN = 44, -- pixels
	TOUCH_MAX = 130,
	TOUCH_GAP = 8,

	KINDS = { "Disc", "Parry", "Dash" },
}

local NAMES = { Disc = "원반", Parry = "받아치기", Dash = "대시" }
local MOUSE_KEYS = { Disc = "클릭", Parry = "F", Dash = "Q" }
local PAD_KEYS = { Disc = Enum.KeyCode.ButtonR2, Parry = Enum.KeyCode.ButtonL2, Dash = Enum.KeyCode.ButtonB }
local DISC_OUT = "나가 있음"

export type AbilityView = {
	kind: string,
	frame: Frame,
	shade: UIGradient,
	seconds: TextLabel,
	name: TextLabel,
	key: TextLabel,
	shownTenths: number,
	shownInput: Enum.PreferredInput?,
}

function Kit.round(parent: Instance, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
end

function Kit.outline(label: TextLabel)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Kit.PANEL_COLOR
	stroke.Thickness = 2
	stroke.Parent = label
end

function Kit.newLabel(name: string, parent: Instance, maxTextSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = Kit.FONT
	label.Text = ""
	label.TextColor3 = Kit.PLAIN_COLOR
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxTextSize
	limit.Parent = label
	label.Parent = parent
	return label
end

local function newShape(parent: Instance, x: number, y: number, w: number, h: number, rotation: number): Frame
	local shape = Instance.new("Frame")
	shape.AnchorPoint = Vector2.new(0.5, 0.5)
	shape.Position = UDim2.fromScale(x, y)
	shape.Size = UDim2.fromScale(w, h)
	shape.Rotation = rotation
	shape.BackgroundColor3 = Kit.PLAIN_COLOR
	shape.BorderSizePixel = 0
	Kit.round(shape, UDim.new(0.5, 0))
	shape.Parent = parent
	return shape
end

-- White icons drawn from rounded shapes, so no image assets are needed.
local function newIcon(kind: string, parent: Instance): Frame
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.42)
	icon.Size = UDim2.fromScale(0.5, 0.5)
	icon.BackgroundTransparency = 1
	if kind == "Disc" then
		-- Ring with a hub
		local ring = newShape(icon, 0.5, 0.5, 0.86, 0.86, 0)
		ring.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = Kit.PLAIN_COLOR
		stroke.Thickness = 3
		stroke.Parent = ring
		newShape(icon, 0.5, 0.5, 0.34, 0.34, 0)
	elseif kind == "Parry" then
		-- Tilted paddle with a disc bouncing off
		newShape(icon, 0.32, 0.5, 0.18, 1, 20)
		newShape(icon, 0.76, 0.34, 0.36, 0.36, 0)
	else
		-- Double chevron pointing right
		for i = 0, 1 do
			local x = 0.32 + i * 0.4
			newShape(icon, x, 0.32, 0.52, 0.15, 45)
			newShape(icon, x, 0.68, 0.52, 0.15, -45)
		end
	end
	icon.Parent = parent
	return icon
end

function Kit.newAbility(kind: string, parent: Instance, radius: UDim): AbilityView
	local frame = Instance.new("Frame")
	frame.Name = kind
	frame.BackgroundColor3 = Kit.PANEL_COLOR
	frame.BackgroundTransparency = Kit.PANEL_TRANSPARENCY
	frame.BorderSizePixel = 0
	Kit.round(frame, radius)
	newIcon(kind, frame)

	-- Dark cover that shrinks upwards while the cooldown runs out.
	local cover = Instance.new("Frame")
	cover.Name = "Cooldown"
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundColor3 = Kit.PANEL_COLOR
	cover.BorderSizePixel = 0
	cover.ZIndex = 2
	Kit.round(cover, radius)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, Kit.COOLDOWN_TRANSPARENCY),
		NumberSequenceKeypoint.new(0.5, Kit.COOLDOWN_TRANSPARENCY),
		NumberSequenceKeypoint.new(0.502, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	shade.Offset = Vector2.new(0, -0.51)
	shade.Parent = cover
	cover.Parent = frame

	local name = Kit.newLabel("Label", frame, 20)
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.fromScale(0.5, 0.93)
	name.Size = UDim2.fromScale(0.76, 0.2)
	name.Text = NAMES[kind]
	name.ZIndex = 3
	local seconds = Kit.newLabel("Seconds", frame, 40)
	seconds.AnchorPoint = Vector2.new(0.5, 0.5)
	seconds.Position = UDim2.fromScale(0.5, 0.42)
	seconds.Size = UDim2.fromScale(0.7, 0.4)
	seconds.Visible = false
	seconds.ZIndex = 3
	Kit.outline(seconds)
	local key = Kit.newLabel("Key", frame, 18)
	key.Position = UDim2.fromScale(0.06, 0.04)
	key.Size = UDim2.fromScale(0.36, 0.19)
	key.TextXAlignment = Enum.TextXAlignment.Left
	key.TextTransparency = 0.25
	key.ZIndex = 3

	frame.Parent = parent
	return {
		kind = kind,
		frame = frame,
		shade = shade,
		seconds = seconds,
		name = name,
		key = key,
		shownTenths = 0,
		shownInput = nil,
	}
end

-- Cover and seconds from the current cooldown. The disc has no timer, so it only says that it is out.
function Kit.showCooldown(view: AbilityView)
	local left, length = Abilities.cooldown(view.kind)
	local tenths = math.ceil(left * 10)
	if tenths == 0 and view.shownTenths == 0 then
		return
	end
	view.shade.Offset = Vector2.new(0, math.clamp(left / length, 0, 1) * 1.02 - 0.51)
	if tenths == view.shownTenths then
		return
	end
	view.shownTenths = tenths
	if view.kind == "Disc" then
		view.name.Text = if tenths > 0 then DISC_OUT else NAMES.Disc
	else
		view.seconds.Visible = tenths > 0
		view.seconds.Text = string.format("%.1f", tenths / 10)
	end
end

-- Key hint for the device in use. Touch buttons never call this.
function Kit.showKey(view: AbilityView, input: Enum.PreferredInput)
	if view.shownInput == input then
		return
	end
	view.shownInput = input
	if input == Enum.PreferredInput.Gamepad then
		local text = UserInputService:GetStringForKeyCode(PAD_KEYS[view.kind])
		if text == "" then
			text = PAD_KEYS[view.kind].Name
		end
		view.key.Text = (string.gsub(text, "^Button", ""))
	else
		view.key.Text = MOUSE_KEYS[view.kind]
	end
end

function Kit.newCrosshair(parent: Instance): Frame
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(18, 18)
	ring.BackgroundTransparency = 1
	ring.Visible = false
	Kit.round(ring, UDim.new(0.5, 0))
	local stroke = Instance.new("UIStroke")
	stroke.Color = Kit.PLAIN_COLOR
	stroke.Transparency = 0.35
	stroke.Thickness = 1.5
	stroke.Parent = ring

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)
	dot.BackgroundColor3 = Kit.PLAIN_COLOR
	dot.BorderSizePixel = 0
	Kit.round(dot, UDim.new(0.5, 0))
	local edge = Instance.new("UIStroke")
	edge.Color = Kit.PANEL_COLOR
	edge.Transparency = 0.4
	edge.Parent = dot
	dot.Parent = ring

	ring.Parent = parent
	return ring
end

return Kit
