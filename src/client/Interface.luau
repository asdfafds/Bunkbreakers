--!strict
-- The whole on-screen interface, built in code: scoreboard, hotbar, ability button, kit picker, shop and notices.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local HudLayout = require(Shared.Rules.HudLayout)
local Kits = require(Shared.Kits)
local Net = require(Shared.Net)
local Shop = require(Shared.Rules.Shop)
local Controls = require(script.Parent.Controls)
local State = require(script.Parent.State)

local Interface = {} :: any

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local MUTED = Color3.fromHex("9CA3AF")
local WHITE = Color3.new(1, 1, 1)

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

local screen = make("ScreenGui", { Name = "BedWarsPlus", ResetOnSpawn = false }, nil)
-- Features may add their own panels here, and reuse these helpers.
Interface.screen, Interface.make, Interface.text, Interface.button = screen, make, text, button

-- Top: status line and one chip per team. layout() places it clear of the chat window.
local root = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, screen)
local topBlock = make("Frame", { BackgroundTransparency = 1 }, root)
local status = text(topBlock, {
	Size = UDim2.new(1, 0, 0, 26),
	TextScaled = true,
	TextStrokeTransparency = 0.5,
})
make("UITextSizeConstraint", { MaxTextSize = 20 }, status)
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
	TextStrokeTransparency = 0.5,
})
make("UITextSizeConstraint", { MaxTextSize = 16 }, resources)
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
	TextStrokeTransparency = 0.3,
	Visible = false,
})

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
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.15,
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 12, 0.5, 0),
	Size = UDim2.fromOffset(210, 236),
}, screen)
round(kitPanel, 10)
text(kitPanel, { Size = UDim2.new(1, 0, 0, 32), Text = "Choose your kit" })
local kitButtons: { [string]: TextButton } = {}
for i, id in Kits.Order do
	local kit = Kits.ById[id]
	kitButtons[id] = button(kitPanel, {
		Size = UDim2.new(1, -16, 0, 60),
		Position = UDim2.fromOffset(8, 34 + (i - 1) * 66),
		Text = `{kit.Name}\n{kit.Description}`,
		TextSize = 12,
	}, function()
		Net.SelectKit:FireServer(id)
	end)
end

-- Shop
local shop = make("Frame", {
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.05,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.48),
	Size = UDim2.fromOffset(480, 300),
	Visible = false,
}, screen)
round(shop, 12)
make("UISizeConstraint", { MaxSize = Vector2.new(480, 300) }, shop)
text(shop, { Size = UDim2.new(1, 0, 0, 36), Text = "Shop", TextSize = 20 })
local list = make("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(10, 40),
	Size = UDim2.new(1, -20, 1, -50),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ScrollBarThickness = 6,
}, shop)
make("UIGridLayout", {
	CellSize = UDim2.fromOffset(144, 60),
	CellPadding = UDim2.fromOffset(6, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, list)
local shopButtons: { [string]: TextButton } = {}
for i, item in Shop.Items do
	shopButtons[item.Id] = button(list, { LayoutOrder = i }, function()
		Net.Buy:FireServer(item.Id)
	end)
end

function Interface.setShopOpen(open: boolean)
	State.shopOpen = open and State.canAct()
	shop.Visible = State.shopOpen
end
button(shop, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -6, 0, 4),
	Size = UDim2.fromOffset(56, 30),
	Text = "Close",
}, function()
	Interface.setShopOpen(false)
end)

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

local function chatCorner(): (number, number)
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if not chat or not chat.Enabled or chat.AbsoluteSize.X <= 0 then
		return 0, 0
	end
	local corner = chat.AbsolutePosition + chat.AbsoluteSize - root.AbsolutePosition
	return corner.X, corner.Y
end

local function layout()
	local size = root.AbsoluteSize
	if size.X <= 0 then
		return
	end
	local chatRight, chatBottom = chatCorner()
	local top = HudLayout.top(size.X, chatRight, chatBottom)
	topBlock.Position = UDim2.fromOffset(top.left, top.top)
	topBlock.Size = UDim2.fromOffset(top.width, top.height)
	chipGrid.CellSize = UDim2.fromOffset(top.chipWidth, 28)
	-- Notices stay in the same column as the status, under the chips.
	notices.Size = UDim2.fromOffset(math.min(460, top.width), 110)
	notices.Position = UDim2.fromOffset(top.left + top.width // 2, top.top + top.height + 4)

	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local bar = HudLayout.hotbar(math.min(#State.slots(), MAX_SLOTS) + 1, size.X, size.Y, touch)
	grid.CellSize = UDim2.fromOffset(bar.size, bar.size)
	grid.CellPadding = UDim2.fromOffset(bar.gap, bar.gap)
	grid.FillDirectionMaxCells = bar.columns
	hotbar.Size = UDim2.fromOffset(bar.width, bar.height)
	-- The text above keeps its room even when only a few slots are showing.
	local width = math.max(bar.width, math.min(340, size.X - 16))
	resources.Size = UDim2.fromOffset(width, 20)
	vitals.Size = UDim2.fromOffset(math.min(width, 320), 20)
	bottom.Size = UDim2.fromOffset(width, 46 + bar.height)
	bottom.Position = UDim2.new(0.5, 0, 1, -bar.bottom)

	-- The kit picker moves down if the chat would cover it.
	local half = kitPanel.Size.Y.Offset / 2
	local y = size.Y / 2
	if chatRight > 12 then
		y = math.max(y, math.min(chatBottom + 8 + half, size.Y - half - 4))
	end
	kitPanel.Position = UDim2.fromOffset(12, y)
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

	local aiming = AIMED[State.selected] == true and State.canAct() and not State.shopOpen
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

	local team = State.myTeam()
	for _, item in Shop.Items do
		local price = Shop.price(item, if team then team.upgrades else Shop.newUpgrades())
		local owned = Shop.isOwned(item, inventory)
		local itemButton = shopButtons[item.Id]
		local detail = if owned
			then "Owned"
			elseif price then `{price} {(Config.Resources :: any)[item.Currency].Name}`
			else "Maxed out"
		itemButton.Text = `{item.Name}\n{detail}`
		local affordable = not owned and price ~= nil and held[item.Currency] >= price
		itemButton.TextColor3 = if affordable then WHITE else MUTED
	end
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
		TextStrokeTransparency = 0.5,
		LayoutOrder = noticeOrder,
	})
	task.delay(5, function()
		line:Destroy()
	end)
	local lines: { TextLabel } = {}
	for _, child in notices:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(lines, child)
		end
	end
	if #lines > 5 then
		table.sort(lines, function(a: TextLabel, b: TextLabel)
			return a.LayoutOrder < b.LayoutOrder
		end)
		lines[1]:Destroy()
	end
end

local hitText = text(screen, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.42),
	Size = UDim2.fromOffset(80, 30),
	TextColor3 = Color3.fromHex("FCA5A5"),
	TextStrokeTransparency = 0.3,
	TextSize = 22,
	Text = "",
})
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

function Interface.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	screen.Parent, aimScreen.Parent = playerGui, playerGui
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layout)
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chat then
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Enabled" } do
			chat:GetPropertyChangedSignal(property):Connect(layout)
		end
	end
	Interface.refresh()
end

return Interface
