--!strict
-- Numbers of everything that grows outside a fight (contract 26): the experience chain, rebirths and boxes. Pure.

local Cosmetics = require(script.Parent.Cosmetics)

export type BoxKind = "Skill" | "Emote"

local Growth = {}

-- Experience factor after each step of the chain. Level experience only: not coins, not the battle pass.
Growth.BOOSTS = { 1.5, 2, 2.5, 3, 4, 5 }
Growth.BOOST_COINS = 12 -- coins per Robux for a step that was already reached

Growth.REBIRTH_FIRST = 5 -- level of the first rebirth
Growth.REBIRTH_STEP = 3 -- more for each one after
Growth.REBIRTH_TOP = 30
Growth.REBIRTH_COINS = 300

Growth.BOX_KINDS = { "Skill", "Emote" } :: { BoxKind }
Growth.BOX_NAMES = { Skill = "스킬 상자", Emote = "춤 상자" }
Growth.BOX_PRICE = 250 -- coins
Growth.DUPLICATE = 50 -- coins for something already owned
-- Boxes for coins or Robux are "paid random items" (coins are sold for Robux). Turn this on only together with that answer
-- in the content questionnaire on Roblox. Boxes from levels are free and always open. Studio sells anyway, for testing.
Growth.SELL_BOXES = false

function Growth.boostFactor(step: number): number
	return if step > 0 then Growth.BOOSTS[math.min(step, #Growth.BOOSTS)] else 1
end

-- Level that rebirth number `done` + 1 needs.
function Growth.rebirthLevel(done: number): number
	return math.min(Growth.REBIRTH_FIRST + Growth.REBIRTH_STEP * done, Growth.REBIRTH_TOP)
end

-- Every level from 2 on comes with one box: skills on even levels, dances on odd ones.
function Growth.boxOfLevel(level: number): BoxKind
	return if level % 2 == 0 then "Skill" else "Emote"
end

function Growth.isBox(kind: any): boolean
	return kind == "Skill" or kind == "Emote"
end

-- What a box can hold, the likely things first. The weights are the chances in percent.
function Growth.pool(kind: BoxKind): { any }
	local out = {}
	for _, item in Cosmetics.list(kind) do
		if item.source == "Box" then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a: any, b: any): boolean
		return if a.weight == b.weight then a.id < b.id else a.weight > b.weight
	end)
	return out
end

-- `roll` is in [0, 1).
function Growth.draw(kind: BoxKind, roll: number): any
	local pool = Growth.pool(kind)
	local total = 0
	for _, item in pool do
		total += item.weight
	end
	local at = roll * total
	for _, item in pool do
		at -= item.weight
		if at < 0 then
			return item
		end
	end
	return pool[#pool]
end

return Growth
