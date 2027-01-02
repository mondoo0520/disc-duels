--!strict
-- Over-the-shoulder view during a match, layered on top of the default camera (CameraType Custom).
-- The default camera reads only the rotation back from CurrentCamera and rebuilds the position from its
-- subject every frame, so the shoulder shift never adds up and a new rotation written here is kept.
-- Walls behind my back do not push the camera in: they turn see-through (Camera.SeeThrough).
-- Never writes to the character or the Humanoid: those are predicted.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local MatchState = (require :: any)(
	game:GetService("ReplicatedStorage"):WaitForChild("Simulation"):WaitForChild("MatchState")
)
local Arena = require(script.Parent.Arena)
local SeeThrough = require(script:WaitForChild("SeeThrough")) :: any
local UiKeys = require(script.Parent:WaitForChild("UiKeys")) :: any
local Windows = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("LobbyHud"):WaitForChild("Windows")) :: any
local TUTORIAL_INTRO = (require :: any)(
	game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Defs"):WaitForChild("Tutorial")
).INTRO

local STEP_NAME = "DiscDuelsCamera"
local SHOULDER_RIGHT = 2.2
local SHOULDER_UP = 0.8
local DISTANCE = 11 -- fixed zoom during a match
local LOCK_KEY = Enum.KeyCode.LeftShift -- in the lobby; in a match the same key is the dash
local LOCK_RIGHT = 1.8
local BLEND_TIME = 0.25 -- moving in and out of the shoulder view
local ROUND_PITCH = math.rad(-1.5) -- puts the crosshair on the body of somebody on the far side: discs go where it points
local LOBBY_PITCH = math.rad(-3.5) -- the signs over the gates stay clear of the bar at the top of a phone
local FACE_TIMEOUT = 2
local SPAWN_RADIUS = 8 -- closer than this the root has been moved to its spawn
local HOME_TIMEOUT = 4 -- after a match the view waits this long for the character to reach the lobby
local HOME_RADIUS = 12 -- same as Config.ExitRadius
local CAST_RADIUS = 0.5
local CAST_SKIN = 0.05
local STAND_REACH = 12 -- studs below my head to look for the deck I stand on or jumped from
local RECOVER_RATE = 8 -- how fast the camera backs off again after the floor pushed it in
-- Looking up, the floor pushes the camera onto my own back. The body turns see-through before it covers the arena.
local BODY_NEAR, BODY_FAR = 4, 8.5 -- studs from the camera to the pivot: fully faded .. solid
local BODY_FADE = 0.88
local BODY_LEFT = 0.5 -- the side away from the shoulder must be in view too. A wall never comes this close to it.
local SQUEEZE_SIDE = 0.6 -- share of the shoulder shift given up when fully pushed in, so my body stays on screen

-- Two against two: once I am out, the view moves on to the teammate who still fights.
local WATCH_AFTER = 0.9 -- seconds on my own knockout first
local WATCH_BLEND = 0.35

-- Result stage: the winner stands at 30% of the screen width, the result panel covers the right side.
local SHOW_X = -0.4 -- screen position of the winner, -1 left edge .. 1 right edge
local SHOW_PITCH = math.rad(-6)
local SHOW_BODY = 5.5 -- character height in studs
local SHOW_BLEND = 0.6 -- seconds from the fight view to the winner
local SHOW_TURNS = { 0, 35, -35, 70, -70, 110, -110, 150, -150, 180 } -- degrees around the winner, front first
local SHOW_CLEAR = 0.98 -- share of the distance that counts as an open view
local SHOW_USABLE = 0.6 -- a view pushed in further than this is only taken when nothing better exists
-- Bodies as boxes around the root, in studs.
local SHOWN_HALF, SHOWN_LOW, SHOWN_HIGH = 1.6, -2.9, 2.9
local BODY_HALF, BODY_LOW, BODY_HIGH = 1.8, -3, 2.6
-- Share of the screen height the body fills, and how far above the middle it stands (-1..1).
local SHOW_WIDE = { fill = 0.48, lift = 0 }
local SHOW_PHONE = { fill = 0.4, lift = 0.14 }
local PHONE_HEIGHT = 500

