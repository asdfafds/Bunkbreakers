--!strict
-- The maths behind TNT and fireballs. No Instances, so it can be tested anywhere.
local Config = require("../Config")
local Grid = require("../Grid")

type Cell = { x: number, y: number, z: number }

local Explosives = {}

-- The unit vector of what a client sent, or nil if it isn't a usable direction.
function Explosives.direction(x: number, y: number, z: number): (number?, number?, number?)
	local length = math.sqrt(x * x + y * y + z * z)
	-- Written so that NaN and infinity fail too.
	if not (length > 1e-3 and length < 1e6) then
		return nil, nil, nil
	end
	return x / length, y / length, z / length
end

-- Where TNT lands: the furthest free cell with ground under it, up to `distance` studs ahead, never past a wall.
-- `position` is the player's root and `flatX, flatZ` a horizontal unit vector (both zero to use their own cell).
function Explosives.placeCell(
	position: Vector3,
	flatX: number,
	flatZ: number,
	distance: number,
	filled: (Cell) -> boolean
): Cell?
	local best: Cell? = nil
	local step = Config.CellSize / 4
	for i = 0, math.floor(distance / step) do
		local ahead = Vector3.new(flatX * i * step, -Config.CellSize / 2, flatZ * i * step)
		local cell = Grid.toCell(position + ahead)
		if filled(cell) then
			break
		end
		-- A jumping player's TNT drops to the floor, but not down a whole cliff.
		for drop = 0, 3 do
			local y = cell.y - drop
			if filled({ x = cell.x, y = y - 1, z = cell.z }) then
				best = { x = cell.x, y = y, z = cell.z }
				break
			end
		end
	end
	return best
end

-- Velocity to add to something at `position` from a burst at `center`, or nil if it is out of range.
function Explosives.push(center: Vector3, position: Vector3, radius: number, strength: number, lift: number): Vector3?
	local offset = position - center
	local distance = offset.Magnitude
	if not (distance <= radius) then
		return nil
	end
	local away = if distance > 0.01 then offset / distance else Vector3.new(0, 1, 0)
	local lifted = away + Vector3.new(0, lift, 0)
	if lifted.Magnitude < 0.01 then
		lifted = away
	end
	return lifted.Unit * strength * (1 - 0.5 * distance / radius)
end

-- Distance from `point` to the closest part of the line from `a` to `b`.
function Explosives.distanceToPath(point: Vector3, a: Vector3, b: Vector3): number
	local path = b - a
	local lengthSquared = path:Dot(path)
	local along = if lengthSquared > 0 then math.clamp((point - a):Dot(path) / lengthSquared, 0, 1) else 0
	return (point - (a + path * along)).Magnitude
end

return Explosives
