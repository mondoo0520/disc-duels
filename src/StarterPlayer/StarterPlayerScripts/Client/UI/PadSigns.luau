--!strict
-- Signs above the duel pads: mode, people and state. Readable from the spawn, so the mode is the largest line.
-- Text and boxes use Scale only: a billboard sized in studs changes its pixel size with the distance.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PadInfo = require(script:WaitForChild("PadInfo")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any
local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any

local COLOR = Kit.COLOR
local POLL = 0.2
local NOTE_DISTANCE = 60 -- farther away the last line is too small to read
local MAX_DISTANCE = 250 -- not drawn from the arenas
local FULL_SIZE_AT = 24 -- studs: closer than this a sign stops growing on the screen
local MIN_PIXELS = Vector2.new(40, 30) -- added to the size in studs, keeps far signs readable on a phone
type Look = {
	size: Vector2,
	drop: number,
	forward: number?,
	minPixels: Vector2?,
	farHeight: number?, -- one line of this height until the last line can be read
	noteDistance: number?,
}
local LOOK: { [string]: Look } = {
	-- `drop` lowers the sign to the top of the gate below it.
	["1v1"] = { size = Vector2.new(7, 3.4), drop = 0 },
	["2v2"] = { size = Vector2.new(7, 3.4), drop = 0 },
	Bot = { size = Vector2.new(7, 3.4), drop = 2 },
	-- Stands between the spawn and the shop board: small, and in front of its gate instead of above it.
	-- From the spawn it shows one line only, so it stays below the 1v1 signs behind it on every screen.
	Practice = {
		size = Vector2.new(4.8, 2.4),
		drop = 3.9,
		forward = 3,
		minPixels = Vector2.new(14, 14),
		farHeight = 1.25,
		noteDistance = 20,
	},
}

local PadSigns = {}

-- `share` shrinks the part in studs, so a close sign keeps the pixels it had at FULL_SIZE_AT.
local function signSize(look: Look, height: number, share: number): UDim2
	local pixels = look.minPixels or MIN_PIXELS
	return UDim2.new(look.size.X * share, pixels.X, height * share, pixels.Y)
end

local function line(parent: Instance, name: string, y: number, height: number, color: Color3): TextLabel
	return Kit.label(parent, name, Kit.TEXT.Body, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, y),
		Size = UDim2.fromScale(0.92, height),
		TextColor3 = color,
		TextScaled = true,
	})
end

function PadSigns.build(parent: Instance, pad: Model, sign: BasePart)
	local look = LOOK[tostring(pad:GetAttribute("PadMode"))] or LOOK["1v1"]
	local gui = Instance.new("BillboardGui")
	gui.Name = "PadSign_" .. pad.Name
	gui.ResetOnSpawn = false
	gui.Active = false
	gui.LightInfluence = 0
	gui.MaxDistance = MAX_DISTANCE
	gui.SizeOffset = Vector2.new(0, 0.5) -- grows upward, away from the gate
	gui.StudsOffsetWorldSpace = Vector3.new(0, -look.drop, look.forward or 0)
	gui.Adornee = sign

	-- The band is the back plate showing under the front one.
	local band = Kit.make("Frame", gui, { Name = "Band", Size = UDim2.fromScale(1, 1) })
	Kit.round(band, UDim.new(0.1, 0))
	local front = Kit.make("Frame", band, {
		Name = "Front",
		Size = UDim2.fromScale(1, 0.94),
		BackgroundColor3 = COLOR.Base,
	})
	Kit.round(front, UDim.new(0.1, 0))

	local title, detail = PadInfo.names(pad)
	local titleLabel = line(front, "Title", 0.05, 0.42, COLOR.Text)
	titleLabel.Text = title
	local middle = line(front, "Middle", 0.47, 0.27, COLOR.Text)
	middle.Text = detail
	local note = line(front, "Note", 0.75, 0.19, COLOR.Sub)
	gui.Parent = parent
	return {
		gui = gui,
		pad = pad,
		look = look,
		sign = sign,
		band = band,
		title = titleLabel,
		middle = middle,
		note = note,
		detail = detail,
		shownNear = nil :: boolean?,
		height = look.size.Y,
		share = 0,
	}
end

function PadSigns.resize(view: any, eye: Vector3)
	local at = view.sign.Position + view.gui.StudsOffsetWorldSpace
	local share = math.min(1, (at - eye).Magnitude / FULL_SIZE_AT)
	if share ~= view.share then
		view.share = share
		view.gui.Size = signSize(view.look, view.height, share)
	end
end

-- `near`: the last line can be read. The other lines take its place when it is hidden.
function PadSigns.draw(view: any, near: boolean)
	local pad: Model = view.pad
	local state = PadInfo.state(pad)
	local people, slots = PadInfo.people(pad)
	local middle = if view.detail ~= "" then view.detail elseif slots > 1 then string.format("%d/%d", people, slots) else ""
	local note = PadInfo.note(pad)
	-- Without a middle line (practice) the title is alone from afar and shares the plate with the note up close.
	local single = middle == ""
	if view.middle.Text ~= middle then
		view.middle.Text = middle
	end
	if view.note.Text ~= note then
		view.note.Text = note
	end
	if view.shownNear ~= near then
		view.shownNear = near
		local look: Look = view.look
		view.height = if near then look.size.Y else look.farHeight or look.size.Y
		view.gui.Size = signSize(look, view.height, view.share)
		view.note.Visible = near
		view.title.Size = UDim2.fromScale(0.92, if near then 0.42 elseif single then 0.8 else 0.5)
		view.title.Position = UDim2.fromScale(0.5, if single then 0.1 else 0.05)
		view.middle.Position = UDim2.fromScale(0.5, if near then 0.47 else 0.56)
		view.middle.Size = UDim2.fromScale(0.92, if near then 0.27 else 0.36)
		if single then
			view.note.Position = UDim2.fromScale(0.5, 0.58)
			view.note.Size = UDim2.fromScale(0.92, 0.28)
		end
	end
	-- Team colors are for fights. Green means: someone is here, step on.
	view.band.BackgroundColor3 = if state == "Busy"
		then COLOR.Faint
		elseif state == "Idle" then COLOR.Text
		else COLOR.Win
end

local started = false

function PadSigns.start()
	if started then
		return
	end
	started = true
	local parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local pads = PadInfo.folder()
	local views: { [Instance]: any } = {}

	local function add(pad: Instance)
		local sign = pad:WaitForChild("Sign", 30)
		if pad:IsA("Model") and sign and sign:IsA("BasePart") and pad.Parent == pads and not views[pad] then
			views[pad] = PadSigns.build(parent, pad, sign)
		end
	end
	pads.ChildAdded:Connect(add)
	pads.ChildRemoved:Connect(function(pad)
		local view = views[pad]
		if view then
			views[pad] = nil
			view.gui:Destroy()
		end
	end)
	for _, pad in pads:GetChildren() do
		task.spawn(add, pad)
	end

	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if camera and not Arena.current() then
			for _, view in views do
				PadSigns.resize(view, camera.CFrame.Position)
			end
		end
	end)
	while true do
		local camera = Workspace.CurrentCamera
		if camera and not Arena.current() then
			local eye = camera.CFrame.Position
			local mine = PadInfo.standing(Arena.localRoot())
			for pad, view in views do
				-- The sign of my own pad would cover the shop board. The HUD strip says the same.
				view.gui.Enabled = pad ~= mine
				local reach = view.look.noteDistance or NOTE_DISTANCE
				PadSigns.draw(view, (view.sign.Position - eye).Magnitude <= reach)
			end
		end
		task.wait(POLL)
	end
end

return PadSigns
