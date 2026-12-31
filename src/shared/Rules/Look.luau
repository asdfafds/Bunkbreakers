--!strict
-- What a map's optional Look comes out as, and the ambient particles each map has. Plain numbers and hex
-- strings, so it can be tested without Roblox. Limits are here so that no map can hide or darken players.
local Look = {}

export type Settings = {
	ClockTime: number,
	Brightness: number,
	Ambient: string,
	OutdoorAmbient: string,
	SunColor: string,
	Haze: number,
	Density: number,
	Glare: number,
	Air: string,
	Decay: string,
	Stars: number,
	Tint: string,
	BloomThreshold: number,
	Exposure: number,
	SunRays: number,
	CloudCover: number,
	CloudColor: string,
	Night: boolean,
}

export type Motes = {
	Texture: "sparkle" | "smoke",
	Color: string,
	Size: number, -- studs
	Transparency: number,
	Rate: number, -- per second at full quality
	Lifetime: number,
	Speed: number,
	Rise: boolean, -- thrown upwards rather than down
	Spread: number, -- degrees
	Drift: { number }, -- acceleration
	Glow: number, -- LightEmission
}

-- The game's own look: a clear late afternoon high above the clouds.
local DAY: Settings = {
	ClockTime = 15.6,
	Brightness = 2.4,
	Ambient = "5B6480",
	OutdoorAmbient = "8C93B0",
	SunColor = "FFE2B8",
	Haze = 1.4,
	Density = 0.3,
	Glare = 0.2,
	Air = "BFD7F5",
	Decay = "F2B58A",
	Stars = 3000,
	Tint = "FFF7EC",
	BloomThreshold = 1.6,
	Exposure = 0,
	SunRays = 0.05,
	CloudCover = 0.55,
	CloudColor = "FFF4E8",
	Night = false,
}
Look.Default = DAY

Look.MaxDensity = 0.4
Look.MaxHaze = 2.5
-- How bright (0 to 1) the fill light has to be, so that people and beds stand out.
Look.Floors = {
	day = { Ambient = 0.3, Outdoor = 0.4, Brightness = 1.5 },
	night = { Ambient = 0.5, Outdoor = 0.6, Brightness = 2.2 },
}

local function channels(hex: string): (number, number, number)
	local value = tonumber(hex, 16) :: number
	return value // 65536, (value // 256) % 256, value % 256
end

local function toHex(r: number, g: number, b: number): string
	return string.format("%02X%02X%02X", math.floor(r + 0.5), math.floor(g + 0.5), math.floor(b + 0.5))
end

function Look.mix(a: string, b: string, t: number): string
	local ar, ag, ab = channels(a)
	local br, bg, bb = channels(b)
	return toHex(ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t)
end

function Look.luminance(hex: string): number
	local r, g, b = channels(hex)
	return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
end

-- The same hue, whitened just enough to reach the floor.
local function lifted(hex: string, floor: number): string
	local now = Look.luminance(hex)
	if now >= floor then
		return hex
	end
	return Look.mix(hex, "FFFFFF", math.min(1, (floor - now) / (1 - now) + 0.005))
end

