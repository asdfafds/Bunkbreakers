-- Matchmaking: the pure queue rules, several lobby servers sharing one fake MemoryStore, a match server,
-- and the feature running on the real game.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send

local Queue = H.load(H.shared.Rules.Queue)
local Services = H.load(H.server.ServerServices)
local LobbyQueue = H.load(H.server.Matchmaking.LobbyQueue)
local MatchHost = H.load(H.server.Matchmaking.MatchHost)
local Config = H.Config

check(Config.Servers.Enabled == false, "match servers are off unless the owner turns them on")

local settings = {
	modes = Config.Modes,
	teams = 4,
	minPlayers = 2,
	smallAfter = 45,
	window = 100,
	widen = 8,
}

-- Pure rules -----------------------------------------------------------------------------------------------
local function group(key, players, over)
	local g = { key = key, players = players, kind = "casual", mode = "doubles", rating = 1000, joined = 0 }
	for name, value in over or {} do
		g[name] = value
	end
	return g
end
local function solos(count, over)
	local list = {}
	for i = 1, count do
		list[i] = group(`s{i}`, { i }, over)
	end
	return list
end
local function teamSizes(match)
	local size
	for _, mode in Config.Modes do
		if mode.Id == match.mode then
			size = mode.TeamSize
		end
	end
	local seating = Queue.seat(match.groups, size, 4)
	check(seating and seating.balanced, "a formed match is balanced")
	local sizes = {}
	for _, team in seating.teamOf do
		sizes[team] = (sizes[team] or 0) + 1
		check(sizes[team] <= size, "no team is over its size")
	end
	for _, g in match.groups do
		for _, id in g.players do
			check(seating.teamOf[id] == seating.teamOf[g.players[1]], "a party shares a team")
		end
	end
	return sizes
end

