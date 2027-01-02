--!strict
-- The only writer of the Equip attributes (EquipDisc, EquipTrail, EquipKO, EquipSkill, EquipEmote; on a Player or a bot Model).
-- There is no ownership check here: callers decide who may wear what. Nothing comes from the client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Defs.Cosmetics)

local ATTRIBUTES: { [Cosmetics.Kind]: string } = {
	Disc = "EquipDisc",
	Trail = "EquipTrail",
	KO = "EquipKO",
	Skill = "EquipSkill",
	Emote = "EquipEmote",
}

local EquipService = {}

local started = false

-- False when the kind or the id is not in the catalog.
function EquipService.set(holder: Instance, kind: any, id: any): boolean
	local attribute = ATTRIBUTES[kind]
	if not attribute or not Cosmetics.exists(kind, id) then
		return false
	end
	holder:SetAttribute(attribute, id)
	return true
end

local function applyDefaults(player: Player)
	for kind, attribute in ATTRIBUTES do
		if player:GetAttribute(attribute) == nil then
			player:SetAttribute(attribute, Cosmetics.defaultId(kind))
		end
	end
end

function EquipService.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(applyDefaults)
	for _, player in Players:GetPlayers() do
		applyDefaults(player)
	end
end

return EquipService
