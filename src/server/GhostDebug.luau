--!strict
-- Studio only. From a playtest script: debug:Invoke("call", "GhostDebug", "force", player)
-- StudioDebug's "call" only reaches modules directly in src/server, hence this doorway.
--   "teammate", player   adds a pretend living teammate, so a solo tester can die a real final death
--   "payGhost", player   the ghost counts as its own teammate, so orbs can be seen to pay; "payStop" ends it
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Match = require(ReplicatedStorage:WaitForChild("Shared").Rules.Match)
local Ghosts = require(script.Parent.Ghosts)
local Round = require(script.Parent.Round)
local GhostLife = require(script.Parent.Features.GhostLife)

local STAND_IN = -999

local GhostDebug = {}
local realActiveTeam: ((Player) -> string?)? = nil

function GhostDebug.force(player: Player): boolean
	return RunService:IsStudio() and GhostLife.force(player)
end

function GhostDebug.teammate(player: Player): boolean
	local team = Round.teamOf(player)
	if not RunService:IsStudio() or Round.phase() ~= "Playing" or not team then
		return false
	end
	-- Round keeps its match to itself; the next step hands it over.
	local match: any = nil
	local step = Match.step
	Match.step = function(self, ...)
		match = self
		Match.step = step
		return step(self, ...)
	end
	while not match do
		task.wait()
	end
	match.members[STAND_IN] = { team = team, status = "alive", respawnIn = 0 }
	match.quickRespawn = nil -- practice brings you straight back otherwise
	return true
end

function GhostDebug.payGhost(player: Player): boolean
	local ghost = Ghosts.get(player)
	if not RunService:IsStudio() or not ghost or realActiveTeam then
		return false
	end
	local real = Round.activeTeam
	realActiveTeam = real
	Round.activeTeam = function(other: Player): string?
		return if other == player then ghost.team else real(other)
	end
	return true
end

function GhostDebug.payStop()
	if realActiveTeam then
		Round.activeTeam = realActiveTeam
		realActiveTeam = nil
	end
end

return GhostDebug
