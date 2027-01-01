-- The whole journey through the real server scripts, twice: lobby, two matches, leaving and coming back. The
-- second time the save store fails while people join, and again as the match ends and they leave.
-- Outside Studio, so the real countdown, player minimum and data store code are the ones that run.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, Grid, Map, check, step, send = H.Vector3, H.Config, H.Grid, H.Map, H.check, H.step, H.send

H.methods.Move = function() end

local load = H.methods.LoadCharacterAsync
H.methods.LoadCharacterAsync = function(self)
	load(self)
	self.Character:FindFirstChildOfClass("Humanoid").WalkSpeed = 16
end

-- The data store -------------------------------------------------------
local values, down = {}, false
local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, entry in value do
		result[key] = copy(entry)
	end
	return result
end
H.methods.GameId = 1
H.methods.JobId = "job"
H.methods.UpdateAsync = function(_, key, transform)
	if down then
		error("the store is down")
	end
	local value = transform(copy(values[key]), nil)
	if value ~= nil then
		values[key] = copy(value)
	end
end
H.methods.GetDataStore = function()
	return H.newInstance("DataStore")
end
H.methods.GetRequestBudgetForRequestType = function()
	return 100
end
H.services.DataStoreService = H.newInstance("DataStoreService")

local Profiles = H.load(H.server.Profiles)
local Ghosts = H.load(H.server.Ghosts)
local OrbPath = H.load(H.shared.Rules.OrbPath)
local Inventory = H.load(H.shared.Rules.Inventory)
local Catalog = H.load(H.shared.Maps.Catalog)
local Kits = H.load(H.shared.Kits)
local World = H.load(H.server.World)

-- Helpers ---------------------------------------------------------------
local function mark()
	return #H.sent
end
-- The messages of one kind since `from`, optionally only those for one player.
local function since(from, name, to)
	local found = {}
	for i = from + 1, #H.sent do
		local message = H.sent[i]
		if message.name == name and (to == nil or message.to == to) then
			table.insert(found, message.args)
		end
	end
	return found
end
local function effect(from, name)
	for _, args in since(from, "Effect") do
		if args[1] == name then
			return args[2] or true
		end
	end
	return nil
end
local function folder(name)
	local found = H.workspace:FindFirstChild(name)
	return if found then #found:GetChildren() else 0
end
-- `beds` is how many blocks the beds take: 8 in a match, none in the lobby.
local function clean(when, beds)
	check(folder("Blocks") == (beds or 0), `{when}: {folder("Blocks")} blocks, expected {beds or 0}`)
	for _, name in { "Pennants", "Brambles", "Ghosts", "Explosives" } do
		check(folder(name) == 0, `{when}: {folder(name)} left in {name}`)
	end
	check(next(Ghosts.all()) == nil, `{when}: someone is still a ghost`)
	for _, team in Config.Teams do
		for id, level in H.Round.upgradesOf(team.Id) do
			check(level == 0, `{when}: {team.Id} still has {id}`)
		end
	end
end
local function inventory(player)
	return H.Roster.get(player).inventory
end
local function humanoidOf(player)
	return player.Character:FindFirstChildOfClass("Humanoid")
end
local function untilPhase(wanted)
	for _ = 1, 400 do
		if H.Round.phase() == wanted then
			return
		end
		step(0.1)
	end
	error(`never reached {wanted}, stuck in {H.Round.phase()}`, 2)
end
local function same(a, b, path)
	for key, value in a do
		if type(value) == "table" then
			same(value, b[key], `{path}.{key}`)
		else
			check(value == b[key], `{path}.{key} is {tostring(b[key])}, expected {tostring(value)}`)
		end
	end
end

-- The first open cell at floor level off the front of a base's island, and the way out to it.
local function frontGap(team)
	local bed = H.baseOf(team).bed[1]
	local out = { x = -math.sign(bed.x), z = -math.sign(bed.z) }
	local cell = { x = bed.x, y = 0, z = bed.z }
	for _ = 1, 20 do
		cell = { x = cell.x + out.x, y = 0, z = cell.z + out.z }
		if not World.at(cell) then
			return cell, out
		end
	end
	error(`no gap in front of {team}`)
