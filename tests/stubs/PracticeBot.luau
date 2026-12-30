-- Stands in for src/server/Bots in the practice spec: bots are targets that just stand there.
local Targets = require(script.Parent.Targets)

local Bots = { requests = {}, alive = {}, nextId = -100 }

function Bots.spawn(request)
	local id = Bots.nextId
	Bots.nextId -= 1
	local humanoid, root = Instance.new("Humanoid"), Instance.new("Part")
	humanoid.MaxHealth, humanoid.Health = 100, 100
	root.Position, root.AssemblyLinearVelocity = request.position, Vector3.zero
	Bots.alive[id] = { humanoid = humanoid, root = root }
	table.insert(Bots.requests, request)
	Targets.addBot(id, function()
		return {
			id = id,
			name = "Bot",
			team = request.team,
			humanoid = humanoid,
			root = root,
			armor = 1,
			isProtected = false,
			hitBy = function() end,
		}
	end)
	return id
end

function Bots.remove(id)
	Bots.alive[id] = nil
	Targets.removeBot(id)
end

function Bots.clear()
	for id in Bots.alive do
		Bots.remove(id)
	end
end

function Bots.count()
	local count = 0
	for _ in Bots.alive do
		count += 1
	end
	return count
end

return Bots
