--!strict
-- Draws the bundle window ("번들" on screen; passes in the code and on Roblox): three passes on top, three coin packs below. Knows no player and no remotes.
-- Price and picture come from the product on Roblox, so this window never disagrees with the purchase window.

local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Model = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("Model")) :: any
local Dock = require(script.Parent.Parent:WaitForChild("LobbyHud"):WaitForChild("Dock")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local COLUMNS = 3
local NAME_HEIGHT = 36
local LINE_HEIGHT = 26 -- of the note
local FOREVER = "\n한 번 사면 계속 써요"
-- Kit units. `passes`: height of the top row, the coin packs take the rest. `side`: picture left of the text.
local LOOK = {
	pc = { pad = 24, gap = 20, inside = 20, passes = 420, side = 150 },
	tablet = { pad = 20, gap = 16, inside = 18, passes = 400, side = 140 },
	phone = { pad = 14, gap = 12, inside = 12, passes = 205, side = 108 },
}

local View = {}

local function newCard(parent: Instance, product: any, column: number, onBuy: (key: string) -> ())
	local isPass = product.kind == "Pass"
	local frame = Kit.make("Frame", parent, { Name = product.key, BackgroundColor3 = COLOR.Card })
	Kit.round(frame, Kit.RADIUS.Card)
	local padding = Kit.pad(frame, 20, 20)
	-- The product's own icon. A drawn one stands in until it is known.
	local picture = Kit.make("ImageLabel", frame, { Name = "Picture", BackgroundColor3 = COLOR.Picture })
	Kit.square(picture)
	Kit.round(picture, Kit.RADIUS.Card)
	local standIn = Kit.icon(picture, if isPass then "Crown" else "Coin", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.45, 0.45),
	})
	local name = Kit.label(frame, "Name", TEXT.Strong, { TextTruncate = Enum.TextTruncate.AtEnd })
	name.Text = product.name
	local note = Kit.label(frame, "Note", TEXT.Small, {
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local buy = Kit.newButton(frame, "Buy", "", "Off")
	buy.button.AnchorPoint = Vector2.new(1, 1)
	buy.button.Position = UDim2.fromScale(1, 1)
	buy.onPress(function()
		onBuy(product.key)
	end)

	Kit.onLayout(frame, function(class)
		local look = (LOOK :: any)[class]
		local phone = class == "phone"
		local inside = UDim.new(0, look.inside)
		padding.PaddingLeft, padding.PaddingRight = inside, inside
		padding.PaddingTop, padding.PaddingBottom = inside, inside
		frame.Position = UDim2.new((column - 1) / COLUMNS, math.floor((column - 1) * look.gap / COLUMNS), 0, 0)
		frame.Size = UDim2.new(1 / COLUMNS, -math.ceil(look.gap * (COLUMNS - 1) / COLUMNS), 1, 0)
		note.Text = product.note .. (if isPass and not phone then FOREVER else "")

		local button = Kit.touch(56)
		if isPass and not phone then -- picture on top, text in the middle
			local noteTop = button + 14 + LINE_HEIGHT * 2
			local nameTop = noteTop + NAME_HEIGHT + 2
			picture.AnchorPoint = Vector2.new(0.5, 0)
			picture.Position = UDim2.fromScale(0.5, 0)
			picture.Size = UDim2.new(1, 0, 1, -nameTop - 12)
			name.Position = UDim2.new(0, 0, 1, -nameTop)
			name.Size = UDim2.new(1, 0, 0, NAME_HEIGHT)
			note.Position = UDim2.new(0, 0, 1, -noteTop)
			note.Size = UDim2.new(1, 0, 0, LINE_HEIGHT * 2)
			buy.button.Size = UDim2.new(1, 0, 0, button)
		else
			local left = look.side + look.inside
			picture.AnchorPoint = Vector2.new(0, 0.5)
			picture.Position = UDim2.fromScale(0, 0.5)
			picture.Size = UDim2.fromOffset(look.side, look.side)
			name.Position = UDim2.fromOffset(left, 0)
			name.Size = UDim2.new(1, -left, 0, NAME_HEIGHT)
			note.Position = UDim2.fromOffset(left, NAME_HEIGHT)
			note.Size = UDim2.new(1, -left, 1, -NAME_HEIGHT - button)
			buy.button.Size = UDim2.new(1, -left, 0, button)
		end
		local align = if isPass and not phone then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
		name.TextXAlignment, note.TextXAlignment = align, align
	end)
	return { product = product, buy = buy, picture = picture, standIn = standIn, robux = nil, asking = false }
end

function View.build(parent: Instance, onBuy: (key: string) -> ())
	local back = Kit.newScreen("PassesShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Passes", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "번들과 코인")
	window.dim.Parent = back -- covers the notches too
	Kit.place(window.frame, {
		pc = { 0.5, 0.5, 0, 0, 1320, 830 },
		tablet = { 0.5, 0.5, 0, 0, 900, 600 },
		phone = { 0.5, 0.5, 0, 0, 742, 308 },
	})
	-- The gamepad selection stays inside the window.
	local frame = window.frame
	frame.SelectionGroup = true
	for _, side in { "Up", "Down", "Left", "Right" } do
		frame["SelectionBehavior" .. side] = Enum.SelectionBehavior.Stop
	end
	local coins = Kit.newCoins(window.right, TEXT.Strong)
	coins.frame.LayoutOrder = 1
	local gift = Kit.newButton(window.right, "Gift", "선물하기", "Second", "Box")
	gift.button.LayoutOrder = 2
	Kit.onLayout(gift.button, function()
		gift.button.Size = UDim2.fromOffset(176, Kit.touch(56))
	end)

	local inner = Kit.group(window.body, "Inner")
	local padding = Kit.pad(inner, 24, 24)
	local rows = { Pass = Kit.group(inner, "PassRow"), Product = Kit.group(inner, "CoinRow") }
	rows.Product.AnchorPoint = Vector2.new(0, 1)
	rows.Product.Position = UDim2.fromScale(0, 1)
	Kit.onLayout(inner, function(class)
		local look = (LOOK :: any)[class]
		local side = UDim.new(0, look.pad)
		padding.PaddingLeft, padding.PaddingRight = side, side
		padding.PaddingTop, padding.PaddingBottom = side, side
		rows.Pass.Size = UDim2.new(1, 0, 0, look.passes)
		rows.Product.Size = UDim2.new(1, 0, 1, -look.passes - look.gap)
	end)
	local cards: { any } = {}
	for kind, row in rows do
		for column, product in Model.products(kind) do
			table.insert(cards, newCard(row, product, column, onBuy))
		end
	end

	-- In the header while the window is open. A purchase can finish after it was closed: above the lobby menu then.
	local toast = Kit.newToast(gui)
	toast.frame.ZIndex = 5
	local function placeToast()
		toast.frame.Position = if frame.Visible
			then UDim2.new(0.5, 0, 0.5, -frame.Size.Y.Offset / 2 + 68)
			else UDim2.new(0.5, 0, 1, -Dock.top(Kit.device()))
	end
	Kit.onLayout(toast.frame, placeToast)
	frame:GetPropertyChangedSignal("Visible"):Connect(placeToast)

	local shown: any = nil
	local function paint(card: any)
		card.buy.set(Model.product(card.product, shown, card.robux))
	end
	-- The drawn icon stays while the picture cannot be loaded (for example during moderation).
	local function showIcon(card: any, id: any)
		if type(id) ~= "number" or id <= 0 then
			return
		end
		card.picture.Image = `rbxassetid://{id}`
		ContentProvider:PreloadAsync({ card.picture }, function(_, status)
			if status == Enum.AssetFetchStatus.Success then
				card.standIn.Visible = false
			end
		end)
	end

	back.Parent = parent
	gui.Parent = parent
	return {
		window = window,
		gift = gift,
		toast = toast,
		render = function(view: any)
			shown = view
			coins.set(if view.ready then Kit.comma(view.coins) else "–")
			for _, card in cards do
				paint(card)
			end
		end,
		-- Real prices and icons of the products that exist. After a failed request the next opening tries again.
		loadPrices = function()
			for _, card in cards do
				local product = card.product
				if product.id > 0 and not card.robux and not card.asking then
					card.asking = true
					task.spawn(function()
						local ok, info = pcall(function()
							return (MarketplaceService :: any):GetProductInfoAsync(
								product.id,
								if product.kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
							)
						end)
						card.asking = false
						if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
							card.robux = info.PriceInRobux
							paint(card)
							showIcon(card, info.IconImageAssetId)
						end
					end)
				end
			end
		end,
		firstButton = function(): GuiObject?
			for _, row in { rows.Pass, rows.Product } do
				for _, card in cards do
					if card.buy.button.Selectable and card.buy.button:IsDescendantOf(row) then
						return card.buy.button
					end
				end
			end
			return nil
		end,
	}
end

return View
