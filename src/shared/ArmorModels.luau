--!strict
-- Shapes of the five armor tiers. Each tier has its own outline as well as its own color, and only
-- the two diamond tiers have points (the hammer does extra damage to those).
--
-- A piece is placed relative to a "slot", a box on the body: `size` and `at` are multiples of that box.
-- Front of the character is -Z, its own left is -X. Color "team" is the wearer's team color.
export type Piece = {
	slot: string, -- "head", "chest", "leftShoulder", "rightShoulder", "leftBoot", "rightBoot"
	shape: "Block" | "Wedge" | "Ball" | "Cylinder",
	size: Vector3,
	at: Vector3,
	turn: Vector3?, -- degrees
	color: string, -- hex or "team"
	material: string,
}

export type Slot = {
	limb: string, -- R15 part name
	limbR6: string,
	-- The slot box, worked out from the size of the limb it is welded to.
	box: (limb: Vector3) -> (Vector3, Vector3), -- size, offset from the limb's centre
}

local function arm(r15: string, r6: string): Slot
	return {
		limb = r15,
		limbR6 = r6,
		box = function(limb)
			local top = limb.Y / 2 - limb.X * 0.3
			return Vector3.new(limb.X, limb.X, limb.Z), Vector3.new(0, top, 0)
		end,
	}
end

local function foot(r15: string, r6: string): Slot
	return {
		limb = r15,
		limbR6 = r6,
		box = function(limb)
			return Vector3.new(limb.X, 1, limb.Z), Vector3.new(0, (1 - limb.Y) / 2, 0)
		end,
	}
end

local Slots: { [string]: Slot } = {
	head = {
		limb = "Head",
		limbR6 = "Head",
		box = function(limb)
			-- An R6 head part is 2 wide but its mesh is not.
			return Vector3.one * math.min(limb.X, limb.Y, limb.Z, 1.2) * 1.02, Vector3.zero
		end,
	},
	chest = {
		limb = "UpperTorso",
		limbR6 = "Torso",
		box = function(limb)
			return limb, Vector3.zero
		end,
	},
	leftShoulder = arm("LeftUpperArm", "Left Arm"),
	rightShoulder = arm("RightUpperArm", "Right Arm"),
	leftBoot = foot("LeftFoot", "Left Leg"),
	rightBoot = foot("RightFoot", "Right Leg"),
}

local v = Vector3.new

local function piece(
	slot: string,
	shape: "Block" | "Wedge" | "Ball" | "Cylinder",
	size: Vector3,
	at: Vector3,
	color: string,
	material: string,
	turn: Vector3?
): Piece
	return { slot = slot, shape = shape, size = size, at = at, color = color, material = material, turn = turn }
end

-- The same piece on both sides, mirrored.
local function pair(list: { Piece }, part: "Shoulder" | "Boot", of: Piece)
	for _, side in { -1, 1 } do
		local copy = table.clone(of)
		copy.slot = (if side < 0 then "left" else "right") .. part
		copy.at = v(of.at.X * side, of.at.Y, of.at.Z)
		local turn = of.turn
		if turn then
			copy.turn = v(turn.X, turn.Y * side, turn.Z * side)
		end
		table.insert(list, copy)
	end
end

local function add(list: { Piece }, ...: Piece)
	for _, each in { ... } do
		table.insert(list, each)
	end
end

-- Cloth: a hanging tabard and a knotted headband. No shoulders.
local function cloth(): { Piece }
	local list: { Piece } = {}
	local main, fold = "E7D8B1", "BFA977"
	add(
		list,
		piece("chest", "Block", v(0.6, 1.35, 0.08), v(0, -0.17, -0.55), main, "Fabric"),
		piece("chest", "Block", v(0.6, 1.35, 0.08), v(0, -0.17, 0.55), main, "Fabric"),
		piece("chest", "Block", v(0.66, 0.16, 1.18), v(0, -0.36, 0), "team", "Fabric"),
		piece("head", "Block", v(1.08, 0.17, 1.08), v(0, 0.27, 0), "team", "Fabric"),
		piece("head", "Block", v(0.16, 0.55, 0.1), v(0.18, 0.03, 0.57), "team", "Fabric", v(0, 0, 14))
	)
	pair(list, "Boot", piece("leftBoot", "Block", v(1.1, 0.22, 1.1), v(0, -0.12, 0), fold, "Fabric"))
	return list
end

