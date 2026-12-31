--!strict
-- The map being played, as one table whose fields are replaced when the map changes. Read its fields when you
-- need them; anything worked out from them ahead of time must be redone in onChange.
local Build = require("./Build")
local Catalog = require("./Catalog")

export type Box = Build.Box
export type Base = Build.Base
export type Decor = Build.Decor

local active: Build.Map = table.clone(Catalog[1])
local handlers: { () -> () } = {}
local Changes = {}

-- Switches to a map by id. Returns false for an id that doesn't exist.
function Changes.use(id: string): boolean
	for _, map in Catalog do
		if map.Id == id then
			if active.Id ~= id then
				table.clear(active :: any)
				for key, value in map :: any do
					(active :: any)[key] = value
				end
				for _, handler in handlers do
					handler()
				end
			end
			return true
		end
	end
	return false
end

function Changes.onChange(handler: () -> ())
	table.insert(handlers, handler)
end

return { Map = active, use = Changes.use, onChange = Changes.onChange }
