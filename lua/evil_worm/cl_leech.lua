local TAU = math.pi * 2
local UPZ = Vector(0, 0, 1)
local SIDES = 20

local bone = CreateMaterial("evil_worm_fang_static", "UnlitGeneric", {
	["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$nocull"] = 1,
})
local flesh = CreateMaterial("evil_worm_lips", "UnlitGeneric", {
	["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$nocull"] = 1,
})

local SKIN_SPAN = 0.375
local FANG_SIDES = 5
local FANG_STEPS = 3
local LEVELS = 6
local AXES = { Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1) }
local AHEAD = Vector(1, 0, 0)

local OUTER = Color(255, 255, 255)
local LIP = Color(255, 205, 205)
local GUM = Color(175, 70, 80)
local DEEP = Color(45, 8, 12)
local ENAMEL = Color(240, 232, 205)
local STAIN = Color(150, 112, 72)

local RINGS = {
	{ radius = 1.08, depth = 1.40, count = 14, length = 0.52, width = 0.11, spin = 0.35 },
	{ radius = 0.76, depth = 1.20, count = 10, length = 0.40, width = 0.09, spin = -0.6 },
	{ radius = 0.48, depth = 1.09, count = 7, length = 0.28, width = 0.07, spin = 0.9 },
}

local states = {}
local frames = {}

local function Radial(a) return Vector(0, -math.cos(a), math.sin(a)) end
local function At(a, radius, depth) return AHEAD * depth + Radial(a) * radius end

local function Add(list, pos, normal, colour, shade, u, v)
	local k = shade * (0.8 + 0.2 * normal.z)
	list[#list + 1] = { pos = pos, u = u or 0, v = v or 0,
		color = Color(math.min(255, colour.r * k), math.min(255, colour.g * k), math.min(255, colour.b * k)) }
end

local function Fang(list, root, axis, inward, length, width)
	local across = axis:Cross(inward)
	across:Normalize()
	local previous
	for step = 0, FANG_STEPS do
		local t = step / FANG_STEPS
		local centre = root + axis * (length * (0.85 * t - 0.3 * t * t)) + inward * (length * (0.2 * t + 0.75 * t * t))
		local tangent = axis * (0.85 - 0.6 * t) + inward * (0.2 + 1.5 * t)
		tangent:Normalize()
		local normal = across:Cross(tangent)
		normal:Normalize()
		local thick = width * (1 - t) ^ 0.8
		local k = math.min(1, t * 1.6)
		local ring = { colour = Color(Lerp(k, STAIN.r, ENAMEL.r), Lerp(k, STAIN.g, ENAMEL.g), Lerp(k, STAIN.b, ENAMEL.b)) }
		for s = 0, FANG_SIDES do
			local a = s / FANG_SIDES * TAU
			local out = across * math.cos(a) + normal * math.sin(a)
			ring[s] = { pos = centre + out * thick, normal = out, shade = 0.95 + 0.2 * math.max(0, math.sin(a)) }
		end
		if previous then
			for s = 0, FANG_SIDES - 1 do
				local p, q, u, v = previous[s], previous[s + 1], ring[s], ring[s + 1]
				Add(list, p.pos, p.normal, previous.colour, p.shade) Add(list, q.pos, q.normal, previous.colour, q.shade) Add(list, u.pos, u.normal, ring.colour, u.shade)
				Add(list, q.pos, q.normal, previous.colour, q.shade) Add(list, v.pos, v.normal, ring.colour, v.shade) Add(list, u.pos, u.normal, ring.colour, u.shade)
			end
		end
		previous = ring
	end
end

local function Build(list, material)
	local built = Mesh(material)
	built:BuildFromTriangles(list)
	return built
end

