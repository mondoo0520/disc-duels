--!strict
-- Reads the attributes of the duel pads. Shared by the pad signs and the lobby HUD, so both say the same.

local Workspace = game:GetService("Workspace")

local REACH = 8 -- same as the server: root height above the plate that still counts as standing on it
local SIDES = { "SideA", "SideB" }

local PadInfo = {}

local cachedFolder: Instance? = nil

-- Yields until the lobby has streamed in.
function PadInfo.folder(): Instance
	local folder = cachedFolder
	if not folder then
		local found = Workspace:WaitForChild("Lobby"):WaitForChild("Pads")
		cachedFolder = found
		return found
	end
	return folder
end

local function number(pad: Instance, name: string, default: number): number
	local value = pad:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function isOver(plate: Instance?, position: Vector3): boolean
	if not plate or not plate:IsA("BasePart") then
		return false
	end
	local at = plate.CFrame:PointToObjectSpace(position)
	local half = plate.Size / 2
	return math.abs(at.X) <= half.X and math.abs(at.Z) <= half.Z and at.Y >= 0 and at.Y <= half.Y + REACH
end

-- Pad under the character, or nil. Display only: the server decides who waits.
function PadInfo.standing(root: BasePart?): Instance?
	local folder = cachedFolder
	if not root or not folder then
		return nil
	end
	local position = root.Position
	for _, pad in folder:GetChildren() do
		for _, side in SIDES do
			if isOver(pad:FindFirstChild(side), position) then
				return pad
			end
		end
	end
	return nil
end

function PadInfo.label(pad: Instance): string
	local label = pad:GetAttribute("Label")
	return if type(label) == "string" then label else pad.Name
end

-- "mode · detail" split in two lines. The detail is "" when there is none.
function PadInfo.names(pad: Instance): (string, string)
	local parts = string.split(PadInfo.label(pad), " · ")
	return parts[1], parts[2] or ""
end

-- "Idle", "Waiting", "Starting" or "Busy" (everyone is here, but no arena is free yet).
function PadInfo.state(pad: Instance): string
	local state = pad:GetAttribute("State")
	return if type(state) == "string" then state else "Idle"
end

-- People on the pad and places for people. Bot and practice pads have one place.
function PadInfo.people(pad: Instance): (number, number)
	local sides = if pad:FindFirstChild("SideB") then 2 else 1
	return number(pad, "CountA", 0) + number(pad, "CountB", 0), number(pad, "PerSide", 1) * sides
end

-- Whole seconds until the match starts, or nil when no start is announced.
function PadInfo.seconds(pad: Instance): number?
	local at = number(pad, "StartAtClock", 0)
	if PadInfo.state(pad) ~= "Starting" or at <= 0 then
		return nil
	end
	return math.max(0, math.ceil(at - Workspace:GetServerTimeNow()))
end

-- One line for the sign.
function PadInfo.note(pad: Instance): string
	local state = PadInfo.state(pad)
	if state == "Starting" then
		local seconds = PadInfo.seconds(pad)
		return if seconds and seconds > 0 then "곧 시작 · " .. seconds else "곧 시작"
	elseif state == "Waiting" then
		local people, slots = PadInfo.people(pad)
		return if slots > people then string.format("대기 중 · %d명 더", slots - people) else "대기 중"
	elseif state == "Busy" then
		return "자리 나는 중"
	end
	return "올라서면 시작"
end

return PadInfo
