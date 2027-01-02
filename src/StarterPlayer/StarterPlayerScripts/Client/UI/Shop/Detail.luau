--!strict
-- Large view of the picked cosmetic: picture, name, rarity, and the one button that buys or wears it.

local Kit = require(script.Parent.Parent:WaitForChild("Kit")) :: any
local Model = require(script.Parent:WaitForChild("Model")) :: any

local COLOR = Kit.COLOR
local TEXT = Kit.TEXT
local NAME_HEIGHT = 36
local NOTE_HEIGHT = 26
local GAPS = { -- above the name, above the note, above the button
	pc = { 16, 6, 14 },
	tablet = { 14, 4, 12 },
	phone = { 8, 2, 6 },
}

local Detail = {}

function Detail.new(parent: Instance, onAct: () -> (), onPasses: () -> ())
	local frame = Kit.group(parent, "Detail")
	local show = Kit.make("Frame", frame, { Name = "Show", BackgroundColor3 = COLOR.Picture })
	Kit.round(show, Kit.RADIUS.Card)
	local holder = Kit.group(show, "Picture", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})

	local nameRow = Kit.group(frame, "NameRow")
	local name = Kit.label(nameRow, "Name", TEXT.Strong, {
		Size = UDim2.new(1, -84, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local rarity = Kit.newRarity(nameRow, TEXT.Small)
	rarity.frame.AnchorPoint = Vector2.new(1, 0.5)
	rarity.frame.Position = UDim2.fromScale(1, 0.5)

	local note = Kit.label(frame, "Note", TEXT.Small, {
		FontFace = Kit.FONT_SUB,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local act = Kit.newButton(frame, "Act", "", "Off", "Coin")
	local coin = act.button:FindFirstChild("Icon", true) :: GuiObject
	local packs = Kit.newButton(frame, "Packs", "", "Off")
	act.onPress(onAct)
	packs.onPress(onPasses)

	local short = false
	-- Stacked from the bottom up; the picture takes what is left.
	local function arrange()
		local class = Kit.device()
		local gaps = (GAPS :: any)[class]
		local height = Kit.touch(56)
		local bottom = 0
		local function put(object: GuiObject, tall: number, gap: number)
			object.AnchorPoint = Vector2.new(0, 1)
			object.Position = UDim2.new(0, 0, 1, -bottom)
			object.Size = UDim2.new(1, 0, 0, tall)
			bottom += tall + gap
		end
		packs.button.Visible = short and class == "pc" -- no room on the others
		if packs.button.Visible then
			put(packs.button, height, 8)
		end
		put(act.button, height, gaps[3])
		put(note, NOTE_HEIGHT, gaps[2])
		put(nameRow, NAME_HEIGHT, gaps[1])
		show.Size = UDim2.new(1, 0, 1, -bottom)
		local margin = if class == "phone" then 10 else 24
		holder.Size = UDim2.new(1, -margin * 2, 1, -margin * 2)
	end
	Kit.onLayout(frame, arrange)

	-- What a skill does, under its picture.
	local about = Kit.label(show, "About", TEXT.Body, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -28, 0, 56),
		FontFace = Kit.FONT_SUB,
		TextWrapped = true,
		Visible = false,
		ZIndex = 3,
	})
	Kit.fit(about, Kit.textSize(TEXT.Body))

	local MAKE = {
		Disc = Kit.newDiscView,
		Trail = Kit.newTrailPicture,
		KO = Kit.newKoPicture,
		Skill = Kit.newSkillPicture,
		Emote = Kit.newDancer,
	}
	local pictures: { [string]: any } = {}
	local shown: any = nil

	return {
		frame = frame,
		button = act.button,
		render = function(item: any, action: any)
			if item ~= shown then
				shown = item
				if not pictures[item.kind] then
					pictures[item.kind] = (MAKE :: any)[item.kind](holder)
				end
				for kind, picture in pictures do
					picture.frame.Visible = kind == item.kind
				end
				pictures[item.kind].set(item.look)
				about.Visible = item.look.text ~= nil
				about.Text = item.look.text or ""
				name.Text = item.name
				rarity.set(item.rarity)
			end
			act.set(action.text, action.style)
			coin.Visible = action.coin
			note.Text = action.note
			note.TextColor3 = if action.short then COLOR.Lose else COLOR.Sub
			if action.short then
				if Model.packsReady() then
					packs.set("코인 묶음 보기", "Second")
				else
					packs.set("코인 묶음 · " .. Kit.SOON, "Off")
				end
			end
			if short ~= action.short then
				short = action.short
				arrange()
			end
		end,
		turn = function(angle: number)
			if pictures.Disc then
				pictures.Disc.turn(angle)
			end
		end,
	}
end

return Detail
