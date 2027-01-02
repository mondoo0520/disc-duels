--!strict
-- Fight HUD: score strip, notice line, countdown, round result with its reason, PC ability row, crosshair,
-- ally marker and the arrows to the opponents (Hud.Rivals).
-- Practice uses the same strip with a leave button, and so does a match with nobody but bots. The match result screen is UI.MatchResult.
-- No shop buttons or purchase prompts here: nothing is sold on the fight screen.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics"))
local LongValue = (require :: any)(Shared:WaitForChild("LongValue"))
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local MatchResult = require(script.Parent:WaitForChild("MatchResult")) :: any
local PracticeFeedback = require(script.Parent:WaitForChild("PracticeFeedback")) :: any
local Rivals = require(script:WaitForChild("Rivals")) :: any
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any
local UiKeys = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("UiKeys")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local NOTICE_TIME = 2.5
local ROUND_NOTICE_TIME = 1.5 -- round notices stay through the countdown and this long after it
local SCORE_DELAY = 0.5 -- the strip changes this long after the result word appears
local POLL = 0.1 -- faces, KO marks and the ally marker
local LEAVE_KEY = Enum.KeyCode.X -- the mouse is locked in practice, so the button also has a key
local LEAVE_PAD = Enum.KeyCode.DPadDown
local LEAVE_AGAIN = 5 -- seconds for the second press that leaves a match
local LEAVE_NOTE = "한 번 더 누르면 나가요. 이 판은 진 걸로 돼요"
local SUDDEN_NOTE = "원반이 더 빨라지고 더 많이 튕겨요"
local RULE_NOTE = string.format("원반으로 맞혀요 · %d점 먼저 따면 승리", Config.WinScore)
local CLOCK_NOTE = "가운데 숫자가 0이 되면 서든데스"
local LOST_NOTE = "원반에 맞으면 아웃! 받아치거나 대시로 피해요"
local VIEW_NOTE = "매치에서는 카메라가 저절로 고정돼요 · Shift는 스킬"
local OUT_NOTE = "아웃! 이번 라운드는 팀원을 지켜봐요"

-- A knockout as the round result tells it.
export type Ko = {
	slot: number, -- who is out
	bySlot: number, -- whose hit it was
	bounces: number,
	parried: boolean, -- the disc was sent back, not thrown
	effect: any, -- cosmetics entry
}

-- What is on screen. Reused every frame; `draw` writes only what changed.
export type View = {
	strip: boolean,
	practice: boolean,
	tutorial: boolean, -- UI.Tutorial has the top of the screen, with its own way out
	mine: number,
	theirs: number,
	timer: string,
	sudden: boolean,
	notice: string,
	countdown: string,
	word: string,
	wordColor: Color3,
	cause: string, -- under the word: how the disc got there
	effect: string, -- under the cause: the KO effect, when it is not the default one
	rarity: string,
	leave: string, -- text of the leave button, "" hides it
	leaveSure: boolean, -- the next press leaves
	status: boolean,
	viewNote: boolean, -- mouse only: what the camera and Shift do in a match
	crosshair: boolean,
}

local Hud = {}

function Hud.newView(): View
	return {
		strip = false,
		practice = false,
		tutorial = false,
		mine = 0,
		theirs = 0,
		timer = "",
		sudden = false,
		notice = "",
		countdown = "",
		word = "",
		wordColor = COLOR.Text,
		cause = "",
		effect = "",
		rarity = "Default",
		leave = "",
		leaveSure = false,
		status = false,
		viewNote = false,
		crosshair = false,
	}
end

-- ---------------------------------------------------------------- building

local function buildSide(strip: Frame, name: string, right: boolean, color: Color3)
	local side = Kit.group(strip, name)
	Kit.pad(side, 10)
	Kit.list(side, "X", 8, {
		HorizontalAlignment = if right then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left,
	})
	local faces = {}
	for i = 1, 2 do
		local face = Kit.newFace(side, 50)
		-- The first one (me) is on the outside.
		face.frame.LayoutOrder = if right then 10 - i else i
		face.set(0, color)
		faces[i] = face
	end
	local score = Kit.label(side, "Score", 48, {
		TextColor3 = color,
		LayoutOrder = 5,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
	})
	return { side = side, faces = faces, score = score }
end

