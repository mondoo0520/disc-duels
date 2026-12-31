--!nocheck
-- Builds the lobby (contract 18.4): a round plaza with five zones around it. Run in Studio Edit:
--   loadstring(game.ServerStorage.Tools.BuildLobby.Source)()
-- Safe to run again: floor, decor, edge and zone markers are rebuilt, the pads, kiosk, boards and spawn only move.
-- Every zone is laid out in its own frame: x to the right, y up, `out` away from the plaza.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local lobby = workspace.Lobby
local structures = ServerStorage.Templates.Structures

local rgb = Color3.fromRGB
local M = Enum.Material
local PI = math.pi

local STONE, STONE_DARK, INK = rgb(203, 208, 217), rgb(120, 128, 144), rgb(40, 47, 66)
local WHITE, WARM, LEAF, LAWN = rgb(236, 239, 245), rgb(255, 226, 150), rgb(92, 158, 84), rgb(122, 190, 104)
local PLAZA = 64 -- radius
local ISLAND = 150
local PAD_SCALE = 1.3
local SPAWN_Z = 62 -- far enough back to see all five gates

-- angle: degrees from straight ahead, positive to the right. start: distance of the zone from the middle.
local ZONES = {
	Duel1v1 = { top = 39.5, angle = 0, start = 78, half = 33, depth = 58, color = rgb(232, 190, 60), label = "1대1", title = "1대1 결투", note = "사람과 한 판" },
	Duel2v2 = { top = 34.5, angle = 47, start = 70, half = 25, depth = 58, color = rgb(146, 98, 228), label = "2대2", title = "2대2 결투", note = "두 명씩 팀" },
	Bot = { top = 36.5, angle = -47, start = 70, half = 25, depth = 50, color = rgb(30, 160, 150), label = "봇 결투", title = "봇 결투", note = "혼자서 바로" },
	Practice = { top = 36.5, angle = -92, start = 70, half = 25, depth = 48, color = rgb(150, 214, 50), label = "연습장", title = "연습장", note = "받아치기 배우기" },
	Shop = { top = 28, angle = 92, start = 70, half = 25, depth = 52, color = rgb(235, 80, 200), label = "상점", title = "상점", note = "코인으로 꾸미기" },
}

---------------------------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------------------------

local function fresh(name, class)
	local old = lobby:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local folder = Instance.new(class or "Folder")
	folder.Name = name
	return folder
end

local floor, decor, rails, zones = fresh("Floor"), fresh("Decor"), fresh("Rails"), fresh("Zones", "Model")
zones.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for key, value in props or {} do
		p[key] = value
	end
	p.Parent = parent
	return p
end

local GHOST = { CanCollide = false, CanQuery = false, CanTouch = false }
local FLAT = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

-- Standing cylinder. `top` is the height of its upper face.
local function round(parent, name, diameter, height, x, top, z, color, material, props)
	local all = { Shape = Enum.PartType.Cylinder }
	for key, value in props or {} do
		all[key] = value
	end
	local cf = CFrame.new(x, top - height / 2, z) * CFrame.Angles(0, 0, PI / 2)
	return part(parent, name, Vector3.new(height, diameter, diameter), cf, color, material, all)
end

local function collider(parent, size, cf)
	return part(parent, "Collide", size, cf, WHITE, M.Plastic, { Transparency = 1, CanQuery = false, CastShadow = false })
end

local function direction(angle)
	local a = math.rad(angle)
	return Vector3.new(math.sin(a), 0, -math.cos(a))
end

-- Frame of a zone at its start line, looking outward.
local function frameOf(zone)
	local dir = direction(zone.angle)
	return CFrame.lookAlong(dir * zone.start, dir)
end

local function structure(parent, name, scale, cf, colors)
	local model = structures[name]:Clone()
	model:ScaleTo(scale)
	model:PivotTo(cf)
	for role, color in colors or {} do
		if model:FindFirstChild(role) then
			model[role].Color = color
		end
	end
	model.Parent = parent
	return model
end

