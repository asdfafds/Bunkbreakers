--!strict
-- Every sound in the game, by event name. To use a real sound, replace that event's Layers with one layer
-- pointing at it (Speed 1, Tone "plain"); nothing else needs to change.
-- For now these are the few sounds that ship inside Roblox, retuned and stacked.

export type Layer = {
	File: string, -- under rbxasset://sounds/
	Volume: number,
	Speed: number,
	Length: number, -- seconds before it is cut off
	Tone: string?, -- a SoundGroup in SoundFx: plain, deep, bright, hall, crunch or air
	At: number?, -- delay, for little tunes
	Start: number?, -- seconds into the file
	Jitter: number?, -- random change in speed, either way
}
export type Entry = {
	Priority: number, -- a higher one may cut off a lower one when every voice is busy
	Gap: number, -- shortest time between two plays
	Range: number?, -- studs; set for sounds that happen at a place in the world
	Layers: { Layer },
}

local TAP = "volume_slider.ogg" -- a short blip, used for notes
local THUD = "action_jump_land.mp3"
local BOOM = "impact_explosion_03.mp3"
local RUSTLE = "action_get_up.mp3"
local STEPS = "action_footsteps_plastic.mp3"
local WIND = "action_falling.ogg"
local SPLASH = "impact_water.mp3"
local JUMP = "action_jump.mp3"

local function layer(file: string, volume: number, speed: number, length: number, tone: string?, at: number?): Layer
	return { File = file, Volume = volume, Speed = speed, Length = length, Tone = tone, At = at, Jitter = 0 }
end

local function varied(file: string, volume: number, speed: number, length: number, tone: string?, at: number?): Layer
	local result = layer(file, volume, speed, length, tone, at)
	result.Jitter = speed * 0.08
	return result
end

local function tune(speeds: { number }, spacing: number, volume: number, tone: string): { Layer }
	local layers = {}
	for i, speed in speeds do
		table.insert(layers, layer(TAP, volume, speed, spacing + 0.25, tone, (i - 1) * spacing))
	end
	return layers
end

local function world(priority: number, gap: number, range: number, layers: { Layer }): Entry
	return { Priority = priority, Gap = gap, Range = range, Layers = layers }
end

local function screen(priority: number, gap: number, layers: { Layer }): Entry
	return { Priority = priority, Gap = gap, Layers = layers }
end

