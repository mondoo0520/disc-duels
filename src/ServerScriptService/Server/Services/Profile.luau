--!strict
-- Shape of a saved profile: defaults, migration between versions, repair of broken values.
-- Pure: no instances, no clock. DataService is the only one that stores it.

export type QuestState = { progress: number, claimed: boolean }
export type DailyQuest = { id: string, progress: number, claimed: boolean }
export type Quests = {
	starter: { [string]: QuestState },
	daily: { day: number, list: { DailyQuest } },
}

-- `claimed` holds keys like "free_3" (Defs.Seasons.key), `endless` counts the rewards taken after the last level.
export type SeasonState = { xp: number, claimed: { [string]: boolean }, endless: number }

export type Profile = {
	version: number,
	coins: number,
	xp: number, -- total
	wins: number,
	losses: number,
	matches: number,
	streak: number,
	bestStreak: number,
	owned: { [string]: boolean }, -- bought with coins
	equip: { Disc: string, Trail: string, KO: string, Skill: string, Emote: string },
	quests: Quests,
	botDay: { day: number, matches: number },
	receipts: { string }, -- oldest first
	stats: { [string]: number },
	settings: { [string]: any }, -- booleans, numbers and strings only
	onboarding: { [string]: boolean }, -- first-session steps already reported
	seasons: { [string]: SeasonState }, -- battle pass progress by season id
	boost: number, -- reached step of the experience chain
	rebirth: number,
	bestLevel: number, -- before rebirths: level rewards stay open
	boxLevel: number, -- boxes were handed out up to this level
	boxes: { Skill: number, Emote: number }, -- not opened yet
	gifts: Gifts,
	firstSeen: number,
	lastSeen: number,
}

-- Gifts: passes somebody gave me, and bought gifts that have not reached anybody yet.
export type GiftEntry = { id: string, key: string } -- PurchaseId and product key
export type Gifts = { passes: { [string]: boolean }, locker: { GiftEntry } }

export type Exists = (kind: string, id: string) -> boolean
export type Migration = (data: any) -> ()

local Profile = {}

Profile.VERSION = 3
Profile.MAX_RECEIPTS = 50

local MAX_NUMBER = 1e12
local MAX_ID_LENGTH = 64
local MAX_ENTRIES = 200 -- per free-form table

-- [n] turns version n into n + 1, in place.
local MIGRATIONS: { [number]: Migration } = {
	[1] = function(data) -- battle pass
		data.seasons = {}
	end,
	[2] = function(data) -- skills, dances, boxes, rebirths, experience chain, gifts
		data.boost, data.rebirth, data.bestLevel = 0, 0, 0
		data.boxLevel = 1 -- old players get the boxes of all their levels on the first visit
		data.boxes = { Skill = 0, Emote = 0 }
		data.gifts = { passes = {}, locker = {} }
	end,
}

function Profile.default(): Profile
	return {
		version = Profile.VERSION,
		coins = 0,
		xp = 0,
		wins = 0,
		losses = 0,
		matches = 0,
		streak = 0,
		bestStreak = 0,
		owned = {},
		equip = { Disc = "disc_default", Trail = "trail_default", KO = "ko_default", Skill = "skill_dash", Emote = "emote_default" },
		quests = { starter = {}, daily = { day = 0, list = {} } },
		botDay = { day = 0, matches = 0 },
		receipts = {},
		stats = { parries = 0, bounceHits = 0, roundWins = 0 },
		settings = {},
		onboarding = {},
		seasons = {},
		boost = 0,
		rebirth = 0,
		bestLevel = 0,
		boxLevel = 1,
		boxes = { Skill = 0, Emote = 0 },
		gifts = { passes = {}, locker = {} },
		firstSeen = 0,
		lastSeen = 0,
	}
end

-- Deep copy, never frozen.
function Profile.copy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local out: any = {}
	for key, item in value :: any do
		out[key] = Profile.copy(item)
	end
	return out
end

function Profile.freeze<T>(value: T): T
	if type(value) == "table" then
		for _, item in value :: any do
			Profile.freeze(item)
		end
		if not table.isfrozen(value :: any) then
			table.freeze(value :: any)
		end
	end
	return value
end

-- Back to a new player, but receipts stay so that no purchase is granted twice, and so does what Robux paid for.
-- For DataService.update(player, Profile.reset).
function Profile.reset(profile: Profile)
	local receipts, firstSeen = profile.receipts, profile.firstSeen
	local boost, gifts = profile.boost, profile.gifts
	table.clear(profile :: any)
	for key, value in Profile.default() :: any do
		(profile :: any)[key] = value
	end
	profile.receipts = receipts
	profile.boost, profile.gifts = boost, gifts
	profile.firstSeen = firstSeen
end

-- Repair ---------------------------------------------------------------------

local function count(value: any): number
	if type(value) ~= "number" or value ~= value or value < 0 then
		return 0
	end
	return math.floor(math.min(value, MAX_NUMBER))
end

