--!strict
-- The lobby's "Private server" button. Roblox's own window does the rest: it shows the price and makes the server.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Interface = require(script.Parent.Parent.Interface)

return {
	start = function()
		local opener = Interface.button(nil, {
			Name = "PrivateServerButton",
			Text = "Private server",
			TextSize = 16,
			Size = UDim2.fromOffset(128, 40),
			Visible = false,
		}, function()
			local ok, problem = pcall(function()
				MarketplaceService:PromptVIPServerPurchase(Players.LocalPlayer)
			end)
			if not ok then
				warn(`Could not offer a private server: {problem}`)
			end
		end)
		opener.Parent = Interface.screen
		Interface.onLayout(function(placed)
			local at = placed.rects.private
			opener.Visible = Interface.inLobby() and at ~= nil
			if at then
				opener.Position = UDim2.fromOffset(at.x, at.y)
			end
		end)
		workspace:GetAttributeChangedSignal("PrivateServers"):Connect(Interface.refresh)
	end,
}
