-- Victory celebrations: who gets one, and that every item on sale has a look.
local fs = require("@lune/fs")
local H = require("../harness")
local check = H.check
local Victory = H.load(H.shared.Rules.Victory)
local items = H.load(H.shared.CosmeticItems.Victory)

local members = {
	["1"] = { team = "Red", status = "alive" },
	["2"] = { team = "Red", status = "out" },
	["3"] = { team = "Red", status = "respawning" },
	["4"] = { team = "Blue", status = "alive" },
}
local found = Victory.celebrants({ phase = "Ended", winner = "Red", members = members })
check(found["1"] == "Red", "a standing winner celebrates")
check(not found["2"] and not found["3"] and not found["4"], "nobody else does")
check(next(Victory.celebrants({ phase = "Ended", members = members })) == nil, "no winner, no celebration")
for _, phase in { "Waiting", "Countdown", "Playing" } do
	check(next(Victory.celebrants({ phase = phase, winner = "Red", members = members })) == nil, phase)
end
check(next(Victory.celebrants(nil)) == nil, "no match")

local source = fs.readFile("src/client/Features/Victory.luau")
check(#items == 5, "five celebrations")
for _, item in items do
	check(source:find(`builders.{item.Id} =`, 1, true), `{item.Id} has a look`)
	check(item.Price >= 100 and item.Price <= 300, `{item.Id} price`)
end

-- The real client module, run on stand-ins: every look builds, moves, stays within 20 studs across and is removed.
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local world = roblox.Instance.new("Folder")
local frame, matchState, clock = nil, nil, 0
local root = { Position = Vector3.new(100, 50, -40) }
local humanoid = { Health = 100 }
local character = {
	FindFirstChild = function()
		return root
	end,
	FindFirstChildOfClass = function()
		return humanoid
	end,
}
local worn = "victory_ring"
local player = { Name = "One", UserId = 1, Parent = true, Character = character }
local services = {
	Players = {
		GetPlayers = function()
			return { player }
		end,
		PlayerRemoving = { Connect = function() end },
	},
	ReplicatedStorage = {
		WaitForChild = function()
			return {
				Config = "Config",
				Cosmetics = "Cosmetics",
				Net = "Net",
				Rules = { Victory = "Rules" },
			}
		end,
	},
	RunService = {
		RenderStepped = {
			Connect = function(_, fn)
				frame = fn
				return {
					Disconnect = function()
						frame = nil
					end,
				}
			end,
		},
	},
}
local modules = {
	Config = H.Config,
	Rules = Victory,
	Cosmetics = {
		worn = function()
			return { Id = worn }
		end,
	},
	Net = {
		MatchState = {
			OnClientEvent = {
				Connect = function(_, fn)
					matchState = fn
				end,
			},
		},
	},
}
local random = {
	NextNumber = function(_, low: number?, high: number?)
		return if low and high then low + math.random() * (high - low) else math.random()
	end,
	NextInteger = function(_, low: number, high: number)
		return math.random(low, high)
	end,
}
local feature = luau.load(source, {
	environment = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		require = function(name)
			return modules[name]
		end,
		workspace = world,
		Instance = roblox.Instance,
		Vector3 = Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Random = {
			new = function()
				return random
			end,
		},
		os = {
			clock = function()
				return clock
			end,
		},
	},
})()
feature.start()

local ended = { phase = "Ended", winner = "Red", members = { ["1"] = { team = "Red", status = "alive" } } }
for _, item in items do
	worn = item.Id
	matchState(ended)
	for tick = 1, 600 do
		clock += 1 / 20
		frame()
		if tick % 7 == 0 then
			local folders = world:GetChildren()
			check(#folders == 1, `{item.Id}: one effect`)
			check(#folders[1]:GetChildren() <= 60, `{item.Id}: cheap`)
			for _, child in folders[1]:GetChildren() do
				local offset = child.CFrame.Position - root.Position
				local reach = math.sqrt(offset.X ^ 2 + offset.Z ^ 2)
				check(reach <= 10.01, `{item.Id}: within 20 studs across`)
				check(child.Anchored and not child.CanCollide and not child.CanTouch, `{item.Id}: harmless`)
			end
		end
	end
end
matchState({ phase = "Waiting", members = {} })
check(#world:GetChildren() == 0 and frame == nil, "gone when the world resets")
matchState(ended)
frame()
humanoid.Health = 0
frame()
check(#world:GetChildren() == 0, "gone when the winner dies")
print("victory passed")
