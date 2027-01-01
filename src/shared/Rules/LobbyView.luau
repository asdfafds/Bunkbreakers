--!strict
-- The lobby hangs in the sky over every map, so each client hides it from players who are in a match. This
-- only changes how it looks on that one screen: collision is never touched, so the floor stays solid.
local LobbyView = {}

-- The server puts a player on a team for a match (ghosts keep it) and takes it away on the trip back to the
-- lobby, so the team alone says which side of that trip they are on.
function LobbyView.shouldHide(team: unknown): boolean
	return team ~= nil
end

local OFF = { Enabled = false }
-- The first class that fits decides what is changed.
local HIDDEN: { { class: string, values: { [string]: any } } } = {
	-- A see-through part can still cast a shadow.
	{ class = "BasePart", values = { LocalTransparencyModifier = 1, CastShadow = false } },
	{ class = "Decal", values = { Transparency = 1 } },
	{ class = "BillboardGui", values = OFF },
	{ class = "SurfaceGui", values = OFF },
	{ class = "Light", values = OFF },
	{ class = "ParticleEmitter", values = OFF },
	{ class = "Beam", values = OFF },
	{ class = "Trail", values = OFF },
	{ class = "Highlight", values = OFF },
}

local function hiddenValues(item: any): { [string]: any }?
	for _, rule in HIDDEN do
		if item:IsA(rule.class) then
			return rule.values
		end
	end
	return nil
end

export type Veil = {
	add: (item: any) -> (),
	remove: (item: any) -> (),
	set: (hidden: boolean) -> (),
}

-- Keeps track of the lobby's pieces and remembers what each one had before it was hidden.
function LobbyView.veil(): Veil
	local hidden = false
	local items: { [any]: { [string]: any } } = {} -- item -> what hiding it sets
	local saved: { [any]: { [string]: any } } = {} -- only while hidden

	local function hide(item: any)
		if saved[item] then
			return
		end
		local before = {}
		for name, value in items[item] do
			before[name] = item[name]
			item[name] = value
		end
		saved[item] = before
	end

	local function show(item: any)
		local before = saved[item]
		if before then
			saved[item] = nil
			for name, value in before do
				item[name] = value
			end
		end
	end

	return {
		add = function(item)
			local values = hiddenValues(item)
			if values then
				items[item] = values
				if hidden then
					hide(item)
				end
			end
		end,
		remove = function(item)
			show(item)
			items[item] = nil
		end,
		set = function(value)
			hidden = value
			for item in items do
				if value then
					hide(item)
				else
					show(item)
				end
			end
		end,
	}
end

return LobbyView
