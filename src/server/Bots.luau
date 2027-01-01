--!strict
-- Practice bots: server-owned characters that any weapon can hit. Other features spawn and remove them here;
-- what they decide to do is in Rules/BotBrain.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BotBrain = require(Shared.Rules.BotBrain)
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Net = require(Shared.Net)
local Walk = require(Shared.Rules.Walk)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Damage = require(script.Parent.Damage)
local Hittables = require(script.Parent.Hittables)
local Signals = require(script.Parent.Signals)
local Targets = require(script.Parent.Targets)
local World = require(script.Parent.World)

export type Spec = {
	team: string,
	position: Vector3, -- where the root part stands: 3 studs above the floor
	level: BotBrain.Level,
	role: BotBrain.Role,
	home: Vector3?, -- what a defender guards; defaults to `position`
}

type Body = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	face: AlignOrientation,
	health: Frame,
}

type Bot = {
	id: number,
	spec: Spec,
	body: Body?,
	memory: BotBrain.Memory,
	protectedUntil: number,
	staggerUntil: number,
	diedAt: number?,
	floor: number, -- the cell height it last stood at
	chopAt: number?, -- when it may next swing at a thing
	path: { Walk.Cell }?, -- the way round, while walking straight won't do
	pathAt: number,
}

local SIZE = Config.CellSize
local CHOP_EVERY = 1 -- seconds between swings at a pennant or the like
local REPLAN = 1 -- seconds a way round is kept before it is worked out again
local SEARCH = 1200 -- cells looked at per search, at most
local WIDTH = 0.3 -- cells either side of its line that must be clear

local Bots = {}
local bots: { [number]: Bot } = {}
local nextId = -1
local folder: Folder? = nil

local SKIN = Color3.fromHex("E8C39E")
local SWORD_REST = CFrame.new(1.5, -0.2, -0.3) * CFrame.Angles(math.rad(-35), 0, 0)

local function weldPart(root: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3): Weld
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	-- The body can be pointed at, so a shot aimed at a bot's head goes to its head.
	part.CanQuery = name ~= "Sword"
	part.CanTouch = false
	part.Massless = true
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = root.Parent
	return weld
end

local function nameTag(root: BasePart, text: string, color: Color3): Frame
	local gui = Instance.new("BillboardGui")
	gui.Name = "Tag"
	gui.Size = UDim2.fromOffset(120, 30)
	gui.StudsOffset = Vector3.new(0, 3.2, 0)
	gui.MaxDistance = 90
	gui.Adornee = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 20)
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.Text = text
	label.Parent = gui
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(10, 22)
	back.Size = UDim2.new(1, -20, 0, 6)
	back.BackgroundColor3 = Color3.fromHex("1F2937")
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Health"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromHex("4ADE80")
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = root
	return fill
end

-- Solid cells as of this think, so searches don't ask the world about the same cell over and over.
local known: { [number]: boolean } = {}
local function solid(x: number, y: number, z: number): boolean
	local key = (x + 256) + (z + 256) * 512 + (y + 256) * 262144
	local result = known[key]
	if result == nil then
		result = World.at({ x = x, y = y, z = z }) ~= nil
		-- The shop counter is a part of its own, not a block.
		for _, base in Map.Bases do
			local shop = base.shop
			result = result or (x == shop.x and z == shop.z and (y == shop.y or y == shop.y + 1))
		end
		known[key] = result
	end
	return result
end

-- The cell a character whose root is here is standing in.
local function standingCell(position: Vector3): Walk.Cell
	return {
		x = math.floor(position.X / SIZE + 0.5),
		-- A resting root is 1.5 studs above the middle of its cell, and one just put down is 3 above.
		y = math.floor((position.Y - 3) / SIZE + 0.8),
		z = math.floor(position.Z / SIZE + 0.5),
	}
end

-- Where to put a bot that wants to be here: the same place, unless that is inside something or over nothing.
local function safeSpot(position: Vector3): Vector3
	table.clear(known)
	local cell = standingCell(position)
	if not solid(cell.x, cell.y, cell.z) and not solid(cell.x, cell.y + 1, cell.z) then
		for down = 1, 4 do
			if solid(cell.x, cell.y - down, cell.z) then
				return position
			end
		end
	end
	local near = Walk.nearest(solid, cell, 4)
	return if near then Grid.standing(near) else position
end

local function nameOf(bot: Bot): string
	return `{bot.spec.level} bot {-bot.id}`
end

