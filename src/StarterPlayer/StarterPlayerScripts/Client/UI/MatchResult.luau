--!strict
-- Match result: the winner showcase first, then the panel with coins, level, rematch and lobby buttons.
-- The panel only draws what the server sent (MatchResult) and sends back an action name (MatchRequest).
-- The double-coins line is plain text. The one purchase button is the next step of the experience chain (contract 26.7).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics"))
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local controllers = script.Parent.Parent:WaitForChild("Controllers")
local Arena = require(controllers:WaitForChild("Arena")) :: any
local Camera = require(controllers:WaitForChild("Camera")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local REQUEST_GAP = 0.5 -- the server accepts one request per half second
local POLL = 0.1
local LINE_DELAY = 0.12
local DISC_TURN = 0.7 -- radians per second
local NONE = "–"
local Growth = require(script.Parent:WaitForChild("Growth")) :: any
local LINE_IDS = { "RoundWins", "Played", "Win", "Streak", "Double" }
local LINE_NAMES = {
	RoundWins = "라운드 승",
	Played = "매치 참가",
	Win = "매치 승",
	Streak = "연승",
	Double = "코인 2배 번들",
}

local lastRequest = -math.huge

local MatchResult = {}

-- Asks the server for "Rematch", "ToLobby" or "Leave". False when it was too soon after the last one.
function MatchResult.request(action: string): boolean
	local now = os.clock()
	if now - lastRequest < REQUEST_GAP then
		return false
	end
	local remote = Shared:WaitForChild("Remotes"):FindFirstChild("MatchRequest")
	if not remote or not remote:IsA("RemoteEvent") then
		return false
	end
	lastRequest = now
	remote:FireServer(action)
	return true
end

-- ---------------------------------------------------------------- view

local function hugLabel(parent: Instance, name: string, size: number, color: Color3, order: number): TextLabel
	return Kit.label(parent, name, size, {
		TextColor3 = color,
		LayoutOrder = order,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
	})
end

local function pairRow(parent: Instance, name: string, height: number, order: number): Frame
	return Kit.group(parent, name, { Size = UDim2.new(1, 0, 0, height), LayoutOrder = order })
end

local function sideLabel(parent: Instance, name: string, size: number, right: boolean, color: Color3?): TextLabel
	return Kit.label(parent, name, size, {
		TextColor3 = color or COLOR.Text,
		TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
	})
end

local function buildPlate(gui: Instance)
	local plate = Kit.panel(gui, "Winner")
	Kit.pad(plate, 20, 20)
	Kit.place(plate, {
		pc = { 0.3177, 1, 0, -60, 600, 174, 0.5, 1 },
		tablet = { 0.3, 1, 0, -30, 430, 131, 0.5, 1 },
		phone = { 0.264, 1, 0, -7, 330, 100, 0.5, 1 },
	})
	local slot = Kit.group(plate, "DiscSlot")
	Kit.make("UIAspectRatioConstraint", slot, { DominantAxis = Enum.DominantAxis.Height })
	local disc = Kit.newDiscView(slot)
	local info = Kit.group(plate, "Info")
	Kit.onLayout(plate, function(class)
		local left = if class == "phone" then 132 else 150
		info.Position = UDim2.fromOffset(left, 0)
		info.Size = UDim2.new(1, -left, 1, 0)
	end)
	Kit.list(info, "Y", 6, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
	local name = sideLabel(info, "Name", TEXT.Strong, false)
	name.Size = UDim2.new(1, 0, 0, 34)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local function itemRow(title: string, order: number)
		local row = Kit.group(info, title, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order })
		Kit.list(row, "X", 10, { HorizontalAlignment = Enum.HorizontalAlignment.Left })
		hugLabel(row, "Kind", TEXT.Body, COLOR.Sub, 1).Text = title
		local label = hugLabel(row, "Item", TEXT.Body, COLOR.Text, 2)
		local rarity = Kit.newRarity(row, TEXT.Small)
		rarity.frame.LayoutOrder = 3
		return function(item: any)
			label.Text = item.name
			rarity.set(item.rarity)
		end
	end
	local setDisc, setKo = itemRow("원반", 2), itemRow("KO", 3)
	return {
		frame = plate,
		turn = disc.turn,
		set = function(who: string, discItem: any, koItem: any, color: Color3)
			name.Text = who
			disc.set(discItem.look, color)
			setDisc(discItem)
			setKo(koItem)
		end,
	}
end

local function buildPanel(gui: Instance)
	local holder = Kit.group(gui, "Rewards", { Visible = false })
	Kit.place(holder, {
		pc = { 1, 0.5, -100, 0, 640, 740 },
		tablet = { 1, 0.5, -30, 0, 410, 520 },
		phone = { 1, 0.5, -6, 0, 354, 354 },
	})
	local panel = Kit.panel(holder, "Panel", { Size = UDim2.fromScale(1, 1), Active = true })
	Kit.pad(panel, 24, 20)
	Kit.list(panel, "Y", 0, { VerticalFlex = Enum.UIFlexAlignment.SpaceBetween })

	local head = pairRow(panel, "Head", 34, 1)
	sideLabel(head, "Title", TEXT.Strong, false).Text = "이번 판 코인"
	local clock = sideLabel(head, "Clock", TEXT.Small, true, COLOR.Sub)
	clock.FontFace = Kit.FONT_SUB

	local lines: { any } = {}
	for i, id in LINE_IDS do
		local row = pairRow(panel, id, 28, 1 + i)
		lines[i] = {
			id = id,
			name = sideLabel(row, "Name", TEXT.Body, false),
			coins = sideLabel(row, "Coins", TEXT.Body, true),
		}
	end

	local sum = pairRow(panel, "Total", 50, 10)
	Kit.make("Frame", sum, { Name = "Line", Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = COLOR.Line })
	local sumBody = Kit.group(sum, "Body", { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 1, -14) })
	sideLabel(sumBody, "Name", TEXT.Strong, false).Text = "합계"
	local total = Kit.newCoins(sumBody, TEXT.Strong)
	total.frame.AnchorPoint = Vector2.new(1, 0.5)
	total.frame.Position = UDim2.fromScale(1, 0.5)

	local levelRow = pairRow(panel, "Level", 50, 11)
	local levelText = pairRow(levelRow, "Text", 26, 1)
	local level = sideLabel(levelText, "Level", TEXT.Small, false)
	level.RichText = true
	local gain = sideLabel(levelText, "Gain", TEXT.Small, true, COLOR.Sub)
	gain.FontFace = Kit.FONT_SUB
	local meter = Kit.newMeter(levelRow, "Meter", 16)
	meter.frame.AnchorPoint = Vector2.new(0, 1)
	meter.frame.Position = UDim2.fromScale(0, 1)

	-- Battle pass: hidden between seasons.
	local seasonRow = pairRow(panel, "Season", 50, 12)
	local seasonText = pairRow(seasonRow, "Text", 26, 1)
	local season = sideLabel(seasonText, "Level", TEXT.Small, false)
	local seasonGain = sideLabel(seasonText, "Gain", TEXT.Small, true, COLOR.Sub)
	seasonGain.FontFace = Kit.FONT_SUB
	local seasonMeter = Kit.newMeter(seasonRow, "Meter", 16)
	seasonMeter.frame.AnchorPoint = Vector2.new(0, 1)
	seasonMeter.frame.Position = UDim2.fromScale(0, 1)
	;(seasonMeter.frame:FindFirstChild("Fill") :: Frame).BackgroundColor3 = Color3.fromRGB(190, 130, 255)

	-- The next step of the experience chain. Hidden when there is none.
	local offer = Kit.newButton(panel, "Offer", "", "Buy")
	offer.button.LayoutOrder = 13
	offer.button.Visible = false
	Kit.onLayout(offer.button, function()
		offer.button.Size = UDim2.new(1, 0, 0, Kit.touch(50))
	end)

	local buttons = pairRow(panel, "Buttons", 56, 14)
	local rematch = Kit.newButton(buttons, "Rematch", "재대결", "Main")
	rematch.button.Size = UDim2.new(0.5, -8, 1, 0)
	rematch.button.Modal = true -- keeps the mouse free while the panel is up
	local lobby = Kit.newButton(buttons, "Lobby", "로비로", "Second")
	lobby.button.AnchorPoint = Vector2.new(1, 0)
	lobby.button.Position = UDim2.fromScale(1, 0)
	lobby.button.Size = UDim2.new(0.5, -8, 1, 0)
	rematch.button.NextSelectionRight = lobby.button
	lobby.button.NextSelectionLeft = rematch.button
	Kit.onLayout(buttons, function()
		buttons.Size = UDim2.new(1, 0, 0, Kit.touch(56))
	end)

	return {
		holder = holder,
		panel = panel,
		clock = clock,
		lines = lines,
		total = total,
		level = level,
		gain = gain,
		meter = meter,
		season = { row = seasonRow, level = season, gain = seasonGain, meter = seasonMeter },
		offer = offer,
		rematch = rematch,
		lobby = lobby,
	}
