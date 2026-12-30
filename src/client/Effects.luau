--!strict
-- One-off sights and sounds sent by the server: Net.Effect:FireAllClients(name, data).
-- Features register a handler per name; nothing here changes gameplay.
local Effects = {}
local handlers: { [string]: { (data: any) -> () } } = {}

function Effects.on(name: string, fn: (data: any) -> ())
	handlers[name] = handlers[name] or {}
	table.insert(handlers[name], fn)
end

-- Also callable locally, for effects that shouldn't wait for the server.
function Effects.play(name: string, data: any)
	for _, fn in handlers[name] or {} do
		task.spawn(fn, data)
	end
end

return Effects
