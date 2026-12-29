--!strict
-- Starts the client controllers. One failing or waiting module must not stop the others.

local client = script.Parent :: Instance

local MODULES = {
	{ "Controllers", "Arena" },
	{ "Controllers", "Input" },
	{ "Controllers", "DiscView" },
	{ "UI", "Hud" },
}

for _, path in MODULES do
	task.spawn(function()
		local ok, message = pcall(function()
			local module = client:WaitForChild(path[1]):WaitForChild(path[2])
			local controller = (require :: any)(module)
			controller.start()
		end)
		if not ok then
			warn(string.format("[DD] client %s failed to start: %s", path[2], tostring(message)))
		end
	end)
end
