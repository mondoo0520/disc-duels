--!strict
-- Names of the lobby zones, over the boards on their gates (contract 18.4), for the way there: from the spawn the
-- boards themselves are small. They stay readable from far away and go away close to a gate.
-- Data: parts under Workspace.Lobby.Zones with the attributes Label, Note and Color.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any

local POLL = 0.2
local NEAR = 62 -- studs from the eye: hidden closer than this
local MAX_DISTANCE = 400 -- not drawn from the arenas
-- Studs, so a sign belongs to its gate, plus pixels, so it stays readable far away and on a phone.
local STUDS = Vector2.new(10, 3.5)
local PIXELS = Vector2.new(74, 26)

local ZoneSigns = {}

local function text(parent: Instance, name: string, y: number, height: number, color: Color3): TextLabel
	return Kit.label(parent, name, Kit.TEXT.Body, {
		Position = UDim2.fromScale(0.05, y),
		Size = UDim2.fromScale(0.9, height),
		TextColor3 = color,
		TextScaled = true,
	})
end

function ZoneSigns.build(parent: Instance, zone: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoneSign_" .. zone.Name
	gui.ResetOnSpawn = false
	gui.Active = false
	gui.LightInfluence = 0
	gui.MaxDistance = MAX_DISTANCE
	gui.Adornee = zone
	gui.Size = UDim2.new(STUDS.X, PIXELS.X, STUDS.Y, PIXELS.Y)
	gui.SizeOffset = Vector2.new(0, 0.5) -- stands on its marker, so it never hangs down over the board

	local color = zone:GetAttribute("Color")
	local back = Kit.make("Frame", gui, {
		Name = "Back",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = if typeof(color) == "Color3" then color else Kit.COLOR.Text,
	})
	Kit.round(back, UDim.new(0.2, 0))
	local front = Kit.make("Frame", back, {
		Name = "Front",
		Size = UDim2.fromScale(1, 0.92), -- the zone color shows as a band below
		BackgroundColor3 = Kit.COLOR.Base,
	})
	Kit.round(front, UDim.new(0.2, 0))
	text(front, "Title", 0.06, 0.52, Kit.COLOR.Text).Text = tostring(zone:GetAttribute("Label") or zone.Name)
	text(front, "Note", 0.6, 0.3, Kit.COLOR.Sub).Text = tostring(zone:GetAttribute("Note") or "")

	gui.Parent = parent
	return gui
end

local started = false

function ZoneSigns.start()
	if started then
		return
	end
	started = true
	local parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local zones = Workspace:WaitForChild("Lobby"):WaitForChild("Zones")
	local views: { [BasePart]: BillboardGui } = {}
	local function add(zone: Instance)
		if zone:IsA("BasePart") and not views[zone] then
			views[zone] = ZoneSigns.build(parent, zone)
		end
	end
	zones.ChildAdded:Connect(add)
	for _, zone in zones:GetChildren() do
		add(zone)
	end
	while true do
		local camera = Workspace.CurrentCamera
		local wanted = Arena.current() == nil
		for zone, gui in views do
			if zone.Parent ~= zones then
				views[zone] = nil
				gui:Destroy()
			elseif camera then
				local away = (zone.Position - camera.CFrame.Position) * Vector3.new(1, 0, 1)
				gui.Enabled = wanted and away.Magnitude > NEAR
			end
		end
		task.wait(POLL)
	end
end

return ZoneSigns
