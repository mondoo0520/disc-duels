--!strict
-- Menu at the bottom center of the lobby: a wide play button, then missions, shop, bundles and settings.
-- Only draws and hands out its buttons; LobbyHud decides when it is on screen and what a press does.
-- On a phone it stays between the thumbstick and the jump button (the middle 45% of the width).

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
-- Kit units: 80 by 72 is 51 by 46 pixels on a phone.
local LOOK = {
	pc = { play = 250, tile = 104, height = 92, gap = 12, bottom = 18, icon = 36 },
	tablet = { play = 250, tile = 104, height = 88, gap = 12, bottom = 14, icon = 34 },
	phone = { play = 170, tile = 84, height = 72, gap = 10, bottom = 6, icon = 28 },
}

local Dock = {}

-- Kit units from the bottom edge to just above the menu: short messages go there.
function Dock.top(class: string): number
	local look = (LOOK :: any)[class]
	return look.bottom + Kit.touch(look.height) + 12
end

local function newTile(parent: Instance, name: string, text: string, icon: string, order: number)
	local tile = Kit.newButton(parent, name, text, "Second", icon)
	tile.button.LayoutOrder = order
	local content = tile.button:FindFirstChild("Content") :: Frame
	local list = content:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	list.FillDirection = Enum.FillDirection.Vertical
	list.Padding = UDim.new(0, 4)
	local label = content:FindFirstChild("Label") :: TextLabel
	label.Size = UDim2.fromOffset(0, 26)
	label.TextSize = Kit.textSize(TEXT.Small)
	return tile
end

function Dock.build(parent: Instance)
	local frame = Kit.group(parent, "Dock", {
		AnchorPoint = Vector2.new(0.5, 1),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	local list = Kit.list(frame, "X", 12)
	local play = Kit.newButton(frame, "PlayButton", "플레이", "Main", "Play")
	play.button.LayoutOrder = 1
	play.button.Content.Label.TextSize = Kit.textSize(TEXT.Title)
	local quests = newTile(frame, "QuestsButton", "미션", "Mission", 2)
	local shop = newTile(frame, "ShopButton", "상점", "Shop", 3)
	local passes = newTile(frame, "PassesButton", "번들", "Crown", 4)
	local settings = newTile(frame, "SettingsButton", "설정", "Gear", 5)

	Kit.onLayout(frame, function(class)
		local look = (LOOK :: any)[class]
		local height = Kit.touch(look.height)
		list.Padding = UDim.new(0, look.gap)
		frame.Position = UDim2.new(0.5, 0, 1, -look.bottom)
		frame.Size = UDim2.fromOffset(0, height)
		play.button.Size = UDim2.fromOffset(look.play, height)
		play.button.Content.Icon.Size = UDim2.fromOffset(look.icon, look.icon)
		for _, tile in { quests, shop, passes, settings } do
			tile.button.Size = UDim2.fromOffset(Kit.touch(look.tile), height)
			tile.button.Content.Icon.Size = UDim2.fromOffset(look.icon, look.icon)
		end
	end)
	return {
		frame = frame,
		play = play,
		quests = quests,
		shop = shop,
		passes = passes,
		settings = settings,
		refresh = function()
			for _, button in { play, quests, shop, passes, settings } do
				button.refresh()
			end
		end,
	}
end

return Dock
