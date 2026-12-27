AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")
util.AddNetworkString("EvilWormBody")

local S = function(n) return EvilWorm.Setting(n) end
include("sv_eggs.lua")
local CORPSE_TIME = 15
local MAX_MEALS = 7

function ENT:SpawnFunction(ply, tr, class)
	if not tr.Hit then return end
	local e = ents.Create(class)
	e:SetPos(tr.HitPos + tr.HitNormal * (S("radius") + 4))
	e:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
	e:SetCreator(ply)
	e:Spawn()
	return e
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
		local tr = util.TraceHull({ start = joints[i], endpos = joints[i] + back * length,
			mins = Vector(-hull, -hull, -hull), maxs = Vector(hull, hull, hull), mask = MASK_SOLID, filter = filter })
		joints[i + 1] = tr.HitPos
	end

	self.Chain = EvilWorm.Chain.New(joints, filter)
	self.Chain.walls, self.Chain.ceilings = 1, 0
	self.Yaw = self:GetAngles().y
	self.HP = S("health")
	self.Last = CurTime()
	self.NextLook, self.NextSend, self.NextBite, self.NextStuck = 0, 0, 0, CurTime() + 2
	self.NextPath, self.NextBurst, self.NextDodge, self.FleeUntil, self.ArchUntil = 0, 0, 0, 0, 0
	self.StuckPos = Vector(joints[1])
	self.Mouth, self.Pain, self.Eaten, self.Burst = 0, 0, 0, 1
	self.Meals = {}
	self.BaseSegments = math.Round(S("segments"))
	self.Shun = setmetatable({}, { __mode = "k" })
	self.Stomach = Evil.Stomach(self)
	self.Hitbox = Evil.Hitbox(self)
	self.Dirty = true
	Evil.Presence(self, { reach = 500, dread = 4, near = self.Nearest })
end

function ENT:Nearest(pos)
	local best, dist
	for _, p in ipairs(self.Chain.x) do
		local d = p:DistToSqr(pos)
		if not dist or d < dist then best, dist = p, d end
	end
	return best
end

function ENT:Edible(e)
	if not IsValid(e) or e == self or (self.Shun[e] or 0) > CurTime() then return false end
	if e:GetClass() == "evil_snake" then return e.Chain ~= nil and EvilSnake ~= nil and not IsValid(e.EvilWormHolder) end
	if e:IsPlayer() then
		return S("eat_players") == 1 and e:Alive() and not e:HasGodMode() and not e:IsFlagSet(FL_NOTARGET)
			and not GetConVar("ai_ignoreplayers"):GetBool() and Evil.Claimable(e, self)
	end
	return S("eat_npcs") == 1 and e:IsNPC() and e:Health() > 0 and Evil.Claimable(e, self)
end

function ENT:FindDarkSpot(from)
	local best, bestScore
	for i = 1, 24 do
		local ang = math.rad(i * 15)
		local dir = Vector(math.cos(ang), math.sin(ang), 0)
		local tr = util.TraceLine({ start = from + Vector(0, 0, 24), endpos = from + dir * 1600 + Vector(0, 0, 24), mask = MASK_SOLID_BRUSHONLY })
		local spot = tr.HitPos - dir * 50
		local roof = util.TraceLine({ start = spot, endpos = spot + Vector(0, 0, 320), mask = MASK_SOLID_BRUSHONLY })
		if roof.Hit then
			local walls = 0
			for j = 0, 3 do
				local wdir = Vector(math.cos(j * math.pi * 0.5), math.sin(j * math.pi * 0.5), 0)
				if util.TraceLine({ start = spot, endpos = spot + wdir * 220, mask = MASK_SOLID_BRUSHONLY }).Hit then
					walls = walls + 1
				end
			end
			local sky = util.TraceLine({ start = spot, endpos = spot + Vector(0, 0, 4000), mask = MASK_SOLID_BRUSHONLY })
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
		local tr = util.TraceLine({ start = from + Vector(0, 0, 24), endpos = from - self:Forward() * 900 + Vector(0, 0, 24), mask = MASK_SOLID_BRUSHONLY })
		best = tr.HitPos + tr.HitNormal * 50
	end
	local floor = util.TraceLine({ start = best + Vector(0, 0, 30), endpos = best - Vector(0, 0, 400), mask = MASK_SOLID_BRUSHONLY })
	return (floor.Hit and floor.HitPos or best) + Vector(0, 0, 28)
