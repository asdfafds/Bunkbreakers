--!strict
-- The life of a match: waiting, countdown, playing, ended. Every change comes back as a list of events
-- for the server to act on, so this file never touches players or parts.
local Config = require("../Config")

export type Phase = "Waiting" | "Countdown" | "Playing" | "Ended"
export type Status = "alive" | "respawning" | "out"
export type Member = { team: string, status: Status, respawnIn: number }
export type Event = { type: string, team: string?, player: number?, by: number?, final: boolean? }

local Match = {}
Match.__index = Match

export type Match = typeof(setmetatable(
	{} :: {
		phase: Phase,
		timer: number, -- counts down, except while Playing when it counts up
		beds: { [string]: boolean },
		members: { [number]: Member },
		practice: boolean, -- only one team has players, so being the last team standing isn't a win
		winner: string?,
		boosted: boolean,
		collapsed: boolean,
		quickRespawn: number?, -- practice only: you always come back, this many seconds after dying
	},
	Match
))

function Match.new(): Match
	return setmetatable({
		phase = "Waiting" :: Phase,
		timer = 0,
		beds = {},
		members = {},
		practice = false,
		winner = nil :: string?,
		boosted = false,
		collapsed = false,
		quickRespawn = nil :: number?,
	}, Match)
end

-- Deals players out evenly. Anyone beyond the last free seat is left out and spectates.
-- The fewest teams that seat everyone play, but never fewer than two (one for a player on their own), and
-- their sizes differ by at most one. So teams are as full as they can be: five players in quints are 3 v 2,
-- not 2-1-1-1, and nine are 5 v 4. The other bases sit empty.
function Match.assignTeams(players: { number }, teamSize: number): { [number]: string }
	local result = {}
	local teams = Config.Teams
	local seated = math.min(#players, #teams * teamSize)
	local used = math.min(seated, math.max(2, math.ceil(seated / teamSize)))
	for i = 1, seated do
		result[players[i]] = teams[(i - 1) % used + 1].Id
	end
	return result
end

function Match.begin(self: Match, assignment: { [number]: string })
	self.phase = "Playing"
	self.timer = 0
	self.winner = nil
	self.quickRespawn = nil
	self.boosted, self.collapsed = false, false
	self.beds, self.members = {}, {}

	local occupied: { [string]: boolean } = {}
	local teamCount = 0
	for player, team in assignment do
		self.members[player] = { team = team, status = "alive", respawnIn = 0 }
		if not occupied[team] then
			occupied[team] = true
			teamCount += 1
		end
	end
	self.practice = teamCount <= 1
	for _, team in Config.Teams do
		-- When practising alone the empty bases keep their beds, so there is something to break.
		self.beds[team.Id] = self.practice or occupied[team.Id] == true
	end
end

function Match.aliveCount(self: Match, team: string): number
	local count = 0
	for _, member in self.members do
		if member.team == team and member.status ~= "out" then
			count += 1
		end
	end
	return count
end

local function finish(self: Match, winner: string?, events: { Event })
	self.phase = "Ended"
	self.timer = Config.Match.EndedSeconds
	self.winner = winner
	table.insert(events, { type = "Ended", team = winner })
end

local function checkWin(self: Match, events: { Event })
	if self.phase ~= "Playing" then
		return
	end
	local standing, last = 0, nil
	for _, team in Config.Teams do
		if self:aliveCount(team.Id) > 0 then
			standing += 1
			last = team.Id
		end
	end
	if standing == 0 or (standing == 1 and not self.practice) then
		finish(self, last, events)
	end
end

-- Stops a practice match early, so that a real one can start.
function Match.endPractice(self: Match): { Event }
	local events: { Event } = {}
	if self.phase == "Playing" and self.practice then
		finish(self, nil, events)
	end
	return events
end

function Match.playerDied(self: Match, player: number, by: number?): { Event }
	local events: { Event } = {}
	local member = self.members[player]
	if self.phase ~= "Playing" or not member or member.status ~= "alive" then
		return events
	end
	local quick = if self.practice then self.quickRespawn else nil
	if quick or self.beds[member.team] then
		member.status = "respawning"
		member.respawnIn = quick or Config.Match.RespawnSeconds
	else
		member.status = "out"
	end
	table.insert(events, { type = "Died", player = player, by = by, final = member.status == "out" })
	checkWin(self, events)
	return events
end

function Match.playerLeft(self: Match, player: number): { Event }
	local events: { Event } = {}
	local member = self.members[player]
	self.members[player] = nil
	-- A team with nobody left is gone, bed and all.
	if member and self.phase == "Playing" and not self.practice then
		if self.beds[member.team] and self:aliveCount(member.team) == 0 then
			self.beds[member.team] = false
			table.insert(events, { type = "TeamLeft", team = member.team })
		end
	end
	checkWin(self, events)
	return events
end

function Match.breakBed(self: Match, team: string, by: number?): { Event }
	if self.phase ~= "Playing" or not self.beds[team] then
		return {}
	end
	self.beds[team] = false
	return { { type = "BedBroken", team = team, by = by } }
end

function Match.step(self: Match, dt: number, waitingPlayers: number, minPlayers: number, countdown: number): { Event }
	local events: { Event } = {}

	if self.phase == "Waiting" then
		if waitingPlayers >= minPlayers then
			self.phase = "Countdown"
			self.timer = countdown
		end
	elseif self.phase == "Countdown" then
		self.timer -= dt
		if waitingPlayers < minPlayers then
			self.phase = "Waiting"
		elseif self.timer <= 0 then
			table.insert(events, { type = "StartRequested" })
		end
	elseif self.phase == "Playing" then
		self.timer += dt
		for player, member in self.members do
			if member.status == "respawning" then
				member.respawnIn -= dt
				if member.respawnIn <= 0 then
					member.status = "alive"
					table.insert(events, { type = "Respawn", player = player })
				end
			end
		end
		if not self.boosted and self.timer >= Config.Match.GeneratorBoostAt then
			self.boosted = true
			table.insert(events, { type = "GeneratorsBoosted" })
		end
		if not self.collapsed and self.timer >= Config.Match.BedsCollapseAt then
			self.collapsed = true
			table.insert(events, { type = "BedsCollapsed" })
			for _, team in Config.Teams do
				for _, event in self:breakBed(team.Id) do
					table.insert(events, event)
				end
			end
		end
		if self.timer >= Config.Match.HardEndAt then
			-- Time is up: the team with the most players left wins, and a tie is a draw.
			local best, winner = 0, nil :: string?
			for _, team in Config.Teams do
				local count = self:aliveCount(team.Id)
				if count > best then
					best, winner = count, team.Id
				elseif count == best then
					winner = nil
				end
			end
			finish(self, winner, events)
		end
	elseif self.phase == "Ended" then
		self.timer -= dt
		if self.timer <= 0 then
			self.phase = "Waiting"
			self.beds, self.members = {}, {}
			table.insert(events, { type = "Reset" })
		end
	end

	return events
end

return Match
