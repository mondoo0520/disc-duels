--!strict
-- KO burst styles, picked by `look.style` of the KO cosmetic. To add one, add a function that returns emitters.
-- Sizes and speeds are authored for a burst BaseSize studs across and scaled by the caller.
-- Keep a style at 5 emitters, 60 particles and 1.5 seconds or less.

export type Spec = {
	count: number,
	tint: boolean?, -- recolor with the team color of the attacker
	solid: boolean?, -- recolor with the given color as it is, without the white core
	props: { [string]: any }, -- ParticleEmitter properties; Size and Speed are required
}

local CIRCLE = "rbxasset://textures/whiteCircle.png"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local RING = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
local VORTEX = "rbxasset://textures/particles/forcefield_vortex_main.dds"
local WHITE = Color3.new(1, 1, 1)
local NIGHT = Color3.fromRGB(14, 8, 26)

local PAPER = {
	Color3.fromRGB(255, 214, 64),
	Color3.fromRGB(90, 220, 130),
	Color3.fromRGB(190, 120, 255),
	Color3.fromRGB(250, 250, 255),
}

local KoStyles: { [string]: any } = {}

KoStyles.BaseSize = 9

-- Keys are { time, value } pairs. A leading 0 keeps a particle unseen until its moment, which stages a burst.
local function curve(...: { number }): NumberSequence
	local points = {}
	for index, key in { ... } do
		points[index] = NumberSequenceKeypoint.new(key[1], key[2])
	end
	return NumberSequence.new(points)
end

local function colorOf(look: any, index: number): Color3
	local colors = look.colors
	return if colors then colors[index] or colors[1] else PAPER[index]
end

-- Defaults shared by the styles below.
local function spec(count: number, props: { [string]: any }, tint: boolean?): Spec
	props.LightInfluence = 0
	props.Speed = props.Speed or NumberRange.new(0)
	return { count = count, tint = tint, props = props }
end

local ALL_AROUND = Vector2.new(180, 180)

-- Bright star in the first frames.
local function flash(color: Color3, size: number): Spec
	return spec(1, {
		Texture = SPARKLE,
		Color = ColorSequence.new(color),
		Lifetime = NumberRange.new(0.28),
		Rotation = NumberRange.new(0, 45),
		Size = curve({ 0, size * 0.4 }, { 0.35, size }, { 1, size * 0.4 }),
		Transparency = NumberSequence.new(0, 1),
		LightEmission = 1,
		Brightness = 2,
		ZOffset = 1,
	})
end

-- Dots in the color of the attacker, so the victim still sees whose hit it was.
local function cloud(count: number, speed: number): Spec
	return spec(count, {
		Texture = CIRCLE,
		Lifetime = NumberRange.new(0.35, 0.55),
		Speed = NumberRange.new(speed * 0.6, speed),
		SpreadAngle = ALL_AROUND,
		Drag = 6,
		Size = curve({ 0, 1 }, { 0.25, 2.2 }, { 1, 0 }),
	}, true)
end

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

-- Bubbles that swell, float up and pop one after another.
function KoStyles.Bubbles(look: any): { Spec }
	return {
		flash(WHITE, 11),
		spec(16, {
			Texture = RING,
			Color = ColorSequence.new(colorOf(look, 1)),
			Lifetime = NumberRange.new(0.7, 1.3),
			Speed = NumberRange.new(8, 30),
			SpreadAngle = ALL_AROUND,
			Drag = 4,
			Acceleration = Vector3.new(0, 14, 0),
			Size = curve({ 0, 0.8 }, { 0.3, 3 }, { 0.88, 3.4 }, { 1, 5 }),
			Transparency = curve({ 0, 0 }, { 0.88, 0 }, { 1, 1 }),
			LightEmission = 0.3,
			Brightness = 3,
		}),
		spec(12, {
			Texture = CIRCLE,
			Color = ColorSequence.new(colorOf(look, 2)),
			Lifetime = NumberRange.new(0.6, 1.1),
			Speed = NumberRange.new(10, 26),
			SpreadAngle = ALL_AROUND,
			Drag = 4,
			Acceleration = Vector3.new(0, 10, 0),
			Size = curve({ 0, 0.4 }, { 0.4, 1.9 }, { 0.92, 2 }, { 1, 0 }),
			Transparency = NumberSequence.new(0.35),
		}),
		spec(18, {
			Texture = CIRCLE,
			Color = ColorSequence.new(colorOf(look, 3)),
			Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(20, 40),
			SpreadAngle = ALL_AROUND,
			Drag = 3,
			Acceleration = Vector3.new(0, -30, 0),
			Size = NumberSequence.new(0.6, 0),
		}),
		cloud(10, 20),
	}
