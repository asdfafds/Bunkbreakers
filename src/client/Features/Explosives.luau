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
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local SHAKE_RANGE = 45
local SHAKE_SECONDS = 0.35

local shakeLeft, shakeSize = 0, 0

local function burst(data: { position: Vector3, radius: number, kind: string })
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	ball.Material = Enum.Material.Neon
	ball.Color = Color3.fromHex(if data.kind == "tnt" then "FDBA74" else "F97316")
	ball.Size = Vector3.one * 2
	ball.Position = data.position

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
	sparks:Emit(40)
	sound:Play()
	TweenService:Create(ball, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * data.radius * 1.4,
		Transparency = 1,
	}):Play()
	Debris:AddItem(ball, 1.5)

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
	if part.Name == "Fireball" then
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
