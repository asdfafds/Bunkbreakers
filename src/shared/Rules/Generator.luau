--!strict
-- Produces a resource over time and holds it until someone stands close enough to take it.
export type Generator = { resource: string, interval: number, cap: number, stored: number, elapsed: number }

local Generator = {}

function Generator.new(resource: string, interval: number, cap: number): Generator
	return { resource = resource, interval = interval, cap = cap, stored = 0, elapsed = 0 }
end

function Generator.step(gen: Generator, dt: number, rate: number)
	if gen.stored >= gen.cap then
		gen.elapsed = 0
		return
	end
	gen.elapsed += dt * rate
	local made = math.floor(gen.elapsed / gen.interval)
	if made > 0 then
		gen.elapsed -= made * gen.interval
		gen.stored = math.min(gen.cap, gen.stored + made)
	end
end

-- Splits the stored amount between `takers` people. What doesn't divide evenly stays for the next pickup.
function Generator.collect(gen: Generator, takers: number): number
	if takers <= 0 then
		return 0
	end
	local each = math.floor(gen.stored / takers)
	gen.stored -= each * takers
	return each
end

return Generator
