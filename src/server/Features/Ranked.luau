--!strict
-- How a ranked match differs. Actions refuses kits while Round.ranked; this makes sure it is never a
-- practice match (so no bots either), and lets a Studio tester play by ranked rules.
local RunService = game:GetService("RunService")
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local Ranked = {}

function Ranked.start()
	-- Set the attribute StudioRanked on Workspace to true. A real match is never changed halfway; a practice
	-- match is ended, so that the next one is ranked.
	Signals.Step.on(function()
		if not RunService:IsStudio() then
			return
		end
		local wanted = workspace:GetAttribute("StudioRanked") == true
		if wanted == Round.studioRanked then
			return
		end
		if Round.phase() == "Playing" then
			Round.endPractice() -- does nothing to a real match
		else
			Round.studioRanked, Round.ranked = wanted, wanted
			workspace:SetAttribute("Ranked", wanted)
		end
	end)
	-- Only if the other side left in the last moment before the start: no winner, everyone goes back.
	Signals.MatchStarted.on(function(practice: boolean)
		if practice and Round.ranked then
			Round.endPractice()
		end
	end)
end

return Ranked
