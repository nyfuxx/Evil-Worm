if not file.Exists("evil_api/init.lua", "LUA") then return end

local TAU = math.pi * 2
include("evil_worm/skin.lua")
include("evil_worm/cl_skin.lua")
include("evil_worm/cl_leech.lua")
local DELAY = 0.04
local SKIN_U, BAND_U, COL = 0, 0.375, 0.375
local skin = CreateMaterial("evil_worm_lit", "UnlitGeneric", {
	["$basetexture"] = "evil_worm/skin", ["$vertexcolor"] = 1, ["$nocull"] = 1,
})
local R = {}
local worms = {}

local smooth = CreateClientConVar("evil_worm_cl_hz", "60", false, false, "Mesh updates per second up close", 15, 60)
local shadows = CreateClientConVar("evil_worm_cl_shadows", "1", true, false)
local detail = CreateClientConVar("evil_worm_cl_detail", "2", true, false, "0 low, 1 medium, 2 high", 0, 2)

local LODS = {
	{ dist = 1e9, sides = 14, per = 3, step = 1, rate = 1 / 60, level = 2 },
	{ dist = 1e9, sides = 10, per = 2, step = 1, rate = 1 / 60, level = 1 },
	{ dist = 1e9, sides = 6, per = 1, step = 2, rate = 1 / 60, level = 0 },
}

local DOME = {
	{ 0.3, 0.93 }, { 0.56, 0.79 }, { 0.77, 0.58 }, { 0.92, 0.32 },
}

EvilWorm.SkinFallback = skin

if Evil.StomachView then
Evil.StomachView({
	class = "evil_worm",
	title = "Evil Worm stomach",
	top = 96,
	columns = {
		{ "Health", 60, function(v) return tostring(v.health or "-"), v.health or 0 end },
	},
})
end

local function Lod(distance)
	local cap = detail:GetInt()
	for _, lod in ipairs(LODS) do
		if distance < lod.dist and lod.level <= cap then return lod end
	end
	return LODS[#LODS]
end

local shade, tint = nil, 1
local hue
local fury = 0
local AXES = { Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1) }
local gloss = CreateClientConVar("evil_worm_cl_gloss", "1", true, false, "Wet reflections strength", 0, 2)
local UPZ = Vector(0, 0, 1)
local eye, shine = Vector(), 1

local function LightSource(cube)
	local dir, r, g, b = Vector(0, 0, 0.05), 0, 0, 0
	for k = 1, 6 do
		local c = cube[k]
		dir:Add(AXES[k] * (c.x + c.y + c.z))
		r, g, b = math.max(r, c.x), math.max(g, c.y), math.max(b, c.z)
	end
	dir:Normalize()
	cube.dir = dir
	cube.r = math.min(1, 0.04 + math.sqrt(r) * 1.15)
	cube.g = math.min(1, 0.04 + math.sqrt(g) * 1.15)
	cube.b = math.min(1, 0.04 + math.sqrt(b) * 1.15)
end

local function Gloss(vert, pos, normal, u, v)
	if not shade.dir then LightSource(shade) end
	local view = eye - pos
	view:Normalize()
	local half = view + shade.dir
	half:Normalize()
	local spot = math.max(0, normal:Dot(half)) ^ 36
	local rim = (1 - math.max(0, normal:Dot(view))) ^ 4
	local sheen = math.max(0, normal:Dot(UPZ)) ^ 8
	local s = (spot * 0.65 + rim * 0.22 + sheen * 0.06) * shine * 255
	vert.gr = math.min(255, s * shade.r)
	vert.gg = math.min(255, s * shade.g)
	vert.gb = math.min(255, s * shade.b)
end

local pool, used = {}, 0
local function Channel(value)
	return math.min(255, math.min(1.15, 0.06 + math.sqrt(value) * 1.18) * 255 * tint)
end

