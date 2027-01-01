--!strict
-- Where the main HUD goes. Plain numbers in and out, so it can be tested without Roblox.
local HudLayout = {}

export type Hotbar = {
	size: number, -- one square cell
	gap: number,
	columns: number,
	rows: number,
	width: number,
	height: number,
	bottom: number, -- space to leave under the hotbar
}

export type Top = {
	left: number,
	top: number,
	width: number,
	height: number,
	chipColumns: number,
	chipWidth: number,
}

local SIZES = { 62, 56, 52, 48 }
local SHORT_SIZES = { 52, 48, 44 } -- phones held sideways; 44 is still a fair tap target
local GAP = 4
local CHIP_GAP = 6
local CHIP_HEIGHT = 28
local FULL_TOP_WIDTH = 4 * 112 + 3 * CHIP_GAP
local MIN_SIDE_WIDTH = 180

export type Rect = { x: number, y: number, w: number, h: number }

export type Screen = {
	width: number, -- the safe area under Roblox's top bar; every rect is relative to it
	height: number,
	touch: boolean,
	chatRight: number, -- far corner of the chat window, 0 when there is none
	chatBottom: number,
	slots: number, -- hotbar cells, the ability included
	practice: string?, -- "open" or "closed" while the practice menu shows
	queue: boolean?, -- the matchmaking panel is showing
	private: boolean?, -- players can make private servers, so the lobby offers it
}

-- Roblox's player list is about this wide on anything bigger than a phone.
local PLAYER_LIST_WIDTH = 180
local NOTICE_HEIGHTS = { 110, 88, 66, 44, 22 }
local PRACTICE_WIDTH, PRACTICE_HEIGHT, PRACTICE_TOGGLE = 204, 210, 116

local function isSmall(width: number, height: number): boolean
	return math.min(width, height) <= 500
end
HudLayout.isSmall = isSmall

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

function HudLayout.overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function clear(candidate: Rect, taken: { Rect }, width: number, height: number): boolean
	if
		candidate.x < 0
		or candidate.y < 0
		or candidate.x + candidate.w > width
		or candidate.y + candidate.h > height
	then
		return false
	end
	for _, other in taken do
		if HudLayout.overlaps(candidate, other) then
			return false
		end
	end
	return true
end

-- The first candidate that is on screen and covers nothing, or the first one if none is.
local function first(candidates: { Rect }, taken: { Rect }, width: number, height: number): Rect
	for _, candidate in candidates do
		if clear(candidate, taken, width, height) then
			return candidate
		end
	end
	return candidates[1]
end

-- What Roblox draws over our area. The thumbstick and jump sizes follow Roblox's TouchGui.
function HudLayout.reserved(screen: Screen): { [string]: Rect }
	local width, height = screen.width, screen.height
	local out: { [string]: Rect } = {}
	if screen.chatRight > 0 and screen.chatBottom > 0 then
		out.chat = rect(0, 0, screen.chatRight, screen.chatBottom)
	end
	if screen.touch then
		if isSmall(width, height) then
			out.stick = rect(0, height - 96, 105, 96)
			out.jump = rect(width - 95, height - 90, 70, 70)
		else
			out.stick = rect(0, height - 210, 180, 210)
			out.jump = rect(width - 170, height - 210, 120, 120)
		end
	end
	return out
end

-- The button that hits, places, breaks or shoots at the middle of the screen, above the jump button.
function HudLayout.useButton(width: number, height: number): Rect
	if isSmall(width, height) then
		return rect(width - 92, height - 162, 64, 64)
	end
	return rect(width - 155, height - 308, 90, 90)
end

-- Roblox doesn't always say how big the chat window is. These are the far corners seen in Studio.
function HudLayout.chatGuess(width: number, height: number): (number, number)
	if isSmall(width, height) then
		return math.floor(math.min(250, width * 0.35)), 60
	end
	return math.floor(math.min(400, width * 0.38)), 115
end

