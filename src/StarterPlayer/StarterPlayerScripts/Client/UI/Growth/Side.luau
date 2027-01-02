--!strict
-- Right edge of the lobby around the battle pass tile: the next step of the experience chain above it, boxes, skills and
-- rebirth below. Lives in the lobby menu gui, so it is hidden together with the dock.

local Players = game:GetService("Players")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Growth = require(script.Parent) :: any
local Windows = require(script.Parent.Parent:WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT

local Side = {}

-- The offer: what, and for how much. Gold, so it reads as an extra and not as part of the menu.
local function buildOffer(parent: Instance)
	local button = Kit.make("TextButton", parent, {
		Name = "BoostOffer",
		Text = "",
		Visible = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
	})
	Kit.place(button, {
		pc = { 1, 0.5, -24, -144, 168, 72, 1, 1 },
		tablet = { 1, 0.5, -14, -122, 132, 58, 1, 1 },
		phone = { 1, 0.5, -6, -92, 112, 46, 1, 1 },
	})
	Kit.round(button, Kit.RADIUS.Panel)
	Kit.make("UIGradient", button, {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 70), Color3.fromRGB(240, 130, 40)),
	})
	local name = Kit.label(button, "Name", TEXT.Body, {
		Position = UDim2.fromScale(0.05, 0.08),
		Size = UDim2.fromScale(0.9, 0.46),
	})
	Kit.fit(name, Kit.textSize(TEXT.Body))
	Kit.edge(name)
	local price = Kit.label(button, "Price", TEXT.Small, {
		Position = UDim2.fromScale(0.05, 0.52),
		Size = UDim2.fromScale(0.9, 0.4),
	})
	Kit.fit(price, Kit.textSize(TEXT.Small))
	Kit.edge(price)
	return { button = button, name = name, price = price }
end

local function buildTile(parent: Instance, name: string, text: string, icon: string, order: number)
	local tile = Kit.newButton(parent, name, text, "Second", icon)
	tile.button.LayoutOrder = order
	local content = tile.button:FindFirstChild("Content") :: Frame
	local list = content:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	list.FillDirection = Enum.FillDirection.Vertical
	list.Padding = UDim.new(0, 1)
	local label = content:FindFirstChild("Label") :: TextLabel
	label.Size = UDim2.fromOffset(0, 23)
	label.TextSize = Kit.textSize(18)
	local badge = Kit.make("Frame", tile.button, {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 4),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = COLOR.Win,
		Visible = false,
		ZIndex = 5,
	})
	Kit.round(badge, UDim.new(0.5, 0))
	local count = Kit.label(badge, "Label", TEXT.Small, { TextColor3 = COLOR.Base, ZIndex = 6, Size = UDim2.fromScale(1, 1) })
	return { tile = tile, badge = badge, count = count }
end

function Side.build(parent: Instance)
	local player = Players.LocalPlayer
	local offer = buildOffer(parent)
	local row = Kit.group(parent, "GrowthRow")
	Kit.place(row, {
		pc = { 1, 0.5, -24, 64, 252, 76, 1, 0 },
		tablet = { 1, 0.5, -14, 43, 204, 62, 1, 0 },
		phone = { 1, 0.5, -6, 28, 156, 48, 1, 0 },
	})
	local list = Kit.list(row, "X", 8, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local boxes = buildTile(row, "BoxesButton", "상자", "Box", 1)
	local skills = buildTile(row, "SkillsButton", "스킬", "Dash", 2)
	local rebirth = buildTile(row, "RebirthButton", "환생", "Rebirth", 3)
	Kit.onLayout(row, function(class)
		list.Padding = UDim.new(0, if class == "phone" then 6 else 8)
		for _, item in { boxes, skills, rebirth } do
			item.tile.button.Size = UDim2.new(1 / 3, -6, 1, 0)
			local size = if class == "phone" then 30 else 32
			item.tile.button.Content.Icon.Size = UDim2.fromOffset(size, size)
		end
	end)
	boxes.tile.onPress(function()
		Windows.go("Boxes")
	end)
	skills.tile.onPress(function()
		Windows.go("Shop", "Skill")
	end)
	rebirth.tile.onPress(function()
		Windows.go("Rebirth")
	end)

	local step: any = nil
	local waiting = 0
	offer.button.Activated:Connect(function()
		if step then
			Growth.prompt(step.key)
		end
	end)
	local function draw()
		local view = Growth.read()
		local product = Growth.nextStep(view)
		offer.button.Visible = product ~= nil
		if product and (not step or step.key ~= product.key) then
			offer.name.Text = product.name
			offer.price.Text = Growth.priceText(product)
			Growth.price(product, function()
				if step == product then
					offer.price.Text = Growth.priceText(product)
				end
			end)
			Kit.popIn(offer.button) -- once for every new step
		end
		step = product
		local total = if view then view.boxes.Skill + view.boxes.Emote else 0
		boxes.badge.Visible = total > 0
		boxes.count.Text = if total > 99 then "99" else tostring(total)
		if total > waiting then
			Kit.popIn(boxes.badge)
		end
		waiting = total
		-- What is left until the next rebirth, always in sight.
		local level = player:GetAttribute("Level")
		local now = if type(level) == "number" then level else 1
		local need = if view then view.need else Growth.DEFS.REBIRTH_FIRST
		rebirth.tile.set(if now >= need then "환생!" else `환생 {now}/{need}`, if now >= need then "Main" else "Second")
	end
	Growth.observe(draw)
	player:GetAttributeChangedSignal("Level"):Connect(draw)
	draw()
	return {
		refresh = function()
			for _, item in { boxes, skills, rebirth } do
				item.tile.refresh()
			end
		end,
	}
end

return Side
