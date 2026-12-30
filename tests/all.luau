-- Runs the tests side by side, each in its own process: rules, full match, and one file per feature in tests/specs.
-- Run with: lune run tests/all
local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local files = { "tests/run", "tests/server" }
for _, file in fs.readDir("tests/specs") do
	if file:match("%.luau$") then
		table.insert(files, `tests/specs/{(file:gsub("%.luau$", ""))}`)
	end
end
-- More at once than this only makes the computer slower.
local AT_ONCE = 8
local failed, left, running = 0, #files, 0
for _, file in files do
	while running >= AT_ONCE do
		task.wait(0.02)
	end
	running += 1
	task.spawn(function()
		local result = process.exec("lune", { "run", file })
		print(`{if result.ok then "ok  " else "FAIL"} {file}`)
		if not result.ok then
			failed += 1
			print(result.stdout .. result.stderr)
		end
		left -= 1
		running -= 1
	end)
end
while left > 0 do
	task.wait(0.05)
end
print(`{#files - failed} of {#files} test files passed`)
process.exit(if failed > 0 then 1 else 0)
