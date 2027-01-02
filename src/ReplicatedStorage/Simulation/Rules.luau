--!strict
-- Pure timing and speed rules for parry, dash, wind-up and sudden death: no instances, no clock.
-- `now` is always time() from the simulation. Tested by ServerStorage.Tests.RulesTests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skills = require(ReplicatedStorage.Shared.Defs.Skills)

-- Steps add up with rounding noise. Without this a 0.1 s timer sometimes takes one step more.
local EPSILON = 1e-4

local Rules = {}

-- A moment stored in an attribute has come. 0 means "no timer".
function Rules.isDue(now: number, at: number): boolean
	return at > 0 and now >= at - EPSILON
end

function Rules.isReady(now: number, readyAt: number): boolean
	return now >= readyAt - EPSILON
end

-- When a throw pressed now leaves the hand.
function Rules.windupEnd(now: number): number
	return now + Config.ThrowWindup
end

-- Speed and bounce limit of a disc thrown now. `isTrainer`: thrown by the practice bot.
function Rules.throwStats(isSudden: boolean, isTrainer: boolean?): (number, number)
	if isTrainer then
		return math.min(Config.PracticeDiscSpeed, Config.MaxDiscSpeed), Config.MaxBounces
	end
	if isSudden then
		return math.min(Config.DiscSpeed * Config.SuddenSpeedMul, Config.MaxDiscSpeed), Config.SuddenMaxBounces
	end
	return math.min(Config.DiscSpeed, Config.MaxDiscSpeed), Config.MaxBounces
end

-- When a participant knocked out at `koAt` is back in practice.
function Rules.reviveAt(koAt: number): number
	return koAt + Config.PracticeRevive
end

-- Returns ParryUntil and ParryReadyAt for a parry pressed now.
function Rules.startParry(now: number): (number, number)
	local untilAt = now + Config.ParryWindow
	return untilAt, untilAt + Config.ParryPenalty
end

function Rules.isParryOpen(now: number, untilAt: number): boolean
	return untilAt > 0 and not Rules.isDue(now, untilAt)
end

function Rules.parriedSpeed(speed: number): number
	return math.min(speed * Config.ParrySpeedMul, Config.MaxDiscSpeed)
end

-- Returns DashEndsAt (0: no push) and DashReadyAt for a skill pressed now.
function Rules.startDash(now: number, skill: Skills.Skill): (number, number)
	return if skill.speed > 0 then now + skill.time else 0, now + skill.cooldown
end

-- Speed and bounce limit of a throw after a charge was used.
function Rules.charged(charge: string, speed: number, bounces: number): (number, number)
	if charge == "Power" then
		return math.min(speed * Skills.POWER, Config.MaxDiscSpeed), bounces
	elseif charge == "Ricochet" then
		return speed, bounces + Skills.RICOCHET
	end
	return speed, bounces
end

return Rules
