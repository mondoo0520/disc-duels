--!strict
-- A row of buttons to pick the map of the next duel. The play window and the lobby (while a pad waits) each show one.
-- The server keeps the choice (attribute MapPick). When people on one pad want different maps, the server draws between them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Maps = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Maps"))
local Kit = require(script.Parent:WaitForChild("Kit")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local GAP = 8

local MapPicker = {}

local function ask(id: string)
	local remote = Shared:WaitForChild("Remotes"):FindFirstChild("MapRequest")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(id)
	end
end

-- Fills its parent from left to right. Returns the frame.
function MapPicker.build(parent: Instance): Frame
	local player = Players.LocalPlayer
	local frame = Kit.group(parent, "Maps")
	Kit.list(frame, "X", GAP)
	local chips: { [string]: { button: TextButton, line: UIStroke, label: TextLabel, color: Color3 } } = {}
	local wished: string? = nil -- shown at once, until the server has answered
	local function draw()
		local id = wished or player:GetAttribute("MapPick") or Maps.RANDOM
		for key, chip in chips do
			local on = key == id
			chip.button.BackgroundColor3 = if on then chip.color else COLOR.Card
			chip.label.TextColor3 = if on then COLOR.Base else COLOR.Text
			chip.line.Color = chip.color
		end
	end
	for order, map in Maps.LIST do
		local button = Kit.make("TextButton", frame, {
			Name = map.id,
			Text = "",
			LayoutOrder = order,
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = COLOR.Card,
		})
		Kit.make("UIFlexItem", button, { FlexMode = Enum.UIFlexMode.Fill })
		Kit.round(button, Kit.RADIUS.Button)
		local line = Kit.stroke(button, map.color, 3)
		line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		local label = Kit.label(button, "Label", TEXT.Small, {
			Position = UDim2.fromScale(0.05, 0.1),
			Size = UDim2.fromScale(0.9, 0.8),
		})
		label.Text = map.name
		Kit.fit(label, Kit.textSize(TEXT.Body))
		chips[map.id] = { button = button, line = line, label = label, color = map.color }
		button.Activated:Connect(function()
			wished = map.id
			draw()
			ask(map.id)
			task.delay(1, function()
				wished = nil
				draw()
			end)
		end)
	end
	player:GetAttributeChangedSignal("MapPick"):Connect(draw)
	draw()
	return frame
end

return MapPicker
