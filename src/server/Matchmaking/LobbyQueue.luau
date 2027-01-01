--!strict
-- A lobby server's side of matchmaking.
--
-- Each waiting group is a "ticket" in a sorted map shared by every server. One lobby server at a time holds a
-- short lease and makes the matches. It marks each chosen ticket with the match id, then writes the match
-- record. Whoever writes that record first decides it: "go" from the matchmaker, or "cancelled" from a server
-- that has waited too long. So a matchmaker that dies half way can neither strand anyone nor start the match
-- twice. Each lobby server teleports only its own players.
--
-- join, leave and playerLeft only change local state. Everything that yields happens in tick, one at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Queue = require(ReplicatedStorage:WaitForChild("Shared").Rules.Queue)
local ServerServices = require(script.Parent.Parent.ServerServices)
local Travel = require(script.Parent.Travel)

local TICKET_TTL = 60
local STALE = 20 -- a ticket not refreshed for this long belongs to a dead server
local LEASE = 12
local CLAIM = 20 -- how long a claimed ticket waits for the match record
local MATCH_TTL = 30 * 60
local FAILURES = 3 -- store failures in a row that mean it is down

type Group = Queue.Group & { claimed: boolean, removed: boolean }

export type Status = { status: "idle" | "queued" | "found" | "joining", kind: string?, text: string? }

export type Options = {
	settings: Queue.Settings,
	maps: { string },
	notify: (userId: number, status: Status) -> (),
}

local LobbyQueue = {}
LobbyQueue.__index = LobbyQueue

export type LobbyQueue = typeof(setmetatable(
	{} :: {
		backend: ServerServices.Backend,
		options: Options,
		travel: Travel.Travel,
		groups: { [string]: Group },
		byUser: { [number]: Group },
		failures: number,
		busy: boolean,
		serial: number,
	},
	LobbyQueue
))

local function notifyAll(self: LobbyQueue, players: { number }, status: Status)
	for _, id in players do
		self.options.notify(id, status)
	end
end

function LobbyQueue.new(backend: ServerServices.Backend, options: Options): LobbyQueue
	local self: LobbyQueue
	local travel = Travel.new(backend, function(userId)
		options.notify(userId, { status = "idle", text = "Couldn't join the match. Please queue again." })
	end)
	self = setmetatable({
		backend = backend,
		options = options,
		travel = travel,
		groups = {},
		byUser = {},
		failures = 0,
		busy = false,
		serial = 0,
	}, LobbyQueue)
	backend.onTeleportFailed(function(userId, result)
		travel:failed(userId, result)
	end)
	return self
end

function LobbyQueue.healthy(self: LobbyQueue): boolean
	return self.failures < FAILURES
end

local function record(self: LobbyQueue, ok: boolean)
	self.failures = if ok then 0 else self.failures + 1
end

function LobbyQueue.status(self: LobbyQueue, userId: number): Status
	local group = self.byUser[userId]
	if self.travel:travelling(userId) then
		return { status = "joining" }
	elseif group then
		return { status = if group.claimed then "found" else "queued", kind = group.kind }
	end
	return { status = "idle" }
end

-- `players` is the whole party. Returns false, with why, if they can't queue.
function LobbyQueue.join(
	self: LobbyQueue,
	players: { number },
	kind: string,
	mode: string,
	map: string?,
	rating: number
): (boolean, string?)
	if (kind ~= "casual" and kind ~= "ranked") or #players == 0 then
		return false, nil
	end
	local largest = 0
	for _, info in self.options.settings.modes do
		largest = math.max(largest, info.TeamSize)
	end
	if #players > largest then
		return false, `Parties of more than {largest} can't queue`
	end
	for _, id in players do
		if self.byUser[id] or self.travel:travelling(id) then
			return false, nil
		end
	end
	self.serial += 1
	local group: Group = {
		key = `{self.backend.jobId}:{self.serial}`,
		players = table.clone(players),
		kind = kind,
		mode = mode,
		map = map,
		rating = rating,
		joined = self.backend.now(),
		claimed = false,
		removed = false,
	}
	self.groups[group.key] = group
	for _, id in players do
		self.byUser[id] = group
	end
	notifyAll(self, players, { status = "queued", kind = kind })
	return true, nil
end

local function forget(self: LobbyQueue, group: Group)
	group.removed = true -- the ticket is deleted on the next tick
	for _, id in group.players do
		self.byUser[id] = nil
	end
end

-- Any one of a party leaving the queue takes the party out. Too late once a match is being made.
function LobbyQueue.leave(self: LobbyQueue, userId: number): boolean
	local group = self.byUser[userId]
	if not group or group.claimed then
		return false
	end
	forget(self, group)
	notifyAll(self, group.players, { status = "idle" })
	return true
end

-- The rest of the party stays queued.
function LobbyQueue.playerLeft(self: LobbyQueue, userId: number)
	self.travel:drop(userId)
	local group = self.byUser[userId]
	if group then
		self.byUser[userId] = nil
		table.remove(group.players, table.find(group.players, userId) :: number)
		if #group.players == 0 then
			group.removed = true
		end
	end
end

-- Gives up on matchmaking: everyone waiting is let go.
function LobbyQueue.clear(self: LobbyQueue, text: string?)
	for _, group in self.groups do
		if not group.removed then
			forget(self, group)
			notifyAll(self, group.players, { status = "idle", text = text })
		end
	end
