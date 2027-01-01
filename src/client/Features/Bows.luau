--!strict
-- Shooting, the reload bar, and drawing arrows from what the server says about them.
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
	endsAt: number, -- seconds after `started` when it reaches what stopped it
	stuck: boolean,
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
	-- The server only lets the bow in hand shoot. Said again here, in case it has lost track (a new match puts
	-- the sword back in hand); messages arrive in order, so this one can't be late.
	Net.Equip:FireServer(bowId)
	Net.Shoot:FireServer(bowId, Controls.aimFrom(origin, screen))
	readyAt[bowId] = now + (Config.Bows :: any)[bowId].Cooldown + SLACK
	showReload()
end

local function part(model: Model, size: Vector3, at: CFrame, color: Color3, material: Enum.Material): Part
	local result = Instance.new("Part")
	result.Anchored = true
	result.CanCollide = false
	result.CanQuery = false
	result.CanTouch = false
	result.CastShadow = false
	result.Size = size
	result.Color = color
	result.Material = material
	result.CFrame = at -- an arrow points down -Z
	result.Parent = model
	return result
end

-- A point made of two crossed blades, each a thin square turned on its corner.
local function point(model: Model, width: number, z: number, color: Color3, material: Enum.Material)
	local edge = width / math.sqrt(2)
	local at = CFrame.new(0, 0, z)
	part(model, Vector3.new(edge, 0.08, edge), at * CFrame.Angles(0, math.rad(45), 0), color, material)
	part(model, Vector3.new(0.08, edge, edge), at * CFrame.Angles(math.rad(45), 0, 0), color, material)
end

-- Fletching: `count` vanes spread evenly around the shaft.
local function vanes(model: Model, count: number, height: number, length: number, z: number, color: Color3)
	for i = 1, count do
		local at = CFrame.new(0, 0, z) * CFrame.Angles(0, 0, math.rad(360 / count * i)) * CFrame.new(0, height / 2, 0)
		part(model, Vector3.new(0.06, height, length), at, color, Enum.Material.Fabric)
	end
end

local function band(model: Model, width: number, z: number, color: Color3, material: Enum.Material)
	part(model, Vector3.new(width, width, 0.12), CFrame.new(0, 0, z), color, material)
end

local function newArrow(look: string, teamColor: Color3): Model
	local model = Instance.new("Model")
	model.Name = look
	local steel, dark = Color3.fromHex("E5E7EB"), Color3.fromHex("374151")
	local metal, neon = Enum.Material.Metal, Enum.Material.Neon
	local shaft: Part
	if look == "Bolt" then
		-- Crossbow: short, thick and iron-bound
		shaft = part(model, Vector3.new(0.28, 0.28, 1.6), CFrame.identity, dark, metal)
		point(model, 0.6, -0.95, steel, metal)
		band(model, 0.4, -0.7, steel, metal)
		band(model, 0.38, 0.35, steel, metal)
		vanes(model, 2, 0.34, 0.5, 0.55, teamColor)
	elseif look == "RedArrow" then
		-- Red Diamond bow: a glowing crystal head and gold binding
		local gold = Color3.fromHex("FBBF24")
		shaft = part(model, Vector3.new(0.16, 0.16, 2.6), CFrame.identity, Color3.fromHex("7F1D1D"), metal)
		point(model, 0.75, -1.55, RED, neon)
		part(
			model,
			Vector3.new(0.24, 0.24, 0.24),
			CFrame.new(0, 0, -1.55) * CFrame.Angles(0, 0, math.rad(45)),
			RED,
			neon
		)
		band(model, 0.28, -1.15, gold, metal)
		band(model, 0.24, 0.55, gold, metal)
		band(model, 0.26, 1.32, gold, metal)
		vanes(model, 3, 0.42, 0.7, 0.95, RED)
		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(RED)
		sparks.Size = NumberSequence.new(0.25, 0)
		sparks.Lifetime = NumberRange.new(0.2, 0.4)
		sparks.Rate = 40
		sparks.Speed = NumberRange.new(0.5, 1.5)
		sparks.LightEmission = 1
		sparks.Parent = shaft
	else
		-- Bow: a wooden arrow with a steel point, feathers and a nock
		local wood = Color3.fromHex("C49A6C")
		shaft = part(model, Vector3.new(0.14, 0.14, 2.4), CFrame.identity, wood, Enum.Material.Wood)
		point(model, 0.5, -1.38, steel, metal)
		band(model, 0.22, -1.12, dark, Enum.Material.Fabric)
		vanes(model, 4, 0.3, 0.6, 0.85, teamColor)
		band(model, 0.2, 1.22, dark, Enum.Material.SmoothPlastic)
	end
	model.PrimaryPart = shaft

	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position, bottom.Position = Vector3.new(0, 0.12, 1), Vector3.new(0, -0.12, 1)
	top.Parent, bottom.Parent = shaft, shaft
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Color = ColorSequence.new(if look == "RedArrow" then RED else teamColor)
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Lifetime = if look == "RedArrow" then 0.3 else 0.15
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

-- Takes an arrow out of flight. One that struck a surface stays there for a moment.
local function finish(id: number, flight: Flight)
	if flight.stuck then
		local model = flight.model
		flights[id] = nil
		task.delay(STUCK_SECONDS, function()
			model:Destroy()
		end)
	end
	remove(id)
end

local function step()
	local now = os.clock()
	for id, flight in flights do
		local age = now - flight.started
		if age >= flight.endsAt then
			place(flight, flight.endsAt)
			finish(id, flight)
		elseif age > flight.lifetime + 1 then
			remove(id) -- the end message never came
		else
			place(flight, math.min(age, flight.lifetime))
		end
	end
end

local function launched(data: any, look: string)
	local color = Color3.new(1, 1, 1)
	for _, team in Config.Teams do
		if team.Id == data.team then
			color = Color3.fromHex(team.Color)
		end
	end
	local flight: Flight = {
		model = newArrow(look, color),
		origin = data.origin,
		velocity = data.velocity,
		pull = Vector3.new(0, -data.gravity, 0),
		started = os.clock(),
		lifetime = data.lifetime,
		endsAt = math.huge,
		stuck = false,
	}
	remove(data.id)
	flights[data.id] = flight
	place(flight, 0)
	flight.model.Parent = workspace
	stepper = stepper or RunService.RenderStepped:Connect(step)
end

-- A close hit is decided almost as soon as the arrow leaves, so it is still flown to where it stopped.
local function ended(data: any)
	local flight = flights[data.id]
	if not flight then
		return
	end
	local speed = Vector3.new(flight.velocity.X, 0, flight.velocity.Z).Magnitude
	local offset = data.position - flight.origin
	local reached = if speed > 1
		then Vector3.new(offset.X, 0, offset.Z).Magnitude / speed
		else offset.Magnitude / flight.velocity.Magnitude
	flight.endsAt = math.min(reached, flight.lifetime)
	flight.stuck = data.stuck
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
		for _, name in { "Arrow", "Bolt", "RedArrow" } do
			Effects.on(name, function(data)
				launched(data, name)
			end)
			Effects.on(`{name}End`, ended)
		end
	end,
}
