--!strict
-- The trail each player wears, made on this client only. Ten times a second it looks at who is running:
-- everything else (new character, changed trail, ghost, leaving) falls out of that same check.
-- Ghosts have no character (see GhostLife), so they never have a trail.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared:WaitForChild("Cosmetics"))
local TrailShow = require(Shared.Rules.TrailShow)

local PUFF = "rbxasset://textures/particles/smoke_main.dds"
local GLINT = "rbxasset://textures/particles/sparkles_main.dds"

type Rig = {
	id: string,
	root: BasePart,
	at: Vector3,
	on: boolean,
	made: { Instance },
	trails: { Trail },
	emitters: { ParticleEmitter },
}

local me = Players.LocalPlayer
local rigs: { [Player]: Rig } = {}

local function colors(list: { string }): ColorSequence
	local points = {}
	for index, hex in list do
		local time = if #list == 1 then 0 else (index - 1) / (#list - 1)
		table.insert(points, ColorSequenceKeypoint.new(time, Color3.fromHex(hex)))
	end
	if #points == 1 then
		return ColorSequence.new(points[1].Value)
	end
	return ColorSequence.new(points)
end

local function build(item: any, root: BasePart, humanoid: Humanoid): Rig
	local rig: Rig =
		{ id = item.Id, root = root, at = root.Position, on = false, made = {}, trails = {}, emitters = {} }
	local feet = -(humanoid.HipHeight + root.Size.Y / 2)

	local function attach(position: Vector3): Attachment
		local attachment = Instance.new("Attachment")
		attachment.Name = "CosmeticTrail"
		attachment.Position = position
		attachment.Parent = root
		table.insert(rig.made, attachment)
		return attachment
	end

	local ribbon = item.Ribbon
	if ribbon then
		for _, side in ribbon.Sides do
			local trail = Instance.new("Trail")
			trail.Attachment0 = attach(Vector3.new(side, feet + 0.15, 0.3))
			trail.Attachment1 = attach(Vector3.new(side, feet + 0.15 + ribbon.Width, 0.3))
			trail.Color = colors(ribbon.Colors)
			trail.Transparency = NumberSequence.new(0.35, 1)
			trail.WidthScale = NumberSequence.new(1, 0.2)
			trail.Lifetime = ribbon.Seconds
			trail.FaceCamera = true
			trail.LightEmission = 0.2
			trail.Enabled = false
			trail.Parent = root
			table.insert(rig.made, trail)
			table.insert(rig.trails, trail)
		end
	end

	local specks = item.Specks
	if specks then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = if specks.Soft then PUFF else GLINT
		emitter.Color = colors(specks.Colors)
		emitter.Size = NumberSequence.new(specks.Size, specks.Size * 0.3)
		emitter.Transparency = NumberSequence.new(0.35, 1)
		emitter.Lifetime = NumberRange.new(specks.Seconds * 0.6, specks.Seconds)
		emitter.Rate = specks.Rate
		emitter.Speed = NumberRange.new(0, 0.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, specks.Rise * 2, 0)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.LightEmission = 0.2
		emitter.Enabled = false
		emitter.Parent = attach(Vector3.new(0, feet + 0.4, 0.4))
		table.insert(rig.emitters, emitter)
	end
	return rig
end

local function drop(player: Player)
	local rig = rigs[player]
	if rig then
		rigs[player] = nil
		for _, instance in rig.made do
			instance:Destroy()
		end
	end
end

local function switch(rig: Rig, on: boolean)
	if rig.on ~= on then
		rig.on = on
		for _, trail in rig.trails do
			trail.Enabled = on
		end
		for _, emitter in rig.emitters do
			emitter.Enabled = on
		end
	end
end

-- Takes away what is already in the air, for when it would point at someone.
local function wipe(rig: Rig)
	for _, trail in rig.trails do
		trail:Clear()
	end
	for _, emitter in rig.emitters do
		emitter:Clear()
	end
end

local function check(player: Player, eye: Vector3)
	local item = Cosmetics.worn(player, "trail")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (item and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		drop(player)
		return
	end

	local rig = rigs[player]
	local distance = (root.Position - eye).Magnitude
	if not rig or rig.id ~= item.Id or rig.root ~= root then
		drop(player)
		if distance > TrailShow.Range then
			return
		end
		rig = build(item, root, humanoid)
		rigs[player] = rig
	end
	local current = rig :: Rig

	local head = (character :: Model):FindFirstChild("Head")
	local fade = 0
	if head and head:IsA("BasePart") then
		-- Our own head is faded by the camera in first person, which hides us from nobody.
		fade = if player == me then head.Transparency else math.max(head.Transparency, head.LocalTransparencyModifier)
	end
	if fade >= 0.5 or TrailShow.jumped(current.at, root.Position) then
		switch(current, false)
		wipe(current)
	else
		switch(current, TrailShow.moving(root.AssemblyLinearVelocity, distance, fade))
	end
	current.at = root.Position
end

local Trail = {}

function Trail.start()
	Players.PlayerRemoving:Connect(drop)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		local camera = workspace.CurrentCamera
		if waited < TrailShow.CheckSeconds or not camera then
			return
		end
		waited = 0
		for _, player in Players:GetPlayers() do
			check(player, camera.CFrame.Position)
		end
	end)
end

return Trail
