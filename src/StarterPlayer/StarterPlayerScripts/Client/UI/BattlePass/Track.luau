--!strict
-- The levels of the battle pass: the three rows named on the left, a column per level that scrolls sideways, and the
-- endless column at the end. Every reward is shown from the start, also in rows that cost Robux.

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
-- Kit units. `tier`: width of the row names, `cell`: a reward, `head`: the level number.
local LOOK = {
	pc = { tier = 132, cell = 132, head = 42, gap = 10, endless = 210 },
	tablet = { tier = 116, cell = 124, head = 40, gap = 10, endless = 200 },
	phone = { tier = 92, cell = 92, head = 30, gap = 6, endless = 190 },
}
local BAR = 10 -- scroll bar
local PICTURES = { Disc = Kit.newDiscView, Trail = Kit.newTrailPicture, KO = Kit.newKoPicture }
local GOLD = COLOR.Coin

local Track = {}

-- Height of the whole part in kit units, for a cell size. Without one: as designed.
function Track.height(class: string, cell: number?): number
	local look = (LOOK :: any)[class]
	return look.head + 3 * ((cell or look.cell) + look.gap) + look.gap * 2 + BAR
end

function Track.cell(class: string): number
	return (LOOK :: any)[class].cell
end

local function newCell(column: Instance, row: string, level: number, index: number, onPress: (row: string, level: number, state: string) -> ())
	local button = Kit.make("TextButton", column, {
		Name = row,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = COLOR.Card,
	})
	Kit.round(button, Kit.RADIUS.Button)
	local line = Kit.stroke(button, Model.ROW_COLORS[row], 2)
	line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local content = Kit.group(button, "Content")
	local shade = Kit.make("Frame", button, {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Base,
		ZIndex = 4,
	})
	Kit.round(shade, Kit.RADIUS.Button)
	local lock = Kit.icon(button, "Lock", {
		Position = UDim2.fromOffset(9, 8),
		Size = UDim2.fromOffset(18, 22),
		ZIndex = 5,
	})
	local check = Kit.icon(button, "Check", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.42, 0.42),
		ZIndex = 5,
	})
	Kit.tint(check, COLOR.Win)
	local tag = Kit.make("Frame", button, {
		Name = "Take",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = COLOR.Win,
		ZIndex = 5,
	})
	Kit.round(tag, Kit.RADIUS.Button)
	Kit.label(tag, "Label", TEXT.Small, { Text = "받기", TextColor3 = COLOR.Base, ZIndex = 6 })

	local state = ""
	button.Activated:Connect(function()
		onPress(row, level, state)
	end)
	return {
		button = button,
		content = content,
		place = function(look: any)
			button.Position = UDim2.fromOffset(0, look.head + look.gap + (index - 1) * (look.cell + look.gap))
			button.Size = UDim2.new(1, 0, 0, look.cell)
		end,
		set = function(new: string)
			if new == state then
				return
			end
			state = new
			lock.Visible = new == "Closed"
			check.Visible = new == "Taken"
			tag.Visible = new == "Ready"
			shade.Visible = new ~= "Ready"
			shade.BackgroundTransparency = if new == "Taken" then 0.35 elseif new == "Closed" then 0.5 else 0.72
			line.Color = if new == "Ready" then COLOR.Win else Model.ROW_COLORS[row]
			line.Thickness = if new == "Ready" then 4 else 2
			line.Transparency = if new == "Ready" then 0 else 0.45
			content.Size = UDim2.new(1, 0, 1, if new == "Ready" then -26 else 0) -- the tag covers the lower edge
		end,
	}
end

-- Coins with their number, or the cosmetic itself with its kind.
local function fillCell(content: Instance, coins: number?, item: any)
	local picture = Kit.group(content, "Picture", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.8, 0.62),
	})
	local label = Kit.label(content, "Label", TEXT.Small, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, -8, 0, 28),
		ZIndex = 3,
	})
	Kit.fit(label, Kit.textSize(TEXT.Small))
	Kit.edge(label)
	if coins then
		local icon = Kit.icon(picture, "Coin", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.74, 0.74),
		})
		Kit.square(icon)
		label.Text = "x" .. Kit.comma(coins)
	else
		PICTURES[item.kind](picture).set(item.look)
		label.Text = item.name
	end
