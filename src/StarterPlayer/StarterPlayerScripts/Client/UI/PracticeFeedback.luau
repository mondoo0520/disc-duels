--!strict
-- Practice and tutorial: says for a moment what just went wrong. Only the player's own knockouts and misses.
-- Any screen may ask in the same frame; the answer is "" when there is nothing to say.

local SHOWN = 2.4 -- seconds
local TOO_EARLY = 1.2 -- a miss this shortly before the hit: pressed, but too soon

local HIT = "맞았어요! 원반이 닿기 직전에 누르세요"
local EARLY = "조금 빨랐어요! 더 가까이 왔을 때 누르세요"
local MISS = "빗나갔어요. 원반이 더 가까울 때 누르세요"
local DASH_HIT = "맞았어요! 옆으로 움직이면서 대시하세요"

local PracticeFeedback = {}

local seenRoot: BasePart? = nil
local misses, knockouts = 0, 0
local missedAt = -math.huge
local text = ""
local untilAt = 0

local function count(root: BasePart, name: string): number
	local value = root:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- `dashing`: the lesson is about the dash, not about the parry.
function PracticeFeedback.text(root: BasePart?, dashing: boolean?): string
	if not root then
		seenRoot = nil
		return ""
	end
	local now = os.clock()
	local newMisses, newKnockouts = count(root, "ParryMissSeq"), count(root, "KOSeq")
	if root ~= seenRoot then
		seenRoot = root
		untilAt = 0
	else
		if newMisses ~= misses then
			missedAt = now
			if not dashing then
				text, untilAt = MISS, now + SHOWN
			end
		end
		if newKnockouts ~= knockouts then
			text = if dashing then DASH_HIT elseif now - missedAt <= TOO_EARLY then EARLY else HIT
			untilAt = now + SHOWN
		end
	end
	misses, knockouts = newMisses, newKnockouts
	if dashing and text ~= DASH_HIT then
		untilAt = 0 -- left over from the parry lesson
	end
	return if now < untilAt then text else ""
end

return PracticeFeedback