local function buildStrip(gui: Instance)
	local strip = Kit.panel(gui, "Score", { Visible = false })
	Kit.place(strip, {
		pc = { 0.5, 0, 0, 11, 365, 81 },
		tablet = { 0.5, 0, 0, 9, 270, 54 },
		phone = { 0.5, 0, 0, 4, 220, 40 },
	})
	local alarm = Kit.stroke(strip, COLOR.Sudden, 2)
	alarm.Enabled = false
	local mine = buildSide(strip, "Mine", false, COLOR.Mine)
	local theirs = buildSide(strip, "Theirs", true, COLOR.Enemy)
	local timer = Kit.label(strip, "Timer", 40)
	return { frame = strip, alarm = alarm, mine = mine, theirs = theirs, timer = timer }
end

-- Under the round result word: a chip with the reason, and a small line with the KO effect.
local function buildCause(gui: Instance)
	local chip = Kit.panel(gui, "Cause", {
		Visible = false,
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(0.5, 0),
	})
	Kit.pad(chip, 18)
	local label = Kit.label(chip, "Label", TEXT.Strong, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
	})
	local line = Kit.group(gui, "KoEffect", {
		Visible = false,
		AutomaticSize = Enum.AutomaticSize.X,
		AnchorPoint = Vector2.new(0.5, 0),
	})
	Kit.list(line, "X", 8)
	local dot = Kit.make("Frame", line, { Name = "Rarity", Size = UDim2.fromOffset(12, 12), LayoutOrder = 1 })
	Kit.round(dot, UDim.new(0.5, 0))
	local effect = Kit.label(line, "Label", TEXT.Small, {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
	})
	Kit.edge(effect)
	Kit.onLayout(chip, function(class)
		local y = if class == "phone" then 0.507 else 0.457
		chip.Position = UDim2.fromScale(0.5, y)
		chip.Size = UDim2.fromOffset(0, 52)
		line.Position = UDim2.new(0.5, 0, y, 60)
		line.Size = UDim2.fromOffset(0, 30)
	end)
	return { frame = chip, label = label, line = line, dot = dot, effect = effect }
end

