-- Held items, equip validation, cleanup, swing and hit messages, hammer against sword.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send
local Held = H.load(H.shared.Rules.Held)
local Models = H.load(H.shared.HeldModels)
local Inventory = H.load(H.shared.Rules.Inventory)
local Shop = H.load(H.shared.Rules.Shop)
local Signals = H.load(H.server.Signals)

-- Every slot a hotbar can offer has a shape.
for _, key in { "sword1", "sword2", "sword3", "sword4", "sword5", "hammer", "bow", "crossbow", "redBow" } do
	check(Models[key], `no shape for {key}`)
end
for _, id in H.Config.BlockOrder do
	check(Models[id], `no shape for {id}`)
end
for _, item in Shop.Items do
	if item.Kind == "owned" or (item.Kind == "items" and item.Give ~= "arrows") then
		check(Models[item.Give], `no shape for {item.Give}`)
	end
end

-- Weapons and tools are detailed but cheap, and every one is its own design.
local detailed = { "sword1", "sword2", "sword3", "sword4", "sword5", "hammer", "bow", "crossbow", "redBow" }
for _, id in { "shovel", "axe", "pickaxe", "diamondPickaxe" } do
	table.insert(detailed, id)
end
local seen = {}
for _, key in detailed do
	local pieces = Models[key]
	check(#pieces >= 15 and #pieces <= 40, `{key} has {#pieces} parts`)
	local text = ""
	for _, piece in pieces do
		text ..= table.concat(piece.size, ",") .. ";" .. table.concat(piece.at, ",") .. "|"
	end
	check(not seen[text], `{key} copies {seen[text]}`)
	seen[text] = key
end
for key, pieces in Models do
	for i, piece in pieces do
		local d = piece.size
		check(math.min(d[1], d[2], d[3]) >= 0.04, `{key} piece {i} is too thin`)
		check(piece.shape ~= "Ball" or (d[1] == d[2] and d[2] == d[3]), `{key} piece {i} is a squashed ball`)
	end
end
print((function()
	local counts = {}
	for _, key in detailed do
		table.insert(counts, `{key}={#Models[key]}`)
	end
	return table.concat(counts, " ")
end)())

local inv = Inventory.new()
check(Held.resolve(inv, "sword") == "sword1", "starting sword")
inv.sword = 4
check(Held.resolve(inv, "sword") == "sword4", "tier")
local unowned =
	{ "hammer", "bow", "crossbow", "redBow", "tools", "lumber", "tnt", "arrows", "bed", "sword5", "", "__index" }
for _, slot in unowned do
	check(Held.resolve(inv, slot) == nil, `unowned {slot} must not show`)
end
inv.owned.shovel, inv.owned.pickaxe, inv.owned.redBow = true, true, true
check(Held.resolve(inv, "tools") == "pickaxe", "best tool")
check(Held.resolve(inv, "redBow") == "redBow" and Held.resolve(inv, "bow") == nil, "red bow")

-- The running game. Characters in the stand-in need a right hand.
local load = H.methods.LoadCharacterAsync
H.methods.LoadCharacterAsync = function(self)
	load(self)
	H.newInstance("Part", "RightHand").Parent = self.Character
end

local a, b = H.join(1), H.join(2)
H.Round.setMode("solos")
local function held(player)
	local model = player.Character:FindFirstChild("HeldItem")
	return if model then model:GetAttribute("Item") else nil
end
local function count(player)
	local n = 0
	for _, child in player.Character:GetChildren() do
		if child.Name == "HeldItem" then
			n += 1
		end
	end
	return n
end
local function equip(player, slot)
	step(0.2)
	send(player, "Equip", slot)
end
local function effects(name)
	local found = {}
	for _, message in H.sent do
		if message.name == "Effect" and message.args[1] == name then
			table.insert(found, message.args[2])
		end
	end
	return found
end

check(held(a) == nil, "nothing is held in the lobby")
send(a, "Swing", H.Vector3.new(0, 0, 1), "sword")
check(#effects("swing") == 0, "no swing shown outside a match")
step(H.Config.Match.CountdownSeconds + 1)
check(held(a) == "sword1" and held(b) == "sword1", "sword after spawning")
for _, part in a.Character.HeldItem:GetChildren() do
	check(part.Massless and not part.CanCollide and not part.CanQuery and not part.CanTouch, "show-only part")
end

equip(a, "hammer")
check(held(a) == nil, "hammer not owned")
for _, bad in { 5, {}, string.rep("x", 500), "nonsense" } do
	equip(a, bad)
end
send(a, "Equip")
check(held(a) == nil, "garbage leaves the hand empty")

local state = H.Roster.get(a)
state.inventory.owned.hammer = true
equip(a, "sword")
equip(a, "hammer")
check(held(a) == "hammer", "hammer once owned")
equip(a, "clay")
check(held(a) == "clay" and count(a) == 1, "block")
check(a.Character.HeldItem:GetChildren()[1].Color ~= b.Character.HeldItem:GetChildren()[1].Color, "team colour")
state.inventory.blocks.clay = 0
step(0.2)
H.Roster.sendInventory(a)
check(held(a) == nil, "gone when the last block is used")

-- Flicking between slots is throttled but ends up right.
step(0.2)
for _ = 1, 20 do
	send(a, "Equip", "sword")
	send(a, "Equip", "hammer")
end
step(0.3)
check(held(a) == "hammer" and count(a) == 1, "one item after spam")

-- Swing is shown even on a miss, and limited.
send(a, "Swing", H.Vector3.new(0, 0, 1), "sword")
send(a, "Swing", H.Vector3.new(0, 0, 1), "sword")
check(#effects("swing") == 1 and effects("swing")[1].userId == 1, "one swing per cooldown")

-- Hammer against sword, on Diamond armour.
step(H.Config.Combat.SpawnProtection + 1)
H.moveTo(a, H.Vector3.new(0, 100, 0))
H.moveTo(b, H.Vector3.new(0, 100, 5))
H.Roster.get(b).inventory.armor = 4
local humanoid = b.Character:FindFirstChildOfClass("Humanoid")
local function hit(weapon)
	step(1)
	humanoid.Health = 100
	send(a, "Equip", weapon)
	send(a, "Swing", H.Vector3.new(0, 0, 1), weapon)
	return 100 - humanoid.Health
end
check(math.abs(hit("sword") - 15 * 0.57) < 1e-4, "sword damage")
check(math.abs(hit("hammer") - 22 * 1.15 * 0.57) < 1e-4, "hammer damage with diamond bonus")
H.Roster.get(b).inventory.armor = 3
check(math.abs(hit("hammer") - 22 * 0.7) < 1e-4, "no bonus below diamond")
local hits = effects("hit")
check(#hits == 3 and hits[1].victim == 2 and hits[1].attacker == 1 and hits[1].character == b.Character, "hit effect")

-- Death removes it, respawning brings the sword back, and a reset leaves nothing.
humanoid.Health = 0
check(held(b) == nil, "dropped on death")
step(H.Config.Match.RespawnSeconds + 1)
check(held(b) == "sword1" and count(b) == 1, "back after respawn")

equip(a, "sword")
step(0.2)
local model = a.Character:FindFirstChild("HeldItem")
Signals.WorldReset.fire()
check(model.Parent == nil and held(a) == nil and held(b) == nil, "cleared on reset")

H.Roster.sendInventory(a)
step(0.2)
check(held(a) == "sword1", "works again after a reset")
H.leave(a)
step(1)

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
