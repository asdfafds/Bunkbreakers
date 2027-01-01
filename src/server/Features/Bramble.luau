--!strict
-- The Bramble kit: a patch of thorns on the floor that slows enemies who cross it. It hurts nobody. Enemies
-- can jump it, clear it with one swing of a sword or hammer or an explosion, or break the block under it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Hittables = require(script.Parent.Parent.Hittables)
local Net = require(Shared.Net)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)
local World = require(script.Parent.Parent.World)

type Cell = { x: number, y: number, z: number }
type Patch = { owner: Player, team: string, cell: Cell, model: Model, centre: Vector3, age: number, unlist: () -> () }

local LIMIT = 2 -- per player; a third withers the oldest
local LIFETIME = 60
local HALF = 3.2 -- studs from the middle to the edge of what catches you
local HEIGHT = 4.5 -- a root higher than this above the floor has jumped clear
local SLOW = 0.5 -- share of walking speed left
local SLOW_SECONDS = 2.5

local Bramble = {}
local patches: { Patch } = {}
local slowed: { [Humanoid]: number } = {} -- seconds left
local folder: Folder? = nil

local teamColors: { [string]: Color3 } = {}
for _, team in Config.Teams do
	teamColors[team.Id] = Color3.fromHex(team.Color)
end

local function piece(model: Model, size: Vector3, frame: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = "Thorn"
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

-- A mat of dark canes with pale spikes, edged in the owner's colour so that everyone can tell whose it is.
local function build(centre: Vector3, team: string): Model
	local model = Instance.new("Model")
	model.Name = "ThornPatch"
	local cane, spike = Color3.fromHex("3F6212"), Color3.fromHex("D9F99D")
	piece(model, Vector3.new(5.6, 0.12, 5.6), CFrame.new(centre + Vector3.new(0, 0.07, 0)), cane, Enum.Material.Grass)
	for i = 0, 5 do
		local turn = CFrame.Angles(0, math.rad(i * 30), math.rad(if i % 2 == 0 then 8 else -8))
		local frame = CFrame.new(centre + Vector3.new(0, 0.4, 0)) * turn
		piece(model, Vector3.new(5.4, 0.22, 0.28), frame, Color3.fromHex("713F12"), Enum.Material.Wood)
	end
	for i = 0, 11 do
		local angle = math.rad(i * 30 + (i % 2) * 12)
		local out = if i % 2 == 0 then 2.3 else 1.2
		local at = centre + Vector3.new(math.cos(angle) * out, 0.75, math.sin(angle) * out)
		local frame = CFrame.new(at) * CFrame.Angles(math.rad(20), angle, math.rad(45))
		piece(model, Vector3.new(0.2, 0.9, 0.2), frame, spike, Enum.Material.SmoothPlastic)
	end
	for _, side in { -1, 1 } do
		local color = teamColors[team]
		local x = CFrame.new(centre + Vector3.new(side * 2.85, 0.14, 0))
		local z = CFrame.new(centre + Vector3.new(0, 0.14, side * 2.85))
		piece(model, Vector3.new(0.18, 0.18, 5.9), x, color, Enum.Material.Neon)
		piece(model, Vector3.new(5.9, 0.18, 0.18), z, color, Enum.Material.Neon)
	end
	return model
end

-- The open cell with a floor under it at or a little below this one.
local function floorAt(x: number, y: number, z: number): Cell?
	for down = 0, 2 do
		local cell = { x = x, y = y - down, z = z }
		if World.at(cell) then
			return nil
		end
		if World.at({ x = x, y = cell.y - 1, z = z }) then
			return cell
		end
	end
	return nil
end

local function patchAt(cell: Cell): number?
	for i, patch in patches do
		if patch.cell.x == cell.x and patch.cell.y == cell.y and patch.cell.z == cell.z then
			return i
		end
	end
	return nil
end

local function remove(index: number, broken: boolean)
	local patch = table.remove(patches, index) :: Patch
	patch.unlist()
	patch.model:Destroy()
	if broken then
		Net.Effect:FireAllClients("ThornsBroken", { position = patch.centre })
	end
end

-- A step ahead if there is floor there to see, otherwise underfoot. False when there is neither.
function Bramble.use(player: Player, root: BasePart, team: string, aim: Vector3): boolean
	local feet = Grid.toCell(root.Position - Vector3.new(0, 2.5, 0))
	local chosen: Cell? = nil
	for _, ahead in { 4.5, 0 } do
		local spot = Grid.toCell(root.Position + aim * ahead)
		local cell = floorAt(spot.x, feet.y, spot.z)
		if cell and not patchAt(cell) and World.canReach(cell, root) then
			chosen = cell
			break
		end
	end
	if not chosen then
		Net.Notice:FireClient(player, "Thorns need clear, solid ground", "FCA5A5")
		return false
	end
	local mine, oldest = 0, nil
	for i, patch in patches do
		if patch.owner == player then
			mine += 1
			oldest = oldest or i
		end
	end
	if mine >= LIMIT and oldest then
		remove(oldest, true)
	end
	local centre = Grid.toWorld(chosen) - Vector3.new(0, Config.CellSize / 2, 0)
	local model = build(centre, team)
	if not folder then
		local created = Instance.new("Folder")
		created.Name = "Brambles"
		created.Parent = workspace
		folder = created
	end
	model.Parent = folder
	local patch: Patch
	local unlist = Hittables.add({
		team = team,
		position = centre + Vector3.new(0, 0.5, 0),
		radius = HALF,
		aimable = false,
		hit = function()
			local index = table.find(patches, patch)
			if index then
				remove(index, true)
			end
		end,
	})
	patch = { owner = player, team = team, cell = chosen, model = model, centre = centre, age = 0, unlist = unlist }
	table.insert(patches, patch)
	Net.Effect:FireAllClients("Thorns", { position = centre })
	return true
end

-- Slowing multiplies and un-slowing divides, so it stacks cleanly with a speed potion in either order.
local function slow(target: Targets.Target, patch: Patch)
	local humanoid = target.humanoid
	if not slowed[humanoid] then
		humanoid.WalkSpeed *= SLOW
		Net.Effect:FireAllClients("ThornsHit", { position = target.root.Position })
		if target.player then
			Net.Notice:FireClient(target.player, "Thorns are slowing you!", "BEF264")
		end
		if patch.owner.Parent then
			Net.Notice:FireClient(patch.owner, `{target.name} walked into your thorns`, "BEF264")
		end
	end
	slowed[humanoid] = SLOW_SECONDS
end

local function free(humanoid: Humanoid)
	slowed[humanoid] = nil
	humanoid.WalkSpeed /= SLOW
end

local function step(dt: number)
	for humanoid, left in slowed do
		if left <= dt then
			free(humanoid)
		else
			slowed[humanoid] = left - dt
		end
	end
	if #patches == 0 then
		return
	end
	local targets = Targets.all()
	for i = #patches, 1, -1 do
		local patch = patches[i]
		patch.age += dt
		if patch.age >= LIFETIME then
			remove(i, true)
			continue
		end
		for _, target in targets do
			local offset = target.root.Position - patch.centre
			if
				target.team ~= patch.team
				and not target.isProtected
				and math.abs(offset.X) <= HALF
				and math.abs(offset.Z) <= HALF
				and offset.Y >= 0
				and offset.Y <= HEIGHT
			then
				slow(target, patch)
			end
		end
	end
end

-- One swing of an enemy's sword or hammer clears a patch, if they could reach it and see it.
local function onSwung(player: Player, aim: Vector3)
	local target = Targets.ofPlayer(player)
	if not target then
		return
	end
	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Include
	walls.FilterDescendantsInstances = World.Folders
	local from = target.root.Position
	for i = #patches, 1, -1 do
		local patch = patches[i]
		local at = patch.centre + Vector3.new(0, 0.5, 0)
		if
			patch.team ~= target.team
			and Combat.reachTo(from, aim, at)
			and not workspace:Raycast(from, at - from, walls)
		then
			remove(i, true)
		end
	end
end

local function removeWhere(gone: (Patch) -> boolean)
	for i = #patches, 1, -1 do
		if gone(patches[i]) then
			remove(i, false)
		end
	end
end

local function clear()
	removeWhere(function()
		return true
	end)
	for humanoid in slowed do
		free(humanoid)
	end
end

local function forget(player: Player)
	removeWhere(function(patch)
		return patch.owner == player
	end)
end

function Bramble.start()
	Signals.Step.on(step)
	Signals.Swung.on(onSwung)
	-- The floor went, or a block was put where the thorns were.
	local function disturbed(cell: Cell)
		for i = #patches, 1, -1 do
			local at = patches[i].cell
			if at.x == cell.x and at.z == cell.z and (cell.y == at.y or cell.y == at.y - 1) then
				remove(i, true)
			end
		end
	end
	Signals.BlockBroken.on(disturbed)
	Signals.BlockPlaced.on(disturbed)
	Signals.PlayerDied.on(forget)
	Signals.PlayerRemoving.on(forget)
	Signals.MatchStarted.on(clear)
	Signals.MatchEnded.on(clear)
	Signals.WorldReset.on(clear)
end

return Bramble
