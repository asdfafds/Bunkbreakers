-- The Updraft map: scenery must not change how a match plays, and the four sides must be the same.
local process = require("@lune/process")
local H = require("../harness")
local check, step, Map, Config = H.check, H.step, H.Map, H.Config
local World = H.load(H.server.World)
local BlockWorld = H.load(H.shared.Rules.BlockWorld)

step(0.2)
local key = BlockWorld.key

-- Axis-aligned bounds of a scenery part, in cells.
local function bounds(d)
	local r = math.rad(d.yaw)
	local cos, sin = math.abs(math.cos(r)), math.abs(math.sin(r))
	local hx = (cos * d.size.x + sin * d.size.z) / 2
	local hz = (sin * d.size.x + cos * d.size.z) / 2
	return d.at.x - hx, d.at.x + hx, d.at.y - d.size.y / 2, d.at.y + d.size.y / 2, d.at.z - hz, d.at.z + hz
end

-- Cells the game needs clear: spawns, beds, shops, generators and vent columns.
local keep = {}
local function column(cell, radius, height, what)
	for x = -radius, radius do
		for z = -radius, radius do
			for y = 0, height - 1 do
				table.insert(keep, { x = cell.x + x, y = cell.y + y, z = cell.z + z, what = what })
			end
		end
	end
end
for _, base in Map.Bases do
	column(base.spawn, 1, 3, "spawn")
	column(base.shop, 0, 3, "shop")
	column(base.generator, 0, 3, "generator")
	for _, cell in base.bed do
		column(cell, 0, 1, "bed")
	end
end
for _, spot in Map.Generators do
	column(spot.cell, 0, 3, "middle generator")
end
for _, vent in Map.Vents do
	column(vent, 0, 10, "vent")
end

local EPS = 0.05 -- floor paint is thinner than this

-- Beds are dressed by their own feature: nothing of the map stands within 3 cells of one.
for i, d in Map.Decor do
	local x0, x1, y0, y1, z0, z1 = bounds(d)
	for _, base in Map.Bases do
		for _, bed in base.bed do
			local close = x1 > bed.x - 3.5
				and x0 < bed.x + 3.5
				and z1 > bed.z - 3.5
				and z0 < bed.z + 3.5
				and y1 > 0.55
				and y0 < 6
			check(not close, `scenery {i} crowds the {base.team} bed`)
		end
	end
end

-- The merchant stays inside the shop cell's footprint.
for i, d in Map.Shopkeepers do
	local x0, x1, y0, y1, z0, z1 = bounds(d)
	local inside = false
	for _, base in Map.Bases do
		local s = base.shop
		local fits = x0 >= s.x - 0.55 and x1 <= s.x + 0.55 and z0 >= s.z - 0.55 and z1 <= s.z + 0.55
		inside = inside or (fits and y0 >= 0.45 and y1 <= 3.5)
	end
	check(inside, `merchant piece {i} leaves the shop cell`)
end
for i, d in Map.Decor do
	local x0, x1, y0, y1, z0, z1 = bounds(d)
	for _, cell in keep do
		local inside = x1 > cell.x - 0.5 + EPS
			and x0 < cell.x + 0.5 - EPS
			and y1 > cell.y - 0.5 + EPS
			and y0 < cell.y + 0.5 - EPS
			and z1 > cell.z - 0.5 + EPS
			and z0 < cell.z + 0.5 - EPS
		check(not inside, `scenery {i} sits in a {cell.what} cell {key(cell)}`)
	end
	-- Anything reaching out past an island at floor height would look like a bridge or block it from view.
	if y1 > -0.5 + EPS and y0 < 0.5 and d.at.y < 30 then
		for _, x in { x0 + 0.25, x1 - 0.25 } do
			for _, z in { z0 + 0.25, z1 - 0.25 } do
				local under = World.at({ x = math.round(x), y = 0, z = math.round(z) })
				check(under and under.kind == "map", `scenery {i} hangs off an island at floor height`)
			end
		end
	end
end

-- The built parts: scenery is untouchable, and only the lobby walls are solid.
local mapFolder = H.workspace:FindFirstChild("Map")
local parts, scenery = 0, 0
for _, part in mapFolder:GetDescendants() do
	if part.ClassName == "Part" then
		parts += 1
		if part.Name == "Scenery" or part.Name == "GeneratorTrim" or part.Name == "VentTrim" then
			scenery += 1
			check(part.CanCollide == false, "scenery collides")
			check(part.CanQuery == false, "scenery catches rays")
			check(part.CanTouch == false, "scenery fires touches")
		end
		check(part.Anchored, "unanchored map part")
	end
