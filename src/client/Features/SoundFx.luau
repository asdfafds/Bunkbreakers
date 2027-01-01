--!strict
-- Plays src/shared/SoundBook. A fixed pool of Sound instances caps how many can be heard at once.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local SoundBook = require(Shared.SoundBook)
local Effects = require(script.Parent.Parent.Effects)
local Interface = require(script.Parent.Parent.Interface)

local SoundFx = {}

type Voice = { sound: Sound, anchor: Attachment, busyUntil: number, priority: number, use: number }

local phone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local MAX_VOICES = if phone then 12 else 20

local voices: { Voice } = {}
local groups: { [string]: SoundGroup } = {}
local lastPlayed: { [string]: number } = {}
local muted = false -- lasts until you leave
local uses = 0

local function make(className: string, properties: { [string]: any }, parent: Instance): any
	local instance = Instance.new(className)
	for name, value in properties do
		(instance :: any)[name] = value
	end
	instance.Parent = parent
	return instance
end

-- Effects live on groups, so pooled sounds only need to change group.
local function buildGroups()
	local function group(name: string): SoundGroup
		local result = make("SoundGroup", { Name = "Fx_" .. name, Volume = 1 }, SoundService)
		groups[name] = result
		return result
	end
	group("plain")
	group("other") -- sounds made outside this file
	make("EqualizerSoundEffect", { LowGain = 6, MidGain = -2, HighGain = -18 }, group("deep"))
	make("EqualizerSoundEffect", { LowGain = -18, MidGain = 0, HighGain = 4 }, group("bright"))
	make("ReverbSoundEffect", { DecayTime = 1.4, DryLevel = 0, WetLevel = -9 }, group("hall"))
	local crunch = group("crunch")
	make("DistortionSoundEffect", { Level = 0.55 }, crunch)
	make("EqualizerSoundEffect", { LowGain = 0, MidGain = 0, HighGain = -8 }, crunch)
	local air = group("air")
	make("EqualizerSoundEffect", { LowGain = -10, MidGain = 0, HighGain = 2 }, air)
	make("ChorusSoundEffect", { Depth = 0.6, Mix = 0.5, Rate = 1.5 }, air)
end

-- A free voice, or the least important busy one if the new sound matters more.
local function claim(priority: number): Voice?
	local now = os.clock()
	local weakest: Voice? = nil
	for _, voice in voices do
		if voice.busyUntil <= now then
			return voice
		end
		if not weakest or voice.priority < weakest.priority then
			weakest = voice
		end
	end
	if #voices < MAX_VOICES then
		local anchor = make("Attachment", { Name = "FxVoice" }, workspace.Terrain)
		local sound = make("Sound", { Name = "Fx" }, SoundService)
		local voice = { sound = sound, anchor = anchor, busyUntil = 0, priority = 0, use = 0 }
		table.insert(voices, voice)
		return voice
	end
	return if weakest and weakest.priority <= priority then weakest else nil
end

local function playLayer(entry: SoundBook.Entry, layer: SoundBook.Layer, position: Vector3?)
	local voice = if muted then nil else claim(entry.Priority)
	if not voice then
		return
	end
	uses += 1
	local use = uses
	voice.use, voice.priority, voice.busyUntil = use, entry.Priority, os.clock() + layer.Length
	local sound = voice.sound
	sound:Stop()
	sound.SoundId = "rbxasset://sounds/" .. layer.File
	sound.SoundGroup = groups[layer.Tone or "plain"]
	sound.Volume = layer.Volume
	local jitter = layer.Jitter or 0
	sound.PlaybackSpeed = layer.Speed + jitter * (math.random() * 2 - 1)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = entry.Range or 10000
	if position then
		voice.anchor.WorldPosition = position
		sound.Parent = voice.anchor
	else
		sound.Parent = SoundService
	end
	sound.TimePosition = layer.Start or 0
	sound:Play()
	task.delay(layer.Length, function()
		if voice.use == use then
			sound:Stop()
		end
	end)
end

-- `position` is for things that happen somewhere in the world.
function SoundFx.play(name: string, position: Vector3?)
	local entry = SoundBook[name]
	local now = os.clock()
	if muted or not entry or now - (lastPlayed[name] or 0) < entry.Gap then
		return
	end
	local camera = workspace.CurrentCamera
	if position and camera and entry.Range and (camera.CFrame.Position - position).Magnitude > entry.Range then
		return
	end
	lastPlayed[name] = now
	for _, layer in entry.Layers do
		if layer.At then
			task.delay(layer.At, playLayer, entry, layer, position)
		else
			playLayer(entry, layer, position)
		end
	end
end

function SoundFx.setMuted(value: boolean)
	muted = value
	-- Other features put their own sounds on Fx_other, so this quiets them too.
	for _, group in groups do
		group.Volume = if value then 0 else 1
	end
	for _, voice in voices do
		if value then
			voice.sound:Stop()
			voice.busyUntil = 0
		end
	end
end

local function addButton()
	local button: TextButton
	local function toggle()
		SoundFx.setMuted(not muted)
		button.Text = if muted then "Sound: off" else "Sound: on"
	end
	button = Interface.button(Interface.screen, {
		Name = "Mute",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 292), -- just below the practice panel
		Size = UDim2.fromOffset(84, 30),
		BackgroundTransparency = 0.25,
		TextSize = 12,
		Text = "Sound: on",
	}, toggle)
	UserInputService.InputBegan:Connect(function(input, handled)
		if not handled and input.KeyCode == Enum.KeyCode.M then
			toggle()
		end
	end)
