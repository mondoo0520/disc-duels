--!strict
-- Lobby boards. "Today's shop" shows three cosmetics of the day; the leaderboard is a frame until M4.
-- Nothing on a board can be pressed: buying happens at the kiosk, opened by the player.
-- Sizes are canvas pixels (100 per stud), not kit units: a SurfaceGui has no global scale.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cosmetics =
	(require :: any)(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Cosmetics"))
local Kit = require(script.Parent:WaitForChild("Kit")) :: any

local COLOR = Kit.COLOR
local DAY = 86400
local REFRESH = 5
local MAX_DISTANCE = 200
local PIXELS_PER_STUD = 100
local GAP = 34
local BAND = 16
local ROWS = 5
-- One slot per kind, so the most visible one (the KO effect) is always on the board.
local KINDS = { "Disc", "KO", "Trail" }
local KIND_NAME: { [string]: string } = { Disc = "원반 스킨", KO = "KO 이펙트", Trail = "궤적" }
local PICTURE: { [string]: any } = { Disc = Kit.newDiscView, KO = Kit.newKoPicture, Trail = Kit.newTrailPicture }

local Boards = {}

-- The same three for everyone on one UTC day, and another one of each kind the next day.
function Boards.pick(day: number): { any }
	local picked = {}
	for i, kind in KINDS do
		local sold = {}
		for _, item in Cosmetics.list(kind) do
			if item.source == "Coins" then
				table.insert(sold, item)
			end
		end
		picked[i] = if #sold > 0 then sold[day % #sold + 1] else Cosmetics.get(kind, nil)
	end
	return picked
end

function Boards.untilRefresh(now: number): string
	local minutes = math.ceil((DAY - now % DAY) / 60)
	local hours = minutes // 60
	return if hours > 0
		then string.format("%d시간 %d분 뒤 새로 고침", hours, minutes % 60)
		else string.format("%d분 뒤 새로 고침", minutes)
end

local function newBoard(parent: Instance, name: string, screen: BasePart): (SurfaceGui, Frame)
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.Active = false
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS_PER_STUD
	gui.LightInfluence = 0
	gui.MaxDistance = MAX_DISTANCE
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Adornee = screen
	local back = Kit.make("Frame", gui, {
		Name = "Back",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Base,
	})
	Kit.stroke(back, COLOR.Line, 16).BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local content = Kit.group(back, "Content")
	Kit.pad(content, 68, 56)
	gui.Parent = parent
	return gui, content
end

local function text(parent: Instance, name: string, size: number, align: Enum.TextXAlignment, props: { [string]: any })
	props.TextXAlignment = align
	return Kit.label(parent, name, size, props)
end

local function newSlot(parent: Instance, index: number, kind: string)
	local back = Kit.make("Frame", parent, {
		Name = "Slot" .. index,
		Position = UDim2.new((index - 1) / 3, (index - 1) * GAP / 3, 0, 0),
		Size = UDim2.new(1 / 3, -GAP * 2 / 3, 1, 0),
	})
	Kit.round(back, 30)
	local front = Kit.make("Frame", back, {
		Name = "Front",
		Size = UDim2.new(1, 0, 1, -BAND),
		BackgroundColor3 = COLOR.Card,
	})
	Kit.round(front, 30)
	text(front, "Kind", 34, Enum.TextXAlignment.Left, {
		Position = UDim2.fromOffset(28, 20),
		Size = UDim2.new(1, -56, 0, 44),
		TextColor3 = COLOR.Sub,
	}).Text = KIND_NAME[kind]
	local holder = Kit.group(front, "Picture", {
		Position = UDim2.fromOffset(28, 76),
		Size = UDim2.new(1, -56, 1, -232),
	})
	local picture = PICTURE[kind](holder)
	local name = text(front, "Name", 52, Enum.TextXAlignment.Left, {
		Position = UDim2.new(0, 28, 1, -142),
		Size = UDim2.new(1, -56, 0, 66),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local rarity = Kit.newRarity(front, 38)
	rarity.frame.Position = UDim2.new(0, 28, 1, -72)
	rarity.frame.Dot.Size = UDim2.fromOffset(26, 26)
	-- The price goes here when the shop opens (M4).
	text(front, "Price", 38, Enum.TextXAlignment.Right, {
		Position = UDim2.new(0.5, 0, 1, -72),
		Size = UDim2.new(0.5, -28, 0, 48),
		TextColor3 = COLOR.OffText,
	}).Text = Kit.SOON
	return function(item: any)
		picture.set(item.look)
		name.Text = item.name
		rarity.set(item.rarity)
		back.BackgroundColor3 = (Kit.RARITY[item.rarity] or Kit.RARITY.Default).color
	end
end

function Boards.buildDaily(parent: Instance, screen: BasePart)
	local gui, content = newBoard(parent, "DailyShopBoard", screen)
	text(content, "Title", 83, Enum.TextXAlignment.Left, { Size = UDim2.new(0.5, 0, 0, 104) }).Text = "오늘의 상점"
	local clock = text(content, "Clock", 44, Enum.TextXAlignment.Right, {
		Position = UDim2.fromScale(0.45, 0),
		Size = UDim2.new(0.55, 0, 0, 104),
		TextColor3 = COLOR.Sub,
	})
	local cells = Kit.group(content, "Slots", {
		Position = UDim2.fromOffset(0, 132),
		Size = UDim2.new(1, 0, 1, -132),
	})
	local slots = {}
	for i, kind in KINDS do
		slots[i] = newSlot(cells, i, kind)
	end
	local shownDay: number? = nil
	return {
		gui = gui,
		draw = function(now: number)
			local left = Boards.untilRefresh(now)
			if clock.Text ~= left then
				clock.Text = left
			end
			local day = now // DAY
			if day ~= shownDay then
				shownDay = day
				for i, item in Boards.pick(day) do
					slots[i](item)
				end
			end
		end,
	}
end

-- Empty rows: the place is taken, the ranking itself comes with saved data.
function Boards.buildLeaderboard(parent: Instance, screen: BasePart): SurfaceGui
	local gui, content = newBoard(parent, "LeaderboardBoard", screen)
	text(content, "Title", 83, Enum.TextXAlignment.Left, { Size = UDim2.new(0.6, 0, 0, 104) }).Text = "리더보드"
	text(content, "Soon", 44, Enum.TextXAlignment.Right, {
		Position = UDim2.fromScale(0.6, 0),
		Size = UDim2.new(0.4, 0, 0, 104),
		TextColor3 = COLOR.OffText,
	}).Text = Kit.SOON
	local rows = Kit.group(content, "Rows", {
		Position = UDim2.fromOffset(0, 132),
		Size = UDim2.new(1, 0, 1, -132),
	})
	for i = 1, ROWS do
		local row = Kit.make("Frame", rows, {
			Name = "Row" .. i,
			Position = UDim2.new(0, 0, (i - 1) / ROWS, 0),
			Size = UDim2.new(1, 0, 1 / ROWS, -18),
			BackgroundColor3 = COLOR.Card,
		})
		Kit.round(row, 24)
		Kit.label(row, "Rank", 48, { Size = UDim2.new(0, 110, 1, 0), TextColor3 = COLOR.Sub }).Text = tostring(i)
		for _, bar in { { 0, 130, 420 - i * 30, 0 }, { 1, -40, 150, 1 } } do
			Kit.round(
				Kit.make("Frame", row, {
					Name = "Blank",
					AnchorPoint = Vector2.new(bar[4], 0.5),
					Position = UDim2.new(bar[1], bar[2], 0.5, 0),
					Size = UDim2.fromOffset(bar[3], 32),
					BackgroundColor3 = COLOR.Track,
				}),
				UDim.new(0.5, 0)
			)
		end
	end
	return gui
end

local started = false

function Boards.start()
	if started then
		return
	end
	started = true
	local parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local boards = Workspace:WaitForChild("Lobby"):WaitForChild("Boards")
	task.spawn(function()
		Boards.buildLeaderboard(parent, boards:WaitForChild("Leaderboard"):WaitForChild("Screen") :: BasePart)
	end)
	local daily = Boards.buildDaily(parent, boards:WaitForChild("DailyShop"):WaitForChild("Screen") :: BasePart)
	while true do
		daily.draw(Workspace:GetServerTimeNow())
		task.wait(REFRESH)
	end
end

return Boards
