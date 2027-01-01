-- Teams are split fairly for every mode and player count.
local process = require("@lune/process")
local Config = require("../../src/shared/Config")
local Match = require("../../src/shared/Rules/Match")

local function check(condition, label)
	if not condition then
		error(label, 2)
	end
end

local checked = 0
for _, mode in Config.Modes do
	for count = 0, 30 do
		local ids = {}
		for i = 1, count do
			ids[i] = 100 + i
		end
		local assigned = Match.assignTeams(ids, mode.TeamSize)
		local sizes, seated = {}, 0
		for _, team in assigned do
			sizes[team] = (sizes[team] or 0) + 1
			seated += 1
		end
		local teams, low, high = 0, math.huge, 0
		for _, size in sizes do
			teams += 1
			low, high = math.min(low, size), math.max(high, size)
		end
		local what = `{mode.Id} with {count}`
		local want = math.min(count, 4 * mode.TeamSize)
		check(seated == want, `{what}: seated {seated}`)
		for i, id in ids do
			check((assigned[id] ~= nil) == (i <= want), `{what}: the last to arrive spectate`)
		end
		if count >= 2 then
			check(teams >= 2, `{what}: only {teams} team`)
			check(high - low <= 1, `{what}: {low} against {high}`)
			check(high <= mode.TeamSize, `{what}: {high} is over the team size`)
			-- No fewer teams would hold everyone, unless that would leave one side alone.
			check(teams == 2 or (teams - 1) * mode.TeamSize < seated, `{what}: {teams} teams are too many`)
		end
		checked += 1
	end
end

-- The cases that were wrong or are easy to get wrong, as sizes from largest to smallest.
local function shape(count, teamSize)
	local ids = {}
	for i = 1, count do
		ids[i] = i
	end
	local sizes = {}
	for _, team in Match.assignTeams(ids, teamSize) do
		sizes[team] = (sizes[team] or 0) + 1
	end
	local list = {}
	for _, size in sizes do
		table.insert(list, size)
	end
	table.sort(list, function(a, b)
		return a > b
	end)
	return table.concat(list, "-")
end
for _, case in
	{
		{ 2, 5, "1-1" },
		{ 5, 5, "3-2" },
		{ 9, 5, "5-4" },
		{ 11, 5, "4-4-3" },
		{ 16, 5, "4-4-4-4" },
		{ 20, 5, "5-5-5-5" },
		{ 4, 2, "2-2" },
		{ 5, 2, "2-2-1" },
		{ 5, 4, "3-2" },
		{ 3, 1, "1-1-1" },
		{ 20, 1, "1-1-1-1" },
	}
do
	check(shape(case[1], case[2]) == case[3], `{case[1]} in teams of {case[2]}: {shape(case[1], case[2])}`)
end
print(`{checked} mode and player counts checked`)
process.exit(0)
