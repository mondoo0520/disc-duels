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
	jitter: number?, -- random pitch, as a share of the asked one, so repeats do not sound the same
	gap: number?, -- calls closer together than this count as one sound
}

local SOUNDS: { [string]: SoundDef } = {
	Throw = { asset = "rbxassetid://9125920179", volume = 1.6, from = 0.12, to = 0.7, voices = 3, jitter = 0.05 },
	Bounce = { asset = "rbxassetid://9118168612", volume = 0.9, from = 0.17, to = 0.8, voices = 5, jitter = 0.03 },
	Parry = { asset = "rbxassetid://9113634061", volume = 1, from = 0.12, to = 1, voices = 3, jitter = 0.02 },
	KO = { asset = "rbxassetid://9116385087", volume = 1.5, from = 0.03, to = 2.2, voices = 2, jitter = 0.04 },
	-- Low body under a parry or a KO. Never played alone.
	Thump = { asset = "rbxassetid://9113551901", volume = 1.8, from = 0.02, to = 0.8, voices = 4, jitter = 0.04 },
	-- The throw whoosh again, on its own voices so it cannot cut a real throw.
	Miss = { asset = "rbxassetid://9125920179", volume = 1, from = 0.12, to = 0.45, voices = 2, jitter = 0.05, gap = 0.2 },
	Dash = { asset = "rbxassetid://9125920179", volume = 1, from = 0.12, to = 0.5, voices = 2, jitter = 0.05, gap = 0.2 },
	Countdown = {
		asset = "rbxasset://sounds/electronicpingshort.wav",
		volume = 0.8,
		from = 0.1,
		to = 0.7,
		voices = 2,
		flat = true,
	},
}

-- Volume over distance in studs. What is far away on a large map stays quiet: only a fight close by is loud.
local ATTENUATION = { [0] = 1, [15] = 0.95, [35] = 0.65, [60] = 0.42, [110] = 0.15, [200] = 0 }
local GO_PITCH = 1.6
local MIN_GAP = 0.035 -- two frames at 60 fps
local MAX_GAIN = 1.5

type Voice = { player: AudioPlayer, spot: Attachment? }
type Pool = { voices: { Voice }, next: number, last: number, playedAt: number, gain: number }

local folder: Folder? = nil
local pools: { [string]: Pool } = {}
local connection: RBXScriptConnection? = nil
local lastLiveAt = 0
local lastCount = 0
local random = Random.new()

local Audio = {}

-- Player setting, 0 to 1. Counts from the next sound on: the longest one lasts about two seconds.
Audio.volumeScale = 1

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
		local pool: Pool = { voices = {}, next = 1, last = 1, playedAt = -math.huge, gain = 0 }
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
-- The same sound asked for again within its gap does not stack: the louder call keeps the voice.
function Audio.play(name: string, position: Vector3?, pitch: number?, gain: number?)
	if not folder then
		build()
	end
	local pool = pools[name]
	if not pool then
		return
	end
	local def = SOUNDS[name]
	local level = math.clamp(gain or 1, 0, MAX_GAIN)
	local now = os.clock()
	local again = now - pool.playedAt < (def.gap or MIN_GAP)
	if level <= 0 or (again and level <= pool.gain) then
		return
	end
	if not again then
		pool.last = pool.next
		pool.next = pool.next % #pool.voices + 1
		pool.playedAt = now
	end
	pool.gain = level
	local voice = pool.voices[pool.last]
	if voice.spot and position then
		voice.spot.WorldPosition = position
	end
	local player = voice.player
	player:Stop()
	player.Volume = def.volume * level * math.clamp(Audio.volumeScale, 0, 1)
	player.PlaybackSpeed = (pitch or 1) * (1 + random:NextNumber(-1, 1) * (def.jitter or 0))
	player.TimePosition = def.from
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
