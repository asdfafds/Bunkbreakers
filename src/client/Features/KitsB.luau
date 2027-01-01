--!strict
-- Sights and sounds for the Trestle, Stalwart and Quartermaster abilities. Looks only.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Effects = require(script.Parent.Parent.Effects)
local SoundFx = require(script.Parent.SoundFx)

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local PLATES = 6

type Guard = { plates: { Part }, ends: number }

local guards: { [number]: Guard } = {}
local following: RBXScriptConnection? = nil

local function localPart(size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Size = size
	part.Color = color
	return part
end

local function fade(part: Part, seconds: number, goal: { [string]: any })
	TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Quad), goal):Play()
	task.delay(seconds, part.Destroy, part)
end

local function sparks(position: Vector3, color: Color3, count: number, speed: number)
	local anchor = localPart(Vector3.one, color)
	anchor.Transparency = 1
	anchor.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE
	emitter.Rate = 0
	emitter.Color = ColorSequence.new(color)
	emitter.Lifetime = NumberRange.new(0.3, 0.6)
	emitter.Speed = NumberRange.new(speed * 0.6, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(0.8, 0)
	emitter.LightEmission = 1
	emitter.Parent = anchor
	anchor.Parent = workspace
	task.defer(function()
		emitter:Emit(count)
	end)
	task.delay(0.8, anchor.Destroy, anchor)
end

local function rootOf(userId: number): BasePart?
	local player = Players:GetPlayerByUserId(userId)
	local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Hazard-yellow slats that slam down on each new block, nearest first.
local function catwalk(data: { cells: { Vector3 } })
	local yellow = Color3.fromHex("FACC15")
	for i, cell in data.cells do
		task.delay((i - 1) * 0.06, function()
			local top = cell + Vector3.new(0, 1.6, 0)
			local slat = localPart(Vector3.new(3.1, 0.2, 3.1), yellow)
			slat.Transparency = 0.2
			slat.Position = top + Vector3.new(0, 2, 0)
			slat.Parent = workspace
			fade(slat, 0.7, { Position = top, Transparency = 1 })
			sparks(top, yellow, 5, 8)
			if i == 1 then
				SoundFx.play("Catwalk", cell)
			end
		end)
	end
end

local function dropGuard(userId: number)
	local guard = guards[userId]
	if guard then
		guards[userId] = nil
		for _, plate in guard.plates do
			plate:Destroy()
		end
	end
end

-- A ring of steel plates turning around the guarded player.
local function follow()
	local now = os.clock()
	for userId, guard in table.clone(guards) do
		local root = rootOf(userId)
		if not root or now >= guard.ends then
			dropGuard(userId)
		else
			for i, plate in guard.plates do
				local turn = CFrame.Angles(0, i / PLATES * math.pi * 2 + now * 2, 0)
				plate.CFrame = CFrame.new(root.Position) * turn * CFrame.new(0, -0.3, -2.6)
			end
		end
	end
	if not next(guards) and following then
		following:Disconnect()
		following = nil
	end
end

local function brace(data: { userId: number, seconds: number })
	dropGuard(data.userId)
	local root = rootOf(data.userId)
	if not root then
		return
	end
	local plates = {}
	for _ = 1, PLATES do
		local plate = localPart(Vector3.new(1.8, 2.6, 0.2), Color3.fromHex("93C5FD"))
		-- Opaque neon plates glared white and hid the team colour under them.
		plate.Material = Enum.Material.SmoothPlastic
		plate.Transparency = 0.65
		plate.Parent = workspace
		table.insert(plates, plate)
	end
	guards[data.userId] = { plates = plates, ends = os.clock() + data.seconds }
	following = following or RunService.RenderStepped:Connect(follow)
	follow()
	SoundFx.play("BraceUp", root.Position)
end

local function braceEnd(data: { userId: number, how: string })
	dropGuard(data.userId)
	local root = rootOf(data.userId)
	if root and data.how == "blocked" then
		sparks(root.Position, Color3.fromHex("DBEAFE"), 24, 18)
		SoundFx.play("BraceBlock", root.Position)
	elseif root and data.how == "broken" then
		sparks(root.Position, Color3.fromHex("F87171"), 30, 24)
		SoundFx.play("BraceBreak", root.Position)
	end
end

local function coin(data: { userId: number, position: Vector3 })
	local disc = localPart(Vector3.new(0.15, 0.8, 0.8), Color3.fromHex("E5E7EB"))
	disc.Shape = Enum.PartType.Cylinder
	local from = data.position + Vector3.new(0, 3, 0)
	disc.CFrame = CFrame.new(from)
	disc.Parent = workspace
	fade(
		disc,
		0.7,
		{ CFrame = CFrame.new(from + Vector3.new(0, 2, 0)) * CFrame.Angles(0, math.pi, 0), Transparency = 1 }
	)
	if data.userId == Players.LocalPlayer.UserId then
		SoundFx.play("PennantPay", data.position)
	end
end

return {
	start = function()
		Effects.on("KitCatwalk", catwalk)
		Effects.on("KitBrace", brace)
		Effects.on("KitBraceEnd", braceEnd)
		Effects.on("KitPennantUp", function(data)
			sparks(data.position + Vector3.new(0, 4, 0), Color3.fromHex("FDE68A"), 20, 12)
			SoundFx.play("PennantUp", data.position)
		end)
		Effects.on("KitPennantPay", coin)
		Effects.on("KitPennantHit", function(data)
			sparks(data.position, Color3.fromHex("FDBA74"), 10, 12)
			SoundFx.play("PennantHit", data.position)
		end)
		Effects.on("KitPennantFall", function(data)
			if data.how == "cut" then
				sparks(data.position, Color3.fromHex("F87171"), 24, 16)
				SoundFx.play("PennantCut", data.position)
			else
				sparks(data.position, Color3.fromHex("D1D5DB"), 8, 6)
			end
		end)
	end,
}
