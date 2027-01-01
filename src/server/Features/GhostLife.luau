--!strict
-- Turns a finally-dead player with a living teammate into a ghost, flies it, and takes it away again.
-- A ghost is its own little model, not a character: with no Humanoid nothing can hurt it, pick things up
-- as it, or switch its parts' collision back on. The server moves it, so walls don't matter.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ActiveMap = require(Shared.Maps.Active)
local Map = ActiveMap.Map
local Net = require(Shared.Net)
local Ghosts = require(script.Parent.Parent.Ghosts)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local SEND_LIMIT = 1 / 30
local HOLD_SECONDS = 0.5 -- a direction that isn't repeated stops, in case the client goes quiet

local function edge(cell: { x: number, y: number, z: number }): Vector3
	return Vector3.new(cell.x, cell.y, cell.z) * Config.CellSize
end

type Flight = {
	team: string,
	model: Model?, -- nil while waiting out the delay
	root: BasePart?,
	direction: Vector3,
	heard: number,
	forced: boolean, -- Studio playtests: no teammate needed
}

local GhostLife = {}
local flights: { [Player]: Flight } = {}

local folder = Instance.new("Folder")
folder.Name = "Ghosts"
folder.Parent = workspace

local function clamp(position: Vector3): Vector3
	local low, high = edge(Map.Bounds.min), edge(Map.Bounds.max)
	return Vector3.new(
		math.clamp(position.X, low.X, high.X),
		math.clamp(position.Y, low.Y, high.Y),
		math.clamp(position.Z, low.Z, high.Z)
	)
end

-- Studs up of the lowest ground on the map: anyone below it has fallen off.
local function lowestFloor(): number
	local lowest = math.huge
	for _, box in Map.Boxes do
		lowest = math.min(lowest, (box.max.y + 0.5) * Config.CellSize)
	end
	return lowest
end

-- Just above where they died, or over the middle if they fell off the islands.
local function spawnPoint(player: Player): Vector3
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local position = root.Position
		if position.Y > lowestFloor() and (clamp(position) - position).Magnitude < 0.01 then
			return clamp(position + Vector3.new(0, 4, 0))
		end
	end
	return edge(Map.Middle)
end

local function build(player: Player, team: string, position: Vector3): (Model, BasePart)
	local color = Color3.new(1, 1, 1)
	for _, info in Config.Teams do
		if info.Id == team then
			color = Color3.fromHex(info.Color)
		end
	end
	local model = Instance.new("Model")
	model.Name = `Ghost_{player.UserId}`
	-- So a ghost never streams in as half a ghost.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local function part(name: string, shape: Enum.PartType, size: Vector3, offset: CFrame, tint: Color3): Part
		local result = Instance.new("Part")
		result.Name = name
		result.Shape = shape
		result.Size = size
		result.CFrame = CFrame.new(position) * offset
		result.Color = tint
		result.Material = Enum.Material.SmoothPlastic
		result.Transparency = 0.5
		result.Anchored = true
		result.CanCollide = false
		result.CanTouch = false
		result.CanQuery = false
		result.CastShadow = false
		result.Parent = model
		return result
	end

	local root = part("HumanoidRootPart", Enum.PartType.Block, Vector3.new(2, 2, 1), CFrame.identity, color)
	root.Transparency = 1
	local ball, block = Enum.PartType.Ball, Enum.PartType.Block
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- cylinders lie along X until turned
	part("Head", ball, Vector3.one * 2.6, CFrame.new(0, 0.9, 0), color)
	part("Body", Enum.PartType.Cylinder, Vector3.new(1.8, 2.6, 2.6), CFrame.new(0, 0, 0) * upright, color)
	for i, x in { -0.8, 0, 0.8 } do
		local drop = if i == 2 then -1.45 else -1.2
		part("Wisp", ball, Vector3.one * 0.9, CFrame.new(x, drop, 0), color)
	end
	for _, x in { -0.45, 0.45 } do
		local eye = part("Eye", block, Vector3.new(0.35, 0.55, 0.2), CFrame.new(x, 1.1, -1.22), Color3.new())
		eye.Transparency = 0.1
	end

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 20)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 70
	gui.Adornee = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.5
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.Text = player.DisplayName
	label.Parent = gui
	gui.Parent = root

	model.PrimaryPart = root
	model.Parent = folder
	return model, root
