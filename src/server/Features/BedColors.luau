--!strict
-- Players pick a bed colour; each team's bed takes its members' favourite.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BedColorVote = require(Shared.Rules.BedColorVote)
local BedColors = require(Shared.BedColors)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local World = require(script.Parent.Parent.World)

local LOCK_AFTER = 30 -- seconds into a match
local COOLDOWN = 0.2

local votes = BedColorVote.new()
local applied: { [string]: string } = {} -- what each team's bed is using

local function membersOf(team: string, leaving: Player?): { Player }
	local members = {}
	for _, player in Players:GetPlayers() do
		if player ~= leaving and Round.teamOf(player) == team then
			table.insert(members, player)
		end
	end
	return members
end

local function send(player: Player)
	local team = if Round.phase() == "Playing" then Round.teamOf(player) else nil
	Net.BedColor:FireClient(player, {
		pick = BedColorVote.pickOf(votes, player.UserId),
		team = team,
		color = if team then applied[team] else nil,
	})
end

local function apply(team: string, leaving: Player?)
	local members = membersOf(team, leaving)
	local ids = {}
	for _, player in members do
		table.insert(ids, player.UserId)
	end
	local color = BedColorVote.winner(votes, ids) or BedColors.defaultFor(team)
	applied[team] = color
	World.setBedColor(team, color)
	for _, player in members do
		send(player)
	end
end

local function onPick(player: Player, colorId: unknown)
	local state = Roster.get(player)
	if not state or not Roster.tryUse(state, "bedColor", COOLDOWN) then
		return
	end
	local team = if Round.phase() == "Playing" then Round.teamOf(player) else nil
	-- A team's colour is fixed early on. Anyone not in the match is choosing for the next one.
	if team and Round.time() > LOCK_AFTER then
		send(player)
		return
	end
	if not BedColorVote.pick(votes, player.UserId, colorId, BedColors.ById) then
		return
	end
	if team then
		apply(team)
	else
		send(player)
	end
end

return {
	start = function()
		Net.PickBedColor.OnServerEvent:Connect(onPick)
		Net.Ready.OnServerEvent:Connect(function(player)
			local state = Roster.get(player)
			if state and Roster.tryUse(state, "bedColorReady", 1) then
				send(player)
			end
		end)
		Signals.MatchStarted.on(function()
			table.clear(applied)
			for _, info in Config.Teams do
				apply(info.Id)
			end
			for _, player in Players:GetPlayers() do
				if not Round.teamOf(player) then
					send(player)
				end
			end
		end)
		Signals.PlayerRemoving.on(function(player: Player)
			local team = if Round.phase() == "Playing" then Round.teamOf(player) else nil
			BedColorVote.remove(votes, player.UserId)
			if team and Round.time() <= LOCK_AFTER then
				apply(team, player)
			end
		end)
		Signals.WorldReset.on(function()
			table.clear(applied)
			for _, player in Players:GetPlayers() do
				send(player)
			end
		end)
	end,
}
