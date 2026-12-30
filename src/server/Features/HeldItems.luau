--!strict
-- Puts what each living player has equipped in their right hand, and tells clients about swings and hits.
-- The parts are for show only: massless and invisible to collisions, touches and raycasts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Held = require(Shared.Rules.Held)
local HeldModels = require(Shared.HeldModels)
local Net = require(Shared.Net)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)

local REBUILD_GAP = 0.1 -- Equip has no cooldown of its own, so flicking between slots is throttled here

type Shown = { model: Instance, look: string }

local HeldItems = {}
local shown: { [Player]: Shown } = {}
local builtAt: { [Player]: number } = {}
local pending: { [Player]: boolean } = {}

local function remove(player: Player)
	local current = shown[player]
	if current then
		shown[player] = nil
		current.model:Destroy()
	end
end

local function teamColor(team: string): string
	for _, info in Config.Teams do
		if info.Id == team then
			return info.Color
		end
	end
	return "FFFFFF"
end

local function build(hand: BasePart, key: string, team: string): Instance
	local model = Instance.new("Model")
	model.Name = "HeldItem"
	model:SetAttribute("Item", key)

	local attachment = hand:FindFirstChild("RightGripAttachment")
	local grip = CFrame.new(if attachment then (attachment :: Attachment).Position else Vector3.new(0, -0.15, 0))
	-- Tipped up a little so long things clear the ground.
	grip *= CFrame.Angles(math.rad(20), 0, 0)

	local block = (Config.Blocks :: any)[key]
	for index, piece in HeldModels[key] do
		local part = Instance.new("Part")
		if piece.shape then
			part.Shape = (Enum.PartType :: any)[piece.shape]
		end
		part.Transparency = piece.fade or 0
		part.Size = Vector3.new(piece.size[1], piece.size[2], piece.size[3])
		-- A team block's main piece takes the team's colour; the trim keeps its own.
		local ownColor = not (block and block.TeamColored and index == 1)
		part.Color = Color3.fromHex(if ownColor then piece.color else teamColor(team))
		part.Material = (Enum.Material :: any)[piece.material or "SmoothPlastic"]
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false

		local turn = piece.turn
		local offset = CFrame.new(piece.at[1], piece.at[2], piece.at[3])
		if turn then
			offset *= CFrame.Angles(math.rad(turn[1]), math.rad(turn[2]), math.rad(turn[3]))
		end
		local weld = Instance.new("Weld")
		weld.Part0 = hand
		weld.Part1 = part
		weld.C0 = grip * offset
		weld.Parent = part
		part.Parent = model
	end
	return model
end

local function refresh(player: Player)
	local team, state = Round.activeTeam(player), Roster.get(player)
	local humanoid = Roster.body(player)
	local character = player.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	local key = if state then Held.resolve(state.inventory, state.equipped) else nil
	if not (team and key and humanoid and character and hand) then
		remove(player)
		return
	end

	local look = `{key} {team}`
	local current = shown[player]
	if current and current.look == look and current.model.Parent == character then
		return
	end
	local wait = (builtAt[player] or 0) + REBUILD_GAP - os.clock()
	if wait > 0 then
		if not pending[player] then
			pending[player] = true
			task.delay(wait, function()
				if pending[player] then
					pending[player] = nil
					refresh(player)
				end
			end)
		end
		return
	end

	remove(player)
	builtAt[player] = os.clock()
	local model = build(hand :: BasePart, key, team)
	model.Parent = character
	shown[player] = { model = model, look = look }
end

local function forget(player: Player)
	remove(player)
	builtAt[player] = nil
	pending[player] = nil
end

-- Swings are shown even when they miss. This listens beside Actions, which decides what they hit.
local function showSwing(player: Player, slot: string)
	local state = Roster.get(player)
	local humanoid = Roster.body(player)
	if not (state and humanoid and Round.activeTeam(player)) then
		return
	end
	-- A little under the real cooldown, so network jitter doesn't swallow every other swing.
	if Roster.tryUse(state, "swingShow", Config.Combat.SwingCooldown * 0.8) then
		Net.Effect:FireAllClients("swing", { userId = player.UserId, slot = slot })
	end
end

function HeldItems.start()
	Signals.InventoryChanged.on(refresh)
	Signals.PlayerSpawned.on(refresh)
	Signals.PlayerDied.on(forget)
	Signals.PlayerRemoving.on(forget)
	Signals.WorldReset.on(function()
		for player in shown do
			forget(player)
		end
		table.clear(pending)
	end)

	Net.Swing.OnServerEvent:Connect(function(player)
		showSwing(player, "sword")
	end)
	Net.Break.OnServerEvent:Connect(function(player)
		showSwing(player, "tools")
	end)

	Signals.Hit.on(function(target: Targets.Target, attacker: Player?, _damage: number, source: string)
		Net.Effect:FireAllClients("hit", {
			character = target.humanoid.Parent,
			position = target.root.Position,
			attacker = if attacker then attacker.UserId else nil,
			victim = target.id,
			source = source,
		})
	end)
end

return HeldItems
