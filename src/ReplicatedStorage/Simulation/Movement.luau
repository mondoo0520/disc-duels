--!strict
-- Walk speed, facing and dash. The only place in the game that writes Humanoid.WalkSpeed and AutoRotate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DiscMath = require(script.Parent.DiscMath)
local Inputs = require(script.Parent.Inputs)
local MatchState = require(script.Parent.MatchState)
local Rules = require(script.Parent.Rules)

local FACE_KEYS = { "Face1", "Face2", "Face3", "Face4" }
local FACING_DOT = 0.9999 -- closer than about 0.8 degrees: leave the body alone

local Movement = {}

Movement.Actions = {
	{
		Name = "DashAction",
		Type = Enum.InputActionType.Bool,
		Keys = { Enum.KeyCode.LeftShift, Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
		Scriptable = { "TouchBinding" },
	},
	-- On while the camera is locked in the lobby: the body follows the aim there too (contract 24.2).
	{
		Name = "FaceAction",
		Type = Enum.InputActionType.Bool,
		Keys = {},
		Scriptable = { "LockBinding" },
	},
}

local function face(root: BasePart, dir: Vector3)
	local look = DiscMath.flatUnit(root.CFrame.LookVector)
	if look == nil or look:Dot(dir) < FACING_DOT then
		root.CFrame = CFrame.lookAlong(root.Position, dir)
	end
end

local function updateFacing(match: Folder, slot: number, root: BasePart, aim: Vector3?)
	if MatchState.canAct(match, root) then
		local look = if aim then DiscMath.flatUnit(aim) else nil -- the body stays upright, only the disc goes up and down
		if look then
			face(root, look)
		end
		return
	end
	local phase = match:GetAttribute("Phase")
	if (phase == "Loading" or phase == "Round") and not MatchState.isLive(match) then
		local start = match:GetAttribute(FACE_KEYS[slot])
		local dir = if typeof(start) == "Vector3" then DiscMath.flatUnit(start) else nil
		if dir then
			face(root, dir)
		end
	end
end

-- Starts a dash if the rules allow it now. Without `dir` it follows the movement, or the facing.
function Movement.tryDash(match: Folder, humanoid: Humanoid, root: BasePart, dir: Vector3?): boolean
	local now = time()
	if not MatchState.canAct(match, root) or not Rules.isReady(now, root:GetAttribute("DashReadyAt") or 0) then
		return false
	end
	local flat = (if dir then DiscMath.flatUnit(dir) else nil)
		or DiscMath.flatUnit(humanoid.MoveDirection)
		or DiscMath.flatUnit(root.CFrame.LookVector)
	if flat == nil then
		return false
	end
	local endsAt, readyAt = Rules.startDash(now)
	root:SetAttribute("DashDir", flat)
	root:SetAttribute("DashEndsAt", endsAt)
	root:SetAttribute("DashReadyAt", readyAt)
	root:SetAttribute("DashSeq", (root:GetAttribute("DashSeq") or 0) + 1)
	return true
end

local function applyDash(root: BasePart, canAct: boolean, walkSpeed: number)
	local endsAt = root:GetAttribute("DashEndsAt") or 0
	if endsAt <= 0 then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local vertical = Vector3.yAxis * velocity.Y
	if canAct and not Rules.isDue(time(), endsAt) then
		root.AssemblyLinearVelocity = (root:GetAttribute("DashDir") or Vector3.zero) * Config.DashSpeed + vertical
		return
	end
	-- Drop back to walking speed at once, or a dash in the air would glide on.
	root:SetAttribute("DashEndsAt", 0)
	local flat = velocity - vertical
	if flat.Magnitude > walkSpeed then
		root.AssemblyLinearVelocity = flat.Unit * walkSpeed + vertical
	end
end

-- One step of body control, shared by players and bots. `aim` nil keeps the facing. `faceAim`: also outside a match.
function Movement.step(
	match: Folder?,
	slot: number?,
	humanoid: Humanoid,
	root: BasePart,
	aim: Vector3?,
	speedScale: number,
	wantDash: boolean,
	dashDir: Vector3?,
	faceAim: boolean?
)
	local canAct = false
	local walkSpeed = Config.LobbyWalkSpeed
	if match then
		canAct = MatchState.canAct(match, root)
		walkSpeed = if canAct then Config.ArenaWalkSpeed * speedScale else 0
	end
	if humanoid.WalkSpeed ~= walkSpeed then
		humanoid.WalkSpeed = walkSpeed
	end
	local look = if match == nil and faceAim and aim then DiscMath.flatUnit(aim) else nil
	local autoRotate = match == nil and look == nil
	if humanoid.AutoRotate ~= autoRotate then
		humanoid.AutoRotate = autoRotate
	end
	if look then
		face(root, look)
	end
	if match and slot then
		updateFacing(match, slot, root, aim)
		if wantDash then
			Movement.tryDash(match, humanoid, root, dashDir)
		end
	end
	applyDash(root, canAct, walkSpeed)
end

function Movement.SimulatePlayer(
	player: Player,
	humanoid: Humanoid,
	root: BasePart,
	context: Instance,
	_deltaTime: number
)
	local held = Inputs.read(context, "DashAction") == true
	local pressed = held and root:GetAttribute("DashWasHeld") ~= true
	local match, slot = MatchState.findByParticipant(player.UserId)
	local faceAim = Inputs.read(context, "FaceAction") == true
	Movement.step(match, slot, humanoid, root, Inputs.readAim(context, root), 1, pressed, nil, faceAim)
	root:SetAttribute("DashWasHeld", held)
end

return Movement
