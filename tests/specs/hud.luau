-- HUD layout maths: the hotbar and top block must stay on screen for 3 to 17 slots.
local process = require("@lune/process")
local HudLayout = require("../../src/shared/Rules/HudLayout")

local function check(condition: any, message: string)
	if not condition then
		print(message)
		process.exit(1)
	end
end

local screens = {
	{ 375, 620, true }, -- phone upright, under the top bar
	{ 667, 320, true }, -- phone sideways
	{ 768, 970, true }, -- tablet
	{ 1280, 660, false },
	{ 1920, 1020, false },
}
for _, screen in screens do
	local width, height, touch = screen[1], screen[2], screen[3]
	for slots = 3, 17 do
		local count = slots + 1 -- and the ability
		local bar = HudLayout.hotbar(count, width, height, touch)
		local where = `{slots} slots on {width}x{height}`
		check(bar.columns * bar.rows >= count, where .. ": not every slot fits")
		check(bar.columns * (bar.rows - 1) < count, where .. ": empty row")
		check(bar.width <= width - 16, where .. ": too wide")
		check(bar.size >= 48, where .. ": too small to tap")
		check(bar.rows <= 3, where .. ": too tall")
		check(bar.bottom + bar.height + 46 < height * 0.85, where .. ": fills the screen")
		if touch and bar.bottom < 90 then
			local jump = if math.min(width, height) <= 500 then 95 else 170
			check((width + bar.width) / 2 <= width - jump, where .. ": under the jump button")
		end
	end
	for _, chat in { { 0, 0 }, { 300, 220 }, { 475, 275 }, { width, 200 } } do
		local top = HudLayout.top(width, chat[1], chat[2])
		local where = `top on {width} with chat {chat[1]}x{chat[2]}`
		check(top.left >= 0 and top.left + top.width <= width, where .. ": off screen")
		check(top.left >= chat[1] or top.top >= chat[2], where .. ": under the chat")
		local row = top.chipColumns * top.chipWidth + (top.chipColumns - 1) * 6
		check(row <= top.width and top.chipWidth >= 70, where .. ": chips do not fit")
	end
end
check(HudLayout.hotbar(4, 1280, 660, false).size == 62, "a short bar keeps full size")
check(HudLayout.hotbar(18, 1280, 660, false).rows == 1, "desktop fits one row")
check(HudLayout.hotbar(0, 1280, 660, false).rows == 1, "an empty bar is harmless")
check(HudLayout.secondsLeft(5, 0) == 5 and HudLayout.secondsLeft(5, 4.2) == 1, "countdown")
check(HudLayout.secondsLeft(5, 60) == 0, "countdown never goes negative")
check(HudLayout.wheelStep(1) == -1 and HudLayout.wheelStep(-1) == 1, "wheel direction")
check(HudLayout.wheelStep(0) == 0 and HudLayout.wheelStep(0 / 0) == 0, "wheel at rest and NaN")
process.exit(0)
