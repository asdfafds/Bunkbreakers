--!strict
-- A match server's life: read which match this is, wait for its players, let Round play it once, then send
-- everyone back to a lobby. Whatever goes wrong ends in "home", so nobody is left waiting here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Queue = require(ReplicatedStorage:WaitForChild("Shared").Rules.Queue)
local ServerServices = require(script.Parent.Parent.ServerServices)
local Travel = require(script.Parent.Travel)

local LOAD_SECONDS = 20
local DROPPED_SECONDS = 5 -- how long the countdown may stay called off before giving up
local HOME_ATTEMPTS = 3 -- rounds of teleporting before a player is asked to rejoin
local DONE_TTL = 60 * 60

export type Plan = { mode: string, map: string, kind: string }

-- What the host needs from the game.
export type Game = {
	present: () -> { number },
	phase: () -> string, -- Round's phase
	inMatch: (userId: number) -> boolean,
	setup: (plan: Plan) -> (), -- put the map up
	hold: (held: boolean) -> (), -- stop or allow Round's countdown
	notify: (userId: number, text: string) -> (),
}

-- "loading", "gathering", "starting", "playing" or "home"
type State = string

local MatchHost = {}
MatchHost.__index = MatchHost

export type MatchHost = typeof(setmetatable(
	{} :: {
		backend: ServerServices.Backend,
		game: Game,
		modes: { Queue.Mode },
		teams: { string },
		arriveSeconds: number,
		travel: Travel.Travel,
		state: State,
		since: number,
		record: any,
		invited: { [number]: number }, -- userId -> which group
		failed: { [number]: number },
		reason: string,
		busy: boolean,
	},
	MatchHost
))

function MatchHost.new(
	backend: ServerServices.Backend,
	game_: Game,
	modes: { Queue.Mode },
	teams: { string },
	arriveSeconds: number
): MatchHost
	local self: MatchHost
	local travel = Travel.new(backend, function(userId)
		local count = (self.failed[userId] or 0) + 1
		self.failed[userId] = count
		if count >= HOME_ATTEMPTS then
			backend.kick(userId, "Couldn't send you back to the lobby. Please rejoin the game.")
		end
	end)
	self = setmetatable({
		backend = backend,
		game = game_,
		modes = modes,
		teams = teams,
		arriveSeconds = arriveSeconds,
		travel = travel,
		state = "loading",
		since = backend.now(),
		record = nil,
		invited = {},
		failed = {},
		reason = "",
		busy = false,
	}, MatchHost)
	backend.onTeleportFailed(function(userId, result)
		travel:failed(userId, result)
	end)
	game_.hold(true)
	return self
end

local function enter(self: MatchHost, state: State)
	self.state, self.since = state, self.backend.now()
end

local function goHome(self: MatchHost, reason: string)
	self.game.hold(true)
	self.reason = reason
	enter(self, "home")
end

function MatchHost.playerLeft(self: MatchHost, userId: number)
	self.travel:drop(userId)
	self.failed[userId] = nil
end

local function dismiss(self: MatchHost, userId: number, text: string)
	if not self.travel:travelling(userId) then
		self.game.notify(userId, text)
		self.travel:send({ userId }, nil)
	end
end

-- The invited players who are here, in their parties.
local function arrived(self: MatchHost): { Queue.Group }
	local here: { [number]: boolean } = {}
	for _, id in self.game.present() do
		here[id] = true
	end
	local groups = {}
	for index, group in self.record.groups do
		local players = {}
		for _, id in group.players do
			if here[id] then
				table.insert(players, id)
			end
		end
		if #players > 0 then
			table.insert(groups, {
				key = tostring(index),
				players = players,
				kind = self.record.kind,
				mode = self.record.mode,
				rating = group.rating,
				joined = 0,
			})
		end
	end
	return groups
end

local function seat(self: MatchHost): Queue.Seating?
	local size = 1
	for _, mode in self.modes do
		if mode.Id == self.record.mode then
			size = mode.TeamSize
		end
	end
	return Queue.seat(arrived(self), size, #self.teams)
end

local function twoSides(seating: Queue.Seating?): boolean
	if seating then
		local first: number? = nil
		for _, team in seating.teamOf do
			if first and team ~= first then
				return true
			end
			first = team
		end
	end
	return false
end

-- For Round, as the match starts: each present player's team, and the mode.
function MatchHost.plan(self: MatchHost): ({ [number]: string }, string)
	local assignment = {}
	local seating = seat(self)
	if seating then
		for id, team in seating.teamOf do
			assignment[id] = self.teams[team]
		end
	end
	return assignment, self.record.mode
end

local function load(self: MatchHost)
	local id = self.backend.reservedId :: string
	local ok, match = self.backend.get("matches", id)
	if ok and match then
		if match.status ~= "go" then
			goHome(self, "That match is over")
			return
		end
		self.record = match
		for index, group in match.groups do
			for _, userId in group.players do
				self.invited[userId] = index
			end
		end
		self.game.setup({ mode = match.mode, map = match.map, kind = match.kind })
		enter(self, "gathering")
	elseif self.backend.now() - self.since >= LOAD_SECONDS then
		goHome(self, "Couldn't load the match")
	end
end

-- Call about once a second. Yields.
function MatchHost.tick(self: MatchHost)
	if self.busy then
		return
	end
	self.busy = true
	local ok, message = pcall(function()
		self.travel:tick()
		if self.state == "loading" then
			load(self)
		end
		local now = self.backend.now()
		local present = self.game.present()

		if self.state == "gathering" or self.state == "starting" then
			for _, id in present do
				if not self.invited[id] then
					dismiss(self, id, "This match isn't yours. Back to the lobby.")
				end
			end
		end

		if self.state == "gathering" then
			local here, expected = 0, 0
			for _, id in present do
				here += if self.invited[id] then 1 else 0
			end
			for _ in self.invited do
				expected += 1
			end
			if here == expected or now - self.since >= self.arriveSeconds then
				if twoSides(seat(self)) then
					self.game.hold(false)
					enter(self, "starting")
				else
					goHome(self, "Not enough players showed up")
				end
			end
		elseif self.state == "starting" then
			if self.game.phase() == "Playing" then
				self.game.hold(true) -- one match only
				enter(self, "playing")
				-- A restarted copy of this server must not play it again.
				self.backend.update("matches", self.backend.reservedId :: string, function()
					return { status = "done" }
				end, DONE_TTL)
			elseif self.game.phase() == "Countdown" and twoSides(seat(self)) then
				self.since = now
			elseif now - self.since >= DROPPED_SECONDS then
				goHome(self, "Players left before the match started")
			end
		elseif self.state == "playing" then
			if self.game.phase() == "Waiting" then
				goHome(self, "Back to the lobby")
			else
				for _, id in present do
					if self.game.phase() == "Playing" and not self.game.inMatch(id) then
						dismiss(self, id, "The match already started. Back to the lobby.")
					end
				end
			end
		end

		if self.state == "home" then
			for _, id in present do
				dismiss(self, id, self.reason)
			end
		end
	end)
	self.busy = false
	if not ok then
		warn(`Match server: {message}`)
	end
end

return MatchHost
