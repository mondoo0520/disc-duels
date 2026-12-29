--!strict
-- Team colors on bots, as the local player sees them. BotService paints the accents only while all people are
-- on one team; with people on both sides each client paints its own view here.
-- A bot the server painted already has the color wanted here, so nothing is written to it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Arena = require(script.Parent:WaitForChild("Arena")) :: any

local POLL = 0.25
local ACCENT = "Accent" -- same name as in BotService.create

type Entry = { accents: { BasePart }, connection: RBXScriptConnection }

local started = false
local entries: { [Instance]: Entry } = {}

local BotColors = {}

-- Color of a bot for someone on `myTeam`, nil when one of the teams is unknown.
function BotColors.colorFor(myTeam: number, botTeam: number): Color3?
	if myTeam == 0 or botTeam == 0 then
		return nil
	end
	return if myTeam == botTeam then Config.TeamColorMine else Config.TeamColorEnemy
end

local function forget(bot: Instance)
	local entry = entries[bot]
	if entry then
		entries[bot] = nil
		entry.connection:Disconnect()
	end
end

local function track(bot: Instance): Entry
	local known = entries[bot]
	if known then
		return known
	end
	local accents: { BasePart } = {}
	local function add(item: Instance)
		if item.Name == ACCENT and item:IsA("BasePart") then
			table.insert(accents, item)
		end
	end
	local entry = { accents = accents, connection = bot.DescendantAdded:Connect(add) }
	for _, item in bot:GetDescendants() do
		add(item)
	end
	entries[bot] = entry
	return entry
end

local function paint(bot: Instance, color: Color3)
	for _, part in track(bot).accents do
		if part.Color ~= color then
			part.Color = color
		end
	end
end

local function update()
	for bot in entries do
		if not bot.Parent then
			forget(bot)
		end
	end
	local match, mySlot = Arena.current()
	if not match or not mySlot then
		return
	end
	local myTeam = MatchState.teamOf(match, mySlot)
	for slot = 1, MatchState.MAX_SLOTS do
		local id = MatchState.idOf(match, slot)
		if id == 0 or not MatchState.isBot(id) then
			continue
		end
		local root: BasePart? = MatchState.getRoot(id)
		local bot = root and root.Parent
		local color = BotColors.colorFor(myTeam, MatchState.teamOf(match, slot))
		if bot and color then
			paint(bot, color)
		end
	end
end

function BotColors.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			update()
			task.wait(POLL)
		end
	end)
end

return BotColors
