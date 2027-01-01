--!strict
-- The matchmaking panel in the lobby: queue buttons and where you are in the queue. It never appears unless
-- the server says matchmaking is on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)

local PANEL = Color3.fromHex("111827")
local CASUAL = Color3.fromHex("2563EB")
local RANKED = Color3.fromHex("7C3AED")
local LEAVE = Color3.fromHex("374151")

local function start()
	local make, text, button = Interface.make, Interface.text, Interface.button
	local panel = make("Frame", {
		Name = "QueuePanel",
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(190, 70),
		Visible = false,
	}, Interface.screen)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	local status = text(panel, { Size = UDim2.new(1, -8, 0, 24), Position = UDim2.fromOffset(4, 2), TextSize = 13 })
	status.TextTruncate = Enum.TextTruncate.AtEnd

	local function queueButton(kind: string, label: string, color: Color3): TextButton
		return button(panel, { Name = kind, Text = label, TextSize = 14, BackgroundColor3 = color }, function()
			Net.Queue:FireServer(kind)
		end)
	end
	local casual = queueButton("casual", "Casual", CASUAL)
	local ranked = queueButton("ranked", "Ranked", RANKED)
	local leave = queueButton("leave", "Leave", LEAVE)

	local function arrange(width: number, height: number)
		panel.Size = UDim2.fromOffset(width, height)
		local room = height - 30
		if width >= 150 then
			casual.Position, casual.Size = UDim2.fromOffset(4, 26), UDim2.new(0.5, -6, 0, room)
			ranked.Position, ranked.Size = UDim2.new(0.5, 2, 0, 26), UDim2.new(0.5, -6, 0, room)
		else
			local each = (room - 4) // 2
			casual.Position, casual.Size = UDim2.fromOffset(4, 26), UDim2.new(1, -8, 0, each)
			ranked.Position, ranked.Size = UDim2.fromOffset(4, 30 + each), UDim2.new(1, -8, 0, each)
		end
		leave.Position, leave.Size = UDim2.fromOffset(4, 26), UDim2.new(1, -8, 0, room)
	end
	arrange(190, 70)
	Interface.onLayout(function(placed)
		local at = placed.rects.queue
		if at then
			arrange(at.w, at.h)
		end
	end)

	local enabled, inLobby = false, false
	local state, kind, since = "idle", "casual", 0

	local function show()
		panel.Visible = enabled and inLobby
		casual.Visible = state == "idle"
		ranked.Visible = state == "idle"
		leave.Visible = state == "queued"
		if state == "queued" then
			status.Text = `{kind == "ranked" and "Ranked" or "Casual"} queue {math.floor(os.clock() - since)}s`
		elseif state == "found" then
			status.Text = "Match found..."
		elseif state == "joining" then
			status.Text = "Joining match..."
		else
			status.Text = "Find a match"
		end
	end

	Net.QueueState.OnClientEvent:Connect(function(message)
		if message.status == "queued" and state ~= "queued" and state ~= "found" then
			since = os.clock()
		end
		enabled, state, kind = message.enabled, message.status, message.kind or kind
		if message.text then
			Interface.notice(message.text)
		end
		show()
	end)
	Net.MatchState.OnClientEvent:Connect(function(match)
		inLobby = match.phase == "Waiting" or match.phase == "Countdown"
		show()
	end)
	local shown = 0
	RunService.Heartbeat:Connect(function()
		if panel.Visible and state == "queued" and os.clock() - shown >= 0.5 then
			shown = os.clock()
			show()
		end
	end)
end

return { start = start }
