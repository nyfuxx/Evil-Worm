-- Al morir tragado, ves tu cuerpo viajar por dentro del gusano hasta la punta de la cola
if not file.Exists("evil_api/init.lua", "LUA") then return end

EvilWorm = EvilWorm or {}

local function Progress(ply)
	local worm = ply:GetNW2Entity("EvilWormRide")
	if not IsValid(worm) then return end
	local done = (CurTime() - ply:GetNW2Float("EvilWormRideAt", 0)) * EvilWorm.EatSpeed() / EvilWorm.Setting("ride_time")
	if done >= 1 then return end
	local from = ply:GetNW2Float("EvilWormRideFrom", 0)
	done = math.max(done, 0)
	return worm, from + (1 - from) * done, done
end

if SERVER then
	AddCSLuaFile()

	function EvilWorm.StartRide(ply, worm, from)
		ply:SetNW2Entity("EvilWormRide", worm)
		ply:SetNW2Float("EvilWormRideAt", CurTime())
		ply:SetNW2Float("EvilWormRideFrom", from)
	end

	-- no se puede reaparecer hasta que termina el viaje
	hook.Add("PlayerDeathThink", "EvilWormRide", function(ply)
		if Progress(ply) then return false end
	end)

	hook.Add("PlayerSpawn", "EvilWormRide", function(ply)
		ply:SetNW2Entity("EvilWormRide", NULL)
	end)

	hook.Add("SetupPlayerVisibility", "EvilWormRide", function(ply)
		local worm = Progress(ply)
		if worm and worm.Chain then AddOriginToPVS(worm.Chain.x[1]) end
	end)
	return
end

-- grosor extra del cuerpo en el punto t (0 = cabeza, 1 = cola)
function EvilWorm.RideBulge(worm, t)
	local extra = 0
	for _, ply in ipairs(player.GetAll()) do
		local owner, spot, done = Progress(ply)
		if owner == worm then
			local near = math.max(0, 1 - math.abs(t - spot) / 0.11)
			local fade = math.Clamp((1 - done) * 10, 0, 1)
			extra = math.max(extra, near * near * (3 - 2 * near) * fade)
		end
	end
	return extra
end

function EvilWorm.Riding(worm)
	for _, ply in ipairs(player.GetAll()) do
		if Progress(ply) == worm then return true end
	end
	return false
end

local camera = CreateClientConVar("evil_worm_cl_ride_dist", "160", true, false, "Death camera distance", 60, 500)

hook.Add("CalcView", "EvilWormRide", function(ply, _, angles, fov)
	if ply:Alive() then return end
	local worm, spot = Progress(ply)
	if not worm or not worm.Pts or not worm.Pts[2] then return end
	local pts = worm.Pts
	local place = 1 + spot * (#pts - 1)
	local i = math.Clamp(math.floor(place), 1, #pts - 1)
	local focus = LerpVector(math.Clamp(place - i, 0, 1), pts[i], pts[i + 1])
	-- se puede girar la camara con el mouse
	local look = Angle(math.Clamp(angles.p, 15, 75), angles.y, 0)
	local tr = util.TraceHull({
		start = focus + Vector(0, 0, 20), endpos = focus - look:Forward() * camera:GetFloat(),
		mins = Vector(-6, -6, -6), maxs = Vector(6, 6, 6), mask = MASK_SOLID_BRUSHONLY,
	})
	return { origin = tr.HitPos, angles = look, fov = fov, drawviewer = false }
end)