local function build(bot: Bot): Body
	if not folder then
		local created = Instance.new("Folder")
		created.Name = "Bots"
		created.Parent = workspace
		folder = created
	end
	local color = Color3.new(1, 1, 1)
	for _, team in Config.Teams do
		if team.Id == bot.spec.team then
			color = Color3.fromHex(team.Color)
		end
	end
	local model = Instance.new("Model")
	model.Name = `Bot{-bot.id}`

	-- An invisible root that the Humanoid holds 2 studs up; everything seen is welded to it.
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.Parent = model
	model.PrimaryPart = root

	weldPart(root, "Torso", Vector3.new(2, 2, 1), CFrame.new(0, 0, 0), color)
	weldPart(root, "Head", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 1.6, 0), SKIN)
	weldPart(root, "Visor", Vector3.new(0.9, 0.25, 0.1), CFrame.new(0, 1.7, -0.62), Color3.fromHex("1F2937"))
	for _, side in { -1, 1 } do
		weldPart(root, "Arm", Vector3.new(0.8, 2, 0.8), CFrame.new(1.45 * side, 0, 0), color:Lerp(SKIN, 0.4))
		weldPart(root, "Leg", Vector3.new(0.9, 2, 0.9), CFrame.new(0.5 * side, -2, 0), color:Lerp(Color3.new(), 0.35))
	end
	local sword = weldPart(root, "Sword", Vector3.new(0.2, 0.3, 3), SWORD_REST, Color3.fromHex("B08968"))
	sword.C1 = CFrame.new(0, 0, 1.2) -- held by one end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.WalkSpeed = (Config.Bots.Levels :: any)[bot.spec.level].WalkSpeed
	humanoid.AutoRotate = false
	-- Hops as high as usual where gravity is lighter, instead of sailing past what it meant to climb.
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 50 * math.sqrt(Map.Gravity or 1)
	humanoid.Parent = model

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local face = Instance.new("AlignOrientation")
	face.Mode = Enum.OrientationAlignmentMode.OneAttachment
	face.Attachment0 = attachment
	face.Responsiveness = 30
	face.CFrame = CFrame.new()
	face.Parent = root

	local health = nameTag(root, nameOf(bot), color)
	local position = safeSpot(bot.spec.position)
	bot.floor = standingCell(position).y
	bot.path = nil
	model:PivotTo(CFrame.new(position))
	model.Parent = folder
	root.AssemblyLinearVelocity = Vector3.zero

	return { model = model, humanoid = humanoid, root = root, face = face, health = health }
end

local function appear(bot: Bot)
	bot.body = build(bot)
	bot.memory = BotBrain.new()
	bot.protectedUntil = os.clock() + Config.Combat.SpawnProtection
	bot.staggerUntil = 0
	bot.diedAt = nil
end

local function living(bot: Bot): Body?
	local body = bot.body
	return if body and body.humanoid.Health > 0 then body else nil
end

local function targetOf(bot: Bot): Targets.Target?
	local body = living(bot)
	if not body then
		return nil
	end
	return {
		id = bot.id,
		name = nameOf(bot),
		team = bot.spec.team,
		humanoid = body.humanoid,
		root = body.root,
		armor = 1,
		player = nil,
		isProtected = os.clock() < bot.protectedUntil,
		hitBy = function() end,
	}
end

