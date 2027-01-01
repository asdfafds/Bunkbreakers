-- Saving progress: two simulated servers share one fake data store that can fail, throttle and run slowly.
-- Nothing earned may be lost or counted twice, and a save that can't be read is never written over.
local process = require("@lune/process")
local Profile = require("../../src/shared/Rules/Profile")
local Saves = require("../../src/server/Saves")

local function check(condition, label)
	if not condition then
		error(label, 2)
	end
end

-- Validation ----------------------------------------------------------
do
	local data = Profile.load({
		version = 1,
		stars = -5,
		rating = 0 / 0,
		ranked = math.huge,
		kits = { a = true, b = "yes", [3] = true, c = false },
		kit = 7,
		cosmetics = "nonsense",
		wearing = { hat = "cap", bad = 3 },
		stats = { wins = 2.9, kills = -1, extra = 4, worse = "x" },
		later = { n = 1, bad = 0 / 0 },
		junk = function() end,
	})
	check(data.stars == 0 and data.rating == 1000 and data.ranked == 0, "bad numbers start again")
	check(data.kits.a and not data.kits.b and not data.kits[3] and not data.kits.c, "only real unlocks stay")
	check(data.kit == nil and next(data.cosmetics) == nil, "wrong types are dropped")
	check(data.wearing.hat == "cap" and not data.wearing.bad, "wearing is text")
	check(data.stats.wins == 2 and data.stats.kills == 0 and data.stats.extra == 4, "stats are whole and positive")
	check(data.later.n == 1 and data.later.bad == nil and data.junk == nil, "unknown fields are kept only if storable")
	check(Profile.load({ stars = 3 }).stars == 3, "a save without a version is migrated")
	check(Profile.load({ stars = 3 }).version == Profile.Version, "to the current one")
	for _, raw in { "text", 4, { version = "1" }, { version = 0 / 0 }, { version = -1 } } do
		check(select(2, Profile.load(raw)) == "damaged", "unreadable saves are refused")
	end
	check(select(2, Profile.load({ version = Profile.Version + 1 })) == "newer", "newer saves are refused")
end

-- A world with its own clock ------------------------------------------
local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, entry in value do
		result[copy(key)] = copy(entry)
	end
	return result
end

local function newWorld()
	local world = { time = 1000, values = {}, writes = 0, sleeping = {}, servers = {} }

	local function resume(co)
		local ok, message = coroutine.resume(co)
		if not ok then
			error(`{message}\n{debug.traceback(co)}`)
		end
	end

	function world.server(name)
		local server = { name = name, latency = 0, down = false, failAfter = 0, budget = 100, data = {}, events = {} }
		local function spawn(fn)
			resume(coroutine.create(fn))
		end
		local function wait(seconds)
			if not server.dead then
				table.insert(world.sleeping, { at = world.time + seconds, co = coroutine.running(), server = server })
			end
			coroutine.yield()
		end
		local made = 0
		server.manager = Saves.new({
			update = function(userId, transform)
				if server.latency > 0 then
					wait(server.latency)
				end
				if server.down then
					error("the store is down")
				end
				local value = transform(copy(world.values[userId]))
				if value ~= nil then
					world.values[userId] = copy(value)
					world.writes += 1
					if server.failAfter > 0 then
						server.failAfter -= 1
						error("written, but the reply was lost")
					end
				end
			end,
			budget = function()
				return server.budget
			end,
			now = function()
				return math.floor(world.time)
			end,
			clock = function()
				return world.time
			end,
			wait = wait,
			spawn = spawn,
			newId = function()
				made += 1
				return `{name}:{made}`
			end,
			profile = Profile,
			log = function() end,
		})
		function server.join(userId)
			server.manager.open(userId, {
				loaded = function(data)
					server.data[userId] = data
				end,
				waiting = function(reason)
					table.insert(server.events, reason)
				end,
				refused = function(reason)
					table.insert(server.events, reason)
				end,
				lost = function()
					server.data[userId] = nil
					table.insert(server.events, "lost")
				end,
			})
		end
		function server.leave(userId)
			server.data[userId] = nil
			server.manager.close(userId)
		end
		function server.earn(userId, stars)
			local data = server.data[userId]
			if not data then
				return 0
			end
			data.stars += stars
			server.manager.touch(userId)
			return stars
		end
		function server.shutdown(limit)
			local done = false
			spawn(function()
				server.manager.shutdown(limit)
				done = true
			end)
			return function()
				return done
			end
		end
		table.insert(world.servers, server)
		return server
	end

	function world.run(seconds)
		local untilTime = world.time + seconds
		while world.time < untilTime do
			world.time += 0.5
			local due = {}
			for i = #world.sleeping, 1, -1 do
				local sleeper = world.sleeping[i]
				if sleeper.at <= world.time then
					table.remove(world.sleeping, i)
					table.insert(due, sleeper)
				end
			end
			for _, sleeper in due do
				if not sleeper.server.dead then
					resume(sleeper.co)
				end
			end
			if world.time % 1 == 0 then
				for _, server in world.servers do
					if not server.dead then
						server.manager.tick()
					end
				end
			end
		end
	end

	function world.stars(userId)
		local value = world.values[userId]
		return value and value.data.stars
	end
	function world.locked(userId)
		local value = world.values[userId]
		return value ~= nil and value.lock ~= nil
	end
	return world