end

function ENT:Look()
	local Feel = EvilWorm.Feel
	local head = self.Chain.x[1]
	local sight = S("sight")
	local best, score, visible
	for _, e in ipairs(ents.FindInSphere(head, sight)) do
		if self:Edible(e) then
			local d = head:Distance(e:GetPos())
			local sees = Feel.Sees(head, e, self)
			local noise = Feel.noise[e]
			local heard = noise and CurTime() - noise.at < 3 and d < noise.strength
			local smelt = d < (e:Health() < 60 and 1200 or 300)
			local rival = e:GetClass() == "evil_snake"
			if sees or heard or smelt or rival or Feel.Known(e) then
				local value = d + (sees and 0 or 600) - (rival and 100000 or 0) - (e == self.Prey and 250 or 0) - math.max(0, 100 - e:Health()) * 3
				if not score or value < score then best, score, visible = e, value, sees end
			end
		end
	end
	if best and best ~= self.Prey then
		self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 75, 60)
		self.SniffUntil = CurTime() + 0.8
		self.Path = nil
	end
	local foe = self.RageTarget
	if self:Raging() and self:Edible(foe) then best, visible = foe, Feel.Sees(head, foe, self) end
	self.Prey, self.Visible = best, visible
	if best and visible then
		Feel.Tell(best, best:GetPos())
		local mind = Feel.Mind(best)
		if mind and best:GetVelocity():Length2DSqr() < 400 and Feel.AimDot(best, head) < 0.2 then
			Feel.Remember(best, "hide", best:GetPos())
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

function ENT:Goal(now)
	local Feel = EvilWorm.Feel
	local c = self.Chain
	local head = c.x[1]
	local prey = self.Prey
	local learn = 0
	if prey:IsPlayer() then learn = Feel.Learn(prey, 0) end

	if not self.Visible then
		local goal = Feel.Trail(prey, head, self) or Feel.Known(prey) or self.LastSeen or prey:GetPos()
		if head:DistToSqr(goal) < 8100 then
			local a = CurTime() * 1.4
			goal = goal + Vector(math.cos(a), math.sin(a), 0) * 160
		end
		return goal, 0.8, learn
	end
	self.LastSeen = prey:GetPos()

	local aim = prey:WorldSpaceCenter()
	local speed = 1
	local dist = head:Distance(aim)

	if Feel.Airborne(prey) and learn > 0.2 then
		aim = LerpVector(learn, aim, Feel.Landing(prey) + Vector(0, 0, 30))
		speed = 1.25
	elseif learn > 0.2 then
		aim = aim + prey:GetVelocity() * math.Clamp(dist / 700, 0, 0.8) * learn
	end

	if learn > 0.4 and dist > 260 and Feel.AimDot(prey, head) < 0.2 then
		speed = 0.55
		self.Sneaking = true
		local behind = prey:GetPos() - prey:GetForward() * 120
		aim = behind + Vector(0, 0, 10)
	elseif learn > 0.5 and dist > 200 and Feel.Near(prey, "hurt", prey:GetPos(), 250) and Feel.AimDot(prey, head) > 0.7 then
		local side = (aim - head):GetNormalized():Cross(Vector(0, 0, 1))
		aim = aim + side * (220 * (self:EntIndex() % 2 == 0 and 1 or -1))
	end

	if learn > 0.7 and dist > 150 and dist < 320 and Feel.AimDot(prey, head) > 0.5 and CurTime() % 6 < 2 then
		local out = head - aim
		out = Vector(out.x, out.y, 0):GetNormalized()
		aim = aim + out * 190 + out:Cross(Vector(0, 0, 1)) * 140
		speed = 1.2
	end

	if learn > 0.6 and dist > 1000 then
		local spot = Feel.Near(prey, "hide", prey:GetPos(), 400) or Feel.Near(prey, "escape", prey:GetPos(), 400)
		if spot then aim = spot end
	end
	return aim, speed, learn