local treeMesh = ServerStorage.Templates:FindFirstChild("Tree")
assert(treeMesh, "ServerStorage.Templates.Tree is missing")
local random = Random.new(12)

local function tree(x, base, z, height)
	local t = treeMesh:Clone()
	t.Size = treeMesh.Size * (height / treeMesh.Size.Y)
	t.CFrame = CFrame.new(x, base + height / 2, z) * CFrame.Angles(0, random:NextNumber(0, 2 * PI), 0)
	t.Parent = decor
end

-- Board with a title and a note. `cf` looks the way the text faces.
local function board(parent, width, height, cf, zone)
	part(parent, "SignEdge", Vector3.new(width + 1, height + 1, 0.8), cf * CFrame.new(0, 0, 0.3), zone.color, M.SmoothPlastic, GHOST)
	local face = part(parent, "SignFace", Vector3.new(width, height, 0.6), cf, INK, M.SmoothPlastic, GHOST)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.MaxDistance = 260
	local function line(text, y, h, color)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.05, y)
		label.Size = UDim2.fromScale(0.9, h)
		label.FontFace = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = text
		label.Parent = gui
	end
	line(zone.title, 0.06, 0.6, WHITE)
	line(zone.note, 0.68, 0.24, zone.color:Lerp(WHITE, 0.45))
	gui.Parent = face
end

---------------------------------------------------------------------------------------------------
-- Island and plaza
---------------------------------------------------------------------------------------------------

round(floor, "Lawn", ISLAND * 2 - 5, 4, 0, -0.3, 0, LAWN, M.Grass)
round(floor, "PlazaEdge", PLAZA * 2, 3, 0, -0.04, 0, INK, M.SmoothPlastic)
round(floor, "Plaza", PLAZA * 2 - 4, 3, 0, 0, 0, STONE, M.Concrete)
-- The floor picture is the disc of the game.
round(floor, "Emblem", 40, 0.2, 0, 0.1, 0, INK, M.SmoothPlastic, FLAT)
round(floor, "Emblem", 36, 0.2, 0, 0.13, 0, WHITE, M.SmoothPlastic, FLAT)
round(floor, "Emblem", 27, 0.2, 0, 0.16, 0, INK, M.SmoothPlastic, FLAT)
round(floor, "Emblem", 11, 0.2, 0, 0.19, 0, rgb(255, 206, 96), M.SmoothPlastic, FLAT)

local SEGMENTS = 36
for i = 1, SEGMENTS do
	local dir = direction(i * 360 / SEGMENTS)
	local at = CFrame.lookAlong(dir * (ISLAND - 3), dir)
	local width = 2 * ISLAND * math.tan(PI / SEGMENTS) + 0.4
	part(rails, "Curb", Vector3.new(width, 3.2, 3), at * CFrame.new(0, 1, 0), WHITE, M.Concrete)
	part(rails, "CurbTop", Vector3.new(width, 0.4, 3.6), at * CFrame.new(0, 2.8, 0), INK, M.SmoothPlastic, GHOST)
	part(rails, "Barrier", Vector3.new(width, 50, 2), at * CFrame.new(0, 25, 0), WHITE, M.Plastic, { Transparency = 1, CanQuery = false, CastShadow = false })
end

-- Floor strip between two distances from the middle
local function strip(name, angle, from, to, width, top, color, material, props)
	local dir = direction(angle)
	local cf = CFrame.lookAlong(dir * (from + to) / 2, dir) * CFrame.new(0, top - 0.1, 0)
	return part(floor, name, Vector3.new(width, 0.2, to - from), cf, color, material, props or FLAT)
end

strip("Carpet", 180, 20, SPAWN_Z + 8, 14, 0.07, INK, M.SmoothPlastic)
strip("CarpetEdge", 180, 20, SPAWN_Z + 8, 15.6, 0.04, WHITE, M.SmoothPlastic)

---------------------------------------------------------------------------------------------------
-- Zones: floor, border, hedges, way, lamps with banners, gate marker
---------------------------------------------------------------------------------------------------

