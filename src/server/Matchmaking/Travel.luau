--!strict
-- Gets players to another server: tries again when a teleport fails, and says when it has given up.
local ServerServices = require(script.Parent.Parent.ServerServices)

local ATTEMPTS = 5
local SILENT = 45 -- still here this long after a teleport that reported nothing: it failed
local WAIT = { Failure = 1, GameFull = 5, Flooded = 15 }

type Trip = { target: string?, attempts: number, at: number?, giveUpAt: number }

local Travel = {}
Travel.__index = Travel

export type Travel = typeof(setmetatable(
	{} :: {
		backend: ServerServices.Backend,
		trips: { [number]: Trip },
		gaveUp: (userId: number) -> (),
	},
	Travel
))

function Travel.new(backend: ServerServices.Backend, gaveUp: (userId: number) -> ()): Travel
	return setmetatable({ backend = backend, trips = {}, gaveUp = gaveUp }, Travel)
end

function Travel.travelling(self: Travel, userId: number): boolean
	return self.trips[userId] ~= nil
end

-- Forget a player who has left, or whose trip no longer matters.
function Travel.drop(self: Travel, userId: number)
	self.trips[userId] = nil
end

local function attempt(self: Travel, userIds: { number }, target: string?)
	local now = self.backend.now()
	for _, id in userIds do
		local trip = self.trips[id]
		trip.attempts += 1
		trip.at, trip.giveUpAt = nil, now + SILENT
	end
	if not self.backend.teleport(userIds, target) then
		for _, id in userIds do
			local trip = self.trips[id]
			if trip then
				trip.at = now + 2
			end
		end
	end
end

-- One call for the whole group, so they arrive together.
function Travel.send(self: Travel, userIds: { number }, target: string?)
	local going = {}
	for _, id in userIds do
		if not self.trips[id] then
			self.trips[id] = { target = target, attempts = 0, at = nil, giveUpAt = 0 }
			table.insert(going, id)
		end
	end
	if #going > 0 then
		attempt(self, going, target)
	end
end

local function giveUp(self: Travel, userId: number)
	self.trips[userId] = nil
	self.gaveUp(userId)
end

function Travel.failed(self: Travel, userId: number, result: string)
	local trip = self.trips[userId]
	if not trip or result == "IsTeleporting" or result == "Success" then
		return
	end
	local wait = (WAIT :: { [string]: number })[result]
	if wait and trip.attempts < ATTEMPTS then
		trip.at = self.backend.now() + wait
	else
		giveUp(self, userId)
	end
end

function Travel.tick(self: Travel)
	local now = self.backend.now()
	local again: { [string]: { number } } = {}
	local lost = {}
	for id, trip in self.trips do
		if trip.at and now >= trip.at then
			if trip.attempts >= ATTEMPTS then
				table.insert(lost, id)
			else
				local target = trip.target or ""
				again[target] = again[target] or {}
				table.insert(again[target], id)
			end
		elseif not trip.at and now >= trip.giveUpAt then
			table.insert(lost, id)
		end
	end
	for _, id in lost do
		giveUp(self, id)
	end
	for target, ids in again do
		attempt(self, ids, if target == "" then nil else target)
	end
end

return Travel
