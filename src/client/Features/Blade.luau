--!strict
-- Draws each player's blade look on the sword or hammer in their hand. Only colours, materials, a faint
-- light and a few particles change, so the weapon keeps its outline. Everything is set on the HeldItem
-- itself, so a copy of it carries the look too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Cosmetics)
local BladeLook = require(Shared.Rules.BladeLook)

local Blade = {}
local links: { [Player]: { RBXScriptConnection } } = {}
local characterLinks: { [Player]: { RBXScriptConnection } } = {}

-- Where a part sits from the grip, undoing what server/Features/HeldItems did to place it.
local function placeOf(part: BasePart): Vector3?
	local weld = part:FindFirstChildOfClass("Weld")
	local hand = weld and weld.Part0
	if not (weld and hand) then
		return nil
	end
	local attachment = hand:FindFirstChild("RightGripAttachment")
	local grip = CFrame.new(if attachment then (attachment :: Attachment).Position else Vector3.new(0, -0.15, 0))
		* CFrame.Angles(math.rad(20), 0, 0)
	return (grip:PointToObjectSpace(weld.C0.Position))
end

local function sparks(data: any): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "BladeFx"
	emitter.Color = ColorSequence.new(Color3.fromHex(data.color))
	emitter.Size = NumberSequence.new(0.22, 0)
	emitter.Lifetime = NumberRange.new(0.35, 0.7)
	emitter.Rate = data.rate
	emitter.Speed = NumberRange.new(0.3, 1)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, data.rise, 0)
	emitter.LightEmission = 0.7
	return emitter
end

local function dress(player: Player, model: Instance)
	local key = model:GetAttribute("Item")
	if type(key) ~= "string" or not BladeLook.dresses(key) then
		return
	end
	local worn = Cosmetics.worn(player, "blade") :: any
	local look = worn and worn.Look
	local tip: BasePart? = nil
	local furthest = 0
	for _, part in model:GetChildren() do
		if not part:IsA("Part") then
			continue
		end
		local old = part:FindFirstChild("BladeFx")
		while old do
			old:Destroy()
			old = part:FindFirstChild("BladeFx")
		end
		-- The server's own colour and material are kept, to go back to when the look is taken off.
		if part:GetAttribute("BaseColor") == nil then
			part:SetAttribute("BaseColor", part.Color)
			part:SetAttribute("BaseMaterial", part.Material.Name)
		end
		local color = part:GetAttribute("BaseColor") :: Color3
		local material = part:GetAttribute("BaseMaterial") :: string
		local at = placeOf(part)
		if at then
			if look then
				local role = BladeLook.role(
					key,
					part.Size,
					at,
					part.Shape == Enum.PartType.Cylinder,
					material == "Neon",
					part.Shape == Enum.PartType.Ball
				)
				local style = look[role]
				if style then
					color, material = Color3.fromHex(style[1]), style[2]
				end
			end
			if at.Z < furthest then
				tip, furthest = part, at.Z
			end
		end
		part.Color = color
		part.Material = (Enum.Material :: any)[material]
	end
	if not (look and tip) then
		return
	end
	if look.sparks then
		sparks(look.sparks).Parent = tip
	end
	if look.glow then
		local light = Instance.new("PointLight")
		light.Name = "BladeFx"
		light.Color = Color3.fromHex(look.glow)
		light.Range = 6
		light.Brightness = 0.7
		light.Shadows = false
		light.Parent = tip
	end
end

local function held(player: Player): Instance?
	local character = player.Character
	return character and character:FindFirstChild("HeldItem")
end

local function unlink(from: { [Player]: { RBXScriptConnection } }, player: Player)
	for _, connection in from[player] or {} do
		connection:Disconnect()
	end
	from[player] = nil
end

local function watchCharacter(player: Player, character: Model)
	unlink(characterLinks, player)
	local function added(child: Instance)
		if child.Name == "HeldItem" then
			-- After the frame, so that all of its parts have arrived.
			task.defer(dress, player, child)
		end
	end
	characterLinks[player] = { character.ChildAdded:Connect(added) }
	local now = character:FindFirstChild("HeldItem")
	if now then
		added(now)
	end
end

local function watch(player: Player)
	links[player] = {
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end),
		player:GetAttributeChangedSignal(Cosmetics.attribute("blade")):Connect(function()
			local model = held(player)
			if model then
				dress(player, model)
			end
		end),
	}
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

-- In first person your weapon is hidden; its particles would otherwise hang in front of the camera.
local function quiet()
	local model = held(Players.LocalPlayer)
	for _, part in if model then model:GetChildren() else {} do
		local emitter = part:FindFirstChild("BladeFx")
		if emitter and emitter:IsA("ParticleEmitter") then
			emitter.Enabled = (part :: BasePart).LocalTransparencyModifier < 0.9
		end
	end
end

function Blade.start()
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		unlink(links, player)
		unlink(characterLinks, player)
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	RunService.RenderStepped:Connect(quiet)
end

return Blade
