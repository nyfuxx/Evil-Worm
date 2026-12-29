AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")
util.AddNetworkString("EvilWormBody")

local S = function(n) return EvilWorm.Setting(n) end
include("sv_eggs.lua")
include("sv_alive.lua")

local CORPSE_TIME = 15
local MAX_MEALS = 7

local CRUMB_GAP = 48
local CRUMBS = 64
local CRUMB_CHECKS = 6
local TRAIL_TRUST = 3.5
local TRAIL_OFF = 4
local WAYPOINT = 32
local PASS_HULL = 0.75
local PASS_MAX = 16
local STUCK_TIME = 1.1
local STUCK_AGAIN = 4
local SLIP = 3
local SQUEEZE = 3
local TRACK_EVERY = 1
local TRACK_SPAN = 4
local LOITER_TRAVEL = 200
local LOITER_SHARE = 0.2
local HEARD = 3.5
local LEAD_MAX = 1.6
local GIVE_UP = 9
local CLOSER = 32
local SHUN = 14
local LEVEL = 48
local OFF_LEVEL = 2.5
local FLYING = 4
local HIDDEN = 1.4
local FRAIL = 1.2
local SCARED = 0.35
local STAY = 0.72
local PULLS = 3
local BACK_PACE = 0.65
local BACK_SLOWEST = 45
local BACK_STEP = 0.5
local BACK_LIMIT = 6
local BACK_REST = 4
local BEHIND = 110
local TURN_ROOM = 4
local WALL_SCAN_RAYS = 16
local WALL_SCAN_DIST = 2400
local DARK_SCAN_RAYS = 24
local DARK_SCAN_DIST = 1600
local DREAD_RADIUS = 520
local DREAD_LEVEL = 4

local DOORS = {
	prop_door_rotating = true,
	func_door = true,
	func_door_rotating = true,
}

local GLASS_CLASSES = {
	func_breakable_surf = true,
	func_breakable = true,
}

hook.Add("EntityFireBullets", "EvilWormHeard", function(ent, data)
	if not IsValid(ent) then return end
	local now = CurTime()
	ent.EvilWormShot = now
	ent.EvilWormLastShotPos = ent:GetPos()
	if data and data.Src then
		ent.EvilWormShotOrigin = Vector(data.Src)
	end
end)

hook.Add("PlayerFootstep", "EvilWormFootstep", function(ply, pos, foot, soundName, volume)
	if not IsValid(ply) then return end
	ply.EvilWormStepAt = CurTime()
	ply.EvilWormStepPos = Vector(pos)
	ply.EvilWormStepVol = volume or 0.5
end)

hook.Add("EntityEmitSound", "EvilWormSoundSense", function(t)
	local ent = t.Entity
	if not IsValid(ent) then return end
	if not (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then return end
	if (t.SoundLevel or 0) < 65 then return end
	ent.EvilWormNoiseAt = CurTime()
	ent.EvilWormNoisePos = ent:GetPos()
	ent.EvilWormNoiseLevel = t.SoundLevel or 70
end)

function ENT:SpawnFunction(ply, tr, class)
	if not tr.Hit then return end
	local e = ents.Create(class)
	e:SetPos(tr.HitPos + tr.HitNormal * (S("radius") + 4))
	e:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
	e:SetCreator(ply)
	e:Spawn()
	e:Activate()
	return e
end

function ENT:InitializeBrain()
	self.Mind = {
		slipped = 0,
		climbed = 0,
		outran = 0,
		eaten = 0,
		ambushed = 0,
		flanked = 0,
		doorsOpened = 0,
		glassBroken = 0,
		damageTaken = 0,
		totalDistance = 0,
		victims = {},
		habits = setmetatable({}, { __mode = "k" }),
		hotspots = {},
		safeZones = {},
		escapeVectors = {},
	}
	self:Sharpen()
end

function ENT:Initialize()
	self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
	local r = S("radius")
	self:PhysicsInitBox(Vector(-r, -r, -r), Vector(r, r, r), "flesh")
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_BBOX)
	self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	self:DrawShadow(false)

	local filter = function(e)
		return e ~= self and not e.EvilHitboxOwner and not e.EvilDowned and not e:IsPlayer()
			and not e:IsNPC() and not e:IsNextBot() and e:GetClass() ~= "evil_worm" and e:GetClass() ~= "evil_snake"
	end
	local length, hull = S("segment_length"), r * EvilWorm.HULL
	local back = -self:GetAngles():Forward()
	local joints = { self:GetPos() }
	for i = 1, math.Round(S("segments")) do
		local tr = util.TraceHull({
			start = joints[i],
			endpos = joints[i] + back * length,
			mins = Vector(-hull, -hull, -hull),
			maxs = Vector(hull, hull, hull),
			mask = MASK_SOLID,
			filter = filter
		})
		joints[i + 1] = tr.HitPos
	end

	self.Chain = EvilWorm.Chain.New(joints, filter)
	self.Chain.walls, self.Chain.ceilings = 1, 1
	self.Yaw = self:GetAngles().y
	self.HP = S("health")
	self.MaxHP = S("health")
	self.Last = CurTime()
	self.Born = CurTime()
	self.NextLook = 0
	self.NextSend = 0
	self.NextBite = 0
	self.NextStuck = CurTime() + 1
	self.NextPath = 0
	self.NextBurst = 0
	self.NextDodge = 0
	self.NextDoor = 0
	self.NextTrack = 0
	self.NextMemoryPrune = CurTime() + 15
	self.FleeUntil = 0
	self.ArchUntil = 0
	self.BackUntil = nil
	self.BackRest = 0
	self.Backed = 0
	self.StuckPos = Vector(joints[1])
	self.LastHeadPos = Vector(joints[1])
	self.Mouth = 0
	self.Pain = 0
	self.Eaten = 0
	self.Burst = 1
	self.BurstGoal = 1
	self.Meals = {}
	self.Inside = {}
	self.BaseSegments = math.Round(S("segments"))
	self.Shun = setmetatable({}, { __mode = "k" })
	self.Stomach = Evil.Stomach(self)
	self.Hitbox = Evil.Hitbox(self)
	self.Dirty = true

	self:InitializeBrain()
	Evil.Presence(self, { reach = DREAD_RADIUS, dread = DREAD_LEVEL, near = self.Nearest })
end

function ENT:Sharpen()
	local m = self.Mind
	if not m then return end
	local expFactor = math.min(m.eaten * 0.05, 0.45)
	self.Sharp = {
		speed = 1 + math.min(m.outran * 0.12 + expFactor, 0.85),
		reach = 1 + math.min(m.climbed * 0.12 + m.eaten * 0.04, 0.65),
		grip = 1 + math.min(m.slipped * 0.16 + m.eaten * 0.06, 0.85),
		smell = 1 + math.min((m.climbed + m.outran) * 0.16 + m.eaten * 0.05, 1.6),
		hear = 1 + math.min(m.eaten * 0.15 + m.ambushed * 0.1, 1.3),
		lead = math.min(0.25 + m.outran * 0.15 + m.eaten * 0.08, 1.0),
		picky = math.min(m.eaten * 0.25 + m.flanked * 0.15, 2.5),
		keep = 1 + math.min(m.outran * 0.12 + m.eaten * 0.05, 0.9),
		tactics = math.min(0.2 + (m.ambushed + m.flanked + m.eaten) * 0.08, 1.0),
		agility = 1 + math.min(m.climbed * 0.1 + m.outran * 0.08, 0.7),
	}
	if self.Chain then
		self.Chain.walls = 1
		self.Chain.ceilings = (m.climbed > 0 or m.eaten >= 2) and 1 or 0
	end
end

function ENT:RecordHotspot(pos, weight)
	local m = self.Mind
	if not m or not pos then return end
	local spots = m.hotspots
	for i = 1, #spots do
		local s = spots[i]
		if s.pos:DistToSqr(pos) < 65536 then
			s.pos = LerpVector(0.25, s.pos, pos)
			s.weight = math.min(s.weight + (weight or 1), 20)
			s.last = CurTime()
			return
		end
	end
	if #spots >= 24 then
		table.sort(spots, function(a, b) return a.weight > b.weight end)
		table.remove(spots)
	end
	spots[#spots + 1] = {
		pos = Vector(pos),
		weight = weight or 1,
		last = CurTime(),
	}
end

function ENT:BestHotspot(from)
	local m = self.Mind
	if not m or #m.hotspots == 0 then return nil end
	local best, bestScore
	local now = CurTime()
	for i = 1, #m.hotspots do
		local s = m.hotspots[i]
		local age = math.max(1, (now - s.last) * 0.05)
		local dist = math.max(from:Distance(s.pos), 64)
		local score = (s.weight * 500) / (dist * age)
		if not bestScore or score > bestScore then
			best, bestScore = s.pos, score
		end
	end
	return best
end

function ENT:PruneMemory(now)
	if now < (self.NextMemoryPrune or 0) then return end
	self.NextMemoryPrune = now + 15
	local m = self.Mind
	if not m then return end
	for i = #m.hotspots, 1, -1 do
		local s = m.hotspots[i]
		s.weight = s.weight * 0.85
		if s.weight < 0.25 or now - s.last > 180 then
			table.remove(m.hotspots, i)
		end
	end
	for i = #m.escapeVectors, 1, -1 do
		if now - m.escapeVectors[i].at > 120 then
			table.remove(m.escapeVectors, i)
		end
	end
