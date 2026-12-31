--!strict
-- Read-only helpers for match folders (Workspace.Matches) and their arenas. Never yields, safe inside the simulation.
-- The caches hold lookups only and are checked against the live attributes on every read.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MAX_SLOTS = 4
local SLOT_KEYS = { "Slot1", "Slot2", "Slot3", "Slot4" }
local TEAM_KEYS = { "Team1", "Team2", "Team3", "Team4" }
local EMPTY: { Folder } = {}
-- Folders of an arena with parts that stop discs. Raised holds decks and ramps, Shell the invisible parts that only
-- stop discs (low furniture, the net over a yard).
local SOLID_FOLDERS = { "Floor", "Walls", "Raised", "Shell", "Ceiling" }

local MatchState = {}
MatchState.MAX_SLOTS = MAX_SLOTS

local lastMatch: { [number]: Folder } = setmetatable({}, { __mode = "v" }) :: any
local lastBot: { [number]: Model } = setmetatable({}, { __mode = "v" }) :: any

function MatchState.getMatches(): { Folder }
	local folder = Workspace:FindFirstChild("Matches")
	return if folder then folder:GetChildren() :: any else EMPTY
end

-- Participant id in a slot, or 0 when empty.
function MatchState.idOf(match: Folder, slot: number): number
	return match:GetAttribute(SLOT_KEYS[slot]) or 0
end

local function slotOf(match: Folder, id: number): number?
	for slot = 1, MAX_SLOTS do
		if match:GetAttribute(SLOT_KEYS[slot]) == id then
			return slot
		end
	end
	return nil
end

function MatchState.findByParticipant(id: number): (Folder?, number?)
	if id == 0 then
		return nil, nil
	end
	local cached = lastMatch[id]
	if cached and cached.Parent then
		local slot = slotOf(cached, id)
		if slot then
			return cached, slot
		end
	end
	for _, match in MatchState.getMatches() do
		local slot = slotOf(match, id)
		if slot then
			lastMatch[id] = match
			return match, slot
		end
	end
	return nil, nil
end

-- Player with this id. Studio test clients also have negative ids, so the sign alone does not mean "bot".
function MatchState.getPlayer(id: number): Player?
	for _, player in Players:GetPlayers() do
		if player.UserId == id then
			return player
		end
	end
	return nil
end

function MatchState.isBot(id: number): boolean
	return id < 0 and MatchState.getPlayer(id) == nil
end

local function getBot(id: number): Model?
	local cached = lastBot[id]
	if cached and cached.Parent and cached:GetAttribute("BotId") == id then
		return cached
	end
	local folder = Workspace:FindFirstChild("Bots")
	if folder == nil then
		return nil
	end
	for _, bot in folder:GetChildren() do
		if bot:GetAttribute("BotId") == id then
			lastBot[id] = bot :: Model
			return bot :: Model
		end
	end
	return nil
end

function MatchState.getRoot(id: number): BasePart?
	if id == 0 then
		return nil
	end
	local player = MatchState.getPlayer(id)
	local character: Instance? = if player then player.Character elseif id < 0 then getBot(id) else nil
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

function MatchState.getDisc(match: Folder, slot: number): BasePart?
	local discs = match:FindFirstChild("Discs")
	if discs then
		for _, disc in discs:GetChildren() do
			if disc:GetAttribute("OwnerSlot") == slot then
				return disc :: BasePart
			end
		end
	end
	return nil
end

-- How many parts of an arena stop discs: the server writes it down, a client compares before it says it is ready.
function MatchState.countSolids(arena: Instance): number
	local count = 0
	for _, name in SOLID_FOLDERS do
		local folder = arena:FindFirstChild(name)
		count += if folder then #folder:GetChildren() else 0
	end
	return count
end

function MatchState.teamOf(match: Folder, slot: number): number
	return match:GetAttribute(TEAM_KEYS[slot]) or 0
end

-- The round is being fought right now. Uses time(): only meaningful inside the simulation.
function MatchState.isLive(match: Folder): boolean
	return match:GetAttribute("Phase") == "Round" and time() >= (match:GetAttribute("LiveAt") or math.huge)
end

function MatchState.canAct(match: Folder, root: BasePart): boolean
	return MatchState.isLive(match) and root:GetAttribute("KO") ~= true
end

-- Practice: no sudden death, slow bot discs, and a KO is only a short break.
function MatchState.isPractice(match: Folder): boolean
	return match:GetAttribute("Mode") == "Practice"
end

function MatchState.isSudden(match: Folder): boolean
	return not MatchState.isPractice(match)
		and MatchState.isLive(match) and time() >= (match:GetAttribute("SuddenAt") or math.huge)
end

function MatchState.isLocalMatch(inst: Instance): boolean
	local player = if RunService:IsClient() then Players.LocalPlayer else nil
	if player == nil then
		return false
	end
	for _, match in MatchState.getMatches() do
		if inst == match or inst:IsDescendantOf(match) then
			return slotOf(match, player.UserId) ~= nil
		end
	end
	return false
end

return MatchState
