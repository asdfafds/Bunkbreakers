--!strict
-- TNT and fireballs. Listens on UseItem and ignores the items that aren't these two.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Hittables = require(script.Parent.Parent.Hittables)
local Inventory = require(Shared.Rules.Inventory)
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.Explosives)
local Damage = require(script.Parent.Parent.Damage)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)
local World = require(script.Parent.Parent.World)

local TNT = Config.Items.tnt
local FIREBALL = Config.Items.fireball
local SIZE = Config.CellSize
local RED, WHITE = Color3.fromHex("DC2626"), Color3.fromHex("FFF7ED")

type Thrown = { part: Part, attacker: Player?, team: string, age: number }
type Ball = Thrown & { velocity: Vector3 }

local tnts: { Thrown } = {}
local balls: { Ball } = {}
local folder: Folder
local holds: { [BasePart]: { attachment: Attachment, left: number } } = {}
local walls: RaycastParams

local function newPart(name: string, size: number, position: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = Vector3.one * size
	part.Position = position
	part.Color = color
	part.Material = material
	return part
end

local function drop(root: BasePart)
	local hold = holds[root]
	if hold then
		holds[root] = nil
		hold.attachment:Destroy()
	end
end

-- A Humanoid brakes its sideways speed in mid air within a fifth of a second, which all but cancels a blast.
-- So the sideways part of the shove is held for as long as the upward part takes to come back down.
local function carry(root: BasePart, push: Vector3)
	drop(root)
	local velocity = root.AssemblyLinearVelocity
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	if flat.Magnitude < 5 then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "BlastCarry"
	attachment.Parent = root
	local force = Instance.new("LinearVelocity")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	force.MaxAxesForce = Vector3.new(1, 0, 1) * ((root.AssemblyMass or 10) * 400) -- never holds anyone up
	force.VectorVelocity = flat
	force.Parent = attachment
	local seconds = math.clamp(2 * push.Y / workspace.Gravity, 0.2, 0.6)
	holds[root] = { attachment = attachment, left = seconds }
end

-- Hurts enemies and pushes everyone in range, teammates and the thrower included.
local function burst(
	thrown: Thrown,
	source: string,
	center: Vector3,
	radius: number,
	damageAt: (distance: number) -> number,
	strength: number,
	lift: number
)
	for _, target in Targets.all() do
		local enemy = target.team ~= thrown.team
		local push = Rules.push(center, target.root.Position, radius, strength, lift)
		-- Spawn protection covers the shove too, or a new arrival could be blown off their island.
		if push and not (enemy and target.isProtected) then
			-- Without this the Humanoid's ground friction eats the push.
			target.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			target.root.AssemblyLinearVelocity += push
			carry(target.root, push)
			if enemy then
				Damage.apply({
					target = target,
					base = damageAt((target.root.Position - center).Magnitude),
					source = source,
					attacker = thrown.attacker,
					team = thrown.team,
				})
			end
		end
	end
	Net.Effect:FireAllClients("explosion", { position = center, radius = radius, kind = source })
end

local function explodeTnt(tnt: Thrown)
	local center = tnt.part.Position
	tnt.part:Destroy()
	local radius = TNT.RadiusCells * SIZE
	Hittables.blast(center, radius, tnt.team) -- before the walls go, so a wall still shields
	World.blast(center, TNT.RadiusCells, TNT.BlockPower, tnt.team)
	burst(tnt, "tnt", center, radius, function(distance)
		return TNT.Damage * (1 - distance / (radius + SIZE))
	end, TNT.Knockback, TNT.Lift)
end

local function damageClay(center: Vector3, team: string)
	local middle = Grid.toCell(center)
	local reach = math.ceil(FIREBALL.ClayRadius / SIZE)
	for x = -reach, reach do
		for y = -reach, reach do
			for z = -reach, reach do
				local cell = { x = middle.x + x, y = middle.y + y, z = middle.z + z }
				local entry = World.at(cell)
				if
					entry
					and entry.kind == "clay"
					and (Grid.toWorld(cell) - center).Magnitude <= FIREBALL.ClayRadius
				then
					World.damage(cell, FIREBALL.ClayPower, team)
				end
			end
		end
	end
end

local function explodeBall(ball: Ball, center: Vector3)
	ball.part:Destroy()
	Hittables.blast(center, FIREBALL.Radius, ball.team)
	damageClay(center, ball.team)
	burst(ball, "fireball", center, FIREBALL.Radius, function()
		return FIREBALL.Damage
	end, FIREBALL.Knockback, FIREBALL.Lift)
end

-- Where the ball bursts while flying from its position to `goal`, or nil if nothing is in the way.
local function contact(ball: Ball, goal: Vector3): Vector3?
	local from = ball.part.Position
	local hit = workspace:Raycast(from, goal - from, walls)
	local stop = if hit then hit.Position else goal
	local nearest: Vector3? = nil
	for _, target in Targets.all() do
		local position = target.root.Position
		if target.team ~= ball.team and Rules.distanceToPath(position, from, stop) <= FIREBALL.HitRadius then
			if not nearest or (position - from).Magnitude < (nearest - from).Magnitude then
				nearest = position
			end
		end
	end
	local thing, thingAt = Hittables.touching(from, stop, FIREBALL.HitRadius, ball.team)
	if thing then
		local point = from:Lerp(stop, thingAt)
		if not nearest or (point - from).Magnitude < (nearest - from).Magnitude then
			nearest = point
		end
	end
	if nearest then
		-- Burst just short of them, so they are thrown back along the flight path.
		local travel = ball.velocity.Unit
		local along = math.max((nearest - from):Dot(travel) - 1.5, 0)
		return from + travel * along
	end
	-- Just short of the surface, so the burst sits on the open side of it.
	return if hit then hit.Position - ball.velocity.Unit * 0.25 else nil
end

local function step(dt: number)
	for root, hold in holds do
		hold.left -= dt
		if hold.left <= 0 then
			drop(root)
		end
	end
	-- Copies, because a burst can end the match and clear these lists under us.
	for _, tnt in table.clone(tnts) do
		local index = table.find(tnts, tnt)
		if index then
			tnt.age += dt
			if tnt.age >= TNT.FuseSeconds then
				table.remove(tnts, index)
				explodeTnt(tnt)
			else
				-- Flashes quicker as the fuse runs down.
				local lit = math.floor(tnt.age * tnt.age * 2) % 2 == 1
				local color = if lit then WHITE else RED
				if tnt.part.Color ~= color then
					tnt.part.Color = color
				end
			end
		end
	end
	for _, ball in table.clone(balls) do
		if table.find(balls, ball) then
			local time = math.min(dt, FIREBALL.Lifetime - ball.age)
			ball.age += dt
			local goal = ball.part.Position + ball.velocity * time
			local center = contact(ball, goal)
			if not center and ball.age >= FIREBALL.Lifetime then
				center = goal
			end
			if center then
				table.remove(balls, table.find(balls, ball) :: number)
				explodeBall(ball, center)
			else
				ball.part.Position = goal
			end
		end
	end
end

local function throwTnt(player: Player, team: string, root: BasePart, aim: Vector3): (() -> ())?
	local flatX, _, flatZ = Rules.direction(aim.X, 0, aim.Z)
	local cell = Rules.placeCell(root.Position, flatX or 0, flatZ or 0, TNT.PlaceDistance, function(at)
		return World.at(at) ~= nil
	end)
	if not cell then
		return nil
	end
	return function()
		local part = newPart("TNT", SIZE * 0.8, Grid.toWorld(cell), RED, Enum.Material.SmoothPlastic)
		part.Parent = folder
		table.insert(tnts, { part = part, attacker = player, team = team, age = 0 })
	end
end

local function throwFireball(player: Player, team: string, root: BasePart, aim: Vector3): (() -> ())?
	return function()
		local part = newPart("Fireball", 1.6, root.Position, Color3.fromHex("F97316"), Enum.Material.Neon)
		part.Shape = Enum.PartType.Ball
		part.Parent = folder
		local velocity = aim * FIREBALL.Speed
		table.insert(balls, { part = part, attacker = player, team = team, age = 0, velocity = velocity })
	end
end

-- Each checks the request and returns what to do once it has been paid for.
local THROWS = { tnt = throwTnt, fireball = throwFireball }

local function onUseItem(player: Player, itemId: unknown, rawAim: unknown)
	if itemId ~= "tnt" and itemId ~= "fireball" then
		return
	end
	local id = itemId :: "tnt" | "fireball"
	local team, state = Round.activeTeam(player), Roster.get(player)
	local _, root = Roster.body(player)
	if not (team and state and root and typeof(rawAim) == "Vector3") then
		return
	end
	local aim = rawAim :: Vector3
	local x, y, z = Rules.direction(aim.X, aim.Y, aim.Z)
	if not (x and y and z) or (state.inventory.items[id] or 0) < 1 then
		return
	end
	local release = THROWS[id](player, team, root, Vector3.new(x, y, z))
	if not release or not Roster.tryUse(state, id, (Config.Items :: any)[id].Cooldown) then
		return
	end
	if Inventory.useItem(state.inventory, id) then
		state.protectedUntil = 0 -- attacking gives up spawn protection
		release()
		Roster.sendInventory(player)
	end
end

local function clear()
	for root in holds do
		drop(root)
	end
	for _, list in { tnts :: { Thrown }, balls :: any } do
		for _, thrown in list do
			thrown.part:Destroy()
		end
		table.clear(list)
	end
end

return {
	start = function()
		folder = Instance.new("Folder")
		folder.Name = "Explosives"
		folder.Parent = workspace
		walls = RaycastParams.new()
		walls.FilterType = Enum.RaycastFilterType.Include
		walls.FilterDescendantsInstances = World.Folders
		walls.RespectCanCollide = true -- generator pads and vents let fireballs through

		Net.UseItem.OnServerEvent:Connect(onUseItem)
		Signals.Step.on(step)
		Signals.MatchStarted.on(clear)
		Signals.MatchEnded.on(clear)
		Signals.WorldReset.on(clear)
		-- What a leaver threw still goes off, but nobody is credited for it.
		Signals.PlayerRemoving.on(function(player: Player)
			for _, list in { tnts :: { Thrown }, balls :: any } do
				for _, thrown in list do
					if thrown.attacker == player then
						thrown.attacker = nil
					end
				end
			end
		end)
	end,
}
