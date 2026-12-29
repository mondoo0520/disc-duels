--!strict
-- One-shot visuals: bounce glint, parry flash, dash streaks, KO. Reads simulation state, never writes it.
-- Everything is pooled per match under Workspace.ClientFx and removed when the match ends.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Arena = require(script.Parent.Arena)
local Audio = require(script.Parent.Audio)
local KoStyles = require(script.KoStyles)

local FLASH_TIME = 0.2
local PARRY_RING_TIME = 0.25
local KO_RING_TIME = 0.4
local KO_SCREEN_HEIGHT = 0.15 -- burst size as a share of the screen height
local KO_MIN_SIZE = 9 -- studs, so a close KO is still bigger than the character
local KO_MAX_SIZE = 20
local RING_COUNT = 4
local STREAK_HEIGHTS = { 1.6, 0, -1.8 } -- head, waist and shin level

type Spec = KoStyles.Spec
type Emitter = { emitter: ParticleEmitter, spec: Spec }
type Rig = { spot: Attachment, emitters: { Emitter } }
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
type SlotState = { ko: boolean?, dashSeq: number?, streaks: Streaks?, hidden: Hidden? }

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
local PARRY_SPECS: { Spec } = {
	{
		count = 1,
		props = {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Lifetime = NumberRange.new(FLASH_TIME),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 45),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 3),
				NumberSequenceKeypoint.new(0.3, 7),
				NumberSequenceKeypoint.new(1, 4),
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
		pool.rigs[index] = { spot = spot, emitters = emitters }
	end
	pools[key] = pool
	return pool
end

local function fire(pool: RigPool, position: Vector3, color: Color3, scale: number?)
	local rig = pool.rigs[pool.next]
	pool.next = pool.next % #pool.rigs + 1
	rig.spot.WorldPosition = position
	for _, item in rig.emitters do
		local emitter, props = item.emitter, item.spec.props
		if item.spec.tint then
			emitter.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
		end
		if scale then
			emitter.Size = scaled(props.Size, scale)
			emitter.Speed = NumberRange.new(props.Speed.Min * scale, props.Speed.Max * scale)
		end
		emitter:Emit(item.spec.count)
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
	local t = (now - ring.startedAt) / ring.duration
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
	for index, beam in ring.beams do
		local curve = radius * 4 / 3 * (if index == 1 then 1 else -1)
		beam.CurveSize0 = curve
		beam.CurveSize1 = curve
		beam.Width0 = width
		beam.Width1 = width
		beam.Transparency = NumberSequence.new(t * t)
		beam.Enabled = true
	end
end

local function playRing(center: Vector3, radius: number, color: Color3, duration: number, flat: boolean)
	if #rings == 0 then
		for index = 1, RING_COUNT do
			rings[index] = newRing()
		end
	end
	local ring = rings[nextRing]
	nextRing = nextRing % RING_COUNT + 1
	ring.startedAt = os.clock()
	ring.duration = duration
	ring.radius = radius
	ring.center = center
	ring.flat = flat
	for _, beam in ring.beams do
		beam.Color = ColorSequence.new(color)
	end
	drawRing(ring, ring.startedAt)
end

function Effects.bounce(position: Vector3, color: Color3)
	fire(getPool("Bounce", 4, BOUNCE_SPECS), position, color)
end

-- `position` is in front of the parrying character, so the flash does not cover the body.
function Effects.parry(position: Vector3, color: Color3)
	fire(getPool("Parry", 2, PARRY_SPECS), position, color)
	playRing(position, 2.8, Color3.new(1, 1, 1):Lerp(color, 0.35), PARRY_RING_TIME, false)
end

local function koPool(id: any): RigPool
	local look = Cosmetics.get("KO", id).look
	local style = if KoStyles[look.style] then look.style else "Pop"
	return getPool("KO_" .. style, 2, KoStyles[style](look))
end

-- The biggest moment on screen: sized by distance to stay near KO_SCREEN_HEIGHT.
function Effects.koBurst(position: Vector3, id: any, color: Color3)
	local size = KO_MIN_SIZE
	local camera = Workspace.CurrentCamera
	if camera then
		local distance = (camera.CFrame.Position - position).Magnitude
		local viewHeight = 2 * distance * math.tan(math.rad(camera.FieldOfView) / 2)
		size = math.clamp(viewHeight * KO_SCREEN_HEIGHT, KO_MIN_SIZE, KO_MAX_SIZE)
	end
	fire(koPool(id), position, color, size / KoStyles.BaseSize)
	playRing(position, size * 0.6, color, KO_RING_TIME, false)
	Audio.play("KO", position)
end

-- Whole body in one flat color.
function Effects.flash(character: Instance, color: Color3)
	local highlight = Instance.new("Highlight")
	highlight.Name = "KOFlash"
	highlight.Adornee = character
	highlight.FillColor = color
	highlight.FillTransparency = 0
	highlight.OutlineColor = color
	highlight.OutlineTransparency = 0
	getAnchor()
	highlight.Parent = matchFolder
	task.delay(FLASH_TIME, function()
		highlight:Destroy()
	end)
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

local function playKO(match: Folder, mySlot: number, state: SlotState, root: BasePart)
	local character = root.Parent
	if not character then
		return
	end
	Effects.flash(character, Color3.new(1, 1, 1))
	local mark = generation
	task.delay(FLASH_TIME, function()
		if mark ~= generation or root:GetAttribute("KO") ~= true then
			return
		end
		local by = numberAttribute(root, "KOBySlot") -- 0 for a forced KO: default effect
		local host = Effects.hostOf(match, by)
		local id = if host then host:GetAttribute("EquipKO") else nil
		hide(state, character)
		Effects.koBurst(root.Position, id, Effects.teamColor(match, mySlot, by))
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

local function updateDash(match: Folder, mySlot: number, slot: number, state: SlotState, root: BasePart, now: number)
	local seq = numberAttribute(root, "DashSeq")
	local last = state.dashSeq
	state.dashSeq = seq
	if last and seq > last then
		local streaks = state.streaks or newStreaks()
		state.streaks = streaks
		streaks.untilTime = now + Config.DashTime
		streaks.part.Position = root.Position
		local color = ColorSequence.new(Effects.teamColor(match, mySlot, slot))
		for _, trail in streaks.trails do
			trail:Clear()
			trail.Color = color
			trail.Enabled = true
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
	if matchFolder then
		matchFolder:Destroy()
	end
	matchFolder = nil
	anchor = nil
end

-- Build the pools before the first hit, so textures are loaded and nothing is created mid-fight.
local function prepare(match: Folder)
	getPool("Bounce", 4, BOUNCE_SPECS)
	getPool("Parry", 2, PARRY_SPECS)
	for slot = 1, MatchState.MAX_SLOTS do
		slots[slot] = {}
		local host = Effects.hostOf(match, slot)
		if host then
			koPool(host:GetAttribute("EquipKO"))
		end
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
	for slot, state in slots do
		local id = MatchState.idOf(match, slot)
		local root: BasePart? = if id ~= 0 then MatchState.getRoot(id) else nil
		if not root then
			continue
		end
		local ko = root:GetAttribute("KO") == true
		if ko and state.ko == false then
			playKO(match, mySlot, state, root)
		end
		state.ko = ko
		local hidden = state.hidden
		if hidden then
			if ko and hidden.character == root.Parent then
				applyHidden(hidden, 1) -- the camera script may reset it
			else
				show(state)
			end
		end
		updateDash(match, mySlot, slot, state, root, now)
	end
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
