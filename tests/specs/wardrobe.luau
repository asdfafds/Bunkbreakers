-- Cosmetics on the server: what can be bought and worn, and that the Wear_ attributes follow the save.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send

local Cosmetics = H.load(H.shared.Cosmetics)
local Profiles, Signals = H.load(H.server.Profiles), H.load(H.server.Signals)

-- Items of our own, so this doesn't depend on the real catalogue.
local function item(id, slot, price)
	Cosmetics.ById[id] = { Id = id, Slot = slot, Name = id, Description = "x", Price = price, Color = "FFFFFF" }
end
item("blade_one", "blade", 60)
item("blade_two", "blade", 100)
item("trail_one", "trail", 60)

local function worn(player, slot)
	return player:GetAttribute(`Wear_{slot}`)
end
local function notice(player)
	for i = #H.sent, 1, -1 do
		local message = H.sent[i]
		if message.name == "Notice" and message.to == player then
			return message.args[1], message.args[2] == "86EFAC"
		end
	end
	return nil
end
local function buy(player, ...)
	step(0.6)
	table.clear(H.sent)
	send(player, "BuyCosmetic", ...)
end
local function wear(player, ...)
	step(0.6)
	table.clear(H.sent)
	send(player, "WearCosmetic", ...)
end

H.Round.setMode("solos")
local a = H.join(1)
local save = Profiles.get(a)

-- One star short, then exactly enough.
save.stars = 59
buy(a, "blade_one")
local text, good = notice(a)
check(text and not good and save.stars == 59 and not save.cosmetics.blade_one, "one star short buys nothing")
check(worn(a, "blade") == nil, "and shows nothing")
save.stars = 60
buy(a, "blade_one")
check(save.stars == 0 and save.cosmetics.blade_one, "exactly enough buys it")
check(worn(a, "blade") == "blade_one" and save.wearing.blade == "blade_one", "and puts it on")
check(select(2, notice(a)), "with a good notice")

-- Twice in one frame, with stars for two.
save.stars = 200
step(0.6)
send(a, "BuyCosmetic", "trail_one")
send(a, "BuyCosmetic", "trail_one")
check(save.stars == 140, "charged once")
buy(a, "trail_one")
check(save.stars == 140 and not select(2, notice(a)), "already owned")

-- Junk.
for _, junk in { 7, true, {}, 0 / 0 } do
	buy(a, junk)
	wear(a, junk, "blade_one")
	wear(a, "blade", junk)
end
buy(a)
wear(a)
for _, junk in { "", "nope", "__index", string.rep("x", 10000) } do
	buy(a, junk)
	check(not select(2, notice(a)), "unknown item refused")
end
check(save.stars == 140 and worn(a, "blade") == "blade_one", "junk changes nothing")

-- Wearing.
wear(a, "trail", "blade_one")
check(not select(2, notice(a)) and worn(a, "trail") == "trail_one", "wrong slot")
wear(a, "hat", "")
check(not select(2, notice(a)) and save.wearing.hat == nil, "no such slot")
wear(a, "blade", "blade_two")
check(not select(2, notice(a)) and worn(a, "blade") == "blade_one", "not owned")
wear(a, "blade", "nope")
check(not select(2, notice(a)) and worn(a, "blade") == "blade_one", "unknown")
wear(a, "blade", "")
check(worn(a, "blade") == nil and save.wearing.blade == nil, "taken off")
wear(a, "blade", "blade_one")
check(worn(a, "blade") == "blade_one", "put back on")

-- During a match too.
local b = H.join(2)
for _ = 1, 100 do
	if H.Round.phase() == "Playing" then
		break
	end
	step(0.5)
end
check(H.Round.phase() == "Playing", "in a match")
buy(a, "blade_two")
check(save.stars == 40 and worn(a, "blade") == "blade_two", "bought during a match")
wear(a, "blade", "blade_one")
check(worn(a, "blade") == "blade_one", "changed during a match")

-- After rejoining.
wear(a, "trail", "")
H.leave(a)
step(2)
a = H.join(1)
step(2)
check(Profiles.get(a) and Profiles.get(a).stars == 40, "the save came back")
check(worn(a, "blade") == "blade_one" and worn(a, "trail") == nil, "and what was worn with it")

-- A save that loads late.
Profiles.remove(b)
step(2)
buy(b, "blade_one")
check(not select(2, notice(b)) and worn(b, "blade") == nil, "nothing without a profile")
wear(b, "blade", "")
check(not select(2, notice(b)), "not even taking off")
Profiles.add(b)
step(2)
check(Profiles.get(b) and worn(b, "blade") == nil, "loaded, wearing nothing")

-- Saved ids that are gone, unowned or in the wrong slot are ignored.
local data = Profiles.get(b)
data.cosmetics.blade_gone, data.cosmetics.trail_one = true, true
data.wearing = { blade = "blade_gone", trail = "trail_one", finisher = "trail_one", title = "blade_one" }
Signals.ProfileLoaded.fire(b, data)
check(worn(b, "trail") == "trail_one", "the good one is shown")
check(worn(b, "blade") == nil and worn(b, "finisher") == nil and worn(b, "title") == nil, "the rest are not")
data.wearing = { blade = "blade_one" }
Signals.ProfileLoaded.fire(b, data)
check(worn(b, "blade") == nil and worn(b, "trail") == nil, "unowned ignored, old attribute cleared")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("wardrobe passed")
process.exit(0)
