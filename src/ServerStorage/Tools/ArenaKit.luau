--!nocheck
-- Building blocks of ServerStorage.Tools.BuildArenas: walls with trim, rows of wall with doors, props with their colliders.
-- Templates are built around the origin. Everything is placed through a base frame, so one half of a map is described
-- once and turned by 180 degrees for the other side.
--
-- Folders of a template: Floor, Walls and Raised (decks and ramps) stop discs and people, Shell stops only discs (low
-- furniture at its real height, the net over a yard), Blocks stop only people, Spawns and Decor stop nothing.
-- Discs, bots and the aim cast against the whole template, so CanQuery is off in Blocks, Spawns and Decor.

local ServerStorage = game:GetService("ServerStorage")

local arenas = ServerStorage.Arenas
local structures = ServerStorage.Templates.Structures

local rgb = Color3.fromRGB
local M = Enum.Material
local rad = math.rad
local V = Vector3.new
local UP = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder up

local BLOCK_HEIGHT = 9 -- taller than a jump, so nobody stands on a bed
local FOLDERS = { "Floor", "Walls", "Raised", "Shell", "Blocks", "Spawns", "Decor" }
local DOOR_HEIGHT = 11
local LONGEST = 41 -- a wall fades as one piece in front of the camera, so long ones are cut
local WHITE, INK = rgb(238, 242, 244), rgb(52, 60, 74)

local Kit = { TURN = CFrame.Angles(0, math.pi, 0), WHITE = WHITE, INK = INK }

local arena, look

---------------------------------------------------------------------------------------------------
-- Parts
---------------------------------------------------------------------------------------------------

