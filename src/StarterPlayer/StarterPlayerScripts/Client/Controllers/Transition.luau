--!strict
-- Covers the trips between the lobby and an arena with the loading screen of ReplicatedFirst.
-- Closes as soon as the place is ready, and after LONGEST at the latest.

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")

local Arena = require(script.Parent:WaitForChild("Arena")) :: any

local REASON = "trip"
local SHORTEST = 0.7
local LONGEST = 1.5
local NEAR = 60 -- studs from the arena's exit point to count as back in the lobby

-- Arena templates by name: what players read, and one line under it.
local ARENAS: { [string]: { name: string, line: string } } = {
	Open = { name = "너른 경기장", line = "양옆 단상을 먼저 잡아 보세요" },
	Pillars = { name = "기둥 경기장", line = "기둥 사이로 튕겨 보세요" },
	Angles = { name = "수정 경기장", line = "비스듬한 벽이 원반을 꺾어요" },
	Hospital = { name = "병원", line = "문 뒤와 모퉁이를 조심하세요" },
}
local PRACTICE = { name = "연습장", line = "마음껏 던져 보세요" }
local TUTORIAL = { name = "연습장", line = "1분이면 다 배워요" }
local LOBBY = { name = "로비", line = "다음 판도 바로 할 수 있어요" }
local OTHER = { name = "경기장", line = "원반을 들고 가는 중" }

local Transition = {}
local started = false

local function textsOf(match: Instance): { name: string, line: string }
	if match:GetAttribute("Tutorial") == true then
		return TUTORIAL
	elseif match:GetAttribute("Mode") == "Practice" then
		return PRACTICE
	end
	local name = match:GetAttribute("ArenaName")
	return if type(name) == "string" then ARENAS[name] or OTHER else OTHER
end

function Transition.start()
	if started then
		return
	end
	started = true
	local LoadingScreen = (require :: any)(ReplicatedFirst:WaitForChild("LoadingScreen"))

	local inside = false
	local moving = false
	local movedAt = 0
	local exitPos: Vector3? = nil

	local function begin(texts: { name: string, line: string })
		moving = true
		movedAt = os.clock()
		LoadingScreen.show(REASON, texts.name, texts.line, LONGEST)
	end

	local function isThere(match: Instance?): boolean
		local root = Arena.localRoot()
		if not root then
			return false
		end
		if inside then
			return match ~= nil and match:GetAttribute("Phase") ~= "Loading"
		end
		return match == nil and (exitPos == nil or (root.Position - exitPos).Magnitude <= NEAR)
	end

	RunService.RenderStepped:Connect(function()
		local match = Arena.current()
		local now = match ~= nil and match:GetAttribute("Phase") ~= "Closing"
		if match then
			local exit = match:GetAttribute("ExitPos")
			exitPos = if typeof(exit) == "Vector3" then exit else nil
		end
		if now ~= inside then
			inside = now
			begin(if now and match then textsOf(match) else LOBBY)
		elseif moving and os.clock() - movedAt >= SHORTEST and isThere(match) then
			moving = false
			LoadingScreen.hide(REASON)
		end
	end)
end

return Transition
