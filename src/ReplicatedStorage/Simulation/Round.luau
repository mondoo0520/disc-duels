--!strict
-- Round reset, practice revival and teleports. Server only: a client may not have the arena yet, so it must not predict this.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Skills = require(ReplicatedStorage.Shared.Defs.Skills)
local Discs = require(script.Parent.Discs)
local MatchState = require(script.Parent.MatchState)
local Rules = require(script.Parent.Rules)

local SPAWN_KEYS = { "Spawn1", "Spawn2", "Spawn3", "Spawn4" }
local EXIT_SPREAD = 3 -- studs from the exit point, well inside Config.ExitRadius
local FACE_KEYS = { "Face1", "Face2", "Face3", "Face4" }
local R6_LEG_LENGTH = 2 -- R6 rigs have HipHeight 0

local Round = {}

local function placeOnFloor(root: BasePart, humanoid: Humanoid, x: number, floorY: number, z: number, face: Vector3)
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEG_LENGTH else 0
	local position = Vector3.new(x, floorY + humanoid.HipHeight + legs + root.Size.Y / 2, z)
	root.CFrame = CFrame.lookAt(position, position + face)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function clearTimers(root: BasePart)
	root:SetAttribute("ThrowAt", 0)
	root:SetAttribute("ParryUntil", 0)
	root:SetAttribute("ParryReadyAt", 0)
	root:SetAttribute("DashReadyAt", 0)
	root:SetAttribute("DashEndsAt", 0)
	root:SetAttribute("DashDir", Vector3.zero)
	root:SetAttribute("SprintUntil", 0)
	root:SetAttribute("Charge", "")
	root:SetAttribute("ChargeUntil", 0)
	root:SetAttribute("RecallAsked", false)
end

local function clearState(root: BasePart, ko: boolean)
	root:SetAttribute("KO", ko)
	root:SetAttribute("KOAt", 0)
	root:SetAttribute("KOBySlot", 0)
	root:SetAttribute("KOBounces", 0)
	root:SetAttribute("KOParried", false)
	root:SetAttribute("ThrowWasHeld", false)
	root:SetAttribute("TouchThrowWasHeld", false)
	clearTimers(root)
	-- Counters only ever grow: effects compare them with the last value they saw.
	root:SetAttribute("KOSeq", root:GetAttribute("KOSeq") or 0)
	root:SetAttribute("DashSeq", root:GetAttribute("DashSeq") or 0)
	root:SetAttribute("ParryMissSeq", root:GetAttribute("ParryMissSeq") or 0)
end

-- False when the match folder has no usable spawn for this slot.
local function placeAtSpawn(match: Folder, slot: number, root: BasePart, humanoid: Humanoid): boolean
	local spawnAt = match:GetAttribute(SPAWN_KEYS[slot])
	local floorY = match:GetAttribute("FloorY")
	if typeof(spawnAt) ~= "Vector3" or type(floorY) ~= "number" then
		return false
	end
	local face = match:GetAttribute(FACE_KEYS[slot])
	local flat = if typeof(face) == "Vector3" then Vector3.new(face.X, 0, face.Z) else Vector3.zero
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	placeOnFloor(root, humanoid, spawnAt.X, floorY, spawnAt.Z, flat)
	return true
end

local function resetParticipant(match: Folder, slot: number, root: BasePart, humanoid: Humanoid, roundId: number)
	if not placeAtSpawn(match, slot, root, humanoid) then
		return
	end
	-- A character that spawned while the round is being fought sits it out: respawning is no revival.
	local isLate = root:GetAttribute("RoundSeen") == nil
		and MatchState.isLive(match)
		and not MatchState.isPractice(match)
	clearState(root, isLate)
	-- The skill stays the same for the round. The tutorial teaches the dash; bots have no EquipSkill and dash too.
	local player = MatchState.getPlayer(MatchState.idOf(match, slot))
	local wanted = if player and match:GetAttribute("Tutorial") ~= true then player:GetAttribute("EquipSkill") else nil
	root:SetAttribute("Skill", Skills.get(wanted).id)
	root:SetAttribute("RoundSeen", roundId)
end

-- Practice: back up after Config.PracticeRevive, people where they fell, bots at their spawn.
-- KOBySlot, KOBounces and KOParried stay until the next KO or round. The held-button attributes stay too,
-- or a button held through the KO would throw at once.
local function reviveIfDue(match: Folder, slot: number, id: number, root: BasePart, humanoid: Humanoid)
	if root:GetAttribute("KO") ~= true or not MatchState.isLive(match) then
		return
	end
	if not Rules.isDue(time(), Rules.reviveAt(root:GetAttribute("KOAt") or 0)) then
		return
	end
	root:SetAttribute("KO", false)
	clearTimers(root)
	if MatchState.isBot(id) then
		placeAtSpawn(match, slot, root, humanoid)
	end
	local disc = MatchState.getDisc(match, slot)
	if disc then
		Discs.hold(disc)
	end
end

local function resetDisc(disc: Instance, roundId: number)
	Discs.hold(disc)
	disc:SetAttribute("MaxBounces", Config.MaxBounces)
	disc:SetAttribute("RoundSeen", roundId)
end

local function sendHome(match: Folder, slot: number, root: BasePart, humanoid: Humanoid)
	local exit = match:GetAttribute("ExitPos")
	if typeof(exit) ~= "Vector3" then
		return
	end
	-- Each seat lands on its own spot around the exit so four players do not stack on one point
	local angle = (slot - 1) * math.pi / 2
	exit += Vector3.new(math.cos(angle), 0, math.sin(angle)) * EXIT_SPREAD
	local away = root.Position - exit
	if Vector3.new(away.X, 0, away.Z).Magnitude <= Config.ExitRadius then
		return
	end
	clearState(root, false)
	local face = match:GetAttribute("ExitFace")
	local look = root.CFrame.LookVector
	local flat = if typeof(face) == "Vector3" then face else Vector3.new(look.X, 0, look.Z)
	placeOnFloor(root, humanoid, exit.X, exit.Y, exit.Z, if flat.Magnitude > 0.01 then flat else Vector3.new(0, 0, -1))
end

function Round.Simulate(_deltaTime: number)
	if not RunService:IsServer() then
		return
	end
	for _, match in MatchState.getMatches() do
		local roundId = match:GetAttribute("RoundId")
		if type(roundId) ~= "number" then
			continue
		end
		local closing = match:GetAttribute("Phase") == "Closing"
		for slot = 1, MatchState.MAX_SLOTS do
			local id = MatchState.idOf(match, slot)
			local root = MatchState.getRoot(id)
			local humanoid = if root and root.Parent then root.Parent:FindFirstChildOfClass("Humanoid") else nil
			if root == nil or humanoid == nil then
				continue
			end
			if closing then
				-- Bots stay: MatchService deletes them, and they would land on top of the players.
				if MatchState.getPlayer(id) then
					sendHome(match, slot, root, humanoid)
				end
			elseif root:GetAttribute("RoundSeen") ~= roundId then
				resetParticipant(match, slot, root, humanoid, roundId)
			elseif MatchState.isPractice(match) then
				reviveIfDue(match, slot, id, root, humanoid)
			end
		end
		local discs = match:FindFirstChild("Discs")
		if discs and not closing then
			for _, disc in discs:GetChildren() do
				if disc:GetAttribute("RoundSeen") ~= roundId then
					resetDisc(disc, roundId)
				end
			end
		end
	end
end

return Round
