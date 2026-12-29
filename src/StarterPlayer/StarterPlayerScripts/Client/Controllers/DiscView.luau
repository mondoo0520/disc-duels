--!strict
-- Draws the discs of the local match and the KO flash. Reads simulation state, never writes it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local MatchState = (require :: any)(ReplicatedStorage:WaitForChild("Simulation"):WaitForChild("MatchState"))
local Arena = require(script.Parent.Arena)

local SCAN_INTERVAL = 0.2
local THICKNESS = 0.35
local HELD_SCALE = 0.7 -- smaller in the hand so it does not cover the character
local TRAIL_TIME = 0.5
local TRAIL_HALF_WIDTH = 0.45
local SNAP_DISTANCE = 25 -- a bigger jump in one frame is a correction, not flight
local KO_FLASH_TIME = 0.2
local SLOT_NAMES = { "Slot1", "Slot2", "Slot3", "Slot4" }

local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis is X, stand it up
local IN_HAND = CFrame.new(0.2, -0.5, 0)
local AT_SIDE = CFrame.new(1.6, -0.6, 0)
local HUB_COLOR = Color3.fromRGB(245, 250, 255)

local DiscView = {
	FriendlyColor = Color3.fromRGB(45, 205, 255),
	EnemyColor = Color3.fromRGB(255, 95, 40),
}

type View = {
	body: Part,
	hub: Part,
	trail: Trail,
	sparks: ParticleEmitter,
	look: string,
	flying: boolean,
	bounceSeq: number,
	hitSeq: number,
}

local connection: RBXScriptConnection? = nil
local fxFolder: Folder? = nil
local views: { [BasePart]: View } = {}
local koSeen: { [string]: boolean } = {}
local currentMatch: Folder? = nil
local lastScan = -math.huge

local function getFxFolder(): Folder
	local folder = fxFolder
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "ClientFx"
		folder.Parent = Workspace
		fxFolder = folder
	end
	return folder :: Folder
end

