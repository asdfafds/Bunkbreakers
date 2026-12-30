--!strict
-- A bar over the block your tools are pointed at: what you're using, how much is left, or why you can't.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Breaking = require(Shared.Rules.Breaking)
local Shop = require(Shared.Rules.Shop)
local Controls = require(script.Parent.Parent.Controls)
local Interface = require(script.Parent.Parent.Interface)

local make = Interface.make

local BreakHud = {}

local function toolName(tool: string): string
	local item = Shop.ById[tool]
	return if item then item.Name else "Hands"
end

local function hint(aim: Controls.BreakAim): string?
	if aim.status == "tool" then
		local needed = Breaking.needs(aim.part.Name)
		return if needed then `Needs a {string.lower(toolName(needed))}` else "Can't break this"
	elseif aim.status == "own" then
		return "Your own bed"
	elseif aim.status == "far" then
		return "Too far"
	elseif aim.status == "covered" then
		return "Covered: break the block in front"
	end
	return nil
end

function BreakHud.start()
	local gui = make("BillboardGui", {
		Name = "BreakHud",
		Size = UDim2.fromOffset(220, 40),
		StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0),
		AlwaysOnTop = true,
		ResetOnSpawn = false,
		Enabled = false,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	local label = Interface.text(gui, {
		Name = "Label",
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 15,
		TextStrokeTransparency = 0.3,
	})
	local bar = make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(100, 9),
		BackgroundColor3 = Color3.fromHex("111827"),
		BorderSizePixel = 0,
	}, gui)
	local fill = make("Frame", { Name = "Fill", BorderSizePixel = 0 }, bar)

	RunService.RenderStepped:Connect(function()
		local aim = Controls.breakAim
		gui.Enabled = aim ~= nil
		if not aim then
			gui.Adornee = nil
			return
		end
		gui.Adornee = aim.part
		local problem = hint(aim)
		local hp = aim.part:GetAttribute("Hp") :: number?
		local max = aim.part:GetAttribute("MaxHp") :: number?
		bar.Visible = problem == nil and hp ~= nil and max ~= nil
		if problem then
			label.Text = problem
			label.TextColor3 = Color3.fromHex("FCA5A5")
		elseif hp and max then
			local share = math.clamp(hp / max, 0, 1)
			label.Text = `{toolName(aim.tool)}  {math.ceil(hp)}/{max}`
			label.TextColor3 = Color3.new(1, 1, 1)
			fill.Size = UDim2.fromScale(share, 1)
			fill.BackgroundColor3 = Color3.fromHex("EF4444"):Lerp(Color3.fromHex("22C55E"), share)
		end
	end)
end

return BreakHud
