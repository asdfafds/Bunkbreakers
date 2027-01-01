-- Hiding the lobby: who it is hidden from, and that every piece gets back exactly what it had.
local LobbyView = require("../../src/shared/Rules/LobbyView")

local function check(condition: any, label: string)
	if not condition then
		error(label, 2)
	end
end

local function fake(classes: { string }, values: { [string]: any }): any
	local item = table.clone(values)
	item.IsA = function(_, class: string)
		return table.find(classes, class) ~= nil
	end
	return item
end

local function part(transparency: number, shadow: boolean)
	return fake(
		{ "Part", "BasePart" },
		{ LocalTransparencyModifier = transparency, CastShadow = shadow, CanCollide = true }
	)
end

-- Only a player on a team is in a match; lobby, late joiners and spectators have none
check(not LobbyView.shouldHide(nil), "no team sees the lobby")
check(LobbyView.shouldHide("Red"), "team does not")

local floor, wall = part(0, true), part(0.3, false)
local gui = fake({ "BillboardGui" }, { Enabled = true })
local off = fake({ "PointLight", "Light" }, { Enabled = false })
local decal = fake({ "Decal" }, { Transparency = 0.4 })
local model = fake({ "Model" }, {})

local veil = LobbyView.veil()
for _, item in { floor, wall, gui, off, model } do
	veil.add(item)
end
check(floor.LocalTransparencyModifier == 0, "untouched while in the lobby")

local function hidden()
	check(floor.LocalTransparencyModifier == 1 and not floor.CastShadow, "floor hidden")
	check(wall.LocalTransparencyModifier == 1 and not wall.CastShadow, "wall hidden")
	check(not gui.Enabled and not off.Enabled, "labels and lights off")
	check(floor.CanCollide and wall.CanCollide, "collision never changes")
end
local function restored()
	check(floor.LocalTransparencyModifier == 0 and floor.CastShadow == true, "floor as before")
	check(wall.LocalTransparencyModifier == 0.3 and wall.CastShadow == false, "wall as before")
	check(gui.Enabled == true and off.Enabled == false, "switches as before")
end

-- Several matches in a row, with repeated calls (respawns, repeated team changes)
for _ = 1, 3 do
	veil.set(true)
	veil.set(true)
	hidden()
	veil.set(false)
	veil.set(false)
	restored()
end

-- A piece that arrives during a match is hidden at once; adding twice keeps the real original
veil.set(true)
veil.add(decal)
veil.add(decal)
veil.add(floor)
check(decal.Transparency == 1, "late piece hidden")
hidden()
veil.set(false)
check(decal.Transparency == 0.4, "late piece restored")
restored()

-- A piece that leaves is handed back as it was and then left alone
veil.set(true)
veil.remove(wall)
check(wall.LocalTransparencyModifier == 0.3, "restored on leaving")
veil.set(false)
veil.set(true)
check(wall.LocalTransparencyModifier == 0.3, "forgotten")
veil.remove(wall)
veil.remove(model)

print("lobby_view ok")
