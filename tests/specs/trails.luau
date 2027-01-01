-- Trails: six looks that stay short-lived, small and off the team colours, and only show for a runner.
local H = require("../harness")
local check = H.check
local Cosmetics = H.load(H.shared.Cosmetics)
local TrailShow = H.load(H.shared.Rules.TrailShow)

local items
for _, slot in Cosmetics.Slots do
	if slot.Id == "trail" then
		items = slot.Items
	end
end
check(#items == 6, "six trails")

-- Anything saturated must keep away from the hue of every team.
local function nearTeam(hex: string): boolean
	local function hsv(h: string)
		local r, g, b =
			tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
		local high, low = math.max(r, g, b), math.min(r, g, b)
		local d = high - low
		local hue = if d == 0
			then 0
			elseif high == r then ((g - b) / d) % 6
			elseif high == g then (b - r) / d + 2
			else (r - g) / d + 4
		return hue * 60, if high == 0 then 0 else d / high
	end
	local hue, saturation = hsv(hex)
	for _, team in { "EF4444", "3B82F6", "22C55E", "EAB308" } do
		local other = hsv(team)
		local apart = math.abs(hue - other)
		if saturation > 0.6 and math.min(apart, 360 - apart) < 15 then
			return true
		end
	end
	return false
end

local last = 0
for _, item in items do
	check(item.Price >= 60 and item.Price <= 240 and item.Price > last, `{item.Id} price`)
	last = item.Price
	check(item.Ribbon or item.Specks, `{item.Id} has a look`)
	for _, part in { item.Ribbon, item.Specks } do
		check(part.Seconds > 0 and part.Seconds < 1, `{item.Id} fades within a second`)
		for _, hex in part.Colors do
			check(not nearTeam(hex), `{item.Id} {hex} looks like a team`)
		end
	end
	if item.Ribbon then
		check(item.Ribbon.Width <= 1, `{item.Id} stays low`)
	end
	if item.Specks then
		check(item.Specks.Size <= 1 and item.Specks.Rate <= 20 and item.Specks.Rise <= 1, `{item.Id} stays small`)
	end
end
check(items[1].Price == 60 and items[6].Price == 240, "price spread")

local function v(x: number, y: number, z: number)
	return H.Vector3.new(x, y, z)
end
check(TrailShow.moving(v(16, 0, 0), 20, 0), "running")
check(not TrailShow.moving(v(0, 0, 0), 20, 0), "standing")
check(not TrailShow.moving(v(0, -60, 0), 20, 0), "falling straight down")
check(not TrailShow.moving(v(5, 0, 0), 20, 0), "creeping")
check(not TrailShow.moving(v(16, 0, 0), 300, 0), "far away")
check(not TrailShow.moving(v(16, 0, 0), 20, 1), "invisible")
check(TrailShow.jumped(v(0, 0, 0), v(60, 0, 0)), "teleport")
check(not TrailShow.jumped(v(0, 0, 0), v(2, 0, 0)), "a step")
print("trails passed")
