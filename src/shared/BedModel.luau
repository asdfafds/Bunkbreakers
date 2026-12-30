--!strict
-- The royal four-poster, as data. Local space: origin on the floor in the middle of the bed's two cells,
-- +Z towards the headboard, 3 wide, 6 long. Everything above y = 3 is in the cell over the bed.
-- The two hitbox blocks (made by World) are the plinth from y = 0 to 1.5 and are not listed here.
local BedColors = require("./BedColors")

export type Spec = {
	shape: string, -- "Block", "Wedge", "Cylinder" or "Ball"
	size: Vector3,
	cf: CFrame,
	color: string, -- a role, see colorOf
	material: string,
	upper: boolean?, -- hidden while a block sits above the bed
	tilt: boolean?, -- leans as the bed takes damage
	crack: number?, -- only shown from this damage stage
	ellipsoid: boolean?,
	light: boolean?,
}

local BedModel = {}

-- Damage stages: 0 is untouched.
BedModel.Stages = 4

local specs: { Spec } = {}
local upper = false

local function add(shape: string, size: Vector3, cf: CFrame, color: string, material: string): Spec
	local spec: Spec = { shape = shape, size = size, cf = cf, color = color, material = material }
	spec.upper = upper or nil
	spec.tilt = upper or nil
	table.insert(specs, spec)
	return spec
end

local function box(size: Vector3, x: number, y: number, z: number, color: string, material: string): Spec
	return add("Block", size, CFrame.new(x, y, z), color, material)
end

local function ball(diameter: number, x: number, y: number, z: number, color: string, material: string): Spec
	return add("Ball", Vector3.one * diameter, CFrame.new(x, y, z), color, material)
end

-- A cylinder lies along its own X axis, so turn it to point up or along the bed.
local UP, ALONG = CFrame.Angles(0, 0, math.rad(90)), CFrame.Angles(0, math.rad(90), 0)

local function pillar(height: number, d: number, x: number, y: number, z: number, color: string, material: string): Spec
	return add("Cylinder", Vector3.new(height, d, d), CFrame.new(x, y, z) * UP, color, material)
end

local function rod(length: number, d: number, x: number, y: number, z: number, color: string, material: string): Spec
	return add("Cylinder", Vector3.new(length, d, d), CFrame.new(x, y, z) * ALONG, color, material)
end

-- A round plate facing the foot of the bed.
local function disc(d: number, thick: number, x: number, y: number, z: number, color: string, material: string): Spec
	return rod(thick, d, x, y, z, color, material)
end

local function diamond(size: Vector3, x: number, y: number, z: number, axis: string, color: string, material: string)
	local angles = if axis == "x" then CFrame.Angles(math.rad(45), 0, 0) else CFrame.Angles(0, 0, math.rad(45))
	return add("Block", size, CFrame.new(x, y, z) * angles, color, material)
end

local SIDES = { -1, 1 }

-- Rug: three layers make the border; only the edge beyond the plinth shows.
box(Vector3.new(3.9, 0.05, 6.9), 0, 0.025, 0, "teamDark", "Fabric")
box(Vector3.new(3.66, 0.05, 6.66), 0, 0.045, 0, "gold", "Fabric")
box(Vector3.new(3.44, 0.05, 6.44), 0, 0.065, 0, "dark", "Fabric")
for _, z in SIDES do
	box(Vector3.new(3.7, 0.04, 0.2), 0, 0.02, z * 3.55, "gold", "Fabric")
end

-- Plinth dressing: carved panels, mouldings, medallions and the team band.
for _, s in SIDES do
	box(Vector3.new(0.08, 0.12, 6), s * 1.52, 0.2, 0, "gold", "Metal")
	box(Vector3.new(0.08, 0.2, 6), s * 1.52, 1.33, 0, "team", "SmoothPlastic")
	for _, z in SIDES do
		box(Vector3.new(0.06, 0.7, 2.3), s * 1.52, 0.75, z * 1.35, "woodLight", "Wood")
		diamond(Vector3.new(0.08, 0.34, 0.34), s * 1.56, 0.75, z * 1.35, "x", "gold", "Metal")
	end
end
box(Vector3.new(2.3, 0.7, 0.06), 0, 0.75, -3.02, "woodLight", "Wood")
diamond(Vector3.new(0.4, 0.4, 0.08), 0, 0.75, -3.06, "z", "gold", "Metal")

