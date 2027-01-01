--!strict
-- The top-players boards. It knows nothing about Roblox: the store, names, clock and scheduler are passed in,
-- so a test can be the data store. Every call that can yield runs on its own thread, so a store that is down
-- or slow only leaves the boards out of date.

local Leaderboards = {}

Leaderboards.Boards = { "ranked", "wins" }
Leaderboards.Size = 20
Leaderboards.RankedMatches = 10 -- ranked matches needed to appear on the ranked board
Leaderboards.WriteEvery = 180 -- seconds between writes of one player's score
Leaderboards.ReadEvery = 60
Leaderboards.LeaveTries = 3
Leaderboards.Unknown = "Player" -- shown until (or unless) a display name is found

local NAMES_KEPT = 500

export type Entry = { userId: number, score: number }
export type Row = { userId: number, score: number, name: string }

export type Env = {
	write: (board: string, userId: number, score: number) -> (), -- may yield or error
	read: (board: string, count: number) -> { Entry }, -- best first; may yield or error
	names: (userIds: { number }) -> { [number]: string }, -- may yield or error, and may leave some out
	budget: (kind: "read" | "write") -> number,
	clock: () -> number,
	spawn: (fn: () -> ()) -> (),
	changed: (board: string) -> (), -- `rows` has something new
	log: (message: string) -> (),
}

type Player = {
	scores: { [string]: number }, -- as they are now
	written: { [string]: number }, -- as the store last had them from us, or as they were when first seen
	wroteAt: { [string]: number },
	busy: { [string]: boolean },
	failures: number,
	leaving: boolean,
}

local function whole(value: any): number?
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return nil
	end
	return math.floor(value)
end

-- What this save puts on each board; a board it doesn't belong on is left out.
function Leaderboards.scores(data: any): { [string]: number }
	local result: { [string]: number } = {}
	local wins = whole(data.stats and data.stats.wins)
	if wins and wins > 0 then
		result.wins = wins
	end
	local matches = whole(data.ranked)
	if matches and matches >= Leaderboards.RankedMatches then
		result.ranked = whole(data.rating)
	end
	return result
end

function Leaderboards.new(env: Env)
	local players: { [number]: Player } = {}
	local rows: { [string]: { Row } } = {}
	local readAt: { [string]: number } = {}
	local reading: { [string]: boolean } = {}
	local names: { [number]: string } = {}
	local named = 0
	local asking = false
	local closing = false
	local manager = {}

	local function remember(userId: number, name: string)
		if not names[userId] then
			if named >= NAMES_KEPT then
				table.clear(names)
				named = 0
			end
			named += 1
		end
		names[userId] = name
	end

	local function dirty(p: Player, board: string): boolean
		return p.scores[board] ~= nil and p.scores[board] ~= p.written[board]
	end

	local function forgetIfDone(userId: number, p: Player)
		if not p.leaving or players[userId] ~= p then
			return
		end
		for _, board in Leaderboards.Boards do
			if p.busy[board] or (dirty(p, board) and p.failures < Leaderboards.LeaveTries) then
				return
			end
		end
		players[userId] = nil
	end

	local function write(userId: number, p: Player, board: string)
		local score = p.scores[board]
		p.busy[board] = true
		p.wroteAt[board] = env.clock()
		env.spawn(function()
			local ok, message = pcall(env.write, board, userId, score)
			p.busy[board] = false
			if ok then
				p.written[board], p.failures = score, 0
			else
				p.failures += 1
				env.log(`Writing the {board} board failed: {message}`)
			end
			forgetIfDone(userId, p)
		end)
	end

	local function flush(userId: number, p: Player)
		for _, board in Leaderboards.Boards do
			if not dirty(p, board) or p.busy[board] then
				continue
			end
			local since = env.clock() - (p.wroteAt[board] or -math.huge)
			-- Someone leaving is written at once; after a failure they wait like anyone else, but less.
			local wait = if not p.leaving
				then Leaderboards.WriteEvery
				elseif p.failures > 0 then Leaderboards.ReadEvery
				else 0
			if closing or (since >= wait and env.budget("write") >= 1) then
				write(userId, p, board)
			end
		end
		forgetIfDone(userId, p)
	end

	local function lookUp()
		if asking then
			return
		end
		local missing, seen = {}, {}
		for _, list in rows do
			for _, row in list do
				if not names[row.userId] and not seen[row.userId] then
					seen[row.userId] = true
					table.insert(missing, row.userId)
				end
			end
		end
		if #missing == 0 then
			return
		end
		asking = true
		env.spawn(function()
			local ok, found = pcall(env.names, missing)
			asking = false
			if not ok then
				env.log(`Looking up names failed: {found}`)
				return
			end
			for userId, name in found do
				remember(userId, name)
			end
			for board, list in rows do
				for _, row in list do
					row.name = names[row.userId] or Leaderboards.Unknown
				end
				env.changed(board)
			end
		end)
	end

	local function read(board: string)
		reading[board] = true
		readAt[board] = env.clock()
		env.spawn(function()
			local ok, entries = pcall(env.read, board, Leaderboards.Size)
			reading[board] = false
			if not ok then
				env.log(`Reading the {board} board failed: {entries}`)
				return
			end
			local list: { Row } = {}
			for _, entry in entries do
				local score = whole(entry.score)
				if score and entry.userId and #list < Leaderboards.Size then
					local name = names[entry.userId] or Leaderboards.Unknown
					table.insert(list, { userId = entry.userId, score = score, name = name })
				end
			end
			rows[board] = list
			env.changed(board)
			lookUp()
		end)
	end

	-- A present player's save, each time it loads or changes. The first sight is only remembered: nothing is
	-- written until a score changes.
	function manager.see(userId: number, data: any, name: string?)
		if name then
			remember(userId, name)
		end
		local scores = Leaderboards.scores(data)
		local p = players[userId]
		if p then
			p.scores, p.leaving = scores, false
		else
			players[userId] = {
				scores = scores,
				written = table.clone(scores),
				wroteAt = {},
				busy = {},
				failures = 0,
				leaving = false,
			}
		end
	end

	function manager.leave(userId: number)
		local p = players[userId]
		if p then
			p.leaving, p.failures = true, 0
			flush(userId, p)
		end
	end

	-- Call about once a second. Boards are only read while someone is there to look.
	function manager.tick(watched: boolean)
		for userId, p in table.clone(players) do
			flush(userId, p)
		end
		if not watched or closing then
			return
		end
		for _, board in Leaderboards.Boards do
			local due = env.clock() - (readAt[board] or -math.huge) >= Leaderboards.ReadEvery
			if due and not reading[board] and env.budget("read") >= 1 then
				read(board)
			end
		end
	end

	-- The server is going: write whatever is still unwritten.
	function manager.shutdown()
		closing = true
		for userId in table.clone(players) do
			manager.leave(userId)
		end
	end

	function manager.waiting(): boolean
		return next(players) ~= nil
	end

	function manager.rows(board: string): { Row }
		return rows[board] or {}
	end

	return manager
end

return Leaderboards
