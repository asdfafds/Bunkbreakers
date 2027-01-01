--!strict
-- A "Bed colour" button that opens a panel of named swatches showing your pick and your team's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BedColorVote = require(Shared.Rules.BedColorVote)
local BedColors = require(Shared.BedColors)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local LOCK_AFTER = 30 -- the server enforces it; this only hides the button
local WIDTH, HEIGHT = 340, 252

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local MUTED = Color3.fromHex("9CA3AF")
local WHITE = Color3.new(1, 1, 1)
local NEUTRAL = Color3.fromHex("9CA3AF") -- the banner before teams are known

type Server = { pick: string?, team: string?, color: string? }
local server: Server = {}

local make, text, button = Interface.make, Interface.text, Interface.button

local function corner(target: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
end

local function teamColor(team: string?): Color3
	for _, info in Config.Teams do
		if info.Id == team then
			return Color3.fromHex(info.Color)
		end
	end
	return NEUTRAL
end

local function nameOf(colorId: string?): string
	local color = if colorId then BedColors.ById[colorId] else nil
	return if color then color.name else "Team colour"
end

local function canPick(): boolean
	local match = State.match
	return match ~= nil and (match.phase ~= "Playing" or State.me() == nil or match.timer < LOCK_AFTER)
end

local function start()
	local screen = Interface.screen

	-- Under the kit picker, and clear of the hotbar on phones in either orientation.
	local open = button(screen, {
		Name = "BedColorButton",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0, 12, 0.5, 124),
		Size = UDim2.fromOffset(112, 40),
		Text = "      Bed colour",
		TextSize = 13,
		Visible = false,
	}, function() end)
	local openSwatch = make("Frame", {
		Position = UDim2.fromOffset(7, 11),
		Size = UDim2.fromOffset(18, 18),
		BorderSizePixel = 0,
	}, open)
	corner(openSwatch, 5)

	local panel = make("Frame", {
		Name = "BedColorPanel",
		BackgroundColor3 = PANEL,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Visible = false,
		Active = true, -- taps on the panel don't reach the world
		ZIndex = 20,
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
	}, screen)
	corner(panel, 12)
	make("UIStroke", { Color = Color3.fromHex("374151"), Thickness = 2 }, panel)
	local scale = make("UIScale", {}, panel)
	text(panel, { Size = UDim2.new(1, 0, 0, 32), Text = "Your team's bed colour", TextSize = 18 })

	local yours = text(panel, { Position = UDim2.fromOffset(10, 32), Size = UDim2.new(1, -20, 0, 18), TextSize = 13 })
	local teams = text(panel, {
		Position = UDim2.fromOffset(10, 50),
		Size = UDim2.new(1, -20, 0, 18),
		TextSize = 12,
		TextColor3 = MUTED,
	})

	local swatches: { [string]: TextButton } = {}
	for i, color in BedColors.List do
		local column, row = (i - 1) % 3, (i - 1) // 3
		local swatch = button(panel, {
			Name = color.id,
			Position = UDim2.fromOffset(10 + column * 108, 72 + row * 34),
			Size = UDim2.fromOffset(104, 30),
			Text = "      " .. color.name,
			TextSize = 12,
		}, function()
			Net.PickBedColor:FireServer(color.id)
		end)
		local chip = make("Frame", {
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(18, 18),
			BorderSizePixel = 0,
			BackgroundColor3 = Color3.fromHex(color.main),
		}, swatch)
		corner(chip, 5)
		make("UIStroke", { Color = WHITE, Transparency = 0.6 }, chip)
		swatches[color.id] = swatch
	end

	local function refresh()
		local visible = canPick()
		open.Visible = visible
		if not visible and panel.Visible then
			panel.Visible = false
		end
		local shown = server.pick or server.color
		local color = if shown then BedColors.ById[shown] else nil
		openSwatch.BackgroundColor3 = if color then Color3.fromHex(color.main) else teamColor(server.team)
		if not panel.Visible then
			return
		end
		yours.Text = `Your pick: {nameOf(server.pick)}`
		teams.Text = if server.color
			then `{server.team} team's bed: {nameOf(server.color)}`
			else "Your team's most picked colour wins at match start"
		for id, swatch in swatches do
			swatch.BackgroundColor3 = if id == server.pick then ACTIVE else BUTTON
			swatch:SetAttribute("MenuDefault", id == (server.pick or "crimson"))
		end
	end

	local function fit()
		local current = workspace.CurrentCamera
		if current then
			local size = current.ViewportSize
			scale.Scale = math.min(1, (size.X - 16) / WIDTH, (size.Y - 70) / HEIGHT)
		end
	end

	local function setOpen(shown: boolean)
		panel.Visible = shown and canPick()
		fit()
		refresh()
	end

	open.Activated:Connect(function()
		setOpen(not panel.Visible)
	end)
	for i, info in
		{
			{
				label = "Use team colour",
				click = function()
					Net.PickBedColor:FireServer(BedColorVote.Default)
				end,
			},
			{
				label = "Done",
				click = function()
					setOpen(false)
				end,
			},
		}
	do
		button(panel, {
			Name = info.label,
			Position = UDim2.fromOffset(10 + (i - 1) * 162, 212),
			Size = UDim2.fromOffset(158, 32),
			Text = info.label,
		}, info.click)
	end
	-- The screen orders by ZIndex globally, so the contents must be raised above the panel too.
	for _, child in panel:GetDescendants() do
		if child:IsA("GuiObject") then
			child.ZIndex = panel.ZIndex + (if child.Parent == panel then 1 else 2)
		end
	end
	UserInputService.InputBegan:Connect(function(input)
		local code = input.KeyCode
		if panel.Visible and (code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.ButtonY) then
			setOpen(false)
		end
	end)

	Net.BedColor.OnClientEvent:Connect(function(state: Server)
		server = state
		refresh()
	end)
	Net.MatchState.OnClientEvent:Connect(refresh)
	refresh()
end

return { start = start }
