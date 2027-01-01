--!strict
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local ActiveMap = require(ReplicatedStorage.Shared.Maps.Active)
local startFeatures = require(ReplicatedStorage.Shared.Features)
local Controls = require(script.Parent.Controls)
local Effects = require(script.Parent.Effects)
local Interface = require(script.Parent.Interface)
local State = require(script.Parent.State)

local function useMap()
	local id = workspace:GetAttribute("Map")
	if type(id) == "string" then
		ActiveMap.use(id)
	end
end
useMap()
workspace:GetAttributeChangedSignal("Map"):Connect(useMap)

StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
-- The HUD has its own health bar.
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)

Net.Inventory.OnClientEvent:Connect(function(inventory, kit)
	State.inventory = inventory
	State.kit = kit
	Controls.keepSelectionValid()
	Interface.refresh()
end)
Net.MatchState.OnClientEvent:Connect(function(match)
	if match.phase == "Playing" and (not State.match or State.match.phase ~= "Playing") then
		State.abilityReadyAt = 0
		Controls.selectId("sword") -- not whatever was in hand last match
	end
	State.match = match
	Interface.refresh()
end)
Net.Profile.OnClientEvent:Connect(function(profile)
	State.profile = profile
	Interface.refresh()
end)
Net.Notice.OnClientEvent:Connect(Interface.notice)
Net.HitConfirmed.OnClientEvent:Connect(Interface.showHit)
Net.AbilityUsed.OnClientEvent:Connect(function(cooldown)
	State.abilityReadyAt = os.clock() + cooldown
end)

Net.Effect.OnClientEvent:Connect(Effects.play)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ShopPrompt" then
		Interface.setShopOpen(not State.shopOpen)
	end
end)
Controls.changed.Event:Connect(Interface.refresh)
RunService.Heartbeat:Connect(Interface.refreshAbility)

Interface.start()
Controls.start()
startFeatures(script.Parent:WaitForChild("Features"))
Net.Ready:FireServer()
