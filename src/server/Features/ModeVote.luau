--!strict
-- The lobby vote for Solos to Quints. The leading mode is handed to Round as soon as it changes, so it is
-- already in place whenever the countdown runs out.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local COOLDOWN = 0.3

local votes: { [Player]: string } = {}
local lastPlayed: string = Config.DefaultMode

local valid: { [string]: boolean } = {}
for _, mode in Config.Modes do
	valid[mode.Id] = true
end

local function open(): boolean
	local phase = Round.phase()
	return phase == "Waiting" or phase == "Countdown"
end

-- A tie for first place keeps the mode that was last played.
local function tally(): ({ [string]: number }, string)
	local counts: { [string]: number } = {}
	for _, mode in Config.Modes do
		counts[mode.Id] = 0
	end
	for _, id in votes do
		counts[id] += 1
	end
	local best, leading, tied = 0, Config.DefaultMode, false
	for _, mode in Config.Modes do
		local count = counts[mode.Id]
		if count > best then
			best, leading, tied = count, mode.Id, false
		elseif count == best and best > 0 then
			tied = true
		end
	end
	return counts, if tied then lastPlayed else leading
end

local function sendTo(player: Player)
	local counts, leading = tally()
	Net.Votes:FireClient(player, counts, leading, votes[player])
end

local function publish(leaver: Player?)
	if open() then
		local _, leading = tally()
		if Round.mode().Id ~= leading then
			Round.setMode(leading)
			Round.broadcast()
		end
	end
	for _, player in Players:GetPlayers() do
		if player ~= leaver then
			sendTo(player)
		end
	end
end

local function onVote(player: Player, id: unknown)
	local state = Roster.get(player)
	if not state or not open() or type(id) ~= "string" or not valid[id] then
		return
	end
	if votes[player] == id or not Roster.tryUse(state, "voteMode", COOLDOWN) then
		return
	end
	votes[player] = id
	publish(nil)
end

return {
	start = function()
		Net.VoteMode.OnServerEvent:Connect(onVote)
		Net.Ready.OnServerEvent:Connect(function(player)
			local state = Roster.get(player)
			if state and Roster.tryUse(state, "voteReady", 1) then
				sendTo(player)
			end
		end)
		Signals.MatchStarted.on(function()
			lastPlayed = Round.mode().Id
			table.clear(votes)
			publish(nil)
		end)
		Signals.WorldReset.on(function()
			publish(nil)
		end)
		Signals.PlayerRemoving.on(function(player: Player)
			votes[player] = nil
			publish(player)
		end)
	end,
}
