--!strict
-- A title over the head of everybody in the lobby: VIP, and how often somebody was reborn. Gone while I am in a match.

local Players = game:GetService("Players")

local Arena = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Arena")) :: any

local POLL = 0.25
local DISTANCE = 70
local GOLD = Color3.fromRGB(255, 214, 92)
local VIOLET = Color3.fromRGB(214, 160, 255)

local Titles = {}

local started = false
local tags: { [Player]: { gui: BillboardGui, label: TextLabel } } = {}

function Titles.text(vip: boolean, rebirth: number): string
	local parts = {}
	if vip then
		table.insert(parts, "VIP")
	end
	if rebirth > 0 then
		table.insert(parts, `환생 {rebirth}`)
	end
	return table.concat(parts, " · ")
end

local function newTag(): { gui: BillboardGui, label: TextLabel }
	local gui = Instance.new("BillboardGui")
	gui.Name = "Title"
	gui.Size = UDim2.fromScale(5, 0.65)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = DISTANCE
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.fromEnum(Enum.Font.BuilderSansExtraBold)
	label.TextScaled = true
	label.Parent = gui
	local line = Instance.new("UIStroke")
	line.Thickness = 2
	line.Color = Color3.fromRGB(20, 24, 34)
	line.Parent = label
	return { gui = gui, label = label }
end

local function update(player: Player, hidden: boolean)
	local rebirth = player:GetAttribute("Rebirth")
	local text = if hidden
		then ""
		else Titles.text(player:GetAttribute("PassVip") == true, if type(rebirth) == "number" then rebirth else 0)
	local root = player.Character and player.Character:FindFirstChild("Head")
	local tag = tags[player]
	if text == "" or not root then
		if tag then
			tag.gui.Enabled = false
		end
		return
	end
	if not tag then
		tag = newTag()
		tags[player] = tag
		tag.gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
	tag.gui.Adornee = root :: BasePart
	tag.gui.Enabled = true
	tag.label.Text = text
	tag.label.TextColor3 = if player:GetAttribute("PassVip") == true then GOLD else VIOLET
end

function Titles.start()
	if started then
		return
	end
	started = true
	Players.PlayerRemoving:Connect(function(player: Player)
		local tag = tags[player]
		if tag then
			tag.gui:Destroy()
			tags[player] = nil
		end
	end)
	while true do
		local hidden = Arena.current() ~= nil
		for _, player in Players:GetPlayers() do
			update(player, hidden)
		end
		task.wait(POLL)
	end
end

return Titles
