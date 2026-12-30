--!strict
-- The mission window: every starter mission and every mission of today, the finished ones too.
-- Draws what it is given; knows no player and no remotes.

local GuiService = game:GetService("GuiService")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local List = require(script.Parent:WaitForChild("List")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local STARTERS, DAILY = 4, 3 -- rows of each section
local ROW = 100
local HEADING = 40
local GAP = 10
local BAR = 6 -- scroll bar
local MARK = 40
local SIDE = 18 -- inside a row
local BUTTON = 132
local COINS = 104
local COUNT = 64

local Window = {}

local function newHeading(parent: Instance, name: string)
	local frame = Kit.group(parent, name, { Size = UDim2.new(1, 0, 0, HEADING) })
	local title = Kit.label(frame, "Title", TEXT.Strong, {
		Size = UDim2.fromScale(0.6, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local note = Kit.label(frame, "Note", TEXT.Small, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.4, 1),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return { frame = frame, title = title, note = note }
end

local function newRow(parent: Instance, name: string, onGo: (go: string) -> ())
	local frame = Kit.make("Frame", parent, {
		Name = name,
		Visible = false,
		Size = UDim2.new(1, 0, 0, ROW),
		BackgroundColor3 = COLOR.Card,
	})
	Kit.round(frame, Kit.RADIUS.Card)

	local ring = Kit.make("Frame", frame, {
		Name = "Mark",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, SIDE, 0.5, 0),
		Size = UDim2.fromOffset(MARK, MARK),
		BackgroundColor3 = COLOR.Picture,
	})
	Kit.round(ring, UDim.new(0.5, 0))
	Kit.stroke(ring, COLOR.Line, 2).BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local check = Kit.icon(ring, "Check", {
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
	})
	Kit.tint(check, COLOR.Win)

	local left = SIDE + MARK + SIDE
	local right = SIDE + BUTTON + COINS + SIDE
	local texts = Kit.group(frame, "Texts", {
		Position = UDim2.fromOffset(left, 0),
		Size = UDim2.new(1, -left - right, 1, 0),
	})
	Kit.list(texts, "Y", 4, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
	local function text(label: string, order: number, size: number, height: number): TextLabel
		local made = Kit.label(texts, label, size, {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, height),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Kit.fit(made, Kit.textSize(size))
		return made
	end
	local title = text("Name", 1, TEXT.Button, 32)
	local desc = text("Desc", 2, TEXT.Small, 25)
	desc.FontFace = Kit.FONT_SUB
	local line = Kit.group(texts, "Line", { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 24) })
	local meter = Kit.newMeter(line, "Meter", 12)
	meter.frame.AnchorPoint = Vector2.new(0, 0.5)
	meter.frame.Position = UDim2.fromScale(0, 0.5)
	meter.frame.Size = UDim2.new(1, -COUNT, 0, 12)
	local count = Kit.label(line, "Count", TEXT.Small, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, COUNT, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local reward = Kit.newCoins(frame, TEXT.Body)
	reward.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	reward.frame.Position = UDim2.new(1, -SIDE - BUTTON - COINS / 2, 0.5, 0)
	local button = Kit.newButton(frame, "Go", "가기", "Main")
	button.button.AnchorPoint = Vector2.new(1, 0.5)
	button.button.Position = UDim2.new(1, -SIDE, 0.5, 0)
	Kit.onLayout(button.button, function()
		button.button.Size = UDim2.fromOffset(BUTTON, Kit.touch(56))
	end)

	local go = ""
	button.onPress(function()
		onGo(go)
	end)
	return {
		frame = frame,
		button = button.button,
		-- `first`: the topmost open mission has the strong button, the others a quiet one.
		set = function(entry: any?, first: boolean)
			frame.Visible = entry ~= nil
			if not entry then
				return
			end
			local done = List.isDone(entry)
			go = entry.go
			title.Text = entry.name
			desc.Text = entry.desc
			count.Text = string.format("%d/%d", entry.progress, entry.goal)
			meter.set(entry.progress / math.max(1, entry.goal))
			reward.set("+" .. Kit.comma(entry.reward))
			check.Visible = done
			frame.BackgroundTransparency = if done then 0.5 else 0
			title.TextColor3 = if done then COLOR.Faint else COLOR.Text
			desc.TextColor3 = if done then COLOR.Faint else COLOR.Sub
			count.TextColor3 = if done then COLOR.Faint else COLOR.Text
			reward.label.TextColor3 = if done then COLOR.Faint else COLOR.Text
			button.set(
				if done then "완료" elseif entry.go == "Shop" then "열기" else "가기",
				if done then "Off" elseif first then "Main" else "Second"
			)
		end,
	}
end

-- `data` nil: not loaded yet. `untilReset`: time text for the missions of today.
function Window.build(parent: Instance, onGo: (go: string) -> ())
	local back = Kit.newScreen("MissionShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Missions", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "미션")
	window.dim.Parent = back -- covers the notches too
	local frame = window.frame
	Kit.place(frame, {
		pc = { 0.5, 0.5, 0, 0, 1040, 880 },
		tablet = { 0.5, 0.5, 0, 0, 840, 600 },
		phone = { 0.5, 0.5, 0, 0, 742, 308 },
	})
	-- The gamepad selection stays inside the window.
	frame.SelectionGroup = true
	for _, side in { "Up", "Down", "Left", "Right" } do
		frame["SelectionBehavior" .. side] = Enum.SelectionBehavior.Stop
	end
	local header = window.title.Parent :: Frame
	local padding = Kit.pad(window.body, 24, 0)

	local loading = Kit.label(window.body, "Loading", TEXT.Body, { TextColor3 = COLOR.Sub })
	loading.Text = "불러오는 중"
	local scroll = Kit.make("ScrollingFrame", window.body, {
		Name = "Missions",
		Visible = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScrollBarThickness = BAR,
		ScrollBarImageColor3 = COLOR.Sub,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		CanvasSize = UDim2.new(),
		Selectable = false,
	})
	Kit.list(scroll, "Y", GAP, { VerticalAlignment = Enum.VerticalAlignment.Top })

	local function newSection(name: string, count: number)
		local rows = {}
		local heading = newHeading(scroll, name)
		for i = 1, count do
			rows[i] = newRow(scroll, name .. i, onGo)
		end
		return { heading = heading, rows = rows }
	end
	local starter = newSection("Starter", STARTERS)
	local daily = newSection("Daily", DAILY)

	Kit.onLayout(frame, function(class)
		local headerHeight = math.max(76, Kit.touch(56) + 4)
		header.Size = UDim2.new(1, 0, 0, headerHeight)
		window.body.Position = UDim2.fromOffset(0, headerHeight)
		window.body.Size = UDim2.new(1, 0, 1, -headerHeight)
		padding.PaddingBottom = UDim.new(0, if class == "phone" then 10 else 22)
	end)

	local buttons: { GuiButton } = {} -- open missions, top first

	-- Returns the height this section takes.
	local function drawSection(section: any, title: string, note: string, list: { any }, order: number): number
		local heading = section.heading
		local done, total = List.count(list)
		heading.frame.Visible = total > 0
		heading.frame.LayoutOrder = order
		heading.title.Text = string.format("%s %d/%d", title, done, total)
		heading.note.Text = note
		local height = if total > 0 then HEADING + GAP else 0
		for i, row in section.rows do
			local entry = list[i]
			row.frame.LayoutOrder = order + i
			row.set(entry, #buttons == 0)
			if entry then
				height += ROW + GAP
				if not List.isDone(entry) then
					table.insert(buttons, row.button)
				end
			end
		end
		return height
	end

	back.Parent = parent
	gui.Parent = parent
	return {
		gui = gui,
		back = back,
		window = window,
		render = function(data: any?, untilReset: string)
			scroll.Visible = data ~= nil
			loading.Visible = data == nil
			table.clear(buttons)
			if not data then
				return
			end
			local height = 0
			local function drawStarter(order: number)
				height += drawSection(starter, List.STARTER_TITLE, "", data.starter, order)
			end
			local function drawDaily(order: number)
				height += drawSection(daily, List.DAILY_TITLE, untilReset .. " 뒤 바뀜", data.daily, order)
			end
			-- Starter missions are a one-time list: once done, they make room for today's.
			if List.summary(data).isStarter then
				drawStarter(0)
				drawDaily(10)
			else
				drawDaily(0)
				drawStarter(10)
			end
			scroll.CanvasSize = UDim2.fromOffset(0, math.max(0, height - GAP))
		end,
		toTop = function()
			scroll.CanvasPosition = Vector2.zero
		end,
		-- First open mission for the gamepad, else the close button that Kit has already picked.
		focus = function()
			if buttons[1] then
				GuiService.SelectedObject = buttons[1]
			end
		end,
	}
end

return Window
