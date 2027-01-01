--!strict
-- Everything you can wear. Bought with stars, which are earned by playing and never sold.
-- Each slot's items are in CosmeticItems/<Slot>. What a player wears is on the player as the attribute
-- Wear_<slot> (for example Wear_blade), set by the server, so every client can draw it.
local Items = script.Parent.CosmeticItems

export type Item = {
	Id: string, -- unique over all slots, such as "blade_ember"
	Name: string,
	Description: string, -- at most 45 characters
	Price: number, -- stars, over 0
	Color: string, -- hex, for its tile in the wardrobe
}
export type Entry = Item & { Slot: string }

local SLOTS = {
	{ Id = "blade", Name = "Blade", Items = require(Items.Blade) :: { Item } },
	{ Id = "trail", Name = "Trail", Items = require(Items.Trail) :: { Item } },
	{ Id = "finisher", Name = "Final kill", Items = require(Items.Finisher) :: { Item } },
	{ Id = "victory", Name = "Victory", Items = require(Items.Victory) :: { Item } },
	{ Id = "title", Name = "Title", Items = require(Items.Title) :: { Item } },
}

local Cosmetics = { Slots = SLOTS, ById = {} :: { [string]: Entry } }

for _, slot in SLOTS do
	for _, item in slot.Items do
		assert(not Cosmetics.ById[item.Id], `two cosmetics called {item.Id}`)
		local entry = table.clone(item) :: any
		entry.Slot = slot.Id
		Cosmetics.ById[item.Id] = entry
	end
end

-- The name of the player attribute that holds what is worn in a slot.
function Cosmetics.attribute(slot: string): string
	return `Wear_{slot}`
end

-- What this player wears in a slot, or nil.
function Cosmetics.worn(player: Player, slot: string): Entry?
	local id = player:GetAttribute(`Wear_{slot}`)
	local entry = if type(id) == "string" then Cosmetics.ById[id] else nil
	return if entry and entry.Slot == slot then entry else nil
end

return Cosmetics
