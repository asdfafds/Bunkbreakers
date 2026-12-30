-- Plays whole matches with the real server scripts inside a small stand-in for Roblox.
-- It checks our logic and catches runtime errors. It does not simulate physics, networking or prediction.
-- Run with: lune run tests/server
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local now = 100
local timers = {}

local function newSignal()
	local handlers = {}
	local signal = {}
	function signal:Connect(fn)
		table.insert(handlers, fn)
	end
	function signal:Once(fn)
		local fired = false
		table.insert(handlers, function(...)
			if not fired then
				fired = true
				fn(...)
			end
		end)
	end
	function signal:Fire(...)
		for _, fn in table.clone(handlers) do
			fn(...)
		end
	end
	return signal
end

-- Instances -------------------------------------------------------------
local EVENTS = {
	OnServerEvent = true,
	Died = true,
	CharacterAdded = true,
	PlayerAdded = true,
	PlayerRemoving = true,
	Heartbeat = true,
}
local methods = {}
local meta = {}
local data = setmetatable({}, { __mode = "k" })
local function newInstance(className, name)
	local self = setmetatable({}, meta)
	data[self] = { props = { ClassName = className, Name = name or className }, children = {}, events = {} }
	return self
end
function meta.__index(self, key)
	local d = data[self]
	if methods[key] then
		return methods[key]
	elseif d.props[key] ~= nil then
		return d.props[key]
	elseif EVENTS[key] then
		d.events[key] = d.events[key] or newSignal()
		return d.events[key]
	end
	return methods.FindFirstChild(self, key)
end
function meta.__newindex(self, key, value)
	local d = data[self]
	if key == "Parent" then
		local old = d.props.Parent
		if old then
			table.remove(data[old].children, table.find(data[old].children, self))
		end
		if value then
			table.insert(data[value].children, self)
		end
	end
	local before = d.props[key]
	d.props[key] = value
	if key == "Health" and before and before > 0 and value <= 0 then
		self.Died:Fire()
	end
end
function methods.FindFirstChild(self, name)
	for _, child in data[self].children do
		if data[child].props.Name == name then
			return child
		end
	end
	return nil
end
methods.WaitForChild = methods.FindFirstChild
function methods.FindFirstChildOfClass(self, className)
	for _, child in data[self].children do
		if data[child].props.ClassName == className then
			return child
		end
	end
	return nil
end
function methods.GetChildren(self)
	return table.clone(data[self].children)
end
function methods.IsA(self, className)
	return className == self.ClassName or (className == "BasePart" and self.ClassName == "Part")
end
function methods.Destroy(self)
	self.Parent = nil
end
function methods.TakeDamage(self, amount)
	self.Health = math.max(0, self.Health - amount)
end
function methods.ChangeState() end
function methods.PivotTo(self, cframe)
	self.HumanoidRootPart.Position = cframe.Position
end
function methods.Raycast()
	return nil
end
function methods.GetPartBoundsInBox()
	return {}
end
local sent = {}
function methods.FireClient(self, player, ...)
	table.insert(sent, { name = self.Name, to = player, args = { ... } })
end
function methods.FireAllClients(self, ...)
	table.insert(sent, { name = self.Name, args = { ... } })
end

-- Services ----------------------------------------------------------------
local playerList = {}
local services = {}
for _, name in { "Players", "ReplicatedStorage", "RunService", "Teams" } do
	services[name] = newInstance(name)
end
function methods.GetPlayers()
	return table.clone(playerList)
end
function methods.GetPlayerByUserId(_, id)
	for _, player in playerList do
		if player.UserId == id then
			return player
		end
	end
	return nil
end
function methods.IsServer()
	return true
end
function methods.IsStudio()
	return false
end
function methods.GetService(_, name)
	return assert(services[name], name)
end
function methods.LoadCharacterAsync(self)
	local character = newInstance("Model", self.Name)
	local humanoid = newInstance("Humanoid")
	humanoid.MaxHealth, humanoid.Health = 100, 100
	humanoid.Parent = character
	local root = newInstance("Part", "HumanoidRootPart")
	root.Position, root.AssemblyLinearVelocity = Vector3.zero, Vector3.zero
	root.Parent = character
	self.Character = character
	self.CharacterAdded:Fire(character)
