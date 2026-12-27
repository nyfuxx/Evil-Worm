AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

local EGG_HEALTH = 12
local EGG_THICK = EvilWorm.EGG_THICK or 64
local EGG_HALF = EvilWorm.EGG_HALF
local HULL_RINGS, HULL_SIDES = 5, 10
local EGG_MASS = 25
local GLUE_DOT = 0.7
local BREAK_SPEED = 450
local HURT_SPEED = 220
local HATCH_RETRY = 2
local HATCH_FORCE = 5
local DROP_PUSH = 40

local SKULL = "models/Gibs/HGIBS.mdl"
local RIB = "models/Gibs/HGIBS_rib.mdl"
local SPINE = "models/Gibs/HGIBS_spine.mdl"
local ALWAYS = { SKULL, RIB, SPINE }
local BONES = { RIB, RIB, SPINE, "models/Gibs/HGIBS_scapula.mdl" }
local BONE_MIN, BONE_MAX = 1, 2
local BONE_LIFE = 120

local FEED = 30
local SWALLOW = 0.3
local SWALLOW_SCALE = 0.2
local FEEDS = {
	["models/gibs/hgibs.mdl"] = true,
	["models/gibs/hgibs_rib.mdl"] = true,
	["models/gibs/hgibs_scapula.mdl"] = true,
	["models/gibs/hgibs_spine.mdl"] = true,
}

local function Hull()
	local pts = { Vector(0, 0, EGG_HALF.z), Vector(0, 0, -EGG_HALF.z) }
	for i = 1, HULL_RINGS do
		local lat = math.pi * (i / (HULL_RINGS + 1) - 0.5)
		local c, s = math.cos(lat), math.sin(lat)
		for k = 0, HULL_SIDES - 1 do
			local a = k / HULL_SIDES * math.pi * 2
			pts[#pts + 1] = Vector(EGG_HALF.x * c * math.cos(a), EGG_HALF.y * c * math.sin(a), EGG_HALF.z * s)
		end
	end
	return pts
end

function ENT:Initialize()
	self:SetModel(EvilWorm.EGG_MODEL)
	self:SetModelScale(EvilWorm.EGG_SCALE, 0)
	self:PhysicsInitConvex(Hull())
	self:EnableCustomCollisions(true)
	self:SetCollisionBounds(-EGG_HALF, EGG_HALF)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetHealth(EGG_HEALTH)
	self:SetMaxHealth(EGG_HEALTH)
	self:SetSaveValue("m_takedamage", 2)

	local normal = self.SpawnNormal or Vector(0, 0, 1)
	if normal:LengthSqr() < 1e-4 then normal = Vector(0, 0, 1) end
	normal = normal:GetNormalized()
	self.LaidNormal = normal

	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(EGG_MASS)
		phys:SetMaterial("flesh")
		if normal.z < GLUE_DOT then
			self.Glued = true
			phys:EnableMotion(false)
			self:SetTrigger(true)
		else
			phys:Wake()
		end
	end

	local time = 20
	self.HatchAt = CurTime() + time
	self.HatchTries = 0
	self:SetNW2Float("EggHatchIn", time)
end

function ENT:SpawnFunction(ply, tr, class)
	if not tr.Hit then return end
	local normal = tr.HitNormal
	local fwd = ply:GetAimVector()
	fwd = fwd - normal * fwd:Dot(normal)
	if fwd:LengthSqr() < 1e-4 then fwd = normal:Angle():Up() end
	fwd:Normalize()
	local ent = ents.Create(class)
	if not IsValid(ent) then return end
	ent:SetPos(tr.HitPos + normal * (EGG_HALF.z + 1))
	ent:SetAngles(fwd:AngleEx(normal))
	ent.SpawnNormal = normal
	ent.Master = ply
	ent:Spawn()
	ent:Activate()
	ent:SetCreator(ply)
	return ent
end

local function Swallow(egg, bone)
	local phys = bone:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	bone:SetNotSolid(true)
	local from, start = bone:GetPos(), CurTime()
	local id = "EvilWormEggSwallow" .. bone:EntIndex()
	timer.Create(id, 0, 0, function()
		if not IsValid(bone) then timer.Remove(id) return end
		local t = IsValid(egg) and math.min(1, (CurTime() - start) / SWALLOW) or 1
		if IsValid(egg) then
			bone:SetPos(LerpVector(t, from, egg:WorldSpaceCenter()))
			bone:SetModelScale(Lerp(t, 1, SWALLOW_SCALE), 0)
		end
		if t >= 1 then
			timer.Remove(id)
			bone:Remove()
		end
	end)
end

function ENT:Feed(bone)
	if not IsValid(bone) or bone.EvilEggFed then return end
	if not FEEDS[string.lower(bone:GetModel() or "")] then return end
	bone.EvilEggFed = true
	self.HatchAt = (self.HatchAt or CurTime()) - FEED
	self:SetNW2Float("EggHatchIn", math.max(0, self.HatchAt - CurTime()))
	self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 65, math.Rand(90, 110))
	timer.Simple(0, function()
		if IsValid(bone) then Swallow(self, bone) end
	end)