local function part(folder, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	if folder == "Decor" then
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	end
	p.Parent = arena[folder]
	return p
end

local function solid(folder, name, size, cf, shape)
	local p = part(folder, name, size, cf, WHITE, nil, shape)
	p.Transparency = 1
	p.CastShadow = false
	p.CanQuery = folder ~= "Blocks"
	p.CanCollide = folder ~= "Shell"
	return p
end

-- options: title, halfX, halfZ, weight, enabled, look = { wall, inner, floor, accent, skirt, height, indoor }
function Kit.open(name, options)
	local old = arenas:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	arena = Instance.new("Model")
	arena.Name = name
	for _, folder in FOLDERS do
		local f = Instance.new("Folder")
		f.Name = folder
		f.Parent = arena
	end
	look = options.look
	arena:SetAttribute("DisplayName", options.title)
	arena:SetAttribute("HalfX", options.halfX)
	arena:SetAttribute("HalfZ", options.halfZ)
	arena:SetAttribute("Weight", options.weight)
	arena:SetAttribute("Enabled", options.enabled)
	part("Floor", "Ground", V(options.halfX * 2 + 4, 2, options.halfZ * 2 + 4), CFrame.new(0, -1, 0), look.floor, look.floorMaterial or M.Concrete)
end

-- Goes on with a finished template. What Kit.net made there before is removed.
function Kit.edit(model)
	arena = model
	for _, folder in FOLDERS do
		if not arena:FindFirstChild(folder) then
			local f = Instance.new("Folder")
			f.Name = folder
			f.Parent = arena
		end
	end
	for _, folder in { arena.Shell, arena.Blocks, arena.Decor } do
		for _, p in folder:GetChildren() do
			if string.sub(p.Name, 1, 3) == "Net" then
				p:Destroy()
			end
		end
	end
end

function Kit.close()
	for _, folder in { arena.Blocks, arena.Spawns, arena.Decor } do
		for _, p in folder:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanQuery = false
			end
		end
	end
	arena.WorldPivot = CFrame.identity
	arena.Parent = arenas
	return arena
end

function Kit.decor(name, size, cf, color, material, shape)
	return part("Decor", name, size, cf, color, material, shape)
end

-- A flat patch or line on the floor. `lift` orders patches that lie on each other.
function Kit.patch(base, x, z, sizeX, sizeZ, color, lift, material, turn)
	local cf = base * CFrame.new(x, -0.02 + (lift or 0) * 0.02, z) * CFrame.Angles(0, rad(turn or 0), 0)
	return part("Decor", "FloorPatch", V(sizeX, 0.1, sizeZ), cf, color, material)
end

function Kit.spot(base, x, z, size, color, lift)
	return part("Decor", "FloorSpot", V(0.1, size, size), base * CFrame.new(x, -0.02 + (lift or 0) * 0.02, z) * UP, color, nil, Enum.PartType.Cylinder)
end

-- slot number, or "Duel1" and "Duel2" for the seats of a 1v1. Looks at the middle: +Z for team 1.
function Kit.spawn(base, name, x, z)
	local cf = base * CFrame.new(x, 0.5, z) * CFrame.Angles(0, math.pi, 0)
	local p = part("Spawns", name, V(4, 1, 4), cf, WHITE)
	p.Transparency, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = 1, false, false, false, false
	Kit.spot(base, x, z, 5, rgb(214, 218, 224), 2)
	Kit.spot(base, x, z, 4.2, INK, 3)
end

-- One slab over an indoor map. It stops the camera and lets the sun through, so rooms are bright without lamps.
function Kit.ceiling(sizeX, sizeZ, height, color)
	local folder = Instance.new("Folder")
	folder.Name = "Ceiling"
	folder.Parent = arena
	local slab = part("Ceiling", "CeilingSlab", V(sizeX, 1, sizeZ), CFrame.new(0, height + 0.5, 0), color)
	slab.CastShadow = false
end

-- The cage over an open yard: discs bounce off it, so one thrown at the sky comes back. It stands on the outer walls,
-- which also get higher for people: from a deck they could jump out.
function Kit.net(halfX, halfZ, from, to, frame, cable)
	local middle, tall = (from + to) / 2, to - from
	for _, s in { -1, 1 } do
		for _, folder in { "Shell", "Blocks" } do
			solid(folder, "NetSide", V(2, tall, halfZ * 2 + 4), CFrame.new(s * (halfX + 1), middle, 0))
			solid(folder, "NetSide", V(halfX * 2, tall, 2), CFrame.new(0, middle, s * (halfZ + 1)))
		end
	end
	solid("Shell", "NetTop", V(halfX * 2 + 4, 1, halfZ * 2 + 4), CFrame.new(0, to + 0.5, 0))

	local function line(name, thick, size, x, y, z, color, transparency)
		local p = part("Decor", name, V(math.max(size.X, thick), math.max(size.Y, thick), math.max(size.Z, thick)), CFrame.new(x, y, z), color)
		p.Transparency = transparency
	end
	local X, Z = V(halfX * 2, 0, 0), V(0, 0, halfZ * 2)
	for _, s in { -1, 1 } do
		line("NetBeam", 1, V(halfX * 2 + 2, 0, 0), 0, to + 0.4, s * (halfZ + 0.6), frame, 0)
		line("NetBeam", 1, V(0, 0, halfZ * 2 + 2), s * (halfX + 0.6), to + 0.4, 0, frame, 0)
		for _, t in { -1, 1 } do
			line("NetPost", 1.2, V(0, tall, 0), s * (halfX + 0.6), middle, t * (halfZ + 0.6), frame, 0)
		end
		for i = 1, 2 do
			line("NetCable", 0.16, X, 0, from + tall * i / 3, s * (halfZ + 0.1), cable, 0.35)
			line("NetCable", 0.16, Z, s * (halfX + 0.1), from + tall * i / 3, 0, cable, 0.35)
		end
	end
	local columns, rows = math.round(halfX * 2 / 10), math.round(halfZ * 2 / 10)
	for i = 1, columns - 1 do
		local x = -halfX + i * halfX * 2 / columns
		line("NetCable", 0.16, Z, x, to + 0.05, 0, cable, 0.35)
		for _, s in { -1, 1 } do
			line("NetCable", 0.16, V(0, tall, 0), x, middle, s * (halfZ + 0.1), cable, 0.35)
		end
	end
	for i = 1, rows - 1 do
		local z = -halfZ + i * halfZ * 2 / rows
		line("NetCable", 0.16, X, 0, to + 0.05, z, cable, 0.35)
		for _, s in { -1, 1 } do
			line("NetCable", 0.16, V(0, tall, 0), s * (halfX + 0.1), middle, z, cable, 0.35)
		end
	end
end

-- The net going on above a tall wall that cuts off a corner, or people and discs would drop into the pocket behind it.
function Kit.netWall(cf, length, from, to, cable)
	for _, folder in { "Shell", "Blocks" } do
		solid(folder, "NetSide", V(length, to - from, 2), cf * CFrame.new(0, (from + to) / 2, 0))
	end
	local count = math.round(length / 4)
	for i = 0, count do
		local p = part("Decor", "NetCable", V(0.16, to - from, 0.16), cf * CFrame.new((i / count - 0.5) * length, (from + to) / 2, 0), cable)
		p.Transparency = 0.35
	end
end

---------------------------------------------------------------------------------------------------
-- Raised ground
---------------------------------------------------------------------------------------------------

local function edge(name, size, cf)
	part("Decor", name, size, cf, look.accent, M.Neon)
end

-- A block to stand on. x and z are its middle.
function Kit.deck(name, base, x, z, sizeX, sizeZ, height)
	local cf = base * CFrame.new(x, 0, z)
	part("Raised", name, V(sizeX, height, sizeZ), cf * CFrame.new(0, height / 2, 0), look.inner, look.deckMaterial or M.Concrete)
	part("Decor", name .. "Skirt", V(sizeX + 0.12, 0.8, sizeZ + 0.12), cf * CFrame.new(0, 0.4, 0), look.skirt)
	part("Decor", name .. "Top", V(sizeX - 1.6, 0.1, sizeZ - 1.6), cf * CFrame.new(0, height, 0), look.panel or look.floor, look.deckMaterial or M.Concrete)
	for _, s in { -1, 1 } do
		edge(name .. "Cap", V(sizeX + 0.1, 0.4, 0.3), cf * CFrame.new(0, height - 0.17, s * (sizeZ / 2 - 0.1)))
		edge(name .. "Cap", V(0.3, 0.4, sizeZ + 0.1), cf * CFrame.new(s * (sizeX / 2 - 0.1), height - 0.17, 0))
	end
end

-- The same, round.
function Kit.podium(name, base, x, z, width, height)
	local cf = base * CFrame.new(x, 0, z)
	local round = Enum.PartType.Cylinder
	part("Raised", name, V(height, width, width), cf * CFrame.new(0, height / 2, 0) * UP, look.inner, look.deckMaterial or M.Concrete, round)
	part("Decor", name .. "Skirt", V(0.8, width + 0.12, width + 0.12), cf * CFrame.new(0, 0.4, 0) * UP, look.skirt, nil, round)
	part("Decor", name .. "Cap", V(0.35, width + 0.1, width + 0.1), cf * CFrame.new(0, height - 0.16, 0) * UP, look.accent, M.Neon, round)
	part("Decor", name .. "Top", V(0.1, width - 1.2, width - 1.2), cf * CFrame.new(0, height, 0) * UP, look.panel or look.floor, look.deckMaterial or M.Concrete, round)
end

-- A ramp down from (x, z) at `height`. turn 0 goes down towards -Z of the base, 90 towards -X.
function Kit.ramp(name, base, x, z, turn, width, run, height)
	local cf = base * CFrame.new(x, 0, z) * CFrame.Angles(0, rad(turn), 0)
	local wedge = Instance.new("WedgePart") -- low at its front, high at its back
	wedge.Name = name
	wedge.Anchored = true
	wedge.Size = V(width, height, run)
	wedge.CFrame = cf * CFrame.new(0, height / 2, -run / 2)
	wedge.Color = look.inner
	wedge.Material = look.deckMaterial or M.Concrete
	wedge.Parent = arena.Raised
	local slope = math.atan2(height, run)
	local along = cf * CFrame.new(0, height / 2, -run / 2) * CFrame.Angles(-slope, 0, 0) -- lies on the slope, -Z goes down
	local length = math.sqrt(run * run + height * height)
	for _, s in { -1, 1 } do
		edge(name .. "Cap", V(0.3, 0.3, length), along * CFrame.new(s * (width / 2 - 0.15), 0, 0))
		for i = -1, 1 do -- arrows that point up
			part("Decor", name .. "Arrow", V(0.5, 0.12, 2.2), along * CFrame.new(s * 0.7, 0, i * length * 0.28) * CFrame.Angles(0, rad(s * -40), 0), look.accent)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Walls
---------------------------------------------------------------------------------------------------

local function trim(name, size, cf, height)
	local function strip(suffix, y, h, grow, color, material)
		part("Decor", name .. suffix, V(size.X + grow, h, size.Z + grow), cf * CFrame.new(0, y, 0), color, material)
	end
	strip("Skirt", 0.45, 0.9, 0.12, look.skirt)
	if look.indoor then
		strip("Dado", 2.7, 3.6, 0.1, look.dado)
		strip("Rail", 4.65, 0.3, 0.2, look.skirt)
	else
		strip("Band", 3, 0.7, 0.08, look.accent, M.Neon)
		strip("Cap", height - 0.38, 0.7, 0.08, look.skirt)
	end
end

-- One wall along the X axis of `cf`, which sits on the floor. inner: a low wall in the middle of a yard.
function Kit.wall(name, cf, length, height, inner)
	local size = V(length, height, 2)
	part("Walls", name, size, cf * CFrame.new(0, height / 2, 0), if inner then look.inner else look.wall, look.wallMaterial or M.Plaster)
	trim(name, size, cf, height)
end

function Kit.pillar(name, base, x, z, width, height)
	local cf = base * CFrame.new(x, 0, z)
	part("Walls", name, V(height, width, width), cf * CFrame.new(0, height / 2, 0) * UP, look.inner, look.wallMaterial or M.Plaster, Enum.PartType.Cylinder)
	local function ring(suffix, y, h, grow, color, material)
		part("Decor", name .. suffix, V(h, width + grow, width + grow), cf * CFrame.new(0, y, 0) * UP, color, material, Enum.PartType.Cylinder)
	end
	ring("Skirt", 0.45, 0.9, 0.1, look.skirt)
	if look.indoor then
		ring("Dado", 2.7, 3.6, 0.08, look.dado)
	else
		ring("Band", 3, 0.7, 0.1, look.accent, M.Neon)
		ring("Cap", height - 0.38, 0.7, 0.1, look.skirt)
		Kit.spot(base, x, z, width + 3, rgb(214, 218, 224), 1)
		Kit.spot(base, x, z, width + 2, look.floor, 2)
	end
end

-- A square column of an indoor map.
function Kit.column(name, base, x, z, width)
	local size, cf = V(width, look.height, width), base * CFrame.new(x, 0, z)
	part("Walls", name, size, cf * CFrame.new(0, look.height / 2, 0), look.wall, look.wallMaterial or M.Plaster)
	trim(name, size, cf, look.height)
end

local function write(plate, face, text, color)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, 0.72)
	label.FontFace = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	gui.Parent = plate