-- `count` includes the ability button. Touch screens keep clear of the thumbstick and jump button:
-- the hotbar fits between them if there is room, and otherwise sits above them.
function HudLayout.hotbar(count: number, width: number, height: number, touch: boolean): Hotbar
	count = math.max(1, count)
	local available, bottom = width - 16, 8
	if touch then
		local small = math.min(width, height) <= 500
		local between = width - 2 * (if small then 105 else 180)
		if between >= 300 then
			available = between
		else
			bottom = if small then 170 else 316 -- above the jump and use buttons
		end
	end
	local short = height < 400
	local sizes = if short then SHORT_SIZES else SIZES
	local size, columns, rows = sizes[#sizes], 1, count
	local function fit(candidate: number, most: number): boolean
		size = candidate
		columns = math.max(1, (available + GAP) // (candidate + GAP))
		rows = math.ceil(count / columns)
		return rows <= most
	end
	local function pick(most: number): boolean
		for _, candidate in sizes do
			if fit(candidate, most) then
				return true
			end
		end
		return false
	end
	-- A short screen would rather have one row of smaller slots than two of big ones.
	if not (short and pick(1)) then
		pick(2)
	end
	columns = math.ceil(count / rows) -- even rows
	return {
		size = size,
		gap = GAP,
		columns = columns,
		rows = rows,
		width = columns * (size + GAP) - GAP,
		height = rows * (size + GAP) - GAP,
		bottom = bottom,
	}
end

-- The status line and team chips. `chatRight` and `chatBottom` are the far corner of the chat window
-- (0, 0 when there is none). Centred if that misses the chat, else beside it, else under it.
-- `rightEdge` is where something else starts on the right: the player list or practice menu.
-- `rightBottom` is how far down that reaches, so a block pushed under the chat still clears it.
function HudLayout.top(
	width: number,
	chatRight: number,
	chatBottom: number,
	rightEdge: number?,
	rightBottom: number?
): Top
	local edge = (rightEdge or width) - 6
	local leftEdge, top = 6, 4
	if chatRight > 0 and chatBottom > 0 then
		if edge - chatRight - 6 >= MIN_SIDE_WIDTH then
			leftEdge = chatRight + 6
		else
			top = chatBottom + 6
			if not rightBottom or top >= rightBottom then
				edge = width - 6
			elseif edge - leftEdge < MIN_SIDE_WIDTH then
				top, edge = rightBottom + 6, width - 6
			end
		end
	end
	edge = math.max(edge, leftEdge + MIN_SIDE_WIDTH)
	local block = math.min(edge - leftEdge, width - 12, FULL_TOP_WIDTH)
	-- Centred when that fits between the two, otherwise pushed against whichever side it met.
	local left = math.clamp((width - block) / 2, leftEdge, math.max(leftEdge, edge - block))
	local chipColumns = if block >= 300 then 4 else 2
	local chipRows = 4 // chipColumns
	return {
		left = math.floor(left),
		top = top,
		width = math.floor(block),
		height = 30 + chipRows * (CHIP_HEIGHT + 4),
		chipColumns = chipColumns,
		chipWidth = math.floor(math.min(112, (block - (chipColumns - 1) * CHIP_GAP) / chipColumns)),
	}
end

export type Lobby = {
	left: number,
	y: number, -- the middle of the card
	wide: boolean, -- both votes side by side; otherwise one at a time behind tabs
	width: number,
	height: number,
	modeWidth: number,
	mapWidth: number,
}

local LOBBY_LEFT = 230 -- the kit picker ends at 222
local LOBBY_HEIGHT = 236 -- as tall as the kit picker
local MODE_WIDTH, MAP_WIDTH, COLUMN_GAP = 137, 150, 6

-- The card holding the lobby votes, level with the kit picker (which moves down to clear the chat).
function HudLayout.lobby(width: number, height: number, chatRight: number, chatBottom: number): Lobby
	local half = LOBBY_HEIGHT / 2
	local y = height / 2
	if chatRight > 12 then
		y = math.max(y, math.min(chatBottom + 8 + half, height - half - 4))
	end
	local both = MODE_WIDTH + COLUMN_GAP + MAP_WIDTH
	local wide = width >= LOBBY_LEFT + both + 8
	local narrow = math.clamp(width - LOBBY_LEFT - 4, 110, MODE_WIDTH)
	return {
		left = LOBBY_LEFT,
		y = math.floor(y),
		wide = wide,
		width = if wide then both else narrow,
		height = LOBBY_HEIGHT,
		modeWidth = if wide then MODE_WIDTH else narrow,
		mapWidth = if wide then MAP_WIDTH else narrow,
	}
end

local function playerListEdge(screen: Screen): number
	-- Hidden while practising, and closed by default on phones.
	if screen.practice or isSmall(screen.width, screen.height) then
		return screen.width
	end
	return screen.width - PLAYER_LIST_WIDTH
end

local function values(map: { [string]: Rect }): { Rect }
	local list = {}
	for _, value in map do
		table.insert(list, value)
	end
	return list
end

-- A small button: the bottom right corner with a mouse, else a top corner, else anywhere free down a side.
local function freeSpot(screen: Screen, w: number, h: number, taken: { Rect }): Rect
	local width, height = screen.width, screen.height
	local candidates = {
		rect(8, 4, w, h),
		rect(8, screen.chatBottom + 6, w, h),
		rect(width - w - 8, 4, w, h),
	}
	if not screen.touch then
		table.insert(candidates, 1, rect(width - w - 8, height - h - 8, w, h))
	end
	for y = 4, height - h, 7 do
		table.insert(candidates, rect(8, y, w, h))
		table.insert(candidates, rect(width - w - 8, y, w, h))
	end
	return first(candidates, taken, width, height)
end

-- Notices only have to stay readable: they shrink, or move aside, to miss whatever is under them.
local function noticeArea(
	screen: Screen,
	y: number,
	centre: number,
	w: number,
	heights: { number },
	taken: { Rect }
): Rect
	local width, height = screen.width, screen.height
	local x = math.clamp(centre - w / 2, 0, math.max(0, width - w))
	for _, h in heights do
		local candidate = rect(x, y, w, h)
		if clear(candidate, taken, width, height) then
			return candidate
		end
	end
	for _, narrow in { w, 300, 220, 180 } do
		for top = y, height - 22, 11 do
			for _, left in { x, width - narrow - 4, 4 } do
				local candidate = rect(left, top, narrow, 22)
				if clear(candidate, taken, width, height) then
					return candidate
				end
			end
		end
	end
	return rect(x, y, w, heights[#heights])
end

export type Layout = {
	top: Top,
	bar: Hotbar,
	practiceScale: number,
	rects: { [string]: Rect },
	card: Lobby?, -- between matches, how the vote card is split up
	window: Rect?, -- and where the wardrobe opens
}

-- Everything on screen for someone alive in a match. `alarm` leaves room for the bed alarm banner.
function HudLayout.play(screen: Screen, alarm: boolean?, bedColor: boolean?): Layout
	local width, height, touch = screen.width, screen.height, screen.touch
	local taken = HudLayout.reserved(screen)
	local bar = HudLayout.hotbar(screen.slots, width, height, touch)
	local rects: { [string]: Rect } = {}

	-- The text above the hotbar keeps its room even when only a few slots are showing.
	local room = width - 16
	if touch and bar.bottom <= 8 then
		room = width - 2 * (if isSmall(width, height) then 105 else 180)
	end
	local bottomWidth = math.max(bar.width, math.min(340, room))
	rects.bottom = rect((width - bottomWidth) / 2, height - bar.bottom - 46 - bar.height, bottomWidth, 46 + bar.height)
	taken.bottom = rects.bottom
	if touch then
		rects.use = HudLayout.useButton(width, height)
		taken.use = rects.use
	end

	-- The practice menu goes top right, shrunk until it clears the controls.
	local practiceScale = 1
	local open = screen.practice == "open"
	-- Held upright there's no room beside an open menu for the team boxes, so it goes under them.
	local under = open and width - PRACTICE_WIDTH - 20 < MIN_SIDE_WIDTH
	local practiceY = 4
	if under then
		local above = HudLayout.top(width, screen.chatRight, screen.chatBottom)
		practiceY = above.top + above.height + 4
	end
	if screen.practice then
		local w = if open then PRACTICE_WIDTH else PRACTICE_TOGGLE
		local h = if open then PRACTICE_HEIGHT else 30
		local others = values(taken)
		for step = 20, 10, -1 do
			practiceScale = step / 20
			rects.practice = rect(width - 8 - w * practiceScale, practiceY, w * practiceScale, h * practiceScale)
			if clear(rects.practice, others, width, height) then
				break
			end
		end
		taken.practice = rects.practice
	end

	local rightEdge = playerListEdge(screen)
	local rightBottom: number? = nil
	if rects.practice and not under then
		rightEdge = math.min(rightEdge, rects.practice.x)
		rightBottom = rects.practice.y + rects.practice.h
	end
	local top = HudLayout.top(width, screen.chatRight, screen.chatBottom, rightEdge, rightBottom)
	rects.top = rect(top.left, top.top, top.width, top.height)
	taken.top = rects.top

	local y = top.top + top.height + 4
	local centre = top.left + top.width / 2
	if alarm then
		rects.alarm = noticeArea(screen, y, centre, math.min(440, top.width), { 44 }, values(taken))
		taken.alarm = rects.alarm
		y = rects.alarm.y + 48
	end

	-- Offered for the first seconds of a match.
	if bedColor then
		rects.bedColor = freeSpot(screen, 112, 40, values(taken))
		taken.bedColor = rects.bedColor
	end

	-- Prompts stack above the hotbar. They come and go, so each only has to miss what stays.
	local above = rects.bottom.y - 4
	local function prompt(w: number, h: number): Rect
		local candidates = {}
		for up = 0, height, 10 do
			table.insert(candidates, rect((width - w) / 2, above - h - up, w, h))
			table.insert(candidates, rect(8, above - h - up, w, h))
		end
		return first(candidates, values(taken), width, height)
	end
	rects.giveRed = prompt(math.min(300, width - 16), 76)
	rects.speed = prompt(160, 24)

	rects.sound = freeSpot(screen, 84, 30, values(taken))
	taken.sound = rects.sound
	rects.notices = noticeArea(screen, y, centre, math.min(460, top.width), NOTICE_HEIGHTS, values(taken))
	return { top = top, bar = bar, practiceScale = practiceScale, rects = rects }
end

-- Between matches: the kit picker, the vote card and the bed colour button, side by side.
-- `boxes` is for someone watching a match, who still sees the team boxes.
function HudLayout.lobbyScreen(screen: Screen, boxes: boolean?): Layout
	local width, height = screen.width, screen.height
	local taken = HudLayout.reserved(screen)
	local rects: { [string]: Rect } = {}
	local top = HudLayout.top(width, screen.chatRight, screen.chatBottom, playerListEdge(screen))
	-- Only the status line shows here; the team boxes are hidden.
	rects.top = rect(top.left, top.top, top.width, if boxes then top.height else 26)
	taken.top = rects.top

	-- Kit 210x236, the card eight to its right, and the button below the kit or beside the card.
	local kitW, h, buttonW, buttonH = LOBBY_LEFT - 20, LOBBY_HEIGHT, 112, 40
	local spots = {}
	local cards: { Lobby } = {}
	local middle = math.max(34, (height - h - 6 - buttonH) / 2)
	for _, y in { middle, 34, rects.top.y + rects.top.h + 4, screen.chatBottom + 8, height - h - 4 } do
		for _, x in { 12, 112, 188, screen.chatRight + 8 } do
			-- The card splits by the room to the right of wherever the kit picker starts.
			local card = HudLayout.lobby(width - (x - 12), height, 0, 0)
			table.insert(spots, rect(x, y, LOBBY_LEFT - 12 + card.width, h))
			table.insert(cards, card)
		end
	end
	local group = first(spots, values(taken), width, height)
	local card = cards[table.find(spots, group) :: number]
	local pair = group.w
	rects.kit = rect(group.x, group.y, kitW, h)
	rects.vote = rect(group.x + LOBBY_LEFT - 12, group.y, card.width, h)
	taken.kit, taken.vote = rects.kit, rects.vote
	rects.bedColor = first({
		rect(group.x, group.y + h + 6, buttonW, buttonH),
		rect(group.x + pair + 8, group.y, buttonW, buttonH),
		rect(group.x + pair + 8, group.y + h - buttonH, buttonW, buttonH),
		rect(group.x, group.y - buttonH - 6, buttonW, buttonH),
	}, values(taken), width, height)
	taken.bedColor = rects.bedColor

	rects.sound = freeSpot(screen, 84, 30, values(taken))
	taken.sound = rects.sound
	if screen.queue then
		-- Buttons side by side if they fit somewhere, otherwise one above the other.
		for _, size in { { 190, 70 }, { 152, 66 }, { 112, 96 }, { 92, 96 } } do
			rects.queue = freeSpot(screen, size[1], size[2], values(taken))
			if clear(rects.queue, values(taken), width, height) then
				break
			end
		end
		taken.queue = rects.queue
		-- The rank card sits against the panel if it can: above, below, or beside it.
		local q = rects.queue
		for _, size in { { q.w, 48 }, { 152, 48 }, { 112, 48 }, { 92, 48 } } do
			local w, tall = size[1], size[2]
			local right = q.x + q.w - w
			rects.rank = first({
				rect(q.x, q.y - tall - 6, w, tall),
				rect(right, q.y - tall - 6, w, tall),
				rect(q.x, q.y + q.h + 6, w, tall),
				rect(right, q.y + q.h + 6, w, tall),
				rect(q.x - w - 6, q.y, w, tall),
				rect(q.x + q.w + 6, q.y, w, tall),
			}, values(taken), width, height)
			if not clear(rects.rank, values(taken), width, height) then
				rects.rank = freeSpot(screen, w, tall, values(taken))
			end
			local others = values(taken)
			if clear(rects.rank, others, width, height) then
				-- The wardrobe button still needs room beside it.
				table.insert(others, rects.rank :: Rect)
				if clear(freeSpot(screen, 112, 40, others), others, width, height) then
					break
				end
			end
		end
		taken.rank = rects.rank
	end
	rects.wardrobe = freeSpot(screen, 112, 40, values(taken))
	taken.wardrobe = rects.wardrobe
	local y = rects.top.y + rects.top.h + 4
	rects.notices = noticeArea(screen, y, width / 2, math.min(460, top.width), NOTICE_HEIGHTS, values(taken))
	if screen.private then
		-- Last, and left out where there is no room: the game's page on Roblox offers the same.
		taken.notices = rects.notices
		local list = playerListEdge(screen) -- Roblox draws its player list over ours
		if list < width then
			taken.playerList = rect(list, 0, width - list, math.min(height, 420))
		end
		local spot = freeSpot(screen, 128, 40, values(taken))
		rects.private = if clear(spot, values(taken), width, height) then spot else nil :: any
	end
	local bar = HudLayout.hotbar(1, width, height, screen.touch)
	local window = HudLayout.wardrobe(screen)
	return { top = top, bar = bar, practiceScale = 1, rects = rects, card = card, window = window }
end

-- The wardrobe covers the lobby panels while it is open, but not the chat, and stays left of Roblox's player
-- list, which is drawn over everything: centred, else beside the chat, else under it.
function HudLayout.wardrobe(screen: Screen): Rect
	local width, height = screen.width, screen.height
	local edge = playerListEdge(screen)
	if edge < 316 then
		edge = width
	end
	local w, h = math.min(420, edge - 16), math.min(420, height - 16)
	local x, y = math.min((width - w) / 2, edge - w - 8), (height - h) / 2
	local right, bottom = screen.chatRight, screen.chatBottom
	if right > 0 and bottom > 0 and x < right + 6 and y < bottom + 6 then
		local beside = edge - right - 14
		if beside >= 300 then
			w = math.min(w, beside)
			x = math.clamp(x, right + 6, edge - w - 8)
		else
			h = math.max(200, math.min(h, height - bottom - 14))
			y = math.max(y, bottom + 6)
		end
	end
	return rect(x, y, w, h)
end

-- A ghost's panel, its two powers, and on touch its own stick and up and down buttons.
function HudLayout.ghost(screen: Screen): { [string]: Rect }
	local width, height = screen.width, screen.height
	local taken = HudLayout.reserved(screen)
	local rects: { [string]: Rect } = {}
	if screen.touch then
		-- Roblox's stick and jump button may still be drawn under a ghost, so keep above them.
		local stick, jump = taken.stick, taken.jump
		rects.ghostStick = rect(12, stick.y - 116, 108, 108)
		rects.ghostDown = rect(width - 80, jump.y - 72, 64, 64)
		rects.ghostUp = rect(width - 80, jump.y - 144, 64, 64)
		taken.ghostStick, taken.ghostDown, taken.ghostUp = rects.ghostStick, rects.ghostDown, rects.ghostUp
	end
	local function stacked(w: number, h: number, floor: number): Rect
		local candidates = {}
		for up = 0, height, 8 do
			table.insert(candidates, rect((width - w) / 2, floor - h - up, w, h))
		end
		return first(candidates, values(taken), width, height)
	end
	rects.ghostPanel = stacked(math.min(300, width - 16), 62, height - 8)
	taken.ghostPanel = rects.ghostPanel
	rects.ghostPowers = stacked(166, 66, rects.ghostPanel.y - 6)
	return rects
end

-- Whole seconds left of a countdown that the server last reported `age` seconds ago.
function HudLayout.secondsLeft(reported: number, age: number): number
	return math.max(0, math.ceil(reported - age))
end

-- Which way a mouse wheel turn moves the selection: away from you goes left.
function HudLayout.wheelStep(delta: number): number
	return if delta > 0 then -1 elseif delta < 0 then 1 else 0
end

return HudLayout
