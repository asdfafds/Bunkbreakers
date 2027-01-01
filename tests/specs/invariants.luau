-- Eight players acting at random for 15 minutes of match time, checking after everything they do that the
-- game still adds up. Seeded, so a failure repeats.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, Grid, Map, check, step = H.Vector3, H.Config, H.Grid, H.Map, H.check, H.step
local Ghosts, Signals = H.load(H.server.Ghosts), H.load(H.server.Signals)
local Shop = H.load(H.shared.Rules.Shop)

math.randomseed(4171)
local TICK = 0.25

local started, matches = 0, 0
Signals.MatchStarted.on(function()
	started += 1
end)

-- Checked as the match ends, because the winners may leave straight afterwards.
Signals.MatchEnded.on(function(winner)
	check(winner == nil or H.Round.livingCount(winner) > 0, "winner has nobody standing")
end)

-- The map changes between matches, so these follow it.
local generatorSpots = {}
local function findGenerators()
	table.clear(generatorSpots)
	for _, base in Map.Bases do
		table.insert(generatorSpots, Grid.toWorld(base.generator))
	end
	for _, spot in Map.Generators do
		table.insert(generatorSpots, Grid.toWorld(spot.cell))
	end
end
findGenerators()
H.load(H.shared.Maps.Active).onChange(findGenerators)

local players, everyone = {}, {}
local nextId = 0
local function join()
	nextId += 1
	local player = H.join(nextId)
	table.insert(players, player)
	table.insert(everyone, player)
end
for _ = 1, 8 do
	join()
end

local function totals()
	local sum = { silver = 0, diamond = 0, red = 0 }
	for _, player in players do
		local inventory = H.Roster.get(player).inventory
		for id, count in inventory.resources do
			check(count >= 0 and count % 1 == 0, `{id} became {count}`)
			sum[id] += count
		end
		for _, group in { inventory.blocks, inventory.items } do
			for id, count in group do
				check(count >= 0 and count % 1 == 0 and count <= Config.MaxStack, `{id} became {count}`)
			end
		end
	end
	return sum
end

local function someoneAtGenerator()
	for _, player in players do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and H.Round.activeTeam(player) then
			for _, spot in generatorSpots do
				if (root.Position - spot).Magnitude <= Config.PickupRadius then
					return true
				end
			end
		end
	end
	return false
end

local function noGain(before, label)
	local after = totals()
	for id, count in after do
		local ghostly = id == "silver" and next(Ghosts.all()) ~= nil
		check(count <= before[id] or ghostly, `{label}: {id} appeared from nowhere`)
	end
end

