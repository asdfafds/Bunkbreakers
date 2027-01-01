--!strict
-- Everything a client can ask for. Clients only ever send intent; each request is checked from scratch
-- against server-side positions, inventories and cooldowns.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockWorld = require(Shared.Rules.BlockWorld)
local Breaking = require(Shared.Rules.Breaking)
local Burst = require(Shared.Rules.Burst)
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Kits = require(Shared.Kits)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Rewards = require(Shared.Rules.Rewards)
local Shop = require(Shared.Rules.Shop)
local Abilities = require(script.Parent.Abilities)
local Damage = require(script.Parent.Damage)
local Profiles = require(script.Parent.Profiles)
local Roster = require(script.Parent.Roster)
local Round = require(script.Parent.Round)
local Signals = require(script.Parent.Signals)
local Targets = require(script.Parent.Targets)
local World = require(script.Parent.World)

local Actions = {}

local FAILED_ABILITY_WAIT = 0.25
local ANNOUNCE_GAP = 0.1
-- After a stall, requests arrive together. This many are taken at once; the average is still one per cooldown.
local PLACE_BURST = 4
local BREAK_BURST = 3
-- Refusing a block that is out of sight is the dear part of placing. Honest players are all but never refused,
-- so after this many in a row a player gets one check per gap, and the rest are turned away unchecked.
local REFUSAL_BURST = 12
local REFUSAL_GAP = 0.25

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

local function tryBurst(state: Roster.State, action: string, gap: number, burst: number): boolean
	local now = os.clock()
	if not Burst.ready(state.cooldowns[action], now, gap, burst) then
		return false
	end
	state.cooldowns[action] = Burst.spend(state.cooldowns[action], now, gap)
	return true
end

local function onSwing(player: Player, rawAim: unknown, weapon: unknown)
	local team, state, aim = Round.activeTeam(player), Roster.get(player), flatAim(rawAim)
	local _, root = Roster.body(player)
	if not (team and state and aim and root) then
		return
	end
	-- Only the weapon in hand can hit, or a cheater could pick the best one for every swing.
	if (weapon ~= "sword" and weapon ~= "hammer") or weapon ~= state.equipped then
		return
	end
	local hammer = weapon == "hammer"
	if hammer and not state.inventory.owned.hammer then
		return
	end
	if not Roster.tryUse(state, "swing", Config.Combat.SwingCooldown) then
		return
	end
	state.protectedUntil = 0 -- attacking gives up spawn protection
	Signals.Swung.fire(player, aim)

	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = World.Folders

	local best: Targets.Target?, bestDistance = nil, math.huge
	for _, other in Targets.all() do
		if other.team ~= team and not other.isProtected then
			local distance = Combat.reachTo(root.Position, aim, other.root.Position)
			if
				distance
				and distance < bestDistance
				and not workspace:Raycast(root.Position, other.root.Position - root.Position, walls)
			then
				best, bestDistance = other, distance
			end
		end
	end
	if best then
		Damage.apply({
			target = best,
			base = if hammer then Config.Combat.HammerDamage else Config.Combat.SwordDamage[state.inventory.sword],
			source = if hammer then "hammer" else "sword",
			attacker = player,
			team = team,
			bonusVsDiamond = if hammer then Config.Combat.HammerDiamondBonus else nil,
			knockback = aim * Config.Combat.KnockbackForward + Vector3.new(0, Config.Combat.KnockbackUp, 0),
		})
	end
end

local function onPlace(player: Player, rawCell: unknown, block: unknown)
	local team, state, cell = Round.activeTeam(player), Roster.get(player), cellFrom(rawCell)
	local _, root = Roster.body(player)
	if not (team and state and cell and root) or type(block) ~= "string" then
		return
	end
	local count = state.inventory.blocks[block]
	if not count or count <= 0 then
		return
	end
	if not tryBurst(state, "place", Config.Build.PlaceCooldown, PLACE_BURST) then
		return
	end
	local now = os.clock()
	if Burst.ready(state.cooldowns.refused, now, REFUSAL_GAP, REFUSAL_BURST) then
		local placed, refused = World.place(cell, block, team, root)
		if placed then
			state.inventory.blocks[block] = count - 1
		elseif refused == "reach" then
			state.cooldowns.refused = Burst.spend(state.cooldowns.refused, now, REFUSAL_GAP)
		end
	end
	-- Sent on failure too, because the client has already shown the block as spent.
	Roster.sendInventory(player)
