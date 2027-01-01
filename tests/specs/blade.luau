-- Blade looks: six priced items, and they dress handle and trim while the tier's blade stays as it is.
local H = require("../harness")
local check = H.check
local Cosmetics = H.load(H.shared.Cosmetics)
local BladeLook = H.load(H.shared.Rules.BladeLook)
local HeldModels = H.load(H.shared.HeldModels)
local Config = H.load(H.shared.Config)
local Vector3 = require("@lune/roblox").Vector3

local items, prices = 0, {}
for _, slot in Cosmetics.Slots do
	if slot.Id ~= "blade" then
		continue
	end
	for _, item in slot.Items do
		items += 1
		table.insert(prices, item.Price)
		for _, role in { "grip", "band", "pommel", "guard", "edge" } do
			local style = item.Look[role]
			check(style and #style[1] == 6 and tonumber(style[1], 16) ~= nil and style[2], `{item.Id} {role}`)
		end
		check(item.Look.body == nil, `{item.Id} leaves the blade alone`)
	end
end
table.sort(prices)
check(items == 6 and prices[1] == 80 and prices[6] == 260, "six looks from 80 to 260")

for _, key in { "bow", "redBow", "crossbow", "pickaxe", "axe", Config.BlockOrder[1] } do
	check(not BladeLook.dresses(key), `{key} is untouched`)
end

-- How much of a model's volume keeps the server's colours, and which roles it has.
local function survey(key: string)
	local roles, kept, total = {}, {}, 0
	for _, piece in HeldModels[key] do
		local size = Vector3.new(piece.size[1], piece.size[2], piece.size[3])
		local at = Vector3.new(piece.at[1], piece.at[2], piece.at[3])
		local role =
			BladeLook.role(key, size, at, piece.shape == "Cylinder", piece.material == "Neon", piece.shape == "Ball")
		roles[role] = true
		if at.Z < -0.6 then
			local volume = size.X * size.Y * size.Z
			total += volume
			if role == "body" then
				kept[piece.color] = (kept[piece.color] or 0) + volume
			end
		end
	end
	local body = 0
	for _, volume in kept do
		body += volume
	end
	return roles, kept, body / total
end

for _, key in { "sword1", "sword2", "sword3", "sword4", "sword5", "hammer" } do
	check(BladeLook.dresses(key), `{key} is dressed`)
	local roles, _, share = survey(key)
	for _, role in { "body", "grip", "band", "guard" } do
		check(roles[role], `{key} has a {role}`)
	end
	check(share > 0.5, `{key} keeps most of its head or blade: {share}`)
end
local _, wood = survey("sword1")
local _, diamond = survey("sword4")
check(wood["9A6635"], "a wood blade stays wood")
check(diamond[Config.Resources.diamond.Color], "a diamond blade stays diamond")
print("blade passed")
