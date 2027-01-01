-- Every shop item through the real Buy remote: the exact charge, every refusal, and what the screen says.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send
local Shop = H.load(H.shared.Rules.Shop)
local ShopView = H.load(H.shared.Rules.ShopView)
local Inventory = H.load(H.shared.Rules.Inventory)
local Config, Grid = H.Config, H.Grid

local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, inner in value do
		result[key] = copy(inner)
	end
	return result
end
local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function lastNotice(player)
	for i = #H.sent, 1, -1 do
		if H.sent[i].name == "Notice" and H.sent[i].to == player then
			return H.sent[i].args[1]
		end
	end
	return nil
end

-- id = { cost, currency, what changes, key, new value from a fresh inventory }, written out by hand.
local expected = {
	clay = { 12, "silver", "blocks", "clay", 32 },
	lumber = { 40, "silver", "blocks", "lumber", 16 },
	brick = { 80, "silver", "blocks", "brick", 16 },
	steel = { 100, "silver", "blocks", "steel", 4 },
	bedrock = { 6, "diamond", "blocks", "bedrock", 4 },
	sword2 = { 40, "silver", "sword", nil, 2 },
	sword3 = { 120, "silver", "sword", nil, 3 },
	sword4 = { 10, "diamond", "sword", nil, 4 },
	sword5 = { 20, "red", "sword", nil, 5 },
	armor2 = { 60, "silver", "armor", nil, 2 },
	armor3 = { 200, "silver", "armor", nil, 3 },
	armor4 = { 16, "diamond", "armor", nil, 4 },
	armor5 = { 20, "red", "armor", nil, 5 },
	hammer = { 150, "silver", "owned", "hammer", true },
	bow = { 180, "silver", "owned", "bow", true },
	crossbow = { 10, "diamond", "owned", "crossbow", true },
	redBow = { 15, "red", "owned", "redBow", true },
	arrows = { 50, "silver", "items", "arrows", 8 },
	shovel = { 30, "silver", "owned", "shovel", true },
	axe = { 40, "silver", "owned", "axe", true },
	pickaxe = { 40, "silver", "owned", "pickaxe", true },
	diamondPickaxe = { 8, "diamond", "owned", "diamondPickaxe", true },
	apple = { 50, "silver", "items", "apple", 1 },
	tnt = { 100, "silver", "items", "tnt", 1 },
	fireball = { 120, "silver", "items", "fireball", 1 },
	speed = { 4, "diamond", "items", "speed", 1 },
	pearl = { 3, "red", "items", "pearl", 1 },
}
local upgradeCosts = { edge = { 4, 8 }, forge = { 3, 6 }, alarm = { 2 } }

H.Round.setMode("solos")
local a, b = H.join(1), H.join(2)

-- Not in a match yet
H.Roster.get(a).inventory.resources.silver = 100
H.moveTo(a, Grid.standing(H.Map.Bases[1].shop))
send(a, "Buy", "clay")
check(H.Roster.get(a).inventory.resources.silver == 100, "sold in the lobby")

step(Config.Match.CountdownSeconds + 1)
local team = H.Round.teamOf(a)
check(team and H.Round.teamOf(b), "match started")
local state = H.Roster.get(a)
local shopAt = Grid.toWorld(H.baseOf(team).shop)
H.moveTo(a, shopAt)
local upgrades = H.Round.upgradesOf(team)

local function fresh(currency, amount)
	state.inventory = Inventory.new()
	if currency then
		state.inventory.resources[currency] = amount
	end
	return state.inventory
end

local function refused(id, label, reason)
	local before, levels = copy(state.inventory), copy(upgrades)
	send(a, "Buy", id)
	check(same(before, state.inventory), `{label}: inventory changed`)
	check(same(levels, upgrades), `{label}: upgrades changed`)
	if reason then
		check(lastNotice(a) == reason, `{label}: told "{lastNotice(a)}", not "{reason}"`)
	end
end

