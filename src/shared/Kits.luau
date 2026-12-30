--!strict
-- Kit data only. What each ability does lives in src/server/Abilities.luau, under the same id.
export type Kit = { Name: string, Ability: string, Description: string, Cooldown: number }

local Kits: { [string]: Kit } = {
	bulwark = {
		Name = "Bulwark",
		Ability = "Rampart",
		Description = "Raise a wool wall in front of you.",
		Cooldown = 18,
	},
	gust = {
		Name = "Gust",
		Ability = "Updraft",
		Description = "Launch yourself up and forward.",
		Cooldown = 14,
	},
	mender = {
		Name = "Mender",
		Ability = "Mend",
		Description = "Heal yourself and nearby teammates.",
		Cooldown = 20,
	},
}

return {
	ById = Kits,
	Order = { "bulwark", "gust", "mender" },
	Default = "bulwark",
}
