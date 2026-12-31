--!strict
-- Builds the instances of a match: arena clone, discs, match folder. Nothing is parented to the
-- world here; MatchService does that once everything is filled in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MatchState = require(ReplicatedStorage.Simulation.MatchState)

local SLOT_COUNT = 4

export type Layout = {
	arena: Model,
	center: Vector3,
	floorY: number,
	spawns: { Vector3 }, -- bot root positions, by slot
	faces: { Vector3 },
}

export type Seat = { slot: number, team: number, id: number }

local MatchBuilder = {}

local function floorTop(arena: Model): number
	local top = -math.huge
	for _, part in (arena :: any).Floor:GetChildren() do
		if part:IsA("BasePart") then
			top = math.max(top, part.Position.Y + part.Size.Y / 2)
		end
	end
	return top
end

local function flatLook(cframe: CFrame): Vector3
	local look = cframe.LookVector * Vector3.new(1, 0, 1)
	return if look.Magnitude > 0.001 then look.Unit else Vector3.new(0, 0, -1)
end

-- `mode` picks the seats: a 1v1 starts at the Duel markers when the template has them, they are closer to the middle.
function MatchBuilder.arena(template: Model, name: string, center: Vector3, mode: string?): Layout
	local arena = template:Clone()
	arena.Name = name
	-- Whole and at once for the people in the match (MatchService names them), by distance for everybody else.
	arena.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	arena:PivotTo(CFrame.new(center))
	local groundY = floorTop(arena)
	local spawns: { Vector3 } = {}
	local faces: { Vector3 } = {}
	for slot = 1, SLOT_COUNT do
		local markers = (arena :: any).Spawns
		local marker = if mode == "1v1" then markers:FindFirstChild("Duel" .. slot) else nil
		marker = marker or markers["Spawn" .. slot]
		local cframe: CFrame = if marker:IsA("Attachment") then marker.WorldCFrame else marker.CFrame
		spawns[slot] = Vector3.new(cframe.X, groundY + Config.RootHeight, cframe.Z)
		faces[slot] = flatLook(cframe)
	end
	if mode == "Practice" then
		-- Seat 1 is the player and seat 2 the trainer bot; both stand where a straight throw reaches
		local y = groundY + Config.RootHeight
		spawns[1] = Vector3.new(center.X, y, center.Z - Config.PracticePlayerZ)
		faces[1] = Vector3.new(0, 0, 1)
		spawns[2] = Vector3.new(center.X, y, center.Z + Config.PracticeBotZ)
		faces[2] = Vector3.new(0, 0, -1)
	end
	return {
		arena = arena,
		center = center,
		floorY = groundY,
		spawns = spawns,
		faces = faces,
	}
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

-- Match folder with every attribute of the contract (6.1, 14.6) and one disc per seat.
function MatchBuilder.folder(
	name: string,
	mode: string,
	layout: Layout,
	seats: { Seat },
	roundId: number,
	exitPos: Vector3,
	botLevel: number?,
	exitFace: Vector3?
): (Folder, { BasePart })
	local folder = Instance.new("Folder")
	folder.Name = name
	folder:SetAttribute("Mode", mode)
	for slot = 1, SLOT_COUNT do
		folder:SetAttribute("Spawn" .. slot, layout.spawns[slot])
		folder:SetAttribute("Face" .. slot, layout.faces[slot])
		folder:SetAttribute("Slot" .. slot, 0)
		folder:SetAttribute("Team" .. slot, 0)
		folder:SetAttribute("Rematch" .. slot, false)
	end

	local discsModel = Instance.new("Model")
	discsModel.Name = "Discs"
	discsModel.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local discs: { BasePart } = {}
	for _, seat in seats do
		folder:SetAttribute("Slot" .. seat.slot, seat.id)
		folder:SetAttribute("Team" .. seat.slot, seat.team)
		local at = layout.spawns[seat.slot]
		local disc = createDisc(seat.slot, at)
		disc.Parent = discsModel
		table.insert(discs, disc)
	end
	discsModel.Parent = folder

	folder:SetAttribute("RoundId", roundId)
	folder:SetAttribute("LiveAt", 0)
	folder:SetAttribute("SuddenAt", 0)
	folder:SetAttribute("LiveAtClock", 0)
	folder:SetAttribute("SuddenAtClock", 0)
	folder:SetAttribute("ExitPos", exitPos)
	folder:SetAttribute("ExitFace", exitFace)
	folder:SetAttribute("Score1", 0)
	folder:SetAttribute("Score2", 0)
	folder:SetAttribute("FloorY", layout.floorY)
	folder:SetAttribute("SolidCount", MatchState.countSolids(layout.arena)) -- clients count the same way
	folder:SetAttribute("Winner", 0)
	folder:SetAttribute("ShowcaseSlot", 0)
	folder:SetAttribute("ResultAtClock", 0)
	folder:SetAttribute("ResultEndsAtClock", 0)
	folder:SetAttribute("BotLevel", botLevel)
	folder:SetAttribute("Phase", "Loading")
	return folder, discs
end

return MatchBuilder
