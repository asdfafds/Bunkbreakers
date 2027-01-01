--!strict
-- Which part of a held sword or hammer a piece is, worked out from its shape and its place in the hand,
-- so a blade look can dress the handle and trim and leave the body, which shows the tier, alone.
local BladeLook = {}

-- "body" is never restyled.
export type Role = "body" | "grip" | "band" | "pommel" | "guard" | "edge"

-- Held items a blade look dresses. Bows, blocks and tools are left as they are.
function BladeLook.dresses(key: string): boolean
	return key == "hammer" or string.match(key, "^sword%d$") ~= nil
end

-- `size` is the part's size, `at` its centre from the grip (-Z points forward).
function BladeLook.role(key: string, size: Vector3, at: Vector3, cylinder: boolean, neon: boolean, ball: boolean): Role
	if neon then
		return "edge"
	end
	local inHand = at.Z >= -0.39
	if cylinder then
		if size.X > 0.5 then
			return "grip"
		elseif at.Z > 0.42 then
			return "pommel"
		end
		return if inHand then "band" else "guard"
	end
	if at.Z > 0.42 then
		return "pommel"
	elseif inHand then
		return "guard"
	end
	if key == "hammer" then
		-- Straps and studs on the head; the blocks of the head stay.
		return if at.Z < -1.3 and (ball or size.Y <= 0.14) then "edge" else "body"
	end
	-- Crossguards sit just ahead of the hand; wide wings reach further up beside the blade.
	if at.Z >= -0.6 or (math.abs(at.Y) >= 0.4 and at.Z >= -1.2) then
		return "guard"
	end
	-- The thin lines laid on a blade: fullers, grain and bright edges.
	return if not ball and size.Y <= 0.1 then "edge" else "body"
end

return BladeLook
