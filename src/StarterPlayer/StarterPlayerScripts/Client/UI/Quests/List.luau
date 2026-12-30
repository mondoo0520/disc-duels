--!strict
-- Reads the mission data of the server (JSON, contract 15.5) and answers what the screens ask. Pure.
-- Names, texts, goals and targets come from Shared.Defs.Quests.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Defs = (require :: any)(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Quests")
)

local DAY = 86400

export type Entry = {
	id: string,
	name: string,
	desc: string,
	go: string,
	reward: number,
	progress: number,
	goal: number,
	claimed: boolean,
}
export type Data = { starter: { Entry }, daily: { Entry } }
export type Summary = {
	isStarter: boolean,
	title: string,
	done: number,
	total: number,
	open: { Entry }, -- not finished, in order
	finished: { Entry },
}

local List = {}

List.STARTER_TITLE = "초보 미션"
List.DAILY_TITLE = "오늘의 미션"
local GO_TEXT: { [string]: string } = {
	Practice = "연습장으로 가기",
	BotEasy = "봇 결투로 가기",
	BotHard = "봇 결투로 가기",
	Duel1v1 = "1대1로 가기",
	Duel2v2 = "2대2로 가기",
	Shop = "상점 열기",
}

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
				desc = def.desc,
				go = def.go,
				reward = if type(item.reward) == "number" then item.reward else def.reward, -- the server sends what it will really pay
				progress = if type(item.progress) == "number" then math.clamp(item.progress, 0, def.goal) else 0,
				goal = def.goal,
				claimed = item.claimed == true,
			})
		end
	end
	return out
end

-- nil when the text is missing or broken.
function List.parse(raw: any): Data?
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

-- Finished missions pay by themselves a moment later, so finished counts as done.
function List.isDone(entry: Entry): boolean
	return entry.claimed or entry.progress >= entry.goal
end

function List.count(list: { Entry }): (number, number)
	local done = 0
	for _, entry in list do
		done += if List.isDone(entry) then 1 else 0
	end
	return done, #list
end

-- What the small list shows: the starter missions until all are done, then the ones of today.
function List.summary(data: Data): Summary
	local done, total = List.count(data.starter)
	local isStarter = done < total
	local list = data.starter
	if not isStarter then
		list = data.daily
		done, total = List.count(list)
	end
	local open: { Entry }, finished: { Entry } = {}, {}
	for _, entry in list do
		table.insert(if List.isDone(entry) then finished else open, entry)
	end
	return {
		isStarter = isStarter,
		title = if isStarter then List.STARTER_TITLE else List.DAILY_TITLE,
		done = done,
		total = total,
		open = open,
		finished = finished,
	}
end

-- Time until the missions of the day change (midnight UTC): "5시간 12분", "12분".
function List.untilReset(now: number): string
	local minutes = math.ceil((DAY - now % DAY) / 60)
	local hours = minutes // 60
	minutes %= 60
	if hours == 0 then
		return string.format("%d분", minutes)
	end
	return if minutes == 0 then string.format("%d시간", hours) else string.format("%d시간 %d분", hours, minutes)
end

function List.goText(go: string): string
	return GO_TEXT[go] or "가기"
end

return List
