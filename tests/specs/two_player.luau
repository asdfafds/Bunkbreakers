-- The two-client test script must stay asleep outside a test, so it can't affect a real game.
local process = require("@lune/process")
local H = require("../harness")

local check = H.check
local function started()
	return H.services.ReplicatedStorage:FindFirstChild("TwoPlayerDriver") ~= nil
end
local Driver = H.load(H.server.Features.TwoPlayerDriver)

Driver.start() -- live server
check(not started(), "does nothing outside Studio")

H.methods.IsStudio = function()
	return true
end
Driver.start() -- Studio without the test service
check(not started(), "does nothing without StudioTestService")

local args = nil
local service = H.newInstance("StudioTestService")
H.services.StudioTestService = service
H.methods.GetTestArgs = function()
	return args
end
for _, value in { false, "twoPlayer", {}, { twoPlayer = "yes" } } do
	args = value or nil
	Driver.start() -- an ordinary playtest, or someone else's test
	check(not started(), "does nothing for other test arguments")
end
check(#H.warnings == 0, table.concat(H.warnings, "\n"))
process.exit(0)
