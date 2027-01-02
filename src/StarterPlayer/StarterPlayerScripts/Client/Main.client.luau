--!strict
-- Starts the client controllers. One failing or waiting module must not stop the others.

local client = script.Parent :: Instance

local OPTIONAL_TIMEOUT = 5

type Entry = { folder: string, name: string, optional: boolean? }

local MODULES: { Entry } = {
	{ folder = "Controllers", name = "Arena" },
	{ folder = "Controllers", name = "Camera" },
	{ folder = "Controllers", name = "Transition", optional = true },
	{ folder = "Controllers", name = "Input" },
	{ folder = "Controllers", name = "DiscView" },
	{ folder = "Controllers", name = "Effects", optional = true },
	{ folder = "Controllers", name = "Audio", optional = true },
	{ folder = "UI", name = "Hud" },
	{ folder = "UI", name = "TouchButtons" },
	{ folder = "UI", name = "Danger", optional = true },
	{ folder = "UI", name = "Callout", optional = true },
	{ folder = "UI", name = "MatchResult" },
	{ folder = "UI", name = "LobbyHud", optional = true },
	{ folder = "UI", name = "PadSigns", optional = true },
	{ folder = "UI", name = "ZoneSigns", optional = true },
	{ folder = "UI", name = "Boards", optional = true },
	{ folder = "UI", name = "Prompts", optional = true }, -- before Shop, which makes the kiosk prompt
	{ folder = "UI", name = "Shop", optional = true },
	{ folder = "UI", name = "Passes", optional = true },
	{ folder = "UI", name = "BattlePass", optional = true },
	{ folder = "UI", name = "Boxes", optional = true },
	{ folder = "UI", name = "Rebirth", optional = true },
	{ folder = "UI", name = "Gifts", optional = true },
	{ folder = "UI", name = "Titles", optional = true },
	{ folder = "UI", name = "Quests", optional = true },
	{ folder = "UI", name = "Play", optional = true },
	{ folder = "UI", name = "Settings", optional = true },
	{ folder = "UI", name = "Tutorial", optional = true },
	{ folder = "Controllers", name = "BotColors", optional = true },
	{ folder = "Controllers", name = "LobbyMotion", optional = true },
}

for _, entry in MODULES do
	task.spawn(function()
		local ok, message = pcall(function()
			local folder = client:WaitForChild(entry.folder)
			local module = if entry.optional
				then folder:WaitForChild(entry.name, OPTIONAL_TIMEOUT)
				else folder:WaitForChild(entry.name)
			if not module then
				return -- optional part that does not exist yet
			end
			local controller = (require :: any)(module)
			controller.start()
		end)
		if not ok then
			warn(string.format("[DD] client %s failed to start: %s", entry.name, tostring(message)))
		end
	end)
end
