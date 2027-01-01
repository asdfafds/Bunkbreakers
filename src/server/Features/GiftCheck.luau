--!nocheck
-- TEMPORARY: real gifting with three Studio clients. Not committed.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local function run(service)
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local Grid = require(Shared.Grid)
	local Map = require(Shared.Maps.Active).Map
	local Roster = require(script.Parent.Parent.Roster)
	local Round = require(script.Parent.Parent.Round)
	local results = { log = {} }
	local done = false
	local function finish()
		if not done then
			done = true
			local problems = {}
			for _, e in game:GetService("LogService"):GetLogHistory() do
				if e.messageType == Enum.MessageType.MessageWarning or e.messageType == Enum.MessageType.MessageError then
					if #problems < 8 then
						table.insert(problems, string.sub(e.message, 1, 200))
					end
				end
			end
			results.problems = problems
			service:EndTest(results)
		end
	end
	local function log(t)
		table.insert(results.log, t)
	end
	task.delay(130, function()
		log("time limit")
		finish()
	end)
	local folder = Instance.new("Folder")
	folder.Name = "GiftCheck"
	local call = Instance.new("RemoteFunction")
	call.Name = "Call"
	call.Parent = folder
	local ready = Instance.new("RemoteEvent")
	ready.Name = "Ready"
	ready.Parent = folder
	local list = {}
	ready.OnServerEvent:Connect(function(p)
		table.insert(list, p)
		log(p.Name .. " ready")
	end)
	folder.Parent = ReplicatedStorage
	-- Put the first two ready players on one team.
	require(Shared.Rules.Match).assignTeams = function(ids)
		local out = {}
		for i, id in ids do
			out[id] = if list[3] and id == list[3].UserId then "Blue" else "Red"
		end
		return out
	end
	local from = os.clock()
	while (#list < 3 or Round.phase() ~= "Playing") and os.clock() - from < 90 do
		task.wait(0.2)
	end
	if #list < 3 then
		log("clients missing " .. #list)
		return finish()
	end
	task.wait(1.5)
	local a, b, c = list[1], list[2], list[3]
	results.teams = { Round.teamOf(a), Round.teamOf(b), Round.teamOf(c) }
	local function invoke(p, cmd, ...)
		local ok, v = pcall(call.InvokeClient, call, p, cmd, ...)
		return if ok then v else "ERR " .. tostring(v)
	end
	local function red(p)
		return Roster.get(p).inventory.resources.red
	end
	local function set(p, n)
		Roster.get(p).inventory.resources.red = n
		Roster.sendInventory(p)
	end
	local function reds()
		return `{red(a)}/{red(b)}/{red(c)}`
	end
	local base
	for _, info in Map.Bases do
		if info.team == "Red" then
			base = info
		end
	end
	local home = Grid.standing(base.spawn)
	local function place(p, offset)
		p.Character:PivotTo(CFrame.new(home + offset))
	end
	local function near()
		place(a, Vector3.zero)
		place(b, Vector3.new(5, 0, 0))
		place(c, Vector3.new(0, 0, 5))
	end
	near()
	set(a, 9)
	set(b, 0)
	set(c, 0)
	task.wait(1)
	local function step(name, ...)
		local value = invoke(a, ...)
		task.wait(0.7)
		log(`{name}: reds={reds()} {value}`)
	end
	step("panel", "panel")
	step("click give 1", "click", "One", 1)
	step("five quick clicks give 1", "click", "One", 5)
	step("click give all", "click", "All", 1)
	step("panel with none", "panel")
	set(a, 5)
	task.wait(0.5)
	step("key G", "key", Enum.KeyCode.G, false)
	step("Shift+G", "key", Enum.KeyCode.G, true)
	set(a, 5)
	task.wait(0.5)
	step("DPadUp", "key", Enum.KeyCode.DPadUp, false)
	step("DPadDown", "key", Enum.KeyCode.DPadDown, false)
	set(a, 5)
	task.wait(0.5)
	for _, bad in { 0, -1, 1.5, 0 / 0, math.huge, 6, "1", true } do
		invoke(a, "fire", b.UserId, bad)
		task.wait(0.55)
		if red(a) ~= 5 then
			log(`BAD AMOUNT ACCEPTED {bad} {reds()}`)
		end
	end
	invoke(a, "fire", c.UserId, 1)
	task.wait(0.6)
	invoke(a, "fire", a.UserId, 1)
	task.wait(0.6)
	log(`after bad amounts, enemy and self: reds={reds()}`)
	place(b, Vector3.new(40, 0, 0))
	task.wait(0.8)
	step("teammate far: panel", "panel")
	invoke(a, "fire", b.UserId, 1)
	task.wait(0.6)
	log(`far fire: reds={reds()}`)
	near()
	task.wait(0.8)
	step("near again", "panel")
	log("receiver notices: " .. tostring(invoke(b, "notices")))
	log("giver notices: " .. tostring(invoke(a, "notices")))
	b.Character.Humanoid.Health = 0
	task.wait(1)
	step("teammate dead: panel", "panel")
	finish()
end

return {
	start = function()
		if not RunService:IsStudio() then
			return
		end
		local service = game:GetService("StudioTestService")
		local ok, args = pcall(service.GetTestArgs, service)
		if ok and type(args) == "table" and args.giftCheck then
			require(script.Parent.Parent.Round).waitForPlayers(3)
			task.spawn(run, service)
		end
	end,
}
