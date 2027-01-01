--!strict
-- A cooldown that forgives a bunched arrival: up to `burst` uses back to back, then one every `gap` seconds.
-- Each use pushes a "due" time on by `gap`, so however the requests are timed, no stretch of `t` seconds ever
-- allows more than burst + t / gap of them. The average rate is the same as with a plain cooldown.
local Burst = {}

-- Is a use allowed now? `due` is what `spend` last returned, or nil for someone who has never used it.
function Burst.ready(due: number?, now: number, gap: number, burst: number): boolean
	return (due or 0) - now <= (burst - 1) * gap + 1e-6
end

-- The new due time after a use.
function Burst.spend(due: number?, now: number, gap: number): number
	return math.max(due or 0, now) + gap
end

return Burst