end

local function block(prefix: string, data: any)
	SoundFx.play(prefix .. data.kind:sub(1, 1):upper() .. data.kind:sub(2), data.position)
end

local function listen()
	Effects.on("FxBlockPlaced", function(data)
		block("Place", data)
	end)
	Effects.on("FxBlockBroken", function(data)
		block("Break", data)
	end)
	Effects.on("FxVent", function(data)
		SoundFx.play("Vent", data.position)
	end)
	Effects.on("FxStruck", function()
		SoundFx.play("Struck")
	end)
	Effects.on("FxKill", function()
		SoundFx.play("Kill")
	end)
	Effects.on("FxBedBroken", function(data)
		SoundFx.play(if data.mine then "BedLost" else "BedBroken")
	end)
	Effects.on("FxBedCollapse", function()
		SoundFx.play("BedCollapse")
	end)
	Effects.on("FxMatchStart", function()
		SoundFx.play("MatchStart")
	end)
	Effects.on("FxMatchEnd", function(data)
		SoundFx.play(if data.won then "Win" else "Loss")
	end)

	Effects.on("FxBedHit", function(data)
		SoundFx.play("BedHit", data.position)
	end)
	Effects.on("Heal", function(data)
		local player = Players:GetPlayerByUserId(data.userId)
		local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			SoundFx.play("Eat", root.Position)
		end
	end)
	Effects.on("Speed", function(data)
		if data.seconds > 0 then
			SoundFx.play("Potion")
		end
	end)
	for _, name in { "Arrow", "Bolt", "RedArrow" } do
		Effects.on(name, function(data)
			SoundFx.play("Shot", data.origin)
		end)
		Effects.on(name .. "End", function(data)
			if data.stuck then
				SoundFx.play("ArrowStick", data.position)
			end
		end)
	end
	Effects.on("PearlThrow", function(data)
		SoundFx.play("PearlThrow", data.origin)
	end)
	Effects.on("PearlEnd", function(data)
		if data.position then
			SoundFx.play("PearlArrive", data.position)
		end
	end)
	Effects.on("SoulOrbs", function(data)
		if data.taken then
			SoundFx.play("Orb")
		end
	end)
	Effects.on("GhostPinged", function()
		SoundFx.play("Pinged")
	end)
	-- TNT and fireballs are real parts, so seeing one appear is the cue.
	task.spawn(function()
		workspace:WaitForChild("Explosives").ChildAdded:Connect(function(part)
			if part:IsA("BasePart") then
				SoundFx.play(if part.Name == "TNT" then "Fuse" else "Fireball", part.Position)
			end
		end)
	end)

	-- These the client already hears about through other messages.
	Net.HitConfirmed.OnClientEvent:Connect(function()
		SoundFx.play("Hit")
	end)
	Net.AbilityUsed.OnClientEvent:Connect(function()
		SoundFx.play("Ability")
	end)
	Net.Notice.OnClientEvent:Connect(function(message: string, color: string?)
		if color == "86EFAC" and message:sub(1, 7) == "Bought " then
			SoundFx.play("Buy")
		elseif color == "FCA5A5" then
			SoundFx.play("BuyRefused")
		end
	end)
	local held: { [string]: number }? = nil
	Net.Inventory.OnClientEvent:Connect(function(inventory)
		local now = inventory.resources
		if held then
			for _, pair in { { "red", "PickupRed" }, { "diamond", "PickupDiamond" }, { "silver", "PickupSilver" } } do
				if now[pair[1]] > held[pair[1]] then
					SoundFx.play(pair[2])
					break
				end
			end
		end
		held = table.clone(now)
	end)
	local lastTick = 0
	local status: string? = nil
	Net.MatchState.OnClientEvent:Connect(function(match)
		local me = match.members[tostring(Players.LocalPlayer.UserId)]
		local now: string? = if me then me.status else nil
		if status == "respawning" and now == "alive" then
			SoundFx.play("Respawn")
		end
		status = now
		if match.phase ~= "Countdown" then
			lastTick = 0
			return
		end
		local tick = math.ceil(match.timer)
		if tick > 0 and tick ~= lastTick then
			lastTick = tick
			SoundFx.play(if tick <= 3 then "CountdownLast" else "Countdown")
		end
	end)
end

function SoundFx.start()
	-- Nothing here should outlive the player's session, so there is nothing else to clean up.
	if not Players.LocalPlayer then
		return
	end
	buildGroups()
	listen()
	addButton()
	task.spawn(function()
		local seen: { [string]: boolean } = {}
		local sounds = {}
		for _, entry in SoundBook do
			for _, layer in entry.Layers do
				if not seen[layer.File] then
					seen[layer.File] = true
					local sound = Instance.new("Sound")
					sound.SoundId = "rbxasset://sounds/" .. layer.File
					table.insert(sounds, sound)
				end
			end
		end
		ContentProvider:PreloadAsync(sounds)
		for _, sound in sounds do
			sound:Destroy()
		end
	end)
end

return SoundFx