end
local game, workspace = newInstance("DataModel"), newInstance("Workspace")
workspace.AuthorityMode = roblox.Enum.AuthorityMode and roblox.Enum.AuthorityMode.Server or "Server"

-- Modules -------------------------------------------------------------------
local function mount(path, parent, name)
	local node = newInstance("Folder", name)
	node.Parent = parent
	for _, file in fs.readDir(path) do
		if fs.isDir(`{path}/{file}`) then
			mount(`{path}/{file}`, node, file)
		else
			local module = newInstance("ModuleScript", (file:gsub("%.luau$", ""):gsub("%.server$", "")))
			module.File = `{path}/{file}`
			module.Parent = node
		end
	end
	return node
end
mount("src/shared", services.ReplicatedStorage, "Shared")
local server = mount("src/server", nil, "Server")

local cache = {}
local load
local function resolve(script, target)
	if type(target) ~= "string" then
		return target
	end
	local at = script.Parent
	for part in target:gmatch("[^/]+") do
		if part == ".." then
			at = at.Parent
		elseif part ~= "." then
			at = assert(at:FindFirstChild(part), target)
		end
	end
	return at
end
local fakeTask = {
	spawn = function(fn, ...)
		coroutine.wrap(fn)(...)
	end,
	delay = function(seconds, fn)
		table.insert(timers, { at = now + seconds, fn = fn })
	end,
	wait = function()
		error("task.wait is not expected here")
	end,
}
function load(module)
	if not cache[module] then
		local env = {
			game = game,
			workspace = workspace,
			script = module,
			task = fakeTask,
			os = setmetatable({
				clock = function()
					return now
				end,
			}, { __index = os }),
			Instance = { new = newInstance },
			OverlapParams = {
				new = function()
					return {}
				end,
			},
			RaycastParams = {
				new = function()
					return {}
				end,
			},
			typeof = function(value)
				return if roblox.Vector3
						and pcall(function()
							return value.Magnitude
						end)
						and type(value) == "userdata"
					then "Vector3"
					else type(value)
			end,
		}
		for _, name in { "Vector3", "CFrame", "Color3", "Enum", "UDim2", "BrickColor" } do
			env[name] = roblox[name]
		end
		env.Enum = setmetatable({}, {
			__index = function(_, enum)
				return setmetatable({}, {
					__index = function(_, item)
						return `{enum}.{item}`
					end,
				})
			end,
		})
		workspace.AuthorityMode = "AuthorityMode.Server"
		env.require = function(target)
			return load(resolve(module, target))
		end
		local chunk = luau.load(fs.readFile(module.File), { debugName = module.File, environment = env })
		cache[module] = { chunk() }
	end
	return cache[module][1]
end

-- Helpers ---------------------------------------------------------------------
local shared = services.ReplicatedStorage.Shared
local Config = load(shared.Config)
local Grid = load(shared.Grid)
local Map = load(shared.Maps.Updraft)
local Roster = load(server.Roster)
local Round = load(server.Round)
load(server.Main)
local remotes = services.ReplicatedStorage.Remotes

local function step(seconds)
	for _ = 1, math.ceil(seconds / 0.1) do
		now += 0.1
		services.RunService.Heartbeat:Fire(0.1)
		for i = #timers, 1, -1 do
			if timers[i].at <= now then
				table.remove(timers, i).fn()
			end
		end
	end
end
local function join(id)
	local player = newInstance("Player", `P{id}`)
	player.UserId, player.DisplayName = id, `P{id}`
	player.Parent = services.Players
	table.insert(playerList, player)
	services.Players.PlayerAdded:Fire(player)
	return player
end
local function leave(player)
	services.Players.PlayerRemoving:Fire(player)
	table.remove(playerList, table.find(playerList, player))
	player.Parent = nil
