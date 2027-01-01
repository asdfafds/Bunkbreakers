--!strict
-- The one place that holds players' saved progress. Everything else reads it with `get` and changes it with
-- `update`, so saving and telling the client can't be forgotten.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Profile = require(Shared.Rules.Profile)
local Roster = require(script.Parent.Roster)
local Signals = require(script.Parent.Signals)

local Profiles = {}
local loaded: { [Player]: Profile.Data } = {}

-- nil until the player's save has loaded, and after they leave.
function Profiles.get(player: Player): Profile.Data?
	return loaded[player]
end

-- Runs `change` on the player's data, then sends it to them. Returns false, changing nothing, if it isn't
-- loaded. `change` must not yield; if it returns false it must have changed nothing, and nothing is sent.
function Profiles.update(player: Player, change: (data: Profile.Data) -> boolean?): boolean
	local data = loaded[player]
	if not data or change(data) == false then
		return false
	end
	Net.Profile:FireClient(player, data)
	Signals.ProfileChanged.fire(player, data)
	return true
end

function Profiles.add(player: Player)
	loaded[player] = Profile.new()
	Net.Profile:FireClient(player, loaded[player])
	Signals.ProfileLoaded.fire(player, loaded[player])
end

function Profiles.remove(player: Player)
	loaded[player] = nil
end

-- The client asks again once it is listening.
function Profiles.listen()
	Net.Ready.OnServerEvent:Connect(function(player: Player)
		local data, state = loaded[player], Roster.get(player)
		if data and state and Roster.tryUse(state, "profileReady", 1) then
			Net.Profile:FireClient(player, data)
		end
	end)
end

return Profiles
