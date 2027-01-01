--!strict
-- How a ranked match differs. Actions refuses kits while Round.ranked; this makes sure it is never a
-- practice match (so no bots either), and lets a Studio tester play by ranked rules.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local Ranked = {}

function Ranked.start()
	-- Set the attribute StudioRanked on Workspace to true. It takes effect outside a match, never halfway.
	Signals.Step.on(function()
		if not RunService:IsStudio() or Round.phase() == "Playing" then
			return
		end
		local wanted = workspace:GetAttribute("StudioRanked") == true
		if wanted ~= Round.studioRanked then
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
