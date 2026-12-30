--!strict
-- The only module that touches player data stores. One profile per player in memory, claimed with a
-- session lock, saved every minute, on leave and on shutdown. A failed load never overwrites anything:
-- the player plays without a profile and loading is tried again in the background.
-- Stored value: { data = Profile, lock = { id, at }? }.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics)
local Profile = require(script.Parent.Profile)
local RewardRules = require(script.Parent.RewardRules)

-- Tests never touch live data. Studio: the text attribute TestStore on ServerStorage picks another, empty store, to
-- start as somebody who has never played.
local STORE_NAME = "DD_Profile_v1"
	.. (if RunService:IsStudio() then "_Studio" .. tostring(ServerStorage:GetAttribute("TestStore") or "") else "")
local KEY_PREFIX = "p_"
local AUTOSAVE = 60
local LOCK_STALE = 180 -- three missed saves: the server that held the lock is dead
local LOCK_TRIES = 7 -- the old server may still be saving
local LOCK_WAIT = 5
local ATTEMPTS = 4 -- per read or write, waiting 1, 2, 4 seconds in between
local RELOAD_WAIT = 30 -- between background loads after a failed one
local CLOSE_LIMIT = 25
local LAST_SAVE_WAITS = { 10, 20, 40 } -- when the last save failed: about 100 seconds with the attempts

-- One atomic read-modify-write. `transform` returning nil leaves the key alone. May yield and may error.
export type Store = {
	update: (key: string, userId: number, transform: (old: any) -> any) -> (),
}

type Listener = (player: Player, profile: Profile.Profile) -> ()
type ReleaseListener = (player: Player, isClosing: boolean) -> ()

type Session = {
	player: Player,
	key: string,
	userId: number,
	lockId: string, -- per session, so a quick rejoin to the same server also waits for the last save
	state: "Loading" | "Ready" | "Failed" | "Releasing",
	left: boolean,
	busy: boolean, -- a write is running
	profile: Profile.Profile?, -- frozen; replaced by every update
}

local DataService = {}

local sessions: { [Player]: Session } = {}
local loadedListeners: { Listener } = {}
local changedListeners: { Listener } = {}
local releaseListeners: { ReleaseListener } = {}
local store: Store? = nil
local started = false
local closing = false
local updating = false

-- Stores ---------------------------------------------------------------------

local function newMemoryStore(): Store
	local values: { [string]: any } = {}
	return {
		update = function(key: string, _userId: number, transform: (old: any) -> any)
			local new = transform(Profile.copy(values[key]))
			if new ~= nil then
				values[key] = Profile.copy(new)
			end
		end,
	}
end

local function openStore(): Store
	local dataStore: any = nil
	local ok, err: any = pcall(function()
		dataStore = DataStoreService:GetDataStore(STORE_NAME)
		if RunService:IsStudio() then
			dataStore:GetAsync("probe") -- errors when Studio has no API access
		end
	end)
	if not ok and RunService:IsStudio() then
		print("[DD] data: memory fallback")
		return newMemoryStore()
	end
	return {
		update = function(key: string, userId: number, transform: (old: any) -> any)
			if not dataStore then
				error(err)
			end
			dataStore:UpdateAsync(key, function(old: any): (any, { number }?)
				local new = transform(old)
				if new == nil then
					return nil, nil
				end
				return new, { userId } -- ties the key to the player for erasure requests
			end)
		end,
	}
end

-- Runs one update with retries. `stop` ends the retries early. Returns false and the last error.
local function tryUpdate(session: Session, transform: (old: any) -> any, stop: (() -> boolean)?): (boolean, string?)
	local delay = 1
	local lastError = "no store"
	for attempt = 1, ATTEMPTS do
		local current = store
		if current then
			local ok, err: any = pcall(current.update, session.key, session.userId, transform)
			if ok then
				return true, nil
			end
			lastError = tostring(err)
		end
		if attempt == ATTEMPTS or (stop and stop()) then
			break
		end
		task.wait(delay)
		delay *= 2
	end
	return false, lastError
end

-- Attributes and listeners ---------------------------------------------------

local function writeAttributes(player: Player, profile: Profile.Profile)
	local level, inLevel, toNext = RewardRules.level(profile.xp)
	player:SetAttribute("Coins", profile.coins)
	player:SetAttribute("Level", level)
	player:SetAttribute("Xp", inLevel)
	player:SetAttribute("XpToNext", toNext)
	player:SetAttribute("Streak", profile.streak)
	player:SetAttribute("Wins", profile.wins)
