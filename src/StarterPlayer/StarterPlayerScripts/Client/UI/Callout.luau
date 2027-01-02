--!strict
-- "튕겨냄!" in large letters. The one who parried and the one whose disc came back both get it on their screen;
-- everybody else sees it over the head of the one who parried.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Effects = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Effects")) :: any
local Kit = require(script.Parent:WaitForChild("Kit")) :: any

local GOLD = Color3.fromRGB(255, 222, 70)
local HOLD = 0.65
local FADE = 0.25
local CHAIN = 5 -- seconds in which the next parry counts as one more in a row
local POP = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local OUT = TweenInfo.new(FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local Callout = {}

local started = false

-- Title and second line.
function Callout.text(mine: boolean, chain: number): (string, string)
	if mine then
		return "튕겨냄!", if chain > 1 then `{chain}연속!` else ""
	end
	return "상대가 튕겨냄!", if chain > 1 then `{chain}연속 · 원반이 돌아와요` else "원반이 돌아와요"
end

function Callout.build(parent: Instance)
	local gui = Kit.newScreen("Callout", 12)
	local group = Kit.make("CanvasGroup", gui, { Name = "Group", BackgroundTransparency = 1, Visible = false })
	Kit.place(group, {
		pc = { 0.5, 0.27, 0, 0, 900, 230, 0.5, 0.5 },
		tablet = { 0.5, 0.27, 0, 0, 640, 170, 0.5, 0.5 },
		phone = { 0.5, 0.29, 0, 0, 440, 120, 0.5, 0.5 },
	})
	local pop = Kit.make("UIScale", group, { Name = "Pop" })
	local function line(name: string, size: number, y: number, height: number): TextLabel
		local label = Kit.label(group, name, size, {
			Position = UDim2.fromScale(0.04, y),
			Size = UDim2.fromScale(0.92, height),
		})
		Kit.edge(label).Thickness = 6
		Kit.fit(label, 200)
		return label
	end
	local title = line("Title", 100, 0.03, 0.64)
	local sub = line("Sub", 40, 0.68, 0.28)
	gui.Parent = parent
	local shown = 0
	return {
		gui = gui,
		show = function(text: string, note: string, color: Color3)
			shown += 1
			local mine = shown
			title.Text, sub.Text = text, note
			title.TextColor3 = color
			group.Visible = true
			group.GroupTransparency = 0
			group.Rotation = if mine % 2 == 0 then 3 else -3
			pop.Scale = 1.9
			TweenService:Create(pop, POP, { Scale = 1 }):Play()
			task.delay(HOLD, function()
				if shown ~= mine then
					return
				end
				TweenService:Create(group, OUT, { GroupTransparency = 1 }):Play()
				task.delay(FADE, function()
					if shown == mine then
						group.Visible = false
					end
				end)
			end)
		end,
	}
end

-- Over the head of `character`, in the world.
local function overHead(character: Instance, color: Color3)
	local head = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if not head or not head:IsA("BasePart") then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "ParryCall"
	board.Adornee = head
	board.AlwaysOnTop = true
	board.Size = UDim2.new(6, 60, 1.6, 16)
	board.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	board.ResetOnSpawn = false
	local label = Kit.label(board, "Label", 60, { TextColor3 = color, TextScaled = true })
	label.Text = "튕겨냄!"
	Kit.edge(label)
	board.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	TweenService:Create(board, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {
		StudsOffsetWorldSpace = Vector3.new(0, 5, 0),
	}):Play()
	task.delay(0.85, board.Destroy, board)
end

function Callout.start()
	if started then
		return
	end
	started = true
	local refs = Callout.build(Players.LocalPlayer:WaitForChild("PlayerGui"))
	local last: { [boolean]: number } = { [true] = -math.huge, [false] = -math.huge }
	local chain: { [boolean]: number } = { [true] = 0, [false] = 0 }
	Effects.onParry(function(mine: boolean, involved: boolean, character: Instance?, color: Color3)
		if not mine and character then
			overHead(character, color)
		end
		if not (mine or involved) then
			return
		end
		local now = os.clock()
		chain[mine] = if now - last[mine] < CHAIN then chain[mine] + 1 else 1
		last[mine] = now
		local title, note = Callout.text(mine, chain[mine])
		refs.show(title, note, if mine then GOLD else Kit.COLOR.Threat)
	end)
end

return Callout
