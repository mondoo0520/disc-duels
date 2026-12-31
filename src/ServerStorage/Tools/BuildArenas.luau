--!nocheck
-- Builds the fighting arenas in ServerStorage.Arenas (contract 20). Run in Studio Edit:
--   loadstring(game.ServerStorage.Tools.BuildArenas.Source)()
-- Open, Pillars and Angles are yards of 160 x 100, Hospital is an indoor map of 320 x 200. Safe to run again: each one is
-- replaced. The small first arena stays as `Practice` (80 x 50), for the practice room and the tutorial.
-- Every map looks the same after a turn of 180 degrees, so both teams get the same ground.

local ServerStorage = game:GetService("ServerStorage")
local Kit = (require)(ServerStorage.Tools.ArenaKit:Clone())

local arenas = ServerStorage.Arenas
local rgb = Color3.fromRGB
local M = Enum.Material
local rad = math.rad
local V = Vector3.new
local WALL, NET = 16, 26 -- outer walls of a yard, and the net over it
local CABLE = rgb(236, 240, 246)

local function both(build)
	build(CFrame.identity, 1)
	build(Kit.TURN, 2)
end

---------------------------------------------------------------------------------------------------
-- Practice: the old small arena
---------------------------------------------------------------------------------------------------

if not arenas:FindFirstChild("Practice") then
	local room = arenas.Open:Clone()
	room.Name = "Practice"
	room.Parent = arenas
end
do
	local room = arenas.Practice
	room:SetAttribute("Enabled", false) -- never drawn for a match
	room:SetAttribute("HalfX", 25)
	room:SetAttribute("HalfZ", 40)
	Kit.edit(room)
	Kit.net(25, 40, WALL, NET, rgb(58, 64, 76), CABLE)
	Kit.close()
end

---------------------------------------------------------------------------------------------------
-- Yards
---------------------------------------------------------------------------------------------------

local HX, HZ = 50, 80
local COVER, PILLAR = 9, 11
local INK, LINE = rgb(58, 64, 76), rgb(214, 218, 224)

local function yard(name, title, look, build)
	look.height, look.skirt = WALL, INK
	Kit.open(name, { title = title, halfX = HX, halfZ = HZ, weight = 1, enabled = true, look = look })
	Kit.decor("Apron", V(HX * 2 + 60, 1, HZ * 2 + 60), CFrame.new(0, -0.55, 0), look.floor, M.Concrete)
	for x = -2, 2 do
		for z = -3, 3 do
			if (x + z) % 2 == 0 then
				Kit.patch(CFrame.identity, x * 20, z * 20, 19.8, 19.8, look.panel, 0, M.Concrete)
			end
		end
	end
	Kit.patch(CFrame.identity, 0, 0, HX * 2, 0.6, LINE, 1)
	Kit.spot(CFrame.identity, 0, 0, 20, LINE, 2)
	Kit.spot(CFrame.identity, 0, 0, 18.6, look.panel, 3)
	both(function(base, side)
		Kit.row("OuterWest" .. side, base, "Z", -HX - 1, -HZ - 2, HZ + 2)
		Kit.row("OuterSouth" .. side, base, "X", -HZ - 1, -HX, HX)
		for i = -3, 3 do
			Kit.decor("Rib", V(0.5, 7.4, 1), base * CFrame.new(-HX + 0.2, 11.4, i * 22), look.rib)
		end
		for i = -2, 2 do
			Kit.decor("Rib", V(1, 7.4, 0.5), base * CFrame.new(i * 20, 11.4, -HZ + 0.2), look.rib)
		end
		for i = -1.5, 1.5 do -- one per piece of the wall, they fade together
			Kit.decor("RibBase", V(0.6, 0.5, HZ / 2), base * CFrame.new(-HX + 0.2, 7.5, i * HZ / 2), look.rib)
		end
		for i = -1, 1 do
			Kit.decor("RibBase", V(HX * 2 / 3, 0.5, 0.6), base * CFrame.new(i * HX * 2 / 3, 7.5, -HZ + 0.2), look.rib)
		end
		Kit.patch(base, 0, -56, HX * 2, 0.6, LINE, 1)
		Kit.spawn(base, if side == 1 then "Spawn1" else "Spawn2", -14, -66)
		Kit.spawn(base, if side == 1 then "Spawn3" else "Spawn4", 14, -66)
		build(base, side)
	end)
	Kit.net(HX, HZ, WALL, NET, INK, CABLE)
	for _, x in { -30, 30 } do
		for _, z in { -50, 0, 50 } do
			Kit.light(x, 13, z, 40, 0.5)
		end
	end
	return Kit.close()
