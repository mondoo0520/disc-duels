--!strict
-- Over-the-shoulder view during a match, layered on top of the default camera (CameraType Custom).
-- The default camera reads only the rotation back from CurrentCamera and rebuilds the position from its
-- subject every frame, so the shoulder shift never adds up and a new rotation written here is kept.
-- Never writes to the character or the Humanoid: those are predicted.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Arena = require(script.Parent.Arena)

local STEP_NAME = "DiscDuelsCamera"
local SHOULDER_RIGHT = 2.2
local SHOULDER_UP = 0.8
local DISTANCE = 11 -- fixed zoom during a match
local BLEND_TIME = 0.25 -- moving in and out of the shoulder view
local ROUND_PITCH = math.rad(-9) -- puts the center of the screen on the far side of the arena
local FACE_TIMEOUT = 2
local SPAWN_RADIUS = 8 -- closer than this the root has been moved to its spawn
local CAST_RADIUS = 0.5
local CAST_SKIN = 0.05
local RECOVER_RATE = 8 -- how fast the camera backs off again after a wall pushed it in

type Cast = (from: Vector3, move: Vector3) -> number
type Saved = {
	minZoom: number,
	maxZoom: number,
}

local player = Players.LocalPlayer
local started = false
local saved: Saved? = nil
local mouseLocked = false
local weight = 0 -- 0 default view, 1 shoulder view
local pull = 0 -- studs the walls take off the camera distance

local facedRound: number? = nil
local facedCharacter: Model? = nil
local faceUntil = 0

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Include
local paramsArena: Instance? = nil

local Camera = {}

-- How far a small sphere can move before it touches the arena.
local function castArena(from: Vector3, move: Vector3): number
	local length = move.Magnitude
	if not paramsArena or length < 1e-3 then
		return length
	end
	local hit = Workspace:Spherecast(from, CAST_RADIUS, move, wallParams)
	return if hit then math.max(0, hit.Distance - CAST_SKIN) else length
end

local function setArena(arena: Instance?)
	if arena ~= paramsArena then
		paramsArena = arena
		wallParams.FilterDescendantsInstances = if arena then { arena } else {}
	end
end

-- Shoulder pivot, wanted distance behind it, and the distance the walls allow.
function Camera.shoulder(base: CFrame, focus: Vector3, amount: number, cast: Cast): (Vector3, number, number)
	local side = (base.RightVector * SHOULDER_RIGHT + base.UpVector * SHOULDER_UP) * amount
	local pivot = focus
	if side.Magnitude > 1e-3 then
		pivot += side.Unit * cast(focus, side)
	end
	local distance = (base.Position - focus).Magnitude
	return pivot, distance, cast(pivot, -base.LookVector * distance)
end

-- Same orbit, but looking along `face` with the round-start pitch. Nil when `face` is unusable.
function Camera.facing(base: CFrame, focus: Vector3, face: any): CFrame?
	if typeof(face) ~= "Vector3" then
		return nil
	end
	local flat = Vector3.new(face.X, 0, face.Z)
	local length = flat.Magnitude
	if length < 0.1 or length == math.huge then
		return nil
	end
	local look = flat / length * math.cos(ROUND_PITCH) + Vector3.yAxis * math.sin(ROUND_PITCH)
	return CFrame.lookAlong(focus - look * (base.Position - focus).Magnitude, look)
end

-- Fixed zoom while a match runs; the player's zoom range comes back after.
-- The camera mode (Classic) and the shift lock switch (off) cannot be written by game scripts,
-- so they are set once on StarterPlayer in the place itself.
local function setMatchMode(on: boolean)
	local before = saved
	if on and not before then
		saved = {
			minZoom = player.CameraMinZoomDistance,
			maxZoom = player.CameraMaxZoomDistance,
		}
		if DISTANCE >= player.CameraMinZoomDistance then
			player.CameraMaxZoomDistance = DISTANCE
			player.CameraMinZoomDistance = DISTANCE
		else
			player.CameraMinZoomDistance = DISTANCE
			player.CameraMaxZoomDistance = DISTANCE
		end
	elseif not on and before then
		saved = nil
		player.CameraMinZoomDistance = math.min(before.minZoom, DISTANCE)
		player.CameraMaxZoomDistance = before.maxZoom
		player.CameraMinZoomDistance = before.minZoom
	end
end

-- The default camera rewrites MouseBehavior every frame, so the lock is written again after it.
local function setMouseLock(on: boolean)
	if on then
		mouseLocked = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	elseif mouseLocked then
		mouseLocked = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

-- Turns the view to FaceN on every new round. Held until the character stands on its spawn,
-- because the new RoundId can arrive before the move.
local function faceRound(match: Folder, slot: number, base: CFrame, focus: Vector3): CFrame
	local now = os.clock()
	local roundId = match:GetAttribute("RoundId")
	local character = player.Character
	if type(roundId) == "number" and (roundId ~= facedRound or character ~= facedCharacter) then
		facedRound = roundId
		facedCharacter = character
		faceUntil = now + FACE_TIMEOUT
	end
	if now >= faceUntil then
		return base
	end

	local spawnPoint = match:GetAttribute("Spawn" .. slot)
	local root = Arena.localRoot()
	if root and typeof(spawnPoint) == "Vector3" then
		local delta = root.Position - spawnPoint
		if Vector3.new(delta.X, 0, delta.Z).Magnitude <= SPAWN_RADIUS then
			faceUntil = 0 -- this is the last forced frame
		end
	end
	return Camera.facing(base, focus, match:GetAttribute("Face" .. slot)) or base
end

local function step(dt: number)
	local match, slot = Arena.current()
	local active = match ~= nil and slot ~= nil and match:GetAttribute("Phase") ~= "Closing"
	setMatchMode(active)
	setMouseLock(
		active
			and Arena.isFighting(match)
			and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
			and not GuiService.MenuIsOpen
	)
	setArena(if active and match then Arena.model(match) else nil)
	weight = math.clamp(weight + (if active then dt else -dt) / BLEND_TIME, 0, 1)

	local camera = Workspace.CurrentCamera
	if not active then
		facedRound = nil
	end
	if not camera or camera.CameraType ~= Enum.CameraType.Custom or weight <= 0 then
		pull = 0
		return
	end

	local base = camera.CFrame
	local focus = camera.Focus.Position
	if active and match and slot then
		base = faceRound(match, slot, base, focus)
	end
	local pivot, distance, allowed = Camera.shoulder(base, focus, weight, castArena)
	pull = math.max(distance - allowed, pull * math.exp(-RECOVER_RATE * dt))
	camera.CFrame = base.Rotation + (pivot - base.LookVector * math.max(0, distance - pull))
end

function Camera.start()
	if started then
		return
	end
	started = true
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, step)
end

return Camera
