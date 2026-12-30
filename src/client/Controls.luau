--!strict
-- Turns clicks, taps and keys into requests. The server decides what actually happens.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Net = require(Shared.Net)
local State = require(script.Parent.State)

type Cell = { x: number, y: number, z: number }

local Controls = { changed = Instance.new("BindableEvent") }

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

local function cameraAim(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.LookVector else Vector3.zAxis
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
	local slot = State.Slots[State.slot]
	if slot == "sword" then
		nextUse = os.clock() + Config.Combat.SwingCooldown
		Net.Swing:FireServer(cameraAim())
	elseif slot == "pick" then
		local cell = breakTarget(root, screen)
		if cell then
			nextUse = os.clock() + Config.Build.BreakCooldown
			Net.Break:FireServer(asVector(cell))
		end
	elseif State.inventory.blocks[slot] > 0 then
		local cell = placeTarget(root, screen)
		if cell then
			nextUse = os.clock() + Config.Build.PlaceCooldown + 0.05
			-- Count it as spent straight away; the server's reply corrects it if the block was refused.
			State.inventory.blocks[slot] -= 1
			Controls.changed:Fire()
			Net.Place:FireServer(asVector(cell), slot)
		end
	end
end

function Controls.ability()
	if State.canAct() and os.clock() >= State.abilityReadyAt then
		Net.UseAbility:FireServer(cameraAim())
	end
end

function Controls.select(slot: number)
	if State.Slots[slot] then
		State.slot = slot
		Controls.changed:Fire()
	end
end

local NUMBER_KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}

function Controls.start()
	UserInputService.InputBegan:Connect(function(input, handled)
		if handled then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			holding = true
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL2 then
			Controls.ability()
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
			Controls.select(State.slot % #State.Slots + 1)
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			Controls.select((State.slot - 2) % #State.Slots + 1)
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
		if holding then
			Controls.use(nil)
		end
		local root = rootPart()
		local slot = State.Slots[State.slot]
		local cell: Cell? = nil
		if root and State.canAct() and not State.shopOpen and slot ~= "sword" then
			if slot == "pick" then
				cell = breakTarget(root, nil)
			elseif State.inventory.blocks[slot] > 0 then
				cell = placeTarget(root, nil)
			end
		end
		preview.Parent = if cell then workspace else nil
		if cell then
			preview.Position = Grid.toWorld(cell)
			outline.Color3 = if slot == "pick" then Color3.fromHex("FCA5A5") else Color3.new(1, 1, 1)
		end
	end)
end

return Controls