-- Leather: a vest with a slanted strap, round shoulder pads and a domed cap.
local function leather(): { Piece }
	local list: { Piece } = {}
	local main, dark = "9A5B2E", "4A2A14"
	add(
		list,
		piece("chest", "Block", v(1.08, 0.95, 1.16), v(0, -0.02, 0), main, "Leather"),
		piece("chest", "Block", v(0.16, 1.2, 0.08), v(0, 0, -0.61), dark, "Leather", v(0, 0, 40)),
		piece("chest", "Block", v(1.14, 0.17, 1.24), v(0, -0.42, 0), "team", "Fabric"),
		piece("head", "Ball", v(1.12, 1.12, 1.12), v(0, 0.3, 0.08), main, "Leather"),
		piece("head", "Block", v(1.16, 0.17, 1.16), v(0, 0.3, 0), "team", "Fabric")
	)
	pair(list, "Shoulder", piece("leftShoulder", "Ball", v(1.3, 1.3, 1.3), v(0.08, 0.05, 0), main, "Leather"))
	pair(list, "Shoulder", piece("leftShoulder", "Block", v(1.34, 0.18, 1.34), v(0.08, -0.12, 0), "team", "Fabric"))
	pair(list, "Boot", piece("leftBoot", "Block", v(1.16, 0.5, 1.2), v(0, -0.26, -0.04), dark, "Leather"))
	pair(list, "Boot", piece("leftBoot", "Block", v(1.22, 0.14, 1.26), v(0, 0.06, -0.04), "team", "Fabric"))
	return list
end

-- Silver: a banded plate, wide flat square shoulders and a flat-topped helmet.
local function silver(): { Piece }
	local list: { Piece } = {}
	local main, dark = "E5E7EB", "6B7280"
	add(
		list,
		piece("chest", "Block", v(1.12, 1.02, 1.24), v(0, 0, 0), main, "Metal"),
		piece("chest", "Block", v(1.16, 0.09, 1.3), v(0, 0.12, 0), dark, "Metal"),
		piece("chest", "Block", v(1.16, 0.09, 1.3), v(0, -0.14, 0), dark, "Metal"),
		piece("chest", "Block", v(0.24, 0.6, 0.1), v(0, 0.14, -0.67), "team", "SmoothPlastic"),
		piece("head", "Block", v(1.16, 0.42, 1.16), v(0, 0.43, 0), main, "Metal"),
		piece("head", "Block", v(1.34, 0.12, 1.34), v(0, 0.66, 0), dark, "Metal"),
		piece("head", "Block", v(1.2, 0.17, 1.2), v(0, 0.26, 0), "team", "SmoothPlastic")
	)
	pair(list, "Shoulder", piece("leftShoulder", "Block", v(1.65, 0.5, 1.45), v(0.28, 0.22, 0), main, "Metal"))
	pair(
		list,
		"Shoulder",
		piece("leftShoulder", "Block", v(1.69, 0.15, 1.49), v(0.28, -0.08, 0), "team", "SmoothPlastic")
	)
	pair(list, "Boot", piece("leftBoot", "Block", v(1.2, 0.72, 1.24), v(0, -0.14, -0.03), main, "Metal"))
	pair(list, "Boot", piece("leftBoot", "Block", v(1.26, 0.14, 1.3), v(0, 0.28, -0.03), "team", "SmoothPlastic"))
	return list
end

-- Diamond: one upright crest, a pointed crystal on each shoulder and a big crystal on the chest.
local function diamond(): { Piece }
	local list: { Piece } = {}
	local main, bright = "22D3EE", "CFFAFE"
	add(
		list,
		piece("chest", "Block", v(1.14, 1.02, 1.26), v(0, 0, 0), main, "SmoothPlastic"),
		piece("chest", "Block", v(0.34, 0.425, 0.14), v(0, 0.06, -0.66), bright, "Neon", v(0, 0, 45)),
		piece("chest", "Block", v(1.18, 0.18, 1.32), v(0, -0.4, 0), "team", "SmoothPlastic"),
		piece("head", "Block", v(1.18, 0.38, 1.18), v(0, 0.42, 0), main, "SmoothPlastic"),
		piece("head", "Block", v(1.22, 0.17, 1.22), v(0, 0.27, 0), "team", "SmoothPlastic"),
		-- The single crest: a tall fin from front to back.
		piece("head", "Wedge", v(0.18, 0.75, 0.65), v(0, 0.97, -0.32), bright, "Neon"),
		piece("head", "Wedge", v(0.18, 0.75, 0.65), v(0, 0.97, 0.33), bright, "Neon", v(0, 180, 0))
	)
	pair(list, "Shoulder", piece("leftShoulder", "Block", v(1.45, 0.5, 1.4), v(0.18, 0.18, 0), main, "SmoothPlastic"))
	pair(
		list,
		"Shoulder",
		piece("leftShoulder", "Block", v(0.72, 0.72, 0.72), v(0.3, 0.62, 0), bright, "Neon", v(45, 0, 45))
	)
	pair(
		list,
		"Shoulder",
		piece("leftShoulder", "Block", v(1.49, 0.15, 1.44), v(0.18, -0.1, 0), "team", "SmoothPlastic")
	)
	pair(list, "Boot", piece("leftBoot", "Block", v(1.2, 0.7, 1.24), v(0, -0.15, -0.03), main, "SmoothPlastic"))
	pair(list, "Boot", piece("leftBoot", "Block", v(0.45, 0.45, 0.16), v(0, 0.2, -0.64), bright, "Neon", v(0, 0, 45)))
	pair(list, "Boot", piece("leftBoot", "Block", v(1.26, 0.14, 1.3), v(0, -0.2, -0.03), "team", "SmoothPlastic"))
	return list
