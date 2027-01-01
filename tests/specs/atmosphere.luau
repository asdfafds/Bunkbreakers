-- Map looks and ambient motes: defaults, limits on bad values, night readability.
local process = require("@lune/process")
local Look = require("../../src/shared/Rules/Look")
local Catalog = require("../../src/shared/Maps/Catalog")

local function check(condition: any, label: string)
	if not condition then
		error(label, 2)
	end
end

-- No Look means the game as it has always looked
for _, none in { false, {}, "junk" } do
	local look = Look.resolve(if none then none else nil)
	check(look.ClockTime == 15.6 and look.Brightness == 2.4, "clock and brightness")
	check(look.Ambient == "5B6480" and look.OutdoorAmbient == "8C93B0", "ambient")
	check(look.Density == 0.3 and look.Haze == 1.4 and look.Air == "BFD7F5" and look.Decay == "F2B58A", "air")
	check(look.Stars == 3000 and look.Tint == "FFF7EC" and not look.Night, "rest")
end
check(Look.motesFor("Updraft") == nil, "Updraft unchanged")
check(Look.motesFor("Nowhere") == nil, "unknown map")

-- A hostile Look can't blind or hide anyone
local nan, inf = 0 / 0, math.huge
local bad = Look.resolve({
	ClockTime = nan,
	Brightness = -5,
	Ambient = "000000",
	OutdoorAmbient = "not a colour",
	FogColor = "#12345",
	Haze = 10,
	Density = 1,
	Stars = inf,
})
check(bad.ClockTime == 15.6, "NaN clock")
check(bad.Brightness == Look.Floors.day.Brightness, "brightness floor")
check(Look.luminance(bad.Ambient) >= Look.Floors.day.Ambient, "black ambient lifted")
check(bad.OutdoorAmbient == "8C93B0" and bad.Air == "BFD7F5", "bad colours ignored")
check(bad.Haze == Look.MaxHaze and bad.Density == Look.MaxDensity and bad.Stars == 5000, "capped")
check(Look.resolve({ ClockTime = inf }).ClockTime == 15.6, "infinite clock")
check(Look.resolve({ Brightness = nan }).Brightness == 2.4, "NaN brightness")
check(Look.resolve({ ClockTime = 26 }).ClockTime == 2, "clock wraps")

-- Night maps stay readable, keep their hue
local night = Look.resolve({ ClockTime = 0, Brightness = 0, Ambient = "101040", OutdoorAmbient = "000000" })
check(night.Night, "night")
check(night.Brightness >= Look.Floors.night.Brightness, "night brightness")
check(Look.luminance(night.Ambient) >= Look.Floors.night.Ambient, "night ambient")
check(Look.luminance(night.OutdoorAmbient) >= Look.Floors.night.Outdoor, "night outdoor")
check(tonumber(night.Ambient:sub(5, 6), 16) > tonumber(night.Ambient:sub(1, 2), 16), "still blue")
check(night.Exposure > 0 and Look.Default.Exposure == 0, "night exposure")
check(Look.resolve({ ClockTime = 0, Stars = 5000 }).CloudCover == 0, "space has no clouds")
check(night.CloudCover > 0 and Look.resolve({ Stars = 5000 }).CloudCover > 0, "other skies do")
check(night.SunRays == 0 and night.Air ~= Look.Default.Air, "night sky")
local tinted = Look.resolve({ FogColor = "#a0522d" })
check(tinted.Air == "A0522D" and tinted.Decay ~= Look.Default.Decay, "fog colour")

-- The clock goes the short way round
check(Look.clockBetween(22, 2, 0.5) == 0, "over midnight")
check(Look.clockBetween(2, 22, 0.5) == 0, "back over midnight")
check(Look.clockBetween(10, 14, 0.25) == 11, "plain")
check(Look.clockBetween(10, 14, 1) == 14, "arrives")

-- Motes are few, small and see-through, for maps that exist
local ids = {}
for _, map in Catalog do
	ids[map.Id] = true
	local look = Look.resolve(map.Look)
	check(look.Density <= Look.MaxDensity, map.Id)
end
local count = 0
for id, motes in Look.MotesById do
	count += 1
	check(ids[id], `{id} is a map`)
	check(motes.Rate <= 30 and motes.Size <= 0.5 and motes.Transparency >= 0.25, `{id} stays light`)
	check(motes.Rate * motes.Lifetime <= 250, `{id} particle count`)
	check(#motes.Drift == 3, id)
end
check(count == 8, "every map but Updraft")
check(Look.rateScale(false, 0) == 1 and Look.rateScale(false, 10) == 1, "full")
check(Look.rateScale(true, 0) == 0.5 and Look.rateScale(false, 1) == 0.5, "reduced")
check(Look.rateScale(true, 2) == 0.25, "lowest")
process.exit(0)
