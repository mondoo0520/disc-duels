--!strict
-- The settings window: one row of choices per setting, the controls, and the invite button in the header.
-- Draws what it is given; knows no player and no remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Defs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Settings")) :: any
local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local LABEL_WIDTH = 220
local KINDS = { "Disc", "Parry", "Dash" }
local NAMES = { Disc = "던지기", Parry = "받아치기", Dash = "대시" }

local View = {}

local function newCloseContext(parent: Instance): (InputContext, InputAction)
	-- B is the dash button in a fight, so it is taken only while the window is open.
	local context = Instance.new("InputContext")
	context.Name = "SettingsContext"
	context.Enabled = false
	context.Priority = 3000
	context.Sink = true
	local action = Instance.new("InputAction")
	action.Name = "CloseAction"
	action.Type = Enum.InputActionType.Bool
	local binding = Instance.new("InputBinding")
	binding.KeyCode = Enum.KeyCode.ButtonB
	binding.Parent = action
	action.Parent = context
	context.Parent = parent
	return context, action
end

local function fill(object: Instance)
	Kit.make("UIFlexItem", object, { FlexMode = Enum.UIFlexMode.Fill })
end

local function newRow(parent: Instance, order: number, setting: any, onPick: (key: string, value: number) -> ())
	local row = Kit.group(parent, setting.key, { LayoutOrder = order })
	local label = Kit.label(row, "Label", TEXT.Body, {
		Size = UDim2.new(0, LABEL_WIDTH, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	label.Text = setting.name
	local choices = Kit.group(row, "Choices", {
		Position = UDim2.fromOffset(LABEL_WIDTH, 0),
		Size = UDim2.new(1, -LABEL_WIDTH, 1, 0),
	})
	Kit.list(choices, "X", Kit.SPACE.Small)
	local buttons: { [number]: any } = {}
	for index, option in setting.options do
		local button = Kit.newButton(choices, "Option" .. index, option.name, "Second")
		button.button.LayoutOrder = index
		button.button.Size = UDim2.fromScale(0, 1)
		fill(button.button)
		button.onPress(function()
			onPick(setting.key, option.value)
		end)
		buttons[option.value] = button
	end
	Kit.onLayout(row, function()
		row.Size = UDim2.new(1, 0, 0, Kit.touch(56))
	end)
	return {
		buttons = buttons,
		pick = function(value: number)
			for optionValue, button in buttons do
				button.set(button.button.Content.Label.Text, if optionValue == value then "Main" else "Second")
			end
		end,
	}
end

-- One control: icon, name, and how to do it on this device.
local function newControl(parent: Instance, order: number, kind: string): TextLabel
	local cell = Kit.make("Frame", parent, {
		Name = kind,
		LayoutOrder = order,
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = COLOR.Card,
	})
	Kit.round(cell, Kit.RADIUS.Card)
	fill(cell)
	Kit.icon(cell, kind, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
	})
	local texts = Kit.group(cell, "Texts", {
		Position = UDim2.fromOffset(70, 0),
		Size = UDim2.new(1, -82, 1, 0),
	})
	Kit.list(texts, "Y", 2)
	local name = Kit.label(texts, "Label", TEXT.Body, {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	name.Text = (NAMES :: any)[kind]
	return Kit.label(texts, "Keys", TEXT.Small, {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

function View.build(parent: Instance, onPick: (key: string, value: number) -> ())
	local back = Kit.newScreen("SettingsShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Settings", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "설정")
	window.dim.Parent = back -- covers the notches too
	local frame = window.frame
	Kit.place(frame, {
		pc = { 0.5, 0.5, 0, 0, 900, 500 },
		tablet = { 0.5, 0.5, 0, 0, 680, 380 },
		phone = { 0.5, 0.5, 0, 0, 742, 308 },
	})
	-- The gamepad selection stays inside the window.
	frame.SelectionGroup = true
	for _, side in { "Up", "Down", "Left", "Right" } do
		frame["SelectionBehavior" .. side] = Enum.SelectionBehavior.Stop
	end

	local invite = Kit.newButton(window.right, "Invite", "친구 초대", "Second")
	invite.button.LayoutOrder = 1
	invite.button.Visible = false

	local body = window.body
	local padding = Kit.pad(body, 24, 24)
	local list = Kit.list(body, "Y", 14, { VerticalAlignment = Enum.VerticalAlignment.Top })
	local rows: { [string]: any } = {}
	for index, setting in Defs.LIST do
		rows[setting.key] = newRow(body, index, setting, onPick)
	end
	local heading = Kit.label(body, "ControlsTitle", TEXT.Body, {
		LayoutOrder = 10,
		Size = UDim2.new(1, 0, 0, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	heading.Text = "조작"
	local controls = Kit.group(body, "Controls", { LayoutOrder = 11, Size = UDim2.fromScale(1, 0) })
	fill(controls) -- takes the height that is left
	Kit.list(controls, "X", 12)
	local keys: { [string]: TextLabel } = {}
	for index, kind in KINDS do
		keys[kind] = newControl(controls, index, kind)
	end
	local notice = Kit.label(body, "Notice", TEXT.Small, {
		LayoutOrder = 12,
		Size = UDim2.new(1, 0, 0, 26),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	local header = window.title.Parent :: Frame
	Kit.onLayout(frame, function(class)
		local phone = class == "phone"
		local headerHeight = math.max(76, Kit.touch(56) + 4)
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		body.Position = UDim2.fromOffset(0, headerHeight)
		body.Size = UDim2.new(1, 0, 1, -headerHeight)
		local edge = UDim.new(0, if phone then 10 else 24)
		padding.PaddingTop, padding.PaddingBottom = UDim.new(0, if phone then 4 else 8), edge
		list.Padding = UDim.new(0, if phone then 8 else 14)
		invite.button.Size = UDim2.fromOffset(170, Kit.touch(56))
	end)

	local context, action = newCloseContext(gui)
	back.Parent = parent
	gui.Parent = parent
	return {
		gui = gui,
		back = back,
		window = window,
		context = context,
		action = action,
		invite = invite,
		render = function(values: { [string]: number }, note: string)
			for key, row in rows do
				row.pick(values[key])
			end
			notice.Text = note
		end,
		setControls = function(texts: { [string]: string })
			for kind, label in keys do
				label.Text = texts[kind]
			end
		end,
		firstButton = function(values: { [string]: number }): GuiObject
			local key = Defs.LIST[1].key
			return rows[key].buttons[values[key]].button
		end,
	}
end

return View
