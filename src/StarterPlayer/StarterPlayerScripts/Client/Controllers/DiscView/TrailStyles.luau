--!strict
-- Decoration around the core trail, picked by `look.style` of the trail cosmetic. To add one, add a function to STYLES.
-- The core trail itself belongs to DiscView: every style keeps the same readable path in the team or threat color.
-- A style may add its own `look.colors` next to the team color; a threat turns all of it to the threat color.
-- Budget: 2 trails and 2 emitters per style.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

export type Decor = {
	setLook: (color: Color3, level: number, scale: number?) -> (), -- `scale` shrinks the particles
	setFade: (value: number) -> (), -- 0 as designed, 1 invisible
	setEnabled: (enabled: boolean) -> (),
	clear: () -> (),
	destroy: () -> (),
}

local CIRCLE = "rbxasset://textures/whiteCircle.png"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local RING = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
local WHITE = Color3.new(1, 1, 1)
local NIGHT = Color3.fromRGB(18, 12, 30)
local BEHIND = -0.8 -- ZOffset that keeps particles behind the disc and the core trail

-- `host` is a cylinder whose X axis is the disc axis. It spins in flight.
local STYLES: { [string]: (look: any, host: BasePart, lifetime: number) -> Decor } = {}

local function newSpot(host: BasePart, position: Vector3): Attachment
	local spot = Instance.new("Attachment")
	spot.Position = position
	spot.Parent = host
	return spot
end

-- A band between two spots of the disc. On the axis it runs straight, off the axis it winds around the path.
local function newBand(host: BasePart, a: Vector3, b: Vector3, props: { [string]: any }): Trail
	local band = Instance.new("Trail")
	band.Attachment0 = newSpot(host, a)
	band.Attachment1 = newSpot(host, b)
	band.FaceCamera = true
	band.LightInfluence = 0
	band.Enabled = false
	for name, value in props do
		(band :: any)[name] = value
	end
	band.Parent = host
	return band
end

local function newEmitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.LightInfluence = 0
	emitter.Enabled = false
	for name, value in props do
		(emitter :: any)[name] = value
	end
	emitter.Parent = parent
	return emitter
end

local function scaled(sequence: NumberSequence, factor: number): NumberSequence
	local points = {}
	for index, point in sequence.Keypoints do
		points[index] = NumberSequenceKeypoint.new(point.Time, point.Value * factor, point.Envelope * factor)
	end
	return NumberSequence.new(points)
end

-- `setLook` writes the full size every time, so the scale never adds up.
local function decorOf(parts: { any }, setLook: (color: Color3, level: number) -> ()): Decor
	return {
		setLook = function(color, level, scale)
			setLook(color, level)
			if scale and scale ~= 1 then
				for _, part in parts do
					if part:IsA("ParticleEmitter") then
						part.Size = scaled(part.Size, scale)
					end
				end
			end
		end,
		setFade = function(value)
			for _, part in parts do
				part.LocalTransparencyModifier = value
			end
		end,
		setEnabled = function(enabled)
			for _, part in parts do
				part.Enabled = enabled
			end
		end,
		clear = function()
			for _, part in parts do
				part:Clear()
			end
		end,
		destroy = function()
			for _, part in parts do
				if part:IsA("Trail") then
					part.Attachment0:Destroy()
					part.Attachment1:Destroy()
					part:Destroy()
				else
					local spot = part.Parent
					part:Destroy()
					if spot and spot:IsA("Attachment") and #spot:GetChildren() == 0 then
						spot:Destroy()
					end
				end
			end
		end,
	}
end

-- Own color of the skin, unless the disc is a threat right now.
local function own(look: any, index: number, color: Color3): Color3
	local colors = look.colors
	if color == Config.ThreatColor or not colors then
		return color
	end
	return colors[index] or colors[1] or color
end

-- Wide soft band behind the core.
function STYLES.Ribbon(_look, host, lifetime)
	local band = newBand(host, Vector3.new(0.85, 0, 0), Vector3.new(-0.85, 0, 0), {
		Lifetime = lifetime,
		LightEmission = 0.5,
		Transparency = NumberSequence.new(0.65, 1),
	})
	return decorOf({ band }, function(color, level)
		band.Color = ColorSequence.new(color)
		band.WidthScale = NumberSequence.new(0.8 + 0.2 * level, 0.3)
	end)
end