end

function Track.new(parent: Instance, handlers: any)
	local frame = Kit.group(parent, "Track")
	local tiers = Kit.group(frame, "Tiers")
	local scroll = Kit.make("ScrollingFrame", frame, {
		Name = "Levels",
		BackgroundTransparency = 1,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		ScrollBarThickness = BAR,
		ScrollBarImageColor3 = COLOR.Press,
		HorizontalScrollBarInset = Enum.ScrollBarInset.None,
		CanvasSize = UDim2.fromOffset(0, 0),
	})
	-- A mouse wheel turns a sideways list too.
	scroll.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			scroll.CanvasPosition -= Vector2.new(input.Position.Z * 120 * Kit.scale(), 0)
		end
	end)

	local tierHead = Kit.make("Frame", tiers, { Name = "Head", BackgroundColor3 = COLOR.Base, BackgroundTransparency = 0.25 })
	Kit.round(tierHead, 10)
	Kit.label(tierHead, "Label", TEXT.Small, { Text = "보상 줄", TextColor3 = COLOR.Sub })
	local tierCells: { [string]: any } = {}
	for index, row in Model.ROWS do
		local cell = Kit.make("Frame", tiers, { Name = row, BackgroundColor3 = COLOR.Base, BackgroundTransparency = 0.25 })
		Kit.round(cell, Kit.RADIUS.Button)
		local line = Kit.stroke(cell, Model.ROW_COLORS[row], 2)
		line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		local icon = Kit.icon(cell, "Star", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.38),
			Size = UDim2.fromScale(0.44, 0.44),
		})
		Kit.square(icon)
		Kit.tint(icon, Model.ROW_COLORS[row])
		local lock = Kit.icon(cell, "Lock", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -9, 0, 8),
			Size = UDim2.fromOffset(18, 22),
		})
		local label = Kit.label(cell, "Label", TEXT.Body, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -4),
			Size = UDim2.new(1, 0, 0, 32),
			TextColor3 = Model.ROW_COLORS[row],
		})
		label.Text = Model.ROW_NAMES[row]
		tierCells[row] = { frame = cell, lock = lock, index = index }
	end

	local columns: { any } = {}
	local season: any = nil
	local function onPress(row: string, level: number, state: string)
		local coins, item = Model.reward(season, row, level)
		handlers.onLook(row, level, coins, item)
		if state == "Ready" then
			handlers.onClaim(row, level)
		end
	end

	local endless = Kit.make("Frame", scroll, { Name = "Endless", BackgroundColor3 = COLOR.Base, BackgroundTransparency = 0.2 })
	Kit.round(endless, Kit.RADIUS.Card)
	Kit.stroke(endless, COLOR.Press, 2).BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local endlessTitle = Kit.label(endless, "Title", TEXT.Body, { Size = UDim2.new(1, 0, 0, 42), TextColor3 = COLOR.Press })
	endlessTitle.Text = `레벨 {Model.LEVELS + 1}+ 무한`
	local endlessCoins = Kit.newCoins(endless, TEXT.Strong)
	endlessCoins.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	endlessCoins.frame.Position = UDim2.fromScale(0.5, 0.36)
	local endlessNote = Kit.label(endless, "Note", TEXT.Small, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(1, -20, 0, 84),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
		TextWrapped = true,
	})
	local endlessTake = Kit.newButton(endless, "Take", "", "Off")
	endlessTake.button.AnchorPoint = Vector2.new(0.5, 1)
	endlessTake.button.Position = UDim2.new(0.5, 0, 1, -10)
	endlessTake.onPress(handlers.onClaimEndless)

	local cellSize: number? = nil
	local function sizes(): any
		local look = table.clone((LOOK :: any)[Kit.device()])
		look.cell = cellSize or look.cell
		return look
	end
	local function arrange()
		local look = sizes()
		local body = look.head + 3 * (look.cell + look.gap)
		tiers.Size = UDim2.new(0, look.tier, 1, 0)
		tierHead.Size = UDim2.new(1, 0, 0, look.head)
		for _, tier in tierCells do
			tier.frame.Position = UDim2.fromOffset(0, look.head + look.gap + (tier.index - 1) * (look.cell + look.gap))
			tier.frame.Size = UDim2.new(1, 0, 0, look.cell)
		end
		scroll.Position = UDim2.fromOffset(look.tier + look.gap, 0)
		scroll.Size = UDim2.new(1, -look.tier - look.gap, 1, 0)
		local step = look.cell + look.gap
		for level, column in columns do
			column.frame.Position = UDim2.fromOffset((level - 1) * step, 0)
			column.frame.Size = UDim2.fromOffset(look.cell, body)
			column.head.Size = UDim2.new(1, 0, 0, look.head)
			for _, cell in column.cells do
				cell.place(look)
			end
		end
		endless.Position = UDim2.fromOffset(#columns * step, 0)
		endless.Size = UDim2.fromOffset(look.endless, body)
		endlessTake.button.Size = UDim2.new(1, -20, 0, Kit.touch(56))
		scroll.CanvasSize = UDim2.fromOffset(#columns * step + look.endless + 4, 0)
	end

	local function build(new: any)
		for _, column in columns do
			column.frame:Destroy()
		end
		table.clear(columns)
		season = new
		for level = 1, Model.LEVELS do
			local last = level == Model.LEVELS
			local column = Kit.group(scroll, "Level" .. level)
			local head = Kit.make("Frame", column, {
				Name = "Head",
				BackgroundColor3 = if last then GOLD else COLOR.Base,
				BackgroundTransparency = if last then 0 else 0.25,
			})
			Kit.round(head, 10)
			local label = Kit.label(head, "Label", TEXT.Small, { TextColor3 = if last then COLOR.Base else COLOR.Text })
			label.Text = "레벨 " .. level
			local cells = {}
			for index, row in Model.ROWS do
				local cell = newCell(column, row, level, index, onPress)
				fillCell(cell.content, Model.reward(season, row, level))
				if last then
					Kit.make("UIGradient", cell.button, {
						Rotation = 90,
						Color = ColorSequence.new(Color3.fromRGB(255, 232, 160), Color3.fromRGB(150, 120, 255)),
					})
				end
				cells[row] = cell
			end
			columns[level] = { frame = column, head = head, label = label, cells = cells, last = last }
		end
		arrange()
	end
	Kit.onLayout(frame, arrange)

	return {
		frame = frame,
		setCell = function(cell: number)
			if cell ~= cellSize then
				cellSize = cell
				arrange()
			end
		end,
		render = function(view: any)
			if view.season ~= season then
				build(view.season)
			end
			for row, tier in tierCells do
				tier.lock.Visible = view.rows[row] ~= true
			end
			for level, column in columns do
				for row, cell in column.cells do
					cell.set(Model.cell(view, row, level))
				end
				if not column.last then
					local reached = level <= view.level
					column.head.BackgroundColor3 = if reached then COLOR.Press else COLOR.Base
					column.head.BackgroundTransparency = if reached then 0 else 0.25
					column.label.TextColor3 = if reached then COLOR.Base else COLOR.Text
				end
			end
			local ready, each = Model.endless(view)
			local open = view.level >= Model.LEVELS
			endlessCoins.set("+" .. Kit.comma(each))
			endlessNote.Text = if open
				then `{Kit.comma(Model.ENDLESS_NEED)} XP마다 또 받아요\n지금 {view.inLevel} / {view.need}`
				else `{Model.LEVELS}레벨 뒤에는 {Kit.comma(Model.ENDLESS_NEED)} XP마다 코인을 받아요`
			endlessTake.set(
				if ready > 0 then `받기 x{ready}` elseif open then "모으는 중" else `{Model.LEVELS}레벨에 열려요`,
				if ready > 0 then "Buy" else "Off"
			)
		end,
		-- Brings a level to the left third of the list.
		reveal = function(level: number)
			local look = sizes()
			scroll.CanvasPosition = Vector2.new(math.max(0, (level - 2) * (look.cell + look.gap)) * Kit.scale(), 0)
		end,
	}
end

return Track
