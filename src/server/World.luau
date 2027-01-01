--!strict
-- Keeps the block rules and the visible Parts in step, and builds the map.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockWorld = require(Shared.Rules.BlockWorld)
local BedModel = require(Shared.BedModel)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Lobby = require(Shared.Maps.Lobby)
local Reach = require(Shared.Rules.Reach)
local TextOutline = require(Shared.TextOutline)
local BedDecor = require(script.Parent.BedDecor)
local Signals = require(script.Parent.Signals)

type Cell = BlockWorld.Cell

local World = {}

local SIZE = Config.CellSize
local rules = BlockWorld.new(Map.Bounds)
local partsByKey: { [string]: Part } = {}

local mapFolder = Instance.new("Folder")
mapFolder.Name = "Map"
mapFolder.Parent = workspace
local blockFolder = Instance.new("Folder")
blockFolder.Name = "Blocks"
blockFolder.Parent = workspace

local teamColors: { [string]: Color3 } = {}
for _, team in Config.Teams do
	teamColors[team.Id] = Color3.fromHex(team.Color)
end

-- For raycasts that should only see the world, not characters.
World.Folders = { mapFolder, blockFolder } :: { Instance }

local function material(name: string): Enum.Material
	return (Enum.Material :: any)[name]
end

local function newPart(name: string, size: Vector3, position: Vector3, color: Color3, materialName: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material(materialName)
	return part
end

local function addBox(box: ActiveMap.Box, name: string, parent: Instance)
	local min, max = Grid.toWorld(box.min), Grid.toWorld(box.max)
	local part = newPart(name, max - min + Vector3.one * SIZE, (min + max) / 2, Color3.fromHex(box.color), box.material)
	part.Parent = parent
end

local function addDecor(decor: ActiveMap.Decor, name: string, parent: Instance, solid: boolean)
	local position = Vector3.new(decor.at.x, decor.at.y, decor.at.z) * SIZE
	local size = Vector3.new(decor.size.x, decor.size.y, decor.size.z) * SIZE
	local part = newPart(name, size, position, Color3.fromHex(decor.color), decor.material)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(decor.yaw), 0)
	if decor.ball then
		part.Shape = Enum.PartType.Ball
	end
	part.Transparency = decor.transparency
	part.CanCollide = solid
	-- Scenery must not catch aim rays or count as a filled cell.
	part.CanQuery = solid
	part.CanTouch = false
	-- Only the big pieces are worth a shadow on a phone.
	part.CastShadow = not solid and math.max(size.X, size.Y, size.Z) >= 6
	part.Parent = parent
end

local function addTrim(name: string, size: Vector3, frame: CFrame, color: Color3, materialName: string)
	local part = newPart(name, size, frame.Position, color, materialName)
	part.CFrame = frame
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = mapFolder
end

-- A grate over a vent pad and a little rising sparkle.
local function decorateVent(pad: Part)
	for i = -1, 1 do
		local frame = CFrame.new(pad.Position + Vector3.new(0, 0.18, i * 0.75))
		addTrim("VentTrim", Vector3.new(SIZE, 0.06, 0.18), frame, Color3.fromHex("374151"), "Metal")
	end
	local wind = Instance.new("ParticleEmitter")
	wind.Color = ColorSequence.new(pad.Color)
	wind.Size = NumberSequence.new(0.35, 0)
	wind.Lifetime = NumberRange.new(0.7, 1.1)
	wind.Speed = NumberRange.new(8, 12)
	wind.Rate = 8
	wind.Parent = pad
end

