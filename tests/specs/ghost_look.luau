-- Ghost looks: each ghost is dressed once, stays untouchable, and carries its team for the clients.
local process = require("@lune/process")
local H = require("../harness")
local check, step, Config = H.check, H.step, H.Config
local Ghosts, Round = H.load(H.server.Ghosts), H.Round

Round.setMode("trios")
local players = {}
for id = 1, 8 do
	players[id] = H.join(id)
end
step(Config.Match.CountdownSeconds + 0.5)
check(Round.phase() == "Playing", "match started")

local dead
for _, player in players do
	if Round.teamOf(player) == "Red" then
		dead = player
		break
	end
end
Round.breakBed("Red", players[1])
dead.Character.Humanoid.Health = 0
step(Config.Ghosts.Delay + 0.5)
local model = Ghosts.get(dead).root.Parent
check(model:GetAttribute("Team") == "Red", "team written on the model")

local function count()
	local parts = {}
	for _, item in model:GetDescendants() do
		parts[item.ClassName] = (parts[item.ClassName] or 0) + 1
		if item.ClassName == "Part" then
			check(item.Anchored and not item.CanCollide and not item.CanTouch and not item.CanQuery, item.Name)
		end
	end
	return parts
end
local first = count()
check(first.PointLight == 1 and first.ParticleEmitter == 1, "glow and motes")
check(model:FindFirstChild("Mouth") and model:FindFirstChild("Arm"), "has a face and arms")
step(2)
check(count().Part == first.Part, "dressed only once")
check(#H.warnings == 0, table.concat(H.warnings, "\n"))
print("ghost look test passed")
process.exit(0)