end
local function send(player, remote, ...)
	remotes[remote].OnServerEvent:Fire(player, ...)
end
local function moveTo(player, position)
	player.Character.HumanoidRootPart.Position = position
end
local function rootOf(player)
	return player.Character.HumanoidRootPart
end
local function baseOf(team)
	for _, base in Map.Bases do
		if base.team == team then
			return base
		end
	end
	error(team)
end
local function vec(cell)
	return Vector3.new(cell.x, cell.y, cell.z)
end
local function lastState()
	for i = #sent, 1, -1 do
		if sent[i].name == "MatchState" then
			return sent[i].args[1]
		end
	end
	return nil
end
local function check(condition, label)
	if not condition then
		error(label, 2)
	end
end
local function near(a, b)
	return (a - b).Magnitude < 0.01
end

-- A full match ------------------------------------------------------------------
local a, b = join(1), join(2)
check(rootOf(a).Position.Y > 100, "players wait in the lobby")
send(a, "Place", Vector3.new(0, 1, 20), "wool") -- ignored before the match
send(a, "SelectKit", "gust")
send(a, "SelectKit", "nonsense")
check(Roster.get(a).kit == "gust", "kit choice")
step(Config.Match.CountdownSeconds + 1)
check(lastState().phase == "Playing", "match started")
local teamA, teamB = Round.teamOf(a), Round.teamOf(b)
check(teamA and teamB and teamA ~= teamB, "different teams")
local baseA, baseB = baseOf(teamA), baseOf(teamB)
check(near(rootOf(a).Position, Grid.standing(baseA.spawn)), "spawned in own base")

send(a, "SelectKit", "mender")
check(Roster.get(a).kit == "gust", "kit is locked during a match")

-- Generator and shop
moveTo(a, Grid.standing(baseA.generator))
step(10)
check(Roster.get(a).inventory.resources.iron >= 9, "collected iron")
moveTo(a, Vector3.new(0, 30, 0))
send(a, "Buy", "wool")
check(Roster.get(a).inventory.blocks.wool == 16, "cannot buy from far away")
moveTo(a, Grid.standing(baseA.shop))
send(a, "Buy", "wool")
check(Roster.get(a).inventory.blocks.wool == 32, "bought wool")
send(a, "Buy", { "junk" })
send(a, "Buy", nil)

-- Building: the first cell off the front of an island, 9 studs from the player
local edge = { x = baseA.bed[1].x, y = 0, z = baseA.bed[1].z }
local out = { x = -math.sign(edge.x), z = -math.sign(edge.z) }
edge.x += out.x * 5
edge.z += out.z * 5
moveTo(a, Grid.toWorld(edge) + Vector3.new(0, 5, 0))
step(1)
send(a, "Place", vec(edge), "wool")
check(Roster.get(a).inventory.blocks.wool == 31, "placed a block")
step(1)
send(a, "Place", vec(edge), "wool")
check(Roster.get(a).inventory.blocks.wool == 31, "refused block is not charged")
step(1)
send(a, "Place", vec(edge) + Vector3.new(0, 20, 0), "wool")
send(a, "Place", Vector3.new(0 / 0, 0, 0), "wool")
send(a, "Place", vec(edge), "bed")
send(a, "Place", "junk", 5)
check(Roster.get(a).inventory.blocks.wool == 31, "bad requests ignored")

-- Beds
local bedA, bedB = baseA.bed[1], baseB.bed[1]
moveTo(a, Grid.toWorld(bedA) + Vector3.new(0, 5, 0))
for _ = 1, 20 do
	step(0.3)
	send(a, "Break", vec(bedA))
end
local function bedUp(team)
	for _, info in lastState().teams do
		if info.id == team then
			return info.bed
		end
	end
	return nil
end
check(bedUp(teamA), "cannot break your own bed")
moveTo(a, Grid.toWorld(bedB) + Vector3.new(0, 5, 0))
for _ = 1, 50 do
	send(a, "Break", vec(bedB)) -- no time passes, so only the first counts
end
check(bedUp(teamB), "break cooldown holds")

