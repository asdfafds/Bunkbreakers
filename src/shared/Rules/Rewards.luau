--!strict
-- What a match is worth in stars, and who may use which kit. No Roblox objects, so it can be tested.
local Config = require("../Config")
local Kits = require("../Kits")
local Profile = require("./Profile")

local R = Config.Rewards

-- What one player has done in one match.
export type Tally = {
	kills: number,
	finals: number,
	beds: number,
	paidKills: number, -- kills that count towards stars
	victims: { [number]: number },
	stretches: { [number]: boolean }, -- the stretches spent alive, true where they did something
}

export type Line = { text: string, stars: number }

local Rewards = {}

function Rewards.tally(): Tally
	return { kills = 0, finals = 0, beds = 0, paidKills = 0, victims = {}, stretches = {} }
end

function Rewards.kill(tally: Tally, victim: number, final: boolean)
	local times = (tally.victims[victim] or 0) + 1
	tally.victims[victim] = times
	tally.kills += 1
	if times <= R.KillsPerVictim then
		tally.paidKills += 1
	end
	if final then
		tally.finals += 1
	end
end

-- Notes that the player was alive `elapsed` seconds into the match, and whether they did something then.
function Rewards.seen(tally: Tally, elapsed: number, active: boolean)
	local stretch = math.floor(elapsed / R.Stretch)
	tally.stretches[stretch] = active or tally.stretches[stretch] == true
end

-- How much of the finish and win stars this player gets, from 0 to 1. With nothing seen, all of them.
function Rewards.tookPart(tally: Tally): number
	local seen, active = 0, 0
	for _, did in tally.stretches do
		seen += 1
		active += if did then 1 else 0
	end
	return if seen == 0 then 1 else math.min(1, active / seen / R.FairShare)
end

-- The stars earned and how they add up. `seconds` is how long this player was in the fight.
function Rewards.earned(tally: Tally, seconds: number, won: boolean, part: number?): (number, { Line })
	if not (seconds >= R.MinSeconds) then
		return 0, { { text = "Too short to earn stars", stars = 0 } }
	end
	local lines: { Line } = {}
	local total = 0
	local function add(text: string, stars: number)
		if stars ~= 0 then
			table.insert(lines, { text = text, stars = stars })
			total += stars
		end
	end
	add("Match played", R.Finish)
	add("Victory", if won then R.Win else 0)
	add("Held back: mostly standing still", math.floor(total * (part or 1)) - total)
	add(`Kills x{tally.kills}`, math.min(tally.paidKills, R.MostKills) * R.Kill)
	add(`Final kills x{tally.finals}`, math.min(tally.finals, R.MostFinals) * R.Final)
	add(`Beds broken x{tally.beds}`, math.min(tally.beds, R.MostBeds) * R.Bed)
	add("Match limit", math.min(0, R.MostStars - total))
	local share = math.min(1, seconds / R.FullSeconds)
	add("Short time played", math.floor(total * share) - total)
	return total, lines
end

-- Free kits belong to everyone, even before their save has loaded.
function Rewards.owns(data: Profile.Data?, kitId: string): boolean
	local kit = Kits.ById[kitId]
	return kit ~= nil and (kit.Price <= 0 or (data ~= nil and data.kits[kitId] == true))
end

-- Spends the stars and unlocks the kit. On refusal nothing changes and the reason is returned.
function Rewards.unlock(data: Profile.Data, kitId: string): (boolean, string)
	local kit = Kits.ById[kitId]
	if not kit then
		return false, "No such kit"
	elseif Rewards.owns(data, kitId) then
		return false, `You already have {kit.Name}`
	elseif not (data.stars >= kit.Price) then
		return false, `{kit.Name} needs {kit.Price} stars`
	end
	data.stars -= kit.Price
	data.kits[kitId] = true
	return true, `{kit.Name} unlocked`
end

return Rewards
