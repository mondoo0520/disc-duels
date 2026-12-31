--!strict
-- Match lifecycle: phases, score, result stage, rematch, practice, cleanup.
-- Runs outside the simulation. It writes only the match folder and never touches a living
-- character or a flying disc; the simulation reads the folder and does that.
-- Decisions are in MatchRules, instances are made by MatchBuilder, listeners are kept by MatchHooks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BotBrain = require(script.Parent.BotBrain)
local BotService = require(script.Parent.BotService)
local Config = require(ReplicatedStorage.Shared.Config)
local MatchBuilder = require(script.Parent.MatchBuilder)
local MatchHooks = require(script.Parent.MatchHooks)
local MatchRules = require(script.Parent.MatchRules)
local MatchState = require(ReplicatedStorage.Simulation.MatchState)
local NavGrid = require(script.Parent.NavGrid)
local RateLimit = require(script.Parent.RateLimit)

local READY_PER_SECOND = 2
local REQUEST_INTERVAL = 0.5
local MAX_NAME_LENGTH = 20
local PRACTICE_ARENA = "Practice"

type Participant = {
	slot: number,
	team: number,
	id: number,
	player: Player?, -- nil for bots
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	ready: boolean,
	gone: boolean,
	agreed: boolean, -- pressed Rematch in this result stage
	missSeen: number, -- last ParryMissSeq that was logged
	koSeen: number, -- last KOSeq that was counted (practice)
}

type Match = {
	name: string,
	arenaIndex: number,
	folder: Folder,
	arena: Model,
	discs: { BasePart }, -- shared with the bot brains
	parrySeen: { [BasePart]: number }, -- last logged ParrySeq
	participants: { Participant },
	mode: MatchRules.Mode,
	isBotMatch: boolean,
	phase: string,
	roundId: number,
	scores: { number },
	liveAt: number,
	liveLogged: boolean,
	suddenLogged: boolean,
	firstLiveAt: number, -- 0 until the first round starts
	deadline: number, -- time() at which the current waiting phase ends
	extended: boolean, -- the load timeout was already extended once
	resultEndsAt: number, -- server clock, like ResultEndsAtClock
	exitPos: Vector3,
}

type RateWindow = { startedAt: number, count: number }

type Body = { character: Model, root: BasePart, humanoid: Humanoid }

export type StartOptions = {
	mode: MatchRules.Mode,
	people: { { player: Player, team: number } },
	botLevel: number?, -- fills the empty slots; without it every slot needs a person
	brain: boolean?, -- false: bots only stand
	arenaName: string?, -- random without it
}

export type Result = MatchHooks.Result

local MatchService = {}

local matches: { [string]: Match } = {}
local matchOfPlayer: { [Player]: Match } = {}
local arenaTaken: { [number]: boolean } = {}
local readyWindows: { [Player]: RateWindow } = {}
local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local arenaRng = Random.new()
local nextMatchNumber = 1
local nextPracticeNumber = 1
local nextRoundId = 1
local started = false

local function takeRoundId(): number
	local id = nextRoundId
	nextRoundId += 1
	return id
end

local function freeArenaIndex(): number?
	for i = 1, Config.MaxMatches do
		if not arenaTaken[i] then
			return i
		end
	end
	return nil
end

-- Ground point in the lobby; the simulation adds the body height itself.
local function exitPosition(): Vector3
	local lobby = workspace:FindFirstChild("Lobby")
	local spawnPart = lobby and lobby:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawnPart then
		return spawnPart.Position + Vector3.new(0, spawnPart.Size.Y / 2, 0)
	end
	return Vector3.zero
end

-- Direction people face when they come back: the way the lobby spawn points (toward the pads).
local function exitFacing(): Vector3
	local lobby = workspace:FindFirstChild("Lobby")
	local spawnPart = lobby and lobby:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawnPart then
		local look = spawnPart.CFrame.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude > 0.01 then
			return look.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function setPhase(match: Match, phase: string)
	match.phase = phase
	match.folder:SetAttribute("Phase", phase)
end

