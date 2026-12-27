if not file.Exists("evil_api/init.lua", "LUA") then return ErrorNoHalt("Evil Worm needs Syhgma's Evil API\n") end
include("evil_api/init.lua")

EvilWorm = EvilWorm or {}
EvilWorm.HULL = 0.85

local function row(name, default, min, max, label, decimals)
	return { name = name, default = default, min = min, max = max, label = label, decimals = decimals or 0 }
end

local settings = Evil.Settings({
	id = "evil_worm",
	title = "Evil Worm",
	fill = false,
	rows = {
		row("peristalsis", 0.3, 0, 0.5, "Peristalsis strength", 2),
		row("wave_speed", 6, 0, 15, "Peristalsis speed", 1),
		row("health", 1200, 1, 20000, "Health"),
		row("damage", 15, 0, 200, "Bite damage"),
		row("speed", 140, 0, 500, "Hunting speed"),
		row("sight", 2500, 200, 8000, "Sight range"),
		row("hold_damage", 8, 1, 60, "Choke damage per second"),
		row("escape_gain", 0.09, 0.02, 0.5, "Escape power per jump", 2),
		row("digest_time", 25, 2, 300, "Digestion time"),
		row("growth", 2, 0, 6, "Segments gained per meal"),
		row("max_segments", 60, 10, 100, "Maximum segments"),
		{ name = "eat_players", default = 1, min = 0, max = 1, label = "Eats players" },
		{ name = "eat_npcs", default = 1, min = 0, max = 1, label = "Eats NPCs" },
		{ name = "eggs", default = 1, min = 0, max = 1, label = "Lays eggs" },
		row("egg_cap", 4, 1, 20, "Worms + eggs limit"),
		row("rage_time", 30, 0, 120, "Rage seconds"),
		row("segments", 24, 6, 60, "Starting segments"),
		row("segment_length", 14, 6, 48, "Segment length"),
		row("radius", 15, 4, 48, "Thickness"),
		row("head_size", 1.05, 1, 2, "Head size", 2),
		row("tail_length", 0.25, 0.05, 1, "Tail length", 2),
		row("turn_rate", 130, 10, 720, "Turn rate"),
		row("sway", 6, 0, 80, "Sway"),
		row("wavelength", 120, 40, 600, "Wave length"),
		row("follow", 0.55, 0, 1, "Path following", 2),
		row("step_height", 18, 0, 64, "Step height"),
		row("gravity", 600, 0, 3000, "Gravity"),
		row("grip_along", 0.3, 0, 5, "Lengthwise grip", 2),
		row("grip_side", 1.2, 0, 5, "Sideways grip", 2),
		row("curl", 2, 0, 5, "Tightest curl", 2),
		{ name = "self_collide", default = 1, min = 0, max = 1, label = "Self collision" },
		row("solver_passes", 4, 1, 32, "Solver passes"),
	},
	presets = {
		{ name = "chill", label = "1 Chill", values = { speed = 70, damage = 5, escape_gain = 0.2, hold_damage = 4, health = 800, eggs = 0, egg_cap = 2, rage_time = 0 } },
		{ name = "normal", label = "2 Normal", values = { speed = 140, damage = 15, escape_gain = 0.09, hold_damage = 8, health = 1200, eggs = 1, egg_cap = 4, rage_time = 30 } },
		{ name = "hunter", label = "3 Hunter", values = { speed = 190, damage = 25, escape_gain = 0.07, hold_damage = 12, health = 2000, eggs = 1, egg_cap = 6, rage_time = 40 } },
		{ name = "nightmare", label = "4 Nightmare", values = { speed = 260, damage = 40, escape_gain = 0.05, hold_damage = 18, health = 3500, eggs = 1, egg_cap = 8, rage_time = 60 } },
		{ name = "infernal", label = "5 Infernal", values = { speed = 340, damage = 70, escape_gain = 0.03, hold_damage = 28, health = 8000, eggs = 1, egg_cap = 12, rage_time = 90 } },
	},
})

function EvilWorm.Setting(name) return settings:Get(name) end

function EvilWorm.Shape()
	return 1 / math.max(EvilWorm.Setting("head_size"), 1), math.Clamp(EvilWorm.Setting("tail_length"), 0.01, 1)
end

function EvilWorm.Profile(t, body, tail)
	local start = 1 - tail
	local s = start > 0 and 1 - math.min(t / start, 1) or 0
	local u = math.max(0, (t - start) / tail)
	return (body + (1 - body) * s * s) * (1 - u * u)
end

if CLIENT then
	language.Add("evil_worm", "Evil Worm")
	killicon.Add("evil_worm", "evil_worm/killicon", Color(230, 60, 60, 255))
end

if SERVER then
	AddCSLuaFile()
	AddCSLuaFile("evil_worm/cl_skin.lua")
	AddCSLuaFile("evil_worm/skin.lua")
	for _, name in ipairs({ "skin", "skin_dead", "killicon", "shadow" }) do
		resource.AddFile("materials/evil_worm/" .. name .. ".vmt")
	end
	resource.AddSingleFile("materials/evil_worm/skin_normal.vtf")
	for _, icon in ipairs({ "evil_worm", "evil_worm_egg", "evil_worm_somewhere" }) do
		resource.AddSingleFile("materials/entities/" .. icon .. ".png")
	end
	include("evil_worm/sv_chain.lua")
	include("evil_worm/sv_nav.lua")
	include("evil_worm/sv_feel.lua")
end
