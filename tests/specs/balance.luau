--!strict
-- Play balance sanity: prints hit counts and purchase times, and fails if a rule of thumb breaks.
-- Run it alone to read the tables: lune run tests/specs/balance
local process = require("@lune/process")
local Combat = require("../../src/shared/Rules/Combat")
local Config = require("../../src/shared/Config")
local Generator = require("../../src/shared/Rules/Generator")
local Map = require("../../src/shared/Maps/Updraft")
local Shop = require("../../src/shared/Rules/Shop")

local HEALTH = 100 -- the Humanoid default; nothing changes it
local TIERS = #Config.Combat.ArmorReduction
local MAX_EDGE = #Config.Upgrades.edge.Costs

local function check(condition: any, label: string)
	if not condition then
		error(label, 2)
	end
end

type Weapon = { name: string, damage: number, cooldown: number, bonus: number? }
local weapons: { Weapon } = {}
local swords: { Weapon } = {}
for tier, damage in Config.Combat.SwordDamage do
	local weapon = { name = Config.Combat.SwordNames[tier], damage = damage, cooldown = Config.Combat.SwingCooldown }
	table.insert(swords, weapon)
	table.insert(weapons, weapon)
end
local hammer: Weapon = {
	name = "Hammer",
	damage = Config.Combat.HammerDamage,
	cooldown = Config.Combat.SwingCooldown,
	bonus = Config.Combat.HammerDiamondBonus,
}
table.insert(weapons, hammer)
local bows: { Weapon } = {}
for id, info in Config.Bows :: { [string]: { Damage: number, Cooldown: number } } do
	local item = assert(Shop.ById[id], `{id} is not sold`)
	local weapon = { name = item.Name, damage = info.Damage, cooldown = info.Cooldown }
	table.insert(bows, weapon)
	table.insert(weapons, weapon)
end
table.sort(bows, function(a, b)
	return a.damage < b.damage
end)

local function damage(weapon: Weapon, edge: number, armor: number): number
	return Combat.damage(weapon.damage, edge, armor, weapon.bonus)
end
local function hits(weapon: Weapon, edge: number, armor: number): number
	return math.ceil(HEALTH / damage(weapon, edge, armor) - 1e-9)
end

-- Hits to kill ----------------------------------------------------------------
for edge = 0, MAX_EDGE do
	print(`\nHits to kill, Sharp Edges {edge} (columns: {table.concat(Config.Combat.ArmorNames, ", ")})`)
	for _, weapon in weapons do
		local row = {}
		for armor = 1, TIERS do
			table.insert(row, string.format("%3d", hits(weapon, edge, armor)))
		end
		print(string.format("  %-18s %s", weapon.name, table.concat(row, " ")))
	end
end

print("\nDamage per second against no extra armor (Cloth), no upgrades")
for _, weapon in weapons do
	print(string.format("  %-18s %6.1f", weapon.name, damage(weapon, 0, 1) / weapon.cooldown))
end

-- No one-hit kills ------------------------------------------------------------
for _, weapon in weapons do
	for armor = 1, TIERS do
		check(damage(weapon, MAX_EDGE, armor) < HEALTH, `{weapon.name} kills in one hit`)
	end
end
for _, id in { "tnt", "fireball" } do
	local base = (Config.Items :: any)[id].Damage
	check(Combat.damage(base, MAX_EDGE, 1) < HEALTH, `{id} kills in one hit`)
end

-- Every upgrade is a real improvement -----------------------------------------
local function fewerSomewhere(better: Weapon, betterEdge: number, worse: Weapon, worseEdge: number): boolean
	local fewer = false
	for armor = 1, TIERS do
		local a, b = hits(better, betterEdge, armor), hits(worse, worseEdge, armor)
		check(a <= b, `{better.name} needs more hits than {worse.name}`)
		fewer = fewer or a < b
	end
	return fewer
end
for tier = 2, #swords do
	check(swords[tier].damage > swords[tier - 1].damage, "sword damage goes up")
	check(fewerSomewhere(swords[tier], 0, swords[tier - 1], 0), `{swords[tier].name} never saves a hit`)
end
for armor = 2, TIERS do
	check(Config.Combat.ArmorReduction[armor] > Config.Combat.ArmorReduction[armor - 1], "armor blocks more")
	local longer = false
	for _, weapon in weapons do
		-- The hammer's bonus starts at Diamond, so Diamond is allowed to be no help against it.
		if not weapon.bonus then
			check(hits(weapon, 0, armor) >= hits(weapon, 0, armor - 1), "better armor, fewer hits")
		end
		longer = longer or hits(weapon, 0, armor) > hits(weapon, 0, armor - 1)
	end
	check(longer, `{Config.Combat.ArmorNames[armor]} Armor never costs an attacker a hit`)
end
for edge = 1, MAX_EDGE do
	local any = false
	for _, weapon in weapons do
		check(damage(weapon, edge, 1) > damage(weapon, edge - 1, 1), "Sharp Edges adds damage")
		any = fewerSomewhere(weapon, edge, weapon, edge - 1) or any
	end
	check(any, `Sharp Edges {edge} never saves a hit`)
