--!strict
-- The large look at a reward on the right: the disc itself, tilted and turning, or the drawing of a trail or KO effect.
-- Three buttons switch between the looks of the season's main disc.

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local DiscPatterns = require(
	script.Parent.Parent.Parent:WaitForChild("Controllers"):WaitForChild("DiscView"):WaitForChild("DiscPatterns")
) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local DIAMETER = 2.4
local FOV = 24
local TILT = math.rad(52) -- above the plane of the disc
local DISTANCE = 7
local TURN = 0.6 -- radians per second

local Preview = {}

function Preview.new(parent: Instance)
	local frame = Kit.group(parent, "Preview")
	local stage = Kit.group(frame, "Stage", { Size = UDim2.new(1, 0, 1, -214) })
	-- Soft light behind the reward.
	local glow = Kit.make("Frame", stage, {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.96, 0.96),
		BackgroundTransparency = 0.82,
	})
	Kit.square(glow)
	Kit.round(glow, UDim.new(0.5, 0))
	local view = Kit.make("ViewportFrame", stage, {
		Name = "Disc",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(120, 120, 125),
		LightColor = Color3.fromRGB(120, 120, 120),
		LightDirection = Vector3.new(-0.5, -1, 0.2),
	})
	local camera = Kit.make("Camera", view, { FieldOfView = FOV })
	view.CurrentCamera = camera
	local flat = Kit.group(stage, "Flat", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
	})
	local pictures = { Trail = Kit.newTrailPicture(flat), KO = Kit.newKoPicture(flat) }

	local texts = Kit.group(frame, "Texts", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -84),
		Size = UDim2.new(1, 0, 0, 120),
	})
	Kit.list(texts, "Y", 2)
	local name = Kit.label(texts, "Name", TEXT.Title, { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 46) })
	Kit.edge(name)
	local rarity = Kit.newRarity(texts, TEXT.Body)
	rarity.frame.LayoutOrder = 2
	local where = Kit.label(texts, "Where", TEXT.Small, {
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 28),
		FontFace = Kit.FONT_SUB,
		TextColor3 = COLOR.Sub,
	})
	local looks = Kit.group(frame, "Looks", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
	})
	Kit.list(looks, "X", 10)
	Kit.onLayout(looks, function()
		looks.Size = UDim2.new(1, 0, 0, Kit.touch(60))
	end)

	local pieces: { Part } = {}
	local shown: any = nil
	local angle = 0
	local function show(item: any, row: string, level: number)
		name.Text = item.name
		rarity.set(item.rarity)
		where.Text = `{Model.KIND_NAMES[item.kind]} · {Model.ROW_NAMES[row]} 줄 {level}레벨 보상`
		glow.BackgroundColor3 = Model.ROW_COLORS[row]
		if item == shown then
			return
		end
		shown = item
		view.Visible = item.kind == "Disc"
		for kind, picture in pictures do
			picture.frame.Visible = kind == item.kind
		end
		if item.kind ~= "Disc" then
			pictures[item.kind].set(item.look)
			return
		end
		for _, part in pieces do
			part:Destroy()
		end
		table.clear(pieces)
		-- The rim as in the arena: the skin never covers it.
		local rim = DiscPatterns.newPart(Enum.PartType.Cylinder)
		rim.Size = Vector3.new(0.2, DIAMETER * 0.89, DIAMETER * 0.89)
		rim.Color = DiscPatterns.viewColor(COLOR.Mine, Enum.Material.Neon)
		rim.Material = Enum.Material.Neon
		rim.CFrame = CFrame.Angles(0, 0, math.rad(90))
		rim.Transparency = 0
		rim.Parent = view
		table.insert(pieces, rim)
		for _, piece in DiscPatterns.build(item.look, DIAMETER) do
			local part: Part = piece.part
			part.Size, part.Material = piece.size, piece.material
			part.Color = DiscPatterns.viewColor(piece.color, piece.material)
			part.CFrame = piece.offset
			part.Transparency = 0
			part.Parent = view
			table.insert(pieces, part)
		end
	end

	local buttons: { [string]: any } = {}
	local season: any = nil
	local picked = ""
	local function pick(row: string)
		picked = row
		for other, button in buttons do
			button.set(Model.ROW_NAMES[other], if other == row then "Main" else "Second")
		end
		if season and row ~= "" then
			local _, item = Model.reward(season, row, Model.LEVELS)
			show(item, row, Model.LEVELS)
		end
	end
	for index, row in Model.ROWS do
		local button = Kit.newButton(looks, row, Model.ROW_NAMES[row], "Second")
		button.button.LayoutOrder = index
		button.button.Size = UDim2.new(1 / 3, -7, 1, 0)
		button.onPress(function()
			pick(row)
		end)
		buttons[row] = button
	end

	return {
		frame = frame,
		-- The main disc of the season, in its finest look first.
		setSeason = function(new: any)
			if season ~= new then
				season = new
				pick("galaxy")
			end
		end,
		show = function(item: any, row: string, level: number)
			pick(if level == Model.LEVELS then row else "")
			show(item, row, level)
		end,
		animate = function(dt: number)
			angle = (angle + dt * TURN) % (2 * math.pi)
			local side = Vector3.new(math.sin(angle), 0, math.cos(angle)) * math.cos(TILT)
			-- The field of view is vertical: on a tall stage the disc would touch the sides.
			local size = view.AbsoluteSize
			local far = DISTANCE * math.max(1, size.Y / math.max(1, size.X))
			camera.CFrame = CFrame.lookAt((side + Vector3.yAxis * math.sin(TILT)) * far, Vector3.zero)
		end,
	}
end

return Preview
