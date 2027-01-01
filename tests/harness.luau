-- A small stand-in for Roblox that runs the real server scripts, for tests/server and tests/specs/*.server.luau.
-- It checks our logic and catches runtime errors. It does not simulate physics, networking or prediction.
-- Need another Roblox API? Add a stub here; keep it small and general.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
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
	CharacterRemoving = true,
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
	if key == "CFrame" then
		d.props.Position = value.Position
	end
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
function methods.GetDescendants(self)
	local result = {}
	for _, child in data[self].children do
		table.insert(result, child)
		for _, below in methods.GetDescendants(child) do
			table.insert(result, below)
		end
	end
	return result
end
function methods.SetAttribute(self, name, value)
	data[self].attributes = data[self].attributes or {}
	data[self].attributes[name] = value
end
function methods.GetAttribute(self, name)
	return (data[self].attributes or {})[name]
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
	self.HumanoidRootPart.CFrame = cframe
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
for _, name in { "Players", "ReplicatedStorage", "RunService", "ServerStorage", "Teams" } do
	services[name] = newInstance(name)
end
-- workspace:GetServerTimeNow, on the same clock as os.clock
function methods.GetServerTimeNow()
	return now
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
function methods.BindToClose() end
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
	if self.Character then
		self.CharacterRemoving:Fire(self.Character)
	end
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
		elseif file:match("%.luau$") then
			local module = newInstance("ModuleScript", (file:gsub("%.luau$", ""):gsub("%.server$", "")))
			module.File = `{path}/{file}`
			module.Parent = node
		end
	end
	return node
end
mount("src/shared", services.ReplicatedStorage, "Shared")
local server = mount("src/server", nil, "Server")

local warnings = {}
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
	-- Runs on the next step, like the engine's "later this frame".
	defer = function(fn, ...)
		local args = table.pack(...)
		table.insert(timers, {
			at = now,
			fn = function()
				fn(table.unpack(args, 1, args.n))
			end,
		})
	end,
	-- Resumes on a later step. Only inside a coroutine, such as one from task.spawn.
	wait = function(seconds)
		local running = coroutine.running()
		table.insert(timers, {
			at = now + (seconds or 0),
			fn = function()
				assert(coroutine.resume(running))
			end,
		})
		coroutine.yield()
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
			warn = function(...)
				table.insert(warnings, table.concat({ ... }, " "))
			end,
			typeof = function(value)
				return if roblox.Vector3
						and pcall(function()
							return value.Magnitude, value.Z
						end)
						and type(value) == "userdata"
					then "Vector3"
					else type(value)
			end,
		}
		for _, name in
			{
				"Vector3",
				"Vector2",
				"CFrame",
				"Color3",
				"Enum",
				"UDim",
				"UDim2",
				"BrickColor",
				"NumberSequence",
				"ColorSequence",
				"NumberRange",
			}
		do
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
local ActiveMap = load(shared.Maps.Active)
local Map = ActiveMap.Map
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
-- Moves the clock by an exact amount, for timing finer than step's tenth of a second. Nothing else runs.
local function advance(seconds)
	now += seconds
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

return {
	services = services,
	workspace = workspace,
	shared = shared,
	server = server,
	load = load,
	Config = Config,
	Grid = Grid,
	Map = Map,
	Roster = Roster,
	Round = Round,
	Vector3 = Vector3,
	CFrame = CFrame,
	newInstance = newInstance,
	methods = methods, -- replace an entry to fake, say, workspace:Raycast
	sent = sent, -- every message sent to clients: { name, to?, args }
	warnings = warnings, -- a feature that fails to start or errors in a listener shows up here
	step = step,
	advance = advance,
	join = join,
	leave = leave,
	send = send,
	moveTo = moveTo,
	rootOf = rootOf,
	baseOf = baseOf,
	vec = vec,
	lastState = lastState,
	check = check,
	near = near,
	now = function()
		return now
	end,
}