end

-- Everything on screen, hidden. `parent` is the PlayerGui.
function MatchResult.build(parent: Instance)
	-- Shade behind the panel only, so the winner on the left stays bright.
	local back = Kit.newScreen("MatchResultShade", 19, Enum.ScreenInsets.None)
	local shade = Kit.dim(back, 0)
	Kit.make("UIGradient", shade, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.7, 0.45),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
	})
	back.Enabled = false

	local gui = Kit.newScreen("MatchResult", 20)
	gui.Enabled = false
	local title = Kit.label(gui, "Title", 88)
	Kit.edge(title)
	Kit.place(title, {
		pc = { 0.3177, 0, 0, 74, 700, 115, 0.5, 0 },
		tablet = { 0.3, 0, 0, 50, 380, 80, 0.5, 0 },
		phone = { 0.297, 0, 0, 2, 220, 60, 0.5, 0 },
	})
	Kit.onLayout(title, function(class)
		title.TextSize = Kit.textSize(if class == "phone" then TEXT.Huge else 88)
	end)
	local final = Kit.label(gui, "Score", TEXT.Title, { RichText = true })
	Kit.edge(final)
	Kit.place(final, {
		pc = { 0.3177, 0, 0, 190, 700, 50, 0.5, 0 },
		tablet = { 0.3, 0, 0, 130, 380, 36, 0.5, 0 },
		phone = { 0.297, 0, 0, 62, 220, 30, 0.5, 0 },
	})
	local left = Kit.label(gui, "Left", TEXT.Body, { Text = "상대가 나갔어요", Visible = false })
	Kit.edge(left)
	Kit.place(left, {
		pc = { 0.3177, 0, 0, 238, 700, 32, 0.5, 0 },
		tablet = { 0.3, 0, 0, 165, 380, 26, 0.5, 0 },
		phone = { 0.297, 0, 0, 91, 220, 22, 0.5, 0 },
	})
	local plate = buildPlate(gui)
	local panel = buildPanel(gui)
	back.Parent = parent
	gui.Parent = parent
	return { back = back, gui = gui, title = title, final = final, left = left, plate = plate, panel = panel }