-- Shake and punch use only roll and a move along the view line. Both keep the ray through the screen
-- center, so Controllers.Input reads the same aim as without them, and the default camera drops both.
local SHAKE_SLOTS = 4
local SHAKE_ROLL = math.rad(2)
local SHAKE_MOVE = 0.35 -- studs
local SHAKE_RATE = 22
local MAX_SHAKE = 1 -- cap of all running shakes together
local MAX_SHAKE_TIME = 0.5
local PUNCH_ROLL = math.rad(2.5)
local PUNCH_MOVE = 0.8
local PUNCH_HOLD = 0.07 -- stays at the peak this long: the camera part of the hit stop
local PUNCH_TIME = 0.25 -- and eases back over this

type Cast = (from: Vector3, move: Vector3) -> number
type Saved = {
	minZoom: number,
	maxZoom: number,
}

local player = Players.LocalPlayer
local started = false
local saved: Saved? = nil
local mouseLocked = false
local lobbyLock = false -- what the player chose; kept through a match
local lobbyWeight = 0
local lobbyParams: RaycastParams? = nil
local weight = 0 -- 0 default view, 1 shoulder view
local pull = 0 -- studs the floor takes off the camera distance

local facedRound: number? = nil
local facedCharacter: Model? = nil
local faceUntil = 0

local outAt: number? = nil -- os.clock of my knockout in this round
local watched: BasePart? = nil -- teammate the view is on

-- Back in the lobby the view turns to ExitFace once (toward the pads), like faceRound does for a round.
local homeMatch: Folder? = nil
local homePos: any = nil
local homeFace: any = nil
local homeUntil = 0
local wasActive = false

-- Result stage. The look direction is picked once, so the view does not jump.
local shownRound: any = nil
local shownMatch: Folder? = nil
local shownSlot = 0
local showLook: Vector3? = nil
local showFrom = CFrame.identity
local showTime = 0

-- Characters in front of the winner, invisible on this screen until the result stage ends. Key: slot.
type Blocker = { character: Instance, parts: { any } }
local blockers: { [number]: Blocker } = {}
local ownBody: Blocker? = nil -- my character while it is faded

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Include
wallParams.RespectCanCollide = true -- not the parts that only stop discs
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include
local raisedParams = RaycastParams.new() -- decks and ramps
raisedParams.FilterType = Enum.RaycastFilterType.Include
local onRaised = false -- what I stand on must not swallow the camera; a deck behind my back turns see-through
local paramsArena: Instance? = nil

type Shake = { strength: number, startedAt: number, duration: number }
local shakes: { Shake } = {}
for index = 1, SHAKE_SLOTS do
	shakes[index] = { strength = 0, startedAt = 0, duration = 0 }
end
local punchDirection = Vector3.zero
local punchStrength = 0
local punchAt = 0

local Camera = {}

-- Multiplies every shake and punch. 0 turns them off (settings window).
Camera.shakeScale = 1

local function shakeLeft(shake: Shake, now: number): number
	if shake.strength <= 0 then
		return 0
	end
	local left = 1 - (now - shake.startedAt) / shake.duration
	if left <= 0 then
		shake.strength = 0
		return 0
	end
	return shake.strength * left * left
end

local function punchLeft(now: number): number
	if punchStrength <= 0 then
		return 0
	end
	local left = 1 - math.max(0, now - punchAt - PUNCH_HOLD) / PUNCH_TIME
	if left <= 0 then
		punchStrength = 0
		return 0
	end
	return punchStrength * left * left
end

-- Random rattle. `strength` is 0..1; the weakest running shake gives way when all slots are busy.
function Camera.addShake(strength: number, duration: number)
	local now = os.clock()
	local wanted = math.clamp(strength, 0, 1)
	local weakest, least = shakes[1], math.huge
	for _, shake in shakes do
		local left = shakeLeft(shake, now)
		if left < least then
			weakest, least = shake, left
		end
	end
	if wanted > least and duration > 0 then
		weakest.strength = wanted
		weakest.startedAt = now
		weakest.duration = math.min(duration, MAX_SHAKE_TIME)
	end
end

-- One shove towards a world direction: sideways tilts the view, forward and back move it. `strength` is 0..1.
function Camera.addPunch(direction: Vector3, strength: number)
	local now = os.clock()
	local wanted = math.clamp(strength, 0, 1)
	if direction.Magnitude < 1e-3 or wanted <= punchLeft(now) then
		return
	end
	punchDirection = direction.Unit
	punchStrength = wanted
	punchAt = now
