--!strict
-- Runs the match: turns the events from Rules/Match into spawns, notices and world changes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Generator = require(Shared.Rules.Generator)
local Grid = require(Shared.Grid)
local Inventory = require(Shared.Rules.Inventory)
local Map = require(Shared.Maps.Updraft)
local Match = require(Shared.Rules.Match)
local Net = require(Shared.Net)
local Shop = require(Shared.Rules.Shop)
local Roster = require(script.Parent.Roster)
local World = require(script.Parent.World)

type Cell = { x: number, y: number, z: number }
type LiveGenerator = { gen: Generator.Generator, position: Vector3, label: TextLabel, team: string? }

local Round = {}

local match = Match.new()
local upgrades: { [string]: Shop.Upgrades } = {}
local generators: { LiveGenerator } = {}
local robloxTeams: { [string]: Team } = {}
local ventReadyAt: { [Player]: number } = {}

local studio = RunService:IsStudio()
local MIN_PLAYERS = if studio then Config.Match.MinPlayersInStudio else Config.Match.MinPlayers
local COUNTDOWN = if studio then Config.Match.CountdownSecondsInStudio else Config.Match.CountdownSeconds

local function notice(text: string, team: string?)
	local color = nil
	for _, info in Config.Teams do
		if info.Id == team then
			color = info.Color
		end
	end
	Net.Notice:FireAllClients(text, color)
end

local function nameOf(userId: number?): string
	local player = if userId then Players:GetPlayerByUserId(userId) else nil
	return if player then player.DisplayName else "Someone"
end

function Round.teamOf(player: Player): string?
	local member = match.members[player.UserId]
	return if member then member.team else nil
end

-- The team, only if this player may act in the match right now.
function Round.activeTeam(player: Player): string?
	local member = match.members[player.UserId]
	return if match.phase == "Playing" and member and member.status == "alive" then member.team else nil
end

function Round.canChangeKit(player: Player): boolean
	return match.phase ~= "Playing" or match.members[player.UserId] == nil
end

function Round.upgradesOf(team: string): Shop.Upgrades
	return upgrades[team]
end

local function snapshot()
	local teams = {}
	for _, team in Config.Teams do
		table.insert(teams, {
			id = team.Id,
			color = team.Color,
			bed = match.beds[team.Id] == true,
			alive = match:aliveCount(team.Id),
			upgrades = upgrades[team.Id],
		})
	end
	local members = {}
	for userId, member in match.members do
		members[tostring(userId)] = { team = member.team, status = member.status }
	end
	return {
		phase = match.phase,
		timer = match.timer,
		winner = match.winner,
		practice = match.practice,
		teams = teams,
		members = members,
		minPlayers = MIN_PLAYERS,
	}
end

function Round.broadcast()
	Net.MatchState:FireAllClients(snapshot())
end

function Round.sendTo(player: Player)
	Net.MatchState:FireClient(player, snapshot())
	Roster.sendInventory(player)
end

-- LoadCharacterAsync yields, so each player has one loader that keeps going until it has used the latest target.
local spawnTargets: { [Player]: Vector3 } = {}
local loading: { [Player]: boolean } = {}

local function spawnAt(player: Player, position: Vector3)
	spawnTargets[player] = position
	if loading[player] then
		return
	end
	loading[player] = true
	task.spawn(function()
		while player.Parent and spawnTargets[player] do
			local target = spawnTargets[player]
			local ok, message = pcall(function()
				player:LoadCharacterAsync()
			end)
			if not ok then
				warn(`Could not spawn {player.Name}: {message}`)
				task.wait(1)
			elseif spawnTargets[player] == target then
				spawnTargets[player] = nil
				local character = player.Character
				if character then
					character:PivotTo(CFrame.lookAt(target, Vector3.new(0, target.Y, 0)))
				end
			end
		end
		loading[player] = nil
	end)
end

