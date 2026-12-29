-- 3D tongue with a wet shine, for prey the tail cannot reach
if not file.Exists("evil_api/init.lua", "LUA") then return end

local SEGMENTS, SIDES = 32, 16
local size = CreateClientConVar("evil_worm_cl_tongue_size", "1", true, false, "Tongue thickness", 0.5, 2.5)
local style = CreateClientConVar("evil_worm_cl_tongue_style", "1", true, false, "1 forked, 2 flat tip, 3 barbed", 1, 3)
local mat = CreateMaterial("evil_worm_tongue3d", "UnlitGeneric", {
	["$basetexture"] = "vgui/white", ["$vertexcolor"] = "1", ["$nocull"] = "1",
})
local flicks = CreateClientConVar("evil_worm_cl_tongue_idle", "1", true, false, "Flick the tongue when calm (swallow alive)", 0, 1)
local KEY = Vector(0.35, 0.25, 0.9)
KEY:Normalize()

-- thick root, slim middle, flat spoon-shaped tip
local function Radius(t)
	local r = Lerp(t, 7.5, 3.8)
	if t > 0.8 then
		local u = (t - 0.8) / 0.2
		r = 3.8 + 0.4 * u + 3.6 * math.sin(u * math.pi)
		if u > 0.85 then r = r * math.max(0.08, math.sqrt(math.max(0, 1 - ((u - 0.85) / 0.15) ^ 2))) end
	end
	return r
end

-- adds one tube along points; t0..t1 is the stretch of the whole tongue it covers (for the colour)
local function Tube(verts, points, radius, t0, t1, now, scale)
	local count = #points
	local rings = {}
	local eye = EyePos()
	for i = 1, count do
		local u = (i - 1) / (count - 1)
		local t = Lerp(u, t0, t1)
		local p = points[i]
		local forward = (points[math.min(i + 1, count)] - points[math.max(i - 1, 1)]):GetNormalized()
		local side = forward:Cross(vector_up)
		if side:LengthSqr() < 0.001 then side = Vector(1, 0, 0) end
		side:Normalize()
		local up = side:Cross(forward)
		local r = radius(u) * size:GetFloat() * scale * (1 + 0.05 * math.sin(t * 70 - now * 9))
		local light = render.GetLightColor(p)
		local ambient = math.Clamp((light.x + light.y + light.z) / 3 * 1.6, 0.3, 1)
		local ring = {}
		for s = 0, SIDES do
			local a = s / SIDES * math.pi * 2
			local c, n = math.cos(a), math.sin(a)
			local groove = n > 0 and math.max(0, 1 - math.abs(c) / 0.28) or 0
			local pos = p + side * (c * r * 1.2) + up * (n * r * 0.68 * (1 - 0.35 * groove))
			local normal = side * (c * 0.68) + up * (n * 1.2)
			normal:Normalize()
			local view = (eye - pos):GetNormalized()
			local half = KEY + view
			half:Normalize()
			local diffuse = math.max(0, normal:Dot(KEY))
			local spec = math.max(0, normal:Dot(half))
			local shine = (spec ^ 40 * 230 + spec ^ 8 * 45) * (0.8 + 0.2 * math.sin(a * 7 + t * 45))
			local rim = (1 - math.abs(normal:Dot(view))) ^ 3 * 90
			local k = ambient * (0.45 + 0.65 * diffuse) * (1 - 0.45 * groove)
			local add = (shine + rim) * ambient
			ring[s] = { pos,
				math.min(255, (105 + 85 * t) * k + add),
				math.min(255, (22 + 40 * t) * k + add * 0.8),
				math.min(255, (40 + 45 * t) * k + add * 0.85) }
		end
		rings[i] = ring
	end
	for i = 1, count - 1 do
		for s = 0, SIDES - 1 do
			local a, b, c, d = rings[i][s], rings[i + 1][s], rings[i + 1][s + 1], rings[i][s + 1]
			local n = #verts
			verts[n + 1], verts[n + 2], verts[n + 3] = a, b, c
			verts[n + 4], verts[n + 5], verts[n + 6] = a, c, d
		end
	end
end

