--!strict
-- Healing Apple, Speed Potion and Teleport Pearl. TNT and Fireball listen to the same remote elsewhere.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Inventory = require(Shared.Rules.Inventory)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Pearl = require(Shared.Rules.Pearl)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local World = require(script.Parent.Parent.World)

type Cell = { x: number, y: number, z: number }
type Boost = { humanoid: Humanoid, base: number, boosted: number, ends: number }
type Flight = {
	id: number,
	player: Player,
	root: BasePart,
	inventory: Inventory.Inventory, -- a new match makes a new one, which must not get the refund
	position: Vector3,
	velocity: Vector3,
	age: number,
}

local SIZE = Config.CellSize
local ITEMS = Config.Items
local STEP = 1 / 30 -- longest stretch of the arc covered by one raycast

local boosts: { [Player]: Boost } = {}
local flights: { [Flight]: boolean } = {}
local nextFlight = 0

-- Spends one item, if it is off cooldown and the player has it.
local function spend(player: Player, state: Roster.State, id: string, cooldown: number): boolean
	if (state.inventory.items[id] or 0) < 1 or not Roster.tryUse(state, id, cooldown) then
		return false
	end
	Inventory.useItem(state.inventory, id)
	Roster.sendInventory(player)
	return true
end

local function eat(player: Player, state: Roster.State, humanoid: Humanoid)
	if humanoid.Health >= humanoid.MaxHealth then
		if Roster.tryUse(state, "appleNotice", 1) then
			Net.Notice:FireClient(player, "You're already at full health", "FCA5A5")
		end
		return
	end
	if spend(player, state, "apple", ITEMS.apple.Cooldown) then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + ITEMS.apple.Heal)
		Net.Effect:FireAllClients("Heal", { userId = player.UserId })
	end
end

local function endBoost(player: Player)
	local boost = boosts[player]
	if not boost then
		return
	end
	boosts[player] = nil
	-- If something else has changed the speed since (thorns), take back only the potion's share.
	if math.abs(boost.humanoid.WalkSpeed - boost.boosted) < 0.01 then
		boost.humanoid.WalkSpeed = boost.base
	else
		boost.humanoid.WalkSpeed /= ITEMS.speed.Multiplier
	end
	Net.Effect:FireClient(player, "Speed", { seconds = 0 })
	Net.Effect:FireAllClients("SpeedAura", { userId = player.UserId, seconds = 0 })
end

local function drink(player: Player, state: Roster.State, humanoid: Humanoid)
	if not spend(player, state, "speed", ITEMS.speed.Cooldown) then
		return
	end
	local boost = boosts[player]
	-- Drinking again only restarts the clock, so the speed never stacks.
	if not boost or boost.humanoid ~= humanoid then
		local base = humanoid.WalkSpeed
		humanoid.WalkSpeed = base * ITEMS.speed.Multiplier
		boost = { humanoid = humanoid, base = base, boosted = base * ITEMS.speed.Multiplier, ends = 0 }
	end
	boost.ends = os.clock() + ITEMS.speed.Seconds
	boosts[player] = boost
	Net.Effect:FireClient(player, "Speed", { seconds = ITEMS.speed.Seconds })
	Net.Effect:FireAllClients("SpeedAura", { userId = player.UserId, seconds = ITEMS.speed.Seconds })
end

local function direction(value: unknown): Vector3?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local length = value.Magnitude
	-- Written so that NaN and infinity fail too.
	if not (length > 1e-3 and length < 1e6) then
		return nil
	end
	return value / length
end

local function throw(player: Player, state: Roster.State, root: BasePart, rawAim: unknown)
	local aim = direction(rawAim)
	if not aim or not spend(player, state, "pearl", ITEMS.pearl.Cooldown) then
		return
	end
	nextFlight += 1
	local flight: Flight = {
		id = nextFlight,
		player = player,
		root = root,
		inventory = state.inventory,
		position = root.Position + Vector3.new(0, 1.5, 0),
		velocity = aim * ITEMS.pearl.Speed,
		age = 0,
	}
	flights[flight] = true
	Net.Effect:FireAllClients("PearlThrow", {
		id = flight.id,
		origin = flight.position,
		velocity = flight.velocity,
		gravity = ITEMS.pearl.Gravity,
		life = ITEMS.pearl.MaxSeconds,
	})
end

local function finish(flight: Flight, position: Vector3?)
	flights[flight] = nil
	Net.Effect:FireAllClients("PearlEnd", { id = flight.id, position = position })
end

local function refund(flight: Flight)
	finish(flight, nil)
	local state = Roster.get(flight.player)
	if state and state.inventory == flight.inventory then
		Inventory.addItems(state.inventory, "pearl", 1)
		Roster.sendInventory(flight.player)
		Net.Notice:FireClient(flight.player, "No safe place to land. Pearl returned.", "FCA5A5")
	end
