-- Bed colour votes, the picker's server rules, and the four-poster's parts.
local process = require("@lune/process")
local H = require("../harness")
local check, step, send = H.check, H.step, H.send

local Vote = H.load(H.shared.Rules.BedColorVote)
local BedColors = H.load(H.shared.BedColors)
local BedModel = H.load(H.shared.BedModel)

-- The palette and the model's data
check(#BedColors.List == 12, "twelve colours")
for _, color in BedColors.List do
	check(#color.main == 6 and #color.dark == 6 and #color.light == 6, color.id)
end
local total = #BedModel.Specs + 2
check(total >= 80 and total <= 150, `part count {total}`)
for _, spec in BedModel.Specs do
	check(BedModel.colorOf(spec.color, "teal", BedModel.colorOf("wood", "teal", nil)), spec.color)
	local position, size = spec.cf.Position, spec.size
	check(math.abs(position.X) <= 2 and math.abs(position.Z) <= 3.6 and position.Y <= 6, "stays in the footprint")
	check(math.min(size.X, size.Y, size.Z) > 0, "positive size")
end
print(`parts per bed: {total}`)

-- Vote rules
local votes = Vote.new()
local ids = { 1, 2, 3, 4 }
check(Vote.winner(votes, ids) == nil, "nobody picked")
check(Vote.pick(votes, 1, "teal", BedColors.ById), "pick")
check(Vote.pick(votes, 2, "rose", BedColors.ById), "pick 2")
check(Vote.winner(votes, ids) == "teal", "tie goes to the first pick")
check(Vote.pick(votes, 3, "rose", BedColors.ById), "pick 3")
check(Vote.winner(votes, ids) == "rose", "most picked wins")
check(Vote.winner(votes, { 1, 2 }) == "teal", "only members count")
for _, junk in { "nope", "", 5, true, { "teal" }, 0 / 0 } do
	check(not Vote.pick(votes, 4, junk, BedColors.ById), "junk refused")
end
check(not Vote.pick(votes, 4, nil, BedColors.ById), "nil refused")
check(Vote.pickOf(votes, 4) == nil, "junk not stored")
check(Vote.pick(votes, 1, "teal", BedColors.ById) and Vote.winner(votes, { 1, 2 }) == "teal", "same pick keeps place")
Vote.pick(votes, 1, "gold", BedColors.ById)
Vote.pick(votes, 1, "teal", BedColors.ById)
check(Vote.winner(votes, { 1, 2 }) == "rose", "changing your mind goes to the back")
check(Vote.pick(votes, 1, Vote.Default, BedColors.ById) and Vote.pickOf(votes, 1) == nil, "back to team colour")
Vote.remove(votes, 2)
check(Vote.pickOf(votes, 2) == nil, "removed")

-- The running game
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)
local BedDecor = H.load(H.server.BedDecor)
local bedsFolder = H.workspace:FindFirstChild("Beds")

H.Round.setMode("doubles")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
local function pick(player, color)
	step(0.3)
	send(player, "PickBedColor", color)
end
for _, player in players do
	pick(player, "amethyst")
end
pick(players[1], "junk")
pick(players[1], 7)
pick(players[1], nil)
step(H.Config.Match.CountdownSeconds + 1)
check(H.Round.phase() == "Playing", "playing")

local teams = {}
for _, player in players do
	local team = H.Round.teamOf(player)
	teams[team] = teams[team] or {}
	table.insert(teams[team], player)
end
for team in teams do
	check(BedDecor.colorOf(team) == "amethyst", "lobby picks applied at match start")
end
local function model(team)
	return bedsFolder:FindFirstChild(`{team}Bed`)
end
local function count(team)
	return #model(team):GetChildren()
end
check(#bedsFolder:GetChildren() == 4, "four beds dressed")
check(count("Red") == #BedModel.Specs, "every part built")
for _, part in model("Red"):GetChildren() do
	check(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch, "decoration is inert")
end
local amethyst = BedModel.colorOf("main", "amethyst", nil)
local function parts(team, role)
	local found = {}
	for i, part in model(team):GetChildren() do
		if BedModel.Specs[i].color == role then
			table.insert(found, part)
		end
	end
	return found
end
check(parts("Red", "main")[1].Color == amethyst, "blanket takes the colour")
local banner = parts("Red", "team")[1].Color
check(banner ~= parts("Blue", "team")[1].Color, "same bed colour, different team banners")

-- Hitboxes are where they always were
local base = H.baseOf("Red")
for _, cell in base.bed do
	local found = false
	for _, part in H.workspace:FindFirstChild("Blocks"):GetChildren() do
		if part.Name == "bed" and H.near(part.Position, H.Grid.toWorld(cell) - H.Vector3.new(0, 0.75, 0)) then
			found = H.near(part.Size, H.Vector3.new(3, 1.5, 3))
		end
	end
	check(found, "hitbox unchanged")
end

-- Changing in the first 30 seconds recolours the standing bed
local mine, team = teams.Red[1], "Red"
pick(mine, "teal")
pick(teams.Red[2], "teal")
check(BedDecor.colorOf(team) == "teal", "recoloured")
check(parts(team, "main")[1].Color == BedModel.colorOf("main", "teal", nil), "parts recoloured")
check(parts(team, "team")[1].Color == banner, "banner stays team coloured")
pick(mine, "rose")
check(BedDecor.colorOf(team) == "teal", "one each: the earlier teal pick wins")
H.leave(teams.Red[2])
check(BedDecor.colorOf(team) == "rose", "leaver's vote no longer counts")
check(not World.setBedColor("Purple", "rose") and not World.setBedColor("Red", "beige"), "junk team or colour")

-- Spam is limited
step(0.3)
send(mine, "PickBedColor", "gold")
send(mine, "PickBedColor", "lime")
step(0.3)
check(BedDecor.colorOf(team) == "gold", "rate limited")

-- Covering and damage
local bedCell = base.bed[1]
local above = { x = bedCell.x, y = bedCell.y + 1, z = bedCell.z }
local function upperHidden()
	local hidden, shown = 0, 0
	for i, part in model(team):GetChildren() do
		if BedModel.Specs[i].upper then
			if part.Transparency == 1 then
				hidden += 1
			else
				shown += 1
			end
		end
	end
	return hidden > 0 and shown == 0, shown > 0 and hidden == 0
end
check(select(2, upperHidden()), "canopy shown")
check(World.place(above, "clay", "Red"), "can still cover the bed")
step(0.1)
check(upperHidden(), "canopy hidden under a block")
World.damage(above, 1000, "Blue")
check(select(2, upperHidden()), "canopy back")

local function cracks()
	local shown = 0
	for i, part in model(team):GetChildren() do
		if BedModel.Specs[i].crack and part.Transparency == 0 then
			shown += 1
		end
	end
	return shown
end
check(cracks() == 0, "no cracks")
local enemy = H.load(H.shared.Config).Teams[2].Id
check(World.damage(bedCell, 20, enemy) == "damaged", "bed damaged")
step(0.1)
check(cracks() > 0, "cracks show")
check(World.damage(bedCell, 100, enemy) == "broken", "bed broken")
check(model(team) == nil, "decoration gone with the bed")
for _, part in H.workspace:FindFirstChild("Blocks"):GetChildren() do
	check(not (part.Name == "bed" and (part.Position - H.Grid.toWorld(bedCell)).Magnitude < 4), "hitbox gone")
end
World.reset({ Red = true })
check(model(team) and cracks() == 0 and count(team) == #BedModel.Specs, "rebuilt whole")
check(BedDecor.colorOf(team) == "gold", "rebuilt in the chosen colour")
check(#bedsFolder:GetChildren() == 1, "no leftovers")

-- Locked after 30 seconds
step(31)
pick(mine, "sky")
check(BedDecor.colorOf(team) == "gold", "too late")
local last
for _, message in H.sent do
	if message.name == "BedColor" and message.to == mine then
		last = message.args[1]
	end
end
check(last.pick == "gold" and last.color == "gold" and last.team == "Red", "told what is in use")

World.reset({})
check(#bedsFolder:GetChildren() == 0, "all cleaned up")

check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
