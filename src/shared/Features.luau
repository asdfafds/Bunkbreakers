--!strict
-- Starts every module in a Features folder. Each returns { start = function() end }.
-- One broken feature is reported and skipped, so it can't take the rest of the game down.
return function(folder: Instance)
	for _, module in folder:GetChildren() do
		if module:IsA("ModuleScript") then
			local ok, message = pcall(function()
				(require(module) :: any).start()
			end)
			if not ok then
				warn(`Feature {module.Name} failed to start: {message}`)
			end
		end
	end
end
