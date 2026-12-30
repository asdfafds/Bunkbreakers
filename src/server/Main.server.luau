--!strict
local Players = game:GetService("Players")
local Actions = require(script.Parent.Actions)
local Roster = require(script.Parent.Roster)
local Round = require(script.Parent.Round)

if workspace.AuthorityMode ~= Enum.AuthorityMode.Server then
	warn("Server Authority is off, so players control their own movement. Set Workspace.AuthorityMode to Server.")
end

Round.run()
Actions.listen()

local function onPlayerAdded(player: Player)
	Roster.add(player)
	Round.addPlayer(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
Players.PlayerRemoving:Connect(function(player)
	Round.removePlayer(player)
	Roster.remove(player)
end)
