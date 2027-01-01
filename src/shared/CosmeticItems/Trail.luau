--!strict
-- Cosmetics for the trail slot: what follows you as you run. Plain data; the look itself is made in client/Features/Trail.
-- Looks only: nothing here may change damage, speed, size of anything that can be hit, or what others can see of you.
-- Keep them small, short-lived, low and away from the team colours.

-- A flat streak behind the feet. Sides: one streak for each, that many studs right of the middle.
export type Ribbon = { Colors: { string }, Width: number, Sides: { number }, Seconds: number }
-- Little specks dropped at the feet.
export type Specks = {
	Colors: { string },
	Soft: boolean, -- a soft puff instead of a glint
	Rate: number, -- per second while running
	Size: number,
	Seconds: number,
	Rise: number, -- studs per second; under 0 they sink
}

return {
	{
		Id = "trail_chalk",
		Name = "Chalk Dust",
		Description = "Little white puffs off your heels.",
		Price = 60,
		Color = "E2E8F0",
		Specks = { Colors = { "F8FAFC", "CBD5E1" }, Soft = true, Rate = 10, Size = 0.9, Seconds = 0.5, Rise = 0.8 },
	},
	{
		Id = "trail_ribbon",
		Name = "Lilac Ribbon",
		Description = "A thin purple ribbon at your ankles.",
		Price = 90,
		Color = "C4B5FD",
		Ribbon = { Colors = { "DDD6FE", "A78BFA" }, Width = 0.7, Sides = { 0 }, Seconds = 0.45 },
	},
	{
		Id = "trail_petals",
		Name = "Blossom Drift",
		Description = "Pink petals settle where you ran.",
		Price = 120,
		Color = "F9A8D4",
		Specks = { Colors = { "FBCFE8", "F472B6" }, Soft = false, Rate = 14, Size = 0.5, Seconds = 0.7, Rise = -0.6 },
	},
	{
		Id = "trail_tracks",
		Name = "Twin Rails",
		Description = "Two silver lines, one for each foot.",
		Price = 160,
		Color = "94A3B8",
		Ribbon = { Colors = { "F1F5F9", "94A3B8" }, Width = 0.25, Sides = { -0.55, 0.55 }, Seconds = 0.6 },
	},
	{
		Id = "trail_tide",
		Name = "Sea Foam",
		Description = "A pale teal wake with soft foam.",
		Price = 200,
		Color = "99F6E4",
		Ribbon = { Colors = { "CCFBF1", "5EEAD4" }, Width = 0.5, Sides = { 0 }, Seconds = 0.4 },
		Specks = { Colors = { "F0FDFA", "99F6E4" }, Soft = true, Rate = 8, Size = 0.7, Seconds = 0.5, Rise = 0.3 },
	},
	{
		Id = "trail_twilight",
		Name = "Twilight Wake",
		Description = "Dusk colours and a few small stars.",
		Price = 240,
		Color = "818CF8",
		Ribbon = { Colors = { "F5D0FE", "818CF8", "475569" }, Width = 0.9, Sides = { 0 }, Seconds = 0.55 },
		Specks = { Colors = { "FFFFFF", "E9D5FF" }, Soft = false, Rate = 7, Size = 0.35, Seconds = 0.6, Rise = 0.5 },
	},
}