end

-- Two shells of light that open, hang and crackle.
function KoStyles.Firework(look: any): { Spec }
	local function shell(index: number, speed: number): Spec
		return spec(18, {
			Texture = CIRCLE,
			Color = ColorSequence.new(WHITE, colorOf(look, index)),
			Lifetime = NumberRange.new(0.8, 1.1),
			Speed = NumberRange.new(speed * 0.94, speed),
			SpreadAngle = ALL_AROUND,
			Drag = 5,
			Acceleration = Vector3.new(0, -9, 0),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = curve({ 0, 1.6 }, { 0.5, 0.4 }, { 1, 0 }),
			Size = curve({ 0, 0.9 }, { 0.6, 1 }, { 1, 0 }),
			LightEmission = 0.5,
			Brightness = 2,
		})
	end
	return {
		flash(WHITE, 13),
		shell(1, 48),
		shell(2, 28),
		spec(14, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 3)),
			Lifetime = NumberRange.new(0.9, 1.4),
			Speed = NumberRange.new(20, 52),
			SpreadAngle = ALL_AROUND,
			Drag = 5,
			Acceleration = Vector3.new(0, -8, 0),
			Size = curve({ 0, 0 }, { 0.45, 0 }, { 0.55, 3 }, { 0.68, 0.8 }, { 0.8, 2.4 }, { 1, 0 }),
			LightEmission = 1,
			Brightness = 3,
		}),
		cloud(9, 18),
	}
end

-- Long crystals shoot out, stand still like a spiked ball, then shatter.
function KoStyles.Spikes(look: any): { Spec }
	local function spikes(index: number, count: number, speed: number, size: number): Spec
		return spec(count, {
			Texture = CIRCLE,
			Color = ColorSequence.new(WHITE, colorOf(look, index)),
			Lifetime = NumberRange.new(0.75, 0.85),
			Speed = NumberRange.new(speed * 0.75, speed),
			SpreadAngle = ALL_AROUND,
			Drag = 14,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new(2),
			Size = curve({ 0, size * 0.3 }, { 0.12, size }, { 0.75, size * 0.9 }, { 1, 0 }),
			LightEmission = 0.2,
			Brightness = 1.5,
		})
	end
	return {
		flash(colorOf(look, 2), 12),
		spikes(1, 16, 62, 2),
		spikes(2, 12, 40, 1.4),
		spec(20, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 2), colorOf(look, 3)),
			Lifetime = NumberRange.new(0.9, 1.3),
			Speed = NumberRange.new(18, 44),
			SpreadAngle = ALL_AROUND,
			Drag = 5,
			Acceleration = Vector3.new(0, -26, 0),
			Size = curve({ 0, 0 }, { 0.45, 0 }, { 0.5, 1.8 }, { 1, 0 }),
			LightEmission = 0.8,
			Brightness = 2.5,
		}),
		cloud(8, 16),
	}
end

-- A column of light drops on the spot, rings run over the ground and stars climb the column.
function KoStyles.Pillar(look: any): { Spec }
	local function column(index: number, width: number, bright: number, front: number): Spec
		return spec(1, {
			Texture = CIRCLE,
			Color = ColorSequence.new(colorOf(look, index)),
			Lifetime = NumberRange.new(0.85),
			Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
			Squash = curve({ 0, 3 }, { 0.15, 2 }, { 0.7, 2.2 }, { 1, 3 }),
			Size = curve({ 0, width * 0.4 }, { 0.15, width }, { 0.7, width * 0.85 }, { 1, 0 }),
			Transparency = curve({ 0, 0.1 }, { 0.6, 0.25 }, { 1, 1 }),
			LightEmission = 0.6,
			Brightness = bright,
			ZOffset = front,
		})
	end
	return {
		column(1, 7, 1.5, 0),
		column(2, 4, 2.5, 0.5),
		spec(3, {
			Texture = RING,
			Color = ColorSequence.new(colorOf(look, 2), colorOf(look, 3)),
			EmissionDirection = Enum.NormalId.Top,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			Lifetime = NumberRange.new(0.45, 1),
			Speed = NumberRange.new(0.05),
			Size = NumberSequence.new(2, 14),
			Transparency = curve({ 0, 0 }, { 0.6, 0.1 }, { 1, 1 }),
			LightEmission = 0.6,
			Brightness = 4,
		}),
		spec(24, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 2), colorOf(look, 3)),
			EmissionDirection = Enum.NormalId.Top,
			Lifetime = NumberRange.new(0.6, 1.2),
			Speed = NumberRange.new(8, 46),
			SpreadAngle = Vector2.new(24, 24),
			Drag = 2,
			Rotation = NumberRange.new(0, 90),
			RotSpeed = NumberRange.new(-180, 180),
			Size = curve({ 0, 0.8 }, { 0.3, 2.6 }, { 1, 0 }),
			LightEmission = 0.8,
			Brightness = 3,
			ZOffset = 1,
		}),
		cloud(12, 24),
	}
