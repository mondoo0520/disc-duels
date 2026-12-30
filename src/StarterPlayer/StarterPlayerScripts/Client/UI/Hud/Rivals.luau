--!strict
-- Arrows that say where the opponents are: over the head while it is in view, through walls too, else on a ring
-- around the crosshair, in the direction to turn. Everybody sees them, so hiding is no way to win and a hidden
-- opponent can be hit off a wall.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any

local COUNT = 2
local SIZE = 38
local HEAD = Vector3.new(0, 3.7, 0) -- from the root to just above the name tag
local RING = 0.27 -- radius, share of the screen height
local EDGE = 0.04 -- share of the screen near the edge that counts as out of view

local Rivals = {}

-- Place on the screen in pixels, the turn of the arrow in degrees, and whether the point itself is in view.
-- `spot` is relative to the camera (+X right, -Z ahead), `point` its place on the screen.
function Rivals.place(spot: Vector3, point: Vector2, screen: Vector2): (Vector2, number, boolean)
	local edge = screen * EDGE
	if
		spot.Z < 0
		and point.X > edge.X
		and point.X < screen.X - edge.X
		and point.Y > edge.Y
		and point.Y < screen.Y - edge.Y
	then
		return point, 0, true
	end
	local flat = Vector2.new(spot.X, spot.Z)
	local way = if flat.Magnitude > 1e-3 then flat.Unit else Vector2.yAxis
	return screen / 2 + way * screen.Y * RING, math.deg(math.atan2(-way.X, way.Y)), false
end

-- `gui` covers the whole viewport. Returns the function that names the opponents to point at.
function Rivals.build(gui: ScreenGui): (roots: { BasePart }) -> ()
	local arrows: { any } = {}
	for i = 1, COUNT do
		local arrow = Kit.icon(gui, "Down", {
			Name = "Rival" .. i,
			Visible = false,
			Size = UDim2.fromOffset(SIZE, SIZE),
		})
		Kit.tint(arrow, Kit.COLOR.Enemy)
		arrows[i] = arrow
	end
	local shown: { BasePart } = {}

	-- After the camera of this frame, so an arrow never trails behind its head.
	RunService:BindToRenderStep("DiscDuelsRivals", Enum.RenderPriority.Last.Value, function()
		local camera = Workspace.CurrentCamera
		for i, arrow in arrows do
			local root = shown[i]
			if not camera or not root or not root:IsDescendantOf(Workspace) then
				arrow.Visible = false
				continue
			end
			local head = root.Position + HEAD
			local point = camera:WorldToViewportPoint(head)
			local place: any, turn, inView = Rivals.place(
				camera.CFrame:PointToObjectSpace(head),
				Vector2.new(point.X, point.Y),
				camera.ViewportSize
			)
			place /= Kit.scale() -- the screens of the kit are scaled
			arrow.AnchorPoint = Vector2.new(0.5, if inView then 1 else 0.5)
			arrow.Position = UDim2.fromOffset(place.X, place.Y)
			arrow.Rotation = turn
			arrow.Visible = true
		end
	end)
	return function(roots: { BasePart })
		shown = roots
	end
end

return Rivals
