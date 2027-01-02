--!strict
-- Ability cell (PC status row and touch buttons) and the crosshair.
-- Everything inside a cell is a share of its size, so it also works in a gui without the global scale.

local UserInputService = game:GetService("UserInputService")

local Shapes = require(script.Parent:WaitForChild("Shapes")) :: any
local Tokens = require(script.Parent:WaitForChild("Tokens")) :: any
local Abilities =
	require(script.Parent.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Input"):WaitForChild("Abilities")) :: any
local Cosmetics = (require :: any)(
	game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Cosmetics")
)
local COLOR = Tokens.COLOR

local COVER_TRANSPARENCY = 0.28
local NAMES = { Disc = "던지기", Parry = "받아치기", Dash = "대시" }
local MOUSE_KEYS = { Disc = "좌클릭", Parry = "우클릭", Dash = "Shift" } -- F and Q work too (contract 24.1)
local PAD_KEYS = { Disc = Enum.KeyCode.ButtonR2, Parry = Enum.KeyCode.ButtonL2, Dash = Enum.KeyCode.ButtonB }
local DISC_OUT = "날아가는 중"

export type AbilityView = {
	kind: string,
	frame: Frame,
	shade: UIGradient,
	seconds: TextLabel,
	name: TextLabel,
	readyName: string,
	icon: Frame,
	iconLook: { [string]: any },
	shownSkill: string?,
	key: TextLabel,
	shownTenths: number,
	shownInput: Enum.PreferredInput?,
}

local Ability = {}

local function scaledLabel(parent: Instance, name: string, x: number, y: number, w: number, h: number): TextLabel
	return Shapes.label(parent, name, 20, {
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		TextScaled = true,
		ZIndex = 3,
	})
end

-- `touch` is the round button of a phone: own name for the disc, no key hint.
function Ability.newAbility(kind: string, parent: Instance, radius: UDim, touch: boolean?): AbilityView
	local frame = Shapes.make("Frame", nil, {
		Name = kind,
		BackgroundColor3 = COLOR.Base,
		BackgroundTransparency = Tokens.PANEL_TRANSPARENCY,
	})
	Shapes.round(frame, radius)
	local iconLook = {
		Position = if touch then UDim2.fromScale(0.27, 0.17) else UDim2.fromScale(0.33, 0.25),
		Size = if touch then UDim2.fromScale(0.46, 0.46) else UDim2.fromScale(0.4, 0.4),
	}
	local icon = Shapes.icon(frame, kind, iconLook)

	-- Dark cover that shrinks upwards while the cooldown runs out.
	local cover = Shapes.make("Frame", frame, {
		Name = "Cooldown",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Base,
		ZIndex = 2,
	})
	Shapes.round(cover, radius)
	local shade = Shapes.make("UIGradient", cover, {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, COVER_TRANSPARENCY),
			NumberSequenceKeypoint.new(0.5, COVER_TRANSPARENCY),
			NumberSequenceKeypoint.new(0.502, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(0, -0.51),
	})

	local readyName = (NAMES :: any)[kind]
	local name = if touch
		then scaledLabel(frame, "Label", 0.15, 0.69, 0.7, 0.19)
		else scaledLabel(frame, "Label", 0.04, 0.71, 0.92, 0.23)
	name.Text = readyName
	local seconds = scaledLabel(frame, "Seconds", 0.1, 0.2, 0.8, 0.42)
	seconds.Visible = false
	Shapes.edge(seconds)
	local key = scaledLabel(frame, "Key", 0.08, 0.04, 0.5, 0.21)
	key.TextXAlignment = Enum.TextXAlignment.Left
	key.TextColor3 = COLOR.Sub

	frame.Parent = parent
	return {
		kind = kind,
		frame = frame,
		shade = shade,
		seconds = seconds,
		name = name,
		readyName = readyName,
		icon = icon,
		iconLook = iconLook,
		shownSkill = nil,
		key = key,
		shownTenths = 0,
		shownInput = nil,
	}
end

-- Draws `left` of `length` seconds. The disc has no timer, so it only says that it is out.
function Ability.drawCooldown(view: AbilityView, left: number, length: number)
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
		view.name.Text = if tenths > 0 then DISC_OUT else view.readyName
	else
		view.seconds.Visible = tenths > 0
		view.seconds.Text = string.format("%.1f", tenths / 10)
	end
end

-- The Dash cell is the skill slot: it takes the name and the picture of what is in it.
function Ability.showSkill(view: AbilityView, id: string)
	if view.shownSkill == id then
		return
	end
	view.shownSkill = id
	local item = Cosmetics.get("Skill", id)
	view.readyName = item.name
	view.name.Text = item.name
	view.icon:Destroy()
	view.icon = Shapes.icon(view.frame, item.look.icon, view.iconLook)
end

function Ability.showCooldown(view: AbilityView)
	if view.kind == "Dash" then
		Ability.showSkill(view, Abilities.skill())
	end
	Ability.drawCooldown(view, Abilities.cooldown(view.kind))
end

-- Short name of a gamepad button.
function Ability.padName(key: Enum.KeyCode): string
	local text = UserInputService:GetStringForKeyCode(key)
	if text == "" then
		text = key.Name
	end
	return (string.gsub(text, "^Button", ""))
end

-- Name of the key for one ability; "" on a touch screen.
function Ability.keyOf(kind: string, input: Enum.PreferredInput): string
	if input == Enum.PreferredInput.Touch then
		return ""
	end
	return if input == Enum.PreferredInput.Gamepad
		then Ability.padName((PAD_KEYS :: any)[kind])
		else (MOUSE_KEYS :: any)[kind]
end

-- Key hint for the device in use. Touch buttons never call this.
function Ability.showKey(view: AbilityView, input: Enum.PreferredInput)
	if view.shownInput == input then
		return
	end
	view.shownInput = input
	view.key.Text = if input == Enum.PreferredInput.Gamepad
		then Ability.padName((PAD_KEYS :: any)[view.kind])
		else (MOUSE_KEYS :: any)[view.kind]
end

function Ability.newCrosshair(parent: Instance): Frame
	local ring = Shapes.make("Frame", nil, {
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		Visible = false,
	})
	Shapes.round(ring, UDim.new(0.5, 0))
	Shapes.stroke(ring, COLOR.Text, 1.5).Transparency = 0.3
	local dot = Shapes.make("Frame", ring, {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = COLOR.Text,
	})
	Shapes.round(dot, UDim.new(0.5, 0))
	Shapes.stroke(dot, COLOR.Base, 1).Transparency = 0.4
	ring.Parent = parent
	return ring
end

return Ability
