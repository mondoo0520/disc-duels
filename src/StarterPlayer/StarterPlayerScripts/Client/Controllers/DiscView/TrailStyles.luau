--!strict
-- Decoration around the core trail, picked by `look.style` of the trail cosmetic. To add one, add a function to STYLES.
-- The core trail itself belongs to DiscView: every style keeps the same readable path in the team or threat color.

export type Decor = {
	setLook: (color: Color3, level: number) -> (),
	setEnabled: (enabled: boolean) -> (),
	clear: () -> (),
	destroy: () -> (),
}

-- `host` is a cylinder whose X axis is the disc axis.
local STYLES: { [string]: (look: any, host: BasePart, lifetime: number) -> Decor } = {}

-- Wide soft band behind the core.
function STYLES.Ribbon(_look, host, lifetime)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0.85, 0, 0)
	top.Parent = host
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(-0.85, 0, 0)
	bottom.Parent = host
	local band = Instance.new("Trail")
	band.Attachment0 = top
	band.Attachment1 = bottom
	band.Lifetime = lifetime
	band.FaceCamera = true
	band.LightEmission = 0.5
	band.LightInfluence = 0
	band.Transparency = NumberSequence.new(0.65, 1)
	band.Enabled = false
	band.Parent = host
	return {
		setLook = function(color, level)
			band.Color = ColorSequence.new(color)
			band.WidthScale = NumberSequence.new(0.8 + 0.2 * level, 0.3)
		end,
		setEnabled = function(enabled)
			band.Enabled = enabled
		end,
		clear = function()
			band:Clear()
		end,
		destroy = function()
			band:Destroy()
			top:Destroy()
			bottom:Destroy()
		end,
	}
end

-- Star dust shed along the path.
function STYLES.Sparks(_look, host, lifetime)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Speed = NumberRange.new(1, 5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 90)
	emitter.LightEmission = 0.4
	emitter.Brightness = 2
	emitter.LightInfluence = 0
	emitter.Enabled = false
	emitter.Parent = host
	return {
		setLook = function(color, level)
			emitter.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(color, 0.5), color)
			emitter.Rate = 40 + 15 * level
			emitter.Size = NumberSequence.new(1.6 + 0.4 * level, 0)
		end,
		setEnabled = function(enabled)
			emitter.Enabled = enabled
		end,
		clear = function()
			emitter:Clear()
		end,
		destroy = function()
			emitter:Destroy()
		end,
	}
end

local TrailStyles = {}

-- Unknown styles are drawn as Ribbon.
function TrailStyles.build(look: any, host: BasePart, lifetime: number): Decor
	local style = STYLES[look.style] or STYLES.Ribbon
	return style(look, host, lifetime)
end

return TrailStyles
