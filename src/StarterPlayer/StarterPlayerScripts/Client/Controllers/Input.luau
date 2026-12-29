--!strict
-- Sends the aim direction (flat unit vector) to the simulation through AimBinding every frame.
-- Studio test hook: set the Vector3 attribute "DebugAim" on this module to pin the aim.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Arena = require(script.Parent.Arena)

local MIN_AIM_DISTANCE = 0.5 -- closer than this the direction is too jumpy
local IS_STUDIO = RunService:IsStudio()

local player = Players.LocalPlayer
local connection: RBXScriptConnection? = nil
local binding: InputBinding? = nil
local lastDirection = Vector3.new(0, 0, -1)
local warned = false

local Input = {}

-- Flat unit vector, or nil for zero, NaN and infinite input.
local function flatUnit(v: Vector3, minLength: number): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	local length = flat.Magnitude
	if length >= minLength and length < math.huge then
		return flat / length
	end
	return nil
end

-- The context is created by the server and may arrive late or be replaced.
local function getBinding(): InputBinding?
	local current = binding
	if current and current:IsDescendantOf(player) then
		return current
	end
	local context = player:FindFirstChild("GameplayContext")
	local action = context and context:FindFirstChild("AimAction")
	local found = action and action:FindFirstChild("AimBinding")
	binding = if found and found:IsA("InputBinding") then found else nil
	return binding
end

-- Where the mouse ray crosses the disc flight plane, seen from the character.
local function mouseDirection(root: BasePart): Vector3?
	if UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
		return nil
	end
	local match = Arena.current()
	local discY = match and match:GetAttribute("DiscY")
	local camera = Workspace.CurrentCamera
	if type(discY) ~= "number" or not camera then
		return nil
	end

	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	if math.abs(ray.Direction.Y) < 1e-4 then
		return nil
	end
	local distance = (discY - ray.Origin.Y) / ray.Direction.Y
	if distance <= 0 then
		return nil
	end
	return flatUnit(ray.Origin + ray.Direction * distance - root.Position, MIN_AIM_DISTANCE)
end

local function getDirection(): Vector3
	if IS_STUDIO then
		local pinned = script:GetAttribute("DebugAim")
		local direction = if typeof(pinned) == "Vector3" then flatUnit(pinned, 1e-3) else nil
		if direction then
			return direction
		end
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return mouseDirection(root) or flatUnit(root.CFrame.LookVector, 1e-3) or lastDirection
	end
	return lastDirection
end

local function update()
	local target = getBinding()
	if not target then
		return
	end
	lastDirection = getDirection()
	local ok, message = pcall(target.Fire, target, lastDirection)
	if not ok and not warned then
		warned = true
		warn("[DD] AimBinding:Fire failed: " .. tostring(message))
	end
end

function Input.start()
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
end

return Input
