--!strict
-- The loading screen: while the game loads, and for the short trips between the lobby and an arena.
-- Lives in ReplicatedFirst and is up before ReplicatedStorage exists, so the colors and fonts repeat Kit.Tokens.
--   LoadingScreen.show(reason, place, line, limit, instant?)   on screen while any reason holds, at most `limit` seconds
--   LoadingScreen.hide(reason)
-- Studio: the attribute HoldLoading (seconds) on this module keeps it up longer, to look at it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Tips = (require :: any)(script:WaitForChild("Tips")) :: { string }

local BACK = Color3.fromRGB(12, 15, 23)
local PANEL = Color3.fromRGB(28, 34, 48)
local TEXT = Color3.fromRGB(255, 255, 255)
local SUB = Color3.fromRGB(185, 195, 214)
local GOLD = Color3.fromRGB(255, 205, 80)
local BLUE = Color3.fromRGB(64, 200, 255)
local ORANGE = Color3.fromRGB(255, 120, 48)
local FONT = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
local FONT_SUB = Font.fromEnum(Enum.Font.BuilderSansBold)

local REFERENCE = Vector2.new(1300, 720) -- screen on which the sizes below are pixels
local LOW, HIGH = 0.56, 2
local SHORT = 500 -- pixels of height
local SHORT_TEXT = 0.72
local FADE_IN = 0.12
local FADE_OUT = 0.4
local TIP_TIME = 4.5
local TIP_FADE = 0.25

type Entry = { reason: string, place: string, line: string, untilAt: number }
type Fade = { object: any, property: string, shown: number }

local LoadingScreen = {}

local entries: { Entry } = {}
local refs: any = nil
local fades: { Fade } = {}
local tweens: { Tween } = {}
local shownAt = 0
local isOpen = false
local stepping: RBXScriptConnection? = nil
local bag: { string } = {}
local lastTip = ""
local nextTipAt = 0
local rng = Random.new()

-- ---------------------------------------------------------------- tips

