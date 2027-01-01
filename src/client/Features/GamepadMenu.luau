--!strict
-- A gamepad has no pointer: Y moves the selection into the panel on screen and out again, and this keeps it
-- somewhere sensible while panels come and go. The shop, the colour picker and the match summary take it as
-- soon as they open.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MenuFocus = require(Shared.Rules.MenuFocus)
local Interface = require(script.Parent.Parent.Interface)
local State = require(script.Parent.Parent.State)

local player = Players.LocalPlayer

local function shown(object: Instance?): boolean
	while object do
		if object:IsA("GuiObject") and not object.Visible then
			return false
		elseif object:IsA("ScreenGui") then
			return object.Enabled
		end
		object = object.Parent
	end
	return false
end

local function find(name: string): GuiObject?
	local found = Interface.screen:FindFirstChild(name, true)
	return if found and found:IsA("GuiObject") then found else nil
end

local function shopPanel(): GuiObject?
	local layer = player.PlayerGui:FindFirstChild("BunkbreakersShop")
	return layer and layer:FindFirstChild("Shop") :: GuiObject?
end

local function wardrobePanel(): GuiObject?
	local layer = player.PlayerGui:FindFirstChild("BunkbreakersWardrobe")
	return layer and layer:FindFirstChild("Wardrobe") :: GuiObject?
end

-- The parts of each menu, the most useful first.
local function roots(menu: string): { GuiObject }
	local names = if menu == "lobby"
		then { "KitPanel", "LobbyVotes", "BedColorButton", "WardrobeButton", "PrivateServerButton", "Mute" }
		elseif menu == "match" then { "Practice", "BedColorButton", "Mute" }
		elseif menu == "colours" then { "BedColorPanel" }
		elseif menu == "summary" then { "MatchSummary" }
		else {}
	local list: { GuiObject } = {}
	local shop = if menu == "shop" then shopPanel() else nil
	if shop then
		table.insert(list, shop)
	end
	local wardrobe = if menu == "wardrobe" then wardrobePanel() else nil
	if wardrobe then
		table.insert(list, wardrobe)
	end
	for _, name in names do
		local part = find(name)
		if part then
			table.insert(list, part)
		end
	end
	return list
end

local function available(): { [string]: boolean }
	local lobby = shown(find("KitPanel")) or shown(find("LobbyVotes"))
	return {
		lobby = lobby,
		match = not lobby and (shown(find("Practice")) or shown(find("BedColorButton"))),
	}
end

local function modal(): string?
	if State.shopOpen and shown(shopPanel()) then
		return "shop"
	end
	if shown(wardrobePanel()) then
		return "wardrobe"
	end
	if shown(find("BedColorPanel")) then
		return "colours"
	end
	return if shown(find("MatchSummary")) then "summary" else nil
end

local function menuOf(object: Instance, showing: { [string]: boolean }, covering: string?): string
	for _, menu in { covering or "", "lobby", "match" } do
		if menu == covering or showing[menu] then
			for _, root in roots(menu) do
				if object == root or object:IsDescendantOf(root) then
					return menu
				end
			end
		end
	end
	return ""
end

-- The one marked MenuDefault, else the top-left one of the first part that has any.
local function first(menu: string): GuiObject?
	local fallback: GuiObject? = nil
	for _, root in roots(menu) do
		local best: GuiObject? = nil
		local all: { Instance } = root:GetDescendants()
		table.insert(all, root)
		for _, object in all do
			if object:IsA("GuiButton") and object.Selectable and shown(object) then
				if object:GetAttribute("MenuDefault") then
					return object
				end
				local at = object.AbsolutePosition
				local was = best and best.AbsolutePosition
				if not was or at.Y < was.Y or (at.Y == was.Y and at.X < was.X) then
					best = object
				end
			end
		end
		fallback = fallback or best
	end
	return fallback
end

local function start()
	local memory = MenuFocus.new()
	local last: GuiObject? = nil
	local origin: GuiObject? = nil -- what was selected when a covering menu opened

	local hint = Interface.text(Interface.screen, {
		Name = "PadHint",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -6),
		Size = UDim2.fromOffset(280, 20),
		TextSize = 13,
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
	})

	RunService.Heartbeat:Connect(function()
		local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		local showing, covering = available(), modal()
		local selected = GuiService.SelectedObject
		local wasModal = memory.modal
		local action = MenuFocus.step(memory, {
			gamepad = gamepad,
			modal = covering,
			shown = showing,
			selected = if selected then menuOf(selected, showing, covering) else nil,
			selectedShown = selected ~= nil and shown(selected),
			lastShown = last ~= nil and shown(last),
		})
		if memory.modal and not wasModal then
			origin = last
		end
		if action == "default" and memory.open then
			GuiService.SelectedObject = first(memory.open)
		elseif action == "back" and memory.open then
			GuiService.SelectedObject = if origin and shown(origin) then origin else first(memory.open)
		elseif action == "clear" then
			GuiService.SelectedObject = nil
		end
		last = GuiService.SelectedObject :: GuiObject?

		local menuThere = showing.lobby or showing.match
		hint.Visible = gamepad and not covering and menuThere and not shown(find("GhostButtons"))
		if hint.Visible then
			hint.Text = if memory.open
				then "A: choose   Y or B: back"
				elseif showing.lobby then "Y: lobby menu"
				else "Y: menu   L1/R1: switch item"
		end
	end)

	UserInputService.InputBegan:Connect(function(input)
		local code = input.KeyCode
		-- Covering menus close themselves; for a ghost Y is spook.
		if (code ~= Enum.KeyCode.ButtonY and code ~= Enum.KeyCode.ButtonB) or memory.modal or modal() then
			return
		end
		if shown(find("GhostButtons")) then
			return
		end
		if GuiService.SelectedObject then
			GuiService.SelectedObject, memory.open = nil, nil
		elseif code == Enum.KeyCode.ButtonY then
			local showing = available()
			local menu = if showing.lobby then "lobby" elseif showing.match then "match" else nil
			if menu then
				GuiService.SelectedObject, memory.open = first(menu), menu
			end
		end
		last = GuiService.SelectedObject :: GuiObject?
	end)
end

return { start = start }
