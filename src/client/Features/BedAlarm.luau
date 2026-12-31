--!strict
-- Shows the Bed Alarm: a banner naming the side, an arrow that keeps pointing there, a sound,
-- and a pulsing marker on your bed.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Island = require(Shared.Rules.Island)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local RED = Color3.fromHex("B91C1C")
local WHITE = Color3.new(1, 1, 1)
local ARRIVED = 12 -- studs from the crossing point at which the arrow shows the side itself

local banner: TextLabel
local arrow: Frame
local pointer: TextLabel
local caption: TextLabel
local sound: Sound

local connection: RBXScriptConnection? = nil
local markers: { Instance } = {}
local highlights: { Highlight } = {}
local marker: BillboardGui? = nil
local endsAt = 0
local target = Vector3.zero
local sideDirection = Vector3.zAxis
local beeps = 0

local function stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, instance in markers do
		instance:Destroy()
	end
	table.clear(markers)
	table.clear(highlights)
	marker = nil
	banner.Visible = false
	arrow.Visible = false
end

local function markBed(team: string)
	local info = State.myTeam()
	if not (info and info.bed) then
		return
	end
	for _, base in Map.Bases do
		if base.team ~= team then
			continue
		end
		local middle = Vector3.zero
		for _, cell in base.bed do
			middle += Grid.toWorld(cell) / #base.bed
		end
		local blocks = workspace:FindFirstChild("Blocks")
		for _, part in if blocks then blocks:GetChildren() else {} do
			if part:IsA("BasePart") and part.Name == "bed" and (part.Position - middle).Magnitude < Config.CellSize then
				local highlight = Interface.make("Highlight", {
					Adornee = part,
					FillColor = RED,
					OutlineColor = WHITE,
					DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
				}, Interface.screen)
				table.insert(highlights, highlight)
				table.insert(markers, highlight)
			end
		end
		local anchor = Interface.make("Attachment", { Position = middle }, workspace.Terrain)
		local gui = Interface.make("BillboardGui", {
			Adornee = anchor,
			AlwaysOnTop = true,
			Size = UDim2.fromOffset(120, 34),
			StudsOffset = Vector3.new(0, 4, 0),
		}, Interface.screen)
		Interface.text(gui, { Size = UDim2.fromScale(1, 1), Text = "! YOUR BED !", TextStrokeTransparency = 0 })
		marker = gui
		table.insert(markers, anchor)
		table.insert(markers, gui)
	end
end

local function update()
	local now = os.clock()
	if now >= endsAt or not State.canAct() then
		stop()
		return
	end
	local pulse = 0.5 + 0.5 * math.sin(now * 10)
	banner.BackgroundTransparency = 0.05 + 0.3 * pulse
	for _, highlight in highlights do
		highlight.FillTransparency = 0.25 + 0.65 * pulse
	end
	if marker then
		marker.Size = UDim2.fromOffset(110 + 40 * pulse, 30 + 10 * pulse)
	end

	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local direction = sideDirection
	if root and root:IsA("BasePart") then
		local offset = (target - root.Position) * Vector3.new(1, 0, 1)
		if offset.Magnitude > ARRIVED then
			direction = offset.Unit
		end
	end
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.05 then
		look = camera.CFrame.UpVector * Vector3.new(1, 0, 1) -- looking straight down
	end
	look = look.Unit
	local right = Vector3.new(-look.Z, 0, look.X)
	local angle = math.atan2(direction:Dot(right), direction:Dot(look))
	local radius = math.min(130, camera.ViewportSize.Y * 0.24)
	arrow.Position = UDim2.new(0.5, math.sin(angle) * radius, 0.5, -math.cos(angle) * radius)
	pointer.Rotation = math.deg(angle)
end

local function beep()
	beeps += 1
	local id = beeps
	for i = 0, 2 do
		task.delay(i * 0.22, function()
			if beeps == id then
				sound.PlaybackSpeed = if i % 2 == 0 then 1.6 else 1.2
				sound.TimePosition = 0
				sound:Play()
			end
		end)
	end
end

local function show(alarm: { side: Island.Side, position: Vector3, several: boolean })
	local me = State.me()
	if not (me and State.canAct()) then
		return
	end
	stop()
	for _, base in Map.Bases do
		if base.team == me.team then
			local island = Island.new(Map.Boxes, base.bed, Map.Bounds, Config.Alarm.Margin, Config.Alarm.Headroom)
			local x, z = Island.direction(island, alarm.side)
			sideDirection = Vector3.new(x, 0, z)
		end
	end
	target = alarm.position
	endsAt = os.clock() + Config.Alarm.ShowSeconds
	local side = string.upper(alarm.side)
	banner.Text = `! {if alarm.several then "Enemies" else "Enemy"} on your island: {side} side !`
	caption.Text = side
	banner.Visible = true
	arrow.Visible = true
	markBed(me.team)
	beep()
	update()
	connection = RunService.RenderStepped:Connect(update)
end

return {
	start = function()
		banner = Interface.text(Interface.screen, {
			Name = "AlarmBanner",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.27),
			Size = UDim2.new(0.9, 0, 0, 44),
			BackgroundColor3 = RED,
			TextScaled = true,
			Visible = false,
			ZIndex = 5,
		})
		Interface.make("UISizeConstraint", { MaxSize = Vector2.new(440, 44) }, banner)
		Interface.make("UITextSizeConstraint", { MaxTextSize = 22 }, banner)
		Interface.make("UICorner", { CornerRadius = UDim.new(0, 10) }, banner)
		Interface.make(
			"UIStroke",
			{ Color = WHITE, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border },
			banner
		)

		arrow = Interface.make("Frame", {
			Name = "AlarmArrow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(70, 70),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 5,
		}, Interface.screen)
		pointer = Interface.text(arrow, {
			Size = UDim2.fromScale(1, 1),
			Text = "▲",
			TextSize = 48,
			TextColor3 = Color3.fromHex("F87171"),
			TextStrokeTransparency = 0,
		})
		caption = Interface.text(arrow, {
			Position = UDim2.new(0, 0, 1, -8),
			Size = UDim2.new(1, 0, 0, 16),
			TextSize = 14,
			TextStrokeTransparency = 0,
		})
		sound =
			Interface.make("Sound", { SoundId = "rbxasset://sounds/volume_slider.ogg", Volume = 1 }, Interface.screen)
		Net.Alarm.OnClientEvent:Connect(show)
	end,
}
