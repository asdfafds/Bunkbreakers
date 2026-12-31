-- Every map: spots are clear and reachable, scenery must not change how a match plays, the four sides must be
-- the same, and swapping maps leaves nothing behind. One map only: lune run tests/specs/map Skyline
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

local lastParts: { [string]: number } = {}

local function checkMap()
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
	check(parts < 1800, `too many parts for a phone: {parts}`)
	check(
		#mapFolder:GetChildren() > 0 and mapFolder:FindFirstChild("Ground").ModelStreamingMode ~= nil,
		"ground is persistent"
	)
	print(`{Map.Id} parts: {parts}`)

	if Map.Id == "Updraft" then -- scenery does not take cells away from builders
		check(World.place({ x = -5, y = 1, z = 36 }, "clay", "Red"), "can build where a tree stands")
		check(World.place({ x = 0, y = 0, z = 9 }, "clay", "Red"), "can bridge from the middle")
		check(not World.place({ x = 0, y = 2, z = 6 }, "clay", "Red"), "vent column stays clear")
	end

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
	for name, list in { decor = Map.Decor, merchants = Map.Shopkeepers } do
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
	end

	local vents = {}
	for _, vent in Map.Vents do
		vents[key(vent)] = true
	end
	for _, vent in Map.Vents do
		check(vents[key(turn(vent))], "vent rotation")
	end

	-- Size, and the same generators as every other map, so prices mean the same everywhere.
	local low, high = Map.Bounds.min, Map.Bounds.max
	check(high.x <= 64 and high.z <= 64 and low.x >= -64 and low.z >= -64, "map too wide")
	check(high.y <= 30, "building range reaches the lobby")
	check(#Map.Bases == #Config.Teams, "one base each")
	local counts = { red = 0, diamond = 0 }
	for _, spot in Map.Generators do
		counts[spot.resource] += 1
	end
	check(counts.red == 1 and counts.diamond == 4, "one red and four diamond generators")
	for _, box in Map.Boxes do
		check(box.min.y > Map.KillBelow, "ground below the kill height")
		check(
			box.min.x >= low.x and box.max.x <= high.x and box.min.z >= low.z and box.max.z <= high.z,
			"ground out of bounds"
		)
	end

	-- Spots stand on ground with headroom. Bases, diamonds and the way in are all on the floor layer, y = 0.
	local function stands(cell, what)
		check(solid[key({ x = cell.x, y = cell.y - 1, z = cell.z })], `{what} {key(cell)} has no ground`)
		for y = cell.y, cell.y + 2 do
			check(not solid[key({ x = cell.x, y = y, z = cell.z })], `{what} {key(cell)} is buried`)
		end
	end
	for _, base in Map.Bases do
		stands(base.spawn, "spawn")
		stands(base.shop, "shop")
		stands(base.generator, "generator")
		stands(base.bed[1], "bed")
		stands(base.bed[2], "bed")
		check(base.spawn.y == 1 and base.bed[1].y == 1, "bases stand on the floor layer")
	end
	local red
	for _, spot in Map.Generators do
		stands(spot.cell, spot.resource)
		if spot.resource == "red" then
			red = spot.cell
		else
			check(spot.cell.y == 1, "diamonds stand on the floor layer")
		end
	end
	for _, vent in Map.Vents do
		stands(vent, "vent")
		for y = 1, 9 do
			check(not solid[key({ x = vent.x, y = vent.y + y, z = vent.z })], "vent is blocked")
		end
	end
	if red.y > 1 and #Map.Vents > 0 then
		local rise = Config.VentSpeed ^ 2 / (2 * Config.Gravity * (Map.Gravity or 1))
		check(rise > (red.y - 1) * Config.CellSize + 3, `vents only rise {rise} studs`)
	end

	-- Islands on the floor layer, and the fewest blocks that bridge between them.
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
		return queue, seen
	end
	local islands, islandAt = {}, {}
	for _, cell in solid do
		if cell.y == 0 and not islandAt[`{cell.x},{cell.z}`] then
			local cells, seen = island(cell.x, cell.z)
			table.insert(islands, cells)
			for at in seen do
				islandAt[at] = #islands
			end
		end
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
	local home = islandAt[`{Map.Bases[1].spawn.x},{Map.Bases[1].spawn.z}`]
	for i, base in Map.Bases do
		local own = islandAt[`{base.spawn.x},{base.spawn.z}`]
		check(i == 1 or own ~= home, "bases share an island")
		if i > 1 then
			check(bridge(islands[home], islands[own]) >= 16, "bases are too close together")
		end
	end
	-- Everywhere that matters can be reached from home in hops of one stack of starting clay (16).
	local reached, queue = { [home] = true }, { home }
	for _, from in queue do
		for to in islands do
			if not reached[to] and bridge(islands[from], islands[to]) <= 16 then
				reached[to] = true
				table.insert(queue, to)
			end
		end
	end
	for _, spot in Map.Generators do
		if spot.cell.y == 1 then
			check(reached[islandAt[`{spot.cell.x},{spot.cell.z}`]], `{spot.resource} is out of reach`)
		end
	end
	check(reached[islandAt["0,0"]] or red.y > 1, "the middle is out of reach")
	-- Five a side: every teammate needs standing room on the home island.
	check(#islands[home] >= 5 * 20, "home island too small for five")
	lastParts[Map.Id] = parts
end

local Round = H.load(H.server.Round)
local Catalog = H.load(H.shared.Maps.Catalog)
local only = process.args[1]
for _, map in Catalog do
	if not only or map.Id == only then
		check(Round.setMap(map.Id), "swaps in the lobby")
		check(Map.Id == map.Id and H.workspace:GetAttribute("Map") == map.Id, "map is active")
		checkMap()
	end
end
-- Going round again builds exactly the same world: nothing is left over from the map before.
if not only then
	check(Round.setMap("Updraft"), "back to the first")
	local parts = 0
	for _, part in H.workspace:FindFirstChild("Map"):GetDescendants() do
		parts += if part.ClassName == "Part" then 1 else 0
	end
	check(parts == lastParts.Updraft, "a swap left parts behind")
	check(not Round.setMap("Nowhere"), "unknown map")
	H.join(1)
	H.join(2)
	step(Config.Match.Countdown and Config.Match.Countdown + 10 or 30)
	check(Round.phase() == "Playing" and not Round.setMap("Orbit"), "never during a match")
end

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
