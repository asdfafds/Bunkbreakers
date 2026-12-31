--!strict
-- "Canopy Temple": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Canopy"
map.Name = "Canopy Temple"
map.Blurb = "Treetop villages and a jungle temple"
return map