end

-- Roll in radians and move along the view line in studs for this moment.
local function kick(view: CFrame, now: number): (number, number)
	local scale = math.clamp(Camera.shakeScale, 0, 1)
	if scale <= 0 then
		return 0, 0
	end
	local total = 0
	for _, shake in shakes do
		total += shakeLeft(shake, now)
	end
	total = math.min(total, MAX_SHAKE)
	local roll, move = 0, 0
	if total > 0 then
		local t = now % 1000 * SHAKE_RATE
		roll = math.clamp(math.noise(t, 0.5) * 2, -1, 1) * total * SHAKE_ROLL
		move = math.clamp(math.noise(t, 7.5) * 2, -1, 1) * total * SHAKE_MOVE
	end
	local punch = punchLeft(now)
	if punch > 0 then
		roll -= punchDirection:Dot(view.RightVector) * punch * PUNCH_ROLL
		move += punchDirection:Dot(view.LookVector) * punch * PUNCH_MOVE
	end
	return roll * scale, move * scale
end

local function castWith(params: RaycastParams, from: Vector3, move: Vector3): number
	local length = move.Magnitude
	if not paramsArena or length < 1e-3 then
		return length
	end
	local hit = Workspace:Spherecast(from, CAST_RADIUS, move, params)
	return if hit then math.max(0, hit.Distance - CAST_SKIN) else length
end

-- How far a small sphere can move before it touches the arena.
local function castArena(from: Vector3, move: Vector3): number
	return castWith(wallParams, from, move)
end

-- The same behind my back in a fight: only the floor, the ceiling and the deck or ramp under my feet stop it.
local function castFloor(from: Vector3, move: Vector3): number
	local free = castWith(floorParams, from, move)
	return if onRaised then math.min(free, castWith(raisedParams, from, move)) else free
end

local function setArena(arena: Instance?)
	local floor = arena and arena:FindFirstChild("Floor")
	if arena ~= paramsArena then
		paramsArena = arena
		wallParams.FilterDescendantsInstances = if arena then { arena } else {}
		SeeThrough.setArena(arena)
	end
	local ceiling = arena and arena:FindFirstChild("Ceiling")
	-- Both may stream in after the arena itself.
	local known = floorParams.FilterDescendantsInstances
	if known[1] ~= (floor or ceiling) or known[2] ~= (if floor then ceiling else nil) then
		local list: { Instance } = {}
		if floor then
			table.insert(list, floor)
		end
		if ceiling then
			table.insert(list, ceiling)
		end
		floorParams.FilterDescendantsInstances = list
	end
	local raised = arena and arena:FindFirstChild("Raised")
	if raisedParams.FilterDescendantsInstances[1] ~= raised then
		raisedParams.FilterDescendantsInstances = if raised then { raised } else {}
	end
end

-- Shoulder pivot, wanted distance behind it, and the distance that is free. `castBack` is for the way back.
function Camera.shoulder(
	base: CFrame,
	focus: Vector3,
	amount: number,
	cast: Cast,
	castBack: Cast?
): (Vector3, number, number)
	local side = (base.RightVector * SHOULDER_RIGHT + base.UpVector * SHOULDER_UP) * amount
	local pivot = focus
	if side.Magnitude > 1e-3 then
		pivot += side.Unit * cast(focus, side)
	end
	local distance = (base.Position - focus).Magnitude
	return pivot, distance, (castBack or cast)(pivot, -base.LookVector * distance)
end

-- Same orbit, but looking along `face`, at the round-start pitch unless told otherwise. Nil when `face` is unusable.
function Camera.facing(base: CFrame, focus: Vector3, face: any, wanted: number?): CFrame?
	if typeof(face) ~= "Vector3" then
		return nil
	end
	local flat = Vector3.new(face.X, 0, face.Z)
	local length = flat.Magnitude
	if length < 0.1 or length == math.huge then
		return nil
	end
	local pitch = wanted or ROUND_PITCH
	local look = flat / length * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)
	return CFrame.lookAlong(focus - look * (base.Position - focus).Magnitude, look)
end

