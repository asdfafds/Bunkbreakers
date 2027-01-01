--!strict
-- The whole on-screen interface, built in code: scoreboard, hotbar, ability button, kit picker and notices.
-- The shop screen lives in ShopPanel.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local HudLayout = require(Shared.Rules.HudLayout)
local Kits = require(Shared.Kits)
local Net = require(Shared.Net)
local TextOutline = require(Shared.TextOutline)
local Controls = require(script.Parent.Controls)
local ShopPanel = require(script.Parent.ShopPanel)
local State = require(script.Parent.State)

local Interface = {} :: any

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local WHITE = Color3.new(1, 1, 1)
local MUTED = Color3.fromHex("9CA3AF")

local function make(className: string, properties: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for name, value in properties do
		(instance :: any)[name] = value
	end
	instance.Parent = parent
	return instance
end

local function round(target: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
end

local function text(parent: Instance, properties: { [string]: any }): TextLabel
	local base = { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 16 }
	for name, value in properties do
		base[name] = value
	end
	return make("TextLabel", base, parent)
end

local function button(parent: Instance, properties: { [string]: any }, onClick: () -> ()): TextButton
	local base: { [string]: any } = {
		BackgroundColor3 = BUTTON,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextColor3 = WHITE,
		TextSize = 14,
		TextWrapped = true,
	}
	for name, value in properties do
		base[name] = value
	end
	local result = make("TextButton", base, parent)
	round(result, 8)
	result.Activated:Connect(onClick)
	return result
end

-- A dim pill just around a line of text, like the team boxes. `centre` is the label's middle in its parent.
local function backed(label: TextLabel, centre: UDim2)
	local pill = make("Frame", {
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = centre,
		ZIndex = 0,
	}, label.Parent)
	round(pill, 8)
	local function fit()
		local bounds = label.TextBounds
		pill.Visible = bounds.X > 0
		pill.Size = UDim2.fromOffset(bounds.X + 16, bounds.Y + 2)
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
end

local screen = make("ScreenGui", { Name = "BedWarsPlus", ResetOnSpawn = false }, nil)
-- Features may add their own panels here, and reuse these helpers.
Interface.screen, Interface.make, Interface.text, Interface.button = screen, make, text, button
Interface.outline = TextOutline

-- Top: status line and one chip per team. layout() places it clear of the chat window.
local root = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, screen)
local topBlock = make("Frame", { BackgroundTransparency = 1 }, root)
local status = text(topBlock, {
	Size = UDim2.new(1, 0, 0, 26),
	TextScaled = true,
})
make("UITextSizeConstraint", { MaxTextSize = 20 }, status)
TextOutline(status)
backed(status, UDim2.new(0.5, 0, 0, 13))
local teamRow = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 1, -30),
	Position = UDim2.fromOffset(0, 30),
}, topBlock)
local chipGrid = make("UIGridLayout", {
	CellPadding = UDim2.fromOffset(6, 4),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, teamRow)
local teamChips: { [string]: TextLabel } = {}
for i, team in Config.Teams do
	local chip = text(teamRow, {
		BackgroundTransparency = 0.2,
		BackgroundColor3 = PANEL,
		TextColor3 = Color3.fromHex(team.Color),
		TextSize = 12,
		LayoutOrder = i,
	})
	round(chip, 8)
	teamChips[team.Id] = chip
end

-- Notices, newest at the bottom
local notices = make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0) }, root)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, notices)
local noticeOrder = 0

