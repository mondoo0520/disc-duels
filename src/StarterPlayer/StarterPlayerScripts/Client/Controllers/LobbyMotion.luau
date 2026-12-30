--!strict
-- Turns the models with the tag Spin in the lobby, for example the discs on show in the shop zone.
-- Only on this client and only outside a match.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Arena = require(script.Parent:WaitForChild("Arena")) :: any

local TAG = "Spin"
local TURN = math.rad(45) -- per second

local LobbyMotion = {}
local started = false

function LobbyMotion.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(function(dt)
		if Arena.current() then
			return
		end
		local turn = CFrame.Angles(0, TURN * math.min(dt, 0.1), 0)
		for _, model in CollectionService:GetTagged(TAG) do
			if model:IsA("Model") then
				local pivot = model:GetPivot()
				model:PivotTo(CFrame.new(pivot.Position) * turn * pivot.Rotation)
			end
		end
	end)
end

return LobbyMotion
