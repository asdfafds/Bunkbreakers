--!strict
-- The shop screen: your money, one tab per category and a scrolling list. It only asks; the server sells.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Shop = require(Shared.Rules.Shop)
local ShopView = require(Shared.Rules.ShopView)
local State = require(script.Parent.State)

-- Interface's helpers, passed in because Interface requires this module.
export type Ui = {
	make: (string, { [string]: any }, Instance?) -> any,
	text: (Instance, { [string]: any }) -> TextLabel,
	button: (Instance, { [string]: any }, () -> ()) -> TextButton,
}
type Row = { button: TextButton, name: TextLabel, detail: TextLabel, price: TextLabel, note: TextLabel }

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local DIMMED = Color3.fromHex("161E2B")
local ACTIVE = Color3.fromHex("2563EB")
local MUTED = Color3.fromHex("9CA3AF")
local GOOD = Color3.fromHex("86EFAC")
local BAD = Color3.fromHex("FCA5A5")
local WHITE = Color3.new(1, 1, 1)

local ShopPanel = {}

local function nearShop(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	for _, base in Map.Bases do
		if (Grid.toWorld(base.shop) - root.Position).Magnitude <= Config.ShopReach then
			return true
		end
	end
	return false
end

function ShopPanel.create(ui: Ui, close: () -> ())
	local make, text, button = ui.make, ui.text, ui.button

	-- A layer of its own, or panels added later (practice, for one) cover the tabs and Close and take the clicks.
	local layer = make("ScreenGui", {
		Name = "BunkbreakersShop",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local panel: Frame = make("Frame", {
		Name = "Shop",
		Active = true, -- so clicks on it don't swing or build behind it
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 1, -16),
		Visible = false,
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
	}, layer)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
	make("UISizeConstraint", { MaxSize = Vector2.new(520, 460) }, panel)

	local title = text(panel, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -90, 0, 36),
		Text = "Shop",
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	button(panel, {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(68, 34),
		Text = "Close",
	}, close)

	local wallet: { [string]: TextLabel } = {}
	local share = 1 / #Config.ResourceOrder
	for i, id in Config.ResourceOrder do
		wallet[id] = text(panel, {
			Name = `Wallet_{id}`,
			Position = UDim2.new((i - 1) * share, 4, 0, 46),
			Size = UDim2.new(share, -8, 0, 20),
			TextColor3 = Color3.fromHex((Config.Resources :: any)[id].Color),
			TextSize = 13,
		})
	end

	local tabRow: Frame = make("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 70),
		Size = UDim2.new(1, -16, 0, 36),
	}, panel)
	local list: ScrollingFrame = make("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 112),
		Size = UDim2.new(1, -16, 1, -140),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		Selectable = false,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	-- The panel hides the notices at the top, so the latest one is repeated here.
	local footer = text(panel, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -4),
		Size = UDim2.new(1, -16, 0, 20),
		Text = "",
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local rows: { [string]: Row } = {}
	local tabs: { [string]: TextButton } = {}
	local category = Shop.Categories[1]

	local function line(parent: Instance, properties: { [string]: any }): TextLabel
		properties.TextTruncate = Enum.TextTruncate.AtEnd
		return text(parent, properties)
	end

	for i, item in Shop.Items do
		local row = button(list, {
			Name = item.Id,
			LayoutOrder = i,
			Size = UDim2.new(1, -10, 0, 58),
			Text = "",
			AutoButtonColor = true,
		}, function()
			Net.Buy:FireServer(item.Id)
		end)
		rows[item.Id] = {
			button = row,
			name = line(row, {
				Position = UDim2.fromOffset(10, 6),
				Size = UDim2.new(1, -124, 0, 18),
				Text = item.Name,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			detail = text(row, {
				Position = UDim2.fromOffset(10, 25),
				Size = UDim2.new(1, -124, 0, 30),
				Font = Enum.Font.Gotham,
				TextColor3 = MUTED,
				TextSize = 12,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
			}),
			price = line(row, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 10),
				Size = UDim2.fromOffset(104, 18),
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Right,
			}),
			note = line(row, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 31),
				Size = UDim2.fromOffset(104, 16),
				TextSize = 11,
				TextXAlignment = Enum.TextXAlignment.Right,
			}),
		}
	end

	local function refresh()
		local inventory = State.inventory
		local team = State.myTeam()
		local upgrades = if team then team.upgrades else Shop.newUpgrades()
		for _, id in Config.ResourceOrder do
			wallet[id].Text = `{(Config.Resources :: any)[id].Name}: {inventory.resources[id]}`
		end
		for name, tab in tabs do
			tab.BackgroundColor3 = if name == category then ACTIVE else BUTTON
			tab:SetAttribute("MenuDefault", name == category)
		end
		for _, item in Shop.Items do
			local row = rows[item.Id]
			row.button.Visible = item.Category == category
			local view = ShopView.of(item, inventory, upgrades)
			local resource = (Config.Resources :: any)[item.Currency]
			local open = view.state == "buy"
			row.button.BackgroundColor3 = if open then BUTTON else DIMMED
			row.name.TextColor3 = if open then WHITE else MUTED
			row.detail.Text = if view.level then `Level {view.level}/{view.maxLevel}. {item.Detail}` else item.Detail
			if view.state == "owned" or view.state == "maxed" then
				row.price.Text = if view.state == "owned" then "Owned" else "Maxed"
				row.price.TextColor3 = GOOD
				row.note.Text = ""
			else
				row.price.Text = `{view.price} {resource.Name}`
				row.price.TextColor3 = Color3.fromHex(resource.Color)
				row.note.Text = if view.state == "poor"
					then `Need {view.short} more`
					elseif view.state == "full" then "Stack is full"
					else "Buy"
				row.note.TextColor3 = if open then GOOD else BAD
			end
		end
	end

	local function choose(name: string)
		category = name
		list.CanvasPosition = Vector2.zero
		refresh()
	end

	local width = 1 / #Shop.Categories
	for i, name in Shop.Categories do
		local tab = button(tabRow, {
			Name = `Tab_{name}`,
			Position = UDim2.fromScale((i - 1) * width, 0),
			Size = UDim2.new(width, -3, 1, 0),
			Text = name,
			TextScaled = true,
			TextWrapped = false,
		}, function()
			choose(name)
		end)
		make("UITextSizeConstraint", { MaxTextSize = 14 }, tab)
		make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, tab)
		tabs[name] = tab
	end

	local noticeCount = 0
	Net.Notice.OnClientEvent:Connect(function(message: string, color: string?)
		noticeCount += 1
		local id = noticeCount
		footer.Text = message
		footer.TextColor3 = if color then Color3.fromHex(color) else WHITE
		task.delay(4, function()
			if noticeCount == id then
				footer.Text = ""
			end
		end)
	end)

	local function usingGamepad(): boolean
		return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	end
	local function showTitle()
		title.Text = if usingGamepad() then "Shop    L1/R1: tabs    Y: close" else "Shop"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showTitle)
	showTitle()

	-- B is the usual way out; Y is there too, since Roblox can keep B for itself.
	UserInputService.InputBegan:Connect(function(input)
		if not panel.Visible then
			return
		end
		local code = input.KeyCode
		local by = if code == Enum.KeyCode.ButtonR1 then 1 elseif code == Enum.KeyCode.ButtonL1 then -1 else 0
		if code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.ButtonY then
			close()
		elseif by ~= 0 then
			local index = table.find(Shop.Categories, category) or 1
			choose(Shop.Categories[(index - 1 + by) % #Shop.Categories + 1])
			GuiService.SelectedObject = tabs[category]
		end
	end)
	RunService.Heartbeat:Connect(function()
		if panel.Visible and not nearShop() then
			close()
		end
	end)

	-- Roblox draws chat above every game panel, where it covers the left-hand tabs.
	local chatWasOn = true
	local function setOpen(open: boolean)
		if panel.Visible == open then
			return
		end
		panel.Visible = open
		if open then
			chatWasOn = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Chat)
		end
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, not open and chatWasOn)
		if open then
			footer.Text = ""
			refresh()
			if usingGamepad() then
				GuiService.SelectedObject = tabs[category]
			end
		elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
	end

	return {
		setOpen = setOpen,
		refresh = function()
			if panel.Visible then
				refresh()
			end
		end,
	}
end

return ShopPanel
