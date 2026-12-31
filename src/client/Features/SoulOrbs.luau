--!strict
-- Draws the soul orbs. The server only sends them to ghosts; this shows whatever it was last told.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local OrbPath = require(Shared.Rules.OrbPath)
local Effects = require(script.Parent.Parent.Effects)

local COLOR = Color3.fromHex("A5F3FC")

type Shown = { part: Part, path: OrbPath.Path, start: number }

local region = OrbPath.region(Map.Bounds, Config.CellSize)
ActiveMap.onChange(function()
	region = OrbPath.region(Map.Bounds, Config.CellSize)
end)
local shown: { [number]: Shown } = {}
local folder: Folder
local drawing: RBXScriptConnection? = nil

local function place(orb: Shown)
	local x, y, z = OrbPath.at(orb.path, workspace:GetServerTimeNow() - orb.start)
	orb.part.Position = Vector3.new(x, y, z)
end

local function ball(): (Part, ParticleEmitter)
	local part = Instance.new("Part")
	part.Name = "SoulOrb"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 2.2
	part.Material = Enum.Material.Neon
	part.Color = COLOR
	part.Transparency = 0.15
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false -- must never block aiming or block placement
	part.CanTouch = false
	part.CastShadow = false

	local light = Instance.new("PointLight")
	light.Color = COLOR
	light.Range = 12
	light.Brightness = 2
	light.Parent = part

	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(COLOR)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.7, 0)
	sparks.Transparency = NumberSequence.new(0.2, 1)
	sparks.Lifetime = NumberRange.new(0.6, 1.2)
	sparks.Speed = NumberRange.new(0.5, 1.5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 8
	sparks.Parent = part
	return part, sparks
end

-- The collected orb bursts where it was.
local function burst(position: Vector3)
	local part, sparks = ball()
	part.Position = position
	part.Transparency = 1
	sparks.Rate = 0
	sparks.Speed = NumberRange.new(6, 12)
	sparks.Parent = part
	part.Parent = folder
	sparks:Emit(24)
	task.delay(1.5, function()
		part:Destroy()
	end)
end

local function show(data: { orbs: { { id: number, seed: number, start: number } }, taken: number? })
	local wanted: { [number]: boolean } = {}
	for _, info in data.orbs do
		wanted[info.id] = true
		if not shown[info.id] then
			local orb = { part = (ball()), path = OrbPath.new(region, info.seed), start = info.start }
			place(orb)
			orb.part.Parent = folder
			shown[info.id] = orb
		end
	end
	for id, orb in shown do
		if not wanted[id] then
			if id == data.taken then
				burst(orb.part.Position)
			end
			orb.part:Destroy()
			shown[id] = nil
		end
	end

	if next(shown) and not drawing then
		drawing = RunService.RenderStepped:Connect(function()
			for _, orb in shown do
				place(orb)
			end
		end)
	elseif not next(shown) and drawing then
		drawing:Disconnect()
		drawing = nil
	end
end

return {
	start = function()
		folder = Instance.new("Folder")
		folder.Name = "SoulOrbs"
		folder.Parent = workspace
		Effects.on("SoulOrbs", show)
	end,
}
