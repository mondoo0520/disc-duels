--!strict
-- One-shot moments of the fight: throw, bounce, parry, miss, dash, KO and the winner showcase, each with its
-- particles, sound layers and camera kick. Reads simulation state, never writes it.
-- Everything is pooled per match under Workspace.ClientFx and removed when the match ends.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Skills = (require :: any)(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Skills"))
local Cosmetics = require(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Arena = require(script.Parent.Arena)
local Audio = require(script.Parent.Audio)
local Camera = require(script.Parent.Camera)
local KoStyles = require(script.KoStyles)

local FLASH_TIME = 0.2
local PARRY_FLASH_TIME = 0.12
local PARRY_RING_TIME = 0.25
local KO_RING_TIME = 0.4
local KO_SCREEN_HEIGHT = 0.2 -- burst size as a share of the screen height
local KO_MIN_SIZE = 9 -- studs, so a close KO is still bigger than the character
local KO_MAX_SHARE = 0.35 -- of the screen height: my own KO bursts right in front of the camera
local KO_MAX_SIZE = 24
local RING_COUNT = 8
local FLASH_COUNT = 6
local SLOW = 0.1 -- particle time scale during a hit stop
local SUDDEN_POWER = 1.3
local MISS_COLOR = Color3.fromRGB(150, 156, 168)

-- Camera kick and loudness by who is involved. Contact is the hit itself, burst comes FLASH_TIME later.
type Feel = { punch: number, contact: number, burst: number, gain: number }
local KO_TAKEN: Feel = { punch = 1, contact = 0.5, burst = 0.8, gain = 1.2 }
local KO_DEALT: Feel = { punch = 0.6, contact = 0.35, burst = 0.65, gain = 1.2 }
local KO_OTHER: Feel = { punch = 0, contact = 0, burst = 0.2, gain = 0.7 }
local PARRY_STOP = 0.1 -- my own parry, the strongest moment of the game
local PARRY_STOP_OTHER = 0.04

-- More particles of the skin for a higher rarity. Never more shake, stop or size.
local RARITY_AMOUNT: { [string]: number } = {
	Default = 1,
	Common = 1.4,
	Uncommon = 1.7,
	Rare = 2,
	Epic = 2.4,
	Legendary = 2.8,
}
local ECHO_FROM = RARITY_AMOUNT.Rare -- KO effects from this rarity on burst a second time
local ECHO_DELAY = 0.16

-- Winner showcase: seconds into the result stage when the KO effect of the winner plays, behind the winner.
local SHOW_TIMES = { 0.7, 2.2 }
local SHOW_SIZE = 7
local SHOW_BEHIND = 3.5

local STREAK_HEIGHTS = { 1.6, 0, -1.8 } -- head, waist and shin level

type Spec = KoStyles.Spec
type Emitter = { emitter: ParticleEmitter, spec: Spec }
type Rig = { spot: Attachment, emitters: { Emitter }, slowUntil: number }
type RigPool = { rigs: { Rig }, next: number }
type Ring = {
	left: Attachment,
	right: Attachment,
	beams: { Beam },
	startedAt: number,
	duration: number,
	radius: number,
	center: Vector3,
	flat: boolean,
}
type Streaks = { part: Part, trails: { Trail }, untilTime: number }
type Hidden = { character: Instance, parts: { any } }
type Flash = { highlight: Highlight, untilTime: number }
type SlotState = { ko: boolean?, dashSeq: number?, missSeq: number?, streaks: Streaks?, hidden: Hidden? }

local BOUNCE_SPECS: { Spec } = {
	{
		count = 9,
		tint = true,
		props = {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Lifetime = NumberRange.new(0.15, 0.3),
			Speed = NumberRange.new(10, 22),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 4,
			Size = NumberSequence.new(1.1, 0),
			LightEmission = 1,
			LightInfluence = 0,
		},
	},
}
-- Bits in the colors of the disc skin, on every contact.
local CHIP_SPECS: { Spec } = {
	{
		count = 5,
		tint = true,
		solid = true,
		props = {
			Texture = "rbxasset://textures/whiteCircle.png",
			Lifetime = NumberRange.new(0.25, 0.5),
			Speed = NumberRange.new(14, 30),
			SpreadAngle = Vector2.new(55, 55),
			Acceleration = Vector3.new(0, -35, 0),
			Drag = 2.5,
			Size = NumberSequence.new(0.5, 0),
			LightInfluence = 0,
		},
	},
}
-- Streaks along the way of the disc.
local IMPACT_SPECS: { Spec } = {
	{
		count = 12,
		tint = true,
		props = {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Lifetime = NumberRange.new(0.18, 0.32),
			Speed = NumberRange.new(35, 75),
			SpreadAngle = Vector2.new(22, 22),
			Drag = 6,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = NumberSequence.new(1.2),
			Size = NumberSequence.new(1.3, 0),
			LightEmission = 1,
			LightInfluence = 0,
			Brightness = 2,
		},
	},
}
local PARRY_SPECS: { Spec } = {
	{
		count = 1,
		props = {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Lifetime = NumberRange.new(0.16),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 45),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 5),
				NumberSequenceKeypoint.new(0.3, 6),
				NumberSequenceKeypoint.new(1, 3),
			}),
			Transparency = NumberSequence.new(0, 1),
			LightEmission = 1,
			LightInfluence = 0,
			Brightness = 3,
		},
	},
	{
		count = 12,
		tint = true,
		props = {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Lifetime = NumberRange.new(0.15, 0.25),
			Speed = NumberRange.new(20, 34),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 5,
			Size = NumberSequence.new(0.9, 0),
			LightEmission = 1,
			LightInfluence = 0,
		},
	},
}

