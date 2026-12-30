--!strict
-- What one player carries. Resources, blocks and single-use items are lost on death; gear is kept.
local Config = require("../Config")

export type Inventory = {
	resources: { [string]: number }, -- silver, diamond, red
	blocks: { [string]: number },
	items: { [string]: number }, -- arrows, apple, tnt, fireball, speed, pearl
	owned: { [string]: boolean }, -- shovel, axe, pickaxe, diamondPickaxe, hammer, bow, crossbow, redBow
	sword: number, -- tier, 1 to 5
	armor: number, -- tier, 1 to 5
}

local Inventory = {}

local function noItems(): { [string]: number }
	return { arrows = 0, apple = 0, tnt = 0, fireball = 0, speed = 0, pearl = 0 }
end

function Inventory.new(): Inventory
	return {
		resources = { silver = 0, diamond = 0, red = 0 },
		blocks = { clay = 16, lumber = 0, brick = 0, steel = 0, bedrock = 0 },
		items = noItems(),
		owned = {
			shovel = false,
			axe = false,
			pickaxe = false,
			diamondPickaxe = false,
			hammer = false,
			bow = false,
			crossbow = false,
			redBow = false,
		},
		sword = 1,
		armor = 1,
	}
end

local function addStack(stacks: { [string]: number }, id: string, count: number): boolean
	if stacks[id] + count > Config.MaxStack then
		return false
	end
	stacks[id] += count
	return true
end

function Inventory.addBlocks(inv: Inventory, id: string, count: number): boolean
	return addStack(inv.blocks, id, count)
end

function Inventory.addItems(inv: Inventory, id: string, count: number): boolean
	return addStack(inv.items, id, count)
end

-- Spends one of a single-use item. False if there is none.
function Inventory.useItem(inv: Inventory, id: string): boolean
	if (inv.items[id] or 0) < 1 then
		return false
	end
	inv.items[id] -= 1
	return true
end

-- Empties what is lost on death and returns the resources so the killer can take them.
function Inventory.dropOnDeath(inv: Inventory): { [string]: number }
	local dropped = inv.resources
	inv.resources = { silver = 0, diamond = 0, red = 0 }
	inv.blocks = { clay = 0, lumber = 0, brick = 0, steel = 0, bedrock = 0 }
	inv.items = noItems()
	return dropped
end

function Inventory.addResources(inv: Inventory, gained: { [string]: number })
	for id, count in gained do
		inv.resources[id] += count
	end
end

return Inventory
