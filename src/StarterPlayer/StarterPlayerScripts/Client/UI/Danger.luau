--!strict
-- Warning on the screen edges while a hostile disc flies near me: yellow when it is around, red when it is about to hit.
-- The side it comes from glows most. The middle of the screen stays clear. Strength is the setting "Danger".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local DiscView = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("DiscView")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any

local YELLOW = Color3.fromRGB(255, 214, 40)
local RED = Color3.fromRGB(255, 35, 45)
local RISE, FALL = 14, 5 -- per second
local PULSE_FROM = 0.8
local BASE = 0.35 -- share of the glow on the sides the disc does not come from
local STEP = 0.02

local Danger = {}

Danger.scale = 1 -- written by UI.Settings

-- Share of the glow on each side for a direction in the space of the camera (x right, z behind).
function Danger.sides(x: number, z: number): { Left: number, Right: number, Top: number, Bottom: number }
	local function share(value: number): number
		return BASE + (1 - BASE) * math.clamp(value * 1.3, 0, 1)
	end
	return { Left = share(-x), Right = share(x), Top = share(-z) * 0.7, Bottom = share(z) }
end

function Danger.color(level: number): Color3
	return YELLOW:Lerp(RED, math.clamp((level - 0.4) / 0.45, 0, 1))
end

local started = false

function Danger.build(parent: Instance)
	local gui = Kit.newScreen("Danger", 3, Enum.ScreenInsets.None)
	local edges: { [string]: { frame: Frame, gradient: UIGradient } } = {}
	local function edge(name: string, anchor: Vector2, size: UDim2, rotation: number)
		local frame = Kit.make("Frame", gui, {
			Name = name,
			AnchorPoint = anchor,
			Position = UDim2.fromScale(anchor.X, anchor.Y),
			Size = size,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
			Interactable = false,
		})
		local gradient = Kit.make("UIGradient", frame, {
			Rotation = rotation,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.35, 0.5),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
		edges[name] = { frame = frame, gradient = gradient }
	end
	edge("Left", Vector2.new(0, 0), UDim2.fromScale(0.17, 1), 0)
	edge("Right", Vector2.new(1, 0), UDim2.fromScale(0.17, 1), 180)
	edge("Top", Vector2.new(0, 0), UDim2.fromScale(1, 0.2), 90)
	edge("Bottom", Vector2.new(0, 1), UDim2.fromScale(1, 0.24), 270)
	gui.Enabled = false
	gui.Parent = parent
	local drawn = -1
	return {
		gui = gui,
		draw = function(level: number, strength: number, sides: any)
			gui.Enabled = strength > 0.01
			if not gui.Enabled then
				drawn = -1
				return
			end
			if math.abs(level - drawn) > STEP then
				drawn = level
				-- Red at the edge fades through a warmer tone into nothing.
				local color = ColorSequence.new(Danger.color(level), Danger.color(level * 0.75))
				for _, item in edges do
					item.gradient.Color = color
				end
			end
			for name, item in edges do
				item.frame.BackgroundTransparency = 1 - math.clamp(strength * sides[name], 0, 1)
			end
		end,
	}
end

function Danger.start()
	if started then
		return
	end
	started = true
	local refs = Danger.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	local level = 0
	local sides = Danger.sides(0, 0)
	RunService.RenderStepped:Connect(function(dt: number)
		local target, dir = DiscView.danger()
		if Danger.scale <= 0 then
			target = 0
		end
		level += (target - level) * math.min(1, dt * (if target > level then RISE else FALL))
		if level < 0.01 then
			if refs.gui.Enabled then
				refs.draw(0, 0, sides)
			end
			return
		end
		local camera = Workspace.CurrentCamera
		if target > 0 and camera then
			local flat = camera.CFrame:VectorToObjectSpace(dir)
			sides = Danger.sides(flat.X, flat.Z)
		end
		local pulse = if level > PULSE_FROM then 0.85 + 0.15 * math.sin(os.clock() * 30) else 1
		refs.draw(level, (0.25 + 0.7 * level) * math.min(1, level * 4) * Danger.scale * pulse, sides)
	end)
end

return Danger
