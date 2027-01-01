--!strict
-- Dresses up the plain ghost that GhostLife builds: a paler body, a wispy tail, little arms, round eyes,
-- a mouth and a soft glow. Also writes the team on the model, so clients can hide it from enemies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Signals = require(script.Parent.Parent.Signals)

local PALE = 0.45 -- how far the team colour is washed out towards white
local DARK = Color3.fromHex("0F172A")
local TAIL = { -- size, then offset from the root
	{ 1.1, Vector3.new(0, -1.55, 0.2) },
	{ 0.75, Vector3.new(0, -2.15, 0.6) },
	{ 0.45, Vector3.new(0, -2.5, 1.05) },
}

local function teamColor(team: string): Color3
	for _, info in Config.Teams do
		if info.Id == team then
			return Color3.fromHex(info.Color)
		end
	end
	return Color3.new(1, 1, 1)
end

local function oval(part: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end

local function dress(model: Model, root: BasePart, team: string)
	local color = teamColor(team)
	local pale = color:Lerp(Color3.new(1, 1, 1), PALE)

	local function add(name: string, size: Vector3, offset: Vector3, tint: Color3, transparency: number)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = root.CFrame * CFrame.new(offset)
		part.Color = tint
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = transparency
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		oval(part)
		part.Parent = model
	end

	local tail = 0
	for _, child in model:GetChildren() do
		if not child:IsA("BasePart") or child == root then
			continue
		end
		local part = child :: BasePart
		if part.Name == "Eye" then
			part.Size = Vector3.new(0.45, 0.7, 0.3)
			part.Color = DARK
			part.Transparency = 0.05
			oval(part)
			continue
		end
		part.Color = pale
		part.Transparency = 0.35
		if part.Name == "Wisp" and TAIL[tail + 1] then
			tail += 1
			local shape = TAIL[tail]
			part.Size = Vector3.one * shape[1] :: number
			part.CFrame = root.CFrame * CFrame.new(shape[2] :: Vector3)
		end
	end
	add("Mouth", Vector3.new(0.4, 0.5, 0.3), Vector3.new(0, 0.45, -1.2), DARK, 0.05)
	for _, side in { -1, 1 } do
		add("Arm", Vector3.new(0.9, 0.55, 0.55), Vector3.new(side * 1.45, -0.1, -0.35), pale, 0.35)
	end

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = root

	-- Motes in the team colour that are left behind as the ghost flies.
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(color)
	motes.LightEmission = 0.6
	motes.Size = NumberSequence.new(0.5, 0)
	motes.Transparency = NumberSequence.new(0.3, 1)
	motes.Lifetime = NumberRange.new(0.5, 1)
	motes.Speed = NumberRange.new(0.3, 1)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Rate = 10
	motes.Parent = root
end

local GhostLook = {}

function GhostLook.start()
	Signals.Step.on(function()
		for _, ghost in Ghosts.all() do
			local model = ghost.root.Parent
			if model and model:IsA("Model") and not model:GetAttribute("Team") then
				model:SetAttribute("Team", ghost.team)
				dress(model, ghost.root, ghost.team)
			end
		end
	end)
end

return GhostLook
