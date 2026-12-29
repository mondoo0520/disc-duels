-- Run in Studio's Edit datamodel (through the Studio MCP execute_luau tool).
-- Returns script sources as one text dump. The dump is padded past the tool's output limit so the
-- MCP client saves it to a file instead of showing it; tools/split-export.js then splits the saved
-- files into src/ by instance path.
-- Studio blocks HTTP to this PC, so a dump is the only way out without copying each script by hand.
-- The tool cuts output at 100,000 characters, so one call carries at most PART_BYTES of source.
-- Set START to the "next" number printed in the previous part's @@@END-EXPORT line until it is 0.

local START = 1
local PART_BYTES = 80000
local MIN_DUMP_BYTES = 120000

local SERVICES = {
	"Workspace",
	"ReplicatedFirst",
	"ReplicatedStorage",
	"ServerScriptService",
	"ServerStorage",
	"StarterGui",
	"StarterPlayer",
}

local function checksum(s: string): number
	local a, b = 1, 0
	local n = #s
	local i = 1
	while i <= n do
		local j = math.min(i + 255, n)
		local bytes = { string.byte(s, i, j) }
		for _, v in bytes do
			a = (a + v) % 65521
			b = (b + a) % 65521
		end
		i = j + 1
	end
	return b * 65536 + a
end

local function extensionFor(inst: Instance): string
	if inst:IsA("ModuleScript") then
		return ".luau"
	elseif inst:IsA("LocalScript") then
		return ".client.luau"
	elseif inst:IsA("Script") and inst.RunContext == Enum.RunContext.Client then
		return ".client.luau"
	end
	return ".server.luau"
end

local function relativePath(inst: Instance): string
	local parts = {}
	local current: Instance? = inst
	while current and current ~= game do
		table.insert(parts, 1, (string.gsub(current.Name, "[^%w_%-]", "_")))
		current = current.Parent
	end
	return table.concat(parts, "/")
end

local scripts = {}
for _, serviceName in SERVICES do
	for _, inst in game:GetService(serviceName):GetDescendants() do
		if inst:IsA("LuaSourceContainer") then
			table.insert(scripts, inst)
		end
	end
end
table.sort(scripts, function(x, y)
	return relativePath(x) .. extensionFor(x) < relativePath(y) .. extensionFor(y)
end)

local out = { "@@@BEGIN-EXPORT\n" }
local used, count, nextIndex = 0, 0, 0
for index = START, #scripts do
	local inst = scripts[index]
	local source = (inst :: any).Source :: string
	if #source > PART_BYTES then
		error("script too large for one part: " .. inst:GetFullName())
	end
	if used + #source > PART_BYTES then
		nextIndex = index
		break
	end
	table.insert(out, string.format("@@@FILE %s %d %d\n", relativePath(inst) .. extensionFor(inst), #source, checksum(source)))
	table.insert(out, source)
	table.insert(out, "\n")
	used += #source
	count += 1
end
-- fields: files in this part, index to start the next part from (0 = done), total scripts in the place
table.insert(out, string.format("@@@END-EXPORT %d %d %d\n", count, nextIndex, #scripts))

local dump = table.concat(out)
if #dump < MIN_DUMP_BYTES then
	dump ..= "@@@PAD\n" .. string.rep("-- padding so the client saves this output to a file\n", math.ceil((MIN_DUMP_BYTES - #dump) / 52))
end
return dump