local function lamp(parent, cf, color)
	round(parent, "LampFoot", 2.4, 1.2, cf.X, 1.2, cf.Z, INK, M.Metal)
	round(parent, "LampPost", 0.8, 15, cf.X, 15.5, cf.Z, INK, M.Metal)
	round(parent, "LampGlow", 2.2, 1.6, cf.X, 17, cf.Z, WARM, M.Neon, GHOST)
	round(parent, "LampCap", 3.6, 0.5, cf.X, 17.5, cf.Z, INK, M.Metal, GHOST)
	part(parent, "Banner", Vector3.new(3.4, 7.5, 0.25), cf * CFrame.new(2.2, 10.5, 0), color, M.Fabric, GHOST)
	part(parent, "BannerMark", Vector3.new(0.3, 1.8, 1.8), cf * CFrame.new(2.2, 11.4, 0) * CFrame.Angles(0, PI / 2, 0), WHITE, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false, CanQuery = false, CanTouch = false })
end

local frames = {}
for name, zone in ZONES do
	local frame = frameOf(zone)
	frames[name] = frame
	local width, depth = zone.half * 2, zone.depth
	local function at(x, y, out)
		return frame * CFrame.new(x, y, -out)
	end
	part(floor, "ZoneFloor", Vector3.new(width, 3, depth), at(0, -1.5, depth / 2), STONE:Lerp(zone.color, 0.22), M.Concrete)
	for _, side in { -1, 1 } do
		part(floor, "ZoneBorder", Vector3.new(1.4, 0.2, depth), at(side * (zone.half - 0.7), -0.03, depth / 2), zone.color, M.SmoothPlastic, FLAT)
		part(decor, "Planter", Vector3.new(3.4, 1.6, depth), at(side * (zone.half + 1.7), 0.5, depth / 2), WHITE, M.Concrete)
		part(decor, "Hedge", Vector3.new(2.6, 2.4, depth - 1), at(side * (zone.half + 1.7), 2.2, depth / 2), LEAF, M.LeafyGrass)
	end
	part(floor, "ZoneBorder", Vector3.new(width, 0.2, 1.4), at(0, -0.02, 0.7), zone.color, M.SmoothPlastic, FLAT)
	part(floor, "ZoneBorder", Vector3.new(width, 0.2, 1.4), at(0, -0.02, depth - 0.7), zone.color, M.SmoothPlastic, FLAT)
	part(decor, "Planter", Vector3.new(width + 6.8, 1.6, 3.4), at(0, 0.5, depth + 1.7), WHITE, M.Concrete)
	part(decor, "Hedge", Vector3.new(width + 5.8, 2.4, 2.6), at(0, 2.2, depth + 1.7), LEAF, M.LeafyGrass)

	strip("Way", zone.angle, PLAZA - 1.2, zone.start + 0.2, 26, -0.05, STONE, M.Concrete, { CastShadow = false })
	strip("CarpetEdge", zone.angle, 20, zone.start, 15.6, 0.04, WHITE, M.SmoothPlastic)
	strip("Carpet", zone.angle, 20, zone.start, 14, 0.07, zone.color, M.SmoothPlastic)
	for _, side in { -1, 1 } do
		local dir = direction(zone.angle)
		local pos = dir * 57 + dir:Cross(Vector3.yAxis) * side * 12
		local cf = CFrame.lookAlong(pos, dir)
		if pos.Z < 5 then -- none between the spawn and a gate
			lamp(decor, if side == 1 then cf else cf * CFrame.Angles(0, PI, 0), zone.color)
		end
	end

	-- On top of the gate, where the sign with its name stands (UI.ZoneSigns).
	local marker = part(zones, name, Vector3.one, at(0, zone.top, 2), zone.color, M.SmoothPlastic, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	marker:SetAttribute("Label", zone.label)
	marker:SetAttribute("Note", zone.note)
	marker:SetAttribute("Color", zone.color)
end

---------------------------------------------------------------------------------------------------
-- Gates: every zone has its own silhouette
---------------------------------------------------------------------------------------------------

local function gateFrame(name)
	return frames[name] * CFrame.new(0, 0, 2)
end
local INWARD = CFrame.Angles(0, PI, 0)

local function target(cf, size, color)
	for ring, tint in { color, WHITE, color } do
		local d = size * (1 - (ring - 1) * 0.33)
		part(decor, "Target", Vector3.new(0.6 + ring * 0.25, d, d), cf * CFrame.Angles(0, PI / 2, 0), tint, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false, CanQuery = false, CanTouch = false })
	end
