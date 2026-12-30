--!strict
-- Every number worth tuning lives here. Distances are in studs unless the name says Cells.
return {
	CellSize = 3,

	Match = {
		TeamSize = 2,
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

	Combat = {
		SwordDamage = { 18, 25, 32, 42 },
		ArmorReduction = { 0.15, 0.28, 0.4 }, -- tier 0 is no armor
		SwingCooldown = 0.4,
		Reach = 13,
		MinAimDot = 0.35, -- how directly you must face the target
		KnockbackForward = 35,
		KnockbackUp = 22,
		SpawnProtection = 3,
		KillCreditSeconds = 10,
	},

	Build = {
		Reach = 21,
		PlaceCooldown = 0.08,
		BreakCooldown = 0.25,
		PickPower = { 10, 20, 34, 50 },
	},

	Blocks = {
		wool = { Name = "Wool", Hp = 20, TeamColored = true, Color = "FFFFFF", Material = "Fabric" },
		planks = { Name = "Planks", Hp = 60, TeamColored = false, Color = "A9743F", Material = "WoodPlanks" },
		slate = { Name = "Slate", Hp = 160, TeamColored = false, Color = "4B5563", Material = "Slate" },
		bed = { Name = "Bed", Hp = 60, TeamColored = true, Color = "FFFFFF", Material = "Fabric" },
	},
	BlockOrder = { "wool", "planks", "slate" },
	MaxStack = 128,

	Generators = {
		iron = { Interval = 1, Cap = 48 },
		diamond = { Interval = 20, Cap = 4 },
		emerald = { Interval = 35, Cap = 3 },
	},
	GeneratorBoost = 1.5,
	PickupRadius = 7,

	Upgrades = {
		edge = { Name = "Sharp Edges", PerLevel = 0.1, Costs = { 4, 8 } },
		forge = { Name = "Better Forge", PerLevel = 0.5, Costs = { 3, 6 } },
	},

	ShopReach = 16,
	VentSpeed = 112,
	VentCooldown = 1,

	Teams = {
		{ Id = "Red", Color = "EF4444" },
		{ Id = "Blue", Color = "3B82F6" },
		{ Id = "Green", Color = "22C55E" },
		{ Id = "Yellow", Color = "EAB308" },
	},
}
