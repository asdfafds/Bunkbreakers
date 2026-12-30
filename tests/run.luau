--!strict
-- Rules tests. Run with: lune run tests/run
local process = require("@lune/process")
local BlockWorld = require("../src/shared/Rules/BlockWorld")
local Combat = require("../src/shared/Rules/Combat")
local Config = require("../src/shared/Config")
local Generator = require("../src/shared/Rules/Generator")
local Inventory = require("../src/shared/Rules/Inventory")
local Map = require("../src/shared/Maps/Updraft")
local Match = require("../src/shared/Rules/Match")
local Shop = require("../src/shared/Rules/Shop")

local passed, failed = 0, 0
local function test(name: string, body: () -> ())
	local ok, message = pcall(body)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL {name}\n     {message}`)
	end
end
local function eq(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end
local function c(x: number, y: number, z: number)
	return { x = x, y = y, z = z }
end
local function types(events: { Match.Event }): string
	local names = {}
	for _, event in events do
		table.insert(names, event.type)
	end
	return table.concat(names, ",")
end

local function loadedMap()
	local world = BlockWorld.new(Map.Bounds)
	for _, box in Map.Boxes do
		world:fillMap(box.min, box.max)
	end
	return world
end

test("blocks need a neighbour, space and bounds", function()
	local world = BlockWorld.new({ min = c(-2, 0, -2), max = c(2, 4, 2) })
	world:fillMap(c(0, 0, 0), c(0, 0, 0))
	eq(world:canPlace(c(1, 0, 0)), true)
	eq(world:canPlace(c(0, 0, 0)), false)
	eq(world:canPlace(c(2, 2, 2)), false)
	eq(world:canPlace(c(0, -1, 0)), false)
	eq(world:canPlace(c(0.5, 0, 0)), false)
	eq(world:canPlace(c(0 / 0, 0, 0)), false)
	eq(world:canPlace(c(math.huge, 0, 0)), false)
	world:reserve(c(1, 0, 0))
	eq(world:canPlace(c(1, 0, 0)), false)
end)

test("map cannot be broken and beds are safe from their own team", function()
	local world = BlockWorld.new({ min = c(-2, 0, -2), max = c(2, 4, 2) })
	world:fillMap(c(0, 0, 0), c(0, 0, 0))
	eq(world:hit(c(0, 0, 0), 999, "Red"), "immune")
	world:set({ c(0, 1, 0), c(0, 1, 1) }, "bed", "Red", 20)
	eq(world:hit(c(0, 1, 0), 999, "Red"), "immune")
	eq(world:hit(c(0, 1, 0), 10, "Blue"), "damaged")
	eq(world:hit(c(0, 1, 1), 10, "Blue"), "broken", "both halves share health")
	eq(world:get(c(0, 1, 0)), nil)
	eq(world:get(c(0, 1, 1)), nil)
end)

test("a covered bed cannot be hit through its cover", function()
	local world = BlockWorld.new({ min = c(-5, 0, -5), max = c(5, 5, 5) })
	world:set({ c(0, 1, 0) }, "bed", "Red", 20)
	eq(world:isExposedTo(c(0, 1, 0), c(4, 1, 0)), true)
	world:set({ c(1, 1, 0) }, "wool", "Red", 20)
	eq(world:isExposedTo(c(0, 1, 0), c(4, 1, 0)), false)
end)

test("shop charges once, refuses bad buys and never goes negative", function()
	local inv, upgrades = Inventory.new(), Shop.newUpgrades()
	eq(Shop.buy("wool", inv, upgrades), false)
	eq(Shop.buy("nope", inv, upgrades), false)
	inv.resources.iron = 68
	eq(Shop.buy("sword2", inv, upgrades), true)
	eq(inv.resources.iron, 8)
	eq(Shop.buy("sword2", inv, upgrades), false)
	eq(Shop.buy("wool", inv, upgrades), true)
	eq(inv.blocks.wool, 32)
	eq(inv.resources.iron, 0)
end)

test("full stacks do not take payment", function()
	local inv = Inventory.new()
	inv.resources.iron = 100
	inv.blocks.wool = Config.MaxStack
	eq(Shop.buy("wool", inv, Shop.newUpgrades()), false)
	eq(inv.resources.iron, 100)
end)

test("team upgrades get dearer, then max out", function()
	local inv, upgrades = Inventory.new(), Shop.newUpgrades()
	inv.resources.diamond = 100
	eq(Shop.buy("edge", inv, upgrades), true)
	eq(Shop.buy("edge", inv, upgrades), true)
	eq(inv.resources.diamond, 88)
	eq(Shop.buy("edge", inv, upgrades), false)
	eq(inv.resources.diamond, 88)
end)

test("every shop item can be bought", function()
	for _, item in Shop.Items do
		local inv = Inventory.new()
		inv.resources = { iron = 999, diamond = 999, emerald = 999 }
		local ok, message = Shop.buy(item.Id, inv, Shop.newUpgrades())
		eq(ok, true, `{item.Id} ({message})`)
	end
end)

test("death drops resources and blocks but keeps gear", function()
	local inv = Inventory.new()
	inv.resources.iron, inv.sword = 40, 3
	local killer = Inventory.new()
	Inventory.addResources(killer, Inventory.dropOnDeath(inv))
	eq(killer.resources.iron, 40)
	eq(inv.resources.iron, 0)
	eq(inv.blocks.wool, 0)
	eq(inv.sword, 3)
end)

test("generators keep time, stop at the cap and split fairly", function()
	local gen = Generator.new("iron", 1, 5)
	for _ = 1, 35 do
		Generator.step(gen, 0.1, 1)
	end
	eq(gen.stored, 3)
	eq(Generator.collect(gen, 2), 1)
	eq(gen.stored, 1)
	Generator.step(gen, 100, 1)
	eq(gen.stored, 5)
	eq(Generator.collect(gen, 0), 0)
end)

test("combat damage and reach", function()
	eq(Combat.damage(1, 0, 0), 18)
	assert(Combat.damage(4, 2, 0) < 100, "nothing should kill in one hit")
	assert(Combat.damage(1, 0, 3) < Combat.damage(1, 0, 0))
	local me = { X = 0, Y = 0, Z = 0 }
	local forward = { X = 0, Y = 0, Z = 1 }
	assert(Combat.reachTo(me, forward, { X = 0, Y = 0, Z = 10 }))
	eq(Combat.reachTo(me, forward, { X = 0, Y = 0, Z = -10 }), nil, "behind")
	eq(Combat.reachTo(me, forward, { X = 0, Y = 0, Z = 14 }), nil, "too far")
	eq(Combat.reachTo(me, { X = 0 / 0, Y = 0, Z = 1 }, { X = 0, Y = 0, Z = 10 }), nil, "NaN aim")
end)

test("teams are dealt evenly and extras spectate", function()
	local two = Match.assignTeams({ 1, 2 })
	assert(two[1] ~= two[2])
	local many = {}
	for i = 1, 11 do
		many[i] = i
	end
	local assigned, sizes = Match.assignTeams(many), {}
	for _, team in assigned do
		sizes[team] = (sizes[team] or 0) + 1
	end
	for _, team in Config.Teams do
		eq(sizes[team.Id], Config.Match.TeamSize)
	end
	eq(assigned[9], nil)
end)

test("countdown starts, cancels and requests a start", function()
	local m = Match.new()
	m:step(0.1, 2, 2, 5)
	eq(m.phase, "Countdown")
	m:step(0.1, 1, 2, 5)
	eq(m.phase, "Waiting")
	m:step(0.1, 2, 2, 5)
	eq(types(m:step(6, 2, 2, 5)), "StartRequested")
end)

test("bed up means respawn, bed down means out, last team wins", function()
	local m = Match.new()
	m:begin({ [1] = "Red", [2] = "Blue" })
	eq(m.beds.Green, false, "empty team bed")
	eq(types(m:playerDied(1, 2)), "Died")
	eq(m.members[1].status, "respawning")
	eq(types(m:playerDied(1)), "", "cannot die twice")
	eq(types(m:step(5.1, 0, 2, 5)), "Respawn")
	eq(types(m:breakBed("Red", 2)), "BedBroken")
	eq(types(m:breakBed("Red", 2)), "")
	eq(types(m:playerDied(1, 2)), "Died,Ended")
	eq(m.winner, "Blue")
	eq(types(m:step(11, 0, 2, 5)), "Reset")
	eq(m.phase, "Waiting")
end)

test("a player who is already respawning still comes back after the bed breaks", function()
	local m = Match.new()
	m:begin({ [1] = "Red", [2] = "Blue" })
	m:playerDied(1)
	m:breakBed("Red")
	eq(types(m:step(6, 0, 2, 5)), "Respawn")
end)

test("leaving hands over the win", function()
	local m = Match.new()
	m:begin({ [1] = "Red", [2] = "Blue" })
	eq(types(m:playerLeft(1)), "Ended")
	eq(m.winner, "Blue")
end)

test("solo practice does not end at once, and does end when the player is out", function()
	local m = Match.new()
	m:begin({ [1] = "Red" })
	eq(m.practice, true)
	eq(m.beds.Blue, true)
	eq(types(m:step(1, 0, 1, 5)), "")
	m:breakBed("Red")
	eq(types(m:playerDied(1)), "Died,Ended")
end)

test("beds collapse, then time runs out", function()
	local m = Match.new()
	m:begin({ [1] = "Red", [2] = "Blue", [3] = "Red" })
	eq(types(m:step(Config.Match.GeneratorBoostAt, 0, 2, 5)), "GeneratorsBoosted")
	eq(types(m:step(Config.Match.BedsCollapseAt - m.timer, 0, 2, 5)), "BedsCollapsed,BedBroken,BedBroken")
	eq(types(m:step(Config.Match.HardEndAt - m.timer, 0, 2, 5)), "Ended")
	eq(m.winner, "Red", "team with more players")
end)

test("map: spots stand on solid ground, in clear and buildable space", function()
	local world = loadedMap()
	local function standsClear(cell: BlockWorld.Cell, label: string)
		assert(world:get(c(cell.x, cell.y - 1, cell.z)), `{label} has no ground`)
		eq(world:get(cell), nil, `{label} is buried`)
		eq(world:get(c(cell.x, cell.y + 1, cell.z)), nil, `{label} has no headroom`)
	end
	eq(#Map.Bases, #Config.Teams)
	for _, base in Map.Bases do
		standsClear(base.spawn, base.team .. " spawn")
		standsClear(base.shop, base.team .. " shop")
		standsClear(base.generator, base.team .. " generator")
		for _, cell in base.bed do
			standsClear(cell, base.team .. " bed")
			eq(world:canPlace(cell), true, "bed inside bounds")
		end
	end
	for _, spot in Map.Generators do
		standsClear(spot.cell, spot.resource)
		assert(Config.Generators[spot.resource])
	end
	for _, vent in Map.Vents do
		standsClear(vent, "vent")
	end
	assert(Map.Lobby.min.y > Map.Bounds.max.y + 5, "lobby must be out of building range")
end)

test("map: vents throw players higher than the tower", function()
	local gravity = 196.2
	local rise = Config.VentSpeed ^ 2 / (2 * gravity)
	assert(rise > 8 * Config.CellSize + 3, `only rises {rise} studs`)
end)

test("map: starting wool bridges to the middle", function()
	local world = loadedMap()
	local gap = 0
	for z = 9, 23 do
		if not world:get(c(0, 0, z)) then
			gap += 1
		end
	end
	eq(gap, 15)
	assert(gap <= Inventory.new().blocks.wool, "starting wool should reach the middle")
end)

print(`{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
