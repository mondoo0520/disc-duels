--!strict
-- Battle pass window (contract 25.6): opens and closes it, reads the StringValue Season, asks SeasonService for rewards
-- and ShopService for the purchase window of a row. Opened only by the player, from the tile in the lobby or the shop.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any
local Audio = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Audio")) :: any
local UiKeys = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("UiKeys")) :: any
local LongValue = (require :: any)(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LongValue"))
local Model = require(script:WaitForChild("Model")) :: any
local View = require(script:WaitForChild("View")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any

local POLL = 0.25
local REQUEST_GAP = 0.35 -- the server takes one request per 0.3 seconds
local NAME = "BattlePass"
local CLAIM_PITCH = 1.3
local REASONS = {
	NotReady = "아직 준비 중이에요",
	Owned = "이미 열려 있어요",
	NotForSale = "지금은 살 수 없어요",
}

local BattlePass = {}

local player = Players.LocalPlayer
local started = false
local opened = false
local refs: any = nil
local claimRemote: RemoteEvent? = nil
local shopRemote: RemoteEvent? = nil
local lastRequest = -math.huge
local connection: RBXScriptConnection? = nil

local function draw()
	if opened then
		refs.render(Model.read(player))
	end
end

local function mayAsk(): boolean
	local now = os.clock()
	if not opened or now - lastRequest < REQUEST_GAP then
		return false
	end
	lastRequest = now
	return true
end

local function claim(...: any)
	if claimRemote and mayAsk() then
		claimRemote:FireServer(...)
	end
end

local handlers = {
	onClaim = function(row: string, level: number)
		claim("Claim", row, level)
	end,
	onClaimEndless = function()
		claim("ClaimEndless")
	end,
	onClaimAll = function()
		claim("ClaimAll")
	end,
	onBuy = function(key: string)
		if shopRemote and mayAsk() then
			shopRemote:FireServer("Prompt", key)
		end
	end,
}

local function onClaimed(result: any)
	if type(result) ~= "table" or result.ok ~= true or not opened then
		return
	end
	refs.toast.show(Model.haulText(result.coins, result.items), 3)
	Audio.play("Countdown", nil, CLAIM_PITCH)
end

-- Purchases of rows. The bundle window says thanks for its own products, this one for the rows.
local function onShop(result: any)
	if type(result) ~= "table" or not opened or not Model.isRow(result.key) then
		return
	end
	if result.action == "Purchased" then
		refs.toast.show("열렸어요! 지나온 레벨의 보상도 받을 수 있어요", 4)
	elseif result.action == "Prompt" and not result.ok then
		local text = (REASONS :: any)[result.reason]
		if text then
			refs.toast.show(text)
		end
	end
end

function BattlePass.isOpen(): boolean
	return opened
end

function BattlePass.close()
	if not opened then
		return
	end
	opened = false
	refs.setOpen(false)
	refs.toast.hide()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

function BattlePass.open()
	if opened or not refs or Arena.current() then
		return
	end
	local view = Model.read(player)
	if not view then
		return -- no season yet, or the data is not loaded
	end
	Windows.opening(NAME)
	opened = true
	refs.setOpen(true)
	refs.render(view)
	refs.reveal(view.level)
	refs.loadPrices()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = refs.firstButton()
	end
	connection = RunService.RenderStepped:Connect(refs.animate)
	task.spawn(function()
		while opened do
			if Arena.current() then
				BattlePass.close()
			else
				draw() -- the time that is left
			end
			task.wait(POLL)
		end
	end)
end

function BattlePass.start()
	if started then
		return
	end
	started = true
	refs = View.build(player:WaitForChild("PlayerGui"), handlers)
	refs.onClose(BattlePass.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, BattlePass.isOpen, BattlePass.close)
	Windows.add(NAME, BattlePass.isOpen, BattlePass.close)
	LongValue.observe(player, "Season", draw)
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	claimRemote = remotes:WaitForChild("SeasonRequest") :: RemoteEvent
	shopRemote = remotes:WaitForChild("ShopRequest") :: RemoteEvent
	;(remotes:WaitForChild("SeasonResult") :: RemoteEvent).OnClientEvent:Connect(onClaimed)
	;(remotes:WaitForChild("ShopResult") :: RemoteEvent).OnClientEvent:Connect(onShop)
end

return BattlePass
