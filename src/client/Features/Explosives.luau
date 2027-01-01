--!strict
-- Hotbar use for TNT and fireballs, and how their bursts look, sound and shake the view.
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Controls = require(script.Parent.Parent.Controls)
local Effects = require(script.Parent.Parent.Effects)
local State = require(script.Parent.Parent.State)

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local SHAKE_RANGE = 45
local SHAKE_SECONDS = 0.35

local shakeLeft, shakeSize = 0, 0

local function ghostPart(size: Vector3, position: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material
	part.Color = color
	part.Size = size
	part.Position = position
	return part
end

-- A ring that races outwards, and for TNT some dark chunks thrown clear. Drawn only: nothing has physics.
local function debris(data: { position: Vector3, radius: number, kind: string })
	local ring = ghostPart(Vector3.new(0.3, 2, 2), data.position, Color3.fromHex("FFF7ED"), Enum.Material.Neon)
	ring.Shape = Enum.PartType.Cylinder
	ring.CFrame = CFrame.new(data.position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.35
	ring.Parent = workspace
	local wide = data.radius * 2.2
	TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.1, wide, wide),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.5)
	if data.kind ~= "tnt" then
		return
	end
	for i = 1, 10 do
		local angle = (i + math.random()) * math.pi / 5
		local away = Vector3.new(math.cos(angle), 0, math.sin(angle)) * data.radius * (0.6 + math.random() * 0.6)
		local chunk = ghostPart(
			Vector3.one * (0.5 + math.random() * 0.6),
			data.position,
			Color3.fromHex(if i % 3 == 0 then "F97316" else "292524"),
			if i % 3 == 0 then Enum.Material.Neon else Enum.Material.Slate
		)
		chunk.Parent = workspace
		local peak = data.position + away / 2 + Vector3.new(0, 3 + math.random() * 4, 0)
		local rise = TweenService:Create(chunk, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
			Position = peak,
			Orientation = Vector3.new(math.random(-180, 180), math.random(-180, 180), 0),
		})
		rise.Completed:Once(function()
			TweenService:Create(chunk, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = data.position + away - Vector3.new(0, 1, 0),
				Transparency = 1,
			}):Play()
		end)
		rise:Play()
		Debris:AddItem(chunk, 0.8)
	end
end

local function burst(data: { position: Vector3, radius: number, kind: string })
	local color = Color3.fromHex(if data.kind == "tnt" then "FDBA74" else "F97316")
	local ball = ghostPart(Vector3.one * 2, data.position, color, Enum.Material.Neon)
	ball.Shape = Enum.PartType.Ball

	local flash = Instance.new("PointLight")
	flash.Color = Color3.fromHex("FDBA74")
	flash.Range = data.radius * 3
	flash.Brightness = 6
	flash.Parent = ball
	TweenService:Create(flash, TweenInfo.new(0.4), { Brightness = 0 }):Play()

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.Color = ColorSequence.new(Color3.fromHex("78716C"), Color3.fromHex("44403C"))
	smoke.Transparency = NumberSequence.new(0.35, 1)
	smoke.Size = NumberSequence.new(data.radius * 0.25, data.radius * 0.6)
	smoke.Speed = NumberRange.new(data.radius * 0.5, data.radius)
	smoke.Drag = 3
	smoke.Acceleration = Vector3.new(0, 5, 0)
	smoke.Lifetime = NumberRange.new(0.7, 1.3)
	smoke.RotSpeed = NumberRange.new(-40, 40)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rate = 0
	smoke.Parent = ball

	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARKLE
	sparks.Color = ColorSequence.new(Color3.fromHex("FDE047"), Color3.fromHex("EA580C"))
	sparks.Speed = NumberRange.new(data.radius, data.radius * 3)
	sparks.Lifetime = NumberRange.new(0.25, 0.6)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(1.2, 0)
	sparks.Rate = 0
	sparks.Parent = ball

	local sound = Instance.new("Sound")
	sound.SoundId = BOOM
	sound.SoundGroup = game:GetService("SoundService"):FindFirstChild("Fx_other") :: SoundGroup?
	sound.RollOffMaxDistance = 140
	sound.Parent = ball

	ball.Parent = workspace
	smoke:Emit(if data.kind == "tnt" then 18 else 10)
	sparks:Emit(40)
	sound:Play()
	debris(data)
	TweenService:Create(ball, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * data.radius * 1.4,
		Transparency = 1,
	}):Play()
	Debris:AddItem(ball, 1.6)

	local camera = workspace.CurrentCamera
	if camera and not GuiService.ReducedMotionEnabled then
		local near = 1 - (camera.Focus.Position - data.position).Magnitude / SHAKE_RANGE
		if near > 0 then
			shakeSize = math.max(if shakeLeft > 0 then shakeSize else 0, near)
			shakeLeft = SHAKE_SECONDS
		end
	end
