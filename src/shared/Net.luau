--!strict
-- The full list of messages between client and server. The server creates them; clients wait for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- client to server
	"Swing", -- (aim: Vector3, weapon: "sword" | "hammer")
	"Place", -- (cell: Vector3, block: string)
	"Break", -- (cell: Vector3)
	"Buy", -- (itemId: string)
	"UseAbility", -- (aim: Vector3)
	"SelectKit", -- (kitId: string)
	"Equip", -- (slotId: string) what the player is holding, for show
	"Shoot", -- (bowId: string, aim: Vector3 unit)
	"UseItem", -- (itemId: string, aim: Vector3 unit)
	"GiveRed", -- (toUserId: number, count: number)
	"VoteMode", -- (modeId: string)
	"VoteMap", -- (choice: string) a map id on offer, or "random"
	"SetPractice", -- (kind: string) which practice activity to run
	"PickBedColor", -- (colorId: string)
	"GhostMove", -- (direction: Vector3)
	"GhostPing", -- (targetId: number)
	"GhostSpook", -- (targetId: number)
	"UnlockKit", -- (kitId: string)
	"BuyCosmetic", -- (cosmeticId: string)
	"WearCosmetic", -- (slot: string, cosmeticId: string) "" takes it off
	"Queue", -- (kind: string) "casual", "ranked" or "leave"
	"Ready", -- () asks for the current state once the interface is listening
	"LobbyPractice", -- (aim: Vector3) use the dummies or bridging strip while queued
	-- server to client
	"Inventory",
	"MatchState",
	"Notice", -- (text: string, color hex: string?)
	"HitConfirmed", -- (damage: number)
	"AbilityUsed", -- (cooldown: number)
	"Effect", -- (name: string, data: any) one-off sights and sounds; see client/Effects.luau
	"Votes", -- ({ [modeId]: number }, chosen: string)
	"MapVotes", -- (state: any) the maps on offer, the tally, your vote and the locked map
	"BedColor", -- (state: any) your pick, and what your team's bed is using
	"Practice", -- (state: any)
	"GhostState", -- (state: any) ghost info for the ghost themself
	"Profile", -- (data: Profile.Data) your saved progress
	"MatchSummary", -- (summary: any) what you did and earned, once a match ends
	"QueueState", -- (state: any) where you are in the queue for a match server
	"Alarm", -- (state: any) your island's alarm went off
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
