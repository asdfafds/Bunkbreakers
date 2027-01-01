--!strict
-- Turns match moments into Net.Effect messages. It only listens: no client can ask for one of these.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local FxLimit = require(Shared.Rules.FxLimit)
local SoundBook = require(Shared.SoundBook)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local World = require(script.Parent.Parent.World)

local WorldFx = {}

-- Shared by everybody, so a blast or a wall can't send dozens of messages at once.
local placed = FxLimit.new(12, 8)
local broken = FxLimit.new(15, 12)
local struck: { [Player]: FxLimit.FxLimit } = {}
local ventAt: { [Player]: number } = {}
local collapsed = false
local bedHits = FxLimit.new(8, 4)
local bedHp: { [string]: number } = {}

local function send(player: Player, name: string, data: any)
	Net.Effect:FireClient(player, name, data)
end

-- Only those close enough to hear it. Anyone without a body (ghosts, spectators) may be looking from anywhere.
local function sendNear(position: Vector3, range: number, name: string, data: any)
	for _, player in Players:GetPlayers() do
		local _, root = Roster.body(player)
		if not root or (root.Position - position).Magnitude <= range then
			send(player, name, data)
		end
	end
end

local function blockEffect(name: string, sound: string, limit: FxLimit.FxLimit, cell: any, kind: string, team: string?)
	local entry = SoundBook[sound .. kind:sub(1, 1):upper() .. kind:sub(2)]
	if not entry or not limit:take(os.clock()) then
		return -- beds have their own, bigger moment
	end
	local position = Grid.toWorld(cell)
	sendNear(position, (entry.Range or 80) * 1.2, name, { position = position, kind = kind, team = team })
end

local function bedPosition(team: string): Vector3?
	for _, base in Map.Bases do
		if base.team == team then
			return (Grid.toWorld(base.bed[1]) + Grid.toWorld(base.bed[2])) / 2
		end
	end
	return nil
end

local function onBedBroken(team: string, byUserId: number?)
	local position = bedPosition(team)
	-- A bed nobody broke has collapsed. Every bed goes at once, so the announcement plays once.
	local collapse = byUserId == nil
	for _, player in Players:GetPlayers() do
		if position then
			send(player, "FxBedBurst", { position = position, team = team })
		end
		if not collapse then
			send(player, "FxBedBroken", { team = team, mine = Round.teamOf(player) == team })
		elseif not collapsed then
			send(player, "FxBedCollapse", nil)
		end
	end
	collapsed = collapsed or collapse
end

-- Damage has no signal, so watch the beds' health. The final hit is the burst's job.
-- Only those nearby are told: warning the owners from afar is what the Bed Alarm is sold for.
local function watchBeds()
	for _, base in Map.Bases do
		local entry = World.at(base.bed[1])
		local hp = if entry and entry.kind == "bed" then entry.hp else nil
		local before = bedHp[base.team]
		bedHp[base.team] = hp :: any
		if hp and before and hp < before and bedHits:take(os.clock()) then
			local position = bedPosition(base.team) :: Vector3
			sendNear(position, 90, "FxBedHit", { position = position, team = base.team })
		end
	end
end

-- Round launches from vents without telling anyone, so look for someone on a vent moving at launch speed.
local function watchVents()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local _, root = Roster.body(player)
		if not root or root.AssemblyLinearVelocity.Y < Config.VentSpeed * 0.8 or now < (ventAt[player] or 0) then
			continue
		end
		for _, cell in Map.Vents do
			local offset = root.Position - Grid.toWorld(cell)
			if math.abs(offset.X) < 3 and math.abs(offset.Z) < 3 and offset.Y > -3 and offset.Y < 8 then
				ventAt[player] = now + Config.VentCooldown
				local position = Grid.toWorld(cell)
				sendNear(position, 110, "FxVent", { position = position })
				break
			end
		end
	end
end

function WorldFx.start()
	Signals.BlockPlaced.on(function(cell, kind: string, team: string)
		blockEffect("FxBlockPlaced", "Place", placed, cell, kind, team)
	end)
	Signals.BlockBroken.on(function(cell, kind: string, team: string?)
		blockEffect("FxBlockBroken", "Break", broken, cell, kind, team)
	end)
	Signals.Hit.on(function(target, attacker: Player?, _damage: number, _source: string)
		local victim: Player? = target.player
		if victim then
			local limit = struck[victim]
			if not limit then
				limit = FxLimit.new(6, 2)
				struck[victim] = limit
			end
			if (limit :: FxLimit.FxLimit):take(os.clock()) then
				send(victim, "FxStruck", nil)
			end
		elseif attacker and target.humanoid.Health <= 0 then
			send(attacker, "FxKill", { final = false }) -- a bot; players are reported by PlayerDied
		end
	end)
	Signals.PlayerDied.on(function(victim: Player, killerUserId: number?, final: boolean)
		local killer = if killerUserId then Players:GetPlayerByUserId(killerUserId) else nil
		if killer and killer ~= victim then
			send(killer, "FxKill", { final = final })
		end
	end)
	Signals.BedBroken.on(onBedBroken)
	Signals.MatchStarted.on(function()
		collapsed = false
		Net.Effect:FireAllClients("FxMatchStart", nil)
	end)
	Signals.MatchEnded.on(function(winner: string?)
		for _, player in Players:GetPlayers() do
			local team = Round.teamOf(player)
			-- Spectators and draws get no fanfare either way.
			if winner and team then
				send(player, "FxMatchEnd", { won = team == winner })
			end
		end
	end)
	Signals.Step.on(watchVents)
	Signals.Step.on(watchBeds)
	ActiveMap.onChange(function()
		table.clear(bedHp)
	end)
	Signals.PlayerRemoving.on(function(player: Player)
		struck[player], ventAt[player] = nil, nil
	end)
	Signals.WorldReset.on(function()
		collapsed = false
		table.clear(bedHp)
		table.clear(struck)
		table.clear(ventAt)
	end)
end

return WorldFx