-- The built base of a generator: stepped plate, fenced corners with lamps and a floating gem.
local function decorateGenerator(cell: Cell, color: Color3)
	local centre = Grid.toWorld(cell)
	local floor = centre.Y - SIZE / 2
	local dark, stone = Color3.fromHex("374151"), Color3.fromHex("6B7280")
	local function extra(size: Vector3, offset: Vector3, tint: Color3, materialName: string, turn: CFrame?)
		local frame = CFrame.new(Vector3.new(centre.X, floor, centre.Z) + offset) * (turn or CFrame.identity)
		addTrim("GeneratorTrim", size, frame, tint, materialName)
	end
	local diagonal = CFrame.Angles(0, math.rad(45), 0)
	extra(Vector3.new(SIZE * 1.6, 0.12, SIZE * 1.6), Vector3.new(0, 0.06, 0), dark, "Slate")
	extra(Vector3.new(SIZE * 1.3, 0.14, SIZE * 1.3), Vector3.new(0, 0.08, 0), stone, "Slate", diagonal)
	for _, side in { -1, 1 } do
		extra(Vector3.new(4.2, 0.18, 0.18), Vector3.new(0, 0.75, side * 2.15), dark, "Metal")
		extra(Vector3.new(0.18, 0.18, 4.2), Vector3.new(side * 2.15, 0.75, 0), dark, "Metal")
		for _, other in { -1, 1 } do
			local corner = Vector3.new(side * 2.15, 0, other * 2.15)
			extra(Vector3.new(0.45, 1.5, 0.45), corner + Vector3.new(0, 0.75, 0), stone, "Slate")
			extra(Vector3.new(0.6, 0.18, 0.6), corner + Vector3.new(0, 1.55, 0), dark, "Metal")
			extra(Vector3.one * 0.35, corner + Vector3.new(0, 1.85, 0), color, "Neon", diagonal)
		end
	end
	local gem = Vector3.new(0, 2.4, 0)
	extra(Vector3.one * 0.75, gem, color, "Neon", diagonal)
	extra(Vector3.one * 0.75, gem, color, "Neon", CFrame.Angles(math.rad(45), 0, math.rad(45)))
end

local function label(parent: BasePart, text: string, color: Color3): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 40)
	gui.StudsOffset = Vector3.new(0, 3.5, 0)
	gui.MaxDistance = 90
	gui.Adornee = parent
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.TextColor3 = color
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextSize = 18
	textLabel.Text = text
	TextOutline(textLabel)
	textLabel.Parent = gui
	gui.Parent = parent
	return textLabel
end

local function reserveColumn(cell: Cell, radius: number, height: number)
	for x = -radius, radius do
		for z = -radius, radius do
			for y = 0, height - 1 do
				rules:reserve({ x = cell.x + x, y = cell.y + y, z = cell.z + z })
			end
		end
	end
end

local RESOURCE_COLORS: { [string]: Color3 } = {}
for id, info in Config.Resources :: { [string]: { Color: string } } do
	RESOURCE_COLORS[id] = Color3.fromHex(info.Color)
end

-- A low pad that shows what a generator is holding.
function World.addGenerator(resource: string, cell: Cell): TextLabel
	local position = Grid.toWorld(cell) - Vector3.new(0, SIZE / 2 - 0.15, 0)
	local pad = newPart("Generator", Vector3.new(SIZE, 0.3, SIZE), position, RESOURCE_COLORS[resource], "Neon")
	pad.CanCollide = false
	pad:SetAttribute("Resource", resource) -- for the client's gem
	pad.Parent = mapFolder
	decorateGenerator(cell, RESOURCE_COLORS[resource])
	return label(pad, resource, RESOURCE_COLORS[resource])
end

-- The lobby is separate from the map, so people can stand in it while the map below is swapped.
local function buildLobby()
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	lobby.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	addBox(Lobby.Box, "Lobby", lobby)
	for _, wall in Lobby.Walls do
		addDecor(wall, "LobbyWall", lobby, true)
	end
	for _, decor in Lobby.Decor do
		addDecor(decor, "Scenery", lobby, false)
	end
	lobby.Parent = mapFolder
end

