--!strict
-- UI kit: every screen is built from these parts, so colors, fonts, corners and scale stay the same.
-- Not started by Main. Views return plain tables; nothing here reads game state or sends remotes.
--
-- SIZES. Offsets and text sizes are "units": pixels of a 1920x1080 screen. One global scale turns them into
-- pixels (PC 1, tablet 0.75, phone 0.64, times how much the real screen differs from the reference one).
--   Kit.newScreen(name, order, insets?)  ScreenGui that already follows the global scale. Parent it yourself.
--   Kit.place(object, spots)             spots = { pc = Spot, tablet = Spot?, phone = Spot? }, numbers in the
--                                        PIXELS of the mockup of that device; kept up to date on resize
--                                        Spot = { sx, sy, dx, dy, w, h, ax?, ay? }: point on the screen (0..1),
--                                        shift, size, anchor (default: same as the point)
--   Kit.onLayout(object, fn)             fn(device, scale) now and on every change, until object is destroyed
--   Kit.device(), Kit.scale(), Kit.touch(units)   touch() raises a height so that it is 44 px on this screen
-- PARTS (parent first, then a name, then raw properties that win over the defaults)
--   Kit.make(class, parent, props), Kit.round(object, radius), Kit.stroke(object, color, thickness)
--   Kit.list(parent, "X" | "Y", gap, props?), Kit.pad(parent, x, y?), Kit.square(object)
--   Kit.label(parent, name, textSize, props?), Kit.edge(label), Kit.fit(label, maxTextSize)
--   Kit.textSize(tokenSize)              TextSize to write by hand; Kit.label already does it
--   Kit.panel, Kit.group (invisible), Kit.dim(parent, transparency), Kit.icon(parent, kind, props?)
--   Kit.newButton(parent, name, text, style, icon?) -> { button, set(text, style?), onPress(fn) }
--        styles: "Main" (one per screen), "Second", "Buy" (costs Robux), "Off" (not pressable). Kit.SOON is the "coming soon" text.
--   Kit.newTabs(parent, names, onPick) -> { frame, pick(index) }
--   Kit.newWindow(parent, title) -> { dim, frame, title, right, body, onClose(fn), setOpen(on) }
--   Kit.newMeter(parent, name, height) -> { frame, set(ratio) }
--   Kit.newCoins(parent, textSize) -> { frame, label, set(text) }   coins always come with the coin icon
--   Kit.newRarity(parent, textSize) -> { frame, set(rarity) }       dot and name of a rarity
--   Kit.newToast(screen) -> { show(text, seconds?), hide() }                two seconds, never during a fight
--   Kit.newFace(parent, size) -> { frame, set(userId, color), setOut(out) }
--   Kit.newDiscView(parent) -> { frame, set(look, rimColor?), turn(radians) }   the real disc skin, from above
--   Kit.newKoPicture(parent) -> { frame, set(look) }, Kit.newTrailPicture(parent) -> { frame, set(look) }
--   Kit.newCard(parent, onPick?) -> { button, set(item, state, detail?), select(on) }
--        state: "Price" (detail = price), "Owned", "Equipped", "Note" (detail = text)
--   Kit.newAbility, Kit.showCooldown, Kit.showKey, Kit.newCrosshair          fight HUD and touch buttons
--   Kit.comma(number), Kit.popIn(object)
-- Team and threat colors mean something in a fight: never use them for buttons or decoration.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Tokens = require(script:WaitForChild("Tokens")) :: any
local COLOR = Tokens.COLOR
local TEXT = Tokens.TEXT
local RADIUS = Tokens.RADIUS

export type Device = "pc" | "tablet" | "phone"
export type Spot = { number }
export type Spots = { pc: Spot, tablet: Spot?, phone: Spot? }
export type Button = {
	button: TextButton,
	set: (text: string, style: string?) -> (),
	onPress: (fn: () -> ()) -> RBXScriptConnection,
}

