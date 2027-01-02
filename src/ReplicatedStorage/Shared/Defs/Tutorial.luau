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
	detail: string, -- why it is worth doing, one line under the text
	need: number?, -- times it has to work, 1 when missing
	cue: string?, -- big word in the middle when the disc is about to arrive
}

local Tutorial = {}

Tutorial.STEPS = {
	{ id = "Throw", kind = "Disc", name = "던지기", text = "마우스로 가운데 점을 봇에 맞추고 던지세요", pad = "오른쪽 스틱으로 점을 봇에 맞추고 던지세요", touch = "던지기 버튼을 누른 채 끌어 조준하고 떼세요", detail = "원반으로 상대를 맞히면 1점이에요", botThrows = false },
	{ id = "Bounce", kind = "Disc", name = "벽 튕기기", text = "마우스로 가운데 점을 옆 벽에 맞추고 던지세요", pad = "오른쪽 스틱으로 점을 옆 벽에 맞추고 던지세요", touch = "옆 벽으로 조준해서 던지세요. 튕겨요!", detail = "벽에 튕긴 원반은 숨은 상대도 맞혀요", botThrows = false },
	{ id = "Parry", kind = "Parry", name = "받아치기", text = "몸이 빨개지면 닿기 직전에 받아치세요", detail = "받아친 원반은 더 빨라져서 상대에게 돌아가요", need = 2, cue = "지금 받아쳐요!", botThrows = true },
	{ id = "Dash", kind = "Dash", name = "스킬", text = "움직이면서 대시로 원반을 피하세요", detail = "대시는 기본 스킬! 상점에서 다른 스킬로 바꿔 껴요", cue = "지금 피해요!", botThrows = true },
} :: { Step }

-- The window before the first step (contract 24.3): what the game is and the controls of the device in use.
export type Guide = { mouse: string, touch: string, pad: string, icon: string, name: string }
Tutorial.TITLE = "원반 결투"
Tutorial.ABOUT = "벽에 튕기는 원반 하나로 상대를 맞히는 결투 게임이에요"
Tutorial.LENGTH = "조작을 배우는 1분 튜토리얼이에요. 준비되면 시작을 눌러요"
Tutorial.GUIDE = {
	{ icon = "Disc", name = "던지기", mouse = "좌클릭", touch = "버튼을 누르고 조준, 떼면 던지기", pad = "R2" },
	{ icon = "Parry", name = "받아치기", mouse = "우클릭", touch = "제일 큰 버튼", pad = "L2" },
	{ icon = "Dash", name = "스킬 (기본은 대시)", mouse = "Shift", touch = "던지기 옆 작은 버튼", pad = "B" },
	{ icon = "Target", name = "조준", mouse = "카메라가 저절로 고정돼요. 마우스로 봐요", touch = "화면을 끌어서 봐요", pad = "오른쪽 스틱" },
} :: { Guide }

-- The player attribute TutorialStep: INTRO while that window is open, 0 outside, 1..#STEPS while learning, DONE for the short goodbye.
Tutorial.DONE = #Tutorial.STEPS + 1
Tutorial.INTRO = -1

return Tutorial
