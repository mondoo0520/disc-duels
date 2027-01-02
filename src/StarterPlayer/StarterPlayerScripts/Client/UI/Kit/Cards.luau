--!strict
-- Parts that show people and cosmetics: faces, coins, rarity, previews and the cosmetic card.

local Players = game:GetService("Players")

local Shapes = require(script.Parent:WaitForChild("Shapes")) :: any
local Tokens = require(script.Parent:WaitForChild("Tokens")) :: any
local DiscPatterns = require(
	script.Parent.Parent.Parent:WaitForChild("Controllers"):WaitForChild("DiscView"):WaitForChild("DiscPatterns")
) :: any
local CosmeticArt = require(script:WaitForChild("CosmeticArt")) :: any
local COLOR = Tokens.COLOR
local TEXT = Tokens.TEXT
local RARITY = Tokens.RARITY

local DISC_DIAMETER = 2.4
local DISC_BODY = 0.78 -- a skin never draws outside this share, the ring sits around it
local VIEW_FOV = 20
local FACE_BACK = Color3.fromRGB(223, 229, 238)
local FACE_SHAPE = Color3.fromRGB(122, 132, 153)
local CENTER = Vector2.new(0.5, 0.5)

local Cards = {}

local function rarityOf(rarity: any): any
	return RARITY[rarity] or RARITY.Default
end

local function hug(parent: Instance?, name: string, height: number, gap: number): Frame
	local frame = Shapes.group(parent, name, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
	})
	Shapes.list(frame, "X", gap)
	return frame
end

local function hugLabel(parent: Instance, textSize: number): TextLabel
	return Shapes.label(parent, "Label", textSize, {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
	})
end

function Cards.newCoins(parent: Instance?, textSize: number)
	local frame = hug(parent, "Coins", textSize * 1.25, 8)
	Shapes.icon(frame, "Coin", { Size = UDim2.fromOffset(textSize * 1.15, textSize * 1.15), LayoutOrder = 1 })
	local label = hugLabel(frame, textSize)
	return {
		frame = frame,
		label = label,
		set = function(text: string)
			if label.Text ~= text then
				label.Text = text
			end
		end,
	}
end

function Cards.newRarity(parent: Instance?, textSize: number)
	local frame = hug(parent, "Rarity", textSize * 1.25, 8)
	local dot = Shapes.make("Frame", frame, { Name = "Dot", Size = UDim2.fromOffset(14, 14), LayoutOrder = 1 })
	Shapes.round(dot, UDim.new(0.5, 0))
	local label = hugLabel(frame, textSize)
	return {
		frame = frame,
		set = function(rarity: any)
			local look = rarityOf(rarity)
			dot.BackgroundColor3 = look.color
			label.TextColor3 = look.color
			label.Text = look.name
		end,
	}
end

-- Head shot of a player over a plain figure. Bots and Studio test clients keep the figure.
function Cards.newFace(parent: Instance?, size: number)
	local frame = Shapes.make("CanvasGroup", parent, {
		Name = "Face",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = FACE_BACK,
	})
	Shapes.round(frame, UDim.new(0.5, 0))
	local ring = Shapes.stroke(frame, FACE_BACK, 0.08)
	ring.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	ring.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	for _, spot in { { 0.42, 0.4 }, { 0.98, 0.7 } } do
		Shapes.round(
			Shapes.make("Frame", frame, {
				Name = "Figure",
				AnchorPoint = CENTER,
				Position = UDim2.fromScale(0.5, spot[1]),
				Size = UDim2.fromScale(spot[2], spot[2]),
				BackgroundColor3 = FACE_SHAPE,
			}),
			UDim.new(0.5, 0)
		)
	end
	local picture = Shapes.make("ImageLabel", frame, {
		Name = "Picture",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
	local slash = Shapes.make("Frame", frame, {
		Name = "Slash",
		Visible = false,
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.2, 0.13),
		Rotation = 45,
		BackgroundColor3 = COLOR.Base,
		ZIndex = 3,
	})
	local shownId: number? = nil
	return {
		frame = frame,
		set = function(userId: number, color: Color3)
			ring.Color = color
			if userId ~= shownId then
				shownId = userId
				picture.Image = if userId > 0
					then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", userId)
					else ""
			end
		end,
		setOut = function(out: boolean)
			if slash.Visible ~= out then
				slash.Visible = out
				frame.GroupTransparency = if out then 0.6 else 0
			end
		end,
	}
end

-- ---------------------------------------------------------------- previews

local function squareBox(parent: Instance?, name: string): Frame
	local frame = Shapes.group(parent, name, { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5) })
	Shapes.square(frame)
	return frame
