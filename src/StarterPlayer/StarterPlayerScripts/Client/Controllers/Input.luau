--!strict
-- Sends the aim direction (unit vector, up and down included) to the simulation through AimBinding every frame.
-- The aim goes from the hand to what the center of the screen points at, the same for mouse, touch and gamepad.
-- Studio test hook: set the Vector3 attribute "DebugAim" on this module to pin the aim.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Simulation = ReplicatedStorage:WaitForChild("Simulation")
local DiscMath = (require :: any)(Simulation:WaitForChild("DiscMath"))
local MatchState = (require :: any)(Simulation:WaitForChild("MatchState"))
local Arena = require(script.Parent.Arena)
local Camera = require(script.Parent.Camera) :: any
local Abilities = require(script:WaitForChild("Abilities")) :: any
local AimPreview = require(script:WaitForChild("AimPreview")) :: any

local STEP_NAME = "DiscDuelsAim"
-- The camera looks from beside the character, so the distance of the point under the crosshair matters. Closer than
-- NEAR the direction would get jumpy: such a point counts as this far.
local NEAR = 10
local FAR = 400
local IS_STUDIO = RunService:IsStudio()

local player = Players.LocalPlayer
local started = false
local bindings: { [string]: InputBinding } = {}
local lastDirection = Vector3.new(0, 0, -1)
local warned = false
local lockSent = false
local rayArena: Instance? = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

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

-- Direction from the hand to the point the center of the view is on. `reachOf` tells how far that is.
function Input.aimFromView(view: CFrame, from: Vector3, reachOf: (start: Vector3, look: Vector3) -> number): Vector3
	local look = view.LookVector
	-- Walls between the camera and the character are see-through and do not count: start beside the character.
	local start = view.Position + look * math.max(0, (from - view.Position):Dot(look))
	return (start + look * math.max(NEAR, reachOf(start, look)) - from).Unit
end

-- Distance to the first solid thing of the arena or the first enemy under the crosshair.
local function reachIn(match: Folder, mySlot: number): (start: Vector3, look: Vector3) -> number
	return function(start, look)
		local arena = Arena.model(match)
		if arena and arena ~= rayArena then
			rayArena = arena
			rayParams.FilterDescendantsInstances = { arena }
		end
		local hit = if arena then Workspace:Raycast(start, look * FAR, rayParams) else nil
		local far = if hit then hit.Distance else FAR
		local reach = far
		local team = MatchState.teamOf(match, mySlot)
		for slot = 1, MatchState.MAX_SLOTS do
			local id = MatchState.idOf(match, slot)
			local root = if id ~= 0 and MatchState.teamOf(match, slot) ~= team then MatchState.getRoot(id) else nil
			if root and root:GetAttribute("KO") ~= true then
				local distance, t =
					DiscMath.segmentBody(start, start + look * far, root.Position, Config.BodyLow, Config.BodyHigh)
				if distance <= Config.HitRadius then
					reach = math.min(reach, far * t)
				end
			end
		end
		return reach
	end
end

local function getDirection(match: Folder?, slot: number?, root: BasePart?): Vector3
	if IS_STUDIO then
		local pinned = script:GetAttribute("DebugAim")
		if typeof(pinned) == "Vector3" and pinned.Magnitude > 0.01 then
			return pinned.Unit
		end
	end
	if not root then
		return lastDirection
	end

	local camera = Workspace.CurrentCamera
	if match and slot and camera then
		return Input.aimFromView(camera.CFrame, root.Position + Config.Hand, reachIn(match, slot))
	end
	if camera and Camera.isLobbyLocked() then
		return flatUnit(camera.CFrame.LookVector) or lastDirection
	end
	return flatUnit(root.CFrame.LookVector) or lastDirection
end

-- Tells the simulation that the body follows the view in the lobby.
local function sendLock()
	local locked = Camera.isLobbyLocked()
	if locked == lockSent then
		return
	end
	local binding = Input.getBinding("FaceAction", "LockBinding")
	if binding and pcall(binding.Fire, binding, locked) then
		lockSent = locked
	end
end

-- Runs right after the Camera controller, so the aim uses the view of this very frame.
local function step()
	local match, slot = Arena.current()
	local root = Arena.localRoot()
	lastDirection = getDirection(match, slot, root)
	Abilities.update(match, slot, root)
	AimPreview.update(match, slot, root, lastDirection)
	sendLock()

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
