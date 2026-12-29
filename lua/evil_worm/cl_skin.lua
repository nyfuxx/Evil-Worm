EvilWorm = EvilWorm or {}
local Skin = {}
EvilWorm.Skin = Skin

local floor, abs, max, min, sin, pi = math.floor, math.abs, math.max, math.min, math.sin, math.pi
local SIZE, SPAN, RINGS = 512, 0.375, 22

local function Hash(x, y)
	local h = sin(x * 127.1 + y * 311.7) * 43758.5453
	return h - floor(h)
end

local function Noise(x, y, px, py)
	local ix, iy = floor(x), floor(y)
	local fx, fy = x - ix, y - iy
	fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
	local a, b = Hash(ix % px, iy % py), Hash((ix + 1) % px, iy % py)
	local c, d = Hash(ix % px, (iy + 1) % py), Hash((ix + 1) % px, (iy + 1) % py)
	return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy
end

local function Step(a, b, x)
	local t = min(max((x - a) / (b - a), 0), 1)
	return t * t * (3 - 2 * t)
end

local function Mix(a, b, t) return a + (b - a) * t end

local function Crawler(u, v)
	local band = u >= SPAN and u < SPAN * 2
	local around = (u % SPAN) / SPAN
	local belly = Step(0.32, 0.04, abs(around - 0.75))
	local back = Step(0.42, 0.04, abs(around - 0.25))
	local warp = (Noise(around * 5, v * 9, 5, 9) - 0.5) * 0.7 + (Noise(around * 21, v * 37, 21, 37) - 0.5) * 0.2
	local s = v * 17 + warp
	local f = s - floor(s)
	local ridge = sin(f * pi)
	local crease = 1 - Step(0, 0.42, ridge)
	local blot = Noise(around * 6, v * 8, 6, 8) - 0.5
	local grain = Noise(around * 52, v * 104, 52, 104) - 0.5

	local r, g, b = 0.47, 0.22, 0.22
	r, g, b = Mix(r, 0.20, back), Mix(g, 0.09, back), Mix(b, 0.12, back)
	r, g, b = Mix(r, 0.70, belly), Mix(g, 0.49, belly), Mix(b, 0.40, belly)
	r, g, b = r + blot * 0.16 + grain * 0.10, g + blot * 0.07 + grain * 0.08, b + blot * 0.10 + grain * 0.08
	if band then
		local saddle = 1 - belly
		r, g, b = Mix(r, 0.62 + grain * 0.2, saddle), Mix(g, 0.22 + grain * 0.1, saddle), Mix(b, 0.17, saddle)
		crease = crease * (1 - 0.65 * saddle)
	end

	local sheen = max(0, 1 - abs(f - 0.34) * 5) * Step(0.35, 0.75, Noise(around * 9, v * 15, 9, 15))
	local wart = Step(0.74, 0.9, Noise(around * 38, v * 76, 38, 76))
	local light = (0.62 + 0.45 * ridge) * (1 - 0.55 * crease) + wart * 0.16
	r = r * light + sheen * (0.20 + 0.08 * back)
	g = g * light + sheen * 0.15
	b = b * light + sheen * (0.20 + 0.14 * back)
	return min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b))
end

