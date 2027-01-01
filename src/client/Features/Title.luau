--!strict
-- Titles: a few words over a player's head, under their Roblox name. Rules/Title says who sees them.
-- Never drawn through walls, and only on characters, so ghosts (who have none) never carry one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.Title)
local TextOutline = require(Shared.TextOutline)

local me = Players.LocalPlayer
local match: Rules.Match? = nil
local shown: { [Player]: BillboardGui } = {}
local connections: { [Player]: { RBXScriptConnection } } = {}

local Title = {}

function Title.make(head: BasePart, item: Cosmetics.Entry, distance: number): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Title"
	gui.Size = UDim2.fromOffset(180, 16)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1, 0)
	gui.MaxDistance = distance
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.fromHex(item.Color)
	label.Text = item.Name
	TextOutline(label)
	label.Parent = gui
	gui.Parent = me:WaitForChild("PlayerGui")
	return gui
end

local function clear(player: Player)
	local gui = shown[player]
	if gui then
		shown[player] = nil
		gui:Destroy()
	end
end

local function update(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local item = Cosmetics.worn(player, "title")
	local distance = Rules.distance(match, me.UserId, player.UserId)
	if not (head and head:IsA("BasePart") and item and distance) then
		clear(player)
		return
	end
	local gui = shown[player]
	local label = gui and gui:FindFirstChildOfClass("TextLabel")
	if gui and label and gui.Adornee == head and label.Text == item.Name then
		gui.MaxDistance = distance
		return
	end
	clear(player)
	shown[player] = Title.make(head, item, distance)
end

local function watch(player: Player)
	local body: RBXScriptConnection? = nil
	local function character(model: Model)
		if body then
			body:Disconnect()
		end
		-- The head can arrive after the character, and again after streaming out.
		body = model.ChildAdded:Connect(function(child)
			if child.Name == "Head" then
				update(player)
			end
		end)
		update(player)
	end
	connections[player] = {
		player:GetAttributeChangedSignal(Cosmetics.attribute("title")):Connect(function()
			update(player)
		end),
		player.CharacterAdded:Connect(character),
		player.CharacterRemoving:Connect(function()
			if body then
				body:Disconnect()
				body = nil
			end
			clear(player)
		end),
	}
	if player.Character then
		character(player.Character)
	end
end

function Title.start()
	Net.MatchState.OnClientEvent:Connect(function(state)
		match = state
		for _, player in Players:GetPlayers() do
			update(player)
		end
	end)
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		for _, connection in connections[player] or {} do
			connection:Disconnect()
		end
		connections[player] = nil
		clear(player)
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return Title