end

export type Winner = {
	word: string,
	color: Color3,
	mine: number,
	theirs: number,
	name: string,
	disc: any,
	ko: any,
	teamColor: Color3,
}

function MatchResult.drawWinner(refs: any, winner: Winner)
	refs.title.Text = winner.word
	refs.title.TextColor3 = winner.color
	refs.final.Text = string.format(
		'<font color="#%s">%d</font> : <font color="#%s">%d</font>',
		COLOR.Mine:ToHex(),
		winner.mine,
		COLOR.Enemy:ToHex(),
		winner.theirs
	)
	refs.plate.set(winner.name, winner.disc, winner.ko, winner.teamColor)
end

local function numberOr(value: any, default: number): number
	return if type(value) == "number" and value == value then value else default
end

-- Levels gained in this match. `before` is the level seen before it, nil when unknown.
local function levelsGained(xp: any, before: number?): number
	local gained = if before then numberOr(xp.level, 1) - before else 0
	-- Less progress in the level than was just earned: the level began in this match.
	local crossed = numberOr(xp.inLevel, 0) < numberOr(xp.gain, 0)
	return math.max(gained, if crossed then 1 else 0)
end

-- Coins and level from the MatchResult payload. Missing lines are drawn as a dash.
function MatchResult.drawRewards(panel: any, data: any, levelBefore: number?)
	local byId: { [string]: any } = {}
	local filled = false
	if type(data) == "table" and type(data.lines) == "table" then
		for _, line in data.lines do
			if type(line) == "table" and type(line.id) == "string" then
				byId[line.id] = line
				filled = true
			end
		end
	end
	local total = if type(data) == "table" then numberOr(data.total, 0) else 0
	for _, view in panel.lines do
		local line = byId[view.id]
		local coins = line and numberOr(line.coins, 0) or 0
		local count = line and numberOr(line.count, 0) or 0
		local name: string = (LINE_NAMES :: any)[view.id]
		if view.id == "RoundWins" and count > 0 then
			name ..= " " .. count
		elseif view.id == "Streak" and count > 0 then
			name = count .. name
		end
		local dim = view.id == "Double" and not (type(data) == "table" and data.doubled == true)
		if dim then
			coins = total -- what the pass would have added; it doubles the match coins
			name ..= "이 있으면"
		end
		view.name.Text = name
		view.coins.Text = if coins > 0 then "+" .. Kit.comma(coins) else NONE
		local color = if dim then COLOR.Faint else COLOR.Text
		view.name.TextColor3, view.coins.TextColor3 = color, color
	end
	panel.total.set(if filled or total > 0 then "+" .. Kit.comma(total) else NONE)

	local xp: any = if type(data) == "table" and type(data.xp) == "table" then data.xp else {}
	local inLevel, toNext = numberOr(xp.inLevel, 0), math.max(1, numberOr(xp.toNext, 100))
	local levelText = string.format("레벨 %d", numberOr(xp.level, 1))
	local gained = levelsGained(xp, levelBefore)
	if gained > 0 then
		levelText ..= string.format(
			' · <font color="#%s">레벨 업! 코인 +%s, 상자 +%d</font>',
			COLOR.Coin:ToHex(),
			Kit.comma(gained * Config.Reward.LevelUp),
			gained
		)
	end
	panel.level.Text = levelText
	panel.gain.Text = string.format("+%d 경험치 · %d/%d", numberOr(xp.gain, 0), inLevel, toNext)
	panel.meter.set(inLevel / toNext)

	local pass: any = if type(data) == "table" and type(data.season) == "table" then data.season else nil
	panel.season.row.Visible = pass ~= nil
	if pass then
		local at, need = numberOr(pass.inLevel, 0), math.max(1, numberOr(pass.toNext, 100))
		panel.season.level.Text = string.format("배틀 패스 레벨 %d", numberOr(pass.level, 0))
		panel.season.gain.Text = string.format("+%d XP · %d/%d", numberOr(pass.gain, 0), at, need)
		panel.season.meter.set(at / need)
	end
