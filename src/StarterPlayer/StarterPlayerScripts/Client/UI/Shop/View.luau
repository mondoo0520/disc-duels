--!strict
-- The shop window: header, tabs, and the pages. Draws what it is given; knows no player and no remotes.

local GuiService = game:GetService("GuiService")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Catalog = require(script.Parent:WaitForChild("Catalog")) :: any
local Detail = require(script.Parent:WaitForChild("Detail")) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any
local Products = require(script.Parent:WaitForChild("Products")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local LOADING_HEIGHT = 36
local PAGE = {
	pc = { pad = 20, gap = 16, detail = 400, products = 24 },
	tablet = { pad = 20, gap = 16, detail = 400, products = 24 },
	phone = { pad = 14, gap = 16, detail = 353, products = 14 },
}

export type Handlers = {
	onTab: (index: number) -> (),
	onPick: (item: any) -> (),
	onAct: () -> (),
	onPacks: () -> (),
	onPrompt: (key: string) -> (),
}

local View = {}

local function newCloseContext(parent: Instance): (InputContext, InputAction)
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
	context.Parent = parent
	return context, action
end

function View.build(parent: Instance, handlers: Handlers)
	local back = Kit.newScreen("ShopShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Shop", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "상점")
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
	local header = window.title.Parent :: Frame
	local tabRow = Kit.group(frame, "TabRow")
	local tabs = Kit.newTabs(tabRow, Model.TABS, handlers.onTab)
	local line = Kit.make("Frame", frame, { Name = "Line", BackgroundColor3 = COLOR.Line })

	local loading = Kit.label(window.body, "Loading", TEXT.Small, {
		Size = UDim2.new(1, 0, 0, LOADING_HEIGHT),
		TextColor3 = COLOR.Sub,
		Visible = false,
	})
	loading.Text = "불러오는 중"
	local content = Kit.group(window.body, "Content")
	local looks = Kit.group(content, "Cosmetics")
	local looksPad = Kit.pad(looks, 20, 20)
	local gridArea = Kit.group(looks, "Grid")
	local detail = Detail.new(looks, handlers.onAct, handlers.onPacks)
	detail.frame.AnchorPoint = Vector2.new(1, 0)
	detail.frame.Position = UDim2.fromScale(1, 0)
	local productsArea = Kit.group(content, "ProductsArea", { Visible = false })
	local productsPad = Kit.pad(productsArea, 24, 24)
	local products = Products.new(productsArea, handlers.onPrompt)

	local function setPad(padding: UIPadding, units: number)
		local side = UDim.new(0, units)
		padding.PaddingLeft, padding.PaddingRight = side, side
		padding.PaddingTop, padding.PaddingBottom = side, side
	end
	Kit.onLayout(frame, function(class)
		local page = (PAGE :: any)[class]
		local phone = class == "phone"
		local headerHeight = math.max(76, Kit.touch(56) + 4)
		local tabHeight = Kit.touch(54)
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		-- A phone has no room for a title row: the tabs take its place.
		window.title.Visible = not phone
		tabRow.Parent = if phone then header else frame
		tabRow.Position = if phone
			then UDim2.fromOffset(-22, headerHeight - tabHeight)
			else UDim2.fromOffset(16, headerHeight)
		tabRow.Size = UDim2.new(1, -32, 0, tabHeight)
		local top = if phone then headerHeight else headerHeight + tabHeight
		line.Position = UDim2.fromOffset(0, top)
		line.Size = UDim2.new(1, 0, 0, 2)
		window.body.Position = UDim2.fromOffset(0, top + 2)
		window.body.Size = UDim2.new(1, 0, 1, -top - 2)
		setPad(looksPad, page.pad)
		setPad(productsPad, page.products)
		detail.frame.Size = UDim2.new(0, page.detail, 1, 0)
		gridArea.Size = UDim2.new(1, -page.detail - page.gap, 1, 0)
	end)

	local toast = Kit.newToast(gui)
	toast.frame.ZIndex = 5
	local context, action = newCloseContext(gui)

	local catalogs: { [number]: any } = {} -- built the first time a tab is seen
	local shownTab = 0

	local function defaultTarget(tab: number, chosen: string?): GuiObject?
		local target: GuiObject? = nil
		if tab == Model.PRODUCTS_TAB then
			target = products.firstButton()
		elseif catalogs[tab] and chosen then
			target = catalogs[tab].button(chosen)
		end
		return target or tabs.frame:FindFirstChild("Tab" .. tab) :: GuiObject?
	end

	back.Parent = parent
	gui.Parent = parent
	return {
		gui = gui,
		back = back,
		window = window,
		context = context,
		action = action,
		toast = toast,
		turn = detail.turn,
		render = function(view: any, tab: number, chosen: string?, locked: boolean)
			coins.set(if view.ready then Kit.comma(view.coins) else "–")
			loading.Visible = not view.ready
			local shift = if view.ready then 0 else LOADING_HEIGHT
			content.Position = UDim2.fromOffset(0, shift)
			content.Size = UDim2.new(1, 0, 1, -shift)

			local inProducts = tab == Model.PRODUCTS_TAB
			if tab ~= shownTab then
				shownTab = tab
				tabs.pick(tab)
				looks.Visible = not inProducts
				productsArea.Visible = inProducts
				if not inProducts and not catalogs[tab] then
					catalogs[tab] = Catalog.new(gridArea, Model.KINDS[tab], handlers.onPick)
				end
				for index, catalog in catalogs do
					catalog.frame.Visible = index == tab
				end
				if inProducts then
					products.loadPrices()
				end
			end
			if inProducts then
				products.render(view, locked)
			elseif chosen then
				catalogs[tab].render(view, chosen)
				local item = Model.item(Model.KINDS[tab], chosen)
				detail.render(item, Model.action(item, view, locked))
			end
		end,
		reveal = function(tab: number, chosen: string)
			if catalogs[tab] then
				catalogs[tab].reveal(chosen)
			end
		end,
		-- The gamepad selection is on a page, not on the tabs or the close button.
		holdsPage = function(): boolean
			return Kit.holdsSelection(content)
		end,
		focus = function(tab: number, chosen: string?)
			GuiService.SelectedObject = defaultTarget(tab, chosen)
		end,
	}
end

return View
