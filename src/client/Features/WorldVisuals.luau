--!strict
-- Looks only: sky and lighting, wind over the vents, block debris and the bed burst. Everything is local,
-- and debris and bursts come from fixed pools.
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Effects = require(script.Parent.Parent.Effects)
local Interface = require(script.Parent.Parent.Interface)

local phone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local MAX_DEBRIS = if phone then 36 else 80
local PARTICLES = if phone then 0.5 else 1
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local GRAVITY = Vector3.new(0, -90, 0)

type Chip = { part: Part, velocity: Vector3, spin: CFrame, age: number, life: number, size: number }

local folder = Instance.new("Folder")
folder.Name = "LocalFx"

local idle: { Chip } = {}
local flying: { Chip } = {}
local made = 0
local stepping: RBXScriptConnection? = nil

local function localPart(size: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	return part
end

local function step(dt: number)
	for i = #flying, 1, -1 do
		local chip = flying[i]
		chip.age += dt
		if chip.age >= chip.life then
			chip.part.Parent = nil
			table.remove(flying, i)
			table.insert(idle, chip)
		else
			chip.velocity += GRAVITY * dt
			chip.part.CFrame = (chip.part.CFrame + chip.velocity * dt) * chip.spin
			chip.part.Size = Vector3.one * chip.size * (1 - (chip.age / chip.life) ^ 2)
		end
	end
	if #flying == 0 and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function debris(position: Vector3, color: Color3, material: Enum.Material, count: number, speed: number)
	for _ = 1, count do
		local chip = table.remove(idle)
		if not chip then
			if made >= MAX_DEBRIS then
				break
			end
			made += 1
			chip = {
				part = localPart(Vector3.one),
				velocity = Vector3.zero,
				spin = CFrame.identity,
				age = 0,
				life = 1,
				size = 1,
			}
		end
		local c = chip :: Chip
		c.age, c.life = 0, 0.5 + math.random() * 0.4
		c.size = 0.45 + math.random() * 0.45
		c.velocity = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.2, math.random() - 0.5) * speed
		c.spin = CFrame.Angles(math.random() * 0.2, math.random() * 0.2, math.random() * 0.2)
		c.part.Color = color
		c.part.Material = material
		c.part.Size = Vector3.one * c.size
		c.part.CFrame =
			CFrame.new(position + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2)
		c.part.Parent = folder
		table.insert(flying, c)
	end
	if not stepping and #flying > 0 then
		stepping = RunService.RenderStepped:Connect(step)
	end
end

local function colorOf(kind: string, teamId: string?): (Color3, Enum.Material)
	local info = (Config.Blocks :: any)[kind]
	local color = Color3.fromHex(info.Color)
	if info.TeamColored then
		for _, team in Config.Teams do
			if team.Id == teamId then
				color = Color3.fromHex(team.Color)
			end
		end
	end
	return color, (Enum.Material :: any)[info.Material]
end

local function emitter(parent: Instance, properties: { [string]: any }): ParticleEmitter
	local result = Instance.new("ParticleEmitter")
	result.Rate = 0
	result.LightInfluence = 0
	for name, value in properties do
		(result :: any)[name] = value
	end
	result.Parent = parent
	return result
end

-- Two bursts are enough: beds only break four times a match, and a collapse reuses them.
local bursts: { { part: Part, sparks: ParticleEmitter, puff: ParticleEmitter, flash: PointLight } } = {}
local nextBurst = 0

local function buildBursts()
	for _ = 1, 2 do
		local part = localPart(Vector3.one)
		part.Transparency = 1
		local sparks = emitter(part, {
			Texture = SPARKLE,
			Lifetime = NumberRange.new(0.6, 1.2),
			Speed = NumberRange.new(18, 34),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 2,
			Size = NumberSequence.new(1.4, 0),
			LightEmission = 1,
		})
		local puff = emitter(part, {
			Texture = SMOKE,
			Lifetime = NumberRange.new(0.8, 1.4),
			Speed = NumberRange.new(4, 9),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(3, 7),
			Transparency = NumberSequence.new(0.35, 1),
		})
		local flash = Instance.new("PointLight")
		flash.Range = 30
		flash.Brightness = 6
		flash.Enabled = false
		flash.Parent = part
		part.Parent = folder
		table.insert(bursts, { part = part, sparks = sparks, puff = puff, flash = flash })
	end
end

local function fade(instance: Instance, seconds: number, goal: { [string]: any })
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(instance, info, goal):Play()
end