end

-- A sign with the same words on both sides, facing along the Z axis of `cf`.
function Kit.sign(cf, text, color, width)
	local plate = part("Decor", "Sign", V(width or 9, 2.4, 0.4), cf, color)
	write(plate, Enum.NormalId.Front, text, WHITE)
	write(plate, Enum.NormalId.Back, text, WHITE)
	local edge = part("Decor", "SignEdge", V((width or 9) + 0.4, 2.8, 0.24), cf, WHITE)
	edge.Material = M.SmoothPlastic
end

local function doorway(name, cf, door)
	local width = door.width or 12
	local above = look.height - DOOR_HEIGHT
	-- The part over a door is in Walls: it stops discs and fades with its neighbours.
	part("Walls", name .. "Lintel", V(width, above, 2), cf * CFrame.new(0, DOOR_HEIGHT + above / 2, 0), look.wall, look.wallMaterial or M.Plaster)
	local frame = structures:FindFirstChild("DoorFrame")
	if frame and width == 12 then
		Kit.place("DoorFrame", cf, look.accent)
	else
		for _, side in { -1, 1 } do
			part("Decor", "Jamb", V(0.8, DOOR_HEIGHT + 0.7, 2.6), cf * CFrame.new(side * (width / 2 + 0.3), (DOOR_HEIGHT + 0.7) / 2, 0), look.skirt)
		end
		part("Decor", "Jamb", V(width, 0.7, 2.6), cf * CFrame.new(0, DOOR_HEIGHT + 0.35, 0), look.skirt)
		part("Decor", "JambGlow", V(width * 0.6, 0.24, 2.7), cf * CFrame.new(0, DOOR_HEIGHT + 0.35, 0), rgb(255, 236, 190), M.Neon)
	end
	if door.text then
		for _, side in { -1, 1 } do
			local plate = part("Decor", "DoorSign", V(9, 2.3, 0.3), cf * CFrame.new(0, 14.1, side * 1.15), door.color or look.accent)
			write(plate, if side < 0 then Enum.NormalId.Front else Enum.NormalId.Back, door.text, WHITE)
		end
	end