-- Star dust shed along the path.
function STYLES.Sparks(_look, host, lifetime)
	local emitter = newEmitter(host, {
		Texture = SPARKLE,
		Lifetime = NumberRange.new(lifetime * 0.6, lifetime),
		Speed = NumberRange.new(1, 5),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 90),
		LightEmission = 0.4,
		Brightness = 2,
	})
	return decorOf({ emitter }, function(color, level)
		emitter.Color = ColorSequence.new(WHITE:Lerp(color, 0.5), color)
		emitter.Rate = 40 + 15 * level
		emitter.Size = NumberSequence.new(1.6 + 0.4 * level, 0)
	end)
end

-- Soap bubbles that swell, drift up and pop.
function STYLES.Bubbles(look, host, lifetime)
	local bubbles = newEmitter(host, {
		Texture = RING,
		Lifetime = NumberRange.new(lifetime * 0.8, lifetime * 1.3),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 6, 0),
		LightEmission = 0.3,
		Brightness = 2,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.85, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local drops = newEmitter(host, {
		Texture = CIRCLE,
		Lifetime = NumberRange.new(lifetime * 0.5, lifetime),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(180, 180),
		Transparency = NumberSequence.new(0.1, 0.6),
	})
	return decorOf({ bubbles, drops }, function(color, level)
		bubbles.Color = ColorSequence.new(color)
		bubbles.Rate = 26 + 8 * level
		bubbles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6, 0.2),
			NumberSequenceKeypoint.new(0.8, 1.7 + 0.3 * level, 0.6),
			NumberSequenceKeypoint.new(1, 2.4 + 0.3 * level, 0.6),
		})
		drops.Color = ColorSequence.new(own(look, 1, color))
		drops.Rate = 14 + 6 * level
		drops.Size = NumberSequence.new(0.45, 0.1)
	end)
end

-- Two threads wound around the core by the spin of the disc.
function STYLES.Twin(look, host, lifetime)
	local props = {
		Lifetime = lifetime * 1.2,
		LightEmission = 0.6,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.6, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}
	local first = newBand(host, Vector3.new(0.17, 1.05, 0), Vector3.new(-0.17, 1.05, 0), props)
	local second = newBand(host, Vector3.new(0.17, -1.05, 0), Vector3.new(-0.17, -1.05, 0), props)
	return decorOf({ first, second }, function(color, level)
		first.Color = ColorSequence.new(color:Lerp(WHITE, 0.25))
		second.Color = ColorSequence.new(own(look, 1, color))
		local width = NumberSequence.new(0.9 + 0.25 * level, 0.6)
		first.WidthScale = width
		second.WidthScale = width
	end)
end