local function finite(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local vector = value :: Vector3
	return vector.Magnitude < 1e5 -- also false for NaN
end

function Bots.spawn(spec: Spec): number
	assert(type(spec) == "table", "spec must be a table")
	assert(type(spec.team) == "string", "team must be a string")
	assert(finite(spec.position), "position must be a finite Vector3")
	assert(spec.home == nil or finite(spec.home), "home must be a finite Vector3")
	assert((Config.Bots.Levels :: any)[spec.level], "level must be easy, normal or hard")
	assert(spec.role == "fighter" or spec.role == "defender", "role must be fighter or defender")
	assert(Bots.count() < Config.Bots.Max, "too many bots")

	local id = nextId
	nextId -= 1
	local copy = table.clone(spec)
	if copy.role == "defender" then
		copy.home = copy.home or copy.position
	end
	local bot: Bot = {
		id = id,
		spec = copy,
		body = nil,
		memory = BotBrain.new(),
		protectedUntil = 0,
		staggerUntil = 0,
		diedAt = nil,
		floor = 0,
		path = nil,
		pathAt = 0,
	}
	bots[id] = bot
	appear(bot)
	Targets.addBot(id, function()
		return targetOf(bot)
	end)
	return id
end

function Bots.remove(id: number)
	local bot = bots[id]
	if not bot then
		return
	end
	bots[id] = nil
	Targets.removeBot(id)
	if bot.body then
		bot.body.model:Destroy()
		bot.body = nil
	end
end

function Bots.clear()
	for id in table.clone(bots) do
		Bots.remove(id)
	end
end

-- Includes bots that are waiting to respawn.
function Bots.count(): number
	local count = 0
	for _ in bots do
		count += 1
	end
	return count
end

local function worldParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = World.Folders
	return params
end

local function clearLine(params: RaycastParams, from: Vector3, to: Vector3): boolean
	return not workspace:Raycast(from, to - from, params)
end

local function swing(bot: Bot, body: Body, params: RaycastParams, target: Targets.Target, hits: boolean)
	bot.protectedUntil = 0 -- attacking gives up spawn protection
	Net.Effect:FireAllClients("swing", { bot = body.model }) -- drawn by client/Features/Swing
	local from, to = body.root.Position, target.root.Position
	local offset = to - from
	local aim = Vector3.new(offset.X, 0, offset.Z)
	aim = if aim.Magnitude > 1e-3 then aim.Unit else Vector3.zero
	if not hits or not Combat.reachTo(from, aim, to) or not clearLine(params, from, to) then
		return
	end
	Damage.apply({
		target = target,
		base = Config.Combat.SwordDamage[1],
		source = "bot",
		team = bot.spec.team,
		knockback = aim * Config.Combat.KnockbackForward + Vector3.new(0, Config.Combat.KnockbackUp, 0),
	})
end

-- A flat unit direction from one position to another.
local function towards(from: Vector3, x: number, z: number): (number, number)
	local dx, dz = x - from.X, z - from.Z
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 0.2 then
		return 0, 0
	end
	return dx / length, dz / length
end

-- Nothing when the bot can walk straight at the goal. Otherwise the way to step to get round, and nothing
-- again if there is no way at all.
local function route(bot: Bot, position: Vector3, goal: BotBrain.Vec, now: number): (number?, number?)
	local here = standingCell(position)
	here.y = bot.floor
	if not Walk.standable(solid, here.x, here.y, here.z) then
		return nil, nil
	end
	local target = standingCell(Vector3.new(goal.X, goal.Y, goal.Z))
	local from = { x = position.X / SIZE, y = here.y, z = position.Z / SIZE }
	local arrives = Walk.line(solid, from, goal.X / SIZE, goal.Z / SIZE, WIDTH)
	if arrives and math.abs(arrives - target.y) <= 1 then
		bot.path = nil
		return nil, nil
	end

	local path = bot.path
	local at = 0 -- how far along the path the bot already is
	if path then
		for i, cell in path do
			if cell.x == here.x and cell.z == here.z then
				at = i
			end
		end
	end
	-- Kept for a while, and thrown out early once the bot has left it or reached its end.
	local strayed = path ~= nil and at == 0 and math.abs(path[1].x - here.x) + math.abs(path[1].z - here.z) > 1
	if not path or strayed or at == #path or now - bot.pathAt >= REPLAN then
		path = Walk.path(solid, here, target, SEARCH)
		bot.path, bot.pathAt, at = path, now, 0
	end
	if not path then
		return nil, nil
	end
	-- Cut corners: make for the furthest of the next few cells that can be walked to directly.
	for i = math.min(at + 6, #path), at + 1, -1 do
		local cell = path[i]
		if Walk.line(solid, from, cell.x, cell.z, WIDTH) == cell.y then
			return towards(position, cell.x * SIZE, cell.z * SIZE)
		end
	end
	-- Too close to a corner to leave it cleanly: back to the middle of this cell first.
	local x, z = towards(position, here.x * SIZE, here.z * SIZE)
	if x == 0 and z == 0 then
		local cell = path[at + 1]
		return towards(position, cell.x * SIZE, cell.z * SIZE)
	end
	return x, z
end

-- A bot with nobody to swing at cuts at whatever of the other team's is in reach, such as a pennant.
local function chop(bot: Bot, body: Body, now: number)
	if now < (bot.chopAt or 0) then
		return
	end
	local from = body.root.Position
	for _, thing in Hittables.near(from, Config.Combat.Reach, bot.spec.team) do
		if thing.aimable then
			bot.chopAt = now + CHOP_EVERY
			bot.protectedUntil = 0
			local offset = thing.position - from
			if offset.X ~= 0 or offset.Z ~= 0 then
				body.face.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(offset.X, 0, offset.Z))
			end
			Net.Effect:FireAllClients("swing", { bot = body.model })
			thing.hit(1)
			return
		end
	end
end

local function think(bot: Bot, body: Body, all: { Targets.Target }, params: RaycastParams, now: number)
	local position = body.root.Position
	local enemies: { BotBrain.Enemy } = {}
	local byId: { [number]: Targets.Target } = {}
	for _, target in all do
		local at = target.root.Position
		local distance = (at - position).Magnitude
		if target.team ~= bot.spec.team and not target.isProtected and distance <= Config.Bots.Sight then
			local seen = clearLine(params, position + Vector3.new(0, 1.5, 0), at + Vector3.new(0, 1.5, 0))
			-- A fighter hunts even what a wall hides from it, and a defender knows who is at its bed, so
			-- neither just stands behind one.
			local home = bot.spec.home
			local atHome = home ~= nil and (at - home).Magnitude <= Config.Bots.GuardRange
			if seen or bot.spec.role == "fighter" or atHome then
				table.insert(enemies, { id = target.id, position = at, hidden = not seen })
				byId[target.id] = target
			end
		end
	end

	local velocity = body.root.AssemblyLinearVelocity
	-- Moving much faster than it can walk means something threw it, whatever that was.
	local thrown = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > body.humanoid.WalkSpeed * 1.6
	-- Mid-air it remembers the floor it left.
	if math.abs(velocity.Y) < 1 then
		local cell = standingCell(position)
		if Walk.standable(solid, cell.x, cell.y, cell.z) then
			bot.floor = cell.y
		end
	end

	local out = BotBrain.think(bot.memory, {
		now = now,
		position = position,
		role = bot.spec.role,
		level = bot.spec.level,
		home = bot.spec.home,
		enemies = enemies,
		staggered = thrown or now < bot.staggerUntil,
		canWalk = function(x: number, z: number): boolean
			local here = standingCell(position)
			for _, ahead in { 2, 3.5 } do
				local cell = standingCell(position + Vector3.new(x, 0, z) * ahead)
				if cell.x ~= here.x or cell.z ~= here.z then
					-- A hop up or a short step down is fine; a wall or a drop is not.
					local fits = false
					for dy = -2, 1 do
						fits = fits or Walk.standable(solid, cell.x, bot.floor + dy, cell.z)
					end
					if not fits then
						return false
					end
				end
			end
			return true
		end,
		obstacle = function(x: number, z: number): boolean
			local ahead = standingCell(position + Vector3.new(x, 0, z) * 2.5)
			return solid(ahead.x, bot.floor, ahead.z) and not solid(ahead.x, bot.floor + 1, ahead.z)
		end,
		route = function(goal: BotBrain.Vec): (number?, number?)
			return route(bot, position, goal, now)
		end,
		random = function(): number
			return math.random()
		end,
	})

	if out.face then
		body.face.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(out.face.X, 0, out.face.Z))
	end
	-- Leave a thrown body alone: walking would cancel the knockback.
	if not (thrown or now < bot.staggerUntil) then
		body.humanoid:Move(Vector3.new(out.move.X, 0, out.move.Z))
		if out.jump then
			body.humanoid.Jump = true
		end
	end
	local attack = out.attack
	if attack then
		local target = byId[attack.id]
		if target then
			swing(bot, body, params, target, attack.hits)
		end
	elseif not (thrown or now < bot.staggerUntil) then
		chop(bot, body, now)
	end
