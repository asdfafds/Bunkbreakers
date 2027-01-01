--!strict
-- The lobby card beside the kit picker, and its mode vote. The map vote (Features/MapVote) fills the other
-- column; on a narrow screen two tabs switch between them. Also names the mode as each match starts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local HudLayout = require(Shared.Rules.HudLayout)
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)

local PANEL = Color3.fromHex("111827")
local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local LEADING = Color3.fromHex("FBBF24")

export type Column = { frame: Frame, leading: TextLabel }

local ModeVote = {}

local columns: { [string]: Column }? = nil

-- Built on first use, because features start in no particular order.
function ModeVote.column(name: "mode" | "map"): Column
	if columns then
		return columns[name]
	end
	local make, text, button = Interface.make, Interface.text, Interface.button
	local screen = Interface.screen
	local card = make("Frame", {
		Name = "LobbyVotes",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0, 0.5),
		Visible = false,
	}, screen)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, card)

	local built: { [string]: Column } = {}
	local titles: { [string]: TextLabel } = {}
	local tabs: { [string]: TextButton } = {}
	local shown, wide = "mode", false

	local function showTabs()
		for key, column in built do
			column.frame.Visible = wide or key == shown
			titles[key].Visible = wide
			tabs[key].Visible = not wide
			tabs[key].BackgroundColor3 = if key == shown then ACTIVE else BUTTON
		end
	end

	for i, info in { { key = "mode", tab = "Mode" }, { key = "map", tab = "Map" } } do
		local frame = make("Frame", { Name = info.tab, BackgroundTransparency = 1 }, card)
		titles[info.key] = text(frame, { Size = UDim2.new(1, 0, 0, 26), Text = `Vote a {info.key}`, TextSize = 15 })
		local leading = text(frame, {
			Position = UDim2.fromOffset(4, 26),
			Size = UDim2.new(1, -8, 0, 18),
			TextSize = 12,
			TextColor3 = LEADING,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		tabs[info.key] = button(card, {
			Name = info.tab .. "Tab",
			Position = UDim2.new((i - 1) / 2, if i == 1 then 6 else 2, 0, 3),
			Size = UDim2.new(0.5, -8, 0, 23),
			Text = info.tab,
			TextSize = 13,
		}, function()
			shown = info.key
			showTabs()
		end)
		built[info.key] = { frame = frame, leading = leading }
	end

	local function layout()
		local size = screen.AbsoluteSize
		if size.X <= 0 then
			return
		end
		local chatRight, chatBottom = 0, 0
		local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		if chat and chat.Enabled and chat.AbsoluteSize.X > 0 then
			local corner = chat.AbsolutePosition + chat.AbsoluteSize - screen.AbsolutePosition
			chatRight, chatBottom = corner.X, corner.Y
		end
		local place = HudLayout.lobby(size.X, size.Y, chatRight, chatBottom)
		wide = place.wide
		card.Position = UDim2.fromOffset(place.left, place.y)
		card.Size = UDim2.fromOffset(place.width, place.height)
		built.mode.frame.Size = UDim2.fromOffset(place.modeWidth, place.height)
		built.map.frame.Size = UDim2.fromOffset(place.mapWidth, place.height)
		built.map.frame.Position = UDim2.fromOffset(if wide then place.width - place.mapWidth else 0, 0)
		showTabs()
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	local chat = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chat then
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Enabled" } do
			chat:GetPropertyChangedSignal(property):Connect(layout)
		end
	end
	layout()

	Net.MatchState.OnClientEvent:Connect(function(match)
		card.Visible = match.phase == "Waiting" or match.phase == "Countdown"
	end)
	columns = built
	return built[name]
end

function ModeVote.start()
	local make, button = Interface.make, Interface.button
	local column = ModeVote.column("mode")

	local buttons: { [string]: TextButton } = {}
	local strokes: { [string]: UIStroke } = {}
	for i, mode in Config.Modes do
		local id = mode.Id
		buttons[id] = button(column.frame, {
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
				column.leading.Text = `Leading: {mode.Name}`
			end
		end
	end
	show({}, Config.DefaultMode, nil)
	Net.Votes.OnClientEvent:Connect(show)

	local lastPhase: string? = nil
	Net.MatchState.OnClientEvent:Connect(function(match)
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

return ModeVote
