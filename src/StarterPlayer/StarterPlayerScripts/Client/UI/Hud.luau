--!strict
-- Temporary HUD: score strip, PC ability strip, crosshair, countdown and result text.
-- The UI kit replaces it in M3. Colors and sizes live in the Kit child module.
-- No shop buttons or purchase prompts here: nothing is sold on the fight screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = (require :: any)(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics"))
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Kit = require(script:WaitForChild("Kit")) :: any
local Arena = require(script.Parent.Parent.Controllers.Arena)

local MATCH_RESULT_TIME = 3 -- stays up even if the match folder is already gone

type Refs = {
	strip: Frame,
	mine: TextLabel,
	timer: TextLabel,
	theirs: TextLabel,
	countdown: TextLabel,
	result: TextLabel,
	koLine: TextLabel,
	crosshair: Frame,
	status: Frame,
	abilities: { any },
}

local connection: RBXScriptConnection? = nil
local currentMatch: Folder? = nil

-- Per-round and per-match display state
local roundId: number? = nil
local startMine, startTheirs = 0, 0 -- score when the round began
local endedRound: number? = nil
local endedAt = 0
local winnerShown = false
local koText = "" -- "KO effect" line of the round that just ended
local matchText, matchColor, matchUntil = "", Kit.PLAIN_COLOR, 0

local Hud = {}

local function build(): Refs
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	-- Level with the top bar: its buttons sit in the corner and the strip is centered.
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets

	local strip = Instance.new("Frame")
	strip.Name = "Score"
	strip.AnchorPoint = Vector2.new(0.5, 0)
	strip.Position = UDim2.fromScale(0.5, 0.01)
	strip.Size = Kit.SCORE_SIZE
	strip.BackgroundColor3 = Kit.PANEL_COLOR
	strip.BackgroundTransparency = Kit.PANEL_TRANSPARENCY
	strip.BorderSizePixel = 0
	strip.Visible = false
	Kit.round(strip, UDim.new(0.25, 0))

	local mine = Kit.newLabel("MyScore", strip, 60)
	mine.Position = UDim2.fromScale(0.03, 0.06)
	mine.Size = UDim2.fromScale(0.22, 0.88)
	mine.TextColor3 = Config.TeamColorMine
	local timer = Kit.newLabel("Timer", strip, 44)
	timer.Position = UDim2.fromScale(0.26, 0.14)
	timer.Size = UDim2.fromScale(0.48, 0.72)
	local theirs = Kit.newLabel("EnemyScore", strip, 60)
	theirs.Position = UDim2.fromScale(0.75, 0.06)
	theirs.Size = UDim2.fromScale(0.22, 0.88)
	theirs.TextColor3 = Config.TeamColorEnemy
	strip.Parent = gui

	local countdown = Kit.newLabel("Countdown", gui, 120)
	countdown.AnchorPoint = Vector2.new(0.5, 0.5)
	countdown.Position = UDim2.fromScale(0.5, 0.5)
	countdown.Size = UDim2.fromScale(0.12, 0.1)
	countdown.Visible = false
	Kit.outline(countdown)

	local result = Kit.newLabel("Result", gui, 80)
	result.AnchorPoint = Vector2.new(0.5, 0.5)
	result.Position = UDim2.fromScale(0.5, 0.41)
	result.Size = UDim2.fromScale(0.25, 0.07)
	result.Visible = false
	Kit.outline(result)

	local koLine = Kit.newLabel("KoEffect", gui, 30)
	koLine.AnchorPoint = Vector2.new(0.5, 0)
	koLine.Position = UDim2.fromScale(0.5, 0.455)
	koLine.Size = UDim2.fromScale(0.3, 0.04)
	koLine.Visible = false
	Kit.outline(koLine)

	-- Bottom center, keyboard and gamepad only. The touch buttons show the same on a phone.
	local status = Instance.new("Frame")
	status.Name = "Status"
	status.AnchorPoint = Vector2.new(0.5, 1)
	status.Position = UDim2.fromScale(0.5, 0.985)
	status.Size = Kit.STATUS_SIZE
	status.BackgroundTransparency = 1
	status.Visible = false
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = Kit.STATUS_RATIO
	ratio.Parent = status
	local abilities = {}
	for i, kind in Kit.KINDS do
		local view = Kit.newAbility(kind, status, UDim.new(0.18, 0))
		view.frame.AnchorPoint = Vector2.new((i - 1) / 2, 0)
		view.frame.Position = UDim2.fromScale((i - 1) / 2, 0)
		view.frame.Size = UDim2.fromScale(1, 1)
		view.frame.SizeConstraint = Enum.SizeConstraint.RelativeYY
		abilities[i] = view
	end
	status.Parent = gui

	-- The aim ray leaves the true center of the viewport, so this one ignores every inset.
	local center = Instance.new("ScreenGui")
	center.Name = "Crosshair"
	center.ResetOnSpawn = false
	center.DisplayOrder = 9
	center.ScreenInsets = Enum.ScreenInsets.None
	local crosshair = Kit.newCrosshair(center)
	center.Parent = playerGui

	gui.Parent = playerGui
	return {
		strip = strip,
		mine = mine,
		timer = timer,
		theirs = theirs,
		countdown = countdown,
		result = result,
		koLine = koLine,
		crosshair = crosshair,
		status = status,
		abilities = abilities,
	}
end

local function numberAttribute(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function setText(label: TextLabel, text: string, color: Color3?)
	if color then
		label.TextColor3 = color
	end
	label.Text = text
	label.Visible = text ~= ""
end

local function roundResult(mine: number, theirs: number): (string, Color3)
	if mine > startMine then
		return "라운드 승리", Kit.WIN_COLOR
	elseif theirs > startTheirs then
		return "라운드 패배", Kit.LOSE_COLOR
	end
	return "무승부", Kit.PLAIN_COLOR
end

-- "KO effect: <name>" of whoever landed the KO on `losingTeam`. Empty when nobody there was knocked out
-- (forfeit). A forced KO has no attacker and shows the default effect.
function Hud.koLine(match: Folder, losingTeam: number): string
	for slot = 1, MatchState.MAX_SLOTS do
		local id = MatchState.idOf(match, slot)
		local root: BasePart? = if id ~= 0 and MatchState.teamOf(match, slot) == losingTeam
			then MatchState.getRoot(id)
			else nil
		if root and root:GetAttribute("KO") == true then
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
			return "KO 이펙트: " .. Cosmetics.get("KO", owner and owner:GetAttribute("EquipKO")).name
		end
	end
	return ""
end

local function update(refs: Refs)
	local now = os.clock()
	local match, slot = Arena.current()
	if match ~= currentMatch then
		currentMatch = match
		roundId = nil
		endedRound = nil
		winnerShown = false
		if match then
			matchUntil = 0
		end
	end

	local countdownText = ""
	local resultText, resultColor = "", Kit.PLAIN_COLOR
	local showCrosshair = false
	local myTeam = if match and slot then MatchState.teamOf(match, slot) else 0
	refs.strip.Visible = myTeam == 1 or myTeam == 2

	if match and refs.strip.Visible then
		local enemyTeam = 3 - myTeam
		local mine = numberAttribute(match, "Score" .. myTeam)
		local theirs = numberAttribute(match, "Score" .. enemyTeam)
		local phase = match:GetAttribute("Phase")
		local id = numberAttribute(match, "RoundId")
		if id ~= roundId then
			roundId = id
			startMine, startTheirs = mine, theirs
			koText = ""
		end

		refs.mine.Text = tostring(mine)
		refs.theirs.Text = tostring(theirs)

		if phase == "Round" then
			endedRound = nil
			local serverNow = Workspace:GetServerTimeNow()
			local untilLive = numberAttribute(match, "LiveAtClock") - serverNow
			local untilSudden = numberAttribute(match, "SuddenAtClock") - serverNow
			local sudden = untilSudden <= 0
			refs.timer.Text = if sudden
				then "서든데스"
				else tostring(math.ceil(math.min(untilSudden, Config.SuddenDeathAfter)))
			refs.timer.TextColor3 = if sudden then Kit.SUDDEN_COLOR else Kit.PLAIN_COLOR
			if untilLive > 0 and untilLive <= Config.Countdown then
				countdownText = tostring(math.ceil(untilLive))
			end
			local root = Arena.localRoot()
			showCrosshair = untilLive <= 0 and root ~= nil and root:GetAttribute("KO") ~= true
		elseif phase == "RoundEnd" then
			if not endedRound then
				endedRound = id
				endedAt = now
			end
			-- Kept until the next round, so it survives the winner's root or the match folder going away.
			if endedRound == id and koText == "" and mine ~= startMine then
				koText = Hud.koLine(match, enemyTeam)
			elseif endedRound == id and koText == "" and theirs ~= startTheirs then
				koText = Hud.koLine(match, myTeam)
			end
			-- A new RoundId may arrive before the phase changes; hide the text then.
			if endedRound == id and now - endedAt >= Config.KoLinger then
				if (mine >= Config.WinScore or theirs >= Config.WinScore) and not winnerShown then
					-- The match folder is removed soon after Winner is written, so decide from the score.
					winnerShown = true
					matchText = if mine >= Config.WinScore then "승리" else "패배"
					matchColor = if mine >= Config.WinScore then Kit.WIN_COLOR else Kit.LOSE_COLOR
					matchUntil = now + MATCH_RESULT_TIME
				elseif not winnerShown then
					resultText, resultColor = roundResult(mine, theirs)
				end
			end
		elseif phase == "Loading" then
			refs.timer.Text = tostring(Config.SuddenDeathAfter)
			refs.timer.TextColor3 = Kit.PLAIN_COLOR
		end

		local winner = numberAttribute(match, "Winner")
		if winner ~= 0 and not winnerShown then
			winnerShown = true
			matchText = if winner == myTeam then "승리" else "패배"
			matchColor = if winner == myTeam then Kit.WIN_COLOR else Kit.LOSE_COLOR
			matchUntil = now + MATCH_RESULT_TIME
		end
	end

	if now < matchUntil then
		resultText, resultColor = matchText, matchColor
	end
	setText(refs.countdown, countdownText)
	setText(refs.result, resultText, resultColor)
	setText(refs.koLine, if resultText ~= "" then koText else "")
	refs.crosshair.Visible = showCrosshair

	local input = UserInputService.PreferredInput
	refs.status.Visible = input ~= Enum.PreferredInput.Touch and Arena.isFighting(match)
	if refs.status.Visible then
		for _, view in refs.abilities do
			Kit.showCooldown(view)
			Kit.showKey(view, input)
		end
	end
end

function Hud.start()
	if connection then
		return
	end
	local refs = build()
	connection = RunService.RenderStepped:Connect(function()
		update(refs)
	end)
end

return Hud