local function Parasite(u, v)
	local band = u >= SPAN and u < SPAN * 2
	local around = (u % SPAN) / SPAN
	local belly = Step(0.34, 0.05, abs(around - 0.75))
	local back = Step(0.34, 0.02, abs(around - 0.25))
	local bend = (Noise(around * 7, v * 9, 7, 9) - 0.5) * 1.4
	local s = v * 12 + (Noise(around * 5, v * 7, 5, 7) - 0.5) * 0.5
	local f = s - floor(s)
	local ridge = sin(f * pi)
	local cloud = Noise(around * 8, v * 12, 8, 12) - 0.5
	local grain = Noise(around * 70, v * 140, 70, 140) - 0.5

	local r, g, b = 0.84, 0.70, 0.64
	r, g, b = r - back * 0.10, g - back * 0.17, b - back * 0.13
	r, g, b = r + belly * 0.06 + cloud * 0.16, g + belly * 0.08 + cloud * 0.10, b + belly * 0.07 + cloud * 0.09

	local path = abs(around - 0.25 + (Noise(0.5, v * 6, 1, 6) - 0.5) * 0.16)
	local gut = Step(0.13, 0.03, path) * (0.55 + 0.45 * Noise(around * 20, v * 30, 20, 30))
	r, g, b = Mix(r, 0.34, gut), Mix(g, 0.16, gut), Mix(b, 0.14, gut)

	local red = Step(0.06, 0, abs(Noise(around * 6 + bend, v * 8 + bend, 6, 8) - 0.5))
	local blue = Step(0.045, 0, abs(Noise(around * 11 - bend, v * 15 + bend, 11, 15) - 0.45)) * Step(0.35, 0.65, Noise(around * 4, v * 6, 4, 6))
	r, g, b = Mix(r, 0.62, red * 0.75), Mix(g, 0.10, red * 0.75), Mix(b, 0.14, red * 0.75)
	r, g, b = Mix(r, 0.34, blue * 0.7), Mix(g, 0.30, blue * 0.7), Mix(b, 0.55, blue * 0.7)

	if band then
		local saddle = 1 - belly
		r, g, b = Mix(r, 0.93 + grain * 0.1, saddle * 0.8), Mix(g, 0.80 + cloud * 0.2, saddle * 0.8), Mix(b, 0.58, saddle * 0.8)
	end

	local light = 0.70 + 0.30 * ridge ^ 0.5 + grain * 0.12
	local glint = max(0, 1 - abs(f - 0.32) * 6) * Step(0.5, 0.85, Noise(around * 14, v * 22, 14, 22))
	r, g, b = r * light + glint * 0.30, g * light + glint * 0.30, b * light + glint * 0.32
	return min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b))
end

local function Abyssal(u, v)
	local band = u >= SPAN and u < SPAN * 2
	local around = (u % SPAN) / SPAN
	local belly = Step(0.30, 0.05, abs(around - 0.75))
	local back = Step(0.40, 0.04, abs(around - 0.25))

	local warp = (Noise(around * 6, v * 10, 6, 10) - 0.5) * 0.45
	local s = v * 18 + warp
	local f = s - floor(s)
	local ridge = sin(f * pi)
	local crease = 1 - Step(0, 0.38, ridge)
	local scale = Noise(around * 42, v * 84, 42, 84) - 0.5

	local r, g, b = 0.09, 0.11, 0.14
	r, g, b = Mix(r, 0.03, back), Mix(g, 0.04, back), Mix(b, 0.06, back)
	r, g, b = Mix(r, 0.16, belly), Mix(g, 0.28, belly), Mix(b, 0.30, belly)
	r, g, b = r + scale * 0.05, g + scale * 0.06, b + scale * 0.07

	local bend = (Noise(around * 7, v * 11, 7, 11) - 0.5) * 1.1
	local vein = Step(0.05, 0, abs(Noise(around * 9 + bend, v * 12 + bend, 9, 12) - 0.5)) * Step(0.35, 0.75, Noise(around * 5, v * 7, 5, 7))
	local glow = min(1, vein * 0.85 + crease * 0.55 * (1 - belly * 0.5))

	if band then
		local saddle = 1 - belly
		r, g, b = Mix(r, 0.05, saddle * 0.8), Mix(g, 0.22 + scale * 0.1, saddle * 0.8), Mix(b, 0.26, saddle * 0.8)
		glow = max(glow, saddle * 0.35 * Step(0.4, 0.8, Noise(around * 16, v * 24, 16, 24)))
	end

	local light = (0.65 + 0.45 * ridge) * (1 - 0.4 * crease)
	local sheen = max(0, 1 - abs(f - 0.35) * 5) * Step(0.4, 0.8, Noise(around * 12, v * 18, 12, 18))

	r = r * light + glow * 0.08 + sheen * 0.12
	g = g * light + glow * 0.82 + sheen * 0.22
	b = b * light + glow * 0.74 + sheen * 0.26
	return min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b))
end