local function Paint(color, normal)
	local x, y, z = normal.x * normal.x, normal.y * normal.y, normal.z * normal.z
	local a = shade[normal.x > 0 and 1 or 2]
	local b = shade[normal.y > 0 and 3 or 4]
	local c = shade[normal.z > 0 and 5 or 6]
	color.r = Channel(a.x * x + b.x * y + c.x * z)
	color.g = Channel(a.y * x + b.y * y + c.y * z)
	color.b = Channel(a.z * x + b.z * y + c.z * z)
	if fury > 0 then
		color.r = math.min(255, color.r * (1 + 0.6 * fury) + 40 * fury)
		color.g = color.g * (1 - 0.6 * fury)
		color.b = color.b * (1 - 0.6 * fury)
	end
	if hue then
		color.r, color.g, color.b = color.r * hue.r / 255, color.g * hue.g / 255, color.b * hue.b / 255
	end
end

local function Vertex(pos, normal, tangent, u, v)
	used = used + 1
	local vert = pool[used]
	if not vert then
		vert = { userdata = { 0, 0, 0, 1 }, color = Color(255, 255, 255) }
		pool[used] = vert
	end
	vert.pos, vert.normal, vert.u, vert.v = pos, normal, u, v
	Paint(vert.color, normal)
	if shine > 0 then
		Gloss(vert, pos, normal, u, v)
		local c = vert.color
		c.r, c.g, c.b = math.min(255, c.r + vert.gr * 0.8), math.min(255, c.g + vert.gg * 0.8), math.min(255, c.b + vert.gb * 0.8)
	end
	local data = vert.userdata
	data[1], data[2], data[3] = tangent.x, tangent.y, tangent.z
	return vert
end

local function Spline(a, b, c, d, t)
	local t2, t3 = t * t, t * t * t
	local pos = (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t2 + (b * 3 - a - c * 3 + d) * t3) * 0.5
	local slope = (c - a) + (a * 2 - b * 5 + c * 4 - d) * (2 * t) + (b * 3 - a - c * 3 + d) * (3 * t2)
	return pos, slope
end

function R:Light()
	local cubes = self.Cubes or {}
	local radius = EvilWorm.Setting("radius") * (self.Girth or 1)
	local sample
	for i = 1, #self.Pts do
		if (i - 1) % 3 == 0 then
			local pos = self.Pts[i] + Vector(0, 0, radius * 0.9)
			sample = {}
			for k, axis in ipairs(AXES) do
				sample[k] = render.ComputeLighting(pos, axis) + render.ComputeDynamicLighting(pos, axis)
			end
		end
		cubes[i] = sample
	end
	for i = #cubes, #self.Pts + 1, -1 do cubes[i] = nil end
	self.Cubes = cubes
end

local function Blend(a, b, t)
	local out = {}
	for k = 1, 6 do out[k] = a[k] * (1 - t) + b[k] * t end
	return out
end

