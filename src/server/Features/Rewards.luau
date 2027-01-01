--!strict
-- Pays stars and counts stats when a real match ends. Practice (the only place with bots) never counts, and
-- leaving before the end forfeits everything.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.Rewards)
local Config = require(Shared.Config)
local Profiles = require(script.Parent.Parent.Profiles)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

type Record = {
	team: string,
	tally: Rules.Tally,
	outAt: number?,
	-- What they were last seen with, to notice a change. Cleared while dead.
	anchor: Vector3?,
	carried: { [string]: number }?,
	ability: number?,
}

local SAMPLE = 1 -- seconds between looks at where everyone is and what they carry

local records: { [Player]: Record } = {}
local startedAt = 0
local counting = false
local sinceSample = 0

local function recordOf(userId: unknown): Record?
	local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	return if player then records[player] else nil
end

local function did(record: Record?)
	if record and counting and not record.outAt then
		Rules.seen(record.tally, os.clock() - startedAt, true)
	end
end

local function forget(record: Record)
	record.anchor, record.carried = nil, nil
end

-- Walking a real distance, spending anything (building, buying, shooting, eating) or using the ability.
local function look(player: Player, record: Record)
	local state, humanoid, root = Roster.get(player), Roster.body(player)
	if record.outAt or not (state and humanoid and root) then
		forget(record)
		return
	end
	local active = false

	local position, anchor = root.Position, record.anchor
	if not anchor then
		record.anchor = position
	elseif ((position - anchor) * Vector3.new(1, 0, 1)).Magnitude >= Config.Rewards.MoveStuds then
		record.anchor, active = position, true
	end

	local carried: { [string]: number } = {}
	local inventory = state.inventory
	for _, stacks in { inventory.resources, inventory.blocks, inventory.items } do
		for id, count in stacks do
			carried[id] = count
			local before = record.carried
			if before and count < (before[id] or 0) then
				active = true
			end
		end
	end
	record.carried = carried

	local ability = state.cooldowns.ability
	if ability and ability ~= record.ability then
		active = true
	end
	record.ability = ability

	Rules.seen(record.tally, os.clock() - startedAt, active)
end

-- Studio only: a playtest can set workspace's StudioRewardSeconds to have a solo practice match pay as if
-- that many seconds had been played.
local function pretendSeconds(): number?
	local value = if RunService:IsStudio() then workspace:GetAttribute("StudioRewardSeconds") else nil
	return if type(value) == "number" then value else nil
end

local function finish(winner: string?)
	local pretend = pretendSeconds()
	if not counting and not pretend then
		return
	end
	local now = os.clock()
	for player, record in records do
		local tally, won = record.tally, winner == record.team
		local seconds = pretend or (record.outAt or now) - startedAt
		local stars, lines = Rules.earned(tally, seconds, won, if pretend then nil else Rules.tookPart(tally))
		local saved = Profiles.update(player, function(data)
			data.stars += stars
			local stats = data.stats
			stats.matches = (stats.matches or 0) + 1
			stats.wins = (stats.wins or 0) + (if won then 1 else 0)
			stats.kills = (stats.kills or 0) + tally.kills
			stats.finals = (stats.finals or 0) + tally.finals
			stats.beds = (stats.beds or 0) + tally.beds
			return nil
		end)
		local data = Profiles.get(player)
		Net.MatchSummary:FireClient(player, {
			won = won,
			winner = winner,
			stars = stars,
			lines = lines,
			total = if data then data.stars else nil,
			saved = saved,
			pending = saved and Profiles.struggling(player),
		})
	end
	table.clear(records)
end

local Rewards = {}

function Rewards.start()
	Signals.MatchStarted.on(function(practice: boolean)
		table.clear(records)
		startedAt, counting = os.clock(), not practice
		for _, player in Players:GetPlayers() do
			local team = Round.teamOf(player)
			if team then
				records[player] = { team = team, tally = Rules.tally(), outAt = nil }
			end
		end
	end)

	Signals.Step.on(function(dt: number)
		sinceSample += dt
		if counting and sinceSample >= SAMPLE then
			sinceSample = 0
			for player, record in records do
				look(player, record)
			end
		end
	end)
	-- A spawn moves you without you doing anything.
	Signals.PlayerSpawned.on(function(player: Player)
		local record = records[player]
		if record then
			forget(record)
		end
	end)
	Signals.Hit.on(function(_target: unknown, attacker: Player?)
		did(if attacker then records[attacker] else nil)
	end)
	-- Breaking costs nothing, so the request is the only sign of who is doing it.
	Net.Break.OnServerEvent:Connect(function(player: Player)
		did(records[player])
	end)

	Signals.PlayerDied.on(function(player: Player, killerId: number?, final: boolean)
		local victim, killer = records[player], recordOf(killerId)
		if victim and killer and killer.team ~= victim.team then
			Rules.kill(killer.tally, player.UserId, final)
		end
		if victim then
			forget(victim)
		end
		if victim and final then
			victim.outAt = os.clock()
		end
	end)

	Signals.BedBroken.on(function(team: string, by: number?)
		local breaker = recordOf(by)
		if breaker and breaker.team ~= team then
			breaker.tally.beds += 1
		end
	end)

	Signals.PlayerRemoving.on(function(player: Player)
		records[player] = nil
	end)
	Signals.MatchEnded.on(finish)
	Signals.WorldReset.on(function()
		table.clear(records)
		counting = false
	end)

	-- Studio only: lets a playtest hand out stars to try unlocking.
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("StudioStars"):Connect(function()
			local stars = workspace:GetAttribute("StudioStars")
			for _, player in Players:GetPlayers() do
				Profiles.update(player, function(data)
					data.stars = if type(stars) == "number" then stars else data.stars
					return nil
				end)
			end
		end)
	end
end

return Rewards
