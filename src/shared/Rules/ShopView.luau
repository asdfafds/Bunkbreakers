--!strict
-- What the shop screen should say about one item. It only describes; Shop.buy still decides.
local Config = require("../Config")
local Inventory = require("./Inventory")
local Shop = require("./Shop")

export type View = {
	state: "buy" | "poor" | "owned" | "maxed" | "full",
	price: number?, -- nil once an upgrade is maxed
	short: number, -- how much more is needed when poor, otherwise 0
	level: number?, -- upgrades only
	maxLevel: number?,
}

local ShopView = {}

function ShopView.of(item: Shop.Item, inv: Inventory.Inventory, upgrades: Shop.Upgrades): View
	local view: View = { state = "buy", price = Shop.price(item, upgrades), short = 0 }
	if item.Kind == "upgrade" then
		local id = item.Give :: string
		view.level = upgrades[id]
		view.maxLevel = #(Config.Upgrades :: any)[id].Costs
	end
	local stacks = if item.Kind == "blocks" then inv.blocks elseif item.Kind == "items" then inv.items else nil

	local price = view.price
	if not price then
		view.state = "maxed"
	elseif Shop.isOwned(item, inv) then
		view.state = "owned"
	elseif stacks and stacks[item.Give :: string] + (item.Count :: number) > Config.MaxStack then
		view.state = "full"
	elseif inv.resources[item.Currency] < price then
		view.state = "poor"
		view.short = price - inv.resources[item.Currency]
	end
	return view
end

return ShopView