end

function ENT:DriveTo(goal, speed)
	speed = math.min(speed, 750)
	local c = self.Chain
	if EvilWorm.Chain.Surface(c) ~= "wall" and goal.z > c.x[1].z + 24 then
		goal = Vector(goal.x, goal.y, c.x[1].z + 24)
	end
	local to = goal - c.x[1]
	if to.z > 16 then c.climb = 1 elseif to.z < -16 then c.climb = -1 end
	EvilWorm.Chain.Drive(c, math.deg(math.atan2(to.y, to.x)), speed, goal)
end

function ENT:Travel(goal, speed, now)
	local Nav = EvilWorm.Nav
	local head = self.Chain.x[1]
	local direct = not util.TraceLine({ start = head, endpos = goal, mask = MASK_SOLID_BRUSHONLY }).Hit
	if direct or self.Chain.fly then
		self.Path = nil
		return self:DriveTo(goal, speed)
	end
	if now >= self.NextPath then
		self.NextPath = now + 1.5
		Nav.Request(self, goal)
	end
	local path = self.Path
	while path and path[1] and head:DistToSqr(path[1]) < 1600 do table.remove(path, 1) end
	self:DriveTo(path and path[1] or goal, speed)
end

function ENT:Obstacles()
	local head = self.Chain.x[1]
	local tr = util.TraceLine({ start = head, endpos = head + self:Forward() * 70, filter = self, mask = MASK_SOLID })
	local e = tr.Entity
	if not IsValid(e) or e.EvilHitboxOwner or e:IsPlayer() or e:IsNPC() then return end
	local class = e:GetClass()
	if class == "prop_door_rotating" or class == "func_door" or class == "func_door_rotating" then
		e:Fire("Open")
	elseif class == "prop_physics" then
		local phys = e:GetPhysicsObject()
		if IsValid(phys) then
			phys:Wake()
			phys:ApplyForceCenter((self:Forward() * 350 + Vector(0, 0, 80)) * math.min(phys:GetMass(), 250))
		end
	end
end

function ENT:Steer(now)
	local Feel = EvilWorm.Feel
	local c = self.Chain
	local head = c.x[1]
	local base = S("speed") * self:Haste()
	local prey = self.Prey
	c.fly = false
	self.Sneaking = false

	if now >= self.NextStuck then
		if head:Distance(self.StuckPos) < 20 and IsValid(prey) then
			local goal = EvilWorm.Nav.Probes(head, prey:GetPos())
			self.Path = goal and { goal } or nil
