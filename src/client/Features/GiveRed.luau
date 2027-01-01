--!strict
-- A small prompt for handing red diamonds to the nearest living teammate.
-- G gives one and Shift+G gives all; D-pad left and right on a gamepad; both are buttons for touch.
-- (Roblox keeps D-pad up for itself.)
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local HudLayout = require(Shared.Rules.HudLayout)
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local CHECK_EVERY = 0.15

local player = Players.LocalPlayer
local receiver: Player? = nil
local nextGive = 0

local function rootOf(who: Player): BasePart?
	local character = who.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function nearestTeammate(): Player?
	local me, match, mine = State.me(), State.match, rootOf(player)
	if not (me and match and mine and State.canAct()) or State.inventory.resources.red < 1 or State.shopOpen then
		return nil
	end
	local best: Player?, bestDistance = nil, Config.GiveRadius
	for userId, member in match.members do
		if member.team == me.team and member.status == "alive" then
			local other = Players:GetPlayerByUserId(tonumber(userId) :: number)
			local root = if other and other ~= player then rootOf(other) else nil
			local distance = if root then (root.Position - mine.Position).Magnitude else math.huge
			if distance <= bestDistance then
				best, bestDistance = other, distance
			end
		end
	end
	return best
end

local function give(all: boolean)
	local to, held = receiver, State.inventory.resources.red
	if not to or held < 1 or os.clock() < nextGive then
		return
	end
	nextGive = os.clock() + Config.GiveCooldown
	Net.GiveRed:FireServer(to.UserId, if all then held else 1)
end

local function start()
	local panel = Interface.make("Frame", {
		Name = "GiveRed",
		BackgroundColor3 = Color3.fromHex("111827"),
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(300, 76),
		Visible = false,
	}, Interface.screen)
	Interface.make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	local title = Interface.text(panel, {
		Size = UDim2.new(1, -12, 0, 24),
		Position = UDim2.fromOffset(6, 3),
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Color3.fromHex((Config.Resources :: any).red.Color),
	})
	local function button(x: number, all: boolean): TextButton
		return Interface.button(panel, {
			Name = if all then "All" else "One",
			Size = UDim2.fromOffset(140, 42),
			Position = UDim2.fromOffset(x, 29),
			Selectable = false, -- so a gamepad's D-pad doesn't start moving a selection around
		}, function()
			give(all)
		end)
	end
	local one, all = button(7, false), button(153, true)

	local function refresh()
		receiver = nearestTeammate()
		panel.Visible = receiver ~= nil
		if not receiver then
			return
		end
		local input = UserInputService.PreferredInput
		local gamepad, touch = input == Enum.PreferredInput.Gamepad, input == Enum.PreferredInput.Touch
		local oneKey = if touch then "" elseif gamepad then "\nD-pad left" else "\nG"
		local allKey = if touch then "" elseif gamepad then "\nD-pad right" else "\nShift + G"
		-- Just above the hotbar, which is taller with two rows and higher up on phones.
		local size = Interface.screen.AbsoluteSize
		local count = math.min(#State.slots(), 17) + 1
		local bar = HudLayout.hotbar(count, size.X, size.Y, touch)
		panel.Position = UDim2.new(0.5, 0, 1, -(bar.bottom + 46 + bar.height + 6))
		title.Text = `Give red diamonds to {receiver.DisplayName}`
		one.Text = `Give 1{oneKey}`
		all.Text = `Give all ({State.inventory.resources.red}){allKey}`
	end

	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since >= CHECK_EVERY then
			since = 0
			refresh()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, handled)
		-- Not while the D-pad is moving a selection around.
		if handled or GuiService.SelectedObject then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			give(
				UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
					or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			)
		elseif input.KeyCode == Enum.KeyCode.DPadLeft then
			give(false)
		elseif input.KeyCode == Enum.KeyCode.DPadRight then
			give(true)
		end
	end)
end

return { start = start }
