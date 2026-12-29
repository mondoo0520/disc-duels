--!strict
-- Creates and removes bot characters. M1 bots only stand still (the brain comes in M2).

local ServerStorage = game:GetService("ServerStorage")

local BotService = {}

local nextBotId = -1001 -- Studio test clients use small negative UserIds

function BotService.hasTemplate(): boolean
	local template = ServerStorage.Templates:FindFirstChild("Bot")
	return template ~= nil and template:IsA("Model")
end

-- Returns an unparented bot already standing at `at`. The caller parents it with `place`,
-- so nothing predicted is written after it enters the world.
function BotService.create(at: CFrame): (Model, number)
	local bot = (ServerStorage.Templates :: any).Bot:Clone() :: Model
	local id = nextBotId
	nextBotId -= 1
	bot.Name = "Bot" .. tostring(-id - 1000)
	bot:SetAttribute("BotId", id)
	bot:PivotTo(at)
	return bot, id
end

function BotService.place(bot: Model)
	bot.Parent = workspace:WaitForChild("Bots")
end

function BotService.remove(bot: Model)
	bot:Destroy()
end

return BotService
