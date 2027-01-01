-- Sound table, rate limiter, and who is sent which effect.
local fs = require("@lune/fs")
local process = require("@lune/process")
local H = require("../harness")
local check, step, send, moveTo = H.check, H.step, H.send, H.moveTo
local Config, Grid, Map = H.Config, H.Grid, H.Map
local World, Signals = H.load(H.server.World), H.load(H.server.Signals)
local Damage, Targets = H.load(H.server.Damage), H.load(H.server.Targets)
local Book = H.load(H.shared.SoundBook)
local FxLimit = H.load(H.shared.Rules.FxLimit)

-- The table: every event the client plays, every block, and only sounds that ship with Roblox
local FILES = {}
for _, name in
	{
		"action_falling.ogg",
		"action_footsteps_plastic.mp3",
		"action_get_up.mp3",
		"action_jump.mp3",
		"action_jump_land.mp3",
		"action_swim.mp3",
		"impact_explosion_03.mp3",
		"impact_water.mp3",
		"volume_slider.ogg",
	}
do
	FILES[name] = true
end
local TONES = { plain = true, deep = true, bright = true, hall = true, crunch = true, air = true }
for name, entry in Book do
	check(entry.Priority > 0 and entry.Gap > 0 and #entry.Layers > 0, `{name} is complete`)
	check(#entry.Layers <= 8, `{name} can't use up every voice`)
	for _, layer in entry.Layers do
		check(FILES[layer.File], `{name}: {layer.File} is not built in`)
		check(layer.Volume > 0 and layer.Volume <= 1, `{name} volume`)
		check(layer.Speed > 0.2 and layer.Speed < 4, `{name} speed`)
		check(layer.Length > 0 and layer.Length <= 3, `{name} length`)
		check(TONES[layer.Tone or "plain"], `{name} tone`)
	end
end
for _, kind in Config.BlockOrder do
	local proper = kind:sub(1, 1):upper() .. kind:sub(2)
	check(Book["Place" .. proper] and Book["Break" .. proper], `sounds for {kind}`)
	check(Book["Place" .. proper].Range and Book["Break" .. proper].Range, `{kind} sounds are positional`)
end
local source = fs.readFile("src/client/Features/SoundFx.luau")
for name in source:gmatch('SoundFx%.play%("(%a+)"%)') do
	check(Book[name], `client plays unknown sound {name}`)
end

-- The limiter
local limit = FxLimit.new(2, 3)
check(limit:take(10) and limit:take(10) and limit:take(10), "burst")
check(not limit:take(10), "then stops")
check(limit:take(10.5), "refills")
check(not limit:take(10.5), "only one")
check(not limit:take(9), "a clock going backwards adds nothing")

-- Who hears what
local function fx(name, from)
	local found = {}
	for i = from, #H.sent do
		local message = H.sent[i]
		if message.name == "Effect" and message.args[1] == name then
			table.insert(found, message)
		end
	end
	return found
end

H.Round.setMode("solos")
local a, b, c = H.join(1), H.join(2), H.join(3)
local mark = #H.sent + 1
step(Config.Match.CountdownSeconds + 1)
check(#fx("FxMatchStart", mark) == 1, "match start")
local teamA, teamB = H.Round.teamOf(a), H.Round.teamOf(b)

-- Block effects only reach those within earshot
local cell = { x = 1, y = 1, z = 7 }
moveTo(a, Grid.toWorld(cell) + H.Vector3.new(9, 0, 0))
moveTo(b, Grid.toWorld(cell) + H.Vector3.new(0, 0, 30))
moveTo(c, H.Vector3.new(0, 30, -400))
mark = #H.sent + 1
check(World.place(cell, "clay", teamA), "placed")
local placed = fx("FxBlockPlaced", mark)
check(#placed == 2, `near players only, got {#placed}`)
check(placed[1].args[2].kind == "clay" and placed[1].args[2].team == teamA, "kind and team")

-- A wall of blocks is throttled
mark = #H.sent + 1
for x = -8, 8 do
	World.place({ x = x, y = 1, z = 8 }, "clay", teamA)
end
local burst = #fx("FxBlockPlaced", mark)
check(burst > 0 and burst <= 16, `placement messages are capped, got {burst}`)
step(2)
mark = #H.sent + 1
for x = -8, 8 do
	World.damage({ x = x, y = 1, z = 8 }, 1000, teamB)
end
burst = #fx("FxBlockBroken", mark)
check(burst > 0 and burst <= 24, `break messages are capped, got {burst}`)

-- Refused and junk requests make no noise
mark = #H.sent + 1
send(a, "Place", H.Vector3.new(400, 400, 400), "clay")
send(a, "Place", H.Vector3.new(0 / 0, 1, 8), "clay")
send(a, "Break", H.Vector3.new(0, 0, 8))
check(#fx("FxBlockPlaced", mark) == 0 and #fx("FxBlockBroken", mark) == 0, "nothing happened")

-- Being hit: the victim alone, and not on every one of a flurry
step(Config.Combat.SpawnProtection + 1)
mark = #H.sent + 1
for _ = 1, 5 do
	Damage.apply({ target = Targets.ofPlayer(b), base = 1, source = "sword", attacker = a, team = teamA })
end
local struck = fx("FxStruck", mark)
check(#struck == 2 and struck[1].to == b, `victim hears it, limited, got {#struck}`)

-- Kills go to the killer only
mark = #H.sent + 1
Signals.PlayerDied.fire(b, a.UserId, false)
Signals.PlayerDied.fire(b, nil, false)
Signals.PlayerDied.fire(b, b.UserId, false)
local kills = fx("FxKill", mark)
check(#kills == 1 and kills[1].to == a, "one kill sound, for the killer")

-- Vent launch, once per launch
mark = #H.sent + 1
moveTo(a, Grid.toWorld(Map.Vents[1]))
step(0.3)
check(#fx("FxVent", mark) >= 1, "vent heard")
local first = #fx("FxVent", mark)
a.Character.HumanoidRootPart.AssemblyLinearVelocity = H.Vector3.new(0, Config.VentSpeed, 0)
step(0.2)
check(#fx("FxVent", mark) == first, "not repeated within the cooldown")
moveTo(a, H.Vector3.new(0, 30, 40))
a.Character.HumanoidRootPart.AssemblyLinearVelocity = H.Vector3.zero

-- Hitting a bed: only those close by see and hear it
local struckBed
for _, base in Map.Bases do
	if base.team == teamB then
		struckBed = base.bed[1]
	end
end
moveTo(a, Grid.toWorld(struckBed) + H.Vector3.new(6, 0, 0))
moveTo(b, H.Vector3.new(0, 300, 0))
step(0.2)
mark = #H.sent + 1
World.damage(struckBed, 12, teamA)
step(0.2)
local hits = fx("FxBedHit", mark)
check(#hits == 1 and hits[1].to == a, `those nearby only, got {#hits}`)
check(hits[1] and hits[1].args[2].team == teamB, "whose bed")
step(1)
check(#fx("FxBedHit", mark) == 1, "once per blow")

-- A broken bed: everyone, and each knows whether it was theirs
mark = #H.sent + 1
H.Round.breakBed(teamB, a)
local beds = fx("FxBedBroken", mark)
check(#beds == 3, "everyone is told")
for _, message in beds do
	check(message.args[2].mine == (message.to == b), "own team flagged")
end
check(#fx("FxBedBurst", mark) == 3, "burst for all")
check(#fx("FxBedCollapse", mark) == 0, "not a collapse")

-- Collapse is announced once, however many beds fall
mark = #H.sent + 1
step(Config.Match.BedsCollapseAt)
check(#fx("FxBedCollapse", mark) == 3, `one collapse message each, got {#fx("FxBedCollapse", mark)}`)
check(#fx("FxBedBroken", mark) == 0, "no per-bed announcement")

-- Winner and loser
mark = #H.sent + 1
Signals.MatchEnded.fire(teamA)
local ends = fx("FxMatchEnd", mark)
check(#ends == 3, "everyone in the match")
for _, message in ends do
	check(message.args[2].won == (message.to == a), "winner flagged")
end
mark = #H.sent + 1
Signals.MatchEnded.fire(nil)
check(#fx("FxMatchEnd", mark) == 0, "a draw is silent")

H.leave(c)
Signals.WorldReset.fire()
check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