-- Kill with the bed up: they come back, and the killer takes their iron
Roster.get(b).inventory.resources.iron = 25
local function kill(killer, victim)
	local limit = 0
	while victim.Character.Humanoid.Health > 0 do
		moveTo(killer, rootOf(victim).Position + Vector3.new(0, 0, 5))
		send(killer, "Swing", Vector3.new(0, 0, -1))
		send(killer, "Swing", Vector3.new(0, 0, -1)) -- spam is ignored
		step(0.5)
		limit += 1
		check(limit < 60, "kill took too long")
	end
	return limit
end
local ironBefore = Roster.get(a).inventory.resources.iron
moveTo(b, Vector3.new(0, 30, 0))
step(4)
local swings = kill(a, b)
check(swings == 6, `wood sword should need 6 hits, took {swings}`)
check(Roster.get(a).inventory.resources.iron >= ironBefore + 25, "killer takes resources")
check(lastState().members["2"].status == "respawning", "respawning")
step(Config.Match.RespawnSeconds + 0.5)
check(Round.activeTeam(b) == teamB, "came back")
check(near(rootOf(b).Position, Grid.standing(baseB.spawn)), "respawned at base")

-- Spawn protection
moveTo(a, rootOf(b).Position + Vector3.new(0, 0, 5))
send(a, "Swing", Vector3.new(0, 0, -1))
check(b.Character.Humanoid.Health == 100, "spawn protection")

-- Vent and ability
moveTo(a, Grid.standing(Map.Vents[1]))
step(0.1)
check(rootOf(a).AssemblyLinearVelocity.Y == Config.VentSpeed, "vent launches")
moveTo(a, Vector3.new(0, 60, 0))
rootOf(a).AssemblyLinearVelocity = Vector3.zero
send(a, "UseAbility", Vector3.new(1, 0, 0))
check(rootOf(a).AssemblyLinearVelocity.Y > 0, "gust launches")
rootOf(a).AssemblyLinearVelocity = Vector3.zero
send(a, "UseAbility", Vector3.new(1, 0, 0))
check(rootOf(a).AssemblyLinearVelocity.Y == 0, "ability cooldown")
Roster.get(b).kit = "bulwark"
moveTo(b, Grid.standing(baseB.bed[1]) + Vector3.new(0, 0, 0))
local before = #workspace.Blocks:GetChildren()
send(b, "UseAbility", vec(baseB.bed[1]))
check(#workspace.Blocks:GetChildren() > before, "rampart places blocks")
Roster.get(b).kit = "mender"
Roster.get(b).cooldowns.ability = 0
b.Character.Humanoid.Health = 50
send(b, "UseAbility", Vector3.new(1, 0, 0))
check(b.Character.Humanoid.Health == 85, "mend heals")

-- Bed broken, final kill, win, reset
moveTo(a, Grid.toWorld(bedB) + Vector3.new(0, 5, 0))
for _ = 1, 8 do
	step(0.3)
	send(a, "Break", vec(bedB))
end
check(not bedUp(teamB), "bed broken")
moveTo(b, Vector3.new(0, -60, 0)) -- into the void
step(0.2)
check(lastState().phase == "Ended" and lastState().winner == teamA, "last team wins")
step(Config.Match.EndedSeconds + 0.5)
check(#workspace.Blocks:GetChildren() == 0, "blocks cleared")
check(rootOf(a).Position.Y > 100 and rootOf(b).Position.Y > 100, "back in the lobby")

-- Second match, late joiner, and a rival leaving
step(Config.Match.CountdownSeconds + 1)
check(lastState().phase == "Playing", "second match starts")
check(Roster.get(a).inventory.blocks.wool == 16, "fresh inventory")
local late = join(3)
step(1)
check(Round.teamOf(late) == nil and rootOf(late).Position.Y > 100, "late joiner waits in the lobby")
send(late, "Place", vec(edge), "wool")
leave(b)
check(lastState().phase == "Ended", "leaving ends a two-player match")

print("server match test passed")
process.exit(0)