end

-- `agreed` of `humans` want a rematch; `mine` is my own answer. `alone`: the other team has left the game.
function MatchResult.drawRematch(panel: any, agreed: number, humans: number, mine: boolean, alone: boolean?)
	if alone then
		panel.rematch.set("상대 없음", "Off")
		return
	end
	-- Alone against bots there is nobody to wait for, so no count.
	local text = if humans > 1 then string.format("재대결 %d/%d", agreed, humans) else "재대결"
	panel.rematch.set(text, if mine then "Off" else "Main")
end

-- Slides the panel in and lets the lines appear from the top.
function MatchResult.openPanel(panel: any)
	panel.panel.Position = UDim2.fromOffset(0, 60)
	panel.holder.Visible = true
	TweenService:Create(panel.panel, Kit.SLIDE, { Position = UDim2.fromOffset(0, 0) }):Play()
	for i, view in panel.lines do
		for _, label in { view.name, view.coins } do
			label.TextTransparency = 1
			local info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.15 + i * LINE_DELAY)
			TweenService:Create(label, info, { TextTransparency = 0 }):Play()
		end
	end
end

-- ---------------------------------------------------------------- state

local function numberAttribute(inst: Instance, name: string): number
	return numberOr(inst:GetAttribute(name), 0)
end

-- Name and cosmetics of a participant. The equipped ids are on the Player, or on the bot model.
function MatchResult.describe(match: Folder, slot: number, mySlot: number): (string, any, any)
	local id = MatchState.idOf(match, slot)
	local owner: Instance? = MatchState.getPlayer(id)
	local name = "상대"
	if owner then
		name = (owner :: Player).DisplayName
	else
		local root: BasePart? = MatchState.getRoot(id)
		owner = root and root.Parent
		if owner then
			local humanoid = owner:FindFirstChildOfClass("Humanoid")
			name = if humanoid and humanoid.DisplayName ~= "" then humanoid.DisplayName else owner.Name
		end
	end
	if slot == mySlot then
		name = "나"
	end
	return name,
		Cosmetics.get("Disc", owner and owner:GetAttribute("EquipDisc")),
		Cosmetics.get("KO", owner and owner:GetAttribute("EquipKO"))
