--!strict
-- Throwing, flight, wall bounces, hits and the return. A disc is an anchored part moved by hand:
-- the walls are found with a sphere cast, so both sides compute the same path.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DiscMath = require(script.Parent.DiscMath)
local MatchState = require(script.Parent.MatchState)
local ServerIntents = require(script.Parent.ServerIntents)

-- A disc this far from its owner's spawn has escaped (missing wall): call it back.
local ESCAPE_DISTANCE = 2 * Config.ArenaLength
local SPAWN_KEYS = { "Spawn1", "Spawn2", "Spawn3", "Spawn4" }

type FlightContext = {
	params: RaycastParams?,
	match: Folder?,
	attackSlot: number,
	hitRoot: BasePart?,
}

-- Scratch values for a single call into DiscMath. Never read across steps.
local flight: FlightContext = { params = nil, match = nil, attackSlot = 0, hitRoot = nil }

local wallParams: { [Instance]: RaycastParams } = setmetatable({}, { __mode = "k" }) :: any

local Discs = {}

Discs.Actions = {
	{
		Name = "ThrowAction",
		Type = Enum.InputActionType.Bool,
		Keys = { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 },
	},
	{
		Name = "TouchThrowAction",
		Type = Enum.InputActionType.Bool,
		Keys = {},
		Scriptable = { "TouchBinding" },
	},
	{
		Name = "AimAction",
		Type = Enum.InputActionType.Direction3D,
		Keys = {},
		Scriptable = { "AimBinding" },
	},
	-- Declared now, read from M2 on.
	{
		Name = "ParryAction",
		Type = Enum.InputActionType.Bool,
		Keys = { Enum.KeyCode.F, Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonL2 },
		Scriptable = { "TouchBinding" },
	},
}

local function bump(inst: Instance, name: string, amount: number)
	inst:SetAttribute(name, (inst:GetAttribute(name) or 0) + amount)
end

local function readAction(context: Instance, name: string): any
	local action = context:FindFirstChild(name) :: InputAction?
	return if action then action:GetState() else nil
end

local function getWallParams(match: Folder): RaycastParams?
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = if arenas then arenas:FindFirstChild(match.Name) else nil
	local walls = if arena then arena:FindFirstChild("Walls") else nil
	if walls == nil then
		return nil
	end
	local params = wallParams[walls]
	if params == nil then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { walls }
		wallParams[walls] = params
	end
	return params
end

local function castWalls(
	ctx: FlightContext,
	from: Vector3,
	radius: number,
	dir: Vector3,
	distance: number
): (number?, Vector3?)
	local hit = Workspace:Spherecast(from, radius, dir * distance, ctx.params :: RaycastParams)
	if hit == nil then
		return nil, nil
	end
	return hit.Distance, hit.Normal
end

-- First enemy touched on this piece of the path. Only the server decides hits.
local function visitTargets(ctx: FlightContext, from: Vector3, to: Vector3): number?
	local match = ctx.match
	if match == nil or not RunService:IsServer() then
		return nil
	end
	local attackTeam = MatchState.teamOf(match, ctx.attackSlot)
	local best: number? = nil
	for slot = 1, MatchState.MAX_SLOTS do
		local id = MatchState.idOf(match, slot)
		if id == 0 or MatchState.teamOf(match, slot) == attackTeam then
			continue
		end
		local root = MatchState.getRoot(id)
		if root == nil or root:GetAttribute("KO") == true then
			continue
		end
		local t = DiscMath.hitFraction(from, to, root.Position, Config.HitRadius)
		if t and (best == nil or t < best) then
			best = t
			ctx.hitRoot = root
		end
	end
	return best
end

local function moveDisc(disc: BasePart, position: Vector3)
	disc.CFrame = CFrame.new(position)
end

