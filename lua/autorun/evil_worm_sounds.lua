if SERVER then AddCSLuaFile() end

EvilWorm = EvilWorm or {}

local function Numbered(prefix, from, to)
	local out = {}
	for i = from, to do out[#out + 1] = prefix .. i .. ".wav" end
	return out
end

local SQUISH = Numbered("physics/flesh/flesh_squishy_impact_hard", 1, 4)
local CRUNCH = Numbered("npc/barnacle/barnacle_crunch", 2, 3)
local GULP = Numbered("npc/barnacle/barnacle_gulp", 1, 2)
local PULL = Numbered("npc/barnacle/barnacle_tongue_pull", 1, 3)
local PAIN = Numbered("npc/ichthyosaur/attack_growl", 1, 3)
local DIE = Numbered("npc/barnacle/barnacle_die", 1, 2)
local SLAP = Numbered("physics/flesh/flesh_impact_hard", 1, 3)
local KNOCK = Numbered("physics/plastic/plastic_box_impact_hard", 1, 4)
local SNAP = { "npc/ichthyosaur/snap.wav" }
local BREAK = { "physics/flesh/flesh_bloody_break.wav" }

local EVENTS = {
	Attack = { level = 80, { SNAP }, { SQUISH, volume = 0.8 } },
	Chew = { level = 80, { CRUNCH }, { SQUISH, volume = 0.8 } },
	Gulp = { level = 80, { GULP, pitch = 0.9 } },
	Alert = { level = 75, { PULL } },
	Stretch = { level = 70, { PULL, volume = 0.7 } },
	Stomach = { level = 75, { SQUISH, volume = 0.35, pitch = 1.1 } },
	Hurt = { level = 80, { PAIN } },
	Enrage = { level = 95, { PAIN, pitch = 0.75 } },
	Death = { level = 85, { DIE } },
	Spit = { level = 80, { SLAP }, { SQUISH, volume = 0.8 } },
	Squish = { level = 65, { SQUISH } },
	EggTap = { level = 65, { KNOCK } },
	EggBreak = { level = 75, { BREAK } },
	EggHatch = { level = 70, { { PULL[1] }, pitch = 0.85 } },
}

function EvilWorm.Sound(ent, event)
	local set = EVENTS[event]
	if not set then return end
	local pitch = math.Clamp(100 / math.max(ent.Chain and ent.Chain.girth or 1, 0.1) ^ 0.4, 60, 140)
	for _, layer in ipairs(set) do
		local list = layer[1]
		ent:EmitSound(list[math.random(#list)], set.level, math.Clamp(pitch * (layer.pitch or 1) * math.Rand(0.9, 1.1), 40, 180),
			layer.volume or 1, CHAN_AUTO)
	end
end

if SERVER then return end

local SLITHER = {
	{ path = "physics/body/body_medium_scrape_smooth_loop1.wav", light = 1, heavy = 0.3, pitch = 1 },
	{ path = "physics/flesh/flesh_scrape_rough_loop.wav", light = 0.25, heavy = 1, pitch = 0.9 },
}
local FULL, FADE, GAP, REST, LEVEL, HEAVIEST = 220, 0.15, 0.1, 1, 75, 8

local tracked = {}

local function Silence(state)
	for _, patch in pairs(state.patches) do patch:Stop() end
end

local function Slide(worm, state, now)
	local head = not worm.Dead and not worm:IsDormant() and worm.Pts and worm.Pts[1]
	local speed = 0
	if head and state.head then speed = head:Distance(state.head) / math.max(now - state.at, 0.01) end
	state.head, state.at = head and Vector(head) or nil, now
	state.speed = Lerp(0.5, state.speed, speed < 2000 and speed or 0)

	local pace = math.Clamp(state.speed / FULL, 0, 1)
	local mass = math.max((worm.Girth or 1) ^ 3, 0.1)
	local heavy = math.Clamp(math.log(mass) / math.log(HEAVIEST), 0, 1)
	local volume = pace * (0.6 + 0.4 * heavy)
	local pitch = (80 + 40 * pace) / mass ^ 0.12

	for k, layer in ipairs(SLITHER) do
		local patch = state.patches[k]
		local loud = math.min(volume * Lerp(heavy, layer.light, layer.heavy), 1)
		local tone = math.Clamp(pitch * layer.pitch, 40, 180)
		if loud > 0.01 then
			if not patch then
				patch = CreateSound(worm, layer.path)
				patch:SetSoundLevel(LEVEL)
				state.patches[k] = patch
			end
			if not patch:IsPlaying() then patch:PlayEx(0, tone) end
			patch:ChangeVolume(loud, FADE)
			patch:ChangePitch(tone, FADE)
			state.quiet[k] = nil
		elseif patch and patch:IsPlaying() then
			patch:ChangeVolume(0, FADE)
			state.quiet[k] = state.quiet[k] or now
			if now - state.quiet[k] > REST then patch:Stop() end
		end
	end
end

local nextSlide = 0

hook.Add("Think", "EvilWormSlither", function()
	local now = RealTime()
	if now < nextSlide then return end
	nextSlide = now + GAP
	for _, worm in ipairs(ents.FindByClass("evil_worm")) do
		tracked[worm] = tracked[worm] or { patches = {}, quiet = {}, speed = 0, at = now }
	end
	for worm, state in pairs(tracked) do
		if IsValid(worm) then
			Slide(worm, state, now)
		else
			Silence(state)
			tracked[worm] = nil
		end
	end
end)