end

local function readWinner(match: Folder, slot: number): Winner
	local myTeam = MatchState.teamOf(match, slot)
	local winner = numberAttribute(match, "Winner")
	local shown = Camera.showcaseSlot(match, slot)
	local name, disc, ko = MatchResult.describe(match, shown, slot)
	return {
		word = if winner == 0 then "무승부" elseif winner == myTeam then "승리" else "패배",
		color = if winner == 0 then COLOR.Text elseif winner == myTeam then COLOR.Win else COLOR.Lose,
		mine = numberAttribute(match, "Score" .. myTeam),
		theirs = numberAttribute(match, "Score" .. (3 - myTeam)),
		name = name,
		disc = disc,
		ko = ko,
		teamColor = if MatchState.teamOf(match, shown) == myTeam then COLOR.Mine else COLOR.Enemy,
	}
end

-- The name tag over the head lies on the score, and the winner card says the name anyway.
local untagged: { [Humanoid]: Enum.HumanoidDisplayDistanceType } = {}

local function hideNameTags(match: Folder)
	for slot = 1, MatchState.MAX_SLOTS do
		local root: BasePart? = MatchState.getRoot(MatchState.idOf(match, slot))
		local character = root and root.Parent
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and not untagged[humanoid] then
			untagged[humanoid] = humanoid.DisplayDistanceType
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
	end
end

local function showNameTags()
	for humanoid, before in untagged do
		humanoid.DisplayDistanceType = before
	end
	table.clear(untagged)
end

local started = false
local shownMatch: Folder? = nil
local startedAt = 0 -- server clock
local panelOpen = false
local payload: any = nil
local payloadDrawn = false
local levelBefore: number? = nil -- level attribute before the result stage
local nextPoll = 0
local shownSeconds = -1
local angle = 0

local function close(refs: any)
	shownMatch = nil
	panelOpen = false
	payload = nil -- the match name stays the same in a rematch
	showNameTags()
	if Kit.holdsSelection(refs.gui) then
		GuiService.SelectedObject = nil
	end
	refs.gui.Enabled = false
	refs.back.Enabled = false
	refs.panel.holder.Visible = false
	GuiService.TouchControlsEnabled = true
end

local function open(refs: any, match: Folder, slot: number)
	shownMatch = match
	panelOpen = false
	payloadDrawn = false
	shownSeconds = -1
	nextPoll = 0
	local at = numberAttribute(match, "ResultAtClock")
	startedAt = if at > 0 then at else Workspace:GetServerTimeNow()
	MatchResult.drawWinner(refs, readWinner(match, slot))
	refs.panel.holder.Visible = false
	refs.back.Enabled = false
	refs.gui.Enabled = true
	hideNameTags(match)
	GuiService.TouchControlsEnabled = false -- nobody walks here, and the stick would lie under the winner card
	Kit.popIn(refs.title)
