--!nocheck
-- Turns the two imported Blender sets into one Model per structure, styles them, and puts copies on
-- the placeholder spots (parts whose name starts with PH_). Run in Studio Edit with execute_luau after
-- the two uploaded models sit under ServerStorage.DD_Import. Safe to run again while the placeholders
-- are still there (REMOVE_PLACEHOLDERS = false): it removes what it placed before and builds it again.
-- Look at the result first, then run once more with REMOVE_PLACEHOLDERS = true. After that the gates,
-- landmark and pylons have no spots left, so a later run would drop them.
-- Run on 2026-12-30: lobby asset 88524621598647, arena asset 86420276208801.
--
-- Blender side: 1 unit = 1 stud, Z up, a structure faces -Y. Every mesh is named <Model>__<Role> and
-- four marker cubes per file (REF?__O, __X, __Y, __Z, 10 units apart) give the import's real transform.

local ServerStorage = game:GetService("ServerStorage")
local REMOVE_PLACEHOLDERS = false

local import = ServerStorage:FindFirstChild("DD_Import")
assert(import, "ServerStorage.DD_Import is missing")

local log = {}
local function note(text)
	table.insert(log, text)
end

-- Grid cell of each structure's origin in the Blender file
local CELLS = {
	Kiosk = { 0, 0 }, ShopBoard = { 40, 0 }, RankBoard = { 80, 0 }, Gate1v1 = { 120, 0 }, Gate2v2 = { 160, 0 },
	GateBot = { 0, 70 }, GatePractice = { 40, 70 }, Landmark = { 80, 70 }, Pylon = { 120, 70 },
	OpenTower = { 0, 200 }, OpenStand = { 40, 200 }, PillarCrown = { 80, 200 }, PillarArch = { 120, 200 },
	AngleShard = { 0, 270 }, AngleCap = { 40, 270 }, BotHelmet = { 80, 270 },
}
local REF_ORIGIN = { REFL = Vector3.new(-30, 0, 0), REFA = Vector3.new(-30, 200, 0) }

local rgb = Color3.fromRGB
local M = Enum.Material
local WHITE, DARK, WARM = rgb(228, 232, 240), rgb(44, 50, 70), rgb(255, 236, 190)

-- role -> { color, material, transparency }
local BASE = {
	Body = { WHITE, M.SmoothPlastic },
	Trim = { DARK, M.Metal },
	Accent = { rgb(200, 200, 210), M.SmoothPlastic },
	Glow = { WARM, M.Neon },
}
-- Accent colours stay away from the two team colours and the threat colour (contract 14.12).
local STYLE = {
	Kiosk = { Accent = { rgb(235, 80, 200), M.SmoothPlastic }, Glow = { rgb(255, 214, 120), M.Neon } },
	ShopBoard = { Accent = { rgb(235, 80, 200), M.SmoothPlastic }, Glow = { rgb(255, 214, 120), M.Neon } },
	RankBoard = { Accent = { rgb(240, 190, 60), M.Metal }, Glow = { rgb(255, 226, 140), M.Neon } },
	Gate1v1 = { Accent = { rgb(232, 190, 60), M.SmoothPlastic }, Glow = { rgb(255, 214, 90), M.Neon } },
	Gate2v2 = { Accent = { rgb(146, 98, 228), M.SmoothPlastic }, Glow = { rgb(176, 136, 255), M.Neon } },
	GateBot = { Body = { rgb(86, 176, 120), M.SmoothPlastic }, Glow = { rgb(120, 255, 170), M.Neon } },
	GatePractice = { Accent = { rgb(60, 200, 150), M.SmoothPlastic }, Glow = { rgb(110, 240, 170), M.Neon } },
	Landmark = {
		Accent = { rgb(36, 42, 64), M.Metal },
		Trim = { WHITE, M.SmoothPlastic },
		Glow = { rgb(255, 206, 96), M.Neon },
		Ribbon = { rgb(70, 210, 150), M.SmoothPlastic },
	},
	Pylon = { Glow = { rgb(110, 240, 170), M.Neon } },
	OpenTower = { Body = { rgb(86, 92, 108), M.Metal }, Accent = { rgb(232, 190, 60), M.SmoothPlastic }, Glow = { rgb(255, 244, 214), M.Neon } },
	OpenStand = { Body = { rgb(196, 198, 204), M.Concrete }, Accent = { rgb(232, 190, 60), M.SmoothPlastic }, Glow = { rgb(255, 214, 90), M.Neon } },
	PillarCrown = { Body = { rgb(178, 188, 184), M.Plaster }, Accent = { rgb(70, 200, 120), M.SmoothPlastic }, Glow = { rgb(120, 255, 170), M.Neon } },
	PillarArch = { Body = { rgb(172, 180, 178), M.Slate }, Trim = { rgb(120, 128, 126), M.Slate }, Accent = { rgb(70, 200, 120), M.SmoothPlastic }, Glow = { rgb(120, 255, 170), M.Neon } },
	AngleShard = { Body = { rgb(72, 70, 92), M.Slate }, Accent = { rgb(146, 98, 228), M.Glass, 0.15 }, Glow = { rgb(190, 150, 255), M.Neon } },
	AngleCap = { Body = { rgb(60, 58, 84), M.Metal }, Glow = { rgb(176, 136, 255), M.Neon } },
	BotHelmet = { Body = { rgb(198, 202, 212), M.SmoothPlastic }, Accent = { rgb(150, 154, 166), M.SmoothPlastic }, Glow = { rgb(255, 244, 214), M.Neon } },
}