end

-- The ordinary life of a save
do
	local world = newWorld()
	local a = world.server("A")
	a.join(1)
	check(a.data[1] and world.locked(1), "a new player loads at once and is locked to this server")
	local writes = world.writes
	world.run(60)
	check(world.writes == writes, "nothing changed and the lock is fresh, so nothing is written")
	world.run(40)
	check(world.writes == writes + 1, "the lock is refreshed")
	a.earn(1, 5)
	world.run(70)
	check(world.stars(1) == 5 and world.locked(1), "progress is autosaved")
	a.earn(1, 2)
	a.leave(1)
	check(world.stars(1) == 7 and not world.locked(1), "leaving saves and releases")
end

-- Teleporting: the second server waits for the first, even with a slow store
for _, latency in { 0, 4 } do
	local world = newWorld()
	local a, b = world.server("A"), world.server("B")
	a.latency, b.latency = latency, latency
	a.join(1)
	world.run(10)
	a.earn(1, 9)
	b.join(1)
	world.run(30)
	check(b.data[1] == nil and table.find(b.events, "locked"), "the second server waits and says so")
	a.earn(1, 1)
	a.leave(1)
	world.run(25)
	check(b.data[1] and b.data[1].stars == 10, "then gets everything")
	b.earn(1, 1)
	b.leave(1)
	world.run(10)
	check(world.stars(1) == 11 and not world.locked(1), "once each")
end

-- A server that died is taken over, but not before its lock is stale
do
	local world = newWorld()
	local a, b = world.server("A"), world.server("B")
	a.join(1)
	a.earn(1, 3)
	world.run(70)
	a.dead = true
	b.join(1)
	world.run(Saves.Stale - 100)
	check(b.data[1] == nil, "a fresh lock is respected")
	world.run(110)
	check(b.data[1] and b.data[1].stars == 3, "a stale one is taken over with the last save")
end

-- A server cut off from the store must not write over the server that took over
do
	local world = newWorld()
	local a, b = world.server("A"), world.server("B")
	a.join(1)
	a.earn(1, 3)
	world.run(70)
	a.down = true
	a.earn(1, 100)
	b.join(1)
	world.run(Saves.Stale + 20)
	b.earn(1, 1)
	world.run(70)
	a.down = false
	world.run(70)
	check(world.stars(1) == 4, "the old server's late save is cancelled")
	check(table.find(a.events, "lost") and a.data[1] == nil, "and it stops using the data")
	a.leave(1)
	check(world.stars(1) == 4 and world.locked(1), "leaving it changes nothing")
end

-- Loading fails: the real save is never touched, and loads when the store comes back
do
	local world = newWorld()
	world.values[1] = { data = { version = 1, stars = 50 } }
	local a = world.server("A")
	a.down = true
	a.join(1)
	world.run(30)
	check(a.data[1] == nil and table.find(a.events, "failing") and world.writes == 0, "no data and no writes")
	a.down = false
	world.run(35)
	check(a.data[1] and a.data[1].stars == 50, "loads later")

	a.down = true
	a.join(2)
	a.leave(2)
	world.run(40)
	a.down = false
	check(world.values[2] == nil, "giving up writes nothing")
