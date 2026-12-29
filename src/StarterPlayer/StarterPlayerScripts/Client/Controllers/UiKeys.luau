--!strict
-- Keys that press a button of the UI: leaving practice, closing a window, the strip of a duel pad.
-- Read from UserInputService on purpose. With workspace.AuthorityMode = Server the server has to know every
-- InputAction. One made by a client is "Unknown action nil" there, and after a single press the server gets
-- no input of that player at all until they join again. The actions of the game are made by
-- ReplicatedStorage.Simulation on the server; never create an InputContext or InputAction on the client.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local UiKeys = {}

-- Calls `fn` when one of `keys` goes down while `isOn` says so.
function UiKeys.onPressed(keys: { Enum.KeyCode }, isOn: () -> boolean, fn: () -> ())
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not table.find(keys, input.KeyCode) or GuiService.MenuIsOpen or not isOn() then
			return
		end
		-- A key typed into the chat is no press. A gamepad button counts as processed as soon as something is selected.
		if processed and input.UserInputType == Enum.UserInputType.Keyboard then
			return
		end
		fn()
	end)
end

return UiKeys
