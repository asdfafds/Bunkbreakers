--!strict
-- The ghost's ping and spook buttons, and what the living see: pinged enemies, a boo, and the shimmer.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Effects = require(script.Parent.Parent.Effects)
local Interface = require(script.Parent.Parent.Interface)

local SETTINGS = Config.Ghosts
local PING_COLOR = Color3.fromHex("FB923C")
local GHOST_COLOR = Color3.fromHex("BAE6FD")
local SHAKE_SECONDS = 0.45
local SHAKE_STUDS = 0.3
local REDUCED_SHAKE_STUDS = 0.05

type Power = {
	name: string,
	keyName: string,
	padName: string,
	range: number,
	remote: RemoteEvent,
	readyAt: number,
	button: TextButton?,
}
type Ping = {
	id: number,
	model: Instance?,
	position: Vector3,
	expires: number,
	highlight: Highlight,
	marker: TextLabel,
}

local player = Players.LocalPlayer
local make = Interface.make

local ping: Power =
	{ name = "Ping", keyName = "F", padName = "X", range = SETTINGS.PingRange, remote = Net.GhostPing, readyAt = 0 }
local spook: Power =
	{ name = "Spook", keyName = "G", padName = "Y", range = SETTINGS.SpookRange, remote = Net.GhostSpook, readyAt = 0 }

local active = false
local targets: { { id: number, model: Instance? } } = {}
local pings: { [number]: Ping } = {}
local pingLoop: RBXScriptConnection? = nil

local overlay: ScreenGui
local panel: Frame

local function rootOf(model: Instance?): BasePart?
	if not model or not model.Parent then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return if model:IsA("Model") then model.PrimaryPart else nil
end

-- The enemy in range that is closest to the middle of the screen.
local function aimedAt(range: number): number?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local centre = camera.ViewportSize / 2
	local best: number? = nil
	local bestDistance = math.huge
	for _, target in targets do
		local root = rootOf(target.model)
		-- The camera looks at the ghost, so its focus is where the ghost is.
		if root and (root.Position - camera.Focus.Position).Magnitude <= range then
			local point, onScreen = camera:WorldToViewportPoint(root.Position)
			local distance = (Vector2.new(point.X, point.Y) - centre).Magnitude
			if onScreen and distance < bestDistance then
				best, bestDistance = target.id, distance
			end
		end
	end
	return best
end

local function use(power: Power)
	if not active or os.clock() < power.readyAt then
		return
	end
	local id = aimedAt(power.range)
	if id then
		power.remote:FireServer(id)
	else
		Interface.notice("No enemy in range on screen")
	end
end

local function refreshButtons()
	for _, power in { ping, spook } do
		local button = power.button :: TextButton
		local remaining = power.readyAt - os.clock()
		button.Text = if remaining > 0
			then `{power.name}\n{math.ceil(remaining)}s`
			elseif UserInputService.PreferredInput == Enum.PreferredInput.Touch then power.name
			elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then `{power.padName}\n{power.name}`
			else `{power.keyName}\n{power.name}`
		button.BackgroundColor3 = if remaining > 0 then Color3.fromHex("1F2937") else Color3.fromHex("0369A1")
	end
end

local function removePing(id: number)
	local entry = pings[id]
	if entry then
		pings[id] = nil
		entry.highlight:Destroy()
		entry.marker:Destroy()
	end
end

local function updatePings()
	local camera = workspace.CurrentCamera
	for id, entry in pings do
		if os.clock() >= entry.expires then
			removePing(id)
			continue
		end
		-- A player's character can stream in after the ping arrives.
		local other = if id > 0 then Players:GetPlayerByUserId(id) else nil
		local model = if other then other.Character else entry.model
		local root = rootOf(model)
		entry.highlight.Adornee = if root then model else nil
		entry.marker.Visible = root == nil and camera ~= nil
		if not root and camera then
			local size = camera.ViewportSize
			local point = camera:WorldToViewportPoint(entry.position)
			local x, y = point.X, point.Y
			if point.Z < 0 then
				-- Behind the camera: pin it to the side you would turn towards.
				x, y = if x > size.X / 2 then 0 else size.X, size.Y / 2
			end
			entry.marker.Position = UDim2.fromOffset(math.clamp(x, 40, size.X - 40), math.clamp(y, 60, size.Y - 60))
		end
	end
	if not next(pings) and pingLoop then
		pingLoop:Disconnect()
		pingLoop = nil
	end
