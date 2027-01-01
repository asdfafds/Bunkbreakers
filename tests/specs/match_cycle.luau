-- Matches back to back on every map while players come and go at random, checking after each event that
-- the game still adds up and that nothing is carried over. Seeded, so a failure repeats.
local process = require("@lune/process")
local H = require("../harness")
local Vector3, Config, Grid, Map, check, step, send = H.Vector3, H.Config, H.Grid, H.Map, H.check, H.step, H.send

-- Fakes the engine calls that hurting, bots and clean-up need.
H.methods.Move = function() end
local destroy = H.methods.Destroy
H.methods.Destroy = function(self)
	self:SetAttribute("Destroyed", true)
	destroy(self)
end

-- A character can be made to take a while to load, as in a live server.
local slow = false
local loading = {}
local retired = {} -- every body that was replaced
local load = H.methods.LoadCharacterAsync
H.methods.LoadCharacterAsync = function(self)
	if slow then
		table.insert(loading, coroutine.running())
		coroutine.yield()
	end
	if self.Character then
		table.insert(retired, self.Character)
	end
	load(self)
	self.Character:FindFirstChildOfClass("Humanoid").WalkSpeed = 16
end
local function finishLoading()
	for _, thread in table.clone(loading) do
		table.remove(loading, table.find(loading, thread))
		local ok, message = coroutine.resume(thread)
		check(ok, tostring(message))
	end
end

local Ghosts, Signals = H.load(H.server.Ghosts), H.load(H.server.Signals)
local World, Bots = H.load(H.server.World), H.load(H.server.Bots)
local Projectiles, GhostLife = H.load(H.server.Projectiles), H.load(H.server.Features.GhostLife)
local Catalog = H.load(H.shared.Maps.Catalog)
local Inventory = H.load(H.shared.Rules.Inventory)
local Shop = H.load(H.shared.Rules.Shop)
local Kits = H.load(H.shared.Kits)

local connected = {}
local everyone = {}
local nextId = 0
local matches, mapsPlayed, events = 0, {}, 0
local history = {}

local function note(text)
	table.insert(history, text)
	if #history > 25 then
		table.remove(history, 1)
	end
end

local function fail(label)
	error(`{label}\nlast events: {table.concat(history, "; ")}`, 0)
end
local function expect(condition, label)
	if not condition then
		fail(label)
	end
end

local function same(a, b, path)
	for key, value in a do
		if type(value) == "table" then
			same(value, b[key], `{path}.{key}`)
		else
			expect(value == b[key], `{path}.{key} is {tostring(b[key])}, expected {tostring(value)}`)
		end
	end
end

local function folder(name)
	local found = H.workspace:FindFirstChild(name)
	return if found then #found:GetChildren() else 0
end

-- Registered after every feature's own listener, so this sees what a new match really starts with.
Signals.MatchStarted.on(function(practice)
	matches += 1
	mapsPlayed[Map.Id] = true
	for _, player in connected do
		if H.Round.teamOf(player) then
			local state = H.Roster.get(player)
			same(Inventory.new(), state.inventory, `new match inventory of {player.Name}`)
			expect(next(state.cooldowns) == nil, "a cooldown survived into a new match")
			expect(state.equipped == "sword", `new match starts holding {state.equipped}`)
			expect(state.lastHitBy == nil, "kill credit survived into a new match")
			expect(Ghosts.get(player) == nil, "a ghost survived into a new match")
		end
	end
	for _, team in Config.Teams do
		for id, level in H.Round.upgradesOf(team.Id) do
			expect(level == 0, `{team.Id} starts with {id} {level}`)
		end
	end
	expect(folder("Blocks") <= 8, "placed blocks survived into a new match")
	expect(folder("Ghosts") == 0 and next(Ghosts.all()) == nil, "ghost models survived")
	expect(folder("Explosives") == 0, "explosives survived")
	expect(Bots.count() == 0, "bots survived")
	expect(Projectiles.count() == 0, "arrows survived")
	expect(practice == H.Round.isPractice(), "practice flag")
end)

local mapSizes, sizedFor = {}, ""
local sentChecked = 0
local gone = {} -- players who have left

