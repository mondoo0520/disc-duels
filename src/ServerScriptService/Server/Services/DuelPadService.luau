--!strict
-- Lobby duel pads. The server checks who stands on a plate; the client only asks for bots or to leave.
-- A pad is a Model under Workspace.Lobby.Pads with SideA (and SideB) plates. Rules are in PadLogic.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapService = require(script.Parent.MapService)
local MatchRules = require(script.Parent.MatchRules)
local MatchService = require(script.Parent.MatchService)
local PadLogic = require(script.Parent.PadLogic)
local RateLimit = require(script.Parent.RateLimit)

local CHECK_INTERVAL = 0.2
local RETRY_DELAY = 2
local REQUEST_INTERVAL = 0.5
local MAX_NAME_LENGTH = 20

type Side = { plate: BasePart?, queue: { Player }, standing: { Player }, count: number }

type PadEntry = {
	model: Model,
	mode: MatchRules.Mode,
	perSide: number,
	botLevel: number?, -- bot pads only
	a: Side,
	b: Side,
	logic: PadLogic.Pad,
	dismissed: { [Player]: boolean }, -- pressed Leave and has not stepped off yet
}

local DuelPadService = {}

local pads: { [string]: PadEntry } = {}
local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local started = false

local function plateOf(model: Model, name: string): BasePart?
	local part = model:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function newSide(plate: BasePart?): Side
	return { plate = plate, queue = {}, standing = {}, count = 0 }
end

