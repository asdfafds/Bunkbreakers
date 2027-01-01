--!strict
-- Flying while you're a ghost: WASD, thumbstick or on-screen stick relative to the camera, Space/Shift,
-- A/B or buttons for up and down. Only the direction is sent; the server does the moving.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Interface = require(script.Parent.Parent.Interface)

local SEND_GAP = 0.05
local REPEAT_GAP = 0.2 -- the server forgets a direction after half a second
local STICK_RADIUS = 55
local DEADZONE = 0.2

local player = Players.LocalPlayer
local make, text, button = Interface.make, Interface.text, Interface.button

local panel: Frame, hint: TextLabel, pad: Frame
local ghostName: string? = nil
local returnAt = 0
local lastSent, lastSentAt = Vector3.zero, 0

local thumb = Vector2.zero -- gamepad left stick, up is +Y
local touchStick = Vector2.zero -- same convention
local stickTouch: InputObject? = nil
local rises: { [InputObject]: number } = {} -- held up/down buttons and pad presses
local knob: Frame, stickBase: Frame

local function releaseInputs()
	thumb, touchStick, stickTouch = Vector2.zero, Vector2.zero, nil
	table.clear(rises)
	knob.Position = UDim2.fromScale(0.5, 0.5)
end

local function moveKnob(input: InputObject)
	local centre = stickBase.AbsolutePosition + stickBase.AbsoluteSize / 2
	local offset = Vector2.new(input.Position.X, input.Position.Y) - centre
	if offset.Magnitude > STICK_RADIUS then
		offset = offset.Unit * STICK_RADIUS
	end
	knob.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
	touchStick = Vector2.new(offset.X, -offset.Y) / STICK_RADIUS
end

local function buildInterface()
	panel = make("Frame", {
		Name = "GhostPanel",
		BackgroundColor3 = Color3.fromHex("111827"),
		BackgroundTransparency = 0.25,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(300, 62),
		Visible = false,
	}, Interface.screen)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	text(panel, { Size = UDim2.new(1, 0, 0, 30), Text = "You're a ghost", TextSize = 20 })
	hint = text(panel, {
		Size = UDim2.new(1, -12, 0, 26),
		Position = UDim2.fromOffset(6, 30),
		TextSize = 12,
		TextWrapped = true,
		TextColor3 = Color3.fromHex("9CA3AF"),
	})

	pad = make(
		"Frame",
		{ Name = "GhostPad", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false },
		Interface.screen
	)
	stickBase = make("Frame", {
		Name = "GhostStick",
		Active = true,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 30, 1, -90),
		Size = UDim2.fromOffset(STICK_RADIUS * 2, STICK_RADIUS * 2),
		BackgroundColor3 = Color3.fromHex("111827"),
		BackgroundTransparency = 0.5,
	}, pad)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, stickBase)
	knob = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.3,
	}, stickBase)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)
	stickBase.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and not stickTouch then
			stickTouch = input
			moveKnob(input)
		end
	end)

	for i, info in { { "Up", 1 }, { "Down", -1 } } do
		local control = button(pad, {
			Name = `Ghost{info[1]}`,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -30, 1, -230 + i * 72),
			Size = UDim2.fromOffset(64, 64),
			Text = info[1] :: string,
		}, function() end)
		control.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
				rises[input] = info[2] :: number
			end
		end)
	end
end

local function wanted(camera: Camera): Vector3
	local x, z = thumb.X + touchStick.X, thumb.Y + touchStick.Y
	local y = 0
	for _, rise in rises do
		y += rise
	end
	if not UserInputService:GetFocusedTextBox() then
		local function held(key: Enum.KeyCode): number
			return if UserInputService:IsKeyDown(key) then 1 else 0
		end
		x += held(Enum.KeyCode.D) - held(Enum.KeyCode.A)
		z += held(Enum.KeyCode.W) - held(Enum.KeyCode.S)
		y += held(Enum.KeyCode.Space) - math.max(held(Enum.KeyCode.LeftShift), held(Enum.KeyCode.RightShift))
	end
	-- Level with the ground, so looking down doesn't dive. RightVector stays level even when looking straight down.
	local right = camera.CFrame.RightVector
	local forward = Vector3.new(right.Z, 0, -right.X)
	local direction = right * x + forward * z + Vector3.yAxis * math.clamp(y, -1, 1)
	return if direction.Magnitude > 1 then direction.Unit else direction
end

local function step()
	if returnAt > 0 then
		hint.Text = `Coming back in {math.max(1, math.ceil(returnAt - os.clock()))}...`
	end
	local camera = workspace.CurrentCamera
	if not ghostName or not camera then
		return
	end
	local folder = workspace:FindFirstChild("Ghosts")
	local model = folder and folder:FindFirstChild(ghostName)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if root and camera.CameraSubject ~= root then
		camera.CameraSubject = root :: any
	end

	local direction = wanted(camera)
	local now = os.clock()
	local since = now - lastSentAt
	local changed = (direction - lastSent).Magnitude > 0.02
	if (changed and since >= SEND_GAP) or (direction ~= Vector3.zero and since >= REPEAT_GAP) then
		lastSent, lastSentAt = direction, now
		Net.GhostMove:FireServer(direction)
	end
end

-- The stick and the words follow whatever is being played on, as it changes.
local function showControls()
	local input = UserInputService.PreferredInput
	pad.Visible = ghostName ~= nil and input == Enum.PreferredInput.Touch
	if ghostName then
		hint.Text = if input == Enum.PreferredInput.Gamepad
			then "Left stick to fly, A up, B or L2 down"
			elseif input == Enum.PreferredInput.Touch then "Stick to fly, Up and Down buttons"
			else "WASD to fly, Space up, Shift down"
	end
end

local function onState(state: any)
	-- Other ghost features share this message; only the ones about being a ghost are ours.
	if type(state) ~= "table" or type(state.active) ~= "boolean" then
		return
	end
	releaseInputs()
	lastSent = Vector3.zero
	ghostName = if state.active then state.model else nil
	returnAt = if state.returningIn then os.clock() + state.returningIn else 0
	panel.Visible = state.active or returnAt > 0
	showControls()
	if state.active then
		Interface.setShopOpen(false)
	else
		-- The new body may have arrived first; make sure the camera isn't left on the ghost.
		local camera = workspace.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if camera and humanoid and humanoid.Health > 0 then
			camera.CameraSubject = humanoid
		end
	end
end

local GhostFlight = {}

function GhostFlight.start()
	buildInterface()
	Net.GhostState.OnClientEvent:Connect(onState)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		releaseInputs()
		showControls()
	end)

	UserInputService.InputBegan:Connect(function(input)
		if ghostName then
			local code = input.KeyCode
			if code == Enum.KeyCode.ButtonA or code == Enum.KeyCode.ButtonR2 then
				rises[input] = 1
			-- L2 as well, since Roblox can keep B for itself.
			elseif code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.ButtonL2 then
				rises[input] = -1
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input == stickTouch then
			moveKnob(input)
		elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
			local value = Vector2.new(input.Position.X, input.Position.Y)
			thumb = if value.Magnitude > DEADZONE then value else Vector2.zero
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		rises[input] = nil
		if input == stickTouch then
			stickTouch, touchStick = nil, Vector2.zero
			knob.Position = UDim2.fromScale(0.5, 0.5)
		elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
			thumb = Vector2.zero
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return GhostFlight