end

local function showPing(data: any)
	removePing(data.id)
	local highlight = make("Highlight", {
		FillColor = PING_COLOR,
		FillTransparency = 0.6,
		OutlineColor = PING_COLOR,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	}, workspace)
	local marker = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(74, 26),
		BackgroundColor3 = PING_COLOR,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextColor3 = Color3.new(0, 0, 0),
		Text = "▼ Enemy",
		Visible = false,
	}, overlay)
	make("UICorner", {}, marker)
	pings[data.id] = {
		id = data.id,
		model = data.model,
		position = data.position,
		expires = os.clock() + data.seconds,
		highlight = highlight,
		marker = marker,
	}
	pingLoop = pingLoop or RunService.RenderStepped:Connect(updatePings)
	updatePings()
end

-- A faint pale glow creeping in from the edges of the screen.
local edges: { Frame } = {}
local pulses: { Tween } = {}

local function setShimmer(near: boolean)
	for _, pulse in pulses do
		pulse:Cancel()
	end
	table.clear(pulses)
	for _, edge in edges do
		edge.Visible = near
		edge.BackgroundTransparency = 0
		if near and not GuiService.ReducedMotionEnabled then
			local info = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			local pulse = TweenService:Create(edge, info, { BackgroundTransparency = 0.6 })
			table.insert(pulses, pulse)
			pulse:Play()
		end
	end
end

local function buildShimmer()
	local thickness = 0.14
	-- anchor, size, and the gradient turn that puts the solid side on the screen edge
	local sides = {
		{ Vector2.new(0, 0), UDim2.fromScale(1, thickness), 90 },
		{ Vector2.new(0, 1), UDim2.fromScale(1, thickness), 270 },
		{ Vector2.new(0, 0), UDim2.fromScale(thickness, 1), 0 },
		{ Vector2.new(1, 0), UDim2.fromScale(thickness, 1), 180 },
	}
	for _, side in sides do
		local anchor = side[1] :: Vector2
		local edge = make("Frame", {
			Name = "Shimmer",
			AnchorPoint = anchor,
			Position = UDim2.fromScale(anchor.X, anchor.Y),
			Size = side[2],
			BackgroundColor3 = GHOST_COLOR,
			BorderSizePixel = 0,
			Visible = false,
		}, overlay)
		make("UIGradient", { Rotation = side[3], Transparency = NumberSequence.new(0.55, 1) }, edge)
		table.insert(edges, edge)
	end
end

local shakeUntil = 0
local shaking = false

local function shake()
	shakeUntil = os.clock() + SHAKE_SECONDS
	if shaking then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	shaking = true
	local rest = humanoid.CameraOffset
	RunService:BindToRenderStep("GhostSpook", Enum.RenderPriority.Camera.Value - 1, function()
		local remaining = shakeUntil - os.clock()
		if remaining <= 0 then
			RunService:UnbindFromRenderStep("GhostSpook")
			humanoid.CameraOffset = rest
			shaking = false
			return
		end
		local size = if GuiService.ReducedMotionEnabled then REDUCED_SHAKE_STUDS else SHAKE_STUDS
		size *= remaining / SHAKE_SECONDS
		humanoid.CameraOffset = rest + Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * size
	end)
end

