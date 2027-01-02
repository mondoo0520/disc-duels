--!strict
-- Logic tests for the loading tips, the tutorial steps and TutorialService. Running this source returns
-- { passed, failed, messages }. In Edit: loadstring(game.ServerStorage.Tests.TutorialTests.Source)()

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local fresh = function(module: Instance): any
	return (require :: any)(module:Clone())
end
local Config = fresh(ReplicatedStorage.Shared.Config)
local Defs = fresh(ReplicatedStorage.Shared.Defs.Tutorial)
local Tips = fresh((ReplicatedFirst :: any).LoadingScreen.Tips)

local result = { passed = 0, failed = 0, messages = {} :: { string } }

local function check(name: string, ok: boolean, detail: any?)
	if ok then
		result.passed += 1
	else
		result.failed += 1
		table.insert(result.messages, name .. ": " .. tostring(detail))
	end
end

-- Tips -----------------------------------------------------------------------

local MAX_LETTERS = 32
local all = table.concat(Tips, "\n")
check("enough tips", #Tips >= 12, #Tips)
local seen: { [string]: boolean } = {}
for _, tip in Tips do
	check("tip is short: " .. tip, (utf8.len(tip) or 99) <= MAX_LETTERS, utf8.len(tip))
	check("tip is there once: " .. tip, not seen[tip])
	seen[tip] = true
end
-- A tip with a number has to follow Shared.Config.
for text, value in
	{
		["대시는 %s초마다"] = Config.DashCooldown,
		["천장에 %s번까지"] = Config.MaxBounces,
		["%s초가 지나면 서든데스"] = Config.SuddenDeathAfter,
		["%s점을 먼저 따면"] = Config.WinScore,
		["안 오면 %s초 뒤에 봇"] = Config.PadBotOfferAfter,
	}
do
	local want = string.format(text, tostring(value))
	check("tip says " .. want, string.find(all, want, 1, true) ~= nil)
end

-- Steps ----------------------------------------------------------------------

check("three to five steps", #Defs.STEPS >= 3 and #Defs.STEPS <= 5, #Defs.STEPS)
check("done comes after the last step", Defs.DONE == #Defs.STEPS + 1)
for _, step in Defs.STEPS do
	check(step.id .. " text fits one line", (utf8.len(step.text) or 99) <= 26, utf8.len(step.text))
	check(step.id .. " touch text fits one line", (utf8.len(step.touch or "") or 99) <= 26, utf8.len(step.touch or ""))
	check(step.id .. " gamepad text fits one line", (utf8.len(step.pad or "") or 99) <= 26, utf8.len(step.pad or ""))
end

check("the window before the steps is its own state", Defs.INTRO < 0)
check("four controls", #Defs.GUIDE == 4, #Defs.GUIDE)
for _, entry in Defs.GUIDE do
	for _, device in { "mouse", "touch", "pad" } do
		check(`{entry.name} for {device}`, #entry[device] > 0 and (utf8.len(entry[device]) or 99) <= 24, entry[device])
	end
end

-- The service, without the modules that need a running game.
local source = ServerScriptService.Server.Services.TutorialService
local chunk = assert((loadstring :: any)(source.Source, "TutorialService"))
local RateLimit = fresh(source.Parent.RateLimit)
local env = setmetatable({
	script = source,
	require = function(module: Instance): any
		if module.Name == "Tutorial" then
			return Defs
		elseif module.Name == "RateLimit" then
			return RateLimit
		end
		return {}
	end,
}, { __index = (getfenv :: any)() })
local Service = (setfenv :: any)(chunk, env)()

local function seenNow(changes: { [string]: any }): any
	local base: { [string]: any } = { hit = false, parries = 0, throws = 0, bounces = 0, dashes = 0, knockouts = 0 }
	for key, value in changes do
		base[key] = value
	end
	return base
end
local function done(id: string, changes: { [string]: any }): boolean
	return Service.isStepDone(id, seenNow(changes))
end

for _, step in Defs.STEPS do
	check(step.id .. " waits for the player", not done(step.id, {}))
end
check("a hit ends the throw step", done("Throw", { hit = true, throws = 1 }))
check("misses alone do not end it at once", not done("Throw", { throws = 4 }))
check("nobody stays stuck on the throw step", done("Throw", { throws = 5 }))
check("a bounce needs a throw of this step", not done("Bounce", { bounces = 2 }))
check("a throw without a bounce is not enough", not done("Bounce", { throws = 1 }))
check("a bounced throw ends the bounce step", done("Bounce", { throws = 1, bounces = 1 }))
check("one parry is not enough", not done("Parry", { parries = 1 }))
check("the second parry ends the parry step", done("Parry", { parries = 2 }))
for _, step in Defs.STEPS do
	check(step.id .. " says why", #step.detail > 0 and (utf8.len(step.detail) or 99) <= 32, step.detail)
	if step.id == "Parry" then
		check("the parry step tells the real number", step.need ~= nil and done("Parry", { parries = step.need }) and not done("Parry", { parries = step.need - 1 }))
	end
end
check("being hit a few times does not", not done("Parry", { knockouts = 5 }))
check("nobody stays stuck on the parry step", done("Parry", { knockouts = 6 }))
check("a dash ends the dash step", done("Dash", { dashes = 1 }))
check("a hit does not end the dash step", not done("Dash", { hit = true }))

return result