---------------------------------------------------------------------------------------------------
-- 1. Templates: one Model per structure, pivot at its origin, looking where the structure faces
---------------------------------------------------------------------------------------------------

local templatesFolder = ServerStorage.Templates:FindFirstChild("Structures")
if templatesFolder then
	templatesFolder:Destroy()
end
templatesFolder = Instance.new("Folder")
templatesFolder.Name = "Structures"

local templates = {}

for _, container in import:GetChildren() do
	local refs, refTag, groups = {}, nil, {}
	for _, d in container:GetDescendants() do
		if d:IsA("BasePart") then
			local modelName, role = d.Name:match("^(%w+)__(%w+)$")
			if modelName and modelName:sub(1, 3) == "REF" then
				refs[role] = d
				refTag = modelName
			elseif modelName then
				groups[modelName] = groups[modelName] or {}
				groups[modelName][role] = d
			end
		end
	end
	assert(refs.O and refs.X and refs.Y and refs.Z, container.Name .. ": reference markers are missing")
	local o = refs.O.Position
	local ex, ey, ez = (refs.X.Position - o) / 10, (refs.Y.Position - o) / 10, (refs.Z.Position - o) / 10
	local scale = ex.Magnitude
	local handed = ex:Cross(ey):Dot(ez)
	note(("%s: import scale %.4f, handedness %s"):format(container.Name, scale, handed > 0 and "kept" or "MIRRORED"))
	local origin = REF_ORIGIN[refTag]

	for modelName, roles in groups do
		local cell = CELLS[modelName]
		assert(cell, "no cell for " .. modelName)
		local p = Vector3.new(cell[1], cell[2], 0) - origin
		local anchor = o + ex * p.X + ey * p.Y + ez * p.Z
		local model = Instance.new("Model")
		model.Name = modelName
		for role, part in roles do
			local copy = part:Clone()
			local style = (STYLE[modelName] and STYLE[modelName][role]) or BASE[role] or BASE.Body
			copy.Name = role
			copy.Color = style[1]
			copy.Material = style[2]
			copy.Transparency = style[3] or 0
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.CastShadow = role == "Body" or role == "Accent"
			copy.Parent = model
		end
		model.WorldPivot = CFrame.fromMatrix(anchor, -ex.Unit, ez.Unit)
		model.Parent = workspace -- scaling works on a model in the world
		if math.abs(scale - 1) > 0.001 then
			model:ScaleTo(1 / scale)
		end
		model.Parent = templatesFolder
		templates[modelName] = model
	end
end
templatesFolder.Parent = ServerStorage.Templates

local missing = {}
for name in CELLS do
	if not templates[name] then
		table.insert(missing, name)
	end
