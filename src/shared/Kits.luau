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
}

return {
	ById = Kits,
	Order = { "bulwark", "gust", "mender" },
	Default = "bulwark",
}
