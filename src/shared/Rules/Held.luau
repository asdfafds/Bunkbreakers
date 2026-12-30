--!strict
-- What a player is visibly holding. The equipped slot is only a claim from the client, so it is checked
-- against the inventory.
local Config = require("../Config")
local Inventory = require("./Inventory")

local TOOLS = { "diamondPickaxe", "pickaxe", "axe", "shovel" } -- best first
local WEAPONS = { hammer = true, bow = true, crossbow = true, redBow = true }

local Held = {}

-- A key into HeldModels, or nil for empty hands.
function Held.resolve(inv: Inventory.Inventory, slot: string): string?
	if slot == "sword" then
		return `sword{inv.sword}`
	elseif slot == "tools" then
		for _, id in TOOLS do
			if inv.owned[id] then
				return id
			end
		end
		return nil
	elseif WEAPONS[slot] then
		return if inv.owned[slot] then slot else nil
	elseif table.find(Config.BlockOrder, slot) then
		return if (inv.blocks[slot] or 0) > 0 then slot else nil
	elseif (Config.Items :: any)[slot] then
		return if (inv.items[slot] or 0) > 0 then slot else nil
	end
	return nil
end

return Held
