--!strict
-- What the local player can use right now, for the HUD and the touch buttons. Display only.
-- ParryReadyAt and DashReadyAt are on the simulation clock, so they are never compared with a clock here:
-- a change of the attribute starts, shifts or clears a local timer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Skills = require(ReplicatedStorage.Shared:WaitForChild("Defs"):WaitForChild("Skills")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))

local SMALL_CHANGE = 0.5 -- a smaller change is the server correcting a predicted value

export type Kind = "Disc" | "Parry" | "Dash"
export type Timer = { key: string, length: number, last: number?, endsAt: number }

local Abilities = {}

function Abilities.newTimer(key: string, length: number): Timer
	return { key = key, length = length, last = nil, endsAt = 0 }
end

local parry = Abilities.newTimer("ParryReadyAt", Config.ParryWindow + Config.ParryPenalty)
local dash = Abilities.newTimer("DashReadyAt", Config.DashCooldown)
local lastRoot: BasePart? = nil
local discHeld = false
local skillId: string = Skills.DEFAULT

-- `refunded`: the ability is already usable again although its time moved forward.
function Abilities.observe(timer: Timer, value: any, now: number, refunded: boolean?)
	local readyAt: number = if type(value) == "number" then value else 0
	local last = timer.last
	timer.last = readyAt
	if last == nil or readyAt == last then
		return
	end
	local change = readyAt - last
	if math.abs(change) < SMALL_CHANGE and timer.endsAt > now then
		timer.endsAt = math.min(timer.endsAt + change, now + timer.length)
	elseif change >= SMALL_CHANGE and not refunded then
		timer.endsAt = now + timer.length
	else
		timer.endsAt = 0 -- refunded by a good parry, or cleared for a new round
	end
end

function Abilities.update(match: Folder?, slot: number?, root: BasePart?)
	if root ~= lastRoot then
		lastRoot = root
		parry.last, parry.endsAt = nil, 0
		dash.last, dash.endsAt = nil, 0
	end
	if root then
		local now = os.clock()
		local skill = Skills.get(root:GetAttribute("Skill"))
		skillId, dash.length = skill.id, skill.cooldown
		-- A parry that hits in the step it was pressed: the time jumps to now, with the window already closed.
		local closed = (root:GetAttribute("ParryUntil") or 0) == 0
		Abilities.observe(parry, root:GetAttribute(parry.key), now, closed)
		Abilities.observe(dash, root:GetAttribute(dash.key), now)
	end
	local disc: BasePart? = if match and slot then MatchState.getDisc(match, slot) else nil
	discHeld = disc ~= nil and disc:GetAttribute("State") == "Held"
end

-- Seconds left and the full length. A disc in flight has no known end: 1 of 1 while it is out.
function Abilities.cooldown(kind: Kind): (number, number)
	if kind == "Disc" then
		return if discHeld then 0 else 1, 1
	end
	local timer = if kind == "Parry" then parry else dash
	return math.max(0, timer.endsAt - os.clock()), timer.length
end

-- What is in the skill slot.
function Abilities.skill(): string
	return skillId
end

function Abilities.hasDisc(): boolean
	return discHeld
end

return Abilities