local function Frame(level)
	if frames[level] then return frames[level] end
	local open = level / LEVELS
	local wide = 0.55 + 0.6 * open
	local shape = {
		{ 1.04, 0.05, OUTER, 0 },
		{ 1.02 + 0.08 * open, 0.55, OUTER, 0 },
		{ wide * 1.2, 1.1, OUTER, 0 },
		{ wide * 1.36, 1.45, LIP, 1 },
		{ wide * 1.24, 1.6, LIP, 1 },
		{ wide * 1.08, 1.45, GUM, 1 },
		{ wide * 0.76, 1.18, GUM, 0 },
		{ wide * 0.46, 1.07, GUM, 0 },
		{ 0.02, 1.03, DEEP, 0 },
	}
	local rows = {}
	local v = 0
	for i, p in ipairs(shape) do
		local row = {}
		local before, after = shape[math.max(i - 1, 1)], shape[math.min(i + 1, #shape)]
		local dr, dd = after[1] - before[1], after[2] - before[2]
		v = v - 0.07
		for s = 0, SIDES do
			local a = s / SIDES * TAU
			local pucker = 1 + math.sin(a * 8) * 0.07 * p[4] + math.sin(a * 3) * 0.03 * p[4]
			local normal = Radial(a) * dd - AHEAD * dr
			normal:Normalize()
			row[s] = { pos = At(a, p[1] * pucker, p[2]), normal = normal, u = s / SIDES * SKIN_SPAN, v = v,
				shade = s % 2 == 0 and 1.05 or 0.88, colour = p[3] }
		end
		rows[i] = row
	end
	local list = {}
	local function put(x) Add(list, x.pos, x.normal, x.colour, x.shade, x.u, x.v) end
	for i = 1, #rows - 1 do
		for s = 0, SIDES - 1 do
			local p, q, x, y = rows[i][s], rows[i][s + 1], rows[i + 1][s], rows[i + 1][s + 1]
			put(p) put(q) put(x)
			put(q) put(y) put(x)
		end
	end
	local frame = { lips = Build(list, flesh), fangs = {} }
	for index, ring in ipairs(RINGS) do
		list = {}
		for t = 1, ring.count do
			local a = t / ring.count * TAU
			local inward = Radial(a) * -1
			local bend = 0.3 * open + (1 - open) * 0.5
			local axis = AHEAD * (1 - bend * 0.5) + inward * bend
			axis:Normalize()
			local lean = inward * (1 - bend * 0.5) - AHEAD * bend
			lean:Normalize()
			local scale = t % 2 == 0 and 1 or 0.74
			Fang(list, At(a, ring.radius * wide, ring.depth - 0.04), axis, lean, ring.length * scale, ring.width * scale)
		end
		frame.fangs[index] = Build(list, bone)
	end
	frames[level] = frame
	return frame
end

local function Place(base, angles, size, roll)
	local matrix = Matrix()
	matrix:SetTranslation(base)
	matrix:SetAngles(angles)
	matrix:Rotate(Angle(0, 0, roll))
	matrix:SetScale(Vector(size, size, size))
	return matrix
end

local function DrawMouth(base, fwd, size, open, now, light)
	local source = EvilWorm.SkinMaterial or EvilWorm.SkinFallback
	flesh:SetTexture("$basetexture", source:GetTexture("$basetexture"))
	local tone = Vector(light, light, light)
	flesh:SetVector("$color2", tone)
	bone:SetVector("$color2", tone)

	local frame = Frame(math.Clamp(math.Round(open * LEVELS), 0, LEVELS))
	local angles = fwd:Angle()

	cam.PushModelMatrix(Place(base, angles, size, 0))
	render.SetMaterial(flesh)
	frame.lips:Draw()
	cam.PopModelMatrix()

	render.SetMaterial(bone)
	for index, ring in ipairs(RINGS) do
		cam.PushModelMatrix(Place(base, angles, size, math.deg(now * ring.spin) % 360))
		frame.fangs[index]:Draw()
		cam.PopModelMatrix()
	end
end

EvilWorm.DrawMouth = DrawMouth

function EvilWorm.Belly(worm, t, total)
	local half = math.Clamp(EvilWorm.Setting("radius") * (worm.Girth or 1) * 2.6 / math.max(total, 1), 0.08, 0.2)
	local bulge = 0

	local function Ball(spot, strength)
		local x = (t - spot) / half
		if math.abs(x) < 1 then bulge = bulge + (0.5 + 0.5 * math.cos(x * math.pi)) ^ 0.6 * strength end
	end

	for _, at in ipairs(worm.Meals or {}) do
		local done = math.Clamp(at, 0, 1)
		Ball(0.09 + done * 0.6, 1.5 * (1 - done * 0.45))
	end
	local start = worm:GetNW2Float("EvilWormChew", 0)
	if start > 0 then
		local done = math.Clamp((CurTime() - start) / EvilWorm.ChewTime(), 0, 1)
		Ball(Lerp(done, -half * 0.6, 0.09), 1.5 * done)
	end
	return bulge
end

local function RemoveBody(state)
	if IsValid(state.body) then state.body:Remove() end
	state.body = nil
end

local function MakeBody(prey)
	local model = prey:GetModel()
	if not model then return end
	local body = ClientsideModel(model, RENDERGROUP_OPAQUE)
	if not IsValid(body) then return end
	body:SetNoDraw(true)
	body:SetSkin(prey:GetSkin() or 0)
	for i = 0, prey:GetNumBodyGroups() - 1 do body:SetBodygroup(i, prey:GetBodygroup(i)) end
	body:SetMaterial(prey:GetMaterial())
	if prey:IsPlayer() then
		local colour = prey:GetPlayerColor()
		body.GetPlayerColor = function() return colour end
	end
	local sequence = body:LookupSequence("idle_all_01")
	if sequence < 0 then sequence = body:LookupSequence("idle_subtle") end
	if sequence >= 0 then body:ResetSequence(sequence) end
	return body
end

local THRASH = {
	{ "ValveBiped.Bip01_Spine2", 14, 9, 0 },
	{ "ValveBiped.Bip01_Head1", 24, 11, 1 },
	{ "ValveBiped.Bip01_L_UpperArm", 55, 12, 2 },
	{ "ValveBiped.Bip01_R_UpperArm", 55, 10, 4 },
	{ "ValveBiped.Bip01_L_Forearm", 40, 15, 3 },
	{ "ValveBiped.Bip01_R_Forearm", 40, 14, 5 },
}

local function DrawBody(state, mouth, out, progress, now)
	local body = state.body
	if not IsValid(body) then return end
	local mins, maxs = body:GetModelBounds()
	local height = math.max(maxs.z - mins.z, 24)
	local bites = TAU * 7
	local pull = progress - math.sin(progress * bites) / bites * 0.85
	local fight = 1 - progress * 0.6

	local ang = out:Angle()
	ang:RotateAroundAxis(ang:Right(), -90)
	ang:RotateAroundAxis(out, math.sin(now * 8) * 18 * fight)

	local shake = VectorRand() * (0.6 * fight)
	body:SetPos(mouth - out * (pull * height * 0.97) + shake)
	body:SetAngles(ang)
	for _, t in ipairs(THRASH) do
		local bone = body:LookupBone(t[1])
		if bone then
			local wave = math.sin(now * t[3] + t[4]) * t[2] * fight
			body:ManipulateBoneAngles(bone, Angle(wave * 0.5, wave, 0))
		end
	end
	body:SetupBones()

	local clipping = render.EnableClipping(true)
	render.PushCustomClipPlane(out, out:Dot(mouth))
	body:DrawModel()
	render.PopCustomClipPlane()
	render.EnableClipping(clipping)
end

hook.Add("PostDrawOpaqueRenderables", "EvilWormLeech", function(depth, _, sky3d)
	if depth or sky3d or EvilWorm.Setting("swallow_alive") ~= 1 then return end
	local now = CurTime()
	for _, worm in ipairs(ents.FindByClass("evil_worm")) do
		local pts = worm.Pts
		if not worm:IsDormant() and not worm.Dead and pts and pts[2] then
			local state = states[worm]
			if not state then
				state = { open = 0 }
				states[worm] = state
			end

			local start = worm:GetNW2Float("EvilWormChew", 0)
			local prey = worm:GetNW2Entity("EvilWormPrey")
			local chewing = start > 0 and IsValid(prey)
			local want = chewing and 0.72 + 0.28 * math.sin(now * 8.8) or (worm.Open and 0.8 or 0.12)
			state.open = Lerp(math.min(1, FrameTime() * 14), state.open, want)

			local fwd = (pts[1] - pts[2]):GetNormalized()
			local size = EvilWorm.Setting("radius") * (worm.Girth or 1) * 0.92
			local base = pts[1]
			if base:DistToSqr(EyePos()) < 9000000 then
				if now >= (state.nextLight or 0) then
					state.nextLight = now + 0.2
					local at = base + Vector(0, 0, size)
					local sum = 0
					for _, axis in ipairs(AXES) do
						local lit = render.ComputeLighting(at, axis) + render.ComputeDynamicLighting(at, axis)
						sum = sum + (lit.x + lit.y + lit.z) / 3
					end
					state.light = math.min(1, 0.06 + math.sqrt(sum / #AXES) * 1.18)
				end
				DrawMouth(base, fwd, size, state.open, now, state.light or 1)
			end

			if chewing then
				if not IsValid(state.body) then state.body = MakeBody(prey) end
				local out = worm:GetNW2Vector("EvilWormOut", fwd)
				local mouth = base + fwd * (size * 1.25)
				DrawBody(state, mouth, out, math.Clamp((now - start) / EvilWorm.ChewTime(), 0, 1), now)
				if now >= (state.nextBlood or 0) then
					state.nextBlood = now + math.Rand(0.25, 0.55)
					local fx = EffectData()
					fx:SetOrigin(mouth + VectorRand() * (size * 0.5))
					util.Effect("BloodImpact", fx)
				end
			else
				RemoveBody(state)
			end
		end
	end
end)

hook.Add("Think", "EvilWormLeechClean", function()
	for worm, state in pairs(states) do
		if not IsValid(worm) then
			RemoveBody(state)
			states[worm] = nil
		elseif state.body and (worm.Dead or worm:IsDormant() or worm:GetNW2Float("EvilWormChew", 0) == 0) then
			RemoveBody(state)
		end
	end
end)

local HULL = Vector(6, 6, 6)
local focus

local function Watched(ply)
	local worm = ply:GetNW2Entity("EvilWormChewing")
	if ply:Alive() and IsValid(worm) and worm.Pts and worm.Pts[2] then return worm end
end

local function Focus(worm, ply)
	local pts = worm.Pts
	local ate = ply:GetNW2Float("EvilWormAte", 0)
	if ate <= 0 then return pts[1] + worm:GetNW2Vector("EvilWormOut", vector_origin) * 30 end
	local done = math.Clamp((CurTime() - ate) / EvilWorm.DigestTime(), 0, 1)
	local place = 1 + (0.09 + done * 0.6) * (#pts - 1)
	local i = math.Clamp(math.floor(place), 1, #pts - 1)
	return LerpVector(place - i, pts[i], pts[i + 1])
end

Evil.View("EvilWormChew", function(ply) return Watched(ply) ~= nil end, function(ply, _, angles, fov)
	local worm = Watched(ply)
	if not worm then return end
	local target = Focus(worm, ply) + Vector(0, 0, 14)
	if not focus or focus:DistToSqr(target) > 90000 then focus = target end
	focus = LerpVector(math.min(1, FrameTime() * 7), focus, target)
	local back = EvilWorm.Setting("radius") * (worm.Girth or 1) * 7 + 50
	local tr = util.TraceHull({ start = focus, endpos = focus - angles:Forward() * back,
		mins = -HULL, maxs = HULL, mask = MASK_SOLID_BRUSHONLY })
	return { origin = tr.HitPos, angles = angles, fov = fov, drawviewer = false }
end, function() focus = nil end)

hook.Add("HUDShouldDraw", "EvilWormChew", function(name)
	if name ~= "CHudCrosshair" and name ~= "CHudWeaponSelection" then return end
	local ply = LocalPlayer()
	if IsValid(ply) and Watched(ply) then return false end
end)
