-- Bots, practice courses, the alarm area, orbs and ghosts on maps shaped nothing like Updraft.
local process = require("@lune/process")
local H = require("../harness")
local Maps = require("../stubs/TestMaps")
local check, step, send, Grid, Config, Map, Vector3 = H.check, H.step, H.send, H.Grid, H.Config, H.Map, H.Vector3

local World = H.load(H.server.World)
local Course = H.load(H.shared.Rules.PracticeCourse)
local Island = H.load(H.shared.Rules.Island)
local Walk = H.load(H.shared.Rules.Walk)
local OrbPath = H.load(H.shared.Rules.OrbPath)

local function solidAt(position)
	return World.at(Grid.toCell(position)) ~= nil
end
local function solid(x, y, z)
	for _, base in Map.Bases do
		local shop = base.shop
		if x == shop.x and z == shop.z and (y == shop.y or y == shop.y + 1) then
			return true
		end
	end
	return World.at({ x = x, y = y, z = z }) ~= nil
end

-- Enough of the engine to walk bots about: rays stop at blocks, and Move is remembered.
H.methods.Raycast = function(_, from, direction)
	local steps = math.ceil(direction.Magnitude / 0.5)
	for i = 0, steps do
		local at = from + direction * (i / math.max(steps, 1))
		if solidAt(at) then
			return { Position = at, Normal = Vector3.new(0, 1, 0) }
		end
	end
	return nil
end
H.methods.Move = function(self, direction)
	self.MoveDirection = direction
end

local HALF = 0.9 -- studs from the middle of a body to its sides

-- A bot's feet are 3 studs below its root. Is any corner of the body inside something at this height?
local function hits(x, feet, z)
	for _, dx in { -HALF, HALF } do
		for _, dz in { -HALF, HALF } do
			for _, up in { 0.5, 4 } do
				local cell = Grid.toCell(Vector3.new(x + dx, feet + up, z + dz))
				if solid(cell.x, cell.y, cell.z) then
					return true
				end
			end
		end
	end
	return false
end

local function grounded(x, feet, z)
	local cell = Grid.toCell(Vector3.new(x, feet - 0.5, z))
	return solid(cell.x, cell.y, cell.z)
end

-- Walks every bot for one tick: slides along walls, hops single steps when asked, drops down short ledges.
local function walk(dt)
	local folder = H.workspace:FindFirstChild("Bots")
	for _, model in if folder then folder:GetChildren() else {} do
		local root, humanoid = model.HumanoidRootPart, model:FindFirstChildOfClass("Humanoid")
		local move = humanoid.MoveDirection
		if move and move.Magnitude > 0 then
			local at = root.Position
			-- Settle on to the block below, as gravity would have.
			local feet = math.floor((at.Y - 4.5) / Config.CellSize + 0.25) * Config.CellSize + 1.5
			check(not hits(at.X, feet, at.Z), `{Map.Id}: a bot is inside a block at {tostring(at)}`)
			local far = move * (humanoid.WalkSpeed * dt)
			local x, z = at.X, at.Z
			for _, try in { Vector3.new(far.X, 0, 0), Vector3.new(0, 0, far.Z) } do
				local nx, nz = x + try.X, z + try.Z
				if not hits(nx, feet, nz) then
					x, z = nx, nz
				elseif humanoid.Jump and not hits(nx, feet + Config.CellSize, nz) then
					x, z, feet = nx, nz, feet + Config.CellSize
				end
			end
			local drop = 0
			-- Any part of the body still over a ledge holds it up.
			local function held()
				for _, dx in { -HALF, 0, HALF } do
					for _, dz in { -HALF, 0, HALF } do
						if grounded(x + dx, feet, z + dz) then
							return true
						end
					end
				end
				return false
			end
			while not held() and drop < 3 do
				feet -= Config.CellSize
				drop += 1
			end
			check(drop < 3, `{Map.Id}: a bot walked off an edge at {tostring(at)}`)
			root.Position = Vector3.new(x, feet + 3, z)
		end
		humanoid.Jump = false
	end
end

local function run(seconds, until_)
	for _ = 1, math.ceil(seconds / 0.1) do
		step(0.1)
		walk(0.1)
		if until_ and until_() then
			return true
		end
	end
	return false
end

local function last(name)
	for i = #H.sent, 1, -1 do
		if H.sent[i].name == name then
			return H.sent[i].args[1]
		end
	end
	return nil
end

-- The straight-line pieces, without the server ---------------------------------------
local function grid(ground, walls)
	return function(x, y, z)
		if y == 0 then
			return ground(x, z)
		end
		return y > 0 and y <= (walls(x, z) or 0)
	end