-- Bottom: resources, then health and armor, then the hotbar
local bottom = make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1) }, root)
local resources = text(bottom, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	RichText = true,
	TextScaled = true,
})
make("UITextSizeConstraint", { MaxTextSize = 16 }, resources)
TextOutline(resources)
backed(resources, UDim2.new(0.5, 0, 0, 10))
local vitals = make("Frame", {
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.2,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 22),
}, bottom)
round(vitals, 6)
local healthFill = make("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, vitals)
round(healthFill, 6)
local vitalsText = text(vitals, {
	Size = UDim2.fromScale(1, 1),
	ZIndex = 2,
	TextScaled = true,
	TextStrokeTransparency = 0.3,
})
make("UITextSizeConstraint", { MaxTextSize = 14 }, vitalsText)
local hotbar = make("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 46),
}, bottom)
local grid = make("UIGridLayout", {
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, hotbar)

local function fitted(parent: Instance, properties: { [string]: any }, maxSize: number): TextLabel
	properties.TextScaled = true
	local label = text(parent, properties)
	make("UITextSizeConstraint", { MaxTextSize = maxSize, MinTextSize = 7 }, label)
	return label
end

local MAX_SLOTS = 17
type Slot = { button: TextButton, name: TextLabel, count: TextLabel }
local slotButtons: { Slot } = {}
for i = 1, MAX_SLOTS do
	local slotButton = button(hotbar, { LayoutOrder = i, Text = "", Visible = false }, function()
		Controls.select(i)
	end)
	-- Only 1 to 9 have a key.
	text(slotButton, {
		Position = UDim2.fromOffset(4, 2),
		Size = UDim2.fromOffset(10, 10),
		Text = if i <= 9 then tostring(i) else "",
		TextColor3 = MUTED,
		TextSize = 10,
	})
	slotButtons[i] = {
		button = slotButton,
		name = fitted(slotButton, { Position = UDim2.fromOffset(2, 12), Size = UDim2.new(1, -4, 1, -26) }, 13),
		count = fitted(slotButton, { Position = UDim2.new(0, 2, 1, -14), Size = UDim2.new(1, -4, 0, 13) }, 13),
	}
end
local ability = button(hotbar, { LayoutOrder = 99, TextScaled = true }, Controls.ability)
make("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 7 }, ability)

-- Seconds until you are back, in the middle of the screen
local respawnText = text(root, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.36),
	Size = UDim2.new(1, -16, 0, 40),
	TextSize = 30,
	Visible = false,
})
TextOutline(respawnText, 2)

-- A screen of its own with no insets, so its offsets are the same as the mouse position.
local aimScreen = make("ScreenGui", {
	Name = "BedWarsPlusAim",
	ResetOnSpawn = false,
	ScreenInsets = Enum.ScreenInsets.None,
}, nil)
local crosshair = make("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(20, 20),
	Visible = false,
}, aimScreen)
for _, arm in { { 0, 9, 6, 2 }, { 14, 9, 6, 2 }, { 9, 0, 2, 6 }, { 9, 14, 2, 6 }, { 9, 9, 2, 2 } } do
	local line = make("Frame", {
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(arm[1], arm[2]),
		Size = UDim2.fromOffset(arm[3], arm[4]),
	}, crosshair)
	make("UIStroke", { Thickness = 1, Transparency = 0.3 }, line)
end
local AIMED = { bow = true, crossbow = true, redBow = true, fireball = true, tnt = true, pearl = true }

-- Kit picker, shown between matches
local kitPanel = make("Frame", {
	Name = "KitPanel",
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.15,
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 12, 0.5, 0),
	Size = UDim2.fromOffset(210, 236),
}, screen)
round(kitPanel, 10)
text(kitPanel, { Size = UDim2.new(1, 0, 0, 32), Text = "Choose your kit" })
-- Scrolls, because there are more kits than fit.
local kitList = make("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(0, 34),
	Size = UDim2.new(1, 0, 1, -38),
	CanvasSize = UDim2.fromOffset(0, #Kits.Order * 66),
	ScrollBarThickness = 5,
}, kitPanel)
local kitButtons: { [string]: TextButton } = {}
for i, id in Kits.Order do
	local kit = Kits.ById[id]
	kitButtons[id] = button(kitList, {
		Size = UDim2.new(1, -16, 0, 60),
		Position = UDim2.fromOffset(8, (i - 1) * 66),
		Text = `{kit.Name}\n{kit.Description}`,
		TextSize = 12,
	}, function()
		Net.SelectKit:FireServer(id)
	end)
end

-- Shop
local shop = ShopPanel.create({ make = make, text = text, button = button }, function()
	Interface.setShopOpen(false)
end)

function Interface.setShopOpen(open: boolean)
	State.shopOpen = open and State.canAct()
	shop.setOpen(State.shopOpen)
end

local function clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local snapshotAt, lastMatch = 0, nil :: any

local function respawnSeconds(): number
	local me = State.me() :: any
	return HudLayout.secondsLeft(me and me.respawnIn or 0, os.clock() - snapshotAt)
