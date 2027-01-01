-- Finishers: sent only for a final kill by someone else who wears one, and read from the server's own record.
local H = require("../harness")
local check, join, moveTo = H.check, H.join, H.moveTo
local Vector3 = H.Vector3
local Signals = H.load(H.server.Signals)
local Cosmetics = H.load(H.shared.Cosmetics)

local items = 0
for _, item in H.load(H.shared.CosmeticItems.Finisher) do
	items += 1
	check(item.Price >= 120 and item.Price <= 300, `{item.Id} price`)
	local source = require("@lune/fs").readFile("src/client/Features/Finisher.luau")
	check(source:find(`function LOOKS.{item.Id}(`, 1, true), `{item.Id} has a look`)
end
check(items == 5, "five finishers")

local killer, victim = join(1), join(2)
H.step(1)
moveTo(victim, Vector3.new(4, 10, 6))

local function die(by, final)
	local from = #H.sent
	Signals.PlayerDied.fire(victim, by, final)
	local found = {}
	for i = from + 1, #H.sent do
		local message = H.sent[i]
		if message.name == "Effect" and message.args[1] == "Finisher" then
			check(message.to == nil, "sent to everyone")
			table.insert(found, message.args[2])
		end
	end
	check(#found <= 1, "at most one")
	return found[1]
end

check(not die(1, true), "nothing worn")
killer:SetAttribute(Cosmetics.attribute("finisher"), "finisher_crown")
local data = die(1, true)
check(data and data.item == "finisher_crown" and data.killer == 1, "worn item and killer")
check(H.near(data.position, Vector3.new(4, 10, 6)), "where the victim was")
check(not die(1, false), "not a final kill")
check(not die(nil, true), "nobody did it")
check(not die(99, true), "killer has left")
victim:SetAttribute(Cosmetics.attribute("finisher"), "finisher_crown")
check(not die(2, true), "no finisher on yourself")
killer:SetAttribute(Cosmetics.attribute("finisher"), "blade_nonsense")
check(not die(1, true), "unknown item")

killer:SetAttribute(Cosmetics.attribute("finisher"), "finisher_stars")
moveTo(victim, Vector3.new(4, -500, 6))
data = die(1, true)
check(data and H.near(data.position, Vector3.new(4, H.Config.CellSize, 6)), "a fall is shown at island height")
check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("finisher passed")