local function pick(list)
	return list[math.random(#list)]
end

local itemIds = {}
for id in Shop.ById do
	table.insert(itemIds, id)
end
table.sort(itemIds)

local function act(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local team = H.Round.teamOf(player)
	local roll = math.random(100)
	local other = pick(players)
	local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
	local before = totals()
	if roll <= 12 then
		H.moveTo(player, pick(generatorSpots) + Vector3.new(0, 1, 0))
	elseif roll <= 22 and team then
		H.moveTo(player, Grid.standing(H.baseOf(team).shop))
		for _ = 1, 3 do
			H.send(player, "Buy", pick(itemIds))
		end
	elseif roll <= 55 and theirs then
		H.moveTo(player, theirs.Position + Vector3.new(0, 0, 5))
		local weapon = pick({ "sword", "hammer" })
		H.send(player, "Equip", weapon)
		H.send(player, "Swing", Vector3.new(0, 0, -1), weapon)
	elseif roll <= 68 then
		local bed = H.baseOf(pick(Config.Teams).Id).bed[1]
		H.moveTo(player, Grid.toWorld(bed) + Vector3.new(0, 5, 0))
		H.send(player, "Break", H.vec(bed))
	elseif roll <= 80 then
		local cell = Grid.toCell(root.Position)
		local at = Vector3.new(cell.x + math.random(-4, 4), cell.y + math.random(-2, 2), cell.z + math.random(-4, 4))
		H.send(player, pick({ "Place", "Place", "Break" }), at, pick(Config.BlockOrder))
	elseif roll <= 86 then
		H.send(player, "UseAbility", Vector3.new(math.random() - 0.5, 0, math.random() - 0.5))
	elseif roll <= 90 then
		H.send(player, "SelectKit", pick({ "bulwark", "gust", "mender" }))
		H.send(player, "Equip", pick({ "sword", "tools", "clay" }))
	elseif roll <= 92 and math.random(20) == 1 then
		character.Humanoid.Health = 0 -- falls or resets
	end
	noGain(before, `action {roll}`)
end

local previous = "Waiting"
local collapsedBeds = {}
local function consistent(state)
	local alive = {}
	for _, team in Config.Teams do
		alive[team.Id] = 0
	end
	local seen = 0
	for id, member in state.members do
		seen += 1
		check(member.status == "alive" or member.status == "respawning" or member.status == "out", member.status)
		check(table.find(players, H.services.Players:GetPlayerByUserId(tonumber(id))), "a member who left")
		if member.status ~= "out" then
			alive[member.team] += 1
		end
	end
	check(seen <= 8, "too many members")
	for _, team in state.teams do
		check(team.alive == alive[team.id], `{team.id} alive count is wrong`)
		if state.phase == "Playing" and previous == "Playing" then
			check(not (collapsedBeds[team.id] and team.bed), `{team.id} bed came back`)
			collapsedBeds[team.id] = not team.bed
		end
	end
	if state.phase == "Playing" then
		check(state.winner == nil, "winner during play")
	end
end

local played, clock, leavers = 0, 0, 0
while played < 15 * 60 do
	for _, player in table.clone(players) do
		if math.random(3) == 1 and table.find(players, player) then
			act(player)
		end
	end
	if math.random(400) == 1 then
		local index = math.random(#players)
		local gone = players[index]
		local before = totals() -- counted with them, as their loot may pass to whoever hit them
		H.leave(gone)
		table.remove(players, index)
		leavers += 1
		noGain(before, "leaving")
		join()
	end

	local before = totals()
	step(TICK)
	clock += 1
	local after = totals()
	for id, count in after do
		local ghostly = id == "silver" and next(Ghosts.all()) ~= nil
		check(
			count <= before[id] or someoneAtGenerator() or ghostly,
			`{id} grew with nobody at a generator ({before[id]} to {count})`
		)
	end

	-- Keep only the latest state, or the message log grows without end.
	local state = H.lastState()
	table.clear(H.sent)
	if state then
		if state.phase == "Playing" then
			played += TICK
			if previous ~= "Playing" then
				matches += 1
				table.clear(collapsedBeds)
			end
		end
		consistent(state)
		if previous == "Ended" and state.phase ~= "Ended" then
			check(#H.workspace.Blocks:GetChildren() == 0, "blocks left after reset")
		end
		check(started == matches, `{matches} matches but MatchStarted fired {started} times`)
		previous = state.phase
	end
	check(clock < 100000, "matches stopped happening")
end

while #players > 0 do
	H.leave(table.remove(players))
end
step(Config.Match.EndedSeconds + 2)
for _, player in everyone do
	check(H.Roster.get(player) == nil and H.Round.teamOf(player) == nil, `{player.Name} left state behind`)
end
check(next(Ghosts.all()) == nil, "ghosts left behind")
local last = H.lastState()
check(last.phase == "Waiting" and next(last.members) == nil, "match did not wind down")
check(#H.workspace.Blocks:GetChildren() == 0, "blocks left")

check(#H.warnings == 0, table.concat(H.warnings, "\n", 1, math.min(#H.warnings, 10)))
print(`{matches} matches, {leavers} leavers, {math.floor(played)}s of play`)
process.exit(0)
