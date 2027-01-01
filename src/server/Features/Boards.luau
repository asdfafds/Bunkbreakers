--!strict
-- The two leaderboards in the waiting lobby: top rating and most wins. Real ordered data stores in a published
-- game; in Studio, memory with a few made-up players marked as samples. See server/Leaderboards.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Leaderboards = require(script.Parent.Parent.Leaderboards)
local Profiles = require(script.Parent.Parent.Profiles)
local Signals = require(script.Parent.Parent.Signals)

local STORES: { [string]: string } = { ranked = "TopRating", wins = "TopWins" }
local TITLES: { [string]: string } = { ranked = "TOP RANKED", wins = "MOST WINS" }
local SUBTITLES: { [string]: string } = {
	ranked = `Rating, after {Leaderboards.RankedMatches} ranked matches`,
	wins = "Matches won",
}
local SAMPLES = { "Alder", "Bix", "Cobalt", "Dune", "Ember", "Fennel", "Gale", "Harbor" }

-- Just past the -Z wall, which everyone faces when they arrive, and above it so nothing is hidden.
local WIDTH, HEIGHT, DEPTH = 18, 22, 0.6
local CENTRES: { [string]: Vector3 } = {
	ranked = Vector3.new(-9.5, 136.8, -23),
	wins = Vector3.new(9.5, 136.8, -23),
}
local PIXELS = 30 -- per stud
local HEADER = 76
local ROW = (HEIGHT * PIXELS - HEADER - 8) // Leaderboards.Size

local WOOD, SLATE = Color3.fromHex("A9743F"), Color3.fromHex("1F2937")
local WHITE, GREY, GOLD = Color3.fromHex("F9FAFB"), Color3.fromHex("9CA3AF"), Color3.fromHex("FBBF24")

type Line = { place: TextLabel, name: TextLabel, score: TextLabel }

local lines: { [string]: { Line } } = {}
local manager: any = nil

type Store = {
	write: (board: string, userId: number, score: number) -> (),
	read: (board: string, count: number) -> { Leaderboards.Entry },
	names: (userIds: { number }) -> { [number]: string },
	budget: (kind: "read" | "write") -> number,
}

local function memory(samples: boolean): Store
	local values: { [string]: { [number]: number } } = { ranked = {}, wins = {} }
	if samples then
		for i in SAMPLES do
			values.ranked[-i] = 1510 - 55 * i
			values.wins[-i] = 90 - 10 * i
		end
	end
	return {
		write = function(board, userId, score)
			values[board][userId] = score
		end,
		read = function(board, count)
			local list = {}
			for userId, score in values[board] do
				table.insert(list, { userId = userId, score = score })
			end
			table.sort(list, function(a: Leaderboards.Entry, b: Leaderboards.Entry)
				return a.score > b.score
			end)
			while #list > count do
				table.remove(list)
			end
			return list
		end,
		names = function(userIds)
			local found = {}
			for _, userId in userIds do
				if SAMPLES[-userId] then
					found[userId] = `{SAMPLES[-userId]} (sample)`
				end
			end
			return found
		end,
		budget = function()
			return math.huge
		end,
	}
end

local function dataStores(): Store
	local service: any = game:GetService("DataStoreService")
	local users: any = game:GetService("UserService")
	local stores: { [string]: any } = {}
	-- Made inside the caller's pcall, so a failure is only a missed read or write.
	local function store(board: string): any
		stores[board] = stores[board] or service:GetOrderedDataStore(STORES[board])
		return stores[board]
	end
	return {
		write = function(board, userId, score)
			-- The key is the UserId, so erasure requests can find it.
			store(board):SetAsync(tostring(userId), score)
		end,
		read = function(board, count)
			local list = {}
			for _, item in store(board):GetSortedAsync(false, count):GetCurrentPage() do
				local userId = tonumber(item.key)
				if userId then
					table.insert(list, { userId = userId, score = item.value })
				end
			end
			return list
		end,
		names = function(userIds)
			local found = {}
			for _, info in users:GetUserInfosByUserIdsAsync(userIds) do
				found[info.Id] = info.DisplayName
			end
			return found
		end,
		budget = function(kind)
			local ok, budget = pcall(function()
				return service:GetRequestBudgetForRequestType(
					if kind == "read"
						then Enum.DataStoreRequestType.GetSortedAsync
						else Enum.DataStoreRequestType.SetIncrementSortedAsync
				)
			end)
			return if ok then budget else 1
		end,
	}
