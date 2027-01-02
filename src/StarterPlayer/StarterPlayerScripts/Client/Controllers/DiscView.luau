--!strict
-- Draws the discs of the local match from their cosmetic ids. Reads simulation state, never writes it.
-- Fixed for every skin: the rim (full disc size, team color), the flat halo around it, the core trail and the threat color.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Cosmetics = require(Shared:WaitForChild("Defs"):WaitForChild("Cosmetics")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Arena = require(script.Parent.Arena)
local Audio = require(script.Parent.Audio)
local Camera = require(script.Parent.Camera) :: any
local Effects = require(script.Parent.Effects)
local DiscPatterns = require(script.DiscPatterns)
local Threat = require(script.Threat)
local TrailStyles = require(script.TrailStyles)

local SCAN_INTERVAL = 0.2
local RIM_HEIGHT = 0.24
local HELD_SCALE = 0.7 -- smaller in the hand so it does not cover the character
local SPIN_SPEED = 14 -- radians per second in flight
local TRAIL_HALF_WIDTH = 0.4
local SNAP_DISTANCE = 25 -- a bigger jump in one frame is a correction, not flight
local THREAT_RADIUS = Config.HitRadius * 1.5
local MIN_SCREEN_WIDTH = 0.035 -- a flying disc covers at least this share of the screen width
local NEON_DIM = 0.8 -- bright neon clips and shifts orange to yellow
local HALO_HEIGHT = 0.08
local HALO_SCALE = 1.3
local THREAT_HALO_SCALE = 1.9
local MAX_HALO = 6 -- studs, keeps a far halo from hiding the arena
-- A colored spot on the floor right below a flying disc: it tells how high the disc is and where it comes down.
local SPOT_SIZE = 2.8
local SPOT_REACH = 60
local SPOT_TRANSPARENCY = 0.4
-- Close to the camera a disc would cover the fight. The trail decoration fades first, then the disc itself.
-- The core trail never fades: it is the path to read.
local DECOR_NEAR, DECOR_FAR = 6, 12 -- studs from the camera: fully faded .. not faded
local DECOR_FADE = 0.9
local DISC_NEAR, DISC_FAR = 3, 7
local DISC_FADE = 0.7
-- Flight speed relative to Config.DiscSpeed where trail levels 2 and 3 start (about 1 and 3 parries).
local LEVEL_SPEEDS = { 1.1, 1.45 }
local LEVEL_WIDTH = { 1, 1.45, 2 }
local LEVEL_BRIGHTNESS = { 1, 1.6, 2.4 }

-- Hit stop: only the drawn disc stands still, then it slides back onto the real one.
local HIT_STOP = 0.1
local CATCH_UP = 0.07
local STOP_SAFE_DISTANCE = 35 -- an enemy attack closer to me than this is never held back
local REPEAT_TIME = 0.5 -- a rolled back prediction may count the same event again within this

-- Winner showcase: the disc circles around the winner, tilted to show its face. Over the head it ran
-- behind the result word and the score.
local SHOW_SCALE = 1
local SHOW_RADIUS = 3.2
local SHOW_HEIGHT = 0.4
local SHOW_TURN = 3.6 -- radians per second
local SHOW_TILT = CFrame.Angles(math.rad(35), 0, 0)
local SHOW_LEVEL = 1
local SHOW_DECOR = 0.45 -- the slow circle packs the particles together

local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis is X, stand it up
local IN_HAND = CFrame.new(0.2, -0.5, 0) * FLAT:Inverse()
local AT_SIDE = CFrame.new(1.6, -0.6, 0) * FLAT:Inverse()

type Event = { seq: number, shown: number, shownAt: number }
type View = {
	rim: Part,
	halo: Part,
	spot: Part,
	trail: Trail,
	pieces: { DiscPatterns.Piece },
	decor: TrailStyles.Decor?,
	discId: string,
	trailId: string,
	shown: boolean, -- false forces a repaint
	state: string,
	friendly: boolean,
	threat: boolean,
	level: number,
	scale: number,
	trailing: boolean,
	decorFade: number,
	discFade: number,
	skin: any, -- disc cosmetic
	lastDir: Vector3?, -- flight direction of the last frame
	stopAt: Vector3,
	stopStart: number,
	stopEnd: number,
	thrown: Event,
	bounced: Event,
	parried: Event,
	hit: Event,
}

local DiscView = {}

local connection: RBXScriptConnection? = nil
local views: { [BasePart]: View } = {}
local currentMatch: Folder? = nil
local lastScan = -math.huge
local outline: Highlight? = nil
local solidParams: RaycastParams? = nil

local function numberAttribute(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function newEvent(disc: BasePart, name: string): Event
	return { seq = numberAttribute(disc, name), shown = -1, shownAt = 0 }
end

-- True once per counted event, also when a rollback takes the count back and repeats it.
local function happened(event: Event, seq: number, now: number): boolean
	local last = event.seq
	event.seq = seq
	if seq <= last or (seq == event.shown and now - event.shownAt < REPEAT_TIME) then
		return false
	end
	event.shown = seq
	event.shownAt = now
	return true
end

local function createView(disc: BasePart): View
	local rim = DiscPatterns.newPart(Enum.PartType.Cylinder)
	rim.Name = "DiscRim"
	rim.Material = Enum.Material.Neon

	local halo = DiscPatterns.newPart(Enum.PartType.Cylinder)
	halo.Name = "DiscHalo"
	halo.Material = Enum.Material.Neon

	local spot = DiscPatterns.newPart(Enum.PartType.Cylinder)
	spot.Name = "DiscSpot"
	spot.Material = Enum.Material.Neon
	spot.Size = Vector3.new(0.05, SPOT_SIZE, SPOT_SIZE)
	spot.Transparency = 1

	-- Vertical pair on the spin axis, so the ribbon keeps its width when the disc turns at a wall.
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(TRAIL_HALF_WIDTH, 0, 0)
	top.Parent = rim
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(-TRAIL_HALF_WIDTH, 0, 0)
	bottom.Parent = rim

	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = Config.TrailTime
	trail.FaceCamera = true
	trail.LightEmission = 0.3
	trail.LightInfluence = 0
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Enabled = false
	trail.Parent = rim

	local folder = Effects.getFolder()
	rim.Parent = folder
	halo.Parent = folder
	spot.Parent = folder
	return {
		rim = rim,
		halo = halo,
		spot = spot,
		trail = trail,
		pieces = {},
		decor = nil,
		discId = "",
		trailId = "",
		shown = false,
		state = "Hidden",
		friendly = true,
		threat = false,
		level = 1,
		scale = 1,
		trailing = false,
		decorFade = 0,
		discFade = 0,
		skin = nil,
		lastDir = nil,
		stopAt = Vector3.zero,
		stopStart = 0,
		stopEnd = 0,
		thrown = newEvent(disc, "ThrowSeq"),
		bounced = newEvent(disc, "BounceSeq"),
		parried = newEvent(disc, "ParrySeq"),
		hit = newEvent(disc, "HitSeq"),
	}
end

local function destroyView(disc: BasePart)
	local view = views[disc]
	if view then
		views[disc] = nil
		for _, piece in view.pieces do
			piece.part:Destroy()
		end
		if view.decor then
			view.decor.destroy()
		end
		view.halo:Destroy()
		view.spot:Destroy()
		view.rim:Destroy()
	end
end

local function clear()
	for disc in views do
		destroyView(disc)
	end
	if outline then
		outline:Destroy()
		outline = nil
	end
	solidParams = nil
end

local function scan(match: Folder)
	local discs = match:FindFirstChild("Discs")
	if discs then
		for _, child in discs:GetChildren() do
			if child.Name == "Disc" and child:IsA("BasePart") and not views[child] then
				views[child] = createView(child)
			end
		end
	end
	if not solidParams then
		local arena = Arena.model(match)
		if arena then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { arena }
			solidParams = params
		end
	end
end

-- Rebuilds the parts of the disc and trail when the owner's equipped ids change.
local function applyCosmetics(match: Folder, disc: BasePart, view: View)
	local host = Effects.hostOf(match, numberAttribute(disc, "OwnerSlot"))
	if not host and view.discId ~= "" then
		return -- the character is respawning, keep the last look
	end
	local discItem = Cosmetics.get("Disc", if host then host:GetAttribute("EquipDisc") else nil)
	if discItem.id ~= view.discId then
		view.discId = discItem.id
		view.skin = discItem
		for _, piece in view.pieces do
			piece.part:Destroy()
		end
		view.pieces = DiscPatterns.build(discItem.look, Config.DiscRadius * 2)
		for _, piece in view.pieces do
			piece.part.Parent = Effects.getFolder()
		end
		view.shown = false
	end
	local trailItem = Cosmetics.get("Trail", if host then host:GetAttribute("EquipTrail") else nil)
	if trailItem.id ~= view.trailId then
		view.trailId = trailItem.id
		if view.decor then
			view.decor.destroy()
		end
		local decor = TrailStyles.build(trailItem.look, view.rim, Config.TrailTime)
		decor.setEnabled(view.trail.Enabled)
		decor.setFade(view.decorFade)
		view.decor = decor
		view.shown = false
	end
end

local function setTrailEnabled(view: View, enabled: boolean)
	view.trail.Enabled = enabled
	if view.decor then
		view.decor.setEnabled(enabled)
	end
end

-- Size, color and opacity. Only touches the parts when something changed.
local function applyLook(view: View, state: string, friendly: boolean, threat: boolean, level: number)
	if
		view.shown
		and view.state == state
		and view.friendly == friendly
		and view.threat == threat
		and view.level == level
	then
		return
	end
	view.shown = true
	view.state = state
	view.friendly = friendly
	view.threat = threat
	view.level = level

	local color = if threat
		then Config.ThreatColor
		elseif friendly then Config.TeamColorMine
		else Config.TeamColorEnemy
	local neon = Color3.new(color.R * NEON_DIM, color.G * NEON_DIM, color.B * NEON_DIM)
	local scale = if state == "Held" then HELD_SCALE elseif state == "Showcase" then SHOW_SCALE else 1
	-- A returning disc is harmless, so it is drawn faded.
	local transparency = if state == "Hidden" then 1 elseif state == "Returning" then 0.55 else 0
	local diameter = Config.DiscRadius * 2 * scale

	view.scale = scale
	view.rim.Size = Vector3.new(RIM_HEIGHT * scale, diameter, diameter)
	view.rim.Color = neon
	view.rim.Transparency = transparency
	for _, piece in view.pieces do
		local part = piece.part
		part.Size = piece.size * scale
		part.Transparency = transparency
		part.Color = if threat then neon else piece.color
		part.Material = if threat then Enum.Material.Neon else piece.material
	end
	view.halo.Color = neon
	view.halo.Transparency = if state ~= "Flying" then 1 elseif threat then 0.45 else 0.7
	view.spot.Color = neon
	view.spot.Transparency = if state == "Flying" then SPOT_TRANSPARENCY else 1

	local width = LEVEL_WIDTH[level]
	view.trail.Color = ColorSequence.new(color)
	view.trail.Brightness = LEVEL_BRIGHTNESS[level]
	-- Friendly tails taper to a point, enemy tails stay wide.
	view.trail.WidthScale = if friendly
		then NumberSequence.new(width, 0)
		else NumberSequence.new(width * 1.4, width)
	if view.decor then
		view.decor.setLook(color, level, if state == "Showcase" then SHOW_DECOR else 1)
	end
end

local function levelOf(speed: number): number
	local ratio = speed / Config.DiscSpeed
	return if ratio >= LEVEL_SPEEDS[2] then 3 elseif ratio >= LEVEL_SPEEDS[1] then 2 else 1
end

-- Disc center with Y as the disc axis.
local function heldCFrame(match: Folder, slot: number): CFrame?
	local id = if slot >= 1 and slot <= MatchState.MAX_SLOTS then MatchState.idOf(match, slot) else 0
	local root: BasePart? = if id ~= 0 then MatchState.getRoot(id) else nil
	if not root or root:GetAttribute("KO") == true then
		return nil
	end
	local character = root.Parent
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if hand and hand:IsA("BasePart") then
		return hand.CFrame * IN_HAND
	end
	return root.CFrame * AT_SIDE
end

local function showcaseCFrame(match: Folder, slot: number, now: number): CFrame?
	local root: BasePart? = MatchState.getRoot(MatchState.idOf(match, slot))
	local camera = Workspace.CurrentCamera
	if not root or not camera then
		return nil
	end
	local angle = now % 1000 * SHOW_TURN
	local spot = root.Position
		+ Vector3.new(math.cos(angle) * SHOW_RADIUS, SHOW_HEIGHT, math.sin(angle) * SHOW_RADIUS)
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local facing = if flat.Magnitude > 1e-3 then CFrame.lookAlong(spot, flat) else CFrame.new(spot)
	return facing * SHOW_TILT * CFrame.Angles(0, angle, 0)
end

-- Drawn position of a flying disc: the real one, except during and right after a hit stop.
local function drawnPosition(view: View, position: Vector3, now: number): Vector3
	if now < view.stopEnd then
		return view.stopAt
	end
	local t = (now - view.stopEnd) / CATCH_UP
	return if t < 1 then view.stopAt:Lerp(position, t) else position
end

local function stopView(view: View, position: Vector3, duration: number, now: number)
	view.stopAt = position
	view.stopStart = now
	view.stopEnd = now + duration
end

local function placeSpot(view: View, position: Vector3)
	local hit = if solidParams
		then Workspace:Raycast(position, Vector3.new(0, -SPOT_REACH, 0), solidParams)
		else nil
	-- Without a floor below it hides inside the disc.
	view.spot.CFrame = if hit
		then CFrame.lookAlong(hit.Position + hit.Normal * 0.05, hit.Normal) * CFrame.Angles(0, math.rad(90), 0)
		else CFrame.new(position) * FLAT
end

local function placeHalo(view: View, at: CFrame)
	local position = at.Position
	local base = Config.DiscRadius * 2 * (if view.threat then THREAT_HALO_SCALE else HALO_SCALE)
	local camera = Workspace.CurrentCamera
	if camera then
		local distance = (camera.CFrame.Position - position).Magnitude
		local viewport = camera.ViewportSize
		local screenWidth = 2 * distance * math.tan(math.rad(camera.FieldOfView) / 2) * viewport.X / math.max(1, viewport.Y)
		base = math.max(base, math.min(MAX_HALO, screenWidth * MIN_SCREEN_WIDTH))
	end
	-- Resizing is not free, so skip changes nobody can see.
	if math.abs(view.halo.Size.Y - base) > 0.1 then
		view.halo.Size = Vector3.new(HALO_HEIGHT, base, base)
	end
	view.halo.CFrame = at * FLAT
end

-- 0 at `far` and beyond, 1 at `near` and closer.
local function closeness(distance: number, near: number, far: number): number
	return math.clamp((far - distance) / (far - near), 0, 1)
end

local function fadeNear(view: View, position: Vector3, dt: number)
	local camera = Workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else math.huge
	-- The decoration stays where it was shed, so it comes back only when the close part is gone.
	local back = dt / (Config.TrailTime * 2)
	local decorFade = math.max(closeness(distance, DECOR_NEAR, DECOR_FAR) * DECOR_FADE, view.decorFade - back)
	if decorFade ~= view.decorFade then
		view.decorFade = decorFade
		if view.decor then
			view.decor.setFade(decorFade)
		end
	end
	local discFade = closeness(distance, DISC_NEAR, DISC_FAR) * DISC_FADE
	if discFade ~= view.discFade then
		view.discFade = discFade
		view.rim.LocalTransparencyModifier = discFade
		view.halo.LocalTransparencyModifier = discFade
		for _, piece in view.pieces do
			piece.part.LocalTransparencyModifier = discFade
		end
	end
end

local function isThreat(match: Folder, myRoot: BasePart?, disc: BasePart): boolean
	if not myRoot or match:GetAttribute("Phase") ~= "Round" or myRoot:GetAttribute("KO") == true then
		return false
	end
	local dir = disc:GetAttribute("Dir")
	if typeof(dir) ~= "Vector3" then
		return false
	end
	local reach = Config.ThreatReach
	if not Threat.passes(disc.Position, dir, myRoot.Position, reach, THREAT_RADIUS) then
		return false -- cheap test first, most discs stop here
	end
	if solidParams then
		local hit = Workspace:Spherecast(disc.Position, Config.DiscRadius, dir * reach, solidParams)
		if hit then
			reach = hit.Distance
		end
	end
	return Threat.passes(disc.Position, dir, myRoot.Position, reach, THREAT_RADIUS)
end

local dangerLevel = 0
local dangerDir = Vector3.zero

-- The most dangerous hostile disc of this frame: 0 to 1, and the way from me to it. For the screen edges (UI.Danger).
function DiscView.danger(): (number, Vector3)
	return dangerLevel, dangerDir
end

local function noteDanger(match: Folder, myRoot: BasePart?, disc: BasePart, threat: boolean)
	if not myRoot or match:GetAttribute("Phase") ~= "Round" or myRoot:GetAttribute("KO") == true then
		return
	end
	local offset = disc.Position - myRoot.Position
	local raw = disc:GetAttribute("Dir")
	local closing = typeof(raw) == "Vector3" and raw:Dot(offset) < 0
	local level = Threat.danger(offset.Magnitude, numberAttribute(disc, "Speed"), closing, threat)
	if level > dangerLevel then
		dangerLevel = level
		dangerDir = if offset.Magnitude > 0.1 then offset.Unit else Vector3.zero
	end
end

local function updateView(
	match: Folder,
	mySlot: number,
	myRoot: BasePart?,
	disc: BasePart,
	view: View,
	dt: number
): boolean
	applyCosmetics(match, disc, view)

	local now = os.clock()
	local state = disc:GetAttribute("State")
	local flying = state == "Flying" or state == "Returning"
	local stopped = flying and now < view.stopEnd
	local attackSlot, ownerSlot = numberAttribute(disc, "AttackSlot"), numberAttribute(disc, "OwnerSlot")
	-- In flight the color says whose attack it is, otherwise whose disc it is. A held hit still shows the attack.
	local slot = if state == "Flying" or stopped then attackSlot else ownerSlot
	local showcase = not flying and Effects.showcaseSlot(match, mySlot) == ownerSlot
	local friendly = slot ~= 0 and MatchState.teamOf(match, slot) == MatchState.teamOf(match, mySlot)
	local threat = state == "Flying" and not friendly and isThreat(match, myRoot, disc)
	if state == "Flying" and not friendly then
		noteDanger(match, myRoot, disc, threat)
	end

	local target: CFrame?
	if flying then
		local spinAt = if stopped then view.stopStart else now
		-- The disc lies in its path: it tilts when it climbs or dives.
		local raw = disc:GetAttribute("Dir")
		local path = if typeof(raw) == "Vector3" and raw.Magnitude > 1e-3 then raw else Vector3.zAxis
		target = CFrame.lookAlong(drawnPosition(view, disc.Position, now), path)
			* CFrame.Angles(0, (spinAt * SPIN_SPEED) % (2 * math.pi), 0)
	elseif showcase then
		target = showcaseCFrame(match, ownerSlot, now)
	else
		-- A character the winner view hides takes the disc in its hand with it.
		target = if Camera.isSlotHidden(slot) then nil else heldCFrame(match, slot)
	end
	local trailing = target ~= nil and (flying or showcase)
	if view.trailing and not trailing then
		setTrailEnabled(view, false)
	end

	if target then
		local level = if stopped
			then view.level
			elseif state == "Flying" then levelOf(numberAttribute(disc, "Speed"))
			elseif showcase then SHOW_LEVEL
			else 1
		local look = if stopped
			then "Flying"
			elseif flying then state :: string
			elseif showcase then "Showcase"
			else "Held"
		applyLook(view, look, friendly, threat, level)
		local jumped = (target.Position - view.rim.Position).Magnitude > SNAP_DISTANCE
		view.rim.CFrame = target * FLAT
		for _, piece in view.pieces do
			piece.part.CFrame = target * (piece.offset.Rotation + piece.offset.Position * view.scale)
		end
		if look == "Flying" then
			placeHalo(view, target)
			placeSpot(view, target.Position)
		end
		-- In the hand and over the winner the disc is meant to be looked at.
		fadeNear(view, if flying then target.Position else Vector3.one * math.huge, dt)
		if trailing and (not view.trailing or jumped) then
			view.trail:Clear()
			if view.decor then
				view.decor.clear()
			end
			setTrailEnabled(view, true)
		end
	else
		applyLook(view, "Hidden", friendly, false, 1)
	end
	view.trailing = trailing

	local raw = disc:GetAttribute("Dir")
	local dir = if typeof(raw) == "Vector3" and raw.Magnitude > 1e-3 then raw else Vector3.zAxis
	local thrown = happened(view.thrown, numberAttribute(disc, "ThrowSeq"), now)
	local parried = happened(view.parried, numberAttribute(disc, "ParrySeq"), now)
	local bounced = happened(view.bounced, numberAttribute(disc, "BounceSeq"), now)
	local hit = happened(view.hit, numberAttribute(disc, "HitSeq"), now)
	local mine = attackSlot == mySlot
	local position = disc.Position
	if thrown then
		Effects.throwOff(match, mine, position, dir, Effects.teamColor(match, mySlot, attackSlot), view.skin)
	end
	if parried then
		local root: BasePart? = if attackSlot > 0
			then MatchState.getRoot(MatchState.idOf(match, attackSlot))
			else nil
		local color = Effects.teamColor(match, mySlot, attackSlot)
		local character = if root then root.Parent else nil
		local speed = numberAttribute(disc, "Speed")
		local stop =
			Effects.parry(mine, ownerSlot == mySlot, character, position, dir, color, view.skin, speed)
		if friendly or not myRoot or (myRoot.Position - position).Magnitude > STOP_SAFE_DISTANCE then
			stopView(view, position, stop, now)
		end
	elseif bounced and not hit then
		local turn = dir - (view.lastDir or -dir)
		local normal = if turn.Magnitude > 0.05 then turn.Unit else dir
		local color = view.trail.Color.Keypoints[1].Value
		local bounces, speed = numberAttribute(disc, "Bounces"), numberAttribute(disc, "Speed")
		Effects.bounce(match, mine, position, normal, color, view.skin, bounces, speed)
	end
	if hit and flying then
		stopView(view, position, HIT_STOP, now)
	end
	if state == "Flying" then
		view.lastDir = dir
		Effects.setAttack(attackSlot, dir, view.skin)
	end
	return threat
end

local function updateOutline(myRoot: BasePart?, threatened: boolean)
	local character = if myRoot then myRoot.Parent else nil
	if not character or not threatened then
		if outline then
			outline.Enabled = false
		end
		return
	end
	local highlight = outline
	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.Name = "ThreatOutline"
		highlight.OutlineColor = Config.ThreatColor
		highlight.OutlineTransparency = 0
		highlight.FillColor = Config.ThreatColor
		highlight.FillTransparency = 0.75
		highlight.Parent = Effects.getFolder()
		outline = highlight
	end
	highlight.Adornee = character
	highlight.Enabled = true
end

local function update(dt: number)
	dangerLevel = 0
	local match, mySlot = Arena.current()
	if match ~= currentMatch then
		clear()
		currentMatch = match
		lastScan = -math.huge
	end
	if not match or not mySlot then
		return
	end

	local now = os.clock()
	if now - lastScan >= SCAN_INTERVAL then
		lastScan = now
		scan(match)
	end
	local myRoot: BasePart? = MatchState.getRoot(MatchState.idOf(match, mySlot))
	local threatened = false
	for disc, view in views do
		if disc:IsDescendantOf(match) then
			if updateView(match, mySlot, myRoot, disc, view, dt) then
				threatened = true
			end
		else
			destroyView(disc)
		end
	end
	updateOutline(myRoot, threatened)
end

function DiscView.start()
	if not connection then
		Effects.start()
		Audio.start()
		connection = RunService.RenderStepped:Connect(update)
	end
end

return DiscView