-- Roblox's falling wind, slowed and wobbled into a ghostly "oooo".
local function booSound()
	local sound = make("Sound", {
		SoundId = "rbxasset://sounds/action_falling.ogg",
		PlaybackSpeed = 0.45,
		Volume = 1,
		SoundGroup = SoundService:FindFirstChild("Fx_other"),
	}, SoundService)
	make("TremoloSoundEffect", { Frequency = 7, Depth = 0.8, Duty = 0.5 }, sound)
	make("ReverbSoundEffect", { DecayTime = 2 }, sound)
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Volume = 0 })
		:Play()
	task.delay(1.2, function()
		sound:Destroy()
	end)
end

-- A little ghost of our own, made of rounded frames, that says boo.
local function booSight()
	local group = make("CanvasGroup", {
		Name = "Boo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.34),
		Size = UDim2.fromOffset(160, 170),
		BackgroundTransparency = 1,
		GroupTransparency = 0.15,
	}, overlay)
	local function blob(position: UDim2, size: UDim2, color: Color3)
		local part = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = size,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, group)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, part)
	end
	local dark = Color3.fromHex("0F172A")
	blob(UDim2.fromOffset(80, 62), UDim2.fromOffset(100, 110), GHOST_COLOR)
	for x = 47, 113, 33 do
		blob(UDim2.fromOffset(x, 108), UDim2.fromOffset(34, 34), GHOST_COLOR)
	end
	blob(UDim2.fromOffset(62, 48), UDim2.fromOffset(16, 24), dark)
	blob(UDim2.fromOffset(98, 48), UDim2.fromOffset(16, 24), dark)
	blob(UDim2.fromOffset(80, 82), UDim2.fromOffset(20, 28), dark)
	Interface.text(group, {
		Position = UDim2.fromOffset(0, 128),
		Size = UDim2.new(1, 0, 0, 40),
		Text = "Boo!",
		TextSize = 36,
		TextStrokeTransparency = 0.2,
	})
	TweenService:Create(group, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		GroupTransparency = 1,
	}):Play()
	task.delay(0.9, function()
		group:Destroy()
	end)
end

local refreshLoop: RBXScriptConnection? = nil

local function setPowers(data: any)
	active = data.active
	panel.Visible = active
	targets = data.targets or {}
	if active then
		ping.readyAt = os.clock() + data.pingIn
		spook.readyAt = os.clock() + data.spookIn
		refreshButtons()
		refreshLoop = refreshLoop or RunService.Heartbeat:Connect(refreshButtons)
	elseif refreshLoop then
		refreshLoop:Disconnect()
		refreshLoop = nil
	end
end

local function clear()
	setPowers({ active = false })
	setShimmer(false)
	for id in pings do
		removePing(id)
	end
end

local GhostPowers = {}

function GhostPowers.start()
	overlay = make("ScreenGui", {
		Name = "GhostPowers",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		DisplayOrder = 5,
	}, player:WaitForChild("PlayerGui"))
	buildShimmer()

	panel = make("Frame", {
		Name = "GhostButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -82), -- above the "You are a ghost" panel of GhostFlight
		Size = UDim2.fromOffset(166, 66),
		Visible = false,
	}, Interface.screen)
	for i, power in { ping, spook } do
		power.button = Interface.button(panel, {
			Name = power.name,
			Position = UDim2.fromOffset((i - 1) * 86, 0),
			Size = UDim2.fromOffset(80, 66),
		}, function()
			use(power)
		end)
	end

	UserInputService.InputBegan:Connect(function(input, handled)
		if handled then
			return
		end
		if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonX then
			use(ping)
		elseif input.KeyCode == Enum.KeyCode.G or input.KeyCode == Enum.KeyCode.ButtonY then
			use(spook)
		end
	end)

	Effects.on("GhostPowers", setPowers)
	Effects.on("GhostPinged", showPing)
	Effects.on("GhostShimmer", function(data: any)
		setShimmer(data.near)
	end)
	Effects.on("GhostSpooked", function()
		shake()
		booSound()
		booSight()
	end)
	Net.MatchState.OnClientEvent:Connect(function(match)
		if match.phase ~= "Playing" then
			clear()
		end
	end)
end

return GhostPowers
