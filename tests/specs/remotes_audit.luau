-- The security review of every remote a client can fire: hostile arguments, the gaps it found, and proof that
-- the Studio-only doorways stay shut on a live server (the harness answers IsStudio with false).
local process = require("@lune/process")
local fs = require("@lune/fs")
local H = require("../harness")
local Vector3, check, step, send, moveTo, Grid = H.Vector3, H.check, H.step, H.send, H.moveTo, H.Grid

-- A new client remote must be added here, and so reviewed.
local CLIENT = { "Swing", "Place", "Break", "Buy", "UseAbility", "SelectKit", "Equip", "Shoot", "UseItem", "GiveRed" }
for _, name in
	{ "VoteMode", "VoteMap", "SetPractice", "PickBedColor", "GhostMove", "GhostPing", "GhostSpook", "UnlockKit" }
do
	table.insert(CLIENT, name)
end
for _, name in { "BuyCosmetic", "WearCosmetic", "Queue", "Ready", "LobbyPractice" } do
	table.insert(CLIENT, name)
end
local source = fs.readFile("src/shared/Net.luau")
local top =
	source:sub(source:find("-- client to server", 1, true) :: number, source:find("-- server to client", 1, true))
local listed = 0
for name in top:gmatch('\n%s*"(%w+)"') do
	listed += 1
	check(table.find(CLIENT, name), `{name} has not been reviewed`)
end
check(listed == #CLIENT, `{listed} client remotes listed, {#CLIENT} reviewed`)

H.Round.setMode("solos")
local a, b = H.join(1), H.join(2)
step(H.Config.Match.CountdownSeconds + 1)

-- Every remote takes rubbish in every argument without an error, a warning or a change of fortune
local nan, huge = 0 / 0, math.huge
local rubbish = {
	n = 0,
}
for _, value in
	{
		nan,
		huge,
		-huge,
		-1,
		0.5,
		1e300,
		"",
		string.rep("x", 100000),
		"__index",
		true,
		{},
		{ {} },
		H.newInstance("Part"),
		Vector3.new(nan, nan, nan),
		Vector3.new(huge, 0, 0),
		Vector3.new(1e300, 1, 1),
		Vector3.zero,
	} :: { any }
do
	rubbish.n += 1
	rubbish[rubbish.n] = value
end
local before = H.Roster.get(a).inventory
local silver, arrows = before.resources.silver, before.items.arrows
for _, name in CLIENT do
	send(a, name)
	for i = 1, rubbish.n do
		local value = rubbish[i]
		send(a, name, value, value, value)
		send(a, name, "bow", value)
		send(a, name, "pearl", value)
		send(a, name, 2, value)
	end
	step(0.2)
end
check(#H.warnings == 0, `rubbish caused warnings: {H.warnings[1]}`)
check(before.resources.silver == silver and before.items.arrows == arrows, "rubbish changed the inventory")

-- Thorns are an attack: they end spawn protection like a swing or a shot
step(1)
local state = H.Roster.get(a)
state.kit = "bramble"
state.cooldowns.ability = 0
state.protectedUntil = os.clock() + 1e9
moveTo(a, Grid.standing(H.Map.Bases[1].shop))
local used = #H.sent
send(a, "UseAbility", Vector3.new(1, 0, 0))
local worked = false
for i = used + 1, #H.sent do
	worked = worked or H.sent[i].name == "AbilityUsed"
end
check(worked, "bramble could not be used here")
check(state.protectedUntil == 0, "bramble kept spawn protection")

-- Studio-only doorways stay shut on a live server
check(H.services.ServerStorage:FindFirstChild("StudioDebug") == nil, "StudioDebug exists on a live server")
check(H.services.ReplicatedStorage:FindFirstChild("TwoPlayerDriver") == nil, "the test driver exists on a live server")
local GhostDebug = H.load(H.server.GhostDebug)
check(not GhostDebug.force(a) and not GhostDebug.teammate(a) and not GhostDebug.payGhost(a), "GhostDebug worked")

print("remotes_audit: ok")
process.exit(0)