end

-- A straight row of wall with doors. axis "X": from and to are x, at is z. axis "Z": the other way round.
-- doors: { at, width = 12, text, color }
function Kit.row(name, base, axis, at, from, to, doors)
	local frame = if axis == "X" then base * CFrame.new(0, 0, at) else base * CFrame.new(at, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0)
	doors = doors or {}
	table.sort(doors, function(a, b)
		return a.at < b.at
	end)
	local number = 0
	local function stretch(a, b)
		local length = b - a
		if length < 0.1 then
			return
		end
		local pieces = math.ceil(length / LONGEST)
		for i = 1, pieces do
			number += 1
			Kit.wall(name .. number, frame * CFrame.new(a + (i - 0.5) * length / pieces, 0, 0), length / pieces, look.height)
		end
	end
	local start = from
	for i, door in doors do
		local half = (door.width or 12) / 2
		stretch(start, door.at - half)
		doorway(name .. "Door" .. i, frame * CFrame.new(door.at, 0, 0), door)
		start = door.at + half
	end
	stretch(start, to)
end

---------------------------------------------------------------------------------------------------
-- Props. A prop faces -Z of its frame. With a model in Templates.Structures it is a copy of that, else plain parts.
---------------------------------------------------------------------------------------------------

local GLOW = rgb(255, 244, 214)
local ROLES = {
	Body = { WHITE, M.SmoothPlastic },
	Sheet = { rgb(248, 250, 252), M.Fabric },
	Trim = { INK, M.SmoothPlastic },
	Glow = { GLOW, M.Neon },
	Leaf = { rgb(92, 158, 84), M.Grass },
	Bark = { rgb(112, 84, 62), M.Wood },
	Soil = { rgb(92, 70, 54), M.Ground },
	Pack = { rgb(214, 184, 110), M.Cardboard },
	Glass = { rgb(92, 122, 134), M.Glass },
	Beacon = { rgb(240, 190, 60), M.Neon },
}
Kit.ROLES = ROLES

