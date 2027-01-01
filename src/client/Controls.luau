--!strict
-- Turns clicks, taps and keys into requests. The server decides what actually happens.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Breaking = require(Shared.Rules.Breaking)
local Building = require(Shared.Rules.Building)
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local ActiveMap = require(Shared.Maps.Active)
local HudLayout = require(Shared.Rules.HudLayout)
local Net = require(Shared.Net)
local Predicted = require(script.Parent.Predicted)
local State = require(script.Parent.State)

type Cell = { x: number, y: number, z: number }

export type Handler = {
	cooldown: number,
	-- Return false if nothing happened, so the cooldown isn't spent. `screen` is a tapped point, or nil for the mouse.
	use: (root: BasePart, screen: Vector2?) -> boolean?,
}

-- What the tools are pointed at. Status is "ok", "far", "tool", "covered" or "own".
export type BreakAim = { cell: Cell, part: BasePart, status: string, tool: string }

local Controls = {
	breakAim = nil :: BreakAim?,
	changed = Instance.new("BindableEvent"),
	handlers = {} :: { [string]: Handler }, -- by slot id; features add theirs with Controls.register
}

local player = Players.LocalPlayer
local SIZE = Config.CellSize
local AIM_DISTANCE = 120 -- from the camera; the server enforces the real reach
local holding = false
local nextUse = 0
local PLACE_GAP = Config.Build.PlaceCooldown + 0.02 -- short enough to keep up with a diagonal bridge
local serverBlocks: { [string]: number } = {} -- counts as the server last sent them
local floorY = 0
local tapped: Vector2? = nil
local tappedAt = 0
-- A held button lays bridges and towers on its own. A block placed by pointing is only repeated once you have
-- moved the pointer or yourself, or it would stack towards the camera.
local freshPress = false
local lastPointer = Vector2.zero
local lastStand = Vector3.zero

-- Outlines the block you are about to place or break.
local preview = Instance.new("Part")
preview.Name = "Preview"
preview.Anchored = true
preview.CanCollide = false
preview.CanQuery = false
preview.CanTouch = false
preview.CastShadow = false
preview.Size = Vector3.one * SIZE
preview.Transparency = 1
local outline = Instance.new("SelectionBox")
outline.Adornee = preview
outline.LineThickness = 0.04
outline.Parent = preview

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The ground, the placed blocks, and the ones still waiting for the server.
local function solidFolders(): { Instance }
	return { workspace:FindFirstChild("Map"), workspace:FindFirstChild("Blocks"), Predicted.folder } :: { Instance }
end

local function solidParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = solidFolders()
	return params
end

local function worldRay(screen: Vector2?): (RaycastResult?, Ray?)
	local camera = workspace.CurrentCamera
	if not camera then
		return nil, nil
	end
	local point = screen
	if not point then
		local gamepad = string.find(UserInputService:GetLastInputType().Name, "Gamepad") ~= nil
		point = if gamepad then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
	end
	local ray = camera:ViewportPointToRay((point :: Vector2).X, (point :: Vector2).Y)
	return workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, solidParams()), ray
end

local function inReach(cell: Cell, root: BasePart): boolean
	return (Grid.toWorld(cell) - root.Position).Magnitude <= Config.Build.Reach
end

function Controls.register(slot: string, handler: Handler)
	Controls.handlers[slot] = handler
end

local function cameraAim(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.LookVector else Vector3.zAxis
end

-- Unit vector from the player towards whatever is under the pointer. Use this to aim projectiles.
function Controls.aimFrom(origin: Vector3, screen: Vector2?): Vector3
	local camera = workspace.CurrentCamera
	if not camera then
		return Vector3.zAxis
	end
	local point = screen or UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character } :: { Instance }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
	local target = if hit then hit.Position else ray.Origin + ray.Direction * 400
	local offset = target - origin
	return if offset.Magnitude > 1e-3 then offset.Unit else ray.Direction
end

local function asVector(cell: Cell): Vector3
	return Vector3.new(cell.x, cell.y, cell.z)
end

local function isFilled(cell: Cell): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = solidFolders()
	params.RespectCanCollide = true
	params.MaxParts = 1
	return #workspace:GetPartBoundsInBox(CFrame.new(Grid.toWorld(cell)), Vector3.one * (SIZE - 0.6), params) > 0
end

-- The same test the server makes, so a request it would refuse is never sent.
local function overlapsSomeone(cell: Cell): boolean
	local characters: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(characters, other.Character)
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = characters
	params.MaxParts = 1
	return #workspace:GetPartBoundsInBox(CFrame.new(Grid.toWorld(cell)), Vector3.one * (SIZE - 0.6), params) > 0
