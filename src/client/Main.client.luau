--!strict
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Controls = require(script.Parent.Controls)
local Interface = require(script.Parent.Interface)
local State = require(script.Parent.State)

StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

Net.Inventory.OnClientEvent:Connect(function(inventory, kit)
	State.inventory = inventory
	State.kit = kit
	Interface.refresh()
end)
Net.MatchState.OnClientEvent:Connect(function(match)
	if match.phase == "Playing" and (not State.match or State.match.phase ~= "Playing") then
		State.abilityReadyAt = 0
	end
	State.match = match
	Interface.refresh()
end)
Net.Notice.OnClientEvent:Connect(Interface.notice)
Net.HitConfirmed.OnClientEvent:Connect(Interface.showHit)
Net.AbilityUsed.OnClientEvent:Connect(function(cooldown)
	State.abilityReadyAt = os.clock() + cooldown
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ShopPrompt" then
		Interface.setShopOpen(not State.shopOpen)
	end
end)
Controls.changed.Event:Connect(Interface.refresh)
RunService.Heartbeat:Connect(Interface.refreshAbility)

Interface.start()
Controls.start()
Net.Ready:FireServer()
