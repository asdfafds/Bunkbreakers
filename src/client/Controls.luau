--!strict
-- Turns clicks, taps and keys into requests. The server decides what actually happens.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local HudLayout = require(Shared.Rules.HudLayout)
local Net = require(Shared.Net)
local State = require(script.Parent.State)

type Cell = { x: number, y: number, z: number }

export type Handler = {
	cooldown: number,
	-- Return false if nothing happened, so the cooldown isn't spent. `screen` is a tapped point, or nil for the mouse.
	use: (root: BasePart, screen: Vector2?) -> boolean?,
}

local Controls = {
	changed = Instance.new("BindableEvent"),
	handlers = {} :: { [string]: Handler }, -- by slot id; features add theirs with Controls.register
}

local player = Players.LocalPlayer
local SIZE = Config.CellSize
local AIM_DISTANCE = 120 -- from the camera; the server enforces the real reach
local holding = false
local nextUse = 0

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

local function worldRay(screen: Vector2?): RaycastResult?
	local camera = workspace.CurrentCamera
	local map, blocks = workspace:FindFirstChild("Map"), workspace:FindFirstChild("Blocks")
	if not camera or not map or not blocks then
		return nil
	end
	local point = screen or UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map, blocks }
	return workspace:Raycast(ray.Origin, ray.Direction * AIM_DISTANCE, params)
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

local function isFilled(cell: Cell): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances =
		{ workspace:FindFirstChild("Map"), workspace:FindFirstChild("Blocks") } :: { Instance }
	return #workspace:GetPartBoundsInBox(CFrame.new(Grid.toWorld(cell)), Vector3.one * (SIZE - 0.6), params) > 0
end

-- When aiming at open air, offer the next block of a bridge: level with the floor, just ahead of your feet.
local function bridgeCell(root: BasePart): Cell?
	local look = cameraAim()
	local ahead = if math.abs(look.X) > math.abs(look.Z)
		then { x = math.sign(look.X), z = 0 }
		else { x = 0, z = math.sign(look.Z) }
	local floor = Grid.toCell(root.Position - Vector3.new(0, 4, 0))
	local previousFilled = isFilled(floor)
	for step = 1, 3 do
		local cell = { x = floor.x + ahead.x * step, y = floor.y, z = floor.z + ahead.z * step }
		local filled = isFilled(cell)
		if not filled then
			return if previousFilled then cell else nil
		end
		previousFilled = filled
	end
	return nil
end

local function placeTarget(root: BasePart, screen: Vector2?): Cell?
	local hit = worldRay(screen)
	if hit then
		local cell = Grid.toCell(hit.Position + hit.Normal * (SIZE / 2))
		if inReach(cell, root) then
			return cell
		end
	end
	return bridgeCell(root)
end

local function breakTarget(root: BasePart, screen: Vector2?): Cell?
	local hit = worldRay(screen)
	local blocks = workspace:FindFirstChild("Blocks")
	if hit and blocks and hit.Instance:IsDescendantOf(blocks) then
		local cell = Grid.toCell(hit.Instance.Position)
		return if inReach(cell, root) then cell else nil
	end
	return nil
end

local function asVector(cell: Cell): Vector3
	return Vector3.new(cell.x, cell.y, cell.z)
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
		local cell = placeTarget(root, screen)
		if cell then
			nextUse = os.clock() + Config.Build.PlaceCooldown + 0.05
			-- Count it as spent straight away; the server's reply corrects it if the block was refused.
			State.inventory.blocks[slot] -= 1
			Controls.keepSelectionValid()
			Controls.changed:Fire()
			Net.Place:FireServer(asVector(cell), slot)
		end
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
	cooldown = Config.Build.BreakCooldown,
	use = function(root, screen)
		local cell = breakTarget(root, screen)
		if cell then
			Net.Break:FireServer(asVector(cell))
		end
		return cell ~= nil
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

-- A gamepad has no pointer, so it acts where the crosshair is: the middle of the screen.
local function padPoint(): Vector2?
	local camera = workspace.CurrentCamera
	if camera and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return camera.ViewportSize / 2
	end
	return nil
end

function Controls.start()
	local wheel = bindWheel()
	UserInputService.InputBegan:Connect(function(input, handled)
		if handled then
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
			Controls.use(position)
		end
	end)

	RunService.RenderStepped:Connect(function()
		wheel.Enabled = State.canAct() and not State.shopOpen
		if holding then
			Controls.use(padPoint())
		end
		local root = rootPart()
		local slot = State.selected
		local cell: Cell? = nil
		if root and State.canAct() and not State.shopOpen then
			if slot == "tools" then
				cell = breakTarget(root, nil)
			elseif State.isBlock(slot) and State.inventory.blocks[slot] > 0 then
				cell = placeTarget(root, nil)
			end
		end
		preview.Parent = if cell then workspace else nil
		if cell then
			preview.Position = Grid.toWorld(cell)
			outline.Color3 = if slot == "tools" then Color3.fromHex("FCA5A5") else Color3.new(1, 1, 1)
		end
	end)
end

return Controls
