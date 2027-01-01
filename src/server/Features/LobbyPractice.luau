--!strict
-- Something to do while queued on a lobby server (Servers marks it with the workspace attribute QueueLobby):
-- dummies that show your damage, and a short bridging strip. It uses none of the match's weapons, blocks or
-- targets, so nothing here can hurt a player, earn stars or be taken into a match.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Combat = require(Shared.Rules.Combat)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Lobby = require(Shared.Maps.Lobby)
local Net = require(Shared.Net)
local Roster = require(script.Parent.Parent.Roster)
local Round = require(script.Parent.Parent.Round)
local Signals = require(script.Parent.Parent.Signals)

local SIZE = Config.CellSize
local FLOOR = Lobby.Box.max.y
local LEVEL = FLOOR + 1 -- the cell height of the ledges and the blocks between them
local STRIP_X, GAP = 5, 2 -- the gap runs from z = -GAP to GAP
local BLOCK_SECONDS = 4
local COOLDOWN = 0.25
local DUMMIES = {
	{ x = -4, tier = 1 },
	{ x = -1, tier = 3 },
	{ x = 2, tier = 4 },
}

type Dummy = { position: Vector3, tier: number, label: TextLabel }

local folder: Folder? = nil
local dummies: { Dummy } = {}
local blocks: { [number]: { part: Part, left: number } } = {} -- by z cell

local function part(name: string, position: Vector3, size: Vector3, color: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = position
	p.Color = Color3.fromHex(color)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.Parent = folder
	return p
end

local function sign(on: Part, text: string, height: number): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(8, 2.4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.MaxDistance = 70
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromHex("FFFFFF")
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	gui.Parent = on
	return label
end

local function build()
	local made = Instance.new("Folder")
	made.Name = "LobbyPractice"
	folder = made
	for _, spec in DUMMIES do
		local foot = Grid.toWorld({ x = spec.x, y = FLOOR, z = -5 }) + Vector3.new(0, SIZE / 2, 0)
		part("DummyPost", foot + Vector3.new(0, 1, 0), Vector3.new(0.6, 2, 0.6), "A9743F")
		local body = part("Dummy", foot + Vector3.new(0, 3.2, 0), Vector3.new(2, 2.4, 1), "D6B370")
		part("DummyHead", foot + Vector3.new(0, 5, 0), Vector3.new(1.2, 1.2, 1.2), "D6B370")
		local title = `{Config.Combat.ArmorNames[spec.tier]} armor`
		table.insert(dummies, { position = body.Position, tier = spec.tier, label = sign(body, title, 3.6) })
	end
	for _, side in { -1, 1 } do
		local middle = Grid.toWorld({ x = STRIP_X, y = LEVEL, z = 0 }) + Vector3.new(0, 0, side * (GAP + 1.5) * SIZE)
		local ledge = part("Ledge", middle, Vector3.new(SIZE, SIZE, 2 * SIZE), "A9743F")
		if side == -1 then
			sign(ledge, "Bridging: stand here, then click, tap or R2", 5)
		end
	end
	local post = part("Sign", Grid.toWorld({ x = -6, y = LEVEL, z = -5 }), Vector3.new(0.6, SIZE, 0.6), "6B7280")
	sign(post, "Dummies: face one, then click, tap or R2", 5)
	made.Parent = workspace
end

local function clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(dummies)
	table.clear(blocks)
end

local function hit(player: Player, from: Vector3, aim: Vector3): boolean
	local best: Dummy?, nearest = nil, math.huge
	for _, dummy in dummies do
		local distance = Combat.reachTo(from, aim, dummy.position)
		if distance and distance < nearest then
			best, nearest = dummy, distance
		end
	end
	if not best then
		return false
	end
	local damage = Combat.damage(Config.Combat.SwordDamage[1], 0, best.tier)
	best.label.Text = `{Config.Combat.ArmorNames[best.tier]} armor: -{math.round(damage)}`
	Net.HitConfirmed:FireClient(player, damage)
	return true
end

-- Someone standing on the floor under the gap must not have a block appear inside them.
local function occupied(position: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local _, root = Roster.body(player)
		if root then
			local away = root.Position - position
			if math.abs(away.X) < SIZE and math.abs(away.Z) < SIZE and away.Y < SIZE and away.Y > -2 * SIZE then
				return true
			end
		end
	end
	return false
end

local function lay(from: Vector3)
	local cell = Grid.toCellSpace(from)
	-- Only from up on the strip: a ledge or a block already laid.
	if math.abs(cell.x - STRIP_X) > 1 or math.abs(cell.z) > GAP + 2.5 or cell.y < LEVEL + 0.5 or cell.y > LEVEL + 4 then
		return
	end
	local chosen: number?, nearest = nil, 1.7
	for z = -GAP, GAP do
		local distance = math.abs(cell.z - z)
		if not blocks[z] and distance < nearest then
			chosen, nearest = z, distance
		end
	end
	if not chosen then
		return
	end
	local position = Grid.toWorld({ x = STRIP_X, y = LEVEL, z = chosen })
	if occupied(position) then
		return
	end
	local block = part("PracticeBlock", position, Vector3.new(SIZE, SIZE, SIZE), "E2E8F0")
	blocks[chosen] = { part = block, left = BLOCK_SECONDS }
end

local function onUse(player: Player, aim: unknown)
	local state = Roster.get(player)
	if not folder or not state or Round.teamOf(player) or typeof(aim) ~= "Vector3" then
		return
	end
	local _, root = Roster.body(player)
	if not root or not Roster.tryUse(state, "lobbyPractice", COOLDOWN) then
		return
	end
	if not hit(player, root.Position, aim :: Vector3) then
		lay(root.Position)
	end
end

local function onStep(dt: number)
	local wanted = workspace:GetAttribute("QueueLobby") == true
	if wanted ~= (folder ~= nil) then
		if wanted then
			build()
		else
			clear()
		end
	end
	for z, block in blocks do
		block.left -= dt
		if block.left <= 0 then
			block.part:Destroy()
			blocks[z] = nil
		end
	end
end

local LobbyPractice = {}

function LobbyPractice.start()
	Net.LobbyPractice.OnServerEvent:Connect(onUse)
	Signals.Step.on(onStep)
end

return LobbyPractice
