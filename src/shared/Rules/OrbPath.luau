--!strict
-- Where a soul orb is at any moment, worked out from a seed, so the server and every client agree
-- without sending positions. Orbs stay in a ring around the middle of the map, above the floor layer.
type Cell = { x: number, y: number, z: number }

export type Region = { inner: number, outer: number, low: number, high: number } -- studs
export type Path = {
	x: number,
	y: number,
	z: number,
	radius: number, -- of the slow circle it drifts round
	bob: number,
	turn: number, -- radians per second
	rise: number,
	phase: number,
}

local DRIFT = 5
local BOB = 2

local OrbPath = {
	MaxSeed = 2147483646,
}

-- Derived from the map's size in cells, so it stays inside Bounds (and well below the lobby) on any map.
function OrbPath.region(bounds: { min: Cell, max: Cell }, cellSize: number): Region
	local half = math.min(-bounds.min.x, bounds.max.x, -bounds.min.z, bounds.max.z) * cellSize
	local top = bounds.max.y * cellSize
	return {
		inner = half * 0.2, -- clear of the landmark in the middle
		outer = half * 0.82,
		low = top * 0.14, -- above an island's surface
		high = top * 0.64,
	}
end

function OrbPath.new(region: Region, seed: number): Path
	-- Park-Miller: exact in doubles, so it gives the same numbers on every machine.
	local state = math.floor(seed) % 2147483647
	if state == 0 then
		state = 1
	end
	local function roll(): number
		state = state * 48271 % 2147483647
		return state / 2147483647
	end
	for _ = 1, 4 do
		roll() -- neighbouring seeds start out alike
	end
	local angle = roll() * math.pi * 2
	-- Square root spreads them evenly over the ring's area.
	local reach = math.sqrt(region.inner ^ 2 + roll() * (region.outer ^ 2 - region.inner ^ 2))
	return {
		x = math.cos(angle) * reach,
		y = region.low + roll() * (region.high - region.low),
		z = math.sin(angle) * reach,
		radius = DRIFT * (0.5 + roll() * 0.5),
		bob = BOB * (0.5 + roll() * 0.5),
		turn = (0.25 + roll() * 0.3) * (if roll() < 0.5 then -1 else 1),
		rise = 0.8 + roll() * 0.8,
		phase = roll() * math.pi * 2,
	}
end

-- Returns x, y, z rather than a Vector3 so it can be tested and called every frame without garbage.
function OrbPath.at(path: Path, age: number): (number, number, number)
	local turned = path.phase + age * path.turn
	return path.x + math.cos(turned) * path.radius,
		path.y + math.sin(path.phase + age * path.rise) * path.bob,
		path.z + math.sin(turned) * path.radius
end

-- Whether an orb on this path stays out of the solid ground, so it is never hidden inside a building or a hill.
function OrbPath.clear(path: Path, boxes: { { min: Cell, max: Cell } }, cellSize: number): boolean
	local function outside(at: number, reach: number, low: number, high: number): boolean
		return at + reach < (low - 0.5) * cellSize or at - reach > (high + 0.5) * cellSize
	end
	for _, box in boxes do
		if
			not outside(path.x, path.radius, box.min.x, box.max.x)
			and not outside(path.y, path.bob, box.min.y, box.max.y)
			and not outside(path.z, path.radius, box.min.z, box.max.z)
		then
			return false
		end
	end
	return true
end

return OrbPath
