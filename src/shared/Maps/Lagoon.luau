--!strict
-- "Sunken Lagoon": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Lagoon"
map.Name = "Sunken Lagoon"
map.Blurb = "Pirate islands around a shipwreck"
return map
