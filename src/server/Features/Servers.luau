--!strict
-- Separate match servers. One place does both jobs: a public server is the lobby, where players queue, and a
-- reserved server is a match server, which plays one match and sends everyone back. Off unless
-- Config.Servers.Enabled, and then this file changes nothing. See docs/SERVERS.md.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Maps.Catalog)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Profile = require(Shared.Rules.Profile)
local LobbyQueue = require(script.Parent.Parent.Matchmaking.LobbyQueue)
local MatchHost = require(script.Parent.Parent.Matchmaking.MatchHost)
local Profiles = require(script.Parent.Parent.Profiles)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local ServerServices = require(script.Parent.Parent.ServerServices)
local Signals = require(script.Parent.Parent.Signals)

local PROBE_SECONDS = 30
local COOLDOWN = 1

local Servers = {}

-- Runs `fn` every `seconds`, off the frame so that it may yield.
local function every(seconds: number, fn: () -> ())
	local since = seconds
	Signals.Step.on(function(dt: number)
		since += dt
		if since >= seconds then
			since = 0
			task.spawn(fn)
		end
	end)
end

local function partyOf(player: Player): { Player }
	local party = (player :: any).PartyId
	if type(party) ~= "string" or party == "" then
		return { player }
	end
	local list = { player }
	for _, other in Players:GetPlayers() do
		if other ~= player and (other :: any).PartyId == party then
			table.insert(list, other)
		end
	end
	return list
end

function Servers.lobby(backend: ServerServices.Backend)
	local settings = Config.Servers
	local up = false -- whether matchmaking works; until it does, this server plays its own matches
	local maps, isMap, isMode = {}, {}, {}
	for _, map in Catalog do
		table.insert(maps, map.Id)
		isMap[map.Id] = true
	end
	for _, mode in Config.Modes do
		isMode[mode.Id] = true
	end
	-- The lobby votes double as what each player would like from matchmaking.
	local wantsMode: { [Player]: string } = {}
	local wantsMap: { [Player]: string } = {}

	local function send(player: Player, status: LobbyQueue.Status)
		local message: any = table.clone(status)
		message.enabled = up
		Net.QueueState:FireClient(player, message)
	end

	local queue = LobbyQueue.new(backend, {
		settings = {
			modes = Config.Modes :: any,
			teams = #Config.Teams,
			minPlayers = settings.MinPlayers,
			smallAfter = settings.SmallStartAfter,
			window = settings.RatingWindow,
			widen = settings.RatingWiden,
		},
		maps = maps,
		notify = function(userId, status)
			local player = Players:GetPlayerByUserId(userId)
			if player then
				send(player, status)
			end
		end,
	})

	local function setUp(value: boolean)
		if value == up then
			return
		end
		up = value
		Round.held = value
		workspace:SetAttribute("QueueLobby", value) -- Features/LobbyPractice
		if not value then
			queue:clear("Matchmaking isn't available right now. You can play here instead.")
		end
		for _, player in Players:GetPlayers() do
			send(player, queue:status(player.UserId))
		end
	end

	local probedAt = -math.huge
	every(settings.PollSeconds, function()
		local now = backend.now()
		if not up and now - probedAt < PROBE_SECONDS then
			return
		end
		if now - probedAt >= PROBE_SECONDS then
			probedAt = now
			queue:probe()
		end
		queue:tick()
		setUp(queue:healthy())
	end)

	Net.Queue.OnServerEvent:Connect(function(player: Player, kind: unknown)
		local state = Roster.get(player)
		if not state or not up or (kind ~= "casual" and kind ~= "ranked" and kind ~= "leave") then
			return
		end
		if Round.activeTeam(player) or not Roster.tryUse(state, "queue", COOLDOWN) then
			return
		end
		if kind == "leave" then
			queue:leave(player.UserId)
			return
		end
		local ids, rating = {}, 0
		for _, member in partyOf(player) do
			table.insert(ids, member.UserId)
			local data = Profiles.get(member)
			rating += if data then data.rating else Profile.StartRating
		end
		local _, why =
			queue:join(ids, kind :: string, wantsMode[player] or Config.DefaultMode, wantsMap[player], rating / #ids)
		if why then
			Net.Notice:FireClient(player, why)
		end
	end)
	Net.VoteMode.OnServerEvent:Connect(function(player: Player, id: unknown)
		if type(id) == "string" and isMode[id] then
			wantsMode[player] = id
		end
	end)
	Net.VoteMap.OnServerEvent:Connect(function(player: Player, id: unknown)
		if type(id) == "string" and isMap[id] then
			wantsMap[player] = id
		end
	end)
	Net.Ready.OnServerEvent:Connect(function(player: Player)
		local state = Roster.get(player)
		if state and Roster.tryUse(state, "queueReady", COOLDOWN) then
			send(player, queue:status(player.UserId))
		end
	end)
	Signals.PlayerRemoving.on(function(player: Player)
		wantsMode[player], wantsMap[player] = nil, nil
		queue:playerLeft(player.UserId)
	end)
	return queue
end

function Servers.match(backend: ServerServices.Backend)
	local teams = {}
	for _, team in Config.Teams do
		table.insert(teams, team.Id)
	end
	local function playerOf(userId: number): Player?
		return Players:GetPlayerByUserId(userId)
	end
	local host = MatchHost.new(backend, {
		present = function()
			local ids = {}
			for _, player in Players:GetPlayers() do
				table.insert(ids, player.UserId)
			end
			return ids
		end,
		phase = Round.phase,
		inMatch = function(userId)
			local player = playerOf(userId)
			return player ~= nil and Round.teamOf(player) ~= nil
		end,
		setup = function(plan)
			Round.setMap(plan.map)
			Round.fixedMap = plan.map
			Round.ranked = plan.kind == "ranked"
			workspace:SetAttribute("Ranked", Round.ranked)
		end,
		hold = function(held)
			Round.held = held
		end,
		notify = function(userId, text)
			local player = playerOf(userId)
			if player then
				Net.Notice:FireClient(player, text)
			end
		end,
	}, Config.Modes :: any, teams, Config.Servers.ArriveSeconds)
	Round.plan = function()
		return host:plan()
	end
	every(1, function()
		host:tick()
	end)
	Signals.PlayerRemoving.on(function(player: Player)
		host:playerLeft(player.UserId)
	end)
	return host
end

function Servers.start()
	if ServerServices.inStudio() then
		-- Nothing real works here. A tester can set this attribute on Workspace to try the lobby's button.
		local tried = false
		Signals.Step.on(function()
			if not tried and workspace:GetAttribute("StudioServers") == "fake" then
				tried = true
				local backend = ServerServices.fake(ServerServices.fakeStore(), function()
					return workspace:GetServerTimeNow()
				end, "studio", nil)
				Servers.lobby(backend)
			end
		end)
		return
	end
	if not Config.Servers.Enabled then
		return
	end
	local backend = ServerServices.real()
	if backend.reservedId then
		Servers.match(backend)
	elseif not backend.isVip then -- a private server's friends just play together in it
		local queue = Servers.lobby(backend)
		game:BindToClose(function()
			queue:close()
		end)
	end
end

return Servers
