--!strict
-- Price is in stars, earned by playing; 0 is free for everyone.
-- Kit data only. What each ability does lives in src/server/Abilities.luau, under the same id.
export type Kit = { Name: string, Ability: string, Description: string, Cooldown: number, Price: number }

local Kits: { [string]: Kit } = {
	bulwark = {
		Name = "Bulwark",
		Ability = "Rampart",
		Description = "Raise a clay wall in front of you.",
		Cooldown = 18,
		Price = 0,
	},
	gust = {
		Name = "Gust",
		Ability = "Updraft",
		Description = "Launch yourself up and forward.",
		Cooldown = 14,
		Price = 0,
	},
	mender = {
		Name = "Mender",
		Ability = "Mend",
		Description = "Heal yourself and nearby teammates.",
		Cooldown = 20,
		Price = 0,
	},
	lookout = {
		Name = "Lookout",
		Ability = "Signal Flare",
		Description = "Show nearby enemies to your team. They are warned.",
		Cooldown = 24,
		Price = 100,
	},
	bramble = {
		Name = "Bramble",
		Ability = "Thorn Patch",
		Description = "Lay thorns that slow enemies. Two at most.",
		Cooldown = 12,
		Price = 160,
	},
}

return {
	ById = Kits,
	Order = { "bulwark", "gust", "mender", "lookout", "bramble" },
	Default = "bulwark",
}
