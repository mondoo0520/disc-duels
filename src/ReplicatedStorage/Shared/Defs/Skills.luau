--!strict
-- What the skills do. One slot, one key: the dash is there from the start, another skill takes its place.
-- Name, picture and how to get one are in Defs.Cosmetics (kind "Skill"). Nobody can buy strength here: every skill is
-- a trade against the dash, and each one also comes out of boxes that levels give for free (contract 26.4).

local Config = require(script.Parent.Parent.Config)

export type Skill = {
	id: string,
	cooldown: number,
	speed: number, -- sideways push, 0 for none
	time: number, -- how long the push lasts
	up: number?, -- jump speed
	sprint: number?, -- walk speed factor for `lasts` seconds
	lasts: number?,
	charge: string?, -- "Power" or "Ricochet": the next throw within `lasts` seconds
	recall: boolean?, -- calls my flying disc back
}

local Skills = {}

Skills.DEFAULT = "skill_dash"
Skills.LIST = {
	{ id = "skill_dash", cooldown = Config.DashCooldown, speed = Config.DashSpeed, time = Config.DashTime },
	{ id = "skill_leap", cooldown = 4, speed = 34, time = 0.1, up = 62 },
	{ id = "skill_sprint", cooldown = 6, speed = 0, time = 0, sprint = 1.45, lasts = 2 },
	{ id = "skill_ricochet", cooldown = 6, speed = 0, time = 0, charge = "Ricochet", lasts = 5 },
	{ id = "skill_power", cooldown = 7, speed = 0, time = 0, charge = "Power", lasts = 5 },
	{ id = "skill_recall", cooldown = 5, speed = 0, time = 0, recall = true },
	{ id = "skill_blink", cooldown = 5, speed = 150, time = 0.12 },
} :: { Skill }

Skills.POWER = 1.35 -- speed of a charged throw
Skills.RICOCHET = 3 -- bounces on top

local byId: { [string]: Skill } = {}
for _, skill in Skills.LIST do
	byId[skill.id] = skill
end

-- Anything unknown (also nil, as on bots) is the dash.
function Skills.get(id: any): Skill
	return (if type(id) == "string" then byId[id] else nil) or byId[Skills.DEFAULT]
end

return Skills
