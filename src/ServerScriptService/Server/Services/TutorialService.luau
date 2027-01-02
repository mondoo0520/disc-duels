--!strict
-- The first minute of a new player: a practice match of their own that goes through Defs.Tutorial (contract 19.3).
-- Starts by itself on the first visit, and again from the settings window. Leaving the match is the skip: the
-- player keeps everything and is not asked again (profile.onboarding.tutorial).
-- It opens with a window that explains the controls. Nothing happens until the player presses start.
-- Player attributes: TutorialDone (nil until the data is known), TutorialStep, TutorialCount (parries of this step). Match attribute: Tutorial.
-- Studio: the attribute NoTutorial on ServerStorage keeps it from starting by itself.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.DataService) :: any
local Defs = require(ReplicatedStorage.Shared.Defs.Tutorial)
local MatchService = require(script.Parent.MatchService)
local MatchState = require(ReplicatedStorage.Simulation.MatchState)
local RateLimit = require(script.Parent.RateLimit)

local CHECK_INTERVAL = 0.1
local GOODBYE = 2.2 -- seconds between the last step and the way back
local TRIES, TRY_GAP = 8, 0.5 -- a character that is not ready, or every arena taken
local LATE = 30 -- data that arrives later than this finds the player in the middle of something
local CONNECT_LIMIT = 180 -- an ad may run before the player is there
local REQUEST_INTERVAL = 1
local ENOUGH_THROWS = 5 -- nobody stays stuck: after this many misses the next step comes anyway
local ENOUGH_HITS = 6
local ENOUGH_PARRIES = 2 -- Defs.Tutorial says the same to the player (`need`)
local PLAYER_SLOT = 1
local FUNNEL = "Tutorial"

-- What happened since the step began.
export type Seen = {
	hit: boolean,
	parries: number,
	throws: number,
	bounces: number, -- of discs thrown in this step
	dashes: number,
	knockouts: number, -- of the player
}

type Run = {
	player: Player,
	character: Model,
	matchName: string,
	again: boolean, -- asked for from the settings
	live: boolean, -- the match got past its loading
	step: number,
	hit: boolean,
	parries: number,
	throwsAt: number,
	bouncesAt: number,
	dashesAt: number,
	knockoutsAt: number,
	endsAt: number?,
}

local TutorialService = {}

local runs: { [Player]: Run } = {}
local joinedAt: { [Player]: number } = {}
local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local started = false

local function count(object: Instance?, name: string): number
	local value = object and object:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

function TutorialService.isStepDone(id: string, seen: Seen): boolean
	if id == "Throw" then
		return seen.hit or seen.throws >= ENOUGH_THROWS
	elseif id == "Bounce" then
		return seen.throws > 0 and seen.bounces > 0
	elseif id == "Parry" then
		return seen.parries >= ENOUGH_PARRIES or seen.knockouts >= ENOUGH_HITS
	elseif id == "Dash" then
		return seen.dashes > 0
	end
	return true
end

local function save(player: Player)
	player:SetAttribute("TutorialDone", true)
	local profile = DataService.get(player)
	if profile and profile.onboarding.tutorial ~= true then
		DataService.update(player, function(data: any)
			data.onboarding.tutorial = true
		end)
	end
end

local function enter(run: Run, step: number, folder: Instance)
	local player = run.player
	local disc = MatchState.getDisc(folder :: Folder, PLAYER_SLOT)
	local root = run.character:FindFirstChild("HumanoidRootPart")
	run.step = step
	run.hit, run.parries = false, 0
	player:SetAttribute("TutorialCount", 0)
	run.throwsAt, run.bouncesAt = count(disc, "ThrowSeq"), count(disc, "BounceSeq")
	run.dashesAt, run.knockoutsAt = count(root, "DashSeq"), count(root, "KOSeq")
	player:SetAttribute("TutorialStep", step)
	local def = Defs.STEPS[step]
	MatchService.setBotBrain(run.matchName, def ~= nil and def.botThrows)
	if not run.again then
		Analytics.funnel(player, FUNNEL, step, if def then def.id else "Done")
	end
	if not def then
		save(player)
		run.endsAt = os.clock() + GOODBYE
	end
end

local function look(run: Run, folder: Instance): Seen
	local disc = MatchState.getDisc(folder :: Folder, PLAYER_SLOT)
	local root = run.character:FindFirstChild("HumanoidRootPart")
	local throws = count(disc, "ThrowSeq") - run.throwsAt
	if throws <= 0 then
		run.bouncesAt = count(disc, "BounceSeq") -- the disc of the step before is still in the air
	end
	return {
		hit = run.hit,
		parries = run.parries,
		throws = throws,
		bounces = count(disc, "BounceSeq") - run.bouncesAt,
		dashes = count(root, "DashSeq") - run.dashesAt,
		knockouts = count(root, "KOSeq") - run.knockoutsAt,
	}