local TOUCH_MIN = 44 -- pixels
local TOAST_TIME = 2
local REFERENCE = {
	pc = { size = Vector2.new(1920, 1080), scale = 1, low = 0.6, high = 2.5 },
	tablet = { size = Vector2.new(1024, 768), scale = 0.75, low = 0.8, high = 1.6 },
	-- Width without the notches: some devices report the viewport that way.
	phone = { size = Vector2.new(750, 390), scale = 0.64, low = 0.8, high = 1.3 },
}
local PHONE_HEIGHT = 500 -- a shorter screen gets the phone layout, whatever the input is
local WIDE = 1.5

local Kit = {} :: any
for key, value in Tokens do
	Kit[key] = value
end

-- ---------------------------------------------------------------- scale and layout

type Layout = { fn: (device: Device, scale: number) -> () }
local layouts: { [Instance]: { Layout } } = {}
local device: Device = "pc"
local scale = 1
local cameraConnection: RBXScriptConnection? = nil

-- Device class and global scale for a screen size in pixels.
function Kit.measure(size: Vector2, touch: boolean): (Device, number)
	local class: Device = if math.min(size.X, size.Y) < PHONE_HEIGHT
		then "phone"
		elseif touch or size.X / size.Y < WIDE then "tablet"
		else "pc"
	local ref = REFERENCE[class]
	local fit = math.min(size.X / ref.size.X, size.Y / ref.size.Y)
	return class, ref.scale * math.clamp(fit, ref.low, ref.high)
end