end

-- A gate of two counter-turning whirls opens, swallows a closing ring, and snaps shut with a spray.
function KoStyles.Portal(look: any): { Spec }
	local function whirl(index: number, size: number, turn: number, front: number): Spec
		return spec(2, {
			Texture = VORTEX,
			Color = ColorSequence.new(colorOf(look, index)),
			Lifetime = NumberRange.new(0.9),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(turn),
			Size = curve({ 0, 1 }, { 0.2, size }, { 0.6, size * 0.9 }, { 0.85, 0.5 }, { 1, 0 }),
			Transparency = curve({ 0, 0.2 }, { 0.8, 0 }, { 1, 0.4 }),
			LightEmission = 0.4,
			Brightness = 4,
			ZOffset = front,
		})
	end
	return {
		whirl(1, 11, 420, 0),
		whirl(2, 7, -620, 0.5),
		spec(2, {
			Texture = RING,
			Color = ColorSequence.new(colorOf(look, 2), colorOf(look, 3)),
			Lifetime = NumberRange.new(0.5, 0.8),
			Size = curve({ 0, 14 }, { 1, 0.5 }),
			Transparency = curve({ 0, 1 }, { 0.3, 0.1 }, { 1, 0 }),
			LightEmission = 0.6,
			Brightness = 4,
			ZOffset = 0.8,
		}),
		spec(24, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 3), colorOf(look, 2)),
			Lifetime = NumberRange.new(1.1, 1.4),
			Speed = NumberRange.new(4, 20),
			SpreadAngle = ALL_AROUND,
			Size = curve({ 0, 0 }, { 0.58, 0 }, { 0.62, 2.4 }, { 1, 0 }),
			LightEmission = 1,
			Brightness = 3,
			ZOffset = 1,
		}),
		cloud(10, 22),
	}
end

-- A dark sun with a blazing crown hangs for a moment, then one last bead of light flares in front of it.
function KoStyles.Eclipse(look: any): { Spec }
	return {
		spec(2, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 1), colorOf(look, 2)),
			Lifetime = NumberRange.new(1),
			Rotation = NumberRange.new(0, 90),
			RotSpeed = NumberRange.new(-70, 70),
			Size = curve({ 0, 4 }, { 0.15, 14 }, { 0.75, 12 }, { 1, 2 }),
			LightEmission = 0.8,
			Brightness = 3,
		}),
		spec(16, {
			Texture = CIRCLE,
			Color = ColorSequence.new(colorOf(look, 3), colorOf(look, 1)),
			Lifetime = NumberRange.new(0.8, 0.95),
			Speed = NumberRange.new(40, 60),
			SpreadAngle = ALL_AROUND,
			Drag = 13,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new(2.2),
			Size = curve({ 0, 0.4 }, { 0.15, 1.5 }, { 0.7, 1.2 }, { 1, 0 }),
			LightEmission = 0.5,
			Brightness = 2,
		}),
		spec(1, {
			Texture = CIRCLE,
			Color = ColorSequence.new(NIGHT),
			Lifetime = NumberRange.new(1),
			Size = curve({ 0, 0 }, { 0.15, 6.5 }, { 0.75, 6 }, { 0.9, 0 }, { 1, 0 }),
			ZOffset = 2,
		}),
		spec(22, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 1), colorOf(look, 2)),
			Lifetime = NumberRange.new(0.8, 1.4),
			Speed = NumberRange.new(16, 40),
			SpreadAngle = ALL_AROUND,
			Drag = 4,
			Size = curve({ 0, 0 }, { 0.2, 1.6 }, { 1, 0 }),
			LightEmission = 0.8,
			Brightness = 2.5,
		}),
		spec(1, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 3)),
			Lifetime = NumberRange.new(1.15),
			Rotation = NumberRange.new(45),
			Size = curve({ 0, 0 }, { 0.62, 0 }, { 0.76, 13 }, { 1, 0 }),
			LightEmission = 1,
			Brightness = 3,
			ZOffset = 3,
		}),
	}