local function number(value: any, fallback: number, low: number, high: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(value, low, high)
end

local function color(value: any, fallback: string): string
	if type(value) == "string" then
		local hex = string.match(value, "^#?(%x%x%x%x%x%x)$")
		if hex then
			return string.upper(hex)
		end
	end
	return fallback
end

function Look.isNight(clock: number): boolean
	return clock < 6 or clock >= 18.5
end

function Look.resolve(look: any): Settings
	local given: any = if type(look) == "table" then look else {}
	local result = table.clone(DAY)
	local clock = given.ClockTime
	if type(clock) == "number" and clock == clock and math.abs(clock) < math.huge then
		result.ClockTime = clock % 24
	end
	local night = Look.isNight(result.ClockTime)
	local floors = if night then Look.Floors.night else Look.Floors.day
	result.Night = night
	result.Brightness = number(given.Brightness, DAY.Brightness, floors.Brightness, 3.5)
	result.Ambient = lifted(color(given.Ambient, DAY.Ambient), floors.Ambient)
	result.OutdoorAmbient = lifted(color(given.OutdoorAmbient, DAY.OutdoorAmbient), floors.Outdoor)
	result.Haze = number(given.Haze, DAY.Haze, 0, Look.MaxHaze)
	result.Density = number(given.Density, DAY.Density, 0, Look.MaxDensity)
	result.Stars = math.floor(number(given.Stars, DAY.Stars, 0, 5000))
	result.Air = color(given.FogColor, DAY.Air)
	if result.Air ~= DAY.Air then
		result.Decay = Look.mix(result.Air, "000000", 0.3)
		result.CloudColor = Look.mix(result.Air, "FFFFFF", if night then 0.1 else 0.5)
	end
	if night then
		result.SunColor = "9DB4E8" -- moonlight
		result.Tint = "F2F5FF"
		result.Glare = 0
		result.SunRays = 0
		result.BloomThreshold = 1.4
		result.Exposure = 0.4
		-- A night crowded with stars is open space: no clouds.
		if result.Stars >= 4000 then
			result.CloudCover = 0
		end
		if result.Air == DAY.Air then
			result.Air = "3B4670"
			result.Decay = "1E2547"
			result.CloudColor = "4A547A"
		end
	end
	return result
end

-- A time of day part of the way from one to another, going round the clock the short way.
function Look.clockBetween(from: number, to: number, alpha: number): number
	return (from + ((to - from + 12) % 24 - 12) * alpha) % 24
end

local function motes(given: { [string]: any }): Motes
	local result: any = {
		Texture = "sparkle",
		Color = "FFFFFF",
		Size = 0.25,
		Transparency = 0.4,
		Rate = 16,
		Lifetime = 8,
		Speed = 1,
		Rise = false,
		Spread = 30,
		Drift = { 0, 0, 0 },
		Glow = 0.3,
	}
	for name, value in given do
		result[name] = value
	end
	return result
end

local MOTES: { [string]: Motes } = {
	-- Updraft has none: it looks as it always has.
	Skyline = motes({ -- city haze
		Texture = "smoke",
		Color = "C7CBD6",
		Size = 0.5,
		Transparency = 0.82,
		Rate = 8,
		Speed = 0.5,
		Spread = 180,
		Drift = { 0.15, 0, 0 },
		Glow = 0,
	}),
	Orbit = motes({ -- drifting stars
		Color = "DCE7FF",
		Size = 0.18,
		Transparency = 0.3,
		Rate = 14,
		Lifetime = 9,
		Speed = 0.3,
		Spread = 180,
		Glow = 1,
	}),
	Frostpeak = motes({ -- snow
		Color = "F8FBFF",
		Size = 0.22,
		Transparency = 0.3,
		Rate = 30,
		Speed = 3.5,
		Spread = 18,
		Drift = { 0.4, -0.3, 0.2 },
	}),
	Emberforge = motes({ -- embers
		Color = "FF9A3C",
		Size = 0.2,
		Transparency = 0.25,
		Rate = 16,
		Lifetime = 6,
		Speed = 2.5,
		Rise = true,
		Spread = 35,
		Drift = { 0.3, 0.4, 0 },
		Glow = 1,
	}),
	Lagoon = motes({ -- salt glints
		Color = "C8FBFF",
		Size = 0.16,
		Transparency = 0.45,
		Rate = 10,
		Lifetime = 6,
		Speed = 0.6,
		Rise = true,
		Spread = 60,
		Glow = 0.8,
	}),
	Canopy = motes({ -- spores
		Color = "BEF264",
		Size = 0.22,
		Transparency = 0.35,
		Rate = 14,
		Speed = 0.8,
		Rise = true,
		Spread = 90,
		Drift = { 0.2, 0, 0.2 },
		Glow = 0.8,
	}),
	Sweetspire = motes({ -- sugar
		Color = "FBCFE8",
		Size = 0.2,
		Transparency = 0.35,
		Rate = 12,
		Speed = 1.2,
		Spread = 40,
		Glow = 0.5,
	}),
	Dunes = motes({ -- blown sand
		Color = "E9CD94",
		Size = 0.16,
		Transparency = 0.45,
		Rate = 30,
		Lifetime = 6,
		Speed = 1,
		Spread = 60,
		Drift = { 2.5, 0.1, 0.8 },
		Glow = 0,
	}),
}
Look.MotesById = MOTES

function Look.motesFor(mapId: string): Motes?
	return MOTES[mapId]
end

-- Share of the full rate on this device. Quality is the player's saved graphics level, 0 meaning automatic.
function Look.rateScale(phone: boolean, quality: number): number
	local scale = if phone then 0.5 else 1
	if quality >= 1 and quality <= 3 then
		scale *= 0.5
	end
	return scale
end

return Look
