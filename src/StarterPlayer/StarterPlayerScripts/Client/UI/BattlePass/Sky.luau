--!strict
-- The season's background: a night sky with two slow curtains of aurora, stars and dark hills. Drawn from frames, no images.

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any

local STARS = 46
local GREEN, VIOLET, PINK = Color3.fromRGB(70, 230, 140), Color3.fromRGB(150, 80, 240), Color3.fromRGB(230, 110, 220)
-- Center, size (shares of the screen), lean, colors, transparency at the brightest, and how it moves.
local CURTAINS = {
	{ x = 0.18, y = 0.2, w = 0.5, h = 0.62, turn = 16, from = GREEN, to = VIOLET, clear = 0.55, speed = 0.21 },
	{ x = 0.5, y = 0.14, w = 0.42, h = 0.7, turn = -9, from = VIOLET, to = PINK, clear = 0.66, speed = 0.16 },
	{ x = 0.84, y = 0.24, w = 0.5, h = 0.72, turn = 12, from = GREEN, to = VIOLET, clear = 0.5, speed = 0.13 },
}

local Sky = {}

function Sky.build(parent: Instance)
	local frame = Kit.make("Frame", parent, {
		Name = "Sky",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		Active = true, -- clicks do not reach the world
		Visible = false,
	})
	Kit.make("UIGradient", frame, {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(9, 10, 32)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(24, 22, 66)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 48, 62)),
		}),
	})
	local rng = Random.new(7)
	for _ = 1, STARS do
		local size = rng:NextInteger(2, 5)
		local star = Kit.make("Frame", frame, {
			Name = "Star",
			Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber() * 0.75),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Color3.fromRGB(235, 235, 255),
			BackgroundTransparency = rng:NextNumber(0.1, 0.6),
		})
		Kit.round(star, UDim.new(0.5, 0))
	end
	local curtains = {}
	for index, look in CURTAINS do
		local curtain = Kit.make("Frame", frame, {
			Name = "Curtain",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(look.x, look.y),
			Size = UDim2.fromScale(look.w, look.h),
			Rotation = look.turn,
			BackgroundTransparency = 1,
			ZIndex = 2,
		})
		-- Strips side by side, each fading out at both ends: together they read as folds of light.
		local strips = 9
		for strip = 1, strips do
			local middle = 1 - math.abs(strip - (strips + 1) / 2) / (strips / 2 + 0.5)
			local part = Kit.make("Frame", curtain, {
				Name = "Fold",
				Position = UDim2.fromScale((strip - 1) / strips, 0.08 * math.sin(strip * 1.3 + index)),
				Size = UDim2.fromScale(1 / strips + 0.004, 1),
				BackgroundColor3 = Color3.new(1, 1, 1),
			})
			local best = 1 - (1 - look.clear) * middle * (if strip % 2 == 0 then 1 else 0.72)
			Kit.make("UIGradient", part, {
				Rotation = 90,
				Color = ColorSequence.new(look.to, look.from),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.72, best),
					NumberSequenceKeypoint.new(1, 1),
				}),
			})
		end
		curtains[index] = curtain
	end
	for _, hill in { { 0.1, 1.16, 0.62 }, { 0.46, 1.22, 0.7 }, { 0.88, 1.14, 0.66 } } do
		Kit.make("Frame", frame, {
			Name = "Hill",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(hill[1], hill[2]),
			Size = UDim2.fromScale(hill[3], 0.42),
			Rotation = if hill[1] < 0.4 then 9 elseif hill[1] > 0.6 then -10 else 2,
			BackgroundColor3 = Color3.fromRGB(10, 13, 30),
			ZIndex = 3,
		})
	end
	return {
		frame = frame,
		animate = function(now: number)
			for index, look in CURTAINS do
				local sway = math.sin(now * look.speed * 2 + index * 2)
				curtains[index].Position = UDim2.fromScale(look.x + sway * 0.03, look.y)
				curtains[index].Rotation = look.turn + sway * 3
			end
		end,
	}
end

return Sky