end

local function solid(cell: Cell): boolean
	return World.at(cell) ~= nil
end

local function inBounds(cell: Cell): boolean
	local min, max = Map.Bounds.min, Map.Bounds.max
	return cell.x >= min.x
		and cell.x <= max.x
		and cell.y >= min.y
		and cell.y <= max.y
		and cell.z >= min.z
		and cell.z <= max.z
end

local function fits(cell: Cell): boolean
	local above = { x = cell.x, y = cell.y + 1, z = cell.z }
	if not inBounds(cell) or not inBounds(above) or solid(cell) or solid(above) then
		return false
	end
	-- Shops are not blocks, so ask the world itself as well.
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = World.Folders
	params.RespectCanCollide = true
	params.MaxParts = 1
	local feet = Grid.toWorld(cell) - Vector3.new(0, SIZE / 2, 0)
	local found = workspace:GetPartBoundsInBox(CFrame.new(feet + Vector3.new(0, 2.7, 0)), Vector3.new(2, 5, 2), params)
	return #found == 0
end

local function land(flight: Flight, point: Vector3, normal: Vector3)
	local open = Grid.toCell(point + normal * 0.1)
	local spot = Pearl.landing(open, Grid.toCell(point - normal * 0.1), solid, fits)
	local humanoid, root = Roster.body(flight.player)
	local character = flight.player.Character
	if not (spot and humanoid and root and character) then
		refund(flight)
		return
	end
	-- Root height above the feet, with a little room so the floor doesn't push back.
	local height = (humanoid.HipHeight or 2) + (if root.Size then root.Size.Y / 2 else 1) + 0.2
	local target = Grid.toWorld(spot) + Vector3.new(0, height - SIZE / 2, 0)
	local facing = root.CFrame
	character:PivotTo(if facing then CFrame.new(target) * facing.Rotation else CFrame.new(target))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	finish(flight, target)
end

local function advance(flight: Flight, dt: number, params: RaycastParams)
	local gravity = Vector3.new(0, -ITEMS.pearl.Gravity, 0)
	local minimum, maximum = Grid.toWorld(Map.Bounds.min), Grid.toWorld(Map.Bounds.max)
	while dt > 0 do
		local step = math.min(dt, STEP)
		dt -= step
		local move = flight.velocity * step + gravity * (step * step / 2)
		local hit = workspace:Raycast(flight.position, move, params)
		if hit then
			land(flight, hit.Position, hit.Normal)
			return
		end
		flight.position += move
		flight.velocity += gravity * step
		flight.age += step
		local p = flight.position
		if
			p.Y < Map.KillBelow * SIZE
			or p.X < minimum.X
			or p.X > maximum.X
			or p.Z < minimum.Z
			or p.Z > maximum.Z
			or flight.age >= ITEMS.pearl.MaxSeconds
		then
			refund(flight)
			return
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for player, boost in boosts do
		local humanoid = Roster.body(player)
		if now >= boost.ends or humanoid ~= boost.humanoid then
			endBoost(player)
		end
	end
	if next(flights) == nil then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = World.Folders
	params.RespectCanCollide = true -- generator pads and vents don't stop a pearl
	for flight in table.clone(flights) do
		local _, root = Roster.body(flight.player)
		if root ~= flight.root or not Round.activeTeam(flight.player) then
			finish(flight, nil)
		else
			advance(flight, dt, params)
		end
	end
end

local function cancel(player: Player?)
	for flight in table.clone(flights) do
		if not player or flight.player == player then
			finish(flight, nil)
		end
	end
end

local function endAll()
	cancel(nil)
	for player in table.clone(boosts) do
		endBoost(player)
	end
end

local function onUseItem(player: Player, itemId: unknown, aim: unknown)
	if itemId ~= "apple" and itemId ~= "speed" and itemId ~= "pearl" then
		return
	end
	local state = Roster.get(player)
	local humanoid, root = Roster.body(player)
	if not (Round.activeTeam(player) and state and humanoid and root) then
		return
	end
	if itemId == "apple" then
		eat(player, state, humanoid)
	elseif itemId == "speed" then
		drink(player, state, humanoid)
	else
		throw(player, state, root, aim)
	end
end

return {
	start = function()
		Net.UseItem.OnServerEvent:Connect(onUseItem)
		Signals.Step.on(step)
		Signals.PlayerDied.on(function(player: Player)
			cancel(player)
			endBoost(player)
		end)
		Signals.PlayerRemoving.on(function(player: Player)
			cancel(player)
			boosts[player] = nil
		end)
		Signals.MatchEnded.on(endAll)
		Signals.WorldReset.on(endAll)
	end,
}
