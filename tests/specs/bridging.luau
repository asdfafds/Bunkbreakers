-- The bridge and tower rules, the client's idea of where blocks may go, and the Place requests to refuse.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, vec = H.check, H.step, H.send, H.vec
local Config, shared = H.Config, H.shared
local World = H.load(H.server.World)
local Building = H.load(shared.Rules.Building)
local Breaking = H.load(shared.Rules.Breaking)

local function set(...)
	local filled = {}
	for _, cell in { ... } do
		filled[`{cell[1]},{cell[2]}`] = true
	end
	return function(cell)
		return filled[`{cell.x},{cell.z}`] == true
	end, filled
end
local function is(cell, x, z)
	return cell ~= nil and cell.x == x and cell.z == z
end

-- Straight: next cell past the edge, under the feet when already over the gap, nothing without something to hold it
check(is(Building.bridge(0, 0, 0, 0, 1, (set({ 0, -1 }, { 0, 0 }))), 0, 1), "next cell past the edge")
check(is(Building.bridge(0, 0, 0.2, 0, 1, (set({ 0, -1 }))), 0, 0), "standing over the gap fills under the feet")
check(
	Building.bridge(0, 0, 0, 0, 1, (set({ 0, -1 }, { 0, 0 }, { 0, 1 }, { 0, 2 }, { 0, 3 }))) == nil,
	"no edge in sight"
)
check(Building.bridge(0, 0, 0, 0, 1, (set())) == nil, "nothing to build from")
check(Building.bridge(0, 0, 0, 0, 0, (set({ 0, 0 }))) == nil, "no direction")
check(Building.bridge(0, 0, 0, 0 / 0, 1, (set({ 0, 0 }))) == nil, "bad direction")
check(is(Building.bridge(0, 0, 0, 1, 0, (set({ 0, 0 }))), 1, 0), "along x")
check(is(Building.bridge(0.4, 0, 0, 0, 1, (set({ 1, 0 }))), 0, 0), "drifted off the side")

-- Walking at any angle from any spot: keep building and every cell crossed is covered before it is reached
for _, degrees in { 0, 10, 30, 45, 60, 90, 135, 200, 290 } do
	local dx, dz = math.sin(math.rad(degrees)), math.cos(math.rad(degrees))
	local filled, map = set({ 0, 0 })
	local x, z = 0.3, -0.2
	-- the button goes down a moment before the feet move
	for _ = 1, 2 do
		local cell = Building.bridge(x, 0, z, dx, dz, filled)
		if cell then
			map[`{cell.x},{cell.z}`] = true
		end
	end
	for _ = 1, 160 do
		-- one block per 0.12 s at 16 studs a second
		local cell = Building.bridge(x, 0, z, dx, dz, filled)
		if cell then
			map[`{cell.x},{cell.z}`] = true
		end
		x += dx * 0.64
		z += dz * 0.64
		check(filled({ x = math.round(x) + 0, z = math.round(z) + 0 }), `fell at {degrees} degrees, {x} {z}`)
	end
	local path = Building.path(0, 0, dx, dz, 12)
	for i = 2, #path do
		check(math.abs(path[i].x - path[i - 1].x) + math.abs(path[i].z - path[i - 1].z) == 1, "faces touch")
	end
end

check(Building.inWay({ x = 0, y = 1, z = 2 }, 0, 0, 0, 1), "in the way")
check(not Building.inWay({ x = 1, y = 1, z = 2 }, 0, 0, 0, 1), "beside the way")
check(not Building.inWay({ x = 0, y = 1, z = -2 }, 0, 0, 0, 1), "behind")

check(Breaking.rayBox({ 0, 10, 0 }, { 0, -1, 0 }, { 0, 0, 0 }, 1.5) == 8.5, "ray hits the top")
check(Breaking.rayBox({ 5, 10, 0 }, { 0, -1, 0 }, { 0, 0, 0 }, 1.5) == nil, "ray misses")
check(Breaking.rayBox({ 0, 10, 0 }, { 0, 1, 0 }, { 0, 0, 0 }, 1.5) == nil, "box behind")

-- The client's placeable test must agree with the server's world
H.Round.setMode("solos")
local a = H.join(1)
H.join(2)
step(Config.Match.CountdownSeconds + 1)
local Map = H.load(shared.Maps.Active).Map
for _, base in Map.Bases do
	for _, spot in { base.spawn, base.shop, base.generator } do
		for x = -2, 2 do
			for y = 0, 3 do
				for z = -2, 2 do
					local cell = { x = spot.x + x, y = spot.y + y, z = spot.z + z }
					if not Building.allowed(Map, cell) then
						check(not World.place(cell, "clay", base.team), "server also refuses a kept-clear cell")
					end
				end
			end
		end
	end
	check(not Building.allowed(Map, base.spawn), "spawn kept clear")
end
for _, cell in Map.Vents do
	check(not Building.allowed(Map, { x = cell.x, y = cell.y + 9, z = cell.z }), "vent column")
end
check(not Building.allowed(Map, { x = Map.Bounds.max.x + 1, y = 0, z = 0 }), "out of bounds")
check(Building.allowed(Map, { x = 0, y = 1, z = 12 }), "open cell")

-- -0 is the same cell as 0, so a crafted request can't put a second block where one already is
check(World.place({ x = 0, y = 1, z = 9 }, "clay", "Red") == false, "floating block refused")
check(World.at({ x = -0.0, y = 0, z = -0.0 }) ~= nil, "-0 finds the ground")
check(not World.place({ x = -0.0, y = 0, z = 1 }, "clay", "Red"), "-0 cannot build inside the ground")

-- Abusive Place requests change nothing
local clay = H.Roster.get(a).inventory.blocks
clay.clay = 5
H.moveTo(a, H.Vector3.new(0, 6, 36))
for _, junk in { false, "0,1,12", 3, H.Vector3.new(0 / 0, 1, 12), H.Vector3.new(0.5, 1, 12), H.Vector3.new(0, 1, 1e9) } do
	step(0.2)
	send(a, "Place", junk, "clay")
end
for _, kind in { "bed", "nothing", false, 4 } do
	step(0.2)
	send(a, "Place", vec({ x = 0, y = 1, z = 12 }), kind)
end
step(0.2)
send(a, "Place", vec({ x = 0, y = 9, z = 12 }), "clay") -- floating
step(0.2)
send(a, "Place", vec({ x = 0, y = 1, z = 30 }), "clay") -- out of reach
check(clay.clay == 5, "refused requests cost nothing")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
