--!strict
-- Practice activities for a player alone in a match: timed bridging, PvP and bed breaking against bots.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Inventory = require(Shared.Rules.Inventory)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Course = require(Shared.Rules.PracticeCourse)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)
local World = require(script.Parent.Parent.World)

type Cell = { x: number, y: number, z: number }
type Bot = { id: number, seen: boolean, missing: number }
type Session = {
	player: Player,
	team: string,
	enemy: string,
	kind: string, -- "free", "bridging", "pvp" or "beds"
	option: string?, -- bot level or bed cover
	startedAt: number?, -- set while a run is being timed
	last: number?,
	blocks: number,
	placed: { Cell }, -- the player's own blocks, cleared when the activity restarts
	kills: number,
	deaths: number,
	bot: Bot?,
	botAt: number?, -- when to spawn the next bot
	noBots: boolean,
	rebuildAt: number?,
}

local PRACTICE = Config.Practice
local session: Session? = nil
local bestBridge: { [Player]: number } = {}
local bestBed: { [Player]: { [string]: number } } = {}
local clock = 0
local sinceSend = 0
local opponentFor = 0

-- The bot module is optional: without it the activities still run, just with nobody to fight.
local function bots(): any
	local module = script.Parent.Parent:FindFirstChild("Bots")
	if not module then
		return nil
	end
	local ok, result = pcall(require, module :: any)
	return if ok then result else nil
end

local function baseOf(team: string): ActiveMap.Base
	for _, base in Map.Bases do
		if base.team == team then
			return base
		end
	end
	error(`no base for {team}`)
end

local function send(s: Session)
	local best = if s.kind == "bridging"
		then bestBridge[s.player]
		elseif s.kind == "beds" then (bestBed[s.player] or {})[s.option :: string]
		else nil
	Net.Practice:FireClient(s.player, {
		kind = s.kind,
		option = s.option,
		elapsed = if s.startedAt then clock - s.startedAt else nil,
		last = s.last,
		best = best,
		blocks = s.blocks,
		kills = s.kills,
		deaths = s.deaths,
		noBots = s.noBots,
	})
end

local function teleport(player: Player, cell: Cell, lookAt: Cell)
	local _, root = Roster.body(player)
	if root and player.Character then
		local position = Grid.standing(cell)
		local towards = Grid.toWorld(lookAt) * Vector3.new(1, 0, 1) + Vector3.new(0, position.Y, 0)
		player.Character:PivotTo(
			if (towards - position).Magnitude > 0.1 then CFrame.lookAt(position, towards) else CFrame.new(position)
		)
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function removeBot(s: Session)
	local module = bots()
	if s.bot and module then
		pcall(module.remove, s.bot.id)
	end
	s.bot, s.botAt = nil, nil
end

local function spawnBot(s: Session)
	s.botAt = nil
	local module = bots()
	local request
	if s.kind == "pvp" then
		local base = baseOf(s.team)
		request = {
			team = s.enemy,
			position = Grid.standing(Course.station(base, 3)),
			level = s.option,
			role = "fighter",
		}
	else
		local base = baseOf(s.enemy)
		request = {
			team = s.enemy,
			position = Grid.standing(base.spawn),
			level = "normal",
			role = "defender",
			home = Grid.toWorld(base.bed[1]),
		}
	end
	local ok, id = false, nil :: any
	if module then
		ok, id = pcall(module.spawn, request)
	end
	if ok and type(id) == "number" then
		s.bot = { id = id, seen = false, missing = 0 }
		s.noBots = false
	else
		s.noBots = true
	end
	send(s)
end

-- Takes down a block, whoever placed it. Beds and the map are left alone.
local function clearBlock(cell: Cell, team: string?)
	local entry = World.at(cell)
	if entry and entry.breakable and entry.kind ~= "bed" and (not team or entry.team == team) then
		World.damage(cell, 1e9, "Practice")
	end
end

local function clearCover(team: string)
	for _, step in Course.cover(baseOf(team).bed, 3) do
		clearBlock(step.cell)
	end
end

