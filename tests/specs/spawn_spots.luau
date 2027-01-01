-- Every teammate gets their own safe place to spawn, on every map, however the base has been changed.
local process = require("@lune/process")
local H = require("../harness")
local check, step, Map, Config, Grid = H.check, H.step, H.Map, H.Config, H.Grid
local World = H.load(H.server.World)
local SpawnSpots = H.load(H.shared.Rules.SpawnSpots)
local Catalog = H.load(H.shared.Maps.Catalog)
local BlockWorld = H.load(H.shared.Rules.BlockWorld)
local key = BlockWorld.key

step(0.2)

-- The rule on made-up worlds -------------------------------------------------
local spawn = { x = 0, y = 1, z = 0 }
local function world(floor, blocked)
	return function(cell)
		if blocked and blocked(cell) then
			return { kind = "map" }
		end
		return if cell.y == 0 and floor(cell) then { kind = "map" } else nil
	end
end
local function all()
	return true
end
local function distinct(cells)
	local seen, n = {}, 0
	for _, cell in cells do
		if not seen[key(cell)] then
			seen[key(cell)] = true
			n += 1
		end
	end
	return n
end

local open = SpawnSpots.find(spawn, 5, world(all), {}, {})
check(key(open[1]) == key(spawn), "the first one stands on the spawn")
check(distinct(open) == 5, "five different places")
for _, cell in open do
	check(math.abs(cell.x) <= 1 and math.abs(cell.z) <= 1, "the usual corners when nothing is in the way")
end

-- A pillar in a corner: that place is skipped.
local pillar = SpawnSpots.find(
	spawn,
	5,
	world(all, function(c)
		return c.x == 1 and c.z == 1 and c.y >= 1 and c.y <= 3
	end),
	{},
	{}
)
check(distinct(pillar) == 5, "five places beside a pillar")
for _, cell in pillar do
	check(not (cell.x == 1 and cell.z == 1 and cell.y == 1), "not inside the pillar")
end

-- A wall with open ground behind it: nobody is put on the far side or on top.
local walled = SpawnSpots.find(
	spawn,
	5,
	world(all, function(c)
		return c.x == 2 and c.y >= 1 and c.y <= 3
	end),
	{},
	{}
)
for _, cell in walled do
	check(cell.x < 2 and cell.y == 1, `beyond the wall: {key(cell)}`)
end

-- A narrow ledge: only ground counts, and shop and bed cells are left alone.
local ledge = SpawnSpots.find(
	spawn,
	5,
	world(function(c)
		return c.z == 0 and c.x >= -4 and c.x <= 4
	end),
	{ { x = 1, y = 1, z = 0 } },
	{ { x = -4, y = 1, z = 0 } }
)
check(distinct(ledge) == 5, "five places along a ledge")
for _, cell in ledge do
	check(cell.z == 0 and cell.x ~= 1 and cell.x >= -2 and cell.x <= 4, `bad ledge place {key(cell)}`)
end

-- Fallbacks: one place is shared, and with none the spawn itself is used.
local one = SpawnSpots.find(
	spawn,
	3,
	world(function(c)
		return c.x == 0 and c.z == 0
	end),
	{},
	{}
)
check(#one == 3 and distinct(one) == 1 and key(one[1]) == key(spawn), "shares the only place")
local none = SpawnSpots.find(
	spawn,
	2,
	world(function()
		return false
	end),
	{},
	{}
)
check(#none == 2 and key(none[1]) == key(spawn) and key(none[2]) == key(spawn), "nowhere to stand")
check(#SpawnSpots.find(spawn, 0, world(all), {}, {}) == 0, "nobody to place")

-- The running game on every map ----------------------------------------------
local function cellUnder(position)
	-- The inverse of Grid.standing: the cell whose bottom the feet are at.
	local cell = Grid.toCell(position - H.Vector3.new(0, Config.CellSize / 2 + 1.5, 0))
	check(H.near(Grid.standing(cell), position), "stands in the middle of a cell")
	return cell
end

local function checkPlaced(players, what)
	local taken = {}
	local count = 0
	for _, player in players do
		local team = H.Round.teamOf(player)
		if team then
			count += 1
			local cell = cellUnder(H.rootOf(player).Position)
			local who = `{Map.Id} {what} {team} {key(cell)}`
			check(not taken[key(cell)], `{who}: two on one spot`)
			taken[key(cell)] = true
			local floor = World.at({ x = cell.x, y = cell.y - 1, z = cell.z })
			check(floor and floor.kind ~= "bed", `{who}: no ground`)
			for y = 0, 2 do
				check(not World.at({ x = cell.x, y = cell.y + y, z = cell.z }), `{who}: inside something`)
			end
			for _, base in Map.Bases do
				check(not (base.shop.x == cell.x and base.shop.z == cell.z), `{who}: in a shop`)
			end
			local home = H.baseOf(team).spawn
			check(math.abs(cell.x - home.x) <= 6 and math.abs(cell.z - home.z) <= 6, `{who}: far from home`)
		end
	end
	return count
end

local function respawnAll(players)
	for _, player in players do
		if H.Round.teamOf(player) then
			player.Character.Humanoid.Health = 0
		end
	end
	step(Config.Match.RespawnSeconds + 0.5)
end

local nextId = 0

for _, map in Catalog do
	check(H.Round.setMap(map.Id), "swaps in the lobby")
	H.Round.setMode("quints")
	local players = {}
	for i = 1, 20 do
		nextId += 1
		players[i] = H.join(nextId)
	end
	step(Config.Match.CountdownSeconds + 0.5)
	check(H.Round.phase() == "Playing", "match started")
	local placed = checkPlaced(players, "at the start")
	check(placed == 20, `{Map.Id} placed {placed}, mode {H.Round.mode().Id}`)

	-- Build over everything around each base that can be built on.
	for _, base in Map.Bases do
		local s = base.spawn
		for _ = 1, 2 do
			for y = 0, 3 do
				for x = s.x - 7, s.x + 7 do
					for z = s.z - 7, s.z + 7 do
						World.place({ x = x, y = s.y + y, z = z }, "clay", base.team)
					end
				end
			end
		end
	end
	respawnAll(players)
	check(checkPlaced(players, "built over") == 20, "twenty placed when built over")

	-- Blow it all up, beds included.
	for _, base in Map.Bases do
		World.blast(Grid.toWorld(base.spawn), 9, 1e6, "Nobody")
		World.removeBed(base.team)
	end
	check(World.at(Map.Bases[1].bed[1]) == nil, "bed gone")
	respawnAll(players)
	check(checkPlaced(players, "blown up") == 20, "twenty placed when blown up")

	-- A teammate leaving moves nobody else.
	local before = {}
	for _, player in players do
		before[player] = H.rootOf(player).Position
	end
	local gone = players[1]
	for _, player in players do
		if H.Round.teamOf(player) == H.Round.teamOf(gone) and player.UserId < gone.UserId then
			gone = player
		end
	end
	H.leave(gone)
	table.remove(players, table.find(players, gone))
	respawnAll(players)
	for _, player in players do
		check(H.near(before[player], H.rootOf(player).Position), "kept their place")
	end

	for _, player in players do
		H.leave(player)
	end
	step(Config.Match.EndedSeconds + 1)
	check(H.Round.phase() == "Waiting", "back to the lobby")
end

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
