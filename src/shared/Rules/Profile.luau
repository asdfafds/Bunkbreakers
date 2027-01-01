--!strict
-- What is remembered about a player between sessions. Plain data, safe to store.
export type Data = {
	version: number,
	stars: number, -- earned by playing, spent on kits and cosmetics; never sold
	kits: { [string]: boolean }, -- unlocked kits; free ones are not listed
	kit: string?, -- last one chosen
	cosmetics: { [string]: boolean }, -- owned
	wearing: { [string]: string }, -- cosmetic slot -> cosmetic id
	rating: number,
	ranked: number, -- ranked matches played
	stats: { [string]: number }, -- matches, wins, kills, finals, beds
}

local Profile = { Version = 1, StartRating = 1000 }

function Profile.new(): Data
	return {
		version = Profile.Version,
		stars = 0,
		kits = {},
		kit = nil,
		cosmetics = {},
		wearing = {},
		rating = Profile.StartRating,
		ranked = 0,
		stats = { matches = 0, wins = 0, kills = 0, finals = 0, beds = 0 },
	}
end

return Profile
