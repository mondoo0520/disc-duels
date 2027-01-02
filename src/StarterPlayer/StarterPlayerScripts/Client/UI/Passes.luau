--!strict
-- Bundle window, "번들" on screen ("패스" there means the battle pass only): game passes and coin packs, one press away from the lobby.
-- Opened only by the player: the lobby menu or a button in the shop. Closes by itself when a match begins.
-- Asks the server for the Roblox purchase window and tells how a purchase ended. Everything else is an attribute.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any
local UiKeys = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("UiKeys")) :: any
local Model = require(script.Parent:WaitForChild("Shop"):WaitForChild("Model")) :: any
local View = require(script:WaitForChild("View")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any

local Gifts = Windows.load(script.Parent, "Gifts")

local POLL = 0.1
local REQUEST_GAP = 0.5 -- the server takes one request per 0.3 seconds
local REASONS = {
	NotReady = "아직 불러오는 중이에요",
	Owned = "이미 가지고 있어요",
	Unknown = "찾을 수 없는 물건이에요",
}

local Passes = {}

local player = Players.LocalPlayer
local started = false
local opened = false
local refs: any = nil
local request: RemoteEvent? = nil
local lastRequest = -math.huge

local function draw()
	if opened then
		refs.render(Model.read(player))
	end
end

local function onBuy(key: string)
	local now = os.clock()
	if opened and request and now - lastRequest >= REQUEST_GAP then
		lastRequest = now
		request:FireServer("Prompt", key)
	end
end

local function onResult(result: any)
	if type(result) ~= "table" then
		return
	end
	local text: string? = nil
	if result.action == "Purchased" then
		local name = Model.productName(result.key)
		text = if name then `샀어요: {name}` else "샀어요"
	elseif result.action == "Prompt" and not result.ok then
		text = (REASONS :: any)[result.reason] -- TooFast has no text
	end
	-- A purchase can finish after the window was closed. Never during a fight.
	if text and (opened or (result.action == "Purchased" and not Arena.current())) then
		refs.toast.show(text)
	end
end

function Passes.isOpen(): boolean
	return opened
end

function Passes.close()
	if opened then
		opened = false
		refs.window.setOpen(false)
		refs.toast.hide()
	end
end

function Passes.open()
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening("Passes")
	opened = true
	refs.window.setOpen(true)
	refs.gift.button.Visible = Gifts ~= nil and Gifts.isOffered()
	draw()
	refs.loadPrices()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = refs.firstButton() or GuiService.SelectedObject
	end
	task.spawn(function()
		while opened do
			if Arena.current() then
				Passes.close()
			end
			task.wait(POLL)
		end
	end)
end

function Passes.start()
	if started then
		return
	end
	started = true
	refs = View.build(player:WaitForChild("PlayerGui"), onBuy)
	refs.window.onClose(Passes.close)
	refs.gift.onPress(function()
		Windows.go("Gifts") -- closes this window
	end)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Passes.isOpen, Passes.close)
	Windows.add("Passes", Passes.isOpen, Passes.close)
	for _, name in Model.ATTRIBUTES do
		player:GetAttributeChangedSignal(name):Connect(draw)
	end
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	request = remotes:WaitForChild("ShopRequest") :: RemoteEvent
	;(remotes:WaitForChild("ShopResult") :: RemoteEvent).OnClientEvent:Connect(onResult)
end

return Passes