end

-- The skin itself (same parts as in the arena) seen from above, inside the team colored ring.
function Cards.newDiscView(parent: Instance?)
	local frame = squareBox(parent, "Disc")
	local view = Shapes.make("ViewportFrame", frame, {
		Name = "View",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 195, 205),
		LightColor = Color3.fromRGB(150, 150, 150),
		LightDirection = Vector3.new(-0.4, -1, 0.3),
	})
	local camera = Shapes.make("Camera", view, { FieldOfView = VIEW_FOV })
	view.CurrentCamera = camera
	local ringFrame = Shapes.group(frame, "Ring", {
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.96, 0.96),
		ZIndex = 2,
	})
	Shapes.round(ringFrame, UDim.new(0.5, 0))
	local ring = Shapes.stroke(ringFrame, COLOR.Mine, 0.05)
	ring.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	ring.BorderStrokePosition = Enum.BorderStrokePosition.Inner

	local pieces: { Part } = {}
	local shown: any = nil
	-- The body fills 90% of the frame, right up to the ring.
	local height = DISC_DIAMETER * DISC_BODY / 0.9 / 2 / math.tan(math.rad(VIEW_FOV / 2))
	local function turn(angle: number)
		camera.CFrame = CFrame.lookAt(
			Vector3.new(0, height, 0),
			Vector3.zero,
			Vector3.new(math.sin(angle), 0, math.cos(angle))
		)
	end
	turn(0)
	return {
		frame = frame,
		turn = turn,
		set = function(look: any, rimColor: Color3?)
			ring.Color = rimColor or COLOR.Mine
			if look == shown then
				return
			end
			shown = look
			for _, part in pieces do
				part:Destroy()
			end
			table.clear(pieces)
			for _, piece in DiscPatterns.build(look, DISC_DIAMETER) do
				local part: Part = piece.part
				part.Size = piece.size
				part.Color = DiscPatterns.viewColor(piece.color, piece.material)
				part.Material = piece.material
				part.CFrame = piece.offset
				part.Transparency = 0
				part.Parent = view
				table.insert(pieces, part)
			end
		end,
	}
end

-- The KO effect as a flat drawing in its own colors.
function Cards.newKoPicture(parent: Instance?)
	local frame = squareBox(parent, "Ko")
	return { frame = frame, set = CosmeticArt.newKo(frame) }
end

-- A disc with its path behind it. The path keeps the team color, as in the arena.
function Cards.newTrailPicture(parent: Instance?)
	local frame = squareBox(parent, "Trail")
	return { frame = frame, set = CosmeticArt.newTrail(frame) }
end

-- The icon of a skill.
function Cards.newSkillPicture(parent: Instance?)
	local frame = squareBox(parent, "Skill")
	local icon: Frame? = nil
	return {
		frame = frame,
		set = function(look: any)
			if icon then
				icon:Destroy()
			end
			icon = Shapes.icon(frame, look.icon, {
				AnchorPoint = CENTER,
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.62, 0.62),
			})
		end,
	}
end

-- A dance on a card: one figure for all of them. The live one is Cards.newDancer.
function Cards.newEmotePicture(parent: Instance?)
	local frame = squareBox(parent, "Emote")
	Shapes.icon(frame, "Dance", {
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.66, 0.66),
	})
	return { frame = frame, set = function() end }
end

