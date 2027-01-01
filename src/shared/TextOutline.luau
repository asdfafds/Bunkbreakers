--!strict
-- A dark outline for text that has nothing solid behind it, so it reads against snow and bright sky.
local DARK = Color3.fromHex("0B1020")

return function(label: TextLabel, thickness: number?)
	-- The outline replaces Roblox's own faint text stroke.
	label.TextStrokeTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Color = DARK
	stroke.Thickness = thickness or 1.5
	stroke.Parent = label
end