local function Draw(start, tip, now, out, scale, coil)
	scale = scale or 1
	local length = start:Distance(tip)
	if length < 4 then return end
	local across = (tip - start):Cross(vector_up):GetNormalized()
	local function Path(t)
		local ease = math.sin(t * math.pi)
		local wave = math.sin(now * 11 - t * 8) * math.min(length * 0.025, 9) * ease
		local sag = math.min(length * 0.05, 22) * ease * out
		return LerpVector(t, start, tip) + across * wave - vector_up * sag
	end

	local forked = style:GetInt() == 1 and not coil
	local barbed = style:GetInt() == 3
	-- the fork keeps its size however long the tongue is
	local split = forked and 1 - math.min(0.28, 38 * scale / length) or 1
	local points = {}
	for i = 0, SEGMENTS do points[i + 1] = Path(i / SEGMENTS * split) end

	local verts = {}
	if forked then
		Tube(verts, points, function(u) return Lerp(u, 7, 3.6) end, 0, split, now, scale)
		local flick = 1 + 0.35 * math.sin(now * 16)
		for _, sign in ipairs({ -1, 1 }) do
			local prong = {}
			for i = 0, 10 do
				local u = i / 10
				prong[i + 1] = Path(Lerp(u, split, 1)) + across * (sign * u ^ 1.3 * 9 * scale * flick * out)
			end
			Tube(verts, prong, function(u) return Lerp(u, 2.8, 0.2) end, split, 1, now, scale)
		end
	else
		Tube(verts, points, barbed and function(u) return Lerp(u, 7, 3) end or Radius, 0, 1, now, scale)
	end

	if barbed then
		-- pairs of thorns along the sides and a three-pronged hook at the end
		for i = 1, 9 do
			local t = i / 10
			local at, ahead = Path(t), Path(t + 0.02)
			local side = (ahead - at):GetNormalized():Cross(vector_up):GetNormalized()
			for _, sign in ipairs({ -1, 1 }) do
				local from = at + side * sign * 4 * scale
				local to = from + side * sign * 8 * scale - (ahead - at):GetNormalized() * 6 * scale
				Tube(verts, { from, LerpVector(0.5, from, to), to }, function(u) return Lerp(u, 1.8, 0.1) end, t, t, now, scale)
			end
		end
		if not coil then
			local dir = (tip - Path(0.95)):GetNormalized()
			local side = dir:Cross(vector_up):GetNormalized()
			for _, out2 in ipairs({ side, -side, vector_up }) do
				local hook1 = tip + (dir * 5 + out2 * 8) * scale
				local hook2 = tip + (dir * 12 + out2 * 5) * scale
				Tube(verts, { tip, hook1, hook2 }, function(u) return Lerp(u, 2.6, 0.1) end, 1, 1, now, scale)
			end
		end
	end

	-- wrapped around the victim
	if coil then
		local wrap = {}
		local first = (start - tip):Angle().y
		for i = 0, 40 do
			local u = i / 40
			local a = math.rad(first + u * 900)
			local radius = Lerp(math.min(u * 6, 1), 0, 15)
			wrap[i + 1] = tip + Vector(math.cos(a) * radius, math.sin(a) * radius, (u - 0.5) * 26)
		end
		Tube(verts, wrap, function(u) return Lerp(u, 3.6, 1.2) end, 0.8, 1, now, scale)
	end

	render.SetMaterial(mat)
	mesh.Begin(MATERIAL_TRIANGLES, #verts / 3)
	for _, v in ipairs(verts) do
		mesh.Position(v[1])
		mesh.Color(v[2], v[3], v[4], 255)
		mesh.AdvanceVertex()
	end
	mesh.End()
end

hook.Add("PostDrawTranslucentRenderables", "EvilWormTongue", function(depth, sky)
	if depth or sky then return end
	for _, worm in ipairs(ents.FindByClass("evil_worm")) do
		local prey = worm:GetNW2Entity("EvilWormTongue")
		if IsValid(prey) then
			local start = worm.Pts and worm.Pts[1] or worm:GetPos()
			-- come out of the front of the head, not from the middle of it
			if worm.Pts and worm.Pts[2] then
				start = start + (start - worm.Pts[2]):GetNormalized() * EvilWorm.Setting("radius") * (worm.Girth or 1) * 0.85
			end
			local out = math.Clamp((CurTime() - worm:GetNW2Float("EvilWormTongueAt", 0)) / 0.25, 0, 1)
			local coil = worm:GetNW2Bool("EvilWormTongueHeld")
			local target = coil and worm:GetNW2Vector("EvilWormTonguePoint", prey:WorldSpaceCenter()) or prey:WorldSpaceCenter()
			Draw(start, LerpVector(out, start, target), CurTime(), out, 1, coil)
		elseif flicks:GetBool() and EvilWorm.Setting("swallow_alive") == 1 and not worm.Dead and worm.Pts and worm.Pts[2] then
			-- calm: every few seconds it tastes the air
			local now = CurTime()
			local phase = (now + worm:EntIndex() * 1.7) % 4
			if phase < 1.2 then
				local reach = math.sin(phase / 1.2 * math.pi)
				local forward = (worm.Pts[1] - worm.Pts[2]):GetNormalized()
				local start = worm.Pts[1] + forward * EvilWorm.Setting("radius") * (worm.Girth or 1) * 0.85
				local tip = start + forward * (60 * reach) + vector_up * (math.sin(now * 22) * 6 * reach - 6 * reach)
				Draw(start, tip, now, reach, 0.55)
			end
		end
	end
end)