end

-- A low wall. `turn` is degrees from the X axis.
local function cover(name, base, side, x, z, length, turn)
	Kit.wall(name .. side, base * CFrame.new(x, 0, z) * CFrame.Angles(0, rad(turn or 0), 0), length, COVER, true)
end

-- A short wall on a deck at the side of a yard, towards the middle.
local function parapet(name, base, side, x, y, z, length)
	Kit.wall(name .. side, base * CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), length, 4.6, true)
end

-- A stage in the middle, a terrace with two ramps along each side.
yard("Open", "너른 경기장", {
	wall = rgb(186, 184, 178), inner = rgb(120, 124, 134), floor = rgb(128, 132, 140), panel = rgb(138, 142, 150), rib = rgb(160, 158, 152), accent = rgb(226, 186, 52),
}, function(base, side)
	cover("CoverBack", base, side, 0, -50, 26)
	cover("CoverMid", base, side, 0, -19, 24)
	cover("CoverLeft", base, side, -30, -34, 18, 65)
	cover("CoverRight", base, side, 30, -34, 18, -65)
	cover("CoverFlank", base, side, -29, 0, 18, 90)
	Kit.deck("Terrace" .. side, base, -44, 0, 12, 36, 6)
	Kit.ramp("TerraceRampNear" .. side, base, -44, -18, 0, 12, 15, 6)
	Kit.ramp("TerraceRampFar" .. side, base, -44, 18, 180, 12, 15, 6)
	parapet("TerraceWall", base, side, -39, 6, 0, 10)
	if side == 1 then
		Kit.deck("Stage", base, 0, 0, 22, 12, 4.5)
		Kit.spot(base * CFrame.new(0, 4.5, 0), 0, 0, 9, LINE, 4)
	end
	Kit.ramp("StageRamp" .. side, base, -11, 0, 90, 8, 11, 4.5)
	cover("CoverEdge", base, side, -43, -58, 14)
	Kit.spawn(base, "Duel" .. side, 0, -62)
	Kit.place("OpenStand", base * CFrame.new(-56.4, 12, -28) * CFrame.Angles(0, -math.pi / 2, 0))
	Kit.place("OpenStand", base * CFrame.new(-56.4, 12, 28) * CFrame.Angles(0, -math.pi / 2, 0))
	Kit.place("OpenTower", CFrame.lookAt((base * CFrame.new(-59, 0, -89)).Position, Vector3.zero))
	Kit.place("OpenTower", CFrame.lookAt((base * CFrame.new(59, 0, -89)).Position, Vector3.zero))
end)

local function pillar(name, base, x, z, width)
	Kit.pillar(name, base, x, z, width, PILLAR)
	Kit.place("PillarCrown", base * CFrame.new(x, PILLAR, z), nil, width / 4.6)
end

