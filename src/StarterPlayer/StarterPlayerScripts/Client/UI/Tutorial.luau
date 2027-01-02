--!strict
-- First a window with the controls and a start button, then the guide of the tutorial: one line at the top with the key to press, how far it is, and a skip button in the corner.
-- Back in the lobby it offers the next thing to do. Steps are counted by TutorialService (contract 19.3).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Defs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Tutorial")) :: any
local Controllers = script.Parent.Parent:WaitForChild("Controllers")
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local Audio = require(Controllers:WaitForChild("Audio")) :: any
local DiscView = require(Controllers:WaitForChild("DiscView")) :: any
local Travel = require(Controllers:WaitForChild("Travel")) :: any
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local MatchResult = require(script.Parent:WaitForChild("MatchResult")) :: any
local PracticeFeedback = require(script.Parent:WaitForChild("PracticeFeedback")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any

local LoadingScreen = (require :: any)(ReplicatedFirst:WaitForChild("LoadingScreen"))

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local STEPS = Defs.STEPS
local PRAISE_TIME = 0.9 -- the finished step stays this long before the next one is shown
local PRAISE = "좋아요!"
local GOODBYE = "다 배웠어요! 로비로 돌아가요"
local PRAISE_PITCH = 1.3
local CUE_AT = 0.85 -- danger level: the disc is on its way to me and close
local CARD_NAME = "Tutorial" -- in the list of lobby windows

local Tutorial = {}

-- ---------------------------------------------------------------- building

local function buildGuide(gui: Instance)
	local panel = Kit.panel(gui, "Guide", { BackgroundTransparency = 0.12 })
	Kit.place(panel, {
		pc = { 0.5, 0, 0, 16, 800, 150 },
		tablet = { 0.5, 0, 0, 12, 600, 114 },
		phone = { 0.5, 0, 0, 4, 440, 88 },
	})
	local key = Kit.make("Frame", panel, {
		Name = "Key",
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(0, 84, 1, -24),
		BackgroundColor3 = COLOR.Card,
	})
	Kit.round(key, Kit.RADIUS.Card)
	local icons: { [string]: Frame } = {}
	for _, kind in Kit.KINDS do
		icons[kind] = Kit.icon(key, kind, { AnchorPoint = Vector2.new(0.5, 0), Visible = false })
	end
	local keyLabel = Kit.label(key, "Label", TEXT.Small, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, -8, 0, 26),
	})
	Kit.fit(keyLabel, Kit.textSize(TEXT.Small))

	local texts = Kit.group(panel, "Texts", { Position = UDim2.fromOffset(110, 8), Size = UDim2.new(1, -126, 1, -28) })
	Kit.list(texts, "Y", 0)
	local main = Kit.label(texts, "Main", TEXT.Strong, {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 38),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.fit(main, Kit.textSize(TEXT.Strong))
	local small = Kit.label(texts, "Small", TEXT.Small, {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 28),
		FontFace = Kit.FONT_SUB,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.fit(small, Kit.textSize(TEXT.Small))
	local detail = Kit.label(texts, "Detail", TEXT.Small, {
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 28),
		TextColor3 = COLOR.Sudden,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.fit(detail, Kit.textSize(TEXT.Small))

	-- The moment to press, large and close to the character.
	local cue = Kit.label(gui, "Cue", 64, { Visible = false, TextColor3 = COLOR.Sudden })
	Kit.place(cue, {
		pc = { 0.5, 0.34, 0, 0, 900, 90 },
		tablet = { 0.5, 0.34, 0, 0, 640, 70 },
		phone = { 0.5, 0.36, 0, 0, 420, 52 },
	})
	Kit.edge(cue)
	Kit.fit(cue, 64)

	-- One bar per step along the lower edge.
	local row = Kit.group(panel, "Steps", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 110, 1, -10),
		Size = UDim2.new(1, -126, 0, 7),
	})
	Kit.list(row, "X", 6)
	local bars = {}
	for index in STEPS do
		local bar = Kit.make("Frame", row, {
			Name = "Step" .. index,
			LayoutOrder = index,
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = COLOR.Track,
		})
		Kit.round(bar, UDim.new(0.5, 0))
		Kit.make("UIFlexItem", bar, { FlexMode = Enum.UIFlexMode.Fill })
		bars[index] = bar
	end
	Kit.onLayout(key, function(class)
		local phone = class == "phone"
		for _, icon in icons do
			icon.Size = UDim2.fromOffset(if phone then 40 else 38, if phone then 40 else 38)
		end
	end)
	return { frame = panel, key = key, icons = icons, keyLabel = keyLabel, main = main, small = small, detail = detail, cue = cue, bars = bars }
end

local function buildCard(gui: Instance, back: Instance)
	local window = Kit.newWindow(gui, "준비 끝!")
	window.dim.Parent = back -- covers the notches too
	local frame = window.frame
	Kit.place(frame, {
		pc = { 0.5, 0.5, 0, 0, 620, 300 },
		tablet = { 0.5, 0.5, 0, 0, 500, 240 },
		phone = { 0.5, 0.5, 0, 0, 460, 210 },
	})
	frame.SelectionGroup = true
	local body = window.body
	Kit.pad(body, 28, 0)
	local label = Kit.label(body, "Label", TEXT.Body, {
		Size = UDim2.new(1, 0, 0, 72),
		FontFace = Kit.FONT_SUB,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	})
	label.Text = "봇이랑 한 판 해 보세요. 5점을 먼저 따면 이겨요.\n레벨이 오르면 상자에서 새 스킬과 승리 춤이 나와요."
	local buttons = Kit.group(body, "Buttons", { AnchorPoint = Vector2.new(0, 1) })
	Kit.list(buttons, "X", 14)
	local go = Kit.newButton(buttons, "Go", "봇 결투 하러 가기", "Main")
	go.button.LayoutOrder = 1
	local later = Kit.newButton(buttons, "Later", "로비 둘러보기", "Second")
	later.button.LayoutOrder = 2
	local header = window.title.Parent :: Frame
	Kit.onLayout(frame, function(class)
		local phone = class == "phone"
		local headerHeight = math.max(76, Kit.touch(56) + 4)
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		body.Position = UDim2.fromOffset(0, headerHeight)
		body.Size = UDim2.new(1, 0, 1, -headerHeight)
		local height = Kit.touch(64)
		buttons.Position = UDim2.new(0, 0, 1, if phone then -16 else -28)
		buttons.Size = UDim2.new(1, 0, 0, height)
		go.button.Size = UDim2.new(0.5, -7, 1, 0)
		later.button.Size = UDim2.new(0.5, -7, 1, 0)
	end)
	return { window = window, go = go, later = later }
end

-- What the game is, the controls of this device, start and skip.
local function buildIntro(gui: Instance, back: Instance)
	local window = Kit.newWindow(gui, Defs.TITLE)
	window.dim.Parent = back
	local frame = window.frame
	frame.Name = "Intro"
	Kit.place(frame, {
		pc = { 0.5, 0.5, 0, 0, 980, 560 },
		tablet = { 0.5, 0.5, 0, 0, 760, 440 },
		phone = { 0.5, 0.5, 0, 0, 700, 316 },
	})
	frame.SelectionGroup = true
	window.right.Visible = false -- two buttons below, no cross
	local body = window.body
	Kit.pad(body, 28, 0)
	local about = Kit.label(body, "About", TEXT.Strong, {
		Size = UDim2.new(1, 0, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Kit.fit(about, Kit.textSize(TEXT.Strong))
	about.Text = Defs.ABOUT
	local length = Kit.label(body, "Length", TEXT.Body, {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 30),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	length.Text = Defs.LENGTH
	local cells = Kit.group(body, "Controls")
	local keys: { [number]: TextLabel } = {}
	for index, entry in Defs.GUIDE do
		local cell = Kit.make("Frame", cells, { Name = entry.icon, BackgroundColor3 = COLOR.Card })
		Kit.round(cell, Kit.RADIUS.Card)
		local column, row = (index - 1) % 2, (index - 1) // 2
		cell.Position = UDim2.new(column * 0.5, column * 7, row * 0.5, row * 7)
		cell.Size = UDim2.new(0.5, -7, 0.5, -7)
		Kit.icon(cell, entry.icon, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 18, 0.5, 0),
			Size = UDim2.fromOffset(48, 48),
		})
		local texts = Kit.group(cell, "Texts", { Position = UDim2.fromOffset(84, 0), Size = UDim2.new(1, -96, 1, 0) })
		Kit.list(texts, "Y", 0)
		local name = Kit.label(texts, "Name", TEXT.Small, {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 26),
			FontFace = Kit.FONT_SUB,
			TextColor3 = COLOR.Sub,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		name.Text = entry.name
		local key = Kit.label(texts, "Key", TEXT.Strong, {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 38),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Kit.fit(key, Kit.textSize(TEXT.Strong))
		keys[index] = key
	end
	local buttons = Kit.group(body, "Buttons", { AnchorPoint = Vector2.new(0, 1) })
	Kit.list(buttons, "X", 14)
	local go = Kit.newButton(buttons, "Start", "시작", "Main")
	go.button.LayoutOrder = 1
	go.button.Modal = true -- frees the mouse
	local skip = Kit.newButton(buttons, "SkipAll", "건너뛰기", "Second")
	skip.button.LayoutOrder = 2
	local header = window.title.Parent :: Frame
	Kit.onLayout(frame, function(class)
		local phone = class == "phone"
		local headerHeight = if phone then 62 else 84
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		body.Position = UDim2.fromOffset(0, headerHeight)
		body.Size = UDim2.new(1, 0, 1, -headerHeight)
		local height = Kit.touch(64)
		local edge = if phone then 14 else 28
		buttons.Position = UDim2.new(0, 0, 1, -edge)
		buttons.Size = UDim2.new(1, 0, 0, height)
		go.button.Size = UDim2.new(0.65, -7, 1, 0)
		skip.button.Size = UDim2.new(0.35, -7, 1, 0)
		local top = if phone then 76 else 90
		cells.Position = UDim2.fromOffset(0, top)
		cells.Size = UDim2.new(1, 0, 1, -top - height - edge - (if phone then 12 else 20))
	end)
	local shownInput: Enum.PreferredInput? = nil
	return {
		window = window,
		go = go,
		skip = skip,
		setInput = function(input: Enum.PreferredInput)
			if input == shownInput then
				return
			end
			shownInput = input
			for index, entry in Defs.GUIDE do
				keys[index].Text = if input == Enum.PreferredInput.Touch
					then entry.touch
					elseif input == Enum.PreferredInput.Gamepad then entry.pad
					else entry.mouse
			end
		end,
	}
end

function Tutorial.build(parent: Instance)
	local gui = Kit.newScreen("TutorialGuide", 11)
	gui.Enabled = false
	local guide = buildGuide(gui)
	local skip = Kit.newButton(gui, "Skip", "건너뛰기", "Second")
	skip.button.Selectable = false -- the pad has its own key, A must stay the jump button
	Kit.place(skip.button, {
		pc = { 1, 0, -24, 24, 196, 56 },
		tablet = { 1, 0, -14, 14, 150, 44 },
		phone = { 1, 0, -6, 6, 112, 44 },
	})
	Kit.onLayout(skip.button, function()
		skip.button.Size = UDim2.fromOffset(skip.button.Size.X.Offset, Kit.touch(56))
	end)
	local back = Kit.newScreen("TutorialShade", 29, Enum.ScreenInsets.None)
	local cardGui = Kit.newScreen("TutorialCard", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local card = buildCard(cardGui, back)
	local intro = buildIntro(cardGui, back)
	local toast = Kit.newToast(cardGui)
	gui.Parent = parent
	back.Parent = parent
	cardGui.Parent = parent
	return { gui = gui, guide = guide, skip = skip, card = card, intro = intro, toast = toast }
end

-- ---------------------------------------------------------------- drawing

-- `step` is what the guide teaches, `reached` how many steps are behind the player.
function Tutorial.draw(refs: any, step: number, reached: number, note: string, input: Enum.PreferredInput, count: number?, near: boolean?)
	local guide = refs.guide
	local def = STEPS[math.min(step, #STEPS)]
	local touch = input == Enum.PreferredInput.Touch
	for kind, icon in guide.icons do
		icon.Visible = kind == def.kind
		icon.Position = if touch then UDim2.fromScale(0.5, 0.2) else UDim2.new(0.5, 0, 0, 6)
	end
	guide.keyLabel.Visible = not touch
	guide.keyLabel.Text = Kit.keyOf(def.kind, input)
	if step > #STEPS then
		guide.main.Text = GOODBYE
		guide.small.Text = ""
		guide.detail.Text = ""
	elseif reached >= step then
		guide.main.Text = PRAISE
		guide.small.Text = ""
		guide.detail.Text = def.detail
	else
		local pad = input == Enum.PreferredInput.Gamepad
		guide.main.Text = (touch and def.touch) or (pad and def.pad) or def.text
		local so = string.format("%d/%d %s", step, #STEPS, def.name)
		if def.need then
			so ..= string.format(" · %d번 중 %d번 성공", def.need, math.min(count or 0, def.need))
		end
		guide.small.Text = if note ~= "" then note else so
		guide.detail.Text = def.detail
	end
	local cue = step <= #STEPS and reached < step and near == true and def.cue or nil
	if guide.cue.Visible ~= (cue ~= nil) then
		guide.cue.Visible = cue ~= nil
		if cue then
			local key = Kit.keyOf(def.kind, input)
			guide.cue.Text = if key ~= "" then `{cue} ({key})` else cue
			Kit.popIn(guide.cue)
		end
	end
	guide.main.TextColor3 = if reached >= step then COLOR.Win else COLOR.Text
	guide.small.TextColor3 = if note ~= "" then COLOR.Sudden else COLOR.Sub
	for index, bar in guide.bars do
		bar.BackgroundColor3 = if index <= reached then COLOR.Win elseif index == step then COLOR.Text else COLOR.Track
	end
end

local function skipText(input: Enum.PreferredInput): string
	return if input == Enum.PreferredInput.Touch
		then "건너뛰기"
		elseif input == Enum.PreferredInput.Gamepad then "건너뛰기 (↓)"
		else "건너뛰기 (X)" -- UI.Hud listens to both keys: this is the leave of a practice match
end

-- ---------------------------------------------------------------- state

local player = Players.LocalPlayer
local started = false
local shown = 0 -- step on the guide
local counted = 0 -- step the server is at
local nextAt = 0
local cardOpen = false
local introOpen = false
local introSeen = false -- of this run: skipping it still tells where to find the tutorial
local refs: any = nil

local function setCard(on: boolean)
	if on == cardOpen then
		return
	end
	if on then
		Windows.opening(CARD_NAME)
	end
	cardOpen = on
	refs.card.window.setOpen(on)
end

-- Back from the tutorial: the next thing to do, or where to find it again.
local function onLeft(last: number)
	if last > #STEPS then
		setCard(true)
	else
		refs.toast.show("설정에서 튜토리얼을 다시 볼 수 있어요")
	end
end

local function updateIntro(match: Folder?, step: number)
	local on = match ~= nil and step == Defs.INTRO and match:GetAttribute("Phase") == "Round" and not LoadingScreen.isShown()
	if on then
		refs.intro.setInput(UserInputService.PreferredInput)
	end
	if on == introOpen then
		return
	end
	introOpen = on
	introSeen = introSeen or on
	refs.intro.window.setOpen(on)
	if on and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = refs.intro.go.button
	end
end

local function update()
	local match = Arena.current()
	local value = player:GetAttribute("TutorialStep")
	local step = if type(value) == "number" then value else 0
	local now = os.clock()
	updateIntro(match, step)
	local on = match ~= nil and match:GetAttribute("Tutorial") == true and step > 0
	if refs.gui.Enabled ~= on then
		refs.gui.Enabled = on
	end
	if not on then
		if (counted > 0 or introSeen) and match == nil and step == 0 then
			local last = counted
			counted, shown, introSeen = 0, 0, false
			onLeft(last)
		end
		if cardOpen and match then
			setCard(false)
		end
		return
	end
	if step ~= counted then
		if step > counted and counted > 0 then
			nextAt = now + PRAISE_TIME
			Audio.play("Countdown", nil, PRAISE_PITCH)
			Kit.popIn(refs.guide.main)
		else
			shown = step
		end
		counted = step
	end
	if shown ~= counted and now >= nextAt then
		shown = counted
	end
	local input = UserInputService.PreferredInput
	local def = STEPS[shown]
	local note = if def and def.botThrows then PracticeFeedback.text(Arena.localRoot(), def.id == "Dash") else ""
	local parries = player:GetAttribute("TutorialCount")
	local near = def ~= nil and def.cue ~= nil and DiscView.danger() >= CUE_AT
	Tutorial.draw(refs, shown, counted - 1, note, input, if type(parries) == "number" then parries else 0, near)
	refs.skip.set(skipText(input))
	refs.skip.button.Visible = step <= #STEPS
end

-- Plays it again, for the settings window.
function Tutorial.request()
	local remote = ReplicatedStorage.Shared.Remotes:FindFirstChild("TutorialRequest")
	if remote and not Arena.current() then
		(remote :: RemoteEvent):FireServer()
	end
end

function Tutorial.start()
	if started then
		return
	end
	started = true
	refs = Tutorial.build(player:WaitForChild("PlayerGui"))
	refs.skip.onPress(function()
		MatchResult.request("Leave")
	end)
	refs.intro.go.onPress(function()
		local remote = ReplicatedStorage.Shared.Remotes:FindFirstChild("TutorialRequest")
		if remote then
			(remote :: RemoteEvent):FireServer("Begin")
		end
	end)
	refs.intro.skip.onPress(function()
		MatchResult.request("Leave")
	end)
	local function close()
		setCard(false)
	end
	local function isOpen(): boolean
		return cardOpen
	end
	Windows.add(CARD_NAME, isOpen, close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, isOpen, close)
	refs.card.window.onClose(close)
	refs.card.later.onPress(close)
	refs.card.go.onPress(function()
		close()
		Travel.go("BotEasy")
	end)
	RunService.RenderStepped:Connect(update)
end

return Tutorial
