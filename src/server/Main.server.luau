--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local startFeatures = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Features"))
local Actions = require(script.Parent.Actions)
local Profiles = require(script.Parent.Profiles)
local Roster = require(script.Parent.Roster)
local Round = require(script.Parent.Round)

if workspace.AuthorityMode ~= Enum.AuthorityMode.Server then
	warn("Server Authority is off, so players control their own movement. Set Workspace.AuthorityMode to Server.")
end

Round.run()
Actions.listen()
Profiles.listen()
startFeatures(script.Parent:WaitForChild("Features"))

local function onPlayerAdded(player: Player)
	Roster.add(player)
	Profiles.add(player)
	Round.addPlayer(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
Players.PlayerRemoving:Connect(function(player)
	Round.removePlayer(player)
	Roster.remove(player)
	Profiles.remove(player)
end)