-- A round step around the middle pillar, a terrace at each side.
local pillars = yard("Pillars", "기둥 경기장", {
	wall = rgb(178, 188, 184), inner = rgb(206, 200, 188), floor = rgb(122, 132, 132), panel = rgb(132, 143, 142), rib = rgb(204, 206, 198), accent = rgb(62, 196, 112),
}, function(base, side)
	if side == 1 then
		pillar("PillarCenter", base, 0, 0, 12)
		Kit.podium("Podium", base, 0, 0, 27, 3.6)
	end
	Kit.ramp("PodiumRamp" .. side, base, -12.9, 0, 90, 7, 9, 3.6)
	Kit.deck("Terrace" .. side, base, -44, 0, 12, 20, 6)
	Kit.ramp("TerraceRampNear" .. side, base, -44, -10, 0, 12, 15, 6)
	Kit.ramp("TerraceRampFar" .. side, base, -44, 10, 180, 12, 15, 6)
	parapet("TerraceWall", base, side, -39, 6, 0, 8)
	pillar("PillarInnerWest" .. side, base, -16, -18, 8)
	pillar("PillarInnerEast" .. side, base, 16, -18, 8)
	pillar("PillarSide" .. side, base, -30, 0, 7)
	pillar("PillarMid" .. side, base, 0, -36, 9)
	pillar("PillarWingWest" .. side, base, -34, -32, 7)
	pillar("PillarWingEast" .. side, base, 34, -32, 7)
	pillar("PillarBackWest" .. side, base, -20, -52, 6)
	pillar("PillarBackEast" .. side, base, 20, -52, 6)
	pillar("PillarCorner" .. side, base, -41, -58, 5)
	pillar("PillarCornerEast" .. side, base, 41, -58, 5)
	Kit.spawn(base, "Duel" .. side, 0, -54)
	Kit.place("PillarArch", CFrame.lookAt((base * CFrame.new(-58, 0, -88)).Position, Vector3.zero))
	Kit.place("PillarArch", CFrame.lookAt((base * CFrame.new(58, 0, -88)).Position, Vector3.zero))
end)

local function slant(name, base, side, x, z, length, turn)
	cover(name, base, side, x, z, length, turn)
	for _, at in { -length / 4, length / 4 } do
		Kit.place("AngleCap", base * CFrame.new(x, COVER, z) * CFrame.Angles(0, rad(turn), 0) * CFrame.new(at, 0, 0), nil, 0.875)
	end
end

-- A deck on the left of each team, a loose ramp on each side of the middle: discs that hit it go up.
yard("Angles", "수정 경기장", {
	wall = rgb(182, 180, 194), inner = rgb(112, 110, 130), floor = rgb(128, 128, 142), panel = rgb(137, 137, 152), rib = rgb(150, 146, 168), accent = rgb(146, 98, 228),
}, function(base, side)
	if side == 1 then
		slant("SlantCenter", base, "", 0, 0, 20, 45)
	end
	slant("SlantInnerWest", base, side, -20, -20, 18, 45)
	slant("SlantInnerEast", base, side, 20, -20, 18, -45)
	slant("SlantMid", base, side, 0, -42, 18, -45)
	slant("SlantOuterWest", base, side, -36, -42, 16, -45)
	slant("SlantOuterEast", base, side, 36, -42, 16, 45)
	local function tall(name, x, z, length, turn)
		local cf = base * CFrame.new(x, 0, z) * CFrame.Angles(0, rad(turn), 0)
		Kit.wall(name .. side, cf, length, WALL)
		Kit.netWall(cf, length, WALL, NET, CABLE)
	end
	tall("CornerWest", -HX + 7.39, -HZ + 7.39, 24, 45)
	tall("CornerEast", HX - 7.39, -HZ + 7.39, 24, -45)
	tall("WedgeNear", -HX + 6, -6.36, 20, -45)
	tall("WedgeFar", -HX + 6, 6.36, 20, 45)
	Kit.deck("Deck" .. side, base, -44, -26, 12, 16, 6)
	Kit.ramp("DeckRamp" .. side, base, -46, -34, 0, 8, 15, 6)
	parapet("DeckWall", base, side, -39, 6, -26, 8)
	Kit.ramp("Kicker" .. side, base, -19, 0, 90, 10, 12, 5)
	Kit.spawn(base, "Duel" .. side, 0, -60)
	Kit.place("AngleShard", CFrame.lookAt((base * CFrame.new(-59, 0, -88)).Position, Vector3.zero))
	Kit.place("AngleShard", CFrame.lookAt((base * CFrame.new(59, 0, -88)).Position, Vector3.zero))
end)

