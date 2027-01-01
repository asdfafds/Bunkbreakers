--!strict
-- Quartermaster's ability: a pennant planted at your feet that pays teammates standing near it a little
-- silver. Enemies cut it down with a sword, hammer or arrows, or blow it up.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Hittables = require(script.Parent.Parent.Hittables)
local Inventory = require(Shared.Rules.Inventory)
local Net = require(Shared.Net)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local World = require(script.Parent.Parent.World)

local SECONDS = 24
local RADIUS = 15
local PAY_EVERY = 3
local MOST = 8 -- silver one pennant pays any one player
local HEALTH = 3 -- a sword takes 1, a hammer 2

type Pennant = {
	owner: Player,
	team: string,
	under: { x: number, y: number, z: number }, -- the block it stands on
	middle: Vector3,
	model: Model,
	pips: TextLabel,
	health: number,
	age: number,
	nextPay: number,
	paid: { [Player]: number },
	unlist: () -> (),
}

local pennants: { [Player]: Pennant } = {}
local folder: Folder? = nil

local function piece(model: Model, name: string, size: Vector3, frame: CFrame, color: Color3, material: Enum.Material)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = frame
	part.Color = color
	part.Material = material
	part.Parent = model
	return part
end

local function pipText(health: number): string
	return `Pennant {string.rep("◆", health)}{string.rep("◇", HEALTH - health)}`
end

local function build(team: string, floor: Vector3): (Model, TextLabel)
	if not folder then
		local created = Instance.new("Folder")
		created.Name = "Pennants"
		created.Parent = workspace
		folder = created
	end
	local color = Color3.new(1, 1, 1)
	for _, info in Config.Teams do
		if info.Id == team then
			color = Color3.fromHex(info.Color)
		end
	end
	local brass = Color3.fromHex("CA8A04")
	local model = Instance.new("Model")
	model.Name = "Pennant"
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(floor + Vector3.new(x, y, z))
	end
	piece(model, "Crate", Vector3.new(1.4, 0.8, 1.4), at(0, 0.4, 0), Color3.fromHex("92400E"), Enum.Material.WoodPlanks)
	local pole = piece(model, "Pole", Vector3.new(0.25, 5.5, 0.25), at(0, 3, 0), brass, Enum.Material.Metal)
	piece(model, "Knob", Vector3.one * 0.5, at(0, 5.9, 0), brass, Enum.Material.Neon).Shape = Enum.PartType.Ball
	-- A swallowtail: a wide band with two tails.
	piece(model, "Cloth", Vector3.new(1.6, 1.5, 0.1), at(0.9, 4.9, 0), color, Enum.Material.Fabric)
	for _, y in { 5.4, 4.4 } do
		piece(model, "Tail", Vector3.new(1, 0.5, 0.1), at(2.2, y, 0), color, Enum.Material.Fabric)
	end
	piece(model, "Stripe", Vector3.new(1.6, 0.3, 0.14), at(0.9, 4.9, 0), Color3.new(1, 1, 1), Enum.Material.Fabric)
	-- Shows how far it reaches: a dotted circle on the ground.
	for i = 1, 24 do
		local turn = CFrame.Angles(0, i / 24 * math.pi * 2, 0)
		local frame = at(0, 0.1, 0) * turn * CFrame.new(0, 0, RADIUS)
		piece(model, "Mark", Vector3.new(1.6, 0.15, 0.35), frame, color, Enum.Material.Neon)
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(130, 22)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.MaxDistance = 90
	gui.Adornee = pole
	local pips = Instance.new("TextLabel")
	pips.Size = UDim2.fromScale(1, 1)
	pips.BackgroundTransparency = 1
	pips.TextColor3 = color
	pips.TextStrokeTransparency = 0.2
	pips.Font = Enum.Font.GothamBold
	pips.TextSize = 15
	pips.Text = pipText(HEALTH)
	pips.Parent = gui
	gui.Parent = pole
	model.Parent = folder
	return model, pips
end

