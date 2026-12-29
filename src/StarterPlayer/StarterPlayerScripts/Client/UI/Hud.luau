--!strict
-- Temporary M1 HUD: score strip, countdown and result text. The UI kit replaces it in M3.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Arena = require(script.Parent.Parent.Controllers.Arena)
local DiscView = require(script.Parent.Parent.Controllers.DiscView)

local KO_LINGER = 1 -- first part of Config.RoundEndPause: keep the KO on screen before the text
local MATCH_RESULT_TIME = 3 -- stays up even if the match folder is already gone

local WIN_COLOR = Color3.fromRGB(95, 230, 120)
local LOSE_COLOR = Color3.fromRGB(255, 85, 85)
local PLAIN_COLOR = Color3.fromRGB(255, 255, 255)
local PANEL_COLOR = Color3.fromRGB(20, 24, 34)
local FONT = Font.fromEnum(Enum.Font.BuilderSansExtraBold)

type Refs = {
	strip: Frame,
	mine: TextLabel,
	timer: TextLabel,
	theirs: TextLabel,
	countdown: TextLabel,
	result: TextLabel,
}

local connection: RBXScriptConnection? = nil
local currentMatch: Folder? = nil

-- Per-round and per-match display state
local roundId: number? = nil
local startMine, startTheirs = 0, 0 -- score when the round began
local endedRound: number? = nil
local endedAt = 0
local winnerShown = false
local matchText, matchColor, matchUntil = "", PLAIN_COLOR, 0

local Hud = {}

local function newLabel(name: string, parent: Instance, maxTextSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.Text = ""
	label.TextColor3 = PLAIN_COLOR
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxTextSize
	limit.Parent = label
	label.Parent = parent
	return label
end

local function addStroke(label: TextLabel)
	local stroke = Instance.new("UIStroke")
	stroke.Color = PANEL_COLOR
	stroke.Thickness = 2
	stroke.Parent = label
end

local function build(): Refs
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
	strip.Size = UDim2.fromScale(0.19, 0.075)
	strip.BackgroundColor3 = PANEL_COLOR
	strip.BackgroundTransparency = 0.35
	strip.BorderSizePixel = 0
	strip.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = strip

	local mine = newLabel("MyScore", strip, 60)
	mine.Position = UDim2.fromScale(0.03, 0.06)
	mine.Size = UDim2.fromScale(0.3, 0.88)
	mine.TextColor3 = DiscView.FriendlyColor
	local timer = newLabel("Timer", strip, 44)
	timer.Position = UDim2.fromScale(0.35, 0.14)
	timer.Size = UDim2.fromScale(0.3, 0.72)
	local theirs = newLabel("EnemyScore", strip, 60)
	theirs.Position = UDim2.fromScale(0.67, 0.06)
	theirs.Size = UDim2.fromScale(0.3, 0.88)
	theirs.TextColor3 = DiscView.EnemyColor
	strip.Parent = gui

	local countdown = newLabel("Countdown", gui, 120)
	countdown.AnchorPoint = Vector2.new(0.5, 0.5)
	countdown.Position = UDim2.fromScale(0.5, 0.5)
	countdown.Size = UDim2.fromScale(0.12, 0.1)
	countdown.Visible = false
	addStroke(countdown)

	local result = newLabel("Result", gui, 80)
	result.AnchorPoint = Vector2.new(0.5, 0.5)
	result.Position = UDim2.fromScale(0.5, 0.41)
	result.Size = UDim2.fromScale(0.25, 0.07)
	result.Visible = false
	addStroke(result)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return {
		strip = strip,
		mine = mine,
		timer = timer,
		theirs = theirs,
		countdown = countdown,
		result = result,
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
		return "라운드 승리", WIN_COLOR
	elseif theirs > startTheirs then
		return "라운드 패배", LOSE_COLOR
	end
	return "무승부", PLAIN_COLOR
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
	local resultText, resultColor = "", PLAIN_COLOR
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
		end

		refs.mine.Text = tostring(mine)
		refs.theirs.Text = tostring(theirs)

		if phase == "Round" then
			endedRound = nil
			local serverNow = Workspace:GetServerTimeNow()
			local untilLive = numberAttribute(match, "LiveAtClock") - serverNow
			local untilSudden = numberAttribute(match, "SuddenAtClock") - serverNow
			refs.timer.Text = tostring(math.ceil(math.clamp(untilSudden, 0, Config.SuddenDeathAfter)))
			if untilLive > 0 and untilLive <= Config.Countdown then
				countdownText = tostring(math.ceil(untilLive))
			end
		elseif phase == "RoundEnd" then
			if not endedRound then
				endedRound = id
				endedAt = now
			end
			-- A new RoundId may arrive before the phase changes; hide the text then.
			if endedRound == id and now - endedAt >= KO_LINGER then
				if (mine >= Config.WinScore or theirs >= Config.WinScore) and not winnerShown then
					-- The match folder is removed soon after Winner is written, so decide from the score.
					winnerShown = true
					matchText = if mine >= Config.WinScore then "승리" else "패배"
					matchColor = if mine >= Config.WinScore then WIN_COLOR else LOSE_COLOR
					matchUntil = now + MATCH_RESULT_TIME
				elseif not winnerShown then
					resultText, resultColor = roundResult(mine, theirs)
				end
			end
		elseif phase == "Loading" then
			refs.timer.Text = tostring(Config.SuddenDeathAfter)
		end

		local winner = numberAttribute(match, "Winner")
		if winner ~= 0 and not winnerShown then
			winnerShown = true
			matchText = if winner == myTeam then "승리" else "패배"
			matchColor = if winner == myTeam then WIN_COLOR else LOSE_COLOR
			matchUntil = now + MATCH_RESULT_TIME
		end
	end

	if now < matchUntil then
		resultText, resultColor = matchText, matchColor
	end
	setText(refs.countdown, countdownText)
	setText(refs.result, resultText, resultColor)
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
