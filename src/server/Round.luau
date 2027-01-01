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
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Lobby = require(Shared.Maps.Lobby)
local Match = require(Shared.Rules.Match)
local Net = require(Shared.Net)
local Shop = require(Shared.Rules.Shop)
local SpawnSpots = require(Shared.Rules.SpawnSpots)
local Ghosts = require(script.Parent.Ghosts)
local Roster = require(script.Parent.Roster)
local Signals = require(script.Parent.Signals)
local World = require(script.Parent.World)

type Cell = { x: number, y: number, z: number }
type LiveGenerator = { gen: Generator.Generator, position: Vector3, label: TextLabel, team: string? }
type Mode = { Id: string, Name: string, TeamSize: number }

local Round = {
	-- A feature can take over what happens after a final death. Return true to stop the usual trip to the lobby.
	outHandler = nil :: ((player: Player, team: string) -> boolean)?,
	-- Hooks for separate match servers (Features/Servers). All unused on an ordinary server.
	held = false, -- true stops a countdown from starting
	fixedMap = nil :: string?, -- the only map setMap may change to
	ranked = false, -- true on a match server playing a ranked match; clients see it as workspace's attribute Ranked
	studioRanked = false, -- a Studio tester playing by ranked rules alone, which is not a practice match
	plan = nil :: (() -> ({ [number]: string }, string))?, -- who is on which team, and the mode
}

local match = Match.new()
local upgrades: { [string]: Shop.Upgrades } = {}
local generators: { LiveGenerator } = {}
local robloxTeams: { [string]: Team } = {}
local ventReadyAt: { [Player]: number } = {}

local function modeById(id: string): Mode?
	for _, mode in Config.Modes :: { Mode } do
		if mode.Id == id then
			return mode
		end
	end
	return nil
end
local mode = modeById(Config.DefaultMode) :: Mode

local studio = RunService:IsStudio()
local minPlayers = if studio then Config.Match.MinPlayersInStudio else Config.Match.MinPlayers
local COUNTDOWN = if studio then Config.Match.CountdownSecondsInStudio else Config.Match.CountdownSeconds

-- Studio tests only: holds the countdown until every test window has joined.
function Round.waitForPlayers(count: number)
	if studio then
		minPlayers = count
	end
end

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

function Round.phase(): string
	return match.phase
end

function Round.isPractice(): boolean
	return match.phase == "Playing" and match.practice
end

-- Seconds since the match began, or 0 outside a match.
function Round.time(): number
	return if match.phase == "Playing" then match.timer else 0
end

-- Seconds left before the match starts, or nil when no countdown is running.
function Round.countdown(): number?
	return if match.phase == "Countdown" then match.timer else nil
end

function Round.bedUp(team: string): boolean
	return match.beds[team] == true
end

-- How many of a team can still play, counting anyone waiting to respawn.
function Round.livingCount(team: string): number
	return match:aliveCount(team)
end

function Round.mode(): Mode
	return mode
end

