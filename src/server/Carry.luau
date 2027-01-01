--!strict
-- A Humanoid brakes its sideways speed within a fifth of a second, which all but cancels a shove. This holds the
-- sideways part for a short while, and never the fall. Blasts and hits both use it.
local Signals = require(script.Parent.Signals)

local Carry = {}

local holds: { [BasePart]: { attachment: Attachment, force: LinearVelocity, left: number } } = {}

function Carry.drop(root: BasePart)
	local hold = holds[root]
	if hold then
		holds[root] = nil
		hold.attachment:Destroy()
	end
end

-- Replaces whatever was held. Only the X and Z of `velocity` count.
function Carry.hold(root: BasePart, velocity: Vector3, seconds: number, name: string)
	Carry.drop(root)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = root
	local force = Instance.new("LinearVelocity")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	force.MaxAxesForce = Vector3.new(1, 0, 1) * ((root.AssemblyMass or 10) * 400) -- never holds anyone up
	force.VectorVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	force.Parent = attachment
	holds[root] = { attachment = attachment, force = force, left = seconds }
end

-- A lesser shove: it bends a longer flight already under way rather than cutting it short.
function Carry.nudge(root: BasePart, velocity: Vector3, seconds: number, name: string)
	local hold = holds[root]
	if hold and hold.left > seconds then
		hold.force.VectorVelocity += Vector3.new(velocity.X, 0, velocity.Z)
	else
		Carry.hold(root, velocity, seconds, name)
	end
end

local function clear()
	for root in holds do
		Carry.drop(root)
	end
end

Signals.Step.on(function(dt: number)
	for root, hold in holds do
		hold.left -= dt
		if hold.left <= 0 then
			Carry.drop(root)
		end
	end
end)
Signals.MatchStarted.on(clear)
Signals.MatchEnded.on(clear)
Signals.WorldReset.on(clear)

return Carry