local function Rotting(u, v)
	local band = u >= SPAN and u < SPAN * 2
	local around = (u % SPAN) / SPAN
	local belly = Step(0.32, 0.05, abs(around - 0.75))
	local back = Step(0.38, 0.03, abs(around - 0.25))

	local warp = (Noise(around * 5, v * 9, 5, 9) - 0.5) * 0.5
	local s = v * 16 + warp
	local f = s - floor(s)
	local ridge = sin(f * pi)
	local crease = 1 - Step(0, 0.35, ridge)
	local rot = Noise(around * 9, v * 14, 9, 14) - 0.5
	local pore = Noise(around * 65, v * 130, 65, 130) - 0.5

	local r, g, b = 0.36, 0.40, 0.31
	r, g, b = Mix(r, 0.18, back), Mix(g, 0.21, back), Mix(b, 0.16, back)
	r, g, b = Mix(r, 0.48, belly), Mix(g, 0.49, belly), Mix(b, 0.38, belly)
	r, g, b = r + rot * 0.18 + pore * 0.08, g + rot * 0.16 + pore * 0.08, b + rot * 0.10 + pore * 0.06

	local mold = Step(0.55, 0.82, Noise(around * 12, v * 18, 12, 18))
	r, g, b = Mix(r, 0.14, mold * 0.7), Mix(g, 0.22, mold * 0.7), Mix(b, 0.11, mold * 0.7)

	local bone = Step(0.76, 0.92, ridge) * Step(0.45, 0.75, Noise(around * 7, v * 11, 7, 11)) * (1 - belly * 0.7)
	r, g, b = Mix(r, 0.86, bone), Mix(g, 0.82, bone), Mix(b, 0.68, bone)

	if band then
		local saddle = 1 - belly
		r, g, b = Mix(r, 0.28 + pore * 0.1, saddle * 0.8), Mix(g, 0.31, saddle * 0.8), Mix(b, 0.22, saddle * 0.8)
	end

	local light = (0.68 + 0.38 * ridge) * (1 - 0.45 * crease) + bone * 0.22
	r, g, b = r * light, g * light, b * light
	return min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b))
end

function Skin.Texel(u, v, style)
	if style == 6 then return Rotting(u, v) end
	if style == 5 then return Abyssal(u, v) end
	if style == 3 then return Parasite(u, v) end
	if not style or style == 4 then return EvilWorm.DefaultSkin(u, v) end
	if style == 2 then return Crawler(u, v) end
	local band = u >= SPAN and u < SPAN * 2
	local around = (u % SPAN) / SPAN
	local belly = Step(0.3, 0.05, abs(around - 0.75))
	local back = Step(0.36, 0.02, abs(around - 0.25))

	local warp = (Noise(around * 6, v * 11, 6, 11) - 0.5) * 0.55 + (Noise(around * 17, v * 29, 17, 29) - 0.5) * 0.16
	local s = v * RINGS + warp
	local f = s - floor(s)
	local ridge = sin(f * pi)
	local crease = 1 - Step(0, 0.3, ridge)
	local tone = Hash(floor(s) % RINGS, 7) - 0.5

	local r, g, b = 0.74, 0.43, 0.42
	r, g, b = Mix(r, 0.45, back), Mix(g, 0.21, back), Mix(b, 0.25, back)
	r, g, b = Mix(r, 0.86, belly), Mix(g, 0.66, belly), Mix(b, 0.58, belly)

	local blot = Noise(around * 5, v * 7, 5, 7) - 0.5
	local fine = Noise(around * 31, v * 67, 31, 67) - 0.5
	r, g, b = r + blot * 0.14 + fine * 0.07, g + blot * 0.02 + fine * 0.06, b + blot * 0.08 + fine * 0.05

	local bend = (Noise(around * 9, v * 13, 9, 13) - 0.5) * 0.9
	local cap = Step(0.055, 0, abs(Noise(around * 8 + bend, v * 10 + bend, 8, 10) - 0.5)) * Step(0.4, 0.7, Noise(around * 4, v * 5, 4, 5))
	local dorsal = Step(0.028, 0.004, abs(around - 0.25 + (Noise(0.5, v * 16, 1, 16) - 0.5) * 0.025))
	local blood = min(1, cap * 0.45 + dorsal * 0.6) * (1 - belly * 0.6)
	r, g, b = Mix(r, 0.36, blood), Mix(g, 0.05, blood), Mix(b, 0.12, blood)

	local light = 0.72 + 0.28 * ridge ^ 0.6 + 0.09 * sin(f * pi * 2) + tone * 0.08
	if band then
		local saddle = 1 - belly
		r, g, b = Mix(r, 0.88 + blot * 0.1, saddle), Mix(g, 0.55 + fine * 0.1, saddle), Mix(b, 0.42 + fine * 0.06, saddle)
		light = Mix(light, 0.92 + 0.08 * ridge + fine * 0.14, saddle)
		crease = crease * (1 - 0.8 * saddle)
	end
	light = light * (1 - 0.38 * crease)

	local speck = Noise(around * 90, v * 190, 90, 190)
	light = light - Step(0.78, 0.92, speck) * 0.14
	local bristle = Step(0.72, 0.9, Noise(around * 64, v * RINGS * 3, 64, RINGS * 3)) * Step(0.8, 1, ridge) * belly
	light = light + bristle * 0.18
	local glint = Step(0.8, 0.95, Noise(around * 46, v * 120, 46, 120)) * Step(0.55, 1, ridge) * Step(0.45, 0.8, Noise(around * 7, v * 8, 7, 8))
	r, g, b = r * light + glint * 0.28, g * light + glint * 0.24, b * light + glint * 0.24
	return min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b))
