--!strict
-- Vote for the next mode, in a panel beside the kit picker. Also names the mode as each match starts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local LEADING = Color3.fromHex("FBBF24")

local function start()
	local make, text, button = Interface.make, Interface.text, Interface.button

	-- The kit picker fills x 12 to 222; this ends at 367, so both fit across a 375 wide phone.
	local panel = make("Frame", {
		Name = "ModeVote",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 230, 0.5, 0),
		Size = UDim2.fromOffset(137, 236),
		Visible = false,
	}, Interface.screen)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	text(panel, { Size = UDim2.new(1, 0, 0, 26), Text = "Vote a mode", TextSize = 15 })
	local leadingLabel =
		text(panel, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 26), TextSize = 12 })
	leadingLabel.TextColor3 = LEADING

	local buttons: { [string]: TextButton } = {}
	local strokes: { [string]: UIStroke } = {}
	for i, mode in Config.Modes do
		local id = mode.Id
		buttons[id] = button(panel, {
			Name = id,
			Size = UDim2.new(1, -12, 0, 34),
			Position = UDim2.fromOffset(6, 48 + (i - 1) * 37),
			TextSize = 12,
		}, function()
			Net.VoteMode:FireServer(id)
		end)
		strokes[id] = make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = LEADING,
			Thickness = 2,
			Enabled = false,
		}, buttons[id])
	end

	local function show(counts: { [string]: number }, leading: string, mine: string?)
		for _, mode in Config.Modes do
			local id = mode.Id
			local count = counts[id] or 0
			local sizes = string.rep(`{mode.TeamSize}v`, #Config.Teams):sub(1, -2)
			local tally = `{count} {if count == 1 then "vote" else "votes"}`
			buttons[id].Text = `{mode.Name} {sizes}\n{tally}{if id == mine then " - yours" else ""}`
			buttons[id].BackgroundColor3 = if id == mine then ACTIVE else BUTTON
			strokes[id].Enabled = id == leading
			if id == leading then
				leadingLabel.Text = `Leading: {mode.Name}`
			end
		end
	end
	show({}, Config.DefaultMode, nil)
	Net.Votes.OnClientEvent:Connect(show)

	local lastPhase: string? = nil
	Net.MatchState.OnClientEvent:Connect(function(match)
		panel.Visible = match.phase == "Waiting" or match.phase == "Countdown"
		-- Not for someone who joins in the middle of a match.
		if match.phase == "Playing" and lastPhase and lastPhase ~= "Playing" then
			for _, mode in Config.Modes do
				if mode.Id == match.mode then
					Interface.notice(`{mode.Name}: teams of {mode.TeamSize}`, "FBBF24")
				end
			end
		end
		lastPhase = match.phase
	end)
end

return { start = start }
