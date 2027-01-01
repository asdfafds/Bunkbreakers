--!strict
-- Buying and wearing cosmetics. No Roblox objects, so it can be tested.
-- Every refusal changes nothing and returns why.
local Cosmetics = require("../Cosmetics")
local Profile = require("./Profile")

local Wardrobe = {}

-- The id worn in a slot, if it still exists, fits that slot and is owned.
function Wardrobe.worn(data: Profile.Data, slot: string): string?
	local id = data.wearing[slot]
	local item = if id then Cosmetics.ById[id] else nil
	return if item and item.Slot == slot and data.cosmetics[item.Id] then item.Id else nil
end

-- Spends the stars, and puts the new item on.
function Wardrobe.buy(data: Profile.Data, id: string): (boolean, string)
	local item = Cosmetics.ById[id]
	if not item then
		return false, "No such item"
	elseif data.cosmetics[id] then
		return false, `You already have {item.Name}`
	elseif not (data.stars >= item.Price) then
		return false, `{item.Name} needs {item.Price} stars`
	end
	data.stars -= item.Price
	data.cosmetics[id] = true
	data.wearing[item.Slot] = id
	return true, `{item.Name} bought and put on`
end

-- An empty id takes off whatever is in the slot.
function Wardrobe.wear(data: Profile.Data, slot: string, id: string): (boolean, string)
	local known = false
	for _, each in Cosmetics.Slots do
		known = known or each.Id == slot
	end
	if not known then
		return false, "No such slot"
	elseif id == "" then
		data.wearing[slot] = nil
		return true, "Taken off"
	end
	local item = Cosmetics.ById[id]
	if not item then
		return false, "No such item"
	elseif item.Slot ~= slot then
		return false, `{item.Name} doesn't go there`
	elseif not data.cosmetics[id] then
		return false, `You don't own {item.Name}`
	end
	data.wearing[slot] = id
	return true, `{item.Name} put on`
end

return Wardrobe