function Hud.build(parent: Instance)
	local gui = Kit.newScreen("Hud", 10)
	local strip = buildStrip(gui)

	local notice = Kit.label(gui, "Notice", TEXT.Strong, { Visible = false })
	Kit.edge(notice)
	Kit.place(notice, {
		pc = { 0.5, 0, 0, 104, 600, 44 },
		tablet = { 0.5, 0, 0, 70, 440, 32 },
		phone = { 0.5, 0, 0, 47, 300, 26 },
	})

	local countdown = Kit.label(gui, "Countdown", 120, { Visible = false })
	Kit.edge(countdown)
	Kit.place(countdown, { pc = { 0.5, 0.5, 0, 0, 230, 130 }, phone = { 0.5, 0.5, 0, 0, 120, 60 } })
	Kit.onLayout(countdown, function(class)
		countdown.TextSize = Kit.textSize(if class == "phone" then 60 else 90)
	end)
	local word = Kit.label(gui, "Result", 76, { Visible = false })
	Kit.edge(word)
	Kit.place(word, {
		pc = { 0.5, 0.4065, 0, 0, 480, 98 },
		tablet = { 0.5, 0.4065, 0, 0, 369, 75 },
		phone = { 0.5, 0.417, 0, 0, 300, 60 },
	})
	local cause = buildCause(gui)

	-- Keyboard and gamepad only. The touch buttons show the same on a phone.
	local status = Kit.group(gui, "Status", { Visible = false })
	Kit.place(status, {
		pc = { 0.5, 1, 0, -16, 315, 97 },
		tablet = { 0.5, 1, 0, -12, 240, 74 },
		phone = { 0.5, 1, 0, -8, 202, 62 },
	})
	local abilities = {}
	for i, kind in Kit.KINDS do
		local cell = Kit.newAbility(kind, status, UDim.new(0.18, 0))
		cell.frame.AnchorPoint = Vector2.new((i - 1) / 2, 0)
		cell.frame.Position = UDim2.fromScale((i - 1) / 2, 0)
		cell.frame.Size = UDim2.fromScale(1, 1)
		cell.frame.SizeConstraint = Enum.SizeConstraint.RelativeYY
		abilities[i] = cell
	end

	local viewNote = Kit.label(gui, "ViewNote", TEXT.Body, { Visible = false, Text = VIEW_NOTE })
	Kit.edge(viewNote)
	Kit.fit(viewNote, Kit.textSize(TEXT.Body))
	Kit.place(viewNote, {
		pc = { 0.5, 1, 0, -128, 700, 34 },
		tablet = { 0.5, 1, 0, -96, 560, 28 },
		phone = { 0.5, 1, 0, -74, 420, 22 },
	})

	local leave = Kit.newButton(gui, "Leave", "나가기", "Second")
	leave.button.Visible = false
	leave.button.Selectable = false -- the pad has its own key, A must stay the jump button
	Kit.place(leave.button, {
		pc = { 0.5, 0, 195, 23, 210, 56, 0, 0 },
		tablet = { 0.5, 0, 145, 14, 120, 44, 0, 0 },
		phone = { 0.5, 0, 118, 2, 100, 44, 0, 0 },
	})
	Kit.onLayout(leave.button, function()
		leave.button.Size = UDim2.fromOffset(leave.button.Size.X.Offset, Kit.touch(56))
	end)

	-- The aim ray leaves the true center of the viewport, so this one ignores every inset.
	local center = Kit.newScreen("Crosshair", 9, Enum.ScreenInsets.None)
	local dim = Kit.dim(center, 0.62)
	dim.Visible = false
	local crosshair = Kit.newCrosshair(center)

	-- Ally marker over the head in 2v2.
	local ally = Instance.new("BillboardGui")
	ally.Name = "AllyMarker"
	ally.ResetOnSpawn = false
	ally.AlwaysOnTop = true
	ally.Size = UDim2.fromOffset(26, 18)
	ally.StudsOffsetWorldSpace = Vector3.new(0, 3.8, 0)
	ally.Enabled = false
	Kit.tint(Kit.icon(ally, "Down", { Size = UDim2.fromScale(1, 1) }), COLOR.Mine)

	center.Parent = parent
	gui.Parent = parent
	ally.Parent = parent

	local refs = {
		gui = gui,
		center = center,
		strip = strip,
		notice = notice,
		countdown = countdown,
		word = word,
		cause = cause,
		dim = dim,
		crosshair = crosshair,
		status = status,
		viewNote = viewNote,
		abilities = abilities,
		leave = leave,
		ally = ally,
		pointAt = Rivals.build(center),
		shown = {} :: { [string]: any },
	}
	Hud.setSize(refs, 1)
	return refs
end

-- One or two faces per side.
function Hud.setSize(refs: any, perSide: number)
	for _, side in { refs.strip.mine, refs.strip.theirs } do
		for i, face in side.faces do
			local size = if perSide > 1 then 36 else 50
			face.frame.Size = UDim2.fromOffset(size, size)
			face.frame.Visible = i <= perSide
		end
	end
end

-- ---------------------------------------------------------------- drawing

local function isNew(shown: { [string]: any }, key: string, value: any): boolean
	if shown[key] == value then
		return false
	end
	shown[key] = value
	return true
end