-- Layered mattress with rounded edges and gold piping.
box(Vector3.new(2.8, 0.34, 5.5), 0, 1.67, 0, "linen", "Fabric")
box(Vector3.new(2.6, 0.3, 5.4), 0, 1.99, 0, "linen", "Fabric")
for _, s in SIDES do
	rod(5.4, 0.3, s * 1.3, 1.99, 0, "linen", "Fabric")
	box(Vector3.new(0.06, 0.06, 5.5), s * 1.41, 1.84, 0, "gold", "Metal")
end

-- Folded blanket with a patterned border.
box(Vector3.new(2.76, 0.16, 3.2), 0, 2.23, -1.1, "main", "Fabric")
for _, s in SIDES do
	rod(3.2, 0.2, s * 1.36, 2.22, -1.1, "main", "Fabric")
	box(Vector3.new(0.1, 0.62, 3.2), s * 1.45, 1.93, -1.1, "main", "Fabric")
	box(Vector3.new(0.04, 0.07, 3.2), s * 1.51, 1.66, -1.1, "gold", "Metal")
	for i = 0, 2 do
		local z = -2.1 + i
		diamond(Vector3.new(0.04, 0.22, 0.22), s * 1.51, 1.93, z, "x", if i % 2 == 0 then "gold" else "light", "Fabric")
	end
end
box(Vector3.new(2.94, 0.24, 0.5), 0, 2.3, 0.6, "light", "Fabric")
rod(2.94, 0.24, 0, 2.3, 0.34, "light", "Fabric").cf = CFrame.new(0, 2.3, 0.36)
box(Vector3.new(2.96, 0.05, 0.08), 0, 2.43, 0.72, "gold", "Metal")
box(Vector3.new(2.78, 0.05, 0.3), 0, 2.32, -1.9, "dark", "Fabric")
for i = -1, 1 do
	diamond(Vector3.new(0.19, 0.19, 0.03), i * 0.7, 2.36, -1.9, "z", "gold", "Metal").cf = CFrame.new(
		i * 0.7,
		2.355,
		-1.9
	) * CFrame.Angles(0, math.rad(45), 0)
end

-- Two plump pillows and a bolster.
for _, s in SIDES do
	local x = s * 0.66
	box(Vector3.new(1.26, 0.56, 0.9), x, 2.45, 1.95, "main", "Fabric").ellipsoid = true
	box(Vector3.new(0.8, 0.24, 0.55), x, 2.65, 1.95, "light", "Fabric").ellipsoid = true
	ball(0.14, x, 2.77, 1.95, "gold", "Metal")
end
rod(2.2, 0.36, 0, 2.34, 1.28, "dark", "Fabric").cf = CFrame.new(0, 2.34, 1.28)

-- Headboard: a tufted panel under a tall arch.
box(Vector3.new(2.7, 1.6, 0.24), 0, 2.2, 2.86, "wood", "Wood")
box(Vector3.new(2.2, 0.62, 0.06), 0, 2.66, 2.72, "main", "Fabric")
upper = true
disc(2.9, 0.12, 0, 3, 2.9, "gold", "Metal")
disc(2.66, 0.2, 0, 3, 2.86, "wood", "Wood")
disc(2.0, 0.06, 0, 3, 2.75, "gold", "Metal")
disc(1.84, 0.08, 0, 3, 2.73, "main", "Fabric")
-- Tufting buttons
for _, p in { { -0.5, 3.2 }, { 0, 3.5 }, { 0.5, 3.2 } } do
	ball(0.13, p[1], p[2], 2.68, "gold", "Metal")
end
-- Crest: a jewel in a gold ring under a little crown
disc(0.62, 0.14, 0, 4.2, 2.72, "gold", "Metal")
diamond(Vector3.new(0.3, 0.3, 0.16), 0, 4.2, 2.62, "z", "main", "Neon")
for _, x in { -0.24, 0, 0.24 } do
	local top = if x == 0 then 4.72 else 4.58
	ball(0.2, x, top - 0.05, 2.72, if x == 0 then "gem" else "gold", if x == 0 then "Neon" else "Metal")
end
upper = false

