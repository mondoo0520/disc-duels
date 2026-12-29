--!strict
-- Server-only mailbox: ordinary server code writes here, the simulation's server guard reads it.
-- Attributes on predicted instances may only change inside the simulation. On the client this does nothing.

local RunService = game:GetService("RunService")

export type BotIntent = {
	move: Vector3?, -- world direction; its length (0..1) scales the walk speed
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
	forceParry: boolean?,
	forceDash: boolean?,
	forceDashDir: Vector3?,
}

local intents: { [number]: Intent } = {}
local taken: Intent = {} -- reused by take(), so no table is made per step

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

function ServerIntents.forceParry(id: number)
	if RunService:IsServer() then
		getOrCreate(id).forceParry = true
	end
end

-- Without a direction: the way the participant moves, or faces when standing still.
function ServerIntents.forceDash(id: number, dir: Vector3?)
	if RunService:IsServer() then
		local stored = getOrCreate(id)
		stored.forceDash = true
		stored.forceDashDir = dir
	end
end

-- Forgets a participant. Call it when a bot is deleted.
function ServerIntents.clear(id: number)
	intents[id] = nil
end

-- Simulation side. One caller per participant and step: one-shot fields are gone afterwards.
-- The returned table is only valid until the next call.
function ServerIntents.take(id: number): Intent?
	local stored = intents[id]
	if stored == nil then
		return nil
	end
	table.clear(taken :: any)
	for key, value in stored :: any do
		(taken :: any)[key] = value
	end
	if stored.move or stored.aim then
		table.clear(stored :: any)
		stored.move = taken.move
		stored.aim = taken.aim
	else
		intents[id] = nil
	end
	return taken
end

return ServerIntents
