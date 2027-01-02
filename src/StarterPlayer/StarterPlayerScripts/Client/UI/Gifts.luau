--!strict
-- Gift window, opened from the bundle window: pick somebody in this server on the left, a present on the right (contract 26.8).
-- What was paid for but did not reach anybody waits at the top of the right side, to send or to keep.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Parent:WaitForChild("Controllers")
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local Growth = require(script.Parent:WaitForChild("Growth")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local NAME = "Gifts"
local POLL = 0.1
local GAP = 1.05 -- the server takes one request per second
local REASONS = {
	NotReady = "아직 준비 중이에요",
	Gone = "그 사람이 서버에서 나갔어요",
	Has = "그 사람은 이미 가지고 있어요",
	Country = "그 사람이나 내 나라에서는 선물할 수 없어요",
	Price = "가격이 다른 나라라 선물할 수 없어요",
	Unknown = "찾을 수 없는 선물이에요",
	NotForSale = "지금은 살 수 없어요",
}

local Gifts = {}

local me = Players.LocalPlayer
local started, opened = false, false
local refs: any = nil
local chosen: Player? = nil
local sentAt = -math.huge
local locker: { any } = {}
local people: { [Player]: any } = {}

local function products(): { any }
	local out = {}
	for _, product in Growth.PRODUCTS.list("Product") do
		if product.gift and Growth.isOffered(product) then
			table.insert(out, product)
		end
	end
	return out
end

-- Whether the bundle window shows the way here.
function Gifts.isOffered(): boolean
	return #locker > 0 or #products() > 0
end

local function request(...: any)
	local now = os.clock()
	if now - sentAt >= GAP then
		sentAt = now
		;(ReplicatedStorage.Shared.Remotes:WaitForChild("GiftRequest") :: RemoteEvent):FireServer(...)
	end
end

local function needPerson(): Player?
	if not chosen or chosen.Parent ~= Players then
		refs.toast.show("먼저 왼쪽에서 받을 사람을 골라 주세요")
		return nil
	end
	return chosen
end

local function newScroll(parent: Instance, name: string)
	local scroll = Kit.make("ScrollingFrame", parent, {
		Name = name,
		BackgroundTransparency = 1,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = COLOR.Sub,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Selectable = false,
	})
	Kit.list(scroll, "Y", 8, { VerticalAlignment = Enum.VerticalAlignment.Top, HorizontalAlignment = Enum.HorizontalAlignment.Left })
	return scroll
end

local function drawPeople()
	local count = 0
	for player, row in people do
		if player.Parent ~= Players then
			row.button:Destroy()
			people[player] = nil
		end
	end
	for _, player in Players:GetPlayers() do
		if player ~= me then
			count += 1
			if not people[player] then
				local button = Kit.newButton(refs.people, "Person", player.DisplayName, "Second")
				button.button.Size = UDim2.new(1, -12, 0, Kit.touch(56))
				button.button.Content.Label.TextTruncate = Enum.TextTruncate.AtEnd
				button.onPress(function()
					chosen = player
					drawPeople()
				end)
				people[player] = button
			end
			people[player].set(player.DisplayName, if chosen == player then "Main" else "Second")
		end
	end
	refs.nobody.Visible = count == 0
end

local function newRow(parent: Instance, name: string, note: string, order: number): Frame
	local row = Kit.make("Frame", parent, { Name = "Row", LayoutOrder = order, BackgroundColor3 = COLOR.Card })
	Kit.round(row, Kit.RADIUS.Card)
	Kit.pad(row, 14, 6)
	local label = Kit.label(row, "Name", TEXT.Body, { Size = UDim2.new(1, -250, 0.55, 0), TextXAlignment = Enum.TextXAlignment.Left })
	Kit.fit(label, Kit.textSize(TEXT.Body))
	label.Text = name
	local small = Kit.label(row, "Note", TEXT.Small, {
		Position = UDim2.fromScale(0, 0.55),
		Size = UDim2.new(1, -250, 0.45, 0),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.fit(small, Kit.textSize(TEXT.Small))
	small.Text = note
	Kit.onLayout(row, function()
		row.Size = UDim2.new(1, -12, 0, Kit.touch(56) + 14)
	end)
	return row
end

local function rowButton(row: Instance, text: string, style: string, right: number, width: number, fn: () -> ())
	local button = Kit.newButton(row, "Act", text, style)
	button.button.AnchorPoint = Vector2.new(1, 0.5)
	button.button.Position = UDim2.new(1, -right, 0.5, 0)
	button.button.Size = UDim2.new(0, width, 1, 0)
	button.onPress(fn)
	return button
end

local lockerRows: { Instance } = {}

local function drawLocker()
	for _, row in lockerRows do
		row:Destroy()
	end
	table.clear(lockerRows)
	for index, entry in locker do
		local product = Growth.PRODUCTS.get(entry.key)
		local content = product and Growth.PRODUCTS.get(product.gift)
		if content then
			local row = newRow(refs.list, content.name, "보관함 · 아직 아무도 안 받았어요", index - 1000)
			rowButton(row, "보내기", "Main", 0, 116, function()
				local target = needPerson()
				if target then
					request("Give", target.UserId, entry.id)
				end
			end)
			rowButton(row, "내가 쓰기", "Second", 122, 124, function()
				request("Use", entry.id)
			end)
			table.insert(lockerRows, row)
		end
	end
end

function Gifts.isOpen(): boolean
	return opened
end

function Gifts.close()
	if opened then
		opened = false
		refs.window.setOpen(false)
	end
end

function Gifts.open()
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening(NAME)
	opened = true
	refs.window.setOpen(true)
	drawPeople()
	for _, entry in refs.products do
		Growth.price(entry.product, function()
			entry.button.set(Growth.priceText(entry.product))
		end)
	end
	task.spawn(function()
		while opened do
			if Arena.current() then
				Gifts.close()
			end
			task.wait(POLL)
		end
	end)
end

local function onResult(result: any)
	if type(result) ~= "table" then
		return
	end
	local product = Growth.PRODUCTS.get(result.key)
	local content = if product and product.gift then Growth.PRODUCTS.get(product.gift) else product
	local what = if content then content.name else "선물"
	local text: string? = nil
	if not result.ok then
		text = (REASONS :: any)[result.reason]
	elseif result.action == "Received" then
		text = `{result.from} 님이 {what} 선물을 줬어요!`
	elseif result.action == "Sent" or result.action == "Give" then
		text = `{result.to} 님에게 {what} 선물을 줬어요`
	elseif result.action == "Kept" then
		text = `{what}: 선물 보관함에 넣었어요`
	elseif result.action == "Use" then
		text = `{what} 받았어요`
	end
	-- During a fight the screen stays clear; the gift is there anyway.
	if text and not Arena.current() then
		refs.toast.show(text, 4)
	end
end

function Gifts.start()
	if started then
		return
	end
	started = true
	local parent = me:WaitForChild("PlayerGui")
	local back = Kit.newScreen("GiftsShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Gifts", 31, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "선물하기")
	window.dim.Parent = back
	window.frame.SelectionGroup = true
	Kit.place(window.frame, {
		pc = { 0.5, 0.5, 0, 0, 1100, 680 },
		tablet = { 0.5, 0.5, 0, 0, 800, 520 },
		phone = { 0.5, 0.5, 0, 0, 742, 308 },
	})
	local inner = Kit.group(window.body, "Inner")
	Kit.pad(inner, 20, 12)
	local left = newScroll(inner, "People")
	left.Size = UDim2.new(0.34, -8, 1, 0)
	local nobody = Kit.label(inner, "Nobody", TEXT.Body, {
		Size = UDim2.new(0.34, -8, 0, 90),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextWrapped = true,
		Visible = false,
	})
	nobody.Text = "지금 서버에\n다른 사람이 없어요"
	local right = newScroll(inner, "Presents")
	right.Position = UDim2.fromScale(0.34, 0)
	right.Size = UDim2.fromScale(0.66, 1)
	local entries = {}
	for index, product in products() do
		local content = Growth.PRODUCTS.get(product.gift)
		local row = newRow(right, content.name, product.note, index)
		local button = rowButton(row, Growth.priceText(product), "Buy", 0, 200, function()
			local target = needPerson()
			if target then
				request("Send", target.UserId, product.key)
			end
		end)
		table.insert(entries, { product = product, button = button })
	end
	local toast = Kit.newToast(gui)
	toast.frame.ZIndex = 20
	back.Parent = parent
	gui.Parent = parent
	refs = { window = window, people = left, nobody = nobody, list = right, products = entries, toast = toast }
	window.onClose(Gifts.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Gifts.isOpen, Gifts.close)
	Windows.add(NAME, Gifts.isOpen, Gifts.close, Gifts.open)
	Growth.observeLocker(function(list)
		locker = list
		drawLocker()
	end)
	local function changed()
		if opened then
			task.defer(drawPeople)
		end
	end
	Players.PlayerAdded:Connect(changed)
	Players.PlayerRemoving:Connect(changed)
	;(ReplicatedStorage.Shared:WaitForChild("Remotes"):WaitForChild("GiftResult") :: RemoteEvent).OnClientEvent:Connect(onResult)
end

return Gifts
