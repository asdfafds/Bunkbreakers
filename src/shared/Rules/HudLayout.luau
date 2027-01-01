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
local GAP = 4
local CHIP_GAP = 6
local CHIP_HEIGHT = 28
local FULL_TOP_WIDTH = 4 * 112 + 3 * CHIP_GAP
local MIN_SIDE_WIDTH = 180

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
			bottom = if small then 100 else 220
		end
	end
	local size, columns, rows = SIZES[#SIZES], 1, count
	for _, candidate in SIZES do
		size = candidate
		columns = math.max(1, (available + GAP) // (candidate + GAP))
		rows = math.ceil(count / columns)
		if rows <= 2 then
			break
		end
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
function HudLayout.top(width: number, chatRight: number, chatBottom: number): Top
	local block = math.min(width - 12, FULL_TOP_WIDTH)
	local left, top = (width - block) / 2, 4
	if chatRight > 0 and chatBottom > 0 and left < chatRight + 6 then
		local beside = width - chatRight - 12
		if beside >= MIN_SIDE_WIDTH then
			block = math.min(beside, FULL_TOP_WIDTH)
			left = chatRight + 6
		else
			top = chatBottom + 6
		end
	end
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

-- Whole seconds left of a countdown that the server last reported `age` seconds ago.
function HudLayout.secondsLeft(reported: number, age: number): number
	return math.max(0, math.ceil(reported - age))
end

-- Which way a mouse wheel turn moves the selection: away from you goes left.
function HudLayout.wheelStep(delta: number): number
	return if delta > 0 then -1 elseif delta < 0 then 1 else 0
end

return HudLayout
