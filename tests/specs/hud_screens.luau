-- Every HUD piece on common screens: on screen, and not over each other or Roblox's own controls.
local process = require("@lune/process")
local HudLayout = require("../../src/shared/Rules/HudLayout")

local failures = 0
local function check(condition: any, message: string)
	if not condition then
		failures += 1
		if failures <= 25 then
			print(message)
		end
	end
end

-- Safe area sizes: the screen less the 58 pixel top bar and any notch or home bar.
local screens = {
	{ name = "phone 667x375", width = 667, height = 317, touch = true },
	{ name = "phone 844x390", width = 750, height = 311, touch = true },
	{ name = "phone 375x667 upright", width = 375, height = 575, touch = true },
	{ name = "tablet 1024x768", width = 1024, height = 690, touch = true },
	{ name = "tablet 768x1024 upright", width = 768, height = 946, touch = true },
	{ name = "window 800x600", width = 800, height = 542, touch = false },
	{ name = "window 1024x768", width = 1024, height = 710, touch = false },
	{ name = "desktop 1920x1080", width = 1920, height = 1022, touch = false },
}

local function judge(where: string, screen: any, rects: { [string]: any }, overlay: { [string]: any })
	local all = table.clone(rects)
	for name, value in overlay do
		all[name] = value
	end
	local names = {}
	for name, value in all do
		table.insert(names, name)
		check(
			value.x >= 0 and value.y >= 0 and value.x + value.w <= screen.width and value.y + value.h <= screen.height,
			`{where}: {name} leaves the screen`
		)
	end
	table.sort(names)
	for i, a in names do
		for j = i + 1, #names do
			local b = names[j]
			-- Roblox's own pieces are not ours to keep apart.
			if not (overlay[a] and overlay[b]) then
				check(not HudLayout.overlaps(all[a], all[b]), `{where}: {a} overlaps {b}`)
			end
		end
	end
end

for _, size in screens do
	-- The second is what Interface assumes when Roblox doesn't say how big the chat is.
	local chats = { { 0, 0 }, { HudLayout.chatGuess(size.width, size.height) } }
	if not size.touch then
		table.insert(chats, { 300, 200 })
		table.insert(chats, { 420, 260 })
	elseif size.height > 500 and size.width >= 700 then
		table.insert(chats, { 300, 200 })
	end
	for _, chat in chats do
		for _, slots in { 3, 8, 11, 15, 18 } do
			for _, practice in { false, "open", "closed" } :: { any } do
				local screen = {
					width = size.width,
					height = size.height,
					touch = size.touch,
					chatRight = chat[1],
					chatBottom = chat[2],
					slots = slots,
					practice = practice or nil,
				}
				-- The bed alarm and teammates to give to only happen in matches with other teams and people.
				for _, alarm in (if practice then { false } else { false, true }) :: { boolean } do
					local layout = HudLayout.play(screen, alarm, slots == 3)
					local rects = table.clone(layout.rects)
					local where = `{size.name}, chat {chat[1]}, {slots} slots, practice {practice}, alarm {alarm}`
					-- The prompts only show while standing by a teammate or running fast; each must clear the rest.
					local give, speed = rects.giveRed, rects.speed
					rects.giveRed, rects.speed = nil, nil
					local reserved = HudLayout.reserved(screen)
					judge(where, screen, rects, reserved)
					local prompts: { [string]: any } = { speed = speed }
					if not practice then
						prompts.giveRed = give
					end
					for name, value in prompts do
						local set = { [name] = value, bottom = rects.bottom, top = rects.top, use = rects.use }
						judge(where, screen, set, reserved)
					end
					check(
						layout.practiceScale >= (if size.width < 500 then 0.5 else 0.65),
						`{where}: practice menu too small ({layout.practiceScale})`
					)
					check(layout.bar.size >= 44, `{where}: slots too small to tap`)
					check(rects.notices.h >= 22, `{where}: no room for notices`)
					if not size.touch then
						check(rects.use == nil, `{where}: touch button without a touch screen`)
						if not practice and size.width - 180 - chat[1] >= 200 then
							check(rects.top.x + rects.top.w <= size.width - 180, `{where}: under the player list`)
						end
					end
				end
			end
		end
		local screen = {
			width = size.width,
			height = size.height,
			touch = size.touch,
			chatRight = chat[1],
			chatBottom = chat[2],
			slots = 3,
		}
		local where = `{size.name}, chat {chat[1]}`
		local lobby = HudLayout.lobbyScreen(screen)
		judge(where .. " lobby", screen, lobby.rects, HudLayout.reserved(screen))
		-- The vote card is one of those rects: wide enough for what it says it holds.
		local card = assert(lobby.card)
		check(lobby.rects.vote.w == card.width and lobby.rects.vote.h == card.height, where .. ": card size")
		check(card.mapWidth <= card.width and card.modeWidth <= card.width, where .. ": columns spill out")
		check(card.width >= 110, where .. ": card too narrow")
		local queueing = table.clone(screen) :: any
		queueing.queue = true -- with the matchmaking panel
		judge(where .. " queue", screen, HudLayout.lobbyScreen(queueing).rects, HudLayout.reserved(screen))
		judge(where .. " ghost", screen, HudLayout.ghost(screen), HudLayout.reserved(screen))
	end
end

-- The chat sizes Roblox really reports (with its input bar), on windows of any width.
for _, chat in { { 204, 189 }, { 204, 245 }, { 312, 238 } } do
	for width = math.max(420, math.ceil(chat[1] / 0.9) * 2), 1400, 2 do
		for _, height in { 640, 713, 1022 } do
			for _, practice in { false, "open", "closed" } :: { any } do
				local screen = {
					width = width,
					height = height,
					touch = false,
					chatRight = chat[1],
					chatBottom = chat[2],
					slots = 4,
					practice = practice or nil,
				}
				local where = `{width}x{height}, real chat {chat[1]}x{chat[2]}, practice {practice}`
				local rects = table.clone(HudLayout.play(screen).rects)
				rects.giveRed, rects.speed = nil, nil
				judge(where, screen, rects, HudLayout.reserved(screen))
				if not practice then
					judge(where .. " lobby", screen, HudLayout.lobbyScreen(screen).rects, HudLayout.reserved(screen))
				end
			end
		end
	end
end
-- The window it was seen on: 692 wide with the open menu.
do
	local screen = { width = 692, height = 713, touch = false, chatRight = 204, chatBottom = 189, slots = 4 } :: any
	screen.practice = "open"
	local rects = HudLayout.play(screen).rects
	check(not HudLayout.overlaps(rects.top, rects.practice), "692 wide: the menu covers the timer")
end

-- Nonsense sizes and slot counts must not error.
for _, bad in { { 0, 0 }, { 1, 5000 }, { 5000, 1 }, { 200, 200 } } do
	local screen = { width = bad[1], height = bad[2], touch = true, chatRight = 9999, chatBottom = 9999, slots = 0 }
	HudLayout.play(screen, true)
	HudLayout.lobbyScreen(screen)
	HudLayout.ghost(screen)
end

if failures > 0 then
	print(`{failures} layout problems`)
end
process.exit(if failures > 0 then 1 else 0)