local function remove(owner: Player, how: string)
	local pennant = pennants[owner]
	if pennant then
		pennants[owner] = nil
		pennant.unlist()
		pennant.model:Destroy()
		Net.Effect:FireAllClients("KitPennantFall", { position = pennant.middle, how = how })
	end
end

local function clear()
	for owner in table.clone(pennants) do
		remove(owner, "gone")
	end
end

local function damage(pennant: Pennant, amount: number)
	-- It may already be gone, or replaced, by the time a hit lands.
	if pennants[pennant.owner] ~= pennant then
		return
	end
	pennant.health -= amount
	if pennant.health <= 0 then
		remove(pennant.owner, "cut")
	else
		pennant.pips.Text = pipText(pennant.health)
		Net.Effect:FireAllClients("KitPennantHit", { position = pennant.middle })
	end
end

local function pay(pennant: Pennant)
	for _, player in game:GetService("Players"):GetPlayers() do
		local state = Roster.get(player)
		local _, root = Roster.body(player)
		local paid = pennant.paid[player] or 0
		if
			state
			and root
			and paid < MOST
			and Round.activeTeam(player) == pennant.team
			and (root.Position - pennant.middle).Magnitude <= RADIUS
		then
			pennant.paid[player] = paid + 1
			Inventory.addResources(state.inventory, { silver = 1 })
			Roster.sendInventory(player)
			Net.Effect:FireAllClients("KitPennantPay", { userId = player.UserId, position = root.Position })
		end
	end
end

Signals.Step.on(function(dt: number)
	for owner, pennant in table.clone(pennants) do
		pennant.age += dt
		if pennant.age >= SECONDS then
			remove(owner, "gone")
		elseif not World.at(pennant.under) then
			remove(owner, "cut") -- the ground under it was broken
		elseif pennant.age >= pennant.nextPay then
			pennant.nextPay += PAY_EVERY
			pay(pennant)
		end
	end
end)

-- A melee swing that reaches an enemy pennant damages it, by the same reach and wall rules as hitting a player.
Signals.Swung.on(function(player: Player, aim: Vector3)
	local team, state = Round.activeTeam(player), Roster.get(player)
	local _, root = Roster.body(player)
	if not (team and state and root) then
		return
	end
	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = World.Folders
	for _, pennant in table.clone(pennants) do
		if
			pennant.team ~= team
			and Combat.reachTo(root.Position, aim, pennant.middle)
			and not workspace:Raycast(root.Position, pennant.middle - root.Position, walls)
		then
			damage(pennant, if state.equipped == "hammer" then 2 else 1)
		end
	end
end)

Signals.PlayerDied.on(function(player: Player)
	remove(player, "gone")
end)
Signals.PlayerRemoving.on(function(player: Player)
	remove(player, "gone")
end)
Signals.MatchStarted.on(clear)
Signals.MatchEnded.on(clear)
Signals.WorldReset.on(clear)

return function(player: Player, root: BasePart, team: string): boolean
	local feet = Grid.toCell(root.Position - Vector3.new(0, 2.5, 0))
	local under = { x = feet.x, y = feet.y - 1, z = feet.z }
	if not World.at(under) then
		return false
	end
	remove(player, "gone")
	local top = Grid.toWorld(under).Y + Config.CellSize / 2
	local floor = Vector3.new(root.Position.X, top, root.Position.Z)
	local model, pips = build(team, floor)
	local pennant: Pennant
	local unlist = Hittables.add({
		team = team,
		position = floor + Vector3.new(0, 3, 0),
		radius = 1,
		aimable = true,
		hit = function(amount: number)
			damage(pennant, amount)
		end,
	})
	pennant = {
		owner = player,
		team = team,
		under = under,
		middle = floor + Vector3.new(0, 3, 0),
		model = model,
		pips = pips,
		health = HEALTH,
		age = 0,
		nextPay = PAY_EVERY,
		paid = {},
		unlist = unlist,
	}
	pennants[player] = pennant
	Net.Effect:FireAllClients("KitPennantUp", { position = floor })
	return true
end