end

function ENT:Watch(ent, how, extraPos)
	if not IsValid(ent) then return end
	local m = self.Mind
	if not m then return end
	m[how] = (m[how] or 0) + 1
	local profile = m.habits[ent]
	if not profile then
		profile = {
			slipped = 0,
			climbed = 0,
			outran = 0,
			hid = 0,
			lastPos = Vector(ent:GetPos()),
			lastEscapeDir = Vector(0, 0, 0),
			encounters = 0,
		}
		m.habits[ent] = profile
	end
	profile[how] = (profile[how] or 0) + 1
	profile.encounters = profile.encounters + 1
	local curPos = extraPos or ent:GetPos()
	local delta = curPos - profile.lastPos
	if delta:LengthSqr() > 16 then
		profile.lastEscapeDir = delta:GetNormalized()
		m.escapeVectors[#m.escapeVectors + 1] = {
			origin = Vector(profile.lastPos),
			dir = Vector(profile.lastEscapeDir),
			at = CurTime(),
		}
		if #m.escapeVectors > 20 then
			table.remove(m.escapeVectors, 1)
		end
	end
	profile.lastPos = Vector(curPos)
	self:RecordHotspot(curPos, 1.5)
	self:Sharpen()
end

function ENT:AbsorbVictimKnowledge(ent)
	local m = self.Mind
	if not m or not IsValid(ent) then return end
	local name = ent:IsPlayer() and ent:Nick() or ent:GetClass()
	local pos = ent:GetPos()
	m.victims[#m.victims + 1] = {
		name = name,
		at = CurTime(),
		pos = Vector(pos),
		wasPlayer = ent:IsPlayer(),
	}
	if #m.victims > 32 then
		table.remove(m.victims, 1)
	end
	local profile = m.habits[ent]
	if profile then
		m.climbed = m.climbed + math.floor(profile.climbed * 0.5)
		m.outran = m.outran + math.floor(profile.outran * 0.5)
		m.slipped = m.slipped + math.floor(profile.slipped * 0.5)
	end
	if ent:IsPlayer() then
		m.ambushed = m.ambushed + 1
		m.flanked = m.flanked + 1
	end
	self:RecordHotspot(pos, 3.0)
	self:Sharpen()
end

function ENT:Nearest(pos)
	local best, dist
	for _, p in ipairs(self.Chain.x) do
		local d = p:DistToSqr(pos)
		if not dist or d < dist then
			best, dist = p, d
		end
	end
	return best
end

function ENT:IsHumanSizedNextBot(e)
	if not e:IsNextBot() then return false end
	if e.EvilBarnacle or e.EvilFungusAsleep or e.EvilCrawlerVictim then return false end
	if e:Health() <= 0 and e:GetMaxHealth() > 0 then return false end
	local mins, maxs = e:OBBMins(), e:OBBMaxs()
	local size = maxs - mins
	local height = size.z
	local width = math.max(size.x, size.y)
	return height >= 30 and height <= 115 and width > 0 and width <= 85
end

function ENT:Edible(e)
	if not IsValid(e) or e == self or IsValid(e.EvilWormInside) or (self.Shun[e] or 0) > CurTime() then
		return false
	end
	if e:GetClass() == "evil_snake" then
		return e.Chain ~= nil and EvilSnake ~= nil and not IsValid(e.EvilWormHolder)
	end
	if e:IsPlayer() then
