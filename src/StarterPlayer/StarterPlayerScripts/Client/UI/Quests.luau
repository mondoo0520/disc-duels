--!strict
-- Missions: the small list on the left edge of the lobby, and the window with all of them (Quests.Window).
-- The list shows what is still open and has a button that leads to the first one. A press on the list opens the window.
-- Finished missions are claimed by themselves, one by one; the server checks every claim.
-- Data: StringValue Quests under the player (JSON, contract 15.5; too long for an attribute). Texts: Shared.Defs.Quests.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LongValue = (require :: any)(Shared:WaitForChild("LongValue"))
local UI = script.Parent :: Instance
local Controllers = (UI.Parent :: Instance):WaitForChild("Controllers")
local Kit = require(UI:WaitForChild("Kit")) :: any
local Windows = require(UI:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local LoadingScreen = (require :: any)(ReplicatedFirst:WaitForChild("LoadingScreen"))
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local List = require(script:WaitForChild("List")) :: any
local Window = require(script:WaitForChild("Window")) :: any
-- Without them the missions still count and pay; only the "go" buttons do nothing.
local Shop = Windows.load(UI, "Shop")
local Travel = Windows.load(Controllers, "Travel")

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local POLL = 0.25
local CLAIM_GAP = 0.5 -- the server takes one request per 0.3 seconds
local RESEND = 3 -- a claim the server dropped (rate limit) goes out again
local TOAST_TIME = 3.5 -- the name of the mission and its coins, read right after the trip home
local TOAST_GAP = TOAST_TIME + 0.2
local TOAST_READ = 2 -- covered by a window earlier than this, it comes again
local TOAST_TOP = 90 -- below the offer to fill a pad with bots
local MAX_ROWS = 4
local COINS_WIDTH = 84
local COUNT_WIDTH = 58
local BUTTON_HEIGHT = 52
local CHAT_GAP = 12
local PANEL_TRANSPARENCY = 0.05 -- signs of the lobby stand right behind the list
-- Kit units. All four starter missions, so the rows agree with the count in the title. The phone has the window for the
-- rest: no button, two rows.
local LOOK = {
	pc = { rows = 4, button = true, padX = 16, padY = 14, gap = 10, header = 34, line = 28, bar = 20, meter = 8 },
	tablet = { rows = 4, button = true, padX = 16, padY = 14, gap = 10, header = 34, line = 28, bar = 20, meter = 8 },
	phone = { rows = 2, button = false, padX = 12, padY = 8, gap = 7, header = 34, line = 26, bar = 18, meter = 8 },
}

local Quests = {}

local function untilReset(): string
	return List.untilReset(Workspace:GetServerTimeNow())
end

-- ---------------------------------------------------------------- the small list

local function newRow(parent: Instance, index: number)
	local frame = Kit.group(parent, "Row" .. index, { Visible = false, LayoutOrder = index })
	local name = Kit.label(frame, "Name", TEXT.Small, { TextXAlignment = Enum.TextXAlignment.Left })
	Kit.fit(name, Kit.textSize(TEXT.Small))
	local reward = Kit.newCoins(frame, TEXT.Small)
	reward.frame.AnchorPoint = Vector2.new(1, 0.5)
	local bar = Kit.group(frame, "Bar", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) })
	local meter = Kit.newMeter(bar, "Meter", 8)
	meter.frame.AnchorPoint = Vector2.new(0, 0.5)
	meter.frame.Position = UDim2.fromScale(0, 0.5)
	local count = Kit.label(bar, "Count", TEXT.Small, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0, COUNT_WIDTH, 0, 24),
		TextColor3 = COLOR.Sub,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return {
		frame = frame,
		layout = function(look: any)
			frame.Size = UDim2.new(1, 0, 0, look.line + look.bar)
			name.Size = UDim2.new(1, -COINS_WIDTH, 0, look.line)
			reward.frame.Position = UDim2.new(1, 0, 0, look.line / 2)
			bar.Size = UDim2.new(1, 0, 0, look.bar)
			meter.frame.Size = UDim2.new(1, -COUNT_WIDTH, 0, look.meter)
		end,
		set = function(entry: any?)
			frame.Visible = entry ~= nil
			if entry then
				local done = List.isDone(entry)
				name.Text = entry.name
				name.TextColor3 = if done then COLOR.Sub else COLOR.Text
				count.Text = if done then "완료" else string.format("%d/%d", entry.progress, entry.goal)
				count.TextColor3 = if done then COLOR.Win else COLOR.Sub
				reward.frame.Visible = not done -- it is in the purse already
				reward.set("+" .. Kit.comma(entry.reward))
				meter.set(entry.progress / math.max(1, entry.goal))
			end
		end,
	}
