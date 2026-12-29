--!strict
-- Saves player settings. SettingsRequest takes ("Set", key, value); there is no answer.
-- The Settings attribute is profile.settings as JSON. Setting an attribute text over 50 characters is an error:
-- with more settings, move it to Shared.LongValue (ShopTests checks the length).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Defs = require(ReplicatedStorage.Shared.Defs.Settings)
local DataService = require(script.Parent.DataService) :: any
local RateLimit = require(script.Parent.RateLimit)

local REQUEST_INTERVAL = 0.2 -- the client waits 0.4 between requests

local SettingsService = {}

local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local started = false

local function refresh(player: Player, profile: any)
	player:SetAttribute("Settings", HttpService:JSONEncode(profile.settings))
end

local function onRequest(player: Player, action: unknown, key: unknown, value: unknown)
	if not requestLimit.allow(player, os.clock()) then
		return
	end
	if action ~= "Set" or not Defs.isValid(key, value) then
		return
	end
	local profile = DataService.get(player)
	if not profile or profile.settings[key] == value then
		return
	end
	DataService.update(player, function(data: any)
		data.settings[key] = value
	end)
end

function SettingsService.start()
	if started then
		return
	end
	started = true
	DataService.onLoaded(refresh)
	DataService.onChanged(refresh)
	ReplicatedStorage.Shared.Remotes.SettingsRequest.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(requestLimit.forget)
end

return SettingsService