end
local field = grid(function(x, z)
	return math.abs(x) <= 8 and math.abs(z) <= 8 and not (x >= 2 and z == 3) -- a slit
end, function(x, z)
	if math.abs(x) > 8 then
		return nil
	end
	return if z == 0 and x >= -6 then 3 elseif z == -4 then 1 else nil
end)
local from = { x = 0, y = 1, z = 2 }
check(Walk.line(field, from, 0, -2, 0.3) == nil, "not through a wall")
check(Walk.line(field, from, 0, 6, 0.3) == 1, "over open ground")
check(Walk.line(field, { x = 4, y = 1, z = 2 }, 4, 6, 0.3) == nil, "not over a gap")
check(Walk.line(field, { x = 0, y = 1, z = -2 }, 0, -6, 0.3) == 1, "hops a one block wall")
local around = Walk.path(field, from, { x = 0, y = 1, z = -2 }, 2000)
check(around ~= nil, "found a way round")
local at, leftmost = from, 0
for _, cell in around do
	check(Walk.step(field, at.x, at.y, at.z, cell.x, cell.z) == cell.y, "every step can be taken")
	at, leftmost = cell, math.min(leftmost, cell.x)
end
check(leftmost <= -7 and math.abs(at.x) + math.abs(at.z + 2) <= 1, "round the end of the wall")
check(Walk.path(field, from, { x = 40, y = 1, z = 40 }, 2000) ~= nil, "gets as close as it can")
check(Walk.path(field, { x = 8, y = 1, z = 8 }, { x = 30, y = 1, z = 30 }, 2000) == nil, "nowhere closer to go")
local start, dx, dz = Walk.strip(field, { x = 0, y = 1, z = 1 }, 6, 6)
check(start ~= nil, "finds a strip")
for i = 0, 5 do
	check(Walk.standable(field, start.x + dx * i, 1, start.z + dz * i), "strip is open")
end

-- The maps ----------------------------------------------------------------------------
local Catalog = H.load(H.shared.Maps.Catalog)
table.insert(Catalog, Maps.Keep)
table.insert(Catalog, Maps.Towers)

local Bots, Targets = H.load(H.server.Bots), H.load(H.server.Targets)
local Ghosts, GhostLife = H.load(H.server.Ghosts), H.load(H.server.Features.GhostLife)
local player

local function inventory()
	return H.Roster.get(player).inventory
end
local function set(...)
	step(1.1)
	send(player, "SetPractice", ...)
end
local function health()
	return player.Character.Humanoid.Health
end
local function heal()
	player.Character.Humanoid.Health = 100
	H.Roster.get(player).protectedUntil = 0
end

local function courses(team)
	for _, base in Map.Bases do
		local island = Island.new(Map.Boxes, base.bed, Map.Bounds, Config.Alarm.Margin, Config.Alarm.Headroom)
		for _, other in Map.Bases do
			local spawn = { x = other.spawn.x, y = 1, z = other.spawn.z }
			check(Island.contains(island, spawn) == (other == base), `{Map.Id}: alarm area is one island`)
		end
		check(not Island.contains(island, { x = 0, y = 1, z = 0 }), `{Map.Id}: the middle is not in it`)
		for _, cell in base.bed do
			check(Island.contains(island, cell), `{Map.Id}: the bed is in it`)
		end

		for _, cells in { 3, 4 } do
			local spot = Course.station(base, cells)
			check(Walk.standable(solid, spot.x, spot.y, spot.z), `{Map.Id}: station {cells} is in rock or air`)
			for _, bed in base.bed do
				check(math.abs(spot.x - bed.x) + math.abs(spot.z - bed.z) >= cells, `{Map.Id}: station on the bed`)
			end
			local ideal = Course.inFront(base, cells)
			check(math.abs(spot.x - ideal.x) + math.abs(spot.z - ideal.z) <= 8, `{Map.Id}: station far away`)
			check(spot ~= base.spawn, `{Map.Id}: no station was found`)
		end

		-- Home, the middle and the others.
		check(Course.over(Grid.standing(base.spawn), base.team), "over your own base")
		check(not Course.arrived(Grid.standing(base.spawn), base.team), "home is not the finish")
		for _, other in Map.Bases do
			if other ~= base then
				check(not Course.over(Grid.standing(other.spawn), base.team), "another base is not yours")
				check(Course.arrived(Grid.standing(other.spawn), base.team), "another base finishes")
			end
		end
	end
	local base = H.baseOf(team)
	check(not Course.over(Grid.standing({ x = 0, y = 1, z = 0 }), team), "the middle is not yours")
end

local function bridging(team)
	local base = H.baseOf(team)
	set("bridging")
	check(H.near(H.rootOf(player).Position, Grid.standing(base.spawn)), "taken to own base")
	local out = Course.inFront(base, 12)
	H.moveTo(player, Grid.toWorld(out) + Vector3.new(0, 30, 0))
	step(1)
	check(last("Practice").elapsed ~= nil and last("Practice").last == nil, "timer runs")
	-- The old middle of the map is thin air on some maps.
	local red
	for _, spot in Map.Generators do
		if spot.resource == "red" then
			red = spot.cell
		end
	end
	H.moveTo(player, Grid.standing(red))
	step(0.2)
	check(last("Practice").last ~= nil, `{Map.Id}: reaching the red diamonds finishes`)
