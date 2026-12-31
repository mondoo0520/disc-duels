--!strict
-- Aim line from the hand to the first wall, floor or ceiling, a ring where it lands and a short piece of the bounce.
-- Only the local player sees it.
-- Uses the same math as the simulation (DiscMath), so the line matches the real first bounce.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local DiscMath = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("DiscMath"))
local Arena = require(script.Parent.Parent.Arena)
local Abilities = require(script.Parent.Abilities) :: any

local MAX_LENGTH = 400
local BOUNCE_LENGTH = 14
local WIDTH = 0.3
-- The line fades towards the crosshair, or it would cover whoever stands there.
local LINE_FADE = NumberSequence.new(0.35, 0.85)
local BOUNCE_FADE = NumberSequence.new(0.35, 1)
local RING_SIZE, RING_WIDTH = 2.6, 0.45
local RING_GAP = 0.06 -- off the surface
local RING_SIDES = 12

type View = { part: Part, points: { Attachment }, line: Beam, bounce: Beam, ring: { Beam } }

local view: View? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local paramsArena: Instance? = nil

local AimPreview = {}

local function castSolids(ctx: any, from: Vector3, radius: number, dir: Vector3, distance: number): (number?, Vector3?)
	local hit = Workspace:Spherecast(from, radius, dir * distance, ctx)
	if hit then
		return hit.Distance, hit.Normal
	end
	return nil, nil
end

-- Start, first contact, end of the bounce (disc centers) and the normal there. No bounce when nothing is in reach.
function AimPreview.path(ctx: any, cast: any, from: Vector3, dir: Vector3): (Vector3, Vector3, Vector3?, Vector3?)
	local radius, skin = Config.DiscRadius, Config.WallSkin
	local start = DiscMath.launchPoint(ctx, from, dir, Config.ThrowOffset, radius, skin, cast)
	local distance, normal = cast(ctx, start, radius, dir, MAX_LENGTH)
	if not distance or not normal then
		return start, start + dir * MAX_LENGTH, nil, nil
	end
	local wall = start + dir * math.max(0, distance - skin)
	local out = DiscMath.reflect(dir, normal)
	local second = cast(ctx, wall, radius, out, BOUNCE_LENGTH)
	return start, wall, wall + out * (second or BOUNCE_LENGTH), normal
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

-- A ring of short beams that lies flat on whatever the disc will touch.
local function newRing(part: Part): { Beam }
	local corners: { Attachment } = {}
	for i = 1, RING_SIDES do
		local corner = Instance.new("Attachment")
		corner.Parent = part
		corners[i] = corner
	end
	local ring: { Beam } = {}
	for i = 1, RING_SIDES do
		local side = newBeam(part, corners[i], corners[i % RING_SIDES + 1], NumberSequence.new(0.25))
		side.FaceCamera = false
		side.Width0, side.Width1 = RING_WIDTH, RING_WIDTH
		ring[i] = side
	end
	return ring
end

-- `at` looks away from the surface.
local function placeRing(shown: View, at: CFrame)
	for i, side in shown.ring do
		local angle = i / RING_SIDES * 2 * math.pi
		local corner = side.Attachment0 :: Attachment
		-- A beam lies across the Z axis of its attachments: Z out of the surface, X along the ring.
		corner.CFrame = at * CFrame.Angles(0, 0, angle) * CFrame.new(0, RING_SIZE / 2, 0) * CFrame.Angles(0, math.pi, 0)
	end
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
		line = newBeam(part, points[1], points[2], LINE_FADE),
		bounce = newBeam(part, points[2], points[3], BOUNCE_FADE),
		ring = newRing(part),
	}
	part.Parent = getFolder()
	return built
end

local function clear()
	if view then
		view.part:Destroy()
		view = nil
	end
	paramsArena = nil
end

local function show(shown: View, line: boolean, bounce: boolean)
	shown.line.Enabled = line
	shown.bounce.Enabled = bounce
	for _, side in shown.ring do
		side.Enabled = bounce
	end
end

local function hide()
	if view then
		show(view, false, false)
	end
end

function AimPreview.update(match: Folder?, _slot: number?, root: BasePart?, dir: Vector3)
	if not match then
		clear()
		return
	end
	local arena = Arena.model(match)
	if
		not arena
		or not root
		or match:GetAttribute("Phase") ~= "Round"
		or root:GetAttribute("KO") == true
		or not Abilities.hasDisc()
	then
		hide()
		return
	end

	if arena ~= paramsArena then
		paramsArena = arena
		params.FilterDescendantsInstances = { arena }
	end
	local current = view
	if not current or not current.part.Parent then
		current = build()
		view = current
	end
	local shown = current :: View

	local start, wall, last, normal = AimPreview.path(params, castSolids, root.Position + Config.Hand, dir)
	shown.part.CFrame = CFrame.new(start)
	shown.points[2].Position = wall - start
	if last and normal then
		shown.points[3].Position = last - start
		placeRing(shown, CFrame.lookAlong(wall - start - normal * (Config.DiscRadius - RING_GAP), normal))
	end
	show(shown, true, last ~= nil)
end

return AimPreview
