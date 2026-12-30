--!strict
-- Dresses players in the armor they own, so enemies can see what they are up against.
-- Looks only: the parts weigh nothing and are invisible to collisions, touches and queries.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArmorModels = require(Shared.ArmorModels)
local Config = require(Shared.Config)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local NAME = "ArmorLook"

type Worn = { character: Model, tier: number, folder: Folder }
local worn: { [Player]: Worn } = {}

local teamColors: { [string]: Color3 } = {}
for _, team in Config.Teams do
	teamColors[team.Id] = Color3.fromHex(team.Color)
end

local function newPart(piece: ArmorModels.Piece, size: Vector3, teamColor: Color3): BasePart
	local part: BasePart
	if piece.shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if piece.shape == "Ball" then
			block.Shape = Enum.PartType.Ball
		elseif piece.shape == "Cylinder" then
			block.Shape = Enum.PartType.Cylinder
		end
		part = block
	end
	part.Size = size
	part.Color = if piece.color == "team" then teamColor else Color3.fromHex(piece.color)
	part.Material = (Enum.Material :: any)[piece.material]
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function dress(character: Model, tier: number, teamColor: Color3): Folder
	local folder = Instance.new("Folder")
	folder.Name = NAME
	for _, piece in ArmorModels.Tiers[tier] do
		local slot = ArmorModels.Slots[piece.slot]
		local limb = character:FindFirstChild(slot.limb) or character:FindFirstChild(slot.limbR6)
		if not (limb and limb:IsA("BasePart")) then
			continue
		end
		local box, center = slot.box(limb.Size)
		local offset = CFrame.new(center + piece.at * box)
		local turn = piece.turn
		if turn then
			offset *= CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
		end
		local part = newPart(piece, piece.size * box, teamColor)
		part.Name = piece.slot
		part.CFrame = limb.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0 = limb
		weld.Part1 = part
		weld.C0 = offset
		weld.Parent = part
		part.Parent = folder
	end
	folder.Parent = character
	return folder
end

local function remove(player: Player)
	local current = worn[player]
	if current then
		current.folder:Destroy()
		worn[player] = nil
	end
end

-- Puts on what they own. Only players alive in the match change; a body keeps its armor when it falls.
local function refresh(player: Player)
	if Ghosts.get(player) then
		remove(player)
		return
	end
	local team, state, character = Round.activeTeam(player), Roster.get(player), player.Character
	if not (team and state and character) then
		return
	end
	local tier = state.inventory.armor
	local current = worn[player]
	if current and current.character == character and current.tier == tier and current.folder.Parent then
		return
	end
	remove(player)
	if ArmorModels.Tiers[tier] then
		worn[player] = { character = character, tier = tier, folder = dress(character, tier, teamColors[team]) }
	end
end

return {
	start = function()
		Signals.InventoryChanged.on(refresh)
		Signals.PlayerSpawned.on(function(player: Player, team: string?)
			if team then
				refresh(player)
			else
				remove(player) -- the lobby
			end
		end)
		Signals.PlayerRemoving.on(remove)
		Signals.WorldReset.on(function()
			for _, player in Players:GetPlayers() do
				remove(player)
			end
		end)
		-- Becoming a ghost has no signal of its own.
		Signals.Step.on(function()
			for player in worn do
				if Ghosts.get(player) then
					remove(player)
				end
			end
		end)
	end,
}
