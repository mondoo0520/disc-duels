--!strict
-- Lobby HUD: level and coins at the top, the menu at the bottom (LobbyHud.Dock), the waiting strip of a duel pad
-- and the offer to fill it with bots.
-- Hidden during a match: nothing that leads to the shop is on the fight screen.
-- Level and coins only follow the player attributes, so they come alive when the data part writes them.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local PadInfo = require(script.Parent:WaitForChild("PadSigns"):WaitForChild("PadInfo")) :: any
local MapPicker = require(script.Parent:WaitForChild("MapPicker")) :: any
local Dock = require(script:WaitForChild("Dock")) :: any
local Windows = require(script:WaitForChild("Windows")) :: any
-- The windows are extras: when one does not load, the rest of the lobby still works.
local Play = Windows.load(script.Parent, "Play")
local Quests = Windows.load(script.Parent, "Quests")
local Shop = Windows.load(script.Parent, "Shop")
local Passes = Windows.load(script.Parent, "Passes")
local Settings = Windows.load(script.Parent, "Settings")
local BattlePass = Windows.load(script.Parent, "BattlePass")
local PassTile = if BattlePass then Windows.load(script.Parent:WaitForChild("BattlePass"), "Tile") else nil
local GrowthSide = Windows.load(script.Parent:WaitForChild("Growth"), "Side")
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any
local UiKeys = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("UiKeys")) :: any
local Camera = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Camera")) :: any
local LoadingScreen = (require :: any)(ReplicatedFirst:WaitForChild("LoadingScreen"))

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local POLL = 0.1
local REQUEST_GAP = 0.5 -- the server takes one request per half second
local FILL_WAIT = 2 -- the offer comes back when the server did not answer
local FILL_TEXT = "봇 부르는 중 · "
local ROW = 46 -- height of the top row, raised to 44 px on touch screens
local GAP = 10
local QUEUE_WIDTH = 520
local CANCEL_WIDTH = 116
local STRIP_TRANSPARENCY = 0.05 -- signs and boards right behind a strip would mix with its text
local QUEST_RIGHT: { [string]: number } = { tablet = 376, phone = 364 } -- kit units; the mission list shares the row there
local OFFLINE_AFTER = 10 -- seconds without loaded data before the player is told
local COIN_POP = 1.15 -- small enough to stay inside the purse, so the row does not move
local FILL_KEY = Enum.KeyCode.DPadUp
local LEAVE_KEY = Enum.KeyCode.DPadDown
local LOCK_TEXT, UNLOCK_TEXT = "Shift  카메라 고정", "Shift  고정 풀기"

export type View = {
	visible: boolean,
	queue: string, -- "" hides the strip
	start: string, -- seconds before a duel in the middle of the screen, "" hides them
	startNote: string,
	ask: boolean,
	dock: boolean,
	maps: boolean, -- choosing the map, while a duel pad waits or counts down
}

local LobbyHud = {}

-- ---------------------------------------------------------------- building