end

-- The level being built on. It is kept while jumping and while hanging over an edge, so bridges stay flat.
local function updateFloor(root: BasePart)
	local params = solidParams()
	params.RespectCanCollide = true
	local under = workspace:Raycast(root.Position, Vector3.new(0, -3.8, 0), params)
	local height = root.Position.Y - (floorY * SIZE + SIZE / 2)
	if under then
		floorY = Building.floorLevel(under.Position.Y, SIZE)
	elseif height < 1.5 or height > 12 then
		floorY = Grid.toCell(root.Position - Vector3.new(0, 4, 0)).y
	end
end

-- The second result is true for a cell picked by pointing at it, rather than a bridge or tower step.
local function placeTarget(root: BasePart, screen: Vector2?): (Cell?, boolean?)
	updateFloor(root)
	local hit = worldRay(screen)
	local aimed: Cell? = nil
	if hit then
		local cell = Grid.toCell(hit.Position + hit.Normal * (SIZE / 2))
		if inReach(cell, root) then
			aimed = cell
		end
	end

	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local move = if humanoid then humanoid.MoveDirection else Vector3.zero
	local moving = move.Magnitude > 0.2
	local at = Grid.toCellSpace(root.Position)
	local feet = Grid.toCell(root.Position)
	local low = aimed ~= nil and aimed.y <= floorY + 1

	-- Jumping on the spot while pointing nearby, below your head, builds a tower under you. It stays the target for as long as
	-- jump is held, so nothing is dropped beside you between hops.
	local height = root.Position.Y - (floorY * SIZE + SIZE / 2)
	local jumping = height > 3.8
		or (humanoid ~= nil and humanoid.Jump)
		or UserInputService:IsKeyDown(Enum.KeyCode.Space)
	if aimed and aimed.y <= feet.y and not moving and jumping and isFilled({ x = feet.x, y = floorY, z = feet.z }) then
		if math.abs(aimed.x - feet.x) <= 3 and math.abs(aimed.z - feet.z) <= 3 then
			return { x = feet.x, y = floorY + 1, z = feet.z }, false
		end
	end

	-- Walking either way off an edge bridges along the way you're going, even if the pointer is on the floor.
	local look = if moving then move else cameraAim()
	local edge = Building.bridge(at.x, floorY, at.z, look.X, look.Z, isFilled)
	if edge and inReach(edge, root) then
		if not aimed or (moving and low) then
			return edge, false
		end
		-- A block dropped on the brink, right where you're looking, would only trip you. Bridge instead.
		local beside = math.abs(aimed.x - edge.x) + math.abs(aimed.z - edge.z) <= 1
		if beside and aimed.y == floorY + 1 and Building.inWay(aimed, at.x, at.z, look.X, look.Z) then
			return edge, false
		end
	end
	-- Don't let a held button wall off your own path.
	if aimed and moving and aimed.y > floorY and aimed.y <= floorY + 2 then
		if Building.inWay(aimed, at.x, at.z, move.X, move.Z) then
			return nil, nil
		end
	end
	return aimed, true
end

-- The same test the server makes: is the middle of any side of the block facing the eye in view?
local function canSee(eye: Vector3, part: BasePart, cell: Cell): boolean
	local walls = solidParams()
	local center = Grid.toWorld(cell)
	local offset, half = eye - center, SIZE / 2
	local points = { center }
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		local side = offset:Dot(axis)
		if math.abs(side) > half then
			table.insert(points, center + axis * (math.sign(side) * (half - 0.05)))
		end
	end
	for _, point in points do
		local hit = workspace:Raycast(eye, point - eye, walls)
		if not hit or hit.Instance == part then
			return true
		end
		-- The other half of the same bed.
		if part.Name == "bed" and hit.Instance.Name == "bed" then
			if hit.Instance:GetAttribute("Team") == part:GetAttribute("Team") then
				return true
			end
		end
	end
	return false
end

-- The block under the pointer. A bed counts as a full cell: what you see above its low base is only for looks.
local function pointedBlock(screen: Vector2?): BasePart?
	local hit, ray = worldRay(screen)
	local blocks = workspace:FindFirstChild("Blocks")
	if not ray or not blocks then
		return nil
	end
	local best: BasePart? = nil
	local nearest = AIM_DISTANCE
	if hit then
		nearest = (hit.Position - ray.Origin).Magnitude
		if hit.Instance:IsA("BasePart") and hit.Instance:IsDescendantOf(blocks) then
			best = hit.Instance
		end
	end
	local o, d = ray.Origin, ray.Direction.Unit
	for _, part in blocks:GetChildren() do
		if part.Name == "bed" and part:IsA("BasePart") then
			local centre = Grid.toWorld(Grid.toCell(part.Position))
			local distance = Breaking.rayBox(
				{ o.X, o.Y, o.Z },
				{ d.X, d.Y, d.Z },
				{ centre.X, centre.Y, centre.Z },
				SIZE / 2
			)
			if distance and distance < nearest then
				best, nearest = part, distance
			end
		end
	end
	return best