end

local function statusText(): string
	local match = State.match
	if not match then
		return "Connecting..."
	elseif match.phase == "Waiting" then
		return `Waiting for players ({#Players:GetPlayers()}/{match.minPlayers})`
	elseif match.phase == "Countdown" then
		return `Starting in {math.max(1, math.ceil(match.timer))}`
	elseif match.phase == "Ended" then
		return if match.winner then `{match.winner} team wins!` else "No winner"
	end
	local me = State.me()
	if not me then
		return `Match in progress  {clock(match.timer)}. You'll join the next one.`
	elseif me.status == "respawning" then
		return `Respawning in {respawnSeconds()}`
	elseif me.status == "out" then
		return "You're out. Next match soon."
	elseif match.timer < Config.Match.BedsCollapseAt then
		return `Beds collapse in {clock(Config.Match.BedsCollapseAt - match.timer)}`
	end
	return `Match ends in {clock(Config.Match.HardEndAt - match.timer)}`
end

-- Short enough to read in a small slot.
local SLOT_NAMES: { [string]: string } = {
	tools = "Tools",
	hammer = "Hammer",
	bow = "Bow",
	crossbow = "Cross bow",
	redBow = "Red D. Bow",
	apple = "Apple",
	tnt = "TNT",
	fireball = "Fire ball",
	speed = "Speed",
	pearl = "Pearl",
}

-- The slot's name and how many are left.
local function slotText(slot: string): (string, string)
	local inventory = State.inventory
	if slot == "sword" then
		return (Config.Combat.SwordNames[inventory.sword]:gsub("Red Diamond", "Red D.")), ""
	elseif State.isBlock(slot) then
		return (Config.Blocks :: any)[slot].Name, tostring(inventory.blocks[slot])
	elseif inventory.items[slot] then
		return SLOT_NAMES[slot] or slot, tostring(inventory.items[slot])
	elseif (Config.Bows :: any)[slot] then
		return SLOT_NAMES[slot] or slot, tostring(inventory.items.arrows)
	end
	return SLOT_NAMES[slot] or slot, ""
end

local function chatCorner(size: Vector2): (number, number)
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if not chat or not chat.Enabled then
		return 0, 0
	end
	if chat.AbsoluteSize.X <= 0 then
		return HudLayout.chatGuess(size.X, size.Y)
	end
	local corner = chat.AbsolutePosition + chat.AbsoluteSize - root.AbsolutePosition
	-- The typing box hangs under the window.
	local input = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if input and input.Enabled and input.AbsoluteSize.X > 0 then
		corner = corner:Max(input.AbsolutePosition + input.AbsoluteSize - root.AbsolutePosition)
	end
	return corner.X, corner.Y
end

local function find(name: string): any
	return screen:FindFirstChild(name, true)
end

-- Moves a panel, which may be a feature's, to where HudLayout wants it.
local function move(name: string, place: HudLayout.Rect?)
	local target = find(name)
	if target and place then
		target.AnchorPoint = Vector2.zero
		target.Position = UDim2.fromOffset(place.x, place.y)
	end
end

local layoutListeners: { (HudLayout.Layout) -> () } = {}
local noticeLines = 5

