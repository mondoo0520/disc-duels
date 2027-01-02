--!strict
-- Shop window: opens and closes it, reads the player's attributes, and talks to ShopService.
-- Opened only by the player: the lobby menu, a mission or the kiosk. Closes by itself when a match begins.
-- What is on screen comes from attributes; answers of the server only unlock the button and show a toast.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any
local UiKeys = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("UiKeys")) :: any
local Model = require(script:WaitForChild("Model")) :: any
local View = require(script:WaitForChild("View")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local Passes = Windows.load(script.Parent, "Passes") -- game passes and coin packs have their own window
local BattlePass = Windows.load(script.Parent, "BattlePass")

local POLL = 0.1
local PROMPT_DISTANCE = 8 -- a duel pad starts 7.5 studs from the kiosk; its people should not get the prompt
local LOCK_TIME = 1.5 -- longest wait for an answer
local REQUEST_GAP = 0.35 -- the server takes one request per 0.3 seconds
local DISC_TURN = 0.7 -- radians per second
local REASONS = {
	NotReady = "아직 불러오는 중이에요",
	NotEnough = "코인이 모자라요",
	Owned = "이미 가지고 있어요",
	NotOwned = "아직 가지고 있지 않아요",
	NotForSale = "코인으로는 살 수 없어요",
	Unknown = "찾을 수 없는 물건이에요",
}

type Pending = {
	action: string,
	kind: string?,
	id: string?,
	sent: number,
	answered: boolean,
	ok: boolean,
	held: GuiObject?, -- gamepad selection when it was sent
}

local Shop = {}

local started = false
local opened = false
local refs: any = nil
local prompt: ProximityPrompt? = nil
local request: RemoteEvent? = nil

local view: any = nil
local tab = 1
local chosen: { [string]: string } = {}
local touched = false -- the player picked a card or a tab since the window opened
local pickNoted = false
local openedAt = 0
local pending: Pending? = nil
local drawQueued = false
local connections: { RBXScriptConnection } = {}

local function send(...: any)
	if request then
		request:FireServer(...)
	end
end

local function chosenId(): string?
	return chosen[Model.KINDS[tab]]
end

local draw: () -> ()

local function release(mine: Pending)
	if pending ~= mine then
		return
	end
	pending = nil
	if not opened then
		return
	end
	draw()
	-- A locked button cannot hold the gamepad selection, so it is given back here.
	local held, now = mine.held, GuiService.SelectedObject
	if held and (now == nil or now == held) then
		if held.Selectable then
			GuiService.SelectedObject = held
		else
			refs.focus(tab, chosenId())
		end
	end
end

local function tryRelease()
	local mine = pending
	if not mine or not mine.answered then
		return
	end
	if mine.ok and not Model.settled(mine.action, mine.kind, mine.id, view) then
		return -- the attributes are on their way; LOCK_TIME ends the wait otherwise
	end
	local left = mine.sent + REQUEST_GAP - os.clock()
	if left > 0 then
		task.delay(left, release, mine)
	else
		release(mine)
	end
end

function draw()
	if not opened then
		return
	end
	local wasReady = view ~= nil and view.ready
	view = Model.read(Players.LocalPlayer)
	if view.ready and not wasReady and not touched then
		tab, chosen = Model.start(view)
	end
	refs.render(view, tab, chosenId(), pending ~= nil)
	tryRelease()
end

-- One purchase changes several attributes; they are drawn together.
local function queueDraw()
	if drawQueued then
		return
	end
	drawQueued = true
	task.defer(function()
		drawQueued = false
		draw()
	end)
end

local function ask(action: string, kind: string, id: string)
	if pending or not opened then
		return
	end
	local selected = GuiService.SelectedObject
	local mine: Pending = {
		action = action,
		kind = kind,
		id = id,
		sent = os.clock(),
		answered = false,
		ok = false,
		held = if selected and Kit.holdsSelection(refs.window.frame) then selected else nil,
	}
	pending = mine
	send(action, kind, id)
	draw()
	task.delay(LOCK_TIME, release, mine)
end

-- Funnel step 2, once per visit. The server drops a second Track that comes right after the first one.
local function notePick()
	if not pickNoted and os.clock() - openedAt > REQUEST_GAP then
		pickNoted = true
		send("Track", 2)
	end
end

local function setTab(index: number)
	touched = true
	local inPage = refs.holdsPage()
	tab = index
	draw()
	if inPage then
		refs.focus(tab, chosenId())
	end
end

local function openPasses()
	if Passes then
		Passes.open() -- closes this window
	end
end

local handlers = {
	onTab = setTab,
	onPick = function(item: any)
		touched = true
		chosen[item.kind] = item.id
		notePick()
		draw()
	end,
	onAct = function()
		local kind, id = Model.KINDS[tab], chosenId()
		if not kind or not id or not view then
			return
		end
		local act = Model.action(Model.item(kind, id), view, pending ~= nil).act
		if act == "Products" then
			openPasses()
		elseif act == "BattlePass" then
			if BattlePass then
				BattlePass.open() -- closes this window
			end
		elseif act == "Boxes" then
			Windows.go("Boxes")
		elseif act then
			if act == "Buy" then
				notePick() -- the card may have been picked for the player
			end
			ask(act, kind, id)
		end
	end,
	onPasses = openPasses,
}

local function onResult(result: any)
	if type(result) ~= "table" or (result.action ~= "Buy" and result.action ~= "Equip") then
		return -- Robux purchases belong to the pass window
	end
	local mine = pending
	if mine and mine.action == result.action and mine.id == result.id then
		mine.answered = true
		mine.ok = result.ok == true
		tryRelease()
	end

	local text: string? = nil
	if result.ok then
		text = if result.action == "Buy" then "샀어요" else "꼈어요"
	else
		text = (REASONS :: any)[result.reason] -- TooFast has no text
	end
	if text and opened then
		refs.toast.show(text)
	end
end

function Shop.build(parent: Instance)
	return View.build(parent, handlers)
end

local function show(on: boolean)
	opened = on
	if prompt then
		prompt.Enabled = not on
	end
	refs.window.setOpen(on)
end

function Shop.isOpen(): boolean
	return opened
end

function Shop.close()
	if not opened then
		return
	end
	show(false)
	pending = nil
	refs.toast.frame.Visible = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- `kind` opens the page of that kind, as when somebody wants to change the skill.
function Shop.open(kind: string?)
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening("Shop")
	local player = Players.LocalPlayer
	view = Model.read(player)
	tab, chosen = Model.start(view)
	touched, pickNoted, openedAt = false, false, os.clock()
	local asked = if type(kind) == "string" then table.find(Model.KINDS, kind) else nil
	if asked then
		tab, touched = asked, true
	end
	show(true)
	draw()
	refs.reveal(tab, chosenId())
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		refs.focus(tab, chosenId())
	end
	send("Track", 1)

	for _, name in Model.ATTRIBUTES do
		table.insert(connections, player:GetAttributeChangedSignal(name):Connect(queueDraw))
	end
	-- The owned list is a StringValue (too long for an attribute): redraw when it changes or appears.
	local ownedValue = player:FindFirstChild("Owned")
	if ownedValue and ownedValue:IsA("StringValue") then
		table.insert(connections, ownedValue.Changed:Connect(queueDraw))
	end
	table.insert(connections, player.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Owned" then
			queueDraw()
		end
	end))
	local angle = 0
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(dt: number)
			if tab == 1 then
				angle = (angle + dt * DISC_TURN) % (2 * math.pi)
				refs.turn(angle)
			end
		end)
	)
	task.spawn(function()
		while opened do
			if Arena.current() then
				Shop.close()
			end
			task.wait(POLL)
		end
	end)
end

local function addPrompt()
	local holder = Workspace:WaitForChild("Lobby"):WaitForChild("Shop"):WaitForChild("Kiosk"):WaitForChild("Prompt")
	local made = Instance.new("ProximityPrompt")
	made.Name = "ShopPrompt"
	made.ObjectText = "상점"
	made.ActionText = "열기"
	made.Style = Enum.ProximityPromptStyle.Custom -- drawn by UI.Prompts
	made.MaxActivationDistance = PROMPT_DISTANCE
	made.RequiresLineOfSight = false -- the counter stands between the player and the part
	made.Enabled = not opened
	made.Triggered:Connect(function()
		Shop.open()
	end)
	made.Parent = holder
	prompt = made
end

function Shop.start()
	if started then
		return
	end
	started = true
	refs = Shop.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	refs.window.onClose(Shop.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Shop.isOpen, Shop.close)
	Windows.add("Shop", Shop.isOpen, Shop.close, Shop.open)
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	request = remotes:WaitForChild("ShopRequest") :: RemoteEvent
	;(remotes:WaitForChild("ShopResult") :: RemoteEvent).OnClientEvent:Connect(onResult)
	addPrompt()
end

return Shop
