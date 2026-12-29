--!strict
-- Lobby quest list on the left edge, below the chat window. Read only: no buttons, touches pass through.
-- Finished quests are claimed by themselves, one by one; the server checks every claim.
-- Data: StringValue Quests under the player (JSON, contract 15.5; too long for an attribute). Names and rewards: Shared.Defs.Quests.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defs = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Quests"))
local LongValue = (require :: any)(Shared:WaitForChild("LongValue"))
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local POLL = 0.25
local CLAIM_GAP = 0.5 -- the server takes one request per 0.3 seconds
local RESEND = 3 -- a claim the server dropped (rate limit) goes out again
local TOAST_GAP = 2.2 -- a toast stays for two seconds
local TOAST_TOP = 90 -- below the offer to fill a pad with bots
local MAX_ROWS = 6
local TITLE_HEIGHT = 26
local LINE_HEIGHT = 26
local COINS_WIDTH = 84
local PROGRESS_WIDTH = 74
local CHAT_GAP = 12
local GROUP_NAMES = { "초보 과제", "일일 과제" }
-- Kit units. `height` is the most the panel may take: both groups on a PC, three rows elsewhere.
local LOOK = {
	pc = { height = 372, padX = 16, padY = 14, gap = 8, meter = 8 },
	tablet = { height = 200, padX = 16, padY = 14, gap = 8, meter = 8 },
	phone = { height = 169, padX = 12, padY = 8, gap = 5, meter = 6 },
}

export type Entry = { id: string, name: string, reward: number, progress: number, goal: number, claimed: boolean }
export type Data = { starter: { Entry }, daily: { Entry } }

local Quests = {}

-- ---------------------------------------------------------------- data

local function readList(list: any): { Entry }
	local out: { Entry } = {}
	if type(list) ~= "table" then
		return out
	end
	for _, item in list do
		local def = type(item) == "table" and Defs.get(item.id)
		if def then
			table.insert(out, {
				id = def.id,
				name = def.name,
				reward = if type(item.reward) == "number" then item.reward else def.reward, -- the server sends what it will really pay
				progress = if type(item.progress) == "number" then math.clamp(item.progress, 0, def.goal) else 0,
				goal = def.goal,
				claimed = item.claimed == true,
			})
		end
	end
	return out
end

-- nil when the attribute is missing or broken.
function Quests.parse(raw: any): Data?
	if type(raw) ~= "string" then
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(data) ~= "table" then
		return nil
	end
	return { starter = readList(data.starter), daily = readList(data.daily) }
end

-- ---------------------------------------------------------------- view

