--!strict
-- The play window: one large card per way to play. A card takes the player to a free pad (Controllers.Travel).
-- Opened by the lobby bar. Closes by itself when a match begins.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent :: Instance
local Controllers = (UI.Parent :: Instance):WaitForChild("Controllers")
local Kit = require(UI:WaitForChild("Kit")) :: any
local Windows = require(UI:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local MapPicker = require(UI:WaitForChild("MapPicker")) :: any
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local Travel = Windows.load(Controllers, "Travel")
local Quests = Windows.load(UI, "Quests") -- only for the hint of new players

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local POLL = 0.1
local REFRESH = 0.5
local GAP = 14
local FIRST_QUEST = "starter_parry"
local FIRST_TEXT = "처음이라면 여기부터"
local BOT_COLOR = Color3.fromRGB(30, 160, 150)

type Card = {
	target: string, -- key of Travel.TARGETS
	name: string,
	desc: string,
	icon: string,
	color: Color3, -- the color of that zone in the lobby
	people: boolean?, -- shows how many people wait there
}

-- Rows from top to bottom. Duels against people get the larger cards. Names are the ones on the pads (PadInfo.label).
local ROWS: { { Card } } = {
	{
		{ target = "Duel1v1", name = "1대1", desc = "사람과 하는 결투", icon = "Duel", color = Color3.fromRGB(232, 190, 60), people = true },
		{ target = "Duel2v2", name = "2대2", desc = "두 명씩 팀 결투", icon = "Team", color = Color3.fromRGB(146, 98, 228), people = true },
	},
	{
		{ target = "Practice", name = "연습장", desc = "받아치기 배우기", icon = "Target", color = Color3.fromRGB(150, 214, 50) },
		{ target = "BotEasy", name = "봇 결투 · 쉬움", desc = "천천히 익히기", icon = "Bot", color = BOT_COLOR },
		{ target = "BotHard", name = "봇 결투 · 어려움", desc = "센 봇과 겨루기", icon = "Bot", color = BOT_COLOR },
	},
}

local Play = {}

-- Text of the last line of a card; "" hides it.
function Play.note(card: Card, waiting: number, isNew: boolean): string
	if card.people and waiting > 0 then
		return string.format("%d명 기다리는 중", waiting)
	end
	return if isNew and card.target == "Practice" then FIRST_TEXT else ""
end

local function newCard(parent: Instance, card: Card, order: number, count: number, onPick: (target: string) -> ())
	local button = Kit.make("TextButton", parent, {
		Name = card.target,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
		Size = UDim2.new(1 / count, -math.ceil(GAP * (count - 1) / count), 1, 0),
		BackgroundColor3 = COLOR.Card,
	})
	Kit.round(button, Kit.RADIUS.Panel)
	local line = Kit.stroke(button, card.color, 3)
	line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local mark = Kit.group(nil, "Selection")
	Kit.round(mark, Kit.RADIUS.Panel)
	Kit.stroke(mark, COLOR.Press, 5)
	button.SelectionImageObject = mark

	-- The picture is a filled square in the zone color at the left end.
	local picture = Kit.make("Frame", button, {
		Name = "Picture",
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = card.color,
	})
	Kit.round(picture, Kit.RADIUS.Card)
	local icon = Kit.icon(picture, card.icon, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
	})
	Kit.tint(icon, COLOR.Base)

	local texts = Kit.group(button, "Texts")
	Kit.list(texts, "Y", 4, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
	local function text(name: string, line: number, size: number, height: number): TextLabel
		local label = Kit.label(texts, name, size, {
			LayoutOrder = line,
			Size = UDim2.new(1, 0, 0, height),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Kit.fit(label, Kit.textSize(size))
		return label
	end
	local large = count == 2
	text("Name", 1, if large then TEXT.Title else TEXT.Strong, if large then 44 else 36).Text = card.name
	local desc = text("Desc", 2, if large then TEXT.Body else TEXT.Small, 28)
	desc.Text = card.desc
	desc.FontFace = Kit.FONT_SUB
	desc.TextColor3 = COLOR.Sub
	local note = text("Note", 3, TEXT.Small, 28)
	note.TextColor3 = COLOR.Coin
	note.Visible = false

	Kit.onLayout(button, function(class)
		local phone = class == "phone"
		local size = if large then (if phone then 104 else 136) else (if phone then 76 else 84)
		local side = if large then 24 else 16
		picture.Position = UDim2.new(0, side, 0.5, 0)
		picture.Size = UDim2.fromOffset(size, size)
		texts.Position = UDim2.fromOffset(side * 2 + size, 0)
		texts.Size = UDim2.new(1, -side * 2 - size - 12, 1, 0)
	end)
	local function paint()
		local state = button.GuiState
		button.BackgroundColor3 = if state == Enum.GuiState.Press
			then COLOR.Card:Lerp(card.color, 0.45)
			elseif state == Enum.GuiState.Hover then COLOR.Card:Lerp(card.color, 0.2)
			else COLOR.Card
	end
	button:GetPropertyChangedSignal("GuiState"):Connect(paint)
	button.Activated:Connect(function()
		onPick(card.target)
	end)
	return {
		button = button,
		set = function(newText: string)
			if note.Text ~= newText then
				note.Text = newText
				note.Visible = newText ~= ""
			end
		end,
	}
end

function Play.build(parent: Instance, onPick: (target: string) -> ())
	local back = Kit.newScreen("PlayShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Play", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "플레이")
	window.dim.Parent = back -- covers the notches too
	local frame = window.frame
	Kit.place(frame, {
		pc = { 0.5, 0.5, 0, 0, 1160, 690 },
		tablet = { 0.5, 0.5, 0, 0, 860, 520 },
		phone = { 0.5, 0.5, 0, 0, 742, 308 },
	})
	-- The gamepad selection stays inside the window.
	frame.SelectionGroup = true
	for _, side in { "Up", "Down", "Left", "Right" } do
		frame["SelectionBehavior" .. side] = Enum.SelectionBehavior.Stop
	end
	local header = window.title.Parent :: Frame
	local padding = Kit.pad(window.body, 24, 0)
	local cards: { [string]: any } = {}
	-- The map of the duel first, the ways to play below it.
	local maps = Kit.group(window.body, "MapRow")
	local mapTitle = Kit.label(maps, "Title", TEXT.Body, { TextXAlignment = Enum.TextXAlignment.Left })
	mapTitle.Text = "맵"
	local picker = MapPicker.build(maps)
	local ways = Kit.group(window.body, "Ways", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) })
	Kit.onLayout(maps, function()
		local height = Kit.touch(56)
		maps.Size = UDim2.new(1, 0, 0, height)
		mapTitle.Size = UDim2.new(0, 50, 1, 0)
		picker.Position = UDim2.fromOffset(50, 0)
		picker.Size = UDim2.new(1, -50, 1, 0)
		ways.Size = UDim2.new(1, 0, 1, -height - GAP)
	end)
	for i, row in ROWS do
		local line = Kit.group(ways, "Row" .. i, {
			Position = UDim2.new(0, 0, (i - 1) / #ROWS, if i > 1 then GAP / 2 else 0),
			Size = UDim2.new(1, 0, 1 / #ROWS, -GAP / 2),
		})
		Kit.list(line, "X", GAP, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
		for j, card in row do
			cards[card.target] = newCard(line, card, j, #row, onPick)
		end
	end
	Kit.onLayout(frame, function(class)
		local headerHeight = math.max(76, Kit.touch(56) + 4)
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		window.body.Position = UDim2.fromOffset(0, headerHeight)
		window.body.Size = UDim2.new(1, 0, 1, -headerHeight)
		padding.PaddingBottom = UDim.new(0, if class == "phone" then 14 else 24)
	end)
	back.Parent = parent
	gui.Parent = parent
	return {
		gui = gui,
		back = back,
		window = window,
		-- `waiting(target)`: people on the pads of that target.
		render = function(waiting: (target: string) -> number, isNew: boolean)
			for _, row in ROWS do
				for _, card in row do
					cards[card.target].set(Play.note(card, if card.people then waiting(card.target) else 0, isNew))
				end
			end
		end,
		button = function(target: string): GuiButton
			return cards[target].button
		end,
	}
end

-- ---------------------------------------------------------------- state

local started = false
local opened = false
local refs: any = nil

local function isNew(): boolean
	return Quests ~= nil and Quests.isUnfinished(FIRST_QUEST)
end

local function draw()
	refs.render(if Travel then Travel.waiting else function()
		return 0
	end, isNew())
end

function Play.isOpen(): boolean
	return opened
end

function Play.close()
	if opened then
		opened = false
		refs.window.setOpen(false)
	end
end

function Play.open()
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening("Play")
	opened = true
	draw()
	refs.window.setOpen(true)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = refs.button(if isNew() then "Practice" else "Duel1v1")
	end
	task.spawn(function()
		local drawnAt = os.clock()
		while opened do
			if Arena.current() then
				Play.close()
			elseif os.clock() - drawnAt >= REFRESH then
				drawnAt = os.clock()
				draw()
			end
			task.wait(POLL)
		end
	end)
end

function Play.start()
	if started then
		return
	end
	started = true
	refs = Play.build(Players.LocalPlayer:WaitForChild("PlayerGui"), function(target: string)
		Play.close()
		if Travel then
			Travel.go(target)
		end
	end)
	refs.window.onClose(Play.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Play.isOpen, Play.close)
	Windows.add("Play", Play.isOpen, Play.close)
end

return Play