local function paint(p, role, accent)
	local style = if role == "Accent" then { accent, M.SmoothPlastic } else ROLES[role] or ROLES.Body
	p.Color, p.Material = style[1], style[2]
end

function Kit.place(name, cf, accent, scale)
	local copy = structures[name]:Clone()
	copy.Name = name
	if scale then
		copy:ScaleTo(scale)
	end
	copy:PivotTo(cf)
	if accent then
		for _, p in copy:GetDescendants() do
			if p:IsA("BasePart") and p.Name == "Accent" then
				p.Color = accent
			end
		end
	end
	copy:SetAttribute("DDStructure", name)
	copy.Parent = arena.Decor
	return copy
end

local BOX, ROUND, BALL = Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Ball
local function b(role, x, y, z, sx, sy, sz, rx, ry, rz)
	return { role, BOX, V(sx, sy, sz), CFrame.new(x, y, z) * CFrame.Angles(rad(rx or 0), rad(ry or 0), rad(rz or 0)) }
end
local function stand(role, x, y, z, width, height)
	return { role, ROUND, V(height, width, width), CFrame.new(x, y, z) * UP }
end
local function roll(role, x, y, z, width, length, turn)
	return { role, ROUND, V(length, width, width), CFrame.new(x, y, z) * CFrame.Angles(0, rad(turn or 0), 0) }
end
local function ball(role, x, y, z, size)
	return { role, BALL, V(size, size, size), CFrame.new(x, y, z) }
end

local function curtain()
	local list = { b("Trim", 0, 8.6, 0, 10.2, 0.2, 0.3), stand("Trim", -5, 4.3, 0, 0.3, 8.6), stand("Trim", 5, 4.3, 0, 0.3, 8.6) }
	for i = 0, 5 do
		table.insert(list, b("Accent", -4 + i * 1.6, 4.4, 0, 1.76, 7.8, 0.16, 0, if i % 2 == 0 then 24 else -24))
	end
	return list
end

local function bench()
	local list = { b("Trim", 0, 0.95, 0, 9, 0.26, 0.3), b("Trim", -3.4, 0.5, 0, 0.3, 0.8, 2), b("Trim", 3.4, 0.5, 0, 0.3, 0.8, 2) }
	for i = 0, 3 do
		local role = if i == 1 then "Body" else "Accent"
		table.insert(list, b(role, -3.3 + i * 2.2, 1.2, 0, 1.9, 0.2, 2))
		table.insert(list, b(role, -3.3 + i * 2.2, 2, 1.05, 1.9, 1.5, 0.2, 12))
	end
	return list
end

