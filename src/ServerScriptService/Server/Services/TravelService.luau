--!strict
-- Puts a player on a duel pad of the kind they picked in the play window or the mission list (contract 18.2).
-- The client only names the kind. Works outside a match; the pads themselves decide who waits and when it starts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DuelPadService = require(script.Parent.DuelPadService)
local MatchService = require(script.Parent.MatchService)
local RateLimit = require(script.Parent.RateLimit)

local REQUEST_INTERVAL = 0.9 -- the client sends at most one per second
local R6_LEG_LENGTH = 2
local SPREAD = 2 -- studs beside the middle of the plate, so two arrivals do not stack
local FRONT = 8 -- studs before the plate when every pad is taken

local TARGETS: { [string]: { mode: string, level: number? } } = {
	Practice = { mode = "Practice" },
	BotEasy = { mode = "Bot", level = 1 },
	BotHard = { mode = "Bot", level = 3 },
	Duel1v1 = { mode = "1v1" },
	Duel2v2 = { mode = "2v2" },
}

local TravelService = {}

local requestLimit = RateLimit.new(REQUEST_INTERVAL)
local started = false

local function number(pad: Instance, name: string, default: number): number
	local value = pad:GetAttribute(name)
	return if type(value) == "number" then value else default
end

-- Pad and plate for this kind: where someone already waits, else a free pad. The third value is false when all are
-- taken; the pad is then only the place to stand in front of. nil when the lobby has no such pad.
function TravelService.pick(pads: { Instance }, target: string): (Instance?, string, boolean)
	local want = TARGETS[target]
	if not want then
		return nil, "SideA", false
	end
	local best: Instance?, bestScore, bestSide = nil, -1, "SideA"
	local any: Instance? = nil
	for _, pad in pads do
		if pad:GetAttribute("PadMode") ~= want.mode or (want.level and pad:GetAttribute("BotLevel") ~= want.level) then
			continue
		end
		any = any or pad
		local perSide = number(pad, "PerSide", 1)
		local a, b = number(pad, "CountA", 0), number(pad, "CountB", 0)
		local twoSides = pad:FindFirstChild("SideB") ~= nil
		local roomA, roomB = a < perSide, twoSides and b < perSide
		local state = pad:GetAttribute("State")
		if (roomA or roomB) and state ~= "Starting" and state ~= "Busy" and a + b > bestScore then
			best, bestScore = pad, a + b
			-- The emptier side: two people who come one after the other face each other.
			bestSide = if roomB and (not roomA or b < a) then "SideB" else "SideA"
		end
	end
	if best then
		return best, bestSide, true
	end
	return any, "SideA", false
end

-- Floor point and facing on a plate, or in front of it when `free` is false. `shift` is -1..1.
function TravelService.spot(pad: Instance, side: string, free: boolean, shift: number): (Vector3?, Vector3)
	local plate = pad:FindFirstChild(side)
	if not plate or not plate:IsA("BasePart") then
		return nil, -Vector3.zAxis
	end
	local other = pad:FindFirstChild(if side == "SideA" then "SideB" else "SideA")
	local toward = if other and other:IsA("BasePart") then other.Position - plate.Position else plate.CFrame.LookVector
	local face = (toward * Vector3.new(1, 0, 1)).Unit
	local across = face:Cross(Vector3.yAxis)
	local at = plate.Position + across * shift * SPREAD
	if free then
		return at + Vector3.yAxis * plate.Size.Y / 2, face
	end
	return at - face * (plate.Size.Z / 2 + FRONT) - Vector3.yAxis * plate.Size.Y / 2, face
end

local function place(root: BasePart, humanoid: Humanoid, floor: Vector3, face: Vector3): Vector3
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEG_LENGTH else 0
	local position = floor + Vector3.yAxis * (humanoid.HipHeight + legs + root.Size.Y / 2)
	root.CFrame = CFrame.lookAt(position, position + face)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return position
end

local function onRequest(player: Player, target: unknown)
	if typeof(target) ~= "string" or not TARGETS[target] or not requestLimit.allow(player, os.clock()) then
		return
	end
	if MatchService.isInMatch(player) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end
	local pad, side, free = TravelService.pick(workspace.Lobby.Pads:GetChildren(), target)
	if not pad then
		return
	end
	local floor, face = TravelService.spot(pad, side, free, math.random() * 2 - 1)
	if floor then
		DuelPadService.welcome(player)
		local position = place(root, humanoid, floor, face)
		ReplicatedStorage.Shared.Remotes.TravelRequest:FireClient(player, position, face)
	end
end

function TravelService.start()
	if started then
		return
	end
	started = true
	ReplicatedStorage.Shared.Remotes.TravelRequest.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(requestLimit.forget)
end

return TravelService