end

local function fight(team)
	local base, enemy = H.baseOf(team), if team == "Red" then "Blue" else "Red"
	local enemyBase = H.baseOf(enemy)

	set("pvp", "hard")
	check(Bots.count() == 1, "one bot")
	heal()
	check(
		run(25, function()
			return health() < 100
		end),
		`{Map.Id}: the fighter never reaches you`
	)
	set("free")
	step(Config.Practice.RespawnSeconds + 1)

	set("beds", "clay")
	check(Bots.count() == 1, "one defender")
	heal()
	check(
		run(25, function()
			return health() < 100
		end),
		`{Map.Id}: the defender never reaches you`
	)
	local model = H.workspace.Bots:GetChildren()[1]
	H.moveTo(player, Grid.standing(base.spawn))
	local home = Grid.toWorld(enemyBase.bed[1])
	check(
		run(25, function()
			local off = model.HumanoidRootPart.Position - home
			return Vector3.new(off.X, 0, off.Z).Magnitude < 8
		end),
		`{Map.Id}: the defender never gets home`
	)
	set("free")
	check(Bots.count() == 0, "clean")
end

-- From all over the base, a bot must get to you: round walls, over steps, never off the side.
local function chases(team)
	local base = H.baseOf(team)
	heal()
	H.moveTo(player, Grid.standing(base.spawn))
	local cells = Walk.flood(solid, base.spawn, 2000)
	local tried = 0
	for i = 1, #cells, math.ceil(#cells / 12) do
		local cell = cells[#cells - i + 1]
		local spot = Grid.standing(cell)
		if (spot - Grid.standing(base.spawn)).Magnitude > 12 then
			tried += 1
			local id = Bots.spawn({ team = "Nobody", position = spot, level = "hard", role = "fighter" })
			local bot = Targets.find(id)
			heal()
			check(
				run(20, function()
					local off = bot.root.Position - H.rootOf(player).Position
					return off.Magnitude <= Config.Combat.Reach and health() < 100
				end),
				`{Map.Id}: stuck coming from {cell.x},{cell.y},{cell.z}`
			)
			Bots.remove(id)
		end
	end
	check(tried >= 6, "tried enough places")
end

local function extras(team)
	local region = OrbPath.region(Map.Bounds, Config.CellSize)
	local clear = 0
	for seed = 1, 200 do
		local path = OrbPath.new(region, seed)
		if OrbPath.clear(path, Map.Boxes, Config.CellSize) then
			clear += 1
			for age = 0, 40 do
				check(not solidAt(Vector3.new(OrbPath.at(path, age))), `{Map.Id}: a clear orb is inside rock`)
			end
		end
	end
	check(clear > 100, `{Map.Id}: too few places for orbs`)

	-- A bot asked for inside a wall, or out over nothing near the ground, is put somewhere it can stand.
	for _, box in Map.Boxes do
		if box.min.y == 1 then
			local inside = Grid.standing({ x = box.min.x, y = 1, z = box.min.z })
			local id = Bots.spawn({ team = "Nobody", position = inside, level = "easy", role = "fighter" })
			local position = Targets.find(id).root.Position
			-- Grid.standing puts a root 1.5 studs above the middle of its cell.
			local cell = Grid.toCell(position - Vector3.new(0, 3, 0))
			check(Walk.standable(solid, cell.x, cell.y, cell.z), `{Map.Id}: spawned in rock at {tostring(position)}`)
			Bots.remove(id)
		end
	end

	check(GhostLife.force(player), "made a ghost")
	local ghost = Ghosts.get(player)
	check(ghost.root.Position.Y > 0, "ghost appears above the ground")
end

player = H.join(1)
-- The invented maps, then every real one. One only: lune run tests/specs/anymap Skyline
local ids = process.args[1] and { process.args[1] } or {}
if #ids == 0 then
	for _, map in Catalog do
		table.insert(ids, if map.Id == "Keep" or map.Id == "Towers" then nil else map.Id)
	end
	table.insert(ids, "Keep")
	table.insert(ids, "Towers")
end
for _, id in ids do
	check(H.Round.setMap(id), id)
	-- A live server waits for two players, so let the start see one twice: one member, one team.
	local getPlayers = H.methods.GetPlayers
	H.methods.GetPlayers = function()
		return { player, player }
	end
	step(Config.Match.CountdownSeconds + 1)
	H.methods.GetPlayers = getPlayers
	check(H.Round.isPractice(), "practice")
	local team = H.Round.teamOf(player)
	step(Config.Combat.SpawnProtection + 0.5)
	courses(team)
	bridging(team)
	fight(team)
	chases(team)
	extras(team)
	check(#H.warnings == 0, table.concat(H.warnings, "\n"))
	print(`{id} ok`)
	-- Back to the lobby for the next one.
	H.Round.endPractice()
	step(Config.Match.EndedSeconds + 0.5)
end
process.exit(0)
