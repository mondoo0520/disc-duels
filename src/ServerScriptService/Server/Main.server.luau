--!strict
-- Server entry point: starts the services in order.

local Services = script.Parent.Services

local MatchService = require(Services.MatchService)
local DuelPadService = require(Services.DuelPadService)
local DebugService = require(Services.DebugService)

MatchService.start()
DuelPadService.start()
DebugService.start() -- last: it waits for the Simulation modules