-- Fixed zoom while a match runs; the player's zoom range comes back after.
-- The camera mode (Classic) and the shift lock switch (off) cannot be written by game scripts,
-- so they are set once on StarterPlayer in the place itself.
local function setMatchMode(on: boolean)
	local before = saved
	if on and not before then
		saved = {
			minZoom = player.CameraMinZoomDistance,
			maxZoom = player.CameraMaxZoomDistance,
		}
		if DISTANCE >= player.CameraMinZoomDistance then
			player.CameraMaxZoomDistance = DISTANCE
			player.CameraMinZoomDistance = DISTANCE
		else
			player.CameraMinZoomDistance = DISTANCE
			player.CameraMaxZoomDistance = DISTANCE
		end
	elseif not on and before then
		saved = nil
		player.CameraMinZoomDistance = math.min(before.minZoom, DISTANCE)
		player.CameraMaxZoomDistance = before.maxZoom
		player.CameraMinZoomDistance = before.minZoom
	end
end

-- The default camera rewrites MouseBehavior every frame, so the lock is written again after it.
-- `icon`: the pointer stays in view (the lobby has no crosshair).
local function setMouseLock(on: boolean, icon: boolean)
	if on then
		mouseLocked = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = icon
	elseif mouseLocked then
		mouseLocked = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

