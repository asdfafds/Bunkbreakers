--!strict
-- The client's copy of what the server last said, plus which hotbar slot is selected.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Inventory = require(Shared.Rules.Inventory)
local Kits = require(Shared.Kits)
local Profile = require(Shared.Rules.Profile)

export type TeamInfo = { id: string, color: string, bed: boolean, alive: number, upgrades: { [string]: number } }
export type MatchInfo = {
	phase: string,
	timer: number,
	winner: string?,
	practice: boolean,
	teams: { TeamInfo },
	members: { [string]: { team: string, status: string, respawnIn: number? } },
	minPlayers: number,
	mode: string,
}

local State = {
	selected = "sword", -- a slot id from State.slots()
	inventory = Inventory.new(),
	kit = Kits.Default,
	profile = nil :: Profile.Data?, -- nil until the server has loaded it
	match = nil :: MatchInfo?,
	abilityReadyAt = 0,
	shopOpen = false,
}

local ITEM_ORDER = { "apple", "tnt", "fireball", "speed", "pearl" }

-- The hotbar, left to right. Only what the player actually has, so it stays short.
function State.slots(): { string }
	local inv = State.inventory
	local slots = { "sword", "tools" }
	for _, id in { "hammer", "bow", "crossbow", "redBow" } do
		if inv.owned[id] then
			table.insert(slots, id)
		end
	end
	for _, id in Config.BlockOrder do
		if inv.blocks[id] > 0 then
			table.insert(slots, id)
		end
	end
	for _, id in ITEM_ORDER do
		if inv.items[id] > 0 then
			table.insert(slots, id)
		end
	end
	return slots
end

function State.isBlock(slot: string): boolean
	return State.inventory.blocks[slot] ~= nil
end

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
