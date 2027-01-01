-- The cosmetics catalogue: every item is complete, unique and bought with stars.
local H = require("../harness")
local check = H.check
local Cosmetics = H.load(H.shared.Cosmetics)
for _, slot in Cosmetics.Slots do
	for _, item in slot.Items do
		local entry = Cosmetics.ById[item.Id]
		check(entry and entry.Slot == slot.Id, item.Id)
		check(item.Id:sub(1, #slot.Id + 1) == slot.Id .. "_", `{item.Id} starts with its slot`)
		check(#item.Name > 0 and #item.Description > 0 and #item.Description <= 45, `{item.Id} text`)
		check(item.Price > 0 and item.Price % 1 == 0, `{item.Id} price`)
		check(#item.Color == 6 and tonumber(item.Color, 16) ~= nil, `{item.Id} color`)
	end
end
print("cosmetics_list passed")
