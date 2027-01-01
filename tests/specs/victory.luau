-- Victory celebrations: who gets one, and that every item on sale has a look.
local fs = require("@lune/fs")
local H = require("../harness")
local check = H.check
local Victory = H.load(H.shared.Rules.Victory)
local items = H.load(H.shared.CosmeticItems.Victory)

local members = {
	["1"] = { team = "Red", status = "alive" },
	["2"] = { team = "Red", status = "out" },
	["3"] = { team = "Red", status = "respawning" },
	["4"] = { team = "Blue", status = "alive" },
}
local found = Victory.celebrants({ phase = "Ended", winner = "Red", members = members })
check(found["1"] == "Red", "a standing winner celebrates")
check(not found["2"] and not found["3"] and not found["4"], "nobody else does")
check(next(Victory.celebrants({ phase = "Ended", members = members })) == nil, "no winner, no celebration")
for _, phase in { "Waiting", "Countdown", "Playing" } do
	check(next(Victory.celebrants({ phase = phase, winner = "Red", members = members })) == nil, phase)
end
check(next(Victory.celebrants(nil)) == nil, "no match")

local source = fs.readFile("src/client/Features/Victory.luau")
check(#items == 5, "five celebrations")
for _, item in items do
	check(source:find(`builders.{item.Id} =`, 1, true), `{item.Id} has a look`)
	check(item.Price >= 100 and item.Price <= 300, `{item.Id} price`)
end
print("victory passed")