-- The player may lock the view in the lobby: a mouse, no match.
function Camera.canLobbyLock(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse and Arena.current() == nil
end

-- Locked right now. An open window or the Roblox menu frees the mouse until it closes.
function Camera.isLobbyLocked(): boolean
	return lobbyLock and Camera.canLobbyLock() and not GuiService.MenuIsOpen and not Windows.anyOpen()
end

-- Moves the lobby view beside the character, so the middle of the screen is free. The default camera rebuilds its
-- position every frame, so this never adds up.
local function lobbyShoulder(camera: Camera, dt: number)
	lobbyWeight = math.clamp(lobbyWeight + (if Camera.isLobbyLocked() then dt else -dt) / BLEND_TIME, 0, 1)
	if lobbyWeight <= 0 or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local params = lobbyParams
	if not params then
		local lobby = Workspace:FindFirstChild("Lobby")
		if not lobby then
			return
		end
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.RespectCanCollide = true
		params.FilterDescendantsInstances = { lobby }
		lobbyParams = params
	end
	local move = camera.CFrame.RightVector * LOCK_RIGHT * lobbyWeight
	local hit = Workspace:Spherecast(camera.CFrame.Position, CAST_RADIUS, move, params :: RaycastParams)
	camera.CFrame += if hit then move.Unit * math.max(0, hit.Distance - CAST_SKIN) else move
end

-- Turns the view to FaceN on every new round. Held until the character stands on its spawn,
-- because the new RoundId can arrive before the move.
local function faceRound(match: Folder, slot: number, base: CFrame, focus: Vector3): CFrame
	local now = os.clock()
	local roundId = match:GetAttribute("RoundId")
	local character = player.Character
	if type(roundId) == "number" and (roundId ~= facedRound or character ~= facedCharacter) then
		facedRound = roundId
		facedCharacter = character
		faceUntil = now + FACE_TIMEOUT
	end
	if now >= faceUntil then
		return base
	end

	local spawnPoint = match:GetAttribute("Spawn" .. slot)
	local root = Arena.localRoot()
	if root and typeof(spawnPoint) == "Vector3" then
		local delta = root.Position - spawnPoint
		if Vector3.new(delta.X, 0, delta.Z).Magnitude <= SPAWN_RADIUS then
			faceUntil = 0 -- this is the last forced frame
		end
	end
	return Camera.facing(base, focus, match:GetAttribute("Face" .. slot)) or base
end

local function livingAlly(match: Folder, slot: number): BasePart?
	local team = MatchState.teamOf(match, slot)
	for other = 1, MatchState.MAX_SLOTS do
		if other ~= slot and MatchState.teamOf(match, other) == team then
			local root: BasePart? = MatchState.getRoot(MatchState.idOf(match, other))
			if root and root:GetAttribute("KO") ~= true then
				return root
			end
		end
	end
	return nil
end

-- From my character to the one the view follows. Zero unless I am out and a teammate is (or was) left.
local function watchOffset(match: Folder, slot: number): Vector3
	local root = Arena.localRoot()
	if not root or root:GetAttribute("KO") ~= true then
		outAt, watched = nil, nil
		return Vector3.zero
	end
	local now = os.clock()
	local since = outAt or now
	outAt = since
	local t = math.clamp((now - since - WATCH_AFTER) / WATCH_BLEND, 0, 1)
	-- When the teammate goes down too the view stays there: that knockout ends the round.
	local ally = if t > 0 then livingAlly(match, slot) or watched else nil
	if not ally or not ally:IsDescendantOf(Workspace) then
		return Vector3.zero
	end
	watched = ally
	return (ally.Position - root.Position) * (1 - (1 - t) ^ 3)
end

-- Slot the result stage shows: me when my team won, otherwise ShowcaseSlot (my own slot when unknown).
function Camera.showcaseSlot(match: Folder, slot: number): number
	local winner = match:GetAttribute("Winner")
	if type(winner) == "number" and winner ~= 0 and MatchState.teamOf(match, slot) == winner then
		return slot
	end
	local shown = match:GetAttribute("ShowcaseSlot")
	if type(shown) == "number" and shown >= 1 and shown <= MatchState.MAX_SLOTS then
		return if MatchState.idOf(match, shown) ~= 0 then shown else slot
	end
	return slot
end

-- View along `look` with `target` at SHOW_X. Walls move the camera straight towards the target,
-- which keeps the target at the same place on the screen. Also returns the share of the way that was free.
function Camera.showcase(target: Vector3, look: Vector3, fov: number, screen: Vector2, cast: Cast): (CFrame, number)
	local frame = if screen.Y < PHONE_HEIGHT then SHOW_PHONE else SHOW_WIDE
	local tan = math.tan(math.rad(fov) / 2)
	local distance = SHOW_BODY / (2 * tan * frame.fill)
	local rotation = CFrame.lookAlong(Vector3.zero, look)
	local aspect = screen.X / math.max(1, screen.Y)
	local move = rotation:VectorToWorldSpace(
		Vector3.new(-SHOW_X * distance * tan * aspect, -frame.lift * distance * tan, distance)
	)
	local free = cast(target, move)
	local share = free / move.Magnitude
	return rotation + (target + move * share), share
end

local function lookFrom(front: Vector3, degrees: number): Vector3
	local flat = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(-front)
	return flat * math.cos(SHOW_PITCH) + Vector3.yAxis * math.sin(SHOW_PITCH)
end

-- A body at `other` hides a part of the winner at `target`. Both are root positions.
function Camera.covers(view: CFrame, target: Vector3, other: Vector3): boolean
	local winner, body = view:PointToObjectSpace(target), view:PointToObjectSpace(other)
	local far, near = -winner.Z, -body.Z
	if near >= far or near <= -BODY_HALF then
		return false -- behind the winner or behind the camera
	end
	local grow = far / math.max(near, 0.1) -- size of the body at the depth of the winner
	return math.abs(body.X * grow - winner.X) < BODY_HALF * grow + SHOWN_HALF
		and (body.Y + BODY_HIGH) * grow > winner.Y + SHOWN_LOW
		and (body.Y + BODY_LOW) * grow < winner.Y + SHOWN_HIGH
end

local function isCovered(match: Folder, shown: number, view: CFrame, target: Vector3): boolean
	for slot = 1, MatchState.MAX_SLOTS do
		local root: BasePart? = if slot ~= shown then MatchState.getRoot(MatchState.idOf(match, slot)) else nil
		if root and Camera.covers(view, target, root.Position) then
			return true
		end
	end
	return false
end

local function setFaded(blocker: Blocker, value: number)
	for _, part in blocker.parts do
		part.LocalTransparencyModifier = value
	end
end

local function newBlocker(character: Instance): Blocker
	local parts = {}
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			table.insert(parts, item)
		end
	end
	return { character = character, parts = parts }
end

-- 0 is solid. A knocked out character belongs to Effects, which hides it.
local function fadeOwnBody(value: number)
	local root = Arena.localRoot()
	local character = root and root.Parent
	if value > 0 and root and character and root:GetAttribute("KO") ~= true then
		local body = ownBody
		if not body or body.character ~= character then
			body = newBlocker(character)
			ownBody = body
		end
		setFaded(body :: Blocker, value) -- every frame: the default camera may reset it
	elseif ownBody then
		setFaded(ownBody, 0)
		ownBody = nil
	end
end

local function revealBlockers()
	for slot, blocker in blockers do
		blockers[slot] = nil
		setFaded(blocker, 0)
	end
end

-- Fades everyone in front of the winner. Once hidden they stay hidden, so nobody flickers at the edge.
local function hideBlockers(match: Folder, shown: number, view: CFrame, target: Vector3, fade: number)
	for slot = 1, MatchState.MAX_SLOTS do
		local root: BasePart? = if slot ~= shown then MatchState.getRoot(MatchState.idOf(match, slot)) else nil
		local character = root and root.Parent
		local blocker: Blocker? = blockers[slot]
		if blocker and blocker.character ~= character then
			blockers[slot] = nil
			setFaded(blocker, 0)
			blocker = nil
		end
		if not blocker and root and character and Camera.covers(view, target, root.Position) then
			blocker = newBlocker(character)
			blockers[slot] = blocker
		end
		if blocker then
			setFaded(blocker, fade) -- every frame: Effects and the default camera may reset it
		end
	end
end

-- The character in this slot is invisible on this screen because it stands in front of the winner.
function Camera.isSlotHidden(slot: number): boolean
	return blockers[slot] ~= nil
end

-- Camera for the result stage, or nil outside of it or while the winner's character is missing.
local function resultView(match: Folder?, slot: number?, camera: Camera, dt: number): CFrame?
	if not match or not slot or match:GetAttribute("Phase") ~= "Result" then
		shownMatch, showLook = nil, nil
		return nil
	end
	local shown = Camera.showcaseSlot(match, slot)
	local root: BasePart? = MatchState.getRoot(MatchState.idOf(match, shown))
	if not root then
		revealBlockers()
		return nil
	end
	local target, fov, screen = root.Position, camera.FieldOfView, camera.ViewportSize
	local roundId = match:GetAttribute("RoundId")
	local look = showLook
	if not look or shownMatch ~= match or shownRound ~= roundId or shownSlot ~= shown then
		revealBlockers()
		shownMatch, shownRound, shownSlot = match, roundId, shown
		showFrom, showTime = camera.CFrame, 0
		local facing = root.CFrame.LookVector
		local flat = Vector3.new(facing.X, 0, facing.Z)
		local front = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zAxis
		-- Free of walls and bodies first. Then the widest view without a body in front, and when all of
		-- those are too close, the widest view of all: hideBlockers clears it.
		local best, bestFree = -1, SHOW_USABLE
		local picked = lookFrom(front, 0)
		local pickedFree: Vector3? = nil
		for _, degrees in SHOW_TURNS do
			local candidate = lookFrom(front, degrees)
			local seen, share = Camera.showcase(target, candidate, fov, screen, castArena)
			if share > best then
				best, picked = share, candidate
			end
			if share > bestFree and not isCovered(match, shown, seen, target) then
				bestFree, pickedFree = share, candidate
				if share >= SHOW_CLEAR then
					break
				end
			end
		end
		picked = pickedFree or picked
		look = picked
		showLook = picked
	end
	showTime += dt
	local view = Camera.showcase(target, look :: Vector3, fov, screen, castArena)
	local t = math.min(1, showTime / SHOW_BLEND)
	hideBlockers(match, shown, view, target, t)
	return if t < 1 then showFrom:Lerp(view, 1 - (1 - t) ^ 3) else view
end

-- The only place that writes the camera. Shake and punch are added to `view` here.
local function apply(camera: Camera, view: CFrame)
	local roll, move = kick(view, os.clock())
	if move < 0 then
		move = -castFloor(view.Position, view.LookVector * move) -- not into the floor
	end
	if roll ~= 0 or move ~= 0 then
		view = view * CFrame.new(0, 0, -move) * CFrame.Angles(0, 0, roll)
	end
	camera.CFrame = view
end

-- Turns the lobby view once, for example on arrival at a pad (Travel). Does nothing in a match.
function Camera.turnTo(face: Vector3)
	local camera = Workspace.CurrentCamera
	if not camera or weight > 0 or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local view = Camera.facing(camera.CFrame, camera.Focus.Position, face, LOBBY_PITCH)
	if view then
		apply(camera, view)
	end
end

local function step(dt: number)
	local match, slot = Arena.current()
	local active = match ~= nil and slot ~= nil and match:GetAttribute("Phase") ~= "Closing"
	setMatchMode(active)
	local fighting = active
		and Arena.isFighting(match)
		and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		and not GuiService.MenuIsOpen
		and player:GetAttribute("TutorialStep") ~= TUTORIAL_INTRO -- its window has buttons
	setMouseLock(fighting or Camera.isLobbyLocked(), not fighting)
	setArena(if active and match then Arena.model(match) else nil)
	weight = math.clamp(weight + (if active then dt else -dt) / BLEND_TIME, 0, 1)

	if match and match ~= homeMatch then
		homeMatch = match
		homePos, homeFace = match:GetAttribute("ExitPos"), match:GetAttribute("ExitFace")
	end
	if wasActive and not active then
		homeUntil = os.clock() + HOME_TIMEOUT
	end
	wasActive = active

	local camera = Workspace.CurrentCamera
	if not active then
		facedRound = nil
		shownMatch, showLook = nil, nil
	end
	-- Here and not in resultView: rematch, lobby, timeout and a vanished match all pass this line.
	if not active or not match or match:GetAttribute("Phase") ~= "Result" then
		revealBlockers()
	end
	if not active and camera and os.clock() < homeUntil then
		local root = Arena.localRoot()
		if root and typeof(homePos) == "Vector3" then
			local delta = root.Position - homePos
			if Vector3.new(delta.X, 0, delta.Z).Magnitude <= HOME_RADIUS then
				homeUntil = 0
				local view = Camera.facing(camera.CFrame, camera.Focus.Position, homeFace, LOBBY_PITCH)
				if view then
					apply(camera, view)
				end
			end
		end
	end
	if active then
		lobbyWeight = 0
	end
	if not camera or camera.CameraType ~= Enum.CameraType.Custom or weight <= 0 then
		pull = 0
		fadeOwnBody(0)
		SeeThrough.update(nil, nil, dt)
		if camera and not active then
			lobbyShoulder(camera, dt)
		end
		return
	end

	local result = resultView(match, slot, camera, dt)
	if result then
		pull = 0
		fadeOwnBody(0)
		SeeThrough.update(nil, nil, dt)
		apply(camera, result)
		return
	end

	local focus = camera.Focus.Position
	-- Only the rotation and the zoom come from the default camera. Its own wall check may have pulled it in.
	local base = camera.CFrame.Rotation + focus
	local zoom = (camera.CFrame.Position - focus).Magnitude
	base -= base.LookVector * (zoom + (DISTANCE - zoom) * weight)
	if active and match and slot then
		base = faceRound(match, slot, base, focus)
		local offset = watchOffset(match, slot)
		base += offset
		focus += offset
	end
	onRaised = Workspace:Raycast(focus, Vector3.new(0, -STAND_REACH, 0), raisedParams) ~= nil
	local pivot, distance, allowed = Camera.shoulder(base, focus, weight, castArena, castFloor)
	pull = math.max(distance - allowed, pull * math.exp(-RECOVER_RATE * dt))
	local behind = math.max(0, distance - pull)
	local squeeze = math.clamp((BODY_FAR - behind) / (BODY_FAR - BODY_NEAR), 0, 1) * weight
	fadeOwnBody(squeeze * BODY_FADE)
	if squeeze > 0 then
		pivot -= base.RightVector * ((pivot - focus):Dot(base.RightVector) * SQUEEZE_SIDE * squeeze)
		behind = castFloor(pivot, -base.LookVector * behind)
	end
	local eye = pivot - base.LookVector * behind
	SeeThrough.update(pivot, eye, dt, focus - base.RightVector * BODY_LEFT)
	apply(camera, base.Rotation + eye)
end

function Camera.start()
	if started then
		return
	end
	started = true
	UiKeys.onPressed({ LOCK_KEY }, function()
		return Camera.canLobbyLock() and not Windows.anyOpen()
	end, function()
		lobbyLock = not lobbyLock
	end)
	-- The first look at the lobby is the same as after a match.
	task.spawn(function()
		local character = player.Character or player.CharacterAdded:Wait()
		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		if root and not homeMatch then
			homePos, homeFace = root.Position, root.CFrame.LookVector
			homeUntil = os.clock() + HOME_TIMEOUT
		end
	end)
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, step)
end

return Camera
