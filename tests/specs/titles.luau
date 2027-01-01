-- Titles: the list, and who may see one.
local H = require("../harness")
local check = H.check
local Cosmetics = H.load(H.shared.Cosmetics)
local Rules = H.load(H.shared.Rules.Title)

local count, low, high, seen = 0, math.huge, 0, {}
for _, item in Cosmetics.ById do
	if item.Slot == "title" then
		count += 1
		low, high = math.min(low, item.Price), math.max(high, item.Price)
		check(not seen[item.Name] and #item.Name <= 20, `{item.Id} is short and its own`)
		seen[item.Name] = true
		for _, claim in { "admin", "mod", "staff", "owner", "dev", "rank", "champion", "winner", "pro", "vip" } do
			check(not (" " .. item.Name:lower() .. " "):find(" " .. claim .. " "), `{item.Id} claims nothing`)
		end
	end
end
check(count == 8 and low == 60 and high == 200, "eight titles from 60 to 200")

local match = {
	phase = "Playing",
	members = {
		["1"] = { team = "Red", status = "alive" },
		["2"] = { team = "Red", status = "alive" },
		["3"] = { team = "Blue", status = "alive" },
		["4"] = { team = "Red", status = "out" },
	},
}
check(Rules.distance(match, 1, 2) == Rules.TeamDistance, "a teammate, close by")
check(Rules.distance(match, 1, 3) == nil, "never an enemy")
check(Rules.distance(match, 3, 1) == nil, "never to an enemy")
check(Rules.distance(match, 1, 4) == nil, "not the dead or ghosts")
check(Rules.distance(match, 1, 1) == nil, "not my own in a match")
check(Rules.distance(match, 9, 2) == nil and Rules.distance(match, 1, 9) == nil, "not outside the match")
match.members["2"].team = "Blue"
check(Rules.distance(match, 1, 2) == nil, "gone after a team change")
for _, phase in { "Waiting", "Countdown", "Ended" } do
	match.phase = phase
	check(Rules.distance(match, 1, 3) == Rules.OpenDistance, `everyone in {phase}`)
	check(Rules.distance(match, 1, 1) == Rules.OpenDistance, `my own in {phase}`)
end
check(Rules.distance(nil, 1, 2) == nil, "nothing before the server has spoken")
check(Rules.TeamDistance < Rules.OpenDistance, "closer in a match")
print("titles passed")