end

-- Unreadable and newer saves stay exactly as they are
for reason, data in { damaged = "garbage", newer = { version = 99, stars = 8 } } do
	local world = newWorld()
	world.values[1] = { data = data }
	local a = world.server("A")
	a.join(1)
	world.run(200)
	a.leave(1)
	check(a.data[1] == nil and table.find(a.events, reason), reason)
	check(world.writes == 0, `a {reason} save is never written`)
	a.join(1)
	check(#a.events == 2, "asked again on the next visit")
end

-- Leaving while loading, and a lock whose reply was lost
do
	local world = newWorld()
	local a, b = world.server("A"), world.server("B")
	a.latency = 5
	a.join(1)
	a.leave(1)
	world.run(15)
	check(a.data[1] == nil and not world.locked(1), "a load that finishes after leaving lets go")

	a.latency, a.failAfter = 0, 1
	a.join(2)
	a.leave(2)
	world.run(5)
	b.join(2)
	check(b.data[2] and world.locked(2), "no lock is left behind")
end

-- Writes that happened although they reported an error
do
	local world = newWorld()
	local a = world.server("A")
	a.join(1)
	a.earn(1, 4)
	a.failAfter = 1
	world.run(80)
	check(world.stars(1) == 4 and a.data[1], "an autosave is simply repeated")
	a.earn(1, 1)
	a.failAfter = 1
	a.leave(1)
	world.run(20)
	check(world.stars(1) == 5 and not world.locked(1) and #a.events == 0, "so is a release")
end

-- Back after a release that went through but reported an error
do
	local world = newWorld()
	local a = world.server("A")
	a.join(1)
	a.earn(1, 2)
	a.failAfter = 1
	a.leave(1)
	check(not world.locked(1), "released in fact")
	a.join(1)
	world.run(2)
	a.earn(1, 3)
	world.run(100)
	check(world.stars(1) == 5 and world.locked(1) and #a.events == 0, "the session carries on")
end

-- A release that failed on the reply, another server, then back again: the old copy must not be used
do
	local world = newWorld()
	local a, b = world.server("A"), world.server("B")
	a.join(1)
	a.earn(1, 2)
	a.failAfter = 1
	a.leave(1)
	a.down = true
	b.join(1)
	b.earn(1, 5)
	b.leave(1)
	a.join(1)
	check(a.data[1] == nil, "the old copy is not used")
	a.down = false
	world.run(40)
	check(a.data[1] and a.data[1].stars == 7 and #a.events <= 1, "the newer save is loaded")
end

-- Rejoining the same server quickly
do
	local world = newWorld()
	local a = world.server("A")
	a.join(1)
	a.earn(1, 2)
	a.down = true
	a.leave(1)
	world.run(10)
	a.join(1)
	check(a.data[1] == nil, "not handed back until the store confirms it is still ours")
	a.down = false
	world.run(35)
	check(a.data[1] and a.data[1].stars == 2, "unsaved progress is still there")
	world.run(70)
	a.earn(1, 1)
	a.latency = 5
	a.leave(1)
	world.run(1)
	a.join(1)
	check(a.data[1] == nil, "a release in flight is waited for")
	world.run(15)
	check(a.data[1] and a.data[1].stars == 3 and world.locked(1), "then loaded again")
	a.latency = 0
	a.earn(1, 1)
	a.leave(1)
	world.run(5)
	check(world.stars(1) == 4 and not world.locked(1), "and saved")
end

-- No budget: autosaves wait, nothing is lost
do
	local world = newWorld()
	local a = world.server("A")
	a.join(1)
	a.earn(1, 6)
	a.budget = 0
	local writes = world.writes
	world.run(120)
	check(world.writes == writes, "autosaves wait for budget")
	a.budget = 100
	world.run(2)
	check(world.stars(1) == 6, "and happen when it returns")
end

-- Shutdown, with players loaded, loading and waiting
do
	local world = newWorld()
	local a, b = world.server("A"), world.server("B")
	b.join(3)
	a.join(1)
	a.earn(1, 7)
	a.join(3)
	a.latency = 2
	a.join(2)
	local done = a.shutdown(25)
	world.run(10)
	check(done(), "shutdown finishes in time")
	check(world.stars(1) == 7 and not world.locked(1) and not world.locked(2), "everyone saved and released")
	check(world.values[3].lock.session == "B:1", "another server's lock is left alone")
	a.join(4)
	check(world.values[4] == nil, "nothing loads during shutdown")

	local c = world.server("C")
	c.join(5)
	c.down = true
	local gaveUp = c.shutdown(25)
	world.run(24)
	check(not gaveUp(), "keeps trying")
	world.run(3)
	check(gaveUp(), "but stops at the limit")
end

-- Random comings and goings between two flaky servers: every star is counted exactly once
for seed = 1, 300 do
	math.randomseed(seed)
	local world = newWorld()
	local servers = { world.server("A"), world.server("B") }
	local earned, where = 0, nil
	for _ = 1, 150 do
		local roll, server = math.random(1, 10), servers[math.random(1, 2)]
		if roll <= 3 then
			if where then
				earned += where.earn(1, math.random(1, 5))
			end
		elseif roll == 4 then
			if where then
				where.leave(1)
			end
			where = server
			server.join(1)
		elseif roll == 5 then
			if where then
				where.leave(1)
				where = nil
			end
		elseif roll == 6 then
			server.down = math.random() < 0.4
		elseif roll == 7 then
			server.latency = math.random(0, 3)
		elseif roll == 8 then
			server.failAfter = math.random(0, 2)
		end
		world.run(math.random(1, 6))
		-- Outages stay shorter than the stale time, so no server is ever taken for dead.
		if math.random() < 0.1 then
			servers[1].down, servers[2].down = false, false
		end
		check((world.stars(1) or 0) <= earned, `seed {seed}: something was counted twice`)
	end
	for _, server in servers do
		server.down, server.latency, server.failAfter = false, 0, 0
	end
	if where then
		where.leave(1)
	end
	world.run(120)
	check((world.stars(1) or 0) == earned, `seed {seed}: saved {world.stars(1)} of {earned}`)
	check(not world.locked(1), `seed {seed}: still locked`)
end

-- The real server scripts, with a data store that fails ----------------
do
	local H = require("../harness")
	local values, down = {}, true
	H.methods.GameId = 1
	H.methods.JobId = "job"
	H.methods.UpdateAsync = function(_, key, transform)
		if down then
			error("the store is down")
		end
		local value, userIds = transform(copy(values[key]), nil)
		if value ~= nil then
			check(userIds and `Player_{userIds[1]}` == key, "the UserId is in the key and listed on it")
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

	local player = H.join(1)
	H.step(20)
	check(Profiles.get(player) == nil and not Profiles.update(player, function() end), "no profile while it fails")
	local function told()
		local count = 0
		for _, message in H.sent do
			if message.name == "Notice" and message.to == player and message.args[1]:find("progress") then
				count += 1
			end
		end
		return count
	end
	check(told() == 1, "the player is told once")
	H.send(player, "Ready")
	check(told() == 2, "and again when their screen is ready")
	local other = H.join(2) -- two are needed outside Studio
	H.step(20)
	check(H.Round.phase() == "Playing" and Profiles.get(other) == nil, "a match still starts without a profile")

	down = false
	H.step(40)
	check(Profiles.get(player) ~= nil, "it loads once the store is back")
	Profiles.update(player, function(data)
		data.stars += 3
	end)
	check(not Profiles.struggling(player), "nothing has gone wrong with it")
	down = true
	H.step(require("../../src/server/Saves").Refresh + 5)
	check(Profiles.struggling(player), "the summary can say that it isn't stored yet")
	down = false
	H.step(60)
	check(not Profiles.struggling(player), "and that it is again")
	H.leave(player)
	H.step(2)
	check(values.Player_1.data.stars == 3 and values.Player_1.lock == nil, "saved on leaving")
	check(#H.warnings > 0 and H.warnings[1]:find("store is down"), "failures are logged")
	for _, warning in H.warnings do
		check(warning:find("store is down"), warning)
	end
end

process.exit(0)