---------------------------------------------------------------------------------------------------
-- Hospital: three lanes from one emergency room to the other. The hall runs down the middle past the garden, a chain of
-- wards runs beside it, and an outer corridor runs along the windows. Corridors never give one long free line.
-- Raised walkways stand in the garden and along the windows, a loading dock in the storeroom.
---------------------------------------------------------------------------------------------------

local X, Z, H = 100, 160, 18
local MINT, YELLOW, VIOLET, TEAL, GREEN = rgb(64, 178, 146), rgb(226, 178, 62), rgb(142, 112, 206), rgb(58, 140, 150), rgb(110, 168, 84)
local FLOOR, PALE = rgb(158, 172, 178), rgb(176, 186, 188)

Kit.open("Hospital", {
	title = "병원", halfX = X, halfZ = Z, weight = 2, enabled = true,
	look = {
		wall = rgb(232, 236, 234), inner = rgb(190, 206, 204), floor = FLOOR, floorMaterial = M.CeramicTiles, wallMaterial = M.SmoothPlastic, accent = MINT, dado = rgb(158, 206, 190), skirt = rgb(70, 92, 98),
		height = H, indoor = true, panel = PALE, deckMaterial = M.SmoothPlastic,
	},
})

local function floorOf(base, x1, x2, z1, z2, color, lift)
	Kit.patch(base, (x1 + x2) / 2, (z1 + z2) / 2, x2 - x1, z2 - z1, color, lift or 1, if lift then nil else M.CeramicTiles)
end

local function jut(name, base, axis, at, from, to)
	Kit.row(name, base, axis, at, from, to)
end

local function window(base, x, z, turn)
	local cf = base * CFrame.new(x, 8.6, z) * CFrame.Angles(0, rad(turn), 0)
	Kit.decor("WindowFrame", V(13, 7.4, 0.3), cf, Kit.WHITE)
	Kit.decor("WindowPane", V(12, 6.4, 0.4), cf, rgb(206, 226, 232), M.Neon)
	Kit.decor("WindowBar", V(0.4, 6.6, 0.5), cf, Kit.WHITE)
end

local function lamp(base, x, z, long)
	Kit.decor("CeilingLamp", if long then V(4, 0.3, 12) else V(12, 0.3, 4), base * CFrame.new(x, H - 0.1, z), rgb(255, 248, 232), M.Neon)
end

local function hanging(base, x, z, turn, text, color)
	local cf = base * CFrame.new(x, 14, z) * CFrame.Angles(0, rad(turn), 0)
	Kit.sign(cf, text, color, 13)
	for _, side in { -4.6, 4.6 } do
		Kit.decor("SignRod", V(0.2, 2.8, 0.2), cf * CFrame.new(side, 2.6, 0), Kit.INK)
	end
end