-- Throws the disc of `slot` if the rules allow it now. Shared by players, bots and debug hooks.
function Discs.tryThrow(match: Folder, slot: number, root: BasePart, dir: Vector3): boolean
	if not MatchState.canAct(match, root) then
		return false
	end
	local disc = MatchState.getDisc(match, slot)
	local discY = match:GetAttribute("DiscY")
	local params = getWallParams(match)
	if disc == nil or params == nil or type(discY) ~= "number" then
		return false
	end
	if disc:GetAttribute("State") ~= "Held" then
		return false
	end
	if RunService:GetPredictionStatus(disc) == Enum.PredictionStatus.None then
		return false
	end
	flight.params = params
	local from = Vector3.new(root.Position.X, discY, root.Position.Z)
	local start =
		DiscMath.launchPoint(flight, from, dir, Config.ThrowOffset, Config.DiscRadius, Config.WallSkin, castWalls)
	moveDisc(disc, start)
	disc:SetAttribute("State", "Flying")
	disc:SetAttribute("AttackSlot", slot)
	disc:SetAttribute("Dir", dir)
	disc:SetAttribute("Speed", math.min(Config.DiscSpeed, Config.MaxDiscSpeed))
	disc:SetAttribute("Bounces", 0)
	disc:SetAttribute("MaxBounces", Config.MaxBounces)
	bump(disc, "ThrowSeq", 1)
	return true
end

-- Server guard only: applies the debug one-shots of one participant.
function Discs.applyForced(match: Folder, slot: number, root: BasePart, intent: ServerIntents.Intent)
	if intent.forceThrow then
		Discs.tryThrow(match, slot, root, DiscMath.sanitizeAim(intent.forceThrow, root.CFrame.LookVector))
	end
	if intent.forceKO and MatchState.canAct(match, root) then
		root:SetAttribute("KO", true)
	end
end

function Discs.SimulatePlayer(
	player: Player,
	_humanoid: Humanoid,
	root: BasePart,
	context: Instance,
	_deltaTime: number
)
	local held = readAction(context, "ThrowAction") == true
	local touchHeld = readAction(context, "TouchThrowAction") == true
	local pressed = held and root:GetAttribute("ThrowWasHeld") ~= true
	local released = not touchHeld and root:GetAttribute("TouchThrowWasHeld") == true
	local throwAt = root:GetAttribute("ThrowAt") or 0
	local now = time()

	local match, slot = MatchState.findByParticipant(player.UserId)
	if match and slot and MatchState.canAct(match, root) then
		if throwAt == 0 and (pressed or released) then
			local disc = MatchState.getDisc(match, slot)
			if disc and disc:GetAttribute("State") == "Held" then
				throwAt = now + Config.ThrowWindup
			end
		end
		if throwAt > 0 and now >= throwAt then
			throwAt = 0
			local aim = DiscMath.sanitizeAim(readAction(context, "AimAction"), root.CFrame.LookVector)
			Discs.tryThrow(match, slot, root, aim)
		end
	else
		throwAt = 0
	end

	root:SetAttribute("ThrowWasHeld", held)
	root:SetAttribute("TouchThrowWasHeld", touchHeld)
	root:SetAttribute("ThrowAt", throwAt)

	if RunService:IsServer() then
		local intent = ServerIntents.take(player.UserId)
		if intent and match and slot then
			Discs.applyForced(match, slot, root, intent)
		end
	end
end

local function startReturn(disc: BasePart)
	disc:SetAttribute("State", "Returning")
	disc:SetAttribute("Speed", Config.ReturnSpeed)
end

