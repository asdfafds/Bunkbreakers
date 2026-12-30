--!strict
-- The client's copy of what the server last said, plus which hotbar slot is selected.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Inventory = require(Shared.Rules.Inventory)
local Kits = require(Shared.Kits)

export type TeamInfo = { id: string, color: string, bed: boolean, alive: number, upgrades: { [string]: number } }
export type MatchInfo = {
	phase: string,
	timer: number,
	winner: string?,
	practice: boolean,
	teams: { TeamInfo },
	members: { [string]: { team: string, status: string } },
	minPlayers: number,
}

local slots = { "sword", "pick" }
for _, block in Config.BlockOrder do
	table.insert(slots, block)
end

local State = {
	Slots = slots,
	slot = 1,
	inventory = Inventory.new(),
	kit = Kits.Default,
	match = nil :: MatchInfo?,
	abilityReadyAt = 0,
	shopOpen = false,
}

function State.me(): { team: string, status: string }?
	return if State.match then State.match.members[tostring(Players.LocalPlayer.UserId)] else nil
end

function State.canAct(): boolean
	local me = State.me()
	return State.match ~= nil and State.match.phase == "Playing" and me ~= nil and me.status == "alive"
end

function State.myTeam(): TeamInfo?
	local me = State.me()
	if me and State.match then
		for _, team in State.match.teams do
			if team.id == me.team then
				return team
			end
		end
	end
	return nil
end

return State