function R:Rings(lod)
	local p, n = self.Pts, #self.Pts
	local radius = EvilWorm.Setting("radius") * (self.Girth or 1)
	local body, tail = EvilWorm.Shape()
	local rest = self.Link or EvilWorm.Setting("segment_length")

	local ids = { 1 }
	for i = 1 + lod.step, n - 1, lod.step do ids[#ids + 1] = i end
	ids[#ids + 1] = n

	local rings = {}
	local upright = Vector(0, 0, 1)
	local up = upright
	local v = 0
	local last = (#ids - 1) * lod.per
	for k = 0, last do
		local s = math.min(math.floor(k / lod.per) + 1, #ids - 1)
		local frac = k / lod.per - (s - 1)
		local a, b = ids[s], ids[s + 1]
		local pos, slope = Spline(p[ids[math.max(s - 1, 1)]], p[a], p[b], p[ids[math.min(s + 2, #ids)]], frac)
		local dir = -slope:GetNormalized()
		if dir:LengthSqr() < 0.5 then dir = (p[a] - p[b]):GetNormalized() end

		up = up * 0.85 + upright * 0.15
		up = up - dir * up:Dot(dir)
		if up:LengthSqr() < 0.001 then up = dir:Cross(Vector(0, 1, 0)) end
		up = up:GetNormalized()
		local side = up:Cross(dir)

		local t = (a - 1 + frac * (b - a)) / (n - 1)
		local squash = math.Clamp(math.sqrt(rest * (b - a) / math.max(p[a]:Distance(p[b]), 1)), 0.78, 1.3)
		local bulge = 1
		if EvilWorm.Setting("swallow_alive") == 1 then
bulge = bulge + EvilWorm.Belly(self, t, (n - 1) * rest)
else
for _, at in ipairs(self.Meals or {}) do
local spot = 0.08 + math.min(at, 1) * 0.6
local near = math.max(0, 1 - math.abs(t - spot) / 0.09)
bulge = bulge + near * near * (3 - 2 * near) * 0.8 * (1 - math.min(at, 1) * 0.6)
end
end
if (self.Lay or -1) >= 0 then
			local near = math.max(0, 1 - math.abs(t - (0.35 + self.Lay * 0.65)) / 0.1)
			bulge = bulge + near * near * (3 - 2 * near) * 0.9
		end
		local ride = EvilWorm.RideBulge(self, t)
local band = t > 0.2 and t < 0.33
		if band then bulge = bulge * (1 + 0.09 * math.sin((t - 0.2) / 0.13 * math.pi)) end
		if t < 0.09 then bulge = bulge * (0.84 + 0.16 * t / 0.09) end
		local fold = 1
		if lod.per >= 2 and k % lod.per == 0 and k > 0 and not band then fold = 0.935 end
		local r = radius * math.max(EvilWorm.Profile(t, body, tail), 0.12) * squash * bulge * fold + radius * 0.9 * ride
		if k > 0 then v = v + rest * (b - a) / lod.per / 96 end

		local light = Blend(self.Cubes[a] or self.Cubes[#self.Cubes], self.Cubes[b] or self.Cubes[#self.Cubes], frac)
		rings[#rings + 1] = { light = light, pos = pos, dir = dir, side = side, up = up, r = r, v = v, band = band, cache = {} }
	end
	return rings
end

local function Point(ring, s, sides, offset)
	local key = offset > 0 and s + 100 or s
	local found = ring.cache[key]
	if found then return found end
	shade = ring.light
	local a = s / sides * TAU
	local c, sn = math.cos(a), math.sin(a)
	local normal = ring.side * c + ring.up * sn
	found = Vertex(ring.pos + normal * ring.r, normal, ring.up * c - ring.side * sn, offset + s / sides * COL, ring.v)
ring.cache[key] = found
	return found
end

function R:Rebuild(lod)
	used = 0
	tint = self.Dead and 0.65 or 1
	eye = EyePos()
	local rainbow = GetConVar("evil_worm_cl_rainbow")
	hue = rainbow and rainbow:GetBool() and HSVToColor((CurTime() * 60) % 360, 0.85, 1) or nil
	fury = self.Rage and 0.75 + 0.25 * math.sin(CurTime() * 8) or 0
	shine = lod.level > 0 and gloss:GetFloat() * (self.Dead and 0.3 or 1) or 0
	self.ViewAt = Vector(eye)
	local rings = R.Rings(self, lod)
	local sides = lod.sides
	local verts, count = {}, 0
	local function tri(a, b, c)
		verts[count + 1], verts[count + 2], verts[count + 3] = a, b, c
		count = count + 3
	end
	local function strip(a, b)
		for s = 1, sides do
			tri(a[s], a[s + 1], b[s])
			tri(a[s + 1], b[s + 1], b[s])
		end
	end

	for k = 1, #rings - 1 do
		local a, b = rings[k], rings[k + 1]
		local offset = a.band and BAND_U or SKIN_U
		for s = 0, sides - 1 do
			local a0, a1 = Point(a, s, sides, offset), Point(a, s + 1, sides, offset)
			local b0, b1 = Point(b, s, sides, offset), Point(b, s + 1, sides, offset)
			tri(a0, a1, b0)
			tri(a1, b1, b0)
		end
	end

	local head, last = rings[1], rings[#rings]
	shade = last.light
	local tip = Vertex(last.pos - last.dir * last.r * 2.5, -last.dir, last.side, 0.09, last.v + 0.05)
	for s = 0, sides - 1 do
		tri(Point(last, s, sides, SKIN_U), tip, Point(last, s + 1, sides, SKIN_U))
	end

	shade = head.light
	local size = head.r
	local before = {}
	for s = 0, sides do before[s + 1] = Point(head, s, sides, SKIN_U) end
	for i, step in ipairs(DOME) do
		shade = head.light
		local forward, spread = step[1], step[2]
		local ring = {}
		for s = 0, sides do
			local a = s / sides * TAU
			local c, sn = math.cos(a), math.sin(a)
			local out = head.side * c + head.up * sn
			local pos = head.pos + head.dir * (size * forward) + out * (size * spread)
			local normal = (out * spread + head.dir * forward):GetNormalized()
			ring[s + 1] = Vertex(pos, normal, head.up * c - head.side * sn, SKIN_U + s / sides * COL, head.v - i * 0.04)
		end
		strip(ring, before)
		before = ring
	end
	local nose = Vertex(head.pos + head.dir * size, head.dir, head.side, 0.18, head.v - 0.2)
	for s = 1, sides do tri(before[s], nose, before[s + 1]) end

	if self.Mesh then self.Mesh:Destroy() end
	self.Mesh = Mesh(EvilWorm.SkinMaterial or skin)
	self.Mesh:BuildFromTriangles(verts)

end
local shadowMat = CreateMaterial("evil_worm_floorshadow", "UnlitGeneric", {
["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1,
})
function R:Ground()
local marks = {}
local radius = EvilWorm.Setting("radius") * (self.Girth or 1)
local body, tail = EvilWorm.Shape()
local n = #self.Pts
local ids = {}
for i = 1, n, 2 do ids[#ids + 1] = i end
if ids[#ids] ~= n then ids[#ids + 1] = n end
for _, i in ipairs(ids) do
local from = self.Pts[i]
local cube = self.Cubes[i]
if not cube.dir then LightSource(cube) end
local lean = Vector(-cube.dir.x, -cube.dir.y, 0) * radius * 0.15
local tr = util.TraceLine({ start = from, endpos = from + lean - Vector(0, 0, 220), mask = MASK_SOLID_BRUSHONLY })
if tr.Hit and not tr.StartSolid then
local along = self.Pts[math.max(i - 1, 1)] - self.Pts[math.min(i + 1, n)]
local side = along:Cross(tr.HitNormal)
side:Normalize()
side:Mul(radius * math.max(EvilWorm.Profile((i - 1) / math.max(n - 1, 1), body, tail), 0.2) * 1.35)
local pos = tr.HitPos + tr.HitNormal * 0.7
marks[i] = { l = pos - side, c = pos, r = pos + side, a = 145 * (1 - tr.Fraction) }
end
end
local verts = {}
local function v(pos, a) verts[#verts + 1] = { pos = pos, color = Color(0, 0, 0, a), u = 0, v = 0 } end
for j = 1, #ids - 1 do
local p, q = marks[ids[j]], marks[ids[j + 1]]
if p and q then
for _, k in ipairs({ "l", "r" }) do
v(p[k], 0) v(p.c, p.a) v(q[k], 0)
v(p.c, p.a) v(q.c, q.a) v(q[k], 0)
end
end
end
if self.Shadow then self.Shadow:Destroy() self.Shadow = nil end
if #verts > 0 then
self.Shadow = Mesh(shadowMat)
self.Shadow:BuildFromTriangles(verts)
end
end
local function Curve(p0, p1, p2, p3, t)
local t2, t3 = t * t, t * t * t
return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)
end
function R:Sample(now)
local snaps = self.Snaps
local at = now + self.Offset - DELAY
while snaps[4] and snaps[3].time <= at do table.remove(snaps, 1) end
local k = (snaps[3] and snaps[2].time <= at) and 2 or 1
local a, b = snaps[k], snaps[k + 1] or snaps[k]
local before, after = snaps[k - 1] or a, snaps[k + 2] or b
local span = b.time - a.time
local alpha = span > 0 and (at - a.time) / span or 1
local done = alpha >= 1 and not snaps[k + 2]
alpha = math.Clamp(alpha, 0, 1)
local pts = self.Pts or {}
local n = #b.pts
for i = 1, n do
local to = b.pts[i]
local from = a.pts[i] or to
local p0, p3 = before.pts[i] or from, after.pts[i] or to
local p = pts[i]
if not p then
p = Vector()
pts[i] = p
end
p:SetUnpacked(Curve(p0.x, from.x, to.x, p3.x, alpha), Curve(p0.y, from.y, to.y, p3.y, alpha), Curve(p0.z, from.z, to.z, p3.z, alpha))
end
for i = #pts, n + 1, -1 do pts[i] = nil end
self.Pts = pts
return done
end
local budgetFrame, budget = 0, 16
local function Hidden(worm)
local to = worm.Center - EyePos()
local distance = to:Length()
if distance <= worm.Size then return false end
return to:Dot(EyeVector()) < distance * 0.25 - worm.Size
end
local auto = CreateClientConVar("evil_worm_cl_auto", "0", false, false, "Lower worm quality when the frame rate drops", 0, 1)
local average, slow = 1 / 60, false
hook.Add("Think", "EvilWormFrameRate", function()
average = average + (math.min(RealFrameTime(), 0.1) - average) * 0.05
if average > 1 / 45 then slow = true elseif average < 1 / 58 then slow = false end
end)
function R:Update()
if not self.Snaps or not self.Snaps[1] then return end
local now = RealTime()
if self.Fresh then
self.Fresh, self.Settled = false, false
end
if EvilWorm.Riding(self) then self.Settled = false end
local rainbow = GetConVar("evil_worm_cl_rainbow")
if rainbow and rainbow:GetBool() then self.Settled = false end
local moved = self.ViewAt and self.ViewAt:DistToSqr(EyePos()) > 2304
if self.Mesh and ((self.Settled and not moved) or now < (self.NextMesh or 0)) then return end
if self.Mesh and self.Center and Hidden(self) then return end
local frame = FrameNumber()
if budgetFrame ~= frame then budgetFrame, budget = frame, 16 end
if budget <= 0 and self.Mesh then return end
budget = budget - 1
local done = R.Sample(self, now)
local pts = self.Pts
local lo, hi = Vector(pts[1]), Vector(pts[1])
for _, p in ipairs(pts) do
lo.x, lo.y, lo.z = math.min(lo.x, p.x), math.min(lo.y, p.y), math.min(lo.z, p.z)
hi.x, hi.y, hi.z = math.max(hi.x, p.x), math.max(hi.y, p.y), math.max(hi.z, p.z)
end
local pad = Vector(96, 96, 96)
self:SetRenderBoundsWS(lo - pad, hi + pad)
self.Center = (lo + hi) * 0.5
self.Size = lo:Distance(hi) * 0.5 + 96
local to = self.Center - EyePos()
local distance = to:Length()
local size = lo:Distance(hi) * 0.5 + 96
local lod = Lod(math.max(0, distance - size * 0.5))
local rate = 1 / math.Clamp(smooth:GetInt(), 15, 60)
if slow and auto:GetBool() then
rate = rate * 1.6
if lod.level == 2 then lod = LODS[2] end
end
self.NextMesh = now + rate - 0.004
self.Settled = done
local fresh = now >= (self.NextLight or 0) or not self.Cubes or #self.Cubes ~= #pts
if fresh then R.Light(self) end
R.Rebuild(self, lod)
if fresh then
self.NextLight = now + 0.15
end
if not shadows:GetBool() then
if self.Shadow then self.Shadow:Destroy() self.Shadow = nil end
elseif fresh or now >= (self.NextShadow or 0) then
self.NextShadow = now + 0.025
R.Ground(self)
end
end
local simple = CreateClientConVar("evil_worm_cl_simple", "0", false, false)
local reported = false
local function Report(problem)
if reported then return end
reported = true
print("[Evil Worm] drawing failed: " .. tostring(problem))
chat.AddText(Color(255, 90, 90), "[Evil Worm] drawing failed, check the console")
end
local function Textured(worm)
local ok, problem = pcall(function()
render.SetMaterial(EvilWorm.SkinMaterial or skin)
worm.Mesh:Draw()
end)
if not ok then
Report(problem)
worm.Broken = true
end
end
-- Halo de la pistola de fisicas, igual al de Garry's Mod (halo.Add no sirve con mallas)
local haloCvar = GetConVar("physgun_halo")
local matCopy, matAdd = Material("pp/copy"), Material("pp/add")
local function Halo(worm)
local scene = render.GetRenderTarget()
local store, blur = render.GetScreenEffectTexture(0), render.GetScreenEffectTexture(1)
local c = worm.Grabber:GetWeaponColor() + VectorRand() * 0.3
local size = math.random(1, 2)
render.CopyRenderTargetToTexture(store)
render.Clear(0, 0, 0, 255, false, true)
cam.Start3D()
render.SetStencilEnable(true)
render.SuppressEngineLighting(true)
render.SetStencilWriteMask(1)
render.SetStencilTestMask(1)
render.SetStencilReferenceValue(1)
render.SetStencilCompareFunction(STENCIL_ALWAYS)
render.SetStencilPassOperation(STENCIL_REPLACE)
render.SetStencilFailOperation(STENCIL_KEEP)
render.SetStencilZFailOperation(STENCIL_KEEP)
render.SetMaterial(EvilWorm.SkinMaterial or skin)
worm.Mesh:Draw()
render.SetStencilCompareFunction(STENCIL_EQUAL)
render.SetStencilPassOperation(STENCIL_KEEP)
cam.Start2D()
surface.SetDrawColor(math.Clamp(c.x * 255, 0, 255), math.Clamp(c.y * 255, 0, 255), math.Clamp(c.z * 255, 0, 255), 255)
surface.DrawRect(0, 0, ScrW(), ScrH())
cam.End2D()
render.SuppressEngineLighting(false)
render.SetStencilEnable(false)
cam.End3D()
render.CopyRenderTargetToTexture(blur)
render.BlurRenderTarget(blur, size, size, 1)
render.SetRenderTarget(scene)
matCopy:SetTexture("$basetexture", store)
matCopy:SetString("$color", "1 1 1")
matCopy:SetString("$alpha", "1")
render.SetMaterial(matCopy)
render.DrawScreenQuad()
render.SetStencilEnable(true)
render.SetStencilCompareFunction(STENCIL_NOTEQUAL)
matAdd:SetTexture("$basetexture", blur)
render.SetMaterial(matAdd)
for _ = 0, 1 do render.DrawScreenQuad() end
render.SetStencilEnable(false)
render.SetStencilTestMask(0)
render.SetStencilWriteMask(0)
render.SetStencilReferenceValue(0)
end
hook.Add("PostDrawEffects", "EvilWormHalo", function()
if haloCvar and not haloCvar:GetBool() then return end
for worm in pairs(worms) do
if IsValid(worm) and IsValid(worm.Grabber) and worm.Mesh and not worm.Broken and not worm:IsDormant() and not (worm.Center and Hidden(worm)) then
Halo(worm)
end
end
end)
local function Simple(worm)
local radius = EvilWorm.Setting("radius") * (worm.Girth or 1)
local body, tail = EvilWorm.Shape()
local n = #worm.Pts
render.SetColorMaterial()
for i = 1, n do
local r = radius * math.max(EvilWorm.Profile((i - 1) / math.max(n - 1, 1), body, tail), 0.2)
render.DrawSphere(worm.Pts[i], r, 10, 8, i == 1 and Color(90, 20, 30) or Color(190, 100, 105))
end
end
net.Receive("EvilWormBody", function()
local e = net.ReadEntity()
local stamp = net.ReadDouble()
local grabber, joint, frozen = net.ReadEntity(), net.ReadUInt(7), net.ReadBool()
local pts, meals = {}, {}
for i = 1, net.ReadUInt(7) do pts[i] = net.ReadVector() end
local girth, link = net.ReadFloat(), net.ReadFloat()
local open, isDead = net.ReadBool(), net.ReadBool()
for i = 1, net.ReadUInt(3) do meals[i] = net.ReadFloat() end
local lay, rage = net.ReadFloat(), net.ReadBool()
if not IsValid(e) then return end
local snaps = e.Snaps or {}
local newest = snaps[#snaps]
if newest and stamp <= newest.time then return end
snaps[#snaps + 1] = { time = stamp, pts = pts }
while #snaps > 12 do table.remove(snaps, 1) end
local offset = stamp - RealTime()
if not e.Offset or math.abs(offset - e.Offset) > 0.25 then
e.Offset = offset
else
e.Offset = e.Offset + (offset - e.Offset) * 0.05
end
e.Snaps = snaps
e.Grabber, e.GrabJoint, e.Frozen = grabber, joint, frozen
e.Target, e.Girth, e.Link, e.Open, e.Dead, e.Meals = pts, girth, link, open, isDead, meals
e.Lay, e.Rage = lay, rage
e.Fresh = true
worms[e] = true
end)
hook.Add("Think", "EvilWormUpdate", function()
for worm in pairs(worms) do
if not IsValid(worm) then
if worm.Mesh then worm.Mesh:Destroy() worm.Mesh = nil end
if worm.Shadow then worm.Shadow:Destroy() worm.Shadow = nil end
worms[worm] = nil
elseif not worm.Broken then
local ok, problem = pcall(R.Update, worm)
if not ok then
Report(problem)
worm.Broken = true
end
end
end
end)
hook.Add("PostDrawOpaqueRenderables", "EvilWormDraw", function(depth, _, sky3d)
if depth or sky3d then return end
for worm in pairs(worms) do
if IsValid(worm) and not worm:IsDormant() and worm.Target then
if worm.Center and Hidden(worm) then
elseif not simple:GetBool() and not worm.Broken and worm.Mesh then
Textured(worm)
else
worm.Pts = worm.Target
Simple(worm)
end
end
end
end)
concommand.Add("evil_worm_cl_debug", function()
print("skin missing:", skin:IsError())
for worm in pairs(worms) do
print(worm, "points:", worm.Target and #worm.Target, "mesh:", worm.Mesh ~= nil, "broken:", worm.Broken == true)
end
print("worms known:", table.Count(worms))
end)
hook.Add("PostDrawTranslucentRenderables", "EvilWormShadows", function(depth, sky)
if depth or sky or not shadows:GetBool() then return end
for worm in pairs(worms) do
if IsValid(worm) and worm.Shadow and not worm:IsDormant() and not (worm.Center and Hidden(worm)) then
render.SetMaterial(shadowMat)
worm.Shadow:Draw()
end
end
end)