end

-- Stars thrown up that arch over and fall back in burning streaks.
function KoStyles.Meteors(look: any): { Spec }
	return {
		flash(colorOf(look, 1), 13),
		spec(16, {
			Texture = CIRCLE,
			Color = ColorSequence.new(colorOf(look, 1), colorOf(look, 3)),
			EmissionDirection = Enum.NormalId.Top,
			Lifetime = NumberRange.new(1, 1.35),
			Speed = NumberRange.new(34, 52),
			SpreadAngle = Vector2.new(42, 42),
			Acceleration = Vector3.new(0, -85, 0),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new(2.2),
			Size = curve({ 0, 0.5 }, { 0.3, 1.1 }, { 0.85, 1.3 }, { 1, 0 }),
			LightEmission = 0.1,
			Brightness = 1.3,
		}),
		spec(20, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 2), colorOf(look, 3)),
			EmissionDirection = Enum.NormalId.Top,
			Lifetime = NumberRange.new(1, 1.45),
			Speed = NumberRange.new(24, 46),
			SpreadAngle = Vector2.new(50, 50),
			Acceleration = Vector3.new(0, -60, 0),
			Rotation = NumberRange.new(0, 90),
			RotSpeed = NumberRange.new(-240, 240),
			Size = curve({ 0, 0.6 }, { 0.4, 2.4 }, { 1, 0 }),
			LightEmission = 0.5,
			Brightness = 1.8,
		}),
		spec(2, {
			Texture = RING,
			Color = ColorSequence.new(colorOf(look, 3)),
			EmissionDirection = Enum.NormalId.Top,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			Lifetime = NumberRange.new(0.5, 0.8),
			Speed = NumberRange.new(0.05),
			Size = NumberSequence.new(2, 12),
			Transparency = NumberSequence.new(0, 1),
			LightEmission = 0.6,
			Brightness = 3,
		}),
		cloud(10, 20),
	}
end

-- Curtains of light rise around the spot in two colors, sway outwards and fade into stars.
function KoStyles.Aurora(look: any): { Spec }
	local function curtain(index: number, count: number, speed: number, size: number): Spec
		return spec(count, {
			Texture = CIRCLE,
			Color = ColorSequence.new(colorOf(look, index), colorOf(look, 3 - index)),
			EmissionDirection = Enum.NormalId.Front,
			Lifetime = NumberRange.new(1, 1.3),
			Speed = NumberRange.new(speed * 0.7, speed),
			SpreadAngle = Vector2.new(0, 180), -- flat: all around, not up or down
			Drag = 4,
			Acceleration = Vector3.new(0, 7, 0),
			Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
			Squash = curve({ 0, 0.5 }, { 0.25, 2.2 }, { 1, 2.8 }),
			Size = curve({ 0, 0.6 }, { 0.25, size }, { 0.7, size * 0.8 }, { 1, 0 }),
			Transparency = curve({ 0, 0.05 }, { 0.6, 0.25 }, { 1, 1 }),
			LightEmission = 0.05,
			Brightness = 1.25,
		})
	end
	return {
		flash(colorOf(look, 3), 14),
		curtain(1, 12, 26, 3.4),
		curtain(2, 9, 14, 4.2),
		spec(24, {
			Texture = SPARKLE,
			Color = ColorSequence.new(colorOf(look, 3), colorOf(look, 1)),
			Lifetime = NumberRange.new(1, 1.5),
			Speed = NumberRange.new(10, 34),
			SpreadAngle = ALL_AROUND,
			Drag = 3,
			Acceleration = Vector3.new(0, 9, 0),
			Rotation = NumberRange.new(0, 90),
			Size = curve({ 0, 0 }, { 0.35, 0.4 }, { 0.5, 2.6 }, { 0.65, 0.9 }, { 0.8, 2.2 }, { 1, 0 }),
			LightEmission = 1,
			Brightness = 3.5,
			ZOffset = 1,
		}),
		cloud(10, 22),
	}
end

return KoStyles