end
for i = 2, #bows do
	local better, worse = bows[i], bows[i - 1]
	check(
		better.damage / better.cooldown > worse.damage / worse.cooldown,
		`{better.name} has less damage per second than {worse.name}`
	)
end
check(Config.Upgrades.forge.PerLevel > 0, "Better Forge is faster")

print("\nUpgrades that change nothing in a matchup (sword, armor: hits stay the same)")
for _, weapon in swords do
	for edge = 1, MAX_EDGE do
		local same = {}
		for armor = 1, TIERS do
			if hits(weapon, edge, armor) == hits(weapon, edge - 1, armor) then
				table.insert(same, Config.Combat.ArmorNames[armor])
			end
		end
		if #same > 0 then
			print(`  {weapon.name}, Sharp Edges {edge}: {table.concat(same, ", ")}`)
		end
	end
end
-- The Hammer is the armor breaker: worse than the Silver Sword until armor reaches Diamond, clearly better
-- from there on, and never better than the Diamond Sword.
local silver, diamondSword = swords[3], swords[4]
for edge = 0, MAX_EDGE do
	for armor = 1, TIERS do
		local name = `{Config.Combat.ArmorNames[armor]} armor, Sharp Edges {edge}`
		if armor < Config.Combat.DiamondArmorTier then
			check(damage(hammer, edge, armor) < damage(silver, edge, armor), `Hammer out-damages Silver on {name}`)
			-- Sharp Edges can round the two to the same count, but with none it always costs a blow more.
			local extra = if edge == 0 then 1 else 0
			check(
				hits(hammer, edge, armor) >= hits(silver, edge, armor) + extra,
				`Hammer is as good as Silver on {name}`
			)
		else
			check(hits(hammer, edge, armor) < hits(silver, edge, armor), `Hammer saves no hit on {name}`)
		end
		check(damage(hammer, edge, armor) < damage(diamondSword, edge, armor), `Hammer out-damages Diamond on {name}`)
		check(hits(hammer, edge, armor) >= hits(diamondSword, edge, armor), `Hammer beats Diamond on {name}`)
	end
end

print("\nSeconds to kill with no upgrades, first blow at 0 and one every cooldown")
for _, weapon in weapons do
	local row = {}
	for armor = 1, TIERS do
		table.insert(row, string.format("%5.2f", (hits(weapon, 0, armor) - 1) * weapon.cooldown))
	end
	print(string.format("  %-18s %s", weapon.name, table.concat(row, " ")))
end

-- Saving up alone on the silver generator ------------------------------------
print("\nSeconds alone at your silver generator (no forge / forge 1 / forge 2); it holds 48")
for _, item in Shop.Items do
	if item.Currency == "silver" and item.Kind ~= "upgrade" then
		local row = {}
		for forge = 0, #Config.Upgrades.forge.Costs do
			local rate = (1 + forge * Config.Upgrades.forge.PerLevel) / Config.Generators.silver.Interval
			local seconds = math.ceil(item.Cost / rate)
			check(seconds < Config.Match.BedsCollapseAt, `{item.Name} takes too long to save for`)
			table.insert(row, string.format("%4d", seconds))
		end
		print(string.format("  %-18s %4d silver %s", item.Name, item.Cost, table.concat(row, " ")))
	end
end

-- Diamonds and red diamonds in one whole match, if someone collects every one -----
local function produced(resource: string): (number, { [number]: number })
	local info = (Config.Generators :: any)[resource]
	local gen = Generator.new(resource, info.Interval, info.Cap)
	local total, at = 0, {}
	for tick = 1, Config.Match.HardEndAt * 10 do
		local time = tick / 10
		gen.interval = Generator.intervalAt(info, time)
		local boosted = time >= Config.Match.GeneratorBoostAt and not info.ShortenBy
		Generator.step(gen, 0.1, if boosted then Config.GeneratorBoost else 1)
		for _ = 1, Generator.collect(gen, 1) do
			total += 1
			at[total] = time
		end
	end
	return total, at
end
local diamondSpots = 0
for _, spot in Map.Generators do
	if spot.resource == "diamond" then
		diamondSpots += 1
	end
end
local diamonds = produced("diamond")
local red, redAt = produced("red")
print(`\nOne whole match of {Config.Match.HardEndAt / 60} minutes, everything collected:`)
print(`  diamonds: {diamonds} from each of {diamondSpots} generators`)
print(`  red diamonds: {red} in total from the one in the middle`)
for _, item in Shop.Items do
	if item.Currency == "red" then
		local when = redAt[item.Cost]
		local text = if when then string.format("minute %.1f at the earliest", when / 60) else "IMPOSSIBLE"
		print(`  {item.Name} ({item.Cost}): {text}`)
	end
end
check(redAt[Shop.ById.sword5.Cost], "the Red Diamond Sword can be reached")

print("\nbalance: ok")
process.exit(0)
