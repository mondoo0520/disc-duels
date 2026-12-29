--!strict
-- Match lifecycle: arena clone, discs, match folder, phases, score, cleanup.
-- Runs outside the simulation. It writes only the match folder and never touches a
-- character or a disc after parenting it; the simulation reads the folder and does that.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BotBrain = require(script.Parent.BotBrain)
local BotService = require(script.Parent.BotService)
local Config = require(ReplicatedStorage.Shared.Config)
local MatchState = require(ReplicatedStorage.Simulation.MatchState)

local SLOT_COUNT = 4
local READY_PER_SECOND = 2
local MAX_NAME_LENGTH = 20
local DEFAULT_ARENA = "Arena1"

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
	missSeen: number, -- last ParryMissSeq that was logged
}

type Match = {
	name: string,
	arenaIndex: number,
	folder: Folder,
	arena: Model,
	discs: { BasePart },
	parrySeen: { number }, -- last logged ParrySeq, same order as discs
	participants: { Participant },
	mode: string,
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
	exitPos: Vector3,
}

type RateWindow = { startedAt: number, count: number }

export type ResultParticipant = {
	id: number,
	slot: number,
	team: number,
	isBot: boolean,
	gone: boolean, -- left the match
	ko: boolean, -- knocked out in the last round
	koBySlot: number, -- slot whose attack did it, 0 when none (or a forced KO)
	koBounces: number, -- wall bounces of that attack
}

-- Handed to onRoundEnded and onMatchEnded. Frozen, because all listeners share it.
export type Result = {
	matchName: string,
	mode: string, -- "1v1"
	isBotMatch: boolean,
	roundId: number, -- the round that ended, or the last one of the match
	winner: number, -- team, 0 for a draw or a cancelled match
	scores: { number },
	participants: { ResultParticipant },
	duration: number, -- seconds since this round (or the first round of the match) went live
	forfeit: boolean, -- decided because a team left
	cancelled: boolean, -- nobody won: load timeout, everyone left, ended by request
}

type Listener = (result: Result) -> ()

local MatchService = {}

local matches: { [string]: Match } = {}
local matchOfPlayer: { [Player]: Match } = {}
local arenaTaken: { [number]: boolean } = {}
local readyWindows: { [Player]: RateWindow } = {}
local roundListeners: { Listener } = {}
local matchListeners: { Listener } = {}
local nextMatchNumber = 1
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

local function setPhase(match: Match, phase: string)
	match.phase = phase
	match.folder:SetAttribute("Phase", phase)
end

-- Results --------------------------------------------------------------------

local function addListener(list: { Listener }, fn: Listener): () -> ()
	table.insert(list, fn)
	return function()
		local index = table.find(list, fn)
		if index then
			table.remove(list, index)
		end
	end
end

-- Server-only hooks for rewards, quests, streaks, leaderboards and analytics.
-- Both return a function that removes the listener.
function MatchService.onRoundEnded(fn: Listener): () -> ()
	return addListener(roundListeners, fn)
end

function MatchService.onMatchEnded(fn: Listener): () -> ()
	return addListener(matchListeners, fn)
end

