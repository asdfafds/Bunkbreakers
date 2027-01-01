--!strict
-- Hides the waiting lobby on this screen while we are in a match. See Rules/LobbyView.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage:WaitForChild("Shared").Rules.LobbyView)

local me = Players.LocalPlayer
local veil = Rules.veil()
local watched: { [Instance]: { RBXScriptConnection } } = {}

local function update()
	veil.set(Rules.shouldHide(me.Team))
end

local function watch(lobby: Instance)
	if lobby.Name ~= "Lobby" or watched[lobby] then
		return
	end
	watched[lobby] = {
		lobby.DescendantAdded:Connect(veil.add),
		lobby.DescendantRemoving:Connect(veil.remove),
	}
	for _, item in lobby:GetDescendants() do
		veil.add(item)
	end
end

local function unwatch(lobby: Instance)
	local connections = watched[lobby]
	if not connections then
		return
	end
	watched[lobby] = nil
	for _, connection in connections do
		connection:Disconnect()
	end
	for _, item in lobby:GetDescendants() do
		veil.remove(item)
	end
end

return {
	start = function()
		me:GetPropertyChangedSignal("Team"):Connect(update)
		update()
		task.spawn(function()
			local map = workspace:WaitForChild("Map")
			map.ChildAdded:Connect(watch)
			map.ChildRemoved:Connect(unwatch)
			for _, child in map:GetChildren() do
				watch(child)
			end
		end)
	end,
}
