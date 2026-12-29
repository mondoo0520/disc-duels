--!strict
-- Draws every ProximityPrompt with Style = Custom in the look of the UI kit: a key picture and one line of text.
-- The engine handles the keyboard key and the gamepad button. On touch the whole plate is the button.
-- The text is ObjectText and ActionText in one line ("상점" + "열기"); either may be empty.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local COLOR = Kit.COLOR

local HEIGHT = 64 -- units, raised to 44 pixels on small screens
local CAP = 44
local HOLD_HEIGHT = 4
local HOLD_INSET = 16
local TAP_IMAGE = "rbxasset://textures/ui/Controls/TouchTapIcon.png"

-- Keys whose character is missing or cannot be read as text.
local KEY_NAMES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Space] = "Space",
	[Enum.KeyCode.Return] = "Enter",
	[Enum.KeyCode.Tab] = "Tab",
	[Enum.KeyCode.Backspace] = "Back",
	[Enum.KeyCode.LeftShift] = "Shift",
	[Enum.KeyCode.RightShift] = "Shift",
	[Enum.KeyCode.LeftControl] = "Ctrl",
	[Enum.KeyCode.RightControl] = "Ctrl",
	[Enum.KeyCode.LeftAlt] = "Alt",
	[Enum.KeyCode.RightAlt] = "Alt",
}

-- A change of one of these draws the prompt again.
local REDRAW: { [string]: boolean } = {
	ActionText = true,
	ObjectText = true,
	KeyboardKeyCode = true,
	GamepadKeyCode = true,
	HoldDuration = true,
	ClickablePrompt = true,
	UIOffset = true,
	Style = true,
	Parent = true,
}

type View = {
	gui: BillboardGui,
	connections: { RBXScriptConnection },
	release: () -> (), -- ends a press that is still held
}

local started = false
local views: { [ProximityPrompt]: View } = {}

local Prompts = {}

function Prompts.keyName(key: Enum.KeyCode): string
	local name = KEY_NAMES[key]
	if name then
		return name
	end
	local text = UserInputService:GetStringForKeyCode(key)
	return if text ~= "" then string.upper(text) else key.Name
end

function Prompts.textOf(objectText: string, actionText: string): string
	if objectText == "" or actionText == "" then
		return objectText .. actionText
	end
	return objectText .. " " .. actionText
end

local function addImage(parent: Instance, image: string, size: UDim2, color: Color3?)
	Kit.make("ImageLabel", parent, {
		Name = "Picture",
		Size = size,
		BackgroundTransparency = 1,
		Image = image,
		ImageColor3 = color or COLOR.Text,
	})
end

-- Light key cap with the key name, the button picture of the connected gamepad, or a round tap mark.
local function newCap(parent: Instance, prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): Frame
	local cap = Kit.make("Frame", nil, {
		Name = "Key",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(CAP, CAP),
		BackgroundColor3 = COLOR.Text,
	})
	Kit.list(cap, "X", 0)
	if inputType == Enum.ProximityPromptInputType.Touch then
		Kit.round(cap, UDim.new(0.5, 0))
		addImage(cap, TAP_IMAGE, UDim2.fromOffset(25, 31), COLOR.Base)
		cap.Parent = parent
		return cap
	end

	local text: string
	if inputType == Enum.ProximityPromptInputType.Gamepad then
		Kit.round(cap, UDim.new(0.5, 0))
		local image = UserInputService:GetImageForKeyCode(prompt.GamepadKeyCode) :: any
		if type(image) == "string" and image ~= "" then
			cap.BackgroundTransparency = 1
			addImage(cap, image, UDim2.fromScale(1, 1))
			cap.Parent = parent
			return cap
		end
		text = Kit.padName(prompt.GamepadKeyCode)
	else
		Kit.round(cap, 10)
		text = Prompts.keyName(prompt.KeyboardKeyCode)
	end
	cap.AutomaticSize = Enum.AutomaticSize.X -- long names such as "Shift"
	Kit.pad(cap, 10)
	local label = Kit.label(cap, "Label", Kit.TEXT.Button, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextColor3 = COLOR.Base,
		AutoLocalize = false,
	})
	label.Text = text
	cap.Parent = parent
	return cap
end

