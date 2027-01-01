--!strict
-- A small card after a match: what you did and the stars it earned.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)
local RankCard = require(script.Parent.RankCard)

local PANEL = Color3.fromHex("111827")
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromHex("FBBF24")
local WIDTH, ROW = 260, 20
local SHOW_SECONDS = 20

local card: Frame? = nil

local MatchSummary = {}

local function close()
	local shown = card
	if shown then
		card = nil
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(shown) then
			GuiService.SelectedObject = nil
		end
		shown:Destroy()
	end
end

local function show(summary: any)
	close()
	local make, text, button = Interface.make, Interface.text, Interface.button
	local lines = summary.lines
	local ranked = workspace:GetAttribute("Ranked") == true
	local extra = if ranked then ROW else 0
	local height = 34 + #lines * ROW + 34 + 44 + extra
	local frame = make("Frame", {
		Name = "MatchSummary",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.05,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, height),
		ZIndex = 20,
	}, nil)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
	make("UIStroke", { Color = GOLD, Transparency = 0.5 }, frame)
	local function row(y: number, left: string, right: string, size: number, color: Color3)
		local properties = {
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.new(1, -28, 0, ROW),
			TextSize = size,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = left,
			ZIndex = 21,
		}
		local first = text(frame, properties)
		properties.Text, properties.TextXAlignment = right, Enum.TextXAlignment.Right
		return first, text(frame, properties)
	end
	local title = if summary.won then "Victory!" elseif summary.winner then "Defeat" else "Draw"
	row(8, title, "", 20, if summary.won then GOLD else WHITE)
	for i, line in lines do
		row(34 + (i - 1) * ROW, line.text, if line.stars > 0 then `+{line.stars}` else tostring(line.stars), 13, WHITE)
	end
	if ranked then
		RankCard.result(row(34 + #lines * ROW, "", "", 13, WHITE))
	end
	local below = 40 + #lines * ROW + extra
	local owned = if not summary.saved
		then "not saved"
		elseif summary.pending then "not saved yet, still trying"
		elseif summary.total then `you have ★ {summary.total}`
		else ""
	row(below, `★ {summary.stars} earned`, owned, 15, GOLD)
	button(frame, {
		Name = "Close",
		Position = UDim2.fromOffset(14, below + 28),
		Size = UDim2.new(1, -28, 0, 36),
		Text = "Continue",
		ZIndex = 21,
	}, close)
	frame.Parent = Interface.screen
	card = frame
	task.delay(SHOW_SECONDS, function()
		if card == frame then
			close()
		end
	end)
end

function MatchSummary.start()
	Net.MatchSummary.OnClientEvent:Connect(show)
	Interface.onLayout(function()
		-- Out of the way once the next match has you in it.
		if State.match and State.match.phase == "Playing" and State.me() then
			close()
		end
	end)
end

return MatchSummary