local function buildStats(gui: Instance)
	local left = Kit.group(gui, "Stats", {
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, GAP, 0.5, 0),
	})
	Kit.list(left, "X", GAP, { HorizontalAlignment = Enum.HorizontalAlignment.Left })

	local level = Kit.panel(left, "Level", { LayoutOrder = 1, BackgroundTransparency = STRIP_TRANSPARENCY })
	Kit.pad(level, 16)
	Kit.list(level, "X", 10)
	local levelLabel = Kit.label(level, "Label", TEXT.Body, {
		LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
	})
	local meter = Kit.newMeter(level, "Xp", 16)
	meter.frame.LayoutOrder = 2
	meter.frame.Size = UDim2.fromOffset(0, 16)
	Kit.make("UIFlexItem", meter.frame, { FlexMode = Enum.UIFlexMode.Fill })

	local purse = Kit.panel(left, "Purse", {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = STRIP_TRANSPARENCY,
	})
	Kit.pad(purse, 16)
	Kit.list(purse, "X", 0)
	local least = Kit.make("UISizeConstraint", purse, {})
	local coins = Kit.newCoins(purse, TEXT.Body)
	local coinPop = Kit.make("UIScale", coins.frame, { Name = "Pop" })

	-- Loading failed: this visit is not saved, and the player should know.
	local offline = Kit.label(left, "Offline", TEXT.Small, {
		LayoutOrder = 3,
		Visible = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.edge(offline)

	Kit.onLayout(left, function(class)
		local row = Kit.touch(ROW)
		left.Size = UDim2.fromOffset(0, row)
		level.Size = UDim2.fromOffset(if class == "phone" then 156 else 196, row)
		purse.Size = UDim2.fromOffset(0, row)
		least.MinSize = Vector2.new(if class == "phone" then 130 else 150, 0)
		offline.Text = if class == "phone" then "저장 연결\n안 됨" else "저장 연결 안 됨"
	end)
	return { frame = left, level = levelLabel, meter = meter, coins = coins, coinPop = coinPop, offline = offline }
end

local function buildQueue(gui: Instance)
	local strip = Kit.panel(gui, "Queue", {
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = STRIP_TRANSPARENCY,
	})
	local label = Kit.label(strip, "Label", TEXT.Body, {
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -CANCEL_WIDTH - 26, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true, -- two smaller lines where the top bar leaves little room
	})
	Kit.fit(label, Kit.textSize(TEXT.Body))
	local cancel = Kit.newButton(strip, "Cancel", "취소", "Second")
	cancel.button.AnchorPoint = Vector2.new(1, 0)
	cancel.button.Position = UDim2.fromScale(1, 0)
	cancel.button.Size = UDim2.new(0, CANCEL_WIDTH, 1, 0)
	return { frame = strip, label = label, cancel = cancel }
end

-- The last seconds before a duel, big and in the middle of the screen. Without a panel, so my character stays in view.
local function buildStart(gui: Instance)
	local group = Kit.group(gui, "Start", { Visible = false })
	Kit.place(group, {
		pc = { 0.5, 0.5, 0, 0, 560, 330 },
		tablet = { 0.5, 0.5, 0, 0, 420, 250 },
		phone = { 0.5, 0.5, 0, -34, 340, 206 }, -- clear of the map strip
	})
	local function line(name: string, textSize: number, y: number, height: number): TextLabel
		local label = Kit.label(group, name, textSize, {
			Position = UDim2.fromScale(0, y),
			Size = UDim2.fromScale(1, height),
		})
		Kit.edge(label)
		Kit.fit(label, Kit.textSize(textSize))
		return label
	end
	local title = line("Title", TEXT.Title, 0, 0.14)
	title.Text = "게임 시작까지"
	local number = line("Number", 160, 0.14, 0.46)
	local note = line("Note", TEXT.Strong, 0.61, 0.12)
	local cancel = Kit.newButton(group, "Cancel", "취소", "Second")
	cancel.button.AnchorPoint = Vector2.new(0.5, 1)
	cancel.button.Position = UDim2.fromScale(0.5, 1)
	Kit.onLayout(group, function()
		cancel.button.Size = UDim2.fromOffset(CANCEL_WIDTH + 30, Kit.touch(ROW))
	end)
	return { frame = group, title = title, number = number, note = note, cancel = cancel }
end

local function buildAsk(gui: ScreenGui)
	local strip = Kit.panel(gui, "BotOffer", { Visible = false, BackgroundTransparency = STRIP_TRANSPARENCY })
	Kit.place(strip, {
		pc = { 0.5, 0, 0, 6, 700, 68 },
		tablet = { 0.5, 0, 0, 6, 525, 56 },
		phone = { 0.5, 0, 0, 2, 390, 50 },
	})
	-- After Kit.place, so this wins: centered, or beside the mission list when the screen is narrow.
	local function placeAsk()
		local least = (QUEST_RIGHT[Kit.device()] or 0) + strip.Size.X.Offset / 2
		local middle = gui.AbsoluteSize.X / Kit.scale() / 2
		strip.Position = UDim2.fromOffset(math.max(middle, least), strip.Position.Y.Offset)
	end
	Kit.onLayout(strip, placeAsk)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeAsk)
	Kit.pad(strip, 16)
	Kit.list(strip, "X", 10)
	local label = Kit.label(strip, "Label", TEXT.Body, {
		LayoutOrder = 1,
		Size = UDim2.fromScale(0, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	label.Text = "봇으로 채울까?"
	Kit.make("UIFlexItem", label, { FlexMode = Enum.UIFlexMode.Fill })
	local fill = Kit.newButton(strip, "Fill", "", "Main")
	fill.button.LayoutOrder = 2
	local wait = Kit.newButton(strip, "KeepWaiting", "더 기다리기", "Second")
	wait.button.LayoutOrder = 3
	Kit.onLayout(strip, function()
		fill.button.Size = UDim2.fromOffset(180, Kit.touch(56))
		wait.button.Size = UDim2.fromOffset(184, Kit.touch(56))
	end)
	return { frame = strip, fill = fill, wait = wait }
end

-- The map of the coming duel, above the menu while I stand on a pad.
local function buildMaps(gui: Instance): Frame
	local strip = Kit.panel(gui, "MapStrip", { Visible = false, BackgroundTransparency = STRIP_TRANSPARENCY })
	Kit.make("UIStroke", strip, { Color = COLOR.Line, Thickness = 2 })
	Kit.pad(strip, 10, 8)
	MapPicker.build(strip)
	Kit.onLayout(strip, function(class)
		strip.AnchorPoint = Vector2.new(0.5, 1)
		strip.Position = UDim2.new(0.5, 0, 1, -Dock.top(class))
		strip.Size = UDim2.fromOffset(if class == "phone" then 640 else 760, Kit.touch(52) + 16)
	end)
	return strip
end

-- Mouse only: how to lock the view in the lobby. In the corner, on the level of the menu.
local function buildLockHint(gui: Instance): TextLabel
	local label = Kit.label(gui, "LockHint", TEXT.Small, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(260, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
	})
	Kit.edge(label)
	return label
end

-- The strip sits on the middle of the screen when it can, else between the coins and the right edge.
local function placeQueue(refs: any)
	local gui, scale = refs.top, Kit.scale()
	local origin = gui.AbsolutePosition.X
	local stats = refs.stats.frame
	local low = stats.AbsolutePosition.X + stats.AbsoluteSize.X - origin + GAP * scale
	local high = gui.AbsoluteSize.X - GAP * scale
	local width = math.min(QUEUE_WIDTH * scale, high - low)
	if width <= 0 then
		return
	end
	local camera = Workspace.CurrentCamera
	local middle = (if camera then camera.ViewportSize.X else gui.AbsoluteSize.X) / 2 - origin
	local center = math.max(low + width / 2, math.min(middle, high - width / 2))
	refs.queue.frame.Position = UDim2.new(0, center / scale, 0.5, 0)
	refs.queue.frame.Size = UDim2.fromOffset(width / scale, Kit.touch(ROW))
end

function LobbyHud.build(parent: Instance)
	-- The row shares the top bar with the Roblox buttons. Its height and free width differ per device.
	local top = Kit.newScreen("LobbyTop", 8, Enum.ScreenInsets.TopbarSafeInsets)
	local below = Kit.newScreen("LobbyBelow", 8, Enum.ScreenInsets.CoreUISafeInsets)
	local menu = Kit.newScreen("LobbyMenu", 8, Enum.ScreenInsets.CoreUISafeInsets)
	local center = Kit.newScreen("LobbyStart", 9)
	local stats = buildStats(top)
	local refs = {
		top = top,
		below = below,
		menu = menu,
		center = center,
		stats = stats,
		queue = buildQueue(top),
		start = buildStart(center),
		ask = buildAsk(below),
		dock = Dock.build(menu),
		lockHint = buildLockHint(menu),
		maps = buildMaps(menu),
	}
	local function fit()
		placeQueue(refs)
	end
	Kit.onLayout(refs.queue.frame, fit)
	for _, object in { top, stats.frame } do
		object:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		object:GetPropertyChangedSignal("AbsolutePosition"):Connect(fit)
	end
	LobbyHud.drawKeys(refs, UserInputService.PreferredInput)
	top.Parent = parent
	below.Parent = parent
	menu.Parent = parent
	center.Parent = parent
	fit()
	return refs
end

-- ---------------------------------------------------------------- drawing

function LobbyHud.drawStats(refs: any, coins: number, level: number, xp: number, toNext: number)
	refs.stats.coins.set(Kit.comma(coins))
	refs.stats.level.Text = "레벨 " .. level
	refs.stats.meter.set(xp / math.max(1, toNext))
end

function LobbyHud.popCoins(refs: any)
	refs.stats.coinPop.Scale = COIN_POP
	TweenService:Create(refs.stats.coinPop, Kit.POP, { Scale = 1 }):Play()
end

-- A gamepad has no pointer in the lobby, so both answers also have a key.
function LobbyHud.drawKeys(refs: any, input: Enum.PreferredInput)
	local pad = input == Enum.PreferredInput.Gamepad
	for _, group in { refs.queue, refs.start } do
		group.cancel.set(if pad then "취소 (↓)" else "취소")
	end
	refs.ask.fill.set(if pad then "봇과 하기 (↑)" else "봇과 하기")
end

function LobbyHud.draw(refs: any, view: View)
	local queue, ask = view.queue ~= "", view.ask
	if refs.maps.Visible ~= view.maps then
		refs.maps.Visible = view.maps
	end
	refs.top.Enabled = view.visible
	refs.below.Enabled = view.visible
	refs.center.Enabled = view.visible
	if refs.menu.Enabled ~= view.dock then
		if not view.dock and Kit.holdsSelection(refs.menu) then
			GuiService.SelectedObject = nil
		end
		refs.menu.Enabled = view.dock
		refs.dock.refresh()
		if refs.side then
			refs.side.refresh()
		end
	end
	if queue and refs.queue.label.Text ~= view.queue then
		refs.queue.label.Text = view.queue
	end
	if refs.queue.frame.Visible ~= queue then
		refs.queue.frame.Visible = queue
	end
	local starts = view.start ~= ""
	if starts and refs.start.number.Text ~= view.start then
		refs.start.number.Text = view.start
		refs.start.title.Visible = tonumber(view.start) ~= nil
		Kit.popIn(refs.start.number)
	end
	if starts and refs.start.note.Text ~= view.startNote then
		refs.start.note.Text = view.startNote
	end
	if refs.start.frame.Visible ~= starts then
		refs.start.frame.Visible = starts
	end
	if refs.ask.frame.Visible ~= ask then
		refs.ask.frame.Visible = ask
		if ask then
			Kit.popIn(refs.ask.frame)
		end
	end
end

-- Seconds until the duel of this pad, for the middle of the screen. "" while it does not start.
function LobbyHud.startText(pad: Instance): string
	if PadInfo.state(pad) ~= "Starting" then
		return ""
	end
	local seconds = PadInfo.seconds(pad)
	return if seconds and seconds > 0 then tostring(seconds) else "시작!"
end

-- Text of the waiting strip, or "" when the pad is not collecting people.
-- The number comes early: a narrow strip cuts the end off.
function LobbyHud.queueText(pad: Instance, waited: number): string
	local state, label = PadInfo.state(pad), PadInfo.label(pad)
	if state == "Waiting" then
		local people, slots = PadInfo.people(pad)
		local mode = if slots > 2 then string.format("%s %d/%d", label, people, slots) else label
		local seconds = math.floor(waited)
		return string.format("상대 찾는 중 %d:%02d · %s", seconds // 60, seconds % 60, mode)
	elseif state == "Busy" then
		return "자리 나는 중 · " .. label
	end
	return ""
end

-- ---------------------------------------------------------------- state

local started = false
local view: View = { visible = true, queue = "", start = "", startNote = "", ask = false, dock = true, maps = false }
local currentPad: Instance? = nil
local steppedAt = 0
local left = false -- pressed cancel: stay quiet until the character steps off
local askMutedUntil = 0
local filled = false -- muted because bots are on their way, not because the player rather waits
local lastRequest = -math.huge
local startedAt = 0
local lastCoins: number? = nil
local coinsGained = false -- shown at the next moment the row can be seen

local function request(action: string): boolean
	local pad = currentPad
	local now = os.clock()
	if not pad or now - lastRequest < REQUEST_GAP then
		return false
	end
	local remote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):FindFirstChild("PadRequest")
	if not remote or not remote:IsA("RemoteEvent") then
		return false
	end
	lastRequest = now
	remote:FireServer(pad.Name, action)
	return true
end

local function update(refs: any)
	local now = os.clock()
	view.visible = Arena.current() == nil
	local pad = if view.visible then PadInfo.standing(Arena.localRoot()) else nil
	if pad ~= currentPad then
		currentPad = pad
		steppedAt = now
		left = false
		askMutedUntil = 0
		filled = false
	end
	if pad and not left then
		local filling = PadInfo.state(pad) == "Waiting" and now < askMutedUntil and filled
		view.queue = if filling then FILL_TEXT .. PadInfo.label(pad) else LobbyHud.queueText(pad, now - steppedAt)
		view.start, view.startNote = LobbyHud.startText(pad), PadInfo.label(pad)
		view.ask = PadInfo.state(pad) == "Waiting" and pad:GetAttribute("OfferBots") == true and now >= askMutedUntil
	else
		view.queue = ""
		view.start = ""
		view.ask = false
	end
	view.dock = view.visible and not Windows.anyOpen()
	view.maps = (view.queue ~= "" or view.start ~= "") and pad ~= nil and pad:GetAttribute("PadMode") ~= "Practice"
	local hint = if not Camera.canLobbyLock() then "" elseif Camera.isLobbyLocked() then UNLOCK_TEXT else LOCK_TEXT
	if refs.lockHint.Text ~= hint then
		refs.lockHint.Text = hint
		refs.lockHint.Visible = hint ~= ""
	end
	LobbyHud.draw(refs, view)
	if coinsGained and view.visible and not LoadingScreen.isShown() then
		coinsGained = false
		LobbyHud.popCoins(refs)
	end
	local offline = now - startedAt >= OFFLINE_AFTER and Players.LocalPlayer:GetAttribute("DataReady") ~= true
	if refs.stats.offline.Visible ~= offline then
		refs.stats.offline.Visible = offline
	end
end

local function isWaiting(): boolean
	return view.queue ~= "" or view.start ~= ""
end

local function onCancel()
	if isWaiting() and request("Leave") then
		left = true
	end
end

local function onFill()
	if view.ask and request("FillBots") then
		askMutedUntil = os.clock() + FILL_WAIT
		filled = true
	end
end

local function setUpKeys()
	local function isOn(): boolean
		-- In a window the direction pad moves the selection.
		return isWaiting() and not Windows.anyOpen()
	end
	UiKeys.onPressed({ FILL_KEY }, isOn, onFill)
	UiKeys.onPressed({ LEAVE_KEY }, isOn, onCancel)
end

local function watchStats(refs: any)
	local player = Players.LocalPlayer
	local function read(name: string, default: number): number
		local value = player:GetAttribute(name)
		return if type(value) == "number" then value else default
	end
	local function draw()
		LobbyHud.drawStats(refs, read("Coins", 0), read("Level", 1), read("Xp", 0), read("XpToNext", 100))
	end
	for _, name in { "Coins", "Level", "Xp", "XpToNext" } do
		player:GetAttributeChangedSignal(name):Connect(draw)
	end
	draw()
	local function onCoins()
		local coins = player:GetAttribute("Coins")
		-- Before the data is loaded the server shows 0: the loaded balance is the start, not a gain.
		if type(coins) ~= "number" or player:GetAttribute("DataReady") ~= true then
			lastCoins = nil
			return
		end
		if lastCoins and coins > lastCoins then
			coinsGained = true
		end
		lastCoins = coins
	end
	player:GetAttributeChangedSignal("Coins"):Connect(onCoins)
	player:GetAttributeChangedSignal("DataReady"):Connect(onCoins)
	onCoins()
end

function LobbyHud.start()
	if started then
		return
	end
	started = true
	startedAt = os.clock()
	local refs = LobbyHud.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	watchStats(refs)
	if PassTile then
		local tile = PassTile.build(refs.menu)
		tile.Activated:Connect(function()
			BattlePass.open()
			update(refs)
		end)
	end
	if GrowthSide then
		refs.side = GrowthSide.build(refs.menu)
	end
	for name, window in { play = Play, quests = Quests, shop = Shop, passes = Passes, settings = Settings } do
		refs.dock[name].onPress(function()
			window.open()
			update(refs) -- the menu gives way at once
		end)
	end
	refs.queue.cancel.onPress(onCancel)
	refs.start.cancel.onPress(onCancel)
	refs.ask.fill.onPress(onFill)
	refs.ask.wait.onPress(function()
		askMutedUntil = math.huge -- until the character steps off
		filled = false
	end)
	setUpKeys()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		LobbyHud.drawKeys(refs, UserInputService.PreferredInput)
	end)
	task.spawn(PadInfo.folder) -- the row does not wait for the lobby to stream in
	while true do
		update(refs)
		task.wait(POLL)
	end
end

return LobbyHud
