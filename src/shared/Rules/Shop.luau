--!strict
-- The catalogue and the only code allowed to spend resources.
local Config = require("../Config")
local Inventory = require("./Inventory")

export type Item = {
	Id: string,
	Name: string,
	Cost: number,
	Currency: string,
	Kind: "blocks" | "sword" | "armor" | "owned" | "items" | "upgrade",
	Category: string,
	Detail: string, -- one short line for the shop
	Give: string?, -- block, item, owned or upgrade id
	Count: number?,
	Tier: number?,
}
export type Upgrades = { [string]: number }

local function blocks(id: string, count: number, cost: number, currency: string, tool: string): Item
	local info = (Config.Blocks :: any)[id]
	return {
		Id = id,
		Name = `{info.Name} x{count}`,
		Cost = cost,
		Currency = currency,
		Kind = "blocks",
		Category = "Blocks",
		Detail = `Protection {info.Level}. Best tool: {tool}`,
		Give = id,
		Count = count,
	}
end
local function sword(tier: number, cost: number, currency: string): Item
	return {
		Id = `sword{tier}`,
		Name = Config.Combat.SwordNames[tier],
		Cost = cost,
		Currency = currency,
		Kind = "sword",
		Category = "Weapons",
		Detail = `{Config.Combat.SwordDamage[tier]} damage`,
		Tier = tier,
	}
end
local function armor(tier: number, cost: number, currency: string): Item
	return {
		Id = `armor{tier}`,
		Name = `{Config.Combat.ArmorNames[tier]} Armor`,
		Cost = cost,
		Currency = currency,
		Kind = "armor",
		Category = "Armor",
		Detail = `Blocks {math.round(Config.Combat.ArmorReduction[tier] * 100)}% damage`,
		Tier = tier,
	}
end
local function owned(id: string, name: string, cost: number, currency: string, category: string, detail: string): Item
	return {
		Id = id,
		Name = name,
		Cost = cost,
		Currency = currency,
		Kind = "owned",
		Category = category,
		Detail = detail,
		Give = id,
	}
end
local function items(
	id: string,
	name: string,
	count: number,
	cost: number,
	currency: string,
	category: string,
	detail: string
): Item
	return {
		Id = id,
		Name = name,
		Cost = cost,
		Currency = currency,
		Kind = "items",
		Category = category,
		Detail = detail,
		Give = id,
		Count = count,
	}
end
local function upgrade(id: string, detail: string): Item
	return {
		Id = id,
		Name = (Config.Upgrades :: any)[id].Name,
		Cost = 0, -- see Config.Upgrades
		Currency = "diamond",
		Kind = "upgrade",
		Category = "Team",
		Detail = detail,
		Give = id,
	}
end

local Items: { Item } = {
	blocks("clay", 16, 12, "silver", "Shovel"),
	blocks("lumber", 16, 40, "silver", "Axe"),
	blocks("brick", 16, 80, "silver", "Pickaxe"),
	blocks("steel", 4, 100, "silver", "Pickaxe"),
	blocks("bedrock", 4, 6, "diamond", "Diamond Pickaxe"),
	sword(2, 40, "silver"),
	sword(3, 120, "silver"),
	sword(4, 10, "diamond"),
	sword(5, 20, "red"),
	owned("hammer", "Hammer", 150, "silver", "Weapons", "22 damage, +15% against diamond armors"),
	owned("bow", "Bow", 180, "silver", "Weapons", "20 damage. Needs arrows"),
	owned("crossbow", "Crossbow", 10, "diamond", "Weapons", "32 damage, slower reload. Needs arrows"),
	owned("redBow", "Red Diamond Bow", 15, "red", "Weapons", "40 damage. Needs arrows"),
	items("arrows", "Arrows x8", 8, 50, "silver", "Weapons", "Ammo for every bow"),
	armor(2, 60, "silver"),
	armor(3, 200, "silver"),
	armor(4, 16, "diamond"),
	armor(5, 35, "red"),
	owned("shovel", "Shovel", 30, "silver", "Tools", "Breaks Clay"),
	owned("axe", "Axe", 40, "silver", "Tools", "Breaks Lumber"),
	owned("pickaxe", "Pickaxe", 40, "silver", "Tools", "Breaks Brick and Steel"),
	owned("diamondPickaxe", "Diamond Pickaxe", 8, "diamond", "Tools", "Breaks Bedrock"),
	items("apple", "Healing Apple", 1, 50, "silver", "Special", "Heals 30 health"),
	items("tnt", "TNT", 1, 100, "silver", "Special", "Blows up blocks, but not Bedrock"),
	items("fireball", "Fireball", 1, 120, "silver", "Special", "Knocks players back"),
	items("speed", "Speed Potion", 1, 4, "diamond", "Special", "30% faster for 20 seconds"),
	items("pearl", "Teleport Pearl", 1, 3, "red", "Special", "Teleports you where it lands"),
	upgrade("edge", "+10% weapon damage per level"),
	upgrade("forge", "+50% silver per level"),
	upgrade("alarm", "Warns you when enemies reach your island"),
}

local Shop = {
	Items = Items,
	ById = {} :: { [string]: Item },
	Categories = { "Blocks", "Weapons", "Armor", "Tools", "Special", "Team" },
}
for _, item in Items do
	Shop.ById[item.Id] = item
end

function Shop.newUpgrades(): Upgrades
	return { edge = 0, forge = 0, alarm = 0 }
end

-- nil means maxed out.
function Shop.price(item: Item, upgrades: Upgrades): number?
	if item.Kind == "upgrade" then
		local id = item.Give :: string
		local costs = (Config.Upgrades :: any)[id].Costs :: { number }
		return costs[upgrades[id] + 1]
	end
	return item.Cost
end

function Shop.isOwned(item: Item, inv: Inventory.Inventory): boolean
	if item.Kind == "sword" or item.Kind == "armor" then
		return (inv :: any)[item.Kind] >= (item.Tier :: number)
	elseif item.Kind == "owned" then
		return inv.owned[item.Give :: string] == true
	end
	return false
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
	if Shop.isOwned(item, inv) then
		return false, "You already have this or better"
	end
	if inv.resources[item.Currency] < price then
		return false, `Not enough {(Config.Resources :: any)[item.Currency].Name}`
	end

	if item.Kind == "blocks" then
		if not Inventory.addBlocks(inv, item.Give :: string, item.Count :: number) then
			return false, "Stack is full"
		end
	elseif item.Kind == "items" then
		if not Inventory.addItems(inv, item.Give :: string, item.Count :: number) then
			return false, "Stack is full"
		end
	elseif item.Kind == "upgrade" then
		upgrades[item.Give :: string] += 1
	elseif item.Kind == "owned" then
		inv.owned[item.Give :: string] = true
	else
		(inv :: any)[item.Kind] = item.Tier
	end
	inv.resources[item.Currency] -= price
	return true, `Bought {item.Name}`
end

return Shop