-- Takes effect when the next match starts.
function Round.setMode(id: string)
	mode = modeById(id) or mode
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
		members[tostring(userId)] = { team = member.team, status = member.status, respawnIn = member.respawnIn }
	end
	return {
		phase = match.phase,
		timer = match.timer,
		winner = match.winner,
		practice = match.practice,
		teams = teams,
		members = members,
		minPlayers = minPlayers,
		mode = mode.Id,
		map = Map.Id,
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

local spawnTeams: { [Player]: string? } = {}

local function spawnAt(player: Player, position: Vector3, team: string?)
	spawnTargets[player] = position
	spawnTeams[player] = team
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
			if not ok and player.Parent then
				warn(`Could not spawn {player.Name}: {message}`)
				task.wait(1)
			elseif ok and spawnTargets[player] == target then
				spawnTargets[player] = nil
				local character = player.Character
				if character then
					character:PivotTo(CFrame.lookAt(target, Vector3.new(0, target.Y, 0)))
					Signals.PlayerSpawned.fire(player, spawnTeams[player])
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
	spawnAt(player, Grid.standing({ x = x, y = Lobby.Box.max.y, z = z }) + Vector3.new(0, Config.CellSize, 0), nil)
end

function Round.sendToLobby(player: Player)
	spawnInLobby(player)
end

-- Each player's number within their team, fixed for the match so that a teammate leaving moves nobody else.
local seats: { [number]: number } = {}

local function takeSeats()
	table.clear(seats)
	local counts: { [string]: number } = {}
	for userId, member in match.members do
		counts[member.team] = (counts[member.team] or 0) + 1
		seats[userId] = counts[member.team]
	end
end

-- Where this player stands in their base: their own safe place, worked out from what is built there right now.
local function spawnSpread(player: Player, base: ActiveMap.Base): Vector3
	local avoid: { Cell } = table.clone(Map.Vents)
	local beds: { Cell } = {}
	for _, other in Map.Bases do
		table.insert(avoid, other.shop)
		for _, cell in other.bed do
			table.insert(beds, cell)
		end
	end
	local seat = seats[player.UserId] or 1
	local spots = SpawnSpots.find(base.spawn, math.max(seat, mode.TeamSize), World.at, avoid, beds)
	return Grid.standing(spots[seat])
end

local function spawnInBase(player: Player, team: string)
	local state = Roster.get(player)
	if state then
		state.protectedUntil = os.clock() + Config.Combat.SpawnProtection
		state.lastHitBy = nil
	end
	for _, base in Map.Bases do
		if base.team == team then
			spawnAt(player, spawnSpread(player, base), team)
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
	if Round.plan then
		local assignment, id = Round.plan()
		mode = modeById(id) or mode
		match:begin(assignment)
	else
		match:begin(Match.assignTeams(ids, mode.TeamSize))
	end
	if Round.studioRanked then
		match.practice = false
	end
	takeSeats()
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
	Signals.MatchStarted.fire(match.practice)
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
		local player = Players:GetPlayerByUserId(event.player :: number)
		if player then
			Signals.PlayerDied.fire(player, event.by, event.final == true)
		end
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
		Signals.BedBroken.fire(event.team, event.by)
	end,
	TeamLeft = function(event)
		World.removeBed(event.team :: string)
		notice(`The {event.team} team has left`, event.team)
	end,
	BedsCollapsed = function()
		notice("All beds have collapsed. No more respawns!")
	end,
	GeneratorsBoosted = function()
		notice("Generators are now faster")
	end,
	Ended = function(event)
		notice(if event.team then `{event.team} team wins!` else "Match over: no winner", event.team)
		Signals.MatchEnded.fire(event.team)
	end,
	Reset = function()
		for _, info in Config.Teams do
			upgrades[info.Id] = Shop.newUpgrades()
		end
		World.reset({})
		Signals.WorldReset.fire()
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

-- The next three do nothing outside a practice match.
function Round.setPracticeRespawn(seconds: number)
	if Round.isPractice() then
		match.quickRespawn = seconds
	end
end

function Round.restoreBed(team: string)
	if Round.isPractice() then
		match.beds[team] = true
		World.addBed(team)
		Round.broadcast()
	end
end

function Round.endPractice()
	handle(match:endPractice())
end

-- For anyone without a place in the match: waiting, spectating or knocked out.
local function returnToLobby(player: Player)
	local out = match.members[player.UserId]
	if match.phase == "Playing" and out and out.status == "out" and Round.outHandler then
		if Round.outHandler(player, out.team) then
			return
		end
	end
	task.delay(2, function()
		local member = match.members[player.UserId]
		if player.Parent and (match.phase ~= "Playing" or not member or member.status == "out") then
			spawnInLobby(player)
		end
	end)
end

-- Hands what they carried to whoever hit them last, if that was recent. Returns that player's id.
local function creditKiller(state: Roster.State): number?
	local killerId = state.lastHitBy
	if os.clock() - state.lastHitAt > Config.Combat.KillCreditSeconds then
		killerId = nil
	end
	local dropped = Inventory.dropOnDeath(state.inventory)
	local killer = if killerId then Players:GetPlayerByUserId(killerId) else nil
	local killerState = if killer then Roster.get(killer) else nil
	-- A ghost can still get credit for a hit from before it died, but never the loot.
	if killer and killerState and not Ghosts.get(killer) then
		Inventory.addResources(killerState.inventory, dropped)
		Roster.sendInventory(killer)
	end
	return killerId
end

local function onDied(player: Player)
	if not Round.activeTeam(player) then
		returnToLobby(player)
		return
	end
	local state = Roster.get(player)
	local killerId: number? = nil
	if state then
		killerId = creditKiller(state)
		Roster.sendInventory(player)
	end
	handle(match:playerDied(player.UserId, killerId))
	returnToLobby(player) -- does nothing if they will respawn in their base
end

function Round.addPlayer(player: Player)
	-- The engine only unparents a replaced body. Its connections, and everything they hold, stay until destroyed.
	player.CharacterRemoving:Connect(function(character)
		task.defer(character.Destroy, character)
	end)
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
	-- Leaving in the middle of a fight must not deny the attacker the loot.
	local state = Roster.get(player)
	if Round.activeTeam(player) and state and state.lastHitBy then
		creditKiller(state)
	end
	Signals.PlayerRemoving.fire(player)
	ventReadyAt[player] = nil
	spawnTeams[player] = nil
	spawnTargets[player] = nil
	handle(match:playerLeft(player.UserId))
	Round.broadcast()
	task.defer(player.Destroy, player)
end

local function stepGenerators(dt: number)
	for _, live in generators do
		local info = (Config.Generators :: any)[live.gen.resource]
		live.gen.interval = Generator.intervalAt(info, match.timer)
		local rate = if match.boosted and not info.ShortenBy then Config.GeneratorBoost else 1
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
		local text = `{(Config.Resources :: any)[live.gen.resource].Name} {live.gen.stored}/{live.gen.cap}`
		if live.gen.resource ~= "silver" then -- silver comes too fast to be worth counting down
			local left = math.ceil((live.gen.interval - live.gen.elapsed) / rate - 1e-6)
			text ..= if live.gen.stored >= live.gen.cap then "\nFull" else `\nNext in {math.max(1, left)}s`
		end
		if live.label.Text ~= text then
			live.label.Text = text
		end
	end
end

local function stepHazards()
	local killY = Map.KillBelow * Config.CellSize
	for _, player in Players:GetPlayers() do
		local humanoid, root = Roster.body(player)
		if humanoid and root and not Ghosts.get(player) then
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

local function addGenerators()
	table.clear(generators)
	local function add(resource: string, cell: Cell, team: string?)
		local info = (Config.Generators :: any)[resource]
		table.insert(generators, {
			gen = Generator.new(resource, info.Interval, info.Cap),
			position = Grid.toWorld(cell),
			label = World.addGenerator(resource, cell),
			team = team,
		})
	end
	for _, base in Map.Bases do
		add("silver", base.generator, base.team)
	end
	for _, spot in Map.Generators do
		add(spot.resource, spot.cell, nil)
	end
end

-- Swaps the map while everyone is in the lobby. Returns false during a match, or for an unknown map.
function Round.setMap(id: string): boolean
	if match.phase ~= "Waiting" and match.phase ~= "Countdown" then
		return false
	end
	if Map.Id == id then
		return true
	end
	if (Round.fixedMap and id ~= Round.fixedMap) or not ActiveMap.use(id) then
		return false
	end
	World.rebuild()
	addGenerators()
	Round.broadcast()
	return true
end

function Round.run()
	-- To look at another map in Studio, set the attribute StudioMap on Workspace to its id before pressing Play.
	local studioMap = if RunService:IsStudio() then workspace:GetAttribute("StudioMap") else nil
	if type(studioMap) == "string" and not ActiveMap.use(studioMap) then
		warn(`No map is called {studioMap}`)
	end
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
	addGenerators()

	local sinceBroadcast = 0
	RunService.Heartbeat:Connect(function(dt)
		local phase = match.phase
		local waiting = if Round.held then 0 else #Players:GetPlayers()
		handle(match:step(dt, waiting, minPlayers, COUNTDOWN))
		stepHazards()
		Signals.Step.fire(dt)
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
