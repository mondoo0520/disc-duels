--!strict
-- Rebirth window: what goes, what stays, what comes, and one button (contract 26.6).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Parent:WaitForChild("Controllers")
local Arena = require(Controllers:WaitForChild("Arena")) :: any
local UiKeys = require(Controllers:WaitForChild("UiKeys")) :: any
local Growth = require(script.Parent:WaitForChild("Growth")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Windows = require(script.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local Cosmetics = (require :: any)(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Cosmetics"))

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local NAME = "Rebirth"
local POLL = 0.1
local REASONS = {
	NotReady = "아직 불러오는 중이에요",
	InMatch = "매치 중에는 할 수 없어요",
	Level = "레벨이 아직 모자라요",
}

local Rebirth = {}

local player = Players.LocalPlayer
local started, opened = false, false
local refs: any = nil
local sentAt = -math.huge

-- The cosmetic of this rebirth, when it has one.
local function prize(number: number): string?
	for _, kind in Cosmetics.KINDS do
		for _, item in Cosmetics.list(kind) do
			if item.rebirth == number then
				return item.name
			end
		end
	end
	return nil
end

local function draw()
	local view = Growth.read()
	if not opened or not view then
		return
	end
	local value = player:GetAttribute("Level")
	local level = if type(value) == "number" then value else 1
	local ready = level >= view.need
	local nextOne = view.rebirth + 1
	refs.window.title.Text = `환생 {nextOne}번째`
	refs.status.Text = if ready then "지금 환생할 수 있어요" else `레벨 {view.need}에 할 수 있어요 · 지금 레벨 {level}`
	refs.meter.set(level / view.need)
	local gain = `칭호 "환생 {nextOne}"\n코인 {Growth.DEFS.REBIRTH_COINS}개\n레벨 상자 다시 받기`
	local item = prize(nextOne)
	refs.cards.Gain.Text = if item then `{gain}\n{item}` else gain
	refs.go.set(if ready then "환생하기" else `레벨 {view.need} 필요`, if ready then "Main" else "Off")
end

function Rebirth.isOpen(): boolean
	return opened
end

function Rebirth.close()
	if opened then
		opened = false
		refs.window.setOpen(false)
	end
end

function Rebirth.open()
	if opened or not refs or Arena.current() then
		return
	end
	Windows.opening(NAME)
	opened = true
	refs.window.setOpen(true)
	draw()
	task.spawn(function()
		while opened do
			if Arena.current() then
				Rebirth.close()
			end
			task.wait(POLL)
		end
	end)
end

local function onResult(result: any)
	if type(result) ~= "table" or result.action ~= "Rebirth" then
		return
	end
	if result.ok then
		Rebirth.close()
		refs.toast.show(`환생 {result.rebirth}번째! 코인 +{Kit.comma(result.coins or 0)}`, 4)
	else
		local text = (REASONS :: any)[result.reason]
		if text then
			refs.toast.show(text)
		end
	end
end

function Rebirth.start()
	if started then
		return
	end
	started = true
	local parent = player:WaitForChild("PlayerGui")
	local back = Kit.newScreen("RebirthShade", 29, Enum.ScreenInsets.None)
	local gui = Kit.newScreen("Rebirth", 30, Enum.ScreenInsets.CoreUISafeInsets)
	local window = Kit.newWindow(gui, "환생")
	window.dim.Parent = back
	window.frame.SelectionGroup = true
	Kit.place(window.frame, {
		pc = { 0.5, 0.5, 0, 0, 900, 500 },
		tablet = { 0.5, 0.5, 0, 0, 680, 390 },
		phone = { 0.5, 0.5, 0, 0, 700, 300 },
	})
	local inner = Kit.group(window.body, "Inner")
	Kit.pad(inner, 24, 0)
	local status = Kit.label(inner, "Status", TEXT.Body, { Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Left })
	local meter = Kit.newMeter(inner, "Meter", 16)
	meter.frame.Position = UDim2.fromOffset(0, 36)
	local row = Kit.group(inner, "Cards", { Position = UDim2.fromOffset(0, 66) })
	local cards: { [string]: TextLabel } = {}
	for index, entry in
		{
			{ "Lose", "처음으로 돌아가요", COLOR.Lose, "레벨과 경험치" },
			{ "Keep", "그대로 남아요", COLOR.Press, "코인, 스킬, 춤, 꾸미기\n산 것 전부\n배틀 패스, 미션" },
			{ "Gain", "새로 받아요", COLOR.Win, "" },
		}
	do
		local card = Kit.make("Frame", row, {
			Name = entry[1],
			BackgroundColor3 = COLOR.Card,
			Position = UDim2.new((index - 1) / 3, (index - 1) * 4, 0, 0),
			Size = UDim2.new(1 / 3, -8, 1, 0),
		})
		Kit.round(card, Kit.RADIUS.Card)
		Kit.pad(card, 14, 10)
		local head = Kit.label(card, "Head", TEXT.Body, { Size = UDim2.new(1, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left })
		head.Text = entry[2]
		head.TextColor3 = entry[3]
		local text = Kit.label(card, "Text", TEXT.Small, {
			Position = UDim2.fromOffset(0, 38),
			Size = UDim2.new(1, 0, 1, -38),
			FontFace = Kit.FONT_SUB,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		text.Text = entry[4]
		cards[entry[1]] = text
	end
	local go = Kit.newButton(inner, "Go", "환생하기", "Off")
	go.button.AnchorPoint = Vector2.new(0.5, 1)
	Kit.onLayout(inner, function(class)
		local edge = if class == "phone" then 12 else 24
		local height = Kit.touch(60)
		go.button.Position = UDim2.new(0.5, 0, 1, -edge)
		go.button.Size = UDim2.new(0.5, 0, 0, height)
		row.Size = UDim2.new(1, 0, 1, -66 - height - edge - 14)
	end)
	go.onPress(function()
		if os.clock() - sentAt > 1 then
			sentAt = os.clock()
			Growth.send("Rebirth")
		end
	end)
	local toast = Kit.newToast(gui)
	back.Parent = parent
	gui.Parent = parent
	refs = { window = window, status = status, meter = meter, cards = cards, go = go, toast = toast }
	window.onClose(Rebirth.close)
	UiKeys.onPressed({ Enum.KeyCode.ButtonB }, Rebirth.isOpen, Rebirth.close)
	Windows.add(NAME, Rebirth.isOpen, Rebirth.close, Rebirth.open)
	Growth.observe(draw)
	player:GetAttributeChangedSignal("Level"):Connect(draw)
	;(ReplicatedStorage.Shared:WaitForChild("Remotes"):WaitForChild("GrowthResult") :: RemoteEvent).OnClientEvent:Connect(onResult)
end

return Rebirth
