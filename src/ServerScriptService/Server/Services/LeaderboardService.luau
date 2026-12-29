--!strict
-- Two global boards (wins, best streak) in OrderedDataStores, published as JSON in StringValues under
-- ReplicatedStorage.Leaderboards (an attribute holds 50 characters at most). Players in this server are laid over the stored top list, so a fresh win shows
-- at once, and when the stores cannot be used the board simply lists this server.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local LongValue = require(ReplicatedStorage.Shared.LongValue) :: any
local DataService = require(script.Parent.DataService) :: any

local STEP = 5 -- seconds between publishes
local WRITE_EVERY = 60
local READ_EVERY = 120
local TOP = 10
local UNKNOWN_NAME = "플레이어"
local STORE_SUFFIX = if RunService:IsStudio() then "_Studio" else "" -- test scores stay off the live boards

type Entry = { userId: number, name: string, value: number }
type Board = {
	key: string, -- name of the StringValue
	field: string, -- profile field
	storeName: string,
	store: any,
	top: { Entry }, -- last list read from the store
	pending: { [number]: number }, -- changed values waiting for the next write
}

local function newBoard(key: string, field: string, storeName: string): Board
	return { key = key, field = field, storeName = storeName .. STORE_SUFFIX, store = nil, top = {}, pending = {} }
end

local BOARDS: { Board } = {
	newBoard("Wins", "wins", "DD_Wins_v1"),
	newBoard("BestStreak", "bestStreak", "DD_BestStreak_v1"),
}

local LeaderboardService = {}

local current: { [Player]: { [string]: number } } = {} -- values of the players in this server
local names: { [number]: string } = {}
local folder: Folder? = nil
local storesOff = false
local budgetNoted = false
local started = false

-- Highest first, ties by user id so the order never flickers. Zero is not a score.
function LeaderboardService.rank(entries: { Entry }, limit: number): { Entry }
	local out = {}
	for _, entry in entries do
		if entry.value > 0 then
			table.insert(out, entry)
		end
	end
	table.sort(out, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.userId < b.userId
	end)
	while #out > limit do
		table.remove(out)
	end
	return out
end

function LeaderboardService.encode(entries: { Entry }): string
	local rows = {}
	for _, entry in entries do
		table.insert(rows, { name = entry.name, value = entry.value })
	end
	return HttpService:JSONEncode(rows)
end

-- In Studio a refusal means API access is off, and it stays off for the whole session.
local function onStoreError(err: any)
	if RunService:IsStudio() then
		if not storesOff then
			storesOff = true
			print(`[DD] leaderboard: this server only ({err})`)
		end
	else
		warn(`[DD] leaderboard: {err}`)
	end
end

local function storeOf(board: Board): any
	if storesOff then
		return nil
	end
	if not board.store then
		local ok, result = pcall(function()
			return DataStoreService:GetOrderedDataStore(board.storeName)
		end)
		if not ok then
			onStoreError(result)
			return nil
		end
		board.store = result
	end
	return board.store
end

local function hasBudget(): boolean
	local ok, left = pcall(function()
		return math.min(
			DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.OrderedWrite),
			DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.OrderedRead)
		)
	end)
	if ok and left > 0 then
		return true
	end
	-- Said once: a short pause is harmless, but a budget that never comes means no score is ever stored.
	if not budgetNoted then
		budgetNoted = true
		warn(`[DD] leaderboard: scores are waiting, no write budget ({left})`)
	end
	return false
end

-- Writes the changed values. Whatever does not fit in the budget stays for the next round.
function LeaderboardService.flush()
	for _, board in BOARDS do
		local store = storeOf(board)
		if not store then
			continue
		end
		for userId, value in table.clone(board.pending) do
			if not hasBudget() then
				return
			end
			local ok, err = pcall(function()
				store:UpdateAsync(tostring(userId), function(old: any): number?
					-- Both scores only grow, so a late write from another server never lowers one.
					return if type(old) == "number" and old >= value then nil else value
				end)
			end)
			if not ok then
				onStoreError(err)
				return
			end
			if board.pending[userId] == value then
				board.pending[userId] = nil -- unless it grew while we waited
			end
		end
	end
