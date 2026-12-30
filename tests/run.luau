--!strict
-- Rules tests. Run with: lune run tests/run
local process = require("@lune/process")
local BlockWorld = require("../src/shared/Rules/BlockWorld")
local Breaking = require("../src/shared/Rules/Breaking")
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
local function near(actual: number, expected: number, label: string?)
	if math.abs(actual - expected) > 1e-6 then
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
	world:set({ c(1, 1, 0) }, "clay", "Red", 20)
	eq(world:isExposedTo(c(0, 1, 0), c(4, 1, 0)), false)
end)

test("shop charges once, refuses bad buys and never goes negative", function()
	local inv, upgrades = Inventory.new(), Shop.newUpgrades()
	eq(Shop.buy("clay", inv, upgrades), false)
	eq(Shop.buy("nope", inv, upgrades), false)
	inv.resources.silver = 52
	eq(Shop.buy("sword2", inv, upgrades), true)
	eq(inv.resources.silver, 12)
	eq(Shop.buy("sword2", inv, upgrades), false)
	eq(Shop.buy("clay", inv, upgrades), true)
	eq(inv.blocks.clay, 32)
	eq(inv.resources.silver, 0)
end)

test("full stacks do not take payment", function()
	local inv = Inventory.new()
	inv.resources.silver = 100
	inv.blocks.clay = Config.MaxStack
	eq(Shop.buy("clay", inv, Shop.newUpgrades()), false)
	eq(inv.resources.silver, 100)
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
		inv.resources = { silver = 999, diamond = 999, red = 999 }
		local ok, message = Shop.buy(item.Id, inv, Shop.newUpgrades())
		eq(ok, true, `{item.Id} ({message})`)
	end
end)

test("death drops resources and blocks but keeps gear", function()
	local inv = Inventory.new()
	inv.resources.silver, inv.sword = 40, 3
	local killer = Inventory.new()
	Inventory.addResources(killer, Inventory.dropOnDeath(inv))
	eq(killer.resources.silver, 40)
	eq(inv.resources.silver, 0)
	eq(inv.blocks.clay, 0)
	eq(inv.sword, 3)
end)

test("generators keep time, stop at the cap and split fairly", function()
	local gen = Generator.new("silver", 1, 5)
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

-- The owner's price list, written out by hand so that a slip in Config or Shop fails here.
test("prices match the agreed list", function()
	local expected = {
		clay = "12 silver x16",
		lumber = "40 silver x16",
		brick = "80 silver x16",
		steel = "100 silver x4",
		bedrock = "6 diamond x4",
		sword2 = "40 silver",
		sword3 = "120 silver",
		sword4 = "10 diamond",
		sword5 = "20 red",
		armor2 = "60 silver",
		armor3 = "200 silver",
		armor4 = "16 diamond",
		armor5 = "35 red",
		bow = "180 silver",
		crossbow = "10 diamond",
		redBow = "15 red",
		arrows = "50 silver x8",
		shovel = "30 silver",
		axe = "40 silver",
		pickaxe = "40 silver",
		diamondPickaxe = "8 diamond",
		hammer = "150 silver",
		apple = "50 silver x1",
		tnt = "100 silver x1",
		fireball = "120 silver x1",
		speed = "4 diamond x1",
		pearl = "3 red x1",
	}
	for id, text in expected do
		local item = assert(Shop.ById[id], id)
		eq(`{item.Cost} {item.Currency}` .. (if item.Count then ` x{item.Count}` else ""), text, id)
	end
	eq(table.concat(Config.Combat.SwordDamage, ","), "15,20,27,36,45")
	eq(Config.Bows.bow.Damage, 20)
	eq(Config.Bows.crossbow.Damage, 32)
	eq(Config.Bows.redBow.Damage, 40)
	eq(table.concat(Config.Combat.ArmorReduction, ","), "0.05,0.18,0.3,0.43,0.55")
end)

test("dearer bows deal more damage over time", function()
	local function rate(bow: { Damage: number, Cooldown: number }): number
		return bow.Damage / bow.Cooldown
	end
	assert(rate(Config.Bows.crossbow) > rate(Config.Bows.bow), "crossbow beats bow")
	assert(rate(Config.Bows.redBow) > rate(Config.Bows.crossbow), "red diamond bow beats crossbow")
end)

test("the right tool is needed, and helps", function()
	local none, all = Inventory.new().owned, Inventory.new().owned
	for id in all do
		all[id] = true
	end
	for _, kind in { "clay", "lumber", "brick" } do
		local hand = Breaking.power(none, kind)
		assert(hand > 0 and Breaking.power(all, kind) > hand, kind)
	end
	eq((Breaking.power(none, "steel")), 0)
	local pick = Inventory.new().owned
	pick.pickaxe = true
	assert(Breaking.power(pick, "steel") > 0)
	eq((Breaking.power(pick, "bedrock")), 0)
	eq(select(2, Breaking.power(all, "bedrock")), "diamondPickaxe")
	assert(Breaking.power(none, "bed") > 0)
	eq((Breaking.power(all, "map")), 0)
end)

test("the red diamond generator gets 3 seconds quicker every 2 minutes", function()
	local info = Config.Generators.red
	eq(Generator.intervalAt(info, 0), 40)
	eq(Generator.intervalAt(info, 119.9), 40)
	eq(Generator.intervalAt(info, 120), 37)
	eq(Generator.intervalAt(info, 600), 25)
	eq(Generator.intervalAt(info, 1e9), info.MinInterval)
	eq(Generator.intervalAt(Config.Generators.silver, 600), 1)
end)

test("combat damage and reach", function()
	near(Combat.damage(15, 0, 1), 14.25)
	near(Combat.damage(45, 2, 5), 45 * 1.2 * 0.45)
	assert(Combat.damage(45, 2, 1) < 100, "nothing should kill in one hit")
	near(Combat.damage(22, 0, 3, 0.15), 22 * 0.7, "hammer gets no bonus against silver")
	near(Combat.damage(22, 0, 4, 0.15), 22 * 1.15 * 0.57, "hammer bonus against diamond")
	near(Combat.damage(22, 0, 5, 0.15), 22 * 1.15 * 0.45, "hammer bonus against red diamond")
	local me = { X = 0, Y = 0, Z = 0 }
	local forward = { X = 0, Y = 0, Z = 1 }
	assert(Combat.reachTo(me, forward, { X = 0, Y = 0, Z = 10 }))
	eq(Combat.reachTo(me, forward, { X = 0, Y = 0, Z = -10 }), nil, "behind")
	eq(Combat.reachTo(me, forward, { X = 0, Y = 0, Z = 14 }), nil, "too far")
	eq(Combat.reachTo(me, { X = 0 / 0, Y = 0, Z = 1 }, { X = 0, Y = 0, Z = 10 }), nil, "NaN aim")
end)

test("teams are dealt evenly and extras spectate", function()
	local two = Match.assignTeams({ 1, 2 }, 2)
	assert(two[1] ~= two[2])
	local many = {}
	for i = 1, 11 do
		many[i] = i
	end
	local assigned, sizes = Match.assignTeams(many, 2), {}
	for _, team in assigned do
		sizes[team] = (sizes[team] or 0) + 1
	end
	for _, team in Config.Teams do
		eq(sizes[team.Id], 2)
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

test("map: starting clay bridges to the middle", function()
	local world = loadedMap()
	local gap = 0
	for z = 9, 23 do
		if not world:get(c(0, 0, z)) then
			gap += 1
		end
	end
	eq(gap, 15)
	assert(gap <= Inventory.new().blocks.clay, "starting clay should reach the middle")
end)

print(`{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
