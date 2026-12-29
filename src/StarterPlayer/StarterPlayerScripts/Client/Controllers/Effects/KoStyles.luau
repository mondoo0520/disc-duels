--!strict
-- KO burst styles, picked by `look.style` of the KO cosmetic. To add one, add a function that returns emitters.
-- Sizes and speeds are authored for a burst BaseSize studs across and scaled by the caller.
-- Keep a style at 5 emitters and 60 particles or less.

export type Spec = {
	count: number,
	tint: boolean?, -- recolor with the team color of the attacker
	solid: boolean?, -- recolor with the given color as it is, without the white core
	props: { [string]: any }, -- ParticleEmitter properties; Size and Speed are required
}

local CIRCLE = "rbxasset://textures/whiteCircle.png"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

local PAPER = {
	Color3.fromRGB(255, 214, 64),
	Color3.fromRGB(90, 220, 130),
	Color3.fromRGB(190, 120, 255),
	Color3.fromRGB(250, 250, 255),
}

local KoStyles: { [string]: any } = {}

KoStyles.BaseSize = 9

-- Cartoon pop: a fat cloud of dots with a star in the middle.
function KoStyles.Pop(_look: any): { Spec }
	return {
		{
			count = 1,
			props = {
				Texture = SPARKLE,
				Lifetime = NumberRange.new(0.3),
				Speed = NumberRange.new(0),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 5),
					NumberSequenceKeypoint.new(0.35, 13),
					NumberSequenceKeypoint.new(1, 6),
				}),
				Transparency = NumberSequence.new(0, 1),
				LightEmission = 1,
				LightInfluence = 0,
				Brightness = 1.5,
				ZOffset = 1,
			},
		},
		{
			count = 18,
			tint = true,
			props = {
				Texture = CIRCLE,
				Lifetime = NumberRange.new(0.4, 0.65),
				Speed = NumberRange.new(14, 26),
				SpreadAngle = Vector2.new(180, 180),
				Drag = 6,
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1.2),
					NumberSequenceKeypoint.new(0.25, 2.8),
					NumberSequenceKeypoint.new(1, 0),
				}),
				LightInfluence = 0,
			},
		},
		{
			count = 14,
			props = {
				Texture = SPARKLE,
				Lifetime = NumberRange.new(0.5, 0.8),
				Speed = NumberRange.new(26, 40),
				SpreadAngle = Vector2.new(180, 180),
				Drag = 5,
				Size = NumberSequence.new(1.6, 0),
				LightEmission = 1,
				LightInfluence = 0,
			},
		},
	}
end

-- Paper bits thrown up that flutter down.
function KoStyles.Confetti(look: any): { Spec }
	local specs: { Spec } = {
		-- Without a bright first frame the paper alone reads weaker than the free Pop.
		{
			count = 1,
			props = {
				Texture = SPARKLE,
				Lifetime = NumberRange.new(0.25),
				Speed = NumberRange.new(0),
				Rotation = NumberRange.new(0, 45),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 6),
					NumberSequenceKeypoint.new(0.35, 14),
					NumberSequenceKeypoint.new(1, 6),
				}),
				Transparency = NumberSequence.new(0, 1),
				LightEmission = 1,
				LightInfluence = 0,
				Brightness = 2,
				ZOffset = 1,
			},
		},
	}
	for _, color in look.colors or PAPER do
		table.insert(specs, {
			count = 14,
			props = {
				Texture = CIRCLE,
				Color = ColorSequence.new(color),
				Lifetime = NumberRange.new(0.9, 1.5),
				Speed = NumberRange.new(18, 48),
				SpreadAngle = Vector2.new(75, 75),
				Acceleration = Vector3.new(0, -26, 0),
				Drag = 3,
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-500, 500),
				Squash = NumberSequence.new(0.5),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.6),
					NumberSequenceKeypoint.new(0.8, 0.6),
					NumberSequenceKeypoint.new(1, 0),
				}),
				LightInfluence = 0,
			},
		})
	end
	return specs
end

return KoStyles
