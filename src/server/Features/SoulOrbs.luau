--!strict
-- Orbs that only ghosts see and collect. Each one gathered gives Config.Ghosts.OrbSilver silver to
-- EACH living teammate of the ghost (not shared out between them). The ghost gets nothing.
-- A teammate waiting to respawn gets none; if nobody can receive, the orb is left where it is.
-- Clients get Effect "SoulOrbs" { orbs = { { id, seed, start } }, taken = id? } and work out positions.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Inventory = require(Shared.Rules.Inventory)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local OrbPath = require(Shared.Rules.OrbPath)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

-- Orbs collected close together are announced in one notice.
local NOTICE_EVERY = 8

type Orb = { id: number, seed: number, start: number, path: OrbPath.Path }

local region = OrbPath.region(Map.Bounds, Config.CellSize)
ActiveMap.onChange(function()
	region = OrbPath.region(Map.Bounds, Config.CellSize)
end)
local orbs: { [number]: Orb } = {} -- by slot, 1 to OrbCount
local respawnAt: { [number]: number } = {}
local nextId = 0
local viewers: { [Player]: boolean } = {}
local pending: { [Player]: number } = {} -- silver not yet announced
local noticeAt: { [Player]: number } = {}

local SoulOrbs = {}

local function snapshot(taken: number?)
	local list = {}
	for slot = 1, Config.Ghosts.OrbCount do
		local orb = orbs[slot]
		if orb then
			table.insert(list, { id = orb.id, seed = orb.seed, start = orb.start })
		end
	end
	return { orbs = list, taken = taken }
end

local function send(player: Player, data: any)
	Net.Effect:FireClient(player, "SoulOrbs", data)
end

local function sendAll(taken: number?)
	local data = snapshot(taken)
	for player in viewers do
		send(player, data)
	end
end

local function spawn(slot: number)
	nextId += 1
	-- A few tries at a path that stays out of walls and hills; on a crowded map the last one has to do.
	local seed = math.random(1, OrbPath.MaxSeed)
	local path = OrbPath.new(region, seed)
	for _ = 1, 20 do
		if OrbPath.clear(path, Map.Boxes, Config.CellSize) then
			break
		end
		seed = math.random(1, OrbPath.MaxSeed)
		path = OrbPath.new(region, seed)
	end
	orbs[slot] = { id = nextId, seed = seed, start = workspace:GetServerTimeNow(), path = path }
	respawnAt[slot] = nil
end

local function clear()
	table.clear(orbs)
	table.clear(respawnAt)
	for player in viewers do
		send(player, { orbs = {} })
	end
	table.clear(viewers)
end

-- Gives the silver to the ghost's living teammates. False if there is nobody to give it to.
local function reward(team: string): boolean
	local given = false
	for _, player in Players:GetPlayers() do
		local state = Roster.get(player)
		-- Ghosts are out of the match, so activeTeam never names one.
		if state and Round.activeTeam(player) == team then
			Inventory.addResources(state.inventory, { silver = Config.Ghosts.OrbSilver })
			Roster.sendInventory(player)
			pending[player] = (pending[player] or 0) + Config.Ghosts.OrbSilver
			given = true
		end
	end
	return given
end

local function announce()
	local now = os.clock()
	for player, amount in pending do
		if now >= (noticeAt[player] or 0) then
			Net.Notice:FireClient(player, `+{amount} silver from your team's ghosts`, "D1D5DB")
			noticeAt[player] = now + NOTICE_EVERY
			pending[player] = nil
		end
	end
end

local function step()
	local haunted = false
	if Round.phase() == "Playing" then
		for player in Ghosts.all() do
			if player.Parent then
				haunted = true
				if not viewers[player] then
					viewers[player] = true
					-- A newcomer to a running set; a fresh set is sent to everyone below.
					if next(orbs) then
						send(player, snapshot())
					end
				end
			end
		end
	end
	if not haunted then
		if next(viewers) or next(orbs) or next(respawnAt) then
			clear()
		end
		announce()
		return
	end

	for player in viewers do
		if not Ghosts.get(player) then
			viewers[player] = nil
			send(player, { orbs = {} })
		end
	end

	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	local changed = false
	for slot = 1, Config.Ghosts.OrbCount do
		local orb = orbs[slot]
		if not orb then
			if now >= (respawnAt[slot] or 0) then
				spawn(slot)
				changed = true
			end
			continue
		end
		local x, y, z = OrbPath.at(orb.path, serverNow - orb.start)
		local position = Vector3.new(x, y, z)
		for player, ghost in Ghosts.all() do
			if
				player.Parent
				and (ghost.root.Position - position).Magnitude <= Config.Ghosts.OrbRadius
				and reward(ghost.team)
			then
				orbs[slot] = nil
				respawnAt[slot] = now + Config.Ghosts.OrbRespawnSeconds
				sendAll(orb.id)
				break
			end
		end
	end
	if changed then
		sendAll()
	end
	announce()
end

local function forget(player: Player)
	viewers[player] = nil
	pending[player] = nil
	noticeAt[player] = nil
end

function SoulOrbs.start()
	Signals.Step.on(step)
	Signals.PlayerRemoving.on(forget)
	Signals.WorldReset.on(function()
		clear()
		table.clear(pending)
		table.clear(noticeAt)
	end)
end

return SoulOrbs
