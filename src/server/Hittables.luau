--!strict
-- Things a team leaves in the world that the other team can damage. Each registers itself here, so that
-- weapons can ask what they have reached without knowing what it is. Nothing is reached through a wall.
local World = require(script.Parent.World)

export type Thing = {
	team: string, -- never damaged by this team
	position: Vector3,
	radius: number, -- how wide it is, for something flying past; it counts as twice as tall
	aimable: boolean, -- false: only an explosion touches it
	hit: (damage: number) -> (), -- math.huge destroys it
}

local SQUASH = Vector3.new(1, 0.5, 1)

local Hittables = {}
local things: { [Thing]: true } = {}

-- Returns what takes it out again.
function Hittables.add(thing: Thing): () -> ()
	things[thing] = true
	return function()
		things[thing] = nil
	end
end

local function clearLine(from: Vector3, to: Vector3): boolean
	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = World.Folders
	walls.RespectCanCollide = true
	return not workspace:Raycast(from, to - from, walls)
end

-- The other teams' things within range of a point, in sight of it.
function Hittables.near(point: Vector3, radius: number, team: string): { Thing }
	local found = {}
	for thing in things do
		if thing.team ~= team and (thing.position - point).Magnitude <= radius and clearLine(point, thing.position) then
			table.insert(found, thing)
		end
	end
	return found
end

-- The first aimable thing of another team that the segment passes, and how far along it (0 to 1).
function Hittables.touching(from: Vector3, to: Vector3, radius: number, team: string): (Thing?, number)
	local path = (to - from) * SQUASH
	local lengthSquared = path:Dot(path)
	local best: Thing?, bestAt = nil, math.huge
	for thing in things do
		if thing.aimable and thing.team ~= team then
			local offset = (thing.position - from) * SQUASH
			local along = if lengthSquared > 0 then math.clamp(offset:Dot(path) / lengthSquared, 0, 1) else 0
			if
				along < bestAt
				and (offset - path * along).Magnitude <= radius + thing.radius
				and clearLine(from:Lerp(to, along), thing.position)
			then
				best, bestAt = thing, along
			end
		end
	end
	return best, bestAt
end

-- An explosion destroys everything of another team that it reaches.
function Hittables.blast(center: Vector3, radius: number, team: string)
	for _, thing in Hittables.near(center, radius, team) do
		thing.hit(math.huge)
	end
end

return Hittables
