--!strict
-- The whole on-screen interface, built in code: scoreboard, hotbar, ability button, kit picker, shop and notices.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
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

-- Top: status line and one chip per team
local status = text(screen, {
	Size = UDim2.new(1, 0, 0, 26),
	Position = UDim2.fromOffset(0, 6),
	TextSize = 20,
	TextStrokeTransparency = 0.5,
})
local teamRow = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.fromOffset(0, 36),
}, screen)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, teamRow)
local teamChips: { [string]: TextLabel } = {}
for i, team in Config.Teams do
	local chip = text(teamRow, {
		Size = UDim2.fromOffset(112, 28),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = PANEL,
		TextColor3 = Color3.fromHex(team.Color),
		TextSize = 13,
		LayoutOrder = i,
	})
	round(chip, 8)
	teamChips[team.Id] = chip
end

-- Notices, newest at the bottom
local notices = make("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(460, 110),
	Position = UDim2.new(0.5, 0, 0, 74),
}, screen)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, notices)
local noticeOrder = 0

-- Bottom: resources, then the hotbar
local bottom = make("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.fromOffset(410, 96),
	Position = UDim2.new(0.5, 0, 1, -10),
}, screen)
local resources = text(bottom, { Size = UDim2.new(1, 0, 0, 24), RichText = true, TextStrokeTransparency = 0.5 })
local hotbar = make("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 62),
	Position = UDim2.fromOffset(0, 30),
}, bottom)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, hotbar)
local MAX_SLOTS = 16
local slotButtons: { TextButton } = {}
for i = 1, MAX_SLOTS do
	slotButtons[i] = button(
		hotbar,
		{ Size = UDim2.fromOffset(62, 62), LayoutOrder = i, TextSize = 12, Visible = false },
		function()
			Controls.select(i)
		end
	)
end
local ability = button(hotbar, { Size = UDim2.fromOffset(74, 62), LayoutOrder = 99, TextSize = 12 }, Controls.ability)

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
		return "Respawning..."
	elseif me.status == "out" then
		return "You're out. Next match soon."
	elseif match.timer < Config.Match.BedsCollapseAt then
		return `Beds collapse in {clock(Config.Match.BedsCollapseAt - match.timer)}`
	end
	return `Match ends in {clock(Config.Match.HardEndAt - match.timer)}`
end

local OWNED_NAMES =
	{ hammer = "Hammer", bow = "Bow", crossbow = "Crossbow", redBow = "Red Diamond Bow", tools = "Tools" }

local function slotText(slot: string): string
	local inventory = State.inventory
	if slot == "sword" then
		return Config.Combat.SwordNames[inventory.sword]
	elseif State.isBlock(slot) then
		return `{(Config.Blocks :: any)[slot].Name}\n{inventory.blocks[slot]}`
	elseif inventory.items[slot] then
		return `{(Config.Items :: any)[slot].Name}\n{inventory.items[slot]}`
	elseif (Config.Bows :: any)[slot] then
		return `{(OWNED_NAMES :: any)[slot]}\n{inventory.items.arrows}`
	end
	return (OWNED_NAMES :: any)[slot]
end

function Interface.refresh()
	local inventory, match = State.inventory, State.match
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
	for i, slotButton in slotButtons do
		local slot = slots[i]
		slotButton.Visible = slot ~= nil
		if slot then
			slotButton.Text = `{i}\n{slotText(slot)}`
			slotButton.BackgroundColor3 = if slot == State.selected then ACTIVE else BUTTON
		end
	end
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
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Interface.refresh()
end

return Interface
