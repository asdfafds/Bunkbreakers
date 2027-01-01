--!strict
-- A small session-locked store for player saves. It knows nothing about Roblox: the backend, clock and scheduler
-- are passed in, so tests can run two "servers" against one fake data store.
--
-- The stored value is { data, lock = { session, time }?, released = session? }. A server may write only while the
-- lock names its own session, so two servers can never both write one save.

local Saves = {}

Saves.Autosave = 60 -- seconds between writes while something has changed
Saves.Refresh = 90 -- seconds between writes that only keep the lock fresh
Saves.Stale = 240 -- a lock this old belongs to a server that is gone
Saves.FailuresBeforeNotice = 3

export type Env = {
	-- Must behave like UpdateAsync: may yield or error, and a nil result from `transform` writes nothing.
	update: (userId: number, transform: (old: any) -> any) -> (),
	budget: () -> number, -- requests the backend will accept right now
	now: () -> number, -- seconds, comparable between servers; for lock stamps
	clock: () -> number, -- seconds, for this server's own timing
	wait: (seconds: number) -> (),
	spawn: (fn: () -> ()) -> (),
	newId: () -> string,
	profile: any, -- Rules/Profile
	log: (message: string) -> (),
}

export type Callbacks = {
	loaded: (data: any) -> (),
	-- "locked" (another server still has it) or "failing" (the store can't be read). Still trying.
	waiting: (reason: string) -> (),
	refused: (reason: string) -> (), -- "damaged" or "newer": never written, not tried again
	lost: () -> (), -- another server took the save; nothing more is written from here
}

type Session = {
	userId: number,
	id: string,
	callbacks: Callbacks,
	rejoin: Callbacks?,
	data: any,
	leaving: boolean,
	releasing: boolean, -- a write that gives up the lock is in flight
	busy: boolean,
	unsure: boolean, -- back after a failed release: the store must confirm the data is still ours
	dead: boolean,
	changes: number,
	saved: number,
	wroteAt: number,
	retryAt: number,
	failures: number,
}

local function backoff(failures: number, longest: number): number
	return math.min(2 ^ (failures - 1), longest)
end

function Saves.new(env: Env)
	local sessions: { [number]: Session } = {}
	local closing = false
	local manager = {}
	local open: (userId: number, callbacks: Callbacks) -> ()

	local function finish(s: Session)
		s.dead = true
		if sessions[s.userId] == s then
			sessions[s.userId] = nil
		end
		if s.rejoin and not closing then
			open(s.userId, s.rejoin)
		end
	end

	-- Sleeps in short steps so that leaving, rejoining or shutting down is noticed at once.
	local function sleep(s: Session, seconds: number)
		local leaving, wasClosing = s.leaving, closing
		local untilTime = env.clock() + if closing then math.min(seconds, 1) else seconds
		while env.clock() < untilTime and s.leaving == leaving and closing == wasClosing do
			env.wait(math.min(1, untilTime - env.clock()))
		end
	end

	-- One write of a loaded save: "ok", "lost" or "error".
	local function write(s: Session, release: boolean): string
		local snapshot = table.clone(s.data)
		snapshot.version = env.profile.Version
		snapshot = env.profile.load(snapshot)
		local changes, result = s.changes, "lost"
		local ok, message = pcall(env.update, s.userId, function(old: any): any
			local lock = type(old) == "table" and old.lock
			-- `released` still naming us means an earlier release went through although it reported an error,
			-- and no server has loaded the save since. It is still ours to write, e.g. after a quick rejoin.
			local ours = if type(lock) == "table"
				then lock.session == s.id
				else type(old) == "table" and old.released == s.id
			if not ours then
				result = "lost"
				return nil
			end
			result = "ok"
			return {
				data = snapshot,
				lock = if release then nil else { session = s.id, time = env.now() },
				released = if release then s.id else nil,
			}
		end)
		if not ok then
			env.log(`Saving {s.userId} failed: {message}`)
			return "error"
		end
		if result == "ok" then
			s.saved, s.wroteAt = changes, env.clock()
		end
		return result
	end

	local function due(s: Session): boolean
		local now = env.clock()
		local age = now - s.wroteAt
		return now >= s.retryAt and (age >= Saves.Refresh or (s.changes ~= s.saved and age >= Saves.Autosave))
	end

	-- The only place a loaded save is written, one write at a time.
	local function flush(s: Session)
		if s.busy or s.dead or s.data == nil then
			return
		end
		s.busy = true
		while not s.dead do
			local release = s.leaving
			if not release and not s.unsure and not due(s) then
				break
			end
			s.releasing = release
			local result = write(s, release)
			s.releasing = false
			if result == "ok" then
				s.failures = 0
				if release then
					finish(s)
				elseif s.unsure and not s.leaving then
					s.unsure = false
					s.callbacks.loaded(s.data)
				end
			elseif result == "lost" then
				local callbacks = s.callbacks
				local present = not s.leaving
				s.data = nil
				if present and s.unsure then
					-- The release had gone through and another server has had the save since: load it afresh.
					s.rejoin = s.callbacks
					finish(s)
				elseif present then
					s.dead = true
					callbacks.lost()
				else
					finish(s)
				end
			else
				s.failures += 1
				if release or s.unsure then
					if s.unsure and not release and s.failures >= Saves.FailuresBeforeNotice then
						s.callbacks.waiting("failing")
					end
					sleep(s, backoff(s.failures, 30))
				else
					s.retryAt = env.clock() + backoff(s.failures, 30)
					-- A rejoin during a failed release carries on as a normal session.
					if not s.leaving then
						break
					end
				end
			end
		end
		s.busy = false
	end

	-- Takes our lock off a save we never finished loading, in case a failed request had in fact set it.
	local function abandon(s: Session): boolean
		s.releasing = true
		local ok, message = pcall(env.update, s.userId, function(old: any): any
			if type(old) ~= "table" or type(old.lock) ~= "table" or old.lock.session ~= s.id then
				return nil
			end
			return { data = old.data, released = s.id }
		end)
		s.releasing = false
		if not ok then
			env.log(`Releasing {s.userId} failed: {message}`)
		end
		return ok
	end

	local function acquire(s: Session): (string, any)
		local result, data = "locked", nil
		env.update(s.userId, function(old: any): any
			local now = env.now()
			if old == nil then
				data = env.profile.new()
				result = "ok"
				return { data = env.profile.new(), lock = { session = s.id, time = now } }
			end
			local loaded, why = env.profile.load(if type(old) == "table" then old.data else nil)
			if not loaded then
				result, data = why, nil
				return nil
			end
			local lock = old.lock
			if
				type(lock) == "table"
				and lock.session ~= s.id
				and type(lock.time) == "number"
				and math.abs(now - lock.time) < Saves.Stale
			then
				result = "locked"
				return nil
			end
			result, data = "ok", loaded
			-- The stored data stays as it was until there is a real save to replace it.
			return { data = old.data, lock = { session = s.id, time = now } }
		end)
		return result, data
	end

	local function load(s: Session)
		local errors, locked, started, told = 0, 0, env.clock(), {}
		local function tell(reason: string)
			if told[reason] ~= s.callbacks then
				told[reason] = s.callbacks
				s.callbacks.waiting(reason)
			end
		end
		while true do
			if s.leaving then
				-- After a failed request we may hold the lock without knowing it.
				if errors == 0 or abandon(s) then
					break
				end
				errors += 1
				sleep(s, backoff(errors, 30))
				continue
			end
			if env.budget() < 1 then
				sleep(s, 2)
				continue
			end
			local ok, result, data = pcall(acquire, s)
			if not ok then
				errors += 1
				env.log(`Loading {s.userId} failed: {result}`)
				if errors >= Saves.FailuresBeforeNotice then
					tell("failing")
				end
				sleep(s, backoff(errors, 30))
			elseif result == "locked" then
				locked += 1
				if env.clock() - started >= 10 then
					tell("locked")
				end
				sleep(s, backoff(locked, 8))
			elseif result == "ok" then
				s.data, s.wroteAt = data, env.clock()
				if s.leaving then
					flush(s)
				else
					s.callbacks.loaded(s.data)
				end
				return
			elseif s.leaving then
				break
			else
				s.dead = true
				s.callbacks.refused(result)
				return
			end
		end
		finish(s)
	end

	function open(userId: number, callbacks: Callbacks)
		if closing then
			return
		end
		local old = sessions[userId]
		if old then
			if old.releasing or old.dead then
				old.rejoin = callbacks
				if old.dead and not old.busy then
					finish(old)
				end
				return
			end
			-- Back before we let go: keep the same session, so nothing unsaved is lost.
			old.callbacks, old.leaving = callbacks, false
			if old.data == nil then
				return
			elseif old.failures > 0 or old.unsure then
				old.unsure = true
				env.spawn(function()
					flush(old)
				end)
			else
				callbacks.loaded(old.data)
			end
			return
		end
		local s: Session = {
			userId = userId,
			id = env.newId(),
			callbacks = callbacks,
			rejoin = nil,
			data = nil,
			leaving = false,
			releasing = false,
			busy = false,
			unsure = false,
			dead = false,
			changes = 0,
			saved = 0,
			wroteAt = 0,
			retryAt = 0,
			failures = 0,
		}
		sessions[userId] = s
		env.spawn(function()
			load(s)
		end)
	end
	manager.open = open

	-- The player left: save and let the lock go, retrying for as long as this server lives.
	function manager.close(userId: number)
		local s = sessions[userId]
		if not s then
			return
		end
		s.leaving, s.rejoin = true, nil
		if s.dead then
			finish(s)
		elseif s.data ~= nil then
			env.spawn(function()
				flush(s)
			end)
		end
	end

	-- Whether the last try to write this player's save failed, so that changes are only held here for now.
	function manager.struggling(userId: number): boolean
		local s = sessions[userId]
		return s ~= nil and s.failures > 0
	end

	function manager.touch(userId: number)
		local s = sessions[userId]
		if s then
			s.changes += 1
		end
	end

	-- Call about once a second.
	function manager.tick()
		for _, s in table.clone(sessions) do
			-- With no budget, autosaves wait; saves of players who left are queued by the backend.
			if not s.busy and s.data ~= nil and (s.leaving or s.unsure or (due(s) and env.budget() >= 1)) then
				env.spawn(function()
					flush(s)
				end)
			end
		end
	end

	-- Saves and releases everyone, for at most `limit` seconds.
	function manager.shutdown(limit: number)
		closing = true
		for userId in table.clone(sessions) do
			manager.close(userId)
		end
		local untilTime = env.clock() + limit
		while next(sessions) ~= nil and env.clock() < untilTime do
			env.wait(0.1)
		end
	end

	return manager
end

return Saves