local Book: { [string]: Entry } = {
	PlaceClay = world(1, 0.05, 70, { varied(THUD, 0.35, 1.7, 0.25, "deep") }),
	PlaceLumber = world(1, 0.05, 70, { varied(STEPS, 0.6, 0.75, 0.16, "deep"), varied(THUD, 0.2, 1.3, 0.2) }),
	PlaceBrick = world(1, 0.05, 70, { varied(THUD, 0.5, 0.95, 0.3, "crunch") }),
	PlaceSteel = world(1, 0.05, 80, { varied(TAP, 0.45, 0.55, 0.3, "hall"), varied(THUD, 0.3, 1.1, 0.25) }),
	PlaceBedrock = world(1, 0.05, 80, { varied(THUD, 0.7, 0.6, 0.5, "deep") }),

	BreakClay = world(2, 0.05, 80, { varied(SPLASH, 0.18, 2.6, 0.2, "deep"), varied(THUD, 0.4, 1.25, 0.25) }),
	BreakLumber = world(2, 0.05, 90, { varied(RUSTLE, 0.7, 2.1, 0.25, "crunch"), varied(THUD, 0.5, 1.0, 0.3) }),
	BreakBrick = world(2, 0.05, 90, { varied(BOOM, 0.22, 2.8, 0.3, "crunch"), varied(THUD, 0.5, 0.8, 0.3) }),
	BreakSteel = world(2, 0.05, 100, {
		varied(TAP, 0.6, 0.42, 0.45, "hall"),
		varied(TAP, 0.45, 0.66, 0.35, "crunch", 0.04),
		varied(THUD, 0.4, 0.8, 0.3),
	}),
	BreakBedrock = world(2, 0.05, 110, { varied(BOOM, 0.35, 1.6, 0.8, "deep"), varied(THUD, 0.8, 0.5, 0.6) }),

	Hit = screen(5, 0.08, { varied(THUD, 0.6, 2.1, 0.18, "crunch"), layer(TAP, 0.3, 1.9, 0.12, "bright") }),
	Struck = screen(6, 0.12, { varied(THUD, 0.8, 0.75, 0.3, "crunch"), varied(SPLASH, 0.15, 3, 0.12, "deep") }),
	Kill = screen(8, 0.2, {
		layer(THUD, 0.6, 0.65, 0.35, "deep"),
		layer(TAP, 0.6, 1.5, 0.2, "hall"),
		layer(TAP, 0.6, 2.25, 0.4, "hall", 0.09),
	}),

	-- Your own bed, then somebody else's.
	BedLost = screen(10, 1, {
		layer(BOOM, 0.9, 0.55, 2.4, "hall"),
		layer(TAP, 0.8, 0.5, 0.6, "crunch", 0.1),
		layer(TAP, 0.8, 0.375, 0.9, "crunch", 0.45),
		layer(THUD, 0.8, 0.45, 0.8, "deep", 0.8),
	}),
	BedBroken = screen(7, 0.5, { layer(BOOM, 0.25, 1.5, 0.9, "deep"), layer(TAP, 0.35, 0.75, 0.4, "hall", 0.1) }),
	BedCollapse = screen(10, 2, {
		layer(BOOM, 0.8, 0.4, 3, "hall"),
		layer(WIND, 0.5, 0.5, 2.5, "deep"),
		layer(TAP, 0.6, 0.45, 0.8, "hall", 0.3),
		layer(TAP, 0.6, 0.45, 0.8, "hall", 1),
	}),

	PickupSilver = screen(1, 0.4, { layer(TAP, 0.16, 2.6, 0.1, "bright") }),
	PickupDiamond = screen(3, 0.25, { layer(TAP, 0.35, 2.0, 0.2, "hall"), layer(TAP, 0.3, 2.67, 0.3, "hall", 0.07) }),
	PickupRed = screen(4, 0.25, tune({ 1.33, 1.68, 2.0, 2.67 }, 0.06, 0.4, "hall")),
	Buy = screen(5, 0.08, { layer(TAP, 0.4, 1.33, 0.2), layer(TAP, 0.4, 2.0, 0.3, "bright", 0.08) }),
	BuyRefused = screen(5, 0.2, { layer(TAP, 0.5, 0.63, 0.15, "crunch"), layer(TAP, 0.5, 0.53, 0.25, "crunch", 0.12) }),

	Countdown = screen(6, 0.5, { layer(TAP, 0.45, 1.0, 0.2) }),
	CountdownLast = screen(6, 0.5, { layer(TAP, 0.55, 1.5, 0.25, "bright") }),
	MatchStart = screen(9, 1, tune({ 1.0, 1.26, 1.5, 2.0 }, 0.09, 0.55, "hall")),
	Win = screen(10, 2, tune({ 1.0, 1.26, 1.5, 2.0, 1.5, 2.0, 2.52 }, 0.14, 0.6, "hall")),
	Loss = screen(10, 2, tune({ 1.0, 0.84, 0.67, 0.5 }, 0.26, 0.6, "hall")),

	Alarm = screen(10, 2, {
		layer(TAP, 1, 1.6, 0.2, "bright"),
		layer(TAP, 1, 1.2, 0.2, "bright", 0.22),
		layer(TAP, 1, 1.6, 0.3, "bright", 0.44),
	}),
	-- Someone is hitting a bed.
	BedHit = world(4, 0.15, 90, { varied(THUD, 0.8, 0.9, 0.3, "crunch"), varied(TAP, 0.45, 0.8, 0.2, "hall") }),

	Eat = world(2, 0.3, 50, { varied(STEPS, 0.7, 2.2, 0.3, "crunch"), layer(TAP, 0.25, 2.4, 0.2, "hall", 0.2) }),
	Potion = screen(4, 0.3, tune({ 1.0, 1.5, 2.25 }, 0.07, 0.35, "bright")),
	Shot = world(2, 0.05, 90, { varied(JUMP, 0.5, 2.4, 0.2, "air"), varied(TAP, 0.2, 0.7, 0.1) }),
	ArrowStick = world(1, 0.05, 60, { varied(THUD, 0.35, 2.6, 0.12, "crunch") }),
	Fireball = world(3, 0.1, 100, { varied(WIND, 0.8, 2.6, 0.6, "crunch") }),
	Fuse = world(3, 0.1, 80, { varied(TAP, 0.5, 1.8, 0.12, "crunch"), layer(TAP, 0.5, 1.8, 0.12, "crunch", 0.3) }),
	PearlThrow = world(3, 0.1, 80, { varied(RUSTLE, 0.6, 2.8, 0.25, "air") }),
	PearlArrive = world(3, 0.1, 80, { layer(TAP, 0.6, 0.8, 0.25, "hall"), layer(TAP, 0.6, 1.6, 0.4, "hall", 0.08) }),
	Orb = screen(3, 0.1, { layer(TAP, 0.3, 2.4, 0.2, "hall"), layer(TAP, 0.3, 3.2, 0.3, "hall", 0.06) }),
	Pinged = screen(4, 0.5, { layer(TAP, 0.45, 1.8, 0.2, "hall"), layer(TAP, 0.35, 1.8, 0.4, "hall", 0.18) }),
	Respawn = screen(6, 1, tune({ 1.5, 2.0 }, 0.08, 0.4, "hall")),

	Ability = screen(5, 0.3, { layer(RUSTLE, 0.6, 1.9, 0.35, "air"), layer(WIND, 0.3, 2.4, 0.3, "air") }),
	Catwalk = world(3, 0.2, 90, {
		layer(STEPS, 0.7, 0.9, 0.2, "crunch"),
		layer(THUD, 0.5, 1.4, 0.2, "deep", 0.08),
		layer(TAP, 0.4, 0.9, 0.2, "hall", 0.16),
	}),
	BraceUp = world(3, 0.2, 80, { layer(TAP, 0.6, 0.7, 0.3, "hall"), layer(TAP, 0.4, 1.05, 0.4, "hall", 0.05) }),
	BraceBlock = world(5, 0.1, 90, { layer(TAP, 0.9, 0.5, 0.35, "crunch"), layer(THUD, 0.6, 1.8, 0.2) }),
	BraceBreak = world(5, 0.1, 90, { layer(BOOM, 0.3, 2.4, 0.4, "crunch"), layer(TAP, 0.7, 0.4, 0.5, "deep") }),
	PennantUp = world(3, 0.3, 100, tune({ 1.0, 1.0, 1.5 }, 0.12, 0.5, "plain")),
	PennantPay = world(1, 0.3, 40, { layer(TAP, 0.2, 3.0, 0.12, "bright") }),
	PennantHit = world(3, 0.1, 80, { varied(STEPS, 0.8, 0.6, 0.2, "crunch") }),
	PennantCut = world(
		4,
		0.3,
		100,
		{ layer(RUSTLE, 0.8, 0.8, 0.5, "crunch"), layer(TAP, 0.6, 0.5, 0.5, "deep", 0.15) }
	),

	Vent = world(3, 0.3, 90, { varied(WIND, 0.9, 1.8, 0.8, "air"), varied(JUMP, 0.6, 0.6, 0.4) }),

	-- Kit abilities, one sound each.
	KitRampart = world(3, 0.2, 90, { varied(THUD, 0.8, 0.7, 0.4, "crunch"), layer(THUD, 0.6, 0.9, 0.3, "deep", 0.1) }),
	KitGust = world(4, 0.2, 100, { varied(WIND, 1, 3.2, 0.7, "air"), layer(JUMP, 0.5, 1.4, 0.3, "air") }),
	KitMend = world(4, 0.3, 80, tune({ 1.0, 1.25, 1.5 }, 0.12, 0.5, "hall")),
	KitFlare = world(6, 0.3, 300, { layer(WIND, 0.7, 3.5, 0.5, "bright"), layer(BOOM, 0.4, 2.2, 0.6, "bright", 0.5) }),
	KitSpotted = screen(8, 0.5, tune({ 2.0, 1.5, 2.0 }, 0.14, 0.55, "crunch")),
	KitThorns = world(3, 0.2, 70, { varied(RUSTLE, 0.8, 1.4, 0.35, "crunch") }),
	KitThornsHit = world(4, 0.3, 80, { varied(RUSTLE, 0.9, 2.6, 0.25, "crunch"), layer(TAP, 0.4, 0.7, 0.2, "crunch") }),
	KitThornsBroken = world(3, 0.2, 70, { varied(RUSTLE, 0.9, 1.8, 0.3, "deep"), varied(THUD, 0.4, 1.6, 0.2) }),
}

return Book
