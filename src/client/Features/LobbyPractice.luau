--!strict
-- Click, tap or R2 in a queue lobby: asks the server to hit a training dummy or lay a practice block.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Controls = require(script.Parent.Parent.Controls)

local function use(screen: Vector2?)
	if workspace:GetAttribute("QueueLobby") ~= true then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		Net.LobbyPractice:FireServer(Controls.aimFrom((root :: BasePart).Position, screen))
	end
end

local LobbyPractice = {}

function LobbyPractice.start()
	UserInputService.InputBegan:Connect(function(input, handled)
		local button = input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
		if button and not handled then
			use(nil)
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, handled)
		if not handled then
			use(position)
		end
	end)
end

return LobbyPractice