local function register(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local padMode = model:GetAttribute("PadMode")
	local isDuel = padMode == "1v1" or padMode == "2v2"
	local plateA, plateB = plateOf(model, "SideA"), plateOf(model, "SideB")
	if not plateA or not (isDuel or padMode == "Bot" or padMode == "Practice") or (isDuel and not plateB) then
		warn(`[DD] pad {model.Name} skipped: missing plate or unknown PadMode`)
		return
	end
	local botLevel = model:GetAttribute("BotLevel")
	pads[model.Name] = {
		model = model,
		mode = (if padMode == "Bot" then "1v1" else padMode) :: MatchRules.Mode,
		perSide = if padMode == "2v2" then 2 else 1,
		botLevel = if padMode ~= "Bot" then nil elseif type(botLevel) == "number" then botLevel else 1,
		a = newSide(plateA),
		b = newSide(if isDuel then plateB else nil),
		logic = PadLogic.new(),
		dismissed = {},
	}
end

local function isOn(side: Side, position: Vector3): boolean
	local plate = side.plate
	return plate ~= nil and PadLogic.isOnPlate(plate.CFrame, plate.Size, position)
end

-- Root of a player who may wait on a pad.
local function freeRoot(player: Player): BasePart?
	if MatchService.isInMatch(player) then
		return nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function publish(pad: PadEntry)
	local logic, model = pad.logic, pad.model
	model:SetAttribute("CountA", pad.a.count)
	model:SetAttribute("CountB", pad.b.count)
	model:SetAttribute("State", logic.state)
	model:SetAttribute("StartAtClock", logic.startAt)
	model:SetAttribute("OfferBots", logic.offer)
end

local function startMatch(pad: PadEntry, now: number)
	local people = {}
	for i = 1, pad.a.count do
		table.insert(people, { player = pad.a.queue[i], team = 1 })
	end
	for i = 1, pad.b.count do
		table.insert(people, { player = pad.b.queue[i], team = 2 })
	end
	local players = {}
	for _, person in people do
		table.insert(players, person.player)
	end
	local name, reason = MatchService.startMatch({
		mode = pad.mode,
		people = people,
		arenaName = if pad.mode == "Practice" then nil else MapService.choose(players),
		botLevel = pad.botLevel or (if pad.logic.fill then Config.FillBotLevel else nil),
	})
	if name then
		for _, side in { pad.a, pad.b } do
			table.clear(side.queue)
			side.count = 0
		end
		PadLogic.reset(pad.logic)
	else
		print(`[DD] pad {pad.model.Name}: no match: {reason}`)
		PadLogic.startFailed(pad.logic, now, RETRY_DELAY)
	end
end

local function stepPad(pad: PadEntry, now: number)
	local logic = pad.logic
	local changed
	if pad.b.plate then
		pad.a.count, pad.b.count, changed =
			PadLogic.updateSides(pad.a.queue, pad.b.queue, pad.a.standing, pad.b.standing, pad.perSide)
	else
		pad.a.count, changed = PadLogic.updateQueue(pad.a.queue, pad.a.standing, pad.perSide)
	end
	local lastStartAt = logic.startAt
	local ready = PadLogic.step(logic, now, {
		countA = pad.a.count,
		countB = pad.b.count,
		needA = pad.perSide,
		needB = if pad.b.plate then pad.perSide else 0,
		changed = changed,
	}, Config.PadStartDelay, Config.PadBotOfferAfter)
	if logic.state == "Starting" and logic.startAt ~= lastStartAt then
		print(`[DD] pad {pad.model.Name}: starting ({pad.model:GetAttribute("PadMode")})`)
	end
	if ready then
		startMatch(pad, now)
	end
	publish(pad)
end

local function checkPads()
	for _, pad in pads do
		table.clear(pad.a.standing)
		table.clear(pad.b.standing)
	end
	for _, player in Players:GetPlayers() do
		local root = freeRoot(player)
		for _, pad in pads do
			local onA = root ~= nil and isOn(pad.a, root.Position)
			local onB = root ~= nil and not onA and isOn(pad.b, root.Position)
			if not (onA or onB) then
				pad.dismissed[player] = nil
			elseif not pad.dismissed[player] then
				table.insert(if onA then pad.a.standing else pad.b.standing, player)
			end
		end
	end
	local now = workspace:GetServerTimeNow()
	for _, pad in pads do
		stepPad(pad, now)
	end
end

local function isSeated(side: Side, player: Player): boolean
	local index = table.find(side.queue, player)
	return index ~= nil and index <= side.count
end

local function onPadRequest(player: Player, padName: unknown, action: unknown)
	if not requestLimit.allow(player, os.clock()) then
		return
	end
	if typeof(padName) ~= "string" or #padName > MAX_NAME_LENGTH then
		return
	end
	local pad = pads[padName]
	if not pad then
		return
	end
	if action == "FillBots" then
		if isSeated(pad.a, player) or isSeated(pad.b, player) then
			PadLogic.requestFill(pad.logic) -- refuses unless bots are on offer
		end
	elseif action == "Leave" then
		if table.find(pad.a.queue, player) or table.find(pad.b.queue, player) then
			pad.dismissed[player] = true -- counts again after stepping off
		end
	end
end

-- Someone who travels to a pad wants to play: an earlier Leave on it no longer counts.
function DuelPadService.welcome(player: Player)
	for _, pad in pads do
		pad.dismissed[player] = nil
	end
end

-- One line per pad, for the debug hook.
function DuelPadService.getState(): string
	local lines: { string } = {}
	for name, pad in pads do
		local logic = pad.logic
		local startIn = if logic.state == "Starting" then logic.startAt - workspace:GetServerTimeNow() else 0
		table.insert(
			lines,
			string.format(
				"%s mode=%s state=%s A=%d B=%d offer=%s startIn=%.1f",
				name,
				tostring(pad.model:GetAttribute("PadMode")),
				logic.state,
				pad.a.count,
				pad.b.count,
				tostring(logic.offer),
				startIn
			)
		)
	end
	table.sort(lines)
	return if #lines > 0 then table.concat(lines, "\n") else "no pads"
end

function DuelPadService.start()
	if started then
		return
	end
	started = true
	for _, model in workspace:WaitForChild("Lobby"):WaitForChild("Pads"):GetChildren() do
		register(model)
	end
	ReplicatedStorage.Shared.Remotes.PadRequest.OnServerEvent:Connect(onPadRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		requestLimit.forget(player)
		for _, pad in pads do
			pad.dismissed[player] = nil -- the queues drop the player in the next check
		end
	end)
	task.spawn(function()
		while true do
			checkPads()
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return DuelPadService