local function numberAttribute(inst: Instance, name: string): number
	local value = inst:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function newCylinder(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	return part
end

local function createView(disc: BasePart): View
	local body = newCylinder("DiscBody")
	local hub = newCylinder("DiscHub")
	hub.Color = HUB_COLOR

	-- Vertical pair, so the ribbon keeps its width when the disc turns at a wall.
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(TRAIL_HALF_WIDTH, 0, 0)
	top.Parent = body
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(-TRAIL_HALF_WIDTH, 0, 0)
	bottom.Parent = body

	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = TRAIL_TIME
	trail.FaceCamera = true
	trail.LightEmission = 0.8
	trail.LightInfluence = 0
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.Enabled = false
	trail.Parent = body

	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Lifetime = NumberRange.new(0.15, 0.3)
	sparks.Speed = NumberRange.new(8, 18)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 4
	sparks.Size = NumberSequence.new(0.9, 0)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Enabled = false
	sparks.Parent = body

	local folder = getFxFolder()
	body.Parent = folder
	hub.Parent = folder
	return {
		body = body,
		hub = hub,
		trail = trail,
		sparks = sparks,
		look = "",
		flying = false,
		bounceSeq = numberAttribute(disc, "BounceSeq"),
		hitSeq = numberAttribute(disc, "HitSeq"),
	}
end

local function destroyView(disc: BasePart)
	local view = views[disc]
	if view then
		views[disc] = nil
		view.body:Destroy()
		view.hub:Destroy()
	end
end

local function clear()
	for disc in views do
		destroyView(disc)
	end
	table.clear(koSeen)
end

local function scan(match: Folder)
	local discs = match:FindFirstChild("Discs")
	if not discs then
		return
	end
	for _, child in discs:GetChildren() do
		if child.Name == "Disc" and child:IsA("BasePart") and not views[child] then
			views[child] = createView(child)
		end
	end
end

-- Size, color and opacity. Only touches the parts when the look changes.
local function applyLook(view: View, friendly: boolean, state: string)
	local look = (if friendly then "F" else "E") .. state
	if view.look == look then
		return
	end
	view.look = look

	local color = if friendly then DiscView.FriendlyColor else DiscView.EnemyColor
	local scale = if state == "Held" then HELD_SCALE else 1
	local diameter = Config.DiscRadius * 2 * scale
	-- A returning disc is harmless, so it is drawn faded.
	local transparency = if state == "Hidden" then 1 elseif state == "Returning" then 0.55 else 0

	view.body.Size = Vector3.new(THICKNESS * scale, diameter, diameter)
	view.hub.Size = Vector3.new(THICKNESS * scale * 1.3, diameter * 0.45, diameter * 0.45)
	view.body.Color = color
	view.body.Transparency = transparency
	view.hub.Transparency = transparency
	view.trail.Color = ColorSequence.new(color)
	-- Friendly tails taper to a point, enemy tails stay wide.
	view.trail.WidthScale = if friendly then NumberSequence.new(1, 0) else NumberSequence.new(1.5, 1)
	view.sparks.Color = ColorSequence.new(HUB_COLOR, color)
end

local function heldCFrame(match: Folder, slot: number): CFrame?
	local id = numberAttribute(match, "Slot" .. slot)
	local root: BasePart? = if id ~= 0 then MatchState.getRoot(id) else nil
	if not root then
		return nil
	end
	local character = root.Parent
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if hand and hand:IsA("BasePart") then
		return hand.CFrame * IN_HAND
	end
	return root.CFrame * AT_SIDE
end

local function updateView(match: Folder, mySlot: number, disc: BasePart, view: View)
	local state = disc:GetAttribute("State")
	local flying = state == "Flying" or state == "Returning"
	-- In flight the color says whose attack it is, otherwise whose disc it is.
	local slot = numberAttribute(disc, if state == "Flying" then "AttackSlot" else "OwnerSlot")
	local friendly = slot ~= 0 and MatchState.teamOf(match, slot) == MatchState.teamOf(match, mySlot)

	local target: CFrame?
	if flying then
		target = CFrame.new(disc.Position) * FLAT
	else
		target = heldCFrame(match, slot)
		view.trail.Enabled = false
	end

	if target then
		applyLook(view, friendly, if flying then state :: string else "Held")
		local jumped = (target.Position - view.body.Position).Magnitude > SNAP_DISTANCE
		view.body.CFrame = target
		view.hub.CFrame = target
		if flying and (not view.flying or jumped) then
			view.trail:Clear()
			view.trail.Enabled = true
		end
	else
		applyLook(view, friendly, "Hidden")
	end
	view.flying = flying

	local bounceSeq = numberAttribute(disc, "BounceSeq")
	local hitSeq = numberAttribute(disc, "HitSeq")
	if hitSeq > view.hitSeq then
		view.sparks:Emit(24)
	elseif bounceSeq > view.bounceSeq then
		view.sparks:Emit(8)
	end
	view.bounceSeq = bounceSeq
	view.hitSeq = hitSeq
end

local function flash(character: Instance)
	local highlight = Instance.new("Highlight")
	highlight.Name = "KOFlash"
	highlight.Adornee = character
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0
	highlight.OutlineTransparency = 1
	highlight.Parent = getFxFolder()
	task.delay(KO_FLASH_TIME, function()
		highlight:Destroy()
	end)
end

local function updateKO(match: Folder)
	for _, name in SLOT_NAMES do
		local id = numberAttribute(match, name)
		local root: BasePart? = if id ~= 0 then MatchState.getRoot(id) else nil
		if root then
			local ko = root:GetAttribute("KO") == true
			local character = root.Parent
			if ko and koSeen[name] == false and character then
				flash(character)
			end
			koSeen[name] = ko
		end
	end
end

local function update()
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
	for disc, view in views do
		if disc:IsDescendantOf(match) then
			updateView(match, mySlot, disc, view)
		else
			destroyView(disc)
		end
	end
	updateKO(match)
end

function DiscView.start()
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
end

return DiscView
