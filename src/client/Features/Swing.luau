--!strict
-- Arm swings and hit feedback. Nothing here changes gameplay: your own swing plays at once, and the
-- server's "swing" and "hit" effects show everyone else's.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Controls = require(script.Parent.Parent.Controls)
local Effects = require(script.Parent.Parent.Effects)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

-- Shoulder pitch in degrees at each moment: wind up, strike, recover.
local KEYS = { { 0, 60 }, { 0.07, 165 }, { 0.2, 25 }, { 0.32, 0 } }
local FLASH_SECONDS = 0.2

local Swing = {}
local swings: { [Model]: number } = {} -- character to start time

local function shoulder(character: Model): Instance?
	local arm = character:FindFirstChild("RightUpperArm")
	local joint = arm and arm:FindFirstChild("RightShoulder")
	-- Avatars may use either joint type; both have Transform.
	return if joint and (joint:IsA("Motor6D") or joint.ClassName == "AnimationConstraint") then joint else nil
end

local function angleAt(t: number): number
	for i = 2, #KEYS do
		local from, to = KEYS[i - 1], KEYS[i]
		if t <= to[1] then
			return from[2] + (to[2] - from[2]) * (t - from[1]) / (to[1] - from[1])
		end
	end
	return 0
end

local function sound(id: string, speed: number, volume: number, parent: Instance)
	local played = Instance.new("Sound")
	played.SoundId = id
	played.SoundGroup = game:GetService("SoundService"):FindFirstChild("Fx_other") :: SoundGroup?
	played.PlaybackSpeed = speed
	played.Volume = volume
	played.RollOffMaxDistance = 80
	played.Parent = parent
	played:Play()
	task.delay(1.5, played.Destroy, played)
end

function Swing.play(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and shoulder(character)) then
		return
	end
	swings[character] = os.clock()
	sound("rbxasset://sounds/action_jump.mp3", 1.8, 0.35, root)
end

-- Runs after the Animator has posed the joints, so this wins while a swing lasts.
local function pose()
	for character, started in swings do
		local t = os.clock() - started
		local joint = shoulder(character)
		if not joint or t >= KEYS[#KEYS][1] then
			swings[character] = nil
			if joint then
				(joint :: any).Transform = CFrame.identity
			end
		else
			(joint :: any).Transform = CFrame.Angles(math.rad(angleAt(t)), 0, 0)
		end
	end
end

local function flash(character: Model)
	local old = character:FindFirstChild("HitFlash")
	if old then
		old:Destroy()
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "HitFlash"
	highlight.FillColor = Color3.fromHex("EF4444")
	highlight.FillTransparency = 0.35
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = character
	task.delay(FLASH_SECONDS, highlight.Destroy, highlight)
end

local function sparks(position: Vector3)
	local anchor = Instance.new("Part")
	anchor.Name = "HitSpark"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(Color3.fromHex("FDE68A"), Color3.fromHex("F87171"))
	emitter.Size = NumberSequence.new(0.5, 0)
	emitter.Lifetime = NumberRange.new(0.15, 0.3)
	emitter.Speed = NumberRange.new(10, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.LightEmission = 0.8
	emitter.Parent = anchor
	anchor.Parent = workspace
	emitter:Emit(14)
	sound("rbxasset://sounds/action_jump_land.mp3", 1.5, 0.8, anchor)
	task.delay(1, anchor.Destroy, anchor)
end

local function wrap(slot: string)
	local handler = Controls.handlers[slot]
	if not handler then
		return
	end
	Controls.register(slot, {
		cooldown = handler.cooldown,
		use = function(root, screen)
			local result = handler.use(root, screen)
			if result ~= false then
				Swing.play(root.Parent :: Model)
			end
			return result
		end,
	})
end

function Swing.start()
	local player = Players.LocalPlayer
	for _, slot in { "sword", "hammer", "tools" } do
		wrap(slot)
	end

	-- A red wash over the screen when you are the one hit.
	local hurt = Instance.new("Frame")
	hurt.Name = "Hurt"
	hurt.Size = UDim2.fromScale(1, 1)
	hurt.BackgroundColor3 = Color3.fromHex("DC2626")
	hurt.BackgroundTransparency = 1
	hurt.BorderSizePixel = 0
	hurt.ZIndex = 0
	hurt.Parent = Interface.screen

	Effects.on("swing", function(data: { userId: number })
		local other = Players:GetPlayerByUserId(data.userId)
		if other and other ~= player and other.Character then
			Swing.play(other.Character)
		end
	end)
	Effects.on("hit", function(data: { character: Model?, position: Vector3, attacker: number?, victim: number })
		-- The character is nil if it isn't streamed in here.
		if data.character and data.character.Parent then
			flash(data.character)
		end
		if data.victim == player.UserId then
			hurt.BackgroundTransparency = 0.7
			TweenService:Create(hurt, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		end
		sparks(data.position)
	end)

	-- The server assumes the sword after a match starts, so say again what is selected.
	player.CharacterAdded:Connect(function()
		Net.Equip:FireServer(State.selected)
	end)

	RunService.PreSimulation:Connect(pose)
end

return Swing
