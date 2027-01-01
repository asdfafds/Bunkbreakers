--!strict
-- Studio only: plays a whole match between two real clients and hands the results back. It runs only when a test
-- is started like this from the Studio command bar (see docs/TWO_PLAYER_TEST.md), never on a live server:
--   print(game:GetService("HttpService"):JSONEncode(
--       game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, { twoPlayer = true })))
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LIMIT_SECONDS = 150

local function run(service: any)
	local server = script.Parent.Parent
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local Config = require(Shared.Config)
	local Grid = require(Shared.Grid)
	local Course = require(Shared.Rules.PracticeCourse)
	local Walk = require(Shared.Rules.Walk)
	local ActiveMap = require(Shared.Maps.Active)
	local Map = ActiveMap.Map
	local Ghosts = require(server.Ghosts)
	local Roster = require(server.Roster)
	local Round = require(server.Round)
	local Signals = require(server.Signals)
	local World = require(server.World)

	local results: { [string]: any } = { log = {} }
	local started = os.clock()
	local finished = false
	local function log(text: string)
		table.insert(results.log, string.format("%.1f %s", os.clock() - started, text))
	end
	local function finish()
		if finished then
			return
		end
		finished = true
		local problems = {}
		for _, entry in game:GetService("LogService"):GetLogHistory() do
			if
				entry.messageType == Enum.MessageType.MessageWarning
				or entry.messageType == Enum.MessageType.MessageError
			then
				if #problems < 15 then
					table.insert(problems, string.sub(entry.message, 1, 200))
				end
			end
		end
		results.serverProblems = problems
		service:EndTest(results)
	end
	-- Whatever goes wrong, the test ends and the client windows close.
	task.delay(LIMIT_SECONDS, function()
		log("time limit")
		finish()
	end)

	local folder = Instance.new("Folder")
	folder.Name = "TwoPlayerDriver"
	local call = Instance.new("RemoteFunction")
	call.Name = "Call"
	call.Parent = folder
	local ready = Instance.new("RemoteEvent")
	ready.Name = "Ready"
	ready.Parent = folder
	local readyPlayers: { Player } = {}
	ready.OnServerEvent:Connect(function(player, problem)
		if problem then
			log(`{player.Name} client script failed: {string.sub(tostring(problem), 1, 300)}`)
			return
		end
		log(`{player.Name} ready`)
		table.insert(readyPlayers, player)
	end)
	folder.Parent = ReplicatedStorage
	Players.PlayerAdded:Connect(function(player)
		log(`{player.Name} joined`)
	end)

	local deaths: { any } = {}
	local spawnedAt: { [Player]: number } = {}
	local matchStarts, resets = 0, 0
	local ended: any = nil
	Signals.PlayerDied.on(function(player: Player, by: number?, final: boolean)
		table.insert(deaths, { player = player.UserId, by = by, final = final, at = os.clock() })
	end)
	Signals.PlayerSpawned.on(function(player: Player)
		spawnedAt[player] = os.clock()
	end)
	Signals.MatchStarted.on(function()
		matchStarts += 1
	end)
	Signals.MatchEnded.on(function(winner: string?)
		ended = { winner = winner }
	end)
	Signals.WorldReset.on(function()
		resets += 1
	end)

	local function await(what: string, seconds: number, condition: () -> any): boolean
		local from = os.clock()
		while not condition() do
			if os.clock() - from > seconds then
				log("TIMEOUT waiting for " .. what)
				return false
			end
			task.wait()
		end
		return true
	end
	local function invoke(player: Player, command: string, ...: any): any
		local ok, value = pcall(call.InvokeClient, call, player, command, ...)
		if not ok then
			log(`client call {command} failed: {value}`)
			return nil
		end
		return value
	end
	local function humanoidOf(player: Player): Humanoid?
		return if player.Character then player.Character:FindFirstChildOfClass("Humanoid") else nil
	end
	local function rootOf(player: Player): BasePart
		return (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	end
	local function round(v: Vector3): { number }
		return { math.round(v.X * 100) / 100, math.round(v.Y * 100) / 100, math.round(v.Z * 100) / 100 }
	end
	local function flat(a: Vector3, b: Vector3): number
		return math.round(Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude * 100) / 100
	end
	local function vector(t: { number }): Vector3
		return Vector3.new(t[1], t[2], t[3])
	end

	if not await("two ready clients", 60, function()
		return #readyPlayers >= 2
	end) then
		log(`players in the server: {#Players:GetPlayers()}`)
		finish()
		return
	end
	local a, b = readyPlayers[1], readyPlayers[2]
	log("both clients ready")
	if not await("the match", 15, function()
		return Round.phase() == "Playing"
	end) then
		finish()
		return
	end
	task.wait(1)
	local teamA, teamB = Round.teamOf(a), Round.teamOf(b)
	results.match = { teamA = teamA, teamB = teamB, practice = Round.isPractice(), mode = Round.mode().Id }
	if not (teamA and teamB and teamA ~= teamB) then
		log("the two players are not on different teams")
		finish()
		return
	end
	local baseB: any
	for _, base in Map.Bases do
		if base.team == teamB then
			baseB = base
		end
	end

	local function solid(x: number, y: number, z: number): boolean
		return World.at({ x = x, y = y, z = z }) ~= nil
	end
	-- A flat strip on the victim's island, hitting along it so knockback doesn't leave the island.
	local home = Grid.standing(baseB.spawn)
	local stripStart, stripX, stripZ = Walk.strip(solid, baseB.spawn, 6, 10)
	if not stripStart then
		log("no open strip on the victim's island")
		finish()
		return
	end
	local along = Vector3.new(stripX, 0, stripZ)
	local attackerSpot = Grid.standing(stripStart)
	local victimSpot = attackerSpot + along * 5
	local function place()
		(a.Character :: Model):PivotTo(CFrame.lookAt(attackerSpot, victimSpot));
		(b.Character :: Model):PivotTo(CFrame.lookAt(victimSpot, attackerSpot))
	end
	local function aim(): Vector3
		return (rootOf(b).Position - rootOf(a).Position).Unit
	end

	task.wait(Config.Combat.SpawnProtection)
	place()
	task.wait(1.2)
	local seenA, seenB = invoke(a, "report", b.UserId), invoke(b, "report", a.UserId)
	if seenA and seenB and seenA.pos and seenB.pos then
		results.afterTeleport = {
			attackerServerVsClient = flat(rootOf(a).Position, vector(seenA.pos)),
			victimServerVsClient = flat(rootOf(b).Position, vector(seenB.pos)),
		}
	end

	-- One swing, with both sides watching the victim.
	local clientPath: any = nil
	task.spawn(function()
		clientPath = invoke(b, "sample", 1.8)
	end)
	task.wait(0.2)
	local from, health = rootOf(b).Position, (humanoidOf(b) :: Humanoid).Health
	invoke(a, "swing", aim())
	local serverFar, serverHigh = 0, 0
	local swung = os.clock()
	while os.clock() - swung < 1.4 do
		local at = rootOf(b).Position
		serverFar = math.max(serverFar, flat(from, at))
		serverHigh = math.max(serverHigh, at.Y - from.Y)
		task.wait()
	end
	await("the client's samples", 3, function()
		return clientPath
	end)
	local knockback: { [string]: any } = {
		damage = health - (humanoidOf(b) :: Humanoid).Health,
		serverStuds = serverFar,
		serverHeight = math.round(serverHigh * 100) / 100,
		serverEnd = round(rootOf(b).Position),
	}
	if clientPath and #clientPath > 1 then
		local origin = vector(clientPath[1])
		local far, high, biggestBack, last = 0, 0, 0, 0
		for _, point in clientPath do
			local at = vector(point)
			local out = flat(origin, at)
			far = math.max(far, out)
			high = math.max(high, at.Y - origin.Y)
			biggestBack = math.max(biggestBack, last - out)
			last = out
		end
		knockback.clientStuds = far
		knockback.clientHeight = math.round(high * 100) / 100
		knockback.clientEnd = clientPath[#clientPath]
		knockback.clientBiggestStepBack = math.round(biggestBack * 100) / 100
		knockback.endGap = flat(vector(clientPath[#clientPath]), rootOf(b).Position)
	end
	results.knockback = knockback
	log(`first hit did {knockback.damage}`)

	-- Keep swinging until the victim drops. Returns how many landed.
	local function kill(landed: number): number
		local count = #deaths
		for _ = 1, 14 do
			if #deaths > count then
				break
			end
			place()
			task.wait(0.6)
			local humanoid = humanoidOf(b) :: Humanoid
			local before = humanoid.Health
			invoke(a, "swing", aim())
			if await("the hit", 1, function()
				return humanoid.Health < before or #deaths > count
			end) then
				landed += 1
			end
		end
		await("the death", 1, function()
			return #deaths > count
		end)
		return landed
	end

	local stateA, stateB = Roster.get(a) :: Roster.State, Roster.get(b) :: Roster.State
	stateB.inventory.resources.silver = 25
	local silverBefore = stateA.inventory.resources.silver
	local hitsToKill = kill(if knockback.damage > 0 then 1 else 0)
	local first = deaths[1]
	results.firstKill = {
		hits = hitsToKill,
		credited = first ~= nil and first.by == a.UserId,
		final = first and first.final,
		silverTaken = stateA.inventory.resources.silver - silverBefore,
	}
	log(`first kill after {hitsToKill} hits`)
	if not first then
		finish()
		return
	end

	await("the respawn", 12, function()
		return (spawnedAt[b] or 0) > first.at
	end)
	local respawnAfter = (spawnedAt[b] or 0) - first.at
	task.wait(1.2)
	seenB = invoke(b, "report", a.UserId)
	results.respawn = {
		seconds = math.round(respawnAfter * 100) / 100,
		studsFromSpawn = flat(rootOf(b).Position, home),
		health = (humanoidOf(b) :: Humanoid).Health,
		client = seenB,
	}
	log("respawned")

	local bedCell = baseB.bed[1]
	local bed = Vector3.new(bedCell.x, bedCell.y, bedCell.z)
	for _ = 1, 10 do
		if not Round.bedUp(teamB) then
			break
		end
		-- From above, or from in front of the bed if the map has something over it.
		local above = Grid.toWorld(bedCell) + Vector3.new(0, 5, 0)
		if solid(bedCell.x, bedCell.y + 1, bedCell.z) or solid(bedCell.x, bedCell.y + 2, bedCell.z) then
			above = Grid.standing(Course.station(baseB, 2))
		end
		(a.Character :: Model):PivotTo(CFrame.new(above))
		task.wait(0.35)
		invoke(a, "breakBlock", bed)
	end
	task.wait(0.3)
	results.bedBroken = not Round.bedUp(teamB)
	log(`bed broken: {results.bedBroken}`)

	task.wait(math.max(0, Config.Combat.SpawnProtection - (os.clock() - spawnedAt[b])))
	local finalHits = kill(0)
	local last = deaths[#deaths]
	task.wait(1)
	seenA, seenB = invoke(a, "report", b.UserId), invoke(b, "report", a.UserId)
	results.finalKill = {
		hits = finalHits,
		final = last.final,
		credited = last.by == a.UserId,
		winner = ended and ended.winner,
		victimIsGhost = Ghosts.get(b) ~= nil,
		clientA = seenA,
		clientB = seenB,
	}
	log(`match ended, winner {tostring(ended and ended.winner)}`)

	await("the reset", Config.Match.EndedSeconds + 3, function()
		return resets > 0
	end)
	task.wait(1.5)
	local blocks = workspace:FindFirstChild("Blocks")
	results.reset = {
		phase = Round.phase(),
		blocksLeft = if blocks then #blocks:GetChildren() else nil,
		aHeight = math.round(rootOf(a).Position.Y),
		bHeight = math.round(rootOf(b).Position.Y),
	}
	log("back in the lobby")

	ended = nil
	await("the second match", 12, function()
		return matchStarts > 1
	end)
	task.wait(1.5)
	seenA, seenB = invoke(a, "report", b.UserId), invoke(b, "report", a.UserId)
	local newA, newB = Round.teamOf(a), Round.teamOf(b)
	results.secondMatch = {
		phase = Round.phase(),
		differentTeams = newA ~= nil and newB ~= nil and newA ~= newB,
		bedsUp = newA ~= nil and newB ~= nil and Round.bedUp(newA) and Round.bedUp(newB),
		silver = (Roster.get(b) :: Roster.State).inventory.resources.silver,
		health = (humanoidOf(b) :: Humanoid).Health,
		clientA = seenA,
		clientB = seenB,
	}
	log("second match")

	invoke(b, "leave")
	await("the leaver", 6, function()
		return #Players:GetPlayers() == 1
	end)
	task.wait(0.5)
	results.leaver =
		{ players = #Players:GetPlayers(), phase = Round.phase(), winnerIsStayer = ended and ended.winner == newA }
	finish()
end

return {
	start = function()
		if not RunService:IsStudio() then
			return
		end
		local ok, service = pcall(function()
			return game:GetService("StudioTestService") :: any
		end)
		if not ok then
			return
		end
		local read, args = pcall(service.GetTestArgs, service)
		if read and type(args) == "table" and args.twoPlayer == true then
			(require(script.Parent.Parent.Round) :: any).waitForPlayers(2)
			task.spawn(run, service)
		end
	end,
}