-- Footboard with the team's banner.
box(Vector3.new(2.7, 1.2, 0.24), 0, 2.1, -2.86, "wood", "Wood")
rod(2.6, 0.24, 0, 2.74, -2.86, "gold", "Metal").cf = CFrame.new(0, 2.74, -2.86)
rod(1.7, 0.1, 0, 2.5, -3.04, "gold", "Metal").cf = CFrame.new(0, 2.5, -3.04)
box(Vector3.new(1.4, 1.2, 0.05), 0, 1.9, -3.05, "team", "Fabric")
for _, s in SIDES do
	add(
		"Wedge",
		Vector3.new(0.05, 0.4, 0.7),
		CFrame.new(s * 0.35, 1.1, -3.05) * CFrame.Angles(0, s * math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(180)),
		"team",
		"Fabric"
	)
end
diamond(Vector3.new(0.44, 0.44, 0.05), 0, 1.95, -3.09, "z", "gold", "Metal")
diamond(Vector3.new(0.2, 0.2, 0.05), 0, 1.95, -3.12, "z", "main", "Neon")

-- Four carved posts.
for _, sx in SIDES do
	for _, sz in SIDES do
		local x, z = sx * 1.36, sz * 2.84
		box(Vector3.new(0.4, 0.4, 0.4), x, 1.7, z, "gold", "Metal")
		pillar(1.5, 0.28, x, 2.25, z, "wood", "Wood")
		ball(0.4, x, 3, z, "gold", "Metal")
		upper = true
		pillar(2.3, 0.22, x, 4.15, z, "wood", "Wood")
		ball(0.34, x, 5.5, z, "gold", "Metal")
		ball(0.16, x, 5.78, z, "gem", "Neon")
		upper = false
	end
end

-- Canopy: rails, a tented roof, a scalloped valance, tassels and tied-back curtains.
upper = true
for _, s in SIDES do
	box(Vector3.new(0.14, 0.14, 5.7), s * 1.38, 5.3, 0, "gold", "Metal")
	box(Vector3.new(2.62, 0.14, 0.14), 0, 5.3, s * 2.84, "gold", "Metal")
	add(
		"Wedge",
		Vector3.new(5.6, 0.45, 1.38),
		CFrame.new(s * 0.69, 5.6, 0) * CFrame.Angles(0, -s * math.rad(90), 0),
		"main",
		"Fabric"
	)
	box(Vector3.new(0.05, 0.12, 5.6), s * 1.47, 5.37, 0, "team", "Fabric")
	for i = 0, 3 do
		local color = if i % 2 == 0 then "main" else "dark"
		add("Cylinder", Vector3.new(0.06, 1.12, 1.12), CFrame.new(s * 1.41, 5.3, -2.04 + i * 1.36), color, "Fabric")
	end
	for _, z in { -1.36, 1.36 } do
		ball(0.15, s * 1.42, 4.6, z, "gold", "Metal")
		pillar(0.2, 0.13, s * 1.42, 4.44, z, "light", "Fabric")
	end
	for _, i in SIDES do
		disc(1.1, 0.06, i * 0.6, 5.3, s * 2.87, if i == s then "dark" else "main", "Fabric")
	end
	box(Vector3.new(0.14, 2.1, 0.42), s * 1.4, 4.15, 2.45, "light", "Fabric")
	box(Vector3.new(0.2, 0.16, 0.5), s * 1.4, 3.1, 2.45, "gold", "Metal")
end
rod(5.7, 0.14, 0, 5.84, 0, "gold", "Metal")
upper = false
for _, s in SIDES do
	box(Vector3.new(0.12, 1.0, 0.3), s * 1.43, 2.55, 2.45, "light", "Fabric")
end

-- A lantern at each foot post.
for _, s in SIDES do
	local x, z = s * 1.14, -2.55
	pillar(0.08, 0.36, x, 2.98, z, "goldDark", "Metal")
	local glow = ball(0.3, x, 2.79, z, "flame", "Neon")
	glow.light = s == 1 or nil
	pillar(0.07, 0.3, x, 2.62, z, "goldDark", "Metal")
end

-- Cracks, two more at each damage stage.
local function crack(stage: number, size: Vector3, x: number, y: number, z: number, angle: number, axis: string)
	local turn = if axis == "x"
		then CFrame.Angles(math.rad(angle), 0, 0)
		elseif axis == "y" then CFrame.Angles(0, math.rad(angle), 0)
		else CFrame.Angles(0, 0, math.rad(angle))
	add("Block", size, CFrame.new(x, y, z) * turn, "crack", "Slate").crack = stage
