--!strict
-- Sky and light from the map's Look, eased over when the map changes, and a few motes drifting around the
-- camera. Everything is local and only for looks.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ActiveMap = require(Shared.Maps.Active)
local Look = require(Shared.Rules.Look)

local BLEND_SECONDS = 2
local TEXTURES = {
	sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
}
local VOLUME = Vector3.new(70, 40, 70)

local phone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

type Goal = { instance: any, name: string, value: any }

local atmosphere: Atmosphere, correction: ColorCorrectionEffect, bloom: BloomEffect
local sunRays: SunRaysEffect, sky: Sky, clouds: Clouds
local holder: Part, emitter: ParticleEmitter
local blending: RBXScriptConnection? = nil
local following: RBXScriptConnection? = nil

local function child(parent: Instance, className: string): any
	local instance = parent:FindFirstChildOfClass(className)
	if not instance then
		instance = Instance.new(className) :: any
		(instance :: any).Parent = parent
	end
	return instance
end

local function goalsFor(look: Look.Settings): { Goal }
	local goals: { Goal } = {}
	local function add(instance: any, name: string, value: any)
		table.insert(goals, { instance = instance, name = name, value = value })
	end
	local hex = Color3.fromHex
	add(Lighting, "Brightness", look.Brightness)
	add(Lighting, "ExposureCompensation", look.Exposure)
	add(Lighting, "Ambient", hex(look.Ambient))
	add(Lighting, "OutdoorAmbient", hex(look.OutdoorAmbient))
	add(Lighting, "ColorShift_Top", hex(look.SunColor))
	add(atmosphere, "Density", look.Density)
	add(atmosphere, "Haze", look.Haze)
	add(atmosphere, "Glare", look.Glare)
	add(atmosphere, "Color", hex(look.Air))
	add(atmosphere, "Decay", hex(look.Decay))
	add(correction, "TintColor", hex(look.Tint))
	add(bloom, "Threshold", look.BloomThreshold)
	add(sunRays, "Intensity", look.SunRays)
	add(clouds, "Cover", look.CloudCover)
	add(clouds, "Color", hex(look.CloudColor))
	return goals
end

local function stopBlending()
	if blending then
		blending:Disconnect()
		blending = nil
	end
end

local function applyLook(seconds: number)
	stopBlending()
	local look = Look.resolve(ActiveMap.Map.Look)
	local goals = goalsFor(look)
	-- The star count can only be swapped, not eased.
	sky.StarCount = look.Stars
	local clock = Lighting.ClockTime
	if seconds <= 0 then
		Lighting.ClockTime = look.ClockTime
		for _, goal in goals do
			goal.instance[goal.name] = goal.value
		end
		return
	end
	local from = {}
	for i, goal in goals do
		from[i] = goal.instance[goal.name]
	end
	local elapsed = 0
	blending = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		local alpha = math.min(1, elapsed / seconds)
		Lighting.ClockTime = Look.clockBetween(clock, look.ClockTime, alpha)
		for i, goal in goals do
			local start = from[i]
			goal.instance[goal.name] = if type(start) == "number"
				then start + (goal.value - start) * alpha
				else start:Lerp(goal.value, alpha)
		end
		if alpha >= 1 then
			stopBlending()
		end
	end)
end

local function qualityLevel(): number
	local ok, level = pcall(function()
		return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel.Value
	end)
	return if ok then level else 0
end

local function follow()
	local camera = workspace.CurrentCamera
	if camera then
		holder.CFrame = CFrame.new(camera.CFrame.Position)
	end
end

local function applyMotes()
	local motes = Look.motesFor(ActiveMap.Map.Id)
	emitter.Enabled = false
	emitter:Clear()
	if following then
		following:Disconnect()
		following = nil
	end
	if not motes then
		return
	end
	emitter.Texture = TEXTURES[motes.Texture]
	emitter.Color = ColorSequence.new(Color3.fromHex(motes.Color))
	emitter.Size = NumberSequence.new(motes.Size)
	-- Fade in and out, so none pop into sight.
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, motes.Transparency),
		NumberSequenceKeypoint.new(0.8, motes.Transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Rate = motes.Rate * Look.rateScale(phone, qualityLevel())
	emitter.Lifetime = NumberRange.new(motes.Lifetime * 0.75, motes.Lifetime)
	emitter.Speed = NumberRange.new(motes.Speed * 0.6, motes.Speed)
	emitter.EmissionDirection = if motes.Rise then Enum.NormalId.Top else Enum.NormalId.Bottom
	emitter.SpreadAngle = Vector2.new(motes.Spread, motes.Spread)
	emitter.Acceleration = Vector3.new(motes.Drift[1], motes.Drift[2], motes.Drift[3])
	emitter.LightEmission = motes.Glow
	follow()
	following = RunService.RenderStepped:Connect(follow)
	emitter.Enabled = true
end

local function build()
	Lighting.GeographicLatitude = 30
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.3
	atmosphere = child(Lighting, "Atmosphere")
	atmosphere.Offset = 0.2
	correction = child(Lighting, "ColorCorrectionEffect")
	correction.Saturation = 0.12
	correction.Contrast = 0.06
	bloom = child(Lighting, "BloomEffect")
	bloom.Intensity = 0.35
	bloom.Size = 18
	sunRays = child(Lighting, "SunRaysEffect")
	sunRays.Spread = 0.6
	sky = child(Lighting, "Sky")
	clouds = child(workspace.Terrain, "Clouds")
	clouds.Density = 0.65

	holder = Instance.new("Part")
	holder.Name = "AmbientMotes"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = VOLUME
	emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Parent = holder
	holder.Parent = workspace
end

return {
	start = function()
		build()
		applyLook(0)
		applyMotes()
		ActiveMap.onChange(function()
			applyLook(BLEND_SECONDS)
			applyMotes()
		end)
	end,
}
