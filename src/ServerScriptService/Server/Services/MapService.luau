--!strict
-- Which map a player wants to fight on. MapRequest takes (id) from Shared.Defs.Maps; the attribute MapPick shows it.
-- Lasts for the visit. DuelPadService asks `choose` when a match starts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Maps = require(ReplicatedStorage.Shared.Defs.Maps)
local RateLimit = require(script.Parent.RateLimit)

local REQUEST_INTERVAL = 0.2

local MapService = {}

local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local rng = Random.new()
local started = false

local function isOpen(id: string): boolean
	if id == Maps.RANDOM then
		return true
	end
	local arenas = ServerStorage:FindFirstChild("Arenas")
	local template = arenas and arenas:FindFirstChild(id)
	return template ~= nil and template:GetAttribute("Enabled") ~= false
end

-- nil: no wish, the match draws one.
function MapService.choose(players: { Player }): string?
	local votes = {}
	for _, player in players do
		local id = player:GetAttribute("MapPick")
		if type(id) == "string" and isOpen(id) then
			table.insert(votes, id)
		end
	end
	return Maps.vote(votes, function(count: number): number
		return rng:NextInteger(1, count)
	end)
end

local function onRequest(player: Player, id: unknown)
	if not requestLimit.allow(player, os.clock()) then
		return
	end
	local map = if type(id) == "string" then Maps.get(id) else nil
	if map and isOpen(map.id) then
		player:SetAttribute("MapPick", map.id)
	end
end

function MapService.start()
	if started then
		return
	end
	started = true
	ReplicatedStorage.Shared.Remotes.MapRequest.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(requestLimit.forget)
end

return MapService
