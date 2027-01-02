--!strict
-- Player settings: keys, allowed values, defaults and the texts of the settings window.
-- The server accepts only what is in this table.

export type Option = { value: number, name: string }
export type Setting = { key: string, name: string, default: number, options: { Option } }

local Settings = {}

-- In the order of the window. All values are multipliers.
Settings.LIST = {
	{
		key = "Shake",
		name = "화면 흔들림",
		default = 1,
		options = {
			{ value = 0, name = "끔" },
			{ value = 0.5, name = "약하게" },
			{ value = 1, name = "보통" },
		},
	},
	{
		key = "Danger",
		name = "위험 표시",
		default = 1,
		options = {
			{ value = 0, name = "끔" },
			{ value = 0.5, name = "약하게" },
			{ value = 1, name = "보통" },
		},
	},
	{
		key = "Sound",
		name = "효과음 크기",
		default = 1,
		options = {
			{ value = 0, name = "끔" },
			{ value = 0.25, name = "25%" },
			{ value = 0.5, name = "50%" },
			{ value = 0.75, name = "75%" },
			{ value = 1, name = "100%" },
		},
	},
} :: { Setting }

-- Takes anything, so it may be called with values from the client.
function Settings.isValid(key: unknown, value: unknown): boolean
	if type(key) ~= "string" or type(value) ~= "number" then
		return false
	end
	for _, setting in Settings.LIST do
		if setting.key == key then
			for _, option in setting.options do
				if option.value == value then
					return true
				end
			end
		end
	end
	return false
end

return Settings
