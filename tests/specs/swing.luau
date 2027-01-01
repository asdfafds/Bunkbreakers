-- The arm swing: a player's shoulder is posed through Transform inside the simulation step and given
-- back afterwards, and a bot's welds are put back as they were.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local CFrame = roblox.CFrame

local function check(ok: any, message: string)
	if not ok then
		error(message, 2)
	end
end

local clock = 0
local hooks: { () -> () } = {}
local function signal()
	return {
		Connect = function(_, callback)
			table.insert(hooks, callback)
		end,
	}
end
local RunService = {
	PreSimulation = signal(),
	BindToSimulation = function(_, callback)
		table.insert(hooks, callback)
	end,
	BindToRenderStep = function() end,
}
local player = { CharacterAdded = { Connect = function() end } }
local services = {
	Players = { LocalPlayer = player },
	ReplicatedStorage = {},
	RunService = RunService,
	TweenService = {},
	SoundService = { FindFirstChild = function() end },
}
local shared = {}
function shared:WaitForChild()
	return shared
end
services.ReplicatedStorage = shared

local function fake(class: string, name: string, children: { any }?)
	local object = { ClassName = class, Name = name, Parent = true :: any, children = children or {} }
	function object:FindFirstChild(wanted)
		for _, child in self.children do
			if child.Name == wanted then
				return child
			end
		end
		return nil
	end
	function object:FindFirstChildOfClass(wanted)
		for _, child in self.children do
			if child.ClassName == wanted then
				return child
			end
		end
		return nil
	end
	function object:GetChildren()
		return self.children
	end
	function object:IsA(wanted)
		return self.ClassName == wanted
	end
	return object
end

local modules = {
	Net = {},
	Controls = { handlers = {} },
	Effects = { on = function() end },
	Interface = {},
	State = {},
}
local env = setmetatable({
	game = {
		GetService = function(_, name)
			return services[name]
		end,
	},
	script = {
		Parent = { Parent = { Controls = "Controls", Effects = "Effects", Interface = "Interface", State = "State" } },
	},
	require = function(module)
		return if type(module) == "string" then modules[module] else modules.Net
	end,
	os = {
		clock = function()
			return clock
		end,
	},
	task = { delay = function() end },
	CFrame = CFrame,
	Color3 = roblox.Color3,
	UDim2 = roblox.UDim2,
	Enum = { RenderPriority = { Last = { Value = 2000 } } },
	Instance = {
		new = function()
			return { Play = function() end, Destroy = function() end }
		end,
	},
}, { __index = getfenv() })
local Swing = luau.load(fs.readFile("src/client/Features/Swing.luau"), { environment = env })()
services.ReplicatedStorage = shared
modules.Interface.screen = {}
Swing.start()
check(#hooks == 2, "posed in the simulation step and before it")

local function run(seconds: number)
	clock += seconds
	for _, hook in hooks do
		hook()
	end
end
local function pitch(cframe): number
	local up = cframe.UpVector
	return math.deg(math.atan2(up.Z, up.Y))
end

for _, class in { "AnimationConstraint", "Motor6D" } do
	local joint = fake(class, "RightShoulder")
	joint.Transform = CFrame.identity
	local character = fake("Model", "Someone", {
		fake("Part", "HumanoidRootPart"),
		fake("Part", "RightUpperArm", { joint }),
	})
	Swing.play(character)
	local low, high = math.huge, -math.huge
	for _ = 1, 30 do
		run(0.01)
		low, high = math.min(low, pitch(joint.Transform)), math.max(high, pitch(joint.Transform))
	end
	check(high - low > 100, `{class} sweeps {low} to {high}`)
	run(0.1)
	check(joint.Transform == CFrame.identity, `{class} given back`)
end

local rest = CFrame.new(1.45, 0, 0)
local weld = fake("Weld", "Weld")
weld.C0 = rest
local bot = fake("Model", "Bot", { fake("Part", "HumanoidRootPart"), fake("Part", "Arm", { weld }) })
Swing.play(bot)
run(0.07)
check(weld.C0 ~= rest, "the bot's arm is raised")
Swing.play(bot)
run(0.4)
check(weld.C0 == rest, "the bot's arm is back at rest")

print("swing test passed")
process.exit(0)
