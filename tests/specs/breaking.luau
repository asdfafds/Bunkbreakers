-- Every block against every tool through the real Break remote, and the requests that must be refused.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, vec = H.check, H.step, H.send, H.vec
local Config, Grid, shared = H.Config, H.Grid, H.shared
local World = H.load(H.server.World)
local Breaking = H.load(shared.Rules.Breaking)
local Building = H.load(shared.Rules.Building)

H.Round.setMode("solos")
local a, b = H.join(1), H.join(2)
step(Config.Match.CountdownSeconds + 1)
local mine, theirs = H.Round.teamOf(a), H.Round.teamOf(b)
check(mine and theirs and mine ~= theirs, "two teams")
local owned = H.Roster.get(a).inventory.owned

local function stand(cell)
	H.moveTo(a, Grid.toWorld(cell) + H.Vector3.new(0, 0, 6))
end
local function hit(cell)
	step(Config.Build.BreakCooldown + 0.05)
	send(a, "Break", vec(cell))
end

-- Hits needed; false means it can't be broken. Columns are the one tool owned besides bare hands.
local TOOLS = { "hand", "shovel", "axe", "pickaxe", "diamondPickaxe" }
local HITS = {
	clay = { 4, 1, 4, 4, 4 },
	lumber = { 12, 12, 3, 12, 12 },
	brick = { 24, 24, 24, 4, 3 },
	steel = { false, false, false, 8, 5 },
	bedrock = { false, false, false, false, 10 },
}
local spot = { x = 0, y = 1, z = 7 }
stand(spot)
for _, kind in Config.BlockOrder do
	for i, tool in TOOLS do
		for id in owned do
			owned[id] = id == tool
		end
		check(World.place(spot, kind, theirs), "placed " .. kind)
		local expected = HITS[kind][i]
		local hits = 0
		while World.at(spot) and hits < 40 do
			hit(spot)
			hits += 1
		end
		if expected then
			check(hits == expected and not World.at(spot), `{kind} with {tool}: {hits} hits, not {expected}`)
		else
			check(World.at(spot).hp == Config.Blocks[kind].Hp, `{kind} with {tool} must be untouched`)
			World.damage(spot, 1e9, theirs)
		end
	end
end
for id in owned do
	owned[id] = false
end
check(Breaking.needs("steel") == "pickaxe", "steel needs a pickaxe")
check(Breaking.needs("bedrock") == "diamondPickaxe", "bedrock needs a diamond pickaxe")

-- Damage is visible to the client
check(World.place(spot, "lumber", theirs), "lumber for the bar")
hit(spot)
local part = H.workspace.Blocks.lumber
check(part:GetAttribute("Hp") == 55 and part:GetAttribute("MaxHp") == 60, "attributes follow damage")

-- Spam: only one hit per cooldown
step(1)
for _ = 1, 30 do
	send(a, "Break", vec(spot))
end
check(World.at(spot).hp == 50, "spam counts once")

-- Junk and reach
step(1)
for _, junk in
	{
		false,
		"0,1,7",
		7,
		H.Vector3.new(0 / 0, 1, 7),
		H.Vector3.new(math.huge, 1, 7),
		H.Vector3.new(0.5, 1, 7),
		H.Vector3.new(1e9, 0, 0),
		H.Vector3.new(0, 0, 7), -- the ground
	}
do
	send(a, "Break", junk)
	step(0.3)
end
H.moveTo(a, Grid.toWorld(spot) + H.Vector3.new(0, 0, Config.Build.Reach + 0.5))
hit(spot)
check(World.at(spot).hp == 50, "junk and far requests do nothing")
World.damage(spot, 1e9, theirs)

-- Beds: a covered one can't be hit, an opened one can, your own never
local bed = H.baseOf(theirs).bed
local from = H.Vector3.new(Grid.toWorld(bed[1]).X, 6, Grid.toWorld(bed[1]).Z)
local isBed = { [`{bed[1].x},{bed[1].y},{bed[1].z}`] = true, [`{bed[2].x},{bed[2].y},{bed[2].z}`] = true }
local cover = {}
for _, cell in bed do
	for _, face in { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 0, 1 }, { 0, 0, -1 }, { 0, 1, 0 } } do
		local at = { x = cell.x + face[1], y = cell.y + face[2], z = cell.z + face[3] }
		if not isBed[`{at.x},{at.y},{at.z}`] and World.place(at, "clay", theirs) then
			table.insert(cover, at)
		end
	end
end
check(#cover == 8, `full cover is 8 blocks, got {#cover}`)
-- From every side and above
local centre = (Grid.toWorld(bed[1]) + Grid.toWorld(bed[2])) / 2
for _, offset in { { 9, 3, 0 }, { -9, 3, 0 }, { 0, 3, 9 }, { 0, 3, -9 }, { 0, 12, 0 }, { 8, 8, 8 } } do
	H.moveTo(a, centre + H.Vector3.new(offset[1], offset[2], offset[3]))
	hit(bed[1])
	hit(bed[2])
end
check(World.at(bed[1]).hp == Config.Blocks.bed.Hp, "covered bed is safe")
check(H.Round.bedUp(theirs), "bed still up")
-- Open one block above the first half
local roof = { x = bed[1].x, y = bed[1].y + 1, z = bed[1].z }
H.moveTo(a, from + H.Vector3.new(0, 6, 0))
for _ = 1, 4 do
	hit(roof)
end
check(World.at(roof) == nil, "cover opened")
for _ = 1, 5 do
	hit(bed[1])
end
check(not H.Round.bedUp(theirs), "bed broken in 5 hits through the hole")
local own = H.baseOf(mine).bed
H.moveTo(a, Grid.toWorld(own[1]) + H.Vector3.new(0, 6, 0))
hit(own[1])
check(World.at(own[1]).hp == Config.Blocks.bed.Hp, "own bed is immune")

-- Bridge choice
local function world(...)
	local set = {}
	for _, z in { ... } do
		set[z] = true
	end
	return function(cell)
		return set[cell.z] == true
	end
end
local north = Building.cardinal(0.3, 0.9)
check(north.x == 0 and north.z == 1, "cardinal")
local origin = { x = 0, y = 0, z = 0 }
local cell, distance = Building.bridge(origin, north, world(-1, 0))
check(cell.z == 1 and distance == 1, "next cell past the edge")
cell, distance = Building.bridge(origin, north, world(-1))
check(cell.z == 0 and distance == 0, "standing over the gap fills under the feet")
check(Building.bridge(origin, north, world(-1, 0, 1, 2, 3)) == nil, "no edge in sight")
check(Building.bridge(origin, north, world()) == nil, "nothing to build from")
check(Building.floorLevel(1.5, 3) == 0 and Building.floorLevel(3, 3) == 1, "floor level, full block and bed")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
