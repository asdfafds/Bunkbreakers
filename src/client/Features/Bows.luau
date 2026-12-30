--!strict
-- Shooting, the reload bar, and drawing arrows from what the server says about them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Controls = require(script.Parent.Parent.Controls)
local Effects = require(script.Parent.Parent.Effects)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local STUCK_SECONDS = 1.5
local SLACK = 0.05 -- so a slightly early arrival isn't refused by the server
local RED = Color3.fromHex("F87171")

type Flight = {
	model: Model,
	origin: Vector3,
	velocity: Vector3,
	pull: Vector3,
	started: number,
	lifetime: number,
}

local readyAt: { [string]: number } = {}
local emptyNoticeAt = 0
local flights: { [number]: Flight } = {}
local stepper: RBXScriptConnection? = nil

local bar: Frame, fill: Frame

-- Shows the reload of the bow in hand, if it is still reloading.
local function showReload()
	local slot = State.selected
	local left = (readyAt[slot] or 0) - os.clock()
	bar.Visible = left > 0
	if left > 0 then
		local total = (Config.Bows :: any)[slot].Cooldown + SLACK
		fill.Size = UDim2.fromScale(math.clamp(1 - left / total, 0, 1), 1)
		TweenService:Create(fill, TweenInfo.new(left, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) }):Play()
		task.delay(left, function()
			if os.clock() >= (readyAt[State.selected] or 0) then
				bar.Visible = false
			end
		end)
	end
end

local function shoot(bowId: string, root: BasePart, screen: Vector2?)
	local now = os.clock()
	if now < (readyAt[bowId] or 0) then
		return
	end
	if State.inventory.items.arrows < 1 then
		if now >= emptyNoticeAt then
			emptyNoticeAt = now + 2
			Interface.notice("Out of arrows. Buy more at the shop.", "FCA5A5")
		end
		return
	end
	-- A gamepad has no pointer, so it shoots at the middle of the screen.
	local camera = workspace.CurrentCamera
	if not screen and camera and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		screen = camera.ViewportSize / 2
	end
	local origin = root.Position + Vector3.new(0, Config.Arrow.EyeHeight, 0)
	Net.Shoot:FireServer(bowId, Controls.aimFrom(origin, screen))
	readyAt[bowId] = now + (Config.Bows :: any)[bowId].Cooldown + SLACK
	showReload()
end

local function part(model: Model, size: Vector3, offset: number, color: Color3, material: Enum.Material): Part
	local result = Instance.new("Part")
	result.Anchored = true
	result.CanCollide = false
	result.CanQuery = false
	result.CanTouch = false
	result.CastShadow = false
	result.Size = size
	result.Color = color
	result.Material = material
	result.CFrame = CFrame.new(0, 0, offset) -- an arrow points down -Z
	result.Parent = model
	return result
end

local function newArrow(color: Color3, red: boolean): Model
	local model = Instance.new("Model")
	model.Name = if red then "RedArrow" else "Arrow"
	local wood, steel = Color3.fromHex("C49A6C"), Color3.fromHex("E5E7EB")
	local shaft = part(
		model,
		Vector3.new(0.18, 0.18, 2.4),
		0,
		if red then RED else wood,
		if red then Enum.Material.Neon else Enum.Material.Wood
	)
	part(
		model,
		Vector3.new(0.34, 0.34, 0.45),
		-1.35,
		if red then RED else steel,
		if red then Enum.Material.Neon else Enum.Material.Metal
	)
	part(model, Vector3.new(0.7, 0.08, 0.55), 1.1, color, Enum.Material.SmoothPlastic)
	part(model, Vector3.new(0.08, 0.7, 0.55), 1.1, color, Enum.Material.SmoothPlastic)
	model.PrimaryPart = shaft

	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position, bottom.Position = Vector3.new(0, 0.2, 1.2), Vector3.new(0, -0.2, 1.2)
	top.Parent, bottom.Parent = shaft, shaft
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Color = ColorSequence.new(if red then RED else color)
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Lifetime = if red then 0.3 else 0.15
	trail.FaceCamera = true
	trail.Parent = shaft
	return model
end

local function remove(id: number)
	local flight = flights[id]
	if flight then
		flight.model:Destroy()
		flights[id] = nil
	end
	if next(flights) == nil and stepper then
		stepper:Disconnect()
		stepper = nil
	end
end

local function place(flight: Flight, age: number)
	local position = flight.origin + flight.velocity * age + flight.pull * (age * age / 2)
	flight.model:PivotTo(CFrame.lookAt(position, position + flight.velocity + flight.pull * age))
end

local function step()
	local now = os.clock()
	for id, flight in flights do
		local age = now - flight.started
		if age > flight.lifetime + 1 then
			remove(id) -- the end message never came
		else
			place(flight, math.min(age, flight.lifetime))
		end
	end
end

local function launched(data: any, red: boolean)
	local color = Color3.new(1, 1, 1)
	for _, team in Config.Teams do
		if team.Id == data.team then
			color = Color3.fromHex(team.Color)
		end
	end
	local flight: Flight = {
		model = newArrow(color, red),
		origin = data.origin,
		velocity = data.velocity,
		pull = Vector3.new(0, -data.gravity, 0),
		started = os.clock(),
		lifetime = data.lifetime,
	}
	remove(data.id)
	flights[data.id] = flight
	place(flight, 0)
	flight.model.Parent = workspace
	stepper = stepper or RunService.RenderStepped:Connect(step)
end

local function ended(data: any)
	local flight = flights[data.id]
	if not flight then
		return
	end
	if data.stuck then
		local model = flight.model
		model:PivotTo(model:GetPivot().Rotation + data.position)
		flights[data.id] = nil -- it stays where it is for a moment
		task.delay(STUCK_SECONDS, function()
			model:Destroy()
		end)
	end
	remove(data.id)
end

return {
	start = function()
		bar = Interface.make("Frame", {
			Name = "Reload",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.57),
			Size = UDim2.fromOffset(80, 8),
			BackgroundColor3 = Color3.fromHex("111827"),
			BorderSizePixel = 0,
			Visible = false,
		}, Interface.screen)
		fill = Interface.make("Frame", { BackgroundColor3 = Color3.fromHex("FBBF24"), BorderSizePixel = 0 }, bar)

		for bowId in Config.Bows :: any do
			Controls.register(bowId, {
				cooldown = 0,
				-- Always false: a reloading bow mustn't stop you swinging or building.
				use = function(root, screen)
					shoot(bowId, root, screen)
					return false
				end,
			})
		end
		Controls.changed.Event:Connect(showReload)
		for _, name in { "Arrow", "RedArrow" } do
			Effects.on(name, function(data)
				launched(data, name == "RedArrow")
			end)
			Effects.on(`{name}End`, ended)
		end
	end,
}