function Hud.draw(refs: any, view: View)
	local shown = refs.shown
	local strip = refs.strip
	local stripOn = view.strip and not view.tutorial
	if isNew(shown, "strip", stripOn) then
		strip.frame.Visible = stripOn
	end
	if isNew(shown, "leave", view.leave) then
		refs.leave.button.Visible = view.leave ~= ""
		if view.leave ~= "" then
			refs.leave.set(view.leave, if view.leaveSure then "Main" else "Second")
		end
	end
	if isNew(shown, "practice", view.practice) then
		strip.mine.side.Visible = not view.practice
		strip.theirs.side.Visible = not view.practice
	end
	if isNew(shown, "mine", view.mine) then
		strip.mine.score.Text = tostring(view.mine)
	end
	if isNew(shown, "theirs", view.theirs) then
		strip.theirs.score.Text = tostring(view.theirs)
	end
	if isNew(shown, "timer", view.timer) then
		strip.timer.Text = view.timer
	end
	local timerSize = if view.sudden then 22 elseif view.practice then TEXT.Strong else 40
	if isNew(shown, "timerSize", timerSize) then
		strip.timer.TextSize = Kit.textSize(timerSize)
	end
	if isNew(shown, "sudden", view.sudden) then
		strip.timer.TextColor3 = if view.sudden then COLOR.Sudden else COLOR.Text
		strip.alarm.Enabled = view.sudden
	end
	if isNew(shown, "notice", view.notice) then
		refs.notice.Text = view.notice
		refs.notice.Visible = view.notice ~= ""
	end
	if isNew(shown, "countdown", view.countdown) then
		refs.countdown.Text = view.countdown
		refs.countdown.Visible = view.countdown ~= ""
		if view.countdown ~= "" then
			Kit.popIn(refs.countdown)
		end
	end
	if isNew(shown, "word", view.word) then
		refs.word.Text = view.word
		refs.word.TextColor3 = view.wordColor
		refs.word.Visible = view.word ~= ""
		refs.dim.Visible = view.word ~= ""
		if view.word ~= "" then
			Kit.popIn(refs.word)
		end
	end
	local cause = if view.word ~= "" then view.cause else ""
	if isNew(shown, "cause", cause) then
		refs.cause.label.Text = cause
		refs.cause.frame.Visible = cause ~= ""
	end
	local effect = if view.word ~= "" then view.effect else ""
	if isNew(shown, "effect", effect) then
		refs.cause.effect.Text = effect
		refs.cause.dot.BackgroundColor3 = (Kit.RARITY[view.rarity] or Kit.RARITY.Default).color
		refs.cause.line.Visible = effect ~= ""
	end
	if isNew(shown, "status", view.status) then
		refs.status.Visible = view.status
	end
	if isNew(shown, "viewNote", view.viewNote) then
		refs.viewNote.Visible = view.viewNote
	end
	if isNew(shown, "crosshair", view.crosshair) then
		refs.crosshair.Visible = view.crosshair
	end
end

-- ---------------------------------------------------------------- match state

local started = false
local view = Hud.newView()
local currentMatch: Folder? = nil
local roundId: number? = nil
local startMine, startTheirs = 0, 0 -- score when the round began
local endedRound: number? = nil
local endedAt = 0
local ko: Ko? = nil
local leaveUntil = 0 -- a press before this leaves the match
local NOBODY: { BasePart } = {}
local rivals = NOBODY
local wasSudden = false
local noticeUntil = 0
local nextPoll = 0
local listHidden = false
local mayLeave = false
local parryQuest: any = nil -- the starter quest of practice while its coins are not paid yet

