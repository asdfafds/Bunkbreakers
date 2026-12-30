--!strict
-- Studio only. From a playtest script: debug:Invoke("call", "GhostDebug", "force", player)
-- StudioDebug's "call" only reaches modules directly in src/server, hence this doorway.
local RunService = game:GetService("RunService")
local GhostLife = require(script.Parent.Features.GhostLife)

local GhostDebug = {}

function GhostDebug.force(player: Player): boolean
	return RunService:IsStudio() and GhostLife.force(player)
end

return GhostDebug
