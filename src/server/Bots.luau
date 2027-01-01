--!strict
-- Practice bots: server-owned characters that any weapon can hit. Other features spawn and remove them here;
-- what they decide to do is in Rules/BotBrain.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BotBrain = require(Shared.Rules.BotBrain)
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Damage = require(script.Parent.Damage)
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
	sword: Weld,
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
}

local Bots = {}
local bots: { [number]: Bot } = {}
local nextId = -1
local folder: Folder? = nil

local SKIN = Color3.fromHex("E8C39E")
local SWORD_REST = CFrame.new(1.5, -0.2, -0.3) * CFrame.Angles(math.rad(-35), 0, 0)
local SWORD_SWUNG = CFrame.new(1.5, -0.2, -0.6) * CFrame.Angles(math.rad(-110), 0, 0)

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
	model:PivotTo(CFrame.new(bot.spec.position))
	model.Parent = folder
	root.AssemblyLinearVelocity = Vector3.zero

	return { model = model, humanoid = humanoid, root = root, face = face, sword = sword, health = health }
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
	body.sword.C0 = SWORD_SWUNG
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

local function think(bot: Bot, body: Body, all: { Targets.Target }, params: RaycastParams, now: number)
	local position = body.root.Position
	local enemies: { BotBrain.Enemy } = {}
	local byId: { [number]: Targets.Target } = {}
	for _, target in all do
		local at = target.root.Position
		if
			target.team ~= bot.spec.team
			and not target.isProtected
			and (at - position).Magnitude <= Config.Bots.Sight
			and clearLine(params, position + Vector3.new(0, 1.5, 0), at + Vector3.new(0, 1.5, 0))
		then
			table.insert(enemies, { id = target.id, position = at })
			byId[target.id] = target
		end
	end

	local velocity = body.root.AssemblyLinearVelocity
	-- Moving much faster than it can walk means something threw it, whatever that was.
	local thrown = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > body.humanoid.WalkSpeed * 1.6
	body.sword.C0 = SWORD_REST

	local out = BotBrain.think(bot.memory, {
		now = now,
		position = position,
		role = bot.spec.role,
		level = bot.spec.level,
		home = bot.spec.home,
		enemies = enemies,
		staggered = thrown or now < bot.staggerUntil,
		canWalk = function(x: number, z: number): boolean
			local direction = Vector3.new(x, 0, z)
			for _, ahead in { 2, 3.5 } do
				-- From just above the root, down to two blocks below the feet: a small step down is fine.
				local from = position + direction * ahead + Vector3.new(0, 2, 0)
				if not workspace:Raycast(from, Vector3.new(0, -(5 + Config.CellSize * 2), 0), params) then
					return false
				end
			end
			return true
		end,
		obstacle = function(x: number, z: number): boolean
			local low = position - Vector3.new(0, 1.8, 0)
			return workspace:Raycast(low, Vector3.new(x, 0, z) * 2.5, params) ~= nil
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
