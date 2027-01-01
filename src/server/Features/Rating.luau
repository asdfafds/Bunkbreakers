--!strict
-- Moves ranked ratings. A team's result is settled as soon as it is out (everyone still standing finished above
-- it), so being disconnected afterwards costs nothing. Leaving before that is a loss to every other team, written
-- at once: Signals.PlayerRemoving fires before Main releases the profile.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Profile = require(Shared.Rules.Profile)
local Rules = require(Shared.Rules.Rating)
local Profiles = require(script.Parent.Parent.Profiles)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

-- place: nil while standing; otherwise the higher finished better
type Team = { average: number, place: number? }

local records: { [Player]: string } = {} -- the team of each player still owed a result
local teams: { [string]: Team } = {}
local outs = 0 -- how many times teams have gone out, which orders them
local startedAt = 0
local live = false
local closing = false -- a server shutting down takes everyone out, which is nobody's loss

local function longEnough(): boolean
	return os.clock() - startedAt >= Config.Ranked.MinSeconds
end

-- `place` nil is a loss to every other team.
local function settle(player: Player, name: string, place: number?)
	records[player] = nil
	local rivals: { Rules.Rival } = {}
	for other, team in teams do
		if other ~= name then
			local score = if place then Rules.score(place, team.place or math.huge) else 0
			table.insert(rivals, { average = team.average, score = score })
		end
	end
	local before, after = 0, 0
	local written = Profiles.update(player, function(data)
		before = data.rating
		after = Rules.apply(before, Rules.change(teams[name].average, rivals, data.ranked))
		data.rating = after
		data.ranked += 1
		return nil
	end)
	if written then
		player:SetAttribute("RankBefore", before)
		player:SetAttribute("RankAfter", after)
	end
end

-- Notes which teams have gone out since the last look. Those found together finished level.
local function sweep()
	local found = false
	for name, team in teams do
		if not team.place and Round.livingCount(name) == 0 then
			if not found then
				found = true
				outs += 1
			end
			team.place = outs
		end
	end
end

local function settleFinished()
	if not longEnough() then
		return
	end
	for player, name in records do
		local place = teams[name].place
		if place then
			settle(player, name, place)
		end
	end
end

local function stop()
	live = false
	table.clear(records)
	table.clear(teams)
end

local function begin(practice: boolean)
	stop()
	outs, startedAt = 0, os.clock()
	local ratings: { [string]: { number } } = {}
	local count = 0
	for _, player in Players:GetPlayers() do
		player:SetAttribute("RankBefore", nil)
		player:SetAttribute("RankAfter", nil)
		local name = Round.teamOf(player)
		if name then
			local data = Profiles.get(player)
			local list = ratings[name] or {}
			ratings[name] = list
			table.insert(list, if data then data.rating else Profile.StartRating)
			records[player] = name
			count += 1
		end
	end
	local sides = 0
	for name, list in ratings do
		teams[name] = { average = Rules.average(list), place = nil }
		sides += 1
	end
	live = Round.ranked and not practice and sides >= 2 and count >= Config.Ranked.MinPlayers
	if not live then
		stop()
	end
end

-- Teams still standing at the end finished above all that went out, the winner above the rest of them.
local function finish(winner: string?)
	if not live then
		return
	end
	sweep()
	for name, team in teams do
		if not team.place then
			team.place = outs + (if name == winner then 2 else 1)
		end
	end
	settleFinished()
	stop()
end

local function leave(player: Player)
	local name = records[player]
	if live and name and not closing then
		sweep()
		settle(player, name, teams[name].place)
	end
	records[player] = nil
end

local function check()
	if live then
		sweep()
		settleFinished()
	end
end

local Rating = {}

function Rating.start()
	Signals.MatchStarted.on(begin)
	Signals.PlayerDied.on(function(_player: Player, _killer: number?, final: boolean)
		if final then
			check()
		end
	end)
	Signals.Step.on(check)
	Signals.PlayerRemoving.on(leave)
	Signals.MatchEnded.on(finish)
	Signals.WorldReset.on(stop)
	game:BindToClose(function()
		closing = true
	end)
end

return Rating
