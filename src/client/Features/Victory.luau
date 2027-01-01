--!strict
-- Victory celebrations: once the match is over, each winner still standing who wears one gets it around them.
-- Only anchored, untouchable parts drawn on this client; the characters themselves are never touched.
-- Everything stays within 10 studs of the player sideways, and goes when the match state leaves "Ended".
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Cosmetics = require(Shared.Cosmetics)
local Net = require(Shared.Net)
local Rules = require(Shared.Rules.Victory)

-- Moves the effect: seconds since it started, and the player's root position.
type Step = (t: number, at: Vector3) -> ()
type Build = (folder: Folder, team: Color3) -> Step
type Show = { id: string, folder: Folder, step: Step, started: number }

local TAU = math.pi * 2
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder on end
local PAPER = { "EF4444", "F59E0B", "FACC15", "22C55E", "38BDF8", "A855F7", "EC4899" }

local function part(folder: Folder, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local builders: { [string]: Build } = {}

builders.victory_lanterns = function(folder)
	local lanterns = {}
	for i = 1, 8 do
		local body = part(
			folder,
			Vector3.new(1.6, 1.3, 1.3),
			Color3.fromHex(if i % 2 == 0 then "F97316" else "FBBF24"),
			Enum.PartType.Cylinder
		)
		body.Transparency = 0.15
		local top = part(folder, Vector3.new(0.25, 0.9, 0.9), Color3.fromHex("7C2D12"), Enum.PartType.Cylinder)
		local bottom = top:Clone()
		bottom.Parent = folder
		lanterns[i] = { body, top, bottom }
	end
	return function(t: number, at: Vector3)
		for i, lantern in lanterns do
			local rise = (t * 0.16 + i * 0.37) % 1
			local angle = i / #lanterns * TAU + t * 0.25
			local radius = 5 + (i % 3) * 1.5
			local position = at + Vector3.new(math.cos(angle) * radius, -1 + rise * 13, math.sin(angle) * radius)
			local base = CFrame.new(position) * UPRIGHT
			lantern[1].CFrame = base
			lantern[2].CFrame = base * CFrame.new(0.9, 0, 0)
			lantern[3].CFrame = base * CFrame.new(-0.9, 0, 0)
		end
	end
end

builders.victory_confetti = function(folder)
	local random = Random.new()
	local flakes = {}
	for i = 1, 36 do
		flakes[i] = {
			part = part(folder, Vector3.new(0.6, 0.08, 0.35), Color3.fromHex(PAPER[i % #PAPER + 1])),
			angle = random:NextNumber(0, TAU),
			radius = random:NextNumber(1.5, 7),
			offset = random:NextNumber(),
			speed = random:NextNumber(0.22, 0.34),
		}
	end
	return function(t: number, at: Vector3)
		for i, flake in flakes do
			local fall = (t * flake.speed + flake.offset) % 1
			local angle = flake.angle + math.sin(t + i) * 0.2
			local position = at
				+ Vector3.new(math.cos(angle) * flake.radius, 10 - fall * 13, math.sin(angle) * flake.radius)
			flake.part.CFrame = CFrame.new(position) * CFrame.Angles(t * 3 + i, t * 2, i)
		end
	end
end

builders.victory_ring = function(folder, team)
	local rings = {}
	for r, ring in { { radius = 5, height = -0.5, turn = 1.4 }, { radius = 3, height = 5, turn = -2 } } do
		local beads = {}
		for i = 1, 14 do
			beads[i] = part(folder, Vector3.new(0.5, 0.5, if r == 1 then 1.4 else 0.9), team)
		end
		rings[r] = { beads = beads, radius = ring.radius, height = ring.height, turn = ring.turn }
	end
	return function(t: number, at: Vector3)
		for _, ring in rings do
			local grow = math.min(1, t * 2)
			for i, bead in ring.beads do
				local angle = i / #ring.beads * TAU + t * ring.turn
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local position = at
					+ out * ring.radius * grow
					+ Vector3.yAxis * (ring.height + math.sin(angle * 2 + t * 3) * 0.4)
				bead.CFrame = CFrame.lookAt(position, position + Vector3.new(-out.Z, 0, out.X))
			end
		end
	end
end

builders.victory_stage = function(folder, team)
	local gold = Color3.fromHex("FDE68A")
	local floor = part(folder, Vector3.new(0.15, 13, 13), gold, Enum.PartType.Cylinder)
	floor.Transparency = 0.6
	local inner = part(folder, Vector3.new(0.2, 7, 7), team, Enum.PartType.Cylinder)
	inner.Transparency = 0.45
	local beams = {}
	for i = 1, 4 do
		local beam = part(folder, Vector3.new(11, 0.8, 0.8), gold, Enum.PartType.Cylinder)
		beam.Transparency = 0.6
		local lamp = part(folder, Vector3.one * 1.2, gold, Enum.PartType.Ball)
		beams[i] = { beam = beam, lamp = lamp }
	end
	return function(t: number, at: Vector3)
		local ground = at - Vector3.yAxis * 2.9
		floor.CFrame = CFrame.new(ground) * UPRIGHT
		inner.CFrame = CFrame.new(ground + Vector3.yAxis * 0.05) * UPRIGHT
		for i, light in beams do
			local angle = i / #beams * TAU + t * 0.6
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local foot = ground + out * 6.5
			-- Each beam leans in and out over the player's head.
			local aim = (Vector3.yAxis - out * (0.25 + math.sin(t * 2 + i) * 0.2)).Unit
			light.lamp.CFrame = CFrame.new(foot)
			light.beam.CFrame = CFrame.lookAt(foot + aim * 5.5, foot + aim * 12) * CFrame.Angles(0, math.pi / 2, 0)
		end
	end
end

builders.victory_fireworks = function(folder)
	local SPARKS, PERIOD = 18, 1.5
	local random = Random.new()
	local rockets = {}
	for r = 1, 3 do
		local sparks = {}
		for i = 1, SPARKS do
			-- Spread evenly over a sphere.
			local y = 1 - (i - 0.5) / SPARKS * 2
			local angle = i * 2.4
			local flat = math.sqrt(1 - y * y)
			sparks[i] = {
				part = part(folder, Vector3.one * 0.7, Color3.new(1, 1, 1), Enum.PartType.Ball),
				direction = Vector3.new(math.cos(angle) * flat, y, math.sin(angle) * flat),
			}
		end
		rockets[r] = { sparks = sparks, burst = -1, center = Vector3.zero, delay = (r - 1) * PERIOD / 3 }
	end
	return function(t: number, at: Vector3)
		for _, rocket in rockets do
			local clock = (t - rocket.delay) / PERIOD
			local burst, age = math.floor(clock), clock % 1
			if burst ~= rocket.burst then
				rocket.burst = burst
				rocket.center =
					Vector3.new(random:NextNumber(-2.8, 2.8), random:NextNumber(10, 15), random:NextNumber(-2.8, 2.8))
				local color = Color3.fromHex(PAPER[random:NextInteger(1, #PAPER)])
				for _, spark in rocket.sparks do
					spark.part.Color = color
				end
			end
			local reach = 6 * (1 - (1 - age) ^ 3)
			local middle = at + rocket.center - Vector3.yAxis * age * age * 2
			for _, spark in rocket.sparks do
				spark.part.Transparency = if clock < 0 then 1 else math.max(0, (age - 0.5) * 2)
				spark.part.Size = Vector3.one * (0.8 - age * 0.5)
				spark.part.CFrame = CFrame.new(middle + spark.direction * reach)
			end
		end
	end
end

local shows: { [Player]: Show } = {}
local celebrants: { [string]: string } = {}
local connection: RBXScriptConnection? = nil

local function remove(player: Player)
	local show = shows[player]
	if show then
		show.folder:Destroy()
		shows[player] = nil
	end
end

local function teamColor(id: string): Color3
	for _, team in Config.Teams do
		if team.Id == id then
			return Color3.fromHex(team.Color)
		end
	end
	return Color3.new(1, 1, 1)
end

local function update()
	for player in shows do
		if not player.Parent or not celebrants[tostring(player.UserId)] then
			remove(player)
		end
	end
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local team = celebrants[tostring(player.UserId)]
		if not team then
			continue
		end
		local worn = Cosmetics.worn(player, "victory")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local build = worn and builders[worn.Id]
		if not (worn and build and root and humanoid and humanoid.Health > 0) then
			remove(player)
			continue
		end
		local show = shows[player]
		if not show or show.id ~= worn.Id then
			remove(player)
			local folder = Instance.new("Folder")
			folder.Name = `Victory_{player.Name}`
			local step = build(folder, teamColor(team))
			step(0, root.Position)
			folder.Parent = workspace
			show = { id = worn.Id, folder = folder, step = step, started = now }
			shows[player] = show
		end
		local current = show :: Show
		current.step(now - current.started, root.Position)
	end
end

local function apply(match: Rules.Match?)
	celebrants = Rules.celebrants(match)
	if next(celebrants) then
		connection = connection or RunService.RenderStepped:Connect(update)
		return
	end
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for player in shows do
		remove(player)
	end
end

return {
	start = function()
		Net.MatchState.OnClientEvent:Connect(apply)
		Players.PlayerRemoving:Connect(remove)
	end,
}
