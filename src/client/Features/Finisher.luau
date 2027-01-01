--!strict
-- Draws the finishers: about 1.5 seconds, at most 8 studs across, only anchored parts that nothing can touch.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Cosmetics)
local Effects = require(script.Parent.Parent.Effects)

local SECONDS = 1.5
local FADE = 0.4
local MAX_LIVE = 4

-- Given the model and the middle of the spot, builds the parts and returns how to pose them t seconds in.
type Look = (model: Model, at: Vector3) -> (t: number) -> ()

local live = 0

local function part(model: Model, size: Vector3, color: string, transparency: number?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.Color = Color3.fromHex(color)
	p.Transparency = transparency or 0
	p:SetAttribute("Base", p.Transparency)
	p.Parent = model
	return p
end

local function ellipsoid(model: Model, size: Vector3, color: string): Part
	local p = part(model, size, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- 0 to 1, slowing into the end.
local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return 1 - (1 - x) * (1 - x)
end

local LOOKS: { [string]: Look } = {}

function LOOKS.finisher_lanterns(model, at)
	local lanterns = {}
	for i = 1, 5 do
		table.insert(lanterns, {
			body = part(model, Vector3.new(0.9, 1.2, 0.9), if i % 2 == 0 then "F9B572" else "F4845F", 0.1),
			top = part(model, Vector3.new(0.6, 0.2, 0.6), "5B3A29"),
			base = part(model, Vector3.new(0.6, 0.2, 0.6), "5B3A29"),
			angle = i * math.pi * 2 / 5,
		})
	end
	return function(t: number)
		for i, lantern in lanterns do
			local rise = ease((t - i * 0.07) / 1.4)
			local angle = lantern.angle + t * 0.6
			local cf = CFrame.new(
				at + Vector3.new(math.cos(angle) * 2.4, -2 + rise * (4 + i % 3), math.sin(angle) * 2.4)
			) * CFrame.Angles(0, angle, math.sin(t * 4 + i) * 0.15)
			lantern.body.CFrame = cf
			lantern.top.CFrame = cf * CFrame.new(0, 0.7, 0)
			lantern.base.CFrame = cf * CFrame.new(0, -0.7, 0)
		end
	end
end

function LOOKS.finisher_pinwheel(model, at)
	local stick = part(model, Vector3.new(0.3, 5, 0.3), "F1E9DA")
	local hub = ellipsoid(model, Vector3.new(0.8, 0.8, 0.8), "FFF4C2")
	local vanes = {}
	local colors = { "5EC8C0", "F28AB2", "F7D35C" }
	for i = 1, 6 do
		-- One on each face, so it reads from either side.
		table.insert(vanes, {
			front = part(model, Vector3.new(1, 2.4, 0.15), colors[(i - 1) % 3 + 1]),
			angle = i * math.pi / 3,
		})
	end
	return function(t: number)
		local up = ease(t / 0.35)
		local middle = at + Vector3.new(0, -2 + 4.5 * up, 0)
		stick.CFrame = CFrame.new(middle - Vector3.new(0, 2.5, 0))
		hub.CFrame = CFrame.new(middle)
		local spin = ease(t / SECONDS) * 12
		for _, vane in vanes do
			vane.front.CFrame = CFrame.new(middle)
				* CFrame.Angles(0, 0, vane.angle + spin)
				* CFrame.new(0.4, 1.4, 0)
				* CFrame.Angles(0, 0, -0.35)
		end
	end
end

function LOOKS.finisher_bloom(model, at)
	local stem = part(model, Vector3.new(0.35, 1, 0.35), "4F9D5B")
	local leaves = {
		ellipsoid(model, Vector3.new(1.8, 0.25, 0.9), "6CBF6A"),
		ellipsoid(model, Vector3.new(1.8, 0.25, 0.9), "6CBF6A"),
	}
	local heart = ellipsoid(model, Vector3.new(1.3, 0.8, 1.3), "F7D35C")
	local petals = {}
	for i = 1, 7 do
		table.insert(petals, ellipsoid(model, Vector3.new(1.1, 0.3, 2), if i % 2 == 0 then "F28AB2" else "FFB3CF"))
	end
	return function(t: number)
		local ground = at - Vector3.new(0, 3, 0)
		local height = 0.4 + 3.6 * ease(t / 0.6)
		stem.Size = Vector3.new(0.35, height, 0.35)
		stem.CFrame = CFrame.new(ground + Vector3.new(0, height / 2, 0))
		for i, leaf in leaves do
			leaf.CFrame = CFrame.new(ground + Vector3.new(0, height * 0.4, 0))
				* CFrame.Angles(0, i * math.pi, 0.5)
				* CFrame.new(0.9, 0, 0)
		end
		local head = CFrame.new(ground + Vector3.new(0, height, 0))
		heart.CFrame = head
		local open = ease((t - 0.35) / 0.6)
		for i, petal in petals do
			petal.CFrame = head
				* CFrame.Angles(0, i * math.pi * 2 / 7 + t * 0.4, 0)
				* CFrame.Angles(1.35 * (1 - open) + 0.2, 0, 0)
				* CFrame.new(0, 0, -0.4 - open * 1.1)
		end
	end
end

function LOOKS.finisher_stars(model, at)
	local spots = {
		Vector3.new(-3.2, 0, 0),
		Vector3.new(-1.8, 2.2, 0.6),
		Vector3.new(-0.2, 1, -0.4),
		Vector3.new(1.2, 3.2, 0),
		Vector3.new(3, 1.8, 0.5),
		Vector3.new(1.8, -0.2, -0.5),
	}
	local stars, lines = {}, {}
	for i = 1, #spots do
		local star = part(model, Vector3.new(0.6, 0.6, 0.6), if i % 2 == 0 then "FFF1B8" else "9DB4FF")
		star.Material = Enum.Material.Neon
		table.insert(stars, star)
		if i > 1 then
			table.insert(lines, part(model, Vector3.new(0.1, 0.1, 1), "C9D6FF", 0.3))
		end
	end
	return function(t: number)
		local turn = CFrame.new(at) * CFrame.Angles(0, t * 1.2, 0)
		local function place(i: number): Vector3
			return turn * spots[i]
		end
		for i, star in stars do
			local size = 0.6 * ease((t - (i - 1) * 0.12) / 0.2)
			star.Size = Vector3.new(size, size, size)
			star.CFrame = CFrame.new(place(i)) * CFrame.Angles(math.pi / 4, t * 3, math.pi / 4)
		end
		for i, line in lines do
			local from = place(i)
			local to = from:Lerp(place(i + 1), ease((t - (i - 1) * 0.12) / 0.15))
			local length = (to - from).Magnitude
			line.Size = Vector3.new(0.1, 0.1, length)
			line.CFrame = if length > 0.01 then CFrame.lookAt((from + to) / 2, to) else CFrame.new(from)
		end
	end
end

function LOOKS.finisher_crown(model, at)
	local band: { Part }, points: { Part }, gems: { Part } = {}, {}, {}
	for i = 1, 8 do
		table.insert(band, part(model, Vector3.new(1.4, 0.8, 0.25), "F5C842"))
		table.insert(points, ellipsoid(model, Vector3.new(0.6, 1.5, 0.25), "FFD968"))
		table.insert(gems, ellipsoid(model, Vector3.new(0.4, 0.4, 0.3), if i % 2 == 0 then "E5484D" else "4C8DF6"))
	end
	return function(t: number)
		local middle = CFrame.new(at + Vector3.new(0, 6 - 4.5 * ease(t / 0.8), 0)) * CFrame.Angles(0, t * 2.5, 0)
		for i = 1, 8 do
			local side = middle * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -1.6)
			band[i].CFrame = side
			points[i].CFrame = side * CFrame.new(0, 0.8, 0)
			gems[i].CFrame = side * CFrame.new(0, 0, -0.15)
		end
	end
end

local function play(data: any)
	if type(data) ~= "table" or typeof(data.position) ~= "Vector3" or live >= MAX_LIVE then
		return
	end
	local item = Cosmetics.ById[data.item]
	local look = if item then LOOKS[item.Id] else nil
	if not look then
		return
	end
	live += 1
	local model = Instance.new("Model")
	model.Name = "Finisher"
	local pose = look(model, data.position)
	pose(0)
	model.Parent = workspace
	local parts = model:GetChildren()
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if t >= SECONDS then
			connection:Disconnect()
			model:Destroy()
			live -= 1
			return
		end
		pose(t)
		local gone = math.clamp((t - (SECONDS - FADE)) / FADE, 0, 1)
		if gone > 0 then
			for _, p in parts do
				local base = p:GetAttribute("Base") :: number
				(p :: BasePart).Transparency = base + (1 - base) * gone
			end
		end
	end)
end

return {
	start = function()
		Effects.on("Finisher", play)
	end,
}