end

function ENT:Unglue()
	if not self.Glued then return end
	self.Glued = false
	self:SetTrigger(false)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:EnableMotion(true)
		phys:Wake()
		phys:SetVelocity(self.LaidNormal * DROP_PUSH)
	end
end

function ENT:StartTouch(ent)
	if self.Glued or not IsValid(ent) or ent:GetClass() == "evil_worm" then return end
	timer.Simple(0, function() if IsValid(self) then self:Unglue() end end)
end

function ENT:Think()
	if not self.Broken and not self.Hatched and self.HatchAt and CurTime() >= self.HatchAt then
		self:Hatch()
	end
	self:NextThink(CurTime() + 0.25)
	return true
end

function ENT:OnTakeDamage(dmg)
	if self.Broken or self.Hatched then return end
	self:Unglue()
	self:TakePhysicsDamage(dmg)
	self:SetHealth(self:Health() - dmg:GetDamage())
	self.Killer = dmg:GetAttacker()
	if self:Health() <= 0 then self:Break() end
	return dmg
end

function ENT:PhysicsCollide(data)
	if self.Broken or self.Hatched then return end
	self:Feed(data.HitEntity)
	if self.Glued and IsValid(data.HitEntity) and data.HitEntity:GetClass() ~= "evil_worm" then
		timer.Simple(0, function() if IsValid(self) then self:Unglue() end end)
	end
	local speed = data.Speed
	if speed >= BREAK_SPEED then
		timer.Simple(0, function() if IsValid(self) then self:Break() end end)
	elseif speed >= HURT_SPEED then
		self:SetHealth(self:Health() - (speed - HURT_SPEED) / (BREAK_SPEED - HURT_SPEED) * EGG_HEALTH)
		if self:Health() <= 0 then
			timer.Simple(0, function() if IsValid(self) then self:Break() end end)
			return
		end
		self:EmitSound("physics/flesh/flesh_impact_bullet" .. math.random(1, 5) .. ".wav", 60, math.Rand(110, 130))
	end
end

function ENT:GravGunPickupAllowed() self:Unglue() return true end
function ENT:GravGunPunt() self:Unglue() return true end

local function Bone(model, pos, vel)
	local bone = ents.Create("prop_physics")
	if not IsValid(bone) then return end
	bone:SetModel(model)
	bone:SetPos(pos)
	bone:SetAngles(AngleRand())
	bone:Spawn()
	bone:Activate()
	local phys = bone:GetPhysicsObject()
	if IsValid(phys) then
		phys:Wake()
		phys:SetVelocity(vel)
		phys:AddAngleVelocity(VectorRand() * 300)
	end
	SafeRemoveEntityDelayed(bone, BONE_LIFE)
end