local function remeasure()
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	if size.X < 2 or size.Y < 2 then
		return
	end
	local newDevice, newScale =
		Kit.measure(size, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	if newDevice == device and math.abs(newScale - scale) < 1e-3 then
		return
	end
	device, scale = newDevice, newScale
	for _, list in layouts do
		for _, entry in list do
			entry.fn(device, scale)
		end
	end
end

local function watchCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
	end
	local camera = Workspace.CurrentCamera
	cameraConnection = if camera
		then camera:GetPropertyChangedSignal("ViewportSize"):Connect(remeasure)
		else nil
	remeasure()
end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(remeasure)
watchCamera()

function Kit.device(): Device
	return device
end

function Kit.scale(): number
	return scale
end

-- Units that are at least 44 pixels on this screen.
function Kit.touch(units: number): number
	return math.max(units, math.ceil(TOUCH_MIN / scale)) -- offsets are whole numbers
end

function Kit.onLayout(object: Instance, fn: (device: Device, scale: number) -> ())
	local list = layouts[object]
	if not list then
		list = {}
		layouts[object] = list
		object.Destroying:Once(function()
			layouts[object] = nil
		end)
	end
	table.insert(list, { fn = fn })
	fn(device, scale)
end

function Kit.place(object: GuiObject, spots: Spots)
	Kit.onLayout(object, function(class)
		local used: Device = if class ~= "pc" and (spots :: any)[class] then class else "pc"
		local spot: Spot = (spots :: any)[used]
		local unit = REFERENCE[used].scale
		local sx, sy, dx, dy, w, h = table.unpack(spot, 1, 6)
		object.AnchorPoint = Vector2.new(spot[7] or sx, spot[8] or sy)
		object.Position = UDim2.new(sx, dx / unit, sy, dy / unit)
		object.Size = UDim2.fromOffset(w / unit, h / unit)
	end)
end

function Kit.newScreen(name: string, order: number, insets: Enum.ScreenInsets?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = insets or Enum.ScreenInsets.DeviceSafeInsets
	local global = Instance.new("UIScale")
	global.Name = "GlobalScale"
	global.Parent = gui
	Kit.onLayout(gui, function(_, value)
		global.Scale = value
	end)
	return gui
end

-- ---------------------------------------------------------------- basic parts

local Shapes = require(script:WaitForChild("Shapes")) :: any
for key, value in Shapes do
	Kit[key] = value
end

-- Short scale pop when something important appears.
function Kit.popIn(object: GuiObject)
	local pop = object:FindFirstChild("Pop") :: UIScale?
	if not pop then
		pop = Shapes.make("UIScale", object, { Name = "Pop" })
	end
	local target = pop :: UIScale
	target.Scale = 1.35
	TweenService:Create(target, Tokens.POP, { Scale = 1 }):Play()
end

-- Outline of the element picked with a gamepad.
local function newSelection(radius: number): Frame
	local frame = Shapes.make("Frame", nil, {
		Name = "Selection",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	Shapes.round(frame, radius)
	Shapes.stroke(frame, COLOR.Press, 5)
	return frame
end

local BUTTON_LOOK = {
	Main = { back = COLOR.Text, text = COLOR.Base },
	Second = { back = COLOR.Card, text = COLOR.Text },
	Buy = { back = COLOR.Win, text = COLOR.Base },
	Off = { back = COLOR.Off, text = COLOR.OffText },
}
local OWN_COLOR = { Coin = true, Crown = true } -- icons that keep their color on a button

function Kit.newButton(parent: Instance?, name: string, text: string, style: string, icon: string?): Button
	local button = Shapes.make("TextButton", nil, {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(200, 56),
	})
	Shapes.round(button, RADIUS.Button)
	local line = Shapes.stroke(button, COLOR.Line, 2)
	line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	button.SelectionImageObject = newSelection(RADIUS.Button)
	local content = Shapes.group(button, "Content")
	Shapes.list(content, "X", 10)
	local picture: Frame? = if icon then Shapes.icon(content, icon) else nil
	local label = Shapes.label(content, "Label", TEXT.Button, { AutomaticSize = Enum.AutomaticSize.X })
	label.Size = UDim2.fromScale(0, 1)
	label.LayoutOrder = 2
	label.Visible = false
	local current = ""

	local function paint()
		local look = (BUTTON_LOOK :: any)[current]
		local pressed = current ~= "Off" and button.GuiState == Enum.GuiState.Press
		local hover = current ~= "Off" and button.GuiState == Enum.GuiState.Hover
		button.BackgroundColor3 = if pressed
			then COLOR.Press
			elseif hover then look.back:Lerp(COLOR.Press, 0.3)
			else look.back
		local color = if pressed then COLOR.Base else look.text
		label.TextColor3 = color
		if picture and not OWN_COLOR[icon :: string] then
			Shapes.tint(picture, color)
		end
		line.Enabled = current == "Second"
	end
	local function set(newText: string, newStyle: string?)
		if label.Text ~= newText then
			label.Text = newText
			label.Visible = newText ~= ""
		end
		if newStyle and newStyle ~= current then
			current = newStyle
			button.Interactable = current ~= "Off"
			button.Selectable = current ~= "Off"
			paint()
		end
	end
	set(text, style)
	button:GetPropertyChangedSignal("GuiState"):Connect(paint)
	button.Parent = parent
	return {
		button = button,
		set = set,
		-- After the button was hidden under the pointer: it never hears the pointer leave and would stay lit.
		refresh = function()
			button.Interactable = false
			button.Interactable = current ~= "Off"
			paint()
		end,
		onPress = function(fn)
			return button.Activated:Connect(function()
				if current ~= "Off" then
					fn()
				end
			end)
		end,
	}
end

function Kit.newTabs(parent: Instance?, names: { string }, onPick: (index: number) -> ())
	local frame = Shapes.group(parent, "Tabs", { Size = UDim2.new(1, 0, 0, 54) })
	Shapes.list(frame, "X", 0, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
	Kit.onLayout(frame, function()
		frame.Size = UDim2.new(1, 0, 0, Kit.touch(54))
	end)
	local tabs = {}
	local function pick(index: number)
		for i, tab in tabs do
			tab.label.TextColor3 = if i == index then COLOR.Text else COLOR.Sub
			tab.line.Visible = i == index
		end
	end
	for i, text in names do
		local button = Shapes.make("TextButton", frame, {
			Name = "Tab" .. i,
			Text = "",
			LayoutOrder = i,
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		})
		button.SelectionImageObject = newSelection(RADIUS.Button)
		local label = Shapes.label(button, "Label", TEXT.Tab, { AutomaticSize = Enum.AutomaticSize.X })
		label.Text = text
		label.Size = UDim2.fromScale(0, 1)
		Shapes.pad(label, 20)
		local line = Shapes.make("Frame", button, {
			Name = "Line",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 3),
			BackgroundColor3 = COLOR.Text,
		})
		tabs[i] = { label = label, line = line }
		button.Activated:Connect(function()
			pick(i)
			onPick(i)
		end)
	end
	pick(1)
	return { frame = frame, pick = pick }
end

-- Place `frame` with Kit.place. `right` is the header slot next to the close button (coins go there).
function Kit.newWindow(parent: Instance?, title: string)
	local dim = Shapes.dim(parent, 0.45)
	dim.Visible = false
	dim.Active = true -- clicks do not reach the world behind the window
	local frame = Shapes.make("Frame", parent, {
		Name = "Window",
		Visible = false,
		Active = true,
		BackgroundColor3 = COLOR.Base,
		BackgroundTransparency = 0.05,
	})
	Shapes.round(frame, RADIUS.Window)
	Shapes.stroke(frame, COLOR.Line, 2)
	local header = Shapes.group(frame, "Header", { Size = UDim2.new(1, 0, 0, 76) })
	Shapes.pad(header, 28, 0)
	local name = Shapes.label(header, "Title", TEXT.Title, {
		Size = UDim2.fromScale(0.5, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	name.Text = title
	local right = Shapes.group(header, "Right", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.5, 1),
	})
	Shapes.list(right, "X", 16, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local close = Kit.newButton(right, "Close", "", "Second", "Close")
	close.button.LayoutOrder = 100
	Kit.onLayout(close.button, function()
		close.button.Size = UDim2.fromOffset(Kit.touch(60), Kit.touch(56))
	end)
	local body = Shapes.group(frame, "Body", {
		Position = UDim2.fromOffset(0, 76),
		Size = UDim2.new(1, 0, 1, -76),
	})
	return {
		dim = dim,
		frame = frame,
		title = name,
		right = right,
		body = body,
		onClose = close.onPress,
		setOpen = function(on: boolean)
			if on and not frame.Visible and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				frame.Visible = true
				GuiService:Select(frame)
			elseif not on and Kit.holdsSelection(frame) then
				GuiService.SelectedObject = nil
			end
			frame.Visible = on
			dim.Visible = on
		end,
	}
end

-- The gamepad selection is on `root` or something inside it.
function Kit.holdsSelection(root: Instance): boolean
	local selected = GuiService.SelectedObject
	return selected ~= nil and (selected == root or selected:IsDescendantOf(root))
end

function Kit.newMeter(parent: Instance?, name: string, height: number)
	local frame = Shapes.make("Frame", parent, {
		Name = name,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = COLOR.Track,
	})
	Shapes.round(frame, UDim.new(0.5, 0))
	local fill = Shapes.make("Frame", frame, {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = COLOR.Press,
	})
	Shapes.round(fill, UDim.new(0.5, 0))
	return {
		frame = frame,
		set = function(ratio: number)
			fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
			fill.Visible = ratio > 0
		end,
	}
end

function Kit.newToast(screen: Instance)
	local frame = Shapes.make("Frame", screen, {
		Name = "Toast",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 56),
		BackgroundColor3 = COLOR.Base,
		BackgroundTransparency = 0.08,
	})
	Shapes.round(frame, UDim.new(0.5, 0))
	local label = Shapes.label(frame, "Label", TEXT.Body, { AutomaticSize = Enum.AutomaticSize.X })
	label.Size = UDim2.fromScale(0, 1)
	Shapes.pad(label, 26, 0)
	Kit.onLayout(frame, function(class)
		frame.Position = UDim2.fromScale(0.5, if class == "phone" then 0.93 else 0.89)
	end)
	local shown = 0
	return {
		frame = frame,
		show = function(text: string, seconds: number?)
			shown += 1
			local mine = shown
			label.Text = text
			frame.Visible = true
			Kit.popIn(frame)
			task.delay(seconds or TOAST_TIME, function()
				if shown == mine then
					frame.Visible = false
				end
			end)
		end,
		hide = function()
			shown += 1
			frame.Visible = false
		end,
	}
end

-- ---------------------------------------------------------------- larger parts in child modules

for key, value in (require :: any)(script:WaitForChild("Ability")) do
	Kit[key] = value
end
-- The cosmetic cards are for the shop only: when they do not load, the match screens still work.
do
	local ok, cards = pcall(function()
		return (require :: any)(script:WaitForChild("Cards"))
	end)
	if ok then
		for key, value in cards do
			Kit[key] = value
		end
	else
		warn(`[DD] kit: Cards did not load: {cards}`)
	end
end

return Kit