end

local function appear(player: Player, flight: Flight, position: Vector3)
	local model, root = build(player, flight.team, position)
	flight.model, flight.root = model, root
	local body = player.Character
	if body then
		player.Character = nil :: any
		body:Destroy()
	end
	-- With no character, this is what streams the map in around the ghost.
	player.ReplicationFocus = root
	Ghosts.set(player, { player = player, team = flight.team, root = root })
	Net.GhostState:FireClient(player, { active = true, team = flight.team, model = model.Name })
end

local function remove(player: Player)
	local flight = flights[player]
	if not flight then
		return
	end
	flights[player] = nil
	Ghosts.set(player, nil)
	if flight.model then
		flight.model:Destroy()
		player.ReplicationFocus = nil :: any
	end
end

local function release(player: Player)
	if flights[player] then
		remove(player)
		Round.sendToLobby(player)
		Net.GhostState:FireClient(player, { active = false })
	end
end

local function releaseAll()
	for player in table.clone(flights) do
		release(player)
	end
end

local function begin(player: Player, team: string, forced: boolean): Flight
	local flight: Flight = {
		team = team,
		model = nil,
		root = nil,
		direction = Vector3.zero,
		heard = 0,
		forced = forced,
	}
	flights[player] = flight
	return flight
end

local function onFinalDeath(player: Player, team: string): boolean
	if flights[player] then
		return true
	end
	if Round.phase() ~= "Playing" or Round.livingCount(team) == 0 then
		return false
	end
	local position = spawnPoint(player)
	local flight = begin(player, team, false)
	Net.GhostState:FireClient(player, { active = false, returningIn = Config.Ghosts.Delay })
	task.delay(Config.Ghosts.Delay, function()
		-- Anything that ends a ghost also removes its flight, which cancels this.
		if flights[player] == flight and not flight.model then
			appear(player, flight, position)
		end
	end)
	return true
end

local function onMove(player: Player, direction: unknown)
	local flight, state = flights[player], Roster.get(player)
	if not (flight and flight.model and state) or typeof(direction) ~= "Vector3" then
		return
	end
	local value = direction :: Vector3
	-- Written so that NaN and infinity fail too.
	if not (value.Magnitude <= 1.001) then
		return
	end
	-- Stopping is always allowed.
	if value ~= Vector3.zero and not Roster.tryUse(state, "ghostMove", SEND_LIMIT) then
		return
	end
	flight.direction = value
	flight.heard = os.clock()
end

local function step(dt: number)
	local now = os.clock()
	for player, flight in flights do
		if not flight.forced and Round.livingCount(flight.team) == 0 then
			release(player)
			continue
		end
		local model, root = flight.model, flight.root
		if model and root and flight.direction ~= Vector3.zero and now - flight.heard <= HOLD_SECONDS then
			local direction = flight.direction
			local position = clamp(root.Position + direction * Config.Ghosts.Speed * dt)
			local flat = Vector3.new(direction.X, 0, direction.Z)
			local facing = if flat.Magnitude > 0.05 then flat.Unit else root.CFrame.LookVector
			model:PivotTo(CFrame.lookAt(position, position + facing))
		end
	end
end

-- For playtests (see GhostDebug): a ghost right now, without a teammate or a final death.
function GhostLife.force(player: Player): boolean
	local team = Round.activeTeam(player)
	if not team or flights[player] then
		return false
	end
	local position = spawnPoint(player)
	appear(player, begin(player, team, true), position)
	return true
end

function GhostLife.start()
	Round.outHandler = onFinalDeath
	Net.GhostMove.OnServerEvent:Connect(onMove)
	Signals.Step.on(step)
	Signals.MatchEnded.on(releaseAll)
	Signals.WorldReset.on(releaseAll)
	Signals.PlayerRemoving.on(remove)
end

return GhostLife