-- Fat little clouds left behind.
function STYLES.Puffs(look, host, lifetime)
	local clouds = newEmitter(host, {
		Texture = SMOKE,
		Lifetime = NumberRange.new(lifetime * 0.9, lifetime * 1.4),
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		ZOffset = BEHIND,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.6, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	return decorOf({ clouds }, function(color, level)
		-- White where it leaves the disc, the team color where it lingers.
		clouds.Color = ColorSequence.new(own(look, 1, color), color:Lerp(WHITE, 0.15))
		clouds.Rate = 34 + 8 * level
		clouds.Size = NumberSequence.new(1.5 + 0.25 * level, 2.8 + 0.4 * level)
	end)
end

-- A flaring tail that narrows to a point, shedding embers.
function STYLES.Comet(look, host, lifetime)
	local tail = newBand(host, Vector3.new(1.15, 0, 0), Vector3.new(-1.15, 0, 0), {
		Lifetime = lifetime * 1.3,
		LightEmission = 0.8,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.5, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local embers = newEmitter(host, {
		Texture = SPARKLE,
		Lifetime = NumberRange.new(lifetime * 0.8, lifetime * 1.6),
		Speed = NumberRange.new(3, 9),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Rotation = NumberRange.new(0, 90),
		RotSpeed = NumberRange.new(-200, 200),
		LightEmission = 0.8,
		Brightness = 2.5,
	})
	local glow = newEmitter(host, {
		Texture = CIRCLE,
		Lifetime = NumberRange.new(lifetime * 0.35, lifetime * 0.5),
		Speed = NumberRange.new(0),
		Rate = 60,
		LightEmission = 0.8,
		ZOffset = BEHIND,
		Transparency = NumberSequence.new(0.55, 1),
	})
	return decorOf({ tail, embers, glow }, function(color, level)
		tail.Color = ColorSequence.new(color:Lerp(WHITE, 0.3), color)
		tail.WidthScale = NumberSequence.new(1 + 0.2 * level, 0)
		embers.Color = ColorSequence.new(own(look, 1, color), own(look, 2, color))
		embers.Rate = 45 + 20 * level
		embers.Size = NumberSequence.new(1.5 + 0.4 * level, 0)
		glow.Color = ColorSequence.new(own(look, 1, color), color)
		glow.Size = NumberSequence.new(2 + 0.2 * level, 0.2)
	end)
end

-- Rings that spread flat over the ground, like a stone skipping on water.
function STYLES.Ripples(look, host, lifetime)
	local spot = newSpot(host, Vector3.zero)
	local function newRipple(rate: number, life: number): ParticleEmitter
		return newEmitter(spot, {
			Texture = RING,
			EmissionDirection = Enum.NormalId.Right,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			Speed = NumberRange.new(0.05),
			Lifetime = NumberRange.new(life),
			Rate = rate,
			LightEmission = 0.6,
			Brightness = 3,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.5, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
	end
	local wide = newRipple(15, lifetime * 1.5)
	local inner = newRipple(30, lifetime)
	return decorOf({ wide, inner }, function(color, level)
		wide.Color = ColorSequence.new(own(look, 1, color), color)
		wide.Size = NumberSequence.new(1.2, 4.6 + 0.8 * level)
		inner.Color = ColorSequence.new(own(look, 2, color), color)
		inner.Size = NumberSequence.new(0.6, 2.2 + 0.4 * level)
	end)
end

-- Two bright rails above and below the core with slow glitter between them.
function STYLES.Rails(look, host, lifetime)
	local props = {
		Lifetime = lifetime * 1.3,
		LightEmission = 0.5,
		Brightness = 1.6,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.75, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}
	local top = newBand(host, Vector3.new(1.1, 0, 0), Vector3.new(0.88, 0, 0), props)
	local bottom = newBand(host, Vector3.new(-0.88, 0, 0), Vector3.new(-1.1, 0, 0), props)
	local glitter = newEmitter(host, {
		Texture = SPARKLE,
		Lifetime = NumberRange.new(lifetime, lifetime * 1.8),
		Speed = NumberRange.new(0.5, 3),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 45),
		LightEmission = 0.8,
		Brightness = 3,
	})
	return decorOf({ top, bottom, glitter }, function(color, level)
		local gold = ColorSequence.new(own(look, 1, color))
		local width = NumberSequence.new(0.9 + 0.15 * level)
		top.Color, bottom.Color = gold, gold
		top.WidthScale, bottom.WidthScale = width, width
		glitter.Color = ColorSequence.new(own(look, 2, color), own(look, 1, color))
		glitter.Rate = 30 + 12 * level
		glitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 1.8 + 0.4 * level, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		})
	end)
end

-- A string of small dark suns with bright crowns, threaded by two winding bands.
function STYLES.Eclipse(look, host, lifetime)
	local props = {
		Lifetime = lifetime * 1.2,
		LightEmission = 0.6,
		Transparency = NumberSequence.new(0.1, 1),
	}
	local first = newBand(host, Vector3.new(0.13, 1.1, 0), Vector3.new(-0.13, 1.1, 0), props)
	local second = newBand(host, Vector3.new(0.13, -1.1, 0), Vector3.new(-0.13, -1.1, 0), props)
	local spot = newSpot(host, Vector3.zero)
	local sun = {
		Texture = CIRCLE,
		Lifetime = NumberRange.new(lifetime * 1.5),
		Speed = NumberRange.new(0),
		Rate = 20,
	}
	local crown = newEmitter(spot, sun)
	crown.LightEmission = 0.4
	crown.Brightness = 1.6
	crown.ZOffset = BEHIND - 0.4
	local dark = newEmitter(spot, sun)
	dark.ZOffset = BEHIND
	return decorOf({ first, second, crown, dark }, function(color, level)
		first.Color = ColorSequence.new(own(look, 2, color))
		second.Color = ColorSequence.new(own(look, 1, color))
		local size = 1.2 + 0.2 * level
		crown.Color = ColorSequence.new(own(look, 1, color), own(look, 2, color))
		crown.Size = NumberSequence.new(size, 0)
		dark.Color = ColorSequence.new(NIGHT)
		dark.Size = NumberSequence.new(size * 0.76, 0)
	end)
end

-- Snow shaken off the disc: it hangs for a moment and sinks.
function STYLES.Snowfall(look, host, lifetime)
	local snow = newEmitter(host, {
		Texture = CIRCLE,
		Lifetime = NumberRange.new(lifetime * 1.2, lifetime * 2),
		Speed = NumberRange.new(1, 5),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -7, 0),
		Drag = 1,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.7, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local glints = newEmitter(host, {
		Texture = SPARKLE,
		Lifetime = NumberRange.new(lifetime * 0.5, lifetime),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 90),
		LightEmission = 0.7,
		Brightness = 2.5,
	})
	return decorOf({ snow, glints }, function(color, level)
		snow.Color = ColorSequence.new(own(look, 1, color), color:Lerp(WHITE, 0.4))
		snow.Rate = 64 + 14 * level
		snow.Size = NumberSequence.new(0.7 + 0.1 * level, 0.35)
		glints.Color = ColorSequence.new(own(look, 1, color))
		glints.Rate = 14 + 8 * level
		glints.Size = NumberSequence.new(1.6 + 0.3 * level, 0)
	end)
end

-- Two curtains of light that stand over the path, one behind the other.
function STYLES.Curtain(look, host, lifetime)
	local function newCurtain(low: number, high: number, clear: number): Trail
		return newBand(host, Vector3.new(high, 0, 0), Vector3.new(low, 0, 0), {
			Lifetime = lifetime * 1.5,
			LightEmission = 0.1, -- more washes the colors out against the sky
			Brightness = 1.2,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, clear),
				NumberSequenceKeypoint.new(0.6, clear + 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
	end
	local near = newCurtain(0.3, 1.5, 0.1)
	local far = newCurtain(1.1, 2.3, 0.3)
	local dust = newEmitter(host, {
		Texture = SPARKLE,
		Lifetime = NumberRange.new(lifetime, lifetime * 1.6),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 5, 0),
		LightEmission = 0.8,
		Brightness = 2,
	})
	return decorOf({ near, far, dust }, function(color, level)
		near.Color = ColorSequence.new(own(look, 1, color), own(look, 2, color))
		far.Color = ColorSequence.new(own(look, 2, color), own(look, 1, color))
		local width = NumberSequence.new(0.9 + 0.1 * level, 1.1)
		near.WidthScale, far.WidthScale = width, width
		dust.Color = ColorSequence.new(own(look, 1, color), own(look, 2, color))
		dust.Rate = 18 + 8 * level
		dust.Size = NumberSequence.new(1.3 + 0.25 * level, 0)
	end)
end

-- A band of countless stars with a soft cloud of light in it and one bright thread around it.
function STYLES.MilkyWay(look, host, lifetime)
	local thread = newBand(host, Vector3.new(0.12, 1.15, 0), Vector3.new(-0.12, 1.15, 0), {
		Lifetime = lifetime * 1.5,
		LightEmission = 0.2,
		Transparency = NumberSequence.new(0.05, 1),
	})
	local cloud = newEmitter(host, {
		Texture = SMOKE,
		Lifetime = NumberRange.new(lifetime * 1.2, lifetime * 1.7),
		Speed = NumberRange.new(0.2, 1),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		LightEmission = 0.1,
		ZOffset = BEHIND,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.6, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local stars = newEmitter(host, {
		Texture = SPARKLE,
		Lifetime = NumberRange.new(lifetime * 1.2, lifetime * 2.4),
		Speed = NumberRange.new(0.5, 4),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 90),
		Drag = 2,
		LightEmission = 0.6,
		Brightness = 2,
	})
	return decorOf({ thread, cloud, stars }, function(color, level)
		thread.Color = ColorSequence.new(own(look, 1, color), own(look, 2, color))
		thread.WidthScale = NumberSequence.new(1 + 0.2 * level, 0.5)
		cloud.Color = ColorSequence.new(own(look, 2, color), color)
		cloud.Rate = 26 + 6 * level
		cloud.Size = NumberSequence.new(1.8 + 0.25 * level, 3 + 0.4 * level)
		stars.Color = ColorSequence.new(own(look, 1, color), own(look, 2, color))
		stars.Rate = 70 + 20 * level
		stars.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 1.1 + 0.2 * level, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		})
	end)
end

local TrailStyles = {}

function TrailStyles.has(style: any): boolean
	return STYLES[style] ~= nil
end

-- Unknown styles are drawn as Ribbon.
function TrailStyles.build(look: any, host: BasePart, lifetime: number): Decor
	local style = STYLES[look.style] or STYLES.Ribbon
	return style(look, host, lifetime)
end

return TrailStyles
