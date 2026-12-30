--!strict
-- Healing Apple, Speed Potion and Teleport Pearl: hotbar use, the pearl in flight, the speed timer and the heal sparkle.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Controls = require(script.Parent.Parent.Controls)
local Effects = require(script.Parent.Parent.Effects)
local Interface = require(script.Parent.Parent.Interface)

local player = Players.LocalPlayer
local PEARL_COLOR = Color3.fromHex("A78BFA")

local flying: { [number]: { part: BasePart, connection: RBXScriptConnection } } = {}

local function burst(position: Vector3, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(2, 3, 2)
	anchor.Position = position
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Enabled = false
	sparkles.Color = ColorSequence.new(color)
	sparkles.LightEmission = 0.8
	sparkles.Lifetime = NumberRange.new(0.5, 0.9)
	sparkles.Speed = NumberRange.new(3, 6)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new(0.6, 0)
	sparkles.Parent = anchor
	anchor.Parent = workspace
	sparkles:Emit(30)
	Debris:AddItem(anchor, 1.2)
end

local function removePearl(id: number)
	local pearl = flying[id]
	if pearl then
		flying[id] = nil
		pearl.connection:Disconnect()
		pearl.part:Destroy()
	end
end

-- Drawn here from the throw's numbers, so it moves smoothly; the server decides where it lands.
local function showPearl(data: { id: number, origin: Vector3, velocity: Vector3, gravity: number, life: number })
	local part = Instance.new("Part")
	part.Name = "Pearl"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 1.2
	part.Color = PEARL_COLOR
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Position = data.origin
	part.Parent = workspace
	local started = os.clock()
	local connection = RunService.PreRender:Connect(function()
		local t = os.clock() - started
		if t > data.life then
			removePearl(data.id)
			return
		end
		part.Position = data.origin + data.velocity * t - Vector3.new(0, data.gravity * t * t / 2, 0)
	end)
	flying[data.id] = { part = part, connection = connection }
end

local timer: TextLabel
local speedEnds = 0

local function showSpeed(data: { seconds: number })
	speedEnds = os.clock() + data.seconds
	if timer.Visible or data.seconds <= 0 then
		return -- the running loop picks up the new end time
	end
	timer.Visible = true
	task.spawn(function()
		while os.clock() < speedEnds do
			timer.Text = `Speed {math.ceil(speedEnds - os.clock())}s`
			task.wait(0.1)
		end
		timer.Visible = false
	end)
end

local function aimFrom(origin: Vector3, screen: Vector2?): Vector3
	local camera = workspace.CurrentCamera
	-- A gamepad has no pointer, so it aims with the middle of the screen.
	if not screen and camera and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		screen = camera.ViewportSize / 2
	end
	return Controls.aimFrom(origin, screen)
end

local function register(id: string, cooldown: number)
	Controls.register(id, {
		cooldown = cooldown,
		use = function(root, screen)
			Net.UseItem:FireServer(id, aimFrom(root.Position + Vector3.new(0, 1.5, 0), screen))
			return true
		end,
	})
end

return {
	start = function()
		register("apple", Config.Items.apple.Cooldown)
		register("speed", Config.Items.speed.Cooldown)
		register("pearl", Config.Items.pearl.Cooldown)

		timer = Interface.text(Interface.screen, {
			Name = "SpeedTimer",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -112),
			Size = UDim2.fromOffset(160, 24),
			TextColor3 = Color3.fromHex("7DD3FC"),
			TextStrokeTransparency = 0.4,
			Visible = false,
		})

		Effects.on("Speed", showSpeed)
		Effects.on("Heal", function(data: { userId: number })
			local healed = Players:GetPlayerByUserId(data.userId)
			local root = healed and healed.Character and healed.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				burst(root.Position, Color3.fromHex("86EFAC"))
				if healed == player then
					Interface.notice(`+{Config.Items.apple.Heal} health`, "86EFAC")
				end
			end
		end)
		Effects.on("PearlThrow", showPearl)
		Effects.on("PearlEnd", function(data: { id: number, position: Vector3? })
			removePearl(data.id)
			if data.position then
				burst(data.position, PEARL_COLOR)
			end
		end)
	end,
}
