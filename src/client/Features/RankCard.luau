--!strict
-- Your rank, in the lobby beside the matchmaking panel. Shows only while that panel does.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Ranks = require(Shared.Rules.Ranks)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local PANEL = Color3.fromHex("111827")
local TRACK = Color3.fromHex("374151")
local WHITE = Color3.new(1, 1, 1)

local RankCard = {}

function RankCard.start()
	local make, text = Interface.make, Interface.text
	local card = make("Frame", {
		Name = "RankCard",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(190, 48),
		Visible = false,
	}, Interface.screen)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
	local function line(y: number, height: number, alignment: Enum.TextXAlignment): TextLabel
		local label = text(card, {
			Position = UDim2.fromOffset(8, y),
			Size = UDim2.new(1, -16, 0, height),
			TextScaled = true,
			TextXAlignment = alignment,
		})
		make("UITextSizeConstraint", { MaxTextSize = 13 }, label)
		return label
	end
	local name = line(3, 18, Enum.TextXAlignment.Left)
	local detail = line(21, 14, Enum.TextXAlignment.Left)
	local track = make("Frame", {
		BackgroundColor3 = TRACK,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -5),
		Size = UDim2.new(1, -16, 0, 5),
	}, card)
	local fill = make("Frame", { BorderSizePixel = 0 }, track)

	local profile = State.profile
	local function draw()
		local panel = Interface.screen:FindFirstChild("QueuePanel") :: Frame?
		card.Visible = profile ~= nil and panel ~= nil and panel.Visible
		if not profile then
			return
		end
		local progress: number
		if profile.ranked < Ranks.Placement then
			name.Text, name.TextColor3 = "Ranked", WHITE
			detail.Text = `Placement: {profile.ranked} of {Ranks.Placement} played`
			progress = profile.ranked / Ranks.Placement
		else
			local rank = Ranks.of(profile.rating)
			name.Text, name.TextColor3 = rank.name, Color3.fromHex(rank.color)
			detail.Text = `Rating {math.floor(profile.rating)}`
			progress = rank.progress
		end
		fill.BackgroundColor3 = name.TextColor3
		fill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
	end

	Net.Profile.OnClientEvent:Connect(function(data)
		profile = data
		draw()
	end)
	local function watch(child: Instance)
		if child.Name == "QueuePanel" then
			(child :: Frame):GetPropertyChangedSignal("Visible"):Connect(draw)
			draw()
		end
	end
	Interface.screen.ChildAdded:Connect(watch)
	local panel = Interface.screen:FindFirstChild("QueuePanel")
	if panel then
		watch(panel)
	end
	Interface.onLayout(function(placed)
		local at = placed.rects.rank
		if at then
			card.Position, card.Size = UDim2.fromOffset(at.x, at.y), UDim2.fromOffset(at.w, at.h)
		end
	end)
end

-- The line for the card after a ranked match. It fills in once the server's attributes are here, which
-- may be before or after the summary.
function RankCard.result(label: TextLabel, value: TextLabel)
	local player = Players.LocalPlayer
	local function draw()
		local before, after = player:GetAttribute("RankBefore"), player:GetAttribute("RankAfter")
		if type(before) ~= "number" or type(after) ~= "number" then
			label.Text, value.Text = "Rating", "..."
			return
		end
		local rank = Ranks.of(after)
		local was = Ranks.of(before).index
		local change = math.floor(after) - math.floor(before)
		-- Placement matches don't name the rank yet.
		local placed = State.profile ~= nil and State.profile.ranked >= Ranks.Placement
		label.Text = if not placed or rank.index == was
			then "Rating"
			elseif rank.index > was then `Rank up: {rank.name}`
			else `Now {rank.name}`
		label.TextColor3 = if placed then Color3.fromHex(rank.color) else WHITE
		value.Text = `{math.floor(after)} ({if change >= 0 then "+" else ""}{change})`
	end
	local connections = {
		player:GetAttributeChangedSignal("RankBefore"):Connect(draw),
		player:GetAttributeChangedSignal("RankAfter"):Connect(draw),
	}
	label.Destroying:Connect(function()
		for _, connection in connections do
			connection:Disconnect()
		end
	end)
	draw()
end

return RankCard
