--!strict
-- Studio only, and only during the two-client test (see server/Features/TwoPlayerDriver): does what that
-- script asks and reports what this client can see.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local function round(v: Vector3): { number }
	return { math.round(v.X * 100) / 100, math.round(v.Y * 100) / 100, math.round(v.Z * 100) / 100 }
end

local function rootOf(player: Player?): BasePart?
	local character = player and player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function run(folder: Instance)
	local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
	local State = require(script.Parent.Parent.State)
	local player = Players.LocalPlayer
	local hits: { number } = {}
	local notices: { string } = {}
	Net.HitConfirmed.OnClientEvent:Connect(function(damage)
		table.insert(hits, damage)
	end)
	Net.Notice.OnClientEvent:Connect(function(text)
		table.insert(notices, text)
	end)

	local commands: { [string]: (...any) -> any } = {
		swing = function(aim: Vector3)
			Net.Swing:FireServer(aim, "sword")
			return true
		end,
		breakBlock = function(cell: Vector3)
			Net.Break:FireServer(cell)
			return true
		end,
		-- Own position every frame, to compare with the server's path and spot snapping.
		sample = function(seconds: number)
			local path = {}
			local started = os.clock()
			while os.clock() - started < seconds do
				local root = rootOf(player)
				if root then
					table.insert(path, round(root.Position))
				end
				RunService.PreRender:Wait()
			end
			return path
		end,
		report = function(otherId: number?)
			local root = rootOf(player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local other = rootOf(if otherId then Players:GetPlayerByUserId(otherId) else nil)
			local camera = workspace.CurrentCamera
			local problems = {}
			for _, entry in game:GetService("LogService"):GetLogHistory() do
				if
					entry.messageType == Enum.MessageType.MessageWarning
					or entry.messageType == Enum.MessageType.MessageError
				then
					if #problems < 8 then
						table.insert(problems, string.sub(entry.message, 1, 200))
					end
				end
			end
			return {
				pos = if root then round(root.Position) else nil,
				health = if humanoid then humanoid.Health else nil,
				cameraOnSelf = camera ~= nil and camera.CameraSubject == humanoid,
				seesOtherAt = if other then round(other.Position) else nil,
				hits = hits,
				notices = table.move(notices, math.max(1, #notices - 4), #notices, 1, {}),
				phase = if State.match then State.match.phase else nil,
				winner = if State.match then State.match.winner else nil,
				me = State.me(),
				silver = State.inventory.resources.silver,
				problems = problems,
			}
		end,
		leave = function()
			task.delay(0.3, function()
				(game:GetService("StudioTestService") :: any):LeaveTest()
			end)
			return true
		end,
	}

	local call = folder:WaitForChild("Call") :: RemoteFunction
	call.OnClientInvoke = function(command: string, ...: any)
		return commands[command](...)
	end
	(folder:WaitForChild("Ready") :: RemoteEvent):FireServer()
end

return {
	start = function()
		if not RunService:IsStudio() then
			return
		end
		task.spawn(function()
			-- The folder only exists during the test.
			local folder = ReplicatedStorage:WaitForChild("TwoPlayerDriver", 30)
			if folder then
				local ok, message = pcall(run, folder)
				if not ok then
					(folder:WaitForChild("Ready") :: RemoteEvent):FireServer(message)
				end
			end
		end)
	end,
}