end

local function update(bot: Bot, all: { Targets.Target }, params: RaycastParams, now: number)
	local body = bot.body
	if body then
		-- Out of the world, or something else removed it.
		if body.root.Position.Y < Map.KillBelow * Config.CellSize or not body.model.Parent then
			body.humanoid.Health = 0
		end
		local share = math.clamp(body.humanoid.Health / body.humanoid.MaxHealth, 0, 1)
		body.health.Size = UDim2.fromScale(share, 1)
	end
	if living(bot) then
		think(bot, body :: Body, all, params, now)
		return
	end
	local diedAt = bot.diedAt
	if not diedAt then
		bot.diedAt = now
		if body then
			body.model:Destroy()
			bot.body = nil
		end
	elseif now - diedAt >= Config.Bots.RespawnSeconds then
		appear(bot)
	end
end

local elapsed = 0
Signals.Step.on(function(dt: number)
	elapsed += dt
	if elapsed < Config.Bots.ThinkEvery or next(bots) == nil then
		return
	end
	elapsed = 0
	local all, params, now = Targets.all(), worldParams(), os.clock()
	table.clear(known)
	for _, bot in table.clone(bots) do
		-- A bot's own hit can end the match, which clears them all.
		if bots[bot.id] == bot then
			update(bot, all, params, now)
		end
	end
end)

Signals.Hit.on(function(target: Targets.Target, _attacker: Player?, _damage: number, _source: string)
	local bot = bots[target.id]
	local body = if bot then bot.body else nil
	if bot and body then
		bot.staggerUntil = os.clock() + Config.Bots.Stagger
		body.humanoid:Move(Vector3.zero)
		body.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end)

Signals.WorldReset.on(Bots.clear)
Signals.MatchEnded.on(Bots.clear)

return Bots
