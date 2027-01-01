--!strict
-- One button for touch screens that hits, places, breaks, shoots or uses whatever is in hand, at the crosshair.
-- Tapping the world still works; this one can be held down, and pressed without covering the target.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Controls = require(script.Parent.Parent.Controls)
local HudLayout = require(Shared.Rules.HudLayout)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

-- What holding the button repeats. Anything else is used once per press, so a held thumb can't eat every apple.
local REPEATS = { sword = true, hammer = true, tools = true }

local function label(slot: string): string
	if slot == "sword" or slot == "hammer" then
		return "Hit"
	elseif slot == "tools" then
		return "Break"
	elseif State.isBlock(slot) then
		return "Place"
	elseif (Config.Bows :: any)[slot] then
		return "Shoot"
	end
	return "Use"
end

local function start()
	local held: InputObject? = nil

	local function act()
		local camera = workspace.CurrentCamera
		if camera then
			Controls.use(camera.ViewportSize / 2)
		end
	end

	local button = Interface.button(Interface.screen, {
		Name = "Use",
		BackgroundTransparency = 0.25,
		TextSize = 16,
		Selectable = false, -- touch only
		Visible = false,
	}, function() end)
	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			held = input
			act()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == held then
			held = nil
		end
	end)

	RunService.Heartbeat:Connect(function()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local visible = touch and State.canAct() and not State.shopOpen
		button.Visible = visible
		if not visible then
			held = nil
			return
		end
		local size = Interface.screen.AbsoluteSize
		local place = HudLayout.useButton(size.X, size.Y)
		button.Position = UDim2.fromOffset(place.x, place.y)
		button.Size = UDim2.fromOffset(place.w, place.h)
		button.Text = label(State.selected)
		if held and (REPEATS[State.selected] or State.isBlock(State.selected)) then
			act()
		end
	end)
end

return { start = start }
