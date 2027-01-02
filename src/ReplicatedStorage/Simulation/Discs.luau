--!strict
-- Throwing, flight, bounces, parries, hits and the return. A disc is an anchored part moved by hand in all three axes:
-- whatever is solid in the arena is found with a sphere cast, so both sides compute the same path.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DiscMath = require(script.Parent.DiscMath)
local Inputs = require(script.Parent.Inputs)
local MatchState = require(script.Parent.MatchState)
local Movement = require(script.Parent.Movement)
local Rules = require(script.Parent.Rules)
local ServerIntents = require(script.Parent.ServerIntents)

-- A disc this far from its owner's spawn has escaped (missing wall): call it back.
local SPAWN_KEYS = { "Spawn1", "Spawn2", "Spawn3", "Spawn4" }

type FlightContext = {
	params: RaycastParams?,
	match: Folder?,
	attackSlot: number,
	hitRoot: BasePart?,
	hitSlot: number,
	parrySlot: number, -- slot that parried, 0 for a plain hit
}

-- Scratch values for a single call into DiscMath. Never read across steps.
local flight: FlightContext = { params = nil, match = nil, attackSlot = 0, hitRoot = nil, hitSlot = 0, parrySlot = 0 }

-- By arena. Looks and people-only colliders have CanQuery off there, so the whole model can be the filter.
local solidParams: { [Instance]: RaycastParams } = setmetatable({}, { __mode = "k" }) :: any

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
	{
		Name = "ParryAction",
		Type = Enum.InputActionType.Bool,
		Keys = { Enum.KeyCode.MouseRightButton, Enum.KeyCode.F, Enum.KeyCode.ButtonL2 },
		Scriptable = { "TouchBinding" },
	},
}

local function bump(inst: Instance, name: string, amount: number)
	inst:SetAttribute(name, (inst:GetAttribute(name) or 0) + amount)
end

local function getSolids(match: Folder): RaycastParams?
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = if arenas then arenas:FindFirstChild(match.Name) else nil
	if arena == nil then
		return nil
	end
	local params = solidParams[arena]
	if params == nil then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { arena }
		solidParams[arena] = params
	end
	return params
end

