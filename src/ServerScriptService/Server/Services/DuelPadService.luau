--!strict
-- Lobby duel pads. The server checks who stands on a pad; nothing comes from the client.
-- A pad is a Model under Workspace.Lobby.Pads with a "Plate" part and a PadMode attribute.

local Players = game:GetService("Players")

local MatchService = require(script.Parent.MatchService)

local CHECK_INTERVAL = 0.2
local RETRY_DELAY = 2 -- per player, after any start attempt
local PAD_BOT_DIFFICULTY = 1 -- the first bot has to be beatable
local MAX_HEIGHT = 8 -- root height above the plate that still counts as standing on it

local DuelPadService = {}

local nextTryAt: { [Player]: number } = {}
local started = false

local function isOnPlate(plate: BasePart, position: Vector3): boolean
	local offset = plate.CFrame:PointToObjectSpace(position)
	local half = plate.Size / 2
	return math.abs(offset.X) <= half.X
		and math.abs(offset.Z) <= half.Z
		and offset.Y >= 0
		and offset.Y <= half.Y + MAX_HEIGHT
end

local function checkPads(pads: Instance)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		if now < (nextTryAt[player] or 0) then
			continue
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			continue
		end
		for _, pad in pads:GetChildren() do
			local plate = pad:FindFirstChild("Plate")
			if
				pad:GetAttribute("PadMode") == "Bot"
				and plate
				and plate:IsA("BasePart")
				and isOnPlate(plate, root.Position)
			then
				nextTryAt[player] = now + RETRY_DELAY
				local name, reason = MatchService.startBotMatch(player, PAD_BOT_DIFFICULTY, true)
				if not name then
					print(`[DD] pad: no match for {player.UserId}: {reason}`)
				end
				break
			end
		end
	end
end

function DuelPadService.start()
	if started then
		return
	end
	started = true
	local pads = workspace:WaitForChild("Lobby"):WaitForChild("Pads")
	Players.PlayerRemoving:Connect(function(player: Player)
		nextTryAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			checkPads(pads)
		end
	end)
end

return DuelPadService