end

-- The match is over: finished, skipped, or lost with the character.
local function finish(run: Run)
	local player = run.player
	runs[player] = nil
	if player.Parent ~= Players then
		return
	end
	if run.live and run.step < Defs.DONE and player.Character == run.character then
		save(player)
		if not run.again then
			Analytics.custom(player, "TutorialSkip", math.max(0, run.step)) -- 0: at the window before the first step
		end
	end
	player:SetAttribute("TutorialStep", 0)
end

local function check(run: Run)
	local folder = workspace.Matches:FindFirstChild(run.matchName)
	local phase = folder and folder:GetAttribute("Phase")
	if run.player.Parent ~= Players or not folder or phase == "Closing" then
		finish(run)
	elseif run.endsAt then
		if os.clock() >= run.endsAt then
			MatchService.endMatch(run.matchName)
		end
	elseif phase == "Round" then
		run.live = true
		if run.step ~= Defs.INTRO and TutorialService.isStepDone(Defs.STEPS[run.step].id, look(run, folder)) then
			enter(run, run.step + 1, folder)
		end
	end
end

-- Puts the player into the tutorial. Works outside a match only.
function TutorialService.begin(player: Player, again: boolean): (boolean, string?)
	if runs[player] then
		return false, "already running"
	end
	local character = player.Character
	local name, reason = MatchService.startMatch({
		mode = "Practice",
		people = { { player = player, team = PLAYER_SLOT } },
		brain = false,
	})
	local folder = if name then workspace.Matches:FindFirstChild(name) else nil
	if not name or not folder or not character then
		return false, reason
	end
	folder:SetAttribute("Tutorial", true)
	local run: Run = {
		player = player,
		character = character,
		matchName = name,
		again = again,
		live = false,
		step = Defs.INTRO,
		hit = false,
		parries = 0,
		throwsAt = 0,
		bouncesAt = 0,
		dashesAt = 0,
		knockoutsAt = 0,
		endsAt = nil,
	}
	runs[player] = run
	player:SetAttribute("TutorialStep", Defs.INTRO)
	return true
end

-- The start button of the window.
local function leaveIntro(player: Player)
	local run = runs[player]
	local folder = if run then workspace.Matches:FindFirstChild(run.matchName) else nil
	if run and folder and run.step == Defs.INTRO and folder:GetAttribute("Phase") == "Round" then
		enter(run, 1, folder)
	end
end

-- True once the device has loaded the game. An ad may have been shown before.
local function waitConnected(player: Player): boolean
	local giveUp = os.clock() + CONNECT_LIMIT
	while player.Parent == Players and player.Presence ~= Enum.PlayerPresence.Connected do
		if os.clock() >= giveUp then
			return false
		end
		task.wait(CHECK_INTERVAL)
	end
	return player.Parent == Players
end

local function onLoaded(player: Player, profile: any)
	if player:GetAttribute("TutorialDone") ~= nil then
		return -- loaded again after a failure
	end
	local isOff = RunService:IsStudio() and ServerStorage:GetAttribute("NoTutorial") == true
	local isLate = os.clock() - (joinedAt[player] or os.clock()) > LATE
	local done = profile.onboarding.tutorial == true or isOff or isLate
	player:SetAttribute("TutorialDone", done)
	if done then
		return
	end
	task.spawn(function()
		if waitConnected(player) then
			for _ = 1, TRIES do
				if player.Parent ~= Players or MatchService.isInMatch(player) or TutorialService.begin(player, false) then
					return
				end
				task.wait(TRY_GAP)
			end
		end
		if player.Parent == Players then
			player:SetAttribute("TutorialDone", true) -- not saved: the next visit tries again
		end
	end)
end

function TutorialService.start()
	if started then
		return
	end
	started = true
	for _, player in Players:GetPlayers() do
		joinedAt[player] = os.clock()
	end
	Players.PlayerAdded:Connect(function(player: Player)
		joinedAt[player] = os.clock()
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		joinedAt[player] = nil
		requestLimit.forget(player)
	end)
	MatchService.onPracticeEvent(function(event: any)
		local run = runs[event.player]
		if not run then
			return
		elseif event.kind == "Parry" then
			run.parries += 1
			event.player:SetAttribute("TutorialCount", run.parries)
		else
			run.hit = true
		end
	end)
	DataService.onLoaded(onLoaded)
	ReplicatedStorage.Shared.Remotes.TutorialRequest.OnServerEvent:Connect(function(player: Player, action: any)
		if action == "Begin" then
			leaveIntro(player)
		elseif requestLimit.allow(player, os.clock()) and not MatchService.isInMatch(player) then
			TutorialService.begin(player, true)
		end
	end)
	task.spawn(function()
		while true do
			for _, run in runs do
				check(run)
			end
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return TutorialService
