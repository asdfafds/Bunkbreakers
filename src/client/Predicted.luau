--!strict
-- Blocks you've asked for that the server hasn't built yet. They are real to your own character, so bridging
-- works at any ping, and they vanish if the server never builds them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)

type Cell = { x: number, y: number, z: number }
type Waiting = { part: Part, kind: string, expires: number, sentAt: number, order: number }

local SIZE = Config.CellSize

local folder = Instance.new("Folder")
folder.Name = "Predicted"
folder.Parent = workspace

local waiting: { [Vector3]: Waiting } = {}
local watched: Instance? = nil
local added = 0

local Predicted = { folder = folder }

local function remove(key: Vector3)
	local entry = waiting[key]
	if entry then
		entry.part:Destroy()
		waiting[key] = nil
	end
end

-- The server's own part has arrived, so ours makes way for it.
local function confirm(child: Instance)
	if child:IsA("BasePart") then
		local cell = Grid.toCell(child.Position)
		remove(Vector3.new(cell.x, cell.y, cell.z))
	end
end

function Predicted.add(cell: Cell, kind: string, team: string?)
	local info = (Config.Blocks :: any)[kind]
	local color = Color3.fromHex(info.Color)
	if info.TeamColored then
		for _, entry in Config.Teams do
			if entry.Id == team then
				color = Color3.fromHex(entry.Color)
			end
		end
	end
	local part = Instance.new("Part")
	part.Name = kind
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.one * SIZE
	part.Position = Grid.toWorld(cell)
	part.Color = color
	part.Material = (Enum.Material :: any)[info.Material]
	part.Parent = folder
	local key = Vector3.new(cell.x, cell.y, cell.z)
	remove(key)
	added += 1
	local now = os.clock()
	-- Long enough to ask again a couple of times over a slow connection.
	local wait = math.clamp(1.2 + 4 * Players.LocalPlayer:GetNetworkPing(), 1.2, 3)
	waiting[key] = { part = part, kind = kind, expires = now + wait, sentAt = now, order = added }
end

-- The oldest block that has gone unanswered long enough to ask for again. A request that arrives bunched up with
-- the one before is dropped, and every block hanging off that one is then refused too.
function Predicted.resend(): (Vector3?, string?)
	local now = os.clock()
	-- Asking too soon would crowd out new blocks on a slow connection.
	local after = 0.45 + 2 * Players.LocalPlayer:GetNetworkPing()
	local oldest: Waiting?, at: Vector3? = nil, nil
	for key, entry in waiting do
		if now - entry.sentAt > after and (not oldest or entry.order < oldest.order) then
			oldest, at = entry, key
		end
	end
	if not oldest then
		return nil, nil
	end
	oldest.sentAt = now
	return at, oldest.kind
end

function Predicted.waiting(kind: string): number
	local count = 0
	for _, entry in waiting do
		if entry.kind == kind then
			count += 1
		end
	end
	return count
end

-- Call every frame. Returns true if a block was given up on.
function Predicted.step(playing: boolean): boolean
	local blocks = workspace:FindFirstChild("Blocks")
	if blocks and blocks ~= watched then
		watched = blocks
		blocks.ChildAdded:Connect(confirm)
	end
	local now, expired = os.clock(), false
	for key, entry in waiting do
		if not playing or entry.expires <= now then
			remove(key)
			expired = true
		end
	end
	return expired
end

return Predicted
