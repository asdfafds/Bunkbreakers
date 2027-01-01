--!strict
-- How your copy of each ghost looks. The server moves them and its updates arrive unevenly, so they are
-- glided between updates. Enemies don't see them at all: they only get the shimmer (see GhostPowers).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local CATCH_UP = 14 -- per second; higher is closer to the server but shows more of its unevenness
local SNAP = 30 -- studs; further than this is a jump, not flight

type Glide = { shown: CFrame, target: CFrame }

local me = Players.LocalPlayer
local myTeam: string? = nil -- only while a match is running and we are in it
local folder: Instance? = nil
local queued = false
local glides: { [Model]: Glide } = {}

local function setHidden(model: Instance, hidden: boolean)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = if hidden then 1 else 0
		elseif item:IsA("BillboardGui") or item:IsA("ParticleEmitter") or item:IsA("PointLight") then
			(item :: any).Enabled = not hidden
		end
	end
end

local function refresh()
	queued = false
	if folder then
		for _, model in folder:GetChildren() do
			setHidden(model, myTeam ~= nil and model:GetAttribute("Team") ~= myTeam)
		end
	end
end

-- A ghost arrives as many instances at once; one pass covers them all.
local function queue()
	if not queued then
		queued = true
		task.defer(refresh)
	end
end

local function glide(dt: number)
	if not folder then
		return
	end
	local alpha = 1 - math.exp(-CATCH_UP * dt)
	for model, state in glides do
		local root = model.PrimaryPart
		if model.Parent ~= folder or not root then
			glides[model] = nil
			continue
		end
		-- Anywhere but where we left it means the server has moved it.
		if (root.Position - state.shown.Position).Magnitude > 0.001 then
			state.target = root.CFrame
		end
		local far = (state.target.Position - state.shown.Position).Magnitude > SNAP
		local nextFrame = if far then state.target else state.shown:Lerp(state.target, alpha)
		if nextFrame ~= root.CFrame then
			model:PivotTo(nextFrame)
		end
		state.shown = root.CFrame
	end
end

local function track()
	for _, model in (folder :: Instance):GetChildren() do
		if model:IsA("Model") and model.PrimaryPart and not glides[model] then
			local at = (model.PrimaryPart :: BasePart).CFrame
			glides[model] = { shown = at, target = at }
		end
	end
	queue()
end

local GhostSight = {}

function GhostSight.start()
	Net.MatchState.OnClientEvent:Connect(function(match)
		local mine = if match.phase == "Playing" then match.members[tostring(me.UserId)] else nil
		local team: string? = if mine then mine.team else nil
		if team ~= myTeam then
			myTeam = team
			queue()
		end
	end)
	task.spawn(function()
		local found = workspace:WaitForChild("Ghosts")
		folder = found
		found.DescendantAdded:Connect(track)
		track()
		-- Before the camera, so that it follows where the ghost is drawn this frame.
		RunService:BindToRenderStep("GhostGlide", Enum.RenderPriority.Camera.Value - 2, glide)
	end)
end

return GhostSight
