--!strict
-- Every number worth tuning lives here. Distances are in studs unless the name says Cells.
return {
	Gravity = 196.2, -- studs per second squared; a map may scale it
	CellSize = 3,

	Match = {
		MinPlayers = 2,
		MinPlayersInStudio = 1, -- lets you test alone
		CountdownSeconds = 15,
		CountdownSecondsInStudio = 5,
		RespawnSeconds = 5,
		EndedSeconds = 10,
		GeneratorBoostAt = 6 * 60,
		BedsCollapseAt = 10 * 60,
		HardEndAt = 15 * 60,
	},

	-- Players vote for one of these in the lobby. There are always four teams.
	Modes = {
		{ Id = "solos", Name = "Solos", TeamSize = 1 },
		{ Id = "doubles", Name = "Doubles", TeamSize = 2 },
		{ Id = "trios", Name = "Trios", TeamSize = 3 },
		{ Id = "squads", Name = "Squads", TeamSize = 4 },
		{ Id = "quints", Name = "Quints", TeamSize = 5 },
	},
	DefaultMode = "doubles",

	-- The map vote closes, and the world is swapped, this long before a match starts.
	MapVote = { Choices = 3, LockSeconds = 6, LockSecondsInStudio = 3 },

	Combat = {
		SwordNames = { "Wood Sword", "Stone Sword", "Silver Sword", "Diamond Sword", "Red Diamond Sword" },
		SwordDamage = { 15, 20, 27, 36, 45 },
		HammerDamage = 22,
		HammerDiamondBonus = 0.5, -- extra against Diamond and Red Diamond armor
		DiamondArmorTier = 4, -- this tier and up count as diamond armor
		ArmorNames = { "Cloth", "Leather", "Silver", "Diamond", "Red Diamond" },
		ArmorReduction = { 0.05, 0.18, 0.3, 0.43, 0.55 },
		SwingCooldown = 0.4,
		Reach = 13,
		MinAimDot = 0.35, -- how directly you must face the target
		KnockbackForward = 35,
		KnockbackUp = 22,
		KnockbackHold = 0.13, -- seconds a hit's sideways push is held against the Humanoid's braking
		KnockbackRest = 0.8, -- a hit this soon after another is not held, so a combo can't launch
		SpawnProtection = 3,
		KillCreditSeconds = 10,
	},

	Build = {
		Reach = 21,
		PlaceCooldown = 0.08,
		BreakCooldown = 0.25,
		-- How far from the server position a lagging player may really be, when judging whether they could
		-- reach where they built. Studs, and seconds of their current speed.
		LagSlack = { Side = 4.5, Up = 7.5, Down = 6, Seconds = 0.25 },
	},

	-- Level is the protection level shown in the shop. TNT cannot break level 5.
	Blocks = {
		clay = { Name = "Clay", Level = 1, Hp = 20, TeamColored = true, Color = "FFFFFF", Material = "Fabric" },
		lumber = { Name = "Lumber", Level = 2, Hp = 60, TeamColored = false, Color = "A9743F", Material = "WoodPlanks" },
		brick = { Name = "Brick", Level = 3, Hp = 120, TeamColored = false, Color = "9F4A3A", Material = "Brick" },
		steel = {
			Name = "Steel",
			Level = 4,
			Hp = 220,
			TeamColored = false,
			Color = "8A95A5",
			Material = "DiamondPlate",
		},
		bedrock = { Name = "Bedrock", Level = 5, Hp = 500, TeamColored = false, Color = "2B2F3A", Material = "Slate" },
		bed = { Name = "Bed", Level = 1, Hp = 60, TeamColored = true, Color = "FFFFFF", Material = "Fabric" },
	},
	BlockOrder = { "clay", "lumber", "brick", "steel", "bedrock" },
	MaxStack = 128,

	-- Damage per hit. The best tool a player owns is used automatically.
	-- Bare hands manage the first three levels slowly; steel needs a pickaxe and bedrock a diamond pickaxe.
	Break = {
		HandPower = 5,
		HandMaxLevel = 3,
		BedPower = 12, -- any player, any tool
		Tools = {
			shovel = { Power = 20, Blocks = { "clay" } },
			axe = { Power = 20, Blocks = { "lumber" } },
			pickaxe = { Power = 30, Blocks = { "brick", "steel" } },
			diamondPickaxe = { Power = 50, Blocks = { "brick", "steel", "bedrock" } },
		},
	},

	Bows = {
		bow = { Damage = 20, Cooldown = 0.9, Speed = 170, Knockback = 20 },
		crossbow = { Damage = 32, Cooldown = 1.25, Speed = 230, Knockback = 28 },
		redBow = { Damage = 40, Cooldown = 1.2, Speed = 200, Knockback = 24 },
	},
	-- Radius is how close an arrow must pass to a body to hit it.
	Arrow = { Gravity = 50, Radius = 2, Lifetime = 4, KnockbackUp = 10, EyeHeight = 1.5, EarlyAllowance = 0.1 },
	Items = {
		apple = { Name = "Healing Apple", Heal = 30, Cooldown = 1.5 },
		tnt = {
			Name = "TNT",
			FuseSeconds = 3,
			RadiusCells = 3,
			BlockPower = 130,
			Damage = 40,
			Cooldown = 0.5,
			PlaceDistance = 6, -- how far ahead of the player it is set down
			Knockback = 70,
			Lift = 0.7, -- extra upward share of the push, so TNT jumps work
		},
		fireball = {
			Name = "Fireball",
			Speed = 90,
			Radius = 11,
			Damage = 10,
			Knockback = 75,
			Cooldown = 1,
			Lifetime = 3,
			Lift = 0.5,
			HitRadius = 2.5, -- how close it must pass to an enemy to burst
			ClayPower = 8,
			ClayRadius = 5,
		},
		speed = { Name = "Speed Potion", Multiplier = 1.3, Seconds = 20, Cooldown = 1 },
		pearl = { Name = "Teleport Pearl", Speed = 120, Gravity = 90, MaxSeconds = 5, Cooldown = 2 },
	},

	Resources = {
		silver = { Name = "Silver", Color = "D1D5DB" },
		diamond = { Name = "Diamond", Color = "67E8F9" },
		red = { Name = "Red Diamond", Color = "F87171" },
	},
	ResourceOrder = { "silver", "diamond", "red" },
	Generators = {
		silver = { Interval = 1, Cap = 48 },
		diamond = { Interval = 20, Cap = 4 },
		-- One in the middle. Every ShortenEvery seconds of match time the interval drops by ShortenBy.
		red = { Interval = 40, Cap = 3, ShortenBy = 3, ShortenEvery = 120, MinInterval = 10 },
	},
	GeneratorBoost = 1.5, -- silver and diamond only
	PickupRadius = 7,
	GiveRadius = 20, -- how close teammates must be to hand over red diamonds
	GiveCooldown = 0.5,

	Upgrades = {
		edge = { Name = "Sharp Edges", PerLevel = 0.1, Costs = { 4, 8 } },
		forge = { Name = "Better Forge", PerLevel = 0.5, Costs = { 3, 6 } },
		alarm = { Name = "Bed Alarm", PerLevel = 1, Costs = { 2 } },
	},
	Alarm = {
		Cooldown = 12, -- per enemy
		Margin = 2, -- cells around the island, to catch bridges arriving at it
		Headroom = 10, -- cells above the ground
		ShowSeconds = 4,
	},

	Ghosts = {
		Delay = 3,
		Speed = 32,
		PingSeconds = 3,
		PingCooldown = 15,
		PingRange = 60,
		SpookCooldown = 30,
		SpookRange = 25,
		ShimmerRange = 30, -- enemies this close to a ghost see a faint shimmer
		ShimmerInterval = 0.5, -- how often that is checked
		OrbSilver = 3,
		OrbCount = 6,
		OrbRespawnSeconds = 12,
		OrbRadius = 6, -- how close a ghost must get to collect one
	},

	Practice = {
		RespawnSeconds = 1.5,
		ClayStock = 64, -- topped back up all the time while bridging
		BotRespawnSeconds = 3,
		RebuildSeconds = 3, -- after you break the practice bed
		OpponentNoticeSeconds = 10, -- warning before practice ends because someone joined
	},

	-- Practice bots. They hit like a Wood Sword; level only changes how well they play.
	Bots = {
		Levels = {
			easy = { Reaction = 0.7, Accuracy = 0.45, SwingEvery = 1.1, Strafe = 0.2, WalkSpeed = 12 },
			normal = { Reaction = 0.4, Accuracy = 0.65, SwingEvery = 0.8, Strafe = 0.5, WalkSpeed = 14 },
			hard = { Reaction = 0.2, Accuracy = 0.85, SwingEvery = 0.5, Strafe = 0.8, WalkSpeed = 16 },
		},
		Sight = 70,
		NearRange = 4.5, -- closer than this and they step back
		FarRange = 8, -- farther than this and they close in
		GuardRange = 30, -- a defender reacts to enemies this close to home
		Leash = 24, -- and never chases farther than this from it
		ThinkEvery = 0.1,
		Stagger = 0.45, -- no steering for this long after a knockback
		RespawnSeconds = 4,
		Max = 16,
	},

	-- Stars for finishing real matches (never practice, and nothing if you leave). Kit prices are in Kits.
	Rewards = {
		Finish = 12,
		Win = 10,
		Kill = 2,
		Final = 3, -- on top of the kill
		Bed = 6,
		KillsPerVictim = 2, -- more kills of the same player are worth nothing
		MostKills = 8, -- per match, as are the next three
		MostFinals = 4,
		MostBeds = 2,
		MostStars = 45,
		MinSeconds = 90, -- playing less than this pays nothing
		FullSeconds = 360, -- playing less than this pays in proportion
		-- The finish and win stars are for taking part: being active in FairShare of the stretches you were alive
		-- in pays them in full, less pays in proportion.
		Stretch = 30, -- seconds
		FairShare = 0.5,
		MoveStuds = 10, -- this far sideways from where you last counted; jumping and shuffling don't get there
	},

	ShopReach = 16,
	VentSpeed = 112,
	VentCooldown = 1,

	-- A lobby that sends players to separate match servers. Read docs/SERVERS.md before turning it on.
	Servers = {
		Enabled = false,
		MinPlayers = 2, -- the fewest a match may start with, once SmallStartAfter has passed
		SmallStartAfter = 45, -- seconds to hold out for a full match
		RatingWindow = 100, -- ranked: how far apart ratings may be at first
		RatingWiden = 8, -- and how much further for every second waited
		ArriveSeconds = 60, -- how long a match server waits for its players
		PollSeconds = 3,
	},

	-- The lobby's "Private server" button. Turn it on once the game is public and private servers are allowed on the
	-- Creator Dashboard (docs/SERVERS.md): Roblox doesn't offer them on a game that isn't public.
	PrivateServers = {
		Button = false,
	},

	-- How the ranked rating moves (Rules/Rating).
	Ranked = {
		K = 32, -- the most a rating moves in one match
		NewK = 64, -- the same while new, so that newcomers find their level quickly
		NewMatches = 10, -- ranked matches before a player is no longer new
		Scale = 400, -- this far ahead in rating means expecting to place higher ten times in eleven
		MinSeconds = 60, -- a match over sooner than this never really started and changes nobody
		MinPlayers = 2, -- as does one that fewer than this turned up for
	},

	Teams = {
		{ Id = "Red", Color = "EF4444" },
		{ Id = "Blue", Color = "3B82F6" },
		{ Id = "Green", Color = "22C55E" },
		{ Id = "Yellow", Color = "EAB308" },
	},
}
