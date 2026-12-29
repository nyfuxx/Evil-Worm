local Feel = { minds = {}, crumbs = {}, noise = {}, hive = {} }
EvilWorm.Feel = Feel

local PATH = "evil_worm/" .. game.GetMap() .. ".json"
local KEEP = 24
local dirty = false

local stored = file.Exists(PATH, "DATA") and util.JSONToTable(file.Read(PATH, "DATA") or "") or {}

local function Key(ent)
	if ent:IsPlayer() then return "p" .. (ent:SteamID64() or ent:Nick()) end
end

function Feel.Mind(ent)
	local key = IsValid(ent) and Key(ent)
	if not key then return end
	local mind = Feel.minds[key]
	if not mind then
		mind = stored[key] or {}
		mind.learn = mind.learn or 0
		mind.hide, mind.escape, mind.hurt = mind.hide or {}, mind.escape or {}, mind.hurt or {}
		Feel.minds[key] = mind
	end
	return mind
end

function Feel.Learn(ent, amount)
	local mind = Feel.Mind(ent)
	if not mind then return 0 end
	mind.learn = math.min(1, mind.learn + amount)
	dirty = true
	return mind.learn
end

function Feel.Remember(ent, kind, pos)
	local mind = Feel.Mind(ent)
	if not mind then return end
	for _, p in ipairs(mind[kind]) do
		if Vector(p[1], p[2], p[3]):DistToSqr(pos) < 10000 then return end
	end
	table.insert(mind[kind], { pos.x, pos.y, pos.z })
	if #mind[kind] > KEEP then table.remove(mind[kind], 1) end
	dirty = true
end

function Feel.Near(ent, kind, pos, reach)
	local mind = Feel.Mind(ent)
	if not mind then return end
	for _, p in ipairs(mind[kind]) do
		local v = Vector(p[1], p[2], p[3])
		if v:DistToSqr(pos) < reach * reach then return v end
	end
end

function Feel.Save()
	if not dirty then return end
	dirty = false
	for key, mind in pairs(Feel.minds) do stored[key] = mind end
	file.CreateDir("evil_worm")
	file.Write(PATH, util.TableToJSON(stored))
end

function Feel.Sees(from, ent, ignore)
	local tr = util.TraceLine({ start = from, endpos = ent:WorldSpaceCenter(), mask = MASK_BLOCKLOS, filter = { ignore, ent } })
	return not tr.Hit
end

function Feel.AimDot(ent, pos)
	if not (ent:IsPlayer() or ent:IsNPC()) then return 0 end
	return ent:GetAimVector():Dot((pos - ent:EyePos()):GetNormalized())
end

function Feel.Armed(ent)
	if not ent:IsPlayer() then return false end
	local w = ent:GetActiveWeapon()
	if not IsValid(w) then return false end
	local class = w:GetClass()
	return class ~= "weapon_physgun" and class ~= "weapon_physcannon" and class ~= "gmod_tool" and class ~= "gmod_camera" and class ~= "none"
end

function Feel.Airborne(ent)
	return ent:IsPlayer() and ent:GetMoveType() ~= MOVETYPE_NOCLIP and not ent:IsOnGround() and ent:WaterLevel() < 2
end

function Feel.Floating(ent)
	if ent:IsPlayer() and ent:GetMoveType() == MOVETYPE_NOCLIP and not ent:InVehicle() then return true end
	if ent:IsOnGround() or ent:GetVelocity():Length() > 120 then return false end
	local from = ent:GetPos()
	return not util.TraceLine({ start = from, endpos = from - Vector(0, 0, 200), mask = MASK_SOLID, filter = ent }).Hit
end

function Feel.Landing(ent)
	local pos, vel = ent:GetPos(), ent:GetVelocity()
	local gravity = Vector(0, 0, -GetConVar("sv_gravity"):GetFloat())
	local mins, maxs = Vector(-12, -12, 0), Vector(12, 12, 36)
	local step = 0.08
	for _ = 1, 30 do
		local nextPos = pos + vel * step + gravity * (0.5 * step * step)
		local tr = util.TraceHull({ start = pos, endpos = nextPos, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = ent })
		if tr.Hit then return tr.HitPos end
		pos, vel = nextPos, vel + gravity * step
	end
	return pos
end

function Feel.Hide(worm, threat)
	local head = worm.Chain.x[1]
	local eyes = threat:EyePos()
	local best, score
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		for _, dist in ipairs({ 250, 500 }) do
			local goal = head + Vector(math.cos(a), math.sin(a), 0) * dist
			local path = util.TraceLine({ start = head + Vector(0, 0, 20), endpos = goal + Vector(0, 0, 20), mask = MASK_SOLID_BRUSHONLY })
			local spot = path.HitPos - (goal - head):GetNormalized() * 24
			if util.TraceLine({ start = eyes, endpos = spot, mask = MASK_BLOCKLOS }).Hit then
				local value = spot:Distance(eyes) - spot:Distance(head) * 0.7
				if not score or value > score then best, score = spot, value end
			end
		end
	end
	return best or head + (head - threat:GetPos()):GetNormalized() * 500
end

function Feel.Noise(ent, strength)
	local old = Feel.noise[ent]
	-- a quiet step does not cover a loud noise that just happened
	if old and CurTime() - old.at < 1 and old.strength > strength then return end
	Feel.noise[ent] = { pos = ent:GetPos(), at = CurTime(), strength = strength }
end

function Feel.Tell(ent, pos)
	Feel.hive[ent] = { pos = Vector(pos), at = CurTime() }
end

function Feel.Known(ent)
	local h = Feel.hive[ent]
	if h and CurTime() - h.at < 12 then return h.pos end
end

