--!strict
-- The lobby's wardrobe: a "Wardrobe" button, and a window with a tab per slot to buy and wear cosmetics.
-- As in the kit picker, an unowned item takes a second press, so a stray tap never spends stars.
-- The window has a layer of its own over the lobby panels. HudLayout places it and the button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Cosmetics)
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.WardrobeView)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local CONFIRM = Color3.fromHex("92400E")
local WHITE = Color3.new(1, 1, 1)
local MUTED = Color3.fromHex("CBD5E1")
local GOLD = Color3.fromHex("FBBF24")
local CONFIRM_SECONDS = 5

type Row = { item: any, button: TextButton, status: TextLabel }

local Wardrobe = {}

function Wardrobe.start()
	local make, text, button = Interface.make, Interface.text, Interface.button
	local slot = Cosmetics.Slots[1]
	local rows: { Row } = {}
	local confirming: string? = nil
	local asked = 0
	local playing = false

	local opener = button(nil, {
		Name = "WardrobeButton",
		Text = "Wardrobe",
		TextSize = 16,
		Size = UDim2.fromOffset(112, 40),
		Visible = false,
	}, function() end)

	-- Like the shop, a layer of its own, so it is over the other panels.
	local layer = make("ScreenGui", {
		Name = "BunkbreakersWardrobe",
		ResetOnSpawn = false,
		DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	}, nil)
	-- Dims the lobby and swallows presses meant for it.
	make("TextButton", {
		Name = "Shade",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Size = UDim2.fromScale(1, 1),
	}, layer)
	-- The same area as the main interface, which HudLayout's numbers are relative to.
	local panel = make("Frame", {
		Name = "Wardrobe",
		BackgroundColor3 = PANEL,
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 2,
	}, layer)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)

	local function header(properties: { [string]: any }): TextLabel
		properties.Position = UDim2.fromOffset(12, 4)
		properties.Size = UDim2.new(1, -72, 0, 36)
		return text(panel, properties)
	end
	header({ Text = "Wardrobe", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left })
	local stars = header({ Name = "Stars", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Right })

	local refresh: () -> ()
	local function setOpen(open: boolean)
		layer.Enabled = open
		confirming = nil
		refresh()
	end

	button(panel, {
		Name = "Close",
		Text = "X",
		TextSize = 16,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 4),
		Size = UDim2.fromOffset(44, 36),
	}, function()
		setOpen(false)
	end)

	local tabRow = make("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 44),
		Size = UDim2.new(1, -12, 0, 36),
	}, panel)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, tabRow)

	local message = text(panel, {
		Name = "Message",
		Position = UDim2.fromOffset(8, 82),
		Size = UDim2.new(1, -16, 0, 30),
		TextSize = 12,
		TextColor3 = Color3.fromHex("FCA5A5"),
		TextWrapped = true,
		Text = "",
	})
	local list = make("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, 114),
		Size = UDim2.new(1, -8, 1, -120),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		Selectable = false,
	}, panel)
	make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, list)
	-- Room for the gamepad's selection outline.
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 2),
		PaddingRight = UDim.new(0, 9),
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 2),
	}, list)
	local empty = text(panel, {
		Name = "Empty",
		Position = UDim2.fromOffset(12, 130),
		Size = UDim2.new(1, -24, 0, 40),
		TextSize = 14,
		TextColor3 = MUTED,
		TextWrapped = true,
	})

	local function press(item: any)
		local result = Rules.press(State.profile, slot.Id, item, confirming)
		confirming, message.Text = nil, ""
		if result.kind == "wear" then
			Net.WearCosmetic:FireServer(slot.Id, result.id)
		elseif result.kind == "buy" then
			Net.BuyCosmetic:FireServer(result.id)
		elseif result.kind == "notice" then
			message.Text = result.text :: string
		else
			confirming = item.Id
			asked += 1
			local this = asked
			task.delay(CONFIRM_SECONDS, function()
				if asked == this and confirming == item.Id then
					confirming = nil
					refresh()
				end
			end)
		end
		refresh()
	end

	local function addRow(order: number, item: any)
		local row = button(list, {
			Name = item.Id,
			LayoutOrder = order,
			Text = "",
			Size = UDim2.new(1, 0, 0, 60),
		}, function()
			press(item)
		end)
		local tile = make("Frame", {
			Name = "Tile",
			BackgroundColor3 = Color3.fromHex(item.Color),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(8, 12),
			Size = UDim2.fromOffset(36, 36),
		}, row)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, tile)
		make("UIStroke", { Color = WHITE, Transparency = 0.6 }, tile)
		local function line(y: number, height: number, content: string, size: number, color: Color3): TextLabel
			return text(row, {
				Position = UDim2.fromOffset(52, y),
				Size = UDim2.new(1, -144, 0, height),
				Text = content,
				TextSize = size,
				TextColor3 = color,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
		line(5, 18, item.Name, 14, WHITE)
		line(24, 32, item.Description, 11, MUTED).Font = Enum.Font.Gotham
		local status = text(row, {
			Name = "Status",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 4),
			Size = UDim2.new(0, 80, 1, -8),
			TextSize = 13,
			TextWrapped = true,
		})
		table.insert(rows, { item = item, button = row, status = status })
	end

	local tabs: { [string]: TextButton } = {}
	local function show(chosen: typeof(slot))
		slot, confirming, message.Text = chosen, nil, ""
		for _, row in rows do
			row.button:Destroy()
		end
		table.clear(rows)
		for i, item in slot.Items do
			addRow(i, item)
		end
		list.CanvasPosition = Vector2.zero
		refresh()
	end
	for i, entry in Cosmetics.Slots do
		local tab = button(tabRow, {
			Name = entry.Id,
			LayoutOrder = i,
			Text = entry.Name,
			TextScaled = true,
			Size = UDim2.new(1 / #Cosmetics.Slots, -4, 1, 0),
		}, function()
			show(entry)
		end)
		make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 8 }, tab)
		make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, tab)
		tabs[entry.Id] = tab
	end

	function refresh()
		local data = State.profile
		stars.Text = if data then `★ {data.stars}` else "★ ..."
		for id, tab in tabs do
			tab.BackgroundColor3 = if id == slot.Id then ACTIVE else BUTTON
			tab:SetAttribute("MenuDefault", id == slot.Id)
		end
		list.Visible = data ~= nil
		empty.Visible = data == nil or #rows == 0
		empty.Text = if data then "Nothing here yet" else "Loading your progress..."
		if not data then
			return
		end
		for _, row in rows do
			local state = Rules.state(data, slot.Id, row.item, confirming)
			local status, color = `★ {row.item.Price}`, BUTTON
			if state == "wearing" then
				status, color = "✓ Wearing", ACTIVE
			elseif state == "owned" then
				status = "Owned"
			elseif state == "confirm" then
				status, color = `Press again: ★ {row.item.Price}`, CONFIRM
			end
			row.status.Text = status
			row.status.TextColor3 = if state == "wearing" or state == "owned"
				then WHITE
				elseif state == "short" then MUTED
				else GOLD
			row.button.BackgroundColor3 = color
		end
	end

	opener.Activated:Connect(function()
		message.Text = ""
		setOpen(true)
	end)
	UserInputService.InputBegan:Connect(function(input)
		if layer.Enabled and input.KeyCode == Enum.KeyCode.ButtonB then
			setOpen(false)
		end
	end)

	show(slot)
	opener.Parent = Interface.screen
	layer.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	Interface.onLayout(function(placed)
		local at, window = placed.rects.wardrobe, placed.window
		local lobby = Interface.inLobby()
		opener.Visible = lobby and at ~= nil
		if at then
			opener.Position = UDim2.fromOffset(at.x, at.y)
		end
		if window then
			panel.Position = UDim2.fromOffset(window.x, window.y)
			panel.Size = UDim2.fromOffset(window.w, window.h)
		end
		local started = State.match ~= nil and State.match.phase == "Playing"
		if layer.Enabled and (not lobby or (started and not playing)) then
			setOpen(false)
		elseif layer.Enabled then
			refresh()
		end
		playing = started
	end)
end

return Wardrobe
