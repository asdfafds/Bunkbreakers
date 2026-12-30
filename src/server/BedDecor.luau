--!strict
-- The look of each team's bed: the four-poster around World's two hitbox blocks. Keeps it in step with
-- damage, blocks placed over it, and the chosen colour.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BedColors = require(Shared.BedColors)
local BedModel = require(Shared.BedModel)
local BlockWorld = require(Shared.Rules.BlockWorld)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Signals = require(script.Parent.Signals)

type Bed = {
	model: Model,
	origin: CFrame,
	pieces: { BedModel.Piece },
	entry: BlockWorld.Entry,
	isFilled: (BlockWorld.Cell) -> boolean,
	state: BedModel.State,
}

local BedDecor = {}

local beds: { [string]: Bed } = {}
local chosen: { [string]: string } = {} -- by team, so a rebuilt bed keeps its colour

local folder = Instance.new("Folder")
folder.Name = "Beds"
folder.Parent = workspace

local teamColors: { [string]: Color3 } = {}
for _, team in Config.Teams do
	teamColors[team.Id] = Color3.fromHex(team.Color)
end

local function covered(bed: Bed): boolean
	for _, cell in bed.entry.cells do
		if bed.isFilled({ x = cell.x, y = cell.y + 1, z = cell.z }) then
			return true
		end
	end
	return false
end

local function stageOf(entry: BlockWorld.Entry): number
	local lost = 1 - math.clamp(entry.hp / entry.maxHp, 0, 1)
	return math.min(BedModel.Stages, math.ceil(lost * BedModel.Stages - 1e-6))
end

function BedDecor.remove(team: string)
	local bed = beds[team]
	if bed then
		bed.model:Destroy()
		beds[team] = nil
	end
end

function BedDecor.spawn(entry: BlockWorld.Entry, isFilled: (BlockWorld.Cell) -> boolean)
	local team = entry.team :: string
	BedDecor.remove(team)
	-- The headboard goes at the end farther from the middle of the map.
	local a, b = Grid.toWorld(entry.cells[1]), Grid.toWorld(entry.cells[2])
	if a.Magnitude > b.Magnitude then
		a, b = b, a
	end
	local middle = (a + b) / 2 - Vector3.new(0, Config.CellSize / 2, 0)
	local origin = CFrame.lookAt(middle, middle - (b - a).Unit)

	local model = Instance.new("Model")
	model.Name = `{team}Bed`
	local bed: Bed = {
		model = model,
		origin = origin,
		pieces = {},
		entry = entry,
		isFilled = isFilled,
		state = {
			color = chosen[team] or BedColors.defaultFor(team),
			team = teamColors[team],
			stage = stageOf(entry),
			covered = false,
		},
	}
	bed.state.covered = covered(bed)
	bed.pieces = BedModel.build(model, origin, bed.state)
	model.Parent = folder
	beds[team] = bed
end

local function refresh(bed: Bed)
	BedModel.apply(bed.pieces, bed.origin, bed.state)
end

-- Returns false for a team or colour that doesn't exist.
function BedDecor.setColor(team: string, colorId: string): boolean
	if not teamColors[team] or not BedColors.ById[colorId] then
		return false
	end
	chosen[team] = colorId
	local bed = beds[team]
	if bed and bed.state.color ~= colorId then
		bed.state.color = colorId
		refresh(bed)
	end
	return true
end

function BedDecor.colorOf(team: string): string
	return chosen[team] or BedColors.defaultFor(team)
end

local function recover()
	for _, bed in beds do
		local now = covered(bed)
		if now ~= bed.state.covered then
			bed.state.covered = now
			refresh(bed)
		end
	end
end

Signals.BlockPlaced.on(recover)
Signals.BlockBroken.on(recover)
-- Damage has no signal, so watch the four beds' health.
Signals.Step.on(function()
	for _, bed in beds do
		local stage = stageOf(bed.entry)
		if stage ~= bed.state.stage then
			bed.state.stage = stage
			refresh(bed)
		end
	end
end)
Signals.WorldReset.on(function()
	table.clear(chosen)
end)

return BedDecor
