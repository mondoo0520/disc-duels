--!strict
-- Lobby boards. "Today's shop" shows three cosmetics of the day; the leaderboard shows wins and best streaks
-- from the attributes of ReplicatedStorage.Leaderboards (contract 15.6).
-- Nothing on a board can be pressed: buying happens at the kiosk, opened by the player.
-- Sizes are canvas pixels (the canvas is as wide as the *_WIDE constants say), not kit units: a SurfaceGui has no
-- global scale.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cosmetics =
	(require :: any)(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Cosmetics"))
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local LongValue = (require :: any)(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LongValue"))

local COLOR = Kit.COLOR
local DAY = 86400
local REFRESH = 5
local MAX_DISTANCE = 200
local DAILY_WIDE = 1760
local RANKING_WIDE = 1620
local GAP = 34
local BAND = 16
local RANKS = 5 -- the board is read from the pads, 30 studs away: few rows, large letters
local FOLDER_WAIT = 30
local LISTS = { { key = "Wins", title = "승리 수" }, { key = "BestStreak", title = "최고 연승" } }
local EMPTY = "아직 없음" -- a free place, so an empty board still reads as a ranking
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

local function newBoard(parent: Instance, name: string, screen: BasePart, wide: number): (SurfaceGui, Frame)
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.Active = false
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = wide / screen.Size.X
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
	local price = Kit.newCoins(front, 38)
	price.frame.AnchorPoint = Vector2.new(1, 0)
	price.frame.Position = UDim2.new(1, -28, 1, -72)
	return function(item: any)
		picture.set(item.look)
		name.Text = item.name
		rarity.set(item.rarity)
		price.frame.Visible = item.price ~= nil
		price.set(Kit.comma(item.price or 0))
		back.BackgroundColor3 = (Kit.RARITY[item.rarity] or Kit.RARITY.Default).color
	end
end

function Boards.buildDaily(parent: Instance, screen: BasePart)
	local gui, content = newBoard(parent, "DailyShopBoard", screen, DAILY_WIDE)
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

export type Rank = { name: string, value: number }

-- Rows of one attribute. Broken or missing data is an empty list.
function Boards.readRanks(raw: any): { Rank }
	local out: { Rank } = {}
	if type(raw) ~= "string" then
		return out
	end
	local ok, list = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok and type(list) == "table" then
		for _, row in list do
			if #out < RANKS and type(row) == "table" and type(row.name) == "string" and type(row.value) == "number" then
				table.insert(out, { name = row.name, value = row.value })
			end
		end
	end
	return out
end

-- One of the two columns: a heading and up to five rows.
local function newRanking(parent: Instance, index: number, title: string): (ranks: { Rank }) -> ()
	local column = Kit.group(parent, "Column" .. index, {
		Position = UDim2.new((index - 1) / 2, (index - 1) * GAP / 2, 0, 0),
		Size = UDim2.new(0.5, -GAP / 2, 1, 0),
	})
	text(column, "Heading", 84, Enum.TextXAlignment.Left, {
		Size = UDim2.new(1, 0, 0, 110),
		TextColor3 = COLOR.Sub,
	}).Text = title
	local body = Kit.group(column, "Rows", {
		Position = UDim2.fromOffset(0, 122),
		Size = UDim2.new(1, 0, 1, -122),
	})
	local rows = {}
	for i = 1, RANKS do
		local row = Kit.make("Frame", body, {
			Name = "Row" .. i,
			Position = UDim2.fromScale(0, (i - 1) / RANKS),
			Size = UDim2.new(1, 0, 1 / RANKS, -14),
			BackgroundColor3 = COLOR.Card,
		})
		Kit.round(row, 14)
		Kit.label(row, "Rank", 76, {
			Size = UDim2.new(0, 96, 1, 0),
			TextColor3 = if i == 1 then COLOR.Coin else COLOR.Text,
		}).Text = tostring(i)
		rows[i] = {
			name = text(row, "Name", 70, Enum.TextXAlignment.Left, {
				Position = UDim2.fromOffset(104, 0),
				Size = UDim2.new(1, -104 - 180, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			}),
			value = text(row, "Value", 76, Enum.TextXAlignment.Right, {
				Position = UDim2.new(1, -176, 0, 0),
				Size = UDim2.new(0, 152, 1, 0),
			}),
		}
	end
	return function(ranks: { Rank })
		for i, view in rows do
			local rank = ranks[i]
			view.name.Text = if rank then rank.name else EMPTY
			view.name.TextColor3 = if rank then COLOR.Text else COLOR.Sub
			view.value.Text = if rank then Kit.comma(rank.value) else ""
		end
	end
end

-- `draw` takes an attribute name of the Leaderboards folder and its raw value.
function Boards.buildLeaderboard(parent: Instance, screen: BasePart)
	local gui, content = newBoard(parent, "LeaderboardBoard", screen, RANKING_WIDE)
	text(content, "Title", 120, Enum.TextXAlignment.Center, { Size = UDim2.new(1, 0, 0, 150) }).Text = "리더보드"
	local columns = Kit.group(content, "Columns", {
		Position = UDim2.fromOffset(0, 170),
		Size = UDim2.new(1, 0, 1, -170),
	})
	local fill: { [string]: (ranks: { Rank }) -> () } = {}
	for i, list in LISTS do
		fill[list.key] = newRanking(columns, i, list.title)
	end
	return {
		gui = gui,
		draw = function(key: string, raw: any)
			fill[key](Boards.readRanks(raw))
		end,
	}
end

local function followLeaderboard(board: any)
	local folder = ReplicatedStorage:WaitForChild("Leaderboards", FOLDER_WAIT)
	if not folder then
		return -- the board stays empty
	end
	for _, list in LISTS do
		local key = list.key
		-- StringValue children of the folder: the JSON is longer than an attribute may be (LongValue).
		LongValue.observe(folder, key, function(text: string?)
			board.draw(key, text)
		end)
	end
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
		local screen = boards:WaitForChild("Leaderboard"):WaitForChild("Screen") :: BasePart
		followLeaderboard(Boards.buildLeaderboard(parent, screen))
	end)
	local daily = Boards.buildDaily(parent, boards:WaitForChild("DailyShop"):WaitForChild("Screen") :: BasePart)
	while true do
		daily.draw(Workspace:GetServerTimeNow())
		task.wait(REFRESH)
	end
end

return Boards