end
check(scenery >= #Map.Decor, "scenery was built")
check(parts < 1200, `too many parts for a phone: {parts}`)
check(mapFolder:FindFirstChild("Ground").ModelStreamingMode ~= nil, "ground is persistent")
print(`map parts: {parts}`)

-- Scenery does not take cells away from builders.
check(World.place({ x = -5, y = 1, z = 36 }, "clay", "Red"), "can build where a tree stands")
check(World.place({ x = 0, y = 0, z = 9 }, "clay", "Red"), "can bridge from the middle")
check(not World.place({ x = 0, y = 2, z = 6 }, "clay", "Red"), "vent column stays clear")

-- Rotating any side by a quarter turn gives the next one: ground, scenery, spots.
local function turn(cell)
	return { x = -cell.z + 0, y = cell.y, z = cell.x }
end
local solid = {}
for _, box in Map.Boxes do
	for x = box.min.x, box.max.x do
		for y = box.min.y, box.max.y do
			for z = box.min.z, box.max.z do
				solid[key({ x = x, y = y, z = z })] = { x = x, y = y, z = z }
			end
		end
	end
end
for _, cell in solid do
	check(solid[key(turn(cell))], `ground at {key(cell)} is missing on the next side`)
end

local teamColors = {}
for i, team in Config.Teams do
	teamColors[team.Color] = i
end
local function signature(d, turns, list)
	local x0, x1, y0, y1, z0, z1 = bounds(d)
	local a, b = { x = x0, y = y0, z = z0 }, { x = x1, y = y1, z = z1 }
	for _ = 1, turns do
		a, b = turn(a), turn(b)
	end
	local color = d.color
	if teamColors[color] and turns > 0 then
		color = Config.Teams[(teamColors[color] - 1 + turns) % 4 + 1].Color
	end
	return string.format(
		"%s %.2f %.2f %.2f %.2f %.2f %.2f %s %s",
		list,
		math.min(a.x, b.x) + 0.0001,
		y0 + 0.0001,
		math.min(a.z, b.z) + 0.0001,
		math.max(a.x, b.x) + 0.0001,
		y1 + 0.0001,
		math.max(a.z, b.z) + 0.0001,
		color,
		d.material
	)
end
-- Pieces in the middle (their own rotation) are only checked for shape when they are symmetric.
for name, list in { decor = Map.Decor, walls = Map.LobbyWalls, merchants = Map.Shopkeepers } do
	local present = {}
	for _, d in list do
		present[signature(d, 0, name)] = true
	end
	for i, d in list do
		if math.abs(d.at.x) + math.abs(d.at.z) > 1 then
			check(present[signature(d, 1, name)], `{name} {i} has no twin on the next side`)
		end
	end
end
for i, base in Map.Bases do
	local nextBase = Map.Bases[i % 4 + 1]
	check(key(turn(base.spawn)) == key(nextBase.spawn), "spawn rotation")
	check(key(turn(base.shop)) == key(nextBase.shop), "shop rotation")
	check(key(turn(base.generator)) == key(nextBase.generator), "generator rotation")
	for j, cell in base.bed do
		check(key(turn(cell)) == key(nextBase.bed[j]), "bed rotation")
	end
	check(key(turn(Map.Vents[i])) == key(Map.Vents[i % 4 + 1]), "vent rotation")
end

-- Bridge lengths: fewest blocks, face to face on the floor layer, between two islands.
local function island(x, z)
	local seen, queue = { [`{x},{z}`] = true }, { { x, z } }
	for _, at in queue do
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nx, nz = at[1] + d[1], at[2] + d[2]
			if solid[`{nx},0,{nz}`] and not seen[`{nx},{nz}`] then
				seen[`{nx},{nz}`] = true
				table.insert(queue, { nx, nz })
			end
		end
	end
	return queue
end
local function bridge(a, b)
	local best = math.huge
	for _, p in a do
		for _, q in b do
			best = math.min(best, math.abs(p[1] - q[1]) + math.abs(p[2] - q[2]) - 1)
		end
	end
	return best
end
local middle, red, blue = island(0, 0), island(0, 31), island(-31, 0)
local green, diamond = island(0, -31), island(18, 18)
local lengths = {
	baseToMiddle = bridge(red, middle),
	baseToDiamond = bridge(red, diamond),
	middleToDiamond = bridge(middle, diamond),
	baseToNeighbour = bridge(red, blue),
	baseToOpposite = bridge(red, green),
}
for name, length in lengths do
	print(`bridge {name}: {length}`)
end
check(lengths.baseToMiddle == 15, "middle bridge")
check(lengths.baseToDiamond <= 16, "one stack of clay reaches a diamond island")
check(lengths.middleToDiamond <= 16, "one stack of clay reaches diamonds from the middle")
-- Five a side: every teammate needs standing room on the home island.
check(#red >= 5 * 20, "home island too small for five")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
