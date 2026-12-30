--!strict
-- The full list of messages between client and server. The server creates them; clients wait for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- client to server
	"Swing", -- (aim: Vector3)
	"Place", -- (cell: Vector3, block: string)
	"Break", -- (cell: Vector3)
	"Buy", -- (itemId: string)
	"UseAbility", -- (aim: Vector3)
	"SelectKit", -- (kitId: string)
	"Ready", -- () asks for the current state once the interface is listening
	-- server to client
	"Inventory",
	"MatchState",
	"Notice", -- (text: string, color hex: string?)
	"HitConfirmed", -- (damage: number)
	"AbilityUsed", -- (cooldown: number)
}

local Net: { [string]: RemoteEvent } = {}

if RunService:IsServer() then
	local folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		Net[name] = remote
	end
	folder.Parent = ReplicatedStorage
else
	local folder = ReplicatedStorage:WaitForChild("Remotes")
	for _, name in NAMES do
		Net[name] = folder:WaitForChild(name) :: RemoteEvent
	end
end

return Net
