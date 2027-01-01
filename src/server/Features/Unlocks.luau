--!strict
-- Spending stars on kits, and putting you back on the kit you last chose.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kits = require(Shared.Kits)
local Net = require(Shared.Net)
local Profile = require(Shared.Rules.Profile)
local Rewards = require(Shared.Rules.Rewards)
local Profiles = require(script.Parent.Parent.Profiles)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local function onUnlock(player: Player, kitId: unknown)
	local state = Roster.get(player)
	if not state or type(kitId) ~= "string" or not Kits.ById[kitId] or not Round.canChangeKit(player) then
		return
	end
	if not Roster.tryUse(state, "unlock", 0.5) then
		return
	end
	local message: string? = nil
	local ok = Profiles.update(player, function(data)
		local unlocked, reason = Rewards.unlock(data, kitId)
		message = reason
		return unlocked
	end)
	if message then
		Net.Notice:FireClient(player, message, if ok then "86EFAC" else "FCA5A5")
	end
end

local function onLoaded(player: Player, data: Profile.Data)
	local state = Roster.get(player)
	if not state or not Round.canChangeKit(player) then
		return
	end
	if state.kit ~= Kits.Default then
		-- Chosen while the save was still loading, so that is the newer choice.
		Profiles.update(player, function(current)
			current.kit = state.kit
			return nil
		end)
	elseif data.kit and Rewards.owns(data, data.kit) then
		state.kit = data.kit
		Roster.sendInventory(player)
	end
end

local Unlocks = {}

function Unlocks.start()
	Net.UnlockKit.OnServerEvent:Connect(onUnlock)
	Signals.ProfileLoaded.on(onLoaded)
end

return Unlocks