-- Every tip once in a random order, then again. Never the same one twice in a row.
local function pickTip(): string
	if #bag == 0 then
		bag = table.clone(Tips)
		rng:Shuffle(bag)
		if #bag > 1 and bag[#bag] == lastTip then
			bag[1], bag[#bag] = bag[#bag], bag[1]
		end
	end
	lastTip = table.remove(bag) or ""
	return lastTip
end

-- ---------------------------------------------------------------- building

local function make(class: string, parent: Instance?, props: { [string]: any }): any
	local object = Instance.new(class :: any) :: any
	if object:IsA("GuiObject") then
		object.BorderSizePixel = 0
	end
	for key, value in props do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function fadesWith(object: any, property: string, shown: number?)
	table.insert(fades, { object = object, property = property, shown = shown or 0 })
end

local function label(parent: Instance, name: string, size: number, props: { [string]: any }): TextLabel
	local object = make("TextLabel", parent, {
		Name = name,
		BackgroundTransparency = 1,
		FontFace = FONT,
		Text = "",
		TextColor3 = TEXT,
		TextSize = size,
	})
	for key, value in props do
		object[key] = value
	end
	fadesWith(object, "TextTransparency")
	return object
end

-- A circle line that fades out around the ring, so its turning is visible.
local function arc(parent: Instance, share: number, color: Color3, thickness: number, gap: number, faint: number): Frame
	local ring = make("Frame", parent, {
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(share, share),
		BackgroundTransparency = 1,
	})
	make("UICorner", ring, { CornerRadius = UDim.new(0.5, 0) })
	local stroke = make("UIStroke", ring, { Color = color, Thickness = thickness, Transparency = faint })
	make("UIGradient", stroke, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(gap, 0.15),
			NumberSequenceKeypoint.new(math.min(gap + 0.25, 0.99), 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	fadesWith(stroke, "Transparency", faint)
	return ring
end

local function newScreen(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	return make("ScreenGui", nil, {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		ScreenInsets = insets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
end

local function build(): any
	local back = newScreen("LoadingBack", 200, Enum.ScreenInsets.None)
	local cover = make("Frame", back, {
		Name = "Cover",
		Active = true, -- no clicks go through to the lobby
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BACK,
	})
	fadesWith(cover, "BackgroundTransparency")

	-- The disc: three slow rings around the name of the game.
	local disc = make("Frame", cover, {
		Name = "Disc",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.31),
		Size = UDim2.fromScale(0.44, 0.44),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundTransparency = 1,
	})
	local rings = {
		arc(disc, 1, BLUE, 5, 0.35, 0.1),
		arc(disc, 0.86, ORANGE, 3, 0.2, 0.25),
		arc(disc, 1.16, SUB, 1.5, 0.5, 0.72),
	}

	local front = newScreen("LoadingText", 201, Enum.ScreenInsets.DeviceSafeInsets)
	local titleGui = make("Frame", cover, {
		Name = "Texts",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local scales = { make("UIScale", front, {}) }

	local title = label(titleGui, "Title", 74, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.295),
		Size = UDim2.fromOffset(600, 80),
		Text = "원반 결투",
	})
	table.insert(scales, make("UIScale", title, {}))
	local small = label(titleGui, "Small", 24, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.365),
		Size = UDim2.fromOffset(600, 30),
		FontFace = FONT_SUB,
		Text = "DISC DUELS",
		TextColor3 = SUB,
	})
	table.insert(scales, make("UIScale", small, {}))

	local texts = make("Frame", front, {
		Name = "Texts",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.fromOffset(1100, 236),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", texts, {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
	})
	local going = label(texts, "Going", 26, {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 30),
		FontFace = FONT_SUB,
		Text = "가는 중",
		TextColor3 = SUB,
	})
	local place = label(texts, "Place", 62, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 66) })
	local line = label(texts, "Line", 27, {
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 34),
		FontFace = FONT_SUB,
		TextColor3 = SUB,
	})
	make("Frame", texts, { Name = "Gap", LayoutOrder = 4, Size = UDim2.fromOffset(1, 26), BackgroundTransparency = 1 })

	local tip = make("Frame", texts, {
		Name = "Tip",
		LayoutOrder = 5,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 52),
		BackgroundColor3 = PANEL,
	})
	fadesWith(tip, "BackgroundTransparency", 0.1)
	make("UICorner", tip, { CornerRadius = UDim.new(0.5, 0) })
	make("UIPadding", tip, { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 24) })
	make("UIListLayout", tip, {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 14),
	})
	local mark = label(tip, "Mark", 24, {
		LayoutOrder = 1,
		Size = UDim2.fromOffset(56, 36),
		BackgroundTransparency = 0,
		BackgroundColor3 = GOLD,
		Text = "팁",
		TextColor3 = BACK,
	})
	fadesWith(mark, "BackgroundTransparency")
	make("UICorner", mark, { CornerRadius = UDim.new(0.5, 0) })
	local tipText = label(tip, "Label", 28, {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		FontFace = FONT_SUB,
	})

	local spinner = make("Frame", front, {
		Name = "Spinner",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -38, 1, -38),
		Size = UDim2.fromOffset(46, 46),
		BackgroundTransparency = 1,
	})
	local wheel = arc(spinner, 1, TEXT, 6, 0.4, 0)

	-- Asked every frame: at the very start the camera and the gui do not know the screen size yet.
	local fitted = Vector2.zero
	local function fit()
		local size = cover.AbsoluteSize
		if size == fitted or size.X < 2 then
			return
		end
		fitted = size
		local value = math.clamp(math.min(size.X / REFERENCE.X, size.Y / REFERENCE.Y), LOW, HIGH)
		for _, scale in scales do
			scale.Scale = value
		end
		local short = size.Y < SHORT -- a phone held sideways: larger letters, and the texts need the lower half
		scales[1].Scale = if short then SHORT_TEXT else value
		disc.Size = if short then UDim2.fromScale(0.38, 0.38) else UDim2.fromScale(0.44, 0.44)
		small.Visible = not short
		disc.Position = UDim2.fromScale(0.5, if short then 0.25 else 0.31)
		title.Position = UDim2.fromScale(0.5, if short then 0.25 else 0.295)
		texts.Position = UDim2.new(0.5, 0, 1, if short then -14 else -34)
	end

	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	back.Parent = gui
	front.Parent = gui
	return {
		back = back,
		front = front,
		rings = rings,
		wheel = wheel,
		going = going,
		place = place,
		line = line,
		tip = tipText,
		fit = fit,
	}
