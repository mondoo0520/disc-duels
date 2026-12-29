--!strict
-- Round reset and teleports. Server only: a client may not have the arena yet, so it must not predict this.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local MatchState = require(script.Parent.MatchState)

local SPAWN_KEYS = { "Spawn1", "Spawn2", "Spawn3", "Spawn4" }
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

local function clearState(root: BasePart, ko: boolean)
	root:SetAttribute("KO", ko)
	root:SetAttribute("KOBySlot", 0)
	root:SetAttribute("KOBounces", 0)
	root:SetAttribute("ThrowWasHeld", false)
	root:SetAttribute("TouchThrowWasHeld", false)
	root:SetAttribute("ThrowAt", 0)
	root:SetAttribute("ParryUntil", 0)
	root:SetAttribute("ParryReadyAt", 0)
	root:SetAttribute("DashReadyAt", 0)
	root:SetAttribute("DashEndsAt", 0)
	root:SetAttribute("DashDir", Vector3.zero)
	-- Counters only ever grow: effects compare them with the last value they saw.
	root:SetAttribute("DashSeq", root:GetAttribute("DashSeq") or 0)
	root:SetAttribute("ParryMissSeq", root:GetAttribute("ParryMissSeq") or 0)
end

local function resetParticipant(match: Folder, slot: number, root: BasePart, humanoid: Humanoid, roundId: number)
	local spawnAt = match:GetAttribute(SPAWN_KEYS[slot])
	local discY = match:GetAttribute("DiscY")
	if typeof(spawnAt) ~= "Vector3" or type(discY) ~= "number" then
		return
	end
	local face = match:GetAttribute(FACE_KEYS[slot])
	local flat = if typeof(face) == "Vector3" then Vector3.new(face.X, 0, face.Z) else Vector3.zero
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	-- A character that spawned while the round is being fought sits it out: respawning is no revival.
	local isLate = root:GetAttribute("RoundSeen") == nil and MatchState.isLive(match)
	clearState(root, isLate)
	placeOnFloor(root, humanoid, spawnAt.X, discY - Config.DiscHeight, spawnAt.Z, flat)
	root:SetAttribute("RoundSeen", roundId)
end

local function resetDisc(disc: Instance, roundId: number)
	disc:SetAttribute("State", "Held")
	disc:SetAttribute("AttackSlot", disc:GetAttribute("OwnerSlot"))
	disc:SetAttribute("Speed", 0)
	disc:SetAttribute("Bounces", 0)
	disc:SetAttribute("MaxBounces", Config.MaxBounces)
	disc:SetAttribute("RoundSeen", roundId)
end

local function sendHome(match: Folder, root: BasePart, humanoid: Humanoid)
	local exit = match:GetAttribute("ExitPos")
	if typeof(exit) ~= "Vector3" then
		return
	end
	local away = root.Position - exit
	if Vector3.new(away.X, 0, away.Z).Magnitude <= Config.ExitRadius then
		return
	end
	clearState(root, false)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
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
					sendHome(match, root, humanoid)
				end
			elseif root:GetAttribute("RoundSeen") ~= roundId then
				resetParticipant(match, slot, root, humanoid, roundId)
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