return S("eat_players") == 1 and e:Alive() and not e:HasGodMode() and not e:IsFlagSet(FL_NOTARGET)
and not GetConVar("ai_ignoreplayers"):GetBool() and Evil.Claimable(e, self)
end
if S("eat_npcs") ~= 1 or not Evil.Claimable(e, self) then
return false
end
if e:IsNextBot() then
return self:IsHumanSizedNextBot(e)
end
return e:IsNPC() and e:GetClass() ~= "npc_bullseye" and e:Health() > 0
end
local function Airborne(ent)
if ent:IsNextBot() then
return ent.loco ~= nil and not ent.loco:IsOnGround()
end
return ent:GetMoveType() == MOVETYPE_NOCLIP or (not ent:IsOnGround() and ent:WaterLevel() < 2)
end
function ENT:Above(prey, head)
return prey:GetPos().z > head.z + 48 + S("radius") * 2
end
function ENT:Level(at, head)
return math.abs(at.z - head.z) <= 48 + S("radius") * 2 + LEVEL
end
function ENT:Worth(ent)
if not IsValid(ent) then return 0 end
local w = 0
if ent:IsPlayer() then
w = w + 1.5
local wep = ent:GetActiveWeapon()
if IsValid(wep) then w = w + 0.4 end
elseif ent:GetClass() == "evil_snake" then
w = w + 2.5
elseif ent:IsNextBot() then
w = w + 1.1
else
w = w + 0.6
end
local maxHp = ent:GetMaxHealth()
if maxHp > 0 then
w = w + math.Clamp(ent:Health() / maxHp, 0, 1) * 0.5
end
return w
end
local pass = { mins = Vector(), maxs = Vector(), mask = MASK_SOLID }
function ENT:Passable(from, to)
local c = self.Chain
local hull = c.hull[1] or S("radius")
local h = math.min(hull, PASS_MAX) * PASS_HULL
local lift = 18
pass.mins:SetUnpacked(-h, -h, -h)
pass.maxs:SetUnpacked(h, h, h)
pass.start = Vector(from.x, from.y, from.z + lift)
pass.endpos = Vector(to.x, to.y, to.z + hull + lift)
pass.filter = c.filter
return not util.TraceHull(pass).Hit
end
function ENT:ClearLine(from, ent, near)
local filter = self.Chain.filter
local center = ent:WorldSpaceCenter()
if not util.TraceLine({ start = from, endpos = center, mask = MASK_SOLID, filter = filter }).Hit then
return true
end
local edge = LerpVector(0.15, ent:NearestPoint(near or from), center)
return not util.TraceLine({ start = from, endpos = edge, mask = MASK_SOLID, filter = filter }).Hit
end
function ENT:Sniff(prey)
local s = self.Scent
local at = prey:GetPos()
if not s or s.prey ~= prey then
self.Scent = { prey = prey, pts = { Vector(at) }, i = 1, held = -math.huge }
return
end
if Airborne(prey) and not self.Chain.fly then return end
local pts = s.pts
if pts[#pts]:DistToSqr(at) < CRUMB_GAP * CRUMB_GAP then return end
pts[#pts + 1] = Vector(at)
if #pts > CRUMBS then
table.remove(pts, 1)
s.i = math.max(1, s.i - 1)
end
end
function ENT:Trail(head, now)
local s = self.Scent
if not s then return end
local pts = s.pts
local n = #pts
local near = S("radius") * 2 + WAYPOINT
while s.i <= n do
local at = pts[s.i]
if (at.x - head.x) ^ 2 + (at.y - head.y) ^ 2 > near * near then
break
end
s.i = s.i + 1
end
if s.i > n then return end
local step = math.max(1, math.ceil((n - s.i) / CRUMB_CHECKS))
for j = n, s.i + 1, -step do
if self:Passable(head, pts[j]) then
s.i, s.held = j, now
break
end
end
if s.held ~= now and self:Passable(head, pts[s.i]) then
s.held = now
end
if now - s.held > TRAIL_TRUST then return end
return pts[s.i]
end
function ENT:NoticedRange()
local sight = S("sight")
local mult = math.max(self.Sharp.hear, self.Sharp.smell)
return sight * mult
end
function ENT:KeepRange()
return self:NoticedRange() * 1.3 * self.Sharp.keep
end
function ENT:Appeal(ent, from, d)
local score = d / (1 + self.Sharp.picky * self:Worth(ent))
if not self.Chain.fly and not self:Level(ent:WorldSpaceCenter(), from) then
score = score * OFF_LEVEL
end
if Airborne(ent) then
score = self.Chain.fly and score / FLYING or score * FLYING
end
if not self:ClearLine(from, ent) then
score = score * HIDDEN
end
local maxHp = ent:GetMaxHealth()
if maxHp > 0 then
score = score / (1 + FRAIL * (1 - math.Clamp(ent:Health() / maxHp, 0, 1)))
end
if Evil.Afraid and Evil.Afraid(ent) then
score = score / (1 + SCARED)
end
if ent:GetClass() == "evil_snake" then
score = score * 0.15
end
return score
end
function ENT:Stalled(prey, head, now)
local d = head:Distance(prey:WorldSpaceCenter())
local at = prey:GetPos()
local chase = self.Chase
if not chase or chase.prey ~= prey or now - chase.last > 0.6 or d < chase.best - CLOSER or at:DistToSqr(chase.at) > CLOSER * CLOSER then
chase = { prey = prey, best = d, at = Vector(at), since = now }
self.Chase = chase
end
chase.last = now
if now - chase.since < GIVE_UP then
return false
end
self:Watch(prey, self:Above(prey, head) and "climbed" or "outran")
self.Shun[prey] = now + SHUN
self.Chase = nil
return true
end
function ENT:FindDarkSpot(from)
local best, bestScore
for i = 1, DARK_SCAN_RAYS do
local ang = math.rad(i * (360 / DARK_SCAN_RAYS))
local dir = Vector(math.cos(ang), math.sin(ang), 0)
local tr = util.TraceLine({
start = from + Vector(0, 0, 24),
endpos = from + dir * DARK_SCAN_DIST + Vector(0, 0, 24),
mask = MASK_SOLID_BRUSHONLY
})
local spot = tr.HitPos - dir * 50
local roof = util.TraceLine({
start = spot,
endpos = spot + Vector(0, 0, 320),
mask = MASK_SOLID_BRUSHONLY
})
if roof.Hit then
local walls = 0
for j = 0, 3 do
local wdir = Vector(math.cos(j * math.pi * 0.5), math.sin(j * math.pi * 0.5), 0)
if util.TraceLine({ start = spot, endpos = spot + wdir * 220, mask = MASK_SOLID_BRUSHONLY }).Hit then
walls = walls + 1
end
end
local sky = util.TraceLine({
start = spot,
endpos = spot + Vector(0, 0, 4000),
mask = MASK_SOLID_BRUSHONLY
})
local outdoors = sky.HitSky and 400 or 0
local score = (320 - roof.Fraction * 320) + walls * 160 + from:Distance(spot) * 0.35 - outdoors
if not bestScore or score > bestScore then
best, bestScore = spot, score
end
end
end
if not best and IsValid(self.Held) and EvilWorm.Feel and EvilWorm.Feel.Hide then
best = EvilWorm.Feel.Hide(self, self.Held)
end
if not best then
local tr = util.TraceLine({
start = from + Vector(0, 0, 24),
endpos = from - self:Forward() * 900 + Vector(0, 0, 24),
mask = MASK_SOLID_BRUSHONLY
})
best = tr.HitPos + tr.HitNormal * 50
end
local floor = util.TraceLine({
start = best + Vector(0, 0, 30),
endpos = best - Vector(0, 0, 400),
mask = MASK_SOLID_BRUSHONLY
})
return (floor.Hit and floor.HitPos or best) + Vector(0, 0, 28)
end
function ENT:WallNear(head, spot)
local r = S("radius")
local from = head + Vector(0, 0, r)
local best, bestScore
for k = 0, WALL_SCAN_RAYS - 1 do
local dir = Angle(0, k * 360 / WALL_SCAN_RAYS, 0):Forward()
local tr = util.TraceLine({
start = from,
endpos = from + dir * WALL_SCAN_DIST,
mask = MASK_SOLID_BRUSHONLY
})
if tr.Hit and not tr.HitSky and not tr.HitNoDraw and math.abs(tr.HitNormal.z) < 0.7 then
local score = from:Distance(tr.HitPos) + math.sqrt((tr.HitPos.x - spot.x) ^ 2 + (tr.HitPos.y - spot.y) ^ 2)
if not bestScore or score < bestScore then
best, bestScore = tr, score
end
end
end
if best then
return best.HitPos - best.HitNormal * r * 3.5
end
end
function ENT:Look()
local Feel = EvilWorm.Feel
local head = self.Chain.x[1]
local now = CurTime()
local sight = S("sight")
local best, score, visible
local smell = S("smell") * self.Sharp.smell
local maxRange = math.max(sight * self.Sharp.hear, smell)
local found = ents.FindInSphere(head, maxRange)
if S("crumbs") == 1 and Feel and Feel.crumbs then
for e in pairs(Feel.crumbs) do
if IsValid(e) and head:Distance(e:GetPos()) > maxRange and Feel.Sniffs(e, head, smell) then
found[#found + 1] = e
end
end
end
local oldPrey = self.Prey
if IsValid(oldPrey) and self:Edible(oldPrey) then
local dOld = head:Distance(oldPrey:WorldSpaceCenter())
if dOld <= self:KeepRange() then
best = oldPrey
score = self:Appeal(oldPrey, head, dOld) * STAY
visible = Feel.Sees(head, oldPrey, self)
end
end
for _, e in ipairs(found) do
if e ~= oldPrey and self:Edible(e) then
local d = head:Distance(e:WorldSpaceCenter())
local sees = Feel.Sees(head, e, self)
local noise = Feel.noise[e]
local shot = (now - (e.EvilWormShot or -math.huge)) < HEARD and d < sight * self.Sharp.hear
local step = (now - (e.EvilWormStepAt or -math.huge)) < 2.2 and d < sight * 0.85 * self.Sharp.hear
local soundEmit = (now - (e.EvilWormNoiseAt or -math.huge)) < 2.5 and d < sight * self.Sharp.hear
local heard = shot or step or soundEmit or (noise and now - noise.at < 3 and d < noise.strength * S("hearing") * self.Sharp.hear)
local nose = smell * (e:Health() < 60 and 3 or 1)
local smelt = d < nose or (S("crumbs") == 1 and Feel.Sniffs(e, head, nose))
local rival = e:GetClass() == "evil_snake"
local hasTrail = self.Scent and self.Scent.prey == e
if sees or heard or smelt or rival or hasTrail or Feel.Known(e) then
local value = self:Appeal(e, head, d)
if not sees then value = value * 1.25 end
if not score or value < score then
best, score, visible = e, value, sees
end
end
end
end
if best and self:Stalled(best, head, now) then
best = nil
score = nil
end
if IsValid(oldPrey) and best ~= oldPrey then
self:Watch(oldPrey, self:Above(oldPrey, head) and "climbed" or "outran")
end
if best and best ~= oldPrey then
EvilWorm.Sound(self, "Alert")
self.SniffUntil = now + 0.8
self.Path = nil
end
local foe = self.RageTarget
if self:Raging() and self:Edible(foe) then
best, visible = foe, Feel.Sees(head, foe, self)
end
self.Prey, self.Visible = best, visible
if best then
self:Sniff(best)
self:RecordHotspot(best:GetPos(), 0.35)
if visible then
Feel.Tell(best, best:GetPos())
local mind = Feel.Mind(best)
if mind and best:GetVelocity():Length2DSqr() < 400 and Feel.AimDot(best, head) < 0.2 then
Feel.Remember(best, "hide", best:GetPos())
self:Watch(best, "hid", best:GetPos())
end
end
end
end
function ENT:Forward()
local x = self.Chain.x
return (x[1] - x[2]):GetNormalized()
end
function ENT:EvilPose()
if self.Centre then return self.Centre end
if self.Held then return self.Chain.x[#self.Chain.x] end
return self.Chain.x[1]
end
function ENT:Lead(prey, head, baseSpeed)
local aim = prey:WorldSpaceCenter()
local lead = self.Sharp.lead
if lead <= 0 then return aim end
local vel = prey:GetVelocity()
vel.z = 0
local speed = math.max(baseSpeed, 1)
local predicted = aim + vel * (math.min(head:Distance(aim) / speed, LEAD_MAX) * lead)
local profile = self.Mind and self.Mind.habits[prey]
if profile and profile.lastEscapeDir and profile.lastEscapeDir:LengthSqr() > 0.1 and self.Sharp.tactics > 0.45 then
predicted = predicted + profile.lastEscapeDir * (45 * self.Sharp.tactics)
end
return predicted
end
function ENT:FrontPredict(prey, head, aim)
local fwd = Angle(0, prey:GetAngles().y, 0):Forward()
local tr = util.TraceLine({
start = aim,
endpos = aim + fwd * math.abs(aim.z - head.z),
mask = MASK_SOLID_BRUSHONLY
})
return tr.HitPos - fwd * (tr.Hit and S("radius") * 2 or 0)
end
function ENT:Goal(now)
local Feel = EvilWorm.Feel
local c = self.Chain
local head = c.x[1]
local prey = self.Prey
local learn = 0
if prey:IsPlayer() then
learn = Feel.Learn(prey, 0)
end
local combinedLearn = math.max(learn, self.Sharp.tactics * 0.85)
if self:Passable(head, prey:GetPos()) then
if self.Scent and self.Scent.prey == prey then
self.Scent.i, self.Scent.held = #self.Scent.pts, now
end
self.LastSeen = Vector(prey:GetPos())
local aim = self:Lead(prey, head, S("speed") * self.Sharp.speed)
return aim, 1.08, combinedLearn
end
if now >= (self.TrailOff or 0) then
local crumb = self:Trail(head, now)
if crumb then
return crumb + Vector(0, 0, S("radius")), 1.02, combinedLearn
end
end
if not self.Visible then
local goal = (S("crumbs") == 1 and Feel.Trail(prey, head, self)) or Feel.Known(prey) or self.LastSeen or prey:GetPos()
if head:DistToSqr(goal) < 8100 then
local a = now * 1.4
goal = goal + Vector(math.cos(a), math.sin(a), 0) * 160
end
return goal, 0.9, combinedLearn
end
self.LastSeen = Vector(prey:GetPos())
local aim = prey:WorldSpaceCenter()
local speed = 1
local dist = head:Distance(aim)
if Feel.Airborne(prey) and combinedLearn > 0.2 then
aim = LerpVector(combinedLearn, aim, Feel.Landing(prey) + Vector(0, 0, 30))
speed = 1.25
elseif combinedLearn > 0.2 then
aim = self:Lead(prey, head, S("speed") * self.Sharp.speed)
end
if combinedLearn > 0.4 and dist > 260 and Feel.AimDot(prey, head) < 0.2 then
speed = 0.65
self.Sneaking = true
local behind = prey:GetPos() - prey:GetForward() * 120
aim = behind + Vector(0, 0, 10)
elseif combinedLearn > 0.5 and dist > 200 and Feel.Near(prey, "hurt", prey:GetPos(), 250) and Feel.AimDot(prey, head) > 0.7 then
local side = (aim - head):GetNormalized():Cross(Vector(0, 0, 1))
aim = aim + side * (220 * (self:EntIndex() % 2 == 0 and 1 or -1))
end
if combinedLearn > 0.6 and dist > 1000 then
local spot = Feel.Near(prey, "hide", prey:GetPos(), 400) or Feel.Near(prey, "escape", prey:GetPos(), 400)
if spot then
aim = spot
end
end
if not self:Level(aim, head) and dist > 300 and self.Chain.walls > 0 then
local wallSpot = self:WallNear(head, aim)
if wallSpot and head:Distance(wallSpot) < 280 then
aim = wallSpot
end
end
return aim, speed, combinedLearn
end
function ENT:DriveTo(goal, speed)
speed = math.min(speed, 900)
local c = self.Chain
local head = c.x[1]
local to = goal - head
if to.z > 12 then
c.climb = 1
elseif to.z < -12 then
c.climb = -1
end
local yaw = math.deg(math.atan2(to.y, to.x))
self.GoalYaw = yaw
EvilWorm.Chain.Drive(c, yaw, speed, goal)
end
function ENT:Travel(goal, speed, now)
local Nav = EvilWorm.Nav
local head = self.Chain.x[1]
if self:Passable(head, goal) or self.Chain.fly then
self.Path = nil
return self:DriveTo(goal, speed)
end
if now >= self.NextPath then
self.NextPath = now + 1.1
Nav.Request(self, goal)
end
local path = self.Path
local pulls = 0
while path and path[1] do
if head:DistToSqr(path[1]) < 1600 then
table.remove(path, 1)
elseif path[2] and pulls < PULLS and self:Passable(head, path[2]) then
table.remove(path, 1)
pulls = pulls + 1
else
break
end
end
self:DriveTo(path and path[1] or goal, speed)
end
function ENT:Obstacles()
local head = self.Chain.x[1]
local tr = util.TraceLine({
start = head,
endpos = head + self:Forward() * 75,
filter = self,
mask = MASK_SOLID
})
local e = tr.Entity
if not IsValid(e) or e.EvilHitboxOwner or e:IsPlayer() or e:IsNPC() then return end
local class = e:GetClass()
if DOORS[class] then
e:Fire("Unlock")
if class == "prop_door_rotating" then
e:Fire("OpenAwayFrom", "!activator", 0, self)
else
e:Fire("Open")
end
if self.Mind then
self.Mind.doorsOpened = self.Mind.doorsOpened + 1
end
elseif class == "prop_physics" then
local phys = e:GetPhysicsObject()
if IsValid(phys) then
phys:Wake()
phys:ApplyForceCenter((self:Forward() * 380 + Vector(0, 0, 90)) * math.min(phys:GetMass(), 280))
end
end
end
function ENT:Cramped(head, yaw)
local reach = S("radius") * TURN_ROOM
local side = Angle(0, yaw + 90, 0):Forward() * reach
local filter = self.Chain.filter
local a = util.TraceLine({ start = head, endpos = head + side, mask = MASK_SOLID, filter = filter }).Fraction
local b = util.TraceLine({ start = head, endpos = head - side, mask = MASK_SOLID, filter = filter }).Fraction
return a + b < 1
end
function ENT:Turnabout(now, c, head, yaw)
if c.fly or EvilWorm.Chain.Surface(c) ~= "floor" or now < (self.BackRest or 0) then
return false
end
if not self.GoalYaw or math.abs(math.AngleDifference(self.GoalYaw, yaw)) <= BEHIND or not self:Cramped(head, yaw) then
self.Backed = 0
return false
end
self.Backed = (self.Backed or 0) + BACK_STEP
if self.Backed > BACK_LIMIT then
self.Backed = 0
self.BackRest = now + BACK_REST
EvilWorm.Chain.Ghost(c, SLIP)
return false
end
local backSpeed = math.max(S("speed") * self.Sharp.speed * BACK_PACE, BACK_SLOWEST)
if EvilWorm.Chain.Back then
EvilWorm.Chain.Back(c, BACK_STEP, backSpeed)
end
self.BackUntil = now + BACK_STEP
self.Track = nil
return true
end
function ENT:Loiter(now, c, head)
if now < (self.NextTrack or 0) then return false end
self.NextTrack = now + TRACK_EVERY
local track = self.Track
if not track or now - track[#track][3] > TRACK_EVERY * 2 then
track = {}
end
self.Track = track
track[#track + 1] = { Vector(head), c.speed or 100, now }
if #track > TRACK_SPAN then
table.remove(track, 1)
end
if #track < TRACK_SPAN then return false end
local travel = 0
for k = 2, #track do
travel = travel + track[k][2] * TRACK_EVERY
end
return travel >= LOITER_TRAVEL and head:Distance(track[1][1]) < travel * LOITER_SHARE
end
function ENT:Unstick(now, c, head)
local level = now < (self.StuckAgain or 0) and (self.StuckLevel or 0) + 1 or 1
self.StuckLevel = level
self.StuckAgain = now + STUCK_AGAIN
self.Track = nil
EvilWorm.Chain.Squeeze(c, SQUEEZE)
c.climb = -c.climb
if IsValid(self.Prey) and self:Above(self.Prey, head) then
self:Watch(self.Prey, "climbed")
end
if level >= 2 then
EvilWorm.Chain.Ghost(c, SLIP)
if level == 2 and navmesh and navmesh.IsLoaded() then
self.TrailOff = now + TRAIL_OFF
end
end
self.Path = nil
self:Obstacles()
end
function ENT:Steer(now)
local Feel = EvilWorm.Feel
local c = self.Chain
local head = c.x[1]
local base = S("speed") * self:Haste() * self.Sharp.speed
local prey = self.Prey
c.fly = false
self.Sneaking = false
if self.BackUntil then
if now < self.BackUntil then
return
end
self.BackUntil = nil
end
if now >= self.NextStuck then
if head:Distance(self.StuckPos) < 20 or self:Loiter(now, c, head) then
self:Unstick(now, c, head)
if IsValid(prey) then
local goal = EvilWorm.Nav.Probes(head, prey:GetPos())
self.Path = goal and { goal } or nil
end
end
self.StuckPos:Set(head)
self.NextStuck = now + STUCK_TIME
self:Obstacles()
end
if self:Raging() then
self.FleeUntil = 0
end
if now < self.FleeUntil and self.HideSpot then
return self:Travel(self.HideSpot, base * 1.7, now)
end
if not self:Edible(prey) then
if self:EggSeek(now, c, head) then return end
local hotspot = self:BestHotspot(head)
if hotspot and head:DistToSqr(hotspot) > 65536 and now % 18 >= 5 then
self.Resting = false
return self:Travel(hotspot, base * 0.55, now)
end
if now % 24 < 7 then
self.Resting = true
EvilWorm.Chain.Drive(c, c.tick * 0.9 % 360, base * 0.12)
else
self.Resting = false
if math.random() < 0.015 then
self.Yaw = self.Yaw + math.Rand(-90, 90)
end
EvilWorm.Chain.Drive(c, self.Yaw, base * 0.42)
end
return
end
self.Resting = false
if now >= self.NextBurst then
self.BurstGoal = math.Rand(0.95, 1.28)
self.NextBurst = now + math.Rand(0.8, 1.8)
end
self.Burst = math.Approach(self.Burst, self.BurstGoal or 1, FrameTime() * 1.6)
local goal, factor, learn = self:Goal(now)
c.fly = false
local speed = base * factor * self.Burst * (0.95 + 0.14 * math.sin(c.wave))
local yaw = self.Yaw or 0
if self:Turnabout(now, c, head, yaw) then
return
end
if not self:Raging() and learn > 0.3 and self.Visible and Feel.Armed(prey) and Feel.AimDot(prey, head) > 0.94 then
if now >= self.NextDodge then
self.NextDodge = now + 0.35
self.DodgeSide = -(self.DodgeSide or 1)
end
local side = (goal - head):GetNormalized():Cross(Vector(0, 0, 1))
goal = head + (goal - head):GetNormalized() * 120 + side * (110 * self.DodgeSide)
speed = base * 1.55
end
self:Travel(goal, self:Raging() and speed * 1.75 or speed, now)
end
function ENT:Bite(now)
local prey = self.Prey
if self.Held or now < self.NextBite or not self:Edible(prey) then return end
local head = self.Chain.x[1]
local tail = self.Chain.x[#self.Chain.x]
local reach = (S("radius") * self.Chain.girth + 35) * self.Sharp.reach
local target = prey:GetClass() == "evil_snake" and prey.Chain.x[math.min(3, #prey.Chain.x)] or prey:NearestPoint(head)
local dist = math.min(head:Distance(target), tail:Distance(target))
self.Mouth = dist < reach * 4 and 1 or 0
if dist > reach then
if dist < reach * 3 and self.ArchUntil < now - 2 then
self.ArchUntil = now + 0.45
end
return
end
if now < self.ArchUntil then return end
self.NextBite = now + (self:Raging() and 0.6 or 1.2)
if prey:GetClass() == "evil_snake" then
if prey.Release then prey:Release() end
prey.EvilWormHolder = self
self:Begin(prey, now, target)
return
end
self:Hurt(prey, S("damage") * (self:Raging() and 0.8 or 0.4), DMG_SLASH)
EvilWorm.Sound(self, "Attack")
if not IsValid(prey) or (prey:Health() <= 0 and not (prey:IsNextBot() and prey:GetMaxHealth() <= 0)) then return end
if not Evil.Grip(prey, self, { bone = "ValveBiped.Bip01_Pelvis", speed = 1300 }) then return end
self:Begin(prey, now, prey:GetPos())
if prey:IsPlayer() then
local learn = EvilWorm.Feel.Learn(prey, 0)
Evil.Mash(prey, self, {
key = IN_JUMP,
gain = (S("escape_gain") * (1 - 0.6 * learn)) / self.Sharp.grip,
decay = 0.2,
done = function(ply)
if not IsValid(self) then return end
EvilWorm.Feel.Remember(ply, "escape", ply:GetPos())
self:Watch(ply, "slipped", ply:GetPos())
self:Release()
end,
})
end
end
function ENT:Hurt(ent, amount, kind)
local dmg = DamageInfo()
dmg:SetDamage(amount)
dmg:SetDamageType(kind)
dmg:SetAttacker(self)
dmg:SetInflictor(self)
dmg:SetDamagePosition(ent:WorldSpaceCenter())
ent:TakeDamageInfo(dmg)
end
function ENT:Begin(ent, now, at)
self.Held = ent
self.HeldAt = now
self.Pain = 0
self.NextSqueeze = now + 1 / EvilWorm.EatSpeed()
self.DragGoal = self:FindDarkSpot(at)
self.DragUntil = now + 5.5
self.Centre = nil
local tail = self.Chain.x[#self.Chain.x]
local dir = (tail - at):GetNormalized()
for i = 0, 3 do
local idx = #self.Chain.x - i
if idx >= 1 then
self:Place(idx, at + dir * (i * 12), 0.85)
end
end
end
function ENT:Release()
local ent = self.Held
self.Held = nil
self.Centre = nil
self.DragGoal = nil
self.DragUntil = nil
self.Mouth = 0
self:EndChew(ent)
if not IsValid(ent) then return end
self.Shun[ent] = CurTime() + 4
if ent:GetClass() == "evil_snake" then
ent.EvilWormHolder = nil
if EvilSnake and ent.Chain then
EvilSnake.Chain.Unpin(ent.Chain)
end
return
end
if ent:IsPlayer() then
Evil.StopMash(ent)
end
Evil.LetGo(ent, 1.5)
end
function ENT:Hold(now)
local ent = self.Held
if not ent then return end
local snake = IsValid(ent) and ent:GetClass() == "evil_snake"
local unkillableBot = IsValid(ent) and ent:IsNextBot() and ent:GetMaxHealth() <= 0
local invalidVictim = not IsValid(ent)
or (snake and not ent.Chain)
or (not snake and ((not unkillableBot and ent:Health() <= 0) or Evil.Owner(ent) ~= self))
if invalidVictim then
if IsValid(ent) and ent:IsPlayer() then
Evil.StopMash(ent)
end
self:EndChew(ent)
self.Held = nil
self.Centre = nil
self.DragGoal = nil
self.DragUntil = nil
self.Mouth = 0
return
end
local c = self.Chain
local tail = c.x[#c.x]
if not self.Centre then
self.Mouth = 0
if snake then
EvilSnake.Chain.Pin(ent.Chain, math.min(3, #ent.Chain.x), tail)
end
if not self.DragGoal or tail:DistToSqr(self.DragGoal) < 12000 or now >= self.DragUntil then
local floor = util.TraceLine({
start = tail + Vector(0, 0, 30),
endpos = tail - Vector(0, 0, 400),
mask = MASK_SOLID_BRUSHONLY
})
self.Centre = (floor.Hit and floor.HitPos or tail) + Vector(0, 0, 28)
self.HeldAt = now
self.NextSqueeze = now + 0.6
EvilWorm.Sound(self, "Chew")
end
return
end
self.Mouth = 1
if snake then
EvilSnake.Chain.Pin(ent.Chain, math.min(3, #ent.Chain.x), self.Centre - Vector(0, 0, 10))
end
if not snake and self:SwallowsAlive() then
if not self.Chew then
self:StartChew(ent, now)
else
self:ChewUpdate(ent, now)
end
return
end
if self.Chew then
return self:Release()
end
if now < self.NextSqueeze then return end
self.NextSqueeze = now + 1 / EvilWorm.EatSpeed()
local amount = S("hold_damage") * (1 + math.min((now - self.HeldAt) * EvilWorm.EatSpeed(), 8) * 0.15)
EvilWorm.Sound(self, "Chew")
if snake then
if not (ent.Immortal or ent.EvilImmortal) then
self:Hurt(ent, amount, DMG_DROWN)
end
if now - self.HeldAt > 9 then
self:Release()
end
return
end
if unkillableBot then
if now - self.HeldAt >= 2.2 then
return self:Swallow(ent)
end
return
end
if ent:Health() <= amount then
return self:Swallow(ent)
end
self:Hurt(ent, amount, DMG_DROWN)
end
function ENT:Swallow(ent)
local record = self.Stomach:Eat(ent, { size = 1 })
self.Held = nil
self.Centre = nil
self.DragGoal = nil
self.DragUntil = nil
self.Mouth = 0
if ent:IsPlayer() then
Evil.StopMash(ent)
end
Evil.Up(ent)
self:AbsorbVictimKnowledge(ent)
if ent:IsPlayer() then
self:Hurt(ent, ent:Health() + ent:Armor() * 5 + 1000, DMG_DROWN)
local rag = ent:GetRagdollEntity()
if IsValid(rag) then
rag:Remove()
end
else
hook.Run("OnNPCKilled", ent, self, self)
ent:Remove()
end
self.Eaten = self.Eaten + 1
self.Mind.eaten = self.Mind.eaten + 1
self:Sharpen()
self.HP = math.min(S("health") * (1 + self.Eaten * 0.08), self.HP + 165)
local meal = { at = CurTime(), record = record }
self.Meals[#self.Meals + 1] = meal
if ent:IsPlayer() and not ent:Alive() then
meal.ride = true
EvilWorm.StartRide(ent, self, 0.05)
end
EvilWorm.Sound(self, "Gulp")
Evil.Frighten(self.Chain.x[1], 600, 8, true)
self:Grow()
end
function ENT:OpenWay(now)
if now < (self.NextDoor or 0) then return end
self.NextDoor = now + 0.3
local head = self.Chain.x[1]
local reach = S("radius") * self.Chain.girth + 52
for _, e in ipairs(ents.FindInSphere(head, reach)) do
local class = e:GetClass()
if now >= (e.EvilWormOpened or 0) then
if DOORS[class] and S("open_doors") == 1 then
e.EvilWormOpened = now + 4
e:Fire("Unlock")
if class == "prop_door_rotating" then
e:Fire("OpenAwayFrom", "!activator", 0.1, self)
else
e:Fire("Open", "", 0.1)
end
self:EmitSound("doors/latchunlocked1.wav", 75, 80)
if self.Mind then
self.Mind.doorsOpened = self.Mind.doorsOpened + 1
end
elseif S("break_windows") == 1 and GLASS_CLASSES[class] then
if class == "func_breakable_surf" then
e.EvilWormOpened = now + 4
e:Fire("Shatter", "0.5 0.5 2000")
if self.Mind then
self.Mind.glassBroken = self.Mind.glassBroken + 1
end
elseif class == "func_breakable" and e:GetInternalVariable("material") == 0 then
e.EvilWormOpened = now + 4
e:Fire("Break")
if self.Mind then
self.Mind.glassBroken = self.Mind.glassBroken + 1
end
end
end
end
end
end
function ENT:Grow()
local want = self.BaseSegments + self.Eaten * S("growth")
if S("endless_growth") ~= 1 then
want = math.min(want, math.max(S("max_segments"), self.BaseSegments))
end
EvilWorm.Chain.Fit(self.Chain, want)
EvilWorm.Chain.Swell(self.Chain, math.min((self.BaseGirth or 1) + self.Eaten * 0.05, 1.6))
self.Dirty = true
end
function ENT:Place(i, target, weight)
local c = self.Chain
local from = c.x[i]
local goal = LerpVector(weight, from, target)
local tr = util.TraceLine({ start = from, endpos = goal, mask = MASK_SOLID_BRUSHONLY })
if tr.Hit then
goal = tr.HitPos + tr.HitNormal * (c.hull[i] or 4)
end
c.x[i] = goal
c.old[i] = Vector(goal)
c.awake = true
self.Dirty = true
end
function ENT:Animate(now)
local c = self.Chain
local n = #c.x
if self.Held and not self.Centre and IsValid(self.Held) then
return
end
if self.Held and self.Centre then
if self.Chew then
return self:ChewPose(now)
end
local t = now - self.HeldAt
local tight = math.min(t / 2.5, 1)
local pulse = math.sin(now * 5) * 2
local ring = S("radius") * c.girth + 20 - 8 * tight + pulse
local first, last = 3, math.min(n, 3 + math.floor(n * 0.65))
for i = first, last do
local k = i - first
local a = k * S("segment_length") / ring + now * 0.6
local height = (0.5 - k / math.max(last - first, 1)) * 40
self:Place(i, self.Centre + Vector(math.cos(a) * ring, math.sin(a) * ring, height), 0.25 * math.min(t * 2, 1))
end
self:Place(1, self.Centre + Vector(math.cos(now) * 14, math.sin(now) * 14, 26), 0.2)
return
end
if self.SniffUntil and now < self.SniffUntil then
for i = 1, math.min(4, n) do
self:Raise(i, (4 - i) * 5 + math.sin(now * 14) * 2)
end
elseif now < self.ArchUntil then
for i = 2, math.min(8, n) do
self:Raise(i, math.sin((i - 1) / 7 * math.pi) * 14)
end
end
end
function ENT:Height(pos, reach)
local tr = util.TraceLine({ start = pos, endpos = pos - Vector(0, 0, reach), mask = MASK_SOLID_BRUSHONLY })
if tr.Hit then
return pos.z - tr.HitPos.z, tr.HitPos.z
end
end
function ENT:Raise(i, lift)
local pos = self.Chain.x[i]
local _, floor = self:Height(pos, 80)
if not floor then return end
self:Place(i, Vector(pos.x, pos.y, floor + (self.Chain.hull[i] or 4) + math.max(lift, 0)), 0.25)
end
function ENT:Ground()
local c = self.Chain
if self.Held or EvilWorm.Chain.Surface(c) == "wall" then return end
if not self:Height(c.x[1], 90) then
EvilWorm.Chain.Limp(c, 0.3)
end
end
function ENT:Reach(target, weight)
local c = self.Chain
local count = math.min(6, #c.x - 2)
if count < 3 then return end
local root = c.x[count + 1]
local _, floor = self:Height(root + Vector(0, 0, 24), 120)
if not floor then return end
local goal = Vector(target.x, target.y, math.Clamp(target.z, floor + (c.hull[1] or 4), floor + (c.hull[1] or 4) + 20))
local lengths, pose = {}, { [count + 1] = root }
for i = 1, count do
lengths[i] = c.x[i]:Distance(c.x[i + 1])
pose[i] = c.x[i] + Vector(0, 0, math.sin((1 - (i - 1) / count) * math.pi * 0.75) * 6)
end
for _ = 1, 4 do
pose[1] = Vector(goal)
for i = 2, count do
pose[i] = pose[i - 1] + (pose[i] - pose[i - 1]):GetNormalized() * lengths[i - 1]
end
for i = count, 1, -1 do
pose[i] = pose[i + 1] + (pose[i] - pose[i + 1]):GetNormalized() * lengths[i]
end
end
for i = 1, count do
local low = floor + (c.hull[i] or 4)
pose[i].z = math.Clamp(pose[i].z, low, math.max(low, floor + (c.hull[1] or 4) + 22))
local j = c.x[i]
local step = (pose[i] - j) * (weight * (1 - 0.6 * (i - 1) / count))
if not util.TraceLine({ start = j, endpos = j + step, mask = MASK_SOLID_BRUSHONLY }).Hit then
c.x[i] = j + step
c.old[i] = c.old[i] + step * 0.85
c.awake = true
end
end
end
function ENT:LookTarget()
if GetConVar("ai_disabled"):GetBool() then return end
local head = self.Chain.x[1]
local prey = self.Prey
if self.Visible and self:Edible(prey) and prey:GetClass() ~= "evil_snake" then
if head:DistToSqr(prey:WorldSpaceCenter()) < 67600 then
return prey:WorldSpaceCenter()
end
return
end
if IsValid(prey) then return end
if GetConVar("ai_ignoreplayers"):GetBool() then return end
for _, ply in ipairs(player.GetAll()) do
if ply:Alive() and not IsValid(ply.EvilWormInside) and head:DistToSqr(ply:EyePos()) < 122500 then
return ply:EyePos()
end
end
end
function ENT:Rescue(now)
local c = self.Chain
if util.IsInWorld(c.x[1]) then
if now >= (self.NextSafe or 0) then
self.NextSafe = now + 1
self.Safe = {}
for i = 1, #c.x do
self.Safe[i] = Vector(c.x[i])
end
end
elseif self.Safe then
for i = 1, #c.x do
local p = self.Safe[math.min(i, #self.Safe)]
c.x[i], c.old[i] = Vector(p), Vector(p)
end
self.Dirty = true
end
end
function ENT:Aimed(ply)
local from, aim = ply:GetShootPos(), ply:GetAimVector()
local best, score, along
for i, p in ipairs(self.Chain.x) do
local t = math.max((p - from):Dot(aim), 0)
local d = (from + aim * t):Distance(p)
if d < (self.Chain.hull[i] or 4) + 10 and (not along or t < along) then
best, score, along = i, d, t
end
end
if best and not util.TraceLine({ start = from, endpos = self.Chain.x[best], mask = MASK_SOLID_BRUSHONLY }).Hit then
return best, along
end
end
function ENT:Freeze()
if not IsValid(self.Grabber) then return end
self.Frozen = { joint = self.GrabJoint, pos = Vector(self.Chain.x[self.GrabJoint]) }
self.Grabber = nil
local phys = self:GetPhysicsObject()
if IsValid(phys) then phys:EnableMotion(false) end
self.Dirty = true
end
function ENT:Thaw()
self.Frozen = nil
EvilWorm.Chain.Unpin(self.Chain)
self.Dirty = true
end
function ENT:Grab(ply)
if self.NoGrab or IsValid(self.Grabber) then return end
local joint = self:Aimed(ply) or 1
self:Thaw()
self:Release()
self.Grabber = ply
self.GrabJoint = joint
self.GrabOff = self.Chain.x[joint] - self:GetPos()
local phys = self:GetPhysicsObject()
if IsValid(phys) then
phys:EnableMotion(true)
phys:Wake()
end
EvilWorm.Sound(self, "Hurt")
self.Dirty = true
end
function ENT:Drop()
local ply = self.Grabber
self.Grabber = nil
local phys = self:GetPhysicsObject()
if IsValid(phys) then phys:EnableMotion(false) end
EvilWorm.Chain.Unpin(self.Chain)
self.Dirty = true
if IsValid(ply) and not self.Dead then
if EvilWorm.Feel.Learn(ply, 0.05) > 0.5 then
self.HideSpot = EvilWorm.Feel.Hide(self, ply)
self.FleeUntil = CurTime() + 1.5
else
self.Prey, self.Visible = ply, true
end
self.NextLook = CurTime() + 3
end
end
function ENT:Digest(now)
for i = #self.Meals, 1, -1 do
local meal = self.Meals[i]
if now - meal.at >= EvilWorm.DigestTime() then
self.Stomach:Settle(meal.record)
if not self.EggReady then
self.EggReady = true
self.EggSince = now
end
self.Stomach:Changed()
table.remove(self.Meals, i)
self.Dirty = true
end
end
end
function ENT:EvilStomachSummary()
local m = self.Mind or {}
return {
health = math.ceil(self.HP),
eaten = self.Eaten,
segments = #self.Chain.x - 1,
climbed = m.climbed or 0,
outran = m.outran or 0,
slipped = m.slipped or 0,
tactics = math.Round((self.Sharp and self.Sharp.tactics or 0) * 100),
}
end
function ENT:Send(now)
local x = self.Chain.x
local stamp = now - (self.Chain.acc or 0)
net.Start("EvilWormBody", true)
net.WriteEntity(self)
net.WriteDouble(stamp)
net.WriteEntity(IsValid(self.Grabber) and self.Grabber or NULL)
net.WriteUInt(self.GrabJoint or 1, 7)
net.WriteBool(self.Frozen ~= nil)
net.WriteUInt(#x, 7)
for i = 1, #x do
net.WriteVector(x[i])
end
net.WriteFloat(self.Chain.girth)
net.WriteFloat(EvilWorm.Chain.Link(self.Chain))
net.WriteBool(self.Mouth > 0)
net.WriteBool(self.Dead ~= nil)
local shown = {}
for _, meal in ipairs(self.Meals) do
if not meal.ride then
shown[#shown + 1] = meal
end
end
local count = math.min(#shown, MAX_MEALS)
net.WriteUInt(count, 3)
for i = #shown - count + 1, #shown do
net.WriteFloat((now - shown[i].at) / EvilWorm.DigestTime())
end
net.WriteFloat(self:LayProgress(now))
net.WriteBool(self:Raging())
net.Broadcast()
end
function ENT:Learn(dt)
local head = self.Chain.x[1]
for _, p in ipairs(player.GetAll()) do
if p:Alive() and p:GetPos():DistToSqr(head) < 2250000 then
EvilWorm.Feel.Learn(p, dt / 45)
if p:GetVelocity():Length2DSqr() > 40000 then
self:RecordHotspot(p:GetPos(), dt * 0.2)
end
end
end
end
function ENT:TrackMovementDistance()
local head = self.Chain.x[1]
if self.LastHeadPos and self.Mind then
local dist = head:Distance(self.LastHeadPos)
if dist < 500 then
self.Mind.totalDistance = self.Mind.totalDistance + dist
end
end
self.LastHeadPos = Vector(head)
end
function ENT:Think()
local now = CurTime()
local c = self.Chain
local dt = math.min(now - self.Last, 0.05)
self.Last = now
if self.Grabber and not IsValid(self.Grabber) then
self:Drop()
end
local held = IsValid(self.Grabber)
if self.Dead then
if held or self.Frozen then
self.Dead = math.max(self.Dead, now + 8)
end
if now >= self.Dead then
self:Remove()
return
end
if now < (self.DiedAt or 0) + 4 and math.random() < 0.25 then
local i = math.random(#c.x)
local jerk = VectorRand() * 50
EvilWorm.Chain.Kick(c, i, Vector(jerk.x, jerk.y, 0))
end
elseif GetConVar("ai_disabled"):GetBool() then
self:Release()
self.Prey = nil
self.Visible = false
self.Path = nil
self.SniffUntil = nil
self.Mouth = 0
EvilWorm.Chain.Drive(c, self.Yaw, 0)
elseif held then
EvilWorm.Chain.Limp(c, 0.5)
else
self:PruneMemory(now)
self:Learn(dt)
self:TrackMovementDistance()
if not self.Held and now >= self.NextLook then
self.NextLook = now + 0.22
self:Look()
end
if IsValid(self.Prey) then
self:Sniff(self.Prey)
end
if self.Held then
if not self.Centre and self.DragGoal then
self:Travel(self.DragGoal, S("speed") * 1.65 * self.Sharp.speed, now)
else
EvilWorm.Chain.Drive(c, self.Yaw, 0)
end
elseif self.Laying then
EvilWorm.Chain.Drive(c, self.Yaw, 0)
self:LayUpdate(now)
else
self:LayFallback(now)
if not self.Dead and not self.Frozen and not IsValid(self.Grabber) then
self:OpenWay(now)
end
self:Steer(now)
self:Bite(now)
end
self:Hold(now)
self:Digest(now)
end
if held then
local ply = self.Grabber
local w = ply:GetActiveWeapon()
if ply:Alive() and ply:KeyDown(IN_ATTACK) and IsValid(w) and w:GetClass() == "weapon_physgun" and self.GrabJoint <= #c.x then
self.GrabOff:Mul(math.exp(-8 * dt))
EvilWorm.Chain.Pin(c, self.GrabJoint, self:GetPos() + self.GrabOff)
else
self:Drop()
end
end
if self.Frozen then
if self.Frozen.joint <= #c.x then
EvilWorm.Chain.Pin(c, self.Frozen.joint, self.Frozen.pos)
else
self:Thaw()
end
end
local stepped = EvilWorm.Chain.Update(c, dt)
if stepped then
self.Dirty = true
end
self:Rescue(now)
if not self.Dead then
self:Stew(now)
end
if not self.Dead and not held then
self:Animate(now)
if not self.Held and not self.Laying and EvilWorm.Chain.Surface(c) ~= "wall" then
local look = self:LookTarget()
if look then
self.LookAt = self.LookAt and LerpVector(0.22, self.LookAt, look) or Vector(look)
self:Reach(self.LookAt, 0.22)
self.Dirty = true
else
self.LookAt = nil
end
end
self:Ground()
end
if not held then
self:SetPos(c.x[1])
end
self.Hitbox:Place(c.x, function(i) return c.hull[i] or 4 end)
self.Hitbox:Think(now)
if (self.Dirty or held or self.Frozen) and now >= self.NextSend then
self.Dirty = false
self.NextSend = now + 0.015
self:Send(now)
end
self:NextThink(now)
return true
end
function ENT:UpdateTransmitState()
return TRANSMIT_ALWAYS
end
function ENT:OnTakeDamage(dmg)
if self.Dead then return end
local amount = self.Hitbox:Fresh(dmg)
if amount <= 0 then return end
self.HP = self.HP - amount
if self.HP > 0 and CurTime() >= (self.NextCry or 0) and not dmg:IsDamageType(DMG_DROWN) then
self.NextCry = CurTime() + 1
EvilWorm.Sound(self, "Hurt")
end
self.Pain = self.Pain + amount
if self.Mind then
self.Mind.damageTaken = self.Mind.damageTaken + amount
end
local fx = EffectData()
fx:SetOrigin(dmg:GetDamagePosition())
util.Effect("BloodImpact", fx)
local attacker = dmg:GetAttacker()
if IsValid(attacker) and attacker:IsPlayer() then
EvilWorm.Feel.Remember(attacker, "hurt", attacker:GetPos())
EvilWorm.Feel.Tell(attacker, attacker:GetPos())
self:RecordHotspot(attacker:GetPos(), 2.0)
if not self.Held and EvilWorm.Feel.Learn(attacker, 0.03) > 0.25 then
self.HideSpot = EvilWorm.Feel.Hide(self, attacker)
self.FleeUntil = CurTime() + 2.5
self.Path = nil
end
end
self:Flinch(dmg, amount)
if dmg:IsBulletDamage() or dmg:IsDamageType(DMG_BUCKSHOT) or dmg:IsExplosionDamage() then
self.Boost = math.min(2.2, self:Haste() + 0.25)
self.BoostUntil = CurTime() + 6
self.Chain.awake, self.Chain.still = true, 0
end
if self.Held and self.Pain >= 120 then
self:Release()
end
if dmg:IsExplosionDamage() then
EvilWorm.Chain.Limp(self.Chain, 1.5)
end
if self.HP <= 0 then
self:Die(dmg:GetAttacker())
end
end
function ENT:Flinch(dmg, amount)
local now = CurTime()
if now < (self.NextFlinch or 0) or dmg:IsDamageType(DMG_DROWN) then return end
self.NextFlinch = now + 0.15
local c, at = self.Chain, dmg:GetDamagePosition()
local hit, dist
for i, p in ipairs(c.x) do
local d = p:DistToSqr(at)
if not dist or d < dist then
hit, dist = i, d
end
end
local attacker = dmg:GetAttacker()
local from = IsValid(attacker) and attacker:WorldSpaceCenter() or at
local away = c.x[hit] - from
away.z = 0
away:Normalize()
local side = away:Cross(Vector(0, 0, 1)) * (math.random(2) == 1 and 1 or -1)
local force = math.Clamp(60 + amount * 3, 60, 260)
for i = math.max(1, hit - 3), math.min(#c.x, hit + 3) do
local w = 1 - math.abs(i - hit) / 4
EvilWorm.Chain.Kick(c, i, (away + side * 0.6 + Vector(0, 0, 0.35)) * (force * w))
end
end
function ENT:Haste()
return CurTime() < (self.BoostUntil or 0) and self.Boost or 1
end
function ENT:Raging()
return not self.Dead and CurTime() < (self.RageUntil or 0)
end
function ENT:Enrage(killer)
if self.Dead or S("rage_time") <= 0 then return end
self.RageUntil = CurTime() + S("rage_time")
self.RageTarget = IsValid(killer) and (killer:IsPlayer() or killer:IsNPC() or killer:IsNextBot()) and killer or nil
self.Laying = nil
self.EggGoal = nil
self.NextLook = 0
self.Path = nil
self.Chain.awake, self.Chain.still = true, 0
EvilWorm.Sound(self, "Enrage")
end
function ENT:Die(killer)
if IsValid(self.Mother) and self.Mother ~= self and self.Eaten < 3 and IsValid(killer) then
self.Mother:Enrage(killer)
end
self.Laying = nil
self.Dead = CurTime() + CORPSE_TIME
self.DiedAt = CurTime()
self:Thaw()
self:Release()
self:SpitOut()
self.Mouth = 0
Evil.Absent(self)
EvilWorm.Chain.Limp(self.Chain, CORPSE_TIME)
EvilWorm.Sound(self, "Death")
self.Dirty = true
end
function ENT:OnRemove()
self.Grabber = nil
self:Release()
self:SpitOut()
if self.Hitbox then
self.Hitbox:Clear()
end
Evil.Absent(self)
end
local worms = {}
hook.Add("OnEntityCreated", "EvilWormTrack", function(ent)
if IsValid(ent) and ent:GetClass() == "evil_worm" then
worms[ent] = true
end
end)
hook.Add("EntityRemoved", "EvilWormTrack", function(ent)
worms[ent] = nil
end)
concommand.Add("evil_worm_mind", function(ply)
if IsValid(ply) and not ply:IsSuperAdmin() then return end
for worm in pairs(worms) do
if IsValid(worm) and worm.Mind then
local m = worm.Mind
local msg = string.format(
"[EvilWorm #%d] Eaten: %d | Climbed: %d | Outran: %d | Slipped: %d | Hotspots: %d | Tactics: %d%%",
worm:EntIndex(),
m.eaten or 0,
m.climbed or 0,
m.outran or 0,
m.slipped or 0,
#(m.hotspots or {}),
math.Round((worm.Sharp and worm.Sharp.tactics or 0) * 100)
)
if IsValid(ply) then
ply:ChatPrint(msg)
else
print(msg)
end
end
end
end)
concommand.Add("evil_worm_reset_mind", function(ply)
if IsValid(ply) and not ply:IsSuperAdmin() then return end
for worm in pairs(worms) do
if IsValid(worm) and worm.InitializeBrain then
worm:InitializeBrain()
end
end
end)
function ENT:GetMemorySnapshot()
local m = self.Mind
if not m then return {} end
return {
eaten = m.eaten,
climbed = m.climbed,
outran = m.outran,
slipped = m.slipped,
ambushed = m.ambushed,
flanked = m.flanked,
doorsOpened = m.doorsOpened,
glassBroken = m.glassBroken,
damageTaken = m.damageTaken,
totalDistance = math.Round(m.totalDistance),
hotspotCount = #m.hotspots,
victimCount = #m.victims,
}
end
function ENT:ApplyMemorySnapshot(snap)
if not snap or not self.Mind then return end
local m = self.Mind
m.eaten = snap.eaten or m.eaten
m.climbed = snap.climbed or m.climbed
m.outran = snap.outran or m.outran
m.slipped = snap.slipped or m.slipped
m.ambushed = snap.ambushed or m.ambushed
m.flanked = snap.flanked or m.flanked
m.doorsOpened = snap.doorsOpened or m.doorsOpened
m.glassBroken = snap.glassBroken or m.glassBroken
m.damageTaken = snap.damageTaken or m.damageTaken
m.totalDistance = snap.totalDistance or m.totalDistance
self:Sharpen()
end
function ENT:EvaluateThreat(ent)
if not IsValid(ent) then return 0 end
local threat = 0
if ent:IsPlayer() then
threat = threat + 50
local wep = ent:GetActiveWeapon()
if IsValid(wep) then
local class = wep:GetClass()
if class == "weapon_rpg" or class == "weapon_shotgun" or class == "weapon_ar2" then
threat = threat + 40
elseif class == "weapon_crowbar" or class == "weapon_stunstick" then
threat = threat + 10
else
threat = threat + 20
end
end
elseif ent:GetClass() == "evil_snake" then
threat = threat + 85
elseif ent:IsNextBot() then
threat = threat + 45
elseif ent:IsNPC() then
threat = threat + 30
end
local profile = self.Mind and self.Mind.habits[ent]
if profile then
threat = threat + (profile.slipped or 0) * 12 + (profile.climbed or 0) * 8
end
return threat
end
function ENT:SelectBestAmbushVector(prey)
if not IsValid(prey) then return nil end
local head = self.Chain.x[1]
local preyPos = prey:GetPos()
local preyFwd = Angle(0, prey:EyeAngles().y, 0):Forward()
local right = preyFwd:Cross(Vector(0, 0, 1))
local candidates = {
preyPos - preyFwd * 140,
preyPos + right * 160 - preyFwd * 60,
preyPos - right * 160 - preyFwd * 60,
preyPos + preyFwd * 180,
}
local bestPos, bestScore
for i = 1, #candidates do
local cPos = candidates[i]
if self:Passable(head, cPos) then
local trDown = util.TraceLine({
start = cPos + Vector(0, 0, 32),
endpos = cPos - Vector(0, 0, 128),
mask = MASK_SOLID_BRUSHONLY
})
if trDown.Hit then
local groundPos = trDown.HitPos + Vector(0, 0, 8)
local dot = (groundPos - preyPos):GetNormalized():Dot(preyFwd)
local score = (1 - dot) * 200 - head:Distance(groundPos) * 0.25
if not bestScore or score > bestScore then
bestPos, bestScore = groundPos, score
end
end
end
end
return bestPos
end
function ENT:ComputeFlankWaypoint(prey, head)
if not IsValid(prey) then return nil end
local toPrey = prey:GetPos() - head
local dist = toPrey:Length()
if dist < 180 or dist > 1400 then return nil end
local dir = toPrey / dist
local side = dir:Cross(Vector(0, 0, 1))
local sign = (self:EntIndex() % 2 == 0) and 1 or -1
local mid = head + dir * (dist * 0.55) + side * (190 * sign)
if self:Passable(head, mid) and self:Passable(mid, prey:GetPos()) then
return mid
end
local altMid = head + dir * (dist * 0.55) - side * (190 * sign)
if self:Passable(head, altMid) and self:Passable(altMid, prey:GetPos()) then
return altMid
end
return nil
end
function ENT:PredictEscapeDestination(prey)
if not IsValid(prey) or not self.Mind then return nil end
local profile = self.Mind.habits[prey]
if not profile or profile.lastEscapeDir:LengthSqr() < 0.05 then return nil end
local origin = prey:GetPos()
local tr = util.TraceLine({
start = origin + Vector(0, 0, 24),
endpos = origin + profile.lastEscapeDir * 450 + Vector(0, 0, 24),
mask = MASK_SOLID_BRUSHONLY
})
return tr.HitPos - profile.lastEscapeDir * 32
end
function ENT:CheckAcousticCues(head, now)
local bestEnt, bestScore
local maxHear = S("sight") * self.Sharp.hear
for _, ent in ipairs(ents.FindInSphere(head, maxHear)) do
if ent ~= self and self:Edible(ent) then
local d = head:Distance(ent:GetPos())
local cueScore = 0
if ent.EvilWormShot and now - ent.EvilWormShot < HEARD then
cueScore = cueScore + 100
end
if ent.EvilWormStepAt and now - ent.EvilWormStepAt < 2.0 then
cueScore = cueScore + 45 * (ent.EvilWormStepVol or 0.5)
end
if ent.EvilWormNoiseAt and now - ent.EvilWormNoiseAt < 2.5 then
cueScore = cueScore + (ent.EvilWormNoiseLevel or 65) * 0.6
end
if cueScore > 0 then
local weighted = cueScore / math.max(d, 64)
if not bestScore or weighted > bestScore then
bestEnt, bestScore = ent, weighted
end
end
end
end
return bestEnt
end
function ENT:CanSqueezeThroughGap(from, to)
local tr = util.TraceHull({
start = from + Vector(0, 0, 12),
endpos = to + Vector(0, 0, 12),
mins = Vector(-8, -8, -8),
maxs = Vector(8, 8, 8),
mask = MASK_SOLID,
filter = self.Chain.filter
})
return not tr.Hit
end
function ENT:GetAdaptiveSpeedMultiplier()
local mult = self.Sharp and self.Sharp.speed or 1
if self:Raging() then
mult = mult * 1.45
end
if self.Sneaking then
mult = mult * 0.62
end
local hpRatio = math.Clamp(self.HP / math.max(self.MaxHP or 1, 1), 0.1, 1.5)
if hpRatio < 0.35 then
mult = mult * 1.18
end
return mult
end
function ENT:ShareMemoryWithOffspring(child)
if not IsValid(child) or not child.ApplyMemorySnapshot then return end
local snap = self:GetMemorySnapshot()
snap.eaten = math.floor((snap.eaten or 0) * 0.5)
snap.climbed = math.floor((snap.climbed or 0) * 0.5)
snap.outran = math.floor((snap.outran or 0) * 0.5)
snap.slipped = math.floor((snap.slipped or 0) * 0.5)
child:ApplyMemorySnapshot(snap)
end
function ENT:InspectSurroundings()
local head = self.Chain.x[1]
local info = {
inWater = self:WaterLevel() > 0,
surface = EvilWorm.Chain.Surface(self.Chain),
segmentCount = #self.Chain.x,
girth = self.Chain.girth,
hasPrey = IsValid(self.Prey),
preyVisible = self.Visible == true,
}
local trUp = util.TraceLine({
start = head,
endpos = head + Vector(0, 0, 256),
mask = MASK_SOLID_BRUSHONLY
})
info.ceilingHeight = trUp.Hit and (trUp.HitPos.z - head.z) or 256
return info
end
function ENT:ResetChaseState()
self.Chase = nil
self.Path = nil
self.Scent = nil
self.TrailOff = 0
self.StuckLevel = 0
self.Backed = 0
self.BackUntil = nil
end
function ENT:IsCornered()
local head = self.Chain.x[1]
local blocked = 0
for i = 0, 7 do
local dir = Angle(0, i * 45, 0):Forward()
local tr = util.TraceLine({
start = head + Vector(0, 0, 12),
endpos = head + Vector(0, 0, 12) + dir * 72,
mask = MASK_SOLID_BRUSHONLY
})
if tr.Hit then
blocked = blocked + 1
end
end
return blocked >= 6
end
function ENT:EmergencyEscapePulse()
if not self:IsCornered() then return false end
local c = self.Chain
EvilWorm.Chain.Squeeze(c, SQUEEZE * 1.5)
EvilWorm.Chain.Ghost(c, SLIP * 1.25)
c.climb = 1
self:Obstacles()
return true
end
function ENT:ValidatePreyList()
if not self.Shun then return end
local now = CurTime()
for ent, untilTime in pairs(self.Shun) do
if not IsValid(ent) or now >= untilTime then
self.Shun[ent] = nil
end
end
end
function ENT:GetDominantBehavior()
local m = self.Mind
if not m then return "hunter" end
if m.climbed > m.outran and m.climbed > m.slipped then
return "climber"
elseif m.outran > m.climbed and m.outran > m.slipped then
return "sprinter"
elseif m.slipped > 0 then
return "constrictor"
end
return "stalker"
end
function ENT:GetDebugMetrics()
return {
behavior = self:GetDominantBehavior(),
speedMult = self:GetAdaptiveSpeedMultiplier(),
cornered = self:IsCornered(),
noticedRange = self:NoticedRange(),
keepRange = self:KeepRange(),
}
end
function ENT:SyncEggInheritance(egg)
if not IsValid(egg) then return end
egg.ParentMindSnapshot = self:GetMemorySnapshot()
end
hook.Add("OnEntityCreated", "EvilWormInheritFromEgg", function(ent)
timer.Simple(0, function()
if not IsValid(ent) or ent:GetClass() ~= "evil_worm" then return end
if IsValid(ent.Mother) and ent.Mother.ShareMemoryWithOffspring then
ent.Mother:ShareMemoryWithOffspring(ent)
end
end)
end)

include("sv_growth.lua")
include("sv_smash.lua")