end

local function chooseStore(): Store
	local studio = RunService:IsStudio()
	-- GameId is 0 in a place that was never published.
	local gameId = (game :: any).GameId
	if studio or not gameId or gameId == 0 then
		return memory(studio)
	end
	local ok, store = pcall(dataStores)
	return if ok then store else memory(false)
end

local function text(parent: Instance, x: number, y: number, width: number, height: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(width, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = math.floor(height * 0.85)
	label.TextColor3 = color
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = ""
	label.Parent = parent
	return label
end

local function slab(parent: Instance, size: Vector3, position: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

local function build(board: string, parent: Instance)
	local centre = CENTRES[board]
	local face = slab(parent, Vector3.new(WIDTH, HEIGHT, DEPTH), centre, SLATE, Enum.Material.SmoothPlastic)
	face.Name = `{board}Board`
	for _, side in { -1, 1 } do
		local cap = centre + Vector3.new(0, side * (HEIGHT + 0.5) / 2, 0)
		slab(parent, Vector3.new(WIDTH + 0.4, 0.5, 1), cap, WOOD, Enum.Material.Wood)
		local bottom = 114
		local top = centre.Y + HEIGHT / 2
		local post = Vector3.new(centre.X + side * (WIDTH / 2 - 0.4), (top + bottom) / 2, centre.Z - 0.65)
		slab(parent, Vector3.new(0.6, top - bottom, 0.6), post, WOOD, Enum.Material.Wood)
	end

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- +Z, towards the players
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS
	gui.LightInfluence = 0
	gui.Parent = face
	local width = WIDTH * PIXELS
	text(gui, 0, 6, width, 44, GOLD).Text = TITLES[board]
	text(gui, 0, 50, width, 22, GREY).Text = SUBTITLES[board]
	local list: { Line } = {}
	for i = 1, Leaderboards.Size do
		local y = HEADER + (i - 1) * ROW
		local color = if i <= 3 then GOLD else WHITE
		local line = {
			place = text(gui, 12, y, 46, ROW - 1, GREY),
			name = text(gui, 72, y, width - 190, ROW - 1, color),
			score = text(gui, width - 112, y, 98, ROW - 1, color),
		}
		line.name.TextXAlignment = Enum.TextXAlignment.Left
		line.place.TextXAlignment = Enum.TextXAlignment.Right
		line.score.TextXAlignment = Enum.TextXAlignment.Right
		list[i] = line
	end
	lines[board] = list
end

local function draw(board: string)
	local list, rows = lines[board], manager.rows(board)
	if not list then
		return
	end
	for i, line in list do
		local row = rows[i]
		line.place.Text = if row then `{i}.` else ""
		line.name.Text = if row then row.name else ""
		line.score.Text = if row then tostring(row.score) else ""
	end
	if not rows[1] then
		list[1].name.Text = "Nobody yet"
	end
end

local Boards = {}

function Boards.start()
	local store = chooseStore()
	manager = Leaderboards.new({
		write = store.write,
		read = store.read,
		names = store.names,
		budget = store.budget,
		clock = os.clock,
		spawn = function(fn)
			task.spawn(fn)
		end,
		changed = draw,
		log = warn,
	})

	local function see(player: Player, data: any)
		manager.see(player.UserId, data, player.DisplayName)
	end
	Signals.ProfileLoaded.on(see)
	Signals.ProfileChanged.on(see)
	Signals.PlayerRemoving.on(function(player: Player)
		local userId = player.UserId
		-- After everything else that happens on leaving, which may still change the save.
		task.defer(function()
			if not Profiles.get(player) then
				manager.leave(userId)
			end
		end)
	end)

	local since = 0
	Signals.Step.on(function(dt: number)
		since += dt
		if since >= 1 then
			since = 0
			manager.tick(#Players:GetPlayers() > 0)
		end
	end)

	game:BindToClose(function()
		manager.shutdown()
		local untilTime = os.clock() + 10
		while manager.waiting() and os.clock() < untilTime do
			task.wait(0.1)
		end
	end)

	task.spawn(function()
		local lobby = workspace:WaitForChild("Map"):WaitForChild("Lobby")
		local model = Instance.new("Model")
		model.Name = "Leaderboards"
		for _, board in Leaderboards.Boards do
			build(board, model)
		end
		model.Parent = lobby
		for _, board in Leaderboards.Boards do
			draw(board)
		end
	end)
end

return Boards