end
assert(#missing == 0, "missing structures: " .. table.concat(missing, ", "))

---------------------------------------------------------------------------------------------------
-- 2. Helpers
---------------------------------------------------------------------------------------------------

local function flat(v)
	return Vector3.new(v.X, 0, v.Z).Unit
end

local function facing(pos, dir)
	return CFrame.lookAt(pos, pos + dir)
end

local function clearPlaced(root)
	for _, d in root:GetDescendants() do
		if d:GetAttribute("DDStructure") then
			d:Destroy()
		end
	end
end

-- boxes: { sizeX, sizeY, sizeZ, x, y, z } in Blender units around the structure's origin.
-- Players bump into these; the meshes themselves never collide.
local function addBoxes(model, cf, boxes)
	for i, b in boxes do
		local box = Instance.new("Part")
		box.Name = "Collide" .. i
		box.Size = Vector3.new(b[1], b[3], b[2])
		box.CFrame = cf * CFrame.new(-b[4], b[6], b[5])
		box.Transparency = 1
		box.Anchored = true
		box.CanCollide = true
		box.CanTouch = false
		box.CastShadow = false
		box.Parent = model
	end
end

local function place(name, parent, cf, options)
	options = options or {}
	local model = templates[name]:Clone()
	if options.scale then
		model.Parent = workspace
		model:ScaleTo(model:GetScale() * options.scale)
	end
	model:PivotTo(cf)
	model.Name = options.name or name
	model:SetAttribute("DDStructure", name)
	if options.boxes then
		addBoxes(model, cf, options.boxes)
	end
	model.Parent = parent
	return model
end

local function removePlaceholders(root)
	if not REMOVE_PLACEHOLDERS then
		return "kept"
	end
	local n = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.Name:sub(1, 3) == "PH_" then
			d:Destroy()
			n += 1
		end
	end
	return n
end

---------------------------------------------------------------------------------------------------
-- 3. Lobby
---------------------------------------------------------------------------------------------------

local lobby = workspace.Lobby
clearPlaced(lobby)
local Z = Vector3.new(0, 0, 1)

-- Kiosk: stands on its step; the step grows 2 studs to the back so the mast has ground under it
do
	local kiosk = lobby.Shop.Kiosk
	for partName, size in { Base = Vector3.new(9.6, 0.3, 10), BaseLight = Vector3.new(9.0, 0.1, 9.4), Step = Vector3.new(8.6, 0.4, 9) } do
		local part = kiosk:FindFirstChild(partName)
		if part then
			part.Size = Vector3.new(part.Size.X, part.Size.Y, size.Z)
			part.Position = Vector3.new(part.Position.X, part.Position.Y, -17)
		end
	end
	place("Kiosk", kiosk, facing(Vector3.new(-24.5, 0.4, -16.1), Z), {
		name = "Structure",
		boxes = { { 9.4, 3.4, 3.2, 0, -1.5, 1.6 }, { 3.0, 1.6, 6.4, 0, 3.4, 3.2 } },
	})
end

-- Daily shop board: the screen part stays where it is; the frame is built around it
do
	local board = lobby.Boards.DailyShop
	for _, partName in { "Foot", "FootLight" } do
		local part = board:FindFirstChild(partName)
		if part and not part:GetAttribute("DDWidened") then -- once only, so a second run does not widen it again
			part.Size = Vector3.new(part.Size.X + 5.5, part.Size.Y, part.Size.Z)
			part:SetAttribute("DDWidened", true)
		end
	end
	place("ShopBoard", board, facing(Vector3.new(0, 0, -48.5), Z), {
		name = "Structure",
		boxes = { { 25.3, 4.0, 1.6, 0.15, 0, 0.8 }, { 3.0, 1.6, 28, -10.4, -0.6, 15 }, { 3.2, 1.6, 26, 10.6, -0.6, 14 } },
	})
end

-- Leaderboard: follows the screen part's own facing
do
	local board = lobby.Boards.Leaderboard
	local screen = board.Screen
	local look = flat(screen.CFrame.LookVector)
	local spawn = lobby:FindFirstChildWhichIsA("SpawnLocation", true)
	local spawnPos = if spawn then spawn.Position else Vector3.new(0, 0, 20)
	if look:Dot(flat(spawnPos - screen.Position)) < 0 then
		look = -look
		note("Leaderboard screen faces away from the spawn; used the opposite direction")
	end
	local pos = screen.Position - look * 0.4
	place("RankBoard", board, facing(Vector3.new(pos.X, 0, pos.Z), look), {
		name = "Structure",
		boxes = { { 16.4, 1.4, 14, 0, 0.5, 7 }, { 4, 3, 3.2, 0, -2.6, 1.6 }, { 4, 3, 2.3, -4, -2.6, 1.15 }, { 4, 3, 1.6, 4, -2.6, 0.8 } },
	})
end

-- Pad gates
local GATES = {
	["1v1"] = { "Gate1v1", { { 2.4, 3, 3, -3.9, 0, 1.5 }, { 2.4, 3, 3, 3.9, 0, 1.5 } } },
	["2v2"] = { "Gate2v2", { { 1.4, 1.4, 4.2, -6.4, 0, 2.1 }, { 2.2, 1.4, 4.2, 0, 0, 2.1 }, { 1.4, 1.4, 4.2, 6.4, 0, 2.1 } } },
	Bot = { "GateBot", { { 10.3, 1.4, 5, 0, 0, 2.5 } } },
	Practice = { "GatePractice", nil },
}
for _, pad in lobby.Pads:GetChildren() do
	local spot = pad:FindFirstChild("PH_PadSign")
	local gate = GATES[pad:GetAttribute("PadMode")]
	if spot and gate then
		local mode = pad:GetAttribute("PadMode")
		-- duel gates stand between the two plates; bot and practice signs stand behind the plate and face the spawn
		local dir = if mode == "Bot" or mode == "Practice" then Z else flat(spot.CFrame.LookVector)
		place(gate[1], pad, facing(Vector3.new(spot.Position.X, 0, spot.Position.Z), dir), { name = "Gate", boxes = gate[2] })
	else
		note("pad " .. pad.Name .. ": no placeholder or unknown mode")
	end
end

-- Landmark and edge pylons
do
	local decor = lobby.Decor
	local spot = decor:FindFirstChild("PH_Landmark")
	local base = decor:FindFirstChild("LandmarkBase")
	local ground = 0
	if base then
		-- The base is a cylinder lying on its side axis, so its height is not Size.Y: take the world-space top.
		local cf, s = base.CFrame, base.Size
		ground = base.Position.Y + (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
		note(("LandmarkBase size %s top %.2f"):format(tostring(base.Size), ground))
	end
	if spot then
		place("Landmark", decor, facing(Vector3.new(spot.Position.X, ground, spot.Position.Z), Z), {
			boxes = { { 13, 13, 3, 0, 0, 1.5 } },
		})
	end
	for _, d in decor:GetChildren() do
		if d.Name:match("^PH_EdgeColumn") then
			place("Pylon", decor, facing(Vector3.new(d.Position.X, 0, d.Position.Z), flat(d.CFrame.LookVector)), {
				name = "Pylon" .. d.Name:match("%d+$"),
				boxes = { { 2.6, 1.6, 15, 0, 0, 7.5 } },
			})
		end
	end
end
note("lobby placeholders removed: " .. tostring(removePlaceholders(lobby)))

---------------------------------------------------------------------------------------------------
-- 4. Arenas: decoration only, above the wall tops or outside the walls. Walls and floor stay as they are.
---------------------------------------------------------------------------------------------------

local arenas = ServerStorage.Arenas
local function towardCentre(pos)
	return flat(-pos)
end

local function corners(decor)
	local list = {}
	for _, d in decor:GetChildren() do
		if d.Name:match("^PH_Corner") then
			table.insert(list, Vector3.new(d.Position.X, 0, d.Position.Z))
		end
	end
	return list
end

do -- Open: floodlight towers on the corners, stands looking over the long walls
	local decor = arenas.Open.Decor
	clearPlaced(arenas.Open)
	for i, pos in corners(decor) do
		place("OpenTower", decor, facing(pos, towardCentre(pos)), { name = "Tower" .. i })
	end
	for i, side in { -1, 1 } do
		local pos = Vector3.new(side * 31.4, 12, 0)
		place("OpenStand", decor, facing(pos, Vector3.new(-side, 0, 0)), { name = "Stand" .. i })
	end
end

do -- Pillars: a crown on every pillar, broken arches on the corners
	local arena = arenas.Pillars
	local decor = arena.Decor
	clearPlaced(arena)
	local i = 0
	for _, wall in arena.Walls:GetChildren() do
		if wall:IsA("Part") and wall.Shape == Enum.PartType.Cylinder then
			i += 1
			local top = wall.Position.Y + wall.Size.X / 2
			local crown = place("PillarCrown", decor, CFrame.new(wall.Position.X, top, wall.Position.Z) * CFrame.Angles(0, math.rad(37 * i), 0), {
				name = "Crown" .. i,
				scale = wall.Size.Y / 4.6,
			})
			crown.Body.Color = wall.Color
			crown.Body.Material = wall.Material
		end
	end
	for j, pos in corners(decor) do
		place("PillarArch", decor, facing(pos, towardCentre(pos)), { name = "Arch" .. j })
	end
end

do -- Angles: crystal clusters on the corners, saw-tooth caps on the slanted walls
	local arena = arenas.Angles
	local decor = arena.Decor
	clearPlaced(arena)
	for j, pos in corners(decor) do
		place("AngleShard", decor, facing(pos, towardCentre(pos)) * CFrame.Angles(0, math.rad(40 * j), 0), { name = "Shard" .. j })
	end
	local k = 0
	for _, d in decor:GetChildren() do
		if d.Name:match("^PH_Top_") then
			local length = d.Size.X
			local count = math.max(1, math.floor(length / 8 + 0.5))
			local each = length / count
			local base = Vector3.new(d.Position.X, d.Position.Y - d.Size.Y / 2, d.Position.Z)
			for n = 1, count do
				k += 1
				local offset = (n - (count + 1) / 2) * each
				local pos = base + d.CFrame.RightVector * offset
				place("AngleCap", decor, facing(pos, flat(d.CFrame.LookVector)), { name = "Cap" .. k, scale = each / 8 })
			end
		end
	end
end

for _, arena in arenas:GetChildren() do
	note(arena.Name .. " placeholders removed: " .. tostring(removePlaceholders(arena)))
end

---------------------------------------------------------------------------------------------------
-- 5. Bot helmet: welded to the head, never anchored
---------------------------------------------------------------------------------------------------

do
	local bot = ServerStorage.Templates.Bot
	for _, d in bot:GetChildren() do
		if d:GetAttribute("DDStructure") then
			d:Destroy()
		end
	end
	local head = bot:FindFirstChild("Head")
	local helmet = templates.BotHelmet:Clone()
	helmet:PivotTo(facing(head.Position, flat(head.CFrame.LookVector)))
	local names = { Body = "HelmetShell", Trim = "HelmetTrim", Glow = "HelmetVisor", Accent = "Accent" }
	for _, part in helmet:GetChildren() do
		part.Name = names[part.Name] or part.Name
		part.Anchored = false
		part.Massless = true
		part.CastShadow = false
		part:SetAttribute("DDStructure", "BotHelmet")
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = part
		weld.Parent = part
		part.Parent = bot
	end
	helmet:Destroy()
	note("bot placeholders removed: " .. tostring(removePlaceholders(bot)))
end

---------------------------------------------------------------------------------------------------
-- 6. Counts
---------------------------------------------------------------------------------------------------

local function count(root)
	local parts, meshes = 0, 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			if d:IsA("MeshPart") then
				meshes += 1
			end
		end
	end
	return parts, meshes
end
for _, root in { lobby, arenas.Open, arenas.Pillars, arenas.Angles, ServerStorage.Templates.Bot } do
	local parts, meshes = count(root)
	note(("%s: parts %d (meshes %d)"):format(root.Name, parts, meshes))
end

return table.concat(log, "\n")
