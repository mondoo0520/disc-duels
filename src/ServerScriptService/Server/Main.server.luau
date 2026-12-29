--!strict
-- Server entry point: starts the services in order.

local Services = script.Parent.Services

local EquipService = require(Services.EquipService)
local BotService = require(Services.BotService)
local BotAnimator = require(Services.BotAnimator)
local MatchService = require(Services.MatchService)
local DuelPadService = require(Services.DuelPadService)
local DebugService = require(Services.DebugService)

EquipService.start()
BotService.start()
BotAnimator.start()
MatchService.start()
DuelPadService.start()
DebugService.start() -- last: it waits for the Simulation modules