local function buildMap()
	-- Persistent, so streaming can never leave a player without ground that has not arrived yet.
	local ground = Instance.new("Model")
	ground.Name = "Ground"
	ground.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, box in Map.Boxes do
		rules:fillMap(box.min, box.max)
		addBox(box, "Ground", ground)
	end
	ground.Parent = mapFolder

	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	local horizon = Instance.new("Model")
	horizon.Name = "Horizon"
	horizon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, decor in Map.Decor do
		-- Scenery as long as a part can be (a sea reaching the horizon) lies beyond the streaming radius.
		addDecor(
			decor,
			"Scenery",
			if math.max(decor.size.x, decor.size.z) * SIZE >= 2000 then horizon else scenery,
			false
		)
	end
	for _, piece in Map.Shopkeepers do
		addDecor(piece, "Scenery", scenery, false)
	end
	horizon.Parent = scenery
	scenery.Parent = mapFolder

	for _, spot in Map.Generators do
		reserveColumn(spot.cell, 0, 3)
	end
	for _, base in Map.Bases do
		reserveColumn(base.spawn, 1, 3)
		reserveColumn(base.generator, 0, 3)
		reserveColumn(base.shop, 0, 3)

		local shop = newPart(
			"Shop",
			Vector3.new(SIZE, SIZE * 2, SIZE),
			Grid.toWorld(base.shop) + Vector3.new(0, SIZE / 2, 0),
			teamColors[base.team],
			"SmoothPlastic"
		)
		-- The part keeps the collision and the prompt; the merchant drawn inside it is what players see.
		shop.Transparency = 1
		label(shop, "Shop", Color3.new(1, 1, 1))
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ShopPrompt"
		prompt.ActionText = "Open shop"
		prompt.ObjectText = "Shop"
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 10
		prompt.Parent = shop
		shop.Parent = mapFolder
	end
	for _, cell in Map.Vents do
		reserveColumn(cell, 0, 10)
		local position = Grid.toWorld(cell) - Vector3.new(0, SIZE / 2 - 0.15, 0)
		local vent = newPart("Vent", Vector3.new(SIZE, 0.3, SIZE), position, Color3.fromHex("BAE6FD"), "Neon")
		vent.CanCollide = false
		vent.Parent = mapFolder
		decorateVent(vent)
	end
end

local function spawnParts(entry: BlockWorld.Entry)
	local info = (Config.Blocks :: any)[entry.kind]
	local color = Color3.fromHex(info.Color)
	if info.TeamColored and entry.team then
		color = teamColors[entry.team]
	end
	local materialName = info.Material
	if entry.kind == "bed" then
		-- The two hitboxes are the wooden plinth; BedDecor dresses them.
		color, materialName = Color3.fromHex(BedModel.PlinthColor), BedModel.PlinthMaterial
	end
	for _, cell in entry.cells do
		local size, position = Vector3.one * SIZE, Grid.toWorld(cell)
		if entry.kind == "bed" then
			size = Vector3.new(SIZE, SIZE * 0.5, SIZE)
			position -= Vector3.new(0, SIZE * 0.25, 0)
		end
		local part = newPart(entry.kind, size, position, color, materialName)
		-- The client's break bar reads these.
		part:SetAttribute("Hp", entry.hp)
		part:SetAttribute("MaxHp", entry.maxHp)
		part:SetAttribute("Team", entry.team)
		partsByKey[BlockWorld.key(cell)] = part
		part.Parent = blockFolder
	end
	if entry.kind == "bed" then
		BedDecor.spawn(entry, function(cell)
			return rules:get(cell) ~= nil
		end)
	end
end

local function removeParts(entry: BlockWorld.Entry)
	if entry.kind == "bed" then
		BedDecor.remove(entry.team :: string)
	end
	for _, cell in entry.cells do
		local key = BlockWorld.key(cell)
		local part = partsByKey[key]
		if part then
			part:Destroy()
			partsByKey[key] = nil
		end
	end
end

-- Would this block overlap somebody?
local function blockedByCharacter(cell: Cell): boolean
	local characters = {}
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	if #characters == 0 then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = characters
	params.MaxParts = 1
	-- Slightly smaller than the cell, so standing right beside or on top of it is fine.
	local size = Vector3.one * (SIZE - 0.6)
	return #workspace:GetPartBoundsInBox(CFrame.new(Grid.toWorld(cell)), size, params) > 0
end

-- What is solid for lines of sight. A bed only fills the bottom half of its cells.
local function solidity(x: number, y: number, z: number): number
	local entry = rules:get({ x = x, y = y, z = z })
	return if not entry then 0 elseif entry.kind == "bed" then 0.5 else 1
end

-- Could someone whose body is here have built in this cell? See Rules/Reach.
function World.canReach(cell: Cell, root: BasePart): boolean
	local velocity = Grid.toCellSpace(root.AssemblyLinearVelocity)
	return Reach.canReach(Grid.toCellSpace(root.Position), velocity, cell, Config.Build.Reach / SIZE, solidity)
end

-- `builder` is the body of the player asking; the game's own building passes none.
-- A second result of "reach" says the builder could not have built there.
function World.place(cell: Cell, block: string, team: string, builder: BasePart?): (boolean, string?)
	if not rules:canPlace(cell) or blockedByCharacter(cell) then
		return false, nil
	end
	if builder and not World.canReach(cell, builder) then
		return false, "reach"
	end
	spawnParts(rules:set({ cell }, block, team, (Config.Blocks :: any)[block].Hp))
	Signals.BlockPlaced.fire(cell, block, team)
	return true, nil