end

local function register<T>(list: { T }, fn: T): () -> ()
	table.insert(list, fn)
	return function()
		local index = table.find(list, fn)
		if index then
			table.remove(list, index)
		end
	end
end

-- task.spawn: a listener's error stays its own, and it has run up to its first yield when this returns.
-- Reads the profile for each one, because a listener may have updated it.
local function notify(list: { Listener }, session: Session)
	for _, fn in table.clone(list) do
		local profile = session.profile
		if profile then
			task.spawn(fn, session.player, profile)
		end
	end
end

-- Session --------------------------------------------------------------------

local function exists(kind: string, id: string): boolean
	return Cosmetics.exists(kind :: any, id)
end

local function fail(session: Session, reason: string)
	session.state = "Failed"
	session.profile = nil
	session.player:SetAttribute("DataReady", false)
	warn(`[DD] data: {session.key} not loaded, playing without saves: {reason}`)
end

-- Writes the profile, or with `release` writes it one last time and gives up the lock.
-- The second value is true when the store failed, so trying again makes sense.
local function write(session: Session, release: boolean): (boolean, boolean)
	while session.busy do
		task.wait(0.1)
	end
	if not session.profile or not (session.state == "Ready" or release) then
		return false, false
	end
	session.busy = true
	local lost = false
	local ok, err = tryUpdate(session, function(old: any): any
		local lock = if type(old) == "table" then old.lock else nil
		lost = old ~= nil and not (type(lock) == "table" and lock.id == session.lockId)
		local profile = session.profile
		if lost or not profile then
			return nil -- another server owns the data now
		end
		local now = os.time()
		local data = Profile.copy(profile)
		data.lastSeen = now
		return { data = data, lock = if release then nil else { id = session.lockId, at = now } }
	end)
	session.busy = false
	if not ok then
		warn(`[DD] data: save of {session.key} failed: {err}`)
		return false, true
	end
	if lost then
		if release then
			warn(`[DD] data: last save of {session.key} skipped, the lock is gone`)
		else
			fail(session, "the lock was taken by another server")
		end
		return false, false
	end
	return true, false
end

-- The last save has no autosave after it, so it outlasts a short outage. Not during a shutdown.
local function writeLast(session: Session): boolean
	local saved, again = write(session, true)
	for _, delay in LAST_SAVE_WAITS do
		if not again or closing then
			break
		end
		local wakeAt = os.clock() + delay
		while os.clock() < wakeAt and not closing do
			task.wait(0.5)
		end
		saved, again = write(session, true)
	end
	return saved
end

-- Claims the lock and reads the profile in one atomic step.
local function load(session: Session, lockTries: number)
	session.state = "Loading"
	while not store do
		task.wait(0.1)
	end
	local function hasLeft(): boolean
		return session.left
	end
	local profile: Profile.Profile? = nil
	local problem: string? = nil
	local locked = false
	local function claim(old: any): any
		profile, problem, locked = nil, nil, false
		local now = os.time()
		if old ~= nil then
			if type(old) ~= "table" or type(old.data) ~= "table" then
				problem = "stored value has no profile"
				return nil
			end
			local lock = old.lock
			if
				type(lock) == "table"
				and lock.id ~= session.lockId
				and type(lock.at) == "number"
				and now - lock.at < LOCK_STALE
			then
				locked, problem = true, "locked by another session"
				return nil
			end
		end
		profile, problem = Profile.fromStored(if old then old.data else nil, now, exists)
		if not profile then
			return nil
		end
		return { data = Profile.copy(profile), lock = { id = session.lockId, at = now } }
	end
	for try = 1, lockTries do
		local ok, err = tryUpdate(session, claim, hasLeft)
		if not ok then
			profile, problem, locked = nil, err, false
		end
		if not locked or try == lockTries or session.left then
			break
		end
		task.wait(LOCK_WAIT)
	end

	local loaded = profile
	if not loaded then
		fail(session, problem or "unknown")
		return
	end
	session.profile = Profile.freeze(loaded)
	if session.left then
		return -- release() is waiting for this and gives the lock back
	end
	session.state = "Ready"
	writeAttributes(session.player, loaded)
	session.player:SetAttribute("DataReady", true)
	print(`[DD] data: {session.key} loaded, {loaded.coins} coins, {loaded.matches} matches`)
	notify(loadedListeners, session)