local function spawnInLobby(player: Player)
	player.Team = nil
	player.Neutral = true
	local x, z = math.random(-4, 4), math.random(3, 5)
	spawnAt(player, Grid.standing({ x = x, y = Map.Lobby.max.y, z = z }) + Vector3.new(0, Config.CellSize, 0))
end

local function spawnInBase(player: Player, team: string)
	local state = Roster.get(player)
	if state then
		state.protectedUntil = os.clock() + Config.Combat.SpawnProtection
		state.lastHitBy = nil
	end
	for _, base in Map.Bases do
		if base.team == team then
			spawnAt(player, Grid.standing(base.spawn))
		end
	end
end

local handle: ({ Match.Event }) -> ()

local function start()
	local ids = {}
	for _, player in Players:GetPlayers() do
		table.insert(ids, player.UserId)
	end
	-- Shuffle, so teams change between matches.
	for i = #ids, 2, -1 do
		local j = math.random(i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	match:begin(Match.assignTeams(ids))
	World.reset(match.beds)
	for _, team in Config.Teams do
		upgrades[team.Id] = Shop.newUpgrades()
	end
	for _, live in generators do
		live.gen.stored, live.gen.elapsed = 0, 0
	end
	for _, player in Players:GetPlayers() do
		local team = Round.teamOf(player)
		if team then
			Roster.resetForMatch(player)
			player.Neutral = false
			player.Team = robloxTeams[team]
			spawnInBase(player, team)
			Roster.sendInventory(player)
		end
	end
	notice(if match.practice then "Practice match: try breaking the other beds" else "Protect your bed!")
end

local handlers: { [string]: (Match.Event) -> () } = {
	StartRequested = function()
		start()
	end,
	Died = function(event)
		local text = if event.by
			then `{nameOf(event.by)} took down {nameOf(event.player)}`
			else `{nameOf(event.player)} died`
		notice(if event.final then text .. ". Final kill!" else text)
	end,
	Respawn = function(event)
		local player = Players:GetPlayerByUserId(event.player :: number)
		local team = if player then Round.teamOf(player) else nil
		if player and team then
			spawnInBase(player, team)
		end
	end,
	BedBroken = function(event)
		World.removeBed(event.team :: string)
		if event.by then
			notice(`{nameOf(event.by)} broke the {event.team} bed!`, event.team)
		end
	end,
	BedsCollapsed = function()
		notice("All beds have collapsed. No more respawns!")
	end,
	GeneratorsBoosted = function()
		notice("Generators are now faster")
	end,
	Ended = function(event)
		notice(if event.team then `{event.team} team wins!` else "Match over: no winner", event.team)
	end,
	Reset = function()
		World.reset({})
		for _, player in Players:GetPlayers() do
			spawnInLobby(player)
		end
	end,
}

function handle(events: { Match.Event })
	for _, event in events do
		handlers[event.type](event)
	end
	if #events > 0 then
		Round.broadcast()
	end
end

function Round.breakBed(team: string, by: Player)
	handle(match:breakBed(team, by.UserId))
end

-- For anyone without a place in the match: waiting, spectating or knocked out.
local function returnToLobby(player: Player)
	task.delay(2, function()
		local member = match.members[player.UserId]
		if player.Parent and (match.phase ~= "Playing" or not member or member.status == "out") then
			spawnInLobby(player)
		end
	end)
end

local function onDied(player: Player)
	if not Round.activeTeam(player) then
		returnToLobby(player)
		return
	end
	local state = Roster.get(player)
	local killerId: number? = nil
	if state then
		if state.lastHitBy and os.clock() - state.lastHitAt <= Config.Combat.KillCreditSeconds then
			killerId = state.lastHitBy
		end
		local dropped = Inventory.dropOnDeath(state.inventory)
		local killer = if killerId then Players:GetPlayerByUserId(killerId) else nil
		local killerState = if killer then Roster.get(killer) else nil
		if killer and killerState then
			Inventory.addResources(killerState.inventory, dropped)
			Roster.sendInventory(killer)
		end
		Roster.sendInventory(player)
	end
	handle(match:playerDied(player.UserId, killerId))
	returnToLobby(player) -- does nothing if they will respawn in their base
end

function Round.addPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Once(function()
			if player.Character == character then
				onDied(player)
			end
		end)
	end)
	spawnInLobby(player)
