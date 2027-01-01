-- Where a gamepad's selection goes as menus open and close.
local process = require("@lune/process")
local H = require("../harness")
local check = H.check
local MenuFocus = H.load(H.shared.Rules.MenuFocus)

local memory = MenuFocus.new()
local function step(view)
	local full = { gamepad = true, shown = {}, selectedShown = view.selected ~= nil, lastShown = false }
	for key, value in view do
		full[key] = value
	end
	return MenuFocus.step(memory, full)
end

-- Nothing is ever selected unasked, or movement would stop.
check(step({ shown = { lobby = true } }) == "keep", "a lobby alone selects nothing")

-- Y or Select puts the selection in the lobby; leaving with Select is respected
check(step({ shown = { lobby = true }, selected = "lobby" }) == "keep", "in the lobby")
check(memory.open == "lobby", "remembered")
check(step({ shown = { lobby = true }, lastShown = true }) == "keep", "left on purpose")
check(memory.open == nil, "and stays left")

-- What was selected went away: start again in the same menu
step({ shown = { lobby = true }, selected = "lobby" })
check(step({ shown = { lobby = true } }) == "default", "lost with the object gone")
step({ shown = { lobby = true }, selected = "lobby" })
check(step({ shown = { lobby = true }, selected = "lobby", selectedShown = false }) == "default", "hidden object")

-- The whole menu went away, as at match start: let go rather than jump into the next one
step({ shown = { lobby = true }, selected = "lobby" })
check(step({ shown = { match = true } }) == "clear", "match start lets go")
check(memory.open == nil, "nothing open")

-- A covering menu takes the selection, holds it, and gives it back where it came from
step({ shown = { lobby = true }, selected = "lobby" })
check(step({ shown = { lobby = true }, modal = "colours", selected = "lobby" }) == "default", "modal takes over")
check(step({ shown = { lobby = true }, modal = "colours", selected = "colours" }) == "keep", "inside it")
check(step({ shown = { lobby = true }, modal = "colours" }) == "default", "can't be left with Select")
check(step({ shown = { lobby = true }, modal = "colours", selected = "" }) == "default", "can't wander out")
check(step({ shown = { lobby = true } }) == "back", "back to the lobby")
check(memory.open == "lobby", "lobby again")

-- The shop opened from the world closes to nothing
memory = MenuFocus.new()
check(step({ modal = "shop" }) == "default", "shop selects")
check(step({ modal = "shop", selected = "shop" }) == "keep", "shop kept")
check(step({}) == "clear", "closing it frees the sticks")
check(step({}) == "keep", "and stays free")

-- Covering menu opened while its parent vanishes
step({ shown = { lobby = true }, selected = "lobby" })
step({ shown = { lobby = true }, modal = "colours", selected = "colours" })
check(step({ shown = { match = true } }) == "clear", "no lobby to go back to")

-- Put down the controller: nothing stays selected
step({ shown = { lobby = true }, selected = "lobby" })
check(step({ gamepad = false, shown = { lobby = true }, selected = "lobby" }) == "clear", "mouse takes over")
check(step({ gamepad = false, shown = { lobby = true } }) == "keep", "only once")

-- A selected object that is hidden and belongs to nothing is dropped
memory = MenuFocus.new()
check(step({ selected = "", selectedShown = false }) == "clear", "stray hidden selection")
check(step({ selected = "" }) == "keep", "a stray visible one, say the hotbar, is left alone")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