local function layout()
	local size = root.AbsoluteSize
	if size.X <= 0 then
		return
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local chatRight, chatBottom = chatCorner(size)
	local practice = screen:FindFirstChild("Practice") :: any
	local info: HudLayout.Screen = {
		width = size.X,
		height = size.Y,
		touch = touch,
		chatRight = chatRight,
		chatBottom = chatBottom,
		slots = math.min(#State.slots(), MAX_SLOTS) + 1,
		practice = if practice and practice.Visible then if practice.Panel.Visible then "open" else "closed" else nil,
	}
	local alarm, bedColor = screen:FindFirstChild("AlarmBanner") :: any, screen:FindFirstChild("BedColorButton") :: any
	local placed = if kitPanel.Visible
		then HudLayout.lobbyScreen(info, teamRow.Visible)
		else HudLayout.play(info, alarm and alarm.Visible, bedColor and bedColor.Visible)
	local rects = placed.rects

	local top = placed.top
	topBlock.Position = UDim2.fromOffset(top.left, top.top)
	topBlock.Size = UDim2.fromOffset(top.width, top.height)
	chipGrid.CellSize = UDim2.fromOffset(top.chipWidth, 28)
	local area = rects.notices
	notices.Size = UDim2.fromOffset(area.w, area.h)
	notices.Position = UDim2.fromOffset(area.x + area.w // 2, area.y)
	noticeLines = math.clamp(area.h // 22, 1, 5)

	move("Mute", rects.sound)
	move("BedColorButton", rects.bedColor)
	if rects.kit then
		move(kitPanel.Name, rects.kit)
	else
		local bar = placed.bar
		grid.CellSize = UDim2.fromOffset(bar.size, bar.size)
		grid.CellPadding = UDim2.fromOffset(bar.gap, bar.gap)
		grid.FillDirectionMaxCells = bar.columns
		hotbar.Size = UDim2.fromOffset(bar.width, bar.height)
		local width = rects.bottom.w
		resources.Size = UDim2.fromOffset(width, 20)
		vitals.Size = UDim2.fromOffset(math.min(width, 320), 20)
		bottom.Size = UDim2.fromOffset(width, rects.bottom.h)
		bottom.Position = UDim2.new(0.5, 0, 1, -bar.bottom)
		move("GiveRed", rects.giveRed)
		move("SpeedTimer", rects.speed)
		if rects.alarm then
			move("AlarmBanner", rects.alarm)
			alarm.Size = UDim2.fromOffset(rects.alarm.w, rects.alarm.h)
		end
		local menu = rects.practice
		if practice and menu then
			-- Anchored by its top right corner, which is also what UIScale shrinks towards.
			practice.Position = UDim2.fromOffset(menu.x + menu.w, menu.y)
			local scale = practice:FindFirstChildOfClass("UIScale") or make("UIScale", {}, practice)
			scale.Scale = placed.practiceScale
		end
	end
	for name, place in HudLayout.ghost(info) do
		move(if name == "ghostPowers" then "GhostButtons" else (name:gsub("^g", "G")), place)
	end
	for _, listener in layoutListeners do
		listener(placed)
	end
end

local pending = false
local function layoutSoon()
	if not pending then
		pending = true
		task.defer(function()
			pending = false
			layout()
		end)
	end
end

-- For features with their own panels to arrange.
function Interface.onLayout(listener: (HudLayout.Layout) -> ())
	table.insert(layoutListeners, listener)
	layoutSoon()
end

-- Panels whose coming and going changes where other things fit.
local function watch(added: Instance)
	if added.Name == "Practice" or added.Name == "AlarmBanner" or added.Name == "BedColorButton" then
		local panel = added:FindFirstChild("Panel")
		for _, target in { added, panel } do
			(target :: GuiObject):GetPropertyChangedSignal("Visible"):Connect(layoutSoon)
		end
	end
	layoutSoon()
end

-- Things that change between messages from the server. Runs every frame.
local function refreshLive()
	local match, me = State.match, State.me()
	local waiting = match ~= nil and match.phase == "Playing" and me ~= nil and me.status == "respawning"
	respawnText.Visible = waiting
	if waiting then
		respawnText.Text = `Respawning in {respawnSeconds()}`
		status.Text = respawnText.Text
	end

	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local tier = State.inventory.armor
		local fraction = math.clamp(humanoid.Health / math.max(1, humanoid.MaxHealth), 0, 1)
		healthFill.Size = UDim2.fromScale(fraction, 1)
		healthFill.BackgroundColor3 = Color3.fromHex(if fraction > 0.35 then "15803D" else "B91C1C")
		vitalsText.Text = `HP {math.ceil(humanoid.Health)}/{math.ceil(humanoid.MaxHealth)}  |  `
			.. `{Config.Combat.ArmorNames[tier]} armor {math.round(Config.Combat.ArmorReduction[tier] * 100)}%`
	end

	-- The touch button acts at the middle of the screen, so touch needs the crosshair for everything.
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local aiming = (touch or AIMED[State.selected] == true) and State.canAct() and not State.shopOpen
	crosshair.Visible = aiming
	if aiming then
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			local point = UserInputService:GetMouseLocation()
			crosshair.Position = UDim2.fromOffset(point.X, point.Y)
		else
			crosshair.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
end

function Interface.refresh()
	local inventory, match = State.inventory, State.match
	if match ~= lastMatch then
		lastMatch, snapshotAt = match, os.clock()
	end
	status.Text = statusText()

	local playing = match ~= nil and match.phase == "Playing"
	local me = State.me()
	teamRow.Visible = playing
	if match then
		for _, team in match.teams do
			local mine = if me and me.team == team.id then " (you)" else ""
			local state = if team.bed then "bed up" elseif team.alive > 0 then `{team.alive} left` else "out"
			teamChips[team.id].Text = `{team.id}{mine}\n{state}`
		end
	end

	local acting = State.canAct()
	bottom.Visible = acting
	kitPanel.Visible = not (playing and me)
	-- Nobody else is in a practice match, and the list would sit on the practice menu.
	local practising = playing and me ~= nil and match ~= nil and match.practice
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, not practising)
	if State.shopOpen and not acting then
		Interface.setShopOpen(false)
	end

	local held = inventory.resources
	local parts = {}
	for _, id in Config.ResourceOrder do
		local info = (Config.Resources :: any)[id]
		table.insert(parts, `<font color="#{info.Color}">{info.Name} {held[id]}</font>`)
	end
	resources.Text = table.concat(parts, "   ")
	local slots = State.slots()
	for i, entry in slotButtons do
		local slot = slots[i]
		entry.button.Visible = slot ~= nil
		if slot then
			entry.name.Text, entry.count.Text = slotText(slot)
			entry.button.BackgroundColor3 = if slot == State.selected then ACTIVE else BUTTON
		end
	end
	layout()
	refreshLive()
	for id, kitButton in kitButtons do
		kitButton.BackgroundColor3 = if id == State.kit then ACTIVE else BUTTON
	end

	shop.refresh()
end

function Interface.refreshAbility()
	refreshLive()
	local remaining = State.abilityReadyAt - os.clock()
	local name = Kits.ById[State.kit].Ability
	ability.Text = if remaining > 0 then `{name}\n{math.ceil(remaining)}s` else `Q\n{name}`
	ability.BackgroundColor3 = if remaining > 0 then BUTTON else Color3.fromHex("7C3AED")
end

function Interface.notice(message: string, color: string?)
	noticeOrder += 1
	local line = text(notices, {
		Size = UDim2.new(1, 0, 0, 22),
		Text = message,
		TextColor3 = if color then Color3.fromHex(color) else WHITE,
		LayoutOrder = noticeOrder,
	})
	TextOutline(line)
	task.delay(5, function()
		line:Destroy()
	end)
	local lines: { TextLabel } = {}
	for _, child in notices:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(lines, child)
		end
	end
	table.sort(lines, function(a: TextLabel, b: TextLabel)
		return a.LayoutOrder < b.LayoutOrder
	end)
	-- Fewer fit on a crowded screen.
	for i = 1, #lines - noticeLines do
		lines[i]:Destroy()
	end
end

local hitText = text(screen, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.42),
	Size = UDim2.fromOffset(80, 30),
	TextColor3 = Color3.fromHex("FCA5A5"),
	TextSize = 22,
	Text = "",
})
TextOutline(hitText, 2)
local hitCount = 0
function Interface.showHit(damage: number)
	hitCount += 1
	local id = hitCount
	hitText.Text = `-{math.round(damage)}`
	task.delay(0.5, function()
		if hitCount == id then
			hitText.Text = ""
		end
	end)
end

-- Roblox's chat is pale text on a faint window, which is lost against snow and sky.
local function darkenChat(chat: ChatWindowConfiguration)
	chat.BackgroundColor3 = PANEL
	chat.BackgroundTransparency = 0.3
	chat.TextStrokeColor3 = Color3.new(0, 0, 0)
	chat.TextStrokeTransparency = 0
end

function Interface.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	screen.Parent, aimScreen.Parent = playerGui, playerGui
	screen.ChildAdded:Connect(watch)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layout)
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chat then
		darkenChat(chat)
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Enabled" } do
			chat:GetPropertyChangedSignal(property):Connect(layout)
		end
	end
	local input = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if input then
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Enabled" } do
			input:GetPropertyChangedSignal(property):Connect(layout)
		end
	end
	Interface.refresh()
end

return Interface