local function castSolids(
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

-- A person whose parry is ready gets Config.ParryGrace after the touch: a press just too late still counts.
local function isForgiven(match: Folder, id: number, root: BasePart, now: number): boolean
	return not MatchState.isBot(id)
		and MatchState.canAct(match, root)
		and Rules.isReady(now, root:GetAttribute("ParryReadyAt") or 0)
end

-- First enemy who parries or is touched on this piece of the path. An open parry window beats a hit.
-- Parries and the grace after a touch are predicted for the local character; only the server decides hits.
local function visitTargets(ctx: FlightContext, from: Vector3, to: Vector3): number?
	local match = ctx.match
	if match == nil then
		return nil
	end
	local isServer = RunService:IsServer()
	local now = time()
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
		if RunService:GetPredictionStatus(root) == Enum.PredictionStatus.None then
			continue
		end
		local parries = Rules.isParryOpen(now, root:GetAttribute("ParryUntil") or 0)
		if not parries and not isServer and not isForgiven(match, id, root, now) then
			continue
		end
		local radius = if parries then Config.ParryRadius else Config.HitRadius
		local t = DiscMath.hitFraction(from, to, root.Position, radius, Config.BodyLow, Config.BodyHigh)
		if t and (best == nil or t < best) then
			best = t
			ctx.hitRoot = root
			ctx.hitSlot = slot
			ctx.parrySlot = if parries then slot else 0
		end
	end
	return best
end

local function moveDisc(disc: BasePart, position: Vector3)
	disc.CFrame = CFrame.new(position)
end

-- Start point of a disc leaving `root` towards `dir`. Same rule for throws and parries.
local function launchFrom(params: RaycastParams, root: BasePart, dir: Vector3): Vector3
	flight.params = params
	local from = root.Position + Config.Hand
	return DiscMath.launchPoint(flight, from, dir, Config.ThrowOffset, Config.DiscRadius, Config.WallSkin, castSolids)
end

-- Puts a disc back in its owner's hand. The part stays where it is: clients draw the held disc.
function Discs.hold(disc: Instance)
	disc:SetAttribute("State", "Held")
	disc:SetAttribute("AttackSlot", disc:GetAttribute("OwnerSlot") or 0)
	disc:SetAttribute("Speed", 0)
	disc:SetAttribute("Bounces", 0)
	disc:SetAttribute("StrikeAt", 0)
	disc:SetAttribute("Parried", false) -- somebody has sent this throw back
end

-- Server only. KOSeq grows by one per KO, in the same step as the record of who did it.
local function knockOut(root: BasePart, bySlot: number, bounces: number, parried: boolean)
	bump(root, "KOSeq", 1)
	root:SetAttribute("KO", true)
	root:SetAttribute("KOAt", time())
	root:SetAttribute("KOBySlot", bySlot)
	root:SetAttribute("KOBounces", bounces)
	root:SetAttribute("KOParried", parried)
end

-- Throws the disc of `slot` if the rules allow it now. Shared by players, bots and debug hooks.
function Discs.tryThrow(match: Folder, slot: number, root: BasePart, dir: Vector3): boolean
	if not MatchState.canAct(match, root) then
		return false
	end
	local disc = MatchState.getDisc(match, slot)
	local params = getSolids(match)
	if disc == nil or params == nil then
		return false
	end
	if disc:GetAttribute("State") ~= "Held" then
		return false
	end
	if RunService:GetPredictionStatus(disc) == Enum.PredictionStatus.None then
		return false
	end
	local isTrainer = MatchState.isPractice(match) and MatchState.isBot(MatchState.idOf(match, slot))
	local speed, maxBounces = Rules.throwStats(MatchState.isSudden(match), isTrainer)
	local charge = root:GetAttribute("Charge") or ""
	if charge ~= "" then
		root:SetAttribute("Charge", "")
		if Rules.isParryOpen(time(), root:GetAttribute("ChargeUntil") or 0) then
			speed, maxBounces = Rules.charged(charge, speed, maxBounces)
		end
	end
	moveDisc(disc, launchFrom(params, root, dir))
	disc:SetAttribute("State", "Flying")
	disc:SetAttribute("AttackSlot", slot)
	disc:SetAttribute("Dir", dir)
	disc:SetAttribute("Speed", speed)
	disc:SetAttribute("Bounces", 0)
	disc:SetAttribute("MaxBounces", maxBounces)
	bump(disc, "ThrowSeq", 1)
	return true
end

-- Opens the parry window if the rules allow it now.
function Discs.tryParry(match: Folder, root: BasePart): boolean
	local now = time()
	if not MatchState.canAct(match, root) or not Rules.isReady(now, root:GetAttribute("ParryReadyAt") or 0) then
		return false
	end
	local untilAt, readyAt = Rules.startParry(now)
	root:SetAttribute("ParryUntil", untilAt)
	root:SetAttribute("ParryReadyAt", readyAt)
	return true
end

local function startReturn(disc: BasePart)
	disc:SetAttribute("State", "Returning")
	disc:SetAttribute("Speed", Config.ReturnSpeed)
	disc:SetAttribute("StrikeAt", 0)
end

-- The recall skill: Movement has checked and paid for it, here the disc turns back.
local function stepRecall(match: Folder?, slot: number?, root: BasePart)
	if root:GetAttribute("RecallAsked") ~= true then
		return
	end
	root:SetAttribute("RecallAsked", false)
	local disc = if match and slot then MatchState.getDisc(match, slot) else nil
	if
		disc
		and disc:GetAttribute("State") == "Flying"
		and disc:GetAttribute("AttackSlot") == slot
		and RunService:GetPredictionStatus(disc) ~= Enum.PredictionStatus.None
	then
		startReturn(disc)
	end
end

-- One step of throw wind-up and parry window, shared by players and bots.
function Discs.stepActions(
	match: Folder?,
	slot: number?,
	root: BasePart,
	aim: Vector3,
	wantThrow: boolean,
	wantParry: boolean
)
	stepRecall(match, slot, root)
	local now = time()
	local throwAt = root:GetAttribute("ThrowAt") or 0
	local parryUntil = root:GetAttribute("ParryUntil") or 0
	if match == nil or slot == nil or not MatchState.canAct(match, root) then
		if throwAt ~= 0 then
			root:SetAttribute("ThrowAt", 0)
		end
		if parryUntil ~= 0 then
			root:SetAttribute("ParryUntil", 0) -- cut short by a KO or the round end: not a miss
		end
		return
	end

	if Rules.isDue(now, parryUntil) then
		root:SetAttribute("ParryUntil", 0)
		if RunService:IsServer() then
			bump(root, "ParryMissSeq", 1)
		end
	end
	if wantParry then
		Discs.tryParry(match, root)
	end

	if throwAt == 0 and wantThrow then
		local disc = MatchState.getDisc(match, slot)
		if disc and disc:GetAttribute("State") == "Held" then
			throwAt = Rules.windupEnd(now)
		end
	end
	if Rules.isDue(now, throwAt) then
		throwAt = 0
		Discs.tryThrow(match, slot, root, aim)
	end
	root:SetAttribute("ThrowAt", throwAt)
end

-- Server guard only: applies the debug one-shots of one participant.
function Discs.applyForced(
	match: Folder,
	slot: number,
	humanoid: Humanoid,
	root: BasePart,
	intent: ServerIntents.Intent
)
	if intent.forceThrow then
		Discs.tryThrow(match, slot, root, DiscMath.sanitizeAim(intent.forceThrow, root.CFrame.LookVector))
	end
	if intent.forceParry then
		Discs.tryParry(match, root)
	end
	if intent.forceDash then
		Movement.tryDash(match, slot, humanoid, root, intent.forceDashDir)
	end
	if intent.forceKO and MatchState.canAct(match, root) then
		knockOut(root, 0, 0, false)
	end
end

function Discs.SimulatePlayer(
	player: Player,
	humanoid: Humanoid,
	root: BasePart,
	context: Instance,
	_deltaTime: number
)
	local held = Inputs.read(context, "ThrowAction") == true
	local touchHeld = Inputs.read(context, "TouchThrowAction") == true
	local parryHeld = Inputs.read(context, "ParryAction") == true
	local wantThrow = (held and root:GetAttribute("ThrowWasHeld") ~= true)
		or (not touchHeld and root:GetAttribute("TouchThrowWasHeld") == true)
	local wantParry = parryHeld and root:GetAttribute("ParryWasHeld") ~= true

	local match, slot = MatchState.findByParticipant(player.UserId)
	Discs.stepActions(match, slot, root, Inputs.readAim(context, root), wantThrow, wantParry)

	root:SetAttribute("ThrowWasHeld", held)
	root:SetAttribute("TouchThrowWasHeld", touchHeld)
	root:SetAttribute("ParryWasHeld", parryHeld)

	if RunService:IsServer() then
		local intent = ServerIntents.take(player.UserId)
		if intent and match and slot then
			Discs.applyForced(match, slot, humanoid, root, intent)
		end
	end
end

-- The disc becomes the parrying player's attack and leaves from their hand.
local function parryDisc(match: Folder, disc: BasePart, params: RaycastParams, slot: number, root: BasePart)
	local dir = Inputs.aimOf(MatchState.idOf(match, slot), root)
	moveDisc(disc, launchFrom(params, root, dir))
	disc:SetAttribute("AttackSlot", slot)
	disc:SetAttribute("Dir", dir)
	disc:SetAttribute("Speed", Rules.parriedSpeed(disc:GetAttribute("Speed") or 0))
	disc:SetAttribute("Bounces", 0)
	disc:SetAttribute("StrikeAt", 0)
	disc:SetAttribute("Parried", true)
	bump(disc, "ParrySeq", 1)
	root:SetAttribute("ParryUntil", 0)
	root:SetAttribute("ParryReadyAt", time())
end

local function landHit(disc: BasePart, root: BasePart)
	knockOut(
		root,
		disc:GetAttribute("AttackSlot") or 0,
		disc:GetAttribute("Bounces") or 0,
		disc:GetAttribute("Parried") == true
	)
	bump(disc, "HitSeq", 1)
	startReturn(disc)
end

-- The disc rests on the person it touched until StrikeAt. A parry in that time sends it back, else it lands.
local function stepStrike(match: Folder, disc: BasePart, params: RaycastParams, strikeAt: number)
	local slot = disc:GetAttribute("StrikeSlot") or 0
	local root = if slot > 0 then MatchState.getRoot(MatchState.idOf(match, slot)) else nil
	if root == nil or root:GetAttribute("KO") == true or not MatchState.isLive(match) then
		startReturn(disc)
		return
	end
	local now = time()
	if Rules.isParryOpen(now, root:GetAttribute("ParryUntil") or 0) then
		parryDisc(match, disc, params, slot, root)
	elseif Rules.isDue(now, strikeAt) and RunService:IsServer() then
		landHit(disc, root)
	end
end

local function simulateFlying(match: Folder, disc: BasePart, deltaTime: number)
	local params = getSolids(match)
	local dir = disc:GetAttribute("Dir")
	if params == nil or typeof(dir) ~= "Vector3" then
		return
	end
	local strikeAt = disc:GetAttribute("StrikeAt") or 0
	if strikeAt > 0 then
		stepStrike(match, disc, params, strikeAt)
		return
	end
	local bounces = disc:GetAttribute("Bounces") or 0
	flight.params = params
	flight.match = if MatchState.isLive(match) then match else nil -- no hits after the round ended
	flight.attackSlot = disc:GetAttribute("AttackSlot") or 0
	flight.hitRoot = nil
	flight.hitSlot = 0
	flight.parrySlot = 0
	local position, newDir, newBounces, outcome = DiscMath.advance(
		flight,
		disc.Position,
		dir,
		(disc:GetAttribute("Speed") or 0) * deltaTime,
		bounces,
		disc:GetAttribute("MaxBounces") or Config.MaxBounces,
		Config.DiscRadius,
		Config.WallSkin,
		castSolids,
		visitTargets
	)
	moveDisc(disc, position)
	disc:SetAttribute("Dir", newDir)
	disc:SetAttribute("Bounces", newBounces)
	if newBounces > bounces then
		bump(disc, "BounceSeq", newBounces - bounces)
	end

	local hitRoot = flight.hitRoot
	if outcome == "Hit" and hitRoot and flight.parrySlot > 0 then
		parryDisc(match, disc, params, flight.parrySlot, hitRoot)
	elseif outcome == "Hit" and hitRoot then
		local now = time()
		if isForgiven(match, MatchState.idOf(match, flight.hitSlot), hitRoot, now) then
			disc:SetAttribute("StrikeSlot", flight.hitSlot)
			disc:SetAttribute("StrikeAt", now + Config.ParryGrace)
		else
			landHit(disc, hitRoot)
		end
	elseif outcome == "Returning" then
		startReturn(disc)
	else
		local spawnAt = match:GetAttribute(SPAWN_KEYS[disc:GetAttribute("OwnerSlot") or 1])
		if typeof(spawnAt) == "Vector3" and (position - spawnAt).Magnitude > Config.DiscRange then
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
		Discs.hold(disc)
	end
end

-- The attack of someone who is out counts no more: the disc goes back to its owner.
local function recallIfAttackerOut(match: Folder, disc: BasePart)
	-- A disc that already touched its target (StrikeAt) still lands, so two people can knock each other out.
	if disc:GetAttribute("State") ~= "Flying" or (disc:GetAttribute("StrikeAt") or 0) > 0 then
		return
	end
	local attackSlot = disc:GetAttribute("AttackSlot") or 0
	local root = if attackSlot > 0 then MatchState.getRoot(MatchState.idOf(match, attackSlot)) else nil
	if root and root:GetAttribute("KO") == true then
		startReturn(disc)
	end
end

function Discs.Simulate(deltaTime: number)
	for _, match in MatchState.getMatches() do
		local phase = match:GetAttribute("Phase")
		local discs = match:FindFirstChild("Discs")
		-- Discs keep flying through RoundEnd (without hits) so the last throw does not freeze.
		if discs == nil or (phase ~= "Round" and phase ~= "RoundEnd" and phase ~= "Result") then
			continue
		end
		local children = discs:GetChildren()
		if MatchState.isLive(match) then
			-- Before any disc moves, so two people can still knock each other out in the same step.
			for _, child in children do
				if RunService:GetPredictionStatus(child) ~= Enum.PredictionStatus.None then
					recallIfAttackerOut(match, child :: BasePart)
				end
			end
		end
		for _, child in children do
			local disc = child :: BasePart
			if RunService:GetPredictionStatus(disc) == Enum.PredictionStatus.None then
				continue
			end
			local state = disc:GetAttribute("State")
			if phase == "Result" then
				if state ~= "Held" then
					Discs.hold(disc)
				end
			elseif state == "Flying" then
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