-- A shockwave at the bed and a pillar of light that can be seen from the other islands.
local function blaze(position: Vector3, color: Color3)
	local wave = localPart(Vector3.one * 2)
	wave.Shape = Enum.PartType.Ball
	wave.Material = Enum.Material.Neon
	wave.Color = color
	wave.Transparency = 0.2
	wave.Position = position
	wave.Parent = folder
	fade(wave, 0.6, { Size = Vector3.one * 30, Transparency = 1 })

	local beam = localPart(Vector3.new(90, 2, 2))
	beam.Shape = Enum.PartType.Cylinder
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Transparency = 0.25
	beam.CFrame = CFrame.new(position + Vector3.new(0, 45, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Parent = folder
	fade(beam, 2.5, { Size = Vector3.new(90, 0.2, 0.2), Transparency = 1 })

	task.delay(0.7, wave.Destroy, wave)
	task.delay(2.6, beam.Destroy, beam)
end

local lossBanner: Frame? = nil

-- Losing your own bed is the worst news in a match, so it takes over the screen for a moment.
local function bedLost()
	if lossBanner then
		lossBanner:Destroy()
	end
	local red = Color3.fromHex("B91C1C")
	local flash = Interface.make("Frame", {
		Name = "BedLost",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = red,
		BackgroundTransparency = if GuiService.ReducedMotionEnabled then 1 else 0.45,
		BorderSizePixel = 0,
		Interactable = false,
		ZIndex = 4,
	}, Interface.screen)
	local words = Interface.text(flash, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.new(0.9, 0, 0, 70),
		Text = "YOUR BED IS GONE!\nNo more respawns",
		TextScaled = true,
		TextStrokeTransparency = 0,
		ZIndex = 4,
	})
	Interface.make("UITextSizeConstraint", { MaxTextSize = 30 }, words)
	lossBanner = flash
	fade(flash, 1.2, { BackgroundTransparency = 1 })
	task.delay(2.8, flash.Destroy, flash)
end

local function bedBurst(position: Vector3, teamId: string)
	local color = colorOf("bed", teamId)
	debris(position, color, Enum.Material.Neon, 18, 45)
	blaze(position, color)
	nextBurst = nextBurst % #bursts + 1
	local burst = bursts[nextBurst]
	burst.part.Position = position
	burst.sparks.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	burst.puff.Color = ColorSequence.new(color)
	burst.flash.Color = color
	burst.flash.Enabled = true
	-- Emit on the next frame, after the move and colour have taken effect.
	task.defer(function()
		burst.sparks:Emit(math.floor(40 * PARTICLES))
		burst.puff:Emit(math.floor(12 * PARTICLES))
	end)
	task.delay(0.35, function()
		burst.flash.Enabled = false
	end)
end

local function buildWind()
	for _, child in folder:GetChildren() do
		if child.Name == "Wind" then
			child:Destroy()
		end
	end
	for _, cell in Map.Vents do
		local base = localPart(Vector3.new(Config.CellSize * 0.8, 0.2, Config.CellSize * 0.8))
		base.Name = "Wind"
		base.Transparency = 1
		base.Position = Grid.toWorld(cell) - Vector3.new(0, Config.CellSize / 2 - 0.4, 0)
		emitter(base, {
			Texture = SMOKE,
			Rate = 14 * PARTICLES,
			Lifetime = NumberRange.new(0.8, 1.2),
			Speed = NumberRange.new(16, 24),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(4, 4),
			Size = NumberSequence.new(1.2, 2.6),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.8),
				NumberSequenceKeypoint.new(0.3, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Color = ColorSequence.new(Color3.fromHex("E0F2FE")),
			LightEmission = 0.4,
		})
		emitter(base, {
			Texture = SPARKLE,
			Rate = 8 * PARTICLES,
			Lifetime = NumberRange.new(0.9, 1.3),
			Speed = NumberRange.new(22, 30),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(6, 6),
			Size = NumberSequence.new(0.5, 0),
			Color = ColorSequence.new(Color3.fromHex("BAE6FD")),
			LightEmission = 1,
		})
		base.Parent = folder
	end
end

local function set(instance: Instance, properties: { [string]: any })
	for name, value in properties do
		(instance :: any)[name] = value
	end
end

local function child(parent: Instance, className: string, properties: { [string]: any })
	local instance = parent:FindFirstChildOfClass(className) or Instance.new(className)
	set(instance, properties)
	instance.Parent = parent
end

-- A clear late afternoon high above the clouds.
local function buildSky()
	set(Lighting, {
		ClockTime = 15.6,
		GeographicLatitude = 30,
		Brightness = 2.4,
		Ambient = Color3.fromHex("5B6480"),
		OutdoorAmbient = Color3.fromHex("8C93B0"),
		ColorShift_Top = Color3.fromHex("FFE2B8"),
		EnvironmentDiffuseScale = 0.4,
		EnvironmentSpecularScale = 0.3,
	})
	child(Lighting, "Atmosphere", {
		Density = 0.3,
		Offset = 0.2,
		Color = Color3.fromHex("BFD7F5"),
		Decay = Color3.fromHex("F2B58A"),
		Glare = 0.2,
		Haze = 1.4,
	})
	child(
		Lighting,
		"ColorCorrectionEffect",
		{ Saturation = 0.12, Contrast = 0.06, TintColor = Color3.fromHex("FFF7EC") }
	)
	child(Lighting, "BloomEffect", { Intensity = 0.35, Size = 18, Threshold = 1.6 })
	child(Lighting, "SunRaysEffect", { Intensity = 0.05, Spread = 0.6 })
	child(workspace.Terrain, "Clouds", { Cover = 0.55, Density = 0.65, Color = Color3.fromHex("FFF4E8") })
end

return {
	start = function()
		folder.Parent = workspace
		buildSky()
		buildWind()
		ActiveMap.onChange(buildWind)
		buildBursts()
		Effects.on("FxBlockBroken", function(data)
			local color, material = colorOf(data.kind, data.team)
			debris(data.position, color, material, 7, 26)
		end)
		Effects.on("FxBedHit", function(data)
			-- Feathers and splinters.
			debris(data.position, colorOf("bed", data.team), Enum.Material.Fabric, 5, 24)
			debris(data.position, Color3.new(1, 1, 1), Enum.Material.Fabric, 4, 18)
		end)
		Effects.on("FxBedBroken", function(data)
			if data.mine then
				bedLost()
			end
		end)
		Effects.on("FxBedBurst", function(data)
			bedBurst(data.position, data.team)
		end)
	end,
}
