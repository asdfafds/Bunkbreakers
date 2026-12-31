--!strict
-- "Sweetspire": not built yet, so it borrows Updraft's layout.
local Build = require("./Build")
local Updraft = require("./Updraft")

local map: Build.Map = table.clone(Updraft)
map.Id = "Sweetspire"
map.Name = "Sweetspire"
map.Blurb = "Candy islands around a cake tower"
return map
