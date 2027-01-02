--!strict
-- The battle pass window over the whole screen: name and time at the top, level and bar, the track of rewards, the
-- buttons, and the large look at a reward on the right (not on a phone). Knows no player and no remotes.

local MarketplaceService = game:GetService("MarketplaceService")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any
local Preview = require(script.Parent:WaitForChild("Preview")) :: any
local Sky = require(script.Parent:WaitForChild("Sky")) :: any
local Track = require(script.Parent:WaitForChild("Track")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
-- Kit units. `preview` 0: none.
local LOOK = {
	pc = { pad = 56, top = 30, header = 118, name = 64, progress = 74, preview = 470, gap = 22 },
	tablet = { pad = 28, top = 14, header = 104, name = 54, progress = 70, preview = 330, gap = 16 },
	phone = { pad = 16, top = 2, header = 58, name = 32, progress = 0, preview = 0, gap = 8 },
}

local View = {}

function View.build(parent: Instance, handlers: any)
	local back = Kit.newScreen("BattlePassSky", 29, Enum.ScreenInsets.None)
	local sky = Sky.build(back)
	local gui = Kit.newScreen("BattlePass", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local root = Kit.group(gui, "Window", { Visible = false })
	root.SelectionGroup = true
	for _, side in { "Up", "Down", "Left", "Right" } do
		(root :: any)["SelectionBehavior" .. side] = Enum.SelectionBehavior.Stop
	end
	local padding = Kit.pad(root, 0, 0)

	local header = Kit.group(root, "Header")
	local kicker = Kit.label(header, "Season", TEXT.Body, {
		Size = UDim2.new(0.7, 0, 0, 30),
		TextColor3 = Color3.fromRGB(150, 245, 190),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local name = Kit.label(header, "Name", TEXT.Huge, { TextXAlignment = Enum.TextXAlignment.Left })
	Kit.edge(name).Color = Color3.fromRGB(60, 32, 110)
	Kit.make("UIGradient", name, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(160, 255, 200)),
	})
	local close = Kit.newButton(header, "Close", "", "Second", "Close")
	close.button.AnchorPoint = Vector2.new(1, 0)
	close.button.Position = UDim2.fromScale(1, 0)

	local progress = Kit.group(root, "Progress")
	local level = Kit.label(progress, "Level", TEXT.Strong, { RichText = true, TextXAlignment = Enum.TextXAlignment.Left })
	local xp = Kit.label(progress, "Xp", TEXT.Body, { TextXAlignment = Enum.TextXAlignment.Right })
	Kit.edge(level)
	Kit.edge(xp)
	local meter = Kit.newMeter(progress, "Meter", 18)
	local fill = meter.frame:FindFirstChild("Fill") :: Frame
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	Kit.make("UIGradient", fill, { Color = ColorSequence.new(Color3.fromRGB(95, 235, 150), Color3.fromRGB(190, 120, 255)) })

	local preview = Preview.new(root)
	preview.frame.AnchorPoint = Vector2.new(1, 0)
	local toast = Kit.newToast(gui)
	toast.frame.ZIndex = 10
	local track = Track.new(root, {
		onClaim = handlers.onClaim,
		onClaimEndless = handlers.onClaimEndless,
		onLook = function(row: string, at: number, _coins: number?, item: any)
			if not item then
				return
			end
			preview.show(item, row, at)
			if not preview.frame.Visible then
				toast.show(`{item.name} · {Model.KIND_NAMES[item.kind]} · {Model.ROW_NAMES[row]} 줄 {at}레벨`)
			end
		end,
	})

	local footer = Kit.group(root, "Footer")
	local clock = Kit.group(footer, "Time")
	local clockIcon = Kit.icon(clock, "Clock", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(28, 28),
	})
	Kit.tint(clockIcon, COLOR.Sudden)
	local left = Kit.label(clock, "Label", TEXT.Body, {
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(1, -38, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	})
	Kit.fit(left, Kit.textSize(TEXT.Body))
	Kit.edge(left)
	local buttons = Kit.group(footer, "Buttons", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0) })
	Kit.list(buttons, "X", 12, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local offers = {}
	for index = 1, 2 do
		local button = Kit.newButton(buttons, "Offer" .. index, "", "Off")
		button.button.LayoutOrder = index
		local line = Kit.stroke(button.button, COLOR.Line, 3)
		offers[index] = { button = button, line = line, key = "" }
		button.onPress(function()
			handlers.onBuy(offers[index].key)
		end)
	end
	local all = Kit.newButton(buttons, "ClaimAll", "모두 받기", "Off")
	all.button.LayoutOrder = 3
	all.onPress(handlers.onClaimAll)

	-- The cells take the height that the screen has to spare, and give some up on a low one.
	local function arrange()
		local class = Kit.device()
		local look = (LOOK :: any)[class]
		local phone = class == "phone"
		local side = UDim.new(0, look.pad)
		padding.PaddingLeft, padding.PaddingRight = side, side
		local height = Kit.touch(if phone then 60 else 66)
		local fixed = (if phone then look.header + 14 else look.header + look.progress + look.gap * 2.5) + height
		local room = gui.AbsoluteSize.Y / Kit.scale() - look.top * 2 - fixed
		local wanted = Track.cell(class)
		local cell = math.floor(math.clamp(wanted + (room - Track.height(class)) / 3, wanted * 0.8, wanted * 1.25))
		local tall = Track.height(class, cell)
		track.setCell(cell)
		padding.PaddingTop = UDim.new(0, look.top + math.max(0, (room - tall) / 2))
		local right = if look.preview > 0 then look.preview + look.gap * 2 else 0
		header.Size = UDim2.new(1, 0, 0, look.header)
		kicker.Visible = not phone
		name.Position = UDim2.fromOffset(0, if phone then 0 else 32)
		name.Size = if phone then UDim2.new(0, 290, 1, 0) else UDim2.new(0.75, 0, 1, -32)
		name.TextSize = Kit.textSize(look.name)
		close.button.Size = UDim2.fromOffset(Kit.touch(60), Kit.touch(56))

		-- A phone has no row for the bar: it sits between the name and the close button.
		progress.Parent = if phone then header else root
		progress.Position = if phone then UDim2.fromOffset(300, 2) else UDim2.fromOffset(0, look.header + look.gap / 2)
		progress.Size = if phone then UDim2.new(1, -400, 1, -4) else UDim2.new(1, -right, 0, look.progress)
		level.Size = UDim2.new(0.6, 0, 1, -26)
		level.TextSize = Kit.textSize(if phone then TEXT.Body else TEXT.Strong)
		xp.Position = UDim2.fromScale(0.5, 0)
		xp.Size = UDim2.new(0.5, 0, 1, -26)
		xp.TextSize = Kit.textSize(if phone then TEXT.Small else TEXT.Body)
		meter.frame.AnchorPoint = Vector2.new(0, 1)
		meter.frame.Position = UDim2.new(0, 0, 1, -4)

		local top = if phone then look.header + 10 else look.header + look.progress + look.gap * 1.5
		track.frame.Position = UDim2.fromOffset(0, top)
		track.frame.Size = UDim2.new(1, -right, 0, tall)
		footer.Position = UDim2.fromOffset(0, top + tall + (if phone then 4 else look.gap))
		footer.Size = UDim2.new(1, -right, 0, height)
		clock.Size = UDim2.new(if phone then 0.24 else 0.27, 0, 1, 0)
		buttons.Size = UDim2.new(if phone then 0.75 else 0.72, 0, 1, 0)
		for _, offer in offers do
			offer.button.button.Size = UDim2.new(0.37, -9, 1, 0)
		end
		all.button.Size = UDim2.new(0.26, -6, 1, 0)
		preview.frame.Visible = look.preview > 0
		preview.frame.Position = UDim2.new(1, 0, 0, look.header)
		preview.frame.Size = UDim2.fromOffset(look.preview, look.progress + tall + height + look.gap * 2.5)
		toast.frame.Position = UDim2.new(0.5, 0, 1, if phone then -64 else -24)
	end
	Kit.onLayout(root, arrange)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)

	local prices: { [string]: number } = {}
	local asking: { [string]: boolean } = {}
	local shown: any = nil
	local function renderOffers(view: any)
		local list = Model.offers(view)
		for index, offer in offers do
			local entry = list[index]
			offer.button.button.Visible = entry ~= nil
			if entry then
				local product = entry.product
				local robux = prices[product.key]
				offer.key = product.key
				offer.line.Color = Model.ROW_COLORS[entry.row]
				if product.id <= 0 then
					offer.button.set(`{entry.text}\n{Kit.SOON}`, "Off")
				else
					offer.button.set(entry.text .. (if robux then `\n{Kit.comma(robux)} 로벅스` else ""), "Buy")
				end
			end
		end
	end
	for _, button in { offers[1].button, offers[2].button, all } do
		local label = button.button.Content.Label :: TextLabel
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.new(1, -16, 1, 0)
		label.TextWrapped = true
		Kit.fit(label, Kit.textSize(TEXT.Body))
	end

	back.Parent = parent
	gui.Parent = parent
	local refs = {
		toast = toast,
		onClose = close.onPress,
		setOpen = function(on: boolean)
			if not on and Kit.holdsSelection(root) then
				game:GetService("GuiService").SelectedObject = nil
			end
			root.Visible = on
			sky.frame.Visible = on
		end,
		render = function(view: any?)
			if not view then
				return
			end
			shown = view
			kicker.Text = `시즌 {view.season.id} 배틀 패스`
			name.Text = view.season.name
			level.Text = `배틀 패스 레벨 <font color="#{COLOR.Win:ToHex()}">{view.level}</font>`
				.. (if view.level < Model.LEVELS then ` / {Model.LEVELS}` else " · 끝까지 올렸어요!")
			xp.Text = `{Kit.comma(view.inLevel)} / {Kit.comma(view.need)} XP`
			meter.set(view.inLevel / view.need)
			left.Text = Model.leftText(view)
			all.set(if view.waiting > 0 then `모두 받기 ({view.waiting})` else "모두 받기", if view.waiting > 0 then "Main" else "Off")
			renderOffers(view)
			track.render(view)
			preview.setSeason(view.season)
		end,
		reveal = track.reveal,
		animate = function(dt: number)
			preview.animate(dt)
			sky.animate(os.clock())
		end,
		loadPrices = function()
			for _, key in if shown then shown.season.products else {} do
				local product = Model.product(key)
				if product and product.id > 0 and not prices[key] and not asking[key] then
					asking[key] = true
					task.spawn(function()
						local ok, info = pcall(function()
							return (MarketplaceService :: any):GetProductInfoAsync(product.id, Enum.InfoType.GamePass)
						end)
						asking[key] = false
						if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
							prices[key] = info.PriceInRobux
							renderOffers(shown)
						end
					end)
				end
			end
		end,
		firstButton = function(): GuiObject
			return if all.button.Selectable then all.button else close.button
		end,
	}
	return refs
end

return View
