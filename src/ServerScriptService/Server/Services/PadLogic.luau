--!strict
-- Duel pad rules as plain functions: who stands on a plate, who holds a seat, when the pad starts.
-- No services and no clock, so ServerStorage.Tests.ServerTests can run it in Edit.

export type State = "Idle" | "Waiting" | "Starting" | "Busy"

export type Pad = {
	state: State,
	startAt: number, -- 0 unless Starting
	waitSince: number?, -- when the pad stopped being empty
	retryAt: number, -- Busy until then
	offer: boolean, -- the waiting people may ask for bots
	fill: boolean, -- they did
}

export type Input = {
	countA: number,
	countB: number,
	needA: number,
	needB: number, -- 0 for bot and practice pads
	changed: boolean, -- the seated people are not the same as in the last step
}

local MAX_HEIGHT = 8 -- root height above the plate that still counts as standing on it

local PadLogic = {}

-- The plates are turned, so the test runs in the plate's own space.
function PadLogic.isOnPlate(plate: CFrame, size: Vector3, position: Vector3): boolean
	local offset = plate:PointToObjectSpace(position)
	return math.abs(offset.X) <= size.X / 2
		and math.abs(offset.Z) <= size.Z / 2
		and offset.Y >= 0
		and offset.Y <= size.Y / 2 + MAX_HEIGHT
end

-- Keeps `queue` in order of arrival. The first `seats` entries hold a seat, the rest wait behind them.
-- Returns the seats taken and whether the seated people changed.
function PadLogic.updateQueue(queue: { any }, standing: { any }, seats: number): (number, boolean)
	local before = table.move(queue, 1, math.min(#queue, seats), 1, {})
	for i = #queue, 1, -1 do
		if not table.find(standing, queue[i]) then
			table.remove(queue, i)
		end
	end
	for _, who in standing do
		if not table.find(queue, who) then
			table.insert(queue, who)
		end
	end
	local count = math.min(#queue, seats)
	local changed = count ~= #before
	for i = 1, count do
		changed = changed or queue[i] ~= before[i]
	end
	return count, changed
end

function PadLogic.new(): Pad
	return { state = "Idle", startAt = 0, waitSince = nil, retryAt = 0, offer = false, fill = false }
end

function PadLogic.reset(pad: Pad)
	pad.state = "Idle"
	pad.startAt = 0
	pad.waitSince = nil
	pad.retryAt = 0
	pad.offer = false
	pad.fill = false
end

-- Advances the pad. Returns true when its match has to start now.
function PadLogic.step(pad: Pad, now: number, input: Input, startDelay: number, offerAfter: number): boolean
	if input.countA + input.countB == 0 then
		PadLogic.reset(pad)
		return false
	end
	local since = pad.waitSince or now
	pad.waitSince = since
	if input.changed then
		pad.fill = false
		if pad.state == "Starting" then
			pad.state = "Waiting" -- a new line-up gets the whole delay again
		end
	end
	if pad.state == "Busy" and now < pad.retryAt then
		return false
	end

	local full = pad.fill or (input.countA >= input.needA and input.countB >= input.needB)
	if not full then
		pad.state = "Waiting"
		pad.startAt = 0
	elseif pad.state ~= "Starting" then
		pad.state = "Starting"
		pad.startAt = now + startDelay
	end
	pad.offer = input.needB > 0 and pad.state == "Waiting" and now - since >= offerAfter
	return pad.state == "Starting" and now >= pad.startAt
end

-- False when bots are not on offer.
function PadLogic.requestFill(pad: Pad): boolean
	if not pad.offer then
		return false
	end
	pad.fill = true
	return true
end

-- The match could not be made (for example every arena is in use): try again after a pause.
function PadLogic.startFailed(pad: Pad, now: number, retryDelay: number)
	pad.state = "Busy"
	pad.startAt = 0
	pad.retryAt = now + retryDelay
	pad.offer = false
end

return PadLogic