local function tableOf(value: any): any
	return if type(value) == "table" then value else {}
end

local function isId(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= MAX_ID_LENGTH
end

-- Copies string keys whose value passes `keep`.
local function pick(source: any, keep: (value: any) -> boolean): { [string]: any }
	local out: { [string]: any } = {}
	local entries = 0
	for key, value in tableOf(source) do
		if isId(key) and keep(value) and entries < MAX_ENTRIES then
			out[key] = value
			entries += 1
		end
	end
	return out
end

local function isTrue(value: any): boolean
	return value == true
end

local function isSetting(value: any): boolean
	return type(value) == "boolean"
		or (type(value) == "number" and value == value and math.abs(value) < math.huge)
		or (type(value) == "string" and #value <= 200)
end

-- Always returns a complete profile. Unknown bought ids are kept (an item that is missing from the
-- catalog for one release must not be lost); an unknown equipped id falls back to the default.
function Profile.repair(data: any, exists: Exists): Profile
	local out = Profile.default()
	for _, key in { "coins", "xp", "wins", "losses", "matches", "streak", "bestStreak", "firstSeen", "lastSeen", "boost", "rebirth", "bestLevel" } do
		(out :: any)[key] = count(data[key])
	end
	out.bestStreak = math.max(out.bestStreak, out.streak)
	out.owned = pick(data.owned, isTrue)
	local equip = tableOf(data.equip)
	for kind in pairs(Profile.default().equip :: any) do
		if isId(equip[kind]) and exists(kind, equip[kind]) then
			(out.equip :: any)[kind] = equip[kind]
		end
	end

	local quests = tableOf(data.quests)
	for id, state in tableOf(quests.starter) do
		if isId(id) and type(state) == "table" then
			out.quests.starter[id] = { progress = count(state.progress), claimed = state.claimed == true }
		end
	end
	local daily = tableOf(quests.daily)
	out.quests.daily.day = count(daily.day)
	for _, state in ipairs(tableOf(daily.list)) do
		if type(state) == "table" and isId(state.id) and #out.quests.daily.list < 10 then
			table.insert(
				out.quests.daily.list,
				{ id = state.id, progress = count(state.progress), claimed = state.claimed == true }
			)
		end
	end

	local botDay = tableOf(data.botDay)
	out.botDay = { day = count(botDay.day), matches = count(botDay.matches) }

	local receipts: { string } = {}
	for _, id in ipairs(tableOf(data.receipts)) do
		if type(id) == "string" and #id > 0 then
			table.insert(receipts, id)
		end
	end
	for i = math.max(1, #receipts - Profile.MAX_RECEIPTS + 1), #receipts do
		table.insert(out.receipts, receipts[i])
	end

	for key, value in tableOf(data.stats) do
		if isId(key) then
			out.stats[key] = count(value)
		end
	end
	out.boxLevel = math.max(1, count(data.boxLevel))
	local boxes = tableOf(data.boxes)
	out.boxes = { Skill = count(boxes.Skill), Emote = count(boxes.Emote) }
	local gifts = tableOf(data.gifts)
	out.gifts.passes = pick(gifts.passes, isTrue)
	for _, entry in ipairs(tableOf(gifts.locker)) do
		if type(entry) == "table" and isId(entry.id) and isId(entry.key) then
			table.insert(out.gifts.locker, { id = entry.id, key = entry.key }) -- paid for: never cut short
		end
	end
	out.settings = pick(data.settings, isSetting)
	out.onboarding = pick(data.onboarding, isTrue)
	for id, state in tableOf(data.seasons) do
		if isId(id) and type(state) == "table" then
			out.seasons[id] = {
				xp = count(state.xp),
				claimed = pick(state.claimed, isTrue),
				endless = count(state.endless),
			}
		end
	end
	return out
end

-- Loading --------------------------------------------------------------------

-- Brings `data` to `target` in place. False when a step is missing or the data is newer than this server.
function Profile.migrate(data: any, steps: { [number]: Migration }, target: number): (boolean, string?)
	if type(data.version) ~= "number" then
		data.version = 1
	end
	if data.version > target then
		return false, "saved by a newer version"
	end
	while data.version < target do
		local step = steps[data.version]
		if not step then
			return false, `no migration from version {data.version}`
		end
		step(data)
		data.version += 1
	end
	return true, nil
end

-- Stored data to a usable profile. nil and a reason when it must not be touched.
function Profile.fromStored(data: any, now: number, exists: Exists): (Profile?, string?)
	local profile: Profile
	if data == nil then
		profile = Profile.default()
	elseif type(data) ~= "table" then
		return nil, "stored data is not a table"
	else
		local draft = Profile.copy(data)
		local ok, why = Profile.migrate(draft, MIGRATIONS, Profile.VERSION)
		if not ok then
			return nil, why
		end
		profile = Profile.repair(draft, exists)
	end
	if profile.firstSeen == 0 then
		profile.firstSeen = now
	end
	profile.lastSeen = now
	return profile, nil
end

return Profile