end

function Round.removePlayer(player: Player)
	ventReadyAt[player] = nil
	spawnTargets[player] = nil
	handle(match:playerLeft(player.UserId))
	Round.broadcast()
end

local function stepGenerators(dt: number)
	for _, live in generators do
		local rate = if match.boosted then Config.GeneratorBoost else 1
		if live.team then
			rate *= 1 + upgrades[live.team].forge * Config.Upgrades.forge.PerLevel
		end
		Generator.step(live.gen, dt, rate)

		local takers = {}
		if live.gen.stored > 0 then
			for _, player in Players:GetPlayers() do
				local _, root = Roster.body(player)
				if
					root
					and Round.activeTeam(player)
					and (root.Position - live.position).Magnitude <= Config.PickupRadius
				then
					table.insert(takers, player)
				end
			end
		end
		-- With more people than items, someone still gets the last one.
		if #takers > live.gen.stored then
			takers = { takers[math.random(#takers)] }
		end
		local each = Generator.collect(live.gen, #takers)
		if each > 0 then
			for _, player in takers do
				local state = Roster.get(player)
				if state then
					Inventory.addResources(state.inventory, { [live.gen.resource] = each })
					Roster.sendInventory(player)
				end
			end
		end
		local text = `{live.gen.resource} {live.gen.stored}/{live.gen.cap}`
		if live.label.Text ~= text then
			live.label.Text = text
		end
	end
end

local function stepHazards()
	local killY = Map.KillBelow * Config.CellSize
	for _, player in Players:GetPlayers() do
		local humanoid, root = Roster.body(player)
		if humanoid and root then
			if root.Position.Y < killY then
				humanoid.Health = 0
			elseif os.clock() >= (ventReadyAt[player] or 0) then
				for _, cell in Map.Vents do
					local offset = root.Position - Grid.toWorld(cell)
					if math.abs(offset.X) < 2 and math.abs(offset.Z) < 2 and offset.Y > -2 and offset.Y < 4 then
						ventReadyAt[player] = os.clock() + Config.VentCooldown
						humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
						local velocity = root.AssemblyLinearVelocity
						root.AssemblyLinearVelocity = Vector3.new(velocity.X, Config.VentSpeed, velocity.Z)
						break
					end
				end
			end
		end
	end
end

function Round.run()
	World.build()
	for _, info in Config.Teams do
		upgrades[info.Id] = Shop.newUpgrades()
		local team = Instance.new("Team")
		team.Name = info.Id
		team.TeamColor = BrickColor.new(Color3.fromHex(info.Color))
		team.AutoAssignable = false
		team.Parent = Teams
		robloxTeams[info.Id] = team
	end
	local function addGenerator(resource: string, cell: Cell, team: string?)
		local info = (Config.Generators :: any)[resource]
		table.insert(generators, {
			gen = Generator.new(resource, info.Interval, info.Cap),
			position = Grid.toWorld(cell),
			label = World.addGenerator(resource, cell),
			team = team,
		})
	end
	for _, base in Map.Bases do
		addGenerator("iron", base.generator, base.team)
	end
	for _, spot in Map.Generators do
		addGenerator(spot.resource, spot.cell, nil)
	end

	local sinceBroadcast = 0
	RunService.Heartbeat:Connect(function(dt)
		local phase = match.phase
		handle(match:step(dt, #Players:GetPlayers(), MIN_PLAYERS, COUNTDOWN))
		stepHazards()
		if match.phase == "Playing" then
			stepGenerators(dt)
		end
		sinceBroadcast += dt
		if sinceBroadcast >= 1 or match.phase ~= phase then
			sinceBroadcast = 0
			Round.broadcast()
		end
	end)
end

return Round
