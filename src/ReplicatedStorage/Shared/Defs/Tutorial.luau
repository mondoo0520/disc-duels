--!strict
-- Steps of the tutorial, in order (contract 19.3). TutorialService decides when a step is done; UI.Tutorial shows the texts.

export type Step = {
	id: string, -- also the step name of the "Tutorial" funnel
	kind: "Disc" | "Parry" | "Dash", -- icon and key on the guide
	name: string,
	text: string, -- one line
	touch: string?, -- the same on a phone, where it is done differently
	pad: string?, -- and with a gamepad
	botThrows: boolean,
}

local Tutorial = {}

Tutorial.STEPS = {
	{ id = "Throw", kind = "Disc", name = "던지기", text = "마우스로 가운데 점을 봇에 맞추고 던지세요", pad = "오른쪽 스틱으로 점을 봇에 맞추고 던지세요", touch = "던지기 버튼을 누른 채 끌어 조준하고 떼세요", botThrows = false },
	{ id = "Bounce", kind = "Disc", name = "벽 튕기기", text = "마우스로 가운데 점을 옆 벽에 맞추고 던지세요", pad = "오른쪽 스틱으로 점을 옆 벽에 맞추고 던지세요", touch = "옆 벽으로 조준해서 던지세요. 튕겨요!", botThrows = false },
	{ id = "Parry", kind = "Parry", name = "받아치기", text = "몸이 빨개지면 닿기 직전에 받아치세요", botThrows = true },
	{ id = "Dash", kind = "Dash", name = "대시", text = "움직이면서 대시로 원반을 피하세요", botThrows = true },
} :: { Step }

-- The player attribute TutorialStep: 0 outside, 1..#STEPS while learning, DONE for the short goodbye.
Tutorial.DONE = #Tutorial.STEPS + 1

return Tutorial