end

local function breakAimAt(root: BasePart, screen: Vector2?): BreakAim?
	local part = pointedBlock(screen)
	if not part then
		return nil
	end
	local cell = Grid.toCell(part.Position)
	local power, tool = Breaking.power(State.inventory.owned, part.Name)
	local me = State.me()
	local eye = root.Position + Vector3.new(0, 1.5, 0)
	local status = "ok"
	if part.Name == "bed" and me and part:GetAttribute("Team") == me.team then
		status = "own"
	elseif not inReach(cell, root) then
		status = "far"
	elseif power <= 0 then
		status = "tool"
	elseif not Building.exposed(cell, Grid.toCellSpace(eye), isFilled) or not canSee(eye, part, cell) then
		status = "covered"
	end
	return { cell = cell, part = part, status = status, tool = tool }
end

-- Would the server take a block here? Characters in the way are checked separately, since they move.
local function open(cell: Cell): boolean
	return Building.allowed(ActiveMap.Map, cell) and not isFilled(cell)
end

local function place(root: BasePart, slot: string, screen: Vector2?)
	local cell, pointed = placeTarget(root, screen)
	if not cell or not open(cell) or overlapsSomeone(cell) then
		return
	end
	local pointer = screen or UserInputService:GetMouseLocation()
	if pointed and not freshPress then
		if
			(pointer - lastPointer).Magnitude < 16
			and ((root.Position - lastStand) * Vector3.new(1, 0, 1)).Magnitude < SIZE
		then
			return
		end
	end
	-- Under your own feet, wait for the top of the jump: the server sees you a moment later than you do.
	local feet = Grid.toCell(root.Position)
	if cell.x == feet.x and cell.z == feet.z and cell.y > floorY and root.AssemblyLinearVelocity.Y > 20 then
		return
	end
	nextUse = os.clock() + PLACE_GAP
	freshPress, lastPointer, lastStand = false, pointer, root.Position
	-- The block stands and is counted as spent at once; the server's reply corrects both if it refuses.
	local me = State.me()
	Predicted.add(cell, slot, me and me.team)
	serverBlocks[slot] = serverBlocks[slot] or State.inventory.blocks[slot]
	State.inventory.blocks[slot] -= 1
	Controls.keepSelectionValid()
	Controls.changed:Fire()
	Net.Place:FireServer(asVector(cell), slot)
end

-- Shows the server's counts less whatever it hasn't answered yet.
local function showCounts()
	for id, count in serverBlocks do
		State.inventory.blocks[id] = math.max(0, count - Predicted.waiting(id))
	end
	Controls.keepSelectionValid()
	Controls.changed:Fire()
end

function Controls.use(screen: Vector2?)
	local root = rootPart()
	if not root or not State.canAct() or State.shopOpen or os.clock() < nextUse then
		return
	end
	local slot = State.selected
	local handler = Controls.handlers[slot]
	if handler then
		if handler.use(root, screen) ~= false then
			nextUse = os.clock() + handler.cooldown
		end
	elseif State.isBlock(slot) and State.inventory.blocks[slot] > 0 then
		place(root, slot, screen)
	end
end

for _, weapon in { "sword", "hammer" } do
	Controls.register(weapon, {
		cooldown = Config.Combat.SwingCooldown,
		use = function()
			Net.Swing:FireServer(cameraAim(), weapon)
			return true
		end,
	})
end
Controls.register("tools", {
	-- A little over the server's cooldown, so uneven ping can't get a hit ignored.
	cooldown = Config.Build.BreakCooldown + 0.02,
	use = function(root, screen)
		local aim = breakAimAt(root, screen)
		if not aim or aim.status ~= "ok" then
			return false
		end
		Net.Break:FireServer(asVector(aim.cell))
		return true
	end,
})

function Controls.ability()
	if State.canAct() and os.clock() >= State.abilityReadyAt then
		Net.UseAbility:FireServer(cameraAim())
	end
end

function Controls.selectId(id: string)
	if State.selected ~= id then
		State.selected = id
		Net.Equip:FireServer(id)
		Controls.changed:Fire()
	end
end