-- Press on the plate itself. Returns the function that ends a press still held.
local function bindPress(plate: GuiObject, prompt: ProximityPrompt): () -> ()
	local down: InputObject? = nil
	local function release()
		if down then
			down = nil
			prompt:InputHoldEnd()
		end
	end
	plate.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if
			not down
			and input.UserInputState == Enum.UserInputState.Begin
			and (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
		then
			down = input -- before the call: it can trigger and hide the prompt at once
			prompt:InputHoldBegin()
		end
	end)
	plate.InputEnded:Connect(function(input: InputObject)
		if input == down then
			release()
		end
	end)
	return release
end

local function hide(prompt: ProximityPrompt)
	local view = views[prompt]
	if not view then
		return
	end
	views[prompt] = nil
	for _, connection in view.connections do
		connection:Disconnect()
	end
	view.release()
	view.gui:Destroy()
end

local function show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	hide(prompt)
	local adornee = prompt.Parent
	if prompt.Style ~= Enum.ProximityPromptStyle.Custom or not adornee then
		return
	end
	local pressable = inputType == Enum.ProximityPromptInputType.Touch or prompt.ClickablePrompt

	local gui = Instance.new("BillboardGui")
	gui.Name = "Prompt"
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true
	gui.Active = pressable
	gui.ClipsDescendants = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Size = UDim2.fromOffset(HEIGHT, HEIGHT)
	gui.Adornee = adornee :: any

	-- Kit.newScreen scales a whole ScreenGui; a billboard needs its own copy of the global scale.
	local holder = Kit.group(gui, "Holder", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	local global = Kit.make("UIScale", holder, { Name = "GlobalScale" })

	local plate = Kit.make(if pressable then "TextButton" else "Frame", holder, {
		Name = "Plate",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = COLOR.Base,
		BackgroundTransparency = 0.12,
	})
	if pressable then
		plate.Text = ""
		plate.AutoButtonColor = false
		plate.Selectable = false
	end
	Kit.round(plate, Kit.RADIUS.Panel)
	Kit.stroke(plate, COLOR.Line, 2)
	Kit.onLayout(gui, function(_, scale: number)
		global.Scale = scale
		plate.Size = UDim2.fromOffset(0, Kit.touch(HEIGHT))
	end)

	local content = Kit.group(plate, "Content", {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	Kit.pad(content, 12)
	Kit.list(content, "X", 12)
	local cap = newCap(content, prompt, inputType)
	local text = Prompts.textOf(prompt.ObjectText, prompt.ActionText)
	if text ~= "" then
		local label = Kit.label(content, "Label", Kit.TEXT.Button, {
			LayoutOrder = 2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			AutoLocalize = prompt.AutoLocalize,
			RootLocalizationTable = prompt.RootLocalizationTable,
		})
		label.Text = text
	end

	-- A billboard cannot size itself, so it follows the plate.
	local function follow()
		local size: Vector2 = plate.AbsoluteSize
		if size.X >= 1 and size.Y >= 1 then
			gui.Size = UDim2.fromOffset(size.X, size.Y)
			gui.SizeOffset = prompt.UIOffset / size
		end
	end
	plate:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)

	local connections: { RBXScriptConnection } = {}
	if prompt.HoldDuration > 0 then
		local bar = Kit.make("Frame", plate, {
			Name = "Hold",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, HOLD_INSET, 1, -3),
			Size = UDim2.fromOffset(0, HOLD_HEIGHT),
			BackgroundColor3 = COLOR.Press,
		})
		Kit.round(bar, UDim.new(0.5, 0))
		local fill = TweenService:Create(
			bar,
			TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear),
			{ Size = UDim2.new(1, -2 * HOLD_INSET, 0, HOLD_HEIGHT) }
		)
		table.insert(connections, prompt.PromptButtonHoldBegan:Connect(function()
			cap.BackgroundColor3 = COLOR.Press
			fill:Play()
		end))
		table.insert(connections, prompt.PromptButtonHoldEnded:Connect(function()
			cap.BackgroundColor3 = COLOR.Text
			fill:Cancel()
			bar.Size = UDim2.fromOffset(0, HOLD_HEIGHT)
		end))
	end
	table.insert(connections, prompt.Changed:Connect(function(property: string)
		if REDRAW[property] then
			show(prompt, inputType)
		end
	end))
	table.insert(connections, prompt.Destroying:Connect(function()
		hide(prompt)
	end))

	views[prompt] = {
		gui = gui,
		connections = connections,
		release = if pressable then bindPress(plate, prompt) else function() end,
	}
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	follow()
	Kit.popIn(plate)
end

function Prompts.start()
	if started then
		return
	end
	started = true
	ProximityPromptService.PromptShown:Connect(show)
	ProximityPromptService.PromptHidden:Connect(hide)
end

return Prompts