local function numberAttribute(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function setNotice(text: string, seconds: number?)
	view.notice = text
	noticeUntil = os.clock() + (seconds or NOTICE_TIME)
end

-- The round result word is up: the fight controls are hidden.
function Hud.isResultShown(): boolean
	return view.word ~= ""
end

-- The knockout of `slot`, or nil when that slot was not knocked out.
-- A forced KO has no attacker and shows the default effect.
local function koOf(match: Folder, slot: number): Ko?
	local id = MatchState.idOf(match, slot)
	local root: BasePart? = if id ~= 0 then MatchState.getRoot(id) else nil
	if not root or root:GetAttribute("KO") ~= true then
		return nil
	end
	local bySlot = numberAttribute(root, "KOBySlot")
	local attacker = if bySlot >= 1 and bySlot <= MatchState.MAX_SLOTS then MatchState.idOf(match, bySlot) else 0
	local owner: Instance? = nil
	if attacker ~= 0 then
		owner = MatchState.getPlayer(attacker)
		if not owner then
			local attackerRoot: BasePart? = MatchState.getRoot(attacker)
			owner = attackerRoot and attackerRoot.Parent
		end
	end
	return {
		slot = slot,
		bySlot = bySlot,
		bounces = numberAttribute(root, "KOBounces"),
		parried = root:GetAttribute("KOParried") == true,
		effect = Cosmetics.get("KO", owner and owner:GetAttribute("EquipKO")),
	}
end

-- The knockout that tells how `losingTeam` lost the round: mine if I was hit, else a teammate's.
function Hud.knockout(match: Folder, losingTeam: number, mySlot: number): Ko?
	if MatchState.teamOf(match, mySlot) == losingTeam then
		local mine = koOf(match, mySlot)
		if mine then
			return mine
		end
	end
	for slot = 1, MatchState.MAX_SLOTS do
		if MatchState.teamOf(match, slot) == losingTeam then
			local other = koOf(match, slot)
			if other then
				return other
			end
		end
	end
	return nil
end

-- One line on how the disc got there, so a lost round teaches something. `won`: my team made the hit.
function Hud.causeText(what: Ko, mySlot: number, won: boolean): string
	if what.bySlot == 0 then
		return ""
	end
	local who = if (if won then what.bySlot else what.slot) == mySlot then "" else "팀원이 "
	local bounced = if what.bounces > 0 then string.format("%d번 튕", what.bounces) else ""
	if won then
		if what.parried then
			return who .. (if bounced ~= "" then "받아친 원반을 " .. bounced .. "겨서 맞혔어요!" else "원반을 받아쳐서 맞혔어요!")
		end
		return who .. (if bounced ~= "" then bounced .. "겨서 맞혔어요!" else "바로 맞혔어요!")
	end
	local disc = if bounced ~= "" then bounced .. "긴" else "똑바로 날아온"
	if what.parried then
		disc = if bounced ~= "" then "상대가 받아쳐서 " .. disc else "상대가 받아친"
	end
	return who .. disc .. " 원반에 맞았어요"
end

-- "" for the default effect: only what somebody picked is worth a line.
function Hud.effectText(what: Ko, mySlot: number, won: boolean): string
	if what.bySlot == 0 or what.effect.rarity == "Default" then
		return ""
	end
	local whose = if not won then "상대" elseif what.bySlot == mySlot then "내" else "팀원"
	return string.format("%s KO 이펙트 · %s", whose, what.effect.name)
end

local function drawFace(match: Folder, face: any, slot: number, color: Color3): BasePart?
	local id = MatchState.idOf(match, slot)
	local root: BasePart? = MatchState.getRoot(id)
	face.set(id, color)
	face.setOut(root ~= nil and root:GetAttribute("KO") == true)
	return root
end

local function pollPeople(refs: any, match: Folder, mySlot: number, myTeam: number)
	drawFace(match, refs.strip.mine.faces[1], mySlot, COLOR.Mine)
	local mine, theirs = 1, 0
	local allyRoot: BasePart? = nil
	rivals = {}
	for slot = 1, MatchState.MAX_SLOTS do
		local team = MatchState.teamOf(match, slot)
		if slot ~= mySlot and MatchState.idOf(match, slot) ~= 0 and (team == 1 or team == 2) then
			if team == myTeam and mine < 2 then
				mine += 1
				allyRoot = drawFace(match, refs.strip.mine.faces[mine], slot, COLOR.Mine)
			elseif team ~= myTeam and theirs < 2 then
				theirs += 1
				local root = drawFace(match, refs.strip.theirs.faces[theirs], slot, COLOR.Enemy)
				if root and root:GetAttribute("KO") ~= true then
					table.insert(rivals, root)
				end
			end
		end
	end
	-- Someone who left the match has no slot any more: an empty face, crossed out.
	for side, count in { [refs.strip.mine] = mine, [refs.strip.theirs] = theirs } do
		for i = count + 1, #side.faces do
			side.faces[i].set(0, if side == refs.strip.mine then COLOR.Mine else COLOR.Enemy)
			side.faces[i].setOut(true)
		end
	end
	local perSide = if match:GetAttribute("Mode") == "2v2" then 2 else math.max(mine, theirs)
	if refs.shown.perSide ~= perSide then
		refs.shown.perSide = perSide
		Hud.setSize(refs, perSide)
	end
	refs.ally.Adornee = allyRoot
	refs.ally.Enabled = allyRoot ~= nil
		and allyRoot:GetAttribute("KO") ~= true
		and match:GetAttribute("Phase") ~= "Result"
end

-- The default player list would sit over the arena, and in the lobby over the bot signs.
-- The people of the server are still in the Roblox menu.
local function hidePlayerList()
	if not listHidden then
		listHidden = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, false)
	end
end

-- What to do in practice, said on the screen itself: the quest list is hidden here.
local function practiceHint(refs: any): string
	local wrong = PracticeFeedback.text(Arena.localRoot())
	if parryQuest and parryQuest.progress >= parryQuest.goal then
		return "미션 완료! 나가면 코인을 받아요"
	elseif wrong ~= "" then
		return wrong
	end
	local how = "원반이 날아오면 받아치기 버튼"
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		local cell = refs.abilities[table.find(Kit.KINDS, "Parry")]
		how = string.format("받아치기는 %s! 원반이 날아오면 눌러요", cell.key.Text)
	end
	return how
end