end

do -- 1v1: two crossed arms
	local cf, zone = gateFrame("Duel1v1"), ZONES.Duel1v1
	structure(decor, "Gate1v1", 3.8, cf * INWARD)
	for _, x in { -15.5, 15.5 } do
		collider(decor, Vector3.new(6, 20, 8), cf * CFrame.new(x, 10, 0))
	end
	board(decor, 19, 7, cf * CFrame.new(0, 20.5, 1) * INWARD, zone)
end

do -- 2v2: twin arches
	local cf, zone = gateFrame("Duel2v2"), ZONES.Duel2v2
	structure(decor, "Gate2v2", 3.2, cf * INWARD)
	for _, x in { -20.5, 0, 20.5 } do
		collider(decor, Vector3.new(4, 20, 3), cf * CFrame.new(x, 10, 0))
	end
	board(decor, 30, 7.4, cf * CFrame.new(0, 29, 1) * INWARD, zone)
end

do -- bots: a gear on two blocks
	local cf, zone = gateFrame("Bot"), ZONES.Bot
	structure(decor, "GateBot", 4, cf * CFrame.new(0, 7, 0) * INWARD, { Body = zone.color, Glow = rgb(150, 255, 235) })
	for _, x in { -16.5, 16.5 } do
		part(decor, "GateBlock", Vector3.new(8.4, 7.4, 10), cf * CFrame.new(x, 3.6, 0), INK, M.Metal)
	end
	board(decor, 24, 7, cf * CFrame.new(0, 31, 3.6) * INWARD, zone)
end

do -- practice: two fins and a row of targets
	local cf, zone = gateFrame("Practice"), ZONES.Practice
	for _, side in { -1, 1 } do
		structure(decor, "Pylon", 2.1, cf * CFrame.new(side * 18, 0, 0) * INWARD, { Glow = zone.color })
		collider(decor, Vector3.new(8, 20, 5), cf * CFrame.new(side * 18, 10, 0))
	end
	part(decor, "GateBeam", Vector3.new(34, 1.6, 1.6), cf * CFrame.new(0, 27, 0), INK, M.Metal, GHOST)
	board(decor, 26, 7.4, cf * CFrame.new(0, 21.6, 1) * INWARD, zone)
	for i, x in { -12, 0, 12 } do
		local size = if i == 2 then 7 else 5
		target(cf * CFrame.new(x, 28 + size / 2, 0), size, zone.color)
	end
end

do -- shop: a market awning
	local cf, zone = gateFrame("Shop"), ZONES.Shop
	for _, side in { -1, 1 } do
		part(decor, "GatePost", Vector3.new(2.4, 21, 2.4), cf * CFrame.new(side * 19, 10.5, 0), WHITE, M.SmoothPlastic)
		part(decor, "GateFoot", Vector3.new(4.4, 1.8, 4.4), cf * CFrame.new(side * 19, 0.9, 0), INK, M.Metal)
	end
	local STRIPES, stripe = 9, 44 / 9
	for i = 1, STRIPES do
		local x = (i - (STRIPES + 1) / 2) * stripe
		local color = if i % 2 == 1 then zone.color else WHITE
		part(decor, "Awning", Vector3.new(stripe, 0.7, 11), cf * CFrame.new(x, 24, 2.5) * CFrame.Angles(math.rad(24), 0, 0), color, M.SmoothPlastic, GHOST)
		part(decor, "AwningEnd", Vector3.new(0.6, stripe, stripe), cf * CFrame.new(x, 21.6, 7.5) * CFrame.Angles(0, PI / 2, 0), color, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false, CanQuery = false, CanTouch = false })
	end
	board(decor, 24, 6.4, cf * CFrame.new(0, 15.6, 1) * INWARD, zone)