local function numberAttribute(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- Results --------------------------------------------------------------------

MatchService.onRoundEnded = MatchHooks.onRoundEnded
MatchService.onMatchEnded = MatchHooks.onMatchEnded
MatchService.onPracticeEvent = MatchHooks.onPracticeEvent
MatchService.onParry = MatchHooks.onParry
MatchService.setResultProvider = MatchHooks.setResultProvider

-- The simulation has already reset this participant for this round, so its KO belongs to it.
local function isKnockedOut(match: Match, p: Participant): boolean
	return p.root:GetAttribute("KO") == true and p.root:GetAttribute("RoundSeen") == match.roundId
end

local function makeResult(match: Match, winner: number, since: number, forfeit: boolean, cancelled: boolean): Result
	local participants: { MatchHooks.ResultParticipant } = {}
	for i, p in match.participants do
		local ko = isKnockedOut(match, p)
		participants[i] = table.freeze({
			id = p.id,
			slot = p.slot,
			team = p.team,
			isBot = p.player == nil,
			gone = p.gone,
			ko = ko,
			koBySlot = if ko then numberAttribute(p.root, "KOBySlot") else 0,
			koBounces = if ko then numberAttribute(p.root, "KOBounces") else 0,
		})
	end
	return table.freeze({
		matchName = match.name,
		mode = match.mode,
		isBotMatch = match.isBotMatch,
		roundId = match.roundId,
		winner = winner,
		scores = table.freeze(table.clone(match.scores)),
		participants = table.freeze(participants),
		duration = if since > 0 then math.max(0, time() - since) else 0,
		forfeit = forfeit,
		cancelled = cancelled,
	})
end

local function sendResult(match: Match, result: Result, player: Player, participant: MatchHooks.ResultParticipant)
	local reward = MatchHooks.rewardFor(result, participant)
	-- The provider may have yielded past this result stage.
	if match.phase == "Result" and match.roundId == result.roundId and player.Parent == Players then
		ReplicatedStorage.Shared.Remotes.MatchResult:FireClient(
			player,
			MatchRules.payload(match.name, result.winner, result.scores, participant.team, reward)
		)
	end
end

-- Starting -------------------------------------------------------------------

local function bodyOf(player: Player): Body?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		character
		and character:IsDescendantOf(workspace)
		and root
		and root:IsA("BasePart")
		and humanoid
		and humanoid.Health > 0
	then
		return { character = character, root = root, humanoid = humanoid }
	end
	return nil
end

local lastArena: string? = nil -- of this server, so two matches in a row differ

local function findArena(mode: MatchRules.Mode, wanted: string?): Model?
	local name = wanted
	if not name and mode == "Practice" then
		name = PRACTICE_ARENA
	elseif not name then
		local list = {}
		for _, template in ServerStorage.Arenas:GetChildren() do
			if template:IsA("Model") then
				table.insert(list, {
					name = template.Name,
					enabled = template:GetAttribute("Enabled") ~= false,
					weight = template:GetAttribute("Weight") :: number?,
				})
			end
		end
		name = MatchRules.pickArena(list, arenaRng, lastArena)
		lastArena = name
	end
	local template = if name then ServerStorage.Arenas:FindFirstChild(name) else nil
	return if template and template:IsA("Model") then template else nil
end

local function hasBotTeam(participants: { Participant }): boolean
	local people1, people2 = false, false
	for _, p in participants do
		if p.player then
			people1 = people1 or p.team == 1
			people2 = people2 or p.team == 2
		end
	end
	return not (people1 and people2)
end

-- Bot accents show the team as the people see it. With people on both sides one color would be wrong
-- for half of them, so the bots stay neutral then.
local function accentFor(team: number, people: { { player: Player, team: number } }): Color3?
	local homeTeam = people[1].team
	for _, person in people do
		if person.team ~= homeTeam then
			return nil
		end
	end
	return if team == homeTeam then Config.TeamColorMine else Config.TeamColorEnemy
end

function MatchService.isInMatch(player: Player): boolean
	return matchOfPlayer[player] ~= nil
end

-- Starts a match of any mode. Returns its name, or nil and a reason. Never yields.
function MatchService.startMatch(options: StartOptions): (string?, string?)
	if not started then
		return nil, "service not started"
	end
	local mode, people = options.mode, options.people
	if not MatchRules.isMode(mode) then
		return nil, "unknown mode"
	end
	if #people == 0 or (mode == "Practice" and (#people ~= 1 or people[1].team ~= 1)) then
		return nil, "wrong number of people"
	end
	local bodies: { Body } = {}
	local teams: { number } = {}
	for i, person in people do
		if matchOfPlayer[person.player] then
			return nil, "already in a match"
		end
		local body = bodyOf(person.player)
		if not body then
			return nil, "character not ready"
		end
		bodies[i] = body
		teams[i] = person.team
	end
	local assigned = MatchRules.assignSlots(mode, teams)
	if not assigned then
		return nil, "too many people on one team"
	end
	local slots = MatchRules.slotsOf(mode)
	local isPractice = mode == "Practice"
	local needsBots = #people < #slots
	if needsBots and not isPractice and options.botLevel == nil then
		return nil, "not enough people"
	end
	if needsBots and not BotService.hasTemplate() then
		return nil, "missing bot template"
	end
	local template = findArena(mode, options.arenaName)
	if not template then
		return nil, "no such arena"
	end
	local arenaIndex = freeArenaIndex()
	if not arenaIndex then
		return nil, "all arenas are in use"
	end

	local name: string
	if isPractice then
		name = "P" .. nextPracticeNumber
		nextPracticeNumber += 1
	else
		name = "M" .. nextMatchNumber
		nextMatchNumber += 1
	end
	local center = Config.ArenaOrigin + Vector3.new((arenaIndex - 1) * Config.ArenaSpacing, 0, 0)
	local layout = MatchBuilder.arena(template, name, center, mode)

	local participants: { Participant } = {}
	local bots: { Participant } = {}
	local botNames = BotService.pickNames(#slots)
	for _, slot in slots do
		local team = MatchRules.teamOfSlot(slot)
		local index = table.find(assigned, slot)
		if index then
			local player, body = people[index].player, bodies[index]
			table.insert(participants, {
				slot = slot,
				team = team,
				id = player.UserId,
				player = player,
				character = body.character,
				root = body.root,
				humanoid = body.humanoid,
				ready = false,
				gone = false,
				agreed = false,
				missSeen = numberAttribute(body.root, "ParryMissSeq"), -- keeps counting across matches
				koSeen = numberAttribute(body.root, "KOSeq"),
			})
		else
			local bot, botId = BotService.create(
				CFrame.lookAlong(layout.spawns[slot], layout.faces[slot]),
				if isPractice then nil else botNames[slot],
				accentFor(team, people)
			)
			local participant: Participant = {
				slot = slot,
				team = team,
				id = botId,
				player = nil,
				character = bot,
				root = (bot :: any).HumanoidRootPart,
				humanoid = (bot :: any).Humanoid,
				ready = true,
				gone = false,
				agreed = true,
				missSeen = 0,
				koSeen = 0,
			}
			table.insert(participants, participant)
			table.insert(bots, participant)
		end
	end

	local seats: { MatchBuilder.Seat } = {}
	for i, p in participants do
		seats[i] = { slot = p.slot, team = p.team, id = p.id }
	end
	local botLevel = BotBrain.sanitizeDifficulty(options.botLevel)
	local roundId = takeRoundId()
	local exitPos = exitPosition()
	local folder, discs = MatchBuilder.folder(
		name,
		mode,
		layout,
		seats,
		roundId,
		exitPos,
		if #bots > 0 and not isPractice then botLevel else nil,
		exitFacing()
	)
	folder:SetAttribute("ArenaName", template.Name) -- the loading screen names the place
	local match: Match = {
		name = name,
		arenaIndex = arenaIndex,
		folder = folder,
		arena = layout.arena,
		discs = discs,
		parrySeen = {},
		participants = participants,
		mode = mode,
		isBotMatch = hasBotTeam(participants),
		phase = "Loading",
		roundId = roundId,
		scores = { 0, 0 },
		liveAt = 0,
		liveLogged = false,
		suddenLogged = false,
		firstLiveAt = 0,
		deadline = time() + Config.LoadTimeout,
		extended = false,
		resultEndsAt = 0,
		exitPos = exitPos,
	}
	matches[name] = match
	arenaTaken[arenaIndex] = true
	for _, person in people do
		matchOfPlayer[person.player] = match
	end

	-- The match folder goes in last: once it exists, the simulation moves people in.
	for _, person in people do
		if typeof(person.player) == "Instance" then -- the tests play with plain tables
			layout.arena:AddPersistentPlayer(person.player)
		end
	end
	layout.arena.Parent = workspace.Arenas
	for _, p in bots do
		BotService.place(p.character)
	end
	folder.Parent = workspace.Matches
	local nav = NavGrid.of(template)
	for _, p in bots do
		BotService.startBrain({
			botId = p.id,
			slot = p.slot,
			folder = folder,
			arena = layout.arena,
			nav = nav,
			center = center,
			spawnAt = layout.spawns[p.slot],
			discs = discs,
			difficulty = botLevel,
			enabled = options.brain ~= false,
			trainer = isPractice,
		})
	end

	local line = {}
	for _, p in participants do
		table.insert(line, `slot{p.slot}={p.id}`)
	end
	local what = if isPractice then "practice start" else "start"
	print(`[DD] {name} {what}: {table.concat(line, " ")} arena={template.Name} mode={mode}`)
	return name, nil
end

-- One person against bots; in 2v2 one of the bots is a teammate.
function MatchService.startBotMatch(
	player: Player,
	difficulty: number?,
	brain: boolean?,
	arenaName: string?,
	mode: MatchRules.Mode?
): (string?, string?)
	return MatchService.startMatch({
		mode = mode or "1v1",
		people = { { player = player, team = 1 } },
		botLevel = BotBrain.sanitizeDifficulty(difficulty),
		brain = brain,
		arenaName = arenaName,
	})
end

-- Phases ---------------------------------------------------------------------

-- Writes everything in one go: the simulation must never see a new RoundId with an old LiveAt.
local function beginRound(match: Match, delay: number)
	local now = time()
	local clockOffset = workspace:GetServerTimeNow() - now
	local liveAt = now + delay
	local suddenAt = if match.mode == "Practice" then math.huge else liveAt + Config.SuddenDeathAfter
	match.liveAt = liveAt
	match.liveLogged = false
	match.suddenLogged = false
	if match.firstLiveAt == 0 then
		match.firstLiveAt = liveAt
	end
	local folder = match.folder
	folder:SetAttribute("LiveAt", liveAt)
	folder:SetAttribute("SuddenAt", suddenAt)
	folder:SetAttribute("LiveAtClock", liveAt + clockOffset)
	folder:SetAttribute("SuddenAtClock", suddenAt + clockOffset)
	folder:SetAttribute("RoundId", match.roundId)
	setPhase(match, "Round")
end

local function beginClosing(match: Match)
	match.deadline = time() + Config.CloseTimeout
	setPhase(match, "Closing")
end

local function countPeople(match: Match): number
	local count = 0
	for _, p in match.participants do
		if p.player and not p.gone then
			count += 1
		end
	end
	return count
end

-- Clients read these once, when the phase changes: the phase goes last.
local function beginResult(match: Match, winner: number)
	local knockouts: { MatchRules.Knockout } = {}
	for i, p in match.participants do
		p.agreed = p.player == nil
		match.folder:SetAttribute("Rematch" .. p.slot, false)
		local ko = isKnockedOut(match, p)
		knockouts[i] = {
			slot = p.slot,
			team = p.team,
			present = not p.gone,
			koBySlot = if ko then numberAttribute(p.root, "KOBySlot") else 0,
			koAt = if ko then numberAttribute(p.root, "KOAt") else 0,
		}
	end
	local now = workspace:GetServerTimeNow()
	match.resultEndsAt = now + Config.ResultTime
	match.folder:SetAttribute("ShowcaseSlot", MatchRules.showcaseSlot(winner, knockouts))
	match.folder:SetAttribute("ResultAtClock", now)
	match.folder:SetAttribute("ResultEndsAtClock", match.resultEndsAt)
	setPhase(match, "Result")
end

local function finish(match: Match, winner: number, forfeit: boolean)
	match.folder:SetAttribute("Winner", winner)
	print(`[DD] {match.name} over: team {winner} wins {match.scores[1]}-{match.scores[2]}`)
	local result = makeResult(match, winner, match.firstLiveAt, forfeit, false)
	if countPeople(match) == 0 then
		beginClosing(match) -- nobody is there to look at a result
	else
		beginResult(match, winner)
		for i, p in match.participants do
			if p.player and not p.gone then
				task.spawn(sendResult, match, result, p.player, result.participants[i])
			end
		end
	end
	MatchHooks.matchEnded(result)
end

local function cancel(match: Match, reason: string)
	print(`[DD] {match.name} cancelled: {reason}`)
	beginClosing(match)
	if match.mode ~= "Practice" then
		MatchHooks.matchEnded(makeResult(match, 0, match.firstLiveAt, false, true))
	end
end

-- The only person of a match against bots walks out: a loss without pay, like leaving the game,
-- but the match closes the usual way and brings them home.
local function giveUp(match: Match, p: Participant)
	if match.firstLiveAt == 0 then
		cancel(match, "left before the first round")
		return
	end
	local winner = 3 - p.team
	p.gone = true -- in the result only
	local result = makeResult(match, winner, match.firstLiveAt, true, false)
	p.gone = false
	print(`[DD] {match.name} over: slot{p.slot} gave up at {match.scores[1]}-{match.scores[2]}`)
	beginClosing(match)
	MatchHooks.matchEnded(result)
end

-- Same folder, same arena, new match for everyone who listens.
local function beginRematch(match: Match)
	print(`[DD] {match.name} result: rematch`)
	for i = #match.participants, 1, -1 do
		if match.participants[i].gone then
			table.remove(match.participants, i)
		end
	end
	match.scores = { 0, 0 }
	match.firstLiveAt = 0
	match.isBotMatch = hasBotTeam(match.participants)
	match.roundId = takeRoundId()
	local folder = match.folder
	folder:SetAttribute("Score1", 0)
	folder:SetAttribute("Score2", 0)
	folder:SetAttribute("Winner", 0)
	folder:SetAttribute("ShowcaseSlot", 0)
	folder:SetAttribute("ResultAtClock", 0)
	folder:SetAttribute("ResultEndsAtClock", 0)
	for slot = 1, MatchState.MAX_SLOTS do
		folder:SetAttribute("Rematch" .. slot, false)
	end
	beginRound(match, Config.IntroPause + Config.Countdown)
end

local function leaveResult(match: Match)
	print(`[DD] {match.name} result: to lobby`)
	beginClosing(match)
end

-- Leaving --------------------------------------------------------------------

local function respawn(match: Match, player: Player, reason: string)
	warn(`[DD] {match.name} respawning {player.UserId}: {reason}`)
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok then
			warn("[DD] respawn failed:", err)
		end
	end)
end

local function isGone(p: Participant): boolean
	local player = p.player
	if player and (player.Parent ~= Players or player.Character ~= p.character) then
		return true
	end
	return not p.root:IsDescendantOf(workspace) or p.humanoid.Health <= 0
end

-- Frees the slot of someone who left or died, so the simulation does not pull their next character
-- back in. The team attribute stays: a disc they parried must keep its side.
local function release(match: Match, p: Participant)
	p.gone = true
	print(`[DD] {match.name} forfeit: slot{p.slot}={p.id}`)
	match.folder:SetAttribute("Slot" .. p.slot, 0)
	for i, disc in match.discs do
		if disc:GetAttribute("OwnerSlot") == p.slot then
			table.remove(match.discs, i)
			match.parrySeen[disc] = nil
			disc:Destroy()
			break
		end
	end
	local player = p.player
	if not player then
		BotService.remove(p.character)
		return
	end
	if matchOfPlayer[player] == match then
		matchOfPlayer[player] = nil
	end
	-- A new character without a death in between may already stand in the arena.
	if player.Parent == Players and player.Character and player.Character ~= p.character then
		respawn(match, player, "character replaced during a match")
	end
end

-- Releases missing participants. Returns true when that ended the match.
-- In 2v2 the others play on, one short, as long as both teams and at least one person remain.
local function checkMissing(match: Match): boolean
	local lastTeam = 0
	for _, p in match.participants do
		if not p.gone and isGone(p) then
			release(match, p)
			lastTeam = p.team
		end
	end
	if lastTeam == 0 or match.phase == "Result" then
		return false -- the result stage counts who is left by itself
	end
	if match.mode == "Practice" then
		beginClosing(match)
		return true
	end
	if match.phase == "Loading" then
		cancel(match, "someone left while loading")
		return true
	end
	local stay1, stay2 = false, false
	for _, p in match.participants do
		if not p.gone then
			stay1 = stay1 or p.team == 1
			stay2 = stay2 or p.team == 2
		end
	end
	local people = countPeople(match)
	if stay1 and stay2 and people > 0 then
		return false
	end
	local decided = MatchRules.decidedWinner(match.scores, Config.WinScore)
	if decided ~= 0 then
		finish(match, decided, false)
	elseif not stay1 and not stay2 then
		cancel(match, "everyone left")
	elseif stay1 and stay2 then
		finish(match, 3 - lastTeam, true) -- only bots are left: the last person's team gives up
	else
		finish(match, if stay1 then 1 else 2, true)
	end
	return true
end

-- Steps ----------------------------------------------------------------------

local function stepLoading(match: Match)
	local waiting: Participant? = nil
	for _, p in match.participants do
		-- Ready = the client sees the arena and the simulation has placed the character.
		if not p.ready or p.root:GetAttribute("RoundSeen") ~= match.roundId then
			waiting = p
			break
		end
	end
	if not waiting then
		beginRound(match, if match.mode == "Practice" then Config.IntroPause else Config.IntroPause + Config.Countdown)
		return
	end
	if time() < match.deadline then
		return
	end
	local why = if waiting.ready then "not placed by simulation" else "no ArenaReady"
	if not match.extended then
		match.extended = true
		match.deadline = time() + Config.LoadTimeoutExtra
		print(`[DD] {match.name} load slow: slot{waiting.slot} {why}, waiting once more`)
	else
		cancel(match, `load timeout, slot{waiting.slot} {why}`)
	end
end

local function playerInSlot(match: Match, slot: number): Player?
	for _, p in match.participants do
		if p.slot == slot and not p.gone then
			return p.player
		end
	end
	return nil
end

-- Console lines and practice events for parries. Compares counters, so nothing is built on quiet frames.
local function watchParries(match: Match)
	for _, disc in match.discs do
		local seq = numberAttribute(disc, "ParrySeq")
		if seq ~= (match.parrySeen[disc] or 0) then
			match.parrySeen[disc] = seq
			local slot = numberAttribute(disc, "AttackSlot")
			print(`[DD] {match.name} parry ok: slot {slot} speed {math.round(numberAttribute(disc, "Speed"))}`)
			local person = playerInSlot(match, slot)
			MatchHooks.parried({ matchName = match.name, mode = match.mode, slot = slot, player = person })
			local player = if match.mode == "Practice" then person else nil
			if player then
				MatchHooks.practiceEvent({ player = player, kind = "Parry" })
			end
		end
	end
	for _, p in match.participants do
		local seq = numberAttribute(p.root, "ParryMissSeq")
		if seq ~= p.missSeen then
			p.missSeen = seq
			if not p.gone then
				print(`[DD] {match.name} parry miss: slot {p.slot}`)
			end
		end
	end
end

-- Practice has no score: a KO of the bot is only reported, and the simulation revives it.
local function watchPracticeHits(match: Match)
	for _, bot in match.participants do
		if bot.player then
			continue
		end
		local seq = numberAttribute(bot.root, "KOSeq")
		if seq == bot.koSeen then
			continue
		end
		bot.koSeen = seq
		local bySlot = numberAttribute(bot.root, "KOBySlot")
		local player = playerInSlot(match, bySlot)
		local kind = if player
			then MatchRules.practiceHit(bySlot, numberAttribute(bot.root, "KOBounces"), bySlot)
			else nil
		if player and kind then
			MatchHooks.practiceEvent({ player = player, kind = kind })
		end
	end
end

-- A disc rests on the person it touched for Config.ParryGrace before it lands (contract 18.1).
local function isStrikePending(match: Match): boolean
	local discs = match.folder:FindFirstChild("Discs")
	for _, disc in if discs then discs:GetChildren() else {} do
		if numberAttribute(disc, "StrikeAt") > 0 then
			return true
		end
	end
	return false
end

local function stepRound(match: Match)
	if time() < match.liveAt then
		return
	end
	if not match.liveLogged then
		match.liveLogged = true
		print(`[DD] {match.name} round {match.roundId} live`)
	end
	watchParries(match)
	if match.mode == "Practice" then
		watchPracticeHits(match)
		return
	end
	if not match.suddenLogged and MatchState.isSudden(match.folder) then
		match.suddenLogged = true
		print(`[DD] {match.name} sudden death`)
	end
	local out1, out2 = true, true
	for _, p in match.participants do
		if not (p.gone or isKnockedOut(match, p)) then
			if p.team == 1 then
				out1 = false
			else
				out2 = false
			end
		end
	end
	if not out1 and not out2 then
		return
	end
	if not (out1 and out2) and isStrikePending(match) then
		return -- both may go out: wait until the other disc has landed or was parried
	end
	local team = 0
	if out1 and out2 then
		print(`[DD] {match.name} round {match.roundId} draw`)
	else
		team = if out1 then 2 else 1
		match.scores[team] += 1
		match.folder:SetAttribute("Score" .. team, match.scores[team])
		print(
			`[DD] {match.name} round {match.roundId} end: team {team} scores ({match.scores[1]}-{match.scores[2]})`
		)
	end
	match.deadline = time() + Config.RoundEndPause
	setPhase(match, "RoundEnd")
	MatchHooks.roundEnded(makeResult(match, team, match.liveAt, false, false))
end

local function stepRoundEnd(match: Match)
	if time() < match.deadline then
		return
	end
	local winner = MatchRules.decidedWinner(match.scores, Config.WinScore)
	if winner ~= 0 then
		finish(match, winner, false)
		return
	end
	match.roundId = takeRoundId()
	beginRound(match, Config.Countdown)
end

local function stepResult(match: Match)
	local votes: { MatchRules.Vote } = {}
	for _, p in match.participants do
		if not p.gone then
			table.insert(votes, { team = p.team, isBot = p.player == nil, agreed = p.agreed })
		end
	end
	local decision = MatchRules.resultDecision(votes, workspace:GetServerTimeNow() >= match.resultEndsAt)
	if decision == "Rematch" then
		beginRematch(match)
	elseif decision == "ToLobby" then
		leaveResult(match)
	end
end

local function hasReturned(match: Match, p: Participant): boolean
	if p.player == nil or p.gone or isGone(p) then
		return true -- bots are deleted, and a respawned character is already in the lobby
	end
	local offset = (p.root.Position - match.exitPos) * Vector3.new(1, 0, 1)
	return offset.Magnitude <= Config.ExitRadius
end

local function cleanup(match: Match)
	matches[match.name] = nil
	arenaTaken[match.arenaIndex] = nil
	match.folder:Destroy() -- first, so the simulation stops looking at this match
	for _, p in match.participants do
		if p.gone then
			continue -- released earlier, and may be in another match by now
		elseif p.player then
			matchOfPlayer[p.player] = nil
		else
			BotService.remove(p.character)
		end
	end
	match.arena:Destroy()
end

local function stepClosing(match: Match)
	local timedOut = time() >= match.deadline
	local stuck: { Player } = {}
	for _, p in match.participants do
		if not hasReturned(match, p) then
			if not timedOut then
				return
			end
			table.insert(stuck, p.player :: Player)
		end
	end
	cleanup(match)
	for _, player in stuck do
		-- The simulation did not move them in time: respawn in the lobby instead of falling.
		respawn(match, player, "not returned in time")
	end
	print(`[DD] {match.name} {if match.mode == "Practice" then "practice closed" else "closed: returned to lobby"}`)
end

local function step()
	for _, match in matches do
		if match.phase == "Closing" then
			stepClosing(match)
		elseif not checkMissing(match) then
			if match.phase == "Loading" then
				stepLoading(match)
			elseif match.phase == "Round" then
				stepRound(match)
			elseif match.phase == "RoundEnd" then
				stepRoundEnd(match)
			elseif match.phase == "Result" then
				stepResult(match)
			end
		end
	end
end

-- Remotes --------------------------------------------------------------------

local function participantOf(match: Match, player: Player): Participant?
	for _, p in match.participants do
		if p.player == player and not p.gone then
			return p
		end
	end
	return nil
end

local function allowReady(player: Player): boolean
	local now = os.clock()
	local window = readyWindows[player]
	if not window then
		readyWindows[player] = { startedAt = now, count = 1 }
		return true
	end
	if now - window.startedAt >= 1 then
		window.startedAt = now
		window.count = 0
	end
	window.count += 1
	return window.count <= READY_PER_SECOND
end

local function onArenaReady(player: Player, matchName: unknown)
	if not allowReady(player) then
		return
	end
	if typeof(matchName) ~= "string" or #matchName > MAX_NAME_LENGTH then
		return
	end
	local match = matchOfPlayer[player]
	if not match or match.name ~= matchName or match.phase ~= "Loading" then
		return
	end
	local p = participantOf(match, player)
	if p then
		p.ready = true
	end
end

local function onMatchRequest(player: Player, action: unknown)
	if not requestLimit.allow(player, os.clock()) then
		return
	end
	local match = matchOfPlayer[player]
	local p = if match then participantOf(match, player) else nil
	if not match or not p or not MatchRules.canRequest(action, match.mode, match.phase, countPeople(match) == 1) then
		return
	end
	if action == "Rematch" then
		p.agreed = true -- step() counts the votes
		match.folder:SetAttribute("Rematch" .. p.slot, true)
	elseif action == "ToLobby" then
		leaveResult(match)
	elseif match.mode == "Practice" then
		beginClosing(match)
	elseif MatchRules.decidedWinner(match.scores, Config.WinScore) == 0 then -- else the result is on its way
		giveUp(match, p)
	end
end

-- Public ---------------------------------------------------------------------

-- Stops a match and sends everyone back to the lobby. Before the result stage it counts as cancelled.
function MatchService.endMatch(matchName: string): boolean
	local match = matches[matchName]
	if not match then
		return false
	end
	if match.phase == "Result" then
		leaveResult(match) -- already decided and reported
	elseif match.phase ~= "Closing" then
		cancel(match, "ended by request")
	end
	return true
end

-- Debug: ends the result stage as if everybody had chosen this.
function MatchService.skipResult(matchName: string, choice: "Rematch" | "ToLobby"): boolean
	local match = matches[matchName]
	if not match or match.phase ~= "Result" then
		return false
	end
	if choice == "Rematch" then
		for _, p in match.participants do
			if not p.gone then
				p.agreed = true
				match.folder:SetAttribute("Rematch" .. p.slot, true)
			end
		end
	else
		leaveResult(match)
	end
	return true
end

-- Switches the bots of a match on or off. Off means standing still.
function MatchService.setBotBrain(matchName: string, enabled: boolean): boolean
	local match = matches[matchName]
	if not match then
		return false
	end
	local found = false
	for _, p in match.participants do
		if p.player == nil and BotService.setBrainEnabled(p.id, enabled) then
			found = true
		end
	end
	return found
end

local function describe(match: Match): string
	local parts = {
		`{match.name} Phase={match.phase} RoundId={match.roundId} Score={match.scores[1]}-{match.scores[2]}`,
	}
	for _, disc in match.discs do
		table.insert(
			parts,
			`disc{disc:GetAttribute("OwnerSlot")}={disc:GetAttribute("State")} b={disc:GetAttribute("Bounces")}`
		)
	end
	for _, p in match.participants do
		table.insert(
			parts,
			`slot{p.slot}={p.id} ready={p.ready} KO={p.root:GetAttribute("KO") == true}{if p.gone then " gone" else ""}`
		)
	end
	table.insert(parts, `mode={match.mode}`)
	if match.phase == "Round" then
		table.insert(parts, string.format("liveIn=%.1f", match.liveAt - time()))
	elseif match.phase == "Result" then
		table.insert(parts, string.format("endsIn=%.1f", match.resultEndsAt - workspace:GetServerTimeNow()))
	end
	return table.concat(parts, " ")
end

-- One line per match, for logs and the debug hook.
function MatchService.getState(matchName: string?): string
	if matchName then
		local match = matches[matchName]
		return if match then describe(match) else "no match " .. matchName
	end
	local lines: { string } = {}
	for _, match in matches do
		table.insert(lines, describe(match))
	end
	table.sort(lines)
	return if #lines > 0 then table.concat(lines, "\n") else "no matches"
end

function MatchService.start()
	if started then
		return
	end
	started = true
	ReplicatedStorage.Shared.Remotes.ArenaReady.OnServerEvent:Connect(onArenaReady)
	ReplicatedStorage.Shared.Remotes.MatchRequest.OnServerEvent:Connect(onMatchRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		readyWindows[player] = nil -- the match itself notices the missing player in step()
		requestLimit.forget(player)
	end)
	RunService.PostSimulation:Connect(step)
end

return MatchService