local function shelf()
	local list = { b("Body", 0, 4.4, 0, 13.8, 8, 0.14) }
	for _, x in { -6.9, 0, 6.9 } do
		table.insert(list, b("Trim", x, 4.3, 0, 0.24, 8.6, 2.6))
	end
	local random = Random.new(5)
	for i, y in { 0.5, 3.2, 5.9, 8.55 } do
		table.insert(list, b("Trim", 0, y, 0, 14, 0.2, 2.6))
		if i < 4 then
			for _, x in { -5.2, -2.6, 1.6, 4.6 } do
				local height = random:NextNumber(1, 2)
				local role = ({ "Pack", "Accent", "Body" })[random:NextInteger(1, 3)]
				table.insert(list, b(role, x, y + 0.1 + height / 2, 0, random:NextNumber(1.6, 2.5), height, 2.2))
			end
		end
	end
	return list
end

local function garden()
	local list = { stand("Body", 0, 2.4, 0, 18, 4.8), stand("Soil", 0, 4.6, 0, 16.6, 0.5), stand("Accent", 0, 1.6, 0, 20.6, 0.4), stand("Trim", 0, 0.7, 0, 19.2, 1.4) }
	local random = Random.new(9)
	for i = 1, 9 do
		local angle = i / 9 * 2 * math.pi
		table.insert(list, ball("Leaf", 6 * math.cos(angle), 5, 6 * math.sin(angle), random:NextNumber(1.8, 2.8)))
	end
	return list
end