end

---------------------------------------------------------------------------------------------------
-- What stands in the zones
---------------------------------------------------------------------------------------------------

local function placePad(name, zoneName, x, out)
	local pad = lobby.Pads[name]
	pad:ScaleTo(PAD_SCALE)
	pad:PivotTo(frames[zoneName] * CFrame.new(x, pad.SideA.Size.Y / 2, -out))
end

for i = 1, 4 do
	placePad("Duel" .. i, "Duel1v1", (i - 2.5) * 15.6, 12)
	lobby.Pads["Duel" .. i]:SetAttribute("Label", "1대1")
end
for i = 1, 2 do
	placePad("Team" .. i, "Duel2v2", (i - 1.5) * 23.6, 12)
	lobby.Pads["Team" .. i]:SetAttribute("Label", "2대2")
	placePad("Bot" .. i, "Bot", (i - 1.5) * 23, 16)
end
placePad("Practice", "Practice", 0, 14)

-- Moves a model so that its Structure stands at `cf`, front along the look of `cf`.
local function placeByStructure(model, scale, cf)
	model:ScaleTo(scale)
	local offset = model.Structure:GetPivot():ToObjectSpace(model:GetPivot())
	model:PivotTo(cf * offset)
end

placeByStructure(lobby.Boards.Leaderboard, 1.89, frames.Duel1v1 * CFrame.new(0, 0, -49) * INWARD)
placeByStructure(lobby.Boards.DailyShop, 1.1, frames.Shop * CFrame.new(0, 0, -45) * INWARD)
placeByStructure(lobby.Shop.Kiosk, 1.5, frames.Shop * CFrame.new(-12, 0.4 * 1.5, -20) * CFrame.Angles(0, math.rad(-25), 0) * INWARD)

-- shop: discs on show, across from the kiosk
for i, tint in { rgb(255, 206, 96), rgb(96, 214, 255), rgb(235, 80, 200) } do
	local at = (frames.Shop * CFrame.new(15 - (i % 2) * 5, 0, -8 - i * 7)).Position
	local height = 3 + (i % 2) * 1.5
	round(decor, "ShowFoot", 6, 0.8, at.X, 0.8, at.Z, INK, M.Metal)
	round(decor, "ShowStand", 4.4, height, at.X, height, at.Z, WHITE, M.SmoothPlastic)
	local tilt = frames.Shop.Rotation * CFrame.Angles(math.rad(58), 0, 0) * CFrame.Angles(0, 0, PI / 2)
	local center = CFrame.new(at + Vector3.new(0, height + 2.6, 0)) * tilt
	local show = Instance.new("Model") -- turned by Client.Controllers.LobbyMotion
	show.Name = "ShowDisc"
	for ring, look in { { 5, INK }, { 4.2, tint }, { 2, INK }, { 1.2, WHITE } } do
		local size = Vector3.new(0.5 + ring * 0.12, look[1], look[1])
		part(show, "Ring", size, center, look[2], M.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false, CanQuery = false, CanTouch = false })
	end
	show.WorldPivot = CFrame.new(center.Position)
	show.Parent = decor
	CollectionService:AddTag(show, "Spin")
end

do -- 2v2: a stand to watch from
	local cf = frames.Duel2v2 * CFrame.new(0, 0, -50)
	structure(decor, "OpenStand", 1.4, cf * INWARD, { Accent = ZONES.Duel2v2.color, Glow = rgb(190, 160, 255) })
	collider(decor, Vector3.new(34, 6, 11), cf * CFrame.new(0, 3, 0))
end

do -- bots: a large helmet
	local cf = frames.Bot * CFrame.new(0, 0, -39)
	local at = cf.Position
	round(decor, "StatueBase", 21, 2.4, at.X, 2.4, at.Z, INK, M.Metal)
	round(decor, "StatueBase", 18, 1.4, at.X, 3.4, at.Z, ZONES.Bot.color, M.SmoothPlastic)
	structure(decor, "BotHelmet", 8, cf * CFrame.new(0, 8.3, 0) * INWARD, { Glow = rgb(150, 255, 235) })
