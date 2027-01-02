--!strict
-- Settings window: applies and sends the settings, shows the controls of the device in use, invites friends.
-- Opened only by the lobby menu. Closes by itself when a match begins or another lobby window opens.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")

local Defs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Settings")) :: any
local Controllers = script.Parent.Parent:WaitForChild("Controllers")
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local Audio = require(Controllers:WaitForChild("Audio")) :: any
local Camera = require(Controllers:WaitForChild("Camera")) :: any
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Danger = require(script.Parent:WaitForChild("Danger")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local Tutorial = Windows.load(script.Parent, "Tutorial")
local View = require(script:WaitForChild("View")) :: any

local POLL = 0.1
local SEND_GAP = 0.4 -- the server takes one request per 0.2 seconds
local RESEND = 2 -- a request the server dropped goes out again, MAX_RESEND times
local MAX_RESEND = 2
local CONTEXT_NAME = "GameplayContext" -- made by the server, see Simulation
local ACTIONS = { Disc = "ThrowAction", Parry = "ParryAction", Dash = "DashAction" }
local MAIN = { -- the key to learn, named first
	[Enum.KeyCode.MouseLeftButton] = "좌클릭",
	[Enum.KeyCode.MouseRightButton] = "우클릭",
	[Enum.KeyCode.LeftShift] = "Shift",
}
local TOUCH = {
	Disc = "버튼을 누르면 조준, 떼면 던지기",
	Parry = "받아치기 버튼",
	Dash = "스킬 버튼",
}
local NOT_SAVED = "저장이 연결되지 않아 이번 접속에만 적용돼요"

local APPLY: { [string]: (value: number) -> () } = {
	Shake = function(value)
		Camera.shakeScale = value
	end,
	Danger = function(value)
		Danger.scale = value
	end,
	Sound = function(value)
		Audio.volumeScale = value
	end,
}

local Settings = {}

local player = Players.LocalPlayer
local started = false
local opened = false
local refs: any = nil
local request: RemoteEvent? = nil

local values: { [string]: number } = {}
local picked: { [string]: boolean } = {} -- chosen on this visit: a late attribute does not undo it
local unsent: { [string]: boolean } = {}
local resent: { [string]: number } = {}
local sending = false

for _, setting in Defs.LIST do
	values[setting.key] = setting.default
end

-- ---------------------------------------------------------------- values

local function isSaved(): boolean
	return player:GetAttribute("DataReady") == true
end

local function draw()
	if opened then
		refs.render(values, if isSaved() then "" else NOT_SAVED)
	end
end

local function set(key: string, value: number)
	values[key] = value
	APPLY[key](value)
end

-- What the server has for one setting; nil when it has none.
local function savedValue(key: string): any
	local text = player:GetAttribute("Settings")
	if type(text) ~= "string" then
		return nil
	end
	local ok, saved = pcall(HttpService.JSONDecode, HttpService, text)
	return if ok and type(saved) == "table" then saved[key] else nil
end

-- Sends the last choice of every changed setting. Without loaded data the choices wait here.
local function flush()
	if sending then
		return
	end
	sending = true
	task.spawn(function()
		while request and isSaved() do
			local key = next(unsent)
			if not key then
				break
			end
			unsent[key] = nil
			local value = values[key]
			request:FireServer("Set", key, value)
			-- The Settings attribute is the receipt: without it the request goes out again.
			task.delay(RESEND, function()
				local lost = not unsent[key] and isSaved() and values[key] == value and savedValue(key) ~= value
				if lost and (resent[key] or 0) < MAX_RESEND then
					resent[key] = (resent[key] or 0) + 1
					unsent[key] = true
					flush()
				end
			end)
			task.wait(SEND_GAP)
		end
		sending = false
	end)
end

local function readSaved()
	local text = player:GetAttribute("Settings")
	if type(text) ~= "string" then
		return
	end
	local ok, saved = pcall(HttpService.JSONDecode, HttpService, text)
	if not ok or type(saved) ~= "table" then
		return
	end
	for _, setting in Defs.LIST do
		local value = saved[setting.key]
		if not picked[setting.key] and Defs.isValid(setting.key, value) then
			set(setting.key, value)
		end
	end
	draw()
end

local function onPick(key: string, value: number)
	if values[key] == value then
		return
	end
	set(key, value)
	picked[key] = true
	unsent[key] = true
	resent[key] = nil
	flush()
	draw()
	if key == "Sound" then
		Audio.play("Countdown") -- lets the player hear the new volume
	end
end

-- ---------------------------------------------------------------- controls

local function isGamepadKey(key: Enum.KeyCode): boolean
	return string.find(key.Name, "^Button") ~= nil or string.find(key.Name, "^DPad") ~= nil
end

-- Keys of an action as text, read from its bindings: "우클릭 / F".
local function keysOf(actionName: string, gamepad: boolean): string
	local context = player:FindFirstChild(CONTEXT_NAME)
	local action = context and context:FindFirstChild(actionName)
	local main, others = {}, {}
	for _, binding in if action then action:GetChildren() else {} do
		if not binding:IsA("InputBinding") or binding.KeyCode == Enum.KeyCode.Unknown then
			continue
		end
		local key = binding.KeyCode
		if isGamepadKey(key) ~= gamepad then
			continue
		end
		if MAIN[key] then
			table.insert(main, MAIN[key])
		else
			table.insert(others, Kit.padName(key))
		end
	end
	table.move(others, 1, #others, #main + 1, main)
	return if #main > 0 then table.concat(main, " / ") else "–"
end

local function drawControls()
	if not opened then
		return
	end
	local input = UserInputService.PreferredInput
	local texts = {}
	for kind, actionName in ACTIONS do
		texts[kind] = if input == Enum.PreferredInput.Touch
			then TOUCH[kind]
			else keysOf(actionName, input == Enum.PreferredInput.Gamepad)
	end
	refs.setControls(texts)
end

-- ---------------------------------------------------------------- friends

-- Not every platform or player may invite, so the button appears only after the check.
local function checkInvite()
	local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	refs.invite.button.Visible = ok and can == true
end

local function invite()
	local ok, message = pcall(SocialService.PromptGameInvite, SocialService, player)
	if not ok then
		warn("[DD] invite prompt failed: " .. tostring(message))
	end
end

-- ---------------------------------------------------------------- window

function Settings.isOpen(): boolean
	return opened
end

function Settings.close()
	if not opened then
		return
	end
	opened = false
	refs.window.setOpen(false)
end

function Settings.open()
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening("Settings")
	opened = true
	refs.window.setOpen(true)
	draw()
	drawControls()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = refs.firstButton(values)
	end
	task.spawn(checkInvite)
	task.spawn(function()
		while opened do
			if Arena.current() then
				Settings.close()
			end
			task.wait(POLL)
		end
	end)
end

function Settings.start()
	if started then
		return
	end
	started = true
	player:GetAttributeChangedSignal("Settings"):Connect(readSaved)
	readSaved()

	refs = View.build(player:WaitForChild("PlayerGui"), onPick)
	refs.window.onClose(Settings.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Settings.isOpen, Settings.close)
	Windows.add("Settings", Settings.isOpen, Settings.close)
	refs.invite.onPress(invite)
	refs.tutorial.button.Visible = Tutorial ~= nil
	refs.tutorial.onPress(function()
		Settings.close()
		Tutorial.request()
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(drawControls)
	player:GetAttributeChangedSignal("DataReady"):Connect(function()
		flush()
		draw()
	end)
	request = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("SettingsRequest") :: RemoteEvent
	flush()
end

return Settings
