-- A ranked match: no kits, equal teams, no practice; ordinary matches as before.
local process = require("@lune/process")
local H = require("../harness")
local Config, check, step, send, join, leave = H.Config, H.check, H.step, H.send, H.join, H.leave
local Round, Roster, Vector3, workspace = H.Round, H.Roster, H.Vector3, H.workspace
local Profiles = H.load(H.server.Profiles)
local Queue = H.load(H.shared.Rules.Queue)

local function abilityUses()
	local count = 0
	for _, message in H.sent do
		if message.name == "AbilityUsed" then
			count += 1
		end
	end
	return count
end
local function out(name)
	local folder = workspace:FindFirstChild(name)
	return if folder then #folder:GetChildren() else 0
end
local function startMatch()
	step(Config.Match.CountdownSeconds + 1)
	check(Round.phase() == "Playing", "match started")
end
local function endMatch(loser)
	loser.Character.HumanoidRootPart.Position = Vector3.new(0, -500, 0)
	for _, team in H.lastState().teams do
		if team.id == Round.teamOf(loser) then
			Round.breakBed(team.id, loser)
		end
	end
	step(Config.Match.EndedSeconds + 10)
end
local function ability(player, kit)
	Roster.get(player).kit = kit
	Roster.get(player).cooldowns.ability = 0
	send(player, "UseAbility", Vector3.new(1, 0, 0))
end

-- An ordinary match, unchanged: kits are chosen, saved, and work.
local a, b = join(1), join(2)
step(1)
send(a, "SelectKit", "gust")
step(1)
check(Roster.get(a).kit == "gust", "ordinary: kit chosen")
check(Profiles.get(a).kit == "gust", "ordinary: kit saved")
startMatch()
check(not H.lastState().practice and not workspace:GetAttribute("Ranked"), "ordinary match")
step(1)
ability(a, "quartermaster")
check(abilityUses() == 1 and out("Pennants") == 1, "ordinary: ability works")
ability(b, "stalwart")
check(abilityUses() == 2, "ordinary: guard")
endMatch(b)
check(Round.phase() == "Countdown" or Round.phase() == "Waiting", "back in the lobby")

-- Ranked.
Round.ranked = true
send(a, "SelectKit", "mender")
send(a, "SelectKit", "bulwark")
step(1)
check(Roster.get(a).kit ~= "mender" and Profiles.get(a).kit == "gust", "no choosing, saved kit kept")
startMatch()
check(out("Pennants") == 0 and not H.lastState().practice, "nothing carried over")
step(1)
local uses, blocks = abilityUses(), #workspace.Blocks:GetChildren()
for _, kit in { "gust", "bulwark", "mender", "lookout", "bramble", "trestle", "stalwart", "quartermaster" } do
	a.Character.Humanoid.Health = 50
	a.Character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
	ability(a, kit)
	step(0.3)
	check(a.Character.Humanoid.Health == 50, "no healing")
end
check(abilityUses() == uses and #workspace.Blocks:GetChildren() == blocks, "no ability does anything")
check(out("Pennants") == 0, "no pennant")
check(Profiles.get(a).kit == "gust", "saved kit still kept")
endMatch(b)

-- The other side gone at the last moment: never a practice match.
leave(b)
step(1)
Round.plan = function()
	return { [a.UserId] = Config.Teams[1].Id }, "solos"
end
b = join(2)
step(Config.Match.CountdownSeconds + 0.5)
check(Round.phase() == "Ended" and H.lastState().winner == nil, "one side: ended without a winner")
step(Config.Match.EndedSeconds + 0.5)

-- The plan beats the votes.
Round.plan = function()
	return { [a.UserId] = Config.Teams[1].Id, [b.UserId] = Config.Teams[2].Id }, "doubles"
end
Round.setMap("Skyline")
Round.fixedMap = "Skyline"
step(1)
send(a, "VoteMode", "quints")
send(a, "VoteMap", "Orbit")
startMatch()
check(Round.mode().Id == "doubles" and H.Map.Id == "Skyline", "planned mode and map")
endMatch(b)
Round.plan, Round.fixedMap, Round.ranked = nil, nil, false

-- The queue only makes level ranked teams; casual may differ by one.
local settings = {
	modes = Config.Modes,
	teams = #Config.Teams,
	minPlayers = 2,
	smallAfter = 10,
	window = 100,
	widen = 8,
}
local function formed(kind, count)
	local groups = {}
	for i = 1, count do
		groups[i] = { key = tostring(i), players = { i }, kind = kind, mode = "doubles", rating = 1000, joined = 0 }
	end
	return Queue.form(groups, 60, settings)
end
check(formed("casual", 3)[1].players == 3, "casual takes 2 v 1")
check(formed("ranked", 3)[1].players == 2, "ranked leaves the third waiting")
check(formed("ranked", 4)[1].players == 4, "ranked takes 2 v 2")

-- StudioRanked works in Studio only, and a tester alone gets a real match, not practice.
workspace:SetAttribute("StudioRanked", true)
leave(b)
step(1)
check(not Round.ranked, "ignored outside Studio")
rawset(H.services.RunService, "IsStudio", function()
	return true
end)
step(1)
check(Round.ranked and workspace:GetAttribute("Ranked") == true, "on in Studio")
b = join(2)
step(1)
leave(b)
step(Config.Match.CountdownSeconds)
workspace:SetAttribute("StudioRanked", nil)
step(1)
check(Round.ranked == (Round.phase() == "Playing"), "never switches off halfway")

-- Switched on during a practice match: that one ends and the next is ranked.
step(Config.Match.EndedSeconds + 60)
leave(a)
leave(b)
step(Config.Match.EndedSeconds + 1)
a, b = join(1), join(2)
Round.plan = function()
	return { [a.UserId] = Config.Teams[1].Id }, "solos"
end
startMatch()
check(Round.isPractice() and not Round.ranked, "a practice match")
workspace:SetAttribute("StudioRanked", true)
step(Config.Match.EndedSeconds + Config.Match.CountdownSeconds + 2)
check(Round.ranked and Round.phase() == "Playing" and not Round.isPractice(), "practice makes way for ranked")

for _, warning in H.warnings do
	check(not warning:find("Signal listener") and not warning:find("Feature "), warning)
end
process.exit(0)
