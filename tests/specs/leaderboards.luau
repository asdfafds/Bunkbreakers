-- The lobby leaderboards, with the spec as the data store: who is on them, how often it is written and read,
-- and that a store that is down or hangs never holds anything else up.
local process = require("@lune/process")
local H = require("../harness")
local check = H.check

local Boards = H.load(H.server.Leaderboards)
local Profile = H.load(H.shared.Rules.Profile)

local function server()
	local s = { now = 0, writes = {}, reads = 0, down = false, hang = false, budget = 100, drawn = 0, held = {} }
	s.stored = { ranked = {}, wins = {} }
	local function reach()
		if s.hang then
			table.insert(s.held, coroutine.running())
			coroutine.yield()
		end
		if s.down then
			error("down")
		end
	end
	s.board = Boards.new({
		write = function(board, userId, score)
			reach()
			table.insert(s.writes, { board = board, userId = userId, score = score })
			s.stored[board][userId] = score
		end,
		read = function(board, count)
			reach()
			s.reads += 1
			local list = {}
			for userId, score in s.stored[board] do
				table.insert(list, { userId = userId, score = score })
			end
			table.sort(list, function(a, b)
				return a.score > b.score
			end)
			while #list > count do
				table.remove(list)
			end
			return list
		end,
		names = function(ids)
			local found = {}
			for _, id in ids do
				if id ~= 13 then
					found[id] = "Name" .. id
				end
			end
			return found
		end,
		budget = function()
			return s.budget
		end,
		clock = function()
			return s.now
		end,
		spawn = function(fn)
			assert(coroutine.resume(coroutine.create(fn)))
		end,
		changed = function()
			s.drawn += 1
		end,
		log = function() end,
	})
	function s.pass(seconds)
		for _ = 1, seconds do
			s.now += 1
			s.board.tick(true)
		end
	end
	return s
end

local function save(wins, ranked, rating)
	local data = Profile.new()
	data.stats.wins, data.ranked, data.rating = wins, ranked, rating
	return data
end

-- Who belongs where
local scores = Boards.scores(save(3, 9, 1400))
check(scores.wins == 3 and scores.ranked == nil, "nine ranked matches is not enough")
check(Boards.scores(save(0, 10, 1400)).ranked == 1400, "ten ranked matches is")
check(Boards.scores(save(0, 10, 1400)).wins == nil, "no wins, no wins entry")

-- Writing
local s = server()
s.board.see(1, save(3, 10, 1100))
s.pass(600)
check(#s.writes == 0, "nothing is written until a score changes")
s.board.see(1, save(4, 10, 1100))
s.pass(1)
check(#s.writes == 1 and s.writes[1].board == "wins" and s.writes[1].score == 4, "only the changed score")
for wins = 5, 30 do
	s.board.see(1, save(wins, 10, 1100))
	s.pass(1)
end
check(#s.writes == 1, "not again within a few minutes")
s.pass(Boards.WriteEvery)
check(#s.writes == 2 and s.stored.wins[1] == 30, "then the latest value, once")
s.board.see(1, save(31, 11, 1120))
s.board.leave(1)
check(s.stored.wins[1] == 31 and s.stored.ranked[1] == 1120, "leaving writes at once")
check(not s.board.waiting(), "and they are forgotten")
local before = #s.writes
s.board.see(2, save(5, 0, 1000))
s.board.leave(2)
s.board.leave(99)
check(#s.writes == before and not s.board.waiting(), "leaving unchanged, or never seen, writes nothing")

s = server()
s.budget = 0
s.board.see(1, save(1, 0, 1000))
s.board.see(1, save(2, 0, 1000))
s.pass(300)
check(#s.writes == 0 and s.reads == 0, "no requests without budget")
s.budget = 10
s.pass(1)
check(#s.writes == 1, "the write was kept for later")

-- Reading
s = server()
for id = 1, 30 do
	s.stored.wins[id] = id
end
s.board.tick(false)
check(s.reads == 0, "an empty server reads nothing")
s.pass(600)
check(s.reads >= 18 and s.reads <= 22, `about once a minute per board, not {s.reads} times in ten`)
local rows = s.board.rows("wins")
check(#rows == Boards.Size and rows[1].userId == 30 and rows[20].userId == 11, "the top twenty, best first")
check(rows[1].name == "Name30" and rows[18].name == Boards.Unknown, "names, with a fallback")
check(#s.board.rows("ranked") == 0, "an empty board is empty")

-- A store that fails or never answers
s = server()
s.stored.wins[7] = 2
s.pass(1)
s.down = true
s.board.see(1, save(1, 0, 1000))
s.board.see(1, save(2, 0, 1000))
s.pass(700)
check(#s.board.rows("wins") == 1, "the last good board stays up")
s.board.leave(1)
s.pass(600)
check(not s.board.waiting(), "a leaver is not retried for ever")

s = server()
s.hang = true
s.board.see(1, save(1, 0, 1000))
s.board.see(1, save(2, 0, 1000))
s.pass(600)
check(#s.held == 3, `one request at a time for each thing, not {#s.held}`)
s.board.see(1, save(3, 0, 1000))
s.board.leave(1)
s.hang = false
for _, thread in s.held do
	assert(coroutine.resume(thread))
end
s.pass(1)
check(s.stored.wins[1] == 3 and not s.board.waiting(), "what changed during a slow write is written after")

s = server()
s.board.see(1, save(1, 0, 1000))
s.board.see(1, save(2, 0, 1000))
s.pass(1)
s.board.see(1, save(3, 0, 1000))
s.board.shutdown()
check(s.stored.wins[1] == 3 and not s.board.waiting(), "a closing server writes what it has")

process.exit(0)