end

-- Runs just after the default camera has placed itself, so the offset never builds up.
local function shake(dt: number)
	local camera = workspace.CurrentCamera
	if shakeLeft <= 0 or not camera or camera.CameraType == Enum.CameraType.Scriptable then
		return
	end
	shakeLeft -= dt
	local angle = math.rad(2) * shakeSize * math.max(shakeLeft, 0) / SHAKE_SECONDS
	camera.CFrame *= CFrame.Angles((math.random() - 0.5) * 2 * angle, (math.random() - 0.5) * 2 * angle, 0)
end

local function dress(part: Instance)
	if part.Name == "TNT" and part:IsA("BasePart") then
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.CanvasSize = Vector2.new(100, 100)
			local band = Instance.new("TextLabel")
			band.Size = UDim2.fromScale(1, 0.4)
			band.Position = UDim2.fromScale(0, 0.3)
			band.BorderSizePixel = 0
			band.BackgroundColor3 = Color3.fromHex("FAFAF9")
			band.TextColor3 = Color3.fromHex("1C1917")
			band.Font = Enum.Font.GothamBlack
			band.TextScaled = true
			band.Text = "TNT"
			band.Parent = gui
			gui.Parent = part
		end
		local tip = Instance.new("Attachment")
		tip.Position = Vector3.new(0, part.Size.Y / 2 + 0.3, 0)
		tip.Parent = part
		local fuse = Instance.new("ParticleEmitter")
		fuse.Texture = SPARKLE
		fuse.Color = ColorSequence.new(Color3.fromHex("FEF08A"), Color3.fromHex("F97316"))
		fuse.LightEmission = 1
		fuse.Lifetime = NumberRange.new(0.15, 0.35)
		fuse.Speed = NumberRange.new(2, 5)
		fuse.SpreadAngle = Vector2.new(60, 60)
		fuse.Size = NumberSequence.new(0.5, 0)
		fuse.Rate = 35
		fuse.Parent = tip
	elseif part.Name == "Fireball" then
		local flames = Instance.new("ParticleEmitter")
		flames.Texture = FIRE
		flames.Color = ColorSequence.new(Color3.fromHex("FDBA74"), Color3.fromHex("DC2626"))
		flames.Lifetime = NumberRange.new(0.2, 0.4)
		flames.Speed = NumberRange.new(0, 1)
		flames.Size = NumberSequence.new(1.6, 0)
		flames.Rate = 60
		flames.Parent = part
	end
end

return {
	start = function()
		for _, id in { "tnt", "fireball" } do
			Controls.register(id, {
				cooldown = (Config.Items :: any)[id].Cooldown,
				use = function(root, screen)
					if (State.inventory.items[id] or 0) < 1 then
						return false
					end
					Net.UseItem:FireServer(id, Controls.aimFrom(root.Position, screen))
					return true
				end,
			})
		end
		Effects.on("explosion", burst)
		RunService:BindToRenderStep("ExplosionShake", Enum.RenderPriority.Camera.Value + 1, shake)

		-- Waits off the main thread, so other features aren't held up.
		task.spawn(function()
			local folder = workspace:WaitForChild("Explosives")
			folder.ChildAdded:Connect(dress)
			for _, child in folder:GetChildren() do
				dress(child)
			end
		end)

		Players.LocalPlayer.CharacterAdded:Connect(function()
			shakeLeft = 0
		end)
	end,
}
