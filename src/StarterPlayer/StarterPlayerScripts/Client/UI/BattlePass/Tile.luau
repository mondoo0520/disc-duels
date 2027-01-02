--!strict
-- The battle pass tile at the right edge of the lobby: the season's main disc, the level, and how many rewards wait.
-- Draws and hands out its button; LobbyHud decides when it is on screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local LongValue = (require :: any)(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LongValue"))
local Model = require(script.Parent:WaitForChild("Model")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT

local Tile = {}

function Tile.build(parent: Instance)
	local button = Kit.make("TextButton", parent, {
		Name = "BattlePassTile",
		Text = "",
		AutoButtonColor = true,
		Visible = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
	})
	Kit.place(button, {
		pc = { 1, 0.5, -24, -40, 168, 184, 1, 0.5 },
		tablet = { 1, 0.5, -14, -40, 132, 146, 1, 0.5 },
		phone = { 1, 0.5, -6, -34, 96, 108, 1, 0.5 },
	})
	Kit.round(button, Kit.RADIUS.Panel)
	Kit.make("UIGradient", button, {
		Rotation = 70,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 120, 84)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(44, 40, 110)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(104, 50, 160)),
		}),
	})
	local line = Kit.stroke(button, Color3.fromRGB(160, 255, 200), 3)
	line.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local level = Kit.label(button, "Level", TEXT.Small, { Position = UDim2.fromScale(0.05, 0.04), Size = UDim2.fromScale(0.9, 0.18), ZIndex = 2 })
	Kit.fit(level, Kit.textSize(TEXT.Body))
	Kit.edge(level)
	local holder = Kit.group(button, "Picture", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.49),
		Size = UDim2.fromScale(0.54, 0.54),
	})
	local disc = Kit.newDiscView(holder)
	local name = Kit.label(button, "Name", TEXT.Body, { Position = UDim2.fromScale(0.04, 0.77), Size = UDim2.fromScale(0.92, 0.19), ZIndex = 2 })
	name.Text = "배틀 패스"
	Kit.fit(name, Kit.textSize(TEXT.Body))
	Kit.edge(name)
	local badge = Kit.make("Frame", button, {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -2, 0, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38),
		BackgroundColor3 = COLOR.Win,
		Visible = false,
		ZIndex = 5,
	})
	Kit.round(badge, UDim.new(0.5, 0))
	Kit.make("UISizeConstraint", badge, { MinSize = Vector2.new(38, 38) })
	local count = Kit.label(badge, "Label", TEXT.Small, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		TextColor3 = COLOR.Base,
		ZIndex = 6,
	})
	Kit.pad(count, 10)

	local player = Players.LocalPlayer
	local waiting = 0
	LongValue.observe(player, "Season", function()
		local view = Model.read(player)
		button.Visible = view ~= nil
		if not view then
			return
		end
		level.Text = `레벨 {view.level}/{Model.LEVELS}`
		local _, item = Model.reward(view.season, "galaxy", Model.LEVELS)
		disc.set(item.look)
		badge.Visible = view.waiting > 0
		count.Text = tostring(view.waiting)
		if view.waiting > waiting then
			Kit.popIn(badge)
		end
		waiting = view.waiting
	end)
	return button
end

return Tile
