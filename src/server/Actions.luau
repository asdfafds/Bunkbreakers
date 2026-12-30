--!strict
-- Everything a client can ask for. Clients only ever send intent; each request is checked from scratch
-- against server-side positions, inventories and cooldowns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockWorld = require(Shared.Rules.BlockWorld)
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Kits = require(Shared.Kits)
local Map = require(Shared.Maps.Updraft)
local Net = require(Shared.Net)
local Shop = require(Shared.Rules.Shop)
local Abilities = require(script.Parent.Abilities)
local Roster = require(script.Parent.Roster)
local Round = require(script.Parent.Round)
local World = require(script.Parent.World)

local Actions = {}

local function flatAim(value: unknown): Vector3?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local flat = Vector3.new(value.X, 0, value.Z)
	local length = flat.Magnitude
	-- Written so that NaN and infinity fail too.
	if not (length > 1e-3 and length < 1e6) then
		return nil
	end
	return flat / length
end

local function cellFrom(value: unknown): BlockWorld.Cell?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local cell = { x = value.X, y = value.Y, z = value.Z }
	return if BlockWorld.isCell(cell) then cell else nil
end

local function onSwing(player: Player, rawAim: unknown)
	local team, state, aim = Round.activeTeam(player), Roster.get(player), flatAim(rawAim)
	local _, root = Roster.body(player)
	if not (team and state and aim and root) then
		return
	end
	if not Roster.tryUse(state, "swing", Config.Combat.SwingCooldown) then
		return
	end
	state.protectedUntil = 0 -- attacking gives up spawn protection

	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = World.Folders

	local best: Player?, bestDistance = nil, math.huge
	for _, other in Players:GetPlayers() do
		local otherTeam = Round.activeTeam(other)
		local otherState = Roster.get(other)
		local _, otherRoot = Roster.body(other)
		if otherTeam and otherTeam ~= team and otherRoot and otherState and os.clock() >= otherState.protectedUntil then
			local distance = Combat.reachTo(root.Position, aim, otherRoot.Position)
			if
				distance
				and distance < bestDistance
				and not workspace:Raycast(root.Position, otherRoot.Position - root.Position, walls)
			then
				best, bestDistance = other, distance
			end
		end
	end
	if not best then
		return
	end
	local victim = best :: Player
	local victimState = Roster.get(victim)
	local humanoid, victimRoot = Roster.body(victim)
	if not (victimState and humanoid and victimRoot) then
		return
	end
	local damage = Combat.damage(state.inventory.sword, Round.upgradesOf(team).edge, victimState.inventory.armor)
	victimState.lastHitBy = player.UserId
	victimState.lastHitAt = os.clock()
	humanoid:TakeDamage(damage)
	victimRoot.AssemblyLinearVelocity += aim * Config.Combat.KnockbackForward + Vector3.new(
		0,
		Config.Combat.KnockbackUp,
		0
	)
	Net.HitConfirmed:FireClient(player, damage)
end

local function onPlace(player: Player, rawCell: unknown, block: unknown)
	local team, state, cell = Round.activeTeam(player), Roster.get(player), cellFrom(rawCell)
	local _, root = Roster.body(player)
	if not (team and state and cell and root) or type(block) ~= "string" then
		return
	end
	local count = state.inventory.blocks[block]
	if not count or count <= 0 or (Grid.toWorld(cell) - root.Position).Magnitude > Config.Build.Reach then
		return
	end
	if not Roster.tryUse(state, "place", Config.Build.PlaceCooldown) then
		return
	end
	if World.place(cell, block, team) then
		state.inventory.blocks[block] = count - 1
	end
	-- Sent on failure too, because the client has already shown the block as spent.
	Roster.sendInventory(player)
end

local function onBreak(player: Player, rawCell: unknown)
	local team, state, cell = Round.activeTeam(player), Roster.get(player), cellFrom(rawCell)
	local _, root = Roster.body(player)
	if not (team and state and cell and root) then
		return
	end
	if (Grid.toWorld(cell) - root.Position).Magnitude > Config.Build.Reach then
		return
	end
	if not Roster.tryUse(state, "break", Config.Build.BreakCooldown) then
		return
	end
	local power = Config.Build.PickPower[state.inventory.pick]
	local result, entry = World.hit(cell, root.Position + Vector3.new(0, 1.5, 0), power, team)
	if result == "broken" and entry and entry.kind == "bed" then
		Round.breakBed(entry.team :: string, player)
	end
end

local function onBuy(player: Player, itemId: unknown)
	local team, state = Round.activeTeam(player), Roster.get(player)
	local _, root = Roster.body(player)
	if not (team and state and root) or type(itemId) ~= "string" then
		return
	end
	local near = false
	for _, base in Map.Bases do
		if (Grid.toWorld(base.shop) - root.Position).Magnitude <= Config.ShopReach then
			near = true
		end
	end
	if not near then
		return
	end
	local ok, message = Shop.buy(itemId, state.inventory, Round.upgradesOf(team))
	Net.Notice:FireClient(player, message, if ok then "86EFAC" else "FCA5A5")
	if ok then
		Roster.sendInventory(player)
		Round.broadcast()
	end
end

local function onAbility(player: Player, rawAim: unknown)
	local team, state, aim = Round.activeTeam(player), Roster.get(player), flatAim(rawAim)
	local humanoid, root = Roster.body(player)
	if not (team and state and aim and humanoid and root) then
		return
	end
	if os.clock() < (state.cooldowns.ability or 0) then
		return
	end
	local used = Abilities[state.kit]({
		player = player,
		humanoid = humanoid,
		root = root,
		aim = aim,
		team = team,
		teamOf = Round.activeTeam,
	})
	if used then
		local cooldown = Kits.ById[state.kit].Cooldown
		state.cooldowns.ability = os.clock() + cooldown
		Net.AbilityUsed:FireClient(player, cooldown)
	end
end

local function onSelectKit(player: Player, kitId: unknown)
	local state = Roster.get(player)
	if state and type(kitId) == "string" and Kits.ById[kitId] and Round.canChangeKit(player) then
		state.kit = kitId
		Roster.sendInventory(player)
	end
end

function Actions.listen()
	Net.Swing.OnServerEvent:Connect(onSwing)
	Net.Place.OnServerEvent:Connect(onPlace)
	Net.Break.OnServerEvent:Connect(onBreak)
	Net.Buy.OnServerEvent:Connect(onBuy)
	Net.UseAbility.OnServerEvent:Connect(onAbility)
	Net.SelectKit.OnServerEvent:Connect(onSelectKit)
	Net.Ready.OnServerEvent:Connect(function(player)
		local state = Roster.get(player)
		if state and Roster.tryUse(state, "ready", 1) then
			Round.sendTo(player)
		end
	end)
end

return Actions