-- walls and blocks: { sizeX, height, sizeZ, x, z }, round = true for a cylinder. Blocks stop only people; their height
-- here is where discs fly over them, 0 when they fly through (a thin pole).
local PROPS = {
	Bed = {
		blocks = { { 3.8, 1.7, 7.8, 0, 0 } },
		parts = {
			b("Body", 0, 0.95, 0, 3.3, 0.3, 7.4), b("Sheet", 0, 1.35, 0, 3.3, 0.5, 7.1), b("Accent", 0, 1.42, -1.4, 3.5, 0.56, 4.2),
			b("Sheet", 0, 1.8, 2.6, 2.4, 0.5, 1.3, -14), b("Body", 0, 1.9, 3.72, 3.5, 2.2, 0.26), b("Body", 0, 1.5, -3.72, 3.5, 1.4, 0.26),
			b("Trim", 0, 0.4, 3, 2.9, 0.8, 0.3), b("Trim", 0, 0.4, -3, 2.9, 0.8, 0.3),
		},
	},
	Curtain = { walls = { { 10.4, 8.7, 1.5, 0, 0 } }, parts = curtain() },
	Counter = {
		walls = { { 20, 4.6, 3.6, 0, 0 } },
		parts = {
			b("Body", 0, 2.2, 0, 19.4, 4.2, 3.2), b("Trim", 0, 4.45, 0, 20, 0.3, 3.6), b("Trim", 0, 0.2, 0, 19, 0.4, 3.3),
			b("Accent", 0, 1.8, -1.55, 19.42, 0.9, 0.2), b("Glow", 0, 4.1, -1.62, 19, 0.16, 0.1),
			b("Trim", -6, 5.2, 0.6, 2, 1.3, 0.16, 8), b("Trim", 5, 5.2, 0.6, 2, 1.3, 0.16, 8),
		},
	},
	Garden = { walls = { { 18, 4.8, 18, 0, 0, round = true } }, blocks = { { 20.6, 1.8, 20.6, 0, 0, round = true } }, parts = garden(), tree = true },
	Bench = { blocks = { { 9.4, 1.6, 2.6, 0, 0.1 } }, parts = bench() },
	Vending = {
		walls = { { 4, 8.2, 3, 0, 0 } },
		parts = {
			b("Body", 0, 4.15, 0, 4, 8, 3), b("Trim", -0.45, 5, -1.46, 2.9, 5.4, 0.16), b("Glow", -0.45, 5, -1.5, 2.6, 5.1, 0.16),
			b("Accent", 0, 7.9, -1.48, 3.7, 0.4, 0.2), b("Trim", 1.45, 5.6, -1.5, 0.62, 1.5, 0.12), b("Trim", -0.2, 1.35, -1.5, 2.3, 0.8, 0.12),
			b("Accent", -0.45, 3.4, -1.56, 2.3, 0.7, 0.14), b("Trim", -0.45, 4.8, -1.56, 2.3, 0.7, 0.14), b("Accent", -0.45, 6.2, -1.56, 2.3, 0.7, 0.14),
		},
	},
	Shelf = { walls = { { 14.1, 8.7, 2.7, 0, 0 } }, parts = shelf() },
	OpTable = {
		blocks = { { 5, 2.4, 7.6, 0, 0 } },
		parts = {
			stand("Trim", 0, 0.15, 0, 3, 0.3), stand("Trim", 0, 1, 0, 1.2, 1.8), b("Body", 0, 2, 0, 2.5, 0.24, 7.4), b("Accent", 0, 2.25, -1.7, 2.4, 0.34, 3.7),
			b("Accent", 0, 2.25, 1.25, 2.4, 0.34, 1.9), b("Accent", 0, 2.3, 2.95, 1.7, 0.34, 1.2), b("Accent", 2.1, 2.18, 1.3, 2, 0.24, 0.7), b("Accent", -2.1, 2.18, 1.3, 2, 0.24, 0.7),
		},
	},
	OpLamp = {
		parts = {
			stand("Body", 0, 15.8, 0, 0.5, 4.4), b("Body", 0, 13.7, 0, 5, 0.3, 0.3), stand("Body", -2.4, 12.6, 0, 0.3, 2.2), stand("Body", 2.6, 12.9, 0, 0.3, 1.6),
			stand("Body", -2.4, 11.5, 0, 4.2, 0.6), stand("Glow", -2.4, 11.15, 0, 3.6, 0.2), stand("Body", 2.6, 12.1, 0, 3.2, 0.5), stand("Glow", 2.6, 11.8, 0, 2.7, 0.2),
		},
	},
	Scanner = {
		walls = { { 11, 10, 5.6, 0, 0.2 } },
		blocks = { { 3.2, 2.4, 7, 0, -6 } },
		parts = {
			b("Body", 0, 5.1, 0.2, 9.4, 9.9, 5), roll("Body", 0, 5, 0.2, 10, 5.2, 90), roll("Accent", 0, 4.7, -2.4, 7.8, 0.3, 90), roll("Body", 0, 4.7, -2.45, 6.6, 0.3, 90),
			roll("Glow", 0, 4.7, -2.5, 5.9, 0.3, 90), roll("Trim", 0, 4.7, -2.55, 5.4, 0.3, 90), b("Trim", 0, 0.95, -6, 1.9, 1.7, 5.6), b("Body", 0, 2, -5.6, 2.9, 0.4, 7.4), b("Accent", 0, 2.3, -5.6, 2.5, 0.3, 7),
		},
	},
	Monitor = {
		blocks = { { 1.8, 0, 1.8, 0, 0 } },
		parts = { stand("Trim", 0, 0.15, 0, 2.2, 0.3), stand("Trim", 0, 3.4, 0, 0.2, 6.4), b("Body", 0, 4, -0.25, 1.9, 1.35, 0.5), b("Glow", 0, 4.05, -0.52, 1.6, 1, 0.06), b("Trim", 0, 6.4, 0, 1.6, 0.14, 0.14), b("Accent", 0.7, 5.6, 0, 0.6, 1, 0.26) },
	},
	Wheelchair = {
		blocks = { { 3, 1.8, 4, 0, 0 } },
		parts = {
			roll("Trim", 1.3, 1.15, 0.5, 2.3, 0.2), roll("Trim", -1.3, 1.15, 0.5, 2.3, 0.2), b("Accent", 0, 1.5, 0.1, 1.9, 0.2, 2.1), b("Accent", 0, 2.5, 1.25, 1.9, 1.8, 0.2, 6),
			b("Body", 1, 2.4, 0.2, 0.2, 0.2, 1.8), b("Body", -1, 2.4, 0.2, 0.2, 0.2, 1.8), b("Trim", 0, 0.42, -2, 1.7, 0.1, 0.7),
		},
	},
	Plant = {
		blocks = { { 2.6, 4.4, 2.6, 0, 0, round = true } },
		parts = { stand("Body", 0, 0.95, 0, 2.3, 1.9), ball("Leaf", 0, 3, 0, 2.6), ball("Leaf", 0.8, 4.1, 0.3, 1.9), ball("Leaf", -0.7, 4, -0.4, 1.7) },
	},
	Locker = {
		walls = { { 5.6, 8.7, 2.4, 0, 0 } },
		parts = {
			b("Body", 0, 4.3, 0, 5.4, 7.9, 2.2), b("Trim", 0, 0.2, 0, 5.1, 0.4, 2), b("Accent", 0, 4.3, -1.12, 1.62, 7.4, 0.14), b("Body", -1.78, 4.3, -1.12, 1.62, 7.4, 0.14),
			b("Body", 1.78, 4.3, -1.12, 1.62, 7.4, 0.14), b("Trim", 0, 8.45, 0, 5.5, 0.4, 2.3),
		},
	},
	Crates = {
		walls = { { 7, 8.5, 6.8, 0, 0 } },
		parts = {
			b("Body", 0, 2, 0, 6.6, 3.9, 6.4), b("Trim", 0, 3.7, 0, 6.8, 0.3, 6.6), b("Trim", 0, 0.3, 0, 6.8, 0.4, 6.6), b("Accent", 0.9, 5.3, 0.5, 4.4, 2.7, 4.6, 0, 9), b("Trim", 0.9, 6.5, 0.5, 4.6, 0.24, 4.8, 0, 9),
			b("Body", -2, 4.95, -1.3, 2, 1.9, 2.8, 0, -12), b("Body", 0.6, 7.5, 0.7, 3.1, 1.8, 3, 0, -14), b("Accent", 0, 2, 0, 1.9, 0.7, 6.5), b("Accent", 0, 2, 0, 0.7, 1.9, 6.5),
		},
	},
	Ambulance = {
		walls = { { 7.6, 9.2, 16.8, 0, 0 } },
		parts = {
			b("Body", 0, 4.9, 2.6, 7.2, 7.2, 11.2), b("Body", 0, 2.7, -5.6, 7.2, 2.8, 5.2), b("Glass", 0, 5.6, -4, 6.8, 3.6, 2.6, 24), b("Trim", 0, 1.15, 0, 7, 0.5, 16.2), b("Accent", 0, 4.1, 2.6, 7.3, 0.9, 11.3), b("Accent", 0, 2.6, -5.6, 7.3, 0.8, 5.3),
			roll("Trim", 0, 1.3, -5.4, 2.6, 7.4), roll("Trim", 0, 1.3, 5, 2.6, 7.4), b("Accent", 0, 6.6, 4.6, 7.34, 0.65, 1.9), b("Accent", 0, 6.6, 4.6, 7.34, 1.9, 0.65), b("Beacon", 0, 8.8, -2, 5, 0.6, 0.9), b("Glow", 2.6, 3, -8.2, 1.2, 0.7, 0.2), b("Glow", -2.6, 3, -8.2, 1.2, 0.7, 0.2),
		},
	},
	Basin = {
		blocks = { { 4.6, 2.6, 2.2, 0, 0 } },
		parts = { b("Body", 0, 2.35, 0.2, 4.6, 0.5, 1.9), b("Trim", 0, 1.2, 0.8, 3.6, 2, 0.4), b("Trim", 0, 6.2, 1.05, 4.2, 3.2, 0.2), b("Glass", 0, 6.2, 0.95, 3.8, 2.8, 0.14), b("Glow", 0, 8, 0.9, 3, 0.2, 0.3) },
	},
}

