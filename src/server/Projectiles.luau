--!strict
-- Things that fly. The server steps them and raycasts each step; nothing physical exists or replicates.
-- With `effect` set, clients are sent Effect(effect, {id, origin, velocity, gravity, lifetime, team}) on
-- launch and Effect(effect .. "End", {id, position, stuck}) when it stops, and draw it themselves.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Hittables = require(script.Parent.Hittables)
local Signals = require(script.Parent.Signals)
local Targets = require(script.Parent.Targets)
local World = require(script.Parent.World)

export type Launch = {
	origin: Vector3,
	velocity: Vector3,
	gravity: number, -- studs per second squared, downwards
	radius: number, -- how close it must pass to a body
	owner: Player?, -- nil for a bot
	team: string, -- never hits this team
	lifetime: number,
	-- Called once, for a body (target) or a surface (nil). Not called if the lifetime runs out.
	onHit: (target: Targets.Target?, position: Vector3, normal: Vector3) -> (),
	effect: string?,
	strikes: boolean?, -- damages the other teams' Hittables, and stops on them
}
type Live = { id: number, launch: Launch, position: Vector3, velocity: Vector3, age: number }

local MAX_STEP = 0.1 -- a long server hitch slows arrows rather than letting them skip far ahead
local BODY_SQUASH = 0.6 -- bodies are taller than wide: heights count for this much

local Projectiles = {}
local live: { [number]: Live } = {}
local lastId = 0

local walls = RaycastParams.new()
walls.FilterType = Enum.RaycastFilterType.Include
walls.FilterDescendantsInstances = World.Folders
walls.RespectCanCollide = true -- generator pads and vents let arrows through

local function finish(item: Live, position: Vector3, stuck: boolean)
	live[item.id] = nil
	if item.launch.effect then
		Net.Effect:FireAllClients(`{item.launch.effect}End`, { id = item.id, position = position, stuck = stuck })
	end
end

-- The first body the segment passes, and how far along the segment (0 to 1) that happens.
local function firstBody(launch: Launch, from: Vector3, to: Vector3, targets: { Targets.Target })
	local squash = Vector3.new(1, BODY_SQUASH, 1)
	local path = (to - from) * squash
	local lengthSquared = path:Dot(path)
	local best: Targets.Target?, bestAt = nil, math.huge
	for _, target in targets do
		if
			target.team ~= launch.team
			and not target.isProtected
			and target.humanoid.Health > 0
			and not (launch.owner and target.id == launch.owner.UserId)
		then
			local toBody = (target.root.Position - from) * squash
			local along = if lengthSquared > 0 then math.clamp(toBody:Dot(path) / lengthSquared, 0, 1) else 0
			if along < bestAt and (toBody - path * along).Magnitude <= launch.radius then
				best, bestAt = target, along
			end
		end
	end
	return best, bestAt
end

local function advance(item: Live, dt: number, targets: { Targets.Target })
	local launch = item.launch
	dt = math.min(dt, MAX_STEP, launch.lifetime - item.age)
	local pull = Vector3.new(0, -launch.gravity, 0)
	local from = item.position
	local to = from + item.velocity * dt + pull * (dt * dt / 2)

	local wall = workspace:Raycast(from, to - from, walls)
	local stop = if wall then wall.Position else to
	local target, along = firstBody(launch, from, stop, targets)
	local thing, thingAlong = nil :: Hittables.Thing?, math.huge
	if launch.strikes then
		thing, thingAlong = Hittables.touching(from, stop, launch.radius, launch.team)
	end
	if thing and thingAlong < along then
		finish(item, from:Lerp(stop, thingAlong), false)
		thing.hit(1)
	elseif target then
		local position = from:Lerp(stop, along)
		finish(item, position, false)
		launch.onHit(target, position, -item.velocity.Unit)
	elseif wall then
		finish(item, wall.Position, true)
		launch.onHit(nil, wall.Position, wall.Normal)
	else
		item.position = to
		item.velocity += pull * dt
		item.age += dt
		if item.age >= launch.lifetime - 1e-6 then
			finish(item, to, false)
		end
	end
end

function Projectiles.launch(launch: Launch): number
	lastId += 1
	live[lastId] = { id = lastId, launch = launch, position = launch.origin, velocity = launch.velocity, age = 0 }
	if launch.effect then
		Net.Effect:FireAllClients(launch.effect, {
			id = lastId,
			origin = launch.origin,
			velocity = launch.velocity,
			gravity = launch.gravity,
			lifetime = launch.lifetime,
			team = launch.team,
		})
	end
	return lastId
end

-- Removes one player's projectiles, or all of them, without hitting anything.
function Projectiles.clear(owner: Player?)
	for _, item in table.clone(live) do
		if owner == nil or item.launch.owner == owner then
			finish(item, item.position, false)
		end
	end
end

function Projectiles.count(): number
	local count = 0
	for _ in live do
		count += 1
	end
	return count
end

Signals.Step.on(function(dt: number)
	if next(live) == nil then
		return
	end
	local targets = Targets.all()
	-- A copy, because a hit may launch or clear projectiles.
	for id, item in table.clone(live) do
		if live[id] then
			local ok, message = pcall(advance, item, dt, targets)
			if not ok then
				live[id] = nil
				warn(`Projectile {id} failed: {message}`)
			end
		end
	end
end)
Signals.WorldReset.on(function()
	Projectiles.clear()
end)
Signals.PlayerRemoving.on(function(player: Player)
	Projectiles.clear(player)
end)

return Projectiles
