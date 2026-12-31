--!strict
-- "Star Station": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Orbit"
map.Name = "Star Station"
map.Blurb = "A space station with light gravity"
return map
