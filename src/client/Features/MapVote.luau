--!strict
-- The map column of the lobby card: three maps and Random. Also names the map as each match starts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Maps.Catalog)
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.MapVote)
local Interface = require(script.Parent.Parent.Interface)
local ModeVote = require(script.Parent.ModeVote)

local BUTTON = Color3.fromHex("1F2937")
local ACTIVE = Color3.fromHex("2563EB")
local LEADING = Color3.fromHex("FBBF24")
local MUTED = Color3.fromHex("D1D5DB")

type State = {
	offer: { string },
	counts: { [string]: number },
	mine: string?,
	leading: string?,
	locked: string?,
	fixed: string?,
}
type Row = { button: TextButton, stroke: UIStroke, name: TextLabel, count: TextLabel, blurb: TextLabel }

local maps: { [string]: { Name: string, Blurb: string } } = {
	[Rules.Random] = { Name = "Random", Blurb = "Surprise me with any map" },
}
for _, map in Catalog do
	maps[map.Id] = map
end

local function start()
	local make, text, button = Interface.make, Interface.text, Interface.button
	local column = ModeVote.column("map")
	local state: State? = nil

	local rows: { Row } = {}
	for i = 1, Config.MapVote.Choices + 1 do
		local choice = button(column.frame, {
			Name = `Choice{i}`,
			Size = UDim2.new(1, -12, 0, 43),
			Position = UDim2.fromOffset(6, 48 + (i - 1) * 46),
			Text = "",
			Visible = false,
		}, function()
			local id = state and (state.offer[i] or Rules.Random)
			if id and not (state :: State).locked then
				Net.VoteMap:FireServer(id)
			end
		end)
		local name = text(choice, {
			Position = UDim2.fromOffset(6, 3),
			Size = UDim2.new(1, -30, 0, 14),
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		make("UITextSizeConstraint", { MaxTextSize = 13 }, name)
		local count = text(choice, {
			Position = UDim2.new(1, -22, 0, 3),
			Size = UDim2.fromOffset(16, 14),
			TextSize = 13,
			TextColor3 = LEADING,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local blurb = text(choice, {
			Position = UDim2.fromOffset(6, 18),
			Size = UDim2.new(1, -10, 0, 23),
			Font = Enum.Font.Gotham,
			TextColor3 = MUTED,
			TextSize = 10,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		local stroke = make("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = LEADING,
			Thickness = 2,
			Enabled = false,
		}, choice)
		rows[i] = { button = choice, stroke = stroke, name = name, count = count, blurb = blurb }
	end

	Net.MapVotes.OnClientEvent:Connect(function(new: State)
		state = new
		local decided = new.fixed or new.locked
		for i, row in rows do
			local id = new.offer[i] or Rules.Random
			local map = maps[id]
			row.button.Visible = not new.fixed and map ~= nil
			row.name.Text = map.Name
			row.blurb.Text = map.Blurb
			local count = new.counts[id] or 0
			row.count.Text = if count > 0 then tostring(count) else ""
			row.button.BackgroundColor3 = if id == new.mine then ACTIVE else BUTTON
			row.button.BackgroundTransparency = if new.locked then 0.5 else 0
			row.stroke.Enabled = id == (new.locked or new.leading)
		end
		column.leading.Text = if decided and maps[decided]
			then `Next: {maps[decided].Name}`
			elseif new.leading then `Leading: {maps[new.leading].Name}`
			else "Pick the next map"
	end)

	local lastPhase: string? = nil
	Net.MatchState.OnClientEvent:Connect(function(match)
		local map = maps[match.map]
		-- Not for someone who joins in the middle of a match.
		if match.phase == "Playing" and lastPhase and lastPhase ~= "Playing" and map then
			Interface.notice(map.Name, "7DD3FC")
			Interface.notice(map.Blurb)
		end
		lastPhase = match.phase
	end)
end

return { start = start }