local function watchParryQuest()
	LongValue.observe(Players.LocalPlayer, "Quests", function(text: string?)
		parryQuest = nil
		local ok, data = pcall(HttpService.JSONDecode, HttpService, text or "{}")
		local starter = if ok and type(data) == "table" then data.starter else nil
		for _, entry in if type(starter) == "table" then starter else {} do
			if entry.id == "starter_parry" and not entry.claimed then
				parryQuest = entry
			end
		end
	end)
end

local function readRound(match: Folder, id: number, mine: number, theirs: number)
	local serverNow = Workspace:GetServerTimeNow()
	local untilLive = numberAttribute(match, "LiveAtClock") - serverNow
	if id ~= roundId then
		roundId = id
		startMine, startTheirs = mine, theirs
		ko = nil
		wasSudden = false
		local hold = math.max(0, untilLive) + ROUND_NOTICE_TIME
		if view.practice then
			view.notice = ""
		elseif mine == Config.WinScore - 1 or theirs == Config.WinScore - 1 then
			setNotice("매치 포인트", hold)
		elseif mine + theirs == 0 then
			setNotice(RULE_NOTE, hold)
		elseif mine + theirs == 1 then
			setNotice(CLOCK_NOTE, hold)
		end
	end
	if untilLive > 0 then
		startMine, startTheirs = mine, theirs
		if untilLive <= Config.Countdown then
			view.countdown = tostring(math.ceil(untilLive))
		end
	end
	-- The new score may arrive before the phase does. It is shown with the round result.
	view.mine, view.theirs = startMine, startTheirs

	if not view.practice then
		local untilSudden = numberAttribute(match, "SuddenAtClock") - serverNow
		view.sudden = untilSudden <= 0
		view.timer = if view.sudden
			then "서든데스"
			else tostring(math.ceil(math.min(untilSudden, Config.SuddenDeathAfter)))
		if view.sudden and not wasSudden then
			setNotice(SUDDEN_NOTE)
		end
		wasSudden = view.sudden
	end
	local root = Arena.localRoot()
	local out = root ~= nil and root:GetAttribute("KO") == true
	view.crosshair = untilLive <= 0 and root ~= nil and not out
	view.viewNote = mine + theirs == 0
		and untilLive > -ROUND_NOTICE_TIME
		and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		and match:GetAttribute("Tutorial") ~= true
	if out and untilLive <= 0 and match:GetAttribute("Mode") == "2v2" then
		setNotice(OUT_NOTE, POLL) -- the camera is on the teammate now
	end
end

local function readRoundEnd(match: Folder, slot: number, myTeam: number, mine: number, theirs: number)
	local now = os.clock()
	local id = numberAttribute(match, "RoundId")
	if not endedRound then
		endedRound = id
		endedAt = now
		if theirs == 1 and startTheirs == 0 then
			setNotice(LOST_NOTE)
		end
	end
	if endedRound ~= id then
		return -- the new round is already announced, only the phase is late
	end
	local won, lost = mine > startMine, theirs > startTheirs
	if not ko and won ~= lost then
		ko = Hud.knockout(match, if won then 3 - myTeam else myTeam, slot)
	end
	local elapsed = now - endedAt - Config.KoLinger
	if elapsed >= 0 then
		view.word = if won then "라운드 승리" elseif lost then "라운드 패배" else "무승부"
		view.wordColor = if won then COLOR.Win elseif lost then COLOR.Lose else COLOR.Text
		if ko then
			view.cause, view.effect = Hud.causeText(ko, slot, won), Hud.effectText(ko, slot, won)
			view.rarity = ko.effect.rarity
		end
	end
	if elapsed >= SCORE_DELAY then
		view.mine, view.theirs = mine, theirs
	end
end

-- Practice, or a fight that still runs with no other person in it (the server checks the same).
local function canLeave(match: Folder, slot: number): boolean
	if view.practice then
		return true
	end
	local phase = match:GetAttribute("Phase")
	if (phase ~= "Round" and phase ~= "RoundEnd") or Arena.isDecided(match) then
		return false
	end
	for other = 1, MatchState.MAX_SLOTS do
		if other ~= slot and MatchState.getPlayer(MatchState.idOf(match, other)) then
			return false
		end
	end
	return true
end