end

-- Out in the open air, so that the swing cannot find somebody else first.
local function kill(killer, victim)
	local humanoid = humanoidOf(victim)
	for _ = 1, 60 do
		if humanoid.Health <= 0 then
			return
		end
		H.moveTo(victim, Vector3.new(0, 60, 0))
		H.moveTo(killer, H.rootOf(victim).Position + Vector3.new(0, 0, 5))
		send(killer, "Swing", Vector3.new(0, 0, -1), "sword")
		step(0.5)
	end
	error(`{killer.Name} could not kill {victim.Name}`, 2)
end

local function breakBed(player, team)
	local bed = H.baseOf(team).bed[1]
	H.moveTo(player, Grid.toWorld(bed) + Vector3.new(0, 5, 0))
	for _ = 1, 80 do
		if not H.Round.bedUp(team) then
			return
		end
		step(0.3)
		send(player, "Break", H.vec(bed))
	end
	error(`{player.Name} could not break the {team} bed`, 2)
end

-- Everyone votes; returns the map that most of them asked for.
local function vote(players, previous)
	local from = mark()
	step(1.1)
	send(players[1], "Ready")
	local offers = since(from, "MapVotes", players[1])
	check(#offers > 0, "the map vote is shown")
	local real = {}
	for _, id in offers[#offers][1].offer do
		for _, map in Catalog do
			if map.Id == id then
				table.insert(real, id)
			end
		end
	end
	check(#real >= 2, "two maps to choose from")
	check(not table.find(real, previous), "the map just played is not offered again")
	local wanted = if real[1] ~= Map.Id then real[1] else real[2]
	local other = if real[1] == wanted then real[2] else real[1]
	for i, player in players do
		send(player, "VoteMap", if i <= 5 then wanted else other)
		send(player, "VoteMode", if i <= 5 then "doubles" else "trios")
	end
	return wanted
end

-- What every match must start with.
local function freshStart(players, map)
	check(Map.Id == map, `the match is on {Map.Id}, not the voted {map}`)
	check(H.Round.mode().Id == "doubles", "the voted mode")
	clean("at the start", 8)
	local size = {}
	for _, player in players do
		local team = H.Round.teamOf(player)
		check(team, `{player.Name} has no team`)
		size[team] = (size[team] or 0) + 1
		local state = H.Roster.get(player)
		same(Inventory.new(), state.inventory, `inventory of {player.Name}`)
		check(next(state.cooldowns) == nil, `{player.Name} starts on a cooldown`)
		check(humanoidOf(player).Health == 100 and humanoidOf(player).WalkSpeed == 16, "a healthy, unslowed body")
		local spawn = Grid.standing(H.baseOf(team).spawn)
		check((H.rootOf(player).Position - spawn).Magnitude < 20, `{player.Name} is not at their base`)
	end
	for _, team in Config.Teams do
		check(size[team.Id] == 2 and H.Round.bedUp(team.Id), `{team.Id} has two players and a bed`)
	end
end

-- The journey -----------------------------------------------------------
local kits = { "bulwark", "gust", "lookout", "bramble", "quartermaster", "stalwart", "trestle", "mender" }

local function journey(first, failing)
	local label = if failing then "failing store" else "healthy store"
	local players = {}
	-- The first player is 10 stars short of the cheapest kit; the others own what they play.
	for i, kit in kits do
		local id = first + i
		values[`Player_{id}`] = {
			data = {
				version = 1,
				stars = if i == 1 then Kits.ById.lookout.Price - 10 else 0,
				kits = if Kits.ById[kit].Price > 0 and i > 1 then { [kit] = true } else {},
			},
		}
	end

	down = failing
	for i in kits do
		players[i] = H.join(first + i)
	end
	local one = players[1]
	step(4)
	if failing then
		for _, player in players do
			check(Profiles.get(player) == nil, "no profile while the store is down")
			check(#since(0, "Notice", player) > 0, `{player.Name} is told their progress is not loaded`)
			check(H.rootOf(player).Position.Y > 100, "they can still wait in the lobby")
		end
		send(one, "UnlockKit", "lookout")
		send(players[3], "SelectKit", "lookout")
		check(H.Roster.get(players[3]).kit == "bulwark", "a paid kit cannot be used before the save arrives")
		send(players[2], "SelectKit", "gust")
		-- Back before the countdown is over.
		down = false
		step(3.5)
		local chosen = Profiles.get(players[2])
		check(chosen and chosen.kit == "gust", "a kit chosen while loading is the one saved")
	end
	for i, player in players do
		check(Profiles.get(player), `{label}: {player.Name} has a profile`)
		send(player, "SelectKit", kits[i])
		check(H.Roster.get(player).kit == kits[i], `{player.Name} chose {kits[i]}`)
	end

	local map = vote(players, nil)
	untilPhase("Playing")
	step(1)
	freshStart(players, map)

	-- Somebody new arrives mid-match.
	local late = H.join(first + 9)
	step(2.5)
	check(H.Round.teamOf(late) == nil and H.rootOf(late).Position.Y > 100, "the late joiner waits in the lobby")
	check(Profiles.get(late), "with their profile loaded")
	send(late, "Place", Vector3.new(0, 1, 20), "clay")
	check(folder("Blocks") == 8, "and cannot build in the match")

	-- Earn silver at the generator and spend it at the shop.
	local teamOne = H.Round.teamOf(one)
	local base = H.baseOf(teamOne)
	H.moveTo(one, Grid.standing(base.generator))
	step(14)
	local silver = inventory(one).resources.silver
	check(silver >= 8, `{one.Name} collected silver, has {silver}`)
	local clay = inventory(one).blocks.clay
	H.moveTo(one, Grid.standing(base.shop))
	send(one, "Buy", "clay")
	check(inventory(one).blocks.clay == clay + 16 and inventory(one).resources.silver < silver, "bought clay")
	inventory(one).resources.diamond, inventory(one).resources.red = 20, 20
	step(1)
	send(one, "Buy", "forge")
	step(1)
	send(one, "Buy", "alarm")
	local upgraded = H.Round.upgradesOf(teamOne)
	check(upgraded.forge == 1 and upgraded.alarm == 1, "the team has its upgrades")

	-- Place a block off the front of the island, then break it again.
	local edge, out = frontGap(teamOne)
	clay = inventory(one).blocks.clay
	H.moveTo(one, Grid.toWorld(edge) + Vector3.new(0, 5, 0))
	step(1)
	send(one, "Place", H.vec(edge), "clay")
	check(inventory(one).blocks.clay == clay - 1 and folder("Blocks") == 9, "placed a block")
	for _ = 1, 40 do
		step(0.3)
		send(one, "Break", H.vec(edge))
	end
	check(folder("Blocks") == 8, "broke it again")

	-- Every kit's ability does something.
	local inward = Vector3.new(out.x, 0, out.z)
	local function use(index, aim)
		local from = mark()
		send(players[index], "UseAbility", aim or inward)
		return from
	end
	H.moveTo(one, Grid.standing(base.spawn))
	local from = use(1)
	check(effect(from, "Rampart") and folder("Blocks") > 8, "Rampart raises a wall")
	use(2)
	check(H.rootOf(players[2]).AssemblyLinearVelocity.Y > 0, "Updraft launches")
	H.rootOf(players[2]).AssemblyLinearVelocity = Vector3.zero
	check(effect(use(3), "FlareUp"), "Signal Flare")
	check(effect(use(4), "Thorns") and folder("Brambles") == 1, "Thorn Patch")
	check(effect(use(5), "KitPennantUp") and folder("Pennants") == 1, "Pennant")
	check(effect(use(6), "KitBrace"), "Brace")
	local walker = players[7]
	local gap, way = frontGap(H.Round.teamOf(walker))
	local lip = { x = gap.x - way.x, z = gap.z - way.z }
	local height = Grid.standing(H.baseOf(H.Round.teamOf(walker)).spawn).Y
	H.moveTo(walker, Vector3.new(lip.x * Config.CellSize, height, lip.z * Config.CellSize))
	clay = inventory(walker).blocks.clay
	check(effect(use(7, Vector3.new(way.x, 0, way.z)), "KitCatwalk"), "Catwalk lays a walkway")
	check(inventory(walker).blocks.clay < clay, "out of the builder's own clay")
	local mate
	for _, player in players do
		if player ~= players[8] and H.Round.teamOf(player) == H.Round.teamOf(players[8]) then
			mate = player
		end
	end
	H.moveTo(mate, H.rootOf(players[8]).Position)
	humanoidOf(mate).Health = 50
	use(8)
	check(humanoidOf(mate).Health == 85, "Mend heals a teammate")

	-- Long enough in the fight to be paid in full.
	H.advance(Config.Rewards.FullSeconds)
	step(4)

	-- The other three teams, in a fixed order, and their members.
	local sides = {}
	for _, player in players do
		local team = H.Round.teamOf(player)
		if team ~= teamOne then
			local found
			for _, side in sides do
				if side.team == team then
					found = side
				end
			end
			if not found then
				found = { team = team }
				table.insert(sides, found)
			end
			table.insert(found, player)
		end
	end
	local second, third, fourth = sides[1], sides[2], sides[3]
	inventory(one).sword = 5

	-- With the bed up a kill is not final.
	kill(one, second[1])
	step(Config.Match.RespawnSeconds + 4)
	check(H.Round.activeTeam(second[1]) == second.team, "respawned while the bed stands")

	breakBed(one, second.team)
	breakBed(one, third.team)
	breakBed(one, fourth.team)
	step(1)
	check(H.Round.phase() == "Playing", "beds alone do not end it")

	-- One player leaves mid-match. Their team carries on.
	local leaver = fourth[2]
	H.leave(leaver)
	step(1)
	check(H.Round.phase() == "Playing" and H.Round.livingCount(fourth.team) == 1, "the team plays on")
	if not down then
		local stored = values[`Player_{leaver.UserId}`]
		check(stored.lock == nil, "the leaver's save is released at once")
	end

	-- A final kill makes a ghost, whose orbs pay the teammate.
	from = mark()
	kill(one, second[1])
	check(H.lastState().members[tostring(second[1].UserId)].status == "out", "a final kill")
	step(Config.Ghosts.Delay + 1)
	local ghost = Ghosts.get(second[1])
	check(ghost and folder("Ghosts") == 1, "the dead player returns as a ghost")
	local orbs = effect(from, "SoulOrbs")
	check(orbs and #orbs.orbs > 0, "the ghost sees orbs")
	local orb = orbs.orbs[1]
	local region = OrbPath.region(Map.Bounds, Config.CellSize)
	local x, y, z = OrbPath.at(OrbPath.new(region, orb.seed), H.now() + 0.1 - orb.start)
	silver = inventory(second[2]).resources.silver
	ghost.root.Position = Vector3.new(x, y, z)
	step(0.1)
	check(inventory(second[2]).resources.silver >= silver + Config.Ghosts.OrbSilver, "the orb pays the living teammate")

	kill(one, second[2])
	step(3)
	check(Ghosts.get(second[1]) == nil and H.rootOf(second[1]).Position.Y > 100, "a wiped team goes to the lobby")
	kill(one, fourth[1])
	step(1)
	check(H.Round.phase() == "Playing", "one enemy is still alive")
	kill(one, third[1])
	step(Config.Ghosts.Delay + 1)
	check(Ghosts.get(third[1]), "a ghost is still about as the match ends")

	-- Leave thorns, a pennant and a cooldown behind for the next match to clear. The winner's teammate takes
	-- those kits by hand, as the shuffle decides who would otherwise still be standing.
	local partner
	for _, player in players do
		if player ~= one and H.Round.teamOf(player) == teamOne then
			partner = player
		end
	end
	local state = H.Roster.get(partner)
	local own = state.kit
	for _, kit in { "bramble", "quartermaster" } do
		state.kit, state.cooldowns.ability = kit, 0
		H.moveTo(partner, Grid.standing(base.spawn))
		send(partner, "UseAbility", inward)
	end
	state.kit = own
	check(folder("Brambles") > 0 and folder("Pennants") > 0, "thorns and a pennant are still out")

	-- The last kill wins. In the failing run the store goes down for the end of the match.
	down = failing
	from = mark()
	kill(one, third[2])
	check(H.Round.phase() == "Ended" and H.lastState().winner == teamOne, "a winner")
	for _, player in players do
		if player ~= leaver then
			local summaries = since(from, "MatchSummary", player)
			check(#summaries == 1, `{player.Name} gets one summary`)
			local summary = summaries[1][1]
			check(summary.saved and summary.winner == teamOne, "with the winner, and counted")
			check(summary.won == (H.Round.teamOf(player) == teamOne), "won or lost")
			check(summary.stars > 0 and summary.total == Profiles.get(player).stars, "stars paid")
		end
	end
	check(#since(from, "MatchSummary", leaver) == 0 and #since(from, "MatchSummary", late) == 0, "nobody else")
	local paid = Profiles.get(one).stars
	check(paid >= Kits.ById.lookout.Price, `enough for a new kit, has {paid}`)
	check(Profiles.get(one).stats.wins == 1 and Profiles.get(one).stats.beds == 3, "stats")

	untilPhase("Waiting")
	step(3)
	clean("back in the lobby")
	table.remove(players, table.find(players, leaver))
	table.insert(players, late)
	for _, player in players do
		check(H.Round.teamOf(player) == nil and H.rootOf(player).Position.Y > 100, `{player.Name} is in the lobby`)
	end

	-- Unlock with the stars. The store may still be down: the change is kept in memory.
	send(one, "UnlockKit", "lookout")
	send(one, "SelectKit", "lookout")
	step(1)
	local mine = Profiles.get(one)
	check(mine.kits.lookout and mine.stars == paid - Kits.ById.lookout.Price, "unlocked for stars")
	check(H.Roster.get(one).kit == "lookout" and mine.kit == "lookout", "and chosen")

	-- A second match, on another map, with the new kit.
	local nextMap = vote(players, map)
	check(nextMap ~= map, "another map")
	untilPhase("Playing")
	step(1)
	freshStart(players, nextMap)
	check(H.Roster.get(one).kit == "lookout", "the new kit is carried into the match")
	from = mark()
	send(one, "UseAbility", Vector3.new(1, 0, 0))
	check(effect(from, "FlareUp"), "and works")

	-- Everyone leaves mid-match.
	for _, player in players do
		H.leave(player)
	end
	step(2)
	if failing then
		check(values[`Player_{first + 1}`].data.kits.lookout == nil, "nothing reached the store while it was down")
		-- Back before the store is: what was earned must still be there.
		local back = H.join(first + 1)
		step(3)
		down = false
		step(40)
		check(Profiles.get(back) and Profiles.get(back).kits.lookout, "a quick rejoin loses nothing")
		H.leave(back)
		step(40)
	end
	untilPhase("Waiting")
	step(3)
	clean("with the server empty")
	for _, player in players do
		local stored = values[`Player_{player.UserId}`]
		check(stored.lock == nil, `{player.Name}'s save is released`)
	end
	check(values[`Player_{leaver.UserId}`].lock == nil, "as is the early leaver's")
	local stored = values[`Player_{first + 1}`].data
	check(stored.stars == paid - Kits.ById.lookout.Price, "stars are written")
	check(stored.kits.lookout and stored.kit == "lookout", "with the kit and the choice")

	local back = H.join(first + 1)
	step(3)
	local again = Profiles.get(back)
	check(again and again.stars == stored.stars and again.kits.lookout, "a rejoin brings back stars and kits")
	check(H.Roster.get(back).kit == "lookout", "and the chosen kit")
	H.leave(back)
	step(3)
	check(values[`Player_{first + 1}`].lock == nil, "released again")
end

math.randomseed(86)
journey(100, false)
for _, warning in H.warnings do
	error(warning)
end
journey(200, true)
check(#H.warnings > 0, "failures are logged")
for _, warning in H.warnings do
	check(warning:find("store is down"), warning)
end

print("journey passed")
process.exit(0)
