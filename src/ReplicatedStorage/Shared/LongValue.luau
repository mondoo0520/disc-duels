--!strict
-- Text that is too long for an Attribute.
-- With workspace.AuthorityMode = Server every Attribute string is limited to 50 characters on every
-- instance: SetAttribute throws "Attribute string value exceeds 50 character limit". Longer text
-- (JSON, id lists) lives in a StringValue child with the same name, which has no such limit and
-- replicates like an attribute would.

local LongValue = {}

-- Server: writes `text` to the StringValue `name` under `parent` and makes it when needed.
function LongValue.set(parent: Instance, name: string, text: string)
	local value = parent:FindFirstChild(name)
	if value and not value:IsA("StringValue") then
		error(`{parent:GetFullName()}.{name} is not a StringValue`)
	end
	if not value then
		local made = Instance.new("StringValue")
		made.Name = name
		made.Value = text
		made.Parent = parent
	elseif (value :: StringValue).Value ~= text then
		(value :: StringValue).Value = text
	end
end

-- nil while the value does not exist yet.
function LongValue.get(parent: Instance, name: string): string?
	local value = parent:FindFirstChild(name)
	return if value and value:IsA("StringValue") then value.Value else nil
end

-- Calls `fn` with the text now (nil while it is missing) and on every change, also when the value
-- appears later. Returns a function that stops it.
function LongValue.observe(parent: Instance, name: string, fn: (text: string?) -> ()): () -> ()
	local connections: { RBXScriptConnection } = {}
	local watched: Instance? = nil
	local function watch(child: Instance)
		if child.Name == name and child:IsA("StringValue") and child ~= watched then
			watched = child
			table.insert(connections, child.Changed:Connect(function(text: string)
				fn(text)
			end))
			fn(child.Value)
		end
	end
	table.insert(connections, parent.ChildAdded:Connect(watch))
	local now = parent:FindFirstChild(name)
	if now then
		watch(now)
	else
		fn(nil)
	end
	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end
end

return LongValue