-- My own character doing the dance. One at a time: it is a whole body.
function Cards.newDancer(parent: Instance?)
	local frame = squareBox(parent, "Dancer")
	local view = Shapes.make("ViewportFrame", frame, {
		Name = "View",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 195, 205),
		LightColor = Color3.fromRGB(190, 190, 190),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
	})
	local camera = Shapes.make("Camera", view, { FieldOfView = 30 })
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.6, -13.5), Vector3.new(0, 0, 0))
	view.CurrentCamera = camera
	local world = Shapes.make("WorldModel", view)
	local body: Model? = nil
	local track: AnimationTrack? = nil
	local function build(): Animator?
		local character = Players.LocalPlayer.Character
		if body or not character or not character:FindFirstChild("HumanoidRootPart") then
			return body and body:FindFirstChildWhichIsA("Animator", true) or nil
		end
		local before = character.Archivable
		character.Archivable = true
		local copy = character:Clone()
		character.Archivable = before
		for _, item in copy:GetDescendants() do
			if item:IsA("LuaSourceContainer") or item:IsA("BillboardGui") or item:IsA("Sound") then
				item:Destroy()
			end
		end
		local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart
		root.Anchored = true
		copy:PivotTo(CFrame.new())
		copy.Parent = world
		body = copy
		return copy:FindFirstChildWhichIsA("Animator", true)
	end
	return {
		frame = frame,
		set = function(look: any)
			if track then
				track:Stop(0)
				track = nil
			end
			local animator = build()
			if animator and look then
				local animation = Instance.new("Animation")
				animation.AnimationId = look.animation
				local playing = animator:LoadAnimation(animation)
				playing.Looped = true
				playing.Priority = Enum.AnimationPriority.Action4
				playing:Play(0)
				track = playing
			end
		end,
	}
end

-- ---------------------------------------------------------------- cosmetic card

local PICTURES = {
	Disc = Cards.newDiscView,
	KO = Cards.newKoPicture,
	Trail = Cards.newTrailPicture,
	Skill = Cards.newSkillPicture,
	Emote = Cards.newEmotePicture,
}

-- Fills its parent cell (190x192 units in the mockup). `item` is an entry of the cosmetics table.
function Cards.newCard(parent: Instance?, onPick: ((item: any) -> ())?)
	local button = Shapes.make("TextButton", nil, {
		Name = "Card",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Card,
	})
	Shapes.round(button, Tokens.RADIUS.Card)
	local selected = Shapes.stroke(button, COLOR.Text, 3)
	selected.Enabled = false
	-- Rarity band: a colored card behind, covered by the plain one except for the bottom edge.
	local front = Shapes.make("Frame", button, {
		Name = "Front",
		Size = UDim2.new(1, 0, 1, -7),
		BackgroundColor3 = COLOR.Card,
	})
	Shapes.round(front, Tokens.RADIUS.Card)
	local holder = Shapes.group(front, "Picture", {
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 1, -76),
	})
	local name = Shapes.label(front, "Name", TEXT.Small, {
		Position = UDim2.new(0, 12, 1, -62),
		Size = UDim2.new(1, -24, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local note = Shapes.label(front, "Note", TEXT.Small, {
		Position = UDim2.new(0, 12, 1, -35),
		Size = UDim2.new(1, -24, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local price = Cards.newCoins(front, TEXT.Small)
	price.frame.Position = UDim2.new(0, 12, 1, -35)

	local current: any = nil
	local picture: any = nil
	local pictureKind = ""
	button.Parent = parent
	if onPick then
		button.Activated:Connect(function()
			if current then
				onPick(current)
			end
		end)
	end
	return {
		button = button,
		select = function(on: boolean)
			selected.Enabled = on
		end,
		set = function(item: any, state: string, detail: any)
			current = item
			if item.kind ~= pictureKind then
				if picture then
					picture.frame:Destroy()
				end
				pictureKind = item.kind
				picture = (PICTURES :: any)[item.kind](holder)
			end
			picture.set(item.look)
			name.Text = item.name
			button.BackgroundColor3 = rarityOf(item.rarity).color
			price.frame.Visible = state == "Price"
			note.Visible = state ~= "Price"
			if state == "Price" then
				local cost = detail or item.price
				price.set(if type(cost) == "number" then Shapes.comma(cost) else tostring(cost or ""))
			else
				note.Text = if state == "Equipped" then "끼는 중" elseif state == "Owned" then "가짐" else tostring(detail or "")
				note.TextColor3 = if state == "Equipped" then COLOR.Win else COLOR.Sub
			end
		end,
	}
end

return Cards