function Kit.prop(name, base, x, z, turn, accent)
	local cf = base * CFrame.new(x, 0, z) * CFrame.Angles(0, rad(turn or 0), 0)
	local spec = PROPS[name]
	local color = accent or look.accent
	for folder, list in { Walls = spec.walls or {}, Blocks = spec.blocks or {} } do
		for _, c in list do
			local function box(where, height)
				local at = cf * CFrame.new(c[4], height / 2, c[5])
				if c.round then
					solid(where, name, V(height, c[1], c[3]), at * UP, ROUND)
				else
					solid(where, name, V(c[1], height, c[3]), at)
				end
			end
			if folder == "Walls" then
				box("Walls", c[2])
			else
				box("Blocks", BLOCK_HEIGHT)
				if c[2] > 0 then
					box("Shell", c[2])
				end
			end
		end
	end
	if structures:FindFirstChild(name) then
		Kit.place(name, cf, color)
		return
	end
	for _, piece in spec.parts do
		paint(part("Decor", name .. piece[1], piece[3], cf * piece[4], WHITE, nil, piece[2]), piece[1], color)
	end
	if spec.tree then
		local tree = ServerStorage.Templates.Tree:Clone()
		tree.Size *= 11.5 / tree.Size.Y
		tree.CFrame = cf * CFrame.new(0, 4.6 + tree.Size.Y / 2, 0)
		tree.Anchored, tree.CanCollide, tree.CanQuery, tree.CanTouch = true, false, false, false
		tree.Parent = arena.Decor
	end
end

function Kit.light(x, y, z, range, brightness, color)
	local p = part("Decor", "Glow", V(1, 1, 1), CFrame.new(x, y, z), WHITE)
	p.Transparency = 1
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Color, light.Shadows = range, brightness, color or rgb(255, 244, 225), false
	light.Parent = p
end

return Kit