local function newRow(parent: Instance, index: number)
	local frame = Kit.group(parent, "Row" .. index, { Visible = false })
	local line = Kit.group(frame, "Line", { Size = UDim2.new(1, 0, 0, LINE_HEIGHT) })
	local name = Kit.label(line, "Name", TEXT.Small, {
		Size = UDim2.new(1, -COINS_WIDTH - PROGRESS_WIDTH - 6, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local progress = Kit.label(line, "Progress", TEXT.Small, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -COINS_WIDTH, 0, 0),
		Size = UDim2.new(0, PROGRESS_WIDTH, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local reward = Kit.newCoins(line, TEXT.Small)
	reward.frame.AnchorPoint = Vector2.new(1, 0.5)
	reward.frame.Position = UDim2.fromScale(1, 0.5)
	local meter = Kit.newMeter(frame, "Meter", 8)
	meter.frame.AnchorPoint = Vector2.new(0, 1)
	meter.frame.Position = UDim2.fromScale(0, 1)
	return {
		frame = frame,
		set = function(entry: Entry, height: number, meterHeight: number)
			frame.Size = UDim2.new(1, 0, 0, height)
			meter.frame.Size = UDim2.new(1, 0, 0, meterHeight)
			name.Text = entry.name
			name.TextColor3 = if entry.claimed then COLOR.Faint else COLOR.Text
			progress.Text = if entry.claimed then "완료" else string.format("%d/%d", entry.progress, entry.goal)
			progress.TextColor3 = if entry.claimed then COLOR.Faint else COLOR.Sub
			reward.set("+" .. Kit.comma(entry.reward))
			reward.label.TextColor3 = if entry.claimed then COLOR.Faint else COLOR.Text
			meter.set(entry.progress / math.max(1, entry.goal))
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

-- Open starter quests first, then as many daily ones as fit. Claimed starter quests are gone for good.
function Quests.draw(refs: any, data: Data)
	refs.data = data
	local look = (LOOK :: any)[Kit.device()]
	local rowHeight = LINE_HEIGHT + 3 + look.meter
	local used = look.padY * 2 - look.gap
	local row, order = 0, 0
	local full = false
	for index, list in { data.starter, data.daily } do
		local title = refs.titles[index]
		title.Visible = false
		for _, entry in list do
			if full or (index == 1 and entry.claimed) then
				continue
			end
			local cost = rowHeight + look.gap + (if title.Visible then 0 else TITLE_HEIGHT + look.gap)
			if row >= MAX_ROWS or used + cost > look.height then
				full = true
				continue
			end
			used += cost
			if not title.Visible then
				order += 1
				title.LayoutOrder = order
				title.Visible = true
			end
			row += 1
			order += 1
			local view = refs.rows[row]
			view.frame.LayoutOrder = order
			view.frame.Visible = true
			view.set(entry, rowHeight, look.meter)
		end
	end
	for i = row + 1, MAX_ROWS do
		refs.rows[i].frame.Visible = false
	end
	refs.shown = row
	refs.panel.Size = UDim2.fromOffset(refs.panel.Size.X.Offset, math.max(0, used))
end

function Quests.build(parent: Instance)
	local gui = Kit.newScreen("Quests", 7, Enum.ScreenInsets.CoreUISafeInsets)
	-- Less see-through than other panels: the pad signs of the lobby stand right behind this list.
	local panel = Kit.panel(gui, "Panel", { Visible = false, Active = false, BackgroundTransparency = 0.12 })
	local padding = Kit.pad(panel, 16, 14)
	local list = Kit.list(panel, "Y", 8, {
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	})
	local titles = {}
	for i, text in GROUP_NAMES do
		local title = Kit.label(panel, "Title" .. i, TEXT.Small, {
			Visible = false,
			Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
			FontFace = Kit.FONT_SUB,
			TextColor3 = COLOR.Sub,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		title.Text = text
		titles[i] = title
	end
	local rows = {}
	for i = 1, MAX_ROWS do
		rows[i] = newRow(panel, i)
	end
	local toast = Kit.newToast(gui)
	local refs: any = { gui = gui, panel = panel, titles = titles, rows = rows, toast = toast, top = 0, shown = 0 }

	Kit.place(panel, {
		pc = { 0, 0, 16, 412, 350, 200 },
		tablet = { 0, 0, 4, 4, 262, 150 },
		phone = { 0, 0, 4, 4, 212, 108 },
	})
	-- After Kit.place, so these win: the height follows the content, the top may move below the chat.
	Kit.onLayout(panel, function(class)
		local look = (LOOK :: any)[class]
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, look.padX), UDim.new(0, look.padX)
		padding.PaddingTop, padding.PaddingBottom = UDim.new(0, look.padY), UDim.new(0, look.padY)
		list.Padding = UDim.new(0, look.gap)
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
local current: Data? = nil
local known: { [string]: boolean }? = nil -- claimed state last seen; nil before the first read
local sent: { [string]: number } = {} -- when each claim went out; cleared when the list changes
local toasts: { string } = {}
local nextClaim = 0
local nextToast = 0

local function onData(refs: any, raw: any)
	local data = Quests.parse(raw)
	current = data
	table.clear(sent)
	if not data then
		return
	end
	local before = known
	local after: { [string]: boolean } = {}
	for _, list in { data.starter, data.daily } do
		for _, entry in list do
			after[entry.id] = entry.claimed
			-- Only a change we saw: what was claimed before joining stays quiet.
			if entry.claimed and before and before[entry.id] == false then
				table.insert(toasts, string.format("과제 완료: %s · 코인 +%s", entry.name, Kit.comma(entry.reward)))
			end
		end
	end
	known = after
	Quests.draw(refs, data)
end

local function claimNext(data: Data)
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

local function update(refs: any)
	local inLobby = Arena.current() == nil
	local data = current
	local ready = data ~= nil and Players.LocalPlayer:GetAttribute("DataReady") == true
	if refs.gui.Enabled ~= inLobby then
		refs.gui.Enabled = inLobby
	end
	local chatOpen = isChatOpen()
	local visible = inLobby and ready and refs.shown > 0 and not (chatOpen and Kit.device() == "phone")
	if refs.panel.Visible ~= visible then
		refs.panel.Visible = visible
	end
	if visible then
		placePanel(refs, chatOpen)
	end
	if not inLobby then
		return -- claims and toasts wait for the lobby, where the coins are on screen
	end
	local now = os.clock()
	if ready and data and now >= nextClaim then
		claimNext(data)
	end
	if #toasts > 0 and now >= nextToast then
		nextToast = now + TOAST_GAP
		refs.toast.show(table.remove(toasts, 1))
	end
end

function Quests.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local refs = Quests.build(player:WaitForChild("PlayerGui"))
	-- Quests is a StringValue under the player: the JSON is longer than an attribute may be (LongValue).
	LongValue.observe(player, "Quests", function(text: string?)
		onData(refs, text)
	end)
	while true do
		update(refs)
		task.wait(POLL)
	end
end

return Quests