end

if not CLIENT then return end

local rt = GetRenderTargetEx("evil_worm_skin_2", SIZE, SIZE, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGBA8888)

EvilWorm.SkinMaterial = CreateMaterial("evil_worm_skin_2", "UnlitGeneric", {
	["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1, ["$nocull"] = 1,
})

local ROWS_PER_FRAME = 6
local style = CreateClientConVar("evil_worm_cl_look", "6", true, false, "Worm skin: 1 pink, 2 dark, 3 pale parasite, 4 raw flesh, 5 abyssal, 6 rotting", 1, 6)
local colorR = CreateClientConVar("evil_worm_cl_color_r", "150", true, false)
local colorG = CreateClientConVar("evil_worm_cl_color_g", "110", true, false)
local colorB = CreateClientConVar("evil_worm_cl_color_b", "104", true, false)
local rainbow = CreateClientConVar("evil_worm_cl_rainbow", "0", true, false, "Rainbow worm", 0, 1)

-- the default colour means "keep the original skin"
local function CustomColour()
local r, g, b = colorR:GetInt(), colorG:GetInt(), colorB:GetInt()
if r == 150 and g == 110 and b == 104 then return end
return { r / 255, g / 255, b / 255 }
end

function Skin.Paint()
local custom
if rainbow:GetBool() then
custom = { 1, 1, 1 } -- grey skin, the rainbow is tinted on top
else
custom = CustomColour()
end
local y, floor8, chosen = 0, 4, style:GetInt()
hook.Add("PreRender", "EvilWormSkin", function()
render.PushRenderTarget(rt)
if y == 0 then render.Clear(190, 112, 110, 255) end
cam.Start2D()
for row = y, min(y + ROWS_PER_FRAME, SIZE) - 1 do
local start, pr, pg, pb = 0
for x = 0, SIZE do
local r, g, b = -1, -1, -1
if x < SIZE then
r, g, b = Skin.Texel((x + 0.5) / SIZE, (row + 0.5) / SIZE, chosen)
if custom then
-- keeps the wrinkles and shading of the skin, changes only the colour
local k = min(1, (r * 0.3 + g * 0.59 + b * 0.11) * 1.8 + 0.05)
r, g, b = custom[1] * k, custom[2] * k, custom[3] * k
end
r, g, b = floor(r * 255 / floor8) * floor8, floor(g * 255 / floor8) * floor8, floor(b * 255 / floor8) * floor8
end
if r ~= pr or g ~= pg or b ~= pb then
if pr then
surface.SetDrawColor(pr, pg, pb, 255)
surface.DrawRect(start, row, x - start, 1)
end
start, pr, pg, pb = x, r, g, b
end
end
end
cam.End2D()
render.PopRenderTarget()
y = y + ROWS_PER_FRAME
if y >= SIZE then hook.Remove("PreRender", "EvilWormSkin") end
end)
end
Skin.Paint()
cvars.AddChangeCallback("evil_worm_cl_look", function() Skin.Paint() end, "EvilWormSkin")
-- repaint shortly after the colour stops changing
local function Signature()
return colorR:GetInt() .. " " .. colorG:GetInt() .. " " .. colorB:GetInt() .. " " .. rainbow:GetInt()
end
local painted = Signature()
timer.Create("EvilWormRecolor", 0.3, 0, function()
local now = Signature()
if now ~= painted then
painted = now
Skin.Paint()
end
end)
hook.Add("OnScreenSizeChanged", "EvilWormSkin", function() timer.Simple(1, Skin.Paint) end)