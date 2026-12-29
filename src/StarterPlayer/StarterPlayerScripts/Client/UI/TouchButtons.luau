--!strict
-- Throw, parry and dash buttons for touch. They press the Scriptable bindings of the input actions,
-- so the simulation sees them like any other input. Placed around the default jump button.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Hud = require(script.Parent:WaitForChild("Hud")) :: any
local Arena = require(script.Parent.Parent.Controllers.Arena)
local Input = require(script.Parent.Parent.Controllers.Input)

local BINDING = "TouchBinding"
local MIN_PRESS = 0.06 -- a shorter tap could start and end between two simulation steps
-- Default jump button of a small screen: size and center offset from the bottom right corner.
local JUMP_SIZE = 72
local JUMP_OFFSET = Vector2.new(60, 55)
local EDGE = 6
local DIAGONAL = math.sqrt(0.5)

type Button = {
	action: string,
	view: any,
	touch: InputObject?, -- finger that holds the button
	pressedAt: number,
	down: boolean, -- wanted state
	sent: boolean, -- state last fired
	lit: boolean,
}

local player = Players.LocalPlayer
local started = false
local lastJumpCenter, lastJumpSize, lastArea, lastWidth = Vector2.zero, 0, Vector2.zero, 0

local TouchButtons = {}

-- Button diameter in pixels for a share of the screen width.
function TouchButtons.diameter(share: number, screen: Vector2): number
	-- The height limit keeps three buttons and the jump button apart on very wide phones.
	return math.clamp(share * screen.X, Kit.TOUCH_MIN, math.max(Kit.TOUCH_MIN, math.min(Kit.TOUCH_MAX, screen.Y * 0.24)))
end

-- Centers around the jump button: parry up-left of it, throw above, dash to the left. Circles never touch.
function TouchButtons.layout(
	area: Vector2,
	jump: Vector2,
	jumpRadius: number,
	parryRadius: number,
	otherRadius: number
): (Vector2, Vector2, Vector2)
	local gap = Kit.TOUCH_GAP
	local reach = (jumpRadius + parryRadius + gap) * DIAGONAL
	local parry = jump - Vector2.new(reach, reach)
	local toParry = parryRadius + otherRadius + gap
	local toJump = jumpRadius + otherRadius + gap

	local function along(sideways: number): number
		local beside = math.max(0, toParry ^ 2 - (reach + sideways) ^ 2)
		return math.max(toJump, reach + math.sqrt(beside))
	end
	local right = math.min(10, area.X - EDGE - otherRadius - jump.X)
	local below = math.min(10, area.Y - EDGE - otherRadius - jump.Y)
	return Vector2.new(jump.X + right, jump.Y - along(right)), parry, Vector2.new(jump.X - along(below), jump.Y + below)
end

local function findJumpButton(): GuiObject?
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local touchGui = gui and gui:FindFirstChild("TouchGui")
	local found = touchGui and touchGui:FindFirstChild("JumpButton", true)
	return if found and found:IsA("GuiObject") and found.AbsoluteSize.X > 1 then found else nil
end

local function place(gui: ScreenGui, holder: Frame, buttons: { [string]: Button })
	local camera = Workspace.CurrentCamera
	local screen = if camera then camera.ViewportSize else gui.AbsoluteSize
	local area = holder.AbsoluteSize
	local jump = findJumpButton()
	local jumpSize = if jump then jump.AbsoluteSize.X else JUMP_SIZE
	local center = if jump
		then jump.AbsolutePosition + jump.AbsoluteSize / 2 - holder.AbsolutePosition
		else area - JUMP_OFFSET
	if center == lastJumpCenter and jumpSize == lastJumpSize and area == lastArea and screen.X == lastWidth then
		return
	end
	lastJumpCenter, lastJumpSize, lastArea, lastWidth = center, jumpSize, area, screen.X

	local big = TouchButtons.diameter(Kit.TOUCH_PARRY, screen)
	local small = TouchButtons.diameter(Kit.TOUCH_OTHER, screen)
	local throw, parry, dash = TouchButtons.layout(area, center, jumpSize / 2, big / 2, small / 2)
	local function set(button: Button, at: Vector2, size: number)
		button.view.frame.Position = UDim2.fromOffset(at.X, at.Y)
		button.view.frame.Size = UDim2.fromOffset(size, size)
	end
	set(buttons.Disc, throw, small)
	set(buttons.Parry, parry, big)
	set(buttons.Dash, dash, small)
end

local function release(button: Button)
	button.touch = nil
	button.down = false
end

-- Sends the wanted state, but holds a press long enough for the simulation to read it.
local function send(button: Button, now: number, force: boolean)
	if button.down == button.sent or (button.sent and not force and now - button.pressedAt < MIN_PRESS) then
		return
	end
	local binding = Input.getBinding(button.action, BINDING)
	if binding then
		binding:Fire(button.down)
		button.sent = button.down
	elseif not button.down then
		button.sent = false
	end
end

local function newButton(kind: string, action: string, holder: Frame): Button
	local view = Kit.newAbility(kind, holder, UDim.new(0.5, 0), true)
	view.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	-- Parry and dash swallow the finger. The throw button lets it through,
	-- so the finger that holds the throw can also turn the default camera.
	view.frame.Active = kind ~= "Disc"
	local button: Button = {
		action = action,
		view = view,
		touch = nil,
		pressedAt = 0,
		down = false,
		sent = false,
		lit = false,
	}
	view.frame.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			and input.UserInputState == Enum.UserInputState.Begin
			and not button.touch
		then
			button.touch = input
			button.down = true
			button.pressedAt = os.clock()
			send(button, button.pressedAt, false) -- right away: a tap can end before the next frame
		end
	end)
	return button
end

function TouchButtons.start()
	if started then
		return
	end
	started = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "TouchButtons"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.Enabled = false
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	local buttons: { [string]: Button } = {
		Disc = newButton("Disc", "TouchThrowAction", holder),
		Parry = newButton("Parry", "ParryAction", holder),
		Dash = newButton("Dash", "DashAction", holder),
	}
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The finger may lift anywhere on the screen, so the end is read globally.
	UserInputService.InputEnded:Connect(function(input: InputObject)
		for _, button in buttons do
			if button.touch == input then
				release(button)
			end
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		for _, button in buttons do
			release(button)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local match = Arena.current()
		local visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
			and Arena.isFighting(match)
			and not Hud.isResultShown()
		if gui.Enabled ~= visible then
			gui.Enabled = visible
		end
		if visible then
			place(gui, holder, buttons)
		end
		local now = os.clock()
		for _, button in buttons do
			if not visible then
				release(button)
			end
			send(button, now, not visible)
			if visible then
				Kit.showCooldown(button.view)
				if button.lit ~= button.down then
					button.lit = button.down
					button.view.frame.BackgroundColor3 = if button.down then Kit.COLOR.Press else Kit.COLOR.Base
				end
			end
		end
	end)
end

return TouchButtons
