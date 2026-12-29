--!strict
-- Match sounds on the Audio API: positional voices for the fight, a flat voice for the countdown.
-- 3D sounds are heard through the listener that SoundService.DefaultListenerLocation (Camera) creates.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Arena = require(script.Parent.Arena)

type SoundDef = {
	asset: string, -- "" keeps the call site silent
	volume: number,
	from: number, -- skips the silence at the start of the file
	to: number,
	voices: number,
	flat: boolean?,
}

local SOUNDS: { [string]: SoundDef } = {
	Throw = { asset = "rbxassetid://9125920179", volume = 1.6, from = 0.12, to = 0.7, voices = 3 },
	Bounce = { asset = "rbxassetid://9118168612", volume = 0.9, from = 0.17, to = 0.8, voices = 5 },
	Parry = { asset = "rbxassetid://9113634061", volume = 1, from = 0.12, to = 1, voices = 3 },
	KO = { asset = "rbxassetid://9116385087", volume = 1.5, from = 0.03, to = 2.2, voices = 2 },
	Countdown = {
		asset = "rbxasset://sounds/electronicpingshort.wav",
		volume = 0.8,
		from = 0.1,
		to = 0.7,
		voices = 2,
		flat = true,
	},
}

-- Volume over distance in studs. The arena is about 95 studs corner to corner.
local ATTENUATION = { [0] = 1, [25] = 0.9, [60] = 0.5, [110] = 0.2, [200] = 0 }
local GO_PITCH = 1.6

type Voice = { player: AudioPlayer, spot: Attachment? }
type Pool = { voices: { Voice }, next: number }

local folder: Folder? = nil
local pools: { [string]: Pool } = {}
local connection: RBXScriptConnection? = nil
local lastLiveAt = 0
local lastCount = 0

local Audio = {}

local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = source
end

local function build()
	local root = Instance.new("Folder")
	root.Name = "ClientAudio"

	local anchor = Instance.new("Part")
	anchor.Name = "Anchor"
	anchor.Shape = Enum.PartType.Ball
	anchor.Size = Vector3.one * 0.1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Parent = root

	local output = Instance.new("AudioDeviceOutput")
	output.Parent = root

	for name, def in SOUNDS do
		if def.asset == "" then
			continue
		end
		local pool: Pool = { voices = {}, next = 1 }
		for index = 1, def.voices do
			local player = Instance.new("AudioPlayer")
			player.Name = name .. index
			player.Asset = def.asset
			player.Volume = def.volume
			player.PlaybackRegion = NumberRange.new(def.from, def.to)
			player.Parent = root

			local spot: Attachment? = nil
			if def.flat then
				wire(player, output)
			else
				local attachment = Instance.new("Attachment")
				attachment.Parent = anchor
				local emitter = Instance.new("AudioEmitter")
				emitter:SetDistanceAttenuation(ATTENUATION)
				emitter.Parent = attachment
				wire(player, emitter)
				spot = attachment
			end
			pool.voices[index] = { player = player, spot = spot }
		end
		pools[name] = pool
	end
	root.Parent = Workspace
	folder = root
end

-- Plays a sound from the table above. `position` is ignored by flat sounds. Unknown or empty names are silent.
function Audio.play(name: string, position: Vector3?, pitch: number?)
	if not folder then
		build()
	end
	local pool = pools[name]
	if not pool then
		return
	end
	local voice = pool.voices[pool.next]
	pool.next = pool.next % #pool.voices + 1
	if voice.spot and position then
		voice.spot.WorldPosition = position
	end
	local player = voice.player
	player:Stop()
	player.PlaybackSpeed = pitch or 1
	player.TimePosition = SOUNDS[name].from
	player:Play()
end

-- One tick per remaining second, then a higher one when the fight opens.
local function updateCountdown()
	local match = Arena.current()
	local liveAt = if match then match:GetAttribute("LiveAtClock") else nil
	if not match or type(liveAt) ~= "number" or match:GetAttribute("Phase") ~= "Round" then
		lastCount = 0
		return
	end
	local count = math.max(0, math.ceil(liveAt - Workspace:GetServerTimeNow()))
	if liveAt ~= lastLiveAt then
		lastLiveAt = liveAt
		lastCount = math.huge
	end
	if count == lastCount then
		return
	end
	if count >= 1 and count <= Config.Countdown then
		Audio.play("Countdown")
	elseif count == 0 and lastCount == 1 then
		Audio.play("Countdown", nil, GO_PITCH)
	end
	lastCount = count
end

function Audio.start()
	if connection then
		return
	end
	if not folder then
		build()
	end
	connection = RunService.Heartbeat:Connect(updateCountdown)
end

return Audio
