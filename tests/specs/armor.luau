-- Visible armor: it follows what the server says a player owns, and never changes how they play.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, Vector3 = H.check, H.step, H.send, H.Vector3
local Ghosts, Signals = H.load(H.server.Ghosts), H.load(H.server.Signals)
local Models = H.load(H.shared.ArmorModels)

-- The stand-in's characters have no limbs, so add them as each one loads.
local RIGS = {
	R15 = {
		Head = Vector3.new(1.2, 1.2, 1.2),
		UpperTorso = Vector3.new(2, 1.6, 1),
		LeftUpperArm = Vector3.new(1, 1.17, 1),
		RightUpperArm = Vector3.new(1, 1.17, 1),
		LeftFoot = Vector3.new(1, 0.3, 1),
		RightFoot = Vector3.new(1, 0.3, 1),
	},
	R6 = {
		Head = Vector3.new(2, 1, 1),
		Torso = Vector3.new(2, 2, 1),
		["Left Arm"] = Vector3.new(1, 2, 1),
		["Right Arm"] = Vector3.new(1, 2, 1),
		["Left Leg"] = Vector3.new(1, 2, 1),
		["Right Leg"] = Vector3.new(1, 2, 1),
	},
}
local rig = "R15"
local load = H.methods.LoadCharacterAsync
function H.methods.LoadCharacterAsync(player)
	local added = player.CharacterAdded
	local real = added.Fire
	added.Fire = function(self, character)
		for name, size in RIGS[rig] do
			local limb = H.newInstance("Part", name)
			limb.Size, limb.CFrame = size, H.CFrame.new(0, 0, 0)
			limb.Parent = character
		end
		added.Fire = real
		real(self, character)
	end
	load(player)
end

local function look(player)
	return player.Character:FindFirstChild("ArmorLook")
end
local function set(player, tier)
	H.Roster.get(player).inventory.armor = tier
	H.Roster.sendInventory(player)
end

check(#Models.Tiers == #H.Config.Combat.ArmorNames, "a look for every armor tier")
local outlines = {}
for tier, pieces in Models.Tiers do
	local team, shapes = false, {}
	for _, piece in pieces do
		check(Models.Slots[piece.slot], "known slot")
		team = team or piece.color == "team"
		table.insert(shapes, `{piece.slot} {piece.shape} {piece.size} {piece.at}`)
	end
	check(team, `tier {tier} shows the team color`)
	table.sort(shapes)
	local outline = table.concat(shapes, ";")
	check(not outlines[outline], "tiers differ in shape, not only color")
	outlines[outline] = true
end

local a, b = H.join(1), H.join(2)
check(look(a) == nil, "nothing in the lobby")
set(a, 3)
check(look(a) == nil, "inventory changes in the lobby dress nobody")
set(a, 1)
step(H.Config.Match.CountdownSeconds + 1)

for _, player in { a, b } do
	check(look(player) and #look(player):GetChildren() == #Models.Tiers[1], "spawned in cloth")
end
local first = look(a)
set(a, 1)
H.send(a, "Equip", "bow")
check(look(a) == first, "not rebuilt while the tier is the same")

for tier = 2, 5 do
	set(a, tier)
	local folder = look(a)
	check(folder and #folder:GetChildren() == #Models.Tiers[tier], `tier {tier} complete`)
	local folders = 0
	for _, child in a.Character:GetChildren() do
		if child.Name == "ArmorLook" then
			folders += 1
		end
	end
	check(folders == 1, "old armor taken off")
	for _, part in folder:GetChildren() do
		check(part.Massless and not part.Anchored, "weightless")
		check(part.CanCollide == false and part.CanQuery == false and part.CanTouch == false, "cannot be hit")
		local weld = part:FindFirstChildOfClass("Weld")
		check(weld and weld.Part1 == part and weld.Part0.Parent == a.Character, "welded to the wearer")
	end
end

-- Client requests can't dress anyone: the tier only comes from the server's inventory.
for _, junk in { "armor5", 5, 0 / 0, {}, "junk" } do
	send(b, "Buy", junk)
	send(b, "Equip", junk)
end
check(#look(b):GetChildren() == #Models.Tiers[1], "no armor without paying at a shop")

-- A tier that doesn't exist leaves them bare rather than erroring.
set(b, 99)
check(look(b) == nil, "unknown tier")
set(b, 2)

-- Respawn keeps the gear and its look
a.Character.Humanoid.Health = 0
check(look(a) ~= nil, "a falling body keeps its armor")
step(H.Config.Match.RespawnSeconds + 0.5)
check(look(a) and #look(a):GetChildren() == #Models.Tiers[5], "dressed again after respawning")

-- Ghosts are never dressed
Ghosts.set(b, { player = b, team = H.Round.teamOf(b), root = H.rootOf(b) })
step(0.2)
check(look(b) == nil, "armor comes off a ghost")
set(b, 4)
Signals.PlayerSpawned.fire(b, H.Round.teamOf(b))
check(look(b) == nil, "a ghost stays bare")
Ghosts.set(b, nil)

-- R6 bodies work too
rig = "R6"
a.Character.Humanoid.Health = 0
step(H.Config.Match.RespawnSeconds + 0.5)
check(look(a) and #look(a):GetChildren() == #Models.Tiers[5], "R6 complete")

-- Leaving and the trip back to the lobby
H.leave(b)
step(H.Config.Match.EndedSeconds + 0.5)
check(look(a) == nil, "removed in the lobby")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