end

-- Returns the outcome from BlockWorld.hit, or "blocked" when the cell is covered.
function World.hit(cell: Cell, from: Vector3, power: number, team: string): (string, BlockWorld.Entry?)
	if not rules:isExposedTo(cell, Grid.toCellSpace(from)) then
		return "blocked", nil
	end
	return World.damage(cell, power, team)
end

-- What is in a cell, if anything. Map ground counts, with kind "map".
function World.at(cell: Cell): BlockWorld.Entry?
	return rules:get(cell)
end

-- Damages a block without checking that it can be seen. Players go through World.hit instead.
function World.damage(cell: Cell, power: number, team: string): (string, BlockWorld.Entry?)
	local result, entry = rules:hit(cell, power, team)
	if entry and result == "broken" then
		removeParts(entry)
		Signals.BlockBroken.fire(cell, entry.kind, entry.team)
	elseif entry and result == "damaged" then
		for _, entryCell in entry.cells do
			local part = partsByKey[BlockWorld.key(entryCell)]
			if part then
				part.Transparency = 0.5 * (1 - entry.hp / entry.maxHp)
				part:SetAttribute("Hp", entry.hp)
			end
		end
	end
	return result, entry
end

-- Damages every placed block near a point, except beds and blocks of level 5. Damage fades with distance.
function World.blast(center: Vector3, radiusCells: number, power: number, team: string)
	local middle = Grid.toCell(center)
	local reach = math.ceil(radiusCells)
	for x = -reach, reach do
		for y = -reach, reach do
			for z = -reach, reach do
				local distance = math.sqrt(x * x + y * y + z * z)
				local cell = { x = middle.x + x, y = middle.y + y, z = middle.z + z }
				local entry = rules:get(cell)
				if distance <= radiusCells and entry and entry.breakable and entry.kind ~= "bed" then
					if (Config.Blocks :: any)[entry.kind].Level < 5 then
						World.damage(cell, power * (1 - distance / (radiusCells + 1)), team)
					end
				end
			end
		end
	end
end

-- Recolours a team's bed, now and whenever it is rebuilt this match.
-- Tells clients which map to use, and sets what the engine itself needs to know about it.
local function announceMap()
	workspace:SetAttribute("Map", Map.Id)
	workspace.Gravity = Config.Gravity * (Map.Gravity or 1)
end

function World.build()
	buildLobby()
	buildMap()
	announceMap()
end

-- Replaces the map, and everything built on it, with the one that is now active.
function World.rebuild()
	World.reset({})
	for _, child in mapFolder:GetChildren() do
		if child.Name ~= "Lobby" then
			child:Destroy()
		end
	end
	rules = BlockWorld.new(Map.Bounds)
	buildMap()
	announceMap()
end

function World.setBedColor(team: string, colorId: string): boolean
	return BedDecor.setColor(team, colorId)
end

function World.removeBed(team: string)
	for _, base in Map.Bases do
		local entry = rules:get(base.bed[1])
		if base.team == team and entry and entry.kind == "bed" then
			rules:remove(entry)
			removeParts(entry)
		end
	end
end

-- Puts one team's bed back, replacing anything built where it stood.
function World.addBed(team: string)
	for _, base in Map.Bases do
		if base.team == team then
			for _, cell in base.bed do
				local entry = rules:get(cell)
				if entry and entry.breakable and entry.kind ~= "bed" then
					rules:remove(entry)
					removeParts(entry)
				end
			end
			if not rules:get(base.bed[1]) then
				spawnParts(rules:set(table.clone(base.bed), "bed", base.team, Config.Blocks.bed.Hp))
			end
		end
	end
end

-- Clears every placed block, then puts back the beds that should exist.
function World.reset(beds: { [string]: boolean })
	local seen: { [BlockWorld.Entry]: boolean } = {}
	for _, entry in rules.entries do
		if entry.breakable then
			seen[entry] = true
		end
	end
	for entry in seen do
		rules:remove(entry)
		removeParts(entry)
	end
	for _, base in Map.Bases do
		if beds[base.team] then
			spawnParts(rules:set(table.clone(base.bed), "bed", base.team, Config.Blocks.bed.Hp))
		end
	end
end

return World