local function invariants()
	expect(#H.warnings == 0, table.concat(H.warnings, "\n"))
	local phase = H.Round.phase()
	local state = H.lastState()

	for _, player in connected do
		expect(H.Roster.get(player), `{player.Name} has no state`)
		if phase == "Waiting" or phase == "Countdown" then
			expect(H.Round.teamOf(player) == nil, "a team outside a match")
			expect(Ghosts.get(player) == nil, "a ghost outside a match")
		end
		expect(phase == "Playing" or H.Round.activeTeam(player) == nil, "acting outside a match")
		local character = player.Character
		if character then
			local looks, held = 0, 0
			for _, child in character:GetChildren() do
				looks += if child.Name == "ArmorLook" then 1 else 0
				held += if child.Name == "HeldItem" then 1 else 0
			end
			expect(looks <= 1 and held <= 1, "armor or held items piled up")
		end
	end
	for player in gone do
		expect(H.Roster.get(player) == nil, `state kept for {player.Name}, who left`)
		expect(Ghosts.get(player) == nil, "a ghost kept for someone who left")
		expect(H.Round.teamOf(player) == nil, "a seat kept for someone who left")
	end
	for i = sentChecked + 1, #H.sent do
		local message = H.sent[i]
		expect(not (message.to and gone[message.to]), `{message.name} sent to a player who had left`)
	end
	sentChecked = #H.sent

	if state and state.phase == phase then
		local alive = {}
		for userId, member in state.members do
			local present = false
			for _, player in connected do
				present = present or tostring(player.UserId) == userId
			end
			expect(present, `member {userId} is not in the game`)
			if member.status ~= "out" then
				alive[member.team] = true
			end
		end
		if phase == "Playing" then
			local standing = 0
			for _ in alive do
				standing += 1
			end
			expect(standing >= (if state.practice then 1 else 2), `still playing with {standing} teams`)
		end
	end

	if phase == "Waiting" or phase == "Countdown" then
		expect(folder("Blocks") == 0, `{folder("Blocks")} blocks left in the lobby`)
		expect(folder("Beds") == 0, "beds left in the lobby")
		expect(folder("Ghosts") == 0 and next(Ghosts.all()) == nil, "ghosts left in the lobby")
		expect(folder("Explosives") == 0, "explosives left in the lobby")
		expect(folder("Bots") == 0 and Bots.count() == 0, "bots left in the lobby")
		expect(Projectiles.count() == 0, "arrows left in the lobby")
		for _, team in Config.Teams do
			for id, level in H.Round.upgradesOf(team.Id) do
				expect(level == 0 or matches == 0, `{team.Id} shows {id} {level} in the lobby`)
			end
		end
		local key = `{phase} {Map.Id} {matches}`
		if key ~= sizedFor then
			sizedFor = key
			local size = #H.workspace:FindFirstChild("Map"):GetDescendants()
			mapSizes[Map.Id] = mapSizes[Map.Id] or size
			expect(size == mapSizes[Map.Id], `{Map.Id} has {size} parts, had {mapSizes[Map.Id]}`)
		end
	end
end

local function advance(seconds)
	step(seconds)
	invariants()
end

local function join()
	nextId += 1
	local player = H.join(nextId)
	table.insert(connected, player)
	table.insert(everyone, player)
	note(`join {player.Name}`)
end

local function leave(player)
	note(`leave {player.Name} in {H.Round.phase()}`)
	table.remove(connected, table.find(connected, player))
	H.leave(player)
	gone[player] = true
	sentChecked = #H.sent -- what was said while they were on their way out is harmless
end

local function pick(list)
	return list[math.random(#list)]
end

local function humanoidOf(player)
	return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end

local function die(player)
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		note(`die {player.Name}`)
		humanoid.Health = 0
	end
end

local itemIds = {}
for id in Shop.ById do
	table.insert(itemIds, id)
end
table.sort(itemIds)
local kitIds = {}
for id in Kits.ById do
	table.insert(kitIds, id)
end
table.sort(kitIds)

local function arm(player)
	local state = H.Roster.get(player)
	local inventory = state.inventory
	for id in inventory.resources do
		inventory.resources[id] = 500
	end
	for id in inventory.items do
		inventory.items[id] = 8
	end
	for id in inventory.owned do
		inventory.owned[id] = true
	end
	inventory.blocks.clay = 64
	inventory.armor, inventory.sword = math.random(1, 5), math.random(1, 5)
	H.Roster.sendInventory(player)
end

local function act(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local other = pick(connected)
	local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
	local roll = math.random(16)
	note(`act {roll} {player.Name}`)
	if roll == 1 then
		arm(player)
	elseif roll == 2 and H.Round.teamOf(player) then
		H.moveTo(player, Grid.standing(H.baseOf(H.Round.teamOf(player)).shop))
		send(player, "Buy", pick(itemIds))
		send(player, "Buy", pick({ "edge", "forge", "alarm" }))
	elseif roll == 3 and theirs then
		H.moveTo(player, theirs.Position + Vector3.new(0, 0, 5))
		send(player, "Equip", "sword")
		send(player, "Swing", Vector3.new(0, 0, -1), "sword")
	elseif roll == 4 then
		local cell = Grid.toCell(root.Position)
		send(player, "Place", Vector3.new(cell.x + math.random(-3, 3), cell.y - 1, cell.z + math.random(-3, 3)), "clay")
	elseif roll == 5 then
		send(player, "UseItem", pick({ "apple", "speed", "pearl", "tnt", "fireball" }), Vector3.new(0, 0, 1))
	elseif roll == 6 then
		send(player, "Shoot", pick({ "bow", "crossbow", "redBow" }), Vector3.new(0, 0, 1))
	elseif roll == 7 then
		send(player, "UseAbility", Vector3.new(1, 0, 0))
		send(player, "SelectKit", pick(kitIds))
	elseif roll == 8 then
		send(player, "Equip", pick({ "sword", "tools", "hammer", "clay" }))
		send(player, "GiveRed", other.UserId, 1)
	elseif roll == 9 then
		send(player, "VoteMode", pick(Config.Modes).Id)
		send(player, "PickBedColor", pick({ "amethyst", "teal", "rose" }))
		send(player, "Ready")
	elseif roll == 10 then
		send(player, "SetPractice", pick({ "free", "bridging", "pvp", "beds" }))
	elseif roll == 11 then
		GhostLife.force(player)
	elseif roll == 12 then
		send(player, "GhostMove", Vector3.new(1, 0, 0))
		send(player, "GhostPing", other.UserId)
		send(player, "GhostSpook", other.UserId)
	elseif roll == 13 and H.Round.phase() == "Playing" and Bots.count() < 6 then
		local team = pick(Config.Teams).Id
		local position = root.Position + Vector3.new(4, 0, 0)
		Bots.spawn({ team = team, position = position, level = "hard", role = "fighter" })
	elseif roll == 14 then
		local bed = H.baseOf(pick(Config.Teams).Id).bed[1]
		H.moveTo(player, Grid.toWorld(bed) + Vector3.new(0, 5, 0))
		send(player, "Break", H.vec(bed))
	elseif roll == 15 then
		send(player, "Buy", "alarm")
		H.moveTo(player, Grid.standing(pick(Map.Bases).spawn))
	end
end

local lastPhase = "Waiting"

-- In the lobby: move to the next map, as Round.setMap is meant to be used.
local function onPhase()
	local phase = H.Round.phase()
	if phase == "Countdown" and lastPhase ~= "Countdown" then
		local map = Catalog[matches % #Catalog + 1] -- a new map for each match
		check(H.Round.setMap(map.Id), `could not switch to {map.Id}`)
		note(`map {map.Id}`)
		invariants()
	elseif phase == "Playing" then
		check(not H.Round.setMap("Nowhere"), "a map changed during a match")
	end
	lastPhase = phase
end

local function event()
	events += 1
	if #connected == 0 then
		join()
	end
	local phase = H.Round.phase()
	local roll = math.random(100)
	local player = pick(connected)
	slow = math.random(6) == 1
	if phase == "Waiting" or phase == "Countdown" then
		if roll <= 30 and #connected < 9 then
			join()
		elseif roll <= 38 then
			leave(player)
		elseif roll <= 46 then
			die(player)
		elseif roll <= 65 then
			act(player)
		else
			advance(math.random(10, 80) / 10)
		end
	elseif roll <= 8 and #connected < 9 then
		join() -- mid-match
	elseif roll <= 14 then
		leave(player)
	elseif roll <= 17 then
		-- Dies on the way out: the death lands just before, or just after, they go.
		if math.random(2) == 1 then
			die(player)
			leave(player)
		else
			leave(player)
			die(player)
		end
	elseif roll == 18 then
		note("everyone leaves")
		for _, each in table.clone(connected) do
			leave(each)
		end
	elseif roll <= 26 then
		die(player)
	elseif roll <= 30 then
		local team = pick(Config.Teams).Id
		if H.Round.teamOf(player) ~= team then
			note(`break {team} bed`)
			H.Round.breakBed(team, player)
		end
	elseif roll <= 33 then
		note("team wiped")
		local team = H.Round.teamOf(player)
		if team then
			H.Round.breakBed(team, player)
			for _, each in connected do
				if H.Round.teamOf(each) == team then
					die(each)
				end
			end
		end
	elseif roll <= 80 then
		act(player)
	else
		advance(math.random(1, 60) / 10)
	end
	advance(0.1)
	if math.random(3) == 1 then
		finishLoading()
		invariants()
	end
	onPhase()
end

local function allMapsPlayed()
	for _, map in Catalog do
		if not mapsPlayed[map.Id] then
			return false
		end
	end
	return true
end

math.randomseed(50)
for _ = 1, 4 do
	join()
end
local timedOut = false
while events < 250 or matches < #Catalog or not allMapsPlayed() do
	check(events < 6000, `only {matches} matches in {events} events`)
	event()
	-- Don't let one match run for ever.
	-- Once: running out the clock takes thousands of frames.
	if not timedOut and events >= 100 and H.Round.phase() == "Playing" then
		timedOut = true
		note("time runs out")
		slow = false
		finishLoading()
		-- In one long frame, which collapses the beds and ends the match.
		H.services.RunService.Heartbeat:Fire(Config.Match.HardEndAt)
		advance(0.1)
		onPhase()
	end
end

-- The named cases, whatever the dice did.
local function untilPhase(wanted)
	for _ = 1, 600 do
		if H.Round.phase() == wanted then
			return
		end
		advance(0.5)
		onPhase()
	end
	fail(`never reached {wanted}, stuck in {H.Round.phase()}`)
end
local function empty()
	slow = false
	finishLoading()
	for _, each in table.clone(connected) do
		leave(each)
	end
	advance(0.5)
end
empty()
untilPhase("Waiting")

-- The last player leaves in the countdown, then mid-match, then while the winner is shown.
for _, phase in { "Countdown", "Playing", "Ended" } do
	join()
	join()
	untilPhase(if phase == "Ended" then "Playing" else phase)
	if phase == "Ended" then
		leave(connected[1]) -- the other side wins
		advance(0.1)
	end
	empty()
	untilPhase("Waiting")
end

-- Leaving while the body for the new match is still loading.
join()
join()
untilPhase("Countdown")
slow = true
untilPhase("Playing")
check(#loading > 0, "nobody was loading")
leave(connected[1])
slow = false
finishLoading()
advance(1)
empty()
untilPhase("Waiting")

-- Old bodies are destroyed, so what was connected to them can be freed.
advance(1)
check(#retired > 50, "bodies were replaced")
for _, body in retired do
	expect(body:GetAttribute("Destroyed"), "a replaced body was never destroyed")
end
-- As are players who left.
for _, player in everyone do
	expect(player:GetAttribute("Destroyed"), `{player.Name} left but was never destroyed`)
end
check(folder("Bots") + folder("Ghosts") + folder("Blocks") + folder("Explosives") == 0, "left in the world")

print(`{events} events, {matches} matches, {#everyone} players, {#Catalog} maps`)
process.exit(0)
