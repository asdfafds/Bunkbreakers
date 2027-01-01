--!strict
-- The Gust kit's launch. The kit's entry in Abilities calls `use`.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local Signals = require(script.Parent.Parent.Signals)

local UP, FORWARD = 80, 45
-- The forward speed is only held this long. It keeps a launch to about seven cells on the level, so Gust
-- hops a break in a bridge or climbs a wall but is no way across to another island.
local CARRY_SECONDS = 0.28

local Gust = {}
local carries: { [BasePart]: { attachment: Attachment, left: number } } = {}

local function drop(root: BasePart)
	local carry = carries[root]
	if carry then
		carries[root] = nil
		carry.attachment:Destroy()
	end
end

-- A Humanoid brakes its sideways speed in mid air almost at once, so the forward part is held for a moment
-- (the same trick as the blast in Features/Explosives).
local function hold(root: BasePart, flat: Vector3, seconds: number)
	drop(root)
	local attachment = Instance.new("Attachment")
	attachment.Name = "GustCarry"
	attachment.Parent = root
	local force = Instance.new("LinearVelocity")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	force.MaxAxesForce = Vector3.new(1, 0, 1) * ((root.AssemblyMass or 10) * 400) -- never holds anyone up
	force.VectorVelocity = flat
	force.Parent = attachment
	carries[root] = { attachment = attachment, left = seconds }
end

-- `aim` is a flat unit vector.
function Gust.use(player: Player, humanoid: Humanoid, root: BasePart, aim: Vector3): boolean
	-- Lighter maps get a gentler push for longer, which traces the same arc.
	local scale = math.sqrt(workspace.Gravity / Config.Gravity)
	local flat = aim * (FORWARD * scale)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	root.AssemblyLinearVelocity = flat + Vector3.new(0, UP * scale, 0)
	hold(root, flat, CARRY_SECONDS / scale)
	Net.Effect:FireAllClients("Gust", { userId = player.UserId, position = root.Position })
	return true
end

local function clear()
	for root in carries do
		drop(root)
	end
end

function Gust.start()
	Signals.Step.on(function(dt: number)
		for root, carry in carries do
			carry.left -= dt
			if carry.left <= 0 then
				drop(root)
			end
		end
	end)
	Signals.WorldReset.on(clear)
	Signals.MatchEnded.on(clear)
	local function dropFor(player: Player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			drop(root)
		end
	end
	Signals.PlayerDied.on(dropFor)
	Signals.PlayerRemoving.on(dropFor)
end

return Gust
