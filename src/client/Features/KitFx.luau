--!strict
-- What each kit ability looks and sounds like. Only parts, particles and built-in textures; nothing here
-- changes the game.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Effects = require(script.Parent.Parent.Effects)
local SoundFx = require(script.Parent.SoundFx)

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local WIND = Color3.fromHex("BAE6FD")
local MEND = Color3.fromHex("4ADE80")
local FLARE = Color3.fromHex("FB923C")
local THORN = Color3.fromHex("A3E635")
local CLAY = Color3.fromHex("FDE68A")

local marks: { Instance } = {}

local function ghost(size: Vector3, frame: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = frame
	part.Parent = workspace
	return part
end

local function fade(part: Part, seconds: number, goal: { [string]: any })
	goal.Transparency = 1
	TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(part, seconds)
end

-- A flat circle that races out along the floor.
local function ring(position: Vector3, from: number, to: number, color: Color3, seconds: number)
	local frame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	local disc = ghost(Vector3.new(0.15, from, from), frame, color, 0.45)
	disc.Shape = Enum.PartType.Cylinder
	fade(disc, seconds, { Size = Vector3.new(0.15, to, to) })
end

local function burst(position: Vector3, color: Color3, texture: string, count: number, speed: number, size: number)
	local holder = ghost(Vector3.one * 0.2, CFrame.new(position), color, 1)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.6
	emitter.Size = NumberSequence.new(size, 0)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(count)
	Debris:AddItem(holder, 1)
end

local function rootOf(userId: number): BasePart?
	local player = Players:GetPlayerByUserId(userId)
	local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function rampart(data: { blocks: { Vector3 } })
	for _, position in data.blocks do
		local shell = ghost(Vector3.one * 3.1, CFrame.new(position), CLAY, 0.4)
		fade(shell, 0.4, { Size = Vector3.one * 3.8 })
		burst(position - Vector3.new(0, 1.4, 0), CLAY, SMOKE, 3, 5, 1.4)
	end
	SoundFx.play("KitRampart", data.blocks[1])
end

local function gust(data: { userId: number, position: Vector3 })
	local feet = data.position - Vector3.new(0, 2.8, 0)
	ring(feet, 2, 14, WIND, 0.45)
	ring(feet + Vector3.new(0, 1.5, 0), 2, 9, Color3.new(1, 1, 1), 0.55)
	burst(feet, WIND, SMOKE, 16, 14, 2)
	local root = rootOf(data.userId)
	if root then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = SMOKE
		emitter.Color = ColorSequence.new(WIND)
		emitter.Size = NumberSequence.new(1.4, 0.2)
		emitter.Transparency = NumberSequence.new(0.3, 1)
		emitter.Lifetime = NumberRange.new(0.5)
		emitter.Speed = NumberRange.new(1, 2)
		emitter.Rate = 40
		emitter.Parent = root
		task.delay(0.8, function()
			emitter.Enabled = false
			Debris:AddItem(emitter, 0.6)
		end)
	end
	SoundFx.play("KitGust", data.position)
end

local function mend(data: { position: Vector3, radius: number, healed: { number } })
	local floor = data.position - Vector3.new(0, 2.8, 0)
	-- The edge of the ring is the edge of the healing.
	ring(floor, 4, data.radius * 2, MEND, 0.7)
	for _, userId in data.healed do
		local root = rootOf(userId)
		if root then
			burst(root.Position, MEND, SPARKLE, 24, 7, 1)
			local column = ghost(Vector3.new(2.6, 5, 2.6), CFrame.new(root.Position), MEND, 0.6)
			fade(column, 0.6, { CFrame = CFrame.new(root.Position + Vector3.new(0, 4, 0)) })
		end
	end
	SoundFx.play("KitMend", data.position)
end

-- A streak going up and a bright ball at the top, where everybody can see it.
local function flareUp(data: { position: Vector3 })
	local top = data.position + Vector3.new(0, 26, 0)
	local shot = ghost(Vector3.one * 1.2, CFrame.new(data.position + Vector3.new(0, 3, 0)), FLARE, 0)
	shot.Shape = Enum.PartType.Ball
	TweenService:Create(shot, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { CFrame = CFrame.new(top) }):Play()
	Debris:AddItem(shot, 0.5)
	local streak = ghost(Vector3.new(0.3, 24, 0.3), CFrame.new(data.position + Vector3.new(0, 14, 0)), FLARE, 0.3)
	fade(streak, 1.6, { Size = Vector3.new(0.05, 24, 0.05) })
	task.delay(0.5, function()
		local star = ghost(Vector3.one * 2, CFrame.new(top), FLARE, 0.1)
		star.Shape = Enum.PartType.Ball
		fade(star, 1.8, { Size = Vector3.one * 7 })
		burst(top, FLARE, SPARKLE, 40, 20, 1.6)
	end)
	SoundFx.play("KitFlare", data.position)
end

local function clearMarks()
	for _, mark in marks do
		mark:Destroy()
	end
	table.clear(marks)
end

-- Outlines seen through walls, with a pointer overhead. Sent only to the flare's own team.
local function flare(data: { targets: { Instance }, seconds: number })
	for _, character in data.targets do
		local root = character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			continue
		end
		local outline = Instance.new("Highlight")
		outline.Name = "Spotted"
		outline.FillColor = FLARE
		outline.FillTransparency = 0.55
		outline.OutlineColor = Color3.new(1, 1, 1)
		outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		outline.Adornee = character
		outline.Parent = character
		local tag = Instance.new("BillboardGui")
		tag.Name = "SpottedTag"
		tag.Size = UDim2.fromOffset(90, 24)
		tag.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
		tag.AlwaysOnTop = true
		tag.Adornee = root
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 14
		label.TextColor3 = FLARE
		label.TextStrokeTransparency = 0.2
		label.Text = "SPOTTED"
		label.Parent = tag
		tag.Parent = root
		for _, mark in { outline :: Instance, tag } do
			table.insert(marks, mark)
			Debris:AddItem(mark, data.seconds)
		end
	end
end

local function spotted()
	local player = Players.LocalPlayer
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		ring(root.Position - Vector3.new(0, 2.8, 0), 14, 3, FLARE, 0.8)
	end
	SoundFx.play("KitSpotted")
end

local function thorns(data: { position: Vector3 })
	ring(data.position + Vector3.new(0, 0.3, 0), 1, 8, THORN, 0.4)
	burst(data.position, THORN, SMOKE, 8, 6, 1)
	SoundFx.play("KitThorns", data.position)
end

local function thornsHit(data: { position: Vector3 })
	burst(data.position - Vector3.new(0, 2, 0), THORN, SPARKLE, 14, 8, 0.9)
	SoundFx.play("KitThornsHit", data.position)
end

local function thornsBroken(data: { position: Vector3 })
	burst(data.position + Vector3.new(0, 0.5, 0), Color3.fromHex("A16207"), SMOKE, 14, 10, 1.2)
	SoundFx.play("KitThornsBroken", data.position)
end

local KitFx = {}

function KitFx.start()
	Effects.on("Rampart", rampart)
	Effects.on("Gust", gust)
	Effects.on("Mend", mend)
	Effects.on("FlareUp", flareUp)
	Effects.on("Flare", flare)
	Effects.on("Spotted", spotted)
	Effects.on("Thorns", thorns)
	Effects.on("ThornsHit", thornsHit)
	Effects.on("ThornsBroken", thornsBroken)
	Net.MatchState.OnClientEvent:Connect(function(match)
		if match.phase ~= "Playing" then
			clearMarks()
		end
	end)
end

return KitFx