end

-- practice: target boards on posts
for i, spot in { Vector3.new(-15, 9, 34), Vector3.new(-7, 13, 41), Vector3.new(7, 13, 41), Vector3.new(15, 9, 34) } do
	local cf = frames.Practice * CFrame.new(spot.X, 0, -spot.Z)
	local at = cf.Position
	round(decor, "TargetFoot", 4, 1, at.X, 1, at.Z, INK, M.Metal)
	round(decor, "TargetPost", 0.9, spot.Y, at.X, spot.Y, at.Z, INK, M.Metal)
	target(cf * CFrame.new(0, spot.Y, 0.6), if i == 2 or i == 3 then 9 else 7, ZONES.Practice.color)
end

-- Landmark behind the spawn, at the end of its own way
do
	strip("Way", 180, PLAZA - 1.2, 84, 26, -0.05, STONE, M.Concrete, { CastShadow = false })
	round(floor, "LandmarkFloor", 46, 3, 0, -0.02, 100, STONE, M.Concrete)
	structure(decor, "Landmark", 1.8, CFrame.new(0, 0, 100) * INWARD * INWARD)
	collider(decor, Vector3.new(26, 8, 26), CFrame.new(0, 4, 100))
end

---------------------------------------------------------------------------------------------------
-- Spawn, planters, trees
---------------------------------------------------------------------------------------------------

local spawnPart = lobby.Spawn
spawnPart.CFrame = CFrame.new(0, 0.2, SPAWN_Z)
part(decor, "SpawnRim", Vector3.new(12, 0.3, 10), CFrame.new(0, 0.12, SPAWN_Z), INK, M.SmoothPlastic, FLAT)
for row = 0, 1 do
	for _, side in { -1, 1 } do
		local cf = CFrame.new(side * 0.95, 0.42, SPAWN_Z - 1.4 + row * 2) * CFrame.Angles(0, math.rad(-40 * side), 0)
		part(decor, "SpawnArrow", Vector3.new(2.8, 0.1, 0.7), cf, INK, M.SmoothPlastic, FLAT)
	end
end

for _, angle in { -23, 23 } do
	local at = direction(angle) * 55
	round(decor, "TreeRing", 12, 2.2, at.X, 1.8, at.Z, WHITE, M.Concrete)
	round(decor, "TreeBush", 10, 1.6, at.X, 2.8, at.Z, LEAF, M.LeafyGrass)
	tree(at.X, 2.2, at.Z, 17)
end

-- Lawn trees, never on a zone, a way or in front of the plaza
local function isFree(p)
	if p.Magnitude < PLAZA + 9 or math.abs(p.X) < 30 and p.Z > 0 then
		return false
	end
	for name, zone in ZONES do
		local l = frames[name]:PointToObjectSpace(p)
		if math.abs(l.X) < zone.half + 9 and l.Z < 14 and l.Z > -zone.depth - 9 then
			return false
		end
	end
	return true
end
local planted = {}
for _ = 1, 900 do
	if #planted >= 34 then
		break
	end
	local p = direction(random:NextNumber(0, 360)) * random:NextNumber(PLAZA + 9, ISLAND - 11)
	local ok = isFree(p)
	for _, q in planted do
		ok = ok and (p - q).Magnitude > 14
	end
	if ok then
		table.insert(planted, p)
		tree(p.X, -0.3, p.Z, random:NextNumber(13, 22))
	end
end

floor.Parent, decor.Parent, rails.Parent, zones.Parent = lobby, lobby, lobby, lobby

local parts = 0
for _, d in lobby:GetDescendants() do
	parts += if d:IsA("BasePart") then 1 else 0
end
return ("lobby built: %d parts, %d descendants, %d lawn trees"):format(parts, #lobby:GetDescendants(), #planted)
