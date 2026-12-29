--!strict
-- Shop window. M3 is a shell that says the shop opens soon; the catalog comes in M4.
-- Opened only by the player: the lobby button or the kiosk. Closes by itself when a match begins.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any

local POLL = 0.1
local PROMPT_DISTANCE = 12

local Shop = {}

function Shop.build(parent: Instance)
	local back = Kit.newScreen("ShopShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Shop", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "상점")
	window.dim.Parent = back -- covers the notches too
	Kit.place(window.frame, {
		pc = { 0.5, 0.5, 0, 0, 720, 340 },
		tablet = { 0.5, 0.5, 0, 0, 540, 255 },
		phone = { 0.5, 0.5, 0, 0, 440, 220 },
	})
	local body = Kit.group(window.body, "Soon")
	Kit.list(body, "Y", 16)
	Kit.icon(body, "Shop", { Size = UDim2.fromOffset(72, 72), LayoutOrder = 1 })
	local label = Kit.label(body, "Label", Kit.TEXT.Strong, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 40) })
	label.Text = "상점은 곧 열려요"

	-- B is the dash button in a fight, so it is taken only while the window is open.
	local context = Instance.new("InputContext")
	context.Name = "ShopContext"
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
	context.Parent = gui

	back.Parent = parent
	gui.Parent = parent
	return { gui = gui, back = back, window = window, context = context, action = action }
end

local started = false
local opened = false
local refs: any = nil
local prompt: ProximityPrompt? = nil

local function show(on: boolean)
	opened = on
	refs.window.setOpen(on)
	refs.context.Enabled = on
	if prompt then
		prompt.Enabled = not on
	end
end

function Shop.isOpen(): boolean
	return opened
end

function Shop.close()
	if opened then
		show(false)
	end
end

function Shop.open()
	if opened or not refs or Arena.current() then
		return
	end
	show(true)
	task.spawn(function()
		while opened do
			if Arena.current() then
				Shop.close()
			end
			task.wait(POLL)
		end
	end)
end

local function addPrompt()
	local holder = Workspace:WaitForChild("Lobby"):WaitForChild("Shop"):WaitForChild("Kiosk"):WaitForChild("Prompt")
	local made = Instance.new("ProximityPrompt")
	made.Name = "ShopPrompt"
	made.ObjectText = "상점"
	made.ActionText = "열기"
	made.MaxActivationDistance = PROMPT_DISTANCE
	made.RequiresLineOfSight = false -- the counter stands between the player and the part
	made.Enabled = not opened
	made.Triggered:Connect(Shop.open)
	made.Parent = holder
	prompt = made
end

function Shop.start()
	if started then
		return
	end
	started = true
	refs = Shop.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	refs.window.onClose(Shop.close)
	refs.action.Pressed:Connect(Shop.close)
	addPrompt()
end

return Shop
