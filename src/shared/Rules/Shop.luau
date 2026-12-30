--!strict
-- The catalogue and the only code allowed to spend resources.
local Config = require("../Config")
local Inventory = require("./Inventory")

export type Item = {
	Id: string,
	Name: string,
	Cost: number,
	Currency: string,
	Kind: "blocks" | "sword" | "pick" | "armor" | "upgrade",
	Block: string?,
	Count: number?,
	Tier: number?,
	Upgrade: string?,
}
export type Upgrades = { [string]: number }

local Items: { Item } = {
	{ Id = "wool", Name = "Wool x16", Cost = 8, Currency = "iron", Kind = "blocks", Block = "wool", Count = 16 },
	{ Id = "planks", Name = "Planks x12", Cost = 30, Currency = "iron", Kind = "blocks", Block = "planks", Count = 12 },
	{ Id = "slate", Name = "Slate x6", Cost = 1, Currency = "diamond", Kind = "blocks", Block = "slate", Count = 6 },
	{ Id = "sword2", Name = "Stone Sword", Cost = 60, Currency = "iron", Kind = "sword", Tier = 2 },
	{ Id = "sword3", Name = "Steel Sword", Cost = 3, Currency = "diamond", Kind = "sword", Tier = 3 },
	{ Id = "sword4", Name = "Emerald Sword", Cost = 5, Currency = "emerald", Kind = "sword", Tier = 4 },
	{ Id = "pick2", Name = "Stone Pickaxe", Cost = 30, Currency = "iron", Kind = "pick", Tier = 2 },
	{ Id = "pick3", Name = "Steel Pickaxe", Cost = 2, Currency = "diamond", Kind = "pick", Tier = 3 },
	{ Id = "pick4", Name = "Emerald Pickaxe", Cost = 3, Currency = "emerald", Kind = "pick", Tier = 4 },
	{ Id = "armor1", Name = "Leather Armor", Cost = 50, Currency = "iron", Kind = "armor", Tier = 1 },
	{ Id = "armor2", Name = "Iron Armor", Cost = 120, Currency = "iron", Kind = "armor", Tier = 2 },
	{ Id = "armor3", Name = "Emerald Armor", Cost = 6, Currency = "emerald", Kind = "armor", Tier = 3 },
	{ Id = "edge", Name = "Team: Sharp Edges", Cost = 0, Currency = "diamond", Kind = "upgrade", Upgrade = "edge" },
	{ Id = "forge", Name = "Team: Better Forge", Cost = 0, Currency = "diamond", Kind = "upgrade", Upgrade = "forge" },
}

local Shop = { Items = Items, ById = {} :: { [string]: Item } }
for _, item in Items do
	Shop.ById[item.Id] = item
end

function Shop.newUpgrades(): Upgrades
	return { edge = 0, forge = 0 }
end

-- nil means maxed out.
function Shop.price(item: Item, upgrades: Upgrades): number?
	if item.Kind == "upgrade" then
		local id = item.Upgrade :: string
		local costs = (Config.Upgrades :: any)[id].Costs :: { number }
		return costs[upgrades[id] + 1]
	end
	return item.Cost
end

function Shop.buy(itemId: string, inv: Inventory.Inventory, upgrades: Upgrades): (boolean, string)
	local item = Shop.ById[itemId]
	if not item then
		return false, "Unknown item"
	end
	local price = Shop.price(item, upgrades)
	if not price then
		return false, "Already maxed out"
	end
	if inv.resources[item.Currency] < price then
		return false, `Not enough {item.Currency}`
	end

	if item.Kind == "blocks" then
		if not Inventory.addBlocks(inv, item.Block :: string, item.Count :: number) then
			return false, "Stack is full"
		end
	elseif item.Kind == "upgrade" then
		upgrades[item.Upgrade :: string] += 1
	else
		local gear = inv :: any
		if gear[item.Kind] >= (item.Tier :: number) then
			return false, "You already have this or better"
		end
		gear[item.Kind] = item.Tier
	end
	inv.resources[item.Currency] -= price
	return true, `Bought {item.Name}`
end

return Shop