local function buildCover(team: string, cover: string)
	local layers = Course.Covers[cover]
	for _, step in Course.cover(baseOf(team).bed, #layers) do
		World.place(step.cell, layers[step.layer], team)
	end
end

local function loadout(s: Session)
	local state = Roster.get(s.player)
	if not state then
		return
	end
	state.inventory = Inventory.new()
	if s.kind == "bridging" then
		state.inventory.blocks.clay = PRACTICE.ClayStock
	elseif s.kind == "beds" then
		for _, tool in { "shovel", "axe", "pickaxe" } do
			state.inventory.owned[tool] = true
		end
	end
	Roster.sendInventory(s.player)
end

-- Puts the player where the activity starts, facing the bed to break or else the middle.
local function goToStation(s: Session)
	if s.kind == "beds" then
		local base = baseOf(s.enemy)
		teleport(s.player, Course.station(base, 4), base.bed[1])
	else
		teleport(s.player, baseOf(s.team).spawn, Map.Middle)
	end
end

local function startBedRound(s: Session)
	s.rebuildAt = nil
	clearCover(s.enemy)
	Round.restoreBed(s.enemy)
	buildCover(s.enemy, s.option :: string)
	s.startedAt = clock
end

-- Undoes whatever the current activity put into the world.
local function cleanUp(s: Session)
	removeBot(s)
	for _, cell in s.placed do
		clearBlock(cell, s.team)
	end
	if s.kind == "beds" then
		clearCover(s.enemy)
	end
	table.clear(s.placed)
	s.startedAt, s.last, s.rebuildAt = nil, nil, nil
	s.blocks, s.kills, s.deaths, s.noBots = 0, 0, 0, false
end

local function choose(s: Session, kind: string, option: string?)
	local wasFree = s.kind == "free"
	cleanUp(s)
	s.kind, s.option = kind, option
	if kind == "free" and wasFree then
		send(s)
		return
	end
	Round.restoreBed(s.team)
	Round.restoreBed(s.enemy)
	loadout(s)
	if kind ~= "free" then
		goToStation(s)
	end
	if kind == "beds" then
		startBedRound(s)
		spawnBot(s)
	elseif kind == "pvp" then
		spawnBot(s)
	end
	send(s)
end

-- The only options each activity accepts, and what it falls back to.
local OPTIONS: { [string]: { allowed: { [string]: any }, default: string }? } = {
	pvp = { allowed = { easy = true, normal = true, hard = true }, default = "easy" },
	beds = { allowed = Course.Covers, default = "clay" },
}
local KINDS = { free = true, bridging = true, pvp = true, beds = true }

local function onSetPractice(player: Player, kind: unknown, option: unknown)
	local s, state = session, Roster.get(player)
	if not (s and state and s.player == player and Round.isPractice() and Round.activeTeam(player)) then
		return
	end
	if type(kind) ~= "string" or not KINDS[kind] or not Roster.body(player) then
		return
	end
	local chosen: string? = nil
	local options = OPTIONS[kind]
	if options then
		if option == nil then
			chosen = options.default
		elseif type(option) == "string" and options.allowed[option] then
			chosen = option
		else
			return
		end
	end
	if not Roster.tryUse(state, "practice", 1) then
		return
	end
	choose(s, kind, chosen)
end

local function stepBridging(s: Session)
	local state = Roster.get(s.player)
	if state and Round.activeTeam(s.player) and state.inventory.blocks.clay < PRACTICE.ClayStock then
		state.inventory.blocks.clay = PRACTICE.ClayStock
		Roster.sendInventory(s.player)
	end
	local _, root = Roster.body(s.player)
	if not root or s.last then
		return -- a finished run stays on screen until reset
	end
	if Course.over(root.Position, s.team) then
		if s.startedAt then
			s.startedAt = nil
			send(s)
		end
	elseif not s.startedAt then
		s.startedAt = clock
		send(s)
	elseif Course.arrived(root.Position, s.team) then
		local taken = clock - s.startedAt
		s.startedAt, s.last = nil, taken
		bestBridge[s.player] = math.min(bestBridge[s.player] or math.huge, taken)
		Net.Notice:FireClient(s.player, string.format("Bridged in %.1f seconds", taken), "86EFAC")
		send(s)
	end
end

local function botGone(s: Session, killed: boolean)
	if killed and s.kind == "pvp" then
		s.kills += 1
	end
	removeBot(s)
	s.botAt = clock + PRACTICE.BotRespawnSeconds
	send(s)
end

local function stepBot(s: Session, dt: number)
	local bot = s.bot
	if not bot then
		if s.botAt and clock >= s.botAt and Round.activeTeam(s.player) then
			spawnBot(s)
		end
		return
	end
	local target = Targets.find(bot.id)
	if target and target.humanoid.Health > 0 then
		bot.seen, bot.missing = true, 0
		return
	end
	-- Dead, fallen into the void, or removed by the bot module. A moment's grace covers a slow spawn.
	bot.missing += dt
	if bot.missing >= (if bot.seen then 0.5 else 3) then
		botGone(s, bot.seen)
	end
end

local function stop()
	local s = session
	if s then
		session = nil
		removeBot(s)
		if s.player.Parent then
			Net.Practice:FireClient(s.player, nil)
		end
	end
end

local function onStep(dt: number)
	clock += dt
	local s = session
	if not s then
		return
	end
	if not Round.isPractice() then
		stop()
		return
	end
	-- Someone else has arrived, so wrap up and let a real match start.
	if #Players:GetPlayers() >= 2 then
		if opponentFor == 0 then
			Net.Notice:FireAllClients(`A challenger joined. Practice ends in {PRACTICE.OpponentNoticeSeconds} seconds.`)
		end
		opponentFor += dt
		if opponentFor >= PRACTICE.OpponentNoticeSeconds then
			cleanUp(s)
			stop()
			Round.endPractice()
			return
		end
	else
		opponentFor = 0
	end

	if s.kind == "bridging" then
		stepBridging(s)
	elseif s.kind == "pvp" or s.kind == "beds" then
		stepBot(s, dt)
	end
	if s.rebuildAt and clock >= s.rebuildAt then
		startBedRound(s)
		goToStation(s)
		send(s)
	end

	sinceSend += dt
	if sinceSend >= 1 and s.kind ~= "free" then
		sinceSend = 0
		send(s)
	end
end

local Practice = {}

function Practice.start()
	Net.SetPractice.OnServerEvent:Connect(onSetPractice)
	Signals.Step.on(onStep)
	Signals.WorldReset.on(stop)
	Signals.MatchEnded.on(stop)

	Signals.MatchStarted.on(function(practice: boolean)
		stop()
		opponentFor = 0
		if not practice then
			return
		end
		for _, player in Players:GetPlayers() do
			local team = Round.activeTeam(player)
			if team then
				Round.setPracticeRespawn(PRACTICE.RespawnSeconds)
				local enemy = if Config.Teams[1].Id == team then Config.Teams[2].Id else Config.Teams[1].Id
				local s: Session = {
					player = player,
					team = team,
					enemy = enemy,
					kind = "free",
					option = nil,
					startedAt = nil,
					last = nil,
					blocks = 0,
					placed = {},
					kills = 0,
					deaths = 0,
					bot = nil,
					botAt = nil,
					noBots = false,
					rebuildAt = nil,
				}
				session = s
				send(s)
				return
			end
		end
	end)

	Signals.BlockPlaced.on(function(cell: Cell, _: string, team: string)
		local s = session
		if s and s.kind ~= "free" and team == s.team then
			table.insert(s.placed, cell)
			s.blocks += 1
			send(s)
		end
	end)

	Signals.PlayerDied.on(function(player: Player)
		local s = session
		if not (s and s.player == player) then
			return
		end
		if s.kind == "bridging" then
			s.startedAt = nil
		elseif s.kind == "pvp" then
			s.deaths += 1
			removeBot(s) -- a fresh bot once you're back, not one waiting at your spawn
		end
		send(s)
	end)

	Signals.PlayerSpawned.on(function(player: Player, team: string?)
		local s = session
		if not (s and s.player == player and team and s.kind ~= "free") then
			return
		end
		loadout(s)
		goToStation(s)
		if s.kind == "pvp" and not s.bot then
			s.botAt = clock + 1
		end
	end)

	Signals.Hit.on(function(target: Targets.Target, _: Player?, _: number, _: string)
		local s = session
		if s and s.bot and target.id == s.bot.id and target.humanoid.Health <= 0 then
			botGone(s, true)
		end
	end)

	Signals.BedBroken.on(function(team: string, by: number?)
		local s = session
		if not (s and s.kind == "beds" and team == s.enemy) then
			return
		end
		-- Beds also fall on their own late in a match; that is rebuilt too, but isn't a time.
		if by == s.player.UserId and s.startedAt then
			local taken = clock - s.startedAt
			local times = bestBed[s.player] or {}
			bestBed[s.player] = times
			local cover = s.option :: string
			times[cover] = math.min(times[cover] or math.huge, taken)
			s.last = taken
			Net.Notice:FireClient(s.player, string.format("Bed broken in %.1f seconds", taken), "86EFAC")
		end
		s.startedAt = nil
		s.rebuildAt = clock + PRACTICE.RebuildSeconds
		send(s)
	end)

	Signals.PlayerRemoving.on(function(player: Player)
		bestBridge[player], bestBed[player] = nil, nil
		if session and session.player == player then
			stop()
		end
	end)
end

return Practice
