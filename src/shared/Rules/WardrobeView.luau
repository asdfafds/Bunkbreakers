--!strict
-- What the wardrobe says about an item and what a press on it does. Plain data in and out.
local Wardrobe = {}

export type Data = { stars: number, cosmetics: { [string]: boolean }, wearing: { [string]: string } }
export type Item = { Id: string, Name: string, Price: number }

export type State = "wearing" | "owned" | "confirm" | "affordable" | "short"

export type Press = {
	kind: "wear" | "buy" | "confirm" | "notice",
	id: string?, -- what to buy, or what to wear ("" takes it off)
	text: string?,
}

function Wardrobe.state(data: Data, slot: string, item: Item, confirming: string?): State
	if data.cosmetics[item.Id] then
		return if data.wearing[slot] == item.Id then "wearing" else "owned"
	elseif data.stars < item.Price then
		return "short"
	end
	return if confirming == item.Id then "confirm" else "affordable"
end

-- `confirming` is the item pressed once already. Stars are only spent by a second press on the same item.
function Wardrobe.press(data: Data?, slot: string, item: Item, confirming: string?): Press
	if not data then
		return { kind = "notice", text = "Your progress is still loading" }
	end
	local state = Wardrobe.state(data, slot, item, confirming)
	if state == "wearing" then
		return { kind = "wear", id = "" }
	elseif state == "owned" then
		return { kind = "wear", id = item.Id }
	elseif state == "confirm" then
		return { kind = "buy", id = item.Id }
	elseif state == "affordable" then
		return { kind = "confirm" }
	end
	local more = item.Price - data.stars
	return { kind = "notice", text = `{item.Name} needs {more} more stars. Play matches to earn them.` }
end

return Wardrobe