local Effects = {}

local connection: RBXScriptConnection? = nil
local folder: Folder? = nil
local matchFolder: Folder? = nil -- pooled instances of the current match
local anchor: Part? = nil
local pools: { [string]: RigPool } = {}
local rings: { Ring } = {}
local nextRing = 1
local slots: { SlotState } = {}
local currentMatch: Folder? = nil
local generation = 0 -- bumped on cleanup so delayed steps of an old match do nothing
local flashes: { Flash } = {}
local nextFlash = 1
local attackDirs: { [number]: Vector3 } = {} -- last flight direction of the attack of each slot
local attackSkins: { [number]: any } = {} -- and the cosmetic of the disc it flew with
local resultAt = 0
local shownBursts = 0

-- Shared folder for everything the client draws in the world.
function Effects.getFolder(): Folder
	local found = folder
	if not found or not found.Parent then
		found = Workspace:FindFirstChild("ClientFx") :: Folder?
		if not found then
			found = Instance.new("Folder")
			found.Name = "ClientFx"
			found.Parent = Workspace
		end
		folder = found
	end
	return found :: Folder
end

local function numberAttribute(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function scaled(sequence: NumberSequence, factor: number): NumberSequence
	local points = {}
	for index, point in sequence.Keypoints do
		points[index] = NumberSequenceKeypoint.new(point.Time, point.Value * factor, point.Envelope * factor)
	end
	return NumberSequence.new(points)
end

local function getAnchor(): Part
	local part = anchor
	if part and part.Parent then
		return part
	end
	local holder = Instance.new("Folder")
	holder.Name = "Effects"
	holder.Parent = Effects.getFolder()
	matchFolder = holder

	part = Instance.new("Part")
	part.Name = "Anchor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 0.1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	part.Parent = holder
	anchor = part
	return part
end

local function getPool(key: string, size: number, specs: { Spec }): RigPool
	local existing = pools[key]
	if existing then
		return existing
	end
	local pool: RigPool = { rigs = {}, next = 1 }
	for index = 1, size do
		local spot = Instance.new("Attachment")
		spot.Name = key
		local emitters: { Emitter } = {}
		for _, spec in specs do
			local emitter = Instance.new("ParticleEmitter")
			emitter.Enabled = false
			for name, value in spec.props do
				(emitter :: any)[name] = value
			end
			emitter.Parent = spot
			table.insert(emitters, { emitter = emitter, spec = spec })
		end
		spot.Parent = getAnchor()
		pool.rigs[index] = { spot = spot, emitters = emitters, slowUntil = 0 }
	end
	pools[key] = pool
	return pool
end

-- `along` turns the cone of the emitters to a direction (up when nil), `amount` multiplies the particle count,
-- `stop` holds the burst almost still for that many seconds before it opens.
local function fire(
	pool: RigPool,
	position: Vector3,
	color: Color3,
	scale: number,
	along: Vector3?,
	amount: number?,
	stop: number?
)
	local rig = pool.rigs[pool.next]
	pool.next = pool.next % #pool.rigs + 1
	rig.spot.WorldCFrame = if along
		then CFrame.lookAlong(position, along) * CFrame.Angles(math.rad(-90), 0, 0)
		else CFrame.new(position)
	rig.slowUntil = if stop and stop > 0 then os.clock() + stop else 0
	for _, item in rig.emitters do
		local emitter, spec = item.emitter, item.spec
		local props = spec.props
		if spec.tint then
			emitter.Color = if spec.solid
				then ColorSequence.new(color)
				else ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
		end
		emitter.Size = scaled(props.Size, scale)
		emitter.Speed = NumberRange.new(props.Speed.Min * scale, props.Speed.Max * scale)
		emitter.TimeScale = if rig.slowUntil > 0 then SLOW else 1
		emitter:Emit(math.round(spec.count * (amount or 1)))
	end
end

local function releaseSlow(now: number)
	for _, pool in pools do
		for _, rig in pool.rigs do
			if rig.slowUntil > 0 and now >= rig.slowUntil then
				rig.slowUntil = 0
				for _, item in rig.emitters do
					item.emitter.TimeScale = 1
				end
			end
		end
	end
end

local function amountOf(item: any): number
	return (item and RARITY_AMOUNT[item.rarity]) or 1
end

-- `skin` is the disc cosmetic. The accent color comes on top, so a plain disc sheds one color only.
local function fireChips(position: Vector3, along: Vector3, skin: any, power: number, stop: number?)
	if not skin then
		return
	end
	local pool = getPool("Chips", 6, CHIP_SPECS)
	local amount = math.min(amountOf(skin) * power, 4)
	fire(pool, position, skin.look.body, 1, along, amount, stop)
	if skin.look.accent then
		fire(pool, position, skin.look.accent, 1, along, amount * 0.6, stop)
	end
end

-- Thin circle made of two curved beams.
local function newRing(): Ring
	local left = Instance.new("Attachment")
	local right = Instance.new("Attachment")
	left.Name, right.Name = "RingLeft", "RingRight"
	local beams = {}
	for index = 1, 2 do
		local beam = Instance.new("Beam")
		beam.Attachment0 = left
		beam.Attachment1 = right
		beam.Segments = 24
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Enabled = false
		beam.Parent = left
		beams[index] = beam
	end
	left.Parent = getAnchor()
	right.Parent = getAnchor()
	return {
		left = left,
		right = right,
		beams = beams,
		startedAt = 0,
		duration = 0,
		radius = 0,
		center = Vector3.zero,
		flat = true,
	}
end

local function drawRing(ring: Ring, now: number)
	if ring.duration == 0 then
		return
	end
	local t = math.max(0, now - ring.startedAt) / ring.duration -- negative while a hit stop holds it
	if t >= 1 then
		ring.duration = 0
		for _, beam in ring.beams do
			beam.Enabled = false
		end
		return
	end
	local radius = ring.radius * (0.35 + 0.65 * (1 - (1 - t) * (1 - t)))
	local width = math.max(0.05, 0.28 * (1 - t)) * math.max(1, ring.radius / 5)
	-- Flat rings lie on the flight plane, the others face the camera.
	local frame = CFrame.new(ring.center)
	if not ring.flat then
		local camera = Workspace.CurrentCamera
		if camera then
			frame = (camera.CFrame.Rotation + ring.center) * CFrame.Angles(math.rad(90), 0, 0)
		end
	end
	ring.left.WorldCFrame = frame * CFrame.new(-radius, 0, 0) * CFrame.Angles(0, math.rad(-90), 0)
	ring.right.WorldCFrame = frame * CFrame.new(radius, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
	local transparency = NumberSequence.new(t * t)
	for index, beam in ring.beams do
		local curve = radius * 4 / 3 * (if index == 1 then 1 else -1)
		beam.CurveSize0 = curve
		beam.CurveSize1 = curve
		beam.Width0 = width
		beam.Width1 = width
		beam.Transparency = transparency
		beam.Enabled = true
	end
end

local function buildRings()
	if #rings == 0 then
		for index = 1, RING_COUNT do
			rings[index] = newRing()
		end
	end
end

local function playRing(center: Vector3, radius: number, color: Color3, duration: number, flat: boolean, stop: number?)
	buildRings()
	local ring = rings[nextRing]
	nextRing = nextRing % RING_COUNT + 1
	ring.startedAt = os.clock() + (stop or 0)
	ring.duration = duration
	ring.radius = radius
	ring.center = center
	ring.flat = flat
	for _, beam in ring.beams do
		beam.Color = ColorSequence.new(color)
	end
	drawRing(ring, ring.startedAt)
end

-- Sudden death on the clock of the HUD, not the simulation clock.
function Effects.isSudden(match: Folder): boolean
	local at = match:GetAttribute("SuddenAtClock")
	return match:GetAttribute("Phase") == "Round"
		and match:GetAttribute("Mode") ~= "Practice"
		and type(at) == "number"
		and at > 0
		and Workspace:GetServerTimeNow() >= at
end

-- Remembers how the attack of a slot flies. The disc has already turned home when a KO arrives.
function Effects.setAttack(slot: number, dir: Vector3, skin: any)
	attackDirs[slot] = dir
	attackSkins[slot] = skin
end

-- 0 at the normal disc speed, 1 at the fastest.
local function heat(speed: number): number
	return math.clamp((speed - Config.DiscSpeed) / (Config.MaxDiscSpeed - Config.DiscSpeed), 0, 1)
end

function Effects.throwOff(match: Folder, mine: boolean, position: Vector3, dir: Vector3, color: Color3, skin: any)
	local power = if Effects.isSudden(match) then SUDDEN_POWER else 1
	fireChips(position, dir, skin, 0.8 * power)
	playRing(position, 1.6 * power, color, 0.14, false)
	Audio.play("Throw", position, if power > 1 then 1.15 else 1, if mine then 1 else 0.9)
	if mine then
		Camera.addPunch(-dir, 0.3 * power)
	end
end

-- `normal` points away from the wall. Every bounce of a throw glints bigger and sounds higher.
function Effects.bounce(
	match: Folder,
	mine: boolean,
	position: Vector3,
	normal: Vector3,
	color: Color3,
	skin: any,
	bounces: number,
	speed: number
)
	local sudden = Effects.isSudden(match)
	local power = (0.9 + 0.12 * bounces) * (if sudden then SUDDEN_POWER else 1)
	fire(getPool("Bounce", 5, BOUNCE_SPECS), position, color, power)
	fireChips(position, normal, skin, power * 0.8)
	playRing(position, 1.3 * power, color, 0.16, false)
	Audio.play("Bounce", position, 0.88 + 0.09 * bounces + 0.25 * heat(speed), 0.75 + 0.1 * bounces)
	if sudden then
		Camera.addShake(if mine then 0.14 else 0.1, 0.12)
	end
end

-- `position` is in front of the parrying character, so the flash does not cover the body.
-- `involved` is true when it was my disc that got parried. Returns how long the disc should stand still.
local parryListeners: { (mine: boolean, involved: boolean, character: Instance?, color: Color3) -> () } = {}

-- Every parry that is drawn. `involved`: it was my disc that came back.
function Effects.onParry(fn: (mine: boolean, involved: boolean, character: Instance?, color: Color3) -> ())
	table.insert(parryListeners, fn)
end

function Effects.parry(
	mine: boolean,
	involved: boolean,
	character: Instance?,
	position: Vector3,
	dir: Vector3,
	color: Color3,
	skin: any,
	speed: number
): number
	local hot = heat(speed)
	local stop = if mine then PARRY_STOP else PARRY_STOP_OTHER
	for _, fn in parryListeners do
		task.spawn(fn, mine, involved, character, color)
	end
	local scale = (if mine then 1 else 0.75) * (0.9 + 0.35 * hot)
	fire(getPool("Parry", 2, PARRY_SPECS), position, color, scale, nil, nil, stop)
	fire(getPool("Impact", 3, IMPACT_SPECS), position, color, scale, dir, nil, stop)
	fireChips(position, dir, skin, if mine then 1.6 else 1, stop)
	playRing(position, 2.8 * scale, Color3.new(1, 1, 1):Lerp(color, 0.35), PARRY_RING_TIME, false, stop)

	local pitch = 0.95 + 0.35 * hot
	Audio.play("Parry", position, pitch, if mine then 1.3 else 0.8)
	Audio.play("Thump", position, 1.3 + 0.2 * hot, if mine then 1.1 else 0.35)
	if mine then
		playRing(position, 4.6 * scale, color, PARRY_RING_TIME + 0.1, false, stop)
		if character then
			Effects.flash(character, color, PARRY_FLASH_TIME, 0.5)
		end
		Camera.addPunch(-dir, 1)
		Camera.addShake(0.8 + 0.2 * hot, 0.28)
	elseif involved then
		Camera.addShake(0.2, 0.15)
	end
	return stop
end

-- A parry that met nothing: gray, small and dull, with no kick at all.
local function playMiss(root: BasePart, mine: boolean)
	local position = root.Position + root.CFrame.LookVector * 1.8
	playRing(position, 1.3, MISS_COLOR, 0.18, true)
	Audio.play("Miss", position, 0.7, if mine then 0.55 else 0.25)
end

local function koPool(id: any): RigPool
	local look = Cosmetics.get("KO", id).look
	local style = if KoStyles[look.style] then look.style else "Pop"
	-- By id: two effects may share a style with different colors.
	return getPool("KO_" .. Cosmetics.get("KO", id).id, 3, KoStyles[style](look))
end

-- The biggest moment on screen: sized by distance to stay near KO_SCREEN_HEIGHT.
-- `fixedSize` in studs overrides that.
function Effects.koBurst(position: Vector3, id: any, color: Color3, gain: number, fixedSize: number?)
	local size = fixedSize or KO_MIN_SIZE
	local camera = Workspace.CurrentCamera
	if camera and not fixedSize then
		local distance = (camera.CFrame.Position - position).Magnitude
		local viewHeight = 2 * distance * math.tan(math.rad(camera.FieldOfView) / 2)
		size = math.clamp(viewHeight * KO_SCREEN_HEIGHT, KO_MIN_SIZE, KO_MAX_SIZE)
		size = math.min(size, viewHeight * KO_MAX_SHARE)
	end
	fire(koPool(id), position, color, size / KoStyles.BaseSize)
	playRing(position, size * 0.6, color, KO_RING_TIME, false)
	Audio.play("KO", position, 1, gain)
	Audio.play("Thump", position, 0.75, gain)
	if amountOf(Cosmetics.get("KO", id)) >= ECHO_FROM then
		local mark = generation
		task.delay(ECHO_DELAY, function()
			if mark == generation then
				local above = position + Vector3.new(0, size * 0.2, 0)
				fire(koPool(id), above, color, size * 0.65 / KoStyles.BaseSize)
				playRing(above, size * 0.8, color, KO_RING_TIME, false)
			end
		end)
	end
end

local function buildFlashes()
	if #flashes == 0 then
		getAnchor()
		for index = 1, FLASH_COUNT do
			local highlight = Instance.new("Highlight")
			highlight.Name = "BodyFlash"
			highlight.OutlineTransparency = 0
			highlight.Enabled = false
			highlight.Parent = matchFolder
			flashes[index] = { highlight = highlight, untilTime = 0 }
		end
	end
end

-- Whole body in one flat color.
function Effects.flash(character: Instance, color: Color3, duration: number, transparency: number)
	buildFlashes()
	local flash = flashes[nextFlash]
	nextFlash = nextFlash % FLASH_COUNT + 1
	flash.untilTime = os.clock() + duration
	local highlight = flash.highlight
	highlight.Adornee = character
	highlight.FillColor = color
	highlight.FillTransparency = transparency
	highlight.OutlineColor = color
	highlight.Enabled = true
end

local function updateFlashes(now: number)
	for _, flash in flashes do
		if flash.untilTime > 0 and now >= flash.untilTime then
			flash.untilTime = 0
			flash.highlight.Enabled = false
			flash.highlight.Adornee = nil
		end
	end
end

local function hostOf(id: number): Instance?
	local player = MatchState.getPlayer(id)
	if player then
		return player
	end
	local root = MatchState.getRoot(id)
	return if root then root.Parent else nil
end

-- Player or bot model that carries the Equip attributes of a slot.
function Effects.hostOf(match: Folder, slot: number): Instance?
	if slot < 1 or slot > MatchState.MAX_SLOTS then
		return nil
	end
	local id = MatchState.idOf(match, slot)
	return if id ~= 0 then hostOf(id) else nil
end

function Effects.teamColor(match: Folder, mySlot: number, slot: number): Color3
	local mine = slot >= 1
		and slot <= MatchState.MAX_SLOTS
		and MatchState.teamOf(match, slot) == MatchState.teamOf(match, mySlot)
	return if mine then Config.TeamColorMine else Config.TeamColorEnemy
end

-- Local-only hiding, so nothing limp stays behind after the burst. Undone when KO clears.
local function applyHidden(hidden: Hidden, value: number)
	for _, part in hidden.parts do
		part.LocalTransparencyModifier = value
	end
end

local function hide(state: SlotState, character: Instance)
	local parts = {}
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			table.insert(parts, item)
		end
	end
	state.hidden = { character = character, parts = parts }
end

local function show(state: SlotState)
	local hidden = state.hidden
	if hidden then
		state.hidden = nil
		applyHidden(hidden, 0)
	end
end

-- The hit freezes in a white flash with a sharp contact, then the KO effect of the attacker bursts.
local function playKO(match: Folder, mySlot: number, slot: number, state: SlotState, root: BasePart)
	local character = root.Parent
	if not character then
		return
	end
	local attacker = numberAttribute(root, "KOBySlot")
	local feel = if slot == mySlot then KO_TAKEN elseif attacker == mySlot then KO_DEALT else KO_OTHER
	local dir = attackDirs[attacker] or -root.CFrame.LookVector
	local contact = root.Position - dir
	Effects.flash(character, Color3.new(1, 1, 1), FLASH_TIME, 0)
	fire(getPool("Impact", 3, IMPACT_SPECS), contact, Effects.teamColor(match, mySlot, attacker), 1.2, dir)
	fireChips(contact, dir, attackSkins[attacker], 1.8)
	Audio.play("Bounce", contact, 0.65, feel.gain)
	Audio.play("Thump", contact, 1.2, feel.gain * 0.8)
	Camera.addPunch(dir, feel.punch)
	Camera.addShake(feel.contact, 0.18)

	local mark = generation
	task.delay(FLASH_TIME, function()
		if mark ~= generation or root:GetAttribute("KO") ~= true then
			return
		end
		local by = numberAttribute(root, "KOBySlot") -- 0 for a forced KO: default effect
		local host = Effects.hostOf(match, by)
		local id = if host then host:GetAttribute("EquipKO") else nil
		if match:GetAttribute("Phase") ~= "Result" then
			hide(state, character)
		end
		Effects.koBurst(root.Position, id, Effects.teamColor(match, mySlot, by), feel.gain)
		Camera.addShake(feel.burst, 0.4)
	end)
end

local function newStreaks(): Streaks
	getAnchor()
	local part = Instance.new("Part")
	part.Name = "DashStreaks"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 0.1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	local trails = {}
	for index, height in STREAK_HEIGHTS do
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, height + 0.45, 0)
		top.Parent = part
		local bottom = Instance.new("Attachment")
		bottom.Position = Vector3.new(0, height - 0.45, 0)
		bottom.Parent = part
		local trail = Instance.new("Trail")
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Lifetime = 0.25
		trail.FaceCamera = true
		trail.LightEmission = 0.6
		trail.LightInfluence = 0
		trail.Transparency = NumberSequence.new(0.5, 1)
		trail.WidthScale = NumberSequence.new(1, 0.2)
		trail.Enabled = false
		trail.Parent = part
		trails[index] = trail
	end
	part.Parent = matchFolder
	return { part = part, trails = trails, untilTime = 0 }
end

-- The skill slot: DashSeq counts every skill that was used.
local function updateDash(match: Folder, mySlot: number, slot: number, state: SlotState, root: BasePart, now: number)
	local seq = numberAttribute(root, "DashSeq")
	local last = state.dashSeq
	state.dashSeq = seq
	if last and seq > last then
		local skill = Skills.get(root:GetAttribute("Skill"))
		local mine = Effects.teamColor(match, mySlot, slot)
		Audio.play("Dash", root.Position, if skill.charge or skill.recall then 1.3 else 0.85, if slot == mySlot then 0.6 else 0.4)
		if skill.charge or skill.recall then
			-- Everybody sees that the next throw is special.
			playRing(root.Position, 5, mine, 0.35, true)
			if root.Parent then
				Effects.flash(root.Parent, mine, 0.6, 0.35)
			end
		else
			local streaks = state.streaks or newStreaks()
			state.streaks = streaks
			streaks.untilTime = now + math.max(skill.time, if skill.sprint then skill.lasts else 0, if skill.up then 0.4 else 0)
			streaks.part.Position = root.Position
			for _, trail in streaks.trails do
				trail:Clear()
				trail.Color = ColorSequence.new(mine)
				trail.Enabled = true
			end
		end
	end
	local streaks = state.streaks
	if streaks and streaks.untilTime > 0 then
		streaks.part.Position = root.Position
		if now >= streaks.untilTime then
			streaks.untilTime = 0
			for _, trail in streaks.trails do
				trail.Enabled = false
			end
		end
	end
end

local function cleanup()
	generation += 1
	for _, state in slots do
		show(state)
	end
	table.clear(slots)
	table.clear(rings)
	nextRing = 1
	table.clear(pools)
	table.clear(flashes)
	nextFlash = 1
	table.clear(attackDirs)
	table.clear(attackSkins)
	resultAt = 0
	shownBursts = 0
	if matchFolder then
		matchFolder:Destroy()
	end
	matchFolder = nil
	anchor = nil
end

-- Build the pools before the first hit, so textures are loaded and nothing is created mid-fight.
local function prepare(match: Folder)
	getPool("Bounce", 5, BOUNCE_SPECS)
	getPool("Parry", 2, PARRY_SPECS)
	getPool("Impact", 3, IMPACT_SPECS)
	getPool("Chips", 6, CHIP_SPECS)
	buildRings()
	buildFlashes()
	for slot = 1, MatchState.MAX_SLOTS do
		slots[slot] = {}
		local host = Effects.hostOf(match, slot)
		if host then
			koPool(host:GetAttribute("EquipKO"))
		end
	end
end

-- Slot on show in the result stage, nil outside of it and after a draw.
function Effects.showcaseSlot(match: Folder, mySlot: number): number?
	if match:GetAttribute("Phase") ~= "Result" or numberAttribute(match, "Winner") == 0 then
		return nil
	end
	return Camera.showcaseSlot(match, mySlot)
end

-- The KO effect of the winner, behind the body so it frames the winner instead of covering it.
local function updateShowcase(match: Folder, mySlot: number, now: number)
	local slot = Effects.showcaseSlot(match, mySlot)
	if not slot then
		resultAt = 0
		shownBursts = 0
		return
	end
	if resultAt == 0 then
		resultAt = now
	end
	local at = SHOW_TIMES[shownBursts + 1]
	if not at or now - resultAt < at then
		return
	end
	shownBursts += 1
	local root: BasePart? = MatchState.getRoot(MatchState.idOf(match, slot))
	local host = Effects.hostOf(match, slot)
	local camera = Workspace.CurrentCamera
	if root and host and camera then
		local behind = camera.CFrame.LookVector * SHOW_BEHIND
		local id = host:GetAttribute("EquipKO")
		Effects.koBurst(root.Position + behind, id, Effects.teamColor(match, mySlot, slot), 0.5, SHOW_SIZE)
	end
end

local function update()
	local match, mySlot = Arena.current()
	if match ~= currentMatch then
		cleanup()
		currentMatch = match
		if match then
			prepare(match)
		end
	end
	if not match or not mySlot then
		return
	end

	local now = os.clock()
	local result = match:GetAttribute("Phase") == "Result"
	for slot, state in slots do
		local id = MatchState.idOf(match, slot)
		local root: BasePart? = if id ~= 0 then MatchState.getRoot(id) else nil
		if not root then
			continue
		end
		local ko = root:GetAttribute("KO") == true
		if ko and state.ko == false then
			playKO(match, mySlot, slot, state, root)
		end
		state.ko = ko
		local hidden = state.hidden
		if hidden then
			if ko and not result and hidden.character == root.Parent then
				applyHidden(hidden, 1) -- the camera script may reset it
			else
				show(state)
			end
		end
		updateDash(match, mySlot, slot, state, root, now)

		local missSeq = numberAttribute(root, "ParryMissSeq")
		if state.missSeq and missSeq > state.missSeq then
			playMiss(root, slot == mySlot)
		end
		state.missSeq = missSeq
	end
	updateShowcase(match, mySlot, now)
	releaseSlow(now)
	updateFlashes(now)
	for _, ring in rings do
		drawRing(ring, now)
	end
end

function Effects.start()
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
end

return Effects
