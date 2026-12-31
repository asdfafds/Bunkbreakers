--!strict
-- "Emberforge": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Emberforge"
map.Name = "Emberforge"
map.Blurb = "Volcano forges over a lava lake"
return map