end

-- Bottom edge of the open chat window and its input bar, in pixels. 0 before the chat exists.
local function chatBottom(): number
	local bottom = 0
	for _, class in { "ChatWindowConfiguration", "ChatInputBarConfiguration" } do
		local part = TextChatService:FindFirstChildOfClass(class) :: any
		if part and part.Enabled and part.AbsoluteSize.Y > 0 then
			bottom = math.max(bottom, part.AbsolutePosition.Y + part.AbsoluteSize.Y)
		end
	end
	return bottom
end

local function isChatOpen(): boolean
	local ok, active = pcall(function()
		return StarterGui:GetCore("ChatActive")
	end)
	return ok and active == true
end

-- The chat window keeps its pixel size while the kit scales, so the place below it is measured.
local function placePanel(refs: any, chatOpen: boolean)
	local y = refs.top
	if chatOpen and Kit.device() ~= "phone" then
		local scale = Kit.scale()
		local height = refs.gui.AbsoluteSize.Y / scale
		y = math.max(y, (chatBottom() - refs.gui.AbsolutePosition.Y) / scale + CHAT_GAP)
		y = math.max(0, math.min(y, height - refs.panel.Size.Y.Offset - CHAT_GAP))
	end
	local position = refs.panel.Position
	if math.abs(position.Y.Offset - y) >= 1 then
		refs.panel.Position = UDim2.new(position.X.Scale, position.X.Offset, 0, y)
	end
end

