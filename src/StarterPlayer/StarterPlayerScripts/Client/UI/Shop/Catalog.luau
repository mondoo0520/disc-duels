--!strict
-- Scrolling grid of the cosmetics of one kind.

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any

local EDGE = 4 -- room for the white outline of the picked card
local BAR = 6
-- Heights leave a strip of the next row in sight, which shows that there is more below.
local GRID = {
	pc = { columns = 4, height = 192, gap = 16 },
	tablet = { columns = 3, height = 176, gap = 16 },
	phone = { columns = 4, height = 153, gap = 12 },
}

local Catalog = {}

function Catalog.new(parent: Instance, kind: string, onPick: (item: any) -> ())
	local scroll = Kit.make("ScrollingFrame", nil, {
		Name = kind,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScrollBarThickness = BAR,
		ScrollBarImageColor3 = Kit.COLOR.Sub,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		CanvasSize = UDim2.new(),
		Selectable = false,
	})
	Kit.pad(scroll, EDGE, EDGE)
	local grid = Kit.make("UIGridLayout", scroll, { SortOrder = Enum.SortOrder.LayoutOrder })

	local items = Model.items(kind)
	local cards: { [string]: any } = {}
	local row: { [string]: number } = {}
	for index, item in items do
		local card = Kit.newCard(scroll, onPick)
		card.button.Name = item.id
		card.button.LayoutOrder = index
		local mark = Kit.group(nil, "Selection")
		Kit.round(mark, Kit.RADIUS.Card)
		Kit.stroke(mark, Kit.COLOR.Press, 5).BorderStrokePosition = Enum.BorderStrokePosition.Inner
		card.button.SelectionImageObject = mark
		cards[item.id] = { card = card, item = item, state = "", detail = nil }
	end

	local step = 0
	Kit.onLayout(scroll, function(class)
		local look = (GRID :: any)[class]
		local columns = look.columns
		grid.CellPadding = UDim2.fromOffset(look.gap, look.gap)
		-- One unit less than the exact share, so rounding never pushes a card to the next row.
		grid.CellSize = UDim2.new(1 / columns, -math.ceil(look.gap * (columns - 1) / columns) - 1, 0, look.height)
		step = look.height + look.gap
		scroll.CanvasSize = UDim2.fromOffset(0, math.ceil(#items / columns) * step - look.gap + EDGE * 2)
		for index, item in items do
			row[item.id] = (index - 1) // columns
		end
	end)
	scroll.Parent = parent

	return {
		frame = scroll,
		render = function(view: any, chosen: string)
			for id, entry in cards do
				local state, detail = Model.card(entry.item, view)
				if state ~= entry.state or detail ~= entry.detail then
					entry.state, entry.detail = state, detail
					entry.card.set(entry.item, state, detail)
				end
				entry.card.select(id == chosen)
			end
		end,
		-- Puts the card in the second visible row, or as close to it as the list allows.
		reveal = function(id: string)
			scroll.CanvasPosition = Vector2.new(0, math.max(0, (row[id] or 0) - 1) * step * Kit.scale())
		end,
		button = function(id: string): GuiObject?
			local entry = cards[id]
			return if entry then entry.card.button else nil
		end,
	}
end

return Catalog