end

-- ---------------------------------------------------------------- showing

local function stopTweens()
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
end

local function fadeAll(visible: boolean, seconds: number)
	stopTweens()
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, fade in fades do
		local goal = if visible then fade.shown else 1
		if seconds <= 0 then
			fade.object[fade.property] = goal
		else
			local tween = TweenService:Create(fade.object, info, { [fade.property] = goal } :: any)
			table.insert(tweens, tween)
			tween:Play()
		end
	end
end

local function draw()
	local entry = entries[#entries]
	if entry then
		refs.place.Text = entry.place
		refs.line.Text = entry.line
	end
end

local function setTip()
	nextTipAt = os.clock() + TIP_TIME
	refs.tip.Text = pickTip()
end

local function changeTip()
	nextTipAt = os.clock() + TIP_TIME
	local out = TweenService:Create(refs.tip, TweenInfo.new(TIP_FADE), { TextTransparency = 1 })
	out.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and isOpen then
			refs.tip.Text = pickTip()
			local back = TweenService:Create(refs.tip, TweenInfo.new(TIP_FADE), { TextTransparency = 0 })
			table.insert(tweens, back)
			back:Play()
		end
	end)
	table.insert(tweens, out)
	out:Play()
end

local function holdTime(): number
	local value = if RunService:IsStudio() then script:GetAttribute("HoldLoading") else nil
	return if type(value) == "number" then value else 0
end

local function close()
	isOpen = false
	fadeAll(false, FADE_OUT)
	local mine = shownAt
	task.delay(FADE_OUT, function()
		if not isOpen and shownAt == mine then
			refs.back.Enabled = false
			refs.front.Enabled = false
			if stepping then
				stepping:Disconnect()
				stepping = nil
			end
		end
	end)
end

local function step(dt: number)
	local now = os.clock()
	refs.fit()
	refs.rings[1].Rotation = (refs.rings[1].Rotation + 26 * dt) % 360
	refs.rings[2].Rotation = (refs.rings[2].Rotation - 40 * dt) % 360
	refs.rings[3].Rotation = (refs.rings[3].Rotation + 9 * dt) % 360
	refs.wheel.Rotation = (refs.wheel.Rotation + 300 * dt) % 360
	if not isOpen then
		return
	end
	local count = #entries
	for i = count, 1, -1 do
		if now >= entries[i].untilAt then
			table.remove(entries, i)
		end
	end
	if #entries == 0 then
		if now >= shownAt + holdTime() then
			close()
		end
	elseif #entries ~= count then
		draw()
	end
	if isOpen and now >= nextTipAt then
		changeTip()
	end
end

local function remove(reason: string)
	for i = #entries, 1, -1 do
		if entries[i].reason == reason then
			table.remove(entries, i)
		end
	end
end

-- `place` is shown large, `line` under it. The newest reason decides the texts.
function LoadingScreen.show(reason: string, place: string, line: string, limit: number, instant: boolean?)
	refs = refs or build()
	remove(reason)
	table.insert(entries, { reason = reason, place = place, line = line, untilAt = os.clock() + limit })
	draw()
	if isOpen then
		return
	end
	isOpen = true
	shownAt = os.clock()
	setTip()
	if not refs.back.Enabled then
		fadeAll(false, 0)
	end
	refs.back.Enabled = true
	refs.front.Enabled = true
	fadeAll(true, if instant then 0 else FADE_IN)
	stepping = stepping or RunService.RenderStepped:Connect(step)
end

-- Closes with the next frame when no reason is left.
function LoadingScreen.hide(reason: string)
	remove(reason)
	if #entries > 0 then
		draw()
	end
end

function LoadingScreen.isShown(): boolean
	return isOpen
end

return LoadingScreen