-- Starter missions until all are done, then the ones of today. What is open comes first; finished ones stay below it,
-- so the rows agree with the count in the title. A phone has rows only for the open ones.
function Quests.draw(refs: any, data: any)
	refs.data = data
	local look = (LOOK :: any)[Kit.device()]
	local summary = List.summary(data)
	refs.title.Text = summary.title
	refs.count.Text = string.format("%d/%d", summary.done, summary.total)
	refs.first = summary.open[1]
	refs.total = summary.total

	local used = look.padY * 2 + look.header
	local shown = table.clone(summary.open)
	if look.button and #shown > 0 then
		table.move(summary.finished, 1, #summary.finished, #shown + 1, shown)
	end
	for i, row in refs.rows do
		local entry = if i <= look.rows then shown[i] else nil
		row.set(entry)
		if entry then
			used += look.gap + look.line + look.bar
		end
	end
	local allDone = refs.first == nil
	refs.note.Visible = allDone
	if allDone then
		refs.note.Text = string.format("다 했어요! %s 뒤 새 미션", untilReset())
		used += look.gap + look.line
	end
	local hasButton = look.button and not allDone
	refs.go.button.Visible = hasButton
	if hasButton then
		refs.go.set(List.goText(refs.first.go))
		used += look.gap + Kit.touch(BUTTON_HEIGHT)
	end
	refs.panel.Size = UDim2.fromOffset(refs.panel.Size.X.Offset, used)
end

-- `onOpen`: the list was pressed. `onGo`: its button was pressed, with the target of the first open mission.
function Quests.build(parent: Instance, onOpen: () -> (), onGo: (go: string) -> ())
	local gui = Kit.newScreen("Quests", 7, Enum.ScreenInsets.CoreUISafeInsets)
	local panel = Kit.panel(gui, "Panel", { Visible = false, BackgroundTransparency = PANEL_TRANSPARENCY })
	local open = Kit.make("TextButton", panel, {
		Name = "Open",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Selectable = false, -- a gamepad has the button of the menu for the same window
		Size = UDim2.fromScale(1, 1),
	})
	open.Activated:Connect(onOpen)
	open:GetPropertyChangedSignal("GuiState"):Connect(function()
		local over = open.GuiState == Enum.GuiState.Hover or open.GuiState == Enum.GuiState.Press
		panel.BackgroundColor3 = if over then COLOR.Card else COLOR.Base
	end)

	-- Above the button that covers the panel; only the "go" button takes presses of its own.
	local content = Kit.group(panel, "Content", { ZIndex = 2 })
	local padding = Kit.pad(content, 16, 14)
	local list = Kit.list(content, "Y", 10, { VerticalAlignment = Enum.VerticalAlignment.Top })

	local header = Kit.group(content, "Header", { LayoutOrder = 0 })
	Kit.list(header, "X", 10, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
	local function headerLabel(name: string, order: number, size: number): TextLabel
		return Kit.label(header, name, size, {
			LayoutOrder = order,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		})
	end
	local title = headerLabel("Title", 1, TEXT.Body)
	local count = headerLabel("Count", 2, TEXT.Strong)
	count.TextColor3 = COLOR.Coin
	local space = Kit.group(header, "Space", { LayoutOrder = 3, Size = UDim2.fromScale(0, 1) })
	Kit.make("UIFlexItem", space, { FlexMode = Enum.UIFlexMode.Fill })
	local more = headerLabel("More", 4, TEXT.Small)
	more.Text = "전체 보기"
	more.FontFace = Kit.FONT_SUB
	more.TextColor3 = COLOR.Sub

	local rows = {}
	for i = 1, MAX_ROWS do
		rows[i] = newRow(content, i)
	end
	local note = Kit.label(content, "Note", TEXT.Small, {
		Visible = false,
		LayoutOrder = 10,
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.fit(note, Kit.textSize(TEXT.Small))
	local go = Kit.newButton(content, "Go", "", "Second")
	go.button.LayoutOrder = 11
	local toast = Kit.newToast(gui)
	local refs: any = {
		gui = gui,
		panel = panel,
		title = title,
		count = count,
		rows = rows,
		note = note,
		go = go,
		toast = toast,
		top = 0,
		total = 0,
	}
	go.onPress(function()
		if refs.first then
			onGo(refs.first.go)
		end
	end)

	Kit.place(panel, {
		pc = { 0, 0, 16, 412, 380, 200 },
		tablet = { 0, 0, 4, 4, 270, 150 },
		phone = { 0, 0, 4, 4, 222, 108 },
	})
	-- After Kit.place, so these win: the height follows the content, the top may move below the chat.
	Kit.onLayout(panel, function(class)
		local look = (LOOK :: any)[class]
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, look.padX), UDim.new(0, look.padX)
		padding.PaddingTop, padding.PaddingBottom = UDim.new(0, look.padY), UDim.new(0, look.padY)
		list.Padding = UDim.new(0, look.gap)
		header.Size = UDim2.new(1, 0, 0, look.header)
		note.Size = UDim2.new(1, 0, 0, look.line)
		go.button.Size = UDim2.new(1, 0, 0, Kit.touch(BUTTON_HEIGHT))
		for _, row in rows do
			row.layout(look)
		end
		refs.top = panel.Position.Y.Offset
		if refs.data then
			Quests.draw(refs, refs.data)
		end
	end)
	-- The kit puts toasts at the bottom; this one belongs to the top edge.
	Kit.onLayout(toast.frame, function()
		toast.frame.AnchorPoint = Vector2.new(0.5, 0)
		toast.frame.Position = UDim2.new(0.5, 0, 0, TOAST_TOP)
	end)
	gui.Parent = parent
	return refs
end

-- ---------------------------------------------------------------- state

local started = false
local opened = false
local window: any = nil
local shownReset = "" -- time text that is on screen
local current: any = nil -- List.Data, nil before it is loaded
local known: { [string]: boolean }? = nil -- claimed state last seen; nil before the first read
local sent: { [string]: number } = {} -- when each claim went out; cleared when the list changes
local toasts: { string } = {}
local nextClaim = 0
local nextToast = 0
local onScreen: string? = nil -- the toast that shows now, and since when
local onScreenAt = 0

local function isReady(): boolean
	return current ~= nil and Players.LocalPlayer:GetAttribute("DataReady") == true
end

local function drawWindow()
	if opened then
		shownReset = untilReset()
		window.render(if isReady() then current else nil, shownReset)
	end
end

local function onData(refs: any, raw: any)
	local data = List.parse(raw)
	current = data
	table.clear(sent)
	if not data then
		drawWindow()
		return
	end
	local before = known
	local after: { [string]: boolean } = {}
	for _, list in { data.starter, data.daily } do
		for _, entry in list do
			after[entry.id] = entry.claimed
			-- Only a change we saw: what was claimed before joining stays quiet.
			if entry.claimed and before and before[entry.id] == false then
				table.insert(toasts, string.format("미션 완료: %s · 코인 +%s", entry.name, Kit.comma(entry.reward)))
			end
		end
	end
	known = after
	Quests.draw(refs, data)
	drawWindow()
end

local function claimNext(data: any)
	local remote = Shared:WaitForChild("Remotes"):FindFirstChild("QuestRequest")
	if not remote or not remote:IsA("RemoteEvent") then
		return
	end
	for _, list in { data.starter, data.daily } do
		for _, entry in list do
			local at = sent[entry.id]
			if not entry.claimed and entry.progress >= entry.goal and (not at or os.clock() - at >= RESEND) then
				sent[entry.id] = os.clock()
				nextClaim = os.clock() + CLAIM_GAP
				remote:FireServer("Claim", entry.id)
				return
			end
		end
	end
end

-- The mission is on the player's list and not finished yet.
function Quests.isUnfinished(id: string): boolean
	if isReady() then
		for _, list in { current.starter, current.daily } do
			for _, entry in list do
				if entry.id == id then
					return not List.isDone(entry)
				end
			end
		end
	end
	return false
end

function Quests.isOpen(): boolean
	return opened
end

function Quests.close()
	if opened then
		opened = false
		window.window.setOpen(false)
	end
end

function Quests.open()
	if opened or not window or Arena.current() then
		return
	end
	Windows.opening("Quests")
	opened = true
	window.toTop()
	drawWindow()
	window.window.setOpen(true)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		window.focus()
	end
end

local function goTo(target: string)
	Quests.close()
	if target == "Shop" then
		if Shop then
			Shop.open()
		end
	elseif Travel then
		Travel.go(target)
	end
end

local function update(refs: any)
	local inLobby = Arena.current() == nil
	local data = current
	local ready = isReady()
	if refs.gui.Enabled ~= inLobby then
		refs.gui.Enabled = inLobby
	end
	local chatOpen = isChatOpen()
	local visible = inLobby
		and ready
		and refs.total > 0
		and not Windows.anyOpen() -- it would stick out behind the window
		and not (chatOpen and Kit.device() == "phone")
	if refs.panel.Visible ~= visible then
		refs.panel.Visible = visible
		refs.go.refresh()
	end
	if visible then
		if refs.first == nil then
			Quests.draw(refs, data) -- the time in the text runs
		end
		placePanel(refs, chatOpen)
	end
	if not inLobby then
		Quests.close()
		return -- claims and toasts wait for the lobby, where the coins are on screen
	end
	if opened and shownReset ~= untilReset() then
		drawWindow()
	end
	local now = os.clock()
	if ready and now >= nextClaim then
		claimNext(data)
	end
	-- A window or the screen of the trip home would hide it.
	local covered = Windows.anyOpen() or LoadingScreen.isShown()
	if covered and onScreen and now < nextToast then
		if now - onScreenAt < TOAST_READ then
			table.insert(toasts, 1, onScreen)
		end
		onScreen = nil
		nextToast = 0
		refs.toast.hide()
	end
	if #toasts > 0 and now >= nextToast and not covered then
		local text = table.remove(toasts, 1) :: string
		onScreen, onScreenAt = text, now
		nextToast = now + TOAST_GAP
		refs.toast.show(text, TOAST_TIME)
	end
end

function Quests.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local refs = Quests.build(playerGui, Quests.open, goTo)
	window = Window.build(playerGui, goTo)
	window.window.onClose(Quests.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Quests.isOpen, Quests.close)
	Windows.add("Quests", Quests.isOpen, Quests.close)
	-- Quests is a StringValue under the player: the JSON is longer than an attribute may be (LongValue).
	LongValue.observe(player, "Quests", function(text: string?)
		onData(refs, text)
	end)
	player:GetAttributeChangedSignal("DataReady"):Connect(drawWindow)
	while true do
		update(refs)
		task.wait(POLL)
	end
end

return Quests
