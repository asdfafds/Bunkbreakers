-- Rank names: thresholds, progress and damaged ratings.
local process = require("@lune/process")
local Ranks = require("../../src/shared/Rules/Ranks")
local HudLayout = require("../../src/shared/Rules/HudLayout")

local failures = 0
local function check(condition: any, message: string)
	if not condition then
		failures += 1
		print(message)
	end
end

check(#Ranks.List == 7, "seven ranks")
local names = {}
for i, rank in Ranks.List do
	check(not names[rank.name], "names differ")
	names[rank.name] = true
	for _, used in { "Bronze", "Silver", "Gold", "Diamond" } do
		check(not rank.name:find(used), "no " .. used)
	end
	check(#rank.color == 6 and tonumber(rank.color, 16) ~= nil, rank.name .. " colour")
	check(i == 1 or rank.from > Ranks.List[i - 1].from, "ascending")
	check(Ranks.of(rank.from).index == i, rank.name .. " starts at its floor")
	if i > 1 then
		check(Ranks.of(rank.from - 1).index == i - 1, rank.name .. " not below its floor")
	end
end

local new = Ranks.of(1000)
check(new.index == 2 and new.progress == 0.5 and new.toNext == 100, "a new player is mid second rank")
check(new.next == Ranks.List[3].name, "next rank named")
local top = Ranks.of(1e5)
check(top.index == 7 and top.progress == 1 and top.next == nil and top.toNext == 0, "the top")
check(Ranks.of(-500).index == 1 and Ranks.of(-500).progress == 0, "below zero")
check(Ranks.of(0 / 0).index == 2 and Ranks.of(math.huge).index == 2, "damaged numbers")

-- The card only has room kept for it while the queue panel shows.
local screen = { width = 667, height = 317, touch = true, chatRight = 0, chatBottom = 0, slots = 3 } :: any
check(HudLayout.lobbyScreen(screen).rects.rank == nil, "no card without the queue")
screen.queue = true
check(HudLayout.lobbyScreen(screen).rects.rank ~= nil, "a card with it")

process.exit(if failures > 0 then 1 else 0)
