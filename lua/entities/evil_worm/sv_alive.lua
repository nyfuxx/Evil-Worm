local S = function(n) return EvilWorm.Setting(n) end

local HULL_RINGS = { 0, 40, 72 }

local function Alive(ent)
	if ent:IsPlayer() then return ent:Alive() end
	return ent:Health() > 0
end

local function Spot(ent, from, home)
	local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
	local mask = ent:IsPlayer() and MASK_PLAYERSOLID or MASK_NPCSOLID
	for _, r in ipairs(HULL_RINGS) do
		for s = 1, r == 0 and 1 or 8 do
			local a = s / 8 * math.pi * 2
			local at = from + Vector(math.cos(a) * r, math.sin(a) * r, 0)
			if not util.TraceLine({ start = from, endpos = at, mask = MASK_SOLID_BRUSHONLY }).Hit then
				local tr = util.TraceHull({ start = at + Vector(0, 0, 24), endpos = at - Vector(0, 0, 128),
					mins = mins, maxs = maxs, mask = mask, filter = ent })
				if not tr.StartSolid then return tr.HitPos end
			end
		end
	end
	return home
end

function ENT:SwallowsAlive()
	return S("swallow_alive") == 1
end

local function ClearedDirection(self, from)
	local forward = self:Forward()
	local yaw = math.deg(math.atan2(forward.y, forward.x))
	for _, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
		local dir = Angle(0, yaw + turn, 0):Forward()
		if not util.TraceLine({ start = from, endpos = from + dir * 110, mask = MASK_SOLID_BRUSHONLY }).Hit then return dir end
	end
	return Angle(0, yaw, 0):Forward()
end

local function Escape(self, ply, factor, done)
	local learn = EvilWorm.Feel.Learn(ply, 0)
	Evil.Mash(ply, self, {
		key = IN_JUMP, gain = S("escape_gain") * factor * (1 - 0.6 * learn), decay = 0.2,
		done = function(who)
			if not IsValid(self) then return end
			EvilWorm.Feel.Remember(who, "escape", who:GetPos())
			done(who)
		end,
	})
end

function ENT:StartChew(ent, now)
	Evil.Up(ent)
	if not IsValid(ent) or not Alive(ent) or not Evil.Claim(ent, self) then return self:Release() end
	local mouth = self.Centre - Vector(0, 0, 10)
	self.Chew = { at = now, mouth = mouth, out = ClearedDirection(self, mouth), nextBite = now + 0.4 }
	Evil.Freeze(ent, true)
	self:SetNW2Entity("EvilWormPrey", ent)
	self:SetNW2Vector("EvilWormOut", self.Chew.out)
	self:SetNW2Float("EvilWormChew", now)
	if ent:IsPlayer() then
		ent:SetNW2Float("EvilWormAte", 0)
		ent:SetNW2Entity("EvilWormChewing", self)
		Escape(self, ent, 1, function() self:Release() end)
	end
	self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 90, 50)
end

function ENT:ChewUpdate(ent, now)
	local chew = self.Chew
	ent:SetPos(chew.mouth + chew.out * 30)
	self.Dirty = true
	if now - chew.at >= EvilWorm.ChewTime() then return self:SwallowAlive(ent) end
	if now < chew.nextBite then return end
	chew.nextBite = now + 0.7
	ent:SetHealth(math.max(1, ent:Health() - math.ceil(S("hold_damage") * 0.5)))
	self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 80, math.random(65, 85))
	if ent:IsPlayer() then ent:ViewPunch(Angle(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-8, 8))) end
end

function ENT:ChewPose(now)
	local chew = self.Chew
	local c = self.Chain
	local n = #c.x
	local length = S("segment_length")
	local lunge = math.sin(now * 8.8)
	local head = chew.mouth - chew.out * (S("radius") * c.girth * 1.3 - lunge * 6)
	local side = chew.out:Cross(Vector(0, 0, 1))
	local neck = math.min(n, 7)
	for i = 1, neck do
		local back = i - 1
		local lift = math.sin(back / neck * math.pi) * 24
		local sway = side * (math.sin(now * 6 - back * 0.7) * math.min(back, 3) * 2.5)
		self:Place(i, head - chew.out * (back * length) + Vector(0, 0, lift) + sway, 0.3)
	end
end

function ENT:ClearChew(ent)
	self.Chew = nil
	self:SetNW2Float("EvilWormChew", 0)
	self:SetNW2Entity("EvilWormPrey", NULL)
end

