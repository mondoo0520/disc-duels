--!strict
-- Aim line near the floor: up to the first wall, then a short piece of the bounce. Only the local player sees it.
-- Uses the same math as the simulation (DiscMath), so the line matches the real first bounce.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local DiscMath = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("DiscMath"))
local Arena = require(script.Parent.Parent.Arena)
local Abilities = require(script.Parent.Abilities) :: any

local MAX_LENGTH = 150
local BOUNCE_LENGTH = 8
local FLOOR_GAP = 0.3
local WIDTH = 0.35
local LINE_TRANSPARENCY = 0.45

type View = { part: Part, points: { Attachment }, line: Beam, bounce: Beam }

local view: View? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local paramsWalls: Instance? = nil

local AimPreview = {}

local function castWalls(ctx: any, from: Vector3, radius: number, dir: Vector3, distance: number): (number?, Vector3?)
	local hit = Workspace:Spherecast(from, radius, dir * distance, ctx)
	if hit then
		return hit.Distance, hit.Normal
	end
	return nil, nil
end

-- Start, first wall contact and end of the bounce (disc centers). No bounce when no wall is in reach.
function AimPreview.path(ctx: any, cast: any, from: Vector3, dir: Vector3): (Vector3, Vector3, Vector3?)
	local radius, skin = Config.DiscRadius, Config.WallSkin
	local start = DiscMath.launchPoint(ctx, from, dir, Config.ThrowOffset, radius, skin, cast)
	local distance, normal = cast(ctx, start, radius, dir, MAX_LENGTH)
	if not distance or not normal then
		return start, start + dir * MAX_LENGTH, nil
	end
	local wall = start + dir * math.max(0, distance - skin)
	local out = DiscMath.reflect(dir, normal)
	local second = cast(ctx, wall, radius, out, BOUNCE_LENGTH)
	return start, wall, wall + out * (second or BOUNCE_LENGTH)
end

local function newBeam(part: Part, from: Attachment, to: Attachment, transparency: NumberSequence): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = WIDTH
	beam.Width1 = WIDTH
	beam.Color = ColorSequence.new(Config.TeamColorMine)
	beam.Transparency = transparency
	beam.LightEmission = 0.6
	beam.LightInfluence = 0
	beam.Parent = part
	return beam
end

local function getFolder(): Instance
	local folder = Workspace:FindFirstChild("ClientFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ClientFx"
		folder.Parent = Workspace
	end
	return folder :: Instance
end

local function build(): View
	-- Invisible holder: the beams need attachments on a part.
	local part = Instance.new("Part")
	part.Name = "AimPreview"
	part.Size = Vector3.one * 0.05
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false

	local points: { Attachment } = {}
	for i = 1, 3 do
		local point = Instance.new("Attachment")
		point.Parent = part
		points[i] = point
	end
	local built: View = {
		part = part,
		points = points,
		line = newBeam(part, points[1], points[2], NumberSequence.new(LINE_TRANSPARENCY)),
		bounce = newBeam(part, points[2], points[3], NumberSequence.new(LINE_TRANSPARENCY, 1)),
	}
	part.Parent = getFolder()
	return built
end

local function clear()
	if view then
		view.part:Destroy()
		view = nil
	end
	paramsWalls = nil
end

local function hide()
	if view then
		view.line.Enabled = false
		view.bounce.Enabled = false
	end
end

function AimPreview.update(match: Folder?, _slot: number?, root: BasePart?, dir: Vector3)
	if not match then
		clear()
		return
	end
	local arena = Arena.model(match)
	local walls = arena and arena:FindFirstChild("Walls")
	local discY = match:GetAttribute("DiscY")
	if
		not walls
		or not root
		or type(discY) ~= "number"
		or match:GetAttribute("Phase") ~= "Round"
		or root:GetAttribute("KO") == true
		or not Abilities.hasDisc()
	then
		hide()
		return
	end

	if walls ~= paramsWalls then
		paramsWalls = walls
		params.FilterDescendantsInstances = { walls }
	end
	local current = view
	if not current or not current.part.Parent then
		current = build()
		view = current
	end
	local shown = current :: View

	local from = Vector3.new(root.Position.X, discY, root.Position.Z)
	local start, wall, last = AimPreview.path(params, castWalls, from, dir)
	local down = Vector3.new(0, FLOOR_GAP - Config.DiscHeight, 0)
	shown.part.CFrame = CFrame.new(start + down)
	shown.points[2].Position = wall - start
	if last then
		shown.points[3].Position = last - start
	end
	shown.line.Enabled = true
	shown.bounce.Enabled = last ~= nil
end

return AimPreview