end

-- Takes this server's tickets away, for when it shuts down.
function LobbyQueue.close(self: LobbyQueue)
	self:clear()
	for key in self.groups do
		self.backend.remove("tickets", key)
	end
end

local function start(self: LobbyQueue, group: Group, matchId: string)
	forget(self, group)
	if self.backend.remove("tickets", group.key) then
		self.groups[group.key] = nil
	end
	local players = table.clone(group.players)
	notifyAll(self, players, { status = "joining", text = "Match found! Joining..." })
	self.travel:send(players, matchId)
end

-- Refreshes the ticket and deals with any claim on it.
local function refresh(self: LobbyQueue, group: Group)
	local now = self.backend.now()
	local ok, ticket = self.backend.update("tickets", group.key, function(old)
		return {
			players = group.players,
			kind = group.kind,
			mode = group.mode,
			map = group.map,
			rating = group.rating,
			joined = group.joined,
			stamp = now,
			claim = if old then old.claim else nil,
		},
			group.joined
	end, TICKET_TTL)
	record(self, ok)
	if not ok or not ticket or group.removed then
		return
	end
	local claim = ticket.claim
	if not claim then
		group.claimed = false
		return
	end
	if not group.claimed then
		group.claimed = true
		notifyAll(self, group.players, { status = "found", kind = group.kind, text = "Match found..." })
	end
	local read, match = self.backend.get("matches", claim.match)
	record(self, read)
	if read and not match and now - claim.at >= CLAIM then
		read, match = self.backend.update("matches", claim.match, function(old)
			return old or { status = "cancelled" }
		end, MATCH_TTL)
		record(self, read)
	end
	if not read or not match or group.removed then
		return
	end
	if match.status == "cancelled" then
		local cleared = self.backend.update("tickets", group.key, function(old)
			if not old or not old.claim or old.claim.match ~= claim.match then
				return nil
			end
			old.claim = nil
			return old, old.joined
		end, TICKET_TTL)
		record(self, cleared)
		if cleared and not group.removed then
			group.claimed = false
			notifyAll(self, group.players, { status = "queued", kind = group.kind })
		end
	else
		start(self, group, claim.match)
	end
end

local function lead(self: LobbyQueue): boolean
	local now, me = self.backend.now(), self.backend.jobId
	local ok, lease = self.backend.update("control", "leader", function(old)
		if old and old.server ~= me and old.ends > now then
			return nil
		end
		return { server = me, ends = now + LEASE }
	end, LEASE * 2)
	record(self, ok)
	return ok and lease ~= nil
end

local function claim(self: LobbyQueue, key: string, matchId: string): boolean
	local now = self.backend.now()
	local ok, ticket = self.backend.update("tickets", key, function(old)
		if not old or old.claim then
			return nil
		end
		old.claim = { match = matchId, at = now }
		return old, old.joined
	end, TICKET_TTL)
	record(self, ok)
	return ok and ticket ~= nil
end

local function makeMatches(self: LobbyQueue)
	local read, items = self.backend.list("tickets")
	record(self, read)
	if not read or not items then
		return
	end
	local now = self.backend.now()
	local waiting = {}
	for _, item in items do
		local ticket = item.value
		if not ticket.claim and now - ticket.stamp <= STALE then
			local group = table.clone(ticket)
			group.key = item.key
			table.insert(waiting, group)
		end
	end
	for _, match in Queue.form(waiting, now, self.options.settings) do
		local id = self.backend.guid()
		local complete = true
		local groups = {}
		for _, group in match.groups do
			if not claim(self, group.key, id) then
				complete = false
				break
			end
			table.insert(groups, { players = group.players, rating = group.rating })
		end
		local maps = self.options.maps
		local value = if complete
			then {
				status = "go",
				kind = match.kind,
				mode = match.mode,
				map = match.map or maps[math.random(#maps)],
				groups = groups,
			}
			else { status = "cancelled" }
		local ok = self.backend.update("matches", id, function(old)
			return old or value
		end, MATCH_TTL)
		record(self, ok)
	end
end

-- Call every few seconds. Yields.
function LobbyQueue.tick(self: LobbyQueue)
	if self.busy then
		return
	end
	self.busy = true
	local ok, message = pcall(function()
		self.travel:tick()
		local list = {}
		for _, group in self.groups do
			table.insert(list, group)
		end
		for _, group in list do
			if group.removed then
				if self.backend.remove("tickets", group.key) then
					self.groups[group.key] = nil
				end
			else
				refresh(self, group)
			end
		end
		-- Only servers with someone waiting make matches, so an idle game costs nothing.
		local waiting = false
		for _, group in self.groups do
			waiting = waiting or not (group.removed or group.claimed)
		end
		if waiting and lead(self) then
			makeMatches(self)
		end
	end)
	self.busy = false
	if not ok then
		warn(`Matchmaking: {message}`)
	end
end

-- One cheap read, to notice the store going down or coming back while nobody is queued.
function LobbyQueue.probe(self: LobbyQueue)
	local ok = self.backend.get("control", "leader")
	self.failures = if ok then 0 else FAILURES
end

return LobbyQueue