end

-- Display names for players who are not in this server.
local function fetchNames(ids: { number })
	local missing = {}
	for _, id in ids do
		if not names[id] then
			table.insert(missing, id)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok then
		for _, info in infos :: any do
			names[info.Id] = info.DisplayName
		end
	end
end

-- Reads the stored top lists. The budget call always reports 0 for ordered lists, so it is not asked here:
-- two reads every two minutes are far below the limit.
function LeaderboardService.refresh()
	for _, board in BOARDS do
		local store = storeOf(board)
		if not store then
			continue
		end
		local ok, page = pcall(function()
			return store:GetSortedAsync(false, TOP):GetCurrentPage()
		end)
		if not ok then
			onStoreError(page) -- the last good list stays
			continue
		end
		local ids: { number }, values: { [number]: number } = {}, {}
		for _, row in page do
			local id = tonumber(row.key)
			if id and type(row.value) == "number" then
				table.insert(ids, id)
				values[id] = row.value
			end
		end
		fetchNames(ids)
		local top: { Entry } = {}
		for _, id in ids do
			table.insert(top, { userId = id, name = names[id] or UNKNOWN_NAME, value = values[id] })
		end
		board.top = top
	end
end

function LeaderboardService.publish()
	local target = folder
	if not target then
		return
	end
	for _, board in BOARDS do
		local merged: { [number]: Entry } = {}
		for _, entry in board.top do
			merged[entry.userId] = entry
		end
		for player, values in current do
			local stored = merged[player.UserId]
			local value = values[board.key]
			if not stored or stored.value < value then
				merged[player.UserId] = { userId = player.UserId, name = player.DisplayName, value = value }
			end
		end
		local entries = {}
		for _, entry in merged do
			table.insert(entries, entry)
		end
		local json = LeaderboardService.encode(LeaderboardService.rank(entries, TOP))
		if LongValue.get(target, board.key) ~= json then
			LongValue.set(target, board.key, json)
		end
	end
end

-- The first call for a player counts as a change too, which repairs a write lost to a crashed server.
local function onProfile(player: Player, profile: any)
	local values = current[player]
	if not values then
		values = {}
		current[player] = values
		names[player.UserId] = player.DisplayName
	end
	for _, board in BOARDS do
		local value = profile[board.field]
		if values[board.key] ~= value then
			values[board.key] = value
			if value > 0 and player.UserId > 0 and not storesOff then
				board.pending[player.UserId] = value
			end
		end
	end
end

local function onPlayerRemoving(player: Player)
	-- Late, because leaving a match still changes the profile. Pending values are kept by user id.
	task.delay(STEP, function()
		current[player] = nil
	end)
end

function LeaderboardService.start()
	if started then
		return
	end
	started = true

	local new = Instance.new("Folder")
	new.Name = "Leaderboards"
	for _, board in BOARDS do
		LongValue.set(new, board.key, "[]")
	end
	new.Parent = ReplicatedStorage
	folder = new

	Players.PlayerRemoving:Connect(onPlayerRemoving)
	DataService.onLoaded(onProfile)
	DataService.onChanged(onProfile)

	local lastWrite, lastRead = os.clock(), -math.huge
	local function step()
		local now = os.clock()
		if now - lastWrite >= WRITE_EVERY then
			lastWrite = now
			LeaderboardService.flush()
		end
		if now - lastRead >= READ_EVERY then
			lastRead = now
			LeaderboardService.refresh()
		end
		LeaderboardService.publish()
	end
	local function loop()
		local ok, err = pcall(step)
		if not ok then
			warn(`[DD] leaderboard: {err}`)
		end
		task.delay(STEP, loop)
	end
	task.spawn(loop)
	game:BindToClose(LeaderboardService.flush) -- the scores of the last minute
end

return LeaderboardService
