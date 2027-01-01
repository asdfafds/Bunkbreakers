--!strict
-- Tells players' games whether to offer the "Private server" button (the workspace attribute PrivateServers).
-- Not inside a private server, nor on a match server, which Roblox also gives a PrivateServerId.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

return {
	start = function()
		workspace:SetAttribute("PrivateServers", Config.PrivateServers.Button and game.PrivateServerId == "")
	end,
}