local seen = 0
for _, item in Shop.Items do
	if item.Kind == "upgrade" then
		continue
	end
	local want = expected[item.Id]
	check(want, `no expectation for {item.Id}`)
	seen += 1
	local cost, currency, group, key, value = table.unpack(want, 1, 5)
	local resource = Config.Resources[currency].Name

	local inv = fresh(currency, cost - 1)
	check(ShopView.of(item, inv, upgrades).state == "poor", `{item.Id} view poor`)
	check(ShopView.of(item, inv, upgrades).short == 1, `{item.Id} view shortfall`)
	refused(item.Id, `{item.Id} one short`, `Not enough {resource}`)

	-- Plenty of the other two currencies is no help.
	inv = fresh()
	for _, other in Config.ResourceOrder do
		inv.resources[other] = if other == currency then 0 else 999
	end
	refused(item.Id, `{item.Id} wrong currency`, `Not enough {resource}`)

	inv = fresh(currency, cost + 7)
	check(ShopView.of(item, inv, upgrades).state == "buy", `{item.Id} view buy`)
	local wanted = copy(inv)
	wanted.resources[currency] = 7
	if key then
		wanted[group][key] = value
	else
		wanted[group] = value
	end
	send(a, "Buy", item.Id)
	check(same(wanted, state.inventory), `{item.Id}: wrong charge or goods`)
	check(lastNotice(a) == `Bought {item.Name}`, `{item.Id}: no receipt`)

	state.inventory.resources[currency] = 999
	if group == "blocks" or group == "items" then
		state.inventory[group][key] = Config.MaxStack - item.Count + 1
		check(ShopView.of(item, state.inventory, upgrades).state == "full", `{item.Id} view full`)
		refused(item.Id, `{item.Id} stack full`, "Stack is full")
		state.inventory[group][key] = Config.MaxStack - item.Count
		send(a, "Buy", item.Id)
		check(state.inventory[group][key] == Config.MaxStack, `{item.Id}: could not fill the stack`)
		check(state.inventory.resources[currency] == 999 - cost, `{item.Id}: last stack charge`)
	else
		check(ShopView.of(item, state.inventory, upgrades).state == "owned", `{item.Id} view owned`)
		refused(item.Id, `{item.Id} already owned`, "You already have this or better")
	end
end
for id in expected do
	check(Shop.ById[id], `{id} is missing from the shop`)
	seen -= 1
end
check(seen == 0, "expectation list and shop differ")

-- A worse sword or armor than the one worn is not sold back
fresh("silver", 999).sword, state.inventory.armor = 4, 4
refused("sword2", "lower sword", "You already have this or better")
refused("armor3", "lower armor", "You already have this or better")

-- Team upgrades: each level costs what the list says, then maxed
for id, costs in upgradeCosts do
	local item = Shop.ById[id]
	for level, cost in costs do
		fresh("diamond", cost - 1)
		refused(id, `{id} {level} one short`, "Not enough Diamond")
		local view = ShopView.of(item, state.inventory, upgrades)
		check(view.price == cost and view.level == level - 1 and view.maxLevel == #costs, `{id} next level shown`)
		fresh("diamond", cost)
		send(a, "Buy", id)
		check(upgrades[id] == level and state.inventory.resources.diamond == 0, `{id} level {level}`)
	end
	fresh("diamond", 999)
	check(ShopView.of(item, state.inventory, upgrades).state == "maxed", `{id} view maxed`)
	refused(id, `{id} maxed`, "Already maxed out")
end
check(H.Round.upgradesOf(H.Round.teamOf(b)).edge == 0, "the other team got nothing")

-- Junk
fresh("silver", 999)
for _, junk in { "nope", "", "CLAY", "__index", "Items", string.rep("x", 100000) } do
	refused(junk, "junk string", "Unknown item")
end
for _, junk in { 1, 0 / 0, math.huge, true, {}, { "clay" }, H.Vector3.new(1, 2, 3) } do
	refused(junk, "junk type")
end
refused(nil, "nothing")

-- Distance
H.moveTo(a, shopAt + H.Vector3.new(Config.ShopReach + 0.5, 0, 0))
refused("clay", "just out of reach")
H.moveTo(a, shopAt + H.Vector3.new(0, 500, 0))
refused("clay", "far above")
H.moveTo(a, H.Vector3.new(0 / 0, 0, 0))
refused("clay", "nowhere")
H.moveTo(a, shopAt + H.Vector3.new(Config.ShopReach - 0.5, 0, 0))
send(a, "Buy", "clay")
check(state.inventory.blocks.clay == 32, "just inside reach")

-- Someone without a place in the match
local late = H.join(3)
step(1)
local lateInventory = H.Roster.get(late).inventory
lateInventory.resources.silver = 999
H.moveTo(late, shopAt)
send(late, "Buy", "clay")
check(lateInventory.resources.silver == 999 and lateInventory.blocks.clay == 16, "sold to a spectator")

-- Dead
a.Character.Humanoid.Health = 0
state.inventory.resources.silver = 999
H.moveTo(a, shopAt)
refused("clay", "dead")
step(Config.Match.RespawnSeconds + 0.5)
H.moveTo(a, shopAt)
state.inventory.resources.silver = 999
send(a, "Buy", "clay")
check(state.inventory.resources.silver == 987, "can buy again after respawning")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