end

local function poll(refs: any, match: Folder, slot: number)
	local agreed, humans = 0, 0
	local myTeam = MatchState.teamOf(match, slot)
	local alone = true
	for i = 1, MatchState.MAX_SLOTS do
		local id = MatchState.idOf(match, i)
		if id ~= 0 and MatchState.teamOf(match, i) ~= myTeam then
			alone = false
		end
		if id ~= 0 and MatchState.getPlayer(id) then
			humans += 1
			if match:GetAttribute("Rematch" .. i) == true then
				agreed += 1
			end
		end
	end
	refs.left.Visible = alone
	MatchResult.drawRematch(refs.panel, agreed, humans, match:GetAttribute("Rematch" .. slot) == true, alone)

	-- A gamepad needs a selected button to start from.
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and not GuiService.MenuIsOpen then
		local selected = GuiService.SelectedObject
		if not selected or not selected.Selectable or not Kit.holdsSelection(refs.gui) then
			local rematch = refs.panel.rematch.button
			GuiService.SelectedObject = if rematch.Selectable then rematch else refs.panel.lobby.button
		end
	end
end

local offered: any = nil

local function drawOffer(refs: any)
	offered = Growth.nextStep(Growth.read())
	refs.panel.offer.button.Visible = offered ~= nil
	if offered then
		local product = offered
		local function write()
			refs.panel.offer.set(`다음 단계: {product.name} · {Growth.priceText(product)}`)
		end
		write()
		Growth.price(product, write)
	end
end

local function update(refs: any, dt: number)
	local match, slot = Arena.current()
	if not match or not slot or match:GetAttribute("Phase") ~= "Result" then
		if shownMatch then
			close(refs)
		end
		local level = Players.LocalPlayer:GetAttribute("Level")
		levelBefore = if type(level) == "number" then level else nil
		return
	end
	if match ~= shownMatch then
		open(refs, match, slot)
	end
	angle = (angle + dt * DISC_TURN) % (2 * math.pi)
	refs.plate.turn(angle)

	local now = Workspace:GetServerTimeNow()
	if os.clock() >= nextPoll then
		nextPoll = os.clock() + POLL
		poll(refs, match, slot)
	end
	if not panelOpen then
		if now - startedAt < Config.ResultShowcaseTime then
			return
		end
		panelOpen = true
		MatchResult.drawRewards(refs.panel, nil)
		drawOffer(refs)
		refs.back.Enabled = true
		MatchResult.openPanel(refs.panel)
	end
	if payload and not payloadDrawn and payload.matchName == match.Name then
		payloadDrawn = true
		MatchResult.drawRewards(refs.panel, payload, levelBefore)
	end
	local endsAt = numberAttribute(match, "ResultEndsAtClock")
	local seconds = if endsAt > 0 then math.max(0, math.ceil(endsAt - now)) else 0
	if seconds ~= shownSeconds then
		shownSeconds = seconds
		refs.panel.clock.Text = if endsAt > 0 then string.format("%d초 뒤 로비로", seconds) else ""
	end
end

function MatchResult.start()
	if started then
		return
	end
	started = true
	local refs = MatchResult.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	refs.panel.rematch.onPress(function()
		MatchResult.request("Rematch")
	end)
	refs.panel.offer.onPress(function()
		if offered then
			Growth.prompt(offered.key)
		end
	end)
	Growth.observe(function()
		if panelOpen then
			drawOffer(refs)
		end
	end)
	refs.panel.lobby.onPress(function()
		MatchResult.request("ToLobby")
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		update(refs, dt)
	end)

	local remote = Shared:WaitForChild("Remotes"):WaitForChild("MatchResult") :: RemoteEvent
	remote.OnClientEvent:Connect(function(data: any)
		if type(data) == "table" then
			payload = data
			payloadDrawn = false
		end
	end)
end

return MatchResult