c.climb = -c.climb
end
self.StuckPos:Set(head)
self.NextStuck = now + 2.5
self:Obstacles()
end
if self:Raging() then self.FleeUntil = 0 end
if now < self.FleeUntil and self.HideSpot then
return self:Travel(self.HideSpot, base * 1.7, now)
end
if not self:Edible(prey) then
if self:EggSeek(now, c, head) then return end
if now % 24 < 7 then
self.Resting = true
EvilWorm.Chain.Drive(c, c.tick * 0.9 % 360, base * 0.12)
else
self.Resting = false
if math.random() < 0.01 then self.Yaw = self.Yaw + math.Rand(-90, 90) end
EvilWorm.Chain.Drive(c, self.Yaw, base * 0.4)
end
return
end
self.Resting = false
if now >= self.NextBurst then
self.BurstGoal = math.Rand(0.95, 1.25)
self.NextBurst = now + math.Rand(0.8, 1.8)
end
self.Burst = math.Approach(self.Burst, self.BurstGoal or 1, FrameTime() * 1.6)
local goal, factor, learn = self:Goal(now)
c.fly = false
local speed = base * factor * self.Burst * (0.95 + 0.14 * math.sin(c.wave))
if not self:Raging() and learn > 0.3 and self.Visible and Feel.Armed(prey) and Feel.AimDot(prey, head) > 0.94 then
if now >= self.NextDodge then
self.NextDodge = now + 0.35
self.DodgeSide = -(self.DodgeSide or 1)
end
local side = (goal - head):GetNormalized():Cross(Vector(0, 0, 1))
goal = head + (goal - head):GetNormalized() * 120 + side * (110 * self.DodgeSide)
speed = base * 1.5
end
self:Travel(goal, self:Raging() and speed * 1.7 or speed, now)
end
function ENT:Bite(now)
local prey = self.Prey
if self.Held or now < self.NextBite or not self:Edible(prey) then return end
local head = self.Chain.x[1]
local tail = self.Chain.x[#self.Chain.x]
local reach = S("radius") * self.Chain.girth + 35
local target = prey:GetClass() == "evil_snake" and prey.Chain.x[math.min(3, #prey.Chain.x)] or prey:NearestPoint(head)
local dist = math.min(head:Distance(target), tail:Distance(target))
self.Mouth = dist < reach * 4 and 1 or 0
if dist > reach then
if dist < reach * 3 and self.ArchUntil < now - 2 then self.ArchUntil = now + 0.45 end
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
self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 85, 65)
if not IsValid(prey) or prey:Health() <= 0 then return end
if not Evil.Grip(prey, self, { bone = "ValveBiped.Bip01_Pelvis", speed = 1300 }) then return end
self:Begin(prey, now, prey:GetPos())
if prey:IsPlayer() then
local learn = EvilWorm.Feel.Learn(prey, 0)
Evil.Mash(prey, self, {
key = IN_JUMP, gain = S("escape_gain") * (1 - 0.6 * learn), decay = 0.2,
done = function(ply)
if not IsValid(self) then return end
EvilWorm.Feel.Remember(ply, "escape", ply:GetPos())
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
self.Held, self.HeldAt, self.Pain, self.NextSqueeze = ent, now, 0, now + 1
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
self.Held, self.Centre, self.DragGoal, self.DragUntil, self.Mouth = nil, nil, nil, nil, 0
if not IsValid(ent) then return end
self.Shun[ent] = CurTime() + 4
if ent:GetClass() == "evil_snake" then
ent.EvilWormHolder = nil
if EvilSnake and ent.Chain then EvilSnake.Chain.Unpin(ent.Chain) end
return
end
if ent:IsPlayer() then Evil.StopMash(ent) end
Evil.LetGo(ent, 1.5)
end
function ENT:Hold(now)
local ent = self.Held
if not ent then return end
local snake = IsValid(ent) and ent:GetClass() == "evil_snake"
if not IsValid(ent) or (snake and not ent.Chain) or (not snake and (ent:Health() <= 0 or Evil.Owner(ent) ~= self)) then
if IsValid(ent) and ent:IsPlayer() then Evil.StopMash(ent) end
self.Held, self.Centre, self.DragGoal, self.DragUntil, self.Mouth = nil, nil, nil, nil, 0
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
local floor = util.TraceLine({ start = tail + Vector(0, 0, 30), endpos = tail - Vector(0, 0, 400), mask = MASK_SOLID_BRUSHONLY })
self.Centre = (floor.Hit and floor.HitPos or tail) + Vector(0, 0, 28)
self.HeldAt = now
self.NextSqueeze = now + 0.6
self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 80, 60)
end
return
end
self.Mouth = 1
if snake then
EvilSnake.Chain.Pin(ent.Chain, math.min(3, #ent.Chain.x), self.Centre - Vector(0, 0, 10))
end
if now < self.NextSqueeze then return end
self.NextSqueeze = now + 1
local amount = S("hold_damage") * (1 + math.min(now - self.HeldAt, 8) * 0.15)
self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 70, 55)
if snake then
if not (ent.Immortal or ent.EvilImmortal) then self:Hurt(ent, amount, DMG_DROWN) end
if now - self.HeldAt > 9 then self:Release() end
return
end
if ent:Health() <= amount then return self:Swallow(ent) end
self:Hurt(ent, amount, DMG_DROWN)
end
function ENT:Swallow(ent)
local record = self.Stomach:Eat(ent, { size = 1 })
self.Held, self.Centre, self.DragGoal, self.DragUntil, self.Mouth = nil, nil, nil, nil, 0
if ent:IsPlayer() then Evil.StopMash(ent) end
Evil.Up(ent)
if ent:IsPlayer() then
self:Hurt(ent, ent:Health() + ent:Armor() * 5 + 1000, DMG_DROWN)
local rag = ent:GetRagdollEntity()
if IsValid(rag) then rag:Remove() end
else
hook.Run("OnNPCKilled", ent, self, self)
ent:Remove()
end
self.Eaten = self.Eaten + 1
self.HP = math.min(S("health"), self.HP + 150)
self.Meals[#self.Meals + 1] = { at = CurTime(), record = record }
self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 90, 70)
Evil.Frighten(self.Chain.x[1], 600, 8, true)
local want = math.min(self.BaseSegments + self.Eaten * S("growth"), math.max(S("max_segments"), self.BaseSegments))
EvilWorm.Chain.Fit(self.Chain, want)
EvilWorm.Chain.Swell(self.Chain, math.min((self.BaseGirth or 1) + self.Eaten * 0.05, 1.6))
self.Dirty = true
end
function ENT:Place(i, target, weight)
local c = self.Chain
local from = c.x[i]
local goal = LerpVector(weight, from, target)
local tr = util.TraceLine({ start = from, endpos = goal, mask = MASK_SOLID_BRUSHONLY })
if tr.Hit then goal = tr.HitPos + tr.HitNormal * (c.hull[i] or 4) end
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
if tr.Hit then return pos.z - tr.HitPos.z, tr.HitPos.z end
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
if not self:Height(c.x[1], 90) then EvilWorm.Chain.Limp(c, 0.3) end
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
if head:DistToSqr(prey:WorldSpaceCenter()) < 67600 then return prey:WorldSpaceCenter() end
return
end
if IsValid(prey) then return end
if GetConVar("ai_ignoreplayers"):GetBool() then return end
for _, ply in ipairs(player.GetAll()) do
if ply:Alive() and head:DistToSqr(ply:EyePos()) < 122500 then return ply:EyePos() end
end
end
function ENT:Rescue(now)
local c = self.Chain
if util.IsInWorld(c.x[1]) then
if now >= (self.NextSafe or 0) then
self.NextSafe = now + 1
self.Safe = {}
for i = 1, #c.x do self.Safe[i] = Vector(c.x[i]) end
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
self.Grabber, self.GrabJoint = ply, joint
self.GrabOff = self.Chain.x[joint] - self:GetPos()
local phys = self:GetPhysicsObject()
if IsValid(phys) then
phys:EnableMotion(true)
phys:Wake()
end
self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 80, 90)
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
if now - meal.at >= S("digest_time") then
self.Stomach:Settle(meal.record)
if not self.EggReady then self.EggReady, self.EggSince = true, now end
self.Stomach:Changed()
table.remove(self.Meals, i)
self.Dirty = true
end
end
end
function ENT:EvilStomachSummary()
return { health = math.ceil(self.HP), eaten = self.Eaten, segments = #self.Chain.x - 1 }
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
for i = 1, #x do net.WriteVector(x[i]) end
net.WriteFloat(self.Chain.girth)
net.WriteFloat(EvilWorm.Chain.Link(self.Chain))
net.WriteBool(self.Mouth > 0)
net.WriteBool(self.Dead ~= nil)
local count = math.min(#self.Meals, MAX_MEALS)
net.WriteUInt(count, 3)
for i = #self.Meals - count + 1, #self.Meals do
net.WriteFloat((now - self.Meals[i].at) / S("digest_time"))
end
net.WriteFloat(self:LayProgress(now))
net.WriteBool(self:Raging())
net.Broadcast()
end
function ENT:Learn(dt)
for _, p in ipairs(player.GetAll()) do
if p:Alive() and p:GetPos():DistToSqr(self.Chain.x[1]) < 2250000 then
EvilWorm.Feel.Learn(p, dt / 45)
end
end
end
function ENT:Think()
local now = CurTime()
local c = self.Chain
local dt = math.min(now - self.Last, 0.05)
self.Last = now
if self.Grabber and not IsValid(self.Grabber) then self:Drop() end
local held = IsValid(self.Grabber)
if self.Dead then
if held or self.Frozen then self.Dead = math.max(self.Dead, now + 8) end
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
self.Prey, self.Visible, self.Path, self.SniffUntil, self.Mouth = nil, false, nil, nil, 0
EvilWorm.Chain.Drive(c, self.Yaw, 0)
elseif held then
EvilWorm.Chain.Limp(c, 0.5)
else
self:Learn(dt)
if not self.Held and now >= self.NextLook then
self.NextLook = now + 0.4
self:Look()
end
if self.Held then
if not self.Centre and self.DragGoal then
self:Travel(self.DragGoal, S("speed") * 1.65, now)
else
EvilWorm.Chain.Drive(c, self.Yaw, 0)
end
elseif self.Laying then
EvilWorm.Chain.Drive(c, self.Yaw, 0)
self:LayUpdate(now)
else
self:LayFallback(now)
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
if stepped then self.Dirty = true end
self:Rescue(now)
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
if not held then self:SetPos(c.x[1]) end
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
function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end
function ENT:OnTakeDamage(dmg)
if self.Dead then return end
local amount = self.Hitbox:Fresh(dmg)
if amount <= 0 then return end
self.HP = self.HP - amount
self.Pain = self.Pain + amount
local fx = EffectData()
fx:SetOrigin(dmg:GetDamagePosition())
util.Effect("BloodImpact", fx)
local attacker = dmg:GetAttacker()
if IsValid(attacker) and attacker:IsPlayer() then
EvilWorm.Feel.Remember(attacker, "hurt", attacker:GetPos())
EvilWorm.Feel.Tell(attacker, attacker:GetPos())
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
if self.Held and self.Pain >= 120 then self:Release() end
if dmg:IsExplosionDamage() then EvilWorm.Chain.Limp(self.Chain, 1.5) end
if self.HP <= 0 then self:Die(dmg:GetAttacker()) end
end
function ENT:Flinch(dmg, amount)
local now = CurTime()
if now < (self.NextFlinch or 0) or dmg:IsDamageType(DMG_DROWN) then return end
self.NextFlinch = now + 0.15
local c, at = self.Chain, dmg:GetDamagePosition()
local hit, dist
for i, p in ipairs(c.x) do
local d = p:DistToSqr(at)
if not dist or d < dist then hit, dist = i, d end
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
self.RageTarget = IsValid(killer) and (killer:IsPlayer() or killer:IsNPC()) and killer or nil
self.Laying, self.EggGoal, self.NextLook, self.Path = nil, nil, 0, nil
self.Chain.awake, self.Chain.still = true, 0
self:EmitSound("npc/antlion_guard/angry1.wav", 100, 75)
end
function ENT:Die(killer)
if IsValid(self.Mother) and self.Mother ~= self and self.Eaten < 3 and IsValid(killer) then self.Mother:Enrage(killer) end
self.Laying = nil
self.Dead = CurTime() + CORPSE_TIME
self.DiedAt = CurTime()
self:Thaw()
self:Release()
self.Mouth = 0
Evil.Absent(self)
EvilWorm.Chain.Limp(self.Chain, CORPSE_TIME)
self:EmitSound("npc/antlion_grub/squashed.wav", 95, 50)
self.Dirty = true
end
function ENT:OnRemove()
self.Grabber = nil
self:Release()
if self.Hitbox then self.Hitbox:Clear() end
Evil.Absent(self)
end
