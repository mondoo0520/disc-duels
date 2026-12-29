--!strict
-- Sends the aim direction (flat unit vector) to the simulation through AimBinding every frame.
-- The aim is where the center of the screen points, the same for mouse, touch and gamepad.
-- Studio test hook: set the Vector3 attribute "DebugAim" on this module to pin the aim.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Arena = require(script.Parent.Arena)
local Abilities = require(script:WaitForChild("Abilities")) :: any
local AimPreview = require(script:WaitForChild("AimPreview")) :: any

local STEP_NAME = "DiscDuelsAim"
-- Distance in front of the character where the crosshair point starts to count, and where it counts fully.
-- Closer than that the direction is too jumpy, so the flat view direction is used.
local NEAR_START = 4
local NEAR_FULL = 8
local IS_STUDIO = RunService:IsStudio()

local player = Players.LocalPlayer
local started = false
local bindings: { [string]: InputBinding } = {}
local lastDirection = Vector3.new(0, 0, -1)
local warned = false

local Input = {}

-- Flat unit vector, or nil for zero, NaN and infinite input.
local function flatUnit(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	local length = flat.Magnitude
	if length >= 1e-3 and length < math.huge then
		return flat / length
	end
	return nil
end

-- Scriptable binding of an action. The server creates the context, so it may arrive late or be replaced.
function Input.getBinding(actionName: string, bindingName: string): InputBinding?
	local current = bindings[actionName]
	if current and current:IsDescendantOf(player) then
		return current
	end
	local context = player:FindFirstChild("GameplayContext")
	local action = context and context:FindFirstChild(actionName)
	local found = action and action:FindFirstChild(bindingName)
	if found and found:IsA("InputBinding") then
		bindings[actionName] = found
		return found
	end
	return nil
end

-- Direction from the character to the point where the view ray crosses the disc flight plane.
function Input.aimFromView(view: CFrame, from: Vector3, discY: number): Vector3?
	local look = view.LookVector
	local flatLook = flatUnit(look)
	if not flatLook then
		return nil
	end
	local distance = if math.abs(look.Y) > 1e-4 then (discY - view.Position.Y) / look.Y else -1
	if distance <= 0 then
		return flatLook
	end
	local delta = view.Position + look * distance - from
	local right = Vector3.new(-flatLook.Z, 0, flatLook.X)
	local ahead = delta:Dot(flatLook)
	if ahead <= NEAR_START then
		return flatLook
	end
	-- Fade the sideways part in, so the aim does not jump at the near limit.
	local side = delta:Dot(right) * math.min(1, (ahead - NEAR_START) / (NEAR_FULL - NEAR_START))
	return flatUnit(flatLook * ahead + right * side) or flatLook
end

local function getDirection(match: Folder?, root: BasePart?): Vector3
	if IS_STUDIO then
		local pinned = script:GetAttribute("DebugAim")
		local direction = if typeof(pinned) == "Vector3" then flatUnit(pinned) else nil
		if direction then
			return direction
		end
	end
	if not root then
		return lastDirection
	end

	local discY = match and match:GetAttribute("DiscY")
	local camera = Workspace.CurrentCamera
	if type(discY) == "number" and camera then
		local direction = Input.aimFromView(camera.CFrame, root.Position, discY)
		if direction then
			return direction
		end
	end
	return flatUnit(root.CFrame.LookVector) or lastDirection
end

-- Runs right after the Camera controller, so the aim uses the view of this very frame.
local function step()
	local match, slot = Arena.current()
	local root = Arena.localRoot()
	lastDirection = getDirection(match, root)
	Abilities.update(match, slot, root)
	AimPreview.update(match, slot, root, lastDirection)

	local target = Input.getBinding("AimAction", "AimBinding")
	if not target then
		return
	end
	local ok, message = pcall(target.Fire, target, lastDirection)
	if not ok and not warned then
		warned = true
		warn("[DD] AimBinding:Fire failed: " .. tostring(message))
	end
end

function Input.start()
	if started then
		return
	end
	started = true
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, step)
end

return Input
