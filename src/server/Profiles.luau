--!strict
-- The one place that holds players' saved progress. Everything else reads it with `get` and changes it with
-- `update`, so saving and telling the client can't be forgotten.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Profile = require(Shared.Rules.Profile)
local Roster = require(script.Parent.Roster)
local SaveBackend = require(script.Parent.SaveBackend)
local Saves = require(script.Parent.Saves)
local Signals = require(script.Parent.Signals)

local Profiles = {}
local loaded: { [Player]: Profile.Data } = {}
local problems: { [Player]: string } = {} -- what to tell them about their save, until it loads
local present: { [number]: Player } = {}
local manager: any = nil

local BAD = "FCA5A5"
local GOOD = "86EFAC"
local TEXT: { [string]: string } = {
	locked = "Still fetching your saved progress from your last server...",
	failing = "Your progress can't be loaded yet. Nothing is saved until it is; still trying.",
	damaged = "Your saved progress can't be read, so it has been left untouched. Nothing is saved this visit.",
	newer = "Your progress comes from a newer version of the game. It is left untouched; rejoin to update.",
	lost = "Your progress was opened on another server. Changes made here are no longer saved.",
}

-- Made on first use, so a server with no players asks for nothing.
local function saves(): any
	if not manager then
		local backend = SaveBackend()
		local made = 0
		manager = Saves.new({
			update = backend.update,
			budget = backend.budget,
			now = function()
				return os.time()
			end,
			clock = os.clock,
			wait = function(seconds)
				task.wait(seconds)
			end,
			spawn = function(fn)
				task.spawn(fn)
			end,
			newId = function()
				made += 1
				return `{(game :: any).JobId}:{made}:{math.random(1, 1e9)}`
			end,
			profile = Profile,
			log = warn,
		})
	end
	return manager
end

local function tell(player: Player, reason: string)
	problems[player] = TEXT[reason]
	Net.Notice:FireClient(player, TEXT[reason], BAD)
end

-- nil until the player's save has loaded, and after they leave.
function Profiles.get(player: Player): Profile.Data?
	return loaded[player]
end

-- Runs `change` on the player's data, then sends it to them. Returns false, changing nothing, if it isn't
-- loaded. `change` must not yield; if it returns false it must have changed nothing, and nothing is sent.
function Profiles.update(player: Player, change: (data: Profile.Data) -> boolean?): boolean
	local data = loaded[player]
	if not data or change(data) == false then
		return false
	end
	saves().touch(player.UserId)
	Net.Profile:FireClient(player, data)
	Signals.ProfileChanged.fire(player, data)
	return true
end

-- Whether their changes can't be stored at the moment. They are kept, and storing them is tried again.
function Profiles.struggling(player: Player): boolean
	return loaded[player] ~= nil and saves().struggling(player.UserId)
end

-- Starts loading. `get` answers once the save has arrived, which may be at once or much later.
function Profiles.add(player: Player)
	local userId = player.UserId
	present[userId] = player
	local function here(): boolean
		return present[userId] == player
	end
	saves().open(userId, {
		loaded = function(data)
			if not here() then
				return
			end
			if problems[player] then
				problems[player] = nil
				Net.Notice:FireClient(player, "Your progress has loaded.", GOOD)
			end
			loaded[player] = data
			Net.Profile:FireClient(player, data)
			Signals.ProfileLoaded.fire(player, data)
		end,
		waiting = function(reason)
			if here() then
				tell(player, reason)
			end
		end,
		refused = function(reason)
			if here() then
				tell(player, reason)
			end
		end,
		lost = function()
			if here() then
				loaded[player] = nil
				tell(player, "lost")
			end
		end,
	})
end

function Profiles.remove(player: Player)
	loaded[player], problems[player] = nil, nil
	if present[player.UserId] == player then
		present[player.UserId] = nil
		saves().close(player.UserId)
	end
end

-- The client asks again once it is listening. Also starts the autosave and the save at shutdown.
function Profiles.listen()
	Net.Ready.OnServerEvent:Connect(function(player: Player)
		local data, problem, state = loaded[player], problems[player], Roster.get(player)
		if (data or problem) and state and Roster.tryUse(state, "profileReady", 1) then
			if data then
				Net.Profile:FireClient(player, data)
			else
				Net.Notice:FireClient(player, problem, BAD)
			end
		end
	end)

	local since = 0
	Signals.Step.on(function(dt: number)
		since += dt
		if since >= 1 and manager then
			since = 0
			manager.tick()
		end
	end)

	game:BindToClose(function()
		if manager then
			manager.shutdown(25) -- the server is cut off after 30
		end
	end)
end

return Profiles
