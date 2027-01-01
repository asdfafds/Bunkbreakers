--!strict
-- What a ghost can do to the living: ping and spook. Also tells enemies when a ghost is close.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)
local Targets = require(script.Parent.Parent.Targets)

local SETTINGS = Config.Ghosts
-- Ghosts hear about enemies a little beyond reach, so the client has them when they close in.
local LIST_RANGE = math.max(SETTINGS.PingRange, SETTINGS.SpookRange) + 15

local pingedUntil: { [string]: number } = {} -- by team and target, one ping at a time
local shimmering: { [Player]: boolean } = {}
local powered: { [Player]: boolean } = {} -- players told that they have ghost buttons
local sinceTick = 0

local function effect(player: Player, name: string, data: any)
	Net.Effect:FireClient(player, name, data)
end

local function sendPowers(player: Player, ghost: Ghosts.Ghost)
	local state = Roster.get(player)
	if not state then
		return
	end
	local targets = {}
	for _, target in Targets.all() do
		if target.team ~= ghost.team and (target.root.Position - ghost.root.Position).Magnitude <= LIST_RANGE then
			table.insert(targets, { id = target.id, model = target.root.Parent })
		end
	end
	local now = os.clock()
	powered[player] = true
	effect(player, "GhostPowers", {
		active = true,
		pingIn = math.max(0, (state.cooldowns.ghostPing or 0) - now),
		spookIn = math.max(0, (state.cooldowns.ghostSpook or 0) - now),
		targets = targets,
	})
end

-- At most one a second, or a flood of requests would be answered one for one.
local function refuse(player: Player, message: string)
	local state = Roster.get(player)
	if state and Roster.tryUse(state, "ghostNotice", 1) then
		Net.Notice:FireClient(player, message)
	end
end

-- The ghost and the enemy, only if this request is one a ghost may make right now.
local function validate(player: Player, targetId: unknown, range: number): (Ghosts.Ghost?, Targets.Target?)
	local ghost = Ghosts.get(player)
	if not ghost or Round.phase() ~= "Playing" then
		return nil, nil
	end
	-- NaN fails the first test, infinity the second.
	if type(targetId) ~= "number" or targetId ~= math.floor(targetId) or math.abs(targetId) > 2 ^ 53 then
		return nil, nil
	end
	local target = Targets.find(targetId)
	if not target or target.team == ghost.team or target.humanoid.Health <= 0 then
		return nil, nil
	end
	if (target.root.Position - ghost.root.Position).Magnitude > range then
		refuse(player, "Too far away")
		return nil, nil
	end
	return ghost, target
end

local function ping(player: Player, targetId: unknown)
	local ghost, target = validate(player, targetId, SETTINGS.PingRange)
	local state = Roster.get(player)
	if not (ghost and target and state) then
		return
	end
	local key = `{ghost.team}:{target.id}`
	if os.clock() < (pingedUntil[key] or 0) then
		refuse(player, "A teammate's ghost already pinged them")
		return
	end
	if not Roster.tryUse(state, "ghostPing", SETTINGS.PingCooldown) then
		return
	end
	pingedUntil[key] = os.clock() + SETTINGS.PingSeconds
	local data = {
		id = target.id,
		model = target.root.Parent, -- arrives as nil if the client hasn't streamed it in
		position = target.root.Position,
		seconds = SETTINGS.PingSeconds,
	}
	for _, other in Players:GetPlayers() do
		local otherGhost = Ghosts.get(other)
		if Round.activeTeam(other) == ghost.team or (otherGhost and otherGhost.team == ghost.team) then
			effect(other, "GhostPinged", data)
		end
	end
	sendPowers(player, ghost)
end

local function spook(player: Player, targetId: unknown)
	local ghost, target = validate(player, targetId, SETTINGS.SpookRange)
	local state = Roster.get(player)
	if not (ghost and target and state) then
		return
	end
	if not Roster.tryUse(state, "ghostSpook", SETTINGS.SpookCooldown) then
		return
	end
	if target.player then
		effect(target.player, "GhostSpooked", {})
	end
	sendPowers(player, ghost)
end

local function ghostNear(team: string, position: Vector3): boolean
	for _, ghost in Ghosts.all() do
		if ghost.team ~= team and (ghost.root.Position - position).Magnitude <= SETTINGS.ShimmerRange then
			return true
		end
	end
	return false
end

local function tick()
	local playing = Round.phase() == "Playing"
	for _, player in Players:GetPlayers() do
		local target = if playing then Targets.ofPlayer(player) else nil
		local near = target ~= nil and ghostNear(target.team, target.root.Position)
		if near ~= (shimmering[player] == true) then
			shimmering[player] = if near then true else nil
			-- Only yes or no: where the ghost is, and who, stays secret.
			effect(player, "GhostShimmer", { near = near })
		end
		local ghost = if playing then Ghosts.get(player) else nil
		if ghost then
			sendPowers(player, ghost)
		elseif powered[player] then
			powered[player] = nil
			effect(player, "GhostPowers", { active = false })
		end
	end
end

local GhostPowers = {}

function GhostPowers.start()
	Net.GhostPing.OnServerEvent:Connect(ping)
	Net.GhostSpook.OnServerEvent:Connect(spook)
	Signals.Step.on(function(dt: number)
		sinceTick += dt
		if sinceTick >= SETTINGS.ShimmerInterval then
			sinceTick = 0
			tick()
		end
	end)
	Signals.WorldReset.on(function()
		table.clear(pingedUntil)
		tick()
	end)
	Signals.PlayerRemoving.on(function(player: Player)
		shimmering[player] = nil
		powered[player] = nil
	end)
end

return GhostPowers