end

-- Red Diamond: two tall horns, long swept shoulder blades and two banners down the back.
local function redDiamond(): { Piece }
	local list: { Piece } = {}
	local main, dark, bright = "B91C3C", "3F0712", "FFD5DC"
	add(
		list,
		piece("chest", "Block", v(1.16, 1.04, 1.3), v(0, 0, 0), main, "SmoothPlastic"),
		piece("chest", "Block", v(0.55, 0.69, 0.14), v(0, 0.08, -0.68), dark, "Metal", v(0, 0, 45)),
		piece("chest", "Block", v(0.28, 0.35, 0.18), v(0, 0.08, -0.7), bright, "Neon", v(0, 0, 45)),
		piece("chest", "Block", v(1.2, 0.18, 1.36), v(0, -0.4, 0), "team", "SmoothPlastic"),
		piece("head", "Block", v(1.2, 0.46, 1.2), v(0, 0.45, 0), main, "SmoothPlastic"),
		piece("head", "Block", v(1.24, 0.17, 1.24), v(0, 0.27, 0), "team", "SmoothPlastic")
	)
	for _, side in { -1, 1 } do
		add(
			list,
			piece("head", "Block", v(0.24, 0.62, 0.24), v(0.62 * side, 0.82, 0), dark, "Metal", v(0, 0, -28 * side)),
			piece("head", "Block", v(0.15, 0.62, 0.15), v(0.83 * side, 1.33, 0), bright, "Neon", v(0, 0, -12 * side)),
			piece("chest", "Block", v(0.26, 1.75, 0.07), v(0.3 * side, -0.45, 0.72), dark, "Fabric", v(-9, 0, 0)),
			piece("chest", "Block", v(0.28, 0.2, 0.09), v(0.3 * side, -1.3, 0.855), "team", "Fabric", v(-9, 0, 0))
		)
	end
	pair(list, "Shoulder", piece("leftShoulder", "Block", v(1.6, 0.62, 1.55), v(0.24, 0.2, 0), main, "SmoothPlastic"))
	pair(
		list,
		"Shoulder",
		piece("leftShoulder", "Block", v(1.7, 0.28, 0.5), v(0.95, 0.72, 0), dark, "Metal", v(0, 0, 32))
	)
	pair(
		list,
		"Shoulder",
		piece("leftShoulder", "Block", v(0.5, 0.5, 0.5), v(1.62, 1.18, 0), bright, "Neon", v(0, 0, 45))
	)
	pair(
		list,
		"Shoulder",
		piece("leftShoulder", "Block", v(1.64, 0.15, 1.59), v(0.24, -0.14, 0), "team", "SmoothPlastic")
	)
	pair(list, "Boot", piece("leftBoot", "Block", v(1.24, 0.75, 1.28), v(0, -0.12, -0.04), main, "SmoothPlastic"))
	pair(list, "Boot", piece("leftBoot", "Block", v(0.2, 0.62, 0.62), v(0.66, 0.2, 0), dark, "Metal", v(45, 0, 0)))
	pair(list, "Boot", piece("leftBoot", "Block", v(1.3, 0.14, 1.34), v(0, 0.3, -0.04), "team", "SmoothPlastic"))
	return list
end

return {
	Slots = Slots,
	-- Indexed by armor tier.
	Tiers = { cloth(), leather(), silver(), diamond(), redDiamond() } :: { { Piece } },
}