function ENT:EndChew(ent)
	local chew = self.Chew
	if not chew then return end
	self:ClearChew(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then ent:SetNW2Entity("EvilWormChewing", NULL) end
	Evil.Unclaim(ent, self)
	Evil.Thaw(ent, not Alive(ent))
	if Alive(ent) then
		ent:SetPos(Spot(ent, chew.mouth + chew.out * 40, chew.mouth))
		if ent:IsPlayer() then ent:SetLocalVelocity(vector_origin) end
	end
end

function ENT:SwallowAlive(ent)
	self.Held, self.Centre, self.DragGoal, self.DragUntil, self.Mouth = nil, nil, nil, nil, 0
	self:ClearChew(ent)
	if ent:IsPlayer() then Evil.StopMash(ent) end
	Evil.Up(ent)
	if not IsValid(ent) or not Alive(ent) or not Evil.Claim(ent, self) then return end

	local now = CurTime()
	local meal = { at = now, record = self.Stomach:Eat(ent, { size = 1 }) }
	local prey = {
		ent = ent, meal = meal, home = ent:GetPos(),
		rate = ent:Health() / EvilWorm.DigestTime(), owed = 0,
		last = now, nextKick = now + 0.5,
	}

	ent.EvilWormInside = self
	Evil.Freeze(ent, true)
	if ent:IsPlayer() then
		ent:SetNW2Float("EvilWormAte", meal.at)
		ent:SetNW2Entity("EvilWormChewing", self)
		Escape(self, ent, 0.7, function() self:Regurgitate(prey) end)
	end

	self.Inside[#self.Inside + 1] = prey
	self.Meals[#self.Meals + 1] = meal
	self.Stomach:Changed()

	self.Eaten = self.Eaten + 1
	self.HP = math.min(S("health"), self.HP + 150)
	self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 90, 70)
	Evil.Frighten(self.Chain.x[1], 600, 8, true)
	self:Grow()
end

function ENT:Belly(prey, now)
	local x = self.Chain.x
	local progress = math.Clamp((now - prey.meal.at) / EvilWorm.DigestTime(), 0, 1)
	local joint = math.Clamp(math.Round(1 + (0.08 + progress * 0.6) * (#x - 1)), 1, #x)
	return x[joint], joint
end

function ENT:Forget(record)
	local victims = self.Stomach.victims
	for i = #victims, 1, -1 do
		if victims[i] == record then table.remove(victims, i) end
	end
	for i, v in ipairs(victims) do v.n = i end
	self.Stomach:Changed()
end

function ENT:Finish(prey)
	local ent = prey.ent
	self.Stomach:Settle(prey.meal.record)
	self.Stomach:Changed()
	if not IsValid(ent) then return end
	ent.EvilWormInside = nil
	Evil.Unclaim(ent, self)
	if ent:IsPlayer() then
		Evil.StopMash(ent)
		ent:SetNW2Entity("EvilWormChewing", NULL)
		if not ent.EvilFrozen then return end
		Evil.Thaw(ent, not ent:Alive())
		if ent:Alive() then
			self:Hurt(ent, ent:Health() + ent:Armor() * 5 + 1000, DMG_DROWN)
			if ent:Alive() then ent:Kill() end
			if not ent:Alive() then
				prey.meal.ride = true
				self.Dirty = true
				EvilWorm.StartRide(ent, self, 0.69)
			end
		end
		local rag = ent:GetRagdollEntity()
		if IsValid(rag) then rag:Remove() end
	else
		if ent:Health() > 0 then hook.Run("OnNPCKilled", ent, self, self) end
		ent:Remove()
	end
end

function ENT:Stew(now)
	for i = #self.Inside, 1, -1 do
		local prey = self.Inside[i]
		local ent = prey.ent
		if not IsValid(ent) or not Alive(ent) or not ent.EvilFrozen then
			table.remove(self.Inside, i)
			self:Finish(prey)
		else
			local pos, joint = self:Belly(prey, now)
			local offset = ent:IsPlayer() and ent:GetViewOffset() or ent:OBBCenter()
			ent:SetPos(pos - offset)
			if now >= (prey.nextDraw or 0) then
				prey.nextDraw = now + 0.1
				self.Dirty = true
			end

			local dt = math.min(now - prey.last, 0.5)
			prey.last = now
			prey.owed = prey.owed + prey.rate * dt

			if now - prey.meal.at >= EvilWorm.DigestTime() then
				table.remove(self.Inside, i)
				self:Finish(prey)
			else
				local bite = math.floor(prey.owed)
				if bite >= 1 and ent:Health() > 1 then
					prey.owed = prey.owed - bite
					ent:SetHealth(math.max(1, ent:Health() - bite))
				end

				if now >= prey.nextKick then
					prey.nextKick = now + math.Rand(0.6, 1.6)
					local side = VectorRand() * 70
					EvilWorm.Chain.Kick(self.Chain, joint, Vector(side.x, side.y, math.abs(side.z) * 0.5))
					self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 65, math.random(45, 60))
				end
			end
		end
	end
end

function ENT:SpitAt(i)
	local prey = table.remove(self.Inside, i)
	local ent = prey.ent
	table.RemoveByValue(self.Meals, prey.meal)
	self:Forget(prey.meal.record)
	self.Eaten = math.max(self.Eaten - 1, 0)
	self.Dirty = true
	if not IsValid(ent) then return end
	ent.EvilWormInside = nil
	Evil.Unclaim(ent, self)
	local from = self.Chain.x[1] + self:Forward() * 40
	Evil.Thaw(ent, not Alive(ent))
	if ent:IsPlayer() then
		Evil.StopMash(ent)
		ent:SetNW2Entity("EvilWormChewing", NULL)
		ent:SetLocalVelocity(vector_origin)
	end
	if Alive(ent) then ent:SetPos(Spot(ent, from, prey.home)) end
	self.Shun[ent] = CurTime() + 6
end

function ENT:Regurgitate(prey)
	for i, other in ipairs(self.Inside) do
		if other == prey then
			self:SpitAt(i)
			self:EmitSound("npc/barnacle/barnacle_die2.wav", 95, 70)
			return
		end
	end
end

function ENT:SpitOut()
	if not self.Inside then return end
	for i = #self.Inside, 1, -1 do self:SpitAt(i) end
end
