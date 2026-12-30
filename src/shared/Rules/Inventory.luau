--!strict
-- What one player carries. Resources and blocks are lost on death; gear is kept.
local Config = require("../Config")

export type Inventory = {
	resources: { [string]: number },
	blocks: { [string]: number },
	sword: number,
	pick: number,
	armor: number,
}

local Inventory = {}

function Inventory.new(): Inventory
	return {
		resources = { iron = 0, diamond = 0, emerald = 0 },
		blocks = { wool = 16, planks = 0, slate = 0 },
		sword = 1,
		pick = 1,
		armor = 0,
	}
end

function Inventory.addBlocks(inv: Inventory, id: string, count: number): boolean
	if inv.blocks[id] + count > Config.MaxStack then
		return false
	end
	inv.blocks[id] += count
	return true
end

-- Empties what is lost on death and returns the resources so the killer can take them.
function Inventory.dropOnDeath(inv: Inventory): { [string]: number }
	local dropped = inv.resources
	inv.resources = { iron = 0, diamond = 0, emerald = 0 }
	inv.blocks = { wool = 0, planks = 0, slate = 0 }
	return dropped
end

function Inventory.addResources(inv: Inventory, gained: { [string]: number })
	for id, count in gained do
		inv.resources[id] += count
	end
end

return Inventory