function ENT:Stillborn(pos, up)
	local dead = ents.Create("evil_worm")
	if not IsValid(dead) then return end
	local floor = util.TraceLine({ start = pos + Vector(0, 0, 20), endpos = pos - Vector(0, 0, 200), mask = MASK_SOLID_BRUSHONLY })
	local center = (floor.Hit and floor.HitPos or pos) + Vector(0, 0, 4)
	dead:SetPos(center)
	dead:SetAngles(Angle(0, math.Rand(0, 360), 0))
	dead:Spawn()
	dead:Activate()

	if dead.Die then dead:Die() end
	dead.NoGrab = true
	dead:SetNotSolid(true)
	dead:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	if dead.Hitbox then dead.Hitbox:Clear() end

	if dead.Chain then
		EvilWorm.Chain.Fit(dead.Chain, 12)
		EvilWorm.Chain.Swell(dead.Chain, 0.52)
		local n = #dead.Chain.x
		local baseAng = math.Rand(0, math.pi * 2)
		local segLen = 12
		local ang = baseAng
		local rad = 22
		local spiral = {}
		for i = 1, n do
			local p = center + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 0)
			spiral[i] = p
			dead.Chain.x[i] = Vector(p)
			dead.Chain.old[i] = Vector(p)
			ang = ang + (segLen / math.max(rad, 6))
			rad = math.max(5, rad - 1.45)
		end
		dead.Think = function(self)
			local now = CurTime()
			if now >= (self.Dead or 0) then self:Remove() return end
			for i = 1, #self.Chain.x do
				local p = spiral[math.min(i, #spiral)]
				self.Chain.x[i] = Vector(p)
				self.Chain.old[i] = Vector(p)
			end
			if now >= self.NextSend then
				self.NextSend = now + 0.05
				self:Send(now)
			end
			self:NextThink(now)
			return true
		end
	end
end

function ENT:Break()
	if self.Broken or self.Hatched then return end
	self.Broken = true
	if IsValid(self.Layer) and self.Layer.Enrage and IsValid(self.Killer) then self.Layer:Enrage(self.Killer) end
	local pos = self:WorldSpaceCenter()
	local up = self.Glued and self.LaidNormal or Vector(0, 0, 1)
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(up)
	fx:SetColor(BLOOD_COLOR_RED)
	util.Effect("BloodImpact", fx)
	self:EmitSound("physics/flesh/flesh_bloody_break.wav", 75, math.Rand(90, 110))

	self:SetNotSolid(true)
	self:SetNoDraw(true)

	local models = { unpack(ALWAYS) }
	for _ = 1, math.random(BONE_MIN, BONE_MAX) do models[#models + 1] = BONES[math.random(#BONES)] end
	for _, model in ipairs(models) do
		local out = (VectorRand() + up):GetNormalized()
		Bone(model, pos + out * EGG_THICK * 0.3, out * math.Rand(80, 180))
	end
	self:Stillborn(pos, up)
	SafeRemoveEntity(self)
end

function ENT:Hatch()
	if self.Broken or self.Hatched then return end
	if EvilWorm.AtCap and EvilWorm.AtCap() then
		self.HatchAt = CurTime() + HATCH_RETRY
		return
	end
	local normal = self.Glued and self.LaidNormal or Vector(0, 0, 1)
	local at = self:GetPos() + normal * (EGG_THICK * 0.5 + 12)
	local room = util.TraceHull({
		start = at, endpos = at,
		mins = Vector(-12, -12, -12), maxs = Vector(12, 12, 12),
		mask = MASK_SOLID_BRUSHONLY,
	})
	if room.StartSolid then
		self.HatchTries = self.HatchTries + 1
		if self.HatchTries < HATCH_FORCE then
			self.HatchAt = CurTime() + HATCH_RETRY
			return
		end
		at = self:WorldSpaceCenter()
	end
	local worm = ents.Create("evil_worm")
	if not IsValid(worm) then
		self.HatchAt = CurTime() + HATCH_RETRY
		return
	end
	self.Hatched = true
	self:SetNotSolid(true)
	worm:SetPos(at)
	worm:SetAngles(Angle(0, math.Rand(0, 360), 0))
	worm:Spawn()
	worm:Activate()
	worm.Mother = self.Layer
	worm.BaseSegments, worm.BaseGirth = 10, 0.45
	if worm.Chain then
		EvilWorm.Chain.Fit(worm.Chain, 10)
		EvilWorm.Chain.Swell(worm.Chain, 0.45)
	end
	local maker = self:GetCreator()
	if IsValid(maker) then
		worm:SetCreator(maker)
		maker:AddCleanup("npcs", worm)
	end
	self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 70, 85)
	SafeRemoveEntity(self)
end

hook.Add("PhysgunPickup", "EvilWormEggUnglue", function(_, ent)
	if IsValid(ent) and ent:GetClass() == "evil_worm_egg" then ent:Unglue() end
end)
