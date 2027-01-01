-- The wardrobe's presses, and where its button and window go on every screen.
local process = require("@lune/process")
local HudLayout = require("../../src/shared/Rules/HudLayout")
local Wardrobe = require("../../src/shared/Rules/WardrobeView")

local failures = 0
local function check(condition: any, message: string)
	if not condition then
		failures += 1
		if failures <= 25 then
			print(message)
		end
	end
end

local item = { Id = "blade_test", Name = "Test", Price = 100 }
local other = { Id = "blade_other", Name = "Other", Price = 100 }
local function data(stars: number, owned: boolean?, worn: string?)
	return { stars = stars, cosmetics = { [item.Id] = owned } :: any, wearing = { blade = worn } :: any }
end

local press = Wardrobe.press
check(press(nil, "blade", item, item.Id).kind == "notice", "nothing is bought before the profile loads")
check(press(data(100), "blade", item, nil).kind == "confirm", "the first press only asks")
check(press(data(100), "blade", item, other.Id).kind == "confirm", "a press elsewhere does not confirm this one")
local buy = press(data(100), "blade", item, item.Id)
check(buy.kind == "buy" and buy.id == item.Id, "the second press buys")
local short = press(data(99), "blade", item, item.Id)
check(short.kind == "notice" and string.find(short.text :: string, "1 more"), "short of stars never buys")
local wear = press(data(0, true), "blade", item, nil)
check(wear.kind == "wear" and wear.id == item.Id, "owned is worn, whatever it cost")
local off = press(data(0, true, item.Id), "blade", item, nil)
check(off.kind == "wear" and off.id == "", "the worn one comes off")
check(Wardrobe.state(data(500, true, "blade_other"), "blade", item, nil) == "owned", "another is worn")
check(Wardrobe.state(data(100), "blade", item, item.Id) == "confirm", "asking")
check(Wardrobe.state(data(100), "blade", item, nil) == "affordable", "affordable")
check(Wardrobe.state(data(0), "blade", item, item.Id) == "short", "confirm is lost with the stars")

local screens = {
	{ 667, 317, true },
	{ 750, 311, true },
	{ 375, 575, true },
	{ 1024, 690, true },
	{ 768, 946, true },
	{ 800, 542, false },
	{ 1024, 710, false },
	{ 1920, 1022, false },
}
for _, size in screens do
	local width, height, touch = size[1], size[2], size[3]
	local chats = { { 0, 0 }, { HudLayout.chatGuess(width, height) }, { 312, 238 } }
	for _, chat in chats do
		-- A phone's chat is never the size of a desktop's.
		if chat[1] == 312 and HudLayout.isSmall(width, height) then
			continue
		end
		local screen = {
			width = width,
			height = height,
			touch = touch,
			chatRight = chat[1],
			chatBottom = chat[2],
			slots = 3,
			queue = true,
			private = true,
		}
		local where = `{width}x{height}, chat {chat[1]}`
		local layout = HudLayout.lobbyScreen(screen)
		local window = assert(layout.window)
		check(window.x >= 0 and window.x + window.w <= width, where .. ": window off the sides")
		check(window.y >= 0 and window.y + window.h <= height, where .. ": window off the ends")
		check(window.w >= 300 and window.h >= 230, `{where}: window too small ({window.w}x{window.h})`)
		if chat[1] > 0 then
			check(not HudLayout.overlaps(window, { x = 0, y = 0, w = chat[1], h = chat[2] }), where .. ": over chat")
		end
		if not HudLayout.isSmall(width, height) and width - 180 >= 316 then
			check(window.x + window.w <= width - 180, where .. ": under the player list")
		end
		local button = assert(layout.rects.wardrobe)
		check(button.w >= 100 and button.h >= 40, where .. ": button too small to tap")
		for name, other_ in layout.rects do
			if name ~= "wardrobe" then
				check(not HudLayout.overlaps(button, other_), `{where}: button over {name}`)
			end
		end
		local private = layout.rects.private
		if private then
			check(
				HudLayout.isSmall(width, height)
					or private.x + private.w <= width - 180
					or private.y >= math.min(height, 420),
				where .. ": private server under the player list"
			)
			for name, other_ in layout.rects do
				check(
					name == "private" or not HudLayout.overlaps(private, other_),
					`{where}: private server over {name}`
				)
			end
		else
			check(HudLayout.isSmall(width, height), where .. ": no private server button on a big screen")
		end
		for name, other_ in HudLayout.reserved(screen) do
			check(not HudLayout.overlaps(button, other_), `{where}: button over {name}`)
		end
	end
end

-- Nonsense sizes must not error.
for _, bad in { { 0, 0 }, { 1, 5000 }, { 5000, 1 } } do
	HudLayout.wardrobe({ width = bad[1], height = bad[2], touch = true, chatRight = 9999, chatBottom = 9999, slots = 0 })
end

if failures > 0 then
	print(`{failures} wardrobe problems`)
end
process.exit(if failures > 0 then 1 else 0)
