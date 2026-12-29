--!strict
-- Plays the stock idle and run animations on bots. Runs on the server so every client sees the same thing.
-- Looks only: nothing here touches movement or attributes.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local IDLE_ID = "rbxassetid://507766388" -- stock R15 idle
local RUN_ID = "rbxassetid://507767714" -- stock R15 run
local FADE = 0.15
local MOVING_SPEED = 1 -- studs per second; slower counts as standing
local RUN_REFERENCE_SPEED = 16 -- the run animation matches this walk speed

type Entry = {
	root: BasePart,
	idle: AnimationTrack,
	run: AnimationTrack,
	moving: boolean,
}

local entries: { [Instance]: Entry } = {}
local started = false

local BotAnimator = {}

local function loadTrack(animator: Animator, id: string, priority: Enum.AnimationPriority): AnimationTrack
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = true
	return track
end

local function add(model: Instance)
	if entries[model] or not model:IsA("Model") then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (animator and root and root:IsA("BasePart")) then
		return
	end
	local ok, idle, run = pcall(function()
		return loadTrack(animator, IDLE_ID, Enum.AnimationPriority.Idle),
			loadTrack(animator, RUN_ID, Enum.AnimationPriority.Movement)
	end)
	if not ok then
		warn("[DD] bot animation failed to load: " .. tostring(idle))
		return
	end
	idle:Play(FADE)
	entries[model] = { root = root, idle = idle, run = run, moving = false }
end

local function remove(model: Instance)
	local entry = entries[model]
	if entry then
		entries[model] = nil
		entry.idle:Stop(0)
		entry.run:Stop(0)
		entry.idle:Destroy()
		entry.run:Destroy()
	end
end

local function step()
	for _, entry in entries do
		local velocity = entry.root.AssemblyLinearVelocity
		local speed = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
		local moving = speed > MOVING_SPEED
		if moving ~= entry.moving then
			entry.moving = moving
			if moving then
				entry.idle:Stop(FADE)
				entry.run:Play(FADE)
			else
				entry.run:Stop(FADE)
				entry.idle:Play(FADE)
			end
		end
		if moving then
			entry.run:AdjustSpeed(math.clamp(speed / RUN_REFERENCE_SPEED, 0.5, 2))
		end
	end
end

function BotAnimator.start()
	if started then
		return
	end
	started = true
	local bots = Workspace:WaitForChild("Bots")
	bots.ChildAdded:Connect(add)
	bots.ChildRemoved:Connect(remove)
	for _, model in bots:GetChildren() do
		add(model)
	end
	RunService.Heartbeat:Connect(step)
end

return BotAnimator
