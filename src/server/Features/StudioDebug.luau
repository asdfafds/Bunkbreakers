--!strict
-- Studio only: lets playtest scripts reach the running game through ServerStorage.StudioDebug.
-- It never exists on a live server.
--   debug:Invoke("call", "Round", "bedUp", "Red")         runs a function from a module in src/server
--   debug:Invoke("call", "Features/Bramble", "use", ...)  the same for a module in a folder there
--   debug:Invoke("kit", player, "gust")                    changes kit mid-match and readies the ability
--   debug:Invoke("inventory", player)                     returns a copy of their inventory
--   debug:Invoke("give", player, "resources", "silver", 500)   sets one value; use nil for sword and armor:
--   debug:Invoke("give", player, "sword", nil, 3)
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Net = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Net)
local Roster = require(script.Parent.Parent.Roster)

local commands: { [string]: (...any) -> ...any } = {
	call = function(moduleName: string, name: string, ...: any)
		local found: any = script.Parent.Parent
		for _, part in string.split(moduleName, "/") do
			found = found[part]
		end
		return (require(found) :: any)[name](...)
	end,
	kit = function(player: Player, id: string)
		local state = Roster.get(player)
		if state then
			state.kit = id
			state.cooldowns.ability = 0
			Net.AbilityUsed:FireClient(player, 0)
			Roster.sendInventory(player)
		end
	end,
	inventory = function(player: Player)
		local state = Roster.get(player)
		return if state then state.inventory else nil
	end,
	give = function(player: Player, group: string, id: string?, value: any)
		local state = Roster.get(player)
		if not state then
			return false
		end
		local inventory = state.inventory :: any
		if id then
			inventory[group][id] = value
		else
			inventory[group] = value
		end
		Roster.sendInventory(player)
		return true
	end,
}

return {
	start = function()
		if not RunService:IsStudio() then
			return
		end
		local debug = Instance.new("BindableFunction")
		debug.Name = "StudioDebug"
		debug.OnInvoke = function(command: string, ...: any): ...any
			return commands[command](...)
		end
		debug.Parent = ServerStorage
	end,
}
