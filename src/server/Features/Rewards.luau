--!strict
-- Pays stars and counts stats when a real match ends. Practice (the only place with bots) never counts, and
-- leaving before the end forfeits everything.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.Rewards)
local Profiles = require(script.Parent.Parent.Profiles)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

type Record = { team: string, tally: Rules.Tally, outAt: number? }

local records: { [Player]: Record } = {}
local startedAt = 0
local counting = false

local function recordOf(userId: unknown): Record?
	local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	return if player then records[player] else nil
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
		local stars, lines = Rules.earned(tally, seconds, won)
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

	Signals.PlayerDied.on(function(player: Player, killerId: number?, final: boolean)
		local victim, killer = records[player], recordOf(killerId)
		if victim and killer and killer.team ~= victim.team then
			Rules.kill(killer.tally, player.UserId, final)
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
