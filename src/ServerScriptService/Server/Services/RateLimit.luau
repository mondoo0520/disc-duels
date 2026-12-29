--!strict
-- One accepted call per key and interval. The clock is an argument, so tests need no waiting.

export type Limiter = {
	allow: (key: any, now: number) -> boolean,
	forget: (key: any) -> (),
}

local RateLimit = {}

-- A refused call does not push the next accepted one further away.
function RateLimit.new(interval: number): Limiter
	local last: { [any]: number } = {}
	return {
		allow = function(key: any, now: number): boolean
			local at = last[key]
			if at and now - at < interval then
				return false
			end
			last[key] = now
			return true
		end,
		forget = function(key: any)
			last[key] = nil
		end,
	}
end

return RateLimit