end

-- Last save. The second call for the same session does nothing.
local function release(session: Session)
	if session.left then
		return
	end
	if session.state == "Ready" then
		for _, fn in table.clone(releaseListeners) do
			task.spawn(fn, session.player, closing) -- the last chance to update
		end
	end
	session.left = true
	while session.state == "Loading" and not session.profile do
		task.wait(0.1)
	end
	if session.profile then
		session.state = "Releasing"
		if writeLast(session) then
			print(`[DD] data: {session.key} saved and released`)
		end
	end
	sessions[session.player] = nil
end

local function open(player: Player)
	if sessions[player] or closing then
		return
	end
	local session: Session = {
		player = player,
		key = KEY_PREFIX .. player.UserId,
		userId = player.UserId,
		lockId = HttpService:GenerateGUID(false),
		state = "Loading",
		left = false,
		busy = false,
		profile = nil,
	}
	sessions[player] = session
	player:SetAttribute("DataReady", false)
	writeAttributes(player, Profile.default())
	load(session, LOCK_TRIES)
	task.wait(if session.state == "Failed" then RELOAD_WAIT else AUTOSAVE - session.userId % 20) -- spread out
	while not session.left do
		if session.state == "Ready" then
			write(session, false)
		elseif session.state == "Failed" then
			load(session, 1)
		end
		task.wait(if session.state == "Failed" then RELOAD_WAIT else AUTOSAVE)
	end
end

local function closeAll()
	closing = true
	for _, session in table.clone(sessions :: any) :: { [Player]: Session } do
		task.spawn(release, session)
	end
	local deadline = os.clock() + CLOSE_LIMIT
	while next(sessions) ~= nil and os.clock() < deadline do
		task.wait(0.1)
	end
end

-- API ------------------------------------------------------------------------

-- nil until the data is loaded, and while it could not be loaded. The table is frozen.
function DataService.get(player: Player): Profile.Profile?
	local session = sessions[player]
	return if session and session.state == "Ready" then session.profile else nil
end

-- The only way to change a profile. `fn` gets a draft and must not yield, error, or call update itself;
-- if it does, nothing changes and this returns false.
function DataService.update(player: Player, fn: (profile: Profile.Profile) -> ()): boolean
	local session = sessions[player]
	local current = DataService.get(player)
	if not session or not current then
		return false
	end
	if updating then
		warn("[DD] data: update inside update refused")
		return false
	end
	local draft = Profile.copy(current)
	updating = true
	local thread = coroutine.create(fn)
	local ok, err: any = coroutine.resume(thread, draft)
	updating = false
	if coroutine.status(thread) ~= "dead" then
		ok, err = false, "the function yielded"
		pcall(coroutine.close, thread)
	end
	if not ok then
		warn(`[DD] data: update failed: {err}`)
		return false
	end
	local profile = Profile.freeze(draft)
	session.profile = profile
	writeAttributes(player, profile)
	notify(changedListeners, session)
	return true
end

-- Also called at once for everyone who is already loaded. Comes again for a player whose data was
-- taken by another server and loaded anew.
function DataService.onLoaded(fn: Listener): () -> ()
	for player, session in table.clone(sessions :: any) :: { [Player]: Session } do
		if session.state == "Ready" and session.profile then
			task.spawn(fn, player, session.profile)
		end
	end
	return register(loadedListeners, fn)
end

function DataService.onChanged(fn: Listener): () -> ()
	return register(changedListeners, fn)
end

-- Just before the last save of a loaded player. `fn` may still call update, but not after yielding.
-- `isClosing` is true when the server shuts down.
function DataService.onReleasing(fn: ReleaseListener): () -> ()
	return register(releaseListeners, fn)
end

-- Saves now and waits. True only when the current data is stored.
function DataService.save(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.state == "Ready" and (write(session, false))
end

-- `injected` replaces the data store.
function DataService.start(injected: Store?)
	if started then
		return
	end
	started = true
	if injected then
		store = injected
	else
		task.spawn(function()
			store = openStore()
		end)
	end
	Players.PlayerAdded:Connect(open)
	Players.PlayerRemoving:Connect(function(player: Player)
		local session = sessions[player]
		if session then
			release(session)
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(open, player)
	end
	game:BindToClose(closeAll)
end

return DataService
