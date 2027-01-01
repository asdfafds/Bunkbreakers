--!nocheck
-- TEMPORARY: the client half of the gifting check. Not committed.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local function run(folder)
	local Net = require(ReplicatedStorage.Shared.Net)
	local player = Players.LocalPlayer
	local notices = {}
	Net.Notice.OnClientEvent:Connect(function(t)
		table.insert(notices, t)
	end)
	local input
	local function virtual()
		input = input or UserInputService:CreateVirtualInput()
		return input
	end
	local function panel()
		return player.PlayerGui.BedWarsPlus.GiveRed
	end
	local commands = {
		panel = function()
			local p = panel()
			local out = `visible={p.Visible}`
			for _, c in p:GetChildren() do
				if c:IsA("TextLabel") or c:IsA("TextButton") then
					out ..= ` [{c.Text:gsub("\n", " / ")} fits={c.TextFits}]`
				end
			end
			local lowest = math.huge
			for _, d in player.PlayerGui.BedWarsPlus:GetDescendants() do
				if d:IsA("TextButton") and d.Parent:FindFirstChildOfClass("UIGridLayout") and d.Visible and d.Parent ~= p then
					lowest = math.min(lowest, d.AbsolutePosition.Y)
				end
			end
			return out .. ` panelBottom={p.AbsolutePosition.Y + p.AbsoluteSize.Y} hotbarTop={lowest} view={workspace.CurrentCamera.ViewportSize}`
		end,
		click = function(name, times)
			local button = panel()[name]
			if not panel().Visible then
				return "panel hidden"
			end
			local inset = GuiService:GetGuiInset()
			local at = button.AbsolutePosition + button.AbsoluteSize / 2 + inset
			for _ = 1, times do
				virtual():SendMouseButton(at, Enum.UserInputType.MouseButton1, true)
				task.wait()
				virtual():SendMouseButton(at, Enum.UserInputType.MouseButton1, false)
				task.wait()
			end
			return "clicked"
		end,
		key = function(code, shift)
			if shift then
				virtual():SendKey(true, Enum.KeyCode.LeftShift)
				task.wait()
			end
			virtual():SendKey(true, code)
			task.wait()
			virtual():SendKey(false, code)
			if shift then
				virtual():SendKey(false, Enum.KeyCode.LeftShift)
			end
			return "pressed"
		end,
		fire = function(id, count)
			Net.GiveRed:FireServer(id, count)
			return true
		end,
		notices = function()
			return table.concat(notices, " ; ")
		end,
	}
	folder:WaitForChild("Call").OnClientInvoke = function(cmd, ...)
		local ok, v = pcall(commands[cmd], ...)
		return if ok then v else "ERR " .. tostring(v)
	end
	folder:WaitForChild("Ready"):FireServer()
end

return {
	start = function()
		if not RunService:IsStudio() then
			return
		end
		task.spawn(function()
			local folder = ReplicatedStorage:WaitForChild("GiftCheck", 30)
			if folder then
				run(folder)
			end
		end)
	end,
}
