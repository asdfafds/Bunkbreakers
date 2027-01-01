--!strict
-- The practice menu: pick an activity and see your times and score. Only shown during a practice match.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local HudLayout = require(Shared.Rules.HudLayout)
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local WIDTH = 204

local ACTIVITIES = {
	{ id = "bridging", name = "Bridging" },
	{ id = "pvp", name = "PvP" },
	{ id = "beds", name = "Beds" },
	{ id = "free", name = "Free" },
}
local OPTIONS: { [string]: { { id: string, name: string } } } = {
	pvp = { { id = "easy", name = "Easy" }, { id = "normal", name = "Normal" }, { id = "hard", name = "Hard" } },
	beds = { { id = "clay", name = "Clay" }, { id = "lumber", name = "Lumber" }, { id = "brick", name = "Brick" } },
}

local Practice = {}

function Practice.start()
	local make, button, text = Interface.make, Interface.button, Interface.text
	local state: any = nil
	local inPractice = false
	-- A phone has little room, so it starts folded away there.
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local open = not (touch and HudLayout.isSmall(size.X, size.Y))
	local runStarted: number? = nil

	local root = make("Frame", {
		Name = "Practice",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 74),
		Size = UDim2.fromOffset(WIDTH, 210),
		Visible = false,
	}, Interface.screen)
	local panel = make("Frame", {
		Name = "Panel",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.fromOffset(WIDTH, 176),
	}, root)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)

	local refresh: () -> ()
	local toggle = button(
		root,
		{ Name = "Toggle", Position = UDim2.fromOffset(WIDTH - 116, 0), Size = UDim2.fromOffset(116, 30) },
		function()
			open = not open
			refresh()
		end
	)

	local activityButtons: { [string]: TextButton } = {}
	for i, activity in ACTIVITIES do
		activityButtons[activity.id] = button(panel, {
			Name = activity.id,
			Position = UDim2.fromOffset(6 + (i - 1) % 2 * 99, 6 + (i - 1) // 2 * 34),
			Size = UDim2.fromOffset(93, 30),
			Text = activity.name,
		}, function()
			Net.SetPractice:FireServer(activity.id)
		end)
	end

	local optionButtons: { [string]: { [string]: TextButton } } = {}
	for kind, options in OPTIONS do
		optionButtons[kind] = {}
		for i, option in options do
			optionButtons[kind][option.id] = button(panel, {
				Name = option.id,
				Position = UDim2.fromOffset(6 + (i - 1) * 66, 76),
				Size = UDim2.fromOffset(60, 28),
				Text = option.name,
				TextSize = 13,
			}, function()
				Net.SetPractice:FireServer(kind, option.id)
			end)
		end
	end
	-- Choosing bridging again clears the bridge and takes you back to the start.
	local reset = button(panel, {
		Name = "Reset",
		Position = UDim2.fromOffset(6, 76),
		Size = UDim2.fromOffset(192, 28),
		Text = "Reset run",
	}, function()
		Net.SetPractice:FireServer("bridging")
	end)

	local stats = text(panel, {
		Name = "Stats",
		Position = UDim2.fromOffset(6, 108),
		Size = UDim2.fromOffset(192, 64),
		TextSize = 14,
		TextWrapped = true,
	})

	local function seconds(value: number?): string
		return if value then string.format("%.1fs", value) else "-"
	end

	local function statsText(): string
		local kind = state.kind
		local time = if runStarted then os.clock() - runStarted else state.last
		if kind == "bridging" then
			return `Time {seconds(time)}\nBest {seconds(state.best)}\nBlocks used {state.blocks}`
		elseif kind == "pvp" then
			local note = if state.noBots then "\nNo bots available" else ""
			return `Kills {state.kills}   Deaths {state.deaths}{note}`
		elseif kind == "beds" then
			local note = if state.noBots then "\nNo defender available" else ""
			return `Time {seconds(time)}\nBest {seconds(state.best)}{note}`
		end
		return "Explore, build and try the shop."
	end

	function refresh()
		root.Visible = inPractice and state ~= nil
		if not root.Visible then
			if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(root) then
				GuiService.SelectedObject = nil
			end
			return
		end
		panel.Visible = open
		toggle.Text = if open then "Hide practice" else "Practice"
		for id, activityButton in activityButtons do
			activityButton.BackgroundColor3 = if id == state.kind then ACTIVE else BUTTON
		end
		for kind, options in optionButtons do
			for id, optionButton in options do
				optionButton.Visible = kind == state.kind
				optionButton.BackgroundColor3 = if id == state.option then ACTIVE else BUTTON
			end
		end
		reset.Visible = state.kind == "bridging"
		stats.Text = statsText()
	end

	Net.Practice.OnClientEvent:Connect(function(new: any)
		state = new
		runStarted = if new and new.elapsed then os.clock() - new.elapsed else nil
		refresh()
	end)
	Net.MatchState.OnClientEvent:Connect(function(match: any)
		local now = match.phase == "Playing"
			and match.practice == true
			and match.members[tostring(Players.LocalPlayer.UserId)] ~= nil
		if now ~= inPractice then
			inPractice = now
			refresh()
		end
	end)

	-- A running timer only needs redrawing when its tenth of a second changes.
	local shown = ""
	RunService.Heartbeat:Connect(function()
		if runStarted and root.Visible and open then
			local new = statsText()
			if new ~= shown then
				shown = new
				stats.Text = new
			end
		end
	end)

	-- Gamepads have no pointer: d-pad up moves the selection into the menu, and again to leave.
	ContextActionService:BindAction("PracticeMenu", function(_, inputState: Enum.UserInputState, input: InputObject)
		if not root.Visible or inputState ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		if input.KeyCode == Enum.KeyCode.DPadUp then
			-- Only d-pad up enters; inside the menu the d-pad moves between buttons as usual.
			if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(root) then
				return Enum.ContextActionResult.Pass
			end
			open = true
			refresh()
			GuiService.SelectedObject = activityButtons.bridging
		elseif input.KeyCode == Enum.KeyCode.ButtonB and GuiService.SelectedObject then
			GuiService.SelectedObject = nil
		else
			return Enum.ContextActionResult.Pass
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.DPadUp, Enum.KeyCode.ButtonB)
end

return Practice
