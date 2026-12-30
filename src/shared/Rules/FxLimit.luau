--!strict
-- A token bucket: allows a short burst, then a steady rate. Keeps effect messages from flooding.
local FxLimit = {}
FxLimit.__index = FxLimit

export type FxLimit = typeof(setmetatable({} :: { rate: number, burst: number, tokens: number, last: number }, FxLimit))

function FxLimit.new(rate: number, burst: number): FxLimit
	return setmetatable({ rate = rate, burst = burst, tokens = burst, last = 0 }, FxLimit)
end

function FxLimit.take(self: FxLimit, now: number): boolean
	self.tokens = math.min(self.burst, self.tokens + math.max(0, now - self.last) * self.rate)
	self.last = now
	if self.tokens < 1 then
		return false
	end
	self.tokens -= 1
	return true
end

return FxLimit