function Feel.Trail(ent, from, ignore)
	local list = Feel.crumbs[ent]
	if not list then return end
	-- newest crumb it can reach in a straight line
	for i = #list, 1, -1 do
		local c = list[i]
		if from:DistToSqr(c) > 3600 and not util.TraceLine({ start = from, endpos = c, mask = MASK_SOLID_BRUSHONLY, filter = ignore }).Hit then
			return c
		end
	end
	-- none in view: go on from the closest one to the next
	local best, dist
	for i = 1, #list do
		local d = from:DistToSqr(list[i])
		if not dist or d < dist then best, dist = i, d end
	end
	return best and list[math.min(best + 1, #list)]
end

-- is there a crumb of this prey close enough to smell?
function Feel.Sniffs(ent, from, reach)
	local list = Feel.crumbs[ent]
	if not list then return false end
	for i = #list, 1, -1 do
		if from:DistToSqr(list[i]) < reach * reach then return true end
	end
	return false
end

hook.Add("PlayerSpawn", "EvilWormForgetTrail", function(ply)
	Feel.crumbs[ply], Feel.noise[ply], Feel.hive[ply] = nil, nil, nil
end)

hook.Add("EntityFireBullets", "EvilWormShots", function(ent)
	if IsValid(ent) and (ent:IsPlayer() or ent:IsNPC()) and next(ents.FindByClass("evil_worm")) then
		Feel.Noise(ent, 3000)
	end
end)

hook.Add("OnPlayerHitGround", "EvilWormLanding", function(ply)
	if next(ents.FindByClass("evil_worm")) then Feel.Noise(ply, 800) end
end)

hook.Add("PlayerFootstep", "EvilWormSteps", function(ply)
	if next(ents.FindByClass("evil_worm")) then
		Feel.Noise(ply, ply:Crouching() and 250 or ply:IsSprinting() and 1100 or 600)
	end
end)

local nextCrumb, nextSave = 0, 0
hook.Add("Think", "EvilWormCrumbs", function()
	local now = CurTime()
	if now >= nextSave then
		nextSave = now + 180
		Feel.Save()
	end
	if now < nextCrumb then return end
	nextCrumb = now + 0.5
	if not next(ents.FindByClass("evil_worm")) then return end
	local seen = {}
	for _, e in ipairs(player.GetAll()) do seen[#seen + 1] = e end
	for _, e in ipairs(ents.FindByClass("npc_*")) do
		if e:IsNPC() then seen[#seen + 1] = e end
	end
	for _, e in ipairs(seen) do
		local list = Feel.crumbs[e] or {}
		Feel.crumbs[e] = list
		list.at = list.at or {}
		while list[1] and now - list.at[1] > EvilWorm.Setting("crumb_time") do
			table.remove(list, 1)
			table.remove(list.at, 1)
		end
		local pos = e:WorldSpaceCenter()
		local flying = e:IsPlayer() and e:GetMoveType() == MOVETYPE_NOCLIP
		if EvilWorm.Setting("crumbs") == 1 and not flying and (not list[#list] or list[#list]:DistToSqr(pos) > 4000) then
			list[#list + 1] = pos
			list.at[#list.at + 1] = now
			if #list > 200 then
				table.remove(list, 1)
				table.remove(list.at, 1)
			end
		end
	end
	for e in pairs(Feel.crumbs) do
		if not IsValid(e) then Feel.crumbs[e] = nil end
	end
	for _, list in ipairs({ Feel.noise, Feel.hive }) do
		for e in pairs(list) do
			if not IsValid(e) then list[e] = nil end
		end
	end
end)

hook.Add("ShutDown", "EvilWormSave", Feel.Save)

concommand.Add("evil_worm_smart", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	for _, p in ipairs(player.GetAll()) do Feel.Learn(p, 1) end
	Feel.Save()
	print("[Evil Worm] AI set to 100%")
end)

concommand.Add("evil_worm_forget", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	Feel.minds, stored, dirty = {}, {}, true
	hook.Run("EvilWormForget")
	Feel.Save()
	print("[Evil Worm] memory cleared")
end)

local function WormOf(ent)
	if not IsValid(ent) then return end
	local owner = ent.EvilHitboxOwner or ent
	if IsValid(owner) and owner:GetClass() == "evil_worm" then return owner end
end

hook.Add("PhysgunPickup", "EvilWormPhysgun", function(ply, ent)
	if ent.EvilHitboxOwner then return false end
	if ent:GetClass() == "evil_worm" then return ply:IsAdmin() end
end)

hook.Add("OnPhysgunPickup", "EvilWormPhysgun", function(ply, ent)
	if ent:GetClass() == "evil_worm" then ent:Grab(ply) end
end)

hook.Add("PhysgunDrop", "EvilWormPhysgun", function(ply, ent)
	if ent:GetClass() == "evil_worm" then ent:Drop() end
end)

hook.Add("OnPhysgunFreeze", "EvilWormPhysgun", function(_, _, ent, ply)
	if ent:GetClass() == "evil_worm" then ent:Freeze() end
end)

hook.Add("StartCommand", "EvilWormPhysgun", function(ply, cmd)
	if not cmd:KeyDown(IN_ATTACK) then return end
	local w = ply:GetActiveWeapon()
	if not IsValid(w) or w:GetClass() ~= "weapon_physgun" then return end
	local eye = ply:EyePos()
	local tr = util.TraceLine({ start = eye, endpos = eye + cmd:GetViewAngles():Forward() * 4096, mask = MASK_SHOT, filter = ply })
	local worm = WormOf(tr.Entity)
	if not worm or IsValid(worm.Grabber) then return end
	worm:SetPos(tr.HitPos)
end)
