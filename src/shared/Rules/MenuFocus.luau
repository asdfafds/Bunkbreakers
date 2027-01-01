--!strict
-- Where a gamepad's selection should be as menus open and close. Movement is held while anything is selected,
-- so nothing is ever selected for you unless a menu needs it.

export type Memory = {
	open: string?, -- the menu the selection is in
	modal: boolean, -- it covers the game, so it may not be left without closing it
	back: string?, -- the menu a modal one was opened from
}

export type View = {
	gamepad: boolean,
	modal: string?, -- a covering menu that is showing
	shown: { [string]: boolean }, -- the other menus that are showing
	selected: string?, -- the menu holding the selected object; "" if it belongs to none
	selectedShown: boolean,
	lastShown: boolean, -- the object that was selected a moment ago is still on screen
}

-- "default" selects the open menu's first choice, "back" returns to where you came from, "clear" selects nothing.
export type Action = "keep" | "default" | "back" | "clear"

local MenuFocus = {}

function MenuFocus.new(): Memory
	return { open = nil, modal = false, back = nil }
end

function MenuFocus.step(memory: Memory, view: View): Action
	if not view.gamepad then
		local was = memory.open
		memory.open, memory.modal, memory.back = nil, false, nil
		return if was then "clear" else "keep"
	end
	if view.modal then
		if not memory.modal then
			memory.back = memory.open
		end
		memory.open, memory.modal = view.modal, true
		return if view.selected == view.modal and view.selectedShown then "keep" else "default"
	end
	if memory.modal then
		local back = memory.back
		memory.modal, memory.back = false, nil
		if back and view.shown[back] then
			memory.open = back
			return "back"
		end
		memory.open = nil
		return "clear"
	end
	if view.selected and view.selectedShown then
		memory.open = if view.selected == "" then nil else view.selected
		return "keep"
	end
	local open = memory.open
	if not open then
		return if view.selected then "clear" else "keep"
	end
	if view.shown[open] then
		-- Lost because what it was on went away, or left on purpose with Select.
		if view.selected or not view.lastShown then
			return "default"
		end
		memory.open = nil
		return "keep"
	end
	memory.open = nil
	return "clear"
end

return MenuFocus
