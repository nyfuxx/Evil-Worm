if not file.Exists("evil_api/init.lua", "LUA") then return ErrorNoHalt("Evil Worm needs Syhgma's Evil API\n") end
include("evil_api/init.lua")

EvilWorm = EvilWorm or {}
EvilWorm.HULL = 0.85
EvilWorm.CHEW_TIME = 5

local function row(name, default, min, max, label, decimals)
	return { name = name, default = default, min = min, max = max, label = label, decimals = decimals or 0 }
end

-- extra controls at the bottom of the normal settings panel (only affect your own screen)
local function ViewOptions(panel)
	panel:Help("View options (only on your screen)")
	local look = panel:ComboBox("Skin style", "evil_worm_cl_look")
	look:SetSortItems(false)
	for i, name in ipairs({ "Pink", "Dark", "Pale parasite", "Raw flesh", "Abyssal", "Rotting" }) do
		look:AddChoice(name, i)
	end
	panel:NumSlider("Wet shine", "evil_worm_cl_gloss", 0, 2, 1)
	local style = panel:ComboBox("Tongue style", "evil_worm_cl_tongue_style")
	style:SetSortItems(false)
	style:AddChoice("Forked", 1)
	style:AddChoice("Flat tip", 2)
	style:AddChoice("Barbed", 3)
	panel:NumSlider("Tongue thickness", "evil_worm_cl_tongue_size", 0.5, 2.5, 1)
	panel:CheckBox("Flick the tongue when calm (swallow alive)", "evil_worm_cl_tongue_idle")
	panel:CheckBox("Shadows", "evil_worm_cl_shadows")
	panel:NumSlider("Detail (0 low, 2 high)", "evil_worm_cl_detail", 0, 2, 0)
	panel:NumSlider("Death camera distance", "evil_worm_cl_ride_dist", 60, 500, 0)

	panel:Help("Secret nest: stand inside the secret room and press Set")
	panel:Button("Set secret nest where I stand", "evil_worm_set_nest")
	panel:Button("Remove secret nest", "evil_worm_clear_nest")
	panel:Button("Make worms lay now (test)", "evil_worm_lay")

	-- colour, kept at the very bottom of the panel
	panel:Help("Worm colour")
	panel:CheckBox("Rainbow", "evil_worm_cl_rainbow")
	local reset = panel:Button("Original colour")
	reset.DoClick = function()
		RunConsoleCommand("evil_worm_cl_rainbow", "0")
		for _, ch in ipairs({ "r", "g", "b" }) do
			local cvar = GetConVar("evil_worm_cl_color_" .. ch)
			RunConsoleCommand("evil_worm_cl_color_" .. ch, cvar:GetDefault())
		end
	end
	local mixer = vgui.Create("DColorMixer")
	mixer:SetTall(230)
	mixer:SetLabel("Colour")
	mixer:SetAlphaBar(false)
	mixer:SetPalette(true)
	mixer:SetWangs(true)
	mixer:SetConVarR("evil_worm_cl_color_r")
	mixer:SetConVarG("evil_worm_cl_color_g")
	mixer:SetConVarB("evil_worm_cl_color_b")
	panel:AddItem(mixer)
end

local settings = Evil.Settings({
	id = "evil_worm",
	title = "Evil Worm",
	fill = false,
	extra = ViewOptions,
	rows = {
		row("ride_time", 8, 2, 30, "Death ride seconds"),
		row("peristalsis", 0.3, 0, 0.5, "Peristalsis strength", 2),
		row("wave_speed", 6, 0, 15, "Peristalsis speed", 1),
		row("health", 1200, 1, 20000, "Health"),
		row("damage", 15, 0, 200, "Bite damage"),
		row("speed", 140, 0, 500, "Hunting speed"),
		row("sight", 2500, 200, 8000, "Sight range"),
		row("hearing", 1, 0, 4, "Hearing strength", 2),
		row("smell", 350, 0, 2000, "Smell range"),
		{ name = "crumbs", default = 1, min = 0, max = 1, label = "Follows your invisible crumb trail" },
		row("crumb_time", 60, 5, 300, "Crumb trail lasts (seconds)"),
		row("hold_damage", 8, 1, 60, "Choke damage per second"),
		row("escape_gain", 0.09, 0.02, 0.5, "Escape power per jump", 2),
		row("digest_time", 25, 2, 300, "Digestion time"),
		row("eat_speed", 1, 0.25, 10, "Swallow and digestion speed", 2),
		row("growth", 2, 0, 6, "Segments gained per meal"),
		{ name = "endless_growth", default = 1, min = 0, max = 1, label = "Grows forever (ignores maximum)" },
		{ name = "tongue_ai", default = 1, min = 0, max = 1, label = "Tongue picks its moment" },
		{ name = "snake_duel", default = 1, min = 0, max = 1, label = "Teams up with Evil Snake to hunt you" },
		row("duel_time", 12, 4, 40, "Team flight seconds"),
		row("max_segments", 60, 10, 100, "Maximum segments"),
		{ name = "eat_players", default = 1, min = 0, max = 1, label = "Eats players" },
		{ name = "eat_npcs", default = 1, min = 0, max = 1, label = "Eats NPCs" },
		{ name = "swallow_alive", default = 0, min = 0, max = 1, label = "Swallows prey alive" },
		row("tongue_range", 900, 0, 3000, "Tongue length (swallow alive only)"),
		row("tongue_speed", 420, 150, 1200, "Tongue pull speed"),
		row("tongue_presses", 6, 1, 30, "Jumps to break the tongue"),
		row("tongue_cooldown", 5, 1, 60, "Tongue cooldown (seconds)"),
		{ name = "smash_doors", default = 1, min = 0, max = 1, label = "Smashes doors (even frozen ones)" },
		{ name = "smash_props", default = 0, min = 0, max = 1, label = "Smashes any frozen prop in its way" },
		row("smash_power", 450, 100, 1500, "Smash force"),
		{ name = "map_learning", default = 1, min = 0, max = 1, label = "Learns the map over time" },
		{ name = "eggs", default = 1, min = 0, max = 1, label = "Lays eggs" },
		row("secret_chance", 80, 0, 100, "Chance to lay in the secret nest (%)"),
		row("visit_chance", 75, 0, 100, "Chance to go investigate the secret room (%)"),
		row("egg_cap", 4, 1, 20, "Worms + eggs limit"),
		row("rage_time", 30, 0, 120, "Rage seconds"),
		{ name = "open_doors", default = 1, min = 0, max = 1, label = "Opens locked doors" },
		{ name = "break_windows", default = 1, min = 0, max = 1, label = "Opens / breaks windows" },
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

-- "Swallow and digestion speed": 2 = el doble de rapido, 0.5 = la mitad
function EvilWorm.EatSpeed() return math.max(EvilWorm.Setting("eat_speed") or 1, 0.25) end
function EvilWorm.DigestTime() return EvilWorm.Setting("digest_time") / EvilWorm.EatSpeed() end
function EvilWorm.ChewTime() return EvilWorm.CHEW_TIME / EvilWorm.EatSpeed() end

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
	AddCSLuaFile("evil_worm/cl_leech.lua")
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
