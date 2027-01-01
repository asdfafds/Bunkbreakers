--!strict
-- When a trail shows. Pure, so the rules can be tested.
local TrailShow = {
	CheckSeconds = 0.1,
	MinSpeed = 8, -- studs per second along the ground; anything slower is standing or creeping
	Range = 100, -- studs from the camera
	Jump = 15, -- studs in one check: a teleport or respawn, not running
}

-- transparency: how see-through the character's head is. Any real fading means they are meant to be hard to see.
function TrailShow.moving(velocity: Vector3, distance: number, transparency: number): boolean
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	return speed >= TrailShow.MinSpeed and distance <= TrailShow.Range and transparency < 0.5
end

function TrailShow.jumped(from: Vector3, to: Vector3): boolean
	return (to - from).Magnitude > TrailShow.Jump
end

return TrailShow
