--!strict
-- The coins and passes tab. A button wakes up by itself once its product has an id in Defs.Products.

local MarketplaceService = game:GetService("MarketplaceService")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local COLUMNS, ROWS = 3, 2
local BUTTON_WIDTH = 150
local NOTE_TOP, NOTE_HEIGHT = 40, 28
local PRICE_HEIGHT = 30

local Products = {}

function Products.new(parent: Instance, onPrompt: (key: string) -> ())
	local frame = Kit.group(parent, "Products")
	local grid = Kit.make("UIGridLayout", frame, { SortOrder = Enum.SortOrder.LayoutOrder })
	local cells: { any } = {}

	for index, product in Model.products() do
		local cell = Kit.make("Frame", frame, {
			Name = product.key,
			LayoutOrder = index,
			BackgroundColor3 = COLOR.Card,
		})
		Kit.round(cell, Kit.RADIUS.Card)
		local padding = Kit.pad(cell, 22, 22)
		local top = Kit.group(cell, "Top", { Size = UDim2.new(1, 0, 0, 36) })
		Kit.list(top, "X", 8, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
		local hasPicture = product.icon > 0
		if not hasPicture then
			Kit.icon(top, if product.kind == "Pass" then "Disc" else "Coin", { LayoutOrder = 1 })
		end
		local name = Kit.label(top, "Name", TEXT.Strong, {
			LayoutOrder = 2,
			Size = UDim2.new(1, if hasPicture then 0 else -36, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		name.Text = product.name
		local note = Kit.label(cell, "Note", TEXT.Small, {
			Position = UDim2.fromOffset(0, NOTE_TOP),
			FontFace = Kit.FONT_SUB,
			TextColor3 = COLOR.Sub,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		note.Text = product.note
		-- The product's own icon fills the free corner next to the price and the button.
		if hasPicture then
			local picture = Kit.make("ImageLabel", cell, {
				Name = "Picture",
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.new(1, -BUTTON_WIDTH - 12, 1, -NOTE_TOP - NOTE_HEIGHT - 8),
				BackgroundColor3 = COLOR.Picture,
				Image = `rbxassetid://{product.icon}`,
			})
			Kit.square(picture)
			Kit.round(picture, Kit.RADIUS.Card)
		end
		local price = Kit.label(cell, "Price", TEXT.Small, {
			AnchorPoint = Vector2.new(1, 1),
			FontFace = Kit.FONT_SUB,
			TextColor3 = COLOR.Faint,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local buy = Kit.newButton(cell, "Buy", "", "Off")
		buy.button.AnchorPoint = Vector2.new(1, 1)
		buy.button.Position = UDim2.fromScale(1, 1)
		buy.onPress(function()
			onPrompt(product.key)
		end)
		Kit.onLayout(cell, function(class)
			local height = Kit.touch(56)
			local inside = UDim.new(0, if class == "phone" then 14 else 22)
			padding.PaddingLeft, padding.PaddingRight = inside, inside
			padding.PaddingTop, padding.PaddingBottom = inside, inside
			buy.button.Size = UDim2.fromOffset(BUTTON_WIDTH, height)
			price.Position = UDim2.new(1, 0, 1, -height - 6)
			price.Size = UDim2.fromOffset(BUTTON_WIDTH, PRICE_HEIGHT)
			note.Size = UDim2.new(1, 0, 0, NOTE_HEIGHT)
		end)
		cells[index] = { product = product, buy = buy, price = price, robux = nil, asking = false }
	end

	Kit.onLayout(frame, function(class)
		local gap = if class == "phone" then 12 else 20
		grid.CellPadding = UDim2.fromOffset(gap, gap)
		grid.CellSize = UDim2.new(
			1 / COLUMNS,
			-math.ceil(gap * (COLUMNS - 1) / COLUMNS) - 1,
			1 / ROWS,
			-math.ceil(gap * (ROWS - 1) / ROWS) - 1
		)
	end)

	local lastView: any = nil
	local function paintPrice(cell: any)
		local product = cell.product
		local owned = lastView ~= nil and lastView.passes[product.key] == true
		cell.price.Text = if owned
			then ""
			elseif product.id <= 0 then `예상 {Kit.comma(product.price)} 로벅스`
			elseif cell.robux then `{Kit.comma(cell.robux)} 로벅스`
			else ""
		cell.price.TextColor3 = if product.id > 0 then COLOR.Sub else COLOR.Faint
	end

	return {
		frame = frame,
		render = function(view: any, locked: boolean)
			lastView = view
			for _, cell in cells do
				cell.buy.set(Model.product(cell.product, view, locked))
				paintPrice(cell)
			end
		end,
		-- Real prices of the products that exist. A failed request leaves the price empty and is tried next time.
		loadPrices = function()
			for _, cell in cells do
				local product = cell.product
				if product.id > 0 and not cell.robux and not cell.asking then
					cell.asking = true
					task.spawn(function()
						local ok, info = pcall(function()
							return (MarketplaceService :: any):GetProductInfoAsync(
								product.id,
								if product.kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
							)
						end)
						cell.asking = false
						if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
							cell.robux = info.PriceInRobux
							paintPrice(cell)
						end
					end)
				end
			end
		end,
		firstButton = function(): GuiObject?
			for _, cell in cells do
				if cell.buy.button.Selectable then
					return cell.buy.button
				end
			end
			return nil
		end,
	}
end

return Products
