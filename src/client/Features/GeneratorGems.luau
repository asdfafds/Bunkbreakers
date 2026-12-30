--!strict
-- A spinning gem over every generator pad. Looks only: the server never sees these.
local TweenService = game:GetService("TweenService")

local HEIGHT = 1.9 -- above the pad, below its label
local SECONDS_PER_TURN = 4
local CUBE_ON_CORNER = Vector3.new(-35.264, 0, 45)

local folder = Instance.new("Folder")
folder.Name = "GeneratorGems"

local gems: { [Instance]: Part } = {}

local function add(pad: Instance)
	if pad.Name ~= "Generator" or not pad:IsA("BasePart") or gems[pad] then
		return
	end
	local size = if pad:GetAttribute("Resource") == "silver" then 0.7 else 1
	local gem = Instance.new("Part")
	gem.Name = "Gem"
	gem.Anchored = true
	gem.CanCollide = false
	gem.CanQuery = false
	gem.CanTouch = false
	gem.CastShadow = false
	gem.Size = Vector3.one * size
	gem.Color = pad.Color
	gem.Material = Enum.Material.Neon
	gem.Transparency = 0.15
	gem.Position = pad.Position + Vector3.new(0, HEIGHT, 0)
	gem.Orientation = CUBE_ON_CORNER
	local edges = Instance.new("SelectionBox")
	edges.Adornee = gem
	edges.Color3 = Color3.new(1, 1, 1)
	edges.LineThickness = 0.02
	edges.Transparency = 0.4
	edges.Parent = gem
	gem.Parent = folder
	gems[pad] = gem

	local spin = TweenInfo.new(SECONDS_PER_TURN, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1)
	TweenService:Create(gem, spin, { Orientation = CUBE_ON_CORNER + Vector3.new(0, 360, 0) }):Play()
end

-- Pads stream in and out with the map around them.
local function remove(pad: Instance)
	local gem = gems[pad]
	if gem then
		gem:Destroy()
		gems[pad] = nil
	end
end

local function start()
	folder.Parent = workspace
	task.spawn(function()
		local map = workspace:WaitForChild("Map")
		map.ChildAdded:Connect(add)
		map.ChildRemoved:Connect(remove)
		for _, child in map:GetChildren() do
			add(child)
		end
	end)
end

return { start = start }
