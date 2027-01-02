--!strict
-- Logic tests for Simulation.Rules. Running this source returns { passed, failed, messages }.
-- In Edit: loadstring(game.ServerStorage.Tests.RulesTests.Source)()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Edit mode caches required modules, so both are loaded fresh: Config from a clone, Rules on top of it.
local Config = require(ReplicatedStorage.Shared.Config:Clone()) :: typeof(require(ReplicatedStorage.Shared.Config))
local chunk = assert((loadstring :: any)(ReplicatedStorage.Simulation.Rules.Source, "Rules"))
local Skills = (setfenv :: any)(
	assert((loadstring :: any)(ReplicatedStorage.Shared.Defs.Skills.Source, "Skills")),
	setmetatable({
		script = ReplicatedStorage.Shared.Defs.Skills,
		require = function()
			return Config
		end,
	}, { __index = (getfenv :: any)() })
)()
local env = setmetatable({
	require = function(module: Instance): any
		return if module.Name == "Skills" then Skills else Config
	end,
}, { __index = (getfenv :: any)() })
local Rules = (setfenv :: any)(chunk, env)() :: typeof(require(ReplicatedStorage.Simulation.Rules))

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: boolean, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

local STEP = 1 / Config.StepHz
local NOW = 1000

-- Timers
check("0 is no timer", not Rules.isDue(NOW, 0))
check("timer not due", not Rules.isDue(NOW, NOW + STEP))
check("timer due", Rules.isDue(NOW, NOW))
check("rounding noise is forgiven", Rules.isDue(NOW - 1e-6, NOW) and Rules.isReady(NOW - 1e-6, NOW))

-- Wind-up takes a whole number of steps, however the clock was added up
do
	local now = NOW
	local throwAt = Rules.windupEnd(now)
	local steps = 0
	while not Rules.isDue(now, throwAt) and steps < 100 do
		now += STEP
		steps += 1
	end
	local expected = math.ceil(Config.ThrowWindup / STEP - 1e-3)
	check("wind-up steps", steps == expected, steps .. " vs " .. expected)
end

-- Parry window and lockout
local untilAt, readyAt = Rules.startParry(NOW)
check("window length", near(untilAt - NOW, Config.ParryWindow), untilAt)
check("lockout after the window", near(readyAt - untilAt, Config.ParryPenalty), readyAt)
check("window open at once", Rules.isParryOpen(NOW, untilAt))
check("window open near the end", Rules.isParryOpen(untilAt - STEP, untilAt))
check("window closed at the end", not Rules.isParryOpen(untilAt, untilAt))
check("no window without a press", not Rules.isParryOpen(NOW, 0))
check("locked during the window", not Rules.isReady(untilAt, readyAt))
check("locked just before the end", not Rules.isReady(readyAt - STEP, readyAt))
check("ready after the lockout", Rules.isReady(readyAt, readyAt))
check("refund is ready at once", Rules.isReady(NOW, NOW))

-- Parry speed adds up and stops at the cap
do
	local speed = Rules.throwStats(false)
	check("first parry", near(Rules.parriedSpeed(speed), Config.DiscSpeed * Config.ParrySpeedMul))
	local grows = true
	for _ = 1, 50 do
		local faster = Rules.parriedSpeed(speed)
		grows = grows and (faster > speed or faster == Config.MaxDiscSpeed)
		speed = faster
	end
	check("speed grows to the cap", grows and speed == Config.MaxDiscSpeed, speed)
end

-- Sudden death
do
	local speed, bounces = Rules.throwStats(false)
	check("normal throw", speed == Config.DiscSpeed and bounces == Config.MaxBounces)
	local suddenSpeed, suddenBounces = Rules.throwStats(true)
	check("sudden speed", near(suddenSpeed, math.min(Config.DiscSpeed * Config.SuddenSpeedMul, Config.MaxDiscSpeed)))
	check("sudden bounces", suddenBounces == Config.SuddenMaxBounces and suddenBounces > bounces, suddenBounces)
end

-- Practice
do
	local speed, bounces = Rules.throwStats(false, true)
	check("practice bot throw", speed == Config.PracticeDiscSpeed and bounces == Config.MaxBounces, speed)
	local backAt = Rules.reviveAt(NOW)
	check("revival time", near(backAt - NOW, Config.PracticeRevive))
	check("revival is due then", Rules.isDue(backAt, backAt) and not Rules.isDue(backAt - STEP, backAt))
end

-- Dash
local endsAt, dashReadyAt = Rules.startDash(NOW, Skills.get("skill_dash"))
check("dash length", near(endsAt - NOW, Config.DashTime))
check("dash cooldown counts from the press", near(dashReadyAt - NOW, Config.DashCooldown))


-- Skills
check("unknown skills are the dash", Skills.get("nope").id == Skills.DEFAULT and Skills.get(nil).id == Skills.DEFAULT)
for _, skill in Skills.LIST do
	local pushEnds, readyAt = Rules.startDash(NOW, skill)
	check(skill.id .. " cooldown", near(readyAt - NOW, skill.cooldown) and skill.cooldown >= 1)
	check(skill.id .. " push", if skill.speed > 0 then near(pushEnds - NOW, skill.time) else pushEnds == 0)
end
do
	local speed, bounces = Rules.charged("Power", 60, 2)
	check("power throw is faster", near(speed, math.min(60 * Skills.POWER, Config.MaxDiscSpeed)) and bounces == 2, speed)
	check("power throw keeps the top speed", Rules.charged("Power", Config.MaxDiscSpeed, 2) == Config.MaxDiscSpeed)
	speed, bounces = Rules.charged("Ricochet", 60, 2)
	check("ricochet adds bounces only", speed == 60 and bounces == 2 + Skills.RICOCHET)
	speed, bounces = Rules.charged("", 60, 2)
	check("no charge changes nothing", speed == 60 and bounces == 2)
end

return result