local function drawLeave(on: boolean)
	view.leaveSure = on and os.clock() < leaveUntil
	if not on then
		view.leave = ""
		return
	end
	local input = UserInputService.PreferredInput
	view.leave = (if view.leaveSure then "진짜 나가기" else "나가기")
		.. (
			if input == Enum.PreferredInput.Touch
				then ""
				elseif input == Enum.PreferredInput.Gamepad then " (↓)"
				else " (" .. LEAVE_KEY.Name .. ")"
		)
end

local function update(refs: any)
	local match, slot = Arena.current()
	if match ~= currentMatch then
		currentMatch = match
		roundId = nil
		endedRound = nil
		noticeUntil = 0
		nextPoll = 0
		refs.ally.Enabled = false
	end
	hidePlayerList()

	local now = os.clock()
	local myTeam = if match and slot then MatchState.teamOf(match, slot) else 0
	local phase = match and match:GetAttribute("Phase")
	view.strip = (myTeam == 1 or myTeam == 2) and (phase == "Loading" or phase == "Round" or phase == "RoundEnd")
	view.countdown, view.word = "", ""
	view.cause, view.effect = "", ""
	view.crosshair = false
	view.viewNote = false
	if now >= noticeUntil or not view.strip then
		view.notice = ""
	end

	if match and slot and view.strip then
		view.practice = match:GetAttribute("Mode") == "Practice"
		local mine = numberAttribute(match, "Score" .. myTeam)
		local theirs = numberAttribute(match, "Score" .. (3 - myTeam))
		if phase == "Round" then
			endedRound = nil
			readRound(match, numberAttribute(match, "RoundId"), mine, theirs)
		elseif phase == "RoundEnd" then
			readRoundEnd(match, slot, myTeam, mine, theirs)
		else
			view.mine, view.theirs = mine, theirs
			view.timer = tostring(Config.SuddenDeathAfter)
		end
		if view.practice then
			-- The count of the mission stays in the strip: the line below also says what went wrong.
			view.timer = if parryQuest and not view.tutorial
				then string.format("받아치기 %d/%d", math.min(parryQuest.progress, parryQuest.goal), parryQuest.goal)
				else "연습장"
			view.sudden = false
			view.tutorial = match:GetAttribute("Tutorial") == true
			view.notice = if view.tutorial then "" else practiceHint(refs)
		end
	else
		view.practice = false
		view.tutorial = false
		view.sudden = false
		if phase == "Result" then
			roundId = nil -- a rematch starts over in the same folder
			endedRound = nil
		end
	end
	if match and slot and view.strip and now >= nextPoll then
		nextPoll = now + POLL
		pollPeople(refs, match, slot, myTeam)
	elseif not view.strip then
		refs.ally.Enabled = false
		rivals = NOBODY
	end
	refs.pointAt(if view.word == "" then rivals else NOBODY)
	mayLeave = match ~= nil and slot ~= nil and view.strip and canLeave(match, slot)
	if not mayLeave and leaveUntil > 0 then
		leaveUntil = 0 -- the match was decided before the second press
		if view.notice == LEAVE_NOTE then
			noticeUntil = 0
			view.notice = ""
		end
	end
	drawLeave(mayLeave and not view.tutorial)

	local input = UserInputService.PreferredInput
	view.status = view.strip
		and view.word == ""
		and input ~= Enum.PreferredInput.Touch
		and Arena.isFighting(match)
	Hud.draw(refs, view)
	if view.status then
		for _, cell in refs.abilities do
			Kit.showCooldown(cell)
			Kit.showKey(cell, input)
		end
	end
end

-- The leave button also works with a key, because the mouse is locked to the crosshair.
-- Leaving a match counts as a loss, so it takes a second press.
local function setUpLeave(refs: any)
	local function leave()
		if not mayLeave then
			return
		elseif view.practice or os.clock() < leaveUntil then
			leaveUntil = 0
			MatchResult.request("Leave")
		else
			leaveUntil = os.clock() + LEAVE_AGAIN
			setNotice(LEAVE_NOTE, LEAVE_AGAIN)
		end
	end
	refs.leave.onPress(leave)
	UiKeys.onPressed({ LEAVE_KEY, LEAVE_PAD }, function()
		return mayLeave
	end, leave)
end

function Hud.start()
	if started then
		return
	end
	started = true
	local refs = Hud.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	setUpLeave(refs)
	watchParryQuest()
	RunService.RenderStepped:Connect(function()
		update(refs)
	end)
end

return Hud