-- Deferred: a listener's error or yield never reaches the match loop.
local function notify(
	list: { Listener },
	match: Match,
	winner: number,
	since: number,
	forfeit: boolean,
	cancelled: boolean
)
	if #list == 0 then
		return
	end
	local participants: { ResultParticipant } = {}
	for i, p in match.participants do
		local ko = p.root:GetAttribute("KO") == true and p.root:GetAttribute("RoundSeen") == match.roundId
		participants[i] = table.freeze({
			id = p.id,
			slot = p.slot,
			team = p.team,
			isBot = p.player == nil,
			gone = p.gone,
			ko = ko,
			koBySlot = if ko then (p.root:GetAttribute("KOBySlot") :: number?) or 0 else 0,
			koBounces = if ko then (p.root:GetAttribute("KOBounces") :: number?) or 0 else 0,
		})
	end
	local result: Result = table.freeze({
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
	for _, fn in list do
		task.defer(fn, result)
	end
end

-- Building -------------------------------------------------------------------

local function floorTop(arena: Model): number
	local top = -math.huge
	for _, part in (arena :: any).Floor:GetChildren() do
		if part:IsA("BasePart") then
			top = math.max(top, part.Position.Y + part.Size.Y / 2)
		end
	end
	return top
end

local function countWalls(arena: Model): number
	local count = 0
	for _, inst in (arena :: any).Walls:GetDescendants() do
		if inst:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local function createDisc(slot: number, position: Vector3): BasePart
	local disc = (ServerStorage.Templates :: any).Disc:Clone() :: BasePart
	disc.Name = "Disc"
	disc.CFrame = CFrame.new(position)
	disc:SetAttribute("OwnerSlot", slot)
	disc:SetAttribute("AttackSlot", slot)
	disc:SetAttribute("State", "Held")
	disc:SetAttribute("Dir", Vector3.new(0, 0, -1))
	disc:SetAttribute("Speed", 0)
	disc:SetAttribute("Bounces", 0)
	disc:SetAttribute("MaxBounces", Config.MaxBounces)
	disc:SetAttribute("RoundSeen", 0)
	disc:SetAttribute("ThrowSeq", 0)
	disc:SetAttribute("BounceSeq", 0)
	disc:SetAttribute("ParrySeq", 0)
	disc:SetAttribute("HitSeq", 0)
	return disc
end

local function flatLook(cframe: CFrame): Vector3
	local look = cframe.LookVector * Vector3.new(1, 0, 1)
	return if look.Magnitude > 0.001 then look.Unit else Vector3.new(0, 0, -1)
end

-- Starts a 1v1 against a bot. Difficulty 1..3 (default 1); with brain = false the bot only stands.
-- Returns the match name, or nil and a reason.
function MatchService.startBotMatch(player: Player, difficulty: number?, brain: boolean?): (string?, string?)
	if not started then
		return nil, "service not started"
	end
	if matchOfPlayer[player] then
		return nil, "already in a match"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not (character and character:IsDescendantOf(workspace))
		or not (root and root:IsA("BasePart"))
		or not (humanoid and humanoid.Health > 0)
	then
		return nil, "character not ready"
	end
	local arenaTemplate = ServerStorage.Arenas:FindFirstChild(DEFAULT_ARENA)
	if not (arenaTemplate and arenaTemplate:IsA("Model")) or not BotService.hasTemplate() then
		return nil, "missing template"
	end
	local arenaIndex = freeArenaIndex()
	if not arenaIndex then
		return nil, "all arenas are in use"
	end

	local name = "M" .. nextMatchNumber
	nextMatchNumber += 1

	local arena = arenaTemplate:Clone()
	arena.Name = name
	arena.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local center = Config.ArenaOrigin + Vector3.new((arenaIndex - 1) * Config.ArenaSpacing, 0, 0)
	arena:PivotTo(CFrame.new(center))
	local groundY = floorTop(arena)
	local discY = groundY + Config.DiscHeight

	local folder = Instance.new("Folder")
	folder.Name = name
	local spawnPositions: { Vector3 } = {}
	local faces: { Vector3 } = {}
	for slot = 1, SLOT_COUNT do
		local marker = (arena :: any).Spawns["Spawn" .. slot]
		local cframe: CFrame = if marker:IsA("Attachment") then marker.WorldCFrame else marker.CFrame
		spawnPositions[slot] = Vector3.new(cframe.X, groundY + Config.RootHeight, cframe.Z)
		faces[slot] = flatLook(cframe)
		folder:SetAttribute("Spawn" .. slot, spawnPositions[slot])
		folder:SetAttribute("Face" .. slot, faces[slot])
		folder:SetAttribute("Slot" .. slot, 0)
		folder:SetAttribute("Team" .. slot, 0)
	end

	local bot, botId = BotService.create(CFrame.lookAlong(spawnPositions[2], faces[2]))
	local participants: { Participant } = {
		{
			slot = 1,
			team = 1,
			id = player.UserId,
			player = player,
			character = character,
			root = root,
			humanoid = humanoid,
			ready = false,
			gone = false,
			missSeen = (root:GetAttribute("ParryMissSeq") :: number?) or 0, -- keeps counting across matches
		},
		{
			slot = 2,
			team = 2,
			id = botId,
			player = nil,
			character = bot,
			root = (bot :: any).HumanoidRootPart,
			humanoid = (bot :: any).Humanoid,
			ready = true,
			gone = false,
			missSeen = 0,
		},
	}

	local discsModel = Instance.new("Model")
	discsModel.Name = "Discs"
	discsModel.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local discs: { BasePart } = {}
	local parrySeen: { number } = {}
	for _, p in participants do
		folder:SetAttribute("Slot" .. p.slot, p.id)
		folder:SetAttribute("Team" .. p.slot, p.team)
		local at = spawnPositions[p.slot]
		local disc = createDisc(p.slot, Vector3.new(at.X, discY, at.Z))
		disc.Parent = discsModel
		table.insert(discs, disc)
		table.insert(parrySeen, 0)
	end
	discsModel.Parent = folder

	local roundId = takeRoundId()
	local exitPos = exitPosition()
	folder:SetAttribute("RoundId", roundId)
	folder:SetAttribute("LiveAt", 0)
	folder:SetAttribute("SuddenAt", 0)
	folder:SetAttribute("LiveAtClock", 0)
	folder:SetAttribute("SuddenAtClock", 0)
	folder:SetAttribute("ExitPos", exitPos)
	folder:SetAttribute("Score1", 0)
	folder:SetAttribute("Score2", 0)
	folder:SetAttribute("DiscY", discY)
	folder:SetAttribute("WallCount", countWalls(arena))
	folder:SetAttribute("Winner", 0)
	local botLevel = BotBrain.sanitizeDifficulty(difficulty)
	folder:SetAttribute("BotLevel", botLevel)

	local match: Match = {
		name = name,
		arenaIndex = arenaIndex,
		folder = folder,
		arena = arena,
		discs = discs,
		parrySeen = parrySeen,
		participants = participants,
		mode = "1v1",
		isBotMatch = true,
		phase = "Loading",
		roundId = roundId,
		scores = { 0, 0 },
		liveAt = 0,
		liveLogged = false,
		suddenLogged = false,
		firstLiveAt = 0,
		deadline = time() + Config.LoadTimeout,
		extended = false,
		exitPos = exitPos,
	}
	setPhase(match, "Loading")
	matches[name] = match
	matchOfPlayer[player] = match
	arenaTaken[arenaIndex] = true

	-- The match folder goes in last: once it exists, the simulation moves people in.
	arena.Parent = workspace.Arenas
	BotService.place(bot)
	folder.Parent = workspace.Matches
	BotService.startBrain({
		botId = botId,
		slot = 2,
		folder = folder,
		walls = (arena :: any).Walls,
		center = center,
		spawnAt = spawnPositions[2],
		discs = discs,
		difficulty = botLevel,
		enabled = brain ~= false,
	})

	print(`[DD] {name} start: slot1={player.UserId} slot2={botId} arena={DEFAULT_ARENA}`)
	return name, nil
end

-- Phases ---------------------------------------------------------------------

local function beginRound(match: Match, extraDelay: number)
	local now = time()
	local clockOffset = workspace:GetServerTimeNow() - now
	local liveAt = now + extraDelay + Config.Countdown
	local suddenAt = liveAt + Config.SuddenDeathAfter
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

local function finish(match: Match, winner: number, forfeit: boolean)
	match.folder:SetAttribute("Winner", winner)
	print(`[DD] {match.name} over: team {winner} wins {match.scores[1]}-{match.scores[2]}`)
	beginClosing(match)
	notify(matchListeners, match, winner, match.firstLiveAt, forfeit, false)
end

local function cancel(match: Match, reason: string)
	print(`[DD] {match.name} cancelled: {reason}`)
	beginClosing(match)
	notify(matchListeners, match, 0, match.firstLiveAt, false, true)
end

local function decidedWinner(match: Match): number
	if match.scores[1] >= Config.WinScore then
		return 1
	elseif match.scores[2] >= Config.WinScore then
		return 2
	end
	return 0
end

local function isGone(p: Participant): boolean
	local player = p.player
	if player and (player.Parent ~= Players or player.Character ~= p.character) then
		return true
	end
	return not p.root:IsDescendantOf(workspace) or p.humanoid.Health <= 0
end

-- KO only counts when the simulation has already reset this participant for this round.
local function isOut(match: Match, p: Participant): boolean
	return p.gone or (p.root:GetAttribute("KO") == true and p.root:GetAttribute("RoundSeen") == match.roundId)
end

-- Marks missing participants. Returns true when a whole team left and the match was closed.
local function checkForfeit(match: Match): boolean
	local stay1, stay2 = false, false
	for _, p in match.participants do
		if not p.gone and isGone(p) then
			p.gone = true
			print(`[DD] {match.name} forfeit: slot{p.slot}={p.id}`)
		end
		if not p.gone then
			if p.team == 1 then
				stay1 = true
			else
				stay2 = true
			end
		end
	end
	if stay1 and stay2 then
		return false
	end
	local decided = decidedWinner(match)
	if decided ~= 0 then
		finish(match, decided, false)
	elseif stay1 then
		finish(match, 1, true)
	elseif stay2 then
		finish(match, 2, true)
	else
		cancel(match, "everyone left")
	end
	return true
end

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
		beginRound(match, Config.IntroPause)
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

-- Console lines for parries. Compares counters, so nothing is built on quiet frames.
local function logParries(match: Match)
	for i, disc in match.discs do
		local seq = (disc:GetAttribute("ParrySeq") :: number?) or 0
		if seq ~= match.parrySeen[i] then
			match.parrySeen[i] = seq
			local speed = math.round((disc:GetAttribute("Speed") :: number?) or 0)
			print(`[DD] {match.name} parry ok: slot {disc:GetAttribute("AttackSlot")} speed {speed}`)
		end
	end
	for _, p in match.participants do
		local seq = (p.root:GetAttribute("ParryMissSeq") :: number?) or 0
		if seq ~= p.missSeen then
			p.missSeen = seq
			print(`[DD] {match.name} parry miss: slot {p.slot}`)
		end
	end
end

local function stepRound(match: Match)
	if time() < match.liveAt then
		return
	end
	if not match.liveLogged then
		match.liveLogged = true
		print(`[DD] {match.name} round {match.roundId} live`)
	end
	logParries(match)
	if not match.suddenLogged and MatchState.isSudden(match.folder) then
		match.suddenLogged = true
		print(`[DD] {match.name} sudden death`)
	end
	local out1, out2 = true, true
	for _, p in match.participants do
		if not isOut(match, p) then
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
	notify(roundListeners, match, team, match.liveAt, false, false)
end

local function stepRoundEnd(match: Match)
	if time() < match.deadline then
		return
	end
	local winner = decidedWinner(match)
	if winner ~= 0 then
		finish(match, winner, false)
		return
	end
	match.roundId = takeRoundId()
	beginRound(match, 0)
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
		if p.player then
			matchOfPlayer[p.player] = nil
		else
			BotService.remove(p.character)
		end
	end
	match.arena:Destroy()
end

local function stepClosing(match: Match)
	local timedOut = time() >= match.deadline
	local stuck: { Player }? = nil
	for _, p in match.participants do
		if not hasReturned(match, p) then
			if not timedOut then
				return
			end
			local list: { Player } = stuck or {}
			table.insert(list, p.player :: Player)
			stuck = list
		end
	end
	cleanup(match)
	if stuck then
		-- The simulation did not move them in time: respawn in the lobby instead of falling.
		for _, player in stuck do
			warn(`[DD] {match.name} respawning {player.UserId}: not returned in time`)
			task.spawn(function()
				local ok, err = pcall(function()
					player:LoadCharacterAsync()
				end)
				if not ok then
					warn("[DD] respawn failed:", err)
				end
			end)
		end
	end
	print(`[DD] {match.name} closed: returned to lobby`)
end

local function step()
	for _, match in matches do
		if match.phase == "Closing" then
			stepClosing(match)
		elseif not checkForfeit(match) then
			if match.phase == "Loading" then
				stepLoading(match)
			elseif match.phase == "Round" then
				stepRound(match)
			elseif match.phase == "RoundEnd" then
				stepRoundEnd(match)
			end
		end
	end
end

-- Remote ---------------------------------------------------------------------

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
	for _, p in match.participants do
		if p.player == player then
			p.ready = true
		end
	end
end

-- Public ---------------------------------------------------------------------

-- Cancels a match and sends everyone back to the lobby.
function MatchService.endMatch(matchName: string): boolean
	local match = matches[matchName]
	if not match then
		return false
	end
	if match.phase ~= "Closing" then
		cancel(match, "ended by request")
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
		table.insert(parts, `slot{p.slot}={p.id} ready={p.ready} KO={p.root:GetAttribute("KO") == true}`)
	end
	if match.phase == "Round" then
		table.insert(parts, string.format("liveIn=%.1f", match.liveAt - time()))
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
	Players.PlayerRemoving:Connect(function(player: Player)
		readyWindows[player] = nil -- the match itself notices the missing player in step()
	end)
	RunService.PostSimulation:Connect(step)
end

return MatchService