-- By position in the hotbar.
function Controls.select(index: number)
	local id = State.slots()[index]
	if id then
		Controls.selectId(id)
	end
end

local function step(by: number)
	local slots = State.slots()
	local index = table.find(slots, State.selected) or 1
	Controls.select((index - 1 + by) % #slots + 1)
end

-- Call after the inventory changes: falls back to the sword when the selected thing runs out.
function Controls.keepSelectionValid()
	if not table.find(State.slots(), State.selected) then
		Controls.selectId("sword")
	end
end

local NUMBER_KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

-- The wheel also zooms the camera. While you can act, this higher input context takes the wheel for the
-- hotbar (I and O, or pinching, still zoom). In the lobby, the shop or while out, the wheel zooms as usual.
local function bindWheel(): InputContext
	local context = Instance.new("InputContext")
	context.Name = "HotbarWheel"
	context.Priority = 3000
	context.Sink = true
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Type = Enum.InputActionType.Direction1D
	action.Parent = context
	local binding = Instance.new("InputBinding")
	binding.KeyCode = Enum.KeyCode.MouseWheel
	binding.Parent = action
	action.StateChanged:Connect(function(delta: number)
		local by = HudLayout.wheelStep(delta)
		if by ~= 0 then
			step(by)
		end
	end)
	context.Parent = player:WaitForChild("PlayerGui")
	return context
end

-- Gamepad and touch have no pointer, so they act where the crosshair is: the middle of the screen.
local function padPoint(): Vector2?
	local camera = workspace.CurrentCamera
	if camera and UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
		return camera.ViewportSize / 2
	end
	return nil
end

-- A gamepad's buttons work the menu, not the world, while something is selected or the shop is open.
local function inMenu(input: InputObject): boolean
	local code = input.KeyCode.Name
	local pad = code:sub(1, 6) == "Button"
	return pad and (State.shopOpen or GuiService.SelectedObject ~= nil)
end

function Controls.start()
	local wheel = bindWheel()
	UserInputService.InputBegan:Connect(function(input, handled)
		if handled or inMenu(input) then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			holding = true
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL2 then
			Controls.ability()
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
			step(1)
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			step(-1)
		elseif NUMBER_KEYS[input.KeyCode] then
			Controls.select(NUMBER_KEYS[input.KeyCode])
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			holding = false
		end
	end)
	-- On phones, tap the spot you want to hit, break or build on.
	UserInputService.TouchTapInWorld:Connect(function(position, handled)
		if not handled then
			tapped, tappedAt = position, os.clock()
			freshPress = true
			Controls.use(position)
		end
	end)

	-- A click shorter than a frame would be over before the loop below saw it.
	UserInputService.InputBegan:Connect(function(input, handled)
		if handled then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonR2 then
			freshPress = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			freshPress = true
			Controls.use(nil)
		end
	end)

	Net.Inventory.OnClientEvent:Connect(function(inventory)
		serverBlocks = table.clone(inventory.blocks)
		task.defer(showCounts) -- after Main has stored the new inventory
	end)

	RunService.RenderStepped:Connect(function()
		wheel.Enabled = State.canAct() and not State.shopOpen
		if GuiService.SelectedObject and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			holding = false
		end
		if Predicted.step(State.match ~= nil and State.match.phase == "Playing") then
			showCounts() -- the server never built one, so it goes back on the count
		end
		if holding then
			Controls.use(padPoint())
		end
		-- After new blocks, so that asking again never holds the bridge up.
		if os.clock() >= nextUse and State.canAct() then
			local cell, kind = Predicted.resend()
			if cell and kind then
				nextUse = os.clock() + PLACE_GAP
				Net.Place:FireServer(cell, kind)
			end
		end
		local root = rootPart()
		local slot = State.selected
		local cell: Cell? = nil
		local aim: BreakAim? = nil
		if root then
			updateFloor(root)
		end
		if root and State.canAct() and not State.shopOpen then
			-- After a tap, keep showing that spot for a moment.
			local screen = if os.clock() - tappedAt < 1.5 and not holding then tapped else padPoint()
			if slot == "tools" then
				aim = breakAimAt(root, screen)
				cell = if aim then aim.cell else nil
			elseif State.isBlock(slot) and State.inventory.blocks[slot] > 0 then
				local target = placeTarget(root, screen)
				cell = if target and open(target) then target else nil
			end
		end
		Controls.breakAim = aim
		preview.Parent = if cell then workspace else nil
		if cell then
			preview.Position = Grid.toWorld(cell)
			outline.Color3 = if slot == "tools" then Color3.fromHex("FCA5A5") else Color3.new(1, 1, 1)
		end
	end)
end

return Controls