end

-- Is any side of the block in view? Without this, a bed inside a hollow box could be broken through the walls.
local function canSee(eye: Vector3, cell: BlockWorld.Cell, entry: BlockWorld.Entry): boolean
	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = World.Folders

	local center = Grid.toWorld(cell)
	local offset, half = eye - center, Config.CellSize / 2
	local points = { center }
	for _, axis in { Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1) } do
		local side = offset:Dot(axis)
		if math.abs(side) > half then
			table.insert(points, center + axis * (math.sign(side) * (half - 0.05)))
		end
	end
	for _, point in points do
		local hit = workspace:Raycast(eye, point - eye, walls)
		if not hit or World.at(Grid.toCell(hit.Instance.Position)) == entry then
			return true
		end
	end
	return false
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
	if not tryBurst(state, "break", Config.Build.BreakCooldown, BREAK_BURST) then
		return
	end
	local target = World.at(cell)
	local power = if target then Breaking.power(state.inventory.owned, target.kind) else 0
	local eye = root.Position + Vector3.new(0, 1.5, 0)
	if not target or power <= 0 or not canSee(eye, cell, target) then
		return
	end
	local result, entry = World.hit(cell, eye, power, team)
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
	if Round.ranked or not (team and state and aim and humanoid and root) then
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
	else
		state.cooldowns.ability = os.clock() + FAILED_ABILITY_WAIT
	end
end

-- Runs `announce` at once, or once more shortly if it ran a moment ago. Stops a flood of changes from
-- making the server redo the work for every message, without losing the latest value.
local waiting: { [Roster.State]: { [string]: boolean? } } = {}

local function announceSoon(player: Player, state: Roster.State, key: string, announce: () -> ())
	if Roster.tryUse(state, key, ANNOUNCE_GAP) then
		announce()
		return
	end
	local queued = waiting[state] or {}
	waiting[state] = queued
	if queued[key] then
		return
	end
	queued[key] = true
	task.delay(ANNOUNCE_GAP, function()
		queued[key] = nil
		if not next(queued) then
			waiting[state] = nil
		end
		if Roster.get(player) == state then
			announce()
		end
	end)
end

local function onEquip(player: Player, slot: unknown)
	local state = Roster.get(player)
	if state and type(slot) == "string" and #slot <= 20 and state.equipped ~= slot then
		state.equipped = slot
		announceSoon(player, state, "equip", function()
			Signals.InventoryChanged.fire(player)
		end)
	end
end

local function onSelectKit(player: Player, kitId: unknown)
	local state = Roster.get(player)
	if
		state
		and not Round.ranked -- no kits, and the saved choice is left alone
		and type(kitId) == "string"
		and state.kit ~= kitId
		and Rewards.owns(Profiles.get(player), kitId)
		and Round.canChangeKit(player)
	then
		state.kit = kitId
		announceSoon(player, state, "kit", function()
			Profiles.update(player, function(data)
				if data.kit == state.kit then
					return false
				end
				data.kit = state.kit
				return nil
			end)
			Roster.sendInventory(player)
		end)
	end
end

function Actions.listen()
	Net.Swing.OnServerEvent:Connect(onSwing)
	Net.Place.OnServerEvent:Connect(onPlace)
	Net.Break.OnServerEvent:Connect(onBreak)
	Net.Buy.OnServerEvent:Connect(onBuy)
	Net.UseAbility.OnServerEvent:Connect(onAbility)
	Net.Equip.OnServerEvent:Connect(onEquip)
	Net.SelectKit.OnServerEvent:Connect(onSelectKit)
	Net.Ready.OnServerEvent:Connect(function(player)
		local state = Roster.get(player)
		if state and Roster.tryUse(state, "ready", 1) then
			Round.sendTo(player)
		end
	end)
end

return Actions