local function simulateFlying(match: Folder, disc: BasePart, deltaTime: number)
	local params = getWallParams(match)
	local dir = disc:GetAttribute("Dir")
	if params == nil or typeof(dir) ~= "Vector3" then
		return
	end
	local bounces = disc:GetAttribute("Bounces") or 0
	flight.params = params
	flight.match = if MatchState.isLive(match) then match else nil -- no hits after the round ended
	flight.attackSlot = disc:GetAttribute("AttackSlot") or 0
	flight.hitRoot = nil
	local position, newDir, newBounces, outcome = DiscMath.advance(
		flight,
		disc.Position,
		dir,
		(disc:GetAttribute("Speed") or 0) * deltaTime,
		bounces,
		disc:GetAttribute("MaxBounces") or Config.MaxBounces,
		Config.DiscRadius,
		Config.WallSkin,
		castWalls,
		visitTargets
	)
	moveDisc(disc, position)
	disc:SetAttribute("Dir", newDir)
	disc:SetAttribute("Bounces", newBounces)
	if newBounces > bounces then
		bump(disc, "BounceSeq", newBounces - bounces)
	end

	local hitRoot = flight.hitRoot
	if outcome == "Hit" and hitRoot then
		hitRoot:SetAttribute("KO", true)
		bump(disc, "HitSeq", 1)
		startReturn(disc)
	elseif outcome == "Returning" then
		startReturn(disc)
	else
		local spawnAt = match:GetAttribute(SPAWN_KEYS[disc:GetAttribute("OwnerSlot") or 1])
		if typeof(spawnAt) == "Vector3" and (position - spawnAt).Magnitude > ESCAPE_DISTANCE then
			startReturn(disc)
		end
	end
end

local function simulateReturning(match: Folder, disc: BasePart, deltaTime: number)
	local ownerSlot = disc:GetAttribute("OwnerSlot") or 0
	local owner = if ownerSlot > 0 then MatchState.getRoot(MatchState.idOf(match, ownerSlot)) else nil
	local caught = true
	if owner then
		local position, dir, arrived = DiscMath.advanceReturn(
			disc.Position,
			owner.Position,
			Config.ReturnSpeed * deltaTime,
			Config.CatchRadius
		)
		caught = arrived
		moveDisc(disc, position)
		if dir then
			disc:SetAttribute("Dir", dir)
		end
	end
	if caught then
		disc:SetAttribute("State", "Held")
		disc:SetAttribute("AttackSlot", ownerSlot)
		disc:SetAttribute("Speed", 0)
		disc:SetAttribute("Bounces", 0)
	end
end

function Discs.Simulate(deltaTime: number)
	for _, match in MatchState.getMatches() do
		local phase = match:GetAttribute("Phase")
		local discs = match:FindFirstChild("Discs")
		-- Discs keep flying through RoundEnd (without hits) so the last throw does not freeze.
		if discs == nil or (phase ~= "Round" and phase ~= "RoundEnd") then
			continue
		end
		for _, child in discs:GetChildren() do
			local disc = child :: BasePart
			if RunService:GetPredictionStatus(disc) == Enum.PredictionStatus.None then
				continue
			end
			local state = disc:GetAttribute("State")
			if state == "Flying" then
				simulateFlying(match, disc, deltaTime)
			elseif state == "Returning" then
				simulateReturning(match, disc, deltaTime)
			end
		end
	end
end

-- Client: predict every disc of my own match. Anchored parts are never predicted automatically.
local function predictDisc(inst: Instance)
	if inst.Name == "Disc" and inst:IsA("BasePart") and MatchState.isLocalMatch(inst) then
		RunService:SetPredictionMode(inst, Enum.PredictionMode.On)
	end
end

local function watchMatch(match: Instance)
	local function refresh()
		for _, inst in match:GetDescendants() do
			predictDisc(inst)
		end
	end
	match.DescendantAdded:Connect(predictDisc)
	-- The slots may arrive after the discs. These connections end with the match folder.
	match.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, 4) == "Slot" then
			refresh()
		end
	end)
	refresh()
end

function Discs.Start()
	if not RunService:IsClient() then
		return
	end
	task.spawn(function()
		local matches = Workspace:WaitForChild("Matches")
		matches.ChildAdded:Connect(watchMatch)
		for _, match in matches:GetChildren() do
			watchMatch(match)
		end
	end)
end

return Discs