end
crack(1, Vector3.new(0.03, 0.07, 1.1), 1.58, 0.8, 0.6, 28, "x")
crack(1, Vector3.new(0.07, 0.9, 0.03), 0.6, 2.55, 2.67, 35, "z")
crack(2, Vector3.new(0.03, 0.07, 1.3), -1.58, 0.65, -0.8, -34, "x")
crack(2, Vector3.new(0.07, 0.03, 1.2), 0.45, 2.34, -0.7, 38, "y")
crack(3, Vector3.new(0.07, 0.95, 0.03), -0.55, 2.1, -3.13, -30, "z")
crack(3, Vector3.new(0.03, 0.07, 1.0), 1.58, 0.55, -1.6, -40, "x")
crack(4, Vector3.new(1.3, 0.03, 0.07), -0.3, 2.36, -0.2, 26, "y")
crack(4, Vector3.new(0.07, 1.1, 0.03), -0.5, 3.3, 2.66, -22, "z")

BedModel.Specs = specs

local FIXED: { [string]: string } = {
	wood = "5B3A29",
	woodLight = "7A4E33",
	gold = "F2C14E",
	goldDark = "B7862B",
	linen = "F4EEE0",
	flame = "FFD58A",
	crack = "150E0C",
}

-- The plinth's colour, for the two hitbox parts.
BedModel.PlinthColor = FIXED.wood
BedModel.PlinthMaterial = "WoodPlanks"

-- `colorId` is the palette choice; `team` colours the banner and trim, which never change with it.
function BedModel.colorOf(role: string, colorId: string, team: Color3): Color3
	local choice = BedColors.ById[colorId] or BedColors.List[1]
	if role == "team" then
		return team
	elseif role == "teamDark" then
		return team:Lerp(Color3.new(), 0.45)
	elseif role == "main" then
		return Color3.fromHex(choice.main)
	elseif role == "dark" then
		return Color3.fromHex(choice.dark)
	elseif role == "light" or role == "gem" then
		return Color3.fromHex(choice.light)
	end
	return Color3.fromHex(FIXED[role])
end

export type State = { color: string, team: Color3, stage: number, covered: boolean }
export type Piece = { part: BasePart, spec: Spec }

local function cfAt(origin: CFrame, spec: Spec, stage: number): CFrame
	if spec.tilt and stage > 0 then
		local lean = CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.rad(stage * 2.2)) * CFrame.new(0, -3, 0)
		return origin * lean * spec.cf
	end
	return origin * spec.cf
end

-- Puts colour, damage and covering onto built pieces.
function BedModel.apply(pieces: { Piece }, origin: CFrame, state: State)
	local shade = state.stage * 0.09
	for _, piece in pieces do
		local part, spec = piece.part, piece.spec
		local color = BedModel.colorOf(spec.color, state.color, state.team)
		part.Color = color:Lerp(Color3.new(), shade)
		local hidden = (spec.upper and state.covered) or (spec.crack ~= nil and state.stage < spec.crack)
		part.Transparency = if hidden then 1 else 0
		part.CFrame = cfAt(origin, spec, state.stage)
	end
end

-- Makes the parts as decoration: anchored, and nothing can touch, hit or raycast them.
function BedModel.build(parent: Instance, origin: CFrame, state: State): { Piece }
	local pieces: { Piece } = {}
	for _, spec in specs do
		local part = Instance.new(if spec.shape == "Wedge" then "WedgePart" else "Part") :: any
		part.Name = "Decor"
		if spec.shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		elseif spec.shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = spec.size.X * spec.size.Y * spec.size.Z > 1.2
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Material = (Enum.Material :: any)[spec.material]
		part.Size = spec.size
		if spec.ellipsoid then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		end
		if spec.light then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromHex(FIXED.flame)
			light.Range = 9
			light.Brightness = 0.9
			light.Shadows = false
			light.Parent = part
		end
		table.insert(pieces, { part = part :: BasePart, spec = spec })
	end
	BedModel.apply(pieces, origin, state)
	for _, piece in pieces do
		piece.part.Parent = parent
	end
	return pieces
end

return BedModel
