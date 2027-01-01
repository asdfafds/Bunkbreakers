--!strict
-- Buying and wearing cosmetics, and keeping each player's Wear_<slot> attributes right.
-- Looks only, so both are allowed at any time, during a match too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Cosmetics)
local Net = require(Shared.Net)
local Profile = require(Shared.Rules.Profile)
local Rules = require(Shared.Rules.Wardrobe)
local Profiles = require(script.Parent.Parent.Profiles)
local Roster = require(script.Parent.Parent.Roster)
local Signals = require(script.Parent.Parent.Signals)

local function show(player: Player, data: Profile.Data)
	for _, slot in Cosmetics.Slots do
		player:SetAttribute(Cosmetics.attribute(slot.Id), Rules.worn(data, slot.Id))
	end
end

-- Runs one of the rules on the player's save and tells them how it went.
local function change(player: Player, rule: (data: Profile.Data) -> (boolean, string))
	local ok, message = false, "Your progress hasn't loaded yet"
	Profiles.update(player, function(data)
		ok, message = rule(data)
		return ok
	end)
	local data = Profiles.get(player)
	if ok and data then
		show(player, data)
	end
	Net.Notice:FireClient(player, message, if ok then "86EFAC" else "FCA5A5")
end

local function onBuy(player: Player, id: unknown)
	local state = Roster.get(player)
	if not state or type(id) ~= "string" or not Roster.tryUse(state, "buyCosmetic", 0.5) then
		return
	end
	change(player, function(data)
		return Rules.buy(data, id)
	end)
end

local function onWear(player: Player, slot: unknown, id: unknown)
	local state = Roster.get(player)
	if not state or type(slot) ~= "string" or type(id) ~= "string" then
		return
	end
	if not Roster.tryUse(state, "wearCosmetic", 0.2) then
		return
	end
	change(player, function(data)
		return Rules.wear(data, slot, id)
	end)
end

local Wardrobe = {}

function Wardrobe.start()
	Net.BuyCosmetic.OnServerEvent:Connect(onBuy)
	Net.WearCosmetic.OnServerEvent:Connect(onWear)
	Signals.ProfileLoaded.on(show)
end

return Wardrobe
