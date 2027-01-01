--!strict
-- Arm swings and hit feedback. Nothing here changes gameplay: your own swing plays at once, and the
-- server's "swing" and "hit" effects show those of other players and bots.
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

-- What is turned to swing. A player's shoulder joint is posed through its Transform. A practice bot has no
-- shoulder joint, so the welds of its arm and sword turn about the point where the shoulder would be.
type Turned = { weld: Weld, rest: CFrame }
type Arm = { joint: Instance?, welds: { Turned } }
local arms: { [Model]: Arm } = {}
local BOT_SHOULDER = CFrame.new(1.45, 0.8, 0)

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

local function botArm(bot: Model): Arm?
	local welds: { Turned } = {}
	for _, part in bot:GetChildren() do
		local weld = part:FindFirstChildOfClass("Weld")
		if weld and (part.Name == "Sword" or (part.Name == "Arm" and weld.C0.X > 0)) then
			table.insert(welds, { weld = weld, rest = weld.C0 })
		end
	end
	return if #welds > 0 then { joint = nil, welds = welds } else nil
end

local function lower(character: Model)
	local arm = arms[character]
	if arm then
		arms[character] = nil
		if arm.joint then
			(arm.joint :: any).Transform = CFrame.identity -- the Animator takes it from here
		end
		for _, piece in arm.welds do
			piece.weld.C0 = piece.rest
		end
	end
	swings[character] = nil
end

function Swing.play(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local joint = shoulder(character)
	local arm = arms[character]
	if not arm or arm.joint ~= joint then
		-- Kept from the first swing, so that one begun during another doesn't take a raised arm for rest.
		local made: Arm? = if joint then nil else botArm(character)
		if joint then
			made = { joint = joint, welds = {} } :: Arm
		end
		if not made then
			return
		end
		arms[character] = made :: Arm
	end
	swings[character] = os.clock()
	sound("rbxasset://sounds/action_jump.mp3", 1.8, 0.35, root)
end

local function pose()
	for character, started in swings do
		local t = os.clock() - started
		local arm = arms[character]
		local joint = shoulder(character)
		if not (arm and character.Parent and joint == arm.joint) or t >= KEYS[#KEYS][1] then
			lower(character)
			continue
		end
		local turn = CFrame.Angles(math.rad(angleAt(t)), 0, 0)
		if joint then
			-- Set outright, so that the swing looks the same while walking or jumping.
			(joint :: any).Transform = turn
		end
		for _, piece in arm.welds do
			piece.weld.C0 = BOT_SHOULDER * turn * BOT_SHOULDER:Inverse() * piece.rest
		end
	end
end

-- First person hides your whole body, so the arm and what it holds are shown while they swing. This has to
-- run after the camera scripts, which do the hiding.
local revealed: { BasePart } = {}
local SWINGING = { "RightUpperArm", "RightLowerArm", "RightHand", "HeldItem" }

local function reveal()
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head")
	local inside = head ~= nil and (head :: BasePart).LocalTransparencyModifier > 0.9
	if character and inside and swings[character] then
		table.clear(revealed)
		for _, name in SWINGING do
			local found = character:FindFirstChild(name)
			if not found then
				continue
			end
			for _, part in if found:IsA("Model") then found:GetChildren() else { found } do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 0
					table.insert(revealed, part)
				end
			end
		end
	elseif #revealed > 0 then
		-- The camera scripts don't hide again what they think is still hidden.
		if inside then
			for _, part in revealed do
				part.LocalTransparencyModifier = 1
			end
		end
		table.clear(revealed)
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

	Effects.on("swing", function(data: { userId: number?, bot: Model? })
		if data.bot then
			Swing.play(data.bot)
			return
		end
		local other = data.userId and Players:GetPlayerByUserId(data.userId)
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

	-- Under Server Authority a joint only moves when it is posed inside the simulation step; PreSimulation
	-- is enough for the bots' welds.
	RunService:BindToSimulation(pose)
	RunService.PreSimulation:Connect(pose)
	RunService:BindToRenderStep("SwingReveal", Enum.RenderPriority.Last.Value, reveal)
end

return Swing