local made = Queue.form(solos(8), 1, settings)
check(#made == 1 and made[1].players == 8 and made[1].mode == "doubles", "a full match starts at once")
check(#Queue.form(solos(7), 44, settings) == 0, "a short match waits")
made = Queue.form(solos(7), 45, settings)
check(#made == 1 and made[1].players == 7, "then starts smaller")
check(#Queue.form(solos(1), 999, settings) == 0, "never alone")
check(#Queue.form({ group("p", { 1, 2 }) }, 999, settings) == 0, "a party needs someone to play against")
made = Queue.form({ group("p", { 1, 2, 3 }, { mode = "solos" }), group("q", { 4, 5, 6 }) }, 999, settings)
check(#made == 1 and made[1].mode == "trios", "a party too big for the vote gets a mode that holds it")
teamSizes(made[1])
made = Queue.form({ group("p", { 1, 2 }), group("q", { 3 }), group("r", { 4 }) }, 999, settings)
check(#made == 1 and made[1].players == 4, "a party and two singles")
teamSizes(made[1])

made = Queue.form({
	group("a", { 1 }, { kind = "ranked", rating = 1000 }),
	group("b", { 2 }, { kind = "ranked", rating = 1500 }),
}, 46, settings)
check(#made == 0, "ranked keeps ratings close")
made = Queue.form({
	group("a", { 1 }, { kind = "ranked", rating = 1000 }),
	group("b", { 2 }, { kind = "ranked", rating = 1500 }),
}, 60, settings)
check(#made == 1, "and widens with waiting")
local ranked = solos(12, { kind = "ranked", mode = "solos" })
for i, g in ranked do
	g.rating = if i % 3 == 0 then 1005 else 1000 + i * 40
end
ranked[1].rating = 1000
made = Queue.form(ranked, 1, settings)
for _, g in made[1].groups do
	check(g.rating <= 1108, "the closest ratings are taken first")
end
check(
	#Queue.form({ group("a", { 1 }, { kind = "ranked" }), group("b", { 2 }) }, 999, settings) == 0,
	"kinds do not mix"
)
made = Queue.form({ group("old", { 1 }), group("new", { 1 }, { joined = 5 }), group("c", { 2 }) }, 999, settings)
check(#made == 1 and made[1].players == 2, "a player listed twice counts once")

math.randomseed(7)
for round = 1, 300 do
	local groups, id = {}, 0
	for i = 1, math.random(1, 40) do
		local players = {}
		for _ = 1, if math.random() < 0.7 then 1 else math.random(2, 5) do
			id += 1
			table.insert(players, id)
		end
		groups[i] = group(`g{i}`, players, {
			kind = if math.random() < 0.5 then "casual" else "ranked",
			mode = Config.Modes[math.random(#Config.Modes)].Id,
			rating = math.random(800, 1200),
			joined = math.random(0, 100),
		})
	end
	local used = {}
	for _, match in Queue.form(groups, 100 + round % 3 * 50, settings) do
		teamSizes(match)
		for _, g in match.groups do
			check(g.kind == match.kind and not used[g.key], "each group is in one match of its kind")
			used[g.key] = true
		end
	end
end

-- Several lobby servers ------------------------------------------------------------------------------------
local now = 1000
local function clock()
	return now
end
local maps = { "Updraft", "Skyline" }

local function world()
	local store = Services.fakeStore()
	local w = { store = store, servers = {}, went = {} }
	function w.server(name)
		local backend, fake = Services.fake(store, clock, name)
		local s = { name = name, backend = backend, fake = fake, seen = 0, status = {}, here = {} }
		s.queue = LobbyQueue.new(backend, {
			settings = settings,
			maps = maps,
			notify = function(userId, status)
				s.status[userId] = status.status
			end,
		})
		function s.join(ids, kind, mode, rating)
			for _, id in ids do
				s.here[id] = true
			end
			return s.queue:join(ids, kind or "casual", mode or "doubles", nil, rating or 1000)
		end
		function s.leaveGame(id)
			s.here[id] = nil
			s.queue:playerLeft(id)
		end
		table.insert(w.servers, s)
		return s
	end
	-- One poll on every live server. Teleported players then leave their lobby.
	function w.run(seconds)
		for _ = 1, math.ceil(seconds / 3) do
			now += 3
			for _, s in w.servers do
				if not s.dead then
					s.queue:tick()
					while s.seen < #s.fake.teleports do
						s.seen += 1
						local trip = s.fake.teleports[s.seen]
						for _, id in trip.players do
							check(s.here[id], "only players still here are teleported")
							table.insert(w.went, { id = id, match = trip.reservedId, server = s })
							s.leaveGame(id)
						end
					end
				end
			end
		end
	end
	function w.record(id)
		local item = store.maps["matches"] and store.maps["matches"][id]
		return item and item.value
	end
	-- Everyone teleported was listed in a "go" match, and no queue session led to two of them.
	function w.verify()
		for _, trip in w.went do
			local record = w.record(trip.match)
			check(record and record.status == "go", "teleported only into a committed match")
			local listed = 0
			for _, g in record.groups do
				listed += if table.find(g.players, trip.id) then 1 else 0
			end
			check(listed == 1, "listed once in the match they went to")
		end
	end
	function w.times(id)
		local count = 0
		for _, trip in w.went do
			count += if trip.id == id then 1 else 0
		end
		return count
	end
	return w
end

-- Players spread over two servers meet in one match.
local w = world()
local a, b = w.server("A"), w.server("B")
for id = 1, 8 do
	local s = if id <= 4 then a else b
	check(s.join({ id }), "joins")
	check(s.status[id] == "queued", "told they are queued")
end
check(not a.join({ 1 }), "cannot queue twice")
check(not a.join({ 50 }, "sideways"), "made-up kind refused")
check(not a.join({ 51, 52, 53, 54, 55, 56 }), "party of six refused")
w.run(9)
check(#w.went == 8, `all eight left, got {#w.went}`)
for _, trip in w.went do
	check(trip.match == w.went[1].match, "into the same server")
end
local record = w.record(w.went[1].match)
check(record.mode == "doubles" and record.kind == "casual" and table.find(maps, record.map), "record is complete")
w.verify()
check(next(w.store.maps.tickets) == nil, "tickets are cleared away")

-- A party stays together, leaving takes the ticket away, and a short queue starts after the wait.
w = world()
a, b = w.server("A"), w.server("B")
a.join({ 1, 2 })
a.join({ 3 })
b.join({ 4 })
check(a.queue:leave(3), "leaves")
check(a.status[3] == "idle", "told")
check(not a.queue:leave(3), "leaving twice does nothing")
w.run(30)
check(#w.went == 0, "still waiting for a fuller match")
b.join({ 5 })
w.run(30)
check(#w.went == 4 and w.times(3) == 0, `four play without the one who left, got {#w.went}`)
w.verify()

-- Someone leaves the game while queued; their party keeps its place.
w = world()
a = w.server("A")
a.join({ 1, 2 })
a.join({ 3 })
w.run(3)
a.leaveGame(2)
w.run(60)
check(#w.went == 2 and w.times(2) == 0, "the rest still play")
w.verify()

-- The matchmaking server dies after claiming tickets, before deciding the match. Everyone else recovers.
for _, dies in { true, false } do
	w = world()
	a, b = w.server("A"), w.server("B")
	local broken = true
	local update = a.backend.update
	a.backend.update = function(map, key, fn, ttl)
		if broken and map == "matches" then
			return false, nil
		end
		return update(map, key, fn, ttl)
	end
	for id = 1, 4 do
		a.join({ id }, "casual", "solos")
	end
	a.queue:tick() -- A writes its tickets and takes the lead
	a.join({ 99 }, "ranked") -- keeps A busy
	b.join({ 5 }, "casual", "solos")
	now += 1
	b.queue:tick()
	a.join({ 100 }, "ranked")
	a.queue:tick()
	local claimed = 0
	for _, item in w.store.maps.tickets do
		claimed += if item.value.claim then 1 else 0
	end
	check(claimed >= 4 and #w.went == 0, "claimed, but not decided")
	if dies then
		a.dead = true
	end
	broken = false
	b.join({ 6 }, "casual", "solos")
	b.join({ 7 }, "casual", "solos")
	b.join({ 8 }, "casual", "solos")
	w.run(90)
	for id = 5, 8 do
		check(w.times(id) == 1, `player {id} on the surviving server got a match (matchmaker died: {dies})`)
	end
	if not dies then
		for id = 1, 4 do
			check(w.times(id) == 1, "and so did those on the matchmaker")
		end
	end
	w.verify()
end

-- A waiting server decided "cancelled" first: a late matchmaker cannot overrule it.
w = world()
a = w.server("A")
a.join({ 1 })
a.join({ 2 })
local guid = a.backend.guid
a.backend.guid = function()
	local id = guid()
	a.backend.update("matches", id, function()
		return { status = "cancelled" }
	end, 600)
	return id
end
w.run(60)
check(#w.went == 0 and a.queue:status(1).status ~= "idle", "no teleport into a cancelled match, still queued")
a.backend.guid = guid
w.run(9)
check(#w.went == 2, "the next attempt works")
w.verify()

-- The store goes down and comes back.
w = world()
a = w.server("A")
a.join({ 1 })
a.join({ 2 })
w.store.down = true
w.run(9)
check(not a.queue:healthy(), "notices the store is down")
a.queue:clear("down")
check(a.status[1] == "idle" and a.queue:status(1).status == "idle", "players are let go")
w.store.down = false
a.queue:probe()
check(a.queue:healthy(), "notices it came back")
w.run(6)
check(#w.went == 0 and next(w.store.maps.tickets or {}) == nil, "old tickets are gone")

-- Teleport failures: retried, and given up on with a message.
w = world()
a = w.server("A")
a.fake.teleportFails = 2
a.join({ 1 })
a.join({ 2 })
w.run(60)
check(#w.went == 2, "retried until it worked")
w = world()
a = w.server("A")
a.fake.teleportFails = 100
a.join({ 1 })
a.join({ 2 })
w.run(90)
check(#w.went == 0 and a.status[1] == "idle", "gave up and said so")
a.fake.teleportFails = 0
check(a.join({ 1 }), "and they can queue again")

w = world()
a = w.server("A")
a.join({ 1 })
a.join({ 2 })
for _ = 1, 35 do -- teleports are recorded but, as when Roblox fails them later, the players stay
	now += 3
	a.queue:tick()
end
local sends = #a.fake.teleports
check(a.queue:status(1).status == "idle", "a silent failure ends too")
a.join({ 3 })
a.join({ 4 })
for _ = 1, 18 do
	now += 3
	a.queue:tick()
end
a.fake.failTeleport(3, "Flooded")
check(a.queue:status(3).status == "joining", "still trying")
check(not a.join({ 3 }), "cannot queue while joining")
for _ = 1, 6 do
	now += 3
	a.queue:tick()
end
check(#a.fake.teleports == sends + 3, "retried the flooded one alone")
a.fake.failTeleport(4, "Unauthorized")
check(a.status[4] == "idle", "hopeless failures are not retried")

-- Many players, several servers, random failures and a server dying.
math.randomseed(11)
w = world()
for _, name in { "A", "B", "C", "D" } do
	w.server(name)
end
local nextId, sessions = 0, {}
for i = 1, 300 do
	for _ = 1, 3 do
		local s = w.servers[math.random(#w.servers)]
		if not s.dead then
			local players = {}
			for _ = 1, if math.random() < 0.75 then 1 else math.random(2, 4) do
				nextId += 1
				table.insert(players, nextId)
				sessions[nextId] = s
			end
			s.join(
				players,
				if math.random() < 0.6 then "casual" else "ranked",
				if math.random() < 0.7 then "doubles" else "squads",
				math.random(850, 1150)
			)
		end
	end
	if math.random() < 0.2 then
		local id = math.random(nextId)
		local s = sessions[id]
		if math.random() < 0.5 then
			s.queue:leave(id)
		elseif s.here[id] then
			s.leaveGame(id)
		end
	end
	if math.random() < 0.15 then
		w.store.failNext = math.random(1, 4)
	end
	if i == 150 then
		w.servers[1].dead = true
	end
	w.run(3)
end
w.store.failNext = 0
w.run(300)
w.verify()
local stranded = {}
for id = 1, nextId do
	check(w.times(id) <= 1, `player {id} was sent to two matches`)
	local s = sessions[id]
	if not s.dead and s.here[id] and s.queue:status(id).status ~= "idle" then
		table.insert(stranded, s.queue:status(id).status)
	end
end
-- Only someone who can't be matched (alone, or without anyone to play against) may still be waiting.
check(#stranded <= 8 and not table.find(stranded, "found") and not table.find(stranded, "joining"), "nobody stuck")
check(#w.went > nextId * 0.6, `most players got matches: {#w.went} of {nextId}`)

-- A match server ---------------------------------------------------------------------------------------------
local function match(record, reserved)
	local store = Services.fakeStore()
	local backend, fake = Services.fake(store, clock, "M", reserved or "m1")
	if record then
		backend.update("matches", "m1", function()
			return record
		end, 600)
	end
	local m = { store = store, fake = fake, present = {}, phase = "Waiting", held = false, seated = {}, said = {} }
	m.host = MatchHost.new(backend, {
		present = function()
			return table.clone(m.present)
		end,
		phase = function()
			return m.phase
		end,
		inMatch = function(id)
			return m.seated[id] == true
		end,
		setup = function(plan)
			m.plan = plan
		end,
		hold = function(held)
			m.held = held
			if not held then
				m.phase = "Countdown" -- as Round would
			end
		end,
		notify = function(id, text)
			m.said[id] = text
		end,
	}, Config.Modes, { "Red", "Blue", "Green", "Yellow" }, 60)
	function m.run(seconds)
		for _ = 1, math.ceil(seconds) do
			now += 1
			m.host:tick()
		end
	end
	function m.join(...)
		for _, id in { ... } do
			table.insert(m.present, id)
		end
	end
	function m.leave(id)
		table.remove(m.present, table.find(m.present, id))
		m.host:playerLeft(id)
	end
	function m.sentHome(id)
		for _, trip in fake.teleports do
			if trip.reservedId == nil and table.find(trip.players, id) then
				return true
			end
		end
		return false
	end
	return m
end
local function go(groups)
	local list = {}
	for i, players in groups do
		list[i] = { players = players, rating = 1000 }
	end
	return { status = "go", kind = "casual", mode = "doubles", map = "Skyline", groups = list }
end

local m = match(go({ { 1, 2 }, { 3 }, { 4 } }))
check(m.held, "nothing starts by itself")
m.join(1, 2, 77)
m.run(2)
check(m.plan.map == "Skyline" and m.plan.mode == "doubles", "reads what it is for")
check(m.sentHome(77) and not m.sentHome(1), "the uninvited are sent back")
check(m.held, "waits for the rest")
m.leave(77)
m.join(3, 4)
m.run(2)
check(not m.held, "everyone is here, so it starts")
local teams, mode = m.host:plan()
check(mode == "doubles" and teams[1] == teams[2] and teams[3] == teams[4] and teams[1] ~= teams[3], "teams")
m.phase = "Playing"
m.seated = { [1] = true, [2] = true, [3] = true, [4] = true }
m.run(2)
check(m.held and m.store.maps.matches.m1.value.status == "done", "one match only, and it is marked played")
m.join(88)
m.run(2)
check(m.sentHome(88) and not m.sentHome(1), "late arrivals go back, players stay")
m.phase = "Ended"
m.run(2)
check(not m.sentHome(1), "the winner screen is shown")
m.phase = "Waiting"
m.run(2)
check(m.sentHome(1) and m.sentHome(4), "then everyone goes home")
m.run(200)
check(table.find(m.fake.kicked, 1) and table.find(m.fake.kicked, 4), "anyone who cannot be moved is asked to rejoin")

m = match(go({ { 1 }, { 2 }, { 3 } }))
m.join(1, 2)
m.run(30)
check(m.held, "still waiting for the third")
m.run(40)
check(not m.held, "starts without a missing player")
m.leave(2)
m.run(10)
check(m.sentHome(1), "the other side left before the start, so home")

m = match(go({ { 1, 2 }, { 3 } }))
m.join(1, 2)
m.run(70)
check(m.sentHome(1) and m.sentHome(2), "nobody to play against")

m = match(nil)
m.join(1)
m.run(15)
check(not m.sentHome(1), "gives the record a while")
m.run(10)
check(m.sentHome(1), "no record, so home")

m = match({ status = "done" })
m.join(1)
m.run(3)
check(m.sentHome(1), "a played match is not played again")

m = match(go({ { 1 }, { 2 } }))
m.store.down = true
m.join(1)
m.run(25)
check(m.sentHome(1), "store down, so home")

m = match(go({ { 1 }, { 2 } }))
m.run(120)
check(#m.fake.teleports == 0 and #m.fake.kicked == 0, "an empty server does nothing")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
