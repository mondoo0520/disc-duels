--!strict
-- The windows of the lobby (missions, play, shop, bundles, battle pass, settings) know each other only through this list:
-- one that opens closes the others, and the lobby bar hides while any of them is open.

type Entry = { isOpen: () -> boolean, close: () -> (), open: ((...any) -> ())? }

local Windows = {}

local entries: { [string]: Entry } = {}

function Windows.add(name: string, isOpen: () -> boolean, close: () -> (), open: ((...any) -> ())?)
	entries[name] = { isOpen = isOpen, close = close, open = open }
end

-- For a button that leads to another window. Nothing happens when that window does not exist.
function Windows.go(name: string, ...: any)
	local entry = entries[name]
	if entry and entry.open then
		entry.open(...)
	end
end

-- Call it first when the window `name` opens.
function Windows.opening(name: string)
	for other, entry in entries do
		if other ~= name and entry.isOpen() then
			entry.close()
		end
	end
end

function Windows.anyOpen(): boolean
	for _, entry in entries do
		if entry.isOpen() then
			return true
		end
	end
	return false
end

-- Loads a module that a screen can do without: nil and a warning when it is broken.
function Windows.load(parent: Instance, name: string): any
	local ok, module = pcall(function()
		return (require :: any)(parent:WaitForChild(name))
	end)
	if not ok then
		warn(`[DD] lobby: {name} did not load: {module}`)
		return nil
	end
	return module
end

return Windows