both(function(base, side)
	local own, other = if side == 1 then "A" else "B", if side == 1 then "B" else "A"

	-- Shell
	Kit.row("OuterWest" .. side, base, "Z", -X - 1, -Z - 2, Z + 2)
	Kit.row("OuterSouth" .. side, base, "X", -Z - 1, -X, X)

	-- Lengthwise walls: the whole west side here, the turned copy is the east side
	Kit.row("Hall" .. side, base, "Z", -35, -104, 104, {
		{ at = -80, text = "병동 " .. own, color = YELLOW }, { at = -48 }, { at = -18, text = "수술실 " .. own, color = TEAL }, { at = 48 },
		{ at = 66, text = "영상실 " .. other, color = VIOLET },
	})
	Kit.row("Lane" .. side, base, "Z", -79, -104, 104, {
		{ at = -94, text = "병동 " .. own, color = YELLOW }, { at = -48 }, { at = 6, text = "수술실 " .. own, color = TEAL }, { at = 48 },
		{ at = 78, text = "영상실 " .. other, color = VIOLET },
	})

	-- Crosswise walls
	Kit.row("Front" .. side, base, "X", -121, -X, X, {
		{ at = -82, text = "약국", color = GREEN }, { at = -22, text = "응급실", color = MINT }, { at = 22, text = "응급실", color = MINT }, { at = 82, text = "자재실", color = GREEN },
	})
	Kit.row("RowWard" .. side, base, "X", -103, -78, -36, { { at = -50, text = "병동 " .. own, color = YELLOW } })
	Kit.row("RowHall" .. side, base, "X", -103, -34, 34, { { at = -18, text = "대기실", color = MINT }, { at = 18, text = "대기실", color = MINT } })
	Kit.row("RowScan" .. side, base, "X", -103, 36, 78, { { at = 58, text = "영상실 " .. own, color = VIOLET } })
	Kit.row("BackWard" .. side, base, "X", -55, -78, -36, { { at = -66, text = "병동 " .. own, color = YELLOW } })
	Kit.row("BackHall" .. side, base, "X", -55, -34, 34, { { at = 0, width = 16, text = "중앙 정원", color = GREEN } })
	Kit.row("BackScan" .. side, base, "X", -55, 36, 78, { { at = 46, text = "영상실 " .. own, color = VIOLET } })
	Kit.row("NearWest" .. side, base, "X", -41, -78, -36, { { at = -50, text = "수술실 " .. own, color = TEAL } })
	Kit.row("NearHall" .. side, base, "X", -41, -34, 34, { { at = -27, width = 14 }, { at = 27, width = 14 } })
	Kit.row("NearEast" .. side, base, "X", -41, 36, 78, { { at = 64, text = "수술실 " .. other, color = TEAL } })

	-- Emergency room with the seats of a 2v2, pharmacy on one side, stores on the other
	Kit.row("BayWest" .. side, base, "Z", -61, -Z, -122, { { at = -141, text = "약국", color = GREEN } })
	Kit.row("BayEast" .. side, base, "Z", 61, -Z, -122, { { at = -141, text = "자재실", color = GREEN } })
	floorOf(base, -60, 60, -Z, -122, PALE)
	floorOf(base, -X, -62, -Z, -122, rgb(150, 178, 140))
	floorOf(base, 62, X, -Z, -122, rgb(160, 168, 136))
	Kit.spawn(base, if side == 1 then "Spawn1" else "Spawn2", -20, -146)
	Kit.spawn(base, if side == 1 then "Spawn3" else "Spawn4", 20, -146)
	Kit.prop("Ambulance", base, 0, -154, 90, MINT)
	Kit.prop("Counter", base, 0, -132, 0)
	for _, s in { -1, 1 } do
		Kit.prop("Curtain", base, s * 48.5, -154.8, 90)
		Kit.prop("Bed", base, s * 43.5, -155.6, 180)
		Kit.prop("Bed", base, s * 54, -155.6, 180)
		Kit.prop("Monitor", base, s * 57.6, -152.8, 180)
		Kit.column("BayColumn" .. (if s < 0 then "West" else "East") .. side, base, s * 40, -134, 4)
		Kit.prop("Bench", base, s * 52, -124.6, 0)
	end
	Kit.prop("Shelf", base, -84, -136, 0, GREEN)
	Kit.prop("Shelf", base, -84, -148, 0, GREEN)
	Kit.prop("Locker", base, -70, -158.7, 180, GREEN)
	Kit.deck("Dock" .. side, base, 91, -153, 18, 14, 5)
	Kit.ramp("DockRamp" .. side, base, 86.5, -146, 180, 9, 12, 5)
	Kit.prop("Crates", base, 96, -138, 12, YELLOW)
	Kit.prop("Crates", base, 74, -153, -8, GREEN)
	Kit.prop("Crates", base * CFrame.new(0, 5, 0), 96, -156, 0, MINT)

	-- Cross corridor behind the emergency room
	jut("CrossWest" .. side, base, "Z", -66, -120, -113)
	jut("CrossMid" .. side, base, "Z", 0, -120, -113)
	jut("CrossEast" .. side, base, "Z", 66, -120, -113)
	jut("CrossHallWest" .. side, base, "Z", -35, -111, -104)
	jut("CrossHallEast" .. side, base, "Z", 35, -111, -104)
	Kit.prop("Plant", base, -97, -117)
	Kit.prop("Plant", base, 97, -117)
	Kit.prop("Wheelchair", base, 41, -117, 30)

	-- Waiting hall. A 1v1 starts here
	floorOf(base, -34, 34, -102, -56, PALE)
	Kit.spawn(base, "Duel" .. side, 0, -80)
	Kit.prop("Counter", base, 0, -93, 0)
	Kit.column("HallColumnWest" .. side, base, -15, -78, 4)
	Kit.column("HallColumnEast" .. side, base, 15, -78, 4)
	Kit.prop("Vending", base, -32.4, -99.5, -90)
	Kit.prop("Vending", base, -32.4, -95, -90, YELLOW)
	Kit.prop("Vending", base, 32.4, -88, 90, YELLOW)
	Kit.prop("Bench", base, -20, -66, 180)
	Kit.prop("Bench", base, 20, -66, 180)
	Kit.prop("Plant", base, -31.5, -59)
	Kit.prop("Plant", base, 31.5, -58.5)
	hanging(base, 0, -68, 0, "↑ 중앙 정원", GREEN)

	-- Ward: beds between curtains, a screen wall in the middle
	floorOf(base, -78, -36, -102, -56, rgb(206, 186, 134))
	Kit.prop("Curtain", base, -73, -86.8, 0, YELLOW)
	Kit.prop("Bed", base, -73.8, -82, 90, YELLOW)
	Kit.prop("Curtain", base, -73, -77, 0, YELLOW)
	Kit.prop("Bed", base, -73.8, -72, 90, YELLOW)
	Kit.prop("Curtain", base, -73, -67.2, 0, YELLOW)
	Kit.prop("Monitor", base, -76.6, -79.4, 90)
	Kit.prop("Bed", base, -40.2, -97, -90, YELLOW)
	Kit.prop("Monitor", base, -37.6, -93.6, -90)
	Kit.prop("Bed", base, -40.2, -69.4, -90, YELLOW)
	Kit.prop("Curtain", base, -41, -64.4, 0, YELLOW)
	Kit.prop("Bed", base, -40.2, -59.6, -90, YELLOW)
	jut("WardScreen" .. side, base, "Z", -57, -89, -71)

	-- Imaging
	floorOf(base, 36, 78, -102, -56, rgb(170, 156, 200))
	Kit.prop("Scanner", base, 64, -64, 0, VIOLET)
	jut("ScanScreen" .. side, base, "X", -88, 36, 52)
	Kit.prop("Locker", base, 37.3, -98, -90, VIOLET)
	Kit.prop("Locker", base, 37.3, -92.2, -90, VIOLET)
	Kit.prop("Shelf", base, 76.6, -94.8, 90, VIOLET)
	Kit.prop("Monitor", base, 57, -72)
	Kit.column("ScanColumn" .. side, base, 50, -72, 4)

	-- Connector between the rooms
	Kit.prop("Plant", base, -76, -51.6)
	Kit.prop("Wheelchair", base, 72, -44.5, 100)

	-- Operating rooms
	floorOf(base, -78, -36, -40, 40, rgb(132, 178, 184))
	jut("SurgeryScreen" .. side, base, "X", -4, -68, -46)
	Kit.prop("OpTable", base, -58, -22, 0, TEAL)
	Kit.prop("OpLamp", base, -58, -22)
	Kit.prop("Monitor", base, -53, -26, 0)
	Kit.prop("OpTable", base, -58, 22, 180, TEAL)
	Kit.prop("OpLamp", base, -58, 22, 180)
	Kit.prop("Monitor", base, -63, 25, 180)
	Kit.prop("Locker", base, -76.7, -34, -90, TEAL)
	Kit.prop("Locker", base, -76.7, -28.2, -90, TEAL)
	Kit.prop("Basin", base, -37.2, -33, 90)
	Kit.prop("Shelf", base, -37.4, 14, 90, TEAL)
	Kit.prop("Crates", base, -74.3, 32, 0, TEAL)
	Kit.prop("Curtain", base, -46, 34.8, 90, TEAL)

	-- Garden court
	floorOf(base, -34, 34, -40, 0, rgb(160, 184, 146))
	Kit.column("CourtColumnWest" .. side, base, -21, -23, 4)
	Kit.column("CourtColumnEast" .. side, base, 21, -23, 4)
	Kit.prop("Bench", base, 0, -38.4, 180, GREEN)
	Kit.prop("Vending", base, 32.4, -33, 90, GREEN)
	Kit.deck("CourtDeck" .. side, base, -29.5, 3, 9, 22, 6)
	Kit.ramp("CourtRamp" .. side, base, -29.5, 14, 180, 9, 14, 6)

	-- Outer corridor along the windows
	jut("LaneOuterA" .. side, base, "X", -70, -X, -89)
	jut("LaneInnerA" .. side, base, "X", -24, -91, -80)
	jut("LaneOuterB" .. side, base, "X", 26, -X, -89)
	jut("LaneInnerB" .. side, base, "X", 62, -91, -80)
	Kit.prop("Bench", base, -98.4, -52, 90, YELLOW)
	Kit.prop("Bed", base, -97.8, -38, 0)
	Kit.deck("Walkway" .. side, base, -95.5, -3, 9, 18, 6)
	Kit.ramp("WalkwayRampNear" .. side, base, -95.5, -12, 0, 9, 14, 6)
	Kit.ramp("WalkwayRampFar" .. side, base, -95.5, 6, 180, 9, 14, 6)
	Kit.prop("Wheelchair", base, -82.6, -34, 200)
	Kit.prop("Vending", base, -98.4, 44, -90, YELLOW)
	Kit.prop("Plant", base, -82, 34)
	Kit.prop("Bench", base, -98.4, 84, 90)
	hanging(base, -90, -110, 0, "외래 복도", YELLOW)

	-- Lines on the floor show the way like in a real one
	floorOf(base, -90.4, -89.6, -110, 110, YELLOW, 2)
	floorOf(base, -90, 90, -112.4, -111.6, MINT, 2)
	floorOf(base, -89.6, 89.6, -48.4, -47.6, VIOLET, 2)

	for _, z in { -132, -96, -58, -14, 12, 52, 100, 136 } do
		window(base, -X + 0.05, z, 90)
	end
	for _, x in { -78, -26, 26, 82 } do
		window(base, x, -Z + 0.05, 0)
	end
	for _, z in { -96, -58, -36, 0, 40, 76 } do
		lamp(base, -90, z, true)
	end
	for _, x in { -82, -50, -18, 18, 50, 82 } do
		lamp(base, x, -112)
	end
	for _, x in { -84, -36, 0, 36, 84 } do
		lamp(base, x, -141)
	end
	for _, at in { { 0, -93 }, { -18, -72 }, { 18, -72 }, { -57, -92 }, { -57, -66 }, { 57, -92 }, { 57, -66 }, { 0, -48 }, { -57, -48 }, { 57, -48 }, { -57, -12 }, { -57, 12 }, { -57, 34 }, { -57, -34 }, { -18, -12 }, { 18, -12 }, { 0, -30 } } do
		lamp(base, at[1], at[2])
	end
end)

Kit.prop("Garden", CFrame.identity, 0, 0, 0, GREEN)
Kit.ceiling(X * 2 + 4, Z * 2 + 4, H, Kit.WHITE)
Kit.close()

local report = {}
for _, template in arenas:GetChildren() do
	table.insert(report, `{template.Name}: {#template:GetDescendants()} instances, {#template.Walls:GetChildren()} walls`)
end
return table.concat(report, "\n")
