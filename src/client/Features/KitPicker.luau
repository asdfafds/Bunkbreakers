--!strict
-- The lobby's kit list: what each kit does, what it costs, and your stars. A locked kit takes a second press
-- to unlock, so stars are never spent by a stray tap. Interface and HudLayout place the "KitPanel".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kits = require(Shared.Kits)
local Net = require(Shared.Net)
local Rewards = require(Shared.Rules.Rewards)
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

type Row = { button: TextButton, status: TextLabel }

local rows: { [string]: Row } = {}
local confirming: string? = nil
local asked = 0

local KitPicker = {}

function KitPicker.start()
	local make, text, button = Interface.make, Interface.text, Interface.button
	local panel = make("Frame", {
		Name = "KitPanel",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.fromOffset(210, 236),
		Visible = false,
	}, nil)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	text(panel, {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 0, 30),
		Text = "Kits",
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local stars = text(panel, {
		Name = "Stars",
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 0, 30),
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local list = make("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, 32),
		Size = UDim2.new(1, -8, 1, -38),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		Selectable = false, -- a gamepad goes straight to the kits, and the list follows
	}, panel)
	make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, list)
	-- Room for the gamepad's selection outline.
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 2),
		PaddingRight = UDim.new(0, 9),
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 2),
	}, list)

	local refresh: () -> ()

	local function press(id: string)
		local kit, data = Kits.ById[id], State.profile
		if Rewards.owns(data, id) then
			confirming = nil
			Net.SelectKit:FireServer(id)
		elseif not data then
			Interface.notice("Your progress is still loading", "FCA5A5")
		elseif data.stars < kit.Price then
			confirming = nil
			Interface.notice(
				`{kit.Name} needs {kit.Price - data.stars} more stars. Play matches to earn them.`,
				"FCA5A5"
			)
		elseif confirming == id then
			confirming = nil
			Net.UnlockKit:FireServer(id)
		else
			confirming = id
			asked += 1
			local this = asked
			task.delay(CONFIRM_SECONDS, function()
				if asked == this and confirming == id then
					confirming = nil
					refresh()
				end
			end)
		end
		refresh()
	end

	for i, id in Kits.Order do
		local kit = Kits.ById[id]
		local row = button(list, {
			Name = id,
			LayoutOrder = i,
			Text = "",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, function()
			press(id)
		end)
		make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }, row)
		make("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			PaddingTop = UDim.new(0, 5),
			PaddingBottom = UDim.new(0, 6),
		}, row)
		local function line(order: number, content: string, size: number, color: Color3): TextLabel
			return text(row, {
				LayoutOrder = order,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Text = content,
				TextSize = size,
				TextColor3 = color,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
		line(1, kit.Name, 15, WHITE)
		line(2, `Ability: {kit.Ability}`, 11, MUTED)
		local description = line(3, kit.Description, 11, WHITE)
		description.Font = Enum.Font.Gotham
		rows[id] = { button = row, status = line(4, "", 12, GOLD) }
	end

	function refresh()
		local data = State.profile
		stars.Text = if data then `★ {data.stars}` else "★ ..."
		for id, row in rows do
			local kit = Kits.ById[id]
			local owned = Rewards.owns(data, id)
			local chosen = id == State.kit
			local status, color = "", BUTTON
			if chosen then
				status, color = "✓ Chosen", ACTIVE
			elseif owned then
				status = if kit.Price <= 0 then "Free. Press to choose" else "Yours. Press to choose"
			elseif confirming == id then
				status, color = `Press again to spend ★ {kit.Price}`, CONFIRM
			elseif data and data.stars >= kit.Price then
				status = `Locked. Unlock for ★ {kit.Price}`
			else
				status = `Locked. ★ {kit.Price}`
			end
			row.status.Text = status
			row.status.TextColor3 = if chosen then WHITE else GOLD
			row.button.BackgroundColor3 = color
		end
	end

	panel.Parent = Interface.screen
	workspace:GetAttributeChangedSignal("Ranked"):Connect(Interface.refresh)
	Interface.onLayout(function()
		-- Not over the winners while they celebrate, just after a match.
		local ended = State.match ~= nil and State.match.phase == "Ended"
		panel.Visible = Interface.inLobby() and not ended and workspace:GetAttribute("Ranked") ~= true
		if not panel.Visible then
			confirming = nil
		end
		refresh()
	end)
end

return KitPicker
