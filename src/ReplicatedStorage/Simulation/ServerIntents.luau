--!strict
-- Server-only mailbox: ordinary server code writes here, the simulation's server guard reads it.
-- Attributes on predicted instances may only change inside the simulation. On the client this does nothing.

local RunService = game:GetService("RunService")

export type BotIntent = {
	move: Vector3?,
	aim: Vector3?,
	throw: boolean?,
	parry: boolean?,
	dash: boolean?,
}

export type Intent = {
	-- Kept until replaced
	move: Vector3?,
	aim: Vector3?,
	-- One-shot: cleared by take()
	throw: boolean?,
	parry: boolean?,
	dash: boolean?,
	forceThrow: Vector3?,
	forceKO: boolean?,
}

local intents: { [number]: Intent } = {}

local ServerIntents = {}

local function getOrCreate(id: number): Intent
	local intent = intents[id]
	if intent == nil then
		intent = {} :: Intent
		intents[id] = intent
	end
	return intent
end

function ServerIntents.setBot(botId: number, intent: BotIntent)
	if not RunService:IsServer() then
		return
	end
	local stored = getOrCreate(botId)
	stored.move = intent.move
	stored.aim = intent.aim
	-- Presses add up until the simulation has read them.
	stored.throw = stored.throw or intent.throw
	stored.parry = stored.parry or intent.parry
	stored.dash = stored.dash or intent.dash
end

function ServerIntents.forceThrow(id: number, dir: Vector3)
	if RunService:IsServer() then
		getOrCreate(id).forceThrow = dir
	end
end

function ServerIntents.forceKO(id: number)
	if RunService:IsServer() then
		getOrCreate(id).forceKO = true
	end
end

-- Simulation side. One caller per participant and step: one-shot fields are gone afterwards.
function ServerIntents.take(id: number): Intent?
	local intent = intents[id]
	if intent == nil then
		return nil
	end
	if intent.move or intent.aim then
		intents[id] = { move = intent.move, aim = intent.aim }
	else
		intents[id] = nil
	end
	return intent
end

return ServerIntents
