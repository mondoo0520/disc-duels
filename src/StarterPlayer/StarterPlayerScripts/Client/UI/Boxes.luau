--!strict
-- Box window: a skill box and a dance box. What can come out and how likely it is stands on each one all the time, so
-- it is also there before every purchase. Boxes come with levels; buying them is shown only where GrowthService allows it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Controllers = script.Parent.Parent:WaitForChild("Controllers")
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local Audio = require(Controllers:WaitForChild("Audio")) :: any
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local Growth = require(script.Parent:WaitForChild("Growth")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics"))

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local NAME = "Boxes"
local POLL = 0.1
local LOCK = 1.5 -- longest wait for an answer
local ROLL_STEPS, ROLL_GAP = 9, 0.07 -- names that run past before the result
local REASONS = {
	NotReady = "아직 불러오는 중이에요",
	NoBox = "상자가 없어요. 레벨이 오르면 하나씩 받아요",
	NotForSale = "여기서는 상자를 살 수 없어요",
	NotEnough = "코인이 모자라요",
}

local Boxes = {}

local player = Players.LocalPlayer
local started, opened = false, false
local refs: any = nil
local lockedUntil = 0
local rolling = 0
local shownItem: any = nil

local function newBox(parent: Instance, kind: string, index: number, onOpen: () -> (), onBuy: () -> ())
	local card = Kit.make("Frame", parent, { Name = kind, BackgroundColor3 = COLOR.Card })
	Kit.round(card, Kit.RADIUS.Card)
	local padding = Kit.pad(card, 18, 14)
	local head = Kit.group(card, "Head", { Size = UDim2.new(1, 0, 0, 44) })
	local icon = Kit.icon(head, "Box", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(40, 40),
	})
	Kit.tint(icon, if kind == "Skill" then COLOR.Press else COLOR.Coin)
	local name = Kit.label(head, "Name", TEXT.Strong, {
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -54, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	name.Text = Growth.DEFS.BOX_NAMES[kind]
	local count = Kit.label(head, "Count", TEXT.Strong, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local odds = Kit.group(card, "Odds")
	Kit.list(odds, "Y", 0, { VerticalAlignment = Enum.VerticalAlignment.Top })
	local rows = {}
	local pool = Growth.DEFS.pool(kind)
	for order, item in pool do
		local row = Kit.group(odds, item.id, { LayoutOrder = order })
		local what = Kit.label(row, "Name", TEXT.Small, {
			Size = UDim2.fromScale(0.75, 1),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		what.Text = item.name
		what.TextColor3 = Kit.RARITY[item.rarity].color
		local chance = Kit.label(row, "Chance", TEXT.Small, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		chance.Text = `{item.weight}%`
		rows[item.id] = { row = row, name = what, item = item }
	end
	local buttons = Kit.group(card, "Buttons", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) })
	local list = Kit.list(buttons, "X", 10)
	local open = Kit.newButton(buttons, "Open", "열기", "Off")
	open.button.LayoutOrder = 1
	local buy = Kit.newButton(buttons, "Buy", Kit.comma(Growth.DEFS.BOX_PRICE), "Second", "Coin")
	buy.button.LayoutOrder = 2
	local change = Kit.newButton(buttons, "Change", "바꿔 끼기", "Second")
	change.button.LayoutOrder = 3
	for _, button in { open, buy, change } do
		button.button.Size = UDim2.fromScale(0, 1)
		Kit.make("UIFlexItem", button.button, { FlexMode = Enum.UIFlexMode.Fill })
	end
	open.onPress(onOpen)
	buy.onPress(onBuy)
	change.onPress(function()
		Windows.go("Shop", kind)
	end)
	Kit.onLayout(card, function(class)
		local phone = class == "phone"
		local inside = UDim.new(0, if phone then 8 else 16)
		padding.PaddingTop, padding.PaddingBottom = inside, inside
		card.Position = UDim2.new((index - 1) * 0.5, (index - 1) * 7, 0, 0)
		card.Size = UDim2.new(0.5, -7, 1, 0)
		local height = Kit.touch(56)
		buttons.Size = UDim2.new(1, 0, 0, height)
		local top = if phone then 42 else 56
		odds.Position = UDim2.fromOffset(0, top)
		odds.Size = UDim2.new(1, 0, 1, -height - top - 6)
		-- Every outcome stays in sight: the rows share the room there is.
		for _, entry in rows do
			entry.row.Size = UDim2.fromScale(1, math.min(1 / #pool, 0.2))
		end
		list.Padding = UDim.new(0, if phone then 6 else 10)
	end)
	return { open = open, buy = buy, count = count, rows = rows }
end

-- What came out, over the whole window.
local function buildReveal(body: Instance, onEquip: () -> (), onClose: () -> ())
	local cover = Kit.make("Frame", body, {
		Name = "Reveal",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Base,
		Active = true,
		Visible = false,
		ZIndex = 10,
	})
	Kit.round(cover, Kit.RADIUS.Window)
	local holder = Kit.group(cover, "Picture", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.02),
		Size = UDim2.fromScale(0.6, 0.44),
		ZIndex = 11,
	})
	local name = Kit.label(cover, "Name", 48, {
		Position = UDim2.fromScale(0, 0.47),
		Size = UDim2.fromScale(1, 0.13),
		ZIndex = 11,
	})
	Kit.fit(name, 48)
	local note = Kit.label(cover, "Note", TEXT.Body, {
		Position = UDim2.fromScale(0.05, 0.61),
		Size = UDim2.fromScale(0.9, 0.12),
		FontFace = Kit.FONT_SUB,
		TextWrapped = true,
		ZIndex = 11,
	})
	Kit.fit(note, Kit.textSize(TEXT.Body))
	local buttons = Kit.group(cover, "Buttons", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		ZIndex = 11,
	})
	Kit.list(buttons, "X", 14)
	local equip = Kit.newButton(buttons, "Equip", "바로 끼기", "Main")
	equip.button.LayoutOrder = 1
	local close = Kit.newButton(buttons, "Done", "확인", "Second")
	close.button.LayoutOrder = 2
	equip.onPress(onEquip)
	close.onPress(onClose)
	Kit.onLayout(buttons, function()
		local height = Kit.touch(60)
		buttons.Size = UDim2.new(1, 0, 0, height)
		equip.button.Size = UDim2.fromOffset(230, height)
		close.button.Size = UDim2.fromOffset(180, height)
	end)
	local pictures: { [string]: any } = {}
	local function show(item: any)
		if not pictures[item.kind] then
			local make = if item.kind == "Skill" then Kit.newSkillPicture else Kit.newDancer
			pictures[item.kind] = make(holder)
		end
		for kind, picture in pictures do
			picture.frame.Visible = kind == item.kind
		end
		pictures[item.kind].set(item.look)
	end
	return {
		cover = cover,
		name = name,
		note = note,
		buttons = buttons,
		equip = equip,
		close = close,
		holder = holder,
		show = show,
	}
end

local function draw()
	if not opened then
		return
	end
	local view = Growth.read()
	local owned = Growth.owned()
	local free = os.clock() >= lockedUntil
	for kind, box in refs.boxes do
		local have = if view then view.boxes[kind] else 0
		box.count.Text = `{have}개`
		box.count.TextColor3 = if have > 0 then COLOR.Win else COLOR.Sub
		box.open.set("열기", if have > 0 and free then "Main" else "Off")
		box.buy.button.Visible = view ~= nil and view.sell
		for id, entry in box.rows do
			entry.name.Text = if owned[id] then `{entry.item.name} ✓` else entry.item.name
		end
	end
end

local function ask(action: string, kind: string)
	if os.clock() >= lockedUntil then
		lockedUntil = os.clock() + LOCK
		Growth.send(action, kind)
		draw()
		task.delay(LOCK + 0.05, draw)
	end
end

local function hideReveal()
	rolling += 1
	refs.reveal.cover.Visible = false
	shownItem = nil
end

local function reveal(result: any)
	local item = Cosmetics.get(result.kind, result.id)
	local parts = refs.reveal
	rolling += 1
	local mine = rolling
	shownItem = item
	parts.cover.Visible = true
	parts.buttons.Visible = false
	parts.holder.Visible = false
	parts.note.Text = ""
	local pool = Growth.DEFS.pool(result.kind)
	for step = 1, ROLL_STEPS do
		local passing = pool[(step - 1) % #pool + 1]
		parts.name.Text = passing.name
		parts.name.TextColor3 = Kit.RARITY[passing.rarity].color
		task.wait(ROLL_GAP + step * 0.006)
		if rolling ~= mine then
			return
		end
	end
	local rarity = Kit.RARITY[item.rarity]
	parts.holder.Visible = true
	parts.show(item)
	parts.name.Text = item.name
	parts.name.TextColor3 = rarity.color
	parts.note.Text = if result.duplicate
		then `{rarity.name} · 이미 있어서 코인 {result.coins or 0}개로 바꿨어요`
		else `{rarity.name} · {item.look.text or "이기면 이 춤을 춰요"}`
	parts.buttons.Visible = true
	Kit.popIn(parts.name)
	Audio.play("Parry", nil, 1.25, 0.6)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = parts.equip.button
	end
end

local function onResult(result: any)
	if type(result) ~= "table" or result.action == "Rebirth" then
		return
	end
	lockedUntil = 0
	if not opened then
		return
	end
	draw()
	if not result.ok then
		local text = (REASONS :: any)[result.reason]
		if text then
			refs.toast.show(text)
		end
	elseif result.action == "Open" then
		reveal(result)
	else
		refs.toast.show("상자를 샀어요")
	end
end

function Boxes.isOpen(): boolean
	return opened
end

function Boxes.close()
	if opened then
		opened = false
		hideReveal()
		refs.window.setOpen(false)
		refs.toast.hide()
	end
end

function Boxes.open()
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening(NAME)
	opened = true
	lockedUntil = 0
	refs.window.setOpen(true)
	draw()
	task.spawn(function()
		while opened do
			if Arena.current() then
				Boxes.close()
			end
			task.wait(POLL)
		end
	end)
end

function Boxes.start()
	if started then
		return
	end
	started = true
	local remotes = Shared:WaitForChild("Remotes")
	local shopRequest = remotes:WaitForChild("ShopRequest") :: RemoteEvent
	local growthResult = remotes:WaitForChild("GrowthResult") :: RemoteEvent
	local parent = player:WaitForChild("PlayerGui")
	local back = Kit.newScreen("BoxesShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Boxes", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "상자")
	window.dim.Parent = back
	window.frame.SelectionGroup = true
	Kit.place(window.frame, {
		pc = { 0.5, 0.5, 0, 0, 1040, 620 },
		tablet = { 0.5, 0.5, 0, 0, 740, 470 },
		phone = { 0.5, 0.5, 0, 0, 742, 308 },
	})
	local free = Kit.label(window.right, "Free", TEXT.Small, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
	})
	free.Text = "레벨이 오를 때마다 하나씩 받아요"
	local inner = Kit.group(window.body, "Inner")
	local padding = Kit.pad(inner, 20, 20)
	Kit.onLayout(inner, function(class)
		local side = UDim.new(0, if class == "phone" then 12 else 20)
		padding.PaddingLeft, padding.PaddingRight = side, side
		padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 2), side
	end)
	local boxes = {}
	for index, kind in Growth.DEFS.BOX_KINDS do
		boxes[kind] = newBox(inner, kind, index, function()
			ask("Open", kind)
		end, function()
			ask("Buy", kind)
		end)
	end
	local revealParts = buildReveal(window.body, function()
		if shownItem then
			shopRequest:FireServer("Equip", shownItem.kind, shownItem.id)
			refs.toast.show(`{shownItem.name} 꼈어요`)
		end
		hideReveal()
	end, hideReveal)
	local toast = Kit.newToast(gui)
	toast.frame.ZIndex = 20
	back.Parent = parent
	gui.Parent = parent
	refs = { window = window, boxes = boxes, reveal = revealParts, toast = toast }
	window.onClose(Boxes.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Boxes.isOpen, Boxes.close)
	Windows.add(NAME, Boxes.isOpen, Boxes.close, Boxes.open)
	Growth.observe(draw)
	growthResult.OnClientEvent:Connect(onResult)
end

return Boxes